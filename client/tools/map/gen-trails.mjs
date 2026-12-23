#!/usr/bin/env node
// The footpaths of the island (docs/systems/regions.md, "Footpaths").
//   node tools/map/gen-trails.mjs [--preview=<file.ppm>]        (after gen-map.mjs, which leaves .tmp/map/hold.bin for it)
// The bake has one road across the island and nothing south of it. This walks a net of footpaths from the road to every
// region, view and wayside: each finds its own way over the real ground (easy grades, round lakes and rock, along a slope
// rather than up it), and one that comes upon another joins it, so they fork the way old paths do.
// Reads assets/world (heights, ground data, anchors), data/map (height patch, regions), data/gen/landmarks.json and
// data/regions.json (the regions' places: trails; boards: walks over the wet; clear: floors, [x, z, r], paved, or with a fourth entry 1 bare earth). Writes data/map/trails.json (the lines) and trails.bin (zlib: what
// to write into the distance-to-a-path channel). systems/world/trails.gd applies them; gen-woods.mjs keeps trees off them.
// Deterministic. Run it after gen-map.mjs and before gen-woods.mjs.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { patchedHeights, districts, outside } from './relief.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..') + '/';
const HALF = 2560, G = 8, N = 640, HN = 2561, DN = 2560;
const arg = (k) => (process.argv.find((a) => a.startsWith(`--${k}=`)) || '').split('=')[1];
const rd = (p) => JSON.parse(fs.readFileSync(ROOT + p, 'utf8'));
const TAU = Math.PI * 2;
const clamp = (x, a, b) => Math.min(Math.max(x, a), b), lerp = (a, b, t) => a + (b - a) * t;
const ss = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };

// ---- the net -------------------------------------------------------------------------------------------------------
// A stop: a landmark's id, a spot of a region, [x, z], or 'road' (the nearest point of the road to the stop before it).
// A chain is walked from stop to stop. Order matters: later ones join the earlier ones.
const NET = {
	// the south: from the village down to the pier, along the downs to the spring, down the brook to the lake, up to the fen
	village_way: ['road', 'farm_well', 'sea_pier'],
	pier_way: ['farm_well', 'cairn_southeast', 'downs_cove', 'dye_yard', [1374, 534]],
	brook_way: [[1374, 534], 'cairn_brookhill', [949, 468], 'south_bank', [700, 440], 'lagoon', 'buried_hamlet', [152, 545]],
	farm_way: ['road', 'farm_south', [949, 363], 'tor_south', 'north_bank', 'ancient_tree', 'road'],
	lake_way: ['ancient_tree', 'cairn_southhill', [92, 300], [2, 346], 'fen_east', 'fen_west', 'toll_gate', 'shrine_westroad'],
	valley_way: ['fen_east', 'flower_valley', 'stone_crown', 'reed_tarn', 'south_cove'],
	blossom_way: ['flower_valley', 'blossom_cove', 'south_head'],
	stair_way: ['road', [-878, -112], [-1000, 60], 'aqueduct_gap', 'reed_tarn', 'farm_west', [-1748, 312]],
	tea_way: ['toll_gate', [-700, 40], [-745, -150], 'road'],
	amber_way: ['farm_west', 'amber_cove'],
	west_way: ['farm_west', 'west_dolmen', 'bee_garden', 'road'],
	shell_way: ['west_dolmen', 'cairn_westcoast', 'west_head', 'west_cove', 'road'],
	// the north: moor, edge, woods, the calving lake; the gorge and the cedars; the crater
	home_way: ['road', 'home_cove', 'cape_lighthouse'],
	mill_way: ['road', 'windmill_hill', 'old_quarry', 'bothy', 'stair_head'],   // from there the columns are the stair
	pools_way: ['windmill_hill', 'lighthouse_cove', 'cape_lighthouse'],
	quarry_way: ['old_quarry', 'road'],
	ledge_way: ['bothy', 'bird_ledges'],
	moor_way: ['road', 'moor_circle', 'moor_snags', 'farm_north', 'charcoal_camp', 'swing_oak', 'road'],
	edge_way: ['farm_north', [610, -560], 'north_watchtower', 'fallen_giant', 'road'],
	long_bridge: [[949, 363], [949, 468]],
	ruin_bridge: ['north_bank', 'south_bank'],
	edge_top: [[610, -560], [560, -300], [540, 60], 'ancient_tree'],
	bird_way: ['north_watchtower', 'ice_arch', 'seal_bar'],
	wood_way: ['road', 'bench_northwood', 'tor_north', 'crag_falls', 'ice_hut', 'ice_arch'],
	silver_way: ['ice_hut', 'silver_cove'],
	hermit_way: ['road', 'chapel_ruin', 'hermit_cottage', 'farm_far_north', 'moss_spring', 'hammocks', 'crag_falls'],
	cedar_way: ['moss_spring', [-748, -1262], [-867, -1285]],
	ring_way: [[-606.5, -742.6], [-629.5, -699.5]],
	ring_stair: [[-672, -627], [-611, -712]],
	gorge_way: ['moss_spring', [-845.2, -1020.3], [-812.8, -1070.7], 'hammocks'],
	hut_way: ['road', 'shepherd_hut', 'farm_far_north', 'warmstone_bath', 'rim_seat'],
	keep_way: ['shepherd_hut', 'glass_slope'],
	// up to the five tors with the rocking stones
	logan_way_1: ['road', [1435.2, 100.7]],
	logan_way_2: ['stone_crown', [-964.0, 559.6]],
	logan_way_3: ['road', [-1224.7, -693.6]],
	logan_way_4: [[1535, -936], [1272.4, -1047.3]],
	logan_way_5: ['road', [-304.3, -351.4]],
};
// Where a path may cross the water: a bridge, stepping stones (systems/regions/places/) or the mended ruin.
const LINKS = { brook_bridge: ['south_bank', 'north_bank'], rain_bridge: [[949, 363], [949, 468]], gorge_bridge: [[-845.2, -1020.3], [-812.8, -1070.7]] };
const NAMED = { south_bank: [566, 372], north_bank: [554, 330], south_head: [-705, 625], west_head: [-2300, -60], aqueduct_gap: [-1150, 190] };

