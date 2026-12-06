#!/bin/bash
# Run Godot for tests, imports and captures WITHOUT disturbing the maintainer's desktop.
# - Never the /Applications/Godot.app bundle: its crashes (Godot 4.7.2 can abort at exit) pop "quit unexpectedly" dialogs.
# - Headless runs (tests, --import, scripts) use an ad-hoc-signed copy outside any bundle: no window, no dialog.
# - Rendering runs (tools/shot.sh) use the same binary inside a tiny agent bundle (LSUIElement): no Dock icon, it never
#   takes focus, and with `-- --offscreen` the window is 1x1 px off-screen while the game renders at full size.
SRC=/Applications/Godot.app/Contents/MacOS/Godot
DIR="$HOME/.local/share/majo-godot"
CLI="$DIR/godot"
APP="$DIR/GodotCapture.app"
if [ ! -x "$CLI" ] || [ "$SRC" -nt "$CLI" ]; then
  mkdir -p "$DIR" && cp "$SRC" "$CLI" && codesign --force --sign - "$CLI" >/dev/null 2>&1
fi
if [ ! -x "$APP/Contents/MacOS/godot" ] || [ "$CLI" -nt "$APP/Contents/MacOS/godot" ]; then
  mkdir -p "$APP/Contents/MacOS" && cp "$CLI" "$APP/Contents/MacOS/godot"
  cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>godot</string>
<key>CFBundleIdentifier</key><string>local.majo.godot-capture</string>
<key>CFBundleName</key><string>GodotCapture</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
  codesign --force --deep --sign - "$APP" >/dev/null 2>&1
fi
for a in "$@"; do [ "$a" = "--headless" ] && exec "$CLI" "$@"; done
exec "$APP/Contents/MacOS/godot" "$@"
