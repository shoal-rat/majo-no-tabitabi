#!/usr/bin/env python3
"""Pack an exported build into a candidate or --preview zip with its licences, version file and SHA-256.

    python3 tools/ci/package.py --platform macos-universal --export builds/export/macos/majo-client.zip \
        --web <web checkout at tools/ci/web.lock> --notices <engine notices.txt> [--out builds/candidates]
    python3 tools/ci/package.py --platform windows-x86_64 --export builds/export/windows \
        --web <web checkout> --notices <engine notices.txt> [--out builds/candidates]

Writes <out>/majo-client-<version>+<commit7>-<platform>.zip and updates <out>/SHA256SUMS. Layout inside the zip:
    majo-client-<version>+<commit7>-<platform>/
        <game, plus the root launcher for --preview packages>
        README.txt  VERSION.txt
        LICENSES/   GODOT-ENGINE.txt (engine licence + third-party notices, from the engine itself)
                    PROJECT-LICENSE.txt (the repository's MIT licence for the project's own code)
                    ASSET-CREDITS.md + asset-manifest.json (the web edition's asset credits and per-file licences)
                    fonts/OFL-*.txt (the bundled fonts' SIL Open Font Licence texts)
The zip is reproducible: entries sorted, timestamps = the commit time, unix modes kept, UTF-8 names.
The game's .pck must carry the painted map (assets/map/map.json and every tile it lists, tools/map/bake.sh): the
directory of the pack is read and the packaging fails without it.
"""
import argparse
import hashlib
import io
import json
import os
import re
import struct
import subprocess
import sys
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def git(*args, cwd=ROOT):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def project_version():
    txt = open(os.path.join(ROOT, "project.godot"), encoding="utf-8").read()
    m = re.search(r'^config/version="([^"]+)"', txt, re.M)
    return m.group(1) if m else "0.0.0"


def lock(path, key):
    for line in open(os.path.join(ROOT, path), encoding="utf-8"):
        if line.startswith(key + "="):
            return line.split("=", 1)[1].strip()
    return ""


def game_entries(platform, export):
    """[(relative path, bytes or file path, unix mode)] of the exported game."""
    out = []
    if platform.startswith("macos"):
        with zipfile.ZipFile(export) as z:
            for info in z.infolist():
                if info.is_dir():
                    continue
                name = info.filename
                if not info.flag_bits & 0x800:   # Godot writes UTF-8 names without the UTF-8 flag
                    name = name.encode("cp437").decode("utf-8")
                mode = (info.external_attr >> 16) & 0o777 or (0o755 if "/Contents/MacOS/" in name else 0o644)
                out.append((name, z.read(info), mode))
    else:
        for f in sorted(os.listdir(export)):
            p = os.path.join(export, f)
            if os.path.isfile(p) and not f.startswith("."):
                out.append((f, p, 0o755 if f.endswith((".exe", ".dll")) else 0o644))
    return out


def pck_files(fh):
    """{path: (offset, size)} from a Godot 4 .pck's directory (pack format 2 to 4, directory not encrypted)."""
    magic, fmt, _, _, _, flags, base = struct.unpack("<IIIIIIQ", fh.read(32))
    if magic != 0x43504447 or not 2 <= fmt <= 4 or flags & 1:
        raise ValueError("not a readable Godot 4 pack (format %d, flags %d)" % (fmt, flags))
    fh.seek(struct.unpack("<Q", fh.read(8))[0] if fmt >= 3 else 32 + 64)
    out = {}
    for _ in range(struct.unpack("<I", fh.read(4))[0]):
        path = fh.read(struct.unpack("<I", fh.read(4))[0]).rstrip(b"\0").decode("utf-8")
        ofs, size = struct.unpack("<QQ", fh.read(16))
        fh.read(20)   # md5, flags
        out[path.removeprefix("res://")] = (base + ofs, size)
    return out


