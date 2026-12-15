#!/usr/bin/env bash
set -euo pipefail
version=1.18.3
name="bundletool-all-$version.jar"
curl -fsSL --retry 3 "https://api.github.com/repos/google/bundletool/releases/tags/$version" > "$RUNNER_TEMP/release.json"
digest=$(jq -er --arg name "$name" '.assets[] | select(.name==$name) | .digest' "$RUNNER_TEMP/release.json")
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
curl -fsSL --retry 3 "https://github.com/google/bundletool/releases/download/$version/$name" -o "$RUNNER_TEMP/bundletool.jar"
echo "${digest#sha256:}  $RUNNER_TEMP/bundletool.jar" | sha256sum -c -
java -jar "$RUNNER_TEMP/bundletool.jar" validate --bundle="$1"
