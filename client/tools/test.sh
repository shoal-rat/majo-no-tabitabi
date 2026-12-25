#!/bin/bash
# Run the headless tests: tools/test.sh [--only=name,name…] [other options of tests/runner.gd]
# A fixed 60 frames a second of game time, however fast or slow the machine is: a test that waits frames waits the same time
# everywhere. A run that never says "tests:" has not run at all (Godot exits with 0 even when a script does not load).
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-$(dirname "$0")/godot.sh}"
"$GODOT" --headless --path . --import >/dev/null 2>&1   # first run: import assets
mkdir -p .tmp/tests
log=".tmp/tests/run_$$.log"
"$GODOT" --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- "$@" 2>&1 | tee "$log"
code=${PIPESTATUS[0]}
if ! grep -q "^tests: " "$log"; then
  echo "FAIL the run ended without a result" >&2
  code=1
fi
rm -f "$log"
exit "$code"
