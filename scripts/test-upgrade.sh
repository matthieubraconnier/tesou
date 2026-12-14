#!/usr/bin/env bash
# Run only on the fresh CI emulator, never on a personal device.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true ]]
[[ $(adb shell getprop ro.kernel.qemu | tr -d '\r') == 1 ]]
pkg=fr.tesou.tesou
if adb shell pm path "$pkg" | grep -q '^package:'; then
  echo 'Expected a clean emulator' >&2
  exit 1
fi
version() {
  adb shell dumpsys package "$pkg" | grep -E "versionCode=$1 "
}
marker=$(cat /proc/sys/kernel/random/uuid)
adb install "$RUNNER_TEMP/check.apk"
version "$CURRENT_BUILD"
adb shell run-as "$pkg" mkdir -p shared_prefs
adb shell run-as "$pkg" touch "shared_prefs/$marker"
# The standard debug build uses another certificate.
if adb install -r build/app/outputs/flutter-apk/app-debug.apk > "$RUNNER_TEMP/refusal" 2>&1; then
  echo 'Unexpectedly accepted a different signing key' >&2
  exit 1
fi
grep INSTALL_FAILED_UPDATE_INCOMPATIBLE "$RUNNER_TEMP/refusal"
version "$CURRENT_BUILD"
adb install -r "$RUNNER_TEMP/next.apk"
version "$NEXT_BUILD"
adb shell run-as "$pkg" ls "shared_prefs/$marker"
echo 'Upgrade preserved private data'
# Only after testing real builds, install a separate demo without Supabase.
adb shell wm size 824x1784
adb shell wm density 320
adb shell wm dismiss-keyguard
adb install -r "$RUNNER_TEMP/preview.apk"
adb shell am start -W -n "$pkg/.MainActivity"
sleep 14
adb shell pidof "$pkg"
adb exec-out screencap -p > "$RUNNER_TEMP/accueil.png"
# The demo opens the recovery page without requesting any secret.
protected() {
  adb shell dumpsys window windows > "$RUNNER_TEMP/flags.txt"
  grep -A 14 'Window .*fr.tesou.tesou/.MainActivity.*}:' "$RUNNER_TEMP/flags.txt" | grep -w SECURE
}
for attempt in {1..35}; do
  if protected; then break; fi
  sleep 1
done
protected
adb shell input keyevent BACK
sleep 3
if protected; then echo 'Recovery capture protection stayed active' >&2; exit 1; fi
adb shell pidof "$pkg"
echo 'Secure window verified on recovery and released on exit'
