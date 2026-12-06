#!/usr/bin/env python3
"""Resumable, parallel download of a GitHub release asset on a slow link.

    python3 tools/fetch-release.py <url> <out-file> [--sha512 <hex>] [--chunk-mb 2] [--jobs 8]

Each chunk is a Range request that resolves the GitHub redirect afresh (the signed asset URL expires after an hour),
is written to <out>.parts/<n> only when complete, and is skipped on a re-run. The parts are joined and the SHA-512
checked at the end. Used for the Godot editor and export templates (docs/ARCHITECTURE.md).
"""
import concurrent.futures as cf
import hashlib
import os
import sys
import time
import urllib.request

UA = {"User-Agent": "majo-client-fetch/1.0"}


def resolve(url):
    req = urllib.request.Request(url, method="HEAD", headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.geturl(), int(r.headers.get("Content-Length", "0"))


def fetch_chunk(url, start, end, path, tries=12):
    want = end - start + 1
    if os.path.exists(path) and os.path.getsize(path) == want:
        return "skip"
    for attempt in range(tries):
        try:
            final, _ = resolve(url)
            req = urllib.request.Request(final, headers={**UA, "Range": f"bytes={start}-{end}"})
            with urllib.request.urlopen(req, timeout=120) as r:
                data = r.read()
            if len(data) == want:
                tmp = path + ".tmp"
                with open(tmp, "wb") as f:
                    f.write(data)
                os.replace(tmp, path)
                return "ok"
        except Exception as e:  # network hiccup, expired signature, reset: try again
            last = e
        time.sleep(min(30, 2 + attempt * 3))
    raise RuntimeError(f"chunk {start}-{end} failed after {tries} tries")


def main():
    args = sys.argv[1:]
    url, out = args[0], args[1]
    sha = args[args.index("--sha512") + 1] if "--sha512" in args else None
    chunk = int(float(args[args.index("--chunk-mb") + 1]) * 1024 * 1024) if "--chunk-mb" in args else 2 * 1024 * 1024
    jobs = int(args[args.index("--jobs") + 1]) if "--jobs" in args else 8
    _, total = resolve(url)
    if total <= 0:
        sys.exit("no Content-Length")
    parts = out + ".parts"
    os.makedirs(parts, exist_ok=True)
    ranges = [(i, s, min(s + chunk, total) - 1) for i, s in enumerate(range(0, total, chunk))]
    print(f"{total / 1e6:.1f} MB in {len(ranges)} chunks, {jobs} at a time", flush=True)
    done = 0
    t0 = time.time()
    with cf.ThreadPoolExecutor(jobs) as ex:
        futs = {ex.submit(fetch_chunk, url, s, e, os.path.join(parts, f"{i:05d}")): i for i, s, e in ranges}
        for f in cf.as_completed(futs):
            f.result()
            done += 1
            if done % 5 == 0 or done == len(ranges):
                mb = done * chunk / 1e6
                print(f"  {done}/{len(ranges)} chunks, {mb / max(1, time.time() - t0):.2f} MB/s", flush=True)
    h = hashlib.sha512()
    with open(out + ".tmp", "wb") as f:
        for i, _, _ in ranges:
            with open(os.path.join(parts, f"{i:05d}"), "rb") as p:
                b = p.read()
                f.write(b)
                h.update(b)
    if sha and h.hexdigest() != sha.lower():
        sys.exit("SHA-512 mismatch: " + h.hexdigest())
    os.replace(out + ".tmp", out)
    for i, _, _ in ranges:
        os.remove(os.path.join(parts, f"{i:05d}"))
    os.rmdir(parts)
    print("ok", out, "sha512 verified" if sha else "")


if __name__ == "__main__":
    main()
