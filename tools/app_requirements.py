"""Checks that a built app has what App Store Connect asks for before it accepts an upload.

Usage: python3 app_requirements.py HeartsTracker.app
"""

import plistlib
import sys
from pathlib import Path

BUNDLE_ID = "app.heartstracker.HeartsTracker"
# Apple accepts uploads only from the iOS 26 SDK or later, since 2026-04-28.
MINIMUM_SDK = 26


class BuiltApp:
    def __init__(self, folder):
        self._folder = Path(folder)
        self._info = plistlib.loads((self._folder / "Info.plist").read_bytes())

    def problems(self):
        if self._info.get("CFBundleIdentifier") != BUNDLE_ID:
            yield f"CFBundleIdentifier is not {BUNDLE_ID}"
        for key in ("CFBundleIconName", "CFBundleShortVersionString", "CFBundleVersion"):
            if not self._info.get(key):
                yield f"{key} is missing"
        # The icon compiler writes this entry, so it shows that the icon is in the app.
        if not self._info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon"):
            yield "CFBundleIcons has no primary icon"
        if self._info.get("ITSAppUsesNonExemptEncryption") is not False:
            yield "ITSAppUsesNonExemptEncryption is not false"
        sdk = str(self._info.get("DTPlatformVersion", "0")).split(".")[0]
        if int(sdk) < MINIMUM_SDK:
            yield f"DTPlatformVersion is older than {MINIMUM_SDK}"
        for name in ("Assets.car", "PrivacyInfo.xcprivacy"):
            if not (self._folder / name).is_file():
                yield f"{name} is missing"


def main(arguments):
    problems = list(BuiltApp(arguments[0]).problems())
    for problem in problems:
        print(problem)
    if not problems:
        print("The app has what an upload needs.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
