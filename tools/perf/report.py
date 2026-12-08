#!/usr/bin/env python3
"""Summarise tools/perf/probe.gd records: tools/perf/report.py <file.jsonl> … [--by=tag,tier,view,off] [--md] [--parts]
    [--growth=old,new] [--metric=own|burst]

--metric: the GPU number --parts and --growth use: own (default) = gpu_own_ms, the process's own GPU time per frame
(records without it are left out); burst = gpu_ms, the frame's GPU latency (with other processes' share).

--parts: the cost of each part switched off (--perf-parts): per measure with a part off, the full measure taken just
before it in the same run minus the part-off measure (GPU ms, its % of the full frame, primitives and draws saved);
median over runs.
--growth=old,new: per tier and view, new / old GPU time - 1 (%) of runs paired by their repeat number (files named
…_<tag>_<tier>_<repeat>.jsonl, the two builds run back to back), median over the pairs; then the mean per tier.

Groups the measures (one JSON object per line) and prints, per group: the GPU frame time (median over runs of each
measure's burst median, ms) with its spread over runs (max - min, % of the median), the wall frame time, the main
thread's CPU time (process without the draw + one physics step), draws, primitives (M) and video memory (MB). Where a <file>.gpu.tsv of ioreg samples
sits next to a file, `util` is the GPU's mean busy share over the measure's window (whole GPU: 100 % while another
process renders means the numbers are loaded) and `proc ms` the probe process's own GPU time per frame drawn in that
window (ioreg's per-client accumulatedGPUTime; it overlaps other processes' work, so it is not their sum)."""
import json, os, statistics, sys


def load(paths):
    rows = []
    for p in paths:
        samples = []
        tsv = p[:-6] + ".gpu.tsv" if p.endswith(".jsonl") else p + ".gpu.tsv"
        if os.path.exists(tsv):
            for line in open(tsv):
                a = line.split()
                if len(a) >= 2:
                    samples.append((float(a[0]), float(a[1]), float(a[2]) if len(a) > 2 else -1.0))
        for line in open(p):
            line = line.strip()
            if not line:
                continue
            r = json.loads(line)
            u = [v for t, v, _ in samples if r["t0"] <= t <= r["t1"] and v >= 0]
            r["util"] = statistics.mean(u) if u else None
            # the probe's own GPU time over the window (its accumulated ns, interpolated at t0 and t1) per frame drawn
            r["proc_ms"] = None
            ns = [(t, n) for t, _, n in samples if n >= 0]
            a0, a1 = _at(ns, r["t0"]), _at(ns, r["t1"])
            drawn = r.get("draws_per_frame", 0) * r["wall_ms"]["n"]
            if a0 is not None and a1 is not None and drawn > 0:
                r["proc_ms"] = (a1 - a0) / 1e6 / drawn
            r["file"] = os.path.basename(p)
            rows.append(r)
    return rows


def _at(ns, t):
    """accumulated ns at time t, interpolated between the samples around it"""
    for (ta, na), (tb, nb) in zip(ns, ns[1:]):
        if ta <= t <= tb and tb > ta:
            return na + (nb - na) * (t - ta) / (tb - ta)
    return None


METRIC = "own"


def gpu(r):
    """the GPU number of a record by --metric (None when the record lacks it)"""
    if METRIC == "burst":
        return r["gpu_ms"]["med"]
    return r["gpu_own_ms"]["med"] if r.get("gpu_own_ms") else None


def parts(rows, md):
    groups = {}
    prev = {}
    for r in rows:
        k = (r["file"], r["view"])
        if r["off"] == "":
            prev[k] = r
            continue
        f = prev.get(k)
        if f is None or gpu(f) is None or gpu(r) is None:
            continue
        groups.setdefault((r["tag"], r["tier"], r["view"], r["off"]), []).append((
            gpu(f) - gpu(r), gpu(f), f["prims"] - r["prims"], f["draws"] - r["draws"]))
    order = {"low": 0, "med": 1, "high": 2, "ultra": 3}
    head = ["tag", "tier", "view", "part", "n", "gpu ms saved", "% of frame", "range ms", "prims M saved", "draws saved"]
    print(("| " + " | ".join(head) + " |\n|" + "---|" * len(head)) if md else "\t".join(head))
    for k in sorted(groups, key=lambda k: (k[0], order.get(k[1], 9), k[2], k[3])):
        g = groups[k]
        d = [x[0] for x in g]
        cells = list(k) + [str(len(g)), "%.1f" % statistics.median(d),
            "%.0f" % (statistics.median(x[0] / x[1] * 100.0 for x in g)), "%.1f..%.1f" % (min(d), max(d)),
            "%.2f" % (statistics.median(x[2] for x in g) / 1e6), "%d" % statistics.median(x[3] for x in g)]
        print(("| " + " | ".join(cells) + " |") if md else "\t".join(cells))


