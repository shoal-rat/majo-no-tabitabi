#!/usr/bin/env node
// Where the trees and shrubs of the streamed world stand (docs/systems/woods.md).
//   node tools/map/gen-woods.mjs [--preview=<file.ppm>]
// The bake packs the trees into sixteen ellipses and sprinkles the rest evenly over the open land, with every species
// everywhere. This replants them land by land: woods with bays, tongues, glades and stands of one or two species,
// groves on knolls and in hollows, single old trees, hedgerow and windbreak lines, avenues, willows by the water, pines
// on the cliffs. A baked tree stays where a place, a road scene, a quest or a fix depends on it.
// Reads assets/world (heights, ground data, instances, colliders, prototypes, anchors), data/map (height patch, lands),
// data/gen, data/flora/trees.json. Writes data/flora/woods.bin (zlib) and woods.json: a bit per 4 m cell where baked
// trees go, another for shrubs, the forest floor, and the new plants by tile. systems/world/woods.gd applies them.
// Deterministic: same input, same bytes. Run it again after gen-map.mjs or after a new site.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { landField, patchedHeights } from './relief.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..') + '/';
const W = ROOT + 'assets/world/';
const HALF = 2560, G = 4, N = 1280, TILE = 256;
const arg = (k) => (process.argv.find((a) => a.startsWith(`--${k}=`)) || '').split('=')[1];
const rd = (p) => JSON.parse(fs.readFileSync(p, 'utf8'));
const floats = (p) => { const b = fs.readFileSync(p); return new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength)); };

// ---- numbers -------------------------------------------------------------------------------------------------------
const clamp = (x, a, b) => Math.min(Math.max(x, a), b), lerp = (a, b, t) => a + (b - a) * t;
const ss = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
let seed = 20261223;
function rnd() { seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }
const range = (a, b) => a + (b - a) * rnd();
const bell = () => Math.sqrt(-2 * Math.log(1 - rnd())) * Math.cos(2 * Math.PI * rnd());
function hash(i, j, s) { let h = (Math.imul(i, 374761393) + Math.imul(j, 668265263) + Math.imul(s, 1442695041)) | 0; h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; }
/** Smooth noise of one wavelength (m), about mean 0 and deviation 1. */
function noise(x, z, wl, s) {
	const u = x / wl, v = z / wl, i = Math.floor(u), j = Math.floor(v); let a = u - i, b = v - j; a = a * a * (3 - 2 * a); b = b * b * (3 - 2 * b);
	return (lerp(lerp(hash(i, j, s), hash(i + 1, j, s), a), lerp(hash(i, j + 1, s), hash(i + 1, j + 1, s), a), b) - 0.5) * 4.6;
}
function shuffled(a) { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(rnd() * (i + 1)); const t = a[i]; a[i] = a[j]; a[j] = t; } return a; }
/** Three box passes: a Gaussian of about sigma cells. */
function blur(src, sigma) {
	let a = Float32Array.from(src), b = new Float32Array(N * N); const r = Math.max(1, Math.round(Math.sqrt(4 * sigma * sigma + 1) / 2 - 0.5)), k = 1 / (2 * r + 1);
	for (let pass = 0; pass < 3; pass++) for (const [st, ln] of [[1, N], [N, 1]]) {
		for (let q = 0; q < N; q++) { let s = 0; const o = q * ln; for (let i = -r; i <= r; i++) s += a[o + clamp(i, 0, N - 1) * st]; for (let i = 0; i < N; i++) { b[o + i * st] = s * k; s += a[o + Math.min(i + r + 1, N - 1) * st] - a[o + Math.max(i - r, 0) * st]; } }
		[a, b] = [b, a];
	}
	return a;
}
/** Metres to the nearest cell where on(k) holds (exact Euclidean, two passes of lower envelopes). */
function distance(on) {
	const INF = 1e12, f = new Float64Array(N * N), v = new Int32Array(N), z = new Float64Array(N + 1), d = new Float64Array(N);
	for (let k = 0; k < N * N; k++) f[k] = on(k) ? 0 : INF;
	for (const [st, ln] of [[N, 1], [1, N]]) for (let q = 0; q < N; q++) {
		const o = q * ln; let k = 0; v[0] = 0; z[0] = -INF; z[1] = INF;
		for (let i = 1; i < N; i++) { let s; do { const p = v[k]; s = (f[o + i * st] + i * i - f[o + p * st] - p * p) / (2 * i - 2 * p); } while (s <= z[k] && --k >= 0); k++; v[k] = i; z[k] = s; z[k + 1] = INF; }
		for (let i = 0, m = 0; i < N; i++) { while (z[m + 1] < i) m++; d[i] = (i - v[m]) ** 2 + f[o + v[m] * st]; }
		for (let i = 0; i < N; i++) f[o + i * st] = d[i];
	}
	return Float32Array.from(f, (x) => Math.sqrt(Math.min(x, 1e9)) * G);
}

// ---- the ground ----------------------------------------------------------------------------------------------------
const H = patchedHeights((p) => fs.readFileSync(ROOT + p), zlib.inflateSync), HN = 2561;
const at = (i) => (i + 0.5) * G - HALF, ci = (x) => clamp(Math.floor((x + HALF) / G), 0, N - 1), cell = (x, z) => ci(z) * N + ci(x);
const tileOf = (x, z) => `${Math.floor((x + HALF) / TILE)}_${Math.floor((z + HALF) / TILE)}`;
const Hc = new Float32Array(N * N), slope = new Float32Array(N * N), dirX = new Float32Array(N * N), dirZ = new Float32Array(N * N), way = new Float32Array(N * N), stream = new Float32Array(N * N);
{
	const bank = new Map(), bf = ROOT + 'data/map/banks.bin';   // where the rivers have moved (gen-banks.mjs)
	if (fs.existsSync(bf)) { const b = fs.readFileSync(bf), n = b.readInt32LE(0), q = zlib.inflateSync(b.subarray(4)); for (let i = 0; i < n; i++) bank.set(q.readInt32LE(i * 4), q[n * 4 + i] / 4); }
	const D = fs.readFileSync(W + rd(W + 'world.json').terrain.data.file), half = (o) => { const h = D.readUInt16LE(o), e = (h >> 10) & 31, m = h & 1023; return (h & 0x8000 ? -1 : 1) * (e ? 2 ** (e - 15) * (1 + m / 1024) : m * 2 ** -24); };
	for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
		const k = j * N + i, q = 2 * j * HN + 2 * i; Hc[k] = (H[q] + H[q + 2] + H[q + 2 * HN] + H[q + 2 * HN + 2]) / 4;
		way[k] = Math.min(half((4 * j * N + 2 * i) * 8 + 2), half((4 * j * N + 2 * i + 1) * 8 + 2), half((4 * j * N + 2 * N + 2 * i) * 8 + 2), half((4 * j * N + 2 * N + 2 * i + 1) * 8 + 2));
		stream[k] = bank.get(4 * j * N + 2 * N + 2 * i + 1) ?? half((4 * j * N + 2 * N + 2 * i + 1) * 8 + 4);
	}
	for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { const k = j * N + i, a = (Hc[k + (i < N - 1)] - Hc[k - (i > 0)]) / (2 * G), b = (Hc[k + (j < N - 1 ? N : 0)] - Hc[k - (j > 0 ? N : 0)]) / (2 * G); slope[k] = Math.hypot(a, b); dirX[k] = a; dirZ[k] = b; }
}
// water: everything below the sea's level (the sea, the lake, the brooks), the ponds, the regions' own lakes
const wet = new Uint8Array(N * N), REG = rd(ROOT + 'data/map/regions.json');
for (let k = 0; k < N * N; k++) wet[k] = Hc[k] < 0.3 ? 1 : 0;
{
	const pools = [...rd(ROOT + 'data/map/landforms.json').pools.filter((p) => !p.isle), ...REG.regions.flatMap((r) => [...(r.lakes || []).map((l) => ({ x: l.x, z: l.z, r: l.r + 4, level: l.y })), ...(r.level > 0 ? [{ x: r.centre[0], z: r.centre[1], r: r.r * 1.15, level: r.level }] : [])])];
	for (const p of pools) for (let j = ci(p.z - p.r); j <= ci(p.z + p.r); j++) for (let i = ci(p.x - p.r); i <= ci(p.x + p.r); i++) if (Math.hypot(at(i) - p.x, at(j) - p.z) <= p.r && Hc[j * N + i] < p.level + 0.15) wet[j * N + i] = 1;
}
const mere = distance((k) => wet[k] && Hc[k] > 2);   // m to a pond
const wide = blur(Hc, 5), hollow = wide.map((v, k) => v - Hc[k]), sea = distance((k) => wet[k]);   // m to any water
const land = (k) => Hc[k] > 0.6 && !wet[k];

