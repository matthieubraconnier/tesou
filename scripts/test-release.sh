#!/usr/bin/env bash
# Fresh Android CI emulator only. Keep the real backend out of this check.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true ]]
[[ $(adb shell getprop ro.kernel.qemu | tr -d '\r') == 1 ]]
pkg=fr.tesou.tesou
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
sleep 3
[[ $(adb shell settings get global airplane_mode_on | tr -d '\r') == 1 ]]
if adb shell ip route | grep -q '^default'; then exit 1; fi
if adb shell pm path "$pkg" | grep -q '^package:'; then exit 1; fi
for build in 1001 1002; do
  apk="$RUNNER_TEMP/release-$build.apk"
  if [[ $build == 1001 ]]; then
    adb install "$apk"
  else
    adb install -r "$apk"
  fi
  adb shell dumpsys package "$pkg" > "$RUNNER_TEMP/package.txt"
  grep "versionCode=$build " "$RUNNER_TEMP/package.txt"
  if grep -q 'DEBUGGABLE' "$RUNNER_TEMP/package.txt"; then exit 1; fi
  uid=$(adb shell pm list packages -U "$pkg" | tr -d '\r')
  [[ "$uid" == "package:$pkg uid:"* ]]
  if [[ $build == 1001 ]]; then original="$uid"; else [[ "$uid" == "$original" ]]; fi
  adb shell am start -W -n "$pkg/.MainActivity"
  sleep 20
  adb shell pidof "$pkg"
  adb shell dumpsys window > "$RUNNER_TEMP/window.txt"
  grep -E "mCurrentFocus=.*fr[.]tesou[.]tesou/" "$RUNNER_TEMP/window.txt"
  adb exec-out screencap -p > "$RUNNER_TEMP/tesou-$build.png"
  adb shell am force-stop "$pkg"
  echo "Release $build started offline with the same installation UID"
done
# Test split APK delivery without Play Console, using only the disposable key.
java -jar "$RUNNER_TEMP/bundletool.jar" build-apks \
  --bundle="$RUNNER_TEMP/demo.aab" --output="$RUNNER_TEMP/demo.apks" \
  --connected-device --ks="$RUNNER_TEMP/demo.p12" --ks-key-alias=demo \
  --ks-pass=pass:disposable --key-pass=pass:disposable
java -jar "$RUNNER_TEMP/bundletool.jar" install-apks --apks="$RUNNER_TEMP/demo.apks"
adb shell dumpsys package "$pkg" > "$RUNNER_TEMP/package.txt"
grep 'versionCode=1003 ' "$RUNNER_TEMP/package.txt"
[[ $(adb shell pm list packages -U "$pkg" | tr -d '\r') == "$original" ]]
adb shell pm path "$pkg" > "$RUNNER_TEMP/splits.txt"
grep 'split_' "$RUNNER_TEMP/splits.txt"
adb shell am start -W -n "$pkg/.MainActivity"
sleep 20
adb shell pidof "$pkg"
adb shell dumpsys window > "$RUNNER_TEMP/window.txt"
grep -E 'mCurrentFocus=.*fr[.]tesou[.]tesou/' "$RUNNER_TEMP/window.txt"
adb exec-out screencap -p > "$RUNNER_TEMP/tesou-1003.png"
echo 'App Bundle installed and started offline with the same UID'
