#!/bin/bash
# Fetch the pinned official Godot (tools/ci/godot.lock) on a Linux x86_64 CI runner.
#
#   tools/ci/fetch-godot.sh editor    <dir>   the editor: <dir>/Godot_v….zip (kept for the cache) → <dir>/godot
#   tools/ci/fetch-godot.sh templates <dir>   the export templates the candidates need, extracted into <dir>
#
# Every archive is checked against the release's SHA512-SUMS.txt values in godot.lock before it is used; a cached
# editor zip is re-checked on every run, cached template entries are checked against their SHA-256 in godot.lock.
# The template archive is 1.3 GB; only version.txt, macos.zip and windows_release_x86_64.exe are extracted.
set -euo pipefail
cd "$(dirname "$0")/../.."
lock() { sed -n "s/^$1=//p" tools/ci/godot.lock; }
TAG=$(lock tag)
BASE="https://github.com/godotengine/godot/releases/download/$TAG"
what=${1:?editor or templates}
dir=${2:?target dir}
mkdir -p "$dir"
fetch() { # <file> <sha512>
  local f="$dir/$1"
  if [ -f "$f" ] && echo "$2  $f" | sha512sum -c --status; then echo "[godot] $1: cached, SHA-512 ok"; return; fi
  echo "[godot] downloading $BASE/$1"
  curl -fsSL --retry 4 --retry-delay 5 -o "$f.part" "$BASE/$1"
  echo "$2  $f.part" | sha512sum -c --status || { echo "[godot] $1: SHA-512 MISMATCH" >&2; rm -f "$f.part"; exit 1; }
  mv "$f.part" "$f"
  echo "[godot] $1: SHA-512 ok"
}
case "$what" in
  editor)
    zip=$(lock linux_editor)
    fetch "$zip" "$(lock linux_editor_sha512)"
    unzip -o -q "$dir/$zip" -d "$dir/unz"
    mv -f "$dir/unz/"Godot_v*_linux.x86_64 "$dir/godot" && rmdir "$dir/unz"
    chmod +x "$dir/godot"
    "$dir/godot" --headless --version
    ;;
  templates)
    check() { # every needed entry present with its pinned SHA-256
      for f in version.txt macos.zip windows_release_x86_64.exe; do
        key="templates_$(echo "$f" | tr '.' '_')_sha256"
        [ -f "$dir/$f" ] && echo "$(lock "$key")  $dir/$f" | sha256sum -c --status || return 1
      done
    }
    if check; then echo "[godot] templates: cached, SHA-256 ok"; exit 0; fi
    tpz=$(lock templates)
    fetch "$tpz" "$(lock templates_sha512)"
    # shellcheck disable=SC2046
    unzip -o -q -j "$dir/$tpz" $(lock templates_needed) -d "$dir"
    rm -f "$dir/$tpz"
    check || { echo "[godot] extracted templates do not match godot.lock" >&2; exit 1; }
    echo "[godot] templates: SHA-512 (archive) and SHA-256 (entries) ok"
    ;;
  *) echo "usage: $0 editor|templates <dir>" >&2; exit 2 ;;
esac
