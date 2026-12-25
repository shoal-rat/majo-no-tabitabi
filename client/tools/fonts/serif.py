#!/usr/bin/env python3
"""Cut the client's serif, assets/fonts/NotoSerifSC-Client.woff2, out of the complete Noto Serif SC.

    python3 -I tools/fonts/serif.py "NotoSerifSC[wght].ttf"      (needs fonttools and brotli)

In it: every hanzi of GB 2312 (6,763), so new text seldom needs another cut; every character of the game's text (the
converted web text and the client's own files), of the scripts and of the web's subset, so nothing the web can draw is
missing here; printable ASCII. The weight axis (200-900) stays. tests/test_ui.gd fails when a text has a character
that is not in it.

Run tools/ci/prepare.sh --skip-bake first: the web's text and faces it reads are generated files.

The source (25 MB, SIL OFL 1.1, licence text beside the cut) is not in the repository. It is version 2.003, the one the
web's subset was made from (same metrics, same outlines), NotoSerifSC[wght].ttf at
https://github.com/google/fonts/tree/2e61f4355afd22b801791b0df176065082423b87/ofl/notoserifsc
"""
import hashlib
import json
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path

from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/fonts/NotoSerifSC-Client.woff2"
WEB = ROOT / "assets/web/fonts/zh-CN/NotoSerifSC-UI.woff2"
SOURCE = "050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9"   # SHA-256


def strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, (dict, list)):
        for item in value.values() if isinstance(value, dict) else value:
            yield from strings(item)


def wanted():
    chars = {chr(c) for c in range(0x20, 0x7F)} | {chr(c) for c in TTFont(WEB).getBestCmap()}
    for row in range(0xB0, 0xF8):
        for cell in range(0xA1, 0xFF):
            chars.update(bytes((row, cell)).decode("gb2312", "ignore"))
    texts = [ROOT / "data/gen/locales/zh_CN.json", ROOT / "data/locales_client.json"]
    for path in texts + sorted((ROOT / "data/locales_client").glob("*.json")):
        for text in strings(json.loads(path.read_text(encoding="utf-8"))):
            chars.update(text)
    for folder in ("core", "systems", "ui"):
        for path in (ROOT / folder).rglob("*.gd"):
            chars.update(path.read_text(encoding="utf-8"))
    return {c for c in chars if unicodedata.category(c) not in ("Cc", "Cf", "Zl", "Zp")}


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    if not WEB.exists():
        sys.exit(f"{WEB.relative_to(ROOT)} is missing: run tools/ci/prepare.sh --skip-bake")
    if hashlib.sha256(Path(sys.argv[1]).read_bytes()).hexdigest() != SOURCE:
        sys.exit("this is not the source named above: compare metrics and outlines, then change SOURCE")
    chars = wanted()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        listing = Path(folder) / "characters.txt"
        listing.write_text("".join(sorted(chars)), encoding="utf-8")
        subprocess.run([sys.executable, "-I", "-m", "fontTools.subset", sys.argv[1], f"--text-file={listing}",
                        "--flavor=woff2", "--layout-features=kern,liga,locl,palt,halt,vpal,vhal",
                        "--name-IDs=0,1,2,3,4,5,6,7,8,9,10,11,12,13,14", f"--output-file={OUT}"], check=True)
    have = {chr(c) for c in TTFont(OUT).getBestCmap()}
    lack = "".join(sorted(chars - have))
    print(f"{OUT.relative_to(ROOT)}: {OUT.stat().st_size / 1024:.0f} KB, {len(have)} characters"
          + (f"; not in the source: {lack}" if lack else ""))


if __name__ == "__main__":
    main()
