"""Usage: BLOCKED_NAMES="one name per line" python3 -m privacy_check REPOSITORY"""

import argparse
import os
import sys

from .repository import Repository
from .rules import EmailRule, NameRule, SecretRule


def main():
    parser = argparse.ArgumentParser(prog="privacy_check")
    parser.add_argument("repository")
    parser.add_argument("--require-names", action="store_true")
    arguments = parser.parse_args()

    names = [line.strip() for line in os.environ.get("BLOCKED_NAMES", "").splitlines()]
    names = [name for name in names if name]
    if arguments.require_names and not names:
        print("BLOCKED_NAMES is empty. Set the repository secret.")
        return 2

    rules = [SecretRule(), EmailRule(), NameRule(names)]
    findings = sorted({
        f"{location}: {problem}"
        for location, text in Repository(arguments.repository).texts()
        for rule in rules
        for problem in rule.problems(text)
    })
    name_rule = NameRule(names)
    for finding in findings:
        # A path can itself hold a name, so hide the location in that case.
        hidden = any(name_rule.problems(finding.rsplit(": ", 1)[0]))
        print("(a path with a blocked name): blocked name" if hidden else finding)
    print(f"{len(findings)} problem(s) found.")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
