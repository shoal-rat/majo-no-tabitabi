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
"$out/MajoHand" --self-test | python3 -c 'import sys; d=sys.stdin.buffer.read(); assert len(d)==65 and list(d[:32:8])==[1,2,3,4] and d[32]==9 and d[42]==10 and all(127<=n<=128 for n in d[40:42]) and d[50:52]==bytes([191,64]) and d[52]==138 and d[62:]==bytes([165,101,75])'
