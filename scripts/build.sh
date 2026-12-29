#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
cache="$root/.build/cache"
stage="$root/.build/IINA-Subtitler.iinaplugin"
mkdir -p "$cache" "$stage/bin" "$root/dist"

fetch() {
  local dest="$cache/${1##*/}" digest="$2"
  if [[ ! -f "$dest" ]]; then
    curl --fail --location --retry 2 --proto '=https' "$1" -o "$dest.part"
    printf '%s  %s\n' "$digest" "$dest.part" | shasum -a 256 -c -
    mv "$dest.part" "$dest"
  else
    printf '%s  %s\n' "$digest" "$dest" | shasum -a 256 -c -
  fi
}

fetch https://github.com/ggml-org/whisper.cpp/releases/download/b5907/whisper-b5907-xcframework.zip \
  2482ad38f3c8f25a0521d284c9ad3e5838aaa812f57c936f32624b9b7b1bc36c
fetch https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q8_0.bin \
  c577b9a86e7e048a0b7eada054f4dd79a56bbfa911fbdacf900ac5b567cbb7d9
fetch https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v6.2.0.bin \
  2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987
framework="$cache/build-apple/whisper.xcframework/macos-arm64_x86_64"
unzip -oq "$cache/whisper-b5907-xcframework.zip" '*/macos-arm64_x86_64/whisper.framework/*' -d "$cache"

cp plugin/{Info.json,main.js,strings.js,preferences.html,THIRD-PARTY-NOTICES.txt} "$stage/"
cp "$cache"/ggml-{base-q8_0,silero-v6.2.0}.bin "$stage/bin/"
# Keep the archive free of symlinks and avoid any run-time dependency on a build path.
cp "$framework/whisper.framework/Versions/A/whisper" "$stage/bin/libwhisper.dylib"
for arch in arm64 x86_64; do
  swiftc -target "$arch-apple-macosx26.0" -O -whole-module-optimization \
    -module-cache-path "$cache/modules" -F "$framework" -framework whisper \
    Sources/*.swift -o "$cache/subtitler-$arch"
done
lipo -create "$cache/subtitler-arm64" "$cache/subtitler-x86_64" -output "$stage/bin/subtitler"
install_name_tool -change '@rpath/whisper.framework/Versions/Current/whisper' \
  '@executable_path/libwhisper.dylib' "$stage/bin/subtitler"
for file in "$stage/bin/libwhisper.dylib" "$stage/bin/subtitler"; do
  codesign --force --sign - "$file"
  codesign --verify --strict --all-architectures "$file"
done

cd "$stage"
zip -q -X -1 - Info.json main.js strings.js preferences.html THIRD-PARTY-NOTICES.txt \
  bin/{subtitler,libwhisper.dylib,ggml-base-q8_0.bin,ggml-silero-v6.2.0.bin} > "$root/dist/IINA-Subtitler.iinaplgz"
cd "$root/dist"
unzip -tq IINA-Subtitler.iinaplgz
shasum -a 256 IINA-Subtitler.iinaplgz > IINA-Subtitler.iinaplgz.sha256
echo "Built $PWD/IINA-Subtitler.iinaplgz"
