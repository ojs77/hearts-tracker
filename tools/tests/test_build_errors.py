import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import build_errors


class BuildErrorsTest(unittest.TestCase):
    """The log of a public repository is public, so only clean error lines leave the build log."""

    def test_only_error_lines_are_shown_and_without_private_values(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "build.log"
            log.write_text(
                "Signing Identity: Apple Distribution: Pat Sample (TEAM123456)\n"
                "error: \"Apple Development: Pat Sample (ZZZ999)\" is revoked\n"
                "error: exportArchive Team \"Pat Sample\" has no access, user pat@example.com\n"
                "error: No profiles for 'app.heartstracker.HeartsTracker' were found (TEAM123456)\n"
                "error: Sample is not allowed\n",
                encoding="utf-8",
            )
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                status = build_errors.main(
                    [str(log)], {"APPLE_TEAM_ID": "TEAM123456", "BLOCKED_NAMES": "Sample\n"}
                )
            shown = output.getvalue()

        self.assertEqual(status, 0)
        self.assertIn("No profiles for 'app.heartstracker.HeartsTracker' were found", shown)
        self.assertIn("is revoked", shown)
        self.assertNotIn("Signing Identity", shown)
        for private in ("Pat", "Sample", "pat@", "TEAM123456", "ZZZ999"):
            self.assertNotIn(private, shown)


if __name__ == "__main__":
    unittest.main()
