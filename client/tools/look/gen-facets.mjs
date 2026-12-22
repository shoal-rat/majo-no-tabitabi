// The broken faces of a rock wall, one tile the rock shaders read at several scales (render/rock.gdshaderinc):
//   node tools/look/gen-facets.mjs
// render/tex/rock_facets.png  1024x1024 RGBA, linear data, wraps both ways, CELLS x CELLS blocks, v up the wall:
//   r  how far the facet turns about the vertical      (0..1, 0.5 = with the wall)
//   g  how far it tips up or down                      (0..1, 0.5 = upright)
//   b  its tone and the worn light line along its proud edges (0..1, 0.5 = the rock's own)
//   a  distance to the nearest open joint, in blocks / REACH (0 on the joint, 1 = none near)
// The blocks are a weighted Voronoi diagram (straight edges, big and small blocks side by side); half of them are cut
// again by one or two straight planes, as a hammer would. A border is an open joint, a proud worn edge or a plain fold.
// Mip-maps average the tilts back to the wall and the tones to the middle: a far facet fades, it never glitters.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const N = 1024, CELLS = 11, REACH = 0.35;
const OPEN = 0.30, PROUD = 0.42;      // share of the borders that are open joints / proud edges
const WOBBLE = 0.012;                 // hand-cut edges, in blocks
const out = resolve(dirname(fileURLToPath(import.meta.url)), '../../render/tex/rock_facets.png');

const mod = (a, n) => ((a % n) + n) % n;
const ss = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
function hash(i, j, k) {
	let h = (Math.imul(i, 374761393) + Math.imul(j, 668265263) + Math.imul(k, 1442695041)) | 0;
	h = Math.imul(h ^ (h >>> 13), 1274126177);
	h = Math.imul(h ^ (h >>> 15), 0x2c1b3c6d);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function wave(u, v, per, k) {   // periodic value noise, `per` cells a side
	const x = u * per, y = v * per, i = Math.floor(x), j = Math.floor(y);
	let fx = x - i, fy = y - j; fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
	const h = (a, b) => hash(mod(a, per), mod(b, per), k) - 0.5;
	return (h(i, j) * (1 - fx) + h(i + 1, j) * fx) * (1 - fy) + (h(i, j + 1) * (1 - fx) + h(i + 1, j + 1) * fx) * fy;
}

const seeds = [];
for (let b = 0; b < CELLS; b++) for (let a = 0; a < CELLS; a++) {
	if (hash(a, b, 21) < 0.14) continue;          // a gap: its neighbours grow into one big face
	const cuts = [];
	for (let k = 0; k < 2; k++) if (hash(a, b, 30 + k) < (k ? 0.24 : 0.62)) {
		const steep = hash(a, b, 32 + k) < 0.6, t = (steep ? 0.12 + 0.36 * hash(a, b, 34 + k) : 1.05 + 0.4 * hash(a, b, 34 + k)) * (hash(a, b, 36 + k) < 0.5 ? -1 : 1);
		cuts.push([Math.cos(t), Math.sin(t), 0.42 * (hash(a, b, 38 + k) - 0.5)]);   // its normal, its offset from the seed
	}
	seeds.push({ id: b * CELLS + a, x: a + 0.5 + 0.9 * (hash(a, b, 1) - 0.5), y: b + 0.5 + 0.9 * (hash(a, b, 2) - 0.5), w: 0.42 * hash(a, b, 4) ** 1.5, cuts });
}

const px = new Uint8Array(N * N * 4);
for (let r = 0; r < N; r++) for (let c = 0; c < N; c++) {
	const u = (c + 0.5) / N, v = (r + 0.5) / N;
	const x = u * CELLS + WOBBLE * (2.4 * wave(u, v, 33, 5) + wave(u, v, 110, 6)), y = v * CELLS + WOBBLE * (2.4 * wave(u, v, 33, 7) + wave(u, v, 110, 8));
	const near = [];
	for (const s of seeds) {
		let dx = s.x - x, dy = s.y - y;
		dx -= CELLS * Math.round(dx / CELLS); dy -= CELLS * Math.round(dy / CELLS);
		if (dx * dx + dy * dy < 9) near.push([dx * dx + dy * dy - s.w, s, dx, dy]);
	}
	near.sort((p, q) => p[0] - q[0]);
	const [d0, s0, x0, y0] = near[0];
	let part = 0, joint = 9, proud = 0;
	const border = (dist, ny, h) => {   // ny: how far the neighbour lies above
		if (h < OPEN) joint = Math.min(joint, dist);
		else if (h < OPEN + PROUD) proud = Math.max(proud, (1 - ss(0.008, 0.05, dist)) * (0.55 + 0.45 * ny));
	};
	for (let k = 1; k < Math.min(near.length, 9); k++) {
		const [d, s, xk, yk] = near[k], l = Math.hypot(xk - x0, yk - y0);
		border((d - d0) / (2 * l), (yk - y0) / l, hash(Math.min(s0.id, s.id), Math.max(s0.id, s.id), 3));
	}
	s0.cuts.forEach(([nx, ny, o], k) => {
		const d = -x0 * nx - y0 * ny - o;           // from the seed to here along the cut's normal
		if (k && part) return;                      // the second plane only cuts what the first left
		if (d > 0) part += 1 + k;
		border(Math.abs(d), d > 0 ? -ny : ny, 0.35 + 0.65 * hash(s0.id, k, 12));
	});
	const id = s0.id, turn = part ? 0.42 * (hash(id, part, 9) - 0.5) + (hash(id, part, 14) < 0.5 ? -0.3 : 0.3) : 0;
	const tone = 0.46 * (2 * hash(id, 0, 11) - 1) + 0.26 * (2 * hash(id, part, 13) - 1) + 0.1 * -y0 + 0.62 * proud;
	const o = (r * N + c) * 4;
	px[o] = Math.round(255 * Math.min(1, Math.max(0, 0.5 + 0.8 * (hash(id, 0, 9) - 0.5) + turn)));
	px[o + 1] = Math.round(255 * hash(id, part, 10));
	px[o + 2] = Math.round(255 * Math.min(1, Math.max(0, 0.5 + 0.5 * tone)));
	px[o + 3] = Math.round(255 * Math.min(1, joint / REACH));
}

function png(filter) {
	const w = N * 4, rows = Buffer.alloc((w + 1) * N);
	for (let y = 0; y < N; y++) {
		rows[y * (w + 1)] = filter;
		for (let x = 0; x < w; x++) {
			const k = y * w + x, left = x >= 4 ? px[k - 4] : 0, above = y ? px[k - w] : 0;
			rows[y * (w + 1) + 1 + x] = px[k] - (filter === 1 ? left : filter === 2 ? above : 0);
		}
	}
	const chunk = (tag, body) => {
		const len = Buffer.alloc(4), tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]), crc = Buffer.alloc(4);
		len.writeUInt32BE(body.length); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
		return Buffer.concat([len, tb, crc]);
	};
	const head = Buffer.alloc(13);
	head.writeUInt32BE(N, 0); head.writeUInt32BE(N, 4); head[8] = 8; head[9] = 6;
	return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}
const file = [0, 1, 2].map(png).sort((a, b) => a.length - b.length)[0];
writeFileSync(out, file);
console.log('rock_facets.png', file.length, 'bytes');
