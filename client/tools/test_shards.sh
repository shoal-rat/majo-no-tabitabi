#!/bin/bash
# Run the whole headless suite in n processes at once: tools/test_shards.sh [n=4] [extra runner args …]
# Each process takes every n-th test file (tests/runner.gd --shard=i/n) and logs to .tmp/tests/shard_<i>.log. The summary
# lists every failed file and check; the exit code is 1 when a shard failed. Keep n at 4 or less with 16 GB of memory.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-$(dirname "$0")/godot.sh}"
N="${1:-4}"; shift 2>/dev/null
mkdir -p .tmp/tests && rm -f .tmp/tests/shard_*.log
"$GODOT" --headless --path . --import >/dev/null 2>&1
pids=()
for ((i = 0; i < N; i++)); do
  "$GODOT" --headless --path . -s res://tests/runner.gd -- --shard="$i/$N" "$@" > ".tmp/tests/shard_$i.log" 2>&1 &
  pids+=($!)
done
bad=0
for p in "${pids[@]}"; do wait "$p" || bad=1; done
grep -hE "^FAIL |FAILED:|^tests:|SCRIPT ERROR" .tmp/tests/shard_*.log
exit $bad
