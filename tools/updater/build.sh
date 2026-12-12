#!/bin/bash
# Package both Godot exports on the release Mac. No signing key is needed to build.
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ $# != 2 ]]; then echo 'usage: tools/updater/build.sh <scratch> <pinned-web-checkout>' >&2;exit 1;fi
tmp="$(cd "$1" && pwd)"
web="$(cd "$2" && pwd)"
mkdir -p "$tmp/release" "$tmp/packages"
(
  cd tools/updater
  export CGO_ENABLED=0
  GOOS=windows GOARCH=amd64 go build -trimpath -buildvcs=false -ldflags="-s -w -H windowsgui" -o "$tmp/win-launch.exe" .
  for a in amd64 arm64; do
    GOOS=darwin GOARCH="$a" go build -trimpath -buildvcs=false -ldflags="-s -w" -o "$tmp/mac-$a" .
  done
  lipo -create "$tmp/mac-amd64" "$tmp/mac-arm64" -output "$tmp/Majo"
)
pack() {
  python3 client/tools/ci/package.py --preview --platform "$1" --export "$2" --launcher "$3" \
    --web "$web" --notices "$tmp/notices.txt" --out "$tmp/packages"
  local short
  short=$(git rev-parse HEAD | cut -c1-7)
  local archive=("$tmp/packages"/majo-client-*+"$short"-"$1".zip)
  test "${#archive[@]}" = 1
  mv "${archive[0]}" "$tmp/release/majo-$4.zip"
}
pack macos-universal "$tmp/mac/majo-client.zip" "$tmp/Majo" macos
pack windows-x86_64 "$tmp/win" "$tmp/win-launch.exe" windows
