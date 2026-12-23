#!/usr/bin/env node
// The land map (docs/systems/lands.md): which land owns a place, and what its ground looks like.
//   node tools/map/gen-lands.mjs [--preview=<file.png>]
// Reads data/map/lands.json (palettes, character, places), the baked heights and data/map/patch.bin; writes
// data/map/lands.bin: zlib of LAYERS layers of size x size x RGBA8, row = z, colours as the square root of linear:
//   0  land, neighbour, the land's share (0.5 on the border .. 1), blade height / 2
//   1  ground colour, level of the second tone        2  second tone, level of its bare earth
//   3  rock colour, stones                            4  blade tip colour, swell (0 a hollow .. 1 a crown)
//   5  density / 2, droop / 2, dry stalks, clover     6  flower a, level of its drifts                7  flower b, -
// A level is what the shaders' noise has to reach for the share the table asks for (render/lands.gdshaderinc mv_meadow,
// mv_drift; the noise is the bake's), so 0.3 in the table is 30 % of the ground.
// Layers 1-7 are blended over ~70 m between lands already, so a shader reads one place with one bilinear tap each.
// A land is the places of its rows in a power diagram, its borders bent by noise (~±75 m) so none runs straight.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const HALF = 2560, N = 2561, LAYERS = 8;
const rd = (p) => JSON.parse(fs.readFileSync(path.join(ROOT, p), 'utf8'));
const clamp = (x, a, b) => Math.min(Math.max(x, a), b);
const lerp = (a, b, t) => a + (b - a) * t;
const ss = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };

function hash(i, j) {
	let h = (Math.imul(i, 374761393) + Math.imul(j, 668265263)) | 0;
	h = Math.imul(h ^ (h >>> 13), 1274126177);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function vnoise(x, z) {
	const i = Math.floor(x), j = Math.floor(z);
	let u = x - i, v = z - j; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v);
	return lerp(lerp(hash(i, j), hash(i + 1, j), u), lerp(hash(i, j + 1), hash(i + 1, j + 1), u), v);
}
function fbm(x, z, f, o) {
	let s = 0, a = 0.5, t = 0;
	for (let k = 0; k < o; k++) { const m = f * 2 ** k; s += a * vnoise((x + 37 * k) * m, (z - 91 * k) * m); t += a; a *= 0.5; }
	return s / t;
}

// the ground as the game has it: the bake plus the landforms' patch
function heights() {
	const b = fs.readFileSync(path.join(ROOT, 'assets/world', rd('assets/world/world.json').terrain.file));
	const H = Float32Array.from(new Float32Array(b.buffer, b.byteOffset, b.byteLength / 4));
	const L = rd('data/map/landforms.json'), raw = zlib.inflateSync(fs.readFileSync(path.join(ROOT, 'data/map', L.patch.file)));
	for (const r of L.regions) for (let k = 0; k < r.nx * r.nz; k++)
		H[(r.j0 + Math.floor(k / r.nx)) * N + r.i0 + k % r.nx] += (r.stride === 4 ? raw.readInt32LE(r.offset + 4 * k) : raw.readInt16LE(r.offset + 2 * k)) / 100;
	return H;
}

// the bake's terrain noise, as a shader's repeating bilinear tap reads it (ground_noise) at a mip
const NOISE = [fs.readFileSync(path.join(ROOT, 'assets/world/terrain/noise_rgba8.bin'))], NS = 256;
for (let k = 1; k < 4; k++) {
	const n = NS >> k, a = NOISE[k - 1], m = Float32Array.from({ length: n * n * 4 }, (_, q) => {
		const c = q & 3, i = (q >> 2) % n, j = Math.floor((q >> 2) / n), at = (x, z) => a[(z * 2 * n + x) * 4 + c];
		return (at(2 * i, 2 * j) + at(2 * i + 1, 2 * j) + at(2 * i, 2 * j + 1) + at(2 * i + 1, 2 * j + 1)) / 4;
	});
	NOISE.push(m);
}
function noise(u, v, c, mip = 0) {
	const n = NS >> mip, t = NOISE[mip];
	u = (u - Math.floor(u)) * n - 0.5; v = (v - Math.floor(v)) * n - 0.5;
	const i = Math.floor(u), j = Math.floor(v), f = u - i, g = v - j, q = (a, b) => t[(((j + b + n) % n) * n + (i + a + n) % n) * 4 + c] / 255;
	return lerp(lerp(q(0, 0), q(1, 0), f), lerp(q(0, 1), q(1, 1), f), g);
}
// where the shaders read a noise laid along the prevailing wind (lands.gdshaderinc mv_laid)
const slow = (x, z) => noise(x / 270 + 0.31, z / 270 + 0.31, 1, 2);
const laid = (x, z, along, across, o) => {
	const px = x + 26 * Math.sin(z / 67 + 1.3), pz = z + 26 * Math.sin(x / 73);
	return [(0.83 * px + 0.56 * pz) / along + o, (0.83 * pz - 0.56 * px) / across + o];
};
// share of the ground -> level, measured on the same mix of noises the shaders use
function levels(mix) {
	const v = [];
	for (let k = 0; k < 60000; k++) v.push(mix(noise, 5120 * hash(k, 1) - HALF, 5120 * hash(k, 2) - HALF));
	v.sort((a, b) => a - b);
	return (share) => v[Math.min(v.length - 1, Math.floor((1 - share) * v.length))];
}

