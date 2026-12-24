#!/usr/bin/env python3
"""Summarise tools/perf/probe.gd records: tools/perf/report.py <file.jsonl> … [--by=tag,tier,view,off] [--md]
    [--pairs] [--parts] [--growth=old,new]

--pairs: what each part costs, from runs with --perf-pairs: the frame with it and without it, the median of the differences
and their p10 .. p90 (ms), the share of the frame; median over runs. The numbers to go by.
--parts: the same from plain runs (--perf-parts alone): per measure with a part off, the full measure taken just before it in
the same run minus the part-off measure (GPU ms, its % of the full frame, primitives and draws saved); median over runs.
--growth=old,new: per tier and view, new / old GPU time - 1 (%) of runs paired by their repeat number (files named
…_<tag>_<tier>_<repeat>.jsonl, the two builds run back to back), median over the pairs; then the mean per tier.

Groups the measures (one JSON object per line) and prints, per group: the GPU frame time (median over runs of each
measure's burst median, ms) with its spread over runs (max - min, % of the median), the wall frame time, the main
thread's CPU time (process without the draw + one physics step), draws, primitives (M) and video memory (MB). Where a <file>.gpu.tsv of ioreg samples
sits next to a file, `util` is the GPU's mean busy share over the measure's window (whole GPU: 100 % while another
process renders means the numbers are loaded)."""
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
                    samples.append((float(a[0]), float(a[1])))
        for line in open(p):
            line = line.strip()
            if not line:
                continue
            r = json.loads(line)
            if "pair" not in r:
                u = [v for t, v in samples if r["t0"] <= t <= r["t1"] and v >= 0]
                r["util"] = statistics.mean(u) if u else None
            r["file"] = os.path.basename(p)
            rows.append(r)
    return rows


def gpu(r):
    return r["gpu_ms"]["med"]


def pairs(rows, md):
    groups = {}
    for r in rows:
        groups.setdefault((r["tag"], r["tier"], r["view"], r["pair"]), []).append(r)
    order = {"low": 0, "med": 1, "high": 2, "ultra": 3}
    head = ["tag", "tier", "view", "part", "n", "with ms", "without ms", "costs ms", "p10..p90", "% of frame"]
    print(("| " + " | ".join(head) + " |\n|" + "---|" * len(head)) if md else "\t".join(head))
    for k in sorted(groups, key=lambda k: (k[0], order.get(k[1], 9), k[2], k[3])):
        g = groups[k]
        m = lambda a, b: statistics.median(r[a][b] for r in g)
        cells = list(k) + [str(len(g)), "%.1f" % m("with", "med"), "%.1f" % m("without", "med"), "%.2f" % m("cost", "med"),
            "%.2f..%.2f" % (m("cost", "p10"), m("cost", "p90")),
            "%.0f" % statistics.median(r["cost"]["med"] / r["with"]["med"] * 100.0 for r in g)]
        print(("| " + " | ".join(cells) + " |") if md else "\t".join(cells))


def parts(rows, md):
    groups = {}
    prev = {}
    for r in rows:
        k = (r["file"], r["view"])
        if r["off"] == "":
            prev[k] = r
            continue
        f = prev.get(k)
        if f is None:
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
        if r.get("off"):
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
    rows = load(args)
    if "--pairs" in sys.argv:
        pairs([r for r in rows if "pair" in r], md)
        return
    rows = [r for r in rows if "pair" not in r]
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
    head = by + ["n", "gpu ms", "spread %", "wall ms", "cpu ms", "draws", "prims M", "vram MB", "util %"]
    if md:
        print("| " + " | ".join(head) + " |")
        print("|" + "---|" * len(head))
    else:
        print("\t".join(head))
    for k in keys:
        g = groups[k]
        ms = [gpu(r) for r in g]
        med = statistics.median(ms)
        spread = (max(ms) - min(ms)) / med * 100.0 if med > 0 else 0.0
        util = [r["util"] for r in g if r["util"] is not None]
        cells = list(k) + [
            str(len(g)), "%.1f" % med, "%.0f" % spread,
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
