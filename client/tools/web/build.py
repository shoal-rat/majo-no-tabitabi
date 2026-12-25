#!/usr/bin/env python3
"""Ship the same Godot project as a static website. No game logic or asset conversion here."""
import argparse
import gzip
import hashlib
from html import escape
import json
import mmap
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MIB = 1024 * 1024
# Seek a content boundary after each MiB. An earlier edit should not invalidate the entire
# rest of a 600-MiB pack. No dependency on the PCK directory format or on scene names.
CUT = re.compile(rb"\x93\x4e[\x00-\x0f]")


def blocks(source):
    if not isinstance(source, (bytes, bytearray, mmap.mmap)):
        with Path(source).open("rb") as fh, mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ) as src:
            yield from blocks(src)
        return
    p = 0
    while p < len(source):
        end = min(len(source), p + 4 * MIB)
        match = CUT.search(source, p + MIB, end)
        if match:
            end = match.end()
        yield source[p:end]
        p = end


def split(path, folder):
    rows = []
    digest = hashlib.sha256()
    folder.mkdir(parents=True, exist_ok=True)
    for block in blocks(path):
        digest.update(block)
        gz = gzip.compress(block, compresslevel=5, mtime=0)
        encoded = gz if len(gz) < len(block) * 0.99 else block
        key = hashlib.sha256(encoded).hexdigest()
        dest = folder / (key + ".bin")
        if not dest.is_file() or hashlib.sha256(dest.read_bytes()).hexdigest() != key:
            dest.write_bytes(encoded)
        rows.append([key, len(encoded), len(block)])
    size = sum(r[2] for r in rows)
    transfer = sum(r[1] for r in rows)
    print(f"{path.name}: {size/MIB:.2f} MiB -> {transfer/MIB:.2f} MiB, {len(rows)} chunks", flush=True)
    return dict(bytes=size, sha256=digest.hexdigest(), parts=rows)


def licences(out, web, notices):
    folder = out / "licenses"
    folder.mkdir(exist_ok=True)
    for source, name in [(web / "CREDITS.md", "assets.md"), (web / "LICENSE", "project.txt"),
                         (web / "assets/manifest.json", "assets.json"), (notices, "engine.txt")]:
        shutil.copyfile(source, folder / name)
    for font in (ROOT / "assets/web/fonts/zh-CN").glob("OFL*.txt"):
        shutil.copyfile(font, folder / font.name)
    shutil.copyfile(ROOT / "docs/systems/score.md", folder / "score.md")


def loading_style(web, out):
    # This asset belongs to the browser shell, outside the engine and game packs.
    art = (web / "docs/images/city-bank.webp").read_bytes()
    version = hashlib.sha256(art).hexdigest()[:16]
    css = (HERE / "shell.css").read_text()
    (out / "journey.webp").write_bytes(art)
    return css.replace("@@JOURNEY@@", "journey.webp?v=" + version)


def restyle(web, out):
    """Apply the current shell to an unpacked, verified Pages release."""
    index = out / "index.html"
    html = index.read_text()
    head, start, rest = html.partition("<style>")
    old, end, tail = rest.partition("</style>")
    if not start or not end or "#arrival{" not in old or '<main id="arrival">' not in tail:
        raise ValueError("Expected the inline loading style in the released game")
    index.write_text(head + start + loading_style(web, out) + end + tail)


