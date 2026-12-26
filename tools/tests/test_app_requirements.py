import contextlib
import io
import plistlib
import tempfile
import unittest
from pathlib import Path

import app_requirements

INFO = {
    "CFBundleIdentifier": "app.heartstracker.HeartsTracker",
    "CFBundleIconName": "AppIcon",
    # The icon compiler writes this entry, so it shows that the icon is in the app.
    "CFBundleIcons": {"CFBundlePrimaryIcon": {"CFBundleIconName": "AppIcon"}},
    "CFBundleShortVersionString": "0.1.0",
    "CFBundleVersion": "12.1",
    "ITSAppUsesNonExemptEncryption": False,
    "DTPlatformVersion": "26.5",
}


class AppRequirementsTest(unittest.TestCase):
    """A built app has what App Store Connect asks for before it accepts an upload."""

    def check(self, info, files=("Assets.car", "PrivacyInfo.xcprivacy")):
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder)
            (app / "Info.plist").write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
            for name in files:
                (app / name).write_bytes(b"")
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                status = app_requirements.main([folder])
            return status, output.getvalue()

    def test_a_complete_app_passes(self):
        self.assertEqual(self.check(INFO)[0], 0)

    def test_each_missing_requirement_is_named(self):
        status, output = self.check(
            {"CFBundleIdentifier": "other", "DTPlatformVersion": "18.5"}, files=()
        )

        self.assertEqual(status, 1)
        for name in (
            "CFBundleIdentifier",
            "CFBundleIconName",
            "CFBundleIcons",
            "CFBundleShortVersionString",
            "CFBundleVersion",
            "ITSAppUsesNonExemptEncryption",
            "DTPlatformVersion",
            "Assets.car",
            "PrivacyInfo.xcprivacy",
        ):
            self.assertIn(name, output)


if __name__ == "__main__":
    unittest.main()
