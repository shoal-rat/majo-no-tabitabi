// The broken faces of a rock wall, two tiles the rock shader lays over each other (render/rock.gdshaderinc):
//   node tools/look/gen-facets.mjs
// render/tex/rock_tiles.png, SIZE x 2 SIZE, imported as an array of two (one texture unit: the web's renderer has none to
// spare): layer 0 the blocks, layer 1 the chips, what has broken off them.
// RGBA, linear data, wrapping both ways, CELLS x CELLS blocks a side, v up the wall:
//   r  how far the plane turns about the vertical   (0..1, 0.5 = with the wall, 1 = +TURN rad, to the right)
//   g  how far it tips up or down                   (0..1, 0.5 = upright, 1 = +TIP toward the sky)
//   b  its tone, the light worn line along a proud edge, the shade in an inner corner (0..1, 0.5 = the rock's own)
//   a  distance to the nearest open joint, in blocks / REACH (0 on the joint, 1 = none near)
//   (the chips hold what they add to the block they lie in; 0.5 0.5 0.5 1 where nothing has broken off)
// The planes are not dealt at random: a slow relief (folds that run up the wall, steps that run along it) is cut into a
// weighted Voronoi diagram, and each cell takes the slope the relief has there, rounded to the rock's few joint
// directions. So neighbours often lie in one plane, a fold is a row of cells, and an edge is proud or an inner corner as
// the two planes say: the light reads as relief, not as tiles. Chips are a third of a block across, never cross its
// edges, and are mostly the bevels knocked off its proud edges; a few blocks are broken right through. Mip-maps average
// the slopes back to the wall: a far facet fades, it never glitters.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const SIZE = 1280, CELLS = 11, CHIPS = 3, REACH = 0.35, TURN = 0.85, TIP = 0.6;
const SETS = [-0.5, 0.03, 0.44], TIPS = [-0.24, 0.02, 0.26];     // the joint directions (rad)
const BEND = 0.14;                    // two planes that differ by more than this meet in an edge
const WOBBLE = 0.012;                 // hand-cut edges, in blocks
const dir = resolve(dirname(fileURLToPath(import.meta.url)), '../../render/tex');

