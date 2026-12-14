#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${TESOU_SIGNING_B64:?Missing signing bundle}"
: "${TESOU_CERT_SHA256:?Missing certificate fingerprint}"
input=${1:?Input APK required}
output=${2:?Output APK required}
tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
[[ "$("$tools/apkanalyzer" manifest application-id "$input" 2>/dev/null || true)" == fr.tesou.tesou ]] || {
  "$tools/aapt" dump badging "$input" > "$work/info"
  grep -q "^package: name='fr.tesou.tesou'" "$work/info"
}
[[ "$TESOU_SIGNING_B64" == *:* ]]
export PFX_PASSWORD="${TESOU_SIGNING_B64%%:*}"
printf '%s' "${TESOU_SIGNING_B64#*:}" | base64 -d > "$work/key.p12"
unset TESOU_SIGNING_B64
"$tools/apksigner" sign --ks-type PKCS12 --ks "$work/key.p12" --ks-pass env:PFX_PASSWORD --key-pass env:PFX_PASSWORD --out "$work/app.apk" "$input"
unset PFX_PASSWORD
"$tools/apksigner" verify --verbose --print-certs "$work/app.apk" > "$work/report"
digest=$(awk '/^Signer #1 certificate SHA-256 digest:/ {print $NF}' "$work/report")
[[ "$digest" =~ ^[[:xdigit:]]{64}$ && "${digest,,}" == "${TESOU_CERT_SHA256,,}" ]] || { echo "Unexpected Android certificate" >&2; exit 1; }
echo "Certificate SHA-256: $digest"
cp "$work/app.apk" "$output"
sha256sum "$output"
