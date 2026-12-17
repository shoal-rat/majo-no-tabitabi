#!/usr/bin/env bash
# Offline preview channel. Never sign these binaries with the desktop updater key.
set -euo pipefail
cd "$(dirname "$0")/../.."
sdk="$HOME/Library/Android/sdk"
if [[ ! -x "$sdk/platform-tools/adb" && -x "$HOME/.local/share/majo-android/sdk/platform-tools/adb" ]]; then
  sdk="$HOME/.local/share/majo-android/sdk"
fi
: "${ANDROID_HOME:=${ANDROID_SDK_ROOT:-$sdk}}"
: "${JAVA_HOME:=$( /usr/libexec/java_home -v 21 )}"
export ANDROID_HOME JAVA_HOME PATH="$JAVA_HOME/bin:$PATH"
bt="$ANDROID_HOME/build-tools/${ANDROID_BUILD_TOOLS:-36.0.0}"
for exe in "$bt/zipalign" "$bt/apksigner" "$bt/aapt2" "$ANDROID_HOME/platform-tools/adb" "$JAVA_HOME/bin/keytool"; do
  if [[ ! -x "$exe" ]]; then printf 'Missing %s\n' "$exe" >&2; exit 1; fi
done
[[ -d assets/web && -d assets/world && -d assets/map && -f data/gen/core.save.json ]] || {
  echo 'Prepare the shared client data, map and world first.' >&2; exit 1;
}
out="$PWD/builds/export/android"
mkdir -p "$out"
work="$(mktemp -d "$out/.export-XXXXXX")"
trap 'rm -rf "$work"' EXIT
# An isolated headless editor uses the normal templates and the requested SDK.
# No changes to the developer's editor settings, projects, ADB server or saves.
profile="$work/home"
settings="$profile/Library/Application Support/Godot"
mkdir -p "$settings" "$profile/.local/share"
tools/godot.sh --headless --version
ln -s "$HOME/.local/share/majo-godot" "$profile/.local/share/majo-godot"
ln -s "$HOME/Library/Application Support/Godot/export_templates" "$settings/export_templates"
printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/java_sdk_path = "%s"\nexport/android/android_sdk_path = "%s"\nexport/android/shutdown_adb_on_exit = false\n' "$JAVA_HOME" "$ANDROID_HOME" >"$settings/editor_settings-4.7.tres"
HOME="$profile" ANDROID_USER_HOME="$profile/.android" ADB_SERVER_SOCKET=tcp:localhost:15288 \
  tools/godot.sh --headless --path . --export-release Android "$work/game.apk"
# Without the Gradle step Godot writes the Vulkan flag and version as
# strings. Older package readers abort. Newer ones report Vulkan as required.
python3 tools/android/manifest_features.py "$work/game.apk" "$work/AndroidManifest.xml"
if [[ -f "$work/AndroidManifest.xml" ]]; then
  zip -qjX "$work/game.apk" "$work/AndroidManifest.xml"
fi
# Godot 4.7 moves themed_icon.xml to icon.xml but leaves both resource
# entries in resources.arsc. Preserve the alias before alignment and signing.
tools/godot.sh --headless --path . -s res://tools/ci/notices.gd -- --out="$work/notices.txt"
python3 - "$work/game.apk" "$work/notices.txt" <<'PY'
from pathlib import Path
import sys, zipfile

with zipfile.ZipFile(sys.argv[1], "a") as package:
    if package.namelist().count("AndroidManifest.xml") != 1:
        sys.exit("Expected a single compiled manifest")
    for path in ("assets/project.binary", "assets/data/locales_client/android.json",
                 "assets/systems/save/handheld.gdc", "assets/ui/screens/touch.gdc"):
        if package.getinfo(path).file_size == 0:
            sys.exit("Empty asset: " + path)
    folder = "res/mipmap-anydpi-v26/"
    alias = folder + "themed_icon.xml"
    if alias not in package.namelist():
        package.writestr(alias, package.read(folder + "icon.xml"))

    # Keep redistribution notices with the offline APK, including sideloaded copies.
    notices = {
        "engine.txt": Path(sys.argv[2]),
        "project.txt": Path("../LICENSE"),
        "assets.md": Path("../CREDITS.md"),
        "assets.json": Path("assets/web/manifest.json"),
        "score.md": Path("docs/systems/score.md"),
    }
    fonts = sorted(Path("assets/web/fonts/zh-CN").glob("OFL*.txt"))
    if not fonts:
        sys.exit("Missing font licences")
    notices.update({f.name: f for f in fonts})
    for name, source in notices.items():
        dest = "assets/licenses/" + name
        if not source.stat().st_size or dest in package.namelist():
            sys.exit("Empty or duplicate notice: " + name)
        package.write(source, dest, compress_type=zipfile.ZIP_DEFLATED)
PY
"$bt/zipalign" -P 16 -f 4 "$work/game.apk" "$work/aligned.apk"

# Keep this machine's preview identity across rebuilds. No secrets in git, arguments or APK.
keys="${MAJO_ANDROID_PREVIEW_KEYS:-$HOME/.local/share/majo-android/preview}"
(
  umask 077
  mkdir -p "$keys"
  if [[ ! -e "$keys/key.p12" && ! -e "$keys/pass" ]]; then
    openssl rand -hex 32 >"$keys/pass"
    keytool -genkeypair -storetype PKCS12 -keystore "$keys/key.p12" -alias preview \
      -dname "CN=Majo Android Local Preview" -validity 10000 -keyalg RSA -keysize 3072 \
      -storepass:file "$keys/pass" -keypass:file "$keys/pass" -noprompt
  fi
  "$bt/apksigner" sign --ks "$keys/key.p12" --ks-key-alias preview --ks-pass "file:$keys/pass" \
    --v4-signing-enabled false --out "$work/signed.apk" "$work/aligned.apk"
)
"$bt/zipalign" -c -P 16 4 "$work/signed.apk"
"$bt/apksigner" verify --verbose --print-certs "$work/signed.apk"
"$bt/aapt2" dump badging "$work/signed.apk" >"$work/manifest.txt"
grep -q "name='io.github.shoalrat.majo.preview'" "$work/manifest.txt"
if grep -Eq "uses-feature: name='android\.hardware\.vulkan\." "$work/manifest.txt"; then
  echo 'Vulkan must remain optional for the GLES preview.' >&2; exit 1
fi
if [[ -x "$bt/aapt" ]]; then "$bt/aapt" dump badging "$work/signed.apk" >/dev/null; fi
grep -q "^native-code: 'arm64-v8a'$" "$work/manifest.txt"
grep -q "^uses-permission: name='android.permission.VIBRATE'" "$work/manifest.txt"
"$bt/aapt2" dump xmltree --file AndroidManifest.xml "$work/signed.apk" >"$work/tree.txt"
grep -q 'android.intent.category.LAUNCHER' "$work/tree.txt"
grep -q 'android.intent.action.MAIN' "$work/tree.txt"
if grep -E '(application-debuggable|uses-permission:)' "$work/manifest.txt" | grep -v 'android.permission.VIBRATE'; then
  echo 'Unexpected permission or debuggable build.' >&2; exit 1
fi
mv "$work/manifest.txt" "$out/manifest.txt"
mv "$work/signed.apk" "$out/majo-preview-arm64.apk"
(cd "$out"; shasum -a 256 majo-preview-arm64.apk)
