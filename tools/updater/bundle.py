"""Assemble desktop-only launchers. Public packages retain the original Godot game as a child."""
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
BUILD = (ROOT / "tools/updater/build.txt").read_text().strip()


def wrap(files, launcher, mac):
    if not mac:
        if not {"majo-client.exe", "majo-client.pck"} <= {name for name, _, _ in files}:
            raise ValueError("missing Windows game")
        return [("majo-client.exe", launcher, 0o755)] + [
            ("game/" + name, data, mode) for name, data, mode in files]
    # Sign the small outer agent after placing the original signed app inside.
    # Keeping a complete inner bundle preserves its Godot pack name and Dock icon.
    with tempfile.TemporaryDirectory() as temp:
        outer = Path(temp) / "Majo.app"
        contents = outer / "Contents"
        inner = contents / "Helpers/Journey.app"
        for name, data, mode in files:
            app, rel = name.split("/", 1)
            if not app.endswith(".app") or not rel.startswith("Contents/") or ".." in Path(rel).parts:
                raise ValueError(name)
            dest = inner / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)
            dest.chmod(mode)
        binary = contents / "MacOS/Majo"
        binary.parent.mkdir()
        shutil.copyfile(launcher, binary)
        binary.chmod(0o755)
        icon = contents / "Resources/icon.icns"
        icon.parent.mkdir()
        shutil.copyfile(inner / "Contents/Resources/icon.icns", icon)
        original = plistlib.loads((inner / "Contents/Info.plist").read_bytes())
        info = dict(CFBundleName=original["CFBundleName"], CFBundleDisplayName=original["CFBundleName"],
                    CFBundleExecutable="Majo", CFBundlePackageType="APPL", CFBundleIconFile="icon.icns",
                    CFBundleIdentifier="io.github.shoal-rat.majo-launcher", CFBundleVersion=BUILD,
                    CFBundleShortVersionString=original["CFBundleShortVersionString"], LSUIElement=True)
        # macOS can attribute a nested game helper's consent prompt to the outer launcher.
        if "NSCameraUsageDescription" in original:
            info["NSCameraUsageDescription"] = original["NSCameraUsageDescription"]
        (contents / "Info.plist").write_bytes(plistlib.dumps(info))
        subprocess.run(["codesign", "--verify", "--strict", inner], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", "--timestamp=none", outer], check=True)
        subprocess.run(["codesign", "--verify", "--deep", "--strict", outer], check=True)
        return [(str(p.relative_to(temp)), p.read_bytes(), p.stat().st_mode & 0o777)
                for p in outer.rglob("*") if p.is_file()]


def inventory(path, target, commit):
    mac = target == "macos"
    prefix = "Majo.app/Contents/Helpers/" if mac else "game/"
    executable = "Majo.app/Contents/MacOS/Majo" if mac else "majo-client.exe"
    result = {}
    with zipfile.ZipFile(path) as archive:
        paths = archive.namelist()
        base = paths[0].split("/")[0] + "/"
        version = archive.read(base + "VERSION.txt").decode().splitlines()
        if (base + executable not in paths or len(set(paths)) != len(paths) or
                "commit: " + commit not in version or "desktop_build: " + BUILD not in version or
                "platform: " + ("macos-universal" if mac else "windows-x86_64") not in version):
            raise ValueError("wrong source or desktop build")
        for name in paths:
            if not name.startswith(base + prefix):
                continue
            with archive.open(name) as stream:
                result[name[len(base + prefix):]] = hashlib.file_digest(stream, "sha256").hexdigest()
    if not any(name.endswith(".pck") for name in result) or not any(
            "/Contents/MacOS/" in name if mac else name == "majo-client.exe" for name in result):
        raise ValueError("incomplete game")
    return result


if __name__ == "__main__":
    if len(sys.argv) != 5 or sys.argv[1] != "inventory":
        raise SystemExit("inventory <archive> <platform> <commit>")
    print(json.dumps(inventory(*sys.argv[2:]), sort_keys=True))