// ---- the lands -----------------------------------------------------------------------------------------------------
const FIELD = landField(rd(ROOT + 'data/map/lands.json')), SHARE = new Array(N * N / 4);
const PAL = Object.fromEntries(rd(ROOT + 'data/map/lands.json').lands.map((l) => [l.id, [1, 3, 5].map((q) => parseInt(l.ground.slice(q, q + 2), 16))]));
/** The land that owns a point; near a border either neighbour, by its share. */
function landOf(x, z) {
	const k = (ci(z) >> 1) * (N / 2) + (ci(x) >> 1), q = (SHARE[k] ??= FIELD.shares(x, z, 70)); let t = rnd();
	for (const [id, w] of q) { t -= w; if (t <= 0) return FIELD.names[id]; }
	return FIELD.names[q.at(-1)[0]];
}

// What grows in each land. stands: [weight, main, second, third]; edge: metres the baked woods give up (+) or gain (-);
// groves per km2, their size in trees; one: species of single old trees and the distance between them; rows: windbreak
// lines per km2 and their species; rim: small trees at the edge of a wood; flank: the tree line (m) where steep ground is forest.
const RIM = ['hawthorn', 'birch', 'apple', 'broad5'];
const LANDS = {
	home: { stands: [[3, 'oak', 'broad1', 'birch'], [3, 'broad3', 'broad2', 'cherry'], [2, 'beech', 'broad4', 'broad1']], edge: 4, groves: 26, size: [9, 30], one: ['oak', 'broad3'], gap: 105, rows: 4, row: ['poplar'], rim: ['hawthorn', 'cherry', 'apple', 'birch'] },
	heather: { flank: 110, stands: [[3, 'birch', 'birch', 'pine3'], [1, 'pine3', 'birch', 'hawthorn']], edge: 26, groves: 9, size: [5, 13], one: ['hawthorn', 'stonepine'], gap: 120, rows: 0, rim: ['hawthorn', 'birch'] },
	hay: { stands: [[3, 'oak', 'broad3', 'broad1'], [1, 'poplar', 'broad5', 'broad2']], edge: 16, groves: 11, size: [6, 18], one: ['oak', 'broad3', 'poplar'], gap: 120, rows: 15, row: ['poplar', 'poplar', 'broad5'], rim: ['hawthorn', 'apple', 'broad5'] },
	steppe: { stands: [[2, 'broad5', 'birch', 'poplar'], [2, 'birch', 'broad5', 'pine3']], edge: 40, groves: 7, size: [5, 15], one: ['broad5', 'poplar', 'hawthorn'], gap: 165, rows: 5, row: ['poplar'], rim: ['hawthorn', 'birch'] },
	birch: { flank: 120, stands: [[5, 'birch', 'birch', 'pine3'], [1, 'pine3', 'birch', 'broad5']], edge: -6, groves: 34, size: [14, 48], one: ['birch', 'pine3'], gap: 90, rows: 0, rim: ['birch', 'birch', 'hawthorn'] },
	pass: { flank: 150, stands: [[3, 'pine3', 'pine1', 'birch'], [1, 'birch', 'pine3', 'maple2']], edge: 10, groves: 15, size: [4, 13], one: ['pine3', 'stonepine'], gap: 80, rows: 0, rim: ['birch', 'hawthorn'], small: 0.78 },
	avenue: { stands: [[3, 'ginkgo2', 'ginkgo1', 'maple3'], [2, 'maple1', 'maple3', 'ginkgo1'], [1, 'maple2', 'maple1', 'oak']], edge: 4, groves: 24, size: [8, 30], one: ['ginkgo2', 'maple1'], gap: 100, rows: 5, row: ['ginkgo2', 'maple1'], rim: ['maple2', 'maple3', 'hawthorn'], avenue: ['ginkgo2', 'maple1'] },
	alpine: { flank: 168, stands: [[5, 'pine2', 'pine1', 'pine2'], [1, 'pine1', 'birch', 'pine2']], edge: -8, groves: 32, size: [8, 38], one: ['pine2', 'pine1'], gap: 75, rows: 0, rim: ['pine1', 'birch'] },
	lakeside: { stands: [[3, 'broad4', 'broad2', 'willow1'], [2, 'birch', 'willow2', 'broad4']], edge: 0, groves: 18, size: [6, 22], one: ['willow2', 'broad4', 'oak'], gap: 110, rows: 0, rim: ['willow1', 'birch', 'hawthorn'] },
	vale: { stands: [[3, 'cherry', 'cherry', 'apple'], [1, 'broad2', 'cherry', 'maple3']], edge: 8, groves: 26, size: [7, 26], one: ['cherry', 'cherry', 'oak'], gap: 85, rows: 0, rim: ['cherry', 'hawthorn', 'apple'], orchards: 9 },
	deepwood: { flank: 150, stands: [[3, 'beech', 'oak', 'beech'], [1, 'oak', 'beech', 'broad2']], edge: -10, groves: 26, size: [10, 40], one: ['oak', 'beech'], gap: 95, rows: 0, rim: ['hawthorn', 'broad2'], keep: true },
	cinder_crown: { flank: 120, stands: [[1, 'pine3', 'pine1', 'birch']], edge: 30, groves: 5, size: [4, 10], one: ['pine3'], gap: 150, rows: 0, rim: ['birch'], small: 0.7 },
	hollow_cedars: { flank: 999, stands: [[4, 'cedar', 'cedar', 'maple3'], [1, 'beech', 'cedar', 'maple2'], [1, 'pine2', 'cedar', 'beech']], edge: -24, groves: 30, size: [6, 22], one: ['cedar'], gap: 70, rows: 0, rim: ['maple3', 'hawthorn', 'birch'],
		giants: { sp: 'cedar', gap: 19, tall: [40, 61], from: 175 } },   // the old ones: how far apart, how tall (m), how far from the brook
	calf_water: { flank: 140, stands: [[1, 'pine2', 'pine1', 'pine2']], edge: 20, groves: 6, size: [4, 11], one: ['pine2'], gap: 130, rows: 0, rim: ['pine1'], small: 0.7 },
	organ_shore: { stands: [[1, 'stonepine', 'pine3', 'stonepine']], edge: 20, groves: 9, size: [4, 11], one: ['stonepine'], gap: 100, rows: 0, rim: ['hawthorn'] },
	painted_downs: { stands: [[1, 'stonepine', 'stonepine', 'hawthorn']], edge: 40, groves: 3, size: [3, 7], one: ['stonepine'], gap: 190, rows: 0, rim: ['hawthorn'], small: 0.85 },
	white_combs: { stands: [[1, 'stonepine', 'stonepine', 'pine3']], edge: 40, groves: 6, size: [4, 12], one: ['stonepine'], gap: 150, rows: 0, rim: ['hawthorn'] },
	glass_flats: { stands: [[1, 'willow1', 'birch', 'birch']], edge: 40, groves: 2, size: [3, 6], one: ['willow1'], gap: 200, rows: 0, rim: ['willow1'] },
	lampwick_fen: { stands: [[2, 'willow1', 'willow2', 'birch'], [1, 'birch', 'willow2', 'broad5']], edge: 12, groves: 16, size: [4, 14], one: ['willow2'], gap: 90, rows: 0, rim: ['willow1', 'birch'] },
	sky_stair: { stands: [[1, 'ginkgo1', 'cherry', 'apple']], edge: 400, groves: 4, size: [3, 7], one: ['ginkgo2', 'cherry'], gap: 120, rows: 0, rim: ['apple', 'cherry'] },   // the terraces lie open
};
// height in metres: low and high of a grown tree among others, and of one that stands alone
const TALL = {
	oak: [11, 15, 17.5], beech: [14, 19, 21], broad1: [9, 13, 14], broad2: [10, 14, 15], broad3: [11, 15.5, 18], broad4: [9, 12.5, 14], broad5: [11, 15, 16.5], birch: [11, 16, 16.5],
	maple1: [10, 13.5, 15.5], maple2: [9, 12, 13.5], maple3: [8.5, 12, 14], ginkgo1: [12, 16.5, 18], ginkgo2: [14, 19, 23], willow1: [7, 9.5, 11], willow2: [7, 9.5, 11.5], pine1: [11, 18, 19], pine2: [14, 24, 25],
	cedar: [15, 27, 31], pine3: [11, 15.5, 17], stonepine: [9, 13, 15], poplar: [16, 24, 25], cherry: [6.8, 9.5, 11.5], apple: [4.4, 5.8, 6.4], hawthorn: [4, 5.8, 6.4],
};
const KIT = rd(ROOT + 'data/flora/trees.json').species;
const SLIM = { birch: 1.5, poplar: 1.15, pine1: 1.25, pine2: 1.25, broad5: 1.2, ginkgo1: 1.1, ginkgo2: 1.1 };   // slim trees stand further apart than their crowns ask for
const tall = (sp) => KIT[sp].height, crown = (sp) => (KIT[sp].R[0] + KIT[sp].R[2]) / 2 * (SLIM[sp] ?? 1);
for (const sp in TALL) if (!KIT[sp]) throw new Error('no body for ' + sp);