def check_map(files):
    """The exported pack carries the painted map: assets/map/map.json and every tile it lists (or their remaps)."""
    pck = [(n, d) for n, d, _ in files if n.endswith(".pck")]
    if len(pck) != 1:
        sys.exit("expected one .pck in the export, found %d" % len(pck))
    name, data = pck[0]
    with (io.BytesIO(data) if isinstance(data, (bytes, bytearray)) else open(data, "rb")) as fh:
        listing = pck_files(fh)
        if "assets/map/map.json" not in listing:
            sys.exit("%s has no assets/map/map.json: bake the painted map (tools/map/bake.sh) before the export" % name)
        ofs, size = listing["assets/map/map.json"]
        fh.seek(ofs)
        m = json.loads(fh.read(size))
    want = [m["file"] % (li, i, j) for li, lv in enumerate(m["levels"]) for j in range(lv["n"]) for i in range(lv["n"])]
    miss = [f for f in want if not {"assets/map/" + f, "assets/map/" + f + ".remap"} & listing.keys()]
    if not want or miss:
        sys.exit("%s lacks %d of the %d map tiles %s" % (name, len(miss), len(want), miss[:3]))
    print("pck %s: %d files; painted map: map.json + %d tiles, levels %s px, baked %s" % (
        os.path.basename(name), len(listing), len(want), "/".join(str(lv["px"]) for lv in m["levels"]), m.get("baked", "?")))


