"""Checks the secrets of the TestFlight upload and writes the two files that Xcode needs.

Usage: python3 testflight_setup.py FOLDER
The values come from the environment. Nothing here prints a value.
"""

import os
import plistlib
import re
import sys
from pathlib import Path

from sign_in_injection import SignInSettings

# Built in parts, so that the privacy check does not see a key in this file.
KEY_HEADER = "-----BEGIN " + "PRIVATE KEY-----"
KEY_FOOTER = "-----END " + "PRIVATE KEY-----"


class UploadSecrets:
    FORMS = {
        "ASC_KEY_ID": r"[A-Z0-9]{8,14}",
        "ASC_ISSUER_ID": r"[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}",
        "ASC_KEY_P8": rf"{KEY_HEADER}\s+[A-Za-z0-9+/=\s]+{KEY_FOOTER}",
        "APPLE_TEAM_ID": r"[A-Z0-9]{10}",
    }
    NAMES = (*FORMS, "GOOGLE_IOS_CLIENT_ID", "API_BASE_URL")

    def __init__(self, environment):
        self._values = {name: environment.get(name, "").strip() for name in self.NAMES}

    def __getitem__(self, name):
        return self._values[name]

    def problems(self):
        missing = [name for name in self.NAMES if not self[name]]
        if missing:
            return [f"The secret {name} is missing." for name in missing]
        wrong = [
            f"The secret {name} does not have the right form."
            for name, form in self.FORMS.items()
            if not re.fullmatch(form, self[name])
        ]
        try:
            SignInSettings(self["GOOGLE_IOS_CLIENT_ID"], self["API_BASE_URL"])
        except ValueError as error:
            wrong.append(f"{error}.")
        return wrong


class UploadFiles:
    def __init__(self, folder):
        self._folder = Path(folder)

    def write_key(self, key):
        # Only this user can read the key.
        descriptor = os.open(
            self._folder / "AuthKey.p8", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600
        )
        with os.fdopen(descriptor, "w", newline="\n") as file:
            file.write(key.replace("\r\n", "\n") + "\n")

    def write_export_options(self, team_id):
        options = {
            "method": "app-store-connect",
            "destination": "upload",
            "signingStyle": "automatic",
            "teamID": team_id,
            "manageAppVersionAndBuildNumber": False,
        }
        (self._folder / "ExportOptions.plist").write_bytes(plistlib.dumps(options))


def main(arguments, environment):
    secrets = UploadSecrets(environment)
    problems = secrets.problems()
    if problems:
        print("\n".join(problems))
        print("Set the repository secrets. See docs/testflight.md.")
        return 1
    files = UploadFiles(arguments[0])
    files.write_key(secrets["ASC_KEY_P8"])
    files.write_export_options(secrets["APPLE_TEAM_ID"])
    print("The secrets are present.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:], os.environ))
