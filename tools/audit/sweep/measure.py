#!/usr/bin/env python3
# measure.py [patches.json] [--json=out.json] [--fixed] prefixA prefixB [prefixC ...] -> table of mean sRGB (0-255) per
# patch; distance to the first prefix (web). A frame's sidecar img/<prefix><setup>.json ({patch: [x, y, w, h]}, written
# by probe.gd / web/capture_body.js for the NPC rows) replaces that patch's fixed rect for that frame: tracked (*).
# --fixed: the fixed rects only (to compare with sweeps before round 12).
import json, subprocess, sys, os, math
HERE = os.path.dirname(os.path.abspath(__file__))
args = [a for a in sys.argv[1:] if not a.startswith('--json=') and a != '--fixed']
fixed = '--fixed' in sys.argv
jout = next((os.path.abspath(a[7:]) for a in sys.argv[1:] if a.startswith('--json=')), None)
P = json.load(open(args[0] if args[0].endswith('.json') else os.path.join(HERE, 'patches.json')))
if args[0].endswith('.json'): args.pop(0)
os.chdir(os.path.join(HERE, '..', '..', '..', '.tmp', 'sweep'))   # frames in .tmp/sweep/img
prefixes = args
def mean(img, r):
    x, y, w, h = r
    out = subprocess.run(['magick', img, '-crop', f'{w}x{h}+{x}+{y}', '+repage', '-format', '%[fx:mean.r*255] %[fx:mean.g*255] %[fx:mean.b*255]', 'info:'], capture_output=True, text=True).stdout.split()
    return [round(float(v)) for v in out]
def boxes(p, s):
    f = f'img/{p}{s}.json'
    return json.load(open(f)) if os.path.exists(f) and not fixed else {}
hdr = f"{'setup/patch':28s}" + ''.join(f"{p:>16s}" for p in prefixes) + ''.join(f"{'d_'+p:>8s}" for p in prefixes[1:])
print(hdr)
tot = {p: [] for p in prefixes[1:]}
res = {}
for s, pats in P.items():
    bx = {p: boxes(p, s) for p in prefixes}
    for k, r in pats.items():
        vals = {}
        tracked = False
        for p in prefixes:
            f = f'img/{p}{s}.png'
            rr = bx[p].get(k) if isinstance(bx[p].get(k), list) and len(bx[p][k]) == 4 else r
            tracked = tracked or rr is not r
            vals[p] = mean(f, rr) if os.path.exists(f) else None
        ref = vals[prefixes[0]]
        key = s + '/' + k + ('*' if tracked else '')
        line = f"{key:28s}" + ''.join(f"{(' '.join(str(c) for c in vals[p]) if vals[p] else '-'):>16s}" for p in prefixes)
        res[s + '/' + k] = {'rgb': vals, 'd': {}, 'tracked': tracked}
        for p in prefixes[1:]:
            if vals[p] and ref:
                d = math.dist(vals[p], ref); tot[p].append(d); line += f"{d:8.1f}"; res[s + '/' + k]['d'][p] = round(d, 1)
            else:
                line += f"{'-':>8s}"
        print(line)
print('mean distance to ' + prefixes[0] + ': ' + '  '.join(f"{p}{sum(v)/max(1,len(v)):.1f}" for p, v in tot.items()))
if jout:
    json.dump(res, open(jout, 'w'), indent=0)
