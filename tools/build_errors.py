"""Shows the error lines of an Xcode log, without private values.

Usage: python3 build_errors.py LOG
The log of a public repository is public. A signing log can hold the name of a
person, the team and email addresses, so the full log is never shown.
"""

import os
import re
import sys
from pathlib import Path


class Redactor:
    PATTERNS = (
        # A certificate name holds the name of its owner.
        r"(?:Apple (?:Development|Distribution)|iPhone (?:Developer|Distribution)):[^\"'\n]*",
        r"(?i)(?<=team )(\"[^\"]*\"|'[^']*'|\u201c[^\u201d]*\u201d)",
        r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+",
    )

    def __init__(self, private_values):
        words = [rf"(?i:{re.escape(value)})" for value in private_values if value]
        self._patterns = [re.compile(pattern) for pattern in (*self.PATTERNS, *words)]

    def clean(self, line):
        for pattern in self._patterns:
            line = pattern.sub("[hidden]", line)
        return line


class XcodeLog:
    ERROR = re.compile(r"\berror\b", re.IGNORECASE)

    def __init__(self, path):
        self._path = Path(path)

    def error_lines(self):
        text = self._path.read_text(encoding="utf-8", errors="replace")
        return [line for line in text.splitlines() if self.ERROR.search(line)]


def main(arguments, environment):
    names = environment.get("BLOCKED_NAMES", "").splitlines()
    team_id = environment.get("APPLE_TEAM_ID", "")
    redactor = Redactor(value.strip() for value in (team_id, *names))
    lines = XcodeLog(arguments[0]).error_lines()
    for line in lines:
        print(redactor.clean(line))
    if not lines:
        print("The log has no error line.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:], os.environ))
