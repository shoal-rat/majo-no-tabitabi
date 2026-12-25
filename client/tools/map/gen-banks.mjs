#!/usr/bin/env node
// Where the rivers' banks lie on the re-shaped ground (docs/systems/regions.md).
//   node tools/map/gen-banks.mjs
// The bake keeps the distance to its own two brooks in the ground's data texture (channel b, m): gravel and mud to about
// 11 m, damp turf to 24, no beach sand within 30-60 m. The valleys have moved since (gen-map.mjs), so this measures it
// anew from the water that is there now: about 9.5 at a river's edge, less in it, more on land; the Mirror Lake and the
// sea count as open water with beaches, not as a river. Writes data/map/banks.bin (zlib), the texels that differ, which
// systems/world/trails.gd lays into the texture. Deterministic. Run it after gen-map.mjs.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { patchedHeights } from './relief.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..') + '/', W = ROOT + 'assets/world/';
const HALF = 2560, N = 2560, HN = 2561, EDGE = 9.5, FAR = 60, WIDEST = 46;   // m: value at the water's edge, no river any more, half a river's width
const rd = (p) => JSON.parse(fs.readFileSync(p, 'utf8')), clamp = (x, a, b) => Math.min(Math.max(x, a), b);
const ss = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const H = patchedHeights((p) => fs.readFileSync(ROOT + p), zlib.inflateSync, 2561, false), REG = rd(ROOT + 'data/map/regions.json');
const mid = (i) => (i + 0.5) * 2 - HALF, tex = (x) => clamp(Math.floor((x + HALF) / 2), 0, N - 1);

/** Metres to the nearest texel where on(k) holds (exact, two passes of lower envelopes). */
function distance(on) {
	const INF = 1e12, f = new Float64Array(N * N), v = new Int32Array(N), z = new Float64Array(N + 1), d = new Float64Array(N);
	for (let k = 0; k < N * N; k++) f[k] = on(k) ? 0 : INF;
	for (const [st, ln] of [[N, 1], [1, N]]) for (let q = 0; q < N; q++) {
		const o = q * ln; let k = 0; v[0] = 0; z[0] = -INF; z[1] = INF;
		for (let i = 1; i < N; i++) { let s; do { const p = v[k]; s = (f[o + i * st] + i * i - f[o + p * st] - p * p) / (2 * i - 2 * p); } while (s <= z[k] && --k >= 0); k++; v[k] = i; z[k] = s; z[k + 1] = INF; }
		for (let i = 0, m = 0; i < N; i++) { while (z[m + 1] < i) m++; d[i] = (i - v[m]) ** 2 + f[o + v[m] * st]; }
		for (let i = 0; i < N; i++) f[o + i * st] = d[i];
	}
	return Float32Array.from(f, (x) => Math.sqrt(Math.min(x, 1e9)) * 2);
}

const course = new Uint8Array(N * N), wet = new Uint8Array(N * N);
for (const r of REG.rivers) for (let q = 1; q < r.pts.length; q++) { const [a, b] = [r.pts[q - 1], r.pts[q]], n = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1])); for (let t = 0; t <= n; t++) { const x = a[0] + (b[0] - a[0]) * t / n, z = a[1] + (b[1] - a[1]) * t / n; if (Math.max(Math.abs(x), Math.abs(z)) < HALF) course[tex(z) * N + tex(x)] = 1; } }
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { const k = j * HN + i; wet[j * N + i] = (H[k] + H[k + 1] + H[k + HN] + H[k + HN + 1]) / 4 < 0.02 ? 1 : 0; }
const line = distance((k) => course[k]);
const lake = REG.lakes[0], open = (k) => ss(lake.r + 12, lake.r - 28, Math.hypot(mid(k % N) - lake.x, mid(Math.floor(k / N)) - lake.z));
const river = (k) => wet[k] && line[k] < WIDEST && open(k) < 1;
const out = distance(river), into = distance((k) => !river(k));

const w = rd(W + 'world.json').terrain, D = fs.readFileSync(W + w.data.file);
const half = (o) => { const h = D.readUInt16LE(o), e = (h >> 10) & 31, m = h & 1023; return (h & 0x8000 ? -1 : 1) * (e ? 2 ** (e - 15) * (1 + m / 1024) : m * 2 ** -24); };
const at = [], v = [];
for (let k = 0; k < N * N; k++) {
	const old = half(k * 8 + 4); if (out[k] > FAR && old >= FAR) continue;
	let b = out[k] > 0 ? EDGE + out[k] - 1 : Math.max(0, EDGE - into[k] * 0.8); b = Math.min(FAR, b + (FAR - b) * open(k));
	if (Math.abs(b - Math.min(old, FAR)) > 0.4) { at.push(k); v.push(Math.round(b * 4)); }
}
const bin = Buffer.alloc(at.length * 5); at.forEach((k, i) => { bin.writeInt32LE(k, i * 4); bin[at.length * 4 + i] = v[i]; });
fs.writeFileSync(ROOT + 'data/map/banks.bin', Buffer.concat([(() => { const h = Buffer.alloc(4); h.writeInt32LE(at.length); return h; })(), zlib.deflateSync(bin, { level: 9 })]));
console.log(`${at.length} texels, ${(fs.statSync(ROOT + 'data/map/banks.bin').size / 1024).toFixed(0)} kB`);
