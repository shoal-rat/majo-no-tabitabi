#!/bin/bash
# Off-screen frame-cost runs (docs/systems/look.md "Frame cost"): tools/perf/run.sh <out.jsonl> <tier> [probe args …]
# One probe run (tools/perf/probe.gd) at 1920x1080 on one tier, through tools/godot.sh's agent bundle (1x1 window parked
# off the screen, never frontmost). While it runs, ioreg is sampled every half second into <out>.gpu.tsv (unix time,
# the whole GPU's "Device Utilization %", the probe process's own accumulated GPU time in ns from its
# AGXDeviceUserClient "AppUsage"); report.py joins the samples to each measure's window. Before a batch:
# `pgrep -fl "godot|Godot|chrome-headless"` should show nothing that is not yours. App Nap is off for the agent bundle's
# own domain (defaults write local.majo.godot-capture NSAppSleepDisabled -bool YES); without it the background process
# can be slowed down.
cd "$(dirname "$0")/../.." || exit 1
OUT="$1"; TIER="$2"; shift 2
[ -n "$OUT" ] && [ -n "$TIER" ] || { echo "usage: tools/perf/run.sh <out.jsonl> <low|med|high|ultra> [--perf-views=… --perf-parts=…]"; exit 2; }
mkdir -p "$(dirname "$OUT")"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
python3 -u -c '
import re, subprocess, time
pid = None
while True:
	t = time.time()
	o = subprocess.run(["ioreg", "-r", "-d", "1", "-w", "0", "-c", "IOAccelerator"], capture_output=True, text=True).stdout
	m = re.search(r"\"Device Utilization %\"=(\d+)", o)
	a = subprocess.run(["ioreg", "-r", "-l", "-w", "0", "-c", "AGXDeviceUserClient"], capture_output=True, text=True).stdout
	ns = {}
	for blk in a.split("+-o ")[1:]:
		c = re.search(r"\"IOUserClientCreator\" = \"pid (\d+), godot", blk)
		if c:
			k = int(c.group(1))
			ns[k] = ns.get(k, 0) + sum(int(x) for x in re.findall(r"\"accumulatedGPUTime\"=(\d+)", blk))
	if pid is None:
		for k in ns:
			cmd = subprocess.run(["ps", "-o", "command=", "-p", str(k)], capture_output=True, text=True).stdout
			if "perf/probe.gd" in cmd:
				pid = k
	print("%.3f\t%s\t%d" % (t, m.group(1) if m else "-1", ns.get(pid, -1)), flush=True)
	time.sleep(0.5)
' >> "${OUT_ABS%.jsonl}.gpu.tsv" &
SAMPLER=$!
trap 'kill $SAMPLER 2>/dev/null' EXIT
"${GODOT:-tools/godot.sh}" --path . --resolution 1x1 --position -30000,-30000 -s res://tools/perf/probe.gd -- \
	--offscreen --size=1920x1080 --nosave --quality="$TIER" --perf-out="$OUT_ABS" "$@" 2>&1 | grep -E '^\[perf\]|SCRIPT ERROR|probe.gd'