def publish(raw, out, web):
    out.mkdir(parents=True, exist_ok=True)
    if out.is_relative_to(ROOT / "builds"):
        (ROOT / "builds/.gdignore").touch()
    # Never interpolate instructions or executable strings from project metadata.
    src = (raw / "index.html").read_text()
    config = json.loads(re.search(r"const GODOT_CONFIG = (.+);", src)[1])
    if "const GODOT_THREADS_ENABLED = false;" not in src or config["gdextensionLibs"]:
        raise ValueError("Expected Godot's standard single-threaded Web template")
    runtime = [raw / ("index" + s) for s in (".js", ".audio.worklet.js", ".audio.position.worklet.js")]
    modules = [HERE / s for s in ("line.mjs", "download.mjs", "host.mjs", "hand.mjs", "person.mjs", "launch.mjs", "text.mjs")]
    tag = hashlib.sha256(b"".join(f.read_bytes() for f in runtime + modules)).hexdigest()[:20]
    folder = out / ("engine-" + tag)
    folder.mkdir(exist_ok=True)
    for f in runtime[1:] + modules:
        shutil.copyfile(f, folder / f.name)
    # Keep the official JS unmodified inside a function. Only this instance sees a
    # fetch adapter for its verified WASM. Never patch window.fetch or require a worker.
    (folder / "index.js").write_text("window.bindMajoEngine = function(fetch) {\n" +
                                    runtime[0].read_text() + "\nreturn Engine;\n};\n")
    version = json.loads((web / "package.json").read_text())["version"]
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError("Invalid browser version")
    pack = {"runtime": folder.name, "version": version}
    for ext in ("wasm", "pck"):
        pack[ext] = split(raw / ("index." + ext), out / "pieces")
        assert config["fileSizes"]["index." + ext] == pack[ext]["bytes"]
    licences(out, web, raw / "notices.txt")
    (out / ".nojekyll").touch()
    # Inline the map so caches can never pair the old shell with a new pack manifest.
    html = (HERE / "index.html").read_text().replace("@@STYLE@@", loading_style(web, out))
    text = json.loads((ROOT / "data/gen/locales/zh_CN.json").read_text())
    text.update(json.loads((ROOT / "data/locales_client.json").read_text()))
    html = re.sub(r"@@([a-z][\w.]+)@@", lambda m: escape(text[m[1]]), html)
    keys = {key for f in modules for key in re.findall(r"\bt\('([\w.]+)'", f.read_text())}
    words = {key: text["web." + key] for key in sorted(keys)}
    html = html.replace("@@WORDS@@", json.dumps(words, ensure_ascii=False).replace("<", "\\u003c"))
    html = html.replace("@@BUILD@@", json.dumps(pack, separators=(",", ":")))
    html = html.replace("@@ENGINE@@", folder.name)
    (out / "index.html").write_text(html)
    print("Web root:", out)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", type=Path, default=ROOT / "builds/web")
    ap.add_argument("--web", type=Path, default=os.environ.get("MAJO_WEB", ROOT.parent / "majo-no-tabitabi-public"))
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--raw", type=Path, help="Already exported Godot directory with index.html and notices.txt")
    mode.add_argument("--restyle", action="store_true", help="Refresh the loading style of a verified Web export in --out")
    a = ap.parse_args()
    web = a.web.resolve()
    if not (web / "CREDITS.md").is_file():
        ap.error("Pass --web pointing at the asset source checkout (for license texts).")
    if a.restyle:
        restyle(web, a.out.resolve())
        return
    if a.raw:
        publish(a.raw, a.out.resolve(), web)
        return
    for p in ["data/gen/core.save.json", "assets/web/manifest.json", "assets/world/terrain/height_f32.bin",
              "assets/world/contacts/1_7.bin", "assets/world/flooded/contacts/18_10.bin",
              "assets/map/L0_0_0.res", "assets/score/bgm_title.mp3"]:
        if not (ROOT / p).is_file():
            ap.error(f"Missing {p}. Prepare the client and bake the map first.")
    tmp = ROOT / ".tmp"
    tmp.mkdir(exist_ok=True)
    godot = [os.environ.get("GODOT", str(ROOT / "tools/godot.sh")), "--headless", "--path", str(ROOT)]
    with tempfile.TemporaryDirectory(prefix="web-export-", dir=tmp) as scratch:
        raw = Path(scratch)
        for args in [["--import"], ["-s", "res://tools/ci/notices.gd", "--", "--out=" + str(raw / "notices.txt")],
                     ["--export-release", "Web", str(raw / "index.html")]]:
            proc = subprocess.run(godot + args, cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            if proc.returncode or re.search(r"^(?:SCRIPT |SHADER )?ERROR:", proc.stdout, re.M):
                print(proc.stdout)
                raise SystemExit(proc.returncode or 1)
        publish(raw, a.out.resolve(), web)


if __name__ == "__main__":
    main()
