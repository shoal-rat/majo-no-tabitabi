#!/usr/bin/env python3
# measure.py prefixA prefixB [prefixC ...] -> table of mean sRGB (0-255) per patch; distance to the first prefix (web)
import json, subprocess, sys, os, math
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.join(HERE, '..', '..', '..', '.tmp', 'sweep'))   # frames in .tmp/sweep/img
P = json.load(open(sys.argv[1] if sys.argv[1].endswith('.json') else os.path.join(HERE, 'patches.json')))
if sys.argv[1].endswith('.json'): sys.argv.pop(1)
prefixes = sys.argv[1:]
def mean(img, r):
    x, y, w, h = r
    out = subprocess.run(['magick', img, '-crop', f'{w}x{h}+{x}+{y}', '+repage', '-format', '%[fx:mean.r*255] %[fx:mean.g*255] %[fx:mean.b*255]', 'info:'], capture_output=True, text=True).stdout.split()
    return [round(float(v)) for v in out]
rows = []
hdr = f"{'setup/patch':28s}" + ''.join(f"{p:>16s}" for p in prefixes) + ''.join(f"{'d_'+p:>8s}" for p in prefixes[1:])
print(hdr)
tot = {p: [] for p in prefixes[1:]}
for s, pats in P.items():
    for k, r in pats.items():
        vals = {}
        for p in prefixes:
            f = f'img/{p}{s}.png'
            vals[p] = mean(f, r) if os.path.exists(f) else None
        ref = vals[prefixes[0]]
        line = f"{s+'/'+k:28s}" + ''.join(f"{(' '.join(str(c) for c in vals[p]) if vals[p] else '-'):>16s}" for p in prefixes)
        for p in prefixes[1:]:
            if vals[p] and ref:
                d = math.dist(vals[p], ref); tot[p].append(d); line += f"{d:8.1f}"
            else:
                line += f"{'-':>8s}"
        print(line)
print('mean distance to ' + prefixes[0] + ': ' + '  '.join(f"{p}{sum(v)/max(1,len(v)):.1f}" for p, v in tot.items()))
