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
# Only examine the center of the image, away from system bars.
visible() {
  python3 - "$1" <<'PY'
from PIL import Image, ImageStat
import sys
im = Image.open(sys.argv[1]).convert('L')
w,h = im.size
brightness = ImageStat.Stat(im.crop((w//8,h//5,7*w//8,4*h//5))).mean[0]
print("Mean screenshot luminance", round(brightness))
sys.exit(0 if brightness > 100 else 10 if brightness < 5 else 2)
PY
}
visible "$RUNNER_TEMP/accueil.png"
window_state() {
  adb shell dumpsys window windows > "$RUNNER_TEMP/flags.txt" || return 1
  awk -v expected="$1" '
    /Window #[0-9]+ Window\{/ { app = index($0, "fr.tesou.tesou/fr.tesou.tesou.MainActivity}") > 0 }
    app && /fl=/ {
      found = 1
      if ($0 ~ /(^|[ =])SECURE([[:space:]]|$)/) secure = 1
    }
    END { exit !(found && (secure + 0 == expected)) }
  ' "$RUNNER_TEMP/flags.txt"
}
for attempt in {1..30}; do
  if window_state 1; then break; fi
  sleep 1
done
window_state 1
sleep 1
adb exec-out screencap -p > "$RUNNER_TEMP/protected.png"
if [[ -s "$RUNNER_TEMP/protected.png" ]]; then
  if visible "$RUNNER_TEMP/protected.png"; then exit 1
  elif [[ $? != 10 ]]; then exit 1
  fi
else
  echo 'No screenshot returned while FLAG_SECURE was active'
fi
window_state 1
adb shell pidof "$pkg"
adb shell input keyevent BACK
sleep 3
adb shell pidof "$pkg"
adb exec-out screencap -p > "$RUNNER_TEMP/returned.png"
window_state 0
visible "$RUNNER_TEMP/returned.png"
echo 'Secure window verified on recovery and released on exit'
# The emulator is fixed to 824x1784. Only use the disconnected demo.
for tab in proches reglages; do
  x=412
  if [[ $tab == reglages ]]; then x=688; fi
  adb shell input tap "$x" 1690
  sleep 2
  adb exec-out screencap -p > "$RUNNER_TEMP/$tab.png"
  visible "$RUNNER_TEMP/$tab.png"
done