// ---- the baked plants ----------------------------------------------------------------------------------------------
const PROTO = Object.fromEntries(rd(W + 'protos.json').protos.map((p) => [p.id, p]));
const BUSH = ['flora_bush1', 'flora_bush3', 'flora_bushBerry'], isTree = (id) => PROTO[id]?.def?.kind === 'tree' && !id.endsWith('_detail');
const baked = [], hedges = [], walls = new Map();   // walls: the field walls and rail fences by 4 m cell, each [x, z, along x, along z, half its length]
for (const c of rd(W + 'instances.json').chunks) {
	const b = fs.readFileSync(W + 'instances/' + c.file);
	for (const k of c.blocks) {
		const t = isTree(k.proto), s = BUSH.includes(k.proto), hd = k.proto === 'flora_hedge', wl = k.proto === 'flora_drywall' || k.proto === 'flora_fence'; if (!(t || s || hd || wl) || k.stride !== 20) continue;
		for (let i = 0; i < k.count; i++) { const o = k.offset + i * 80, f = (q) => b.readFloatLE(o + q * 4), x = f(3), z = f(11); if (wl) { const l = Math.hypot(f(0), f(8)) || 1, key = `${Math.floor(x / 4)},${Math.floor(z / 4)}`; (walls.get(key) ?? walls.set(key, []).get(key)).push([x, z, f(0) / l, f(8) / l, l * (k.proto === 'flora_fence' ? 1.57 : 1.35)]); } else if (hd) hedges.push([x, z]); else baked.push({ x, z, s: Math.hypot(f(1), f(5), f(9)), id: k.proto, tree: t }); }
	}
}
const trees = baked.filter((q) => q.tree);

