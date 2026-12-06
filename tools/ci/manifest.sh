#!/bin/bash
# SHA-256 of every generated file (data/gen, assets/world; Godot's .import files left out), sorted by path, then one
# aggregate line: the hash of that list. Two builds from the same web commit and tools should print the same lines.
#   tools/ci/manifest.sh > generated.sha256
set -euo pipefail
cd "$(dirname "$0")/../.."
sum() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
list=$(find data/gen assets/world -type f ! -name '*.import' ! -name '.DS_Store' ! -name 'bake-summary.json' | LC_ALL=C sort)
# shellcheck disable=SC2086
lines=$(printf '%s\n' $list | while read -r f; do sum "$f"; done)
printf '%s\n' "$lines"
printf '%s\n' "$lines" | sum | cut -d' ' -f1
