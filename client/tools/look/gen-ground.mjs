// Regenerate the lawn detail tiles the terrain paints open grass with: the web edition's terrain/detail.js layers
// GRASS (0) and CLOVER (1), which the web bakes on the GPU at boot, ported line for line to run here once, and the client's
// own TURF (2): a short sward seen from above, tufts of broad leaves lying over one another, for the lands whose grass is
// too low to hide its ground (docs/systems/lands.md).
//   node tools/look/gen-ground.mjs
// render/tex/ground_{grass,clover,turf}.png    512x512 RGBA: rgb = colour ratio x 0.5 (0.5 = x1), a = height
// render/tex/ground_{grass,clover,turf}_n.png  512x512 RGBA: rg = normal xy x 0.5 + 0.5 (x along u, y along v),
//                                              b = cavity (1 open, 0 crevice), a = accent (flower heads)
// Tiles wrap seamlessly (everything is periodic in uv). Row r of the image is v = (r + 0.5) / 512, as in the web's
// render target, so a terrain shader reading uv = world xz / tile sees the web's orientation.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const out = resolve(here, '../../render/tex');
const SIZE = 512;
const NSTR = [2.2, 2.6, 1.6];   // web detail.js normal strength per layer (height -> slope)

const fract = (x) => x - Math.floor(x);
const mod = (x, y) => x - y * Math.floor(x / y);
const smoothstep = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
const mix3 = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];
const mul3 = (a, b) => [a[0] * b[0], a[1] * b[1], a[2] * b[2]];
const scale3 = (a, s) => [a[0] * s, a[1] * s, a[2] * s];

function h21(px, py) {
  let x = fract(px * 0.1031), y = fract(py * 0.1031), z = fract(px * 0.1031);
  const d = x * (y + 33.33) + y * (z + 33.33) + z * (x + 33.33);
  x += d; y += d; z += d;
  return fract((x + y) * z);
}
function h22(px, py) {
  let x = fract(px * 0.1031), y = fract(py * 0.1030), z = fract(px * 0.0973);
  const d = x * (y + 33.33) + y * (z + 33.33) + z * (x + 33.33);
  x += d; y += d; z += d;
  return [fract((x + y) * z), fract((x + z) * y)];
}
function vn(u, v, P) {
  const px = u * P, py = v * P, ix = Math.floor(px), iy = Math.floor(py), fx = px - ix, fy = py - iy;
  const ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
  const a = h21(mod(ix, P), mod(iy, P)), b = h21(mod(ix + 1, P), mod(iy, P));
  const c = h21(mod(ix, P), mod(iy + 1, P)), d = h21(mod(ix + 1, P), mod(iy + 1, P));
  return mix(mix(a, b, ux), mix(c, d, ux), uy);
}
function fbm(u, v, P, oct) {
  let s = 0, a = 0.5, t = 0;
  for (let i = 0; i < oct; i++) { s += a * vn(u + i * 0.137, v + i * 0.137, P); t += a; a *= 0.5; P *= 2; }
  return s / t;
}
// scattered tapered brush strokes: [coverage, stroke hash, along 0..1, second hash] of the top-most stroke
function strokes(u, v, P, len, wid, ang, angVar, seed, per) {
  const px = u * P, py = v * P, ix = Math.floor(px), iy = Math.floor(py), fx = px - ix, fy = py - iy;
  let best = [0, -1, 0, 0];
  for (let y = -2; y <= 2; y++) for (let x = -2; x <= 2; x++) {
    const cx = mod(ix + x, P), cy = mod(iy + y, P);
    for (let k = 0; k < per; k++) {
      const hc = h22(cx + seed + k * 13.17, cy + seed + k * 13.17);
      const hh = h21(cx * 1.73 + seed + k * 5.31, cy * 1.73 + seed + k * 5.31);
      const ctx = x + hc[0] - fx, cty = y + hc[1] - fy;
      const a = ang + (hh - 0.5) * angVar, dx = Math.cos(a), dy = Math.sin(a);
      const L = len * (0.6 + 0.8 * fract(hh * 7.3));
      const t = (-ctx * dx - cty * dy) / L;
      if (Math.abs(t) > 0.5) continue;
      const bow = (fract(hh * 3.7) - 0.5) * 0.35 * L;
      const across = (-ctx * -dy + -cty * dx) - bow * (1 - 4 * t * t);
      const w = wid * (0.7 + 0.6 * fract(hh * 11.1)) * (1 - 3.2 * t * t) + 1e-4;
      const cov = 1 - smoothstep(w * 0.45, w, Math.abs(across));
      if (cov > 0.02 && hh > best[1]) best = [cov, hh, t + 0.5, fract(hh * 17.9)];
    }
  }
  if (best[1] < 0) best[1] = 0;
  return best;
}
// soft round dots: [coverage, hash, dist/r]
function dots(u, v, P, r, keep, seed) {
  const px = u * P, py = v * P, ix = Math.floor(px), iy = Math.floor(py), fx = px - ix, fy = py - iy;
  let best = [0, 0, 9];
  for (let y = -1; y <= 1; y++) for (let x = -1; x <= 1; x++) {
    const cx = mod(ix + x, P), cy = mod(iy + y, P);
    const hh = h21(cx + seed, cy + seed);
    if (hh > keep) continue;
    const o = h22(cx + seed * 1.7, cy + seed * 1.7);
    const rr = r * (0.6 + 0.8 * fract(hh * 9.1));
    const d = Math.hypot(x + 0.2 + 0.6 * o[0] - fx, y + 0.2 + 0.6 * o[1] - fy) / rr;
    if (d < best[2]) best = [1 - smoothstep(0.65, 1, d), hh / keep, d];
  }
  return best;
}