def growth(rows, old, new, md):
    by = {}
    for r in rows:
        if r.get("off") or gpu(r) is None:
            continue
        rep = r["file"].rsplit("_", 1)[-1].split(".")[0]
        by[(r["tag"], r["tier"], r["view"], rep)] = gpu(r)
    out = {}
    for (tag, tier, view, rep), v in by.items():
        if tag == new and (old, tier, view, rep) in by:
            out.setdefault((tier, view), []).append(v / by[(old, tier, view, rep)] - 1.0)
    order = {"low": 0, "med": 1, "high": 2, "ultra": 3}
    head = ["tier", "view", "pairs", "growth %", "range %"]
    print(("| " + " | ".join(head) + " |\n|" + "---|" * len(head)) if md else "\t".join(head))
    tiers = {}
    for k in sorted(out, key=lambda k: (order.get(k[0], 9), k[1])):
        g = out[k]
        m = statistics.median(g)
        tiers.setdefault(k[0], []).append(m)
        cells = [k[0], k[1], str(len(g)), "%+.0f" % (m * 100), "%+.0f..%+.0f" % (min(g) * 100, max(g) * 100)]
        print(("| " + " | ".join(cells) + " |") if md else "\t".join(cells))
    for t in sorted(tiers, key=lambda t: order.get(t, 9)):
        cells = [t, "mean of views", str(len(tiers[t])), "%+.0f" % (statistics.mean(tiers[t]) * 100), ""]
        print(("| " + " | ".join(cells) + " |") if md else "\t".join(cells))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    by = ["tag", "tier", "view", "off"]
    md = False
    for a in sys.argv[1:]:
        if a.startswith("--by="):
            by = a[5:].split(",")
        elif a == "--md":
            md = True
        elif a.startswith("--metric="):
            global METRIC
            METRIC = a[9:]
    rows = load(args)
    for a in sys.argv[1:]:
        if a.startswith("--growth="):
            old, new = a[9:].split(",")
            growth(rows, old, new, md)
            return
    if "--parts" in sys.argv:
        parts(rows, md)
        return
    groups = {}
    for r in rows:
        if by == ["tag", "tier", "view", "off"] and r.get("off"):
            continue   # part-off measures: --parts
        groups.setdefault(tuple(str(r.get(k, "")) for k in by), []).append(r)
    order = {"low": 0, "med": 1, "high": 2, "ultra": 3}
    keys = sorted(groups, key=lambda k: tuple((order.get(x, 9), x) for x in k))
    head = by + ["n", "own ms", "spread %", "gpu ms", "spread %", "proc ms", "wall ms", "cpu ms", "draws", "prims M", "vram MB", "util %"]
    if md:
        print("| " + " | ".join(head) + " |")
        print("|" + "---|" * len(head))
    else:
        print("\t".join(head))
    for k in keys:
        g = groups[k]
        gpu = [r["gpu_ms"]["med"] for r in g]
        med = statistics.median(gpu)
        spread = (max(gpu) - min(gpu)) / med * 100.0 if med > 0 else 0.0
        util = [r["util"] for r in g if r["util"] is not None]
        proc = [r["proc_ms"] for r in g if r["proc_ms"] is not None]
        own = [r["gpu_own_ms"]["med"] for r in g if r.get("gpu_own_ms")]
        om = statistics.median(own) if own else 0.0
        cells = list(k) + [
            str(len(g)), "%.1f" % om if own else "?", "%.0f" % ((max(own) - min(own)) / om * 100.0) if own else "",
            "%.1f" % med, "%.0f" % spread, "%.1f" % statistics.median(proc) if proc else "?",
            "%.1f" % statistics.median(r["wall_ms"]["mean"] for r in g),
            "%.1f" % statistics.median(r.get("cpu_ms", r["main_ms"])["mean"] for r in g),
            "%d" % statistics.median(r["draws"] for r in g),
            "%.1f" % (statistics.median(r["prims"] for r in g) / 1e6),
            "%.0f" % statistics.median(r["vram_mb"] for r in g),
            "%.0f" % statistics.mean(util) if util else "?",
        ]
        print(("| " + " | ".join(cells) + " |") if md else "\t".join(cells))


if __name__ == "__main__":
    main()
