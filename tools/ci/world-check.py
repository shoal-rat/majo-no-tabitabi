#!/usr/bin/env python3
"""Compare a world bake with the record in tools/ci/world.sha256 (or write that record).

The world bake is deterministic: one web commit and one version of tools/bake give the same bytes on any GPU or none,
at any window size, run after run. Every file but the textures is also the same on every system. The textures are
painted by the game on 2D canvases, and the operating system's text and raster engine draws them (CoreText on macOS,
FreeType on Linux; Skia's NEON or SSE/AVX code), so a canvas texture can come out a few levels apart on another
system. For those the record also keeps a 16-pixel thumbnail: a texture that is not byte-identical passes when its
thumbnail stays within TOL_MAX / TOL_MEAN of the recorded one (swapping the GPU rasteriser for the CPU one moved them
by at most 5 / 0.6); a different picture moves it far more.

  python3 tools/ci/world-check.py [--dir assets/world] [--out list.sha256]   compare; exit 1 on a difference
  python3 tools/ci/world-check.py --record                                    write the record from assets/world

Record after a bake from the pinned web commit whenever the pin or the bake tools change, in the same change. A
record for another web commit is not compared: the check says so and passes, so a pin move is not blocked.
"""
import argparse, base64, hashlib, json, os, platform, re, struct, sys, zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
LOCK = os.path.join(ROOT, 'tools/ci/world.sha256')
SKIP = {'bake-summary.json', '.DS_Store'}  # bake-summary.json is the run's log (times, durations)
THUMB = 16          # thumbnail size along the texture's long side
TOL_MAX = 8         # largest allowed difference of one thumbnail channel (0..255)
TOL_MEAN = 1.5      # largest allowed mean difference over the thumbnail
GH = bool(os.environ.get('GITHUB_ACTIONS'))


def note(kind, msg):
    print(f'::{kind}::{msg}' if GH else f'world-check: {msg}')


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.hexdigest()