// TURF: tufts on a jittered grid of 15 cm, five to a cell, each a narrow fan of leaves 8-15 cm long, combed by the wind;
// the leaves over a point are laid from the lowest to the highest, dark at the root, light at the tip, their two halves a
// shade apart.
const TUFTS = 16;
function turf(u, v) {
  const px = u * TUFTS, py = v * TUFTS, ix = Math.floor(px), iy = Math.floor(py), aa = TUFTS / SIZE, over = [];
  for (let y = -1; y <= 1; y++) for (let x = -1; x <= 1; x++) for (let k = 0; k < 5; k++) {
    const cx = mod(ix + x, TUFTS), cy = mod(iy + y, TUFTS);
    const at = h22(cx * 3.1 + 17 + k * 41.3, cy * 2.7 + 5 + k * 23.9), h = h21(cx * 5.3 + 3 + k * 7.7, cy * 4.1 + 31 + k * 9.1);
    const dx = px - (ix + x + at[0]), dy = py - (iy + y + at[1]);
    if (dx * dx + dy * dy > 1) continue;
    const s = fract(h * 13.7) * 2 - 1, lie = 0.59 + s * (0.7 + 1.5 * s * s), leaves = 4 + Math.floor(3 * fract(h * 31.1));
    for (let j = 0; j < leaves; j++) {
      const q = fract(h * 91.7 + j * 0.618), a = lie + (j - leaves / 2) * 0.24 + (q - 0.5) * 0.34, L = 0.52 + 0.46 * fract(q * 7.3);
      const t = (dx * Math.cos(a) + dy * Math.sin(a)) / L;
      if (t < 0 || t > 1) continue;
      const side = -dx * Math.sin(a) + dy * Math.cos(a) - (q - 0.5) * 0.4 * t * t;
      const w = 0.085 * (0.7 + 0.6 * fract(q * 3.9)) * Math.sqrt(t + 0.05) * Math.pow(1 - t, 0.75);
      const cov = Math.min(1, Math.max(0, (w - Math.abs(side)) / aa + 0.5));
      if (cov > 0) over.push([0.6 * h + 0.3 * Math.sin(t * 2.6) + 0.1 * q, cov, t, q, side > 0 ? 1 : 0]);
    }
  }
  over.sort((a, b) => a[0] - b[0]);
  let c = [0.62, 0.74, 0.8], h = 0.15;
  for (const [z, cov, t, q, half] of over) {
    const tip = mix3([1.42, 1.34, 0.98], [1.2, 1.28, 1.06], fract(q * 5.7));
    c = mix3(c, scale3(mix3([0.72, 0.84, 0.88], tip, smoothstep(0.1, 0.95, t)), (0.9 + 0.2 * q) * (half ? 1.04 : 0.96)), cov);
    h = mix(h, 0.25 + 0.6 * z, cov);
  }
  return [c, h];
}

