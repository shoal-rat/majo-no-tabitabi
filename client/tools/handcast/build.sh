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
"$out/MajoHand" --self-test | python3 -c 'import sys; d=sys.stdin.buffer.read(); assert len(d)==32 and list(d[::8])==[1,2,3,4]'
