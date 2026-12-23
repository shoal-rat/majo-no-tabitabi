#!/usr/bin/env node
// The island's ground (docs/systems/regions.md) and its landforms (docs/systems/map-design.md), from the baked world.
//   node tools/map/gen-map.mjs [--preview=<dir>] [--no-relief]
// Reads assets/world (heights, colliders, anchors, placements, water), data/wilds_sites.json, data/story/**, data/gen/
// camps.json, data/map/lands.json; writes into data/map
//   patch.bin        what the ground differs from the bake by: zlib of one head per 128 m tile (i, j, unit in cm, 0: 4
//                    bytes) and then each tile's 64 x 64 int16 (row = z), stored as what is left after predicting a
//                    value from its left, upper and upper-left neighbours
//   landforms.json   the patch's row, towers, knobs, stacks, arch, bridge, isles, falls, pools, mist, boulders, tint and
//                    snow zones, LOD tiles
//   regions.json     the nine regions with their spots and trails, the lakes, the rivers' courses, the coast's kinds
//   stair.bin        the sky stair's terraces (docs/systems/regions.md)
//   snow.bin         the snow mask
// --preview=<dir> also writes the finished heights there (h_new.f32). --no-relief leaves out relief.mjs and regions.mjs.
// Deterministic: same bake in, same bytes out. The game applies it at load (systems/world/map_patch.gd, landforms.gd).
// Every gameplay point (story anchors and places, wilds sites, placements, camps, structure colliders, roads) keeps its
// baked ground: keep() below; round it the ground changes no faster than a bank stands.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { erode, erodeWide, landField, relief, walls } from './relief.mjs';
import { shape } from './regions.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const WD = path.join(ROOT, 'assets/world');
const OUT = path.join(ROOT, 'data/map');
const HALF = 2560, ST = 2, N = 2561, FADE = 14;
const rd = (p) => JSON.parse(fs.readFileSync(p, 'utf8'));
const arg = (k) => (process.argv.find((a) => a.startsWith(`--${k}=`)) || '').split('=')[1];

const meta = rd(path.join(WD, 'world.json'));
const hb = fs.readFileSync(path.join(WD, meta.terrain.file));
const H0 = new Float32Array(hb.buffer, hb.byteOffset, hb.byteLength / 4);
const H = Float32Array.from(H0);
const hAt = (x, z) => {   // bilinear on the current heights
	const u = Math.min(Math.max((x + HALF) / ST, 0), N - 1.001), v = Math.min(Math.max((z + HALF) / ST, 0), N - 1.001);
	const i = Math.floor(u), j = Math.floor(v), fu = u - i, fv = v - j, k = j * N + i;
	return (H[k] * (1 - fu) + H[k + 1] * fu) * (1 - fv) + (H[k + N] * (1 - fu) + H[k + N + 1] * fu) * fv;
};