// ---- the ground ----------------------------------------------------------------------------------------------------
const H = patchedHeights((p) => fs.readFileSync(ROOT + p), zlib.inflateSync, HN, false), REG = rd('data/map/regions.json'), OWN = rd('data/regions.json');
const height = (x, z) => { const u = clamp((x + HALF) / 2, 0, HN - 1.001), v = clamp((z + HALF) / 2, 0, HN - 1.001), i = Math.floor(u), j = Math.floor(v), a = u - i, b = v - j, k = j * HN + i; return (H[k] * (1 - a) + H[k + 1] * a) * (1 - b) + (H[k + HN] * (1 - a) + H[k + HN + 1] * a) * b; };
const at = (i) => (i + 0.5) * G - HALF, ci = (x) => clamp(Math.floor((x + HALF) / G), 0, N - 1), cell = (x, z) => ci(z) * N + ci(x);
const hc = new Float32Array(N * N), low = new Float32Array(N * N), steep = new Float32Array(N * N), way = new Float32Array(N * N).fill(1), shut = new Uint8Array(N * N);
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
	let lo = 1e9, sum = 0, s = 0; const q = (4 * j) * HN + 4 * i;
	for (let b = 0; b <= 4; b += 2) for (let a = 0; a <= 4; a += 2) { const y = H[q + b * HN + a]; lo = Math.min(lo, y); sum += y; }
	for (let b = 0; b < 4; b++) for (let a = 0; a < 4; a++) { const o = q + b * HN + a; s = Math.max(s, Math.hypot(H[o + 1] - H[o], H[o + HN] - H[o]) / 2); }   // the steepest 2 m of the cell
	const k = j * N + i; hc[k] = sum / 9; low[k] = lo; steep[k] = s;
}
const lakes = REG.regions.flatMap((r) => [...(r.lakes || []).map((l) => ({ x: l.x, z: l.z, r: l.r + 3, level: l.y })), ...(r.level > 0 ? [{ x: r.centre[0], z: r.centre[1], r: r.r * 1.15, level: r.level }] : [])]);
for (const p of [...lakes, ...rd('data/map/landforms.json').pools.filter((p) => !p.isle)]) for (let j = ci(p.z - p.r); j <= ci(p.z + p.r); j++) for (let i = ci(p.x - p.r); i <= ci(p.x + p.r); i++) if (Math.hypot(at(i) - p.x, at(j) - p.z) <= p.r && low[j * N + i] < p.level + 0.1) shut[j * N + i] = 1;
for (let k = 0; k < N * N; k++) if (low[k] < 0.5) shut[k] = 1;
for (const t of rd('data/map/landforms.json').towers) for (let j = ci(t.z - t.r * 1.3); j <= ci(t.z + t.r * 1.3); j++) for (let i = ci(t.x - t.r * 1.3); i <= ci(t.x + t.r * 1.3); i++) if (Math.hypot(at(i) - t.x, at(j) - t.z) < t.r * 1.3) shut[j * N + i] = 1;
const towns = districts((p) => fs.readFileSync(ROOT + p));   // houses stand there: only the road goes in
for (const t of towns) for (let j = ci(Math.min(...t.poly.map((q) => q[1])) - 12); j <= ci(Math.max(...t.poly.map((q) => q[1])) + 12); j++) for (let i = ci(Math.min(...t.poly.map((q) => q[0])) - 12); i <= ci(Math.max(...t.poly.map((q) => q[0])) + 12); i++) if (outside(t, at(i), at(j)) < 9) shut[j * N + i] = 1;
const roads = rd('assets/world/anchors.json').roads.map((r) => r.pts.map((q) => (Array.isArray(q) ? q : [q.x, q.z])));
function along(line, step, call) { for (let q = 1; q < line.length; q++) { const [a, b] = [line[q - 1], line[q]], n = Math.max(1, Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / step)); for (let t = q > 1 ? 1 : 0; t <= n; t++) call(lerp(a[0], b[0], t / n), lerp(a[1], b[1], t / n)); } }
/** A path is a lane two cells to either side: whoever comes that near walks on it. */
function lane(line, v) { along(line, 3, (x, z) => { const k = cell(x, z); for (let b = -1; b <= 1; b++) for (let a = -1; a <= 1; a++) { const n = k + b * N + a, c = a || b ? v + 0.06 : v; if (n >= 0 && n < N * N) way[n] = Math.min(way[n], c); } }); }
for (const r of roads) { along(r, 4, (x, z) => { shut[cell(x, z)] = 0; }); lane(r, 0.35); }
function hash(i, j, s) { let h = (Math.imul(i, 374761393) + Math.imul(j, 668265263) + Math.imul(s, 1442695041)) | 0; h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; }
function noise(x, z, wl, s) { const u = x / wl, v = z / wl, i = Math.floor(u), j = Math.floor(v); let a = u - i, b = v - j; a = a * a * (3 - 2 * a); b = b * b * (3 - 2 * b); return lerp(lerp(hash(i, j, s), hash(i + 1, j, s), a), lerp(hash(i, j + 1, s), hash(i + 1, j + 1, s), a), b); }