// ---- what stays and what keeps clear -------------------------------------------------------------------------------
const fix = new Uint8Array(N * N), clr = new Uint8Array(N * N), tight = new Uint8Array(N * N);   // fix: the baked plants stay; clr: no new ones; tight: not even an avenue
function disc(x, z, r, m) { if (Math.abs(x) >= HALF || Math.abs(z) >= HALF) return; for (let j = ci(z - r); j <= ci(z + r); j++) for (let i = ci(x - r); i <= ci(x + r); i++) if ((at(i) - x) ** 2 + (at(j) - z) ** 2 <= (r + 1.5) ** 2) m[j * N + i] = 1; }
const put = (x, z, r, c) => { if (r > 0) disc(x, z, r, fix); disc(x, z, c, clr); disc(x, z, Math.max(3.5, c * 0.45 - 2), tight); };
function line(p, r, c) { for (let q = 1; q < p.length; q++) { const [a, b] = [p[q - 1], p[q]], k = Math.max(1, Math.floor(Math.hypot(b[0] - a[0], b[1] - a[1]) / G)); for (let t = 0; t <= k; t++) put(lerp(a[0], b[0], t / k), lerp(a[1], b[1], t / k), r, c); } }
const num = (v) => typeof v === 'number';
function xz(o) {
	if (Array.isArray(o)) return o.length >= 2 && o.length <= 4 && o.every(num) ? [o[0], o.length > 2 ? o[2] : o[1]] : null;
	if (o && typeof o === 'object') { if (num(o.x) && num(o.z)) return [o.x, o.z]; for (const k of ['centre', 'center', 'pos', 'at', 'p', 'c']) if (k in o) { const q = xz(o[k]); if (q) return q; } }
	return null;
}
function walk(o, r, c) { const q = xz(o); if (q && Math.max(Math.abs(q[0]), Math.abs(q[1])) > 3) put(q[0], q[1], r, c); if (Array.isArray(o) && q) return; for (const v of Object.values(o)) if (v && typeof v === 'object') walk(v, r, c); }
function poly(o, r, c) { if (Array.isArray(o) && o.length > 1 && o.every(xz)) line(o.map(xz), r, c); else if (o && typeof o === 'object') for (const v of Object.values(o)) poly(v, r, c); }
const A = rd(W + 'anchors.json');
walk(A.anchors, 9, 15);
for (const p of Object.values(A.poi)) { const q = xz(p); if (q) put(...q, (p.r ?? 10) + 6, (p.r ?? 10) + 12); }
for (const p of Object.values(A.places)) { const r = Math.hypot(p.size[0], p.size[2]) / 2; put(...xz(p), r + 6, r + 12); }
for (const [f, r] of [['landmarks', 22], ['wilds', 12], ['camps', 20], ['placements', 10], ['waysides', 14], ['errands', 10], ['journey-map', 12]]) walk(rd(ROOT + `data/gen/${f}.json`), r, r + 7);
walk(rd(ROOT + 'data/wilds_sites.json'), 14, 21);
for (const dir of ['data/story', 'data/byways', 'data/map/sites']) if (fs.existsSync(ROOT + dir)) for (const f of fs.readdirSync(ROOT + dir, { recursive: true })) if (String(f).endsWith('.json')) walk(rd(ROOT + dir + '/' + f), 7, 12);
for (const f of ['camp_goals.json', 'shops.json', 'winds.json']) if (fs.existsSync(ROOT + 'data/' + f)) walk(rd(ROOT + 'data/' + f), 10, 16);
for (const m of fs.readFileSync(ROOT + 'systems/windbells/roads.gd', 'utf8').matchAll(/"(?:path|inner)": *\[(.*?)\]/gs)) line([...m[1].matchAll(/Vector2\((-?[\d.]+), *(-?[\d.]+)\)/g)].map((q) => [+q[1], +q[2]]), 6, 11);
function sources(d) { return fs.readdirSync(ROOT + d, { recursive: true }).filter((f) => String(f).endsWith('.gd')).map((f) => fs.readFileSync(ROOT + d + '/' + f, 'utf8')); }
for (const s of [...sources('systems'), ...sources('tests')]) for (const m of s.matchAll(/Vector3\((-?\d{3,4}(?:\.\d+)?), *-?[\d.]+, *(-?\d+(?:\.\d+)?)\)|Vector2\((-?\d{3,4}(?:\.\d+)?), *(-?\d+(?:\.\d+)?)\)/g)) put(+(m[1] ?? m[3]), +(m[2] ?? m[4]), 7, 12);
for (const rows of Object.values(rd(ROOT + 'data/world_fixes.json').instances)) for (const r of rows) if (r.at && !r.offset) put(r.at[0], r.at[1], 0, 5);
for (const [x, z] of [[2074.27, -21.67], [-532.3, 377.8], [-439.18, 144.447], [470, 230], [-2175.24, -218.16], [-2200.13, -208.52]]) put(x, z, 7, 14);   // the gecko's tree, a photographed birch, trees that tests name
const HOME = '18_10';   // the orchard of the village is indexed after its baked trees (systems/world/window_trim.gd)
const site = (k) => clr[k] || Hc[k] < 1.0;
const roadside = (k) => way[k] < 5.2;
// what the regions' places ask for (data/regions.json, by hand): ways kept open, trees of their own
const PLACES = Object.values(rd(ROOT + 'data/regions.json')).filter((r) => r && typeof r === 'object');
for (const r of PLACES) for (const line of r.ways ?? []) for (let i = 1; i < line.length; i++) {
	const [a, b] = [line[i - 1], line[i]], n = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 2);
	for (let q = 0; q <= n; q++) for (let u = -6; u <= 6; u += 3) for (let v = -6; v <= 6; v += 3) { const k = cell(lerp(a[0], b[0], q / n) + u, lerp(a[1], b[1], q / n) + v); way[k] = 0; fix[k] = 0; }
}
for (const r of PLACES) for (const [cx, cz, rr] of [...(r.open ? [[...r.site, r.open]] : []), ...(r.glades ?? [])]) for (let u = -rr; u <= rr; u += 3) for (let v = -rr; v <= rr; v += 3) if (Math.hypot(u, v) <= rr) { const k = cell(cx + u, cz + v); way[k] = 0; fix[k] = 0; }   // open: m round the site without a trunk; glades: [x, z, r] more of them
// the footpaths (data/map/trails.json): no trunk nearer than about 3 m, branches may meet over them
if (fs.existsSync(ROOT + 'data/map/trails.json')) for (const { pts: p } of rd(ROOT + 'data/map/trails.json').trails) for (let i = 1; i < p.length; i++) {
	const [a, b] = [p[i - 1], p[i]], n = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 2);
	for (let q = 0; q <= n; q++) for (let u = -1.8; u <= 2; u += 1.8) for (let v = -1.8; v <= 2; v += 1.8) way[cell(lerp(a[0], b[0], q / n) + u, lerp(a[1], b[1], q / n) + v)] = 0;
}
const stays = (q) => fix[cell(q.x, q.z)] || tileOf(q.x, q.z) === HOME;

// ---- woods: the baked ones with a new outline ----------------------------------------------------------------------
const count = new Float32Array(N * N); for (const q of trees) count[cell(q.x, q.z)] += 1;
const dense = blur(count, 3), isWood = (k) => dense[k] / 16 * 1e4 > 120;
const out = distance(isWood), into = distance((k) => !isWood(k)), sd0 = out.map((v, k) => (v > 0 ? v : -into[k]));   // metres outside a baked wood (- inside)
const sd = new Float32Array(N * N);
{
	const give = new Float32Array(N * N); for (let k = 0; k < N * N; k++) if (sd0[k] < 170) give[k] = LANDS[landOf(at(k % N), at(Math.floor(k / N)))].edge;
	const soft = blur(give, 8);
	for (let k = 0; k < N * N; k++) { const x = at(k % N), z = at(Math.floor(k / N)), n = 44 * noise(x, z, 210, 5) + 20 * noise(x, z, 95, 6) + 8 * noise(x, z, 38, 7); sd[k] = sd0[k] + (n + soft[k] + 34 * ss(-1, 2.5, -hollow[k]) - 17) * Math.exp(-((sd0[k] / 120) ** 2)); }
}
// Steep ground was never mown: the flanks of the mountains carry forest up to a ragged tree line. It keeps to the ribs;
// the gullies between them stay open, where snow slides every winter.
{
	const steep = blur(slope, 3), rib = blur(hollow, 1.5);
	for (let k = 0; k < N * N; k++) {
		if (Hc[k] < 16 || steep[k] < 0.26) continue;
		const x = at(k % N), z = at(Math.floor(k / N)), line = LANDS[landOf(x, z)].flank; if (!line) continue;
		const y = Hc[k] + 11 * noise(x, z, 70, 61), full = ss(0.26, 0.46, steep[k]) * ss(16, 34, y) * (1 - ss(line - 30, line + 6, y));
		sd[k] = Math.min(sd[k], 24 - 58 * (full - 0.62 * ss(0.15, 1.3, rib[k]) + 0.13 * noise(x, z, 64, 62)));
	}
}
// Summits are bald: grass where the wind keeps the trees down, and a view for whoever comes up.
const balds = [];
{
	const top = blur(Hc, 2), far = Math.round(60 / G);
	for (let j = far; j < N - far; j++) for (let i = far; i < N - far; i++) {
		const k = j * N + i; if (sd[k] > 0 || Hc[k] < 24) continue; let peak = true;
		for (let v = -far; v <= far && peak; v += 3) for (let u = -far; u <= far; u += 3) if (top[k + v * N + u] > top[k] + 0.02) { peak = false; break; }
		if (peak && balds.every((q) => Math.hypot(q[0] - at(i), q[1] - at(j)) > 70)) balds.push([at(i), at(j), range(20, 30)]);
	}
	for (const [x, z, r] of balds) for (let j = ci(z - 60); j <= ci(z + 60); j++) for (let i = ci(x - 60); i <= ci(x + 60); i++) { const k = j * N + i; sd[k] = Math.max(sd[k], r - Math.hypot(at(i) - x, at(j) - z) + 6 * noise(at(i), at(j), 22, 63)); }
}
// glades: round clearings deep in the woods, one in three around a single old tree
const glades = [];
for (const k of shuffled([...sd.keys()].filter((q) => sd[q] < -26 && !clr[q]))) { const x = at(k % N), z = at(Math.floor(k / N)); if (glades.every((g) => Math.hypot(g[0] - x, g[1] - z) > 92)) glades.push([x, z, range(9, 17)]); if (glades.length >= 90) break; }
for (const [x, z, r] of glades) for (let j = ci(z - 40); j <= ci(z + 40); j++) for (let i = ci(x - 40); i <= ci(x + 40); i++) { const k = j * N + i, d = Math.hypot(at(i) - x, at(j) - z) + 3 * noise(at(i), at(j), 14, 9); sd[k] = Math.max(sd[k], r - d); }

