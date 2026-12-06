#!/usr/bin/env python3
"""Keeps EXPANSION.md's minutes honest.

Every scene card in EXPANSION.md carries a Budget line (text, lines, walk, broom, activity) and an H line. This script
recomputes H from the Budget line with the same model as BASELINE.md, checks that every card names its interactions,
and rebuilds the budget table between the `budget:begin` / `budget:end` markers.

    python3 docs/story/check_budget.py           # check only: exit 1 on any mismatch
    python3 docs/story/check_budget.py --write   # fill H lines and the budget table in place

Model (BASELINE.md "Method"): reading 450 / 400 / 350 汉字 per minute plus 0.6 / 1.0 / 1.5 s per advanced line; travel at
walk 5.5 m/s and broom cruise 15 m/s times 1.0 / 1.25 / 1.6 for finding and turning; activity minutes as judged on the
card. Baseline minutes per chapter are BASELINE.md's totals.
"""
import re
import sys
from pathlib import Path

DOC = Path(__file__).with_name('EXPANSION.md')
KEYS = ('low', 'mid', 'high')
READ = {'low': (450, 0.6), 'mid': (400, 1.0), 'high': (350, 1.5)}
TRAVEL = {'low': 1.0, 'mid': 1.25, 'high': 1.6}
BASELINE = {'ep1': (9.1, 15.3, 24.6), 'ep2': (24.6, 34.5, 49.6), 'ep3': (13.6, 17.9, 24.1)}
TARGET_TOTAL = 300  # the director's floor, at the mid estimate
READ_SHARE_MAX = 0.6  # reading may not be more than this share of a scene's mid minutes

HEAD = re.compile(r'^#### (ep[123]-\d\d) · (.+)$')
BUDGET = re.compile(r'^- \*\*Budget:\*\* text (\d+) 汉字 / (\d+) lines · walk (\d+) m · broom (\d+) m · '
                    r'activity ([\d.]+) / ([\d.]+) / ([\d.]+) min$')
HLINE = re.compile(r'^- \*\*H:\*\* .*$')
INTER = re.compile(r'^- \*\*Interactions:\*\* (.+)$')


def minutes(han, lines, walk, broom, act):
    out = {}
    for i, k in enumerate(KEYS):
        per_min, adv = READ[k]
        reading = han / per_min + lines * adv / 60
        travel = (walk / 5.5 + broom / 15) / 60 * TRAVEL[k]
        out[k] = (reading, reading + travel + act[i])
    return out


def main(write):
    lines = DOC.read_text(encoding='utf-8').split('\n')
    scenes, errors, cur = [], [], None
    for i, line in enumerate(lines):
        m = HEAD.match(line)
        if m:
            cur = {'id': m.group(1), 'title': m.group(2), 'at': i, 'budget': None, 'h': None, 'inter': None}
            scenes.append(cur)
            continue
        if cur is None:
            continue
        if line.startswith('#'):
            cur = None
            continue
        if (b := BUDGET.match(line)):
            han, n, walk, broom = (int(b.group(j)) for j in range(1, 5))
            act = tuple(float(b.group(j)) for j in range(5, 8))
            cur['budget'] = minutes(han, n, walk, broom, act)
            cur['act'] = act
        elif HLINE.match(line):
            cur['h'] = i
        elif (t := INTER.match(line)):
            cur['inter'] = t.group(1).strip()
    for s in scenes:
        if not s['budget']:
            errors.append(f"{s['id']}: no Budget line in the expected form")
            continue
        if not s['inter']:
            errors.append(f"{s['id']}: no Interactions line")
        if s['act'][1] <= 0:
            errors.append(f"{s['id']}: activity is zero: a scene must be played, not only read")
        reading, mid = s['budget']['mid']
        if reading > READ_SHARE_MAX * mid:
            errors.append(f"{s['id']}: reading {reading:.1f} of {mid:.1f} min (over {READ_SHARE_MAX:.0%})")
        want = '- **H:** ' + ' / '.join(f"{s['budget'][k][1]:.1f}" for k in KEYS) + ' min (low / mid / high)'
        if s['h'] is None:
            errors.append(f"{s['id']}: no H line")
        elif lines[s['h']] != want:
            if write:
                lines[s['h']] = want
            else:
                errors.append(f"{s['id']}: H line says '{lines[s['h']]}', the budget gives '{want}'")
    # the budget table
    rows = ['| chapter | baseline (web steps kept) | new scenes | scenes | total low | total mid | total high |',
            '|---|---:|---:|---:|---:|---:|---:|']
    grand = dict.fromkeys(KEYS, 0.0)
    for ep, base in BASELINE.items():
        mine = [s for s in scenes if s['id'].startswith(ep) and s['budget']]
        new = {k: sum(s['budget'][k][1] for s in mine) for k in KEYS}
        tot = {k: base[j] + new[k] for j, k in enumerate(KEYS)}
        for k in KEYS:
            grand[k] += tot[k]
        rows.append(f"| {ep} | {base[1]:.1f} | {new['mid']:.1f} | {len(mine)} | {tot['low']:.0f} | **{tot['mid']:.0f}** | "
                    f"{tot['high']:.0f} |")
    rows.append(f"| **all** | {sum(b[1] for b in BASELINE.values()):.1f} | "
                f"{grand['mid'] - sum(b[1] for b in BASELINE.values()):.1f} | {len(scenes)} | {grand['low']:.0f} | "
                f"**{grand['mid']:.0f}** | {grand['high']:.0f} |")
    try:
        a = lines.index('<!-- budget:begin -->')
        b = lines.index('<!-- budget:end -->')
    except ValueError:
        errors.append('budget markers missing')
    else:
        if lines[a + 1:b] != rows:
            if write:
                lines[a + 1:b] = rows
            else:
                errors.append('budget table is stale (run with --write)')
    if grand['mid'] < TARGET_TOTAL:
        errors.append(f"mid total {grand['mid']:.0f} min is under {TARGET_TOTAL}")
    if write:
        DOC.write_text('\n'.join(lines), encoding='utf-8')
    for e in errors:
        print('✗', e)
    print(f"{len(scenes)} scenes · total low {grand['low']:.0f} / mid {grand['mid']:.0f} / high {grand['high']:.0f} min"
          f" · {'ok' if not errors else f'{len(errors)} problems'}")
    return 1 if errors else 0


if __name__ == '__main__':
    sys.exit(main('--write' in sys.argv))
