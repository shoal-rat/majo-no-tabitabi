# Android client preview

The Android export uses the same Godot project, scenes, Jolt simulation, quests, music, game saves and generated assets as the other clients. It builds a self-contained ARM64 APK for direct download from GitHub Releases. Its separate package name is `io.github.shoalrat.majo.preview`. The package requests vibration only. It has no network updater, account or cross-device storage.

## Running and testing

Use a 64-bit ARM Android device with OpenGL ES 3 support. The current template declares Android 7.0 (API 24) as its minimum and targets API 36. The minimum is an installation constraint. Large scenes still need a capable phone. Test frame pacing, thermals, touch latency, screen cutouts and vibration on physical devices before wider distribution.

Run from `client/` with the shared assets and the pinned Godot version.

```sh
tools/godot.sh --headless --path . --import
tools/godot.sh --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- --nosave --android-preview --only=test_touch
tools/test.sh --nosave --only=test_ui
tools/test.sh --nosave --only=test_onboarding
tools/test.sh --nosave --only=test_smoke
```

`--android-preview` exercises the mobile budget and UI on a development host. Touch tests send actual Godot screen events. Only Android receives OS Back, haptics, the frame cap and the app pause notifications. Match the APK renderer in a host capture with `--rendering-method gl_compatibility` and follow the off-screen capture instructions in `AGENTS.md`.

## Input and lifecycle

- `systems/save/handheld.gd` selects the profile after reading settings and before world creation. Android-only project overrides keep the app in landscape and disable automatic touch-to-mouse translation.
- `ui/screens/touch.gd` owns each pointer by index. Left-side drags use a floating analog stick with a 9% dead zone. Right-side drags and drags on attack or cast control the camera. A short jump lasts at least 180 ms. Tapping sprint latches it. Flight replaces dodge with descent. New skills appear as they unlock.
- Tap the spell switch to cycle. Hold for 260 ms for the wheel, then tap a slot, or flick and release. A held skip only works for skippable scenes. The journal lesson counts 180 units of camera movement.
- Modals get one UI pointer. Pinching the map cancels the pending pin and zooms at the midpoint. Back dismisses the wheel or current panel and opens pause during play. Leaving the app releases held actions and pauses active play. Backgrounding during gameplay or the pause menu invokes the existing save path. Dialogue and cutscenes keep the normal safe checkpoint rules.
- The compatibility profile caps only the 3D view at 720, 900 or 1080 lines with an aspect-aware width limit. Text and controls use the window resolution. Tier changes apply on the next load. On Android the default is low at a 30 FPS limit. The optional 60 FPS limit changes live. The picture panel reports the active 3D viewport and keeps the restart reminder until the selected tier is live. Dynamic resolution is enabled by default. Turning it off restores the active ceiling immediately. Android preserves measured scale over surface changes, with a minimum of two thirds of the ceiling and at least 480 lines when available. Browser pixel budgets are independent. The simulation stays at 60 physics ticks. Full-screen menus reuse the last 3D frame. Phones keep at most twelve high-detail map tiles because the shared BC1 tiles expand on GLES.

- Low shares one 1024 px, 46 m directional shadow view with touch WebGL. It
  retains the regular high-detail terrain over every 160 m collider tile
  and closer, and reduces subdivisions at 168, 336, 672 and 1344 m. Distant
  grouped trees switch to the same canopy mesh with a 104 m floor plus
  the group's radius. Meadow flowers keep their seeds, petal count, central
  discs, magic response and placement. A near petal uses three triangles
  instead of seven. Other tiers and keyboard/mouse WebGL retain their rules.

On device the tier size is the upper limit. The shared scene scaler measures wall time during
play and dialogue. It tries smaller render targets under sustained load and restores the original
pixel budget if two reductions produce no measurable benefit. A change to the frame cap restarts
the measurement. The desktop preview exercises the same logic. Offscreen render probes keep a
fixed pixel count, so their geometry or image comparisons are repeatable. `test_touch` feeds
the actual preview viewport a synthetic time series, independent of host render speed. These tests do
not measure a phone's performance or prove an APK boots on a particular model.