def png_rgba(path):
    """8-bit PNG → (w, h, RGBA bytes). Enough for the bake's PNGs (RGBA, stored deflate) and ordinary ones."""
    b = open(path, 'rb').read()
    if b[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('not a PNG')
    i, idat, w = 8, [], None
    while i < len(b):
        n, = struct.unpack('>I', b[i:i + 4])
        t, d = b[i + 4:i + 8], b[i + 8:i + 8 + n]
        i += 12 + n
        if t == b'IHDR':
            w, h, depth, ctype, _, _, inter = struct.unpack('>IIBBBBB', d)
            if depth != 8 or inter or ctype not in (0, 2, 4, 6):
                raise ValueError(f'unsupported PNG (depth {depth}, colour type {ctype}, interlace {inter})')
        elif t == b'IDAT':
            idat.append(d)
    bpp = {0: 1, 2: 3, 4: 2, 6: 4}[ctype]
    raw, st = zlib.decompress(b''.join(idat)), w * bpp
    out, prev = bytearray(), bytearray(st)
    for y in range(h):
        f, line = raw[y * (st + 1)], bytearray(raw[y * (st + 1) + 1:(y + 1) * (st + 1)])
        if f:
            for x in range(st):
                a = line[x - bpp] if x >= bpp else 0
                c = prev[x - bpp] if x >= bpp else 0
                u = prev[x]
                if f == 1: p = a
                elif f == 2: p = u
                elif f == 3: p = (a + u) >> 1
                else:
                    pa, pb, pc = abs(u - c), abs(a - c), abs(a + u - 2 * c)
                    p = a if pa <= pb and pa <= pc else (u if pb <= pc else c)
                line[x] = (line[x] + p) & 255
        out += line
        prev = line
    if bpp != 4:
        px = bytearray()
        for k in range(0, len(out), bpp):
            v = out[k:k + bpp]
            px += bytes((v[0], v[0], v[0], v[1] if bpp == 2 else 255)) if bpp < 3 else bytes((v[0], v[1], v[2], 255))
        out = px
    return w, h, bytes(out)


def thumb(path):
    """Mean colour of each block: THUMB blocks along the long side. Returns 'WxH:base64'."""
    w, h, px = png_rgba(path)
    tw, th = max(1, round(w * THUMB / max(w, h))), max(1, round(h * THUMB / max(w, h)))
    out = bytearray()
    for by in range(th):
        y0, y1 = by * h // th, (by + 1) * h // th
        for bx in range(tw):
            x0, x1 = bx * w // tw, (bx + 1) * w // tw
            n, acc = (y1 - y0) * (x1 - x0), [0, 0, 0, 0]
            for y in range(y0, y1):
                row = px[(y * w + x0) * 4:(y * w + x1) * 4]
                for c in range(4):
                    acc[c] += sum(row[c::4])
            out += bytes(round(a / n) for a in acc)
    return f'{tw}x{th}:' + base64.b64encode(bytes(out)).decode()


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--dir', default='assets/world')
    ap.add_argument('--out')
    ap.add_argument('--record', action='store_true')
    o = ap.parse_args()
    d = os.path.join(ROOT, o.dir) if not os.path.isabs(o.dir) else o.dir
    try:
        web = json.load(open(os.path.join(d, 'world.json'), encoding='utf8')).get('web', {}).get('commit')
    except FileNotFoundError:
        sys.exit(f'world-check: no bake in {d}')
    if not web:
        sys.exit(f'world-check: {d}/world.json names no web commit (a bake from before the deterministic bake?)')
    files = sorted('./' + os.path.relpath(os.path.join(r, f), d).replace(os.sep, '/')
                   for r, _, fs in os.walk(d) for f in fs if f not in SKIP and not f.endswith('.import'))
    have = {p: sha256(os.path.join(d, p)) for p in files}
    listing = ''.join(f'{have[p]}  {p}\n' for p in files)
    agg = hashlib.sha256(listing.encode()).hexdigest()
    if o.out:
        open(o.out, 'w').write(listing)
    tex = [p for p in files if re.fullmatch(r'\./textures/[^/]+\.png', p)]

    if o.record:
        with open(LOCK, 'w') as f:
            f.write(f'# assets/world baked from web {web} by tools/bake at this commit: {len(files)} files, aggregate {agg}.\n')
            f.write(f'# Written on {platform.system()} {platform.machine()} by tools/ci/world-check.py --record; CI compares every\n')
            f.write('# fresh bake with it (docs/systems/ci.md, Determinism). thumb lines: 16-pixel thumbnails of the textures.\n')
            f.write(f'web={web}\n{listing}')
            for p in tex:
                f.write(f'thumb {p} {thumb(os.path.join(d, p))}\n')
        print(f'world-check: recorded {len(files)} files from web {web[:7]} → tools/ci/world.sha256 (aggregate {agg})')
        return 0

    if not os.path.exists(LOCK):
        note('warning', f'no tools/ci/world.sha256 yet: world aggregate {agg} ({len(files)} files), not compared')
        return 0
    want, thumbs, want_web = {}, {}, None
    for line in open(LOCK, encoding='utf8'):
        line = line.rstrip('\n')
        if line.startswith('web='):
            want_web = line[4:]
        elif line.startswith('thumb '):
            _, p, t = line.split(' ', 2)
            thumbs[p] = t
        elif line and not line.startswith('#'):
            h, p = line.split('  ', 1)
            want[p] = h
    if want_web != web:
        note('warning', f'tools/ci/world.sha256 records web {(want_web or "?")[:7]}, this bake is from web {web[:7]}: '
                        'not compared (record it: python3 tools/ci/world-check.py --record)')
        print(f'world aggregate {agg} ({len(files)} files)')
        return 0
    bad, near = [], []
    for p in sorted(set(want) | set(have)):
        if p not in have:
            bad.append(f'missing {p}')
        elif p not in want:
            bad.append(f'added {p}')
        elif want[p] != have[p]:
            if p in thumbs:
                a, b = thumbs[p].split(':'), thumb(os.path.join(d, p)).split(':')
                da, db = base64.b64decode(a[1]), base64.b64decode(b[1])
                if a[0] == b[0] and len(da) == len(db):
                    diff = [abs(x - y) for x, y in zip(da, db)]
                    mx, mean = max(diff), sum(diff) / len(diff)
                    if mx <= TOL_MAX and mean <= TOL_MEAN:
                        near.append(f'{p} (thumbnail Δ max {mx}, mean {mean:.2f})')
                        continue
                    bad.append(f'changed {p} (thumbnail Δ max {mx}, mean {mean:.2f}; allowed {TOL_MAX} / {TOL_MEAN})')
                    continue
                bad.append(f'changed {p} (thumbnail {a[0]} → {b[0]})')
            else:
                bad.append(f'changed {p}')
    if bad:
        note('error', f'the bake differs from tools/ci/world.sha256 (web {web[:7]}): {len(bad)} files; aggregate {agg}')
        print('\n'.join(bad[:60]))
        return 1
    exact = len(files) - len(near)
    print(f'world matches tools/ci/world.sha256: {len(files)} files (web {web[:7]}), aggregate {agg}')
    print(f'  byte-identical: {exact}' + (f'; canvas textures drawn by this system within tolerance: {len(near)}' if near else ''))
    for n in near:
        print('  ' + n)
    return 0


if __name__ == '__main__':
    sys.exit(main())
