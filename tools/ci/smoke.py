#!/usr/bin/env python3
"""Launch acceptance of an exported build (docs/systems/ci.md "Launch smoke").

    python3 tools/ci/smoke.py <game binary> <work dir> [--timeout 1200] [--drawn 1] [-- extra engine args]

Runs the binary twice as two separate processes with one fresh save folder (<work dir>/save):
  1. --smoke=new   boot -> title -> new game -> chapter 1 -> save -> quit
  2. --smoke=load  boot -> title -> continue -> the save loads -> compared with run 1
Both runs are headless (the engine's dummy renderer) unless --drawn 1: then the game renders into a 1x1 px off-screen
window (`-- --offscreen`; on the maintainer's Mac only inside an LSUIElement wrapper app, docs/systems/ci.md) and the
first run saves the frame to <work dir>/shot-new.png. Each report (core/smoke.gd) names the renderer it ran.
The binary finds its pack as exported (next to it, or in the macOS bundle's Resources); release templates do not take
--main-pack. Writes <work dir>/summary.json and summary.md, prints the summary, exits 0 only when both runs exit 0 with ok reports.
"""
import json
import os
import platform
import shutil
import subprocess
import sys
import time


def main(argv):
    extra = []
    if "--" in argv:
        i = argv.index("--")
        argv, extra = argv[:i], argv[i + 1:]
    if len(argv) < 2:
        print(__doc__)
        return 2
    binary, work = os.path.abspath(argv[0]), os.path.abspath(argv[1])
    opts = dict(zip(argv[2::2], argv[3::2]))
    timeout = int(opts.get("--timeout", "1200"))
    drawn = opts.get("--drawn", "") not in ("", "0")
    pre = [] if drawn else ["--headless"]
    save = os.path.join(work, "save")
    shutil.rmtree(save, ignore_errors=True)
    os.makedirs(save, exist_ok=True)
    runs = []
    for phase in ("new", "load"):
        log = os.path.join(work, "godot-%s.log" % phase)
        out = os.path.join(work, "stdout-%s.txt" % phase)
        cmd = [binary] + pre + ["--log-file", log] + extra + ["--", "--smoke=" + phase, "--save-dir=" + save]
        if drawn:
            cmd += ["--offscreen"] + (["--smoke-shot=" + os.path.join(work, "shot-new.png")] if phase == "new" else [])
        t0 = time.time()
        with open(out, "w", encoding="utf-8", errors="replace") as fh:
            try:
                code = subprocess.run(cmd, stdout=fh, stderr=subprocess.STDOUT, timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = "timeout"
        secs = round(time.time() - t0, 1)
        rep = read_json(os.path.join(save, "smoke-%s.json" % phase))
        runs.append({"phase": phase, "exit": code, "seconds": secs, "report": rep})
        print("[smoke] %s: exit %s in %.1f s, report ok=%s" % (phase, code, secs, rep.get("ok") if rep else None))
        if code != 0 or not (rep and rep.get("ok")):
            break
    ok = len(runs) == 2 and all(r["exit"] == 0 and r["report"] and r["report"].get("ok") for r in runs)
    summary = {"ok": ok, "host": "%s %s (%s)" % (platform.system(), platform.release(), platform.machine()),
               "binary": os.path.basename(binary), "runs": runs}
    with open(os.path.join(work, "summary.json"), "w", encoding="utf-8") as fh:
        json.dump(summary, fh, ensure_ascii=False, indent=2)
    md = markdown(summary)
    with open(os.path.join(work, "summary.md"), "w", encoding="utf-8") as fh:
        fh.write(md)
    print(md)
    return 0 if ok else 1


def read_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return None


def markdown(s):
    lines = ["### Launch smoke: %s" % ("PASS" if s["ok"] else "FAIL"), "",
             "Host: %s · binary: `%s`" % (s["host"], s["binary"]), ""]
    for r in s["runs"]:
        rep = r["report"] or {}
        env = rep.get("env", {})
        lines.append("**%s** exit %s, %.1f s · engine %s · %s %s · display `%s` · renderer `%s` · exported %s, release %s" % (
            r["phase"], r["exit"], r["seconds"], env.get("engine", "?"), env.get("os", "?"), env.get("arch", "?"),
            env.get("display", "?"), env.get("renderer", "?"), env.get("exported", "?"), env.get("release", "?")))
        lines.append("")
        for c in rep.get("checks", []):
            lines.append("- %s %s" % ("ok" if c.get("ok") else "**FAIL**", c.get("what", "")))
        if not rep:
            lines.append("- **no report** (see godot-%s.log / stdout-%s.txt)" % (r["phase"], r["phase"]))
        lines.append("")
    return "\n".join(lines)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
