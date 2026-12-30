#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
cache="$root/.build/cache"
stage="$root/.build/IINA-Subtitler.iinaplugin"
mkdir -p "$cache" "$stage/bin" "$root/dist"

source scripts/tinyasr.sh
cp "$tiny/LICENSE" "$stage/TinyASR-LICENSE.txt"
cp plugin/{Info.json,main.js,models.js,strings.js,preferences.html,THIRD-PARTY-NOTICES.txt} "$stage/"
for arch in arm64 x86_64; do
  swiftc -target "$arch-apple-macosx26.0" -O -whole-module-optimization \
    -module-cache-path "$cache/modules" \
    -import-objc-header Sources/Runtime.h -I "$tiny/include" -Xlinker -dead_strip \
    Sources/*.swift "$cache/libtinyasr.a" -o "$cache/subtitler-$arch"
done
lipo -create "$cache/subtitler-arm64" "$cache/subtitler-x86_64" -output "$stage/bin/subtitler"
codesign --force --sign - "$stage/bin/subtitler"
codesign --verify --strict --all-architectures "$stage/bin/subtitler"

cd "$stage"
zip -q -X -1 - Info.json main.js models.js strings.js preferences.html THIRD-PARTY-NOTICES.txt TinyASR-LICENSE.txt bin/subtitler > "$root/dist/IINA-Subtitler.iinaplgz"
cd "$root/dist"
unzip -tq IINA-Subtitler.iinaplgz
shasum -a 256 IINA-Subtitler.iinaplgz > IINA-Subtitler.iinaplgz.sha256
echo "Built $PWD/IINA-Subtitler.iinaplgz"
