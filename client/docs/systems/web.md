# Browser distribution

Desktop and Web export the same Godot game. The shared scene, episode definitions, world, physics, input actions, score and save schema live on the client branch. Put new gameplay there. The public branch owns the site commands and Pages deployment. Its older source tree still supplies reproducible data conversion and world baking through the revision in `tools/ci/web.lock`. A browser build does not package or run the old JavaScript game.

## Build from the client

Use the matching 4.7.2 release templates, including `web_nothreads_release.zip`. Follow the source setup in the [README](../../README.en.md#run-it-from-source) with a separate clean checkout of the pinned data revision. Install Python 3.10 or newer and Node 22.12 or newer. On macOS the builder calls `tools/godot.sh`. On Linux set `GODOT` to the editor binary. From the client root, run the following after `tools/ci/prepare.sh`.

```sh
tools/ci/map-bake.sh
python3 tools/web/build.py --web ../majo-web --out builds/web
python3 -m http.server 8751 --bind 127.0.0.1 --directory builds/web
```

The map bake reuses a complete set. For each publish use a fresh output folder. The Python tool does a headless import, collects licence notices, exports the Web preset into a temporary directory and packages the result. Its optional `--raw` argument reuses an existing export with its own `notices.txt` when only the shell is changing. The site includes the game, font, source-asset, music and engine notices.

From the public checkout, set `MAJO_CLIENT` to this prepared client directory and `MAJO_WEB` to the pinned source directory if separate. `npm run release` invokes the same builder into a staging directory. It checks every chunk, reconstructs the two hashes in order and swaps in the new `dist/` only on success. `npm run verify:web` checks an existing distribution. `npm run serve` serves the last build. Refreshing a page alone does not rebuild the game.

## Hosting and recovery

Use HTTPS or loopback and serve JS modules as JavaScript. The site works under a path prefix. Keep `index.html` revalidatable. The SHA-256 filenames under `pieces/` and versioned JS folder can use long immutable caching. Deploy them before the new index. Serve each binary as opaque bytes without setting Content-Encoding to gzip. A single-threaded template works without cross-origin isolation, custom server code or a service worker.

The exporter cuts content-defined pieces between 1 and 4 MiB with a shorter last piece. Each block uses gzip only if that saves at least one percent. `tools/web/line.mjs` keeps the bytes of a piece when its connection breaks, and the next request asks for the rest with a `Range` header. A server without range support sends the piece again; the loader skips what it has. Only wrong answers use up one of four attempts: a bad length, a foreign `Content-Range`, a digest that does not match. A mismatch discards the piece and starts it from the first byte. Broken or silent connections and 408, 429 and 5xx answers have no limit. Until new bytes arrive, requests start further apart, from one second to 15. Coming back online ends the pause. Other HTTP failures surface immediately or after four attempts.

HTTP/2 carries all pieces over one connection. Long-distance lines drop such connections without closing them, and the speed of each connection is a matter of luck. Chromium keeps requests without credentials on a connection of their own, so the loader has two lanes, `same-origin` and `omit`, and measures their speed every second. The faster lane always gets as many pieces as the concurrency limit allows. The other one carries two more. It costs the good connection nothing, shows when the other has become the better one, and stands in when the first goes silent. Sharing the slots evenly is a trap: pieces pile up on the slow connection and the fast one runs half empty. A piece takes its bytes along to the other lane in four cases: its own lane brought nothing for five seconds, the piece alone got nothing for 20, its last try ended without a byte, or the better lane has room and would be more than twice as fast. Only that last move waits until the piece had a second to show its speed.

Chromium closes a silent connection ten seconds after an unanswered ping, which it only sends along with a new request. WebKit shares one connection for both lanes and gives it up some 13 seconds after a new request on it. That is why the third request without a byte waits for 15 seconds, and later ones for up to 30. The site sets no cookies. Behind a login the lane without credentials is dropped.

The concurrency limit is three on coarse pointers or slow connections, seven over HTTP/2 or HTTP/3, five otherwise. The Cache API holds verified compressed data separately per site path. A reload rechecks and reuses intact pieces. Only a complete load prunes obsolete entries. Storage denial and quota exhaustion degrade to network reads.

The shell reports a missing engine or module immediately on error, or after 45 seconds if the request never settles. It ignores a late response after failure. On touch and data-saving connections the progress timer starts when the player accepts the download. During foreground loading it offers a reload after 120 seconds without new bytes, verification or a changed scene stage. If pieces are waiting for another attempt by then, the load itself carries on: the page names the broken connection and takes the message back with the next byte. Offline it says so at once and hides the reload button, which would only lose the page. A separate 120-second foreground timer catches a stalled engine init during the parallel pack download. Returning from a hidden tab rearms these timers. Scene progress extends the start wait even if the start promise is still pending. A stuck Cache API operation disables use of that store after five seconds for this page. Reloading preserves saved progress and rechecks existing pieces.

The exact first-visit transfer is shown before the download on touch devices. It is about 427 MiB for WebAssembly and the PCK in the current export. The compressed cache is optional. All content must be present before entering the game, and browser memory must also accommodate decompression, the virtual file system and graphics. There is no offline launch guarantee. A low-memory phone may close the tab. The shell waits for a tap on touch or data-saving connections. Test the final distribution on target devices.

## Platform adapter

* `tools/web/` owns the HTML, sizing, cache, progress and browser events. The loader binds the official engine script to a private fetch function for the verified WASM and installs the verified PCK through Godot's file API. It leaves other requests alone. Browser copy comes from the same locale files as the game.
* `systems/save/web.gd` routes touch through existing input and UI actions. A canvas click requests pointer lock. If the browser refuses, trackpad mode uses pointer motion within the canvas. Mouse mode keeps right-drag look. Map and pause release capture. Touch works best in landscape. Menus and conversations remain Godot controls.
* The page lays its own touch buttons over the canvas (`shell.css`, paper with a pen ring like the client's). They keep clear of the compass and the goal slip; `ui/screens/hud.gd` hides the key hints and moves the spell dial aside when `G.quality.web_touch` is set.
* The host reuses the legacy localStorage keys `majo_no_tabitabi_episodes_save_v1` and `majo_no_tabitabi_settings_v1`. Save validation and overwrite prompts stay in the client. Save on page hide is best effort. Retain the same browser profile, scheme, host and port to see a previous web save. The desktop save and other origins remain separate. The stock template and unavailable localStorage use Godot's normal user directory.
* The [scene scaler](sky.md#scene-resolution-on-web-and-android) also checks whether smaller frames help on touch screens. A slow simulation or a fixed refresh rate can otherwise blur the game without making it run faster.
* Coarse-pointer devices on low use the [handheld scene budget](android.md) for shadows, foliage and terrain. This leaves other browser tiers and the desktop low preset alone.
* Web defaults to low unless settings specify an existing tier. WebGL 2 uses Compatibility with a capped pixel area, up to 2x MSAA, no temporal upscaling, volumetric fog, screen-space ambient occlusion, global illumination or planar mirror. The sky, depth reconstruction, character and effects shaders share their visual algorithms across renderers. A few materials and instance attributes use a different representation on WebGL.

## Camera casting

On desktop HTTPS or localhost the player can opt in to camera casting from the settings page.
`tools/web/hand.mjs` requests only video, prefers the front camera and never sends frames to a server.

On each sample, `tools/web/person.mjs` first estimates a player silhouette on the unmirrored
frame (at most 240 × 180 pixels). It measures colour and brightness changes along paths
from the borders. Broad regions near the centre suggest the head and shoulders. Connected
components and motion help retain an arm entering from below, even without a visible face.
The mask is projected into the shoulder crop with a thin margin for rotating fingers.
Long, flat strips such as door trim are filtered at the finer resolution. A hand covering
a strip can still enter the mask as its pixels change. The room remains available to the
exposure estimator. Only foreground pixels can contribute to the two hand proposals.
The matte, motion and trim history are session-local and discarded on stop or size change.
This is a geometric estimate for one player. Nearby people, clutter that touches the arm
and a hand with very little contrast against the wall can still confuse it.

The right shoulder occupies the left side of the raw feed. The mirror retains its square
aiming guide. The recognizer samples at 160 pixels wide and up to 240 pixels high, keeping
the original aspect ratio. The extra rows include the wrist below the guide when a nearby
hand fills the square. A change in camera dimensions restarts calibration.
The first 1.45 seconds establish exposure and background. A second, spatial proposal can recognize
a hand that was already up when capture began. A hand that leaves reveals the new background, so
a negative imprint cannot act as the release gesture. A sustained illumination change across most
of the view triggers recalibration.

The motion mask compensates for brightness drift measured at the border, following the general
[OpenCV background subtraction](https://docs.opencv.org/4.x/d1/dc5/tutorial_background_subtraction.html)
approach. A separate colour mask uses local chroma relative to the surrounding view to separate
the hand from neutral sleeves and shadows. If bright amber surfaces cover over 3% of the samples,
compare red and yellow contrast more strictly until that fraction falls below 1.2%. This prevents
a warm vertical background strip from extending an index above a closed hand. Motion by itself
cannot replace an unresolved colour track. A 3 × 3 majority pass and exterior flood fill remove
interior noise while preserving open gaps. Border clutter is excluded per component. Prefer the
candidate near the previous palm, or near the centre for acquisition. The ordinary tracking
timeout is 250 ms. During a visible palm-to-fist transition the reference can survive for up
to 400 ms from the last confirmed sample while the hand stays within 0.8 palm radii. Losing
the hand clears this allowance. For a first fist arriving 250–350 ms after a tracked palm, the
adapter checks the same centre and radius bounds as for a long render stall below. It flags
that measurement for the controller, which still requires the full fist and release sequences.
A fist can retain its measurement reference for 550 ms. After at least three
consecutive colour observations of a fist, a longer rendering stall of up to 850 ms requires the
fresh fist centre to be within half the old palm radius and its radius within 80–125% of the old
value. The [controller](player.md#camera-casting) checks the active gesture and elapsed time
independently. No pose is replayed.

The recognizer estimates the palm using a contour distance transform. It estimates the direction
of extended fingers with a bounded wrist correction, then counts separated fingers in rotated
scanlines. Counts are normalized by palm radius. A V needs at least 0.70 radii of two-finger
rows and 1.35 times as many of those rows as spread rows. With a wide upper silhouette, require
1.12 radii of separation to avoid treating a sideways palm as a V. A fist requires a tracked palm.
When the two fingertips of a tracked V touch, a broad, tall contour can report a joined pair.
Only the [controller](player.md#camera-casting) can authorize a return to the V. Joined fingers
cannot arm a spell. A visible single extension can
open the wheel or aim directly. Several narrow rows, their height, the width of the hand and
the length of visible wrist help separate a short index from a folded thumb.

The contour path requires 1.42 palm radii to acquire a pointer and 1.26 to keep it. A narrow
index may shorten as it turns towards the lens. Avoid starting a new pointer on a folded hand
leaving through the bottom of the crop. The previous tip relative to the moving palm helps resolve
competing contour points. For a tracked right index crossing the knuckles, a connected highlight
inside the hand can locate the tip below the contour peaks. When an already tracked forward
finger shortens into the silhouette, look for a pad above the knuckles. Weight pixels by squared
red–green contrast above the local mean plus ten. This requires a compact hand, sufficient area
and a centre inside the silhouette. A flat patch leaves the contour path in charge. The pad
cannot start a pointer on its own. Coordinates come from the current frame. The camera adapter
converts this patch and palm radius back into the original square guide even with the mirror
hidden. Keep the fingertip slightly above the knuckles when pointing towards the screen.
A ring in the mirror shows a detected index before any lock or selection. Hints cover framing,
distance, separating fingers and lighting changes.
Even lighting works best. The Mac app uses Vision. Both feed the [same controller](player.md#camera-casting). The host stops every track on blur,
page hide and departure from play, including streams granted after the user has left.
The practice room can start a fresh session inside settings and stops it on exit.

Forward points can also supply an eye midpoint and eye separation for short-term posture
compensation. `createEyeLocator` uses a summed-area table of the green channel to compare paired
shadows, brows, cheeks and the lighter bridge between them at several scales. Require both eyes
inside the foreground near the head. This uses the same unfiltered frame as the matte, from
the current mirror sample when it matches or directly from video. Clear the scratch canvas and
integral table after reading it. Missing, competing or low-contrast pairs yield no correction.
The bridge passes three numbers in mirrored guide units. They expire on the next poll.
The estimate cannot measure gaze. No calibration profile or eye images are saved.

When the player shows the mirror, a separate canvas sends the newest 240-pixel-wide frame to a
Godot texture in memory. Camera casting always reads the original video. Natural and soft modes
request a local face rectangle at most every 330 ms. Where FaceDetector is unavailable, an oval
estimate uses colour and shape near the centre of the frame. Lighting, skin tone and background
can affect this estimate. A rejected estimate leaves the mirror unfiltered. No preview frame enters
local storage, the game save or a network request.

Offline checks used the MediaPipe [vision test data](https://github.com/google-ai-edge/mediapipe/blob/master/mediapipe/tasks/testdata/vision/BUILD)
(`right_hands.jpg`, `pointing_up.jpg`, `victory.jpg`, `fist.jpg`). No photos, SDK or learned model
are bundled. To validate a change locally, mark stable gestures on a timeline, fit thresholds
on training intervals and compare the same held-out intervals under both recognizers. Count a
missing fingertip as a miss when scoring against an independent tip reference. Check controller
state transitions separately from the per-frame pose counts. A screen preview can include
cursor overlays and fewer distinct frames than the camera. Keep such recordings and their
labels outside the export and repository. `node --test tools/web/*.test.mjs` exercises generated
silhouettes, near hands, folded thumbs, sleeves, exposure changes, startup, missing frames
and permission races. Pass
`--handcast` to `tools/web/smoke.mjs` for a WebGL playthrough with a synthetic canvas stream.
It exercises settings, the preview, left and right tilts, a charged shot, repeated shots, returning
from practice, simultaneous movement, hidden windows and a reload with the camera off.

## Trackpad input

The browser cannot reliably identify the hardware behind a pixel wheel event. Auto uses the Mac platform
with a fine pointer. `connectTrackpad` listens only on the game canvas and the enabled mode follows settings
without a restart. It leaves line and page wheels and common mouse ticks to the engine. A high-resolution
mouse can still resemble a trackpad. Disable the profile to retain the original mouse behaviour.

The host passes the position as a fraction of the canvas rectangle, keeping the pinch anchor independent of
the display density. Pixel deltas, Ctrl-wheel pinch and Safari gesture scale ratios become the same pan and
magnify events as native input. The game owns page navigation, thresholds, spell selection and camera distance.

Run `node --test tools/web/*.test.mjs` for event conversion. Add `--trackpad` to the browser smoke run to
use a Mac profile, send map gestures, change modes in settings and inspect the guide in the exported game.

## Web resolution

`canvasExtent` sets the drawing buffer from the CSS size and device pixel ratio once, including after a
monitor change. Desktop has a 4.15 MP / 4096 px ceiling, coarse pointers 1.60 MP / 2560 px. Devices reporting
4 GiB or less start with lower ceilings of 2.40 and 1.10 MP. A resize is sent to Godot only on a real change.
The scene uses the host buffer dimensions directly because the root viewport can account for pixel ratio again.

The HUD, menus and input stay at the buffer size. Only the 3D viewport changes. It starts at the smaller of
the display size and 2.10 MP for desktop or 0.95 MP for touch. The controller measures frame intervals using
a monotonic clock during play and conversations. Two consecutive 1.25 s windows above 36.5 ms lower the scale.
Three fast windows or seven steady windows near 30 Hz allow an increase. A costly trial rolls back and waits
18 s before retrying. Startup, menus, resizing and long suspensions reset sampling. The controller never
increases the scene past the buffer. Graphics tiers, saves and native desktop and Android sizing are unchanged.

## Acceptance

```sh
node --test tools/web/download.test.mjs tools/web/resolution.test.mjs
node tools/web/startup_smoke.mjs builds/web .tmp/check-retry
node tools/web/slow_smoke.mjs builds/web .tmp/check-line
node tools/web/smoke.mjs builds/web .tmp/check-home
node tools/web/smoke.mjs builds/web .tmp/check-market --city
node tools/web/smoke.mjs builds/web .tmp/check-touch --touch
node tools/web/smoke.mjs builds/web .tmp/check-dense --city --dense
node tools/web/smoke.mjs builds/web .tmp/check-rotation --touch --dense --city
```

The startup check runs the generated shell and modules with tiny payloads, a stub engine and a controlled browser clock. It covers absent and delayed scripts, stalled verification, stalled and advancing world preparation, a dead line that recovers, leaving the tab at multiple stages, and reloading with a saved journey after each failure. The slow-line check puts the same shell behind real HTTP/2 connections of very different speed. The first one goes silent for good, later ones hang up. The load has to finish untouched and without fetching received bytes again. `--worst` makes all of them slow and silent, for comparing two builds over some minutes. It needs `openssl` for a throwaway certificate. The full smoke test uses an installed Playwright and its Chromium. Set `PW` to the Playwright package directory and `BIN` to an isolated test executable if needed. Each run uses a temporary profile, a nested local URL and a synthetic legacy save. The test interrupts a WASM request and corrupts a PCK response. It checks continue, play, map, movement, save, cache reuse and loading again. Touch emulation covers tap and joystick input. It cannot establish phone performance or real pointer-lock permission.

## Loading screen and Pages

Once transfers finish, the detail line follows `boot:progress` through the same
host bridge as the game controls. The bytes and transfer bar stay complete.
The second measure represents scene preparation. The browser only reveals the
canvas after the game is ready and has drawn a frame. The smoke test follows
the progress line in the DOM and checks that preparation advances in order.

The choice of editions lives at the site root. The loading screen belongs to `play/`. Its source image is `docs/images/city-bank.webp` in the web checkout. The exporter writes it to `play/journey.webp` and puts the first 16 digits of its SHA-256 hash in the image URL. A change of artwork leaves the engine and the cached game pieces alone.

The Pages job verifies the release selected by `site/release.json` before unpacking `majo-web.zip` into `dist/play/`. From the repository root, `node tools/client-web.mjs stage` refreshes the inline stylesheet and artwork in that copy using `build.py --restyle`. This also works with a release that still contains the previous picture. The signed archive stays intact. `npm run verify:web` checks both the image bytes and the versioned URL along with the game and entry page. A local `npm run serve` refreshes the styles in an existing distribution before serving it.

For a visual check, compare the loading screen at 1600 × 900, 852 × 393 and 390 × 844. In landscape the title and progress stay on the left. In portrait the crop centres on the rider, with the title above the hat and the meter below. Check the initial touch prompt as well as the download state.

## Browser-only revisions

The website uses the source package version on the landing page and in the browser title screen.
The signed preview selects native downloads and owns the immutable Web pieces used by the desktop updater.
A browser-only revision can use those bytes, adding a small number of new pieces under their own hashes.

1. Unpack a verified `majo-web.zip` from the signed preview into an empty base directory.
   Export the reviewed source commit into a separate fresh Web directory.
2. Run `python3 tools/web-revision.py build BASE WEB OUT` at the repository root.
   The command writes a small archive and a pin with the source commit, base, version, byte count and digests.
   A changed engine or oversized revision needs a different release. Keep the signed distribution intact.
3. Rehearse Pages using a copy of the base in `STAGE/play`. Generate the unchanged download and update plans first.
   Run `python3 tools/web-revision.py stage STAGE --pin OUT/web.json --archive OUT/majo-web-revision.zip`,
   then run the ordinary client-web staging and verification on this tree. Play through the new browser build.
4. After verification, publish just that archive as a non-latest Web prerelease at the source commit and tag
   in the pin. Commit the pin as `site/web.json` through the PR. Pages checks the release identity and archive,
   installs the Web revision, reconstructs the complete PCK and verifies it against the original export hash.
   The build rejects unfilled or overlapping ranges, invalid paths and any replacement of an existing piece.

A newer signed preview serial supersedes the pin. Remove the pin in a reviewed change to return to the
signed Web build. The revision stays separate from every client tag, feed, update table and installer.

## Installer downloads on the game site

On Android the primary download link names the APK. The same dialog opens at `#download`,
including when the optional transfer module fails to load or native HTML dialogs are missing.
Show the package name and where to find it. Requesting a save does not confirm the browser
wrote the file. The save link reuses the verified object URL until the dialog closes.
An Android WebView or Bilibili user agent opens instructions before transferring the APK.
The player can copy the page URL ending in `#download` into a regular browser or choose to
try the download here. A failed or stalled clipboard request selects the URL for manual copying.
This keeps the ordinary Android browser on the default verified transfer path.
Run `node tools/web/entry_smoke.mjs` from `client/` with the Playwright settings above.
The test intercepts all requests and downloads a few inert bytes in isolated contexts.
It covers availability, placement, transfer failures and repeat saves. Test installation,
launch and upgrades separately on an actual ARM64 device.

Selecting a platform starts a parallel download from the game site. Each platform has a pinned
plan and a GitHub Release URL for compatibility. Browsers without Web Crypto or streaming gzip
and platforms without a plan use that URL directly. If the site is unreachable after four attempts,
the browser can use the release URL automatically before it receives any package bytes.
Later connection trouble is waited out. Offline sessions and integrity errors keep the resume action.
No third-party relay or credentials are involved.

The release job downloads and verifies all four artifacts. After extracting the Web archive, run
`python3 tools/download-pieces.py dist <release-folder>` before `node tools/client-web.mjs stage`.
Desktop ZIPs use standard DEFLATE full flushes at Web export boundaries. The site reuses matching
compressed bytes. The Android recipe can instead copy ranges of decoded assets. The generator only
uses exact matches and checks the entire reconstruction against each published binary. It rejects
a staging tree above 970 MB before landing assets. Download metadata and literal blocks stay in
the deployment artifact, outside Git. A local site without generated plans falls back to GitHub.

The HTML pins each plan's SHA-256. The browser checks the plan, verifies every cached or downloaded
piece, checks offsets, and verifies all consecutive 4 MiB output slices before offering the file.
A broken piece goes on from its last byte for as long as the dialog stays open. The rules are those of the
game's own pieces: `site/transfer.mjs` imports `client/tools/web/line.mjs`, and `tools/entry.mjs` stages the
module next to it under a versioned address.
The Web cache is the same one used by the game. Installer-only blocks use a separate versioned cache.
Remote storage policy or a full disk can prevent reuse. A failed transfer never triggers another
full-package download without user action. Desktop auto-update uses the same site pieces
with an independent signed manifest and local game file reuse. If that path fails, the desktop
launcher can resume a full GitHub archive. See the [desktop channel](../../../tools/updater/README.md).
