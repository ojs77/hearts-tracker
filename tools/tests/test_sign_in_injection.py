import contextlib
import io
import plistlib
import tempfile
import unittest
from pathlib import Path

import sign_in_injection

CLIENT_ID = "123-abc.apps.googleusercontent.com"
BASE_URL = "https://api.example.com"


class SignInInjectionTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.plist = Path(folder.name) / "Info.plist"
        with self.plist.open("wb") as file:
            plistlib.dump({"CFBundleDisplayName": "Hearts"}, file, fmt=plistlib.FMT_BINARY)

    def inject(self, **environment):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            status = sign_in_injection.main([str(self.plist)], environment)
        with self.plist.open("rb") as file:
            return status, plistlib.load(file), output.getvalue()

    def test_the_built_app_gets_the_client_id_its_url_scheme_and_the_api_url(self):
        status, info, output = self.inject(GOOGLE_IOS_CLIENT_ID=CLIENT_ID, API_BASE_URL=BASE_URL)

        self.assertEqual(status, 0)
        self.assertEqual(info["CFBundleDisplayName"], "Hearts")
        self.assertEqual(info["GIDClientID"], CLIENT_ID)
        self.assertEqual(info["HeartsAPIBaseURL"], BASE_URL)
        self.assertEqual(
            info["CFBundleURLTypes"],
            [{"CFBundleURLSchemes": ["com.googleusercontent.apps.123-abc"]}],
        )
        # The log of a public repository is public.
        self.assertNotIn("123-abc", output)
        self.assertNotIn("example.com", output)

    def test_without_both_secrets_the_app_is_left_as_it_was(self):
        for environment in (
            {},
            {"GOOGLE_IOS_CLIENT_ID": "", "API_BASE_URL": ""},
            {"GOOGLE_IOS_CLIENT_ID": CLIENT_ID},
            {"API_BASE_URL": BASE_URL},
        ):
            status, info, _ = self.inject(**environment)

            self.assertEqual(status, 0)
            self.assertEqual(info, {"CFBundleDisplayName": "Hearts"})

    def test_a_wrong_value_stops_the_build_without_printing_it(self):
        for client_id, base_url in (("wrong-id", BASE_URL), (CLIENT_ID, "http://api.example.com")):
            status, info, output = self.inject(
                GOOGLE_IOS_CLIENT_ID=client_id, API_BASE_URL=base_url
            )

            self.assertNotEqual(status, 0)
            self.assertNotIn("GIDClientID", info)
            self.assertNotIn("wrong-id", output)
            self.assertNotIn("example.com", output)


if __name__ == "__main__":
    unittest.main()