## Reporting startup failures

Distinguish a missing download, package installer refusal, a closed app and a
stalled first scene. For an app failure record the device, Android version,
preview version and last visible step. Preserve app data and saves. The stock
template launches through the exported `com.godot.game.GodotAppLauncher`
alias. Its `GodotApp` target is private. A missing export on the target alone
is expected. Check both the launcher filter on the alias and the native
libraries' alignment for the device. Package metadata alone does not confirm
that a particular phone can install, run or sustain a frame rate.

Interactive startup first paints the loading artwork while registering systems.
It can accept a choice on the title while the world is loading. A second tap
on that same choice is ignored. The title confirms the selected journey while
showing the current scene stage. Entering settings cancels a queued choice.
Android and Web keep the title and a drawing notice visible until the selected
scene has rendered its first frame. This avoids preparing the exterior view
before restoring a saved room. If a stage is unchanged for 45 seconds the
display alternates between the stage and recovery advice while frames still
advance. A blocked rendering thread cannot animate this notice.

For a report of a package with no signature, verify the downloaded bytes against
the release checksum and use `apksigner verify --verbose` from Android Build Tools.
A JAR signature check alone cannot verify APK v2 or v3. Check launch and scene
entry separately. For graphics reports record the active 3D size in Settings,
tier, dynamic resolution state and orientation after the title has loaded.

The Godot 4.7 non-Gradle template encodes the optional Vulkan features' boolean
and version as strings. Older `aapt dump badging` fails on this manifest and
`aapt2` can list both features as mandatory. Before signing, the build uses
`manifest_features.py` and the system `zip` command to restore the boolean and
integer types. It preserves the declared values, OpenGL ES requirement, and
permissions. The signed output must pass both readers when available.
This is a package metadata check. Use `apksigner` separately for signatures.

## Building the preview on macOS

1. Prepare the normal shared client assets, including the map bake, world, imported resources, and generated data. Install the official Godot 4.7.2 Android release template alongside the other export templates. Use JDK 21, Python 3, OpenSSL, Android platform-tools and build-tools 36.0.0.
2. Set `ANDROID_HOME` if the SDK is outside the standard macOS location or the local preview cache. `JAVA_HOME` and `ANDROID_BUILD_TOOLS` override detection. Run `bash tools/android/build.sh`. It uses an isolated temporary editor profile, verifies required assets, restores the template's themed icon alias, aligns for 16 KiB pages, signs, and checks the launcher, ABI and permissions.
3. Install `builds/export/android/majo-preview-arm64.apk` on a test phone. Check first boot, the controls page, a new journey, movement, focus loss, Back, map pinching, and continuing the previous position after an in-place install. Use `adb -s SERIAL install -r builds/export/android/majo-preview-arm64.apk` when testing with an explicitly selected device.

The first build creates the preview identity under `$HOME/.local/share/majo-android/preview` unless `MAJO_ANDROID_PREVIEW_KEYS` points elsewhere. Preserve and back up that directory securely. Never commit or distribute the private key or password. Android requires the same package and signing identity to upgrade without uninstalling. Increase the Android version code and version name in the preset for each distributed update. Store signing is a separate decision.

## Direct downloads

Publish the signed build as `majo-android-arm64.apk` and provide `majo-android-arm64.apk.sha256` alongside it. Run `shasum -a 256 majo-android-arm64.apk > majo-android-arm64.apk.sha256` in the staging directory. Record the tag, version name, byte count and hash in `site/android.json`. This file is independent of the signed desktop update feed. From the repository root, `node tools/entry.mjs android PATH_TO_APK` checks the local package. Pages checks both GitHub assets against the pinned metadata when publishing the matching release. Verify an in-place upgrade and a saved journey before announcing a new build.