// ---- one leg -------------------------------------------------------------------------------------------------------
const MOVES = []; for (let b = -2; b <= 2; b++) for (let a = -2; a <= 2; a++) if (Math.abs(a) + Math.abs(b) && !(a % 2 === 0 && b % 2 === 0)) MOVES.push([a, b, Math.hypot(a, b) * G]);
const TOO_STEEP = 0.85, EASY = 0.14;
/** What a step costs over the ground itself, 2 m by 2 m; Infinity over a cliff. */
function climb(i, j, a, b, l) {
	const n = 4 * Math.max(Math.abs(a), Math.abs(b)) / (Math.abs(a) + Math.abs(b) === 3 ? 2 : 1), d = l / n; let k = (4 * j + 2) * HN + 4 * i + 2, y = H[k], sum = 0; const sx = 4 * a / n, sz = 4 * b / n * HN;
	for (let q = 0; q < n; q++) { k += sx + sz; const v = H[k], r = Math.abs(v - y) / d; if (r > TOO_STEEP) return Infinity; sum += 1 + 0.55 * (r / EASY) ** 2; y = v; }
	return sum * d;
}
const best = new Float64Array(N * N), came = new Int32Array(N * N), closed = new Uint8Array(N * N);
function walk(from, to) {
	best.fill(Infinity); came.fill(-1); closed.fill(0);
	const s = cell(...from), e = cell(...to), ex = e % N, ez = (e / N) | 0, heap = [], est = (k) => Math.hypot(k % N - ex, ((k / N) | 0) - ez) * G * 0.35;
	const push = (k, f) => { let i = heap.push([f, k]) - 1; while (i) { const p = (i - 1) >> 1; if (heap[p][0] <= heap[i][0]) break; [heap[p], heap[i]] = [heap[i], heap[p]]; i = p; } };
	const pop = () => { const top = heap[0], last = heap.pop(); if (heap.length) { heap[0] = last; let i = 0; for (;;) { let c = 2 * i + 1; if (c >= heap.length) break; if (c + 1 < heap.length && heap[c + 1][0] < heap[c][0]) c++; if (heap[i][0] <= heap[c][0]) break; [heap[c], heap[i]] = [heap[i], heap[c]]; i = c; } } return top[1]; };
	best[s] = 0; push(s, est(s));
	while (heap.length) {
		const k = pop(); if (closed[k]) continue; closed[k] = 1; if (k === e) break;
		const i = k % N, j = (k / N) | 0;
		for (const [a, b, l] of MOVES) {
			const x = i + a, z = j + b; if (x < 1 || z < 1 || x >= N - 1 || z >= N - 1) continue;
			const n = z * N + x; if (closed[n] || (shut[n] && n !== e && Math.hypot(x - i, z - j) && !(best[k] < 40))) continue;
			if (Math.abs(a) + Math.abs(b) === 3) { const m1 = (j + Math.sign(b)) * N + i + Math.sign(a), m2 = (j + (Math.abs(b) === 2 ? Math.sign(b) : 0)) * N + i + (Math.abs(a) === 2 ? Math.sign(a) : 0); if ((shut[m1] || shut[m2]) && best[k] > 40) continue; }
			const up = climb(i, j, a, b, l); if (up === Infinity) continue;
			const c = (up + l * (1.6 * ss(0.3, 0.8, steep[n]) + 12 * ss(0.75, 1.2, steep[n]) + 80 * ss(1.05, 1.4, steep[n]) + 0.55 * noise(at(x), at(z), 95, 7))) * Math.min(way[k], way[n]);
			if (best[k] + c < best[n]) { best[n] = best[k] + c; came[n] = k; push(n, best[n] + est(n)); }
		}
	}
	if (came[e] < 0) return null;
	const out = []; for (let k = e; k >= 0; k = came[k]) out.push([at(k % N), at((k / N) | 0)]);
	out.reverse(); out[0] = from.slice(); out[out.length - 1] = to.slice(); return out;
}

