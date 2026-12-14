#!/bin/bash
# Godot embeds and signs this universal helper during a macOS export.
set -euo pipefail
cd "$(dirname "$0")/../.."
out=.godot/handcast
mkdir -p "$out"
for arch in arm64 x86_64; do
  xcrun swiftc -O -target "$arch-apple-macos11.0" tools/handcast/main.swift -o "$out/$arch"
done
xcrun lipo -create "$out/arm64" "$out/x86_64" -output "$out/MajoHand"
test "$("$out/MajoHand" --self-test | od -An -tu1 | tr -d '[:space:]')" = 1234
