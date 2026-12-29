#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(plutil -extract version raw -o - plugin/Info.json)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Invalid version in plugin/Info.json: $version" >&2
  exit 1
fi
if [[ -n "${IINA_RELEASE_TAG:-}" && "$IINA_RELEASE_TAG" != "v$version" ]]; then
  echo "Release tag $IINA_RELEASE_TAG does not match plugin version v$version." >&2
  exit 1
fi

scripts/test.sh
scripts/build.sh
asset="IINA-Subtitler-$version-macos-universal.iinaplgz"
mkdir -p .build/release
cp dist/IINA-Subtitler.iinaplgz ".build/release/$asset"
cd .build/release
unzip -p "$asset" Info.json | cmp - ../../plugin/Info.json
shasum -a 256 "$asset" > "$asset.sha256"
shasum -a 256 -c "$asset.sha256"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "asset=$asset" >> "$GITHUB_OUTPUT"
fi
echo "Release files: $PWD/$asset and $asset.sha256"
