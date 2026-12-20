#!/usr/bin/env python3
"""Build a same-origin download route from the exact published binaries.

An entry maps ranges of one SHA-256-addressed object into the finished file.
Desktop packages reuse gzip bytes, Android reuses decompressed assets. Literal
bytes are batched into separate pieces. No recompression or ZIP writer in JS.
"""
from bisect import bisect_right
from hashlib import sha256
from pathlib import Path
import gzip
import json
import re
import sys

MIB = 1 << 20
STEP = 4 * MIB
ANCHOR = re.compile(b"\x13[\x00-\x7f]")
ROOT = Path(__file__).resolve().parents[1]


def digest(data):
    return sha256(data).hexdigest()


def spans(source, index, target):
    """Match at sparse anchors, extending both ways up to the last match."""
    cursor = 0
    while hit := ANCHOR.search(target, cursor):
        at = hit.start()
        key = target[at:at+24]
        other = index.get(key)
        if other is None or len(key) != 24:
            cursor = hit.end()
            continue
        left, start = at, other
        right, end = at + 24, other + 24
        for n in (4096, 128, 8, 1):
            while start >= n and left >= cursor+n and source[start-n:start] == target[left-n:left]:
                start -= n
                left -= n
            while end+n <= len(source) and right+n <= len(target) and source[end:end+n] == target[right:right+n]:
                end += n
                right += n
        if right-left >= 128:
            yield start, left, right-left
        cursor = right


def shared(pieces, offsets, matches, *, min_fraction=.92):
    # Split the runs at piece boundaries. Avoid fetching an entire cold piece
    # to recover only a few bytes, especially on Android mobile data.
    groups = [[] for _ in pieces]
    for src, dst, size in matches:
        while size:
            i = bisect_right(offsets, src)-1
            take = min(size, offsets[i+1]-src)
            groups[i].append([src-offsets[i], dst, take])
            src += take
            dst += take
            size -= take
    for part, copies in zip(pieces, groups):
        if sum(n for _, _, n in copies) >= part[1] * min_fraction:
            yield [*part, copies]


def literals(target, parts, dest):
    occupied = sorted((dst, n) for *_, copies in parts for _, dst, n in copies)
    block, copies = bytearray(), []
    pos = 0
    for start, n in occupied + [(len(target), 0)]:
        while pos < start:
            count = min(start-pos, STEP-len(block))
            copies.append([len(block), pos, count])
            block.extend(target[pos:pos+count])
            pos += count
            if len(block) == STEP or pos == len(target):
                key = digest(block)
                (dest / (key + ".bin")).write_bytes(block)
                yield [key, len(block), 0, copies]
                block, copies = bytearray(), []
        pos += n
    if block:
        key = digest(block)
        (dest / (key + ".bin")).write_bytes(block)
        yield [key, len(block), 0, copies]


def read_piece(site, part):
    key, size, raw = part[:3]
    path = site / ("play/pieces" if raw else "downloads") / (key + ".bin")
    data = path.read_bytes()
    if len(data) != size or digest(data) != key:
        raise ValueError(f"Bad download piece {key}")
    if raw and size != raw:
        data = gzip.decompress(data)
        if len(data) != raw:
            raise ValueError(f"Wrong decoded length for {key}")
    return data


def verify(site, parts, target):
    # Independent replay from the actual deployment directory. Check coverage
    # as well as equality so zero padding cannot hide missing or duplicate spans.
    covered = []
    for part in parts:
        data = read_piece(site, part)
        for src, dst, n in part[3]:
            if n <= 0 or src < 0 or src+n > len(data) or data[src:src+n] != target[dst:dst+n]:
                raise ValueError("Invalid copy")
            covered.append((dst, n))
    pos = 0
    for dst, n in sorted(covered):
        if dst != pos:
            raise ValueError("Gap or overlap")
        pos += n
    if pos != len(target):
        raise ValueError("Incomplete file")


def build(site, releases, platform, expected, source, book, pieces, offsets):
    name = "majo-android-arm64.apk" if platform == "android" else f"majo-{platform}.zip"
    target = (releases / name).read_bytes()
    if len(target) != expected["bytes"] or digest(target) != expected["sha256"]:
        raise ValueError("Release digest mismatch for " + name)
    dest = site / "downloads"
    parts = list(shared(pieces, offsets, spans(source, book, target)))
    extra = list(literals(target, parts, dest))
    parts.extend(extra)
    verify(site, parts, target)
    # Chunk digests keep verification bounded on mobile. Pages pins the JSON
    # digest in HTML. The full file digest comes from the release inventory.
    hashes = [digest(target[i:i+STEP]) for i in range(0, len(target), STEP)]
    result = dict(name=name, sha256=expected["sha256"], bytes=len(target),
                  step=STEP, hashes=hashes, parts=parts)
    payload = json.dumps(result, separators=(",", ":")).encode()
    (dest / (expected["sha256"] + ".json")).write_bytes(payload)
    print(f"{platform}: {len(parts)} verified pieces, cold {sum(p[1] for p in parts)/MIB:.2f} MiB, "
          f"after web play {sum(p[1] for p in extra)/MIB:.2f} MiB", flush=True)


def generate(site, releases):
    html = (site / "play/index.html").read_text()
    spec = json.loads(re.search(r'<script id="build" type="application/json">([^<]+)', html)[1])["pck"]
    files = json.loads((ROOT / "site/release.json").read_text())["files"]
    files["android"] = json.loads((ROOT / "site/android.json").read_text())
    dest = site / "downloads"
    dest.mkdir(exist_ok=True)
    for platforms in (("windows", "macos"), ("android",)):
        pieces = [[h, n, raw if "android" in platforms else n] for h, n, raw in spec["parts"]]
        offsets = [0]
        for _, _, raw in pieces:
            offsets.append(offsets[-1]+raw)
        source = b"".join(read_piece(site, part) for part in pieces)
        if "android" in platforms and digest(source) != spec["sha256"]:
            raise ValueError("Invalid browser PCK")
        book = {source[m.start():m.start()+24]: m.start() for m in ANCHOR.finditer(source)}
        for platform in platforms:
            build(site, releases, platform, files[platform], source, book, pieces, offsets)
        del book, source
    size = sum(p.stat().st_size for p in site.rglob("*") if p.is_file())
    print(f"Site before landing assets: {size/MIB:.1f} MiB")
    if size > 970_000_000:
        raise ValueError("Too large for Pages")


if __name__ == "__main__":
    generate(Path(sys.argv[1]), Path(sys.argv[2]))