// ---- planting ------------------------------------------------------------------------------------------------------
const grid = new Map(), add = [];   // every standing tree by 10 m cell: [x, z, crown radius]
const key = (a, b) => a * 4096 + b;
function stand(x, z, r) { const k = key(Math.floor(x / 10) + 2048, Math.floor(z / 10) + 2048); (grid.get(k) ?? grid.set(k, []).get(k)).push([x, z, r]); }
function room(x, z, r, close) { const a = Math.floor(x / 10) + 2048, b = Math.floor(z / 10) + 2048; for (let i = a - 2; i <= a + 2; i++) for (let j = b - 2; j <= b + 2; j++) for (const [u, v, q] of grid.get(key(i, j)) ?? []) if ((u - x) ** 2 + (v - z) ** 2 < Math.max(2.4, close * (r + q)) ** 2) return false; return true; }
/** Hills cut into paddies (data/map/regions.json rows with a cut): nothing is planted into the water. */
const cuts = fs.existsSync(ROOT + 'data/map/regions.json') ? rd(ROOT + 'data/map/regions.json').regions.filter((r) => r.cut).map((r) => {
	const b = zlib.inflateSync(fs.readFileSync(ROOT + 'data/map/' + r.cut.file)), c = r.cut;
	return (x, z) => { const i = Math.round((x - c.x0) / c.cell), j = Math.round((z - c.z0) / c.cell); return i >= 0 && j >= 0 && i < c.nx && j < c.nz && b.readInt16LE((j * c.nx + i) * 4 + 2) > 40; };
}) : [];
/** A wall or a fence within r metres of a spot. */
function walled(x, z, r) {
	const a = Math.floor(x / 4), b = Math.floor(z / 4);
	for (let i = a - 1; i <= a + 1; i++) for (let j = b - 1; j <= b + 1; j++) for (const [u, v, p, q, l] of walls.get(`${i},${j}`) ?? []) { const t = clamp((x - u) * p + (z - v) * q, -l, l); if (Math.hypot(x - u - p * t, z - v - q * t) < r) return true; }
	return false;
}
/** Room for a root: dry ground, and not steeper than such a plant holds on to (tests/test_woods.gd asks the same). */
function holds(x, z, evergreen) {
	if (cuts.some((c) => c(x, z))) return false;
	const h = (a, b) => { const u = (a + HALF) / 2, v = (b + HALF) / 2, i = Math.min(Math.floor(u), HN - 2), j = Math.min(Math.floor(v), HN - 2), f = u - i, g = v - j, k = j * HN + i; return lerp(lerp(H[k], H[k + 1], f), lerp(H[k + HN], H[k + HN + 1], f), g); };
	if (h(x, z) < 0.7) return false;
	for (const e of [1, 2.5]) if (1 / Math.hypot(1, (h(x + e, z) - h(x - e, z)) / (2 * e), (h(x, z + e) - h(x, z - e)) / (2 * e)) < (evergreen ? 0.55 : 0.68)) return false;
	return true;
}
const cellOK = (k, steep, near) => !(near ? tight[k] || Hc[k] < 1.0 : site(k)) && slope[k] < steep && Hc[k] < 176;
/** Plants one tree of height h (m) unless something is in the way. close: how far crowns keep apart, 1 = they just touch. */
function plant(x, z, sp, h, close, why, near = false) {
	const k = cell(x, z), s = h / tall(sp), r = crown(sp) * s; if (Math.max(Math.abs(x), Math.abs(z)) > HALF - 8 || !cellOK(k, KIT[sp].evergreen ? 1.35 : 0.8, near) || (!near && roadside(k)) || tileOf(x, z) === HOME || !holds(x, z, KIT[sp].evergreen) || !room(x, z, r, close) || walled(x, z, 1.5 + Math.max(0, (KIT[sp].trunkR ?? 0.3) * s - 0.3))) return false;
	stand(x, z, r); add.push({ x, z, sp, s, why }); return true;
}
for (const q of trees) if (stays(q)) stand(q.x, q.z, crown(q.id.slice(6)in KIT ? q.id.slice(6) : 'broad1') * q.s);
const grown = (sp, t, L) => lerp(TALL[sp][0], TALL[sp][1], clamp(t, 0, 1)) * (L.small ?? 1);
/** The stand at a point: neighbouring trees share it, a few strangers come in. */
function species(x, z, L) { const tot = L.stands.reduce((a, b) => a + b[0], 0); let t = clamp(0.5 + noise(x, z, 150, 21) * 0.24 + noise(x, z, 47, 22) * 0.07, 0, 0.999) * tot; const S = L.stands.find((q) => (t -= q[0]) < 0) ?? L.stands[0], u = rnd(); return u < 0.74 ? S[1] : u < 0.94 ? S[2] : S[3]; }
const cliff = (k) => sea[k] < 75 && Hc[k] > 9;

// 0 the trees that belong to a region's place
for (const r of [...PLACES, ...rd(ROOT + 'data/camp_goals.json').CAMPS]) for (const [x, z, sp, h] of r.trees ?? []) { const s = h / tall(sp); stand(x, z, crown(sp) * s); add.push({ x, z, sp, s, why: 'place' }); }

// the old giants of a land: many by the brook, fewer further off, none so near that two crowns grow into each other
const giants = [];
for (const k of shuffled([...sd.keys()].filter((q) => land(q) && slope[q] < 0.85 && stream[q] < 260 && !clr[q]))) {
	const x = at(k % N) + range(-1.9, 1.9), z = at(Math.floor(k / N)) + range(-1.9, 1.9), id = landOf(x, z), g = LANDS[id].giants; if (!g || stream[k] > g.from * (0.45 + 0.75 * rnd()) || giants.some((q) => Math.hypot(q[0] - x, q[1] - z) < g.gap * (0.8 + 0.5 * hash(Math.round(x), Math.round(z), 71)))) continue;
	if (plant(x, z, g.sp, lerp(g.tall[0], g.tall[1], rnd() ** 1.4), 0.55, 'giant')) giants.push([x, z]);
}

// 1 the avenue: pairs along the main road where the land asks for it
const road = [];
{
	const p = A.roads.find((r) => r.id === 'crossing').pts.map((q) => [q[0], q.at(-1)]);
	for (let i = 1; i < p.length; i++) { const [a, b, c, d] = [p[Math.max(i - 2, 0)], p[i - 1], p[i], p[Math.min(i + 1, p.length - 1)]], n = Math.ceil(Math.hypot(c[0] - b[0], c[1] - b[1]) / 1.5); for (let q = 0; q < n; q++) { const t = q / n, f = (k) => 0.5 * (2 * b[k] + (c[k] - a[k]) * t + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t ** 3); road.push([f(0), f(1)]); } }
	let s = 0, next = 0;
	for (let i = 1; i < road.length - 1; i++) {
		const [x, z] = road[i]; s += Math.hypot(x - road[i - 1][0], z - road[i - 1][1]); if (s < next) continue; next = s + 9.5;
		const L = LANDS[landOf(x, z)]; if (!L.avenue || noise(s, 0, 210, 31) < -1.15) continue;
		const tx = road[i + 1][0] - road[i - 1][0], tz = road[i + 1][1] - road[i - 1][1], l = Math.hypot(tx, tz), sp = L.avenue[noise(s, 9, 160, 32) > 0 ? 0 : 1];
		for (const side of [-1, 1]) for (let o = 4.6; o < 9; o += 0.6) { const u = x - tz / l * side * o, v = z + tx / l * side * o; if (way[cell(u, v)] >= 5 && way[cell(u, v)] < 9) { plant(u, v, sp, grown(sp, range(0.35, 0.75), L), 0.5, 'avenue', true); break; } }
	}
}
const verge = distance((() => { const m = new Uint8Array(N * N); for (const [x, z] of road) m[cell(x, z)] = 1; return (k) => m[k]; })());
const along = (x, z) => { let b = 0, d = 1e9; for (let i = 0; i < road.length; i += 12) { const q = (road[i][0] - x) ** 2 + (road[i][1] - z) ** 2; if (q < d) { d = q; b = i; } } return b * 1.5; };
/** The road breathes: closed stretches under trees, then an open view. > 0 closed, < 0 open, 0 away from the road. */
const breath = (k) => (verge[k] > 85 ? 0 : (noise(along(at(k % N), at(Math.floor(k / N))), 3, 190, 33) + 0.25) * (1 - ss(45, 85, verge[k])));

