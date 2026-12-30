#!/bin/bash
# Source from build.sh. Fetch just the pinned runtime sources, never the model tree.
revision=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
tiny="$cache/tinyasr-$revision"
if [[ ! -f "$tiny/ready" ]]; then
  git init -q "$tiny"
  if ! git -C "$tiny" remote get-url origin >/dev/null 2>&1; then git -C "$tiny" remote add origin https://github.com/dkaraush/tinyasr.git; fi
  git -C "$tiny" config remote.origin.promisor true
  git -C "$tiny" config remote.origin.partialclonefilter blob:none
  git -C "$tiny" fetch --quiet --depth=1 --filter=blob:none origin "$revision"
  git -C "$tiny" checkout --quiet "$revision" -- Cargo.toml src include LICENSE
  touch "$tiny/ready"
fi
export CARGO_HOME="$cache/cargo"
export RUSTC="$(rustup which --toolchain 1.96.0 rustc)"
for target in aarch64-apple-darwin x86_64-apple-darwin; do
  rustup run 1.96.0 cargo build --manifest-path "$tiny/Cargo.toml" --offline --lib --release --features c-api --target "$target"
done
lipo -create "$tiny"/target/{aarch64,x86_64}-apple-darwin/release/libtinyasr.a -output "$cache/libtinyasr.a"
