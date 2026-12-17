#!/usr/bin/env bash
# Validate metadata on the exact signed file about to be distributed.
set -euo pipefail
apk=${1:?APK required}
build=${2:?Build number required}
[[ "$build" =~ ^[1-9][0-9]*$ ]]
tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
report=$(mktemp)
manifest=$(mktemp)
trap 'rm -f "$report" "$manifest"' EXIT
"$tools/aapt" dump badging "$apk" > "$report"
grep -Fq "package: name='fr.tesou.tesou' versionCode='$build' " "$report"
if grep -q '^application-debuggable' "$report"; then
  echo 'Debug build rejected' >&2
  exit 1
fi
grep -Fq "uses-permission: name='android.permission.INTERNET'" "$report"
grep -Fq "uses-permission: name='android.permission.POST_NOTIFICATIONS'" "$report"
grep -Fq "uses-permission: name='android.permission.ACCESS_COARSE_LOCATION'" "$report"
grep -Fq "uses-permission: name='android.permission.ACCESS_FINE_LOCATION'" "$report"
if grep -Eq 'android[.]permission[.](ACCESS_BACKGROUND_LOCATION|FOREGROUND_SERVICE_LOCATION)' "$report"; then
  echo 'Background location forbidden' >&2
  exit 1
fi
if grep -Eq 'android[.]permission[.](READ_MEDIA_IMAGES|READ_MEDIA_VIDEO|READ_MEDIA_AUDIO|READ_EXTERNAL_STORAGE|MANAGE_EXTERNAL_STORAGE|WRITE_EXTERNAL_STORAGE)' "$report"; then
  echo "Broad media permission forbidden" >&2
  exit 1
fi
"$tools/aapt" dump xmltree "$apk" AndroidManifest.xml > "$manifest"
if ! grep -Eq 'android:allowBackup\([^)]*\)=\(type 0x12\)0x0($|[[:space:]])' "$manifest"; then
  echo 'Automatic backup must be disabled' >&2
  exit 1
fi
for attribute in fullBackupContent dataExtractionRules; do
  if ! grep -Eq "android:$attribute\([^)]*\)=@0x[0-9a-fA-F]+" "$manifest"; then
    echo "Missing explicit backup rules: $attribute" >&2
    exit 1
  fi
done
"$tools/apksigner" verify "$apk"
echo "Verified Android release $build"