// 2 single old trees: on the swells of the open land, one at the middle of some glades
const lone = [];
for (const [x, z] of glades.filter((_, i) => i % 3 === 0)) { const L = LANDS[landOf(x, z)], sp = L.one[0]; if (plant(x, z, sp, TALL[sp][2] * range(0.95, 1.1), 0.7, 'lone')) lone.push([x, z]); }
for (const k of shuffled([...sd.keys()].filter((q) => sd[q] > 42 && land(q) && slope[q] < 0.3 && hollow[q] < 0.25 && !cliff(q)))) {
	const x = at(k % N) + range(-2, 2), z = at(Math.floor(k / N)) + range(-2, 2), L = LANDS[landOf(x, z)]; if (lone.some((q) => Math.hypot(q[0] - x, q[1] - z) < L.gap)) continue;
	const sp = L.one[Math.floor(rnd() ** 1.6 * L.one.length)]; if (plant(x, z, sp, TALL[sp][2] * range(0.86, 1.08) * (L.small ?? 1), 1.3, 'lone')) lone.push([x, z]);
}

// 3 lines: standards in the field hedges, poplar windbreaks, willows by the water
for (const [x, z] of hedges) if (hash(Math.round(x), Math.round(z), 41) < 0.2) { const L = LANDS[landOf(x, z)], sp = hash(Math.round(x), Math.round(z), 42) < 0.7 ? L.one[0] : L.rim[0]; if (TALL[sp][0] > 6) plant(x, z, sp, grown(sp, range(0, 0.6), L), 0.95, 'hedgerow'); }
const lines = [];
for (const k of shuffled([...sd.keys()].filter((q) => sd[q] > 60 && land(q) && slope[q] < 0.24 && hollow[q] < 0.8 && verge[q] > 28))) {
	const x = at(k % N), z = at(Math.floor(k / N)), L = LANDS[landOf(x, z)]; if (!L.rows || lines.some((q) => Math.hypot(q[0] - x, q[1] - z) < 1000 / Math.sqrt(L.rows) * 0.72)) continue;
	const grain = 0.3 + 0.35 * noise(x, z, 900, 43) + (rnd() < 0.35 ? Math.PI / 2 : 0), n = Math.round(range(9, 17)), sp = L.row[Math.floor(rnd() * L.row.length)], gap = 2.1 * crown(sp) * TALL[sp][1] / tall(sp) * 1.05; let c = 0;
	for (let i = 0; i < n; i++) { const d = (i - n / 2) * gap; if (rnd() < 0.94 && plant(x + Math.cos(grain) * d + range(-0.4, 0.4), z + Math.sin(grain) * d + range(-0.4, 0.4), sp, grown(sp, 0.55 + 0.25 * bell() * 0.5, L), 0.8, 'row')) c++; }
	if (c > 4) lines.push([x, z, c]);
}
for (const k of shuffled([...sd.keys()].filter((q) => land(q) && slope[q] < 0.72 && (mere[q] < 13 || (Hc[q] > 1.0 && Hc[q] < 5.5 && sea[q] < 17 && (stream[q] < 40 || Math.hypot(at(q % N) - 120, at(Math.floor(q / N)) - 400) < 260)))))) {
	const x = at(k % N) + range(-2, 2), z = at(Math.floor(k / N)) + range(-2, 2); if (noise(x, z, 62, 44) < 0.15) continue; const L = LANDS[landOf(x, z)], cold = L === LANDS.alpine || L === LANDS.pass, sp = cold ? (rnd() < 0.6 ? 'birch' : 'pine1') : rnd() < 0.72 ? (rnd() < 0.5 ? 'willow1' : 'willow2') : 'birch';
	plant(x, z, sp, grown(sp, range(0, 1), L), 0.78, 'water');
}

// 4 the woods themselves, from the great trees down to the saplings
const inWood = (k) => sd[k] < 0 && land(k), order = shuffled([...sd.keys()].filter(inWood));
const bare = (k) => (LANDS_KEEP[k] ? 1 : 0), LANDS_KEEP = new Uint8Array(N * N);   // woods the bake already planted well (the old beeches) keep their trees
for (const q of trees) { const k = cell(q.x, q.z); if (sd[k] < -6 && sd0[k] < -10 && LANDS[landOf(q.x, q.z)].keep && q.id === 'flora_beech') LANDS_KEEP[k] = 1; }
for (const q of trees) if (!stays(q) && bare(cell(q.x, q.z))) stand(q.x, q.z, crown(q.id.slice(6)) * q.s);
for (const [round, chance, close, lo, hi] of [[0, 0.10, 0.86, 0.95, 1.2], [1, 1, 0.66, 0.25, 0.85], [2, 1, 0.66, -0.1, 0.5]]) for (const k of order) {
	if (rnd() > chance || (round === 0 && sd[k] > -14)) continue;
	const x = at(k % N) + range(-2, 2), z = at(Math.floor(k / N)) + range(-2, 2), L = LANDS[landOf(x, z)]; let sp = species(x, z, L); if (cliff(k) && !KIT[sp].conifer && rnd() < 0.7) sp = 'stonepine'; if (Hc[k] > 105 && !KIT[sp].conifer && sp !== 'birch') sp = 'pine2';
	if (slope[k] > 0.62 && !KIT[sp].evergreen && !(sp === 'birch' && slope[k] < 0.8)) sp = Hc[k] > 60 ? 'pine2' : 'pine3';
	if (slope[k] > 0.95 && rnd() < 0.4) continue;
	const deep = ss(0, 34, -sd[k]), up = (1 - 0.4 * ss(110, 172, Hc[k])) * (1 - 0.22 * ss(0.7, 1.3, slope[k])); plant(x, z, sp, grown(sp, lo + (hi - lo) * rnd(), L) * lerp(0.72, 1, deep) * up, close, 'wood');
}
for (const k of order) if (rnd() < 0.30 && noise(at(k % N), at(Math.floor(k / N)), 40, 23) > 0.1) { const x = at(k % N) + range(-2, 2), z = at(Math.floor(k / N)) + range(-2, 2), L = LANDS[landOf(x, z)], sp = L.rim[Math.floor(rnd() * L.rim.length)]; plant(x, z, sp, grown(sp, 0, L) * range(0.42, 0.62), 0.55, 'sapling'); }

// 5 the rim: small trees from 1 to 14 m outside a wood, with gaps
for (const k of shuffled([...sd.keys()].filter((q) => sd[q] > 0 && sd[q] < 14 && land(q)))) { const x = at(k % N) + range(-2, 2), z = at(Math.floor(k / N)) + range(-2, 2); if (noise(x, z, 52, 24) < -0.2 || rnd() > 0.5) continue; const L = LANDS[landOf(x, z)], sp = L.rim[Math.floor(rnd() * L.rim.length)]; plant(x, z, sp, grown(sp, range(-0.2, 0.7), L) * lerp(0.8, 0.5, sd[k] / 14), 0.72, 'rim'); }

