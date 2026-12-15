import copy
from pathlib import Path
import sys
import unittest
import xml.etree.ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from check_android_policy import ANDROID, FORBIDDEN_PERMISSIONS, validate


class AndroidPolicyTest(unittest.TestCase):
    def setUp(self):
        root = Path(__file__).resolve().parents[2] / "android/app/src/main"
        self.manifest = ET.parse(root / "AndroidManifest.xml").getroot()
        self.legacy = ET.parse(root / "res/xml/tesou_backup_rules.xml").getroot()
        self.modern = ET.parse(root / "res/xml/tesou_data_extraction_rules.xml").getroot()

    def check(self, manifest=None, legacy=None, modern=None):
        validate(
            manifest if manifest is not None else self.manifest,
            legacy if legacy is not None else self.legacy,
            modern if modern is not None else self.modern,
        )

    def test_project_policy(self):
        self.check()

    def test_backup_cannot_be_enabled(self):
        self.manifest.find("application").set(ANDROID + "allowBackup", "true")
        with self.assertRaises(ValueError):
            self.check()

    def test_backup_reference_must_match_checked_resource(self):
        for attribute in ("fullBackupContent", "dataExtractionRules"):
            with self.subTest(attribute=attribute):
                manifest = copy.deepcopy(self.manifest)
                manifest.find("application").set(ANDROID + attribute, "@xml/other_rules")
                with self.assertRaises(ValueError):
                    self.check(manifest=manifest)

    def test_missing_transfer_section_is_rejected(self):
        self.modern.remove(self.modern.find("device-transfer"))
        with self.assertRaises(ValueError):
            self.check()

    def test_each_storage_domain_is_excluded_in_each_mode(self):
        for mode in ("legacy", "cloud-backup", "device-transfer"):
            for entry in self.legacy:
                with self.subTest(mode=mode, domain=entry.get("domain")):
                    legacy, modern = copy.deepcopy(self.legacy), copy.deepcopy(self.modern)
                    section = legacy if mode == "legacy" else modern.find(mode)
                    section.remove(next(node for node in section if node.get("domain") == entry.get("domain")))
                    with self.assertRaises(ValueError):
                        self.check(legacy=legacy, modern=modern)

    def test_partial_directory_exclusion_is_not_enough(self):
        self.modern.find("device-transfer/exclude").set("path", "only-this-folder")
        with self.assertRaises(ValueError):
            self.check()

    def test_unknown_storage_domain_is_rejected(self):
        ET.SubElement(self.modern.find("device-transfer"), "exclude", {"domain": "typo", "path": "."})
        with self.assertRaises(ValueError):
            self.check()

    def test_implicit_or_additional_transfer_modes_are_rejected(self):
        ET.SubElement(self.modern, "device-transfer")
        with self.assertRaises(ValueError):
            self.check()

    def test_background_location_and_broad_media_access_are_rejected(self):
        for tag in ("uses-permission", "uses-permission-sdk-23"):
            for permission in FORBIDDEN_PERMISSIONS:
                with self.subTest(tag=tag, permission=permission):
                    manifest = copy.deepcopy(self.manifest)
                    ET.SubElement(manifest, tag, {ANDROID + "name": "android.permission." + permission})
                    with self.assertRaises(ValueError):
                        self.check(manifest=manifest)

    def test_automatic_notification_or_analytics_opt_in_is_rejected(self):
        for name in ("firebase_messaging_auto_init_enabled", "firebase_analytics_collection_enabled"):
            with self.subTest(name=name):
                manifest = copy.deepcopy(self.manifest)
                next(node for node in manifest.find("application").findall("meta-data")
                     if node.get(ANDROID + "name") == name).set(ANDROID + "value", "true")
                with self.assertRaises(ValueError):
                    self.check(manifest=manifest)


if __name__ == "__main__":
    unittest.main()