export function lands() {
	const T = rd('data/map/lands.json'), H = heights(), M = T.size, S = T.step, P = T.lands;
	const h = (x, z) => H[clamp(Math.round((z + HALF) / 2), 0, N - 1) * N + clamp(Math.round((x + HALF) / 2), 0, N - 1)];
	const col = (s) => [1, 3, 5].map((k) => { const v = parseInt(s.slice(k, k + 2), 16) / 255; return Math.sqrt(v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4); });
	const tone = levels((t, x, z) => 0.36 * slow(x, z) + 0.4 * t(...laid(x, z, 620, 155, 0.13), 0, 3) + 0.24 * 0.5);
	const drift = levels((t, x, z) => 0.6 * t(...laid(x, z, 215, 86, 0.2), 2, 2) + 0.4 * t(...laid(x, z, 215, 86, 0.2), 0, 2));
	const bald = levels((t, x, z) => 0.18 * t(x / 57 + 0.77, z / 57 + 0.77, 2) + 0.37 * t(x / 23 + 0.45, z / 23 + 0.45, 1) + 0.45 * t(x / 9.1, z / 9.1, 0));
	const row = P.map((p) => { const g = p.grass; return [...col(p.ground), tone(p.share), ...col(p.second), bald(g.bare), ...col(p.rock), g.stones, ...col(p.tip), g.height / 2,
		g.density / 2, g.droop / 2, g.dry, g.clover, ...col(p.flowers.a), drift(p.flowers.cover), ...col(p.flowers.b), 1]; });
	const out = Buffer.alloc(M * M * 4 * LAYERS), d = new Float64Array(P.length), acc = new Float64Array(28);
	for (let j = 0; j < M; j++) for (let i = 0; i < M; i++) {
		const x0 = -HALF + (i + 0.5) * S, z0 = -HALF + (j + 0.5) * S;
		const x = x0 + 150 * (fbm(x0, z0, 1 / 170, 3) - 0.5) + 40 * (fbm(x0 + 70, z0, 1 / 32, 2) - 0.5);
		const z = z0 + 150 * (fbm(x0 + 900, z0, 1 / 170, 3) - 0.5) + 40 * (fbm(x0, z0 + 70, 1 / 32, 2) - 0.5);
		let a = 0;
		P.forEach((p, k) => {
			d[k] = 1e9;
			for (const [cx, cz, rx, rz] of p.at)      // a plain disc, or a region's own ellipse, which wins over the discs round it
				d[k] = Math.min(d[k], rz ? (Math.hypot((x - cx) / rx, (z - cz) / rz) - 1) * Math.min(rx, rz) * 2.5 : Math.max(Math.hypot(x - cx, z - cz) - rx, -90));
			if (d[k] < d[a]) a = k;
		});
		let b = a ? 0 : 1, sum = 0;
		acc.fill(0);
		P.forEach((p, k) => {
			if (k !== a && d[k] < d[b]) b = k;
			const w = Math.max(0, 1 - (d[k] - d[a]) / T.blend) ** 2;
			if (w > 0) { sum += w; for (let c = 0; c < 28; c++) acc[c] += w * row[k][c]; }
		});
		const y = h(x0, z0), ring = (r) => (h(x0 + r, z0) + h(x0 - r, z0) + h(x0, z0 + r) + h(x0, z0 - r)) / 4 - y;
		let swell = clamp(0.5 - 0.03 * ring(28) - 0.055 * ring(72), 0, 1);
		for (const [cx, cz, r, v] of T.shade) swell = lerp(v, swell, ss(r * 0.75, r * 1.2, Math.hypot(x0 - cx, z0 - cz)));
		const o = (j * M + i) * 4;
		out[o] = a; out[o + 1] = b; out[o + 2] = Math.round(255 * (0.5 + 0.5 * ss(0, T.blend, d[b] - d[a])));
		for (let c = 0; c < 28; c++) out[((c >> 2) + 1) * M * M * 4 + o + (c & 3)] = Math.round(255 * clamp(acc[c] / sum, 0, 1));
		out[o + 3] = out[4 * M * M * 4 + o + 3];      // the blades' height changes places with the swell: the ground reads the swell everywhere
		out[4 * M * M * 4 + o + 3] = Math.round(255 * swell);
	}
	const file = zlib.deflateSync(out, { level: 9 });
	fs.writeFileSync(path.join(ROOT, 'data/map/lands.bin'), file);
	console.log(`lands: ${P.length} lands, ${M}x${M}, ${out.length} B raw, ${file.length} B zlib`);
	return { T, H, out };
}