// ---- stops ---------------------------------------------------------------------------------------------------------
const LM = Object.fromEntries(rd('data/gen/landmarks.json').LANDMARKS.map((l) => [l.id, l])), SPOT = Object.fromEntries(REG.regions.flatMap((r) => (r.spots || []).map((s) => [s.id, [s.x, s.z]])));
/** Where a path to this stop ends: beside a building, not in it. */
const room = (s) => (typeof s === 'string' && LM[s] ? clamp((LM[s].r || 6) * 0.6, 5, 15) : typeof s === 'string' && SPOT[s] ? 5 : 0);
/** Where the beach of a bay begins, coming from inland. */
const landing = (c) => { for (let t = 0; t < c.r * 1.6; t += 3) { const x = c.x + c.inland[0] * t, z = c.z + c.inland[1] * t; if (height(x, z) > 1.4) return [x, z]; } return [c.x + c.inland[0] * c.r, c.z + c.inland[1] * c.r]; };
const COVE = Object.fromEntries(REG.coves.map((c) => [c.id, landing(c)]));
{ const w = REG.regions.find((r) => r.id === 'lampwick_fen').walk; Object.assign(NAMED, { fen_east: w[0], fen_west: w[w.length - 1] }); }
function place(s, near) {
	if (Array.isArray(s)) return s;
	if (COVE[s]) return COVE[s];
	if (s === 'road') { let m = 1e9, p = null; for (const r of roads.slice(0, 7)) along(r, 6, (x, z) => { const d = Math.hypot(x - near[0], z - near[1]); if (d < m) { m = d; p = [x, z]; } }); return p; }
	const p = NAMED[s] || SPOT[s] || (LM[s] && [LM[s].x, LM[s].z]); if (!p) throw new Error('no such stop: ' + s); return p;
}
/** The nearest cell a walker can stand on. */
function footing(p) { const k = cell(...p); if (!shut[k]) return p; for (let r = 1; r < 12; r++) { let m = 1e9, q = null; for (let b = -r; b <= r; b++) for (let a = -r; a <= r; a++) { const x = ci(p[0]) + a, z = ci(p[1]) + b; if (x < 1 || z < 1 || x > N - 2 || z > N - 2 || shut[z * N + x]) continue; const d = Math.hypot(at(x) - p[0], at(z) - p[1]); if (d < m) { m = d; q = [at(x), at(z)]; } } if (q) return q; } return p; }

const resample = (line, step) => { const out = [line[0]]; let carry = 0; for (let q = 1; q < line.length; q++) { const [a, b] = [line[q - 1], line[q]], l = Math.hypot(b[0] - a[0], b[1] - a[1]); let t = step - carry; while (t < l) { out.push([lerp(a[0], b[0], t / l), lerp(a[1], b[1], t / l)]); t += step; } carry = (carry + l) % step; } out.push(line[line.length - 1]); return out; };
/** How steep the ground lies round a point (rise over run, over 4 m). */
const tilt = (x, z) => Math.hypot(height(x + 2, z) - height(x - 2, z), height(x, z + 2) - height(x, z - 2)) / 4;
/** Rounded corners, never into the water nor onto a steeper flank. */
function smooth(line) {
	let p = resample(line, 5); const base = p.map((q) => q.slice());
	for (let pass = 0; pass < 9; pass++) { const o = p.map((q) => q.slice()); for (let i = 1; i < p.length - 1; i++) { const x = (o[i - 1][0] + 2 * o[i][0] + o[i + 1][0]) / 4, z = (o[i - 1][1] + 2 * o[i][1] + o[i + 1][1]) / 4; if ((height(x, z) > 0.7 || height(...base[i]) < 0.9) && (tilt(x, z) < 0.8 || tilt(x, z) < tilt(...o[i]) + 0.02)) p[i] = [x, z]; } }
	// where it still lies across a flank, it moves to the gentler ground beside it
	for (let pass = 0; pass < 4; pass++) for (let i = 1; i < p.length - 1; i++) {
		const t0 = tilt(...p[i]); if (t0 < 0.95) continue;
		const dx = p[i + 1][0] - p[i - 1][0], dz = p[i + 1][1] - p[i - 1][1], l = Math.hypot(dx, dz) || 1;
		const climb = (x, z) => Math.max(...[p[i - 1], p[i + 1]].map((q) => Math.abs(height(x, z) - height(...q)) / (Math.hypot(x - q[0], z - q[1]) || 1)));
		let best = t0 * t0 + 2 * climb(...p[i]) ** 2, to = null;
		for (let d = -6; d <= 6; d += 1) { const x = p[i][0] - dz / l * d, z = p[i][1] + dx / l * d, c = tilt(x, z) ** 2 + 2 * climb(x, z) ** 2 + (d / 8) ** 2; if (c < best && height(x, z) > 0.7 && climb(x, z) <= Math.max(0.85, climb(...p[i]))) { best = c; to = [x, z]; } }
		if (to) p[i] = to;
	}
	return p;
}
const simplify = (p, tol) => { if (p.length < 3) return p; const [a, b] = [p[0], p[p.length - 1]], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; let m = 0, w = 0; for (let i = 1; i < p.length - 1; i++) { const d = l < 1.5 ? Math.hypot(p[i][0] - a[0], p[i][1] - a[1]) : Math.abs((b[0] - a[0]) * (p[i][1] - a[1]) - (b[1] - a[1]) * (p[i][0] - a[0])) / l; if (d > m) { m = d; w = i; } } return m <= tol ? [a, b] : [...simplify(p.slice(0, w + 1), tol).slice(0, -1), ...simplify(p.slice(w), tol)]; };