def readme(platform, version, commit, preview=False):
    sign = ("macOS: ad-hoc signed only (no Apple Developer ID, not notarized). Gatekeeper will refuse to open it as a\n"
            "  downloaded app; this candidate is for internal testing on machines whose owners accept that.\n"
            "  macOS：仅 ad-hoc 签名（无 Apple 开发者 ID、未公证），作为下载的应用会被 Gatekeeper 拦下，仅供内部测试。"
            if platform.startswith("macos") else
            "Windows: not code-signed (no Authenticode certificate). SmartScreen will warn before it starts.\n"
            "  Windows：未做代码签名（无 Authenticode 证书），启动前 SmartScreen 会提示。")
    if preview and platform.startswith("macos"):
        sign = ("macOS: ad-hoc signature only, no Developer ID or notarization. Gatekeeper may block this app.\n"
                "  macOS：仅本地签名，未经 Apple 公证。系统可能会拦截，建议此时使用网页试玩。")
    kind = "public preview" if preview else "internal candidate"
    updates = ""
    if preview:
        launch = "Majo.app" if platform.startswith("macos") else "majo-client.exe"
        updates = (f"请完整解压，运行 {launch}。以后继续使用这个入口。\n"
                   "新版本会在游玩时后台下载，下次启动生效。在设置中可关闭自动更新。\n"
                   f"Extract everything and always start {launch}. Updates download while playing,\n"
                   "then take effect on next launch. You can turn them off in Settings.\n")
    return f"""魔女之旅 · 骑帚旅行（客户端版） {version} — {kind} ({commit[:7]})
Wandering Witch fan game, desktop client {version} — {kind}.

非官方、非营利的同人游戏。作品名称、角色设计与故事设定的权利属于相应权利人。
Unofficial, non-profit fan game. The rights to the original work's title, characters and story belong to their owners.

{sign}

{updates}
Saves: the game keeps its save and settings in the Godot user folder for this game
  (macOS ~/Library/Application Support/Godot/app_userdata/<game name>/, Windows %APPDATA%\\Godot\\app_userdata\\<game name>\\).
Licences and credits: LICENSES/. Build details: VERSION.txt.
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--platform", required=True, choices=["macos-universal", "windows-x86_64"])
    ap.add_argument("--export", required=True)
    ap.add_argument("--web", required=True)
    ap.add_argument("--notices", required=True)
    ap.add_argument("--out", default=os.path.join(ROOT, "builds", "candidates"))
    ap.add_argument("--commit", default="", help="the commit the build is from (default: HEAD)")
    ap.add_argument("--launcher", help="desktop launcher executable for public previews")
    ap.add_argument("--preview", action="store_true", help="label this package as a public preview")
    a = ap.parse_args()

    commit = a.commit or git("rev-parse", "HEAD")
    when = git("show", "-s", "--format=%cI", commit)
    ts = tuple(int(x) for x in re.match(r"(\d+)-(\d+)-(\d+)T(\d+):(\d+):(\d+)", when).groups())
    version = project_version()
    web_sha = lock("tools/ci/web.lock", "sha")
    if git("rev-parse", "HEAD", cwd=a.web) != web_sha:
        sys.exit("web checkout %s is not at the pinned %s" % (a.web, web_sha))
    base = "majo-client-%s+%s-%s" % (version, commit[:7], a.platform)

    files = [(n, d, m) for n, d, m in game_entries(a.platform, a.export)]
    if not files:
        sys.exit("nothing exported at " + a.export)
    check_map(files)
    if a.preview:
        if not a.launcher:
            sys.exit("public packages require tools/updater/build.sh")
        sys.path.insert(0, os.path.join(ROOT, "..", "tools", "updater"))
        import bundle
        files = bundle.wrap(files, a.launcher, a.platform.startswith("macos"))
    lic = [
        ("LICENSES/MUSIC.md", os.path.join(ROOT, "docs", "systems", "score.md")),
        ("LICENSES/GODOT-ENGINE.txt", a.notices),
        ("LICENSES/PROJECT-LICENSE.txt", os.path.join(a.web, "LICENSE")),
        ("LICENSES/ASSET-CREDITS.md", os.path.join(a.web, "CREDITS.md")),
        ("LICENSES/asset-manifest.json", os.path.join(a.web, "assets", "manifest.json")),
    ]
    if a.preview:
        goroot = subprocess.check_output(["go", "env", "GOROOT"], text=True).strip()
        # Homebrew keeps the distribution licence one level above its libexec GOROOT.
        go_license = os.path.join(goroot, "LICENSE")
        if not os.path.isfile(go_license) and os.path.basename(goroot) == "libexec":
            go_license = os.path.join(os.path.dirname(goroot), "LICENSE")
        lic.append(("LICENSES/GO.txt", go_license))
    fonts = os.path.join(a.web, "assets", "fonts", "zh-CN")
    for f in sorted(os.listdir(fonts)):
        if f.startswith("OFL"):
            lic.append(("LICENSES/fonts/" + f, os.path.join(fonts, f)))
    for n, p in lic:
        if not os.path.isfile(p):
            sys.exit("missing licence source: " + p)
        files.append((n, p, 0o644))
    signing = ("ad-hoc (Godot built-in codesign); no Developer ID, not notarized" if a.platform.startswith("macos")
               else "unsigned (no Authenticode certificate)")
    tpl_key = "templates_macos_zip_sha256" if a.platform.startswith("macos") else "templates_windows_release_x86_64_exe_sha256"
    version_txt = "\n".join([
        "name: 魔女之旅 · 骑帚旅行 (desktop client)",
        "version: " + version,
        "kind: public preview" if a.preview else "kind: internal candidate (not a public release)",
        "platform: " + a.platform,
        "commit: " + commit,
        "commit_time: " + when,
        "desktop_build: " + (bundle.BUILD if a.preview else "none"),
        "web_source: github.com/shoal-rat/majo-no-tabitabi @ " + web_sha,
        "engine: Godot %s, official export template (%s sha256 %s)" % (
            lock("tools/ci/godot.lock", "tag"), "macos.zip" if a.platform.startswith("macos") else "windows_release_x86_64.exe",
            lock("tools/ci/godot.lock", tpl_key)),
        "signing: " + signing,
        "",
    ])
    files.append(("README.txt", readme(a.platform, version, commit, a.preview).encode("utf-8"), 0o644))
    files.append(("VERSION.txt", version_txt.encode("utf-8"), 0o644))

    os.makedirs(a.out, exist_ok=True)
    dest = os.path.join(a.out, base + ".zip")
    tmp = dest + ".part"
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for name, data, mode in sorted(files, key=lambda f: f[0]):
            info = zipfile.ZipInfo(base + "/" + name, date_time=ts)
            info.create_system = 3
            info.external_attr = (0o100000 | mode) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            if isinstance(data, (bytes, bytearray)):
                z.writestr(info, data)
            else:
                with open(data, "rb") as src, z.open(info, "w", force_zip64=True) as dst:
                    while True:
                        chunk = src.read(1 << 20)
                        if not chunk:
                            break
                        dst.write(chunk)
    os.replace(tmp, dest)
    h = hashlib.sha256()
    with open(dest, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    digest = h.hexdigest()
    sums = os.path.join(a.out, "SHA256SUMS")
    rows = {}
    if os.path.isfile(sums):
        for line in open(sums, encoding="utf-8"):
            parts = line.strip().split("  ", 1)
            if len(parts) == 2:
                rows[parts[1]] = parts[0]
    rows[os.path.basename(dest)] = digest
    with open(sums, "w", encoding="utf-8") as fh:
        for name in sorted(rows):
            fh.write("%s  %s\n" % (rows[name], name))
    print("%s  %s (%.1f MiB, %d entries)" % (digest, os.path.basename(dest), os.path.getsize(dest) / 1048576, len(files)))


if __name__ == "__main__":
    main()
