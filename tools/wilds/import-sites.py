#!/usr/bin/env python3
"""Turn the output of tools/wilds/export-sites.js (web tools/play.mjs stdout) into data/wilds_sites.json.

   python3 tools/wilds/import-sites.py <play output .txt> [data/wilds_sites.json]

The JSON keeps one record per line so diffs stay readable."""
import json
import sys

src = sys.argv[1]
dst = sys.argv[2] if len(sys.argv) > 2 else "data/wilds_sites.json"
text = open(src, encoding="utf-8").read()
start = text.index("result: ") + len("result: ")
end = text.index("\nscreenshots:", start) if "\nscreenshots:" in text[start:] else len(text)
d = json.loads(text[start:end])
d["note"] = ("Where the web edition (2.1.0) placed the open country's stray stars, cairns and landmark puzzles: the "
             "placement records of src/data/wilds.js resolved in the running web build by tools/wilds/export-sites.js. "
             "sites: landmark site rotation (rad). Regenerate with tools/wilds/import-sites.py.")
lines = ["{"]
keys = ["note", "sites", "stars", "cairns", "puzzles"]
for i, k in enumerate(keys):
    v = d[k]
    comma = "," if i < len(keys) - 1 else ""
    if isinstance(v, list):
        lines.append(f' "{k}": [')
        for j, r in enumerate(v):
            lines.append("  " + json.dumps(r, ensure_ascii=False, separators=(",", ":")) + ("," if j < len(v) - 1 else ""))
        lines.append(" ]" + comma)
    else:
        lines.append(f' "{k}": ' + json.dumps(v, ensure_ascii=False, separators=(",", ":")) + comma)
lines.append("}")
open(dst, "w", encoding="utf-8").write("\n".join(lines) + "\n")
print(dst, len(d["stars"]), "stars", len(d["puzzles"]), "puzzles", len(d["cairns"]), "cairns")
