import json
import plistlib
import struct
import unittest
from pathlib import Path

APP = Path(__file__).resolve().parents[2] / "app"
SOURCES = APP / "Sources"
ICONS = SOURCES / "Assets.xcassets" / "AppIcon.appiconset"


class AppResourcesTest(unittest.TestCase):
    def test_the_icon_is_one_opaque_1024_pixel_picture(self):
        images = json.loads((ICONS / "Contents.json").read_text(encoding="utf-8"))["images"]
        header = (ICONS / images[0]["filename"]).read_bytes()[:26]
        width, height, depth, colour = struct.unpack(">IIBB", header[16:26])

        self.assertEqual((width, height, depth), (1024, 1024, 8))
        self.assertEqual(colour, 2, "Apple refuses an icon with transparency")

    def test_the_project_declares_the_icon_and_exempt_encryption(self):
        project = (APP / "project.yml").read_text(encoding="utf-8")

        self.assertIn("ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon", project)
        self.assertIn("CFBundleIconName: AppIcon", project)
        self.assertIn("ITSAppUsesNonExemptEncryption: false", project)

    def test_the_privacy_manifest_gives_the_reason_for_user_defaults(self):
        manifest = plistlib.loads((SOURCES / "PrivacyInfo.xcprivacy").read_bytes())

        self.assertIn(
            {
                "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
                "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
            },
            manifest["NSPrivacyAccessedAPITypes"],
        )


if __name__ == "__main__":
    unittest.main()