const mod = (a, n) => ((a % n) + n) % n;
const wrap = (d) => d - CELLS * Math.round(d / CELLS);
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const ss = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
function hash(i, j, k) {
	let h = (Math.imul(i, 374761393) + Math.imul(j, 668265263) + Math.imul(k, 1442695041)) | 0;
	h = Math.imul(h ^ (h >>> 13), 1274126177);
	h = Math.imul(h ^ (h >>> 15), 0x2c1b3c6d);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function wave(u, v, pu, pv, k) {   // periodic value noise, pu x pv cells a tile
	const x = u * pu, y = v * pv, i = Math.floor(x), j = Math.floor(y);
	let fx = x - i, fy = y - j; fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
	const h = (a, b) => hash(mod(a, pu), mod(b, pv), k) - 0.5;
	return (h(i, j) * (1 - fx) + h(i + 1, j) * fx) * (1 - fy) + (h(i, j + 1) * (1 - fx) + h(i + 1, j + 1) * fx) * fy;
}
const slope = (f, x, y, dx, dy) => (f((x + dx) / CELLS, (y + dy) / CELLS) - f((x - dx) / CELLS, (y - dy) / CELLS)) / (2 * Math.hypot(dx, dy));
const folds = (u, v) => wave(u, v, 5, 2, 51) + 0.45 * wave(u, v, 9, 4, 52);
const steps = (u, v) => wave(u, v, 3, 5, 53) + 0.5 * wave(u, v, 5, 9, 54);
const cuts = (list, lo, hi) => { const s = [...list].sort((a, b) => a - b); return [s[Math.floor(s.length * lo)], s[Math.floor(s.length * hi)]]; };

// the blocks: big and small ones side by side, a third of them cut in two along a joint
const blocks = [];
for (let b = 0; b < CELLS; b++) for (let a = 0; a < CELLS; a++) {
	if (hash(a, b, 21) < 0.16) continue;          // a gap: its neighbours grow into one big face
	const x = a + 0.5 + 0.9 * (hash(a, b, 1) - 0.5), y = b + 0.5 + 0.9 * (hash(a, b, 2) - 0.5);
	const t = (hash(a, b, 32) < 0.7 ? 0.1 + 0.4 * hash(a, b, 34) : 1.1 + 0.3 * hash(a, b, 34)) * (hash(a, b, 36) < 0.5 ? -1 : 1);
	blocks.push({ id: b * CELLS + a, x, y, w: 0.42 * hash(a, b, 4) ** 1.5, fx: slope(folds, x, y, 0.5, 0), fy: slope(steps, x, y, 0, 0.5),
		cut: hash(a, b, 30) < 0.36 ? [Math.cos(t), Math.sin(t), 0.42 * (hash(a, b, 38) - 0.5)] : null });   // its normal, its offset from the seed
}
const [fx0, fx1] = cuts(blocks.map((s) => s.fx), 0.31, 0.69), [fy0, fy1] = cuts(blocks.map((s) => s.fy), 0.36, 0.84);
for (const s of blocks) {
	const i = s.fx > fx1 ? 0 : s.fx < fx0 ? 2 : 1, j = s.fy > fy1 ? 0 : s.fy < fy0 ? 2 : 1;   // (where the wall swells to the right it faces left)
	s.plane = [0, 1].map((part) => {
		const k = !part ? i : i === 1 ? (s.cut?.[0] > 0 ? 2 : 0) : 1;       // beyond the cut: the next direction
		return { turn: SETS[k] + 0.12 * (hash(s.id, part, 14) - 0.5), tip: TIPS[part && hash(s.id, 1, 16) < 0.4 ? 1 : j] + 0.1 * (hash(s.id, part, 15) - 0.5), tone: 0.3 * (hash(s.id, part, 11) - 0.5) };
	});
}

// The block at (x, y): its plane, its nearest border (distance, the plane beyond, the way there); every near border goes
// to `line`.
const round = [];                     // the blocks that can matter in each cell
function block(x, y, line) {
	const near = [], ci = mod(Math.floor(x), CELLS), cj = mod(Math.floor(y), CELLS);
	let d0 = 9e9, me = null;
	for (const s of round[cj * CELLS + ci] ??= blocks.filter((s) => Math.abs(wrap(s.x - ci - 0.5)) < 2.6 && Math.abs(wrap(s.y - cj - 0.5)) < 2.6)) {
		const dx = wrap(s.x - x), dy = wrap(s.y - y), d = dx * dx + dy * dy - s.w;
		if (d < 4) near.push([d, s, dx, dy]);
		if (d < d0) { d0 = d; me = near[near.length - 1]; }
	}
	const [, s, x0, y0] = me, side = (q, qx, qy) => (q.cut && -qx * q.cut[0] - qy * q.cut[1] - q.cut[2] > 0 ? 1 : 0);
	const part = side(s, x0, y0), my = s.plane[part];
	let best = { d: 9, plane: my, nx: 0, ny: 0 };
	const seen = (d, plane, nx, ny, h) => { if (d < best.d) best = { d, plane, nx, ny }; if (line && d < REACH) line(d, my, plane, nx, ny, h, 1); };
	for (const [d, q, xk, yk] of near) if (q !== s) {
		const l = Math.hypot(xk - x0, yk - y0);
		seen((d - d0) / (2 * l), q.plane[side(q, xk, yk)], (xk - x0) / l, (yk - y0) / l, hash(Math.min(s.id, q.id), Math.max(s.id, q.id), 3));
	}
	if (s.cut) {
		const [nx, ny, o] = s.cut, d = -x0 * nx - y0 * ny - o, k = part ? -1 : 1;
		seen(Math.abs(d), s.plane[1 - part], k * nx, k * ny, 0.4 + 0.6 * hash(s.id, 0, 12));
	}
	return { key: 2 * s.id + part, my, best, y0 };
}
const bend = (a, b, nx, ny) => (b.turn - a.turn) * nx + (b.tip - a.tip) * ny;   // > 0: a proud edge, < 0: an inner corner

// The chips' seeds: which block each lies in, and what it takes off it.
const G = CELLS * CHIPS, chips = [];
for (let b = 0; b < G; b++) for (let a = 0; a < G; a++) {
	const x = (a + 0.5 + 0.92 * (hash(a, b, 41) - 0.5)) / CHIPS, y = (b + 0.5 + 0.92 * (hash(a, b, 42) - 0.5)) / CHIPS, own = block(x, y), e = own.best;
	const r = (k) => hash(a, b, k) - 0.5, broken = hash(own.key, 5, 43) < 0.2;
	let off = null;
	if (e.d < 0.2 && bend(own.my, e.plane, e.nx, e.ny) > BEND && r(44) < 0.24)      // a bevel: half way between the two planes
		off = { turn: 0.5 * (e.plane.turn - own.my.turn) + 0.16 * r(45), tip: 0.5 * (e.plane.tip - own.my.tip) + 0.2 * r(46) + 0.05, tone: 0.1 + 0.2 * r(47) };
	else if (r(44) < (broken ? 0.36 : e.d < 0.2 ? -0.22 : -0.42))
		off = { turn: 0.3 * Math.sign(r(45)) + 0.2 * r(48), tip: 0.34 * r(46), tone: 0.3 * r(47) };
	chips.push({ x, y, of: own.key, id: b * G + a, off });
}
const NONE = { turn: 0, tip: 0, tone: 0 };

// What the borders draw on a pixel: k = 1 for a block's, less for a chip's.
function pen() {
	const p = { joint: 9, light: 0, shade: 0 };
	p.line = (d, a, b, nx, ny, h, k) => {
		const e = bend(a, b, nx, ny);
		if (e > BEND * k) p.light = Math.max(p.light, (1 - ss(0.003, 0.03 * k + 0.008, d)) * (0.45 + 0.35 * h) * ss(BEND * k, 0.5 * k, e));
		else if (e < -BEND * k) {
			p.shade = Math.max(p.shade, (1 - ss(0, 0.16 * k, d)) * ss(BEND * k, 0.7 * k, -e));
			if (h < 0.55) p.joint = Math.min(p.joint, d / k);
		} else if (h < 0.2) p.joint = Math.min(p.joint, d / k);
	};
	return p;
}

const byte = (t) => Math.round(255 * clamp(t, 0, 1)), SUB = 3;   // SUB x SUB samples a texel: edges stay smooth close by
function tile(at) {
	const n = SIZE, px = new Uint8Array(n * n * 4), sum = [0, 0, 0, 0];
	for (let r = 0; r < n; r++) for (let c = 0; c < n; c++) {
		sum.fill(0);
		for (let k = 0; k < SUB * SUB; k++) {
			const u = (c + (k % SUB + 0.5) / SUB) / n, v = (r + (Math.floor(k / SUB) + 0.5) / SUB) / n;
			const x = u * CELLS + WOBBLE * (2.4 * wave(u, v, 33, 33, 5) + wave(u, v, 110, 110, 6)), y = v * CELLS + WOBBLE * (2.4 * wave(u, v, 33, 33, 7) + wave(u, v, 110, 110, 8));
			at(x, y).forEach((t, i) => { sum[i] += Math.min(t, 1) / (SUB * SUB); });
		}
		const o = (r * n + c) * 4;
		px[o] = byte(0.5 + 0.5 * sum[0] / TURN);
		px[o + 1] = byte(0.5 + 0.5 * sum[1] / TIP);
		px[o + 2] = byte(0.5 + 0.5 * sum[2]);
		px[o + 3] = byte(sum[3]);
	}
	return px;
}

const facets = tile((x, y) => {
	const p = pen(), b = block(x, y, p.line);
	return [b.my.turn, b.my.tip, b.my.tone - 0.1 * b.y0 + 0.6 * p.light - 0.42 * p.shade, p.joint / REACH];
});
const broken = tile((x, y) => {
	const own = block(x, y).key, near = [], ci = Math.floor(x * CHIPS), cj = Math.floor(y * CHIPS);
	for (let j = -2; j <= 2; j++) for (let i = -2; i <= 2; i++) {
		const s = chips[mod(cj + j, G) * G + mod(ci + i, G)];
		if (s.of !== own) continue;
		const dx = wrap(s.x - x), dy = wrap(s.y - y);
		near.push([dx * dx + dy * dy, s, dx, dy]);
	}
	if (!near.length) return [0, 0, 0, 9];
	near.sort((p, q) => p[0] - q[0]);
	const p = pen(), [d0, s0, x0, y0] = near[0], me = s0.off || NONE;
	for (const [d, s, xk, yk] of near.slice(1, 7)) if (s.off || s0.off) {
		const l = Math.hypot(xk - x0, yk - y0);
		p.line((d - d0) / (2 * l), me, s.off || NONE, (xk - x0) / l, (yk - y0) / l, hash(Math.min(s0.id, s.id), Math.max(s0.id, s.id), 49), 0.45);
	}
	return [me.turn, me.tip, me.tone + 0.55 * p.light - 0.36 * p.shade, p.joint / REACH];
});

function png(px, n) {
	const w = n * 4, h = px.length / w, pack = (filter) => {
		const rows = Buffer.alloc((w + 1) * h);
		for (let y = 0; y < h; y++) {
			rows[y * (w + 1)] = filter;
			for (let x = 0; x < w; x++) {
				const k = y * w + x, left = x >= 4 ? px[k - 4] : 0, above = y ? px[k - w] : 0;
				rows[y * (w + 1) + 1 + x] = px[k] - (filter === 1 ? left : filter === 2 ? above : 0);
			}
		}
		return zlib.deflateSync(rows, { level: 9 });
	};
	const chunk = (tag, body) => {
		const len = Buffer.alloc(4), tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]), crc = Buffer.alloc(4);
		len.writeUInt32BE(body.length); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
		return Buffer.concat([len, tb, crc]);
	};
	const head = Buffer.alloc(13);
	head.writeUInt32BE(n, 0); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 6;
	const body = [0, 1, 2].map(pack).sort((a, b) => a.length - b.length)[0];
	return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', body), chunk('IEND', Buffer.alloc(0))]);
}
const file = png(Buffer.concat([facets, broken]), SIZE);
writeFileSync(resolve(dir, 'rock_tiles.png'), file);
for (const [name, px] of [['facets', facets], ['chips', broken]]) {
	const mean = [0, 0, 0, 0];
	for (let k = 0; k < px.length; k++) mean[k & 3] += px[k] / (SIZE * SIZE * 255);
	console.log(name, 'mean', mean.map((m) => m.toFixed(3)).join(' '), '(the RESTs in render/rock.gdshaderinc)');
}
console.log('rock_tiles.png', file.length, 'bytes');
