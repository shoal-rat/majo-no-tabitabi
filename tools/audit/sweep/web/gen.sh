#!/bin/bash
# gen.sh <setups.json> <prefix> > capture.js : embed the setups into the web capture script.
# Then, in the web repo: node tools/play.mjs --name <dir> --quality high --size 1280x720 --timeout 900 --script capture.js
# (frames land in the web repo's .tmp/play/<dir>/; copy them to this repo's .tmp/sweep/img/ as web_<setup>.png)
SET="$1"; PRE="$2"
echo "const SETUPS = $(cat "$SET");"
echo "const PREFIX = '$PRE';"
cat "$(dirname "$0")/capture_body.js"