// 6 groves: on knolls and in hollows, along the contour, high in the middle, one or two species each; more of them where the road closes in
const groves = [], will = (k) => 0.55 * noise(at(k % N), at(Math.floor(k / N)), 240, 1) + 0.35 * noise(at(k % N), at(Math.floor(k / N)), 80, 2) + 0.35 * Math.min(1, Math.abs(hollow[k]) / 1.6) + 0.85 * breath(k) + (cliff(k) ? 0.3 : 0);
const seats = [...sd.keys()].filter((q) => sd[q] > 26 && land(q) && !clr[q] && slope[q] < 0.55 && will(q) > 0.1).map((q) => [q, will(q) + bell() * 0.45]).sort((a, b) => b[1] - a[1]);
for (const [k] of seats) {
	const x = at(k % N), z = at(Math.floor(k / N)), L = LANDS[landOf(x, z)], apart = 1000 / Math.sqrt(L.groves) * 0.62; if (groves.some((g) => Math.hypot(g[0] - x, g[1] - z) < Math.max(apart, 34)) || lone.some((q) => Math.hypot(q[0] - x, q[1] - z) < 30)) continue;
	const n = Math.round(lerp(L.size[0], L.size[1], rnd() ** 1.7)), S = L.stands[Math.floor(rnd() ** 1.3 * L.stands.length)], coast = cliff(k), high = Hc[k] > 105; let [, main, second] = S; if (coast && !KIT[main].conifer) [main, second] = ['stonepine', rnd() < 0.5 ? 'pine3' : 'hawthorn']; if (high && !KIT[main].conifer) [main, second] = ['pine2', 'birch'];
	const rm = crown(main) * grown(main, 0.5, L) / tall(main), a = Math.sqrt(n * 2.0) * rm * 0.98, el = range(1, 1.8), th = Math.atan2(dirX[k], -dirZ[k]) + bell() * 0.35; let c = 0; const from = add.length;
	for (let q = 0; q < n * 16 && c < n; q++) { const r = Math.sqrt(rnd()), t = rnd() * 2 * Math.PI, u = r * a * Math.sqrt(el) * Math.cos(t), v = r * a / Math.sqrt(el) * Math.sin(t), sp = rnd() < 0.8 ? main : second; if (plant(x + u * Math.cos(th) - v * Math.sin(th), z + u * Math.sin(th) + v * Math.cos(th), sp, grown(sp, 0.95 - 0.75 * r + 0.12 * bell(), L) * lerp(1, 0.66, r ** 2.2), 0.7, 'grove')) c++; }
	if (c >= 3) groves.push([x, z, c]); else while (add.length > from) { const q = add.pop(), b = grid.get(key(Math.floor(q.x / 10) + 2048, Math.floor(q.z / 10) + 2048)); b.splice(b.findIndex((w) => w[0] === q.x && w[1] === q.z), 1); }
}

// 7 orchards of the vale: short rows across gentle slopes
const orchards = [];
for (const k of shuffled([...sd.keys()].filter((q) => sd[q] > 22 && land(q) && slope[q] > 0.02 && slope[q] < 0.26 && verge[q] > 14))) {
	const x = at(k % N), z = at(Math.floor(k / N)), L = LANDS[landOf(x, z)]; if (!L.orchards || orchards.some((q) => Math.hypot(q[0] - x, q[1] - z) < 1000 / Math.sqrt(L.orchards) * 0.6)) continue;
	const th = Math.atan2(dirX[k], -dirZ[k]), sp = rnd() < 0.6 ? 'cherry' : 'apple', gap = sp === 'cherry' ? 8.6 : 6.4, nx = Math.round(range(4, 7)), nz = Math.round(range(3, 5)); let c = 0;
	for (let i = 0; i < nx; i++) for (let j = 0; j < nz; j++) { const u = (i - nx / 2) * gap + range(-0.3, 0.3), v = (j - nz / 2) * gap * 1.1 + range(-0.3, 0.3); if (rnd() < 0.93 && plant(x + u * Math.cos(th) - v * Math.sin(th), z + u * Math.sin(th) + v * Math.cos(th), sp, grown(sp, range(0.1, 0.6), L), 0.72, 'orchard')) c++; }
	if (c > 7) orchards.push([x, z, c]);
}

// 8 shrubs: under the edges of woods and groves, by the water, a few on the banks of the road
const shrubs = [];
{
	const near = new Map(), sk = (x, z) => key(Math.floor(x / 4) + 1024, Math.floor(z / 4) + 1024), free = (x, z, r) => { for (const u of [-4, 0, 4]) for (const v of [-4, 0, 4]) for (const q of near.get(sk(x + u, z + v)) ?? []) if (Math.hypot(q[0] - x, q[1] - z) < r) return false; return true; };
	const bush = (x, z, s) => { const k = cell(x, z); if (shrubs.length >= 9800 || !cellOK(k, 0.7) || roadside(k) || tileOf(x, z) === HOME || !holds(x, z, false) || !free(x, z, 1.5) || !room(x, z, 0.4, 0) || walled(x, z, 0.55 + 0.3 * s)) return; const c = sk(x, z); (near.get(c) ?? near.set(c, []).get(c)).push([x, z]); shrubs.push({ x, z, sp: BUSH[noise(x, z, 60, 51) > 0.5 ? 2 : noise(x, z, 34, 52) > 0 ? 0 : 1].slice(6), s }); };
	for (const q of baked) if (!q.tree && stays(q)) { const c = sk(q.x, q.z); (near.get(c) ?? near.set(c, []).get(c)).push([q.x, q.z]); }
	for (const g of groves) for (let i = 0, n = Math.round(range(1, 6)), t = rnd() * 6.3; i < n; i++) { const r = Math.sqrt(g[2]) * range(2.2, 3.6); bush(g[0] + Math.cos(t + i * 0.35) * r, g[1] + Math.sin(t + i * 0.35) * r, range(1.1, 2.0)); }
	for (const q of lone) if (rnd() < 0.6) for (let i = 0, n = Math.round(range(2, 5)), t = rnd() * 6.3; i < n; i++) bush(q[0] + Math.cos(t + i * 0.5) * range(2.5, 6), q[1] + Math.sin(t + i * 0.5) * range(2.5, 6), range(1, 1.7));
	for (const k of shuffled([...sd.keys()].filter((q) => sd[q] > -9 && sd[q] < 9 && land(q)))) { const x = at(k % N), z = at(Math.floor(k / N)); if (noise(x, z, 26, 53) > 0.35) for (let i = 0; i < 2; i++) bush(x + range(-2, 2), z + range(-2, 2), range(1.1, 2.1)); }
}