// a painter's plan of the island for tuning the palettes: ground, second tone, swell, hill shade
function preview(file, { T, H, out }) {
	const W = 1280, Z0 = -1700, Z1 = 1100, ht = Math.round(W * (Z1 - Z0) / (2 * HALF)), px = Buffer.alloc((W * 3 + 1) * ht), M = T.size;
	const tap = (l, x, z) => { const u = clamp((x + HALF) / T.step - 0.5, 0, M - 1.01), v = clamp((z + HALF) / T.step - 0.5, 0, M - 1.01), i = Math.floor(u), j = Math.floor(v), f = u - i, g = v - j;
		return [0, 1, 2, 3].map((c) => { const q = (a, b) => out[(l * M * M + (j + b) * M + i + a) * 4 + c] / 255; return lerp(lerp(q(0, 0), q(1, 0), f), lerp(q(0, 1), q(1, 1), f), g); }); };
	const h = (x, z) => H[clamp(Math.round((z + HALF) / 2), 0, N - 1) * N + clamp(Math.round((x + HALF) / 2), 0, N - 1)];
	for (let r = 0; r < ht; r++) for (let c = 0; c < W; c++) {
		const x = -HALF + (c + 0.5) * 2 * HALF / W, z = Z0 + (r + 0.5) * (Z1 - Z0) / ht, y = h(x, z), o = r * (W * 3 + 1) + 1 + c * 3;
		let rgb = [0.05, 0.16, 0.36];
		if (y > 0.2) {
			const sw = tap(4, x, z)[3], a = tap(1, x, z), b = tap(2, x, z), k = tap(3, x, z), gx = h(x + 4, z) - h(x - 4, z), gz = h(x, z + 4) - h(x, z - 4), ny = 8 / Math.hypot(gx, 8, gz);
			const m = ss(a[3] - 0.05, a[3] + 0.09, 0.36 * slow(x, z) + 0.4 * noise(...laid(x, z, 620, 155, 0.13), 0, 3) + 0.24 * sw), steep = ss(0.86, 0.72, ny);
			const lit = (0.45 + 0.75 * clamp((-gx * 0.5 - gz * 0.3 + 8 * 0.75) / Math.hypot(gx, 8, gz), 0, 1)) * lerp(0.78, 1.12, sw);
			rgb = [0, 1, 2].map((q) => lerp(lerp(a[q], b[q], m), k[q], steep) ** 2 * lit);
		}
		for (let q = 0; q < 3; q++) px[o + q] = Math.round(255 * clamp(rgb[q] <= 0.0031308 ? rgb[q] * 12.92 : 1.055 * rgb[q] ** (1 / 2.4) - 0.055, 0, 1));
	}
	const chunk = (tag, body) => { const len = Buffer.alloc(4), tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]), crc = Buffer.alloc(4); len.writeUInt32BE(body.length); crc.writeUInt32BE(zlib.crc32(tb) >>> 0); return Buffer.concat([len, tb, crc]); };
	const head = Buffer.alloc(13); head.writeUInt32BE(W, 0); head.writeUInt32BE(ht, 4); head[8] = 8; head[9] = 2;
	fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(px)), chunk('IEND', Buffer.alloc(0))]));
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
	const made = lands(), pv = (process.argv.find((a) => a.startsWith('--preview=')) || '').split('=')[1];
	if (pv) preview(pv, made);
}
