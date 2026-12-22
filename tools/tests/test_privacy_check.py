import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS = Path(__file__).resolve().parents[1]
# Built at run time so that this file does not trip the check itself.
FAKE_KEY = "AKIA" + "ABCDEFGHIJKLMNOP"
REAL_EMAIL = "someone" + "@" + "mail-provider.com"
NAME = "Zebedee"


class PrivacyCheckTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(directory.cleanup)
        self.repo = Path(directory.name)
        self.git("init", "-q", "-b", "main")
        self.commit("readme.md", "Hearts\n")

    def git(self, *args, email="dev@hearts.invalid"):
        identity = ["-c", "user.name=Dev", "-c", f"user.email={email}"]
        subprocess.run(["git", "-C", str(self.repo), *identity, *args], check=True)

    def write(self, name, text):
        (self.repo / name).write_text(text, encoding="utf-8")

    def commit(self, name, text, **identity):
        self.write(name, text)
        self.git("add", "-A")
        self.git("commit", "-q", "-m", f"Change {name}", **identity)

    def check(self, *args, names=""):
        return subprocess.run(
            [sys.executable, "-m", "privacy_check", str(self.repo), *args],
            cwd=TOOLS, capture_output=True, text=True,
            env={**os.environ, "BLOCKED_NAMES": names},
        )

    def assert_fails(self, result, mention):
        self.assertEqual(1, result.returncode, result.stdout + result.stderr)
        self.assertIn(mention, result.stdout)

    def test_clean_repository_passes(self):
        result = self.check(names=NAME)
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)

    def test_planted_key_fails_without_printing_it(self):
        self.commit("config.txt", f"key={FAKE_KEY}\n")
        result = self.check()
        self.assert_fails(result, "config.txt")
        self.assertNotIn(FAKE_KEY, result.stdout)

    def test_key_removed_later_still_fails(self):
        self.commit("config.txt", f"key={FAKE_KEY}\n")
        self.commit("config.txt", "clean\n")
        self.assert_fails(self.check(), "config.txt")

    def test_uncommitted_file_is_checked(self):
        self.write("draft.txt", FAKE_KEY)
        self.assert_fails(self.check(), "draft.txt")

    def test_blocked_name_fails_without_printing_it(self):
        self.commit("notes.md", f"{NAME.lower()} won\n")
        result = self.check(names=f"Other\n{NAME}")
        self.assert_fails(result, "notes.md")
        self.assertNotIn(NAME.lower(), result.stdout.lower())

    def test_email_address_in_a_file_fails(self):
        self.commit("contact.md", REAL_EMAIL)
        self.assert_fails(self.check(), "contact.md")

    def test_real_email_address_as_commit_author_fails(self):
        self.commit("a.txt", "a", email=REAL_EMAIL)
        self.assert_fails(self.check(), "commit")

    def test_required_name_list_must_not_be_empty(self):
        result = self.check("--require-names")
        self.assertEqual(2, result.returncode, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
