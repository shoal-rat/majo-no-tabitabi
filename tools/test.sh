#!/bin/bash
# Run the headless tests: tools/test.sh [--only=name]
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-$(dirname "$0")/godot.sh}"
"$GODOT" --headless --path . --import >/dev/null 2>&1   # first run: import assets
exec "$GODOT" --headless --path . -s res://tests/runner.gd -- "$@"