// ---- rng, noise --------------------------------------------------------------------------------------------------
function mulberry(a) {
	return () => {
		a = (a + 0x6d2b79f5) | 0;
		let t = Math.imul(a ^ (a >>> 15), 1 | a);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}
const PERM = new Float32Array(65536);
{ const r = mulberry(20); for (let k = 0; k < PERM.length; k++) PERM[k] = r(); }
function vnoise(x, z) {
	const i = Math.floor(x), j = Math.floor(z);
	let fu = x - i, fv = z - j;
	fu = fu * fu * (3 - 2 * fu); fv = fv * fv * (3 - 2 * fv);
	const i0 = i & 255, j0 = j & 255, i1 = (i0 + 1) & 255, j1 = (j0 + 1) & 255;
	const a = PERM[j0 * 256 + i0], b = PERM[j0 * 256 + i1], c = PERM[j1 * 256 + i0], d = PERM[j1 * 256 + i1];
	return (a * (1 - fu) + b * fu) * (1 - fv) + (c * (1 - fu) + d * fu) * fv;
}
function fbm(x, z, f, o = 4) {
	let s = 0, a = 0.5, t = 0;
	for (let k = 0; k < o; k++) { const m = f * 2 ** k; s += a * vnoise((x + 37 * k) * m, (z - 91 * k) * m); t += a; a *= 0.5; }
	return s / t;
}
const ridged = (x, z, f) => 1 - Math.abs(2 * fbm(x, z, f, 3) - 1);
function hash2(i, j) {
	let h = (Math.imul(i, 374761393) + Math.imul(j, 668265263)) | 0;
	h = Math.imul(h ^ (h >>> 13), 1274126177);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function cells(x, z, s) {   // F2 - F1 of a jittered grid of cell size s (m): ~0 on the cracks between cells
	const u = x / s, v = z / s, i = Math.floor(u), j = Math.floor(v);
	let f1 = 9, f2 = 9;
	for (let dj = -1; dj <= 1; dj++) for (let di = -1; di <= 1; di++) {
		const px = i + di + hash2(i + di, j + dj), pz = j + dj + hash2(j + dj + 71, i + di + 13);
		const d = Math.hypot(u - px, v - pz);
		if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) f2 = d;
	}
	return (f2 - f1) * s;
}
const ss = (a, b, x) => { const t = Math.min(Math.max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t); };
const clamp = (x, a, b) => Math.min(Math.max(x, a), b);
const lerp = (a, b, t) => a + (b - a) * t;
const r1 = (v) => Math.round(v * 10) / 10;

// ---- what keeps its baked ground -----------------------------------------------------------------------------------
const discs = [];   // [x, z, r, why]
const lines = [];   // [[x, z], ...], r, why
const rings = [];   // [x, y, z] flight rings
const an = rd(path.join(WD, 'anchors.json'));
for (const [k, v] of Object.entries(an.anchors)) if (k !== 'lake_lantern') discs.push([v.x, v.z, 10, 'anchor:' + k]);   // that one lies under the Mirror Lake; nothing in the client uses it
for (const [k, v] of Object.entries(an.places)) {
	const s = Math.max(v.size[0], v.size[2]) / 2;
	if (s < 200) discs.push([v.centre[0], v.centre[2], s + 6, 'place:' + k]);
}
for (const r of an.roads) lines.push([r.pts, 10, 'road:' + r.id]);
for (const it of rd(path.join(WD, 'placements.json')).items) {
	const [x, , z] = it.pos;
	if (x === 0 && z === 0) continue;
	if (it.name === 'raceRing') { rings.push([x, it.pos[1], z]); continue; }   // hangs in the air: the ground may sink under it, not rise into it
	discs.push([x, z, /camp|foe/.test(it.cat) ? 22 : 8, 'pl:' + it.name]);
}
const wilds = rd(path.join(ROOT, 'data/wilds_sites.json'));
for (const [k, r] of [['stars', 6], ['cairns', 8], ['puzzles', 14]]) for (const s of wilds[k]) {
	if (s.id.startsWith('pk_')) continue;   // the stars of the hilltops follow the ground (Wilds._build_stars)
	const p = s.pos || s.p || s.at;
	if (Array.isArray(p)) discs.push([p[0], p.length > 2 ? p[2] : p[1], r, 'wilds:' + s.id]);
}
function walkStory(o, f) {
	if (Array.isArray(o)) {
		if ((o.length === 2 || o.length === 3) && o.every((t) => typeof t === 'number') && Math.abs(o[0]) < 2600
			&& Math.abs(o[o.length - 1]) < 2600 && Math.abs(o[0]) > 50) discs.push([o[0], o[o.length - 1], 8, 'story:' + f]);
		for (const v of o) walkStory(v, f);
	} else if (o && typeof o === 'object') {
		if (typeof o.x === 'number' && typeof o.z === 'number') discs.push([o.x, o.z, 8, 'story:' + f]);
		for (const v of Object.values(o)) walkStory(v, f);
	}
}
for (const f of fs.readdirSync(path.join(ROOT, 'data/story'), { recursive: true })) {
	if (!String(f).endsWith('.json')) continue;
	try { walkStory(rd(path.join(ROOT, 'data/story', String(f))), String(f)); } catch { /* not a data file */ }
}
function walkCamps(o) {
	if (Array.isArray(o)) for (const v of o) walkCamps(v);
	else if (o && typeof o === 'object') {
		if (typeof o.x === 'number' && typeof o.z === 'number' && !(o.x === 120 && o.z === 400)) discs.push([o.x, o.z, 22, 'camp']);
		for (const v of Object.values(o)) walkCamps(v);
	}
}
try { walkCamps(rd(path.join(ROOT, 'data/gen/camps.json'))); } catch { /* no converted data */ }
const errands = rd(path.join(ROOT, 'data/gen/errands.json'));
walkStory(errands, 'errands');
discs.push([errands.FORD.x, errands.FORD.z, 26, 'ford']);
const ci = rd(path.join(WD, 'colliders.json'));
const FLORA = ci.tags.indexOf('flora');
const colChunks = new Map(ci.chunks.map((c) => [c.key, c]));
const water = rd(path.join(WD, 'water.json'));
for (const r of water.rivers) lines.push([r.pts, 32, 'river:' + r.id]);
for (const p of water.pools) discs.push([p.x, p.z, p.r + 8, 'pool:' + p.landmark]);
for (const k of ['spring']) if (water[k]) discs.push([water[k].x, water[k].z, water[k].r + 10, k]);
{   // the trial lake of the first episode: its bed, dry and flooded, and its shores are the story's
	const { heightPatch: hp } = rd(path.join(WD, 'flooded/flooded.json'));
	const raw = fs.readFileSync(path.join(WD, hp.file)), wet = new Float32Array(raw.buffer, raw.byteOffset, raw.byteLength / 4);
	for (let j = 0; j < hp.nz; j += 6) for (let i = 0; i < hp.nx; i += 6) {
		if (Math.abs(wet[j * hp.nx + i] - H[(hp.j0 + j) * N + hp.i0 + i]) > 0.05) discs.push([(hp.i0 + i) * ST - HALF, (hp.j0 + j) * ST - HALF, 12, 'trial lake']);
	}
}

// ---- regions --------------------------------------------------------------------------------------------------------
class Reg {
	constructor(name, x0, x1, z0, z1) {
		this.name = name;
		this.i0 = Math.floor((x0 + HALF) / ST); this.j0 = Math.floor((z0 + HALF) / ST);
		this.nx = Math.ceil((x1 + HALF) / ST) - this.i0 + 1; this.nz = Math.ceil((z1 + HALF) / ST) - this.j0 + 1;
		this.x0 = this.i0 * ST - HALF; this.z0 = this.j0 * ST - HALF;
		this.x1 = this.x0 + (this.nx - 1) * ST; this.z1 = this.z0 + (this.nz - 1) * ST;
		this.free = this.keep();
	}
	x(a) { return this.x0 + a * ST; }
	z(b) { return this.z0 + b * ST; }
	idx(a, b) { return (this.j0 + b) * N + this.i0 + a; }
	near(x, z, r) { return x > this.x0 - r && x < this.x1 + r && z > this.z0 - r && z < this.z1 + r; }
	// 1 = free to edit, 0 = keep the baked ground. but: a pattern of reasons that do not hold here
	keep(but = null) {
		const K = new Float32Array(this.nx * this.nz).fill(1);
		const ds = discs.filter((d) => this.near(d[0], d[1], d[2] + FADE) && !(but && but.test(d[3])));
		// structure colliders (every collider but the flora's trunks) in the chunks the region touches
		for (let cj = Math.floor((this.z0 + HALF) / 256); cj <= Math.floor((this.z1 + HALF) / 256); cj++)
			for (let cii = Math.floor((this.x0 + HALF) / 256); cii <= Math.floor((this.x1 + HALF) / 256); cii++) {
				const row = colChunks.get(`${cii}_${cj}`);
				if (!row) continue;
				const d = rd(path.join(WD, 'colliders', row.file));
				for (const b of [...d.boxes, ...d.plats]) if (b[7] !== FLORA)
					ds.push([b[0], b[3], (b[5] < 0 ? b[4] : Math.hypot(b[4], b[5])) + 6, 'struct']);
				for (const c of d.cyls) if (c[5] !== FLORA) ds.push([c[0], c[3], c[4] + 6, 'struct']);
			}
		this.kept = ds.filter((d) => this.near(d[0], d[1], d[2])).map((d) => d[3]);
		const mark = (x0, x1, z0, z1, r, dist) => {   // only the cells a disc or a stretch of line reaches
			const R = r + FADE;
			for (let b = Math.max(0, Math.floor((z0 - R - this.z0) / ST)); b <= Math.min(this.nz - 1, Math.ceil((z1 + R - this.z0) / ST)); b++)
				for (let a = Math.max(0, Math.floor((x0 - R - this.x0) / ST)); a <= Math.min(this.nx - 1, Math.ceil((x1 + R - this.x0) / ST)); a++) {
					const k = b * this.nx + a;
					K[k] = Math.min(K[k], ss(r, R, dist(this.x(a), this.z(b))));
				}
		};
		for (const d of ds) mark(d[0], d[0], d[1], d[1], d[2], (x, z) => Math.hypot(x - d[0], z - d[1]));
		for (const [pts, r, why] of lines) if (!(but && but.test(why))) for (let k = 0; k + 1 < pts.length; k++) {
			const [ax, az] = pts[k], [bx, bz] = pts[k + 1], vx = bx - ax, vz = bz - az;
			mark(Math.min(ax, bx), Math.max(ax, bx), Math.min(az, bz), Math.max(az, bz), r, (x, z) => {
				const t = clamp(((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz + 1e-6), 0, 1);
				return Math.hypot(x - ax - t * vx, z - az - t * vz);
			});
		}
		// what a region does fades out over 24 m at the edge of its box: no box may show as a step
		for (let b = 0; b < this.nz; b++) for (let a = 0; a < this.nx; a++) K[b * this.nx + a] *= ss(0, 24 / ST, Math.min(a, b, this.nx - 1 - a, this.nz - 1 - b));
		return K;
	}
	// surf(x, z, old) -> target; mode max (only raise), min (only lower), set
	apply(surf, mode = 'set') {
		for (let b = 0; b < this.nz; b++) for (let a = 0; a < this.nx; a++) {
			const k = this.idx(a, b), w = this.free[b * this.nx + a], old = H[k];
			if (w <= 0) continue;
			const s = surf[b * this.nx + a];
			if (!Number.isFinite(s)) continue;
			H[k] = mode === 'max' ? old + w * Math.max(0, s - old) : mode === 'min' ? old + w * Math.min(0, s - old) : old + w * (s - old);
		}
	}
	grid(fn) {   // fn(x, z, old, a, b) -> target, over the region
		const S = new Float32Array(this.nx * this.nz);
		for (let b = 0; b < this.nz; b++) for (let a = 0; a < this.nx; a++) S[b * this.nx + a] = fn(this.x(a), this.z(b), H[this.idx(a, b)], a, b);
		return S;
	}
}
// max-plus cone spread on a region grid: every cell rises to (a neighbour's height - slope * distance)
function cone(S, nx, nz, slope) {
	const d1 = ST * slope, d2 = ST * Math.SQRT2 * slope;
	for (let b = 0; b < nz; b++) for (let a = 0; a < nx; a++) {
		const k = b * nx + a;
		let v = S[k];
		if (a > 0) v = Math.max(v, S[k - 1] - d1);
		if (b > 0) {
			v = Math.max(v, S[k - nx] - d1);
			if (a > 0) v = Math.max(v, S[k - nx - 1] - d2);
			if (a + 1 < nx) v = Math.max(v, S[k - nx + 1] - d2);
		}
		S[k] = v;
	}
	for (let b = nz - 1; b >= 0; b--) for (let a = nx - 1; a >= 0; a--) {
		const k = b * nx + a;
		let v = S[k];
		if (a + 1 < nx) v = Math.max(v, S[k + 1] - d1);
		if (b + 1 < nz) {
			v = Math.max(v, S[k + nx] - d1);
			if (a + 1 < nx) v = Math.max(v, S[k + nx + 1] - d2);
			if (a > 0) v = Math.max(v, S[k + nx - 1] - d2);
		}
		S[k] = v;
	}
}
// the same with knight moves too (16 directions): round cones, not octagons (r21: the Frostwatch's fans)
function coneR(S, nx, nz, slope) {
	const O = [[-1, 0], [0, -1], [-1, -1], [1, -1], [-2, -1], [-1, -2], [1, -2], [2, -1]].map(([da, db]) => [da, db, ST * Math.hypot(da, db) * slope]);
	for (const dir of [1, -1]) {
		const b0 = dir > 0 ? 0 : nz - 1, a0 = dir > 0 ? 0 : nx - 1;
		for (let b = b0; b >= 0 && b < nz; b += dir) for (let a = a0; a >= 0 && a < nx; a += dir) {
			const k = b * nx + a;
			let v = S[k];
			for (const [da, db, d] of O) {
				const aa = a + da * dir, bb = b + db * dir;
				if (aa >= 0 && bb >= 0 && aa < nx && bb < nz) v = Math.max(v, S[bb * nx + aa] - d);
			}
			S[k] = v;
		}
	}
}
// march from p along dir until the ground drops below `below`: the lip of a fall
function lip(x, z, dx, dz, below, maxd = 400) {
	const l = Math.hypot(dx, dz); dx /= l; dz /= l;
	for (let s = 0; s < maxd; s += 0.5) if (hAt(x + dx * s, z + dz * s) < below) return [x + dx * (s - 1.5), z + dz * (s - 1.5)];
	return null;
}

const L = {
	note: 'generated by tools/map/gen-map.mjs (docs/systems/map-design.md); positions in metres, +x east, +z south',
	regions: [], towers: [], bridges: [], arches: [], isles: [], falls: [], pools: [], mist: [], boulders: [], trees: [],
	flora: [], tint: [], snow: [], lod_tiles: [], streams: [], dry: [],
};
const regs = [];
let FROST = null;   // the Frostwatch's couloirs and snow line, for the snow mask (after every region is on)

// =====================================================================================================================
// 1  霜见岳 the Frostwatch: a pale dolomite crown on a plinth over a meadow-and-pine pedestal (Sassolungo, Siusi)
// =====================================================================================================================
{
	const g = new Reg('frostwatch', -440, 560, -1220, -420);
	const cx = 70, cz = -790;
	const A = [-120, -862], B = [262, -700];
	const ux = B[0] - A[0], uz = B[1] - A[1], CL = Math.hypot(ux, uz), dx = ux / CL, dz = uz / CL, nxv = -dz, nzv = dx;
	const crot = Math.atan2(dz, dx);
	const at = (t, v) => [A[0] + dx * t * CL + nxv * v, A[1] + dz * t * CL + nzv * v];
	// the crown: t along the chain, v across (+ = south), top, along / across radii, rim power, summit sharpness
	const PK = [
		[0.05, 10, 222, 30, 22, 3.2, 0.48], [0.15, -14, 254, 44, 18, 3.6, 0.53], [0.255, 12, 266, 30, 26, 3.4, 0.58],
		[0.40, -4, 356, 66, 50, 2.6, 0.64], [0.475, 26, 268, 26, 15, 3.8, 0.56], [0.575, -16, 250, 50, 17, 3.4, 0.48],
		[0.675, 6, 276, 33, 30, 3.6, 0.58], [0.785, -10, 238, 44, 16, 3.2, 0.5], [0.885, 14, 232, 28, 25, 3.8, 0.54],
		[0.975, -2, 211, 36, 30, 3.0, 0.43], [0.52, -74, 224, 24, 17, 3.6, 0.53], [0.30, 62, 196, 15, 12, 4.2, 0.63],
		[0.70, 58, 188, 17, 13, 4.0, 0.58],
	].map(([t, v, top, ra, rb, pw, tip], k) => {
		const [px, pz] = at(t, v);
		return { t, px, pz, top, ra, rb, pw, tip, rot: crot + (hash2(k, 3) - 0.5) * 0.9, k };
	});
	const chain = PK.slice(0, 10);
	// couloirs: from each notch of the main chain down both faces
	const CO = [];
	for (let k = 0; k + 1 < chain.length; k++) {
		const p = chain[k], q = chain[k + 1];
		const nx0 = (p.px + q.px) / 2, nz0 = (p.pz + q.pz) / 2;
		for (const side of [-1, 1]) {
			const turn = (hash2(k, side + 5) - 0.5) * 0.5;
			const ddx = nxv * side * Math.cos(turn) - nzv * side * Math.sin(turn), ddz = nzv * side * Math.cos(turn) + nxv * side * Math.sin(turn);
			CO.push({ x: nx0, z: nz0, dx: ddx, dz: ddz, top: Math.min(p.top, q.top) * 0.5 + 165 * 0.5, w: 5 + hash2(k, side) * 3, k });
		}
	}
	// the pedestal (meadow and pines rising to the rock) and the plinth: a wall-girt base under the crown, broader to
	// the south; dpl < 0 inside its wall, PT its top
	const pedAt = (x, z, old) => old + 64 * ss(1.0, 0.12, Math.hypot((x - cx) / 345, (z - cz) / 285) + 0.2 * (fbm(x, z, 1 / 90) - 0.5)) ** 1.25;
	const plinth = (x, z) => {
		const along = (x - A[0]) * dx + (z - A[1]) * dz, lat = (x - A[0]) * nxv + (z - A[1]) * nzv;
		const t = clamp(along / CL, 0, 1);
		const dseg = Math.hypot(x - (A[0] + dx * t * CL), z - (A[1] + dz * t * CL));
		const w = (34 + 46 * Math.sin(Math.PI * t) ** 0.6) * (0.7 + 0.6 * fbm(t * CL, 11, 1 / 60, 2)) + (lat > 0 ? 10 : 0);
		const dpl = dseg - w + 30 * (fbm(x, z, 1 / 48, 3) - 0.5) + 7 * (vnoise(x / 9, z / 9) - 0.5)
			- 9 * ridged(x, z, 1 / 34) + 12 * (1 - ss(0, 5, cells(x, z, 26)));   // buttresses, slot gullies
		const PT = 122 + 52 * Math.exp(-(((t - 0.42) / 0.3) ** 2)) + 34 * (fbm(x, z, 1 / 85, 3) - 0.5) + 8 * (vnoise(x / 23, z / 23) - 0.5);
		return [dpl, PT];
	};
	// r21, the foot (the Sassolungo and the Sella over the Alpe di Siusi): the plinth's wall was one hard ring. Gullies
	// now cut it into buttresses every 70-130 m, each gully floor running out onto a talus fan (pale scree high up,
	// grassed lower, boulders that rolled furthest at the toe); between the fans the meadow climbs a grassed skirt of
	// old talus to the rock, and the pine belt follows the gully floors up into the plinth
	const C0 = [A[0] + dx * CL / 2, A[1] + dz * CL / 2], EA = CL / 2 + 80, EB = 80;
	const GU = [];
	{
		const grng = mulberry(211);
		let acc = 0, next = 25;
		for (let i = 0; i < 1440; i++) {
			const ph = -Math.PI + (i / 1440) * 2 * Math.PI;
			acc += Math.hypot(EA * Math.sin(ph), EB * Math.cos(ph)) * (2 * Math.PI / 1440);
			if (acc < next) continue;
			next = acc + 70 + 60 * grng();
			const eu = EA * Math.cos(ph), ev = EB * Math.sin(ph);
			let ox = dx * eu + nxv * ev, oz = dz * eu + nzv * ev;
			const ol = Math.hypot(ox, oz); ox /= ol; oz /= ol;
			// march out to the wall
			let X = null;
			for (let s = 20; s < 400; s += 1) {
				const x = C0[0] + ox * s, z = C0[1] + oz * s;
				if (plinth(x, z)[0] > 0) { X = [x, z, s]; break; }
			}
			if (!X) continue;
			const pe = pedAt(X[0], X[1], hAt(X[0], X[1]));
			// a grass ramp, the forest climbing it, no fan (always by the tarn, its fall and the cirque's outlet)
			const grass = grng() < 0.3 || Math.hypot(X[0] - 92, X[1] + 648) < 75 || Math.hypot(X[0] - 86, X[1] + 700) < 60;
			const E = grass ? 6 + 6 * grng() : 14 + 30 * grng() ** 1.3;
			const G = { x: X[0], z: X[1], s: X[2], ox, oz, hw: 4 + 5 * grng(), E, pe, grass, k: GU.length };
			GU.push(G);
		}
	}
	const ped = new Float32Array(g.nx * g.nz), M = new Float32Array(g.nx * g.nz).fill(-1e9), SF = new Float32Array(g.nx * g.nz).fill(-1e9);
	for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) {
		const x = g.x(a), z = g.z(b), old = H[g.idx(a, b)], k = b * g.nx + a;
		const P = pedAt(x, z, old);
		ped[k] = P;
		const [dpl, PT] = plinth(x, z);
		let m = -1e9;
		if (dpl <= 3) {
			const top = PT - 8 * ss(-34, 0, dpl) + 3 * (ridged(x, z, 1 / 18) - 0.5);
			m = dpl <= 0 ? top : lerp(top, P, dpl / 3);
			// the gullies: a V notch whose floor runs from the plinth top down to its fan's apex at the wall
			for (const G of GU) {
				const rx = x - C0[0], rz = z - C0[1];
				const al = rx * G.ox + rz * G.oz, ac = Math.abs(-rx * G.oz + rz * G.ox + 3 * Math.sin(al / 13 + G.k));
				if (al < G.s - 80 || ac > 60) continue;
				const fl = lerp(PT, G.pe + G.E, ss(-60, 0, dpl)) + Math.max(0, ac - G.hw * 0.35) * 2.2 + 1.2 * (vnoise(x / 5, z / 5) - 0.5);
				if (fl < m) m = Math.max(fl, P);
				// the fan's apex: the gully floor where it leaves the wall
				if (!G.grass && dpl > -8 && ac < G.hw) SF[k] = Math.max(SF[k], G.pe + G.E);
			}
		}
		// the fins
		const base = Math.max(P, m);
		for (const p of PK) {
			const c = Math.cos(p.rot), s = Math.sin(p.rot);
			const u = ((x - p.px) * c + (z - p.pz) * s) / p.ra, v = (-(x - p.px) * s + (z - p.pz) * c) / p.rb;
			if (Math.abs(u) > 1.4 || Math.abs(v) > 1.4) continue;
			const dn = Math.hypot(u, v) + 0.2 * (fbm(x + p.k * 31, z, 1 / 30, 3) - 0.5) + 0.06 * (vnoise(x / 7 + p.k, z / 7) - 0.5);
			if (dn >= 1) continue;
			const f = (1 - dn ** p.pw) * (1 - p.tip * dn ** 0.8) / (1 - 0);
			let h = base + (p.top - base) * f;
			h -= 16 * ridged(x + p.k * 17, z - p.k * 13, 1 / 22) * Math.sqrt(f);           // a jagged crest
			const cr = cells(x + p.k * 7, z, 15 + 6 * hash2(p.k, 9));                       // vertical joints: slots
			h -= 16 * (1 - ss(0, 3.2, cr)) * ss(0.05, 0.4, f);
			m = Math.max(m, h);
		}
		M[k] = m;
	}
	// couloirs: V-grooves from the notches down the faces, filled with snow above the line (the terrain shader)
	const exits = [];
	for (const c of CO) {
		let ex = null;
		for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) {
			const k = b * g.nx + a;
			if (M[k] < -1e8) continue;
			const x = g.x(a), z = g.z(b);
			const s = (x - c.x) * c.dx + (z - c.z) * c.dz, q = -(x - c.x) * c.dz + (z - c.z) * c.dx;
			if (s < -8 || s > 190 || Math.abs(q) > 24) continue;
			const fl = c.top - Math.max(s, 0) * 1.12 + 1.5 * (vnoise(x / 6, z / 6) - 0.5);
			const groove = fl + Math.max(0, Math.abs(q + 6 * Math.sin(s / 23 + c.k)) - 6) * c.w;   // a floor 12 m wide that holds snow
			if (groove < M[k]) M[k] = Math.max(groove, ped[k]);
		}
		// the couloir's foot: where its floor meets the pedestal
		for (let s = 0; s < 220; s += 2) {
			const x = c.x + c.dx * s, z = c.z + c.dz * s;
			const fl = c.top - s * 1.12;
			const a = Math.round((x - g.x0) / ST), b = Math.round((z - g.z0) / ST);
			if (a < 0 || b < 0 || a >= g.nx || b >= g.nz) break;
			if (fl < ped[b * g.nx + a] + 16) { ex = [x, z, ped[b * g.nx + a] + 58]; break; }
		}
		if (ex) exits.push(ex);
	}
	// the hanging cirque on the south face (its fall drops to a tarn on the pedestal)
	const CQ = [86, -724], TARN = { x: 92, z: -648, rx: 26, rz: 19 };
	for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) {
		const k = b * g.nx + a;
		if (M[k] < -1e8) continue;
		const x = g.x(a), z = g.z(b), d = Math.hypot(x - CQ[0], (z - CQ[1]) * 0.85);
		if (d > 90) continue;
		const bowl = 176 + 3.5 * Math.max(0, d - 18) ** 1.15 + 1.2 * (vnoise(x / 5, z / 5) - 0.5);
		// its outlet: a notch toward the tarn
		const s = (z - CQ[1]), q = Math.abs(x - CQ[0] - (z - CQ[1]) * 0.08);
		const notch = s > 0 ? 175 + q * 1.6 : 1e9;
		M[k] = Math.max(Math.min(M[k], bowl, notch), ped[k]);
	}
	// scree. r21: a low grassed skirt of old talus along every wall (24 deg, 3-27 m: the meadow climbs it) and fans
	// below the gullies and the couloirs (a 0.52 cone made concave: ~33 deg at the apex, easing out to the meadow)
	const S = new Float32Array(g.nx * g.nz).fill(-1e9);
	for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) {
		const k = b * g.nx + a;
		if (M[k] < -1e8) continue;
		const x = g.x(a), z = g.z(b);
		S[k] = Math.min(M[k], ped[k] + 2 + 14 * ss(0.3, 0.75, fbm(x, z, 1 / 70, 3)));
	}
	for (const [x, z, h] of exits) {
		const a = Math.round((x - g.x0) / ST), b = Math.round((z - g.z0) / ST);
		if (a >= 0 && b >= 0 && a < g.nx && b < g.nz) SF[b * g.nx + a] = Math.max(SF[b * g.nx + a], h - 22);
	}
	coneR(S, g.nx, g.nz, 0.5);
	coneR(SF, g.nx, g.nz, 0.56);
	// none of it over what the map keeps (story points, roads): it eases down to the meadow 20-70 m short of them
	const KD = new Float32Array(g.nx * g.nz);
	for (let k = 0; k < KD.length; k++) KD[k] = g.free[k] < 0.999 ? 0 : -1e9;
	coneR(KD, g.nx, g.nz, 1);
	const keepF = (k) => ss(20, 70, -KD[k]);
	const surf = g.grid((x, z, old, a, b) => {
		const k = b * g.nx + a;
		let h = Math.max(ped[k], M[k]);
		if (h > 296) h = 296 + 34 * Math.tanh((h - 296) / 34);   // round off the erosion model before rescaling to local relief
		if (S[k] > ped[k]) h = Math.max(h, ped[k] + (S[k] - ped[k]) * keepF(k) + 1.6 * (ridged(x, z, 1 / 11) - 0.5) - 0.6);
		if (SF[k] > ped[k]) {   // concave: ~37 deg under the apex easing to the meadow at the toe, ribbed
			const e = SF[k] - ped[k], e2 = e * Math.min(1, Math.sqrt(e / 40)) * keepF(k);
			h = Math.max(h, ped[k] + e2 + Math.min(e2, 6) / 6 * (2.2 * (fbm(x, z, 1 / 14, 2) - 0.5) + 1.0 * (ridged(x, z, 1 / 9) - 0.5)));
		}
		// the tarn
		const tr = Math.hypot((x - TARN.x) / TARN.rx, (z - TARN.z) / TARN.rz);
		if (tr < 1.25) h = Math.min(h, lerp(88.4, h, ss(0.55, 1.25, tr)));
		return h;
	});
	g.apply(surf, 'max');
	// the tarn. r21: it lay under its own ground (the level 7 m below the bed: the meadow falls south there); a low
	// moraine lip now dams it 0.8 m over the ground at its middle and the bed is carved 3 m under that
	const TL = hAt(TARN.x, TARN.z) + 0.2;
	g.apply(g.grid((x, z, old) => {
		const tr = Math.hypot((x - TARN.x) / TARN.rx, (z - TARN.z) / TARN.rz);
		return tr < 2.2 ? TL + 0.8 - Math.max(0, tr - 1.3) * 5 + 0.5 * (vnoise(x / 4, z / 4) - 0.5) : -1e9;
	}), 'max');
	// carve the tarn and cirque (apply 'max' cannot lower)
	const low = g.grid((x, z, old) => {
		const tr = Math.hypot((x - TARN.x) / TARN.rx, (z - TARN.z) / TARN.rz);
		return tr < 1.0 ? lerp(Math.min(88.4, TL - 3), old, ss(0.55, 1.0, tr)) : old;
	});
	g.apply(low, 'min');
	regs.push(g);
	let rim = 1e9;
	for (let a = 0; a < 48; a++) { const t = (a / 48) * Math.PI * 2; rim = Math.min(rim, hAt(TARN.x + Math.cos(t) * TARN.rx * 0.95, TARN.z + Math.sin(t) * TARN.rz * 0.95)); }
	const level = r1(Math.min(TL, rim - 0.6));
	L.pools.push({ id: 'frost_tarn', x: TARN.x, z: TARN.z, r: 17, level });
	const lp = lip(CQ[0], CQ[1], 0.05, 1, 172);
	if (lp) L.falls.push({ id: 'frost_fall', top: [r1(lp[0]), r1(hAt(lp[0], lp[1])), r1(lp[1])], bottom: [r1(lp[0] + 2), level, r1(lp[1] + 14)], w: 7, spray: 1, out: [0.05, 1] });
	L.snow.push({ x: cx, z: cz - 10, r: 430, line: 196 });
	FROST = { CO, x: cx, z: cz - 10, r: 430, line: 196, g, M, ped };
	L.dry.push({ x: 60, z: -790, r: 520, cut: 0.4 });   // none over the snow either
	// pale dolomite (Sassolungo): joints strong, a few drip stains, little green high up (style: drip, flint, joints, green)
	L.tint.push({ x: cx, z: cz, r: 420, col: [1.12, 1.11, 1.09], style: [0.35, 0, 1.0, 0.3], scree: 1 });
	// r21: the pines up each gully and over its fan's edges; the blocks that rolled furthest lie at the toes
	const brng = mulberry(223);
	for (const G of GU) {
		const reach = G.E / 0.38;
		L.flora.push({ id: `frost_gully${G.k}`, x: r1(G.x + G.ox * reach * 0.2), z: r1(G.z + G.oz * reach * 0.2), rx: r1(45 + reach * 0.3), rz: r1(45 + reach * 0.3),
			y0: 70, y1: r1(G.pe + G.E + 40), slope: 0.62, density: G.grass ? 1 / 90 : 1 / 150, kinds: { pine: 0.6, larch: 0.3, broadleaf: 0.1 }, seed: 300 + G.k, clump: true });
		if (G.grass) continue;
		const n = 3 + Math.floor(G.E / 8);
		for (let i = 0; i < n; i++) {
			const f = 0.45 + 0.65 * brng(), d = reach * 0.85 * f, lat = (brng() - 0.5) * 0.7 * d;
			const x = G.x + G.ox * d - G.oz * lat, z = G.z + G.oz * d + G.ox * lat;
			const a = Math.round((x - g.x0) / ST), b = Math.round((z - g.z0) / ST);
			if (a < 0 || b < 0 || a >= g.nx || b >= g.nz || g.free[b * g.nx + a] < 0.99) continue;
			if (Math.hypot((x - TARN.x) / TARN.rx, (z - TARN.z) / TARN.rz) < 1.6) continue;
			L.boulders.push([r1(x), r1(z), r1(0.8 + 3.8 * brng() ** 1.6 * (0.4 + 0.6 * f)), Math.floor(brng() * 1e5)]);
		}
	}
	L.flora.push({ id: 'frost_belt', x: cx, z: cz, rx: 360, rz: 300, y0: 66, y1: 172, slope: 0.62, density: 1 / 260,
		kinds: { pine: 0.78, larch: 0.14, broadleaf: 0.08 }, seed: 101 });
	L.mountain = { x: cx, z: cz, rx: 345, rz: 285 };
	// the summit: the highest point of the crown
	let best = [-1e9, 0, 0];
	for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) { const h = H[g.idx(a, b)]; if (h > best[0]) best = [h, g.x(a), g.z(b)]; }
	L.summit = { x: best[1], z: best[2], y: r1(best[0]) };
}

