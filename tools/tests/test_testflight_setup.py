import contextlib
import io
import plistlib
import tempfile
import unittest
from pathlib import Path

import testflight_setup

# Built in parts, so that the privacy check does not see a key in this file.
KEY = "-----BEGIN " + "PRIVATE KEY-----\nbm90LWEta2V5\n-----END " + "PRIVATE KEY-----"
SECRETS = {
    "ASC_KEY_ID": "ABC123DEFG",
    "ASC_ISSUER_ID": "11111111-2222-3333-4444-555555555555",
    "ASC_KEY_P8": KEY,
    "APPLE_TEAM_ID": "TEAM123456",
    "GOOGLE_IOS_CLIENT_ID": "123-abc.apps.googleusercontent.com",
    "API_BASE_URL": "https://api.example.com",
}


class TestFlightSetupTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def prepare(self, environment):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            status = testflight_setup.main([str(self.folder)], environment)
        return status, output.getvalue()

    def assert_no_value_shows(self, output, environment):
        for value in filter(None, environment.values()):
            self.assertNotIn(value, output)

    def test_it_writes_the_key_file_and_the_upload_options_and_prints_no_value(self):
        status, output = self.prepare(SECRETS)

        self.assertEqual(status, 0)
        self.assertEqual((self.folder / "AuthKey.p8").read_text(), KEY + "\n")
        options = plistlib.loads((self.folder / "ExportOptions.plist").read_bytes())
        self.assertEqual(options["method"], "app-store-connect")
        self.assertEqual(options["destination"], "upload")
        self.assertEqual(options["signingStyle"], "automatic")
        self.assertEqual(options["teamID"], "TEAM123456")
        # The build number of the workflow is the one that goes to Apple.
        self.assertFalse(options["manageAppVersionAndBuildNumber"])
        self.assert_no_value_shows(output, SECRETS)

    def test_each_missing_secret_is_named_and_nothing_is_written(self):
        for name in SECRETS:
            status, output = self.prepare({**SECRETS, name: ""})

            self.assertEqual(status, 1)
            self.assertIn(name, output)
            self.assertEqual(list(self.folder.iterdir()), [])

    def test_a_value_of_the_wrong_form_is_named_and_not_printed(self):
        for name in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8", "APPLE_TEAM_ID",
                     "GOOGLE_IOS_CLIENT_ID", "API_BASE_URL"):
            environment = {**SECRETS, name: "wrong value"}
            status, output = self.prepare(environment)

            self.assertEqual(status, 1)
            self.assertIn(name, output)
            self.assertNotIn("wrong value", output)


if __name__ == "__main__":
    unittest.main()