// ---- write ---------------------------------------------------------------------------------------------------------
const goTree = Buffer.alloc(N * N / 8), goBush = Buffer.alloc(N * N / 8), set = (m, k) => { m[k >> 3] |= 1 << (k & 7); };
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { const k = j * N + i; if (fix[k] || tileOf(at(i), at(j)) === HOME) continue; if (!LANDS_KEEP[k]) set(goTree, k); set(goBush, k); }
const goes = (m, q) => (m[cell(q.x, q.z) >> 3] >> (cell(q.x, q.z) & 7)) & 1;
const left = trees.filter((q) => !goes(goTree, q)), all = [...left.map((q) => ({ x: q.x, z: q.z, r: crown(q.id.slice(6) in KIT ? q.id.slice(6) : 'broad1') * q.s, sp: q.id.slice(6), deep: q.id === 'flora_beech' })), ...add.map((q) => ({ x: q.x, z: q.z, r: crown(q.sp) * q.s, sp: q.sp, deep: q.why === 'wood', soft: q.why === 'grove' }))];
// the forest floor: shade of the crowns above, only where they stand close
const shade = new Float32Array(N * N).fill(1);
for (const q of all) { const R = q.r * 1.25 + 2, w = q.deep ? 0.8 : q.soft ? 0.55 : 0.3; for (let j = ci(q.z - R); j <= ci(q.z + R); j++) for (let i = ci(q.x - R); i <= ci(q.x + R); i++) { const d = Math.hypot(at(i) - q.x, at(j) - q.z) / R; if (d < 1) shade[j * N + i] *= 1 - w * (1 - d * d); } }
const floor = Buffer.from(blur(shade.map((v, k) => (land(k) ? ss(0.30, 0.86, 1 - v) : 0)), 1).map((v, k) => Math.round(255 * clamp(v * ss(2, 6, way[k]), 0, 1))));
// other flora cylinders of the bake that share a cell with a tree which goes: rocks stay, shrubs follow their own mask
const COL = rd(W + 'colliders.json'), TAG = COL.tags.indexOf('flora'), mm = (v) => Math.round(v * 1000), isT = new Set(trees.map((q) => mm(q.x) + ',' + mm(q.z))), rocks = [];
for (const c of COL.chunks) for (const y of rd(W + 'colliders/' + c.file).cyls ?? []) if (y[5] === TAG && !y[6] && !isT.has(mm(y[0]) + ',' + mm(y[3])) && goes(goTree, { x: y[0], z: y[3] })) rocks.push([mm(y[0]), mm(y[3])]);
const byTile = new Map(); for (const [list, bush] of [[add, 0], [shrubs, 1]]) for (const q of list) { const t = tileOf(q.x, q.z); const T = byTile.get(t) ?? byTile.set(t, new Map()).get(t); const id = 'flora_' + q.sp; (T.get(id) ?? T.set(id, []).get(id)).push(q); }
const chunks = {}, rows = []; let n = 0;
for (const t of [...byTile.keys()].sort()) { const [ti, tj] = t.split('_').map(Number), x0 = ti * TILE - HALF, z0 = tj * TILE - HALF; chunks[t] = []; for (const id of [...byTile.get(t).keys()].sort()) { const list = byTile.get(t).get(id); chunks[t].push([id, n, list.length]); for (const q of list) { const b = Buffer.alloc(8); b.writeUInt16LE(clamp(Math.round((q.x - x0) * 200), 0, 51199), 0); b.writeUInt16LE(clamp(Math.round((q.z - z0) * 200), 0, 51199), 2); b.writeUInt16LE(Math.round(q.s * 1000), 4); b[6] = Math.floor(rnd() * 256); b[7] = Math.floor(rnd() * 256); rows.push(b); n++; } } }
const raw = Buffer.concat([goTree, goBush, floor, ...rows]), OUT = ROOT + 'data/flora/';
fs.writeFileSync(OUT + 'woods.bin', zlib.deflateSync(raw, { level: 9 }));
fs.writeFileSync(OUT + 'woods.json', JSON.stringify({ note: 'tools/map/gen-woods.mjs: masks of baked plants that go (1 bit per cell: trees, shrubs), forest floor (R8), plants by tile [prototype, first, count]; 8 bytes a plant: x, z in 1/200 m from the tile corner, scale in 1/1000, yaw, tint', n: N, cell: G, bytes: raw.length, floor: 2 * goTree.length, plants: 2 * goTree.length + N * N, rocks, chunks }) + '\n');

// ---- numbers and a picture -----------------------------------------------------------------------------------------
const tally = (l, f) => { const m = {}; for (const q of l) m[f(q)] = (m[f(q)] || 0) + 1; return Object.entries(m).sort((a, b) => b[1] - a[1]).map(([a, b]) => `${a} ${b}`).join(', '); };
console.log(`trees ${trees.length} -> ${all.length} (kept ${left.length}, planted ${add.length}); shrubs ${baked.length - trees.length} -> ${baked.filter((q) => !q.tree && !goes(goBush, q)).length + shrubs.length}`);
console.log('by reason:', tally(add, (q) => q.why)); console.log('species now:', tally(all, (q) => q.sp));
const area = (f) => { let c = 0; for (let k = 0; k < N * N; k++) if (land(k) && f(k)) c++; return (c * G * G / 1e4).toFixed(0); };
console.log(`woods ${area(isWood)} -> ${area((k) => sd[k] < 0)} ha; glades ${glades.length}, groves ${groves.length} (${groves.map((g) => g[2]).sort((a, b) => a - b)[groves.length >> 1]} trees in the middle one), balds ${balds.length}, single trees ${lone.length}, lines ${lines.length}, orchards ${orchards.length}, giants ${giants.length}; rocks among trees ${rocks.length}`);
console.log(`woods.bin ${(fs.statSync(OUT + 'woods.bin').size / 1024).toFixed(0)} kB, woods.json ${(fs.statSync(OUT + 'woods.json').size / 1024).toFixed(0)} kB`);
if (arg('preview')) {
	const S = 2, M = 2 * HALF / S, im = Buffer.alloc(M * M * 3), col = { pine: [22, 66, 62], birch: [170, 196, 84], ginkgo: [236, 176, 32], maple: [206, 84, 30], cherry: [244, 170, 190], hawthorn: [230, 220, 214], apple: [150, 190, 80], willow: [150, 176, 92], poplar: [96, 140, 58], stonepine: [44, 96, 62], beech: [66, 120, 44], oak: [44, 88, 34], broad: [70, 128, 48] };
	for (let j = 0; j < M; j++) for (let i = 0; i < M; i++) { const k = (j >> 1) * N + (i >> 1), p = PAL[landOf(at(i >> 1), at(j >> 1))], sh = clamp(0.86 - (dirX[k] + dirZ[k]) * 0.5, 0.4, 1.2) * (1 - 0.35 * floor[k] / 255), c = Hc[k] > 0.3 ? p.map((v) => v * sh) : [104, 150, 188]; if (way[k] < 2.4 && Hc[k] > 0.3) { c[0] = 222; c[1] = 190; c[2] = 140; } for (let q = 0; q < 3; q++) im[(j * M + i) * 3 + q] = clamp(c[q], 0, 255); }
	const dot = (x, z, r, c) => { const a = (x + HALF) / S, b = (z + HALF) / S, R = Math.max(r / S * 0.8, 0.8); for (let j = Math.floor(b - R); j <= b + R; j++) for (let i = Math.floor(a - R); i <= a + R; i++) if ((i + 0.5 - a) ** 2 + (j + 0.5 - b) ** 2 <= R * R && i >= 0 && j >= 0 && i < M && j < M) { const l = 1 - 0.35 * ((i - a) + (j - b)) / (2 * R + 1); for (let q = 0; q < 3; q++) im[(j * M + i) * 3 + q] = clamp(c[q] * l, 0, 255); } };
	for (const [x, z] of hedges) dot(x, z, 1, [70, 110, 40]); for (const q of shrubs) dot(q.x, q.z, 1.2, [96, 130, 50]);
	for (const q of all) dot(q.x, q.z, q.r, col[Object.keys(col).find((c) => q.sp.startsWith(c))] ?? col.broad);
	fs.writeFileSync(arg('preview'), Buffer.concat([Buffer.from(`P6 ${M} ${M} 255\n`), im]));
}
