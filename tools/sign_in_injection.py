"""Puts the sign-in settings into the Info.plist of a built app.

The values come from the environment, so that they are never in the repository.
Nothing here prints a value: the build log of a public repository is public.
"""

import os
import plistlib
import sys
from pathlib import Path
from urllib.parse import urlsplit

CLIENT_SUFFIX = ".apps.googleusercontent.com"


class SignInSettings:
    def __init__(self, client_id, api_base_url):
        if not client_id.endswith(CLIENT_SUFFIX) or client_id == CLIENT_SUFFIX:
            raise ValueError("GOOGLE_IOS_CLIENT_ID is not an iOS OAuth client ID")
        address = urlsplit(api_base_url)
        if address.scheme != "https" or not address.netloc:
            raise ValueError("API_BASE_URL is not an https address")
        self._client_id = client_id
        self._api_base_url = api_base_url

    def plist_entries(self):
        scheme = "com.googleusercontent.apps." + self._client_id[: -len(CLIENT_SUFFIX)]
        return {
            "GIDClientID": self._client_id,
            "HeartsAPIBaseURL": self._api_base_url,
            "CFBundleURLTypes": [{"CFBundleURLSchemes": [scheme]}],
        }


class InfoPlist:
    def __init__(self, path):
        self._path = Path(path)

    def add(self, entries):
        data = self._path.read_bytes()
        form = plistlib.FMT_BINARY if data.startswith(b"bplist") else plistlib.FMT_XML
        self._path.write_bytes(plistlib.dumps({**plistlib.loads(data), **entries}, fmt=form))


def main(arguments, environment):
    client_id = environment.get("GOOGLE_IOS_CLIENT_ID", "").strip()
    api_base_url = environment.get("API_BASE_URL", "").strip()
    if not client_id or not api_base_url:
        print("Sign-in is not set up: a secret is missing.")
        return 0
    try:
        settings = SignInSettings(client_id, api_base_url)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1
    InfoPlist(arguments[0]).add(settings.plist_entries())
    print("Sign-in is set up.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:], os.environ))