// =====================================================================================================================
// 2  云海石林 the Pillar Bay: a karst valley drowned by the north sea; towers, ridges, needles, knobs (Wulingyuan, Ha Long)
// =====================================================================================================================
const T = L.towers;
{
	const g = new Reg('pillar_bay', 500, 1480, -1330, -540);
	const ell = (x, z, x0, z0, rx, rz, rot = 0) => {
		const c = Math.cos(rot), s = Math.sin(rot), u = ((x - x0) * c + (z - z0) * s) / rx, v = (-(x - x0) * s + (z - z0) * c) / rz;
		return Math.hypot(u, v);
	};
	const cap = (x, z, ax, az, bx, bz, w) => {
		const vx = bx - ax, vz = bz - az, t = clamp(((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz), 0, 1);
		return Math.hypot(x - ax - t * vx, z - az - t * vz) / w;
	};
	const mask = (x, z) => Math.min(ell(x, z, 955, -1060, 300, 230, 0.15), ell(x, z, 760, -955, 150, 95, -0.5), ell(x, z, 1060, -880, 130, 90, 0.6),
		cap(x, z, 1080, -880, 1250, -712, 60), cap(x, z, 1250, -712, 1412, -672, 50), cap(x, z, 1412, -672, 1476, -556, 34), ell(x, z, 880, -1180, 420, 140)) + 0.22 * (fbm(x, z, 1 / 70) - 0.5) + 0.06 * (vnoise(x / 14, z / 14) - 0.5);
	const rng = mulberry(202);
	const ok = (x, z, r, pad = 6) => {
		if (mask(x, z) > 0.72 || z < -1236) return false;
		for (const d of discs) if (Math.hypot(x - d[0], z - d[1]) < d[2] + r + 10) return false;
		for (const t of T) if (Math.hypot(x - t.x, z - t.z) < t.r + r + pad) return false;
		return true;
	};
	const tower = (x, z, r, top, o = {}) => {
		T.push({ id: `t${T.length}`, kind: o.kind || 'karst', x: r1(x), z: r1(z), base: -7, top: r1(top), r: r1(r),
			taper: r1(o.taper ?? (0.5 + 0.35 * rng())) , lean: o.lean || [0, 0], sides: o.sides || (5 + Math.floor(rng() * 5)),
			seed: Math.floor(rng() * 1e6), trees: o.trees ?? 1, autumn: o.autumn ?? (rng() < 0.34) });
	};
	// the three heroes
	const HERO = [[905, -1035, 31, 218], [1062, -938, 26, 196], [790, -985, 21, 172]];
	for (const [x, z, r, top] of HERO) tower(x, z, r, top, { taper: 0.62, sides: 8, trees: 3 });
	// merged ridges: walls of 4-6 fused towers with notched crests
	for (const [ax, az, bx, bz, n, t0, t1, ra, rb] of [[930, -1125, 1012, -1088, 5, 96, 152, 11, 17], [1118, -862, 1188, -792, 4, 72, 122, 9, 14],
		[698, -1012, 732, -1064, 4, 82, 136, 10, 15], [1000, -980, 1040, -1010, 3, 88, 128, 8, 12]]) {
		for (let k = 0; k < n; k++) {
			const t = n === 1 ? 0.5 : k / (n - 1);
			const x = lerp(ax, bx, t) + (rng() - 0.5) * 8, z = lerp(az, bz, t) + (rng() - 0.5) * 8;
			const top = lerp(t0, t1, Math.sin(Math.PI * t) * 0.6 + rng() * 0.4);
			T.push({ id: `t${T.length}`, kind: 'karst', ridge: 1, x: r1(x), z: r1(z), base: -7, top: r1(top), r: r1(lerp(ra, rb, rng())),
				taper: r1(0.6 + 0.25 * rng()), lean: [0, 0], sides: 5 + Math.floor(rng() * 4), seed: Math.floor(rng() * 1e6), trees: 1, autumn: rng() < 0.3 });
		}
	}
	// clusters round the heroes
	for (const [hx, hz] of HERO) {
		let n = 0;
		for (let tries = 0; tries < 400 && n < 6; tries++) {
			const a = rng() * Math.PI * 2, d = 42 + rng() * 75, r = 7 + rng() * 10;
			const x = hx + Math.cos(a) * d, z = hz + Math.sin(a) * d;
			if (!ok(x, z, r)) continue;
			const lean = rng() < 0.2 ? [(rng() - 0.5) * 0.16, (rng() - 0.5) * 0.16] : [0, 0];
			tower(x, z, r, 60 + rng() * 92, { lean });
			n++;
		}
	}
	// needles: thin single towers scattered between
	for (let n = 0, tries = 0; tries < 3000 && n < 14; tries++) {
		const x = 640 + rng() * 620, z = -1200 + rng() * 420, r = 2.8 + rng() * 2.4;
		if (!ok(x, z, r, 14)) continue;
		tower(x, z, r, 44 + rng() * 72, { taper: 0.75 + rng() * 0.15, sides: 5 + Math.floor(rng() * 2), trees: 1, lean: rng() < 0.3 ? [(rng() - 0.5) * 0.12, (rng() - 0.5) * 0.12] : [0, 0] });
		n++;
	}
	// a few mid towers to fill the field
	for (let n = 0, tries = 0; tries < 3000 && n < 9; tries++) {
		const x = 660 + rng() * 600, z = -1180 + rng() * 400, r = 6 + rng() * 8;
		if (!ok(x, z, r, 12)) continue;
		tower(x, z, r, 50 + rng() * 70);
		n++;
	}
	// rounded karst knobs low in the water at the mouth
	for (let n = 0, tries = 0; tries < 3000 && n < 9; tries++) {
		const x = 700 + rng() * 460, z = -1240 + rng() * 80, r = 13 + rng() * 22;
		if (!ok(x, z, r, 10) || mask(x, z) > 0.6) continue;
		T.push({ id: `k${n}`, kind: 'knob', x: r1(x), z: r1(z), base: -6, top: r1(12 + r * (0.7 + 0.5 * rng())), r: r1(r), taper: 0.3, lean: [0, 0],
			sides: 7, seed: Math.floor(rng() * 1e6), trees: 2, autumn: rng() < 0.3 });
		n++;
	}
	// a natural stone bridge between two towers of the first hero's cluster (Wulingyuan)
	let best = null;
	for (const p of T) for (const q of T) {
		if (p === q || p.kind !== 'karst' || q.kind !== 'karst' || p.ridge || q.ridge) continue;
		const d = Math.hypot(p.x - q.x, p.z - q.z), gap = d - p.r * p.taper - q.r * q.taper;
		if (gap < 14 || gap > 34 || Math.min(p.top, q.top) < 100) continue;
		const score = Math.abs(gap - 24) + Math.hypot((p.x + q.x) / 2 - 905, (p.z + q.z) / 2 + 1035) * 0.05;
		if (!best || score < best[0]) best = [score, p, q];
	}
	if (best) {
		const [, p, q] = best, y = r1(Math.min(p.top, q.top) * 0.74);
		L.bridges.push({ id: 'bay_bridge', a: [p.x, y, p.z], b: [q.x, y, q.z], ta: p.id, tb: q.id, w: 8, t: 6, sag: -3 });
	}
	// floating isles: their springs pour into the mist (kept clear of tower columns)
	for (const [id, x, z, y, r, depth] of [['isle_w', 835, -1052, 150, 24, 38], ['isle_e', 1108, -924, 178, 17, 28]]) {
		for (let k = T.length - 1; k >= 0; k--) {
			const t = T[k];
			if (Math.hypot(t.x - x, t.z - z) < t.r + r + 14 && t.top > y - depth - 16) T.splice(k, 1);
		}
		L.isles.push({ id, x, z, y, r, depth, seed: id === 'isle_w' ? 11 : 23 });
	}
	// the fall of each isle leaves its rim toward the most open water
	for (const i of L.isles) {
		let bestA = 0, bestD = -1;
		for (let a = 0; a < 24; a++) {
			const ang = (a / 24) * Math.PI * 2, fx = i.x + Math.cos(ang) * (i.r + 3), fz = i.z + Math.sin(ang) * (i.r + 3);
			let dmin = 1e9;
			for (const t of T) dmin = Math.min(dmin, Math.hypot(t.x - fx, t.z - fz) - t.r);
			if (mask(fx, fz) > 0.7) continue;
			if (dmin > bestD) { bestD = dmin; bestA = ang; }
		}
		i.fall = r1(bestA);
		const fx = i.x + Math.cos(bestA) * (i.r - 1), fz = i.z + Math.sin(bestA) * (i.r - 1);
		L.falls.push({ id: 'fall_' + i.id, top: [r1(fx), i.y + 0.3, r1(fz)], bottom: [r1(fx + Math.cos(bestA) * 6), 0, r1(fz + Math.sin(bestA) * 6)],
			w: i.r > 20 ? 6 : 4.5, spray: 2, out: [r1(Math.cos(bestA)), r1(Math.sin(bestA))], spring: 1 });
		L.pools.push({ id: i.id + '_spring', x: r1(i.x + Math.cos(bestA) * i.r * 0.35), z: r1(i.z + Math.sin(bestA) * i.r * 0.35), r: 3.2, level: i.y + 0.45, isle: i.id });
	}
	// the drowned valley: shallow turquoise shelves round the tower feet, deeper channels, rubble at each foot
	const nearT = (x, z) => {
		let d = 1e9, r = 0;
		for (const t of T) { const e = Math.hypot(x - t.x, z - t.z) - t.r; if (e < d) { d = e; r = t.r; } }
		return [d, r];
	};
	const surf = g.grid((x, z, old) => {
		const m = mask(x, z);
		if (m > 1.0) return NaN;
		const [d, r] = nearT(x, z);
		let fl = -13 + 4 * fbm(x, z, 1 / 40);
		fl = Math.max(fl, -3.2 - 7 * ss(0, 60, d));   // a drowned valley ~10 m deep (Ha Long): teal channels, turquoise round the feet
		const rub = (1.2 + 1.0 * vnoise(x / 3, z / 3)) * (1 - ss(r * 0.08 + 1.0, r * 0.15 + 6, d)) - 2.2;   // talus under the water
		fl = Math.max(fl, rub);
		return m < 0.82 ? fl : fl + (old - fl) * ss(0.82, 1.0, m) ** 0.7;
	});
	g.apply(surf, 'min');
	regs.push(g);
	L.mist.push({ id: 'bay_mist', x: 960, z: -1000, rx: 390, rz: 300, y0: 0, y1: 34 });
	L.clear = { x: 955, z: -1040, rx: 470, rz: 300 };   // r21: the bay's clear water (render/water.gdshader clear_bay)
	L.dry.push({ x: 960, z: -990, r: 380, cut: 0.4 });   // no cumulus over the bay's cool water
	// buff quartz sandstone (Wulingyuan): vertical joints, dark streaks, green and pines on every ledge
	L.tint.push({ x: 960, z: -1000, r: 430, col: [1.0, 0.96, 0.9], style: [0.55, 0, 1.0, 1.0] });
	L.mask = 'pillar_bay';
}

// =====================================================================================================================
// 3  the Moor Tepui: the round mound turned table mountain; buttresses, slot gullies, its fall into the bay (Roraima)
// =====================================================================================================================
{
	const g = new Reg('tepui', 814, 1520, -784, -338);
	const X0 = 1296, Z0 = -575, ROT = 0.25, TOP = 114.6;
	// Kukenán's single drop is measured to the water, from the main
	// outlet rather than the high point of the tabletop.
	const rise = 674 - 112.9;
	const GULLY = [0.35, 1.45, 2.4, 3.3, 4.6, 5.5].map((a, k) => [a + (hash2(k, 41) - 0.5) * 0.3, 0.018 + 0.012 * hash2(k, 43), 0.08 + 0.06 * hash2(k, 47)]);
	const shape = (x, z) => {
		const c = Math.cos(ROT), s = Math.sin(ROT), u = ((x - X0) * c + (z - Z0) * s) / 150, v = (-(x - X0) * s + (z - Z0) * c) / 92;
		const phi = Math.atan2(v, u);
		let d = (Math.abs(u) ** 3.2 + Math.abs(v) ** 3.2) ** (1 / 3.2);
		const butt = 0.045 * Math.abs(Math.sin(phi * 8 + 2.2 * fbm(x, z, 1 / 60, 2))) ** 5 + 0.03 * Math.abs(Math.sin(phi * 13 + 1)) ** 7;
		let gl = 0;
		for (const [pa, w, dep] of GULLY) { const dd = Math.atan2(Math.sin(phi - pa), Math.cos(phi - pa)); gl += dep * Math.exp(-((dd / w) ** 2)); }
		return d * (1 - butt + gl) + 0.07 * (fbm(x, z, 1 / 30) - 0.5);
	};
	// where the fall leaves the rim the wall drops sheer into the arm of the bay: no talus there (a plunge gorge)
	const FD = [1466 - X0, -552 - Z0];
	const lphi = (x, z) => { const c = Math.cos(ROT), s = Math.sin(ROT); return Math.atan2((-(x) * s + (z) * c) / 92, ((x) * c + (z) * s) / 150); };
	const phiF = lphi(FD[0], FD[1]);
	const surf = g.grid((x, z, old) => {
		// The adjoining beds step down to the west and south. Fold them
		// around the charcoal camp and the cart path instead of lifting either.
		const texture = fbm(x, z, 1 / 95, 4) - 0.5;
		const cracks = fbm(x, z, 1 / 34, 3) - 0.5;
		const bench = (px, pz, rx, rz, h, slope) => {
			const u = (x - px) / rx, v = (z - pz - slope * (x - px)) / rz;
			const dist = (Math.abs(u) ** 3.1 + Math.abs(v) ** 3.1) ** (1 / 3.1) + texture * 0.34 + cracks * 0.14;
			const lift = 1 - ss(0.83, 1.39, dist) * 0.38 - ss(0.73, 0.92, dist) * 0.62;
			return lift * (h + texture * 52 + cracks * 12);
		};
		const cover = ss(817, 914, x) * ss(-782, -737, z) * (1 - ss(-394, -342, z)) *
			(1 - ss(1398, 1438, x)) * (1 - ss(-579, -535, z) * (1 - ss(1060, 1128, x)));
		const slope = Math.max(bench(1085, -656, 216, 92, 515, 0.12), bench(1167, -600, 114, 105, 564, -0.4),
			bench(1264, -498, 153, 111, 367, 0.15), bench(1371, -466, 67, 93, 229, -0.24));
		const d = shape(x, z);
		const dm = (d - 1) * 110;   // metres outside the rim (about)
		const da = lphi(x - X0, z - Z0) - phiF, gorge = Math.exp(-((Math.atan2(Math.sin(da), Math.cos(da)) / 0.07) ** 2));
		const top = TOP + 1.4 * (fbm(x, z, 1 / 25) - 0.5) + 0.9 * ss(-14, -2, dm) - 2.5 * gorge * ss(-24, 0, dm);   // the brook's notch
		if (dm <= 0) return top + rise;
		const foot = lerp(old + (TOP - old) * 0.3 + 6 * (fbm(x, z, 1 / 20, 2) - 0.5), Math.min(old, -2), gorge);
		const talus = foot - (dm - 2.5) * (0.8 + 5 * gorge);
		const low = dm < 2.5 ? lerp(top, Math.max(foot, old), dm / 2.5) : Math.max(old, talus);
		// Stepped sandstone walls above a skirt of debris. Keep the two
		// spillways vertical and taper the apron before the patch seam.
		const cut = ss(1404, 1436, x);
		const rim = 1 - ss(0, lerp(11, 2.5, cut), dm);
		const apron = (1 - cut) * ss(1082, 1128, x) * ss(-766, -712, z) * (1 - ss(-475, -424, z));
		return Math.max(low + rise * lerp(rim, 1 - ss(0, 56, dm), 0.31 * apron), old + cover * slope);
	});
	g.apply(surf, 'set');
	// the arm of the bay under the east rim: a slot with sheer walls and a round pool at its head, for the fall to land in
	const ARM = [[1450, -668], [1458, -634], [1468, -604], [1472, -578], [1474, -554]];
	g.apply(g.grid((x, z, old) => {
		if (old > 200) return old;   // the table itself
		let d = 1e9, way = 0;
		for (let k = 0; k + 1 < ARM.length; k++) {
			const [ax, az] = ARM[k], vx = ARM[k + 1][0] - ax, vz = ARM[k + 1][1] - az, t = clamp(((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz), 0, 1);
			const e = Math.hypot(x - ax - t * vx, z - az - t * vz); if (e < d) { d = e; way = (k + t) / (ARM.length - 1); }
		}
		const half = lerp(8, 15, ss(0.7, 1, way)) + 5 * (fbm(x, z, 1 / 14, 2) - 0.5);
		return Math.min(old, d < half ? -6 * (1 - (d / half) ** 3) : 3.4 * (d - half) + 7 * (fbm(x, z, 1 / 9, 2) - 0.5) * ss(0, 6, d - half));
	}), 'min');
	regs.push(g);
	// its fall: from the east rim into the arm of the bay, facing the farewell hill where the journey starts
	const dir = FD;
	const lp = lip(X0, Z0, dir[0], dir[1], TOP + rise - 4);
	if (lp) {
		const l = Math.hypot(dir[0], dir[1]), ox = dir[0] / l, oz = dir[1] / l;
		let s = 0; while (s < 60 && hAt(lp[0] + ox * s, lp[1] + oz * s) > 0.6) s += 1;
		L.falls.push({ id: 'tepui_fall', top: [r1(lp[0]), r1(hAt(lp[0], lp[1])), r1(lp[1])], bottom: [r1(lp[0] + ox * (s + 3)), 0, r1(lp[1] + oz * (s + 3))], w: 30, spray: 3, out: [r1(ox), r1(oz)],
			strands: [[-5, 0.62], [9, 0.3, 3]], breakup: 0.68 });   // r21: two strands, a sheet most of the way (reads from the farewell hill)
		L.streams.push({ id: 'tepui_brook', rise, pts: [[r1(X0 - 20), r1(Z0 + 6)], [r1((X0 - 20 + lp[0]) / 2 + 12), r1((Z0 + 6 + lp[1]) / 2)], [r1(lp[0]), r1(lp[1])]], w: 3 });
	}
	// dark sandstone (Roraima): black algae streaks down the whole wall, softer joints
	L.tint.push({ x: X0, z: Z0, r: 190, col: [0.74, 0.6, 0.52], style: [1.0, 0, 0.6, 0.6] });
	L.flora.push({ id: 'tepui_top', x: X0, z: Z0, rx: 150, rz: 120, y0: 108 + rise, y1: 125 + rise, slope: 0.4, density: 1 / 85,
		kinds: { pine: 0.35, broadleaf: 0.45, autumn: 0.2 }, seed: 303, clump: 1 });
}

// =====================================================================================================================
// 4  南崖 the South Cliffs: meadow plateau to a bedded sea wall; platform, boulders, stacks, an arch, a fall (Moher)
// =====================================================================================================================
{
	const g = new Reg('south_cliffs', -1330, -740, 430, 800);
	// the old shoreline per column (first z south of 520 where the ground is under 0.5 m)
	const edge = new Float32Array(g.nx), topx = new Float32Array(g.nx), plat = new Float32Array(g.nx);
	for (let a = 0; a < g.nx; a++) {
		let e = 760;
		for (let b = 0; b < g.nz; b++) { const z = g.z(b); if (z > 520 && H[g.idx(a, b)] < 0.5) { e = z; break; } }
		const x = g.x(a);
		const wig = 26 * (vnoise(x / 70, 3) - 0.5) * 2 + 10 * (vnoise(x / 23, 9) - 0.5) + 14 * Math.max(0, Math.sin(x / 41 + 1.3)) ** 6;
		edge[a] = e - 30 + wig;
		topx[a] = 52 + 14 * (vnoise(x / 160, 5) - 0.5) * 2;
		plat[a] = 6 + 22 * fbm(x, 17, 1 / 50, 2) ** 1.5;
	}
	const colOf = (x) => clamp(Math.round((x - g.x0) / ST), 0, g.nx - 1);
	const zeAt = (x) => edge[colOf(x)];
	const surf = g.grid((x, z, old, a) => {
		const ze = edge[a], TOP = topx[a];
		if (!(x > -1175 && x < -790)) return old;
		let h;
		if (z < ze) {
			h = old + (Math.max(old, TOP + 2 * (fbm(x, z, 1 / 40) - 0.5)) - old) * ss(ze - 170, ze - 18, z);
		} else {
			const dz = z - ze;
			if (dz < 3) h = lerp(TOP, 0.4, dz / 3);
			else if (dz < 3 + plat[a]) h = -0.35 + 0.9 * (ridged(x, z, 1 / 9) - 0.4) - 0.6 * vnoise(x / 3, z / 3);
			else h = Math.max(-17, -1.5 - (dz - 3 - plat[a]) * 0.45);
		}
		const endw = ss(-1175, -1135, x) * (1 - ss(-830, -790, x));
		return old + (h - old) * endw;
	});
	g.apply(surf, 'set');
	// the stream from the reed tarn across the meadow to its fall
	const ST_PTS = [[-1100, 332], [-1088, 420], [-1066, 500], [-1046, zeAt(-1046) - 2]];
	const groove = g.grid((x, z, old) => {
		let d = 1e9;
		for (let k = 0; k + 1 < ST_PTS.length; k++) {
			const [ax, az] = ST_PTS[k], [bx, bz] = ST_PTS[k + 1], vx = bx - ax, vz = bz - az;
			const t = clamp(((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz), 0, 1);
			d = Math.min(d, Math.hypot(x - ax - t * vx, z - az - t * vz));
		}
		return d < 4.5 ? old - 1.3 * (1 - ss(1.2, 4.5, d)) : old;
	});
	g.apply(groove, 'min');
	regs.push(g);
	L.streams.push({ id: 'cliff_brook', pts: ST_PTS.map(([x, z]) => [r1(x), r1(z)]), w: 2.6 });
	const fx = -1046, fz = zeAt(fx);
	L.falls.push({ id: 'cliff_fall', top: [fx, r1(hAt(fx, fz - 3) - 0.6), r1(fz - 1)], bottom: [fx, 0, r1(fz + 9)], w: 5, spray: 2, out: [0, 1] });
	const rng = mulberry(404);
	for (const [x, dz, top, r] of [[-1102, 44, 46, 9], [-1064, 66, 33, 7], [-970, 50, 55, 11], [-905, 38, 28, 6], [-1010, 30, 14, 4]])
		T.push({ id: `s${T.length}`, kind: 'stack', x, z: r1(zeAt(x) + dz), base: -6, top, r, taper: r1(0.6 + 0.2 * rng()),
			lean: [r1((rng() - 0.5) * 0.06), r1((rng() - 0.5) * 0.06)], sides: 6 + Math.floor(rng() * 3), seed: Math.floor(rng() * 1e6), trees: 0, autumn: false });
	// the arch: a buttress the sea has cut through (a leg on the wall, an outer pier, the lintel between)
	{
		const ax = -852, az = zeAt(-852) - 2, bx = -870, bz = zeAt(-870) + 52;
		L.arches.push({ id: 'cliff_arch', a: [ax, r1(hAt(ax, az)), r1(az)], b: [bx, 0, r1(bz)], top: 44, width: 15, hole: [30, 27], seed: 77 });
	}
	// fallen blocks along the foot and on the platform
	for (let x = -1160; x < -800; x += 3) {
		if (rng() > 0.45) continue;
		const a = colOf(x), z = edge[a] + 3 + rng() * (plat[a] + 4);
		const s = rng() ** 2.2 * 4.2 + 0.8;
		L.boulders.push([r1(x + rng() * 3), r1(z), r1(s), Math.floor(rng() * 1e5)]);
	}
	// white chalk with flint bands (Étretat): few joints, grass to the edge
	L.tint.push({ x: -980, z: 640, r: 260, col: [1.32, 1.3, 1.24], style: [0.3, 1.0, 0.4, 0.5] });
	const sl = [];
	for (let x = -1160; x <= -805; x += 6) { const a = colOf(x); sl.push([r1(x), r1(edge[a] + 3 + plat[a] + 2)]); }
	L.surf = [{ id: 'cliff_surf', pts: sl, w: 9 }];
}

// =====================================================================================================================
// 5  the lone waytree on its knoll by the trial-lake road (Biei)
// =====================================================================================================================
{
	const g = new Reg('waytree', 1560, 1720, -400, -280);
	g.apply(g.grid((x, z, old) => old + 11 * Math.exp(-((x - 1640) ** 2 + (z + 318) ** 2) / 38 ** 2)), 'set');
	regs.push(g);
	L.trees.push({ id: 'waytree', x: 1640, z: -318, scale: 1.44, height_scale: 1.2, kind: 'broadleaf', seed: 5 });
}

// Surveyed local relief, in metres. Lay it over the erosion model after choosing
// the watercourses, so changing a headwall doesn't move the mouth of a river.
{
	const g = FROST.g, peak = L.summit, lip = L.falls.find(f => f.id === 'frost_fall').top;
	const crest = L.pools.find(p => p.id === 'frost_tarn').level + 1000;
	const head = 431;  // 300 m to the first bench, not to the tarn behind it
	const ceiling = hAt(peak.x, peak.z);
	// Limestone bedding planes extend out from the summit in three directions.
	// Use a long asymmetric ramp on the north side and a cirque to the south.
	// The slabs are wider than individual pinnacles, with a second series of
	// shorter spurs between them. The gentle approach to the tarn stays clear.
	const originalZ = peak.z;
	peak.z -= 188;
	const spurs = [
		[peak.x, peak.z, crest, 2.18, 2.38, -0.25], [-192, -1036, 823, 2.7, 3.1, 0.41],
		[241, -933, 790, 2.52, 2.91, -0.33], [367, -878, 571, 2.88, 3.6, 0.18],
		[-113, -838, 610, 3.4, 3.08, -0.44], [118, -820, 534, 2.16, 3.27, 0.28],
	];
	const rock = g.grid((x, z, old) => {
		const west = -418 + 159 * ss(-1020, -865, z);
		const mask = ss(west, west + 100, x) * (1 - ss(397, 546, x)) * ss(-1214, -1115, z);
		if (mask === 0 || z > -666) return old;
		const ridge = fbm(x, z, 1 / 140, 4) - 0.5;
		const fault = fbm(x + 271, z * 0.63, 1 / 50, 3) - 0.5;
		const crag = (fbm(x + 405, z, 1 / 24, 2) - 0.5);
		const warp = ss(6, 96, Math.hypot(x - peak.x, z - peak.z));
		const u = x + (ridge * 83 + fault * 26) * warp, v = z + (fault * 39 + ridge * 24) * warp;
		let flank = 0;
		for (const [px, pz, y, a, b, tilt] of spurs) {
			const dx = u - px, dz = v - pz;
			const loss = Math.abs(dx + dz * tilt) * a + Math.abs(dz - dx * tilt) * b;
			flank = Math.max(flank, y - loss);
		}
		const wall = ss(-835, -700, z);
		const basin = 1 - ss(50, 215, Math.abs(x - 75));
		const edge = ss(-792 + (1 - basin) * 31, -678 - 23 * basin, z + 24 * ridge);
		flank += (ridge * 130 + fault * 72 + crag * 22) * warp;
		flank -= 104 * wall * basin;
		const sx = peak.x + (x - peak.x) / 1.93;
		const sz = originalZ + (z - peak.z) / (z < peak.z ? 1.67 : 3.28);
		const spine = clamp((hAt(sx, sz) - 136) / (ceiling - 136), 0, 1);
		const ribs = 90 + (crest - 90) * spine * (1 - 0.39 * wall);
		const massif = Math.min(crest, Math.max(ribs, flank) + (spine - 1) * 53 * warp);
		const valley = ss(-725, -712, z) * (1 - ss(19, 57, Math.abs(x - lip[0])));
		// A descending snowfield feeds the lip rather than a freestanding spire.
		const cirque = head + (-z - 727) * 0.91 - Math.max(0, Math.abs(x - lip[0]) - 9) * 3.4;
		const source = lerp(old, cirque, ss(-869, -782, z) * (1 - ss(-731, -716, z)));
		const shaped = lerp(old, Math.max(old, massif), (1 - edge) * (1 - valley));
		// Incise a slot the full width of the falling sheet. Lateral runout
		// increases down the face, so the water stays clear of the buttresses.
		const t = ss(-729, -710, z);
		const channel = (1 - ss(8 + 9 * t, 26 + 16 * t, Math.abs(x - lip[0]))) * ss(-754, -733, z) * (1 - ss(-718, -712, z));
		const shelf = lerp(130.9, head + Math.max(0, -727 - z) * 0.21, 1 - ss(-724, -719, z));
		return lerp(old, lerp(Math.max(source, shaped), shelf, channel), mask);
	});
	g.apply(rock);
	peak.y = r1(hAt(peak.x, peak.z));
	lip[1] = r1(hAt(lip[0], lip[2]));
	FROST.line = L.snow[0].line = 455;
}
{
	// Lower sea stacks stay small. A single isolated needle flanks the arch.
	const g = regs.find(g => g.name === 'south_cliffs');
	const brook = L.streams.find(s => s.id === 'cliff_brook');
	const fall = L.falls.find(f => f.id === 'cliff_fall');
	// A smaller sea outlet interrupts the cliff. Lower the downstream
	// stations with the meadow and preserve the divide at the spring.
	brook.incision = { start: 520, end: 571, depth: 51.12 - 30 };
	const { start, end, depth } = brook.incision;
	g.apply(g.grid((x, z, old) => {
		const bluff = 65.5 * ss(-1034, -973, x) * (1 - ss(-962, -880, x)) * ss(490, 576, z) * ss(1, 45, old);
		const valley = depth * ss(start, end, z) * (1 - ss(10, 52, Math.abs(x + 1046))) * ss(0, 27, old);
		return old + bluff - valley;
	}));
	fall.top[1] = r1(51.12 - depth);
	for (const t of L.towers) {
		if (t.kind === 'stack' && t.x === -905) t.top = 51;
		if (t.kind !== 'karst' || t.top <= 90 || L.bridges.some(b => b.ta === t.id || b.tb === t.id)) continue;
		const y = r1(t.top + 132 * ((t.top - 90) / 128) ** 1.35);
		t.lean = t.lean.map(k => k * (t.top - t.base) / (y - t.base));
		t.top = y;
	}
}

// =====================================================================================================================
// the shaped lands, the coast and the brook's flood plain (docs/systems/regions.md)
// =====================================================================================================================
const wildsJson = rd(path.join(ROOT, 'data/gen/wilds.json'));
for (const p of wildsJson.PAGE_SITES) discs.push([p.x, p.z, (p.arena || 20) + 4, 'page:' + p.id]);
for (const m of fs.readFileSync(path.join(ROOT, 'systems/windbells/roads.gd'), 'utf8').matchAll(/"id": "(\w+)"[\s\S]*?"path": \[([\s\S]*?)\]\}/g))
	lines.push([[...m[2].matchAll(/Vector2\((-?\d+), (-?\d+)\)/g)].map((a) => [+a[1], +a[2]]), 14, 'bell:' + m[1]]);
for (const m of fs.readFileSync(path.join(ROOT, 'systems/wilds/wind_roads.gd'), 'utf8').matchAll(/^\s*\[(-?\d+),\s*(-?\d+),\s*"(\w+)"/gm))
	discs.push([+m[1], +m[2], 6, 'windpost:' + m[3]]);
discs.push([640, 256, 10, 'stone']);   // a facet stone under the Long Edge
// the rice terraces west of the hometown (baked into static chunks, a wall and a flat to every paddy): rows of [z, x, x, …]
for (const [z, ...xs] of [[-120, 2240], [-100, 2220, 2240, 2260, 2280], [-80, 2160, 2220, 2240, 2260, 2280, 2300], [-60, 2160, 2180, 2200, 2220, 2240, 2260, 2280, 2300], [-40, 2160, 2180, 2200, 2220, 2240, 2260, 2280, 2320], [-20, 2160, 2180, 2200, 2220, 2240, 2260, 2280, 2300, 2320], [0, 2160, 2180, 2260, 2280, 2300, 2320], [20, 2140, 2160, 2280, 2300], [40, 2120, 2140, 2300], [60, 2080, 2100, 2120, 2140, 2160], [80, 2080, 2100, 2120, 2140, 2160], [100, 2060, 2080, 2100, 2120, 2140, 2160, 2320], [120, 2100, 2120, 2220, 2240, 2280, 2300, 2320, 2340], [140, 2220, 2240, 2260, 2280, 2300, 2320, 2340], [160, 2240, 2260, 2280, 2300, 2320], [180, 2260, 2280, 2300, 2320], [200, 2280, 2300]]) for (const x of xs) discs.push([x, z, 15, 'rice']);
// crop parcels follow the ground (map_patch.gd drape()), but those by the home coast and over the Glass Flats would drown
for (const f of rd(path.join(ROOT, 'render/tex/fields.json')).fields) if (f.x > 2240 || (f.x < -1700 && f.z > 240)) discs.push([f.x, f.z, Math.hypot(f.hw, f.hd) + 3, 'field']);
const colliders = [];   // every collider but the flora's trunks, as discs
for (const row of ci.chunks) {
	const d = rd(path.join(WD, 'colliders', row.file));
	for (const b of [...d.boxes, ...d.plats]) if (b[7] !== FLORA) colliders.push([b[0], b[3], (b[5] < 0 ? b[4] : Math.hypot(b[4], b[5])) + 6]);
	for (const c of d.cyls) if (c[5] !== FLORA) colliders.push([c[0], c[3], c[4] + 6]);
}
const lands = landField(rd(path.join(OUT, 'lands.json')));
const TOOLS = { H, H0, HALF, ST, N, Reg, hAt, mulberry, vnoise, fbm, ridged, hash2, cells, ss, clamp, lerp, r1, water, discs, lines, colliders, lands, erode, erodeWide };
const broad = process.argv.includes('--no-relief') ? {} : relief(TOOLS);
TOOLS.courses = Object.fromEntries((broad.rivers || []).map((r) => [r.id, r.pts]));   // the brooks' new beds, [x, z, half width]
const shaped = shape(TOOLS);
for (const p of broad.ponds || []) if (!p.missing) L.pools.push({ id: p.id, x: p.x, z: p.z, r: p.r, level: p.level, pond: true });
regs.push(...shaped.regs);
if (broad.dHold) {   // what the relief and the regions made of rock and bank, as far as a 2 m grid can show it
	const may = new Float32Array(N * N), columns = shaped.regs.find((g) => g.name === 'organ_shore');   // basalt columns are meant to be steps
	for (let k = 0; k < N * N; k++) may[k] = ss(0, 10, broad.dHold[k]) * ss(0, 16, broad.dMoved[k]);
	for (let b = 0; b < columns.nz; b++) for (let a = 0; a < columns.nx; a++) may[columns.idx(a, b)] *= 1 - ss(0, 20, Math.min(a, b, columns.nx - 1 - a, columns.nz - 1 - b));
	const rills = shaped.regs.find((g) => g.name === 'painted_downs');   // and the painted downs live by their rills
	for (let b = 0; b < rills.nz; b++) for (let a = 0; a < rills.nx; a++) may[rills.idx(a, b)] *= 1 - 0.8 * ss(0, 20, Math.min(a, b, rills.nx - 1 - a, rills.nz - 1 - b));
	walls(H, may, N, ST);
	for (const r of shaped.regions) {   // the named places stand on the ground as it came out
		for (const s of [...(r.spots || []), r.tree, r.crest, r.rushes, r.fan, r.hall, r.spindle]) if (s && s.y !== undefined) s.y = r1(hAt(s.x, s.z));
		for (const t of r.trails || []) for (const p of t.pts) p[1] = r1(hAt(p[0], p[2]));
		if (r.log) for (const e of [r.log.a, r.log.b]) e[1] = r1(hAt(e[0], e[2]));
	}
}
for (const [name, data] of Object.entries(shaped.files)) fs.writeFileSync(path.join(OUT, name), zlib.deflateSync(data, { level: 9 }));
if (broad.dHold) {   // for gen-trails.mjs, which cuts its paths into the slopes: metres to the next place that keeps its ground, x 4
	const near = path.join(ROOT, '.tmp/map'); fs.mkdirSync(near, { recursive: true });
	fs.writeFileSync(path.join(near, 'hold.bin'), zlib.deflateSync(Buffer.from(Uint8Array.from(broad.dHold, (d) => Math.min(255, Math.max(0, d) * 4)))));
}

// ---- outputs -------------------------------------------------------------------------------------------------------
fs.mkdirSync(OUT, { recursive: true });
// The height patch: tiles of 64 x 64 cells of the 2 m grid, only those the ground moved in. Per tile a head (i, j, unit in
// cm, 0) and its deltas in units, row = z, each stored as its difference from left + up - up-left (smooth ground is
// nearly all zeros then).
const TC = 64, TN = Math.floor(N / TC), heads = [], bodies = [];
let maxd = 0, changed = 0;
for (let tj = 0; tj < TN; tj++) for (let ti = 0; ti < TN; ti++) {
	let top = 0;
	for (let b = 0; b < TC; b++) for (let a = 0; a < TC; a++) { const k = (tj * TC + b) * N + ti * TC + a, v = Math.abs(H[k] - H0[k]) * 100; if (v > top) top = v; if (v > 5) changed++; }
	if (top < 1) continue;
	maxd = Math.max(maxd, top);
	const unit = top > 32000 ? 4 : 1, d = new Int16Array(TC * TC), q = new Int32Array(TC * TC);
	for (let b = 0; b < TC; b++) for (let a = 0; a < TC; a++) {
		const k = (tj * TC + b) * N + ti * TC + a, o = b * TC + a; q[o] = Math.round((H[k] - H0[k]) * 100 / unit);
		const p = (a ? q[o - 1] : 0) + (b ? q[o - TC] : 0) - (a && b ? q[o - TC - 1] : 0), r = q[o] - p;
		if (Math.abs(r) > 32767) throw new Error(`tile ${ti},${tj}: residual ${r} does not fit int16`);
		d[o] = r;
	}
	heads.push(ti, tj, unit, 0); bodies.push(Buffer.from(d.buffer));
}
for (const g of regs) L.regions.push({ name: g.name, i0: g.i0, j0: g.j0, nx: g.nx, nz: g.nz, kept: [...new Set(g.kept)].length });
// the Frostwatch's snow mask (4 m, R8): ledges and gentle ground above the line, and the couloirs' floors far below it
// (render/terrain.gdshader map_snow_tex; tools/map/bake.gd paints it)
if (FROST) {
	const SN = 4, n = Math.round(2 * FROST.r / SN) + 1, x0 = FROST.x - FROST.r, z0 = FROST.z - FROST.r;
	const m = new Uint8Array(n * n);
	for (let b = 0; b < n; b++) for (let a = 0; a < n; a++) {
		const x = x0 + a * SN, z = z0 + b * SN, y = hAt(x, z);
		const gx = hAt(x - 2, z) - hAt(x + 2, z), gz = hAt(x, z - 2) - hAt(x, z + 2), ny = 4 / Math.hypot(gx, 4, gz);
		let v = Math.max(ss(FROST.line - 6, FROST.line + 12, y) * ss(0.45, 0.66, ny), 0.85 * ss(FROST.line + 30, FROST.line + 70, y) * ss(0.28, 0.5, ny));
		const fa = Math.round((x - FROST.g.x0) / ST), fb = Math.round((z - FROST.g.z0) / ST);
		const fk = fb * FROST.g.nx + fa;
		const rock = fa >= 0 && fb >= 0 && fa < FROST.g.nx && fb < FROST.g.nz && FROST.M[fk] > FROST.ped[fk] + 2;
		for (const c of (rock ? FROST.CO : [])) {
			const sa = (x - c.x) * c.dx + (z - c.z) * c.dz, q = -(x - c.x) * c.dz + (z - c.z) * c.dx;
			if (sa < -8 || sa > 190) continue;
			const fl = c.top - Math.max(sa, 0) * 1.12;
			if (Math.abs(y - fl) > 3) continue;   // where the groove was cut into the rock
			const qq = Math.abs(q + 6 * Math.sin(sa / 23 + c.k));
			v = Math.max(v, (1 - ss(5, 9, qq)) * ss(-8, 6, sa) * ss(0.12, 0.3, ny));
		}
		m[b * n + a] = Math.round(255 * v * (1 - ss(FROST.r * 0.8, FROST.r, Math.hypot(x - FROST.x, z - FROST.z))));
	}
	const mz = zlib.deflateSync(Buffer.from(m.buffer), { level: 9 });
	fs.writeFileSync(path.join(OUT, 'snow.bin'), mz);
	L.snow_mask = { file: 'snow.bin', x0, z0, step: SN, n, bytes: m.length, format: 'zlib of R8, row = z' };
}
const raw = Buffer.concat([Buffer.from(heads), ...bodies]);
const z = zlib.deflateSync(raw, { level: 9 });
fs.writeFileSync(path.join(OUT, 'patch.bin'), z);
L.patch = { file: 'patch.bin', format: 'zlib (Godot COMPRESSION_DEFLATE): tiles x (i, j, unit cm, 0), then per tile cells x cells int16, row = z, in units, each less left + up - up-left', bytes: raw.length, tiles: bodies.length, cells: TC };
// terrain tiles under the landforms keep at least LOD 2 (8 m) at any distance: their silhouettes
const lod = new Set();
for (const g of regs) if (!['waytree', 'white_combs', 'glass_flats', 'lampwick_fen', 'calf_water'].includes(g.name))
	for (let tj = Math.floor((g.z0 + HALF) / 256); tj <= Math.floor((g.z1 + HALF) / 256); tj++)
		for (let ti = Math.floor((g.x0 + HALF) / 256); ti <= Math.floor((g.x1 + HALF) / 256); ti++) lod.add(`${ti}_${tj}`);
L.lod_tiles = [...lod].map((k) => k.split('_').map(Number));
fs.writeFileSync(path.join(OUT, 'landforms.json'), JSON.stringify(L, null, '\t') + '\n');
fs.writeFileSync(path.join(OUT, 'regions.json'), JSON.stringify({ note: 'generated by tools/map/gen-map.mjs (docs/systems/regions.md); metres, +x east, +z south', regions: shaped.regions, coves: broad.coves, heads: broad.heads, rivers: broad.rivers, lakes: broad.lakes, ponds: broad.ponds, domes: broad.domes, edge: broad.edge }, null, '\t') + '\n');
console.log(`patch: ${bodies.length} tiles, ${regs.length} regions, ${changed} cells changed (${(changed * 4 / 1e6).toFixed(3)} km2), max |d| ${(maxd / 100).toFixed(1)} m, `
	+ `${raw.length} B raw, ${z.length} B zlib; towers ${T.length}, falls ${L.falls.length}, pools ${L.pools.length}, boulders ${L.boulders.length}`);
for (const r of L.regions) console.log(`  ${r.name}: ${r.nx}x${r.nz} at ${r.i0},${r.j0}; ${r.kept} kept points`);
if (process.argv.includes('--kept')) for (const g of regs) console.log(g.name, [...new Set(g.kept)].join(' '));
console.log('relief', JSON.stringify({ valleys: broad.valleys, coast: broad.coast, rivers: (broad.rivers || []).map((r) => `${r.id} ${r.pts.length}`) }));
console.log('summit', JSON.stringify(L.summit), 'falls', L.falls.map((f) => `${f.id} ${f.top[1]}→${f.bottom[1]}`).join(', '));
const pv = arg('preview');
if (pv) {   // the new heights over the regions, float32, for scratch previews
	fs.mkdirSync(pv, { recursive: true });
	fs.writeFileSync(path.join(pv, 'h_new.f32'), Buffer.from(H.buffer));
}
