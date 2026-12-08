#!/bin/bash
# probe.sh <prefix> [extra game args]: capture the matched web setups on the client (off-screen, 1280x720, quality high)
# → .tmp/sweep/img/<prefix><setup>.png, log .tmp/sweep/probe_<prefix>.log. Extra args: --probe-only=a,b --probe-variants=pre:spec;pre:spec
cd "$(dirname "$0")/../../.." || exit 1
PRE="$1"; shift
mkdir -p .tmp/sweep/img
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 --position -30000,-30000 \
  -- --offscreen --size=1280x720 --take=res://tools/audit/sweep/probe.gd --take-out=.tmp/sweep/takeout --probe-prefix="$PRE" "$@" \
  > ".tmp/sweep/probe_$PRE.log" 2>&1
grep -E "^\[probe\]|SCRIPT ERROR|ERROR:" ".tmp/sweep/probe_$PRE.log" | head -60
