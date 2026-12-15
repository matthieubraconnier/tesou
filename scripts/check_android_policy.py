#!/usr/bin/env python3
"""Check the source Android permissions and backup policy without a device."""

from pathlib import Path
import sys
import xml.etree.ElementTree as ET

ANDROID = "{http://schemas.android.com/apk/res/android}"
DOMAINS = {
    "root", "file", "database", "sharedpref", "external",
    "device_root", "device_file", "device_database", "device_sharedpref",
}
FORBIDDEN_PERMISSIONS = {
    "ACCESS_BACKGROUND_LOCATION", "FOREGROUND_SERVICE_LOCATION",
    "READ_MEDIA_IMAGES", "READ_MEDIA_VIDEO", "READ_MEDIA_AUDIO",
    "READ_EXTERNAL_STORAGE", "WRITE_EXTERNAL_STORAGE", "MANAGE_EXTERNAL_STORAGE",
}


def exclusions(section):
    excluded = set()
    for node in section:
        if (node.tag != "exclude" or len(node) or set(node.attrib) != {"domain", "path"}
                or node.get("domain") not in DOMAINS or node.get("path") not in (".", "./")):
            raise ValueError("Backup rules must contain only complete, valid exclusions")
        excluded.add(node.get("domain"))
    if not DOMAINS.issubset(excluded):
        raise ValueError("Backup exclusions must cover every application storage domain")


def validate(manifest, legacy, modern):
    apps = manifest.findall("application")
    if len(apps) != 1:
        raise ValueError("Expected one Android application")
    app = apps[0]
    expected = {
        "allowBackup": "false",
        "fullBackupContent": "@xml/tesou_backup_rules",
        "dataExtractionRules": "@xml/tesou_data_extraction_rules",
    }
    for name, value in expected.items():
        if app.get(ANDROID + name) != value:
            raise ValueError(f"Unexpected application {name}")
    for name in ("firebase_messaging_auto_init_enabled", "firebase_analytics_collection_enabled"):
        matches = [node for node in app.findall("meta-data") if node.get(ANDROID + "name") == name]
        if len(matches) != 1 or matches[0].get(ANDROID + "value") != "false":
            raise ValueError(f"Automatic initialization must stay disabled: {name}")
    for node in manifest:
        if node.tag in ("uses-permission", "uses-permission-sdk-23"):
            permission = node.get(ANDROID + "name", "").removeprefix("android.permission.")
            if permission in FORBIDDEN_PERMISSIONS:
                raise ValueError(f"Forbidden permission: {permission}")
    if legacy.tag != "full-backup-content":
        raise ValueError("Missing legacy backup rules")
    exclusions(legacy)
    if modern.tag != "data-extraction-rules":
        raise ValueError("Missing Android 12+ extraction rules")
    if sorted(node.tag for node in modern) != ["cloud-backup", "device-transfer"]:
        raise ValueError("Cloud and device transfer must each have explicit rules")
    for section in modern:
        exclusions(section)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "android/app/src/main"
    try:
        validate(
            ET.parse(root / "AndroidManifest.xml").getroot(),
            ET.parse(root / "res/xml/tesou_backup_rules.xml").getroot(),
            ET.parse(root / "res/xml/tesou_data_extraction_rules.xml").getroot(),
        )
    except (ValueError, OSError, ET.ParseError) as error:
        sys.exit(f"Android policy rejected: {error}")
    print("Android permissions and backup exclusions verified")
