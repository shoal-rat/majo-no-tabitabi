#!/bin/bash
# Render the game OFF-SCREEN and save frames: tools/shot.sh <name> [frames] [-- extra args …]
# The game renders at --size (default 1920x1080) into its viewport while the OS window is 1x1 px, borderless,
# unfocusable and parked off the screen (core/game.gd _go_offscreen), so nothing appears on the desktop.
# The debug system saves .tmp/shots/<name>.png after <frames> frames and quits. Batch several shots in one run by
# having your system read G.params and call G.sys("debug").capture(name) as often as needed.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-$(dirname "$0")/godot.sh}"
NAME="${1:-shot}"; FRAMES="${2:-60}"; shift 2 2>/dev/null
exec "$GODOT" --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --shot="$NAME" --shot-frames="$FRAMES" "$@"
