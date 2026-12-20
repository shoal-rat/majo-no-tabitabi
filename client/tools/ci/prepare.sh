#!/bin/bash
# Rebuild the generated content from the pinned web commit (tools/ci/web.lock): assets/web, data/gen, assets/world.
#
#   MAJO_WEB=<web checkout> tools/ci/prepare.sh [--skip-bake]
#
# The web checkout must sit exactly at the pinned commit with a clean tree; its node_modules come from `npm ci`.
# Steps (each timed): tools/convert-data.mjs, tools/sync-web-assets.sh (rsync + ffmpeg/LAME audio; it reads the music
# loop points from data/gen, so it runs after the converter), tools/bake/bake.mjs
# (the web game in headless Chrome, its canvases mirrored on CanvasKit from tools/bake's npm packages; Chrome via
# CHROME_BIN or the usual paths). All three are re-runnable: what an
# earlier run (or the CI cache) left in place is reused when its source is unchanged. --skip-bake reuses the meshes, refreshing their city contacts.
set -euo pipefail
cd "$(dirname "$0")/../.."
WEB="${MAJO_WEB:-../majo-no-tabitabi-public}"
export MAJO_WEB="$WEB"
want=$(sed -n 's/^sha=//p' tools/ci/web.lock)
have=$(git -C "$WEB" rev-parse HEAD)
if [ "$want" != "$have" ]; then echo "[prepare] web checkout is at $have, tools/ci/web.lock pins $want" >&2; exit 1; fi
if [ -n "$(git -C "$WEB" status --porcelain --untracked-files=no)" ]; then
  echo "[prepare] the web checkout has local changes" >&2; git -C "$WEB" status --short >&2; exit 1
fi
step() { local t0=$SECONDS; echo "::group::$1"; shift; "$@"; echo "::endgroup::"; echo "[prepare] $(( SECONDS - t0 )) s"; }
[ -d "$WEB/node_modules" ] || step "web npm ci" bash -c "cd '$WEB' && npm ci --no-audit --no-fund"
step "convert data" node tools/convert-data.mjs --web "$WEB" --quiet
step "sync web assets" tools/sync-web-assets.sh
if [ "${1:-}" != "--skip-bake" ]; then
  [ -d tools/bake/node_modules/canvaskit-wasm ] || step "bake npm ci" npm ci --prefix tools/bake --no-audit --no-fund
  step "bake world" node tools/bake/bake.mjs --web "$WEB"
else
  step "refresh city contacts" node tools/bake/contacts.mjs
fi
echo "[prepare] web $want → assets/web $(du -sh assets/web | cut -f1), data/gen $(du -sh data/gen | cut -f1), assets/world $(du -sh assets/world | cut -f1)"
