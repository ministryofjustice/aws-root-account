"""Tests for sanitise.py. Run from the module directory:

    python3 -I -B -m unittest discover -s upstream-check/tests -v
"""

import hashlib
import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import sanitise  # noqa: E402

FIXTURE = os.path.join(HERE, "fixtures", "vendor-sample.yml")
MODULE = os.path.dirname(os.path.dirname(HERE))


def fixture_text():
    with open(FIXTURE, encoding="utf-8") as handle:
        return handle.read()


class SanitiseTest(unittest.TestCase):
    def test_replaces_identifiers_only(self):
        body, _ = sanitise.sanitise(fixture_text())
        doc = json.loads(body)
        scanner = doc["Resources"]["CortexPlatformScannerRole"]["Properties"]
        self.assertEqual(scanner["RoleName"], "${CortexPlatformScannerRoleName}-m-o-<TENANT_ID>")
        self.assertEqual(
            scanner["AssumeRolePolicyDocument"]["Statement"][0]["Principal"]["AWS"],
            ["arn:aws:iam::<PANW_SCANNER_ACCOUNT_ID>:role/registry_scanner"],
        )
        ads = doc["Resources"]["CortexADSPolicy"]["Properties"]
        self.assertEqual(ads["ManagedPolicyName"], "Cortex-ADS-Policy-m-o-<TENANT_ID>")
        # CloudFormation references and the rest of the text are untouched.
        self.assertEqual(ads["PolicyDocument"]["Statement"][0]["Resource"], "arn:${AWS::Partition}:kms:*:${KmsAccountADS}:key/*")

    def test_yaml_folding_and_quote_escape(self):
        body, _ = sanitise.sanitise(fixture_text())
        self.assertNotIn("\n", body.rstrip("\n"))
        self.assertIn('"Sid": "It\'s quoted"', body)
        self.assertIn('{"RoleName": "${CortexPlatformScannerRoleName}', body)

    def test_no_identifiers_or_urls_left(self):
        body, _ = sanitise.sanitise(fixture_text())
        for pattern, _ in sanitise.FORBIDDEN:
            self.assertIsNone(pattern.search(body))

    def test_metadata(self):
        _, meta = sanitise.sanitise(fixture_text())
        self.assertEqual(meta["module_versions"], {"ADS-agentless_disk_scanning": "1.1.12", "DISCOVERY-assets_discovery": "1.2.0"})
        self.assertEqual(meta["outer_resources"], ["CortexPlatformRole", "CortexPlatformCloudRoleStackSetMember", "MyCustomResource"])

    def test_refuses_unknown_account_id(self):
        text = fixture_text().replace("registry_scanner", "some_new_role")
        with self.assertRaises(sanitise.SanitiseError):
            sanitise.sanitise(text)

    def test_refuses_url_in_member_template(self):
        text = fixture_text().replace('"Sid": "It', '"Sid": "https://x It')
        with self.assertRaises(sanitise.SanitiseError):
            sanitise.sanitise(text)

    def test_refuses_external_id_in_member_template(self):
        text = fixture_text().replace('"Sid": "It', '"Sid": "11111111-2222-3333-4444-555555555555 It')
        with self.assertRaises(sanitise.SanitiseError):
            sanitise.sanitise(text)

    def test_cli_exit_codes(self):
        with tempfile.TemporaryDirectory() as tmp:
            ref = os.path.join(tmp, "ref.json")
            self.assertEqual(sanitise.main([FIXTURE, "--reference", ref, "--write"]), 1)
            self.assertEqual(sanitise.main([FIXTURE, "--reference", ref]), 0)
            bad = os.path.join(tmp, "bad.yml")
            with open(bad, "w", encoding="utf-8") as handle:
                handle.write("Resources: {}\n")
            self.assertEqual(sanitise.main([bad, "--reference", ref]), 2)

    def test_committed_reference_is_clean_and_pinned(self):
        path = os.path.join(MODULE, "cortex-aws-member.sanitised.json")
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        for pattern, what in sanitise.FORBIDDEN:
            self.assertIsNone(pattern.search(text), what)
        with open(os.path.join(MODULE, "locals.tf"), encoding="utf-8") as handle:
            self.assertIn(hashlib.sha256(text.encode()).hexdigest(), handle.read())


if __name__ == "__main__":
    unittest.main()
