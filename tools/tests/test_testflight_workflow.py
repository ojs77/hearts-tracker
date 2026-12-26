import re
import unittest
from pathlib import Path

WORKFLOW = Path(__file__).resolve().parents[2] / ".github" / "workflows" / "testflight.yml"


class TestFlightWorkflowTest(unittest.TestCase):
    def setUp(self):
        self.text = WORKFLOW.read_text(encoding="utf-8")

    def test_only_a_person_can_start_it(self):
        triggers = re.search(r"^on:\n((?:[ #].*\n)+)", self.text, re.MULTILINE).group(1)

        self.assertEqual(re.findall(r"^  (\w+):", triggers, re.MULTILINE), ["workflow_dispatch"])

    def test_each_run_has_a_higher_build_number(self):
        self.assertIn(
            "CURRENT_PROJECT_VERSION=${{ github.run_number }}.${{ github.run_attempt }}", self.text
        )

    def test_it_keeps_no_file_of_a_signed_build(self):
        # A signed app holds the name of the team, and the files of a public run can be downloaded.
        self.assertNotIn("upload-artifact", self.text)


if __name__ == "__main__":
    unittest.main()
