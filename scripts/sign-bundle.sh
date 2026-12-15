#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${TESOU_SIGNING_B64:?Missing upload key}"
: "${TESOU_CERT_SHA256:?Missing certificate fingerprint}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$1" "$work/input.aab"
# Remove only the temporary Gradle JAR signature before signing again.
if unzip -Z1 "$work/input.aab" | grep -Ei '^META-INF/(MANIFEST\.MF|[^/]+\.(SF|RSA|DSA|EC))$' > "$work/entries"; then
  zip -q -d "$work/input.aab" -@ < "$work/entries"
fi
java scripts/SignBundle.java "$work/input.aab" "$2"