function layer(id, u, v) {
  const big = fbm(u, v, 3, 4);
  let c, h, a;
  if (id === 0) { // meadow grass: soft blotches + combed blade strokes in light and dark greens, sparse flower dots
    c = mix3([0.86, 0.9, 0.9], [1.08, 1.06, 0.96], smoothstep(0.3, 0.7, big));
    const s1 = strokes(u, v, 22, 0.95, 0.075, 1.15, 1.1, 1, 3);
    const s2 = strokes(u + 0.31, v + 0.31, 30, 0.8, 0.07, 1.25, 1.4, 9, 3);
    const dark = [0.72, 0.84, 0.86], light = [1.22, 1.2, 0.9];
    c = mix3(c, scale3(dark, 0.92 + 0.16 * s2[1]), s2[0] * 0.85);
    c = mix3(c, scale3(mix3(light, [1.1, 1.18, 0.95], s1[3]), 0.85 + 0.25 * s1[2]), s1[0] * 0.9);
    c = scale3(c, 0.93 + 0.14 * vn(u, v, 96));
    h = Math.min(1, Math.max(0, 0.35 + 0.45 * s1[0] * (0.4 + 0.6 * s1[2]) + 0.2 * s2[0] - 0.15 * (1 - big)));
    a = dots(u, v, 18, 0.18, 0.16, 4)[0];
  } else if (id === 2) {
    [c, h] = turf(u, v);
    c = scale3(mul3(c, [1.04, 1.03, 1.02]), 0.94 + 0.12 * big);
    a = dots(u, v, 18, 0.18, 0.16, 4)[0];
  } else { // clover: trefoil leaf clusters with pale chevrons, white clover heads
    c = scale3([0.8, 0.98, 0.86], 0.9 + 0.15 * big);
    const px = u * 14, py = v * 14, ix = Math.floor(px), iy = Math.floor(py), fx = px - ix, fy = py - iy;
    let leaf = 0, rim = 0;
    for (let y = -1; y <= 1; y++) for (let x = -1; x <= 1; x++) {
      const cx = mod(ix + x, 14), cy = mod(iy + y, 14);
      const hc = h22(cx, cy);
      const ctx = x + 0.5 + (hc[0] - 0.5) * 0.8 - fx, cty = y + 0.5 + (hc[1] - 0.5) * 0.8 - fy;
      const rot = h21(cx + 2, cy + 2) * 6.2832;
      for (let k = 0; k < 3; k++) {
        const ang = rot + k * 2.0944;
        const d = Math.hypot(ctx + Math.cos(ang) * 0.2, cty + Math.sin(ang) * 0.2) / 0.2;
        leaf = Math.max(leaf, 1 - smoothstep(0.75, 1, d));
        rim = Math.max(rim, smoothstep(0.35, 0.55, d) * (1 - smoothstep(0.55, 0.75, d)));
      }
    }
    c = mix3(scale3(c, 0.72), mul3(c, [1.02, 1.1, 0.98]), leaf);
    c = mix3(c, mul3(c, [1.25, 1.22, 1.12]), rim * leaf * 0.6);
    h = 0.25 + 0.6 * leaf;
    a = dots(u, v, 7, 0.2, 0.22, 21)[0];
  }
  return { c: c.map((x) => Math.min(2, Math.max(0, x))), h, a };
}

const byte = (x) => Math.round(Math.min(1, Math.max(0, x)) * 255);

function bake(id) {
  const alb = new Uint8Array(SIZE * SIZE * 4), nrm = new Uint8Array(SIZE * SIZE * 4), acc = new Float32Array(SIZE * SIZE);
  for (let r = 0; r < SIZE; r++) for (let q = 0; q < SIZE; q++) {
    const l = layer(id, (q + 0.5) / SIZE, (r + 0.5) / SIZE), i = (r * SIZE + q) * 4;
    alb[i] = byte(l.c[0] * 0.5); alb[i + 1] = byte(l.c[1] * 0.5); alb[i + 2] = byte(l.c[2] * 0.5); alb[i + 3] = byte(l.h);
    acc[r * SIZE + q] = l.a;
  }
  // normal + cavity from the stored (8-bit) height, as the web's FRAG_NORMAL reads it back
  const hAt = (q, r) => alb[((mod(r, SIZE)) * SIZE + mod(q, SIZE)) * 4 + 3] / 255;
  const k = NSTR[id] * SIZE / 512;
  for (let r = 0; r < SIZE; r++) for (let q = 0; q < SIZE; q++) {
    const hx = hAt(q + 1, r) - hAt(q - 1, r), hy = hAt(q, r + 1) - hAt(q, r - 1);
    const nx = -hx * k, ny = -hy * k, nl = Math.hypot(nx, ny, 1);
    let avg = 0;
    for (let j = -1; j <= 1; j++) for (let i2 = -1; i2 <= 1; i2++) avg += hAt(q + i2 * 3, r + j * 3);
    avg /= 9;
    const cav = Math.min(1, Math.max(0, 1 + (hAt(q, r) - avg) * 2.2));
    const i = (r * SIZE + q) * 4;
    nrm[i] = byte(nx / nl * 0.5 + 0.5); nrm[i + 1] = byte(ny / nl * 0.5 + 0.5); nrm[i + 2] = byte(cav); nrm[i + 3] = byte(acc[r * SIZE + q]);
  }
  return { alb, nrm };
}

function png(w, h, data) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) Buffer.from(data.buffer, y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
  const chunk = (tag, body) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(body.length);
    const tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
    return Buffer.concat([len, tb, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

for (const [id, name] of [[0, 'grass'], [1, 'clover'], [2, 'turf']]) {
  const { alb, nrm } = bake(id);
  writeFileSync(resolve(out, `ground_${name}.png`), png(SIZE, SIZE, alb));
  writeFileSync(resolve(out, `ground_${name}_n.png`), png(SIZE, SIZE, nrm));
}
console.log('wrote', out);