const out = [];
/** The nearest point of the road and of the paths so far, within reach. */
function onto(p, reach) {
	let m = reach, q = null; const see = (l) => { for (let i = 1; i < l.length; i++) { const [a, b] = [l[i - 1], l[i]], dx = b[0] - a[0], dz = b[1] - a[1], t = clamp(((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz || 1), 0, 1), x = a[0] + dx * t, z = a[1] + dz * t, d = Math.hypot(x - p[0], z - p[1]); if (d < m) { m = d; q = [x, z]; } } };
	for (const r of roads) see(r); for (const t of out) if (!t.over) see(t.pts); return q;
}
// a region's own crossing with a course of its own (regions.mjs `walk`: the boardwalk through the fen)
const COURSE = {}; for (const { walk: w } of REG.regions) if (w) { const a = String(w[0]), b = String(w[w.length - 1]); COURSE[a + '|' + b] = w; COURSE[b + '|' + a] = [...w].reverse(); }
const crossing = new Set(Object.values(LINKS).flatMap(([a, b]) => { const [p, q] = [place(a), place(b)].map(String); return [p + '|' + q, q + '|' + p]; }).concat(Object.keys(COURSE)));
for (const [id, stops] of Object.entries(NET)) {
	let here = null, name = null;
	for (let q = 0; q < stops.length; q++) {
		const s = stops[q], next = q + 1 < stops.length ? place(stops[q + 1], [0, 0]) : null, p = s === 'road' ? place(s, here || next) : place(s);
		if (here) {
			if (crossing.has(here + '|' + p)) { out.push({ id: `${id}_${q}`, over: true, pts: COURSE[here + '|' + p] || [here, p] }); here = p; name = s; continue; }
			let line = walk(footing(here), footing(p));
			if (!line) { console.log('NO WAY', id, name, '->', s); here = p; name = s; continue; }
			// what runs along the road or an older path is that path
			const own = []; let piece = []; for (let i = 0; i < line.length; i++) { const free = way[cell(...line[i])] === 1; if (free) { if (!piece.length && i) piece.push(line[i - 1]); piece.push(line[i]); } else if (piece.length) { piece.push(line[i]); own.push(piece); piece = []; } } if (piece.length) own.push(piece);
			for (const [n, o] of own.entries()) {
				const joins = [o[0] !== line[0], o[o.length - 1] !== line[line.length - 1]];   // which ends run into an older path
				if (o.length < 3 || (joins[0] && joins[1] && o.length < 7)) continue;
				for (const e of [0, 1]) if (joins[e]) { const q = onto(o[e ? o.length - 1 : 0], 26); if (q) e ? o.push(q) : o.unshift(q); }
				let l = smooth(o); const cut = (e, r) => { if (r) while (l.length > 2 && Math.hypot(l[e ? l.length - 1 : 0][0] - e2[0], l[e ? l.length - 1 : 0][1] - e2[1]) < r) e ? l.pop() : l.shift(); }; let e2 = here;
				if (o === own[0] && !Array.isArray(name)) cut(0, room(name)); e2 = p; if (o === own[own.length - 1] && !Array.isArray(s)) cut(1, room(s));
				if (l.length < 3) continue;
				lane(l, 0.3); out.push({ id: `${id}_${q}${own.length > 1 ? '_' + n : ''}`, pts: l });
			}
		}
		here = p; name = s;
	}
}
// the regions' places draw their own last steps by hand
for (const [id, row] of Object.entries(OWN)) for (const [i, line] of (row.trails || []).entries()) { const q = onto(line[0], 30), l = smooth(q ? [q, ...line] : line); lane(l, 0.3); out.push({ id: `${id}_own${i}`, pts: l }); }

// and boards over the wet, each a line of its own (row.boards)
for (const [id, row] of Object.entries(OWN)) for (const [i, line] of (row.boards || []).entries()) out.push({ id: `${id}_boards${i}`, over: true, pts: line });

// ---- what the ground gets ------------------------------------------------------------------------------------------
// Distance to a line, kept 0.2 m from zero: a footpath is narrower than the road. Floors of the places: negative inside.
const REACH = 9, NARROW = 0.2, mark = new Map();
const tex = (x) => Math.floor((x + HALF) / 2), mid = (i) => (i + 0.5) * 2 - HALF;
const note = (k, v) => { const o = mark.get(k); if (o === undefined || v < o) mark.set(k, v); };
for (const t of out) if (!t.over || t.pts.length > 2) for (let q = 1; q < t.pts.length; q++) {      // under a boardwalk little grows
	const [a, b] = [t.pts[q - 1], t.pts[q]], dx = b[0] - a[0], dz = b[1] - a[1], ll = dx * dx + dz * dz || 1;
	for (let j = tex(Math.min(a[1], b[1]) - REACH); j <= tex(Math.max(a[1], b[1]) + REACH); j++) for (let i = tex(Math.min(a[0], b[0]) - REACH); i <= tex(Math.max(a[0], b[0]) + REACH); i++) {
		if (i < 0 || j < 0 || i >= DN || j >= DN) continue; const u = clamp(((mid(i) - a[0]) * dx + (mid(j) - a[1]) * dz) / ll, 0, 1), d = Math.hypot(mid(i) - a[0] - dx * u, mid(j) - a[1] - dz * u);
		if (d < (t.over ? 4 : REACH)) note(j * DN + i, t.over ? Math.max(0.02, d - 0.25) : d + NARROW);
	}
}
for (const row of Object.values(OWN)) for (const [x, z, r, soil] of row.clear || []) for (let j = tex(z - r - 4); j <= tex(z + r + 4); j++) for (let i = tex(x - r - 4); i <= tex(x + r + 4); i++) { const d = Math.hypot(mid(i) - x, mid(j) - z) - r; if (d < 4) note(j * DN + i, d < 0.6 ? (soil ? 0.2 : -1.6) : d * 1.4 + (soil ? 0.2 : 0)); }
const keys = [...mark.keys()].sort((a, b) => a - b), bin = Buffer.alloc(keys.length * 6);
keys.forEach((k, i) => { bin.writeInt32LE(k, i * 4); bin.writeInt16LE(Math.round(mark.get(k) * 100), keys.length * 4 + i * 2); });
fs.writeFileSync(ROOT + 'data/map/trails.bin', zlib.deflateSync(bin, { level: 9 }));

// ---- benches -------------------------------------------------------------------------------------------------------
// Where a path crosses a flank it is cut into it: level from side to side, a bank above it, the spoil below. The ground
// under everything that stands somewhere (gen-map.mjs, .tmp/map/hold.bin) and under the paddies stays as it is.
const holdFile = ROOT + '.tmp/map/hold.bin';
if (!fs.existsSync(holdFile)) throw new Error('no .tmp/map/hold.bin: run tools/map/gen-map.mjs first');
const hold = zlib.inflateSync(fs.readFileSync(holdFile)), BENCH = 5.4, FLAT = 1.35, closest = new Map();
const paddies = REG.regions.filter((r) => r.cut).map((r) => ({ ...r.cut, raw: zlib.inflateSync(fs.readFileSync(ROOT + 'data/map/' + r.cut.file)) }));
const paddy = (x, z) => paddies.some((c) => { for (let b = -2; b <= 2; b++) for (let a = -2; a <= 2; a++) { const i = Math.round((x - c.x0) / c.cell) + a, j = Math.round((z - c.z0) / c.cell) + b; if (i >= 0 && j >= 0 && i < c.nx && j < c.nz && c.raw.readInt16LE((j * c.nx + i) * 4 + 2) > 0) return true; } return false; });
for (const t of out) if (!t.over) {
	const P = resample(t.pts, 1), n = P.length; if (n < 4) continue;
	const y = P.map((q) => height(...q)), dir = P.map((_, i) => { const a = P[Math.max(0, i - 2)], b = P[Math.min(n - 1, i + 2)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; return [(b[0] - a[0]) / l, (b[1] - a[1]) / l]; });
	const mean = (v, i, r) => { let m = 0, c = 0; for (let q = Math.max(0, i - r); q <= Math.min(n - 1, i + r); q++) { m += v[q]; c++; } return m / c; };
	const across = P.map(([x, z], i) => Math.abs(height(x - dir[i][1] * 2.4, z + dir[i][0] * 2.4) - height(x + dir[i][1] * 2.4, z - dir[i][0] * 2.4)) / 4.8);
	for (let i = 0; i < n; i++) {
		const w = ss(0.16, 0.36, mean(across, i, 6)) * ss(-1, 7, i) * ss(-1, 7, n - 1 - i); if (w <= 0) continue;
		const [x, z] = P[i], [dx, dz] = dir[i], lev = mean(y, i, 5), up = (mean(y, Math.min(n - 1, i + 3), 5) - mean(y, Math.max(0, i - 3), 5)) / 6;
		for (let j = Math.ceil((z - BENCH + HALF) / 2); j <= (z + BENCH + HALF) / 2; j++) for (let q = Math.ceil((x - BENCH + HALF) / 2); q <= (x + BENCH + HALF) / 2; q++) {
			const ex = q * 2 - HALF - x, ez = j * 2 - HALF - z, a = ex * dx + ez * dz, d = Math.hypot(ex, ez); if (d > BENCH) continue;
			const k = j * HN + q, o = closest.get(k); if (!o || d < o[0]) closest.set(k, [d, w, lev + a * up]);
		}
	}
}
const benches = [];
for (const [k, [d, w, y]] of closest) {
	const x = (k % HN) * 2 - HALF, z = Math.floor(k / HN) * 2 - HALF, far = hold[k] / 4, m = w * ss(BENCH, FLAT, d) * ss(0.5, 8, far); if (m <= 0.01 || H[k] < 0.4 || paddy(x, z)) continue;
	const v = Math.round(clamp((y - H[k]) * m, -3.2, 2.2) * 100); if (Math.abs(v) >= 4 && H[k] + v / 100 > 0.35) benches.push([k, v]);
}
// a round water of a wayside: level ground about it, a hollow inside (row.basin: its radius)
for (const row of Object.values(OWN)) if (row.basin) {
	const [x, z] = row.site, r = row.basin, i0 = Math.round((x + HALF) / 2), j0 = Math.round((z + HALF) / 2), at = (a, q) => H[Math.round((z + Math.sin(a) * q + HALF) / 2) * HN + Math.round((x + Math.cos(a) * q + HALF) / 2)];
	let y = 0; for (let a = 0; a < 16; a++) y += at(a * TAU / 16, r + 1.5) / 16;
	for (let j = j0 - 6; j <= j0 + 6; j++) for (let i = i0 - 6; i <= i0 + 6; i++) {
		const d = Math.hypot(i * 2 - HALF - x, j * 2 - HALF - z), k = j * HN + i; if (d > r + 7.5) continue;
		const goal = d < r ? y - 0.3 - 0.5 * (1 - (d / r) ** 2) : lerp(y, H[k], ss(r + 1.6, r + 7.5, d)), v = Math.round(clamp(goal - H[k], -3.2, 2.2) * 100), o = benches.findIndex((q) => q[0] === k);
		if (o >= 0) benches.splice(o, 1); if (Math.abs(v) >= 2) benches.push([k, v]);
	}
}
benches.sort((a, b) => a[0] - b[0]);
{ const b = Buffer.alloc(benches.length * 6); benches.forEach(([k, v], i) => { b.writeInt32LE(k, i * 4); b.writeInt16LE(v, benches.length * 4 + i * 2); H[k] += v / 100; }); fs.writeFileSync(ROOT + 'data/map/bench.bin', zlib.deflateSync(b, { level: 9 })); }

// ---- finger posts ---------------------------------------------------------------------------------------------------
// Where paths part, a post says what lies which way: for every branch the nearest named place that is reached by it.
const node = [], link = [], lineOf = [];
function string(line, id) { const first = node.length; resample(line, 6).forEach((q, i) => { node.push(q); link.push([]); lineOf.push(id); if (i) join(node.length - 1, node.length - 2); }); return [first, node.length - 1]; }
function join(a, b) { const d = Math.hypot(node[a][0] - node[b][0], node[a][1] - node[b][1]); link[a].push([b, d]); link[b].push([a, d]); }
const nearestNode = (p, reach, not = -1) => { let m = reach, k = -1; for (let i = 0; i < node.length; i++) { if (lineOf[i] === not) continue; const d = Math.hypot(node[i][0] - p[0], node[i][1] - p[1]); if (d < m) { m = d; k = i; } } return k; };
const ends = []; let lineId = 0; for (const l of [...roads, ...out.map((t) => t.pts)]) { ends.push([lineId, ...string(l, lineId), lineId >= roads.length]); lineId++; }
const parts = [];
for (const [id, a, b, path] of ends) for (const e of [a, b]) { const k = nearestNode(node[e], 26, id); if (k >= 0) { join(e, k); if (path) parts.push(node[k]); } }
const MARKS = rd("data/gen/landmarks.json").LANDMARKS, dests = [];
for (const q of MARKS) if (!/^(cairn|farm|shrine|bench)/.test(q.id)) dests.push(['lm.' + q.id, q.x, q.z, q.r + 45]);
for (const q of REG.regions) dests.push([q.id, ...q.centre, q.r * 1.1]);
for (const q of REG.coves) if (OWN[q.id]) dests.push([q.id, OWN[q.id].x ?? q.x, OWN[q.id].z ?? q.z, (OWN[q.id].r ?? q.r) + 30]);
for (const [id, q] of Object.entries(OWN)) if (q.site && q.named) dests.push([id, ...q.site, q.r + 30]);
const far = new Map();
for (const [id, x, z, r] of dests) {
	const s = nearestNode([x, z], r); if (s < 0) continue;
	const d = new Float64Array(node.length).fill(Infinity), open = [[0, s]]; d[s] = 0;
	while (open.length) { let m = 0; for (let i = 1; i < open.length; i++) if (open[i][0] < open[m][0]) m = i; const [v, k] = open.splice(m, 1)[0]; if (v > d[k] || v > 1700) continue; for (const [n, l] of link[k]) if (v + l < d[n]) { d[n] = v + l; open.push([v + l, n]); } }
	far.set(id, d);
}
const signs = [], big = new Set([...REG.regions.map((q) => q.id), ...Object.keys(OWN), ...MARKS.filter((q) => q.scale === 'large').map((q) => 'lm.' + q.id)]);
const clearOf = (x, z) => { let m = 99; for (const l of [...roads, ...out.map((t) => t.pts)]) for (let i = 1; i < l.length; i++) { const [a, b] = [l[i - 1], l[i]], dx = b[0] - a[0], dz = b[1] - a[1], t = clamp(((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz || 1), 0, 1); m = Math.min(m, Math.hypot(x - a[0] - dx * t, z - a[1] - dz * t)); } return m; };
for (const p of parts) {
	if (signs.some((s) => Math.hypot(s.x - p[0], s.z - p[1]) < 46)) continue;
	const inside = []; for (let i = 0; i < node.length; i++) if (Math.hypot(node[i][0] - p[0], node[i][1] - p[1]) < 15) inside.push(i);
	const ways = []; for (const i of inside) for (const [n] of link[i]) if (!inside.includes(n)) { const yaw = Math.atan2(node[n][0] - p[0], node[n][1] - p[1]); if (!ways.some((w) => Math.abs(Math.atan2(Math.sin(w.yaw - yaw), Math.cos(w.yaw - yaw))) < 0.55)) ways.push({ n, yaw }); }
	if (ways.length < 3) continue;
	const boards = [], used = new Set();
	for (const w of ways) {
		let m = Infinity, to = null; for (const [id, d] of far) { const l = d[w.n]; if (used.has(id) || l < 50 || l > 1500 || ways.some((o) => o !== w && d[o.n] < l + 8)) continue; const c = l * (big.has(id) ? 1 : 1.5); if (c < m) { m = c; to = [id, l]; } }
		if (to) { used.add(to[0]); boards.push([to[0], Math.round(w.yaw * 100) / 100, Math.round((to[1] + 15) / 0.75)]); }
	}
	if (boards.length < 2) continue;
	let at_ = null, m = Infinity; for (let r = 3; r <= 7; r += 0.5) for (let q = 0; q < 24; q++) { const x = p[0] + Math.cos(q * TAU / 24) * r, z = p[1] + Math.sin(q * TAU / 24) * r, d = clearOf(x, z), c = r + Math.max(0, 2.3 - d) * 9 + tilt(x, z) * 5 + (height(x, z) < 0.8 ? 99 : 0); if (c < m) { m = c; at_ = [x, z]; } }
	signs.push({ x: Math.round(at_[0] * 10) / 10, z: Math.round(at_[1] * 10) / 10, boards });
}

const r1 = (v) => Math.round(v * 10) / 10, len = (p) => p.slice(1).reduce((s, q, i) => s + Math.hypot(q[0] - p[i][0], q[1] - p[i][1]), 0);
let total = 0, worst = 0, where = '';
const rows = out.map((t) => { const l = len(t.pts); total += l; let g = 0; if (!t.over) for (let q = 2; q < t.pts.length; q++) { const s = Math.abs(height(...t.pts[q]) - height(...t.pts[q - 2])) / 10; if (s > g) g = s; if (s > worst) { worst = s; where = `${t.id} ${t.pts[q].map(Math.round)}`; } } return { id: t.id, ...(t.over ? { over: true } : {}), len: Math.round(l), grade: Math.round(g * 100) / 100, pts: simplify(t.pts, 0.5).map((q) => q.map(r1)) }; });
fs.writeFileSync(ROOT + 'data/map/trails.json', JSON.stringify({ note: 'Made by tools/map/gen-trails.mjs, do not edit. over: a crossing (a bridge or stepping stones carry it). len: metres. grade: the steepest 10 m. signs: finger posts, boards [place, yaw, paces].', texels: keys.length, bytes: bin.length, benches: benches.length, trails: rows, signs }).replace(/\{"id"/g, '\n{"id"').replace(/\{"x"/g, '\n{"x"') + '\n');
console.log(`${rows.length} pieces, ${(total / 1000).toFixed(1)} km, ${keys.length} texels, steepest ${worst.toFixed(2)} at ${where}; ${signs.length} posts, ${benches.length} points of benches`);
for (const t of rows) if (t.grade > 0.5) console.log('steep', t.id, t.len, 'm', t.grade);

if (arg('preview')) {
	const S = 1280, k2 = 2 * HALF / S, px = Buffer.alloc(S * S * 3);
	for (let j = 0; j < S; j++) for (let i = 0; i < S; i++) { const x = i * k2 - HALF, z = j * k2 - HALF, y = height(x, z), l = clamp(0.62 + (height(x - 4, z - 4) - height(x + 4, z + 4)) * 0.05, 0.25, 1), c = y < 0.3 ? [90, 150, 190] : [150 + y * 0.3, 175 + y * 0.15, 120 + y * 0.45], o = (j * S + i) * 3; for (let q = 0; q < 3; q++) px[o + q] = clamp(c[q] * (y < 0.3 ? 1 : l * 1.25), 0, 255); }
	const dot = (x, z, c) => { const i = Math.round((x + HALF) / k2), j = Math.round((z + HALF) / k2); for (let b = 0; b < 2; b++) for (let a = 0; a < 2; a++) if (i + a >= 0 && j + b >= 0 && i + a < S && j + b < S) px.set(c, ((j + b) * S + i + a) * 3); };
	for (const r of roads) along(r, 3, (x, z) => dot(x, z, [250, 240, 200])); for (const t of out) along(t.pts, 2, (x, z) => dot(x, z, t.over ? [255, 60, 200] : [190, 40, 20]));
	fs.writeFileSync(arg('preview'), Buffer.concat([Buffer.from(`P6 ${S} ${S} 255\n`), px]));
}
