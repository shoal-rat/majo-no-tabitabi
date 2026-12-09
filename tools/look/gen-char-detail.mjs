// The characters' surface detail (render/cel.gdshader detail_tex), procedural, no source art:
//   node tools/look/gen-char-detail.mjs
// render/tex/char_detail.png  256x256 RGBA, every channel tiles and averages ~0.5 (its far mips fade to neutral):
//   r  wool 3/1 twill (serge): 16 round yarns across the tile, the warp floats over three wefts stepping one per row
//      (the diagonal rib)
//   g  plain weave for cotton / linen: 32 yarns, over one under one, each yarn a little thicker or thinner (slubs)
//   b  leather: a pebbled grain (soft domed cells, the creases between them low) with a fine tooth
//   a  fibre: a tileable fbm (felt, the mottling of dyed cloth); the shader reads it twice (fine and broad)
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const out = resolve(here, '../../render/tex/char_detail.png');
const N = 256;

function png(w, h, data) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    rows[y * (w * 4 + 1)] = 0;
    Buffer.from(data.buffer, y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
  }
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

// integer hash → [0, 1)
function hash(x, y, s) {
  let h = (x * 374761393 + y * 668265263 + s * 2147483647) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
const fract = (v) => v - Math.floor(v);
const smooth = (t) => t * t * (3 - 2 * t);
const mod = (a, n) => ((a % n) + n) % n;

// value noise with period p cells over the tile
function vnoise(u, v, p, s) {
  const x = u * p, y = v * p;
  const xi = Math.floor(x), yi = Math.floor(y);
  const fx = smooth(x - xi), fy = smooth(y - yi);
  const h = (i, j) => hash(mod(xi + i, p), mod(yi + j, p), s);
  const a = h(0, 0) + (h(1, 0) - h(0, 0)) * fx;
  const b = h(0, 1) + (h(1, 1) - h(0, 1)) * fx;
  return a + (b - a) * fy;
}
function fbm(u, v, p0, oct, s) {
  let t = 0, w = 0, a = 1, p = p0;
  for (let o = 0; o < oct; o++) { t += vnoise(u, v, p, s + o * 17) * a; w += a; a *= 0.55; p *= 2; }
  return t / w;
}

// a round yarn across its width t in [0, 1], dipping at the ends of its float s in [0, 1]
const yarn = (t, s) => Math.sqrt(Math.max(0, Math.sin(Math.PI * t))) * Math.pow(Math.max(0, Math.sin(Math.PI * s)), 0.35);

function twill(u, v) {
  const n = 16, x = u * n, y = v * n;
  const i = Math.floor(x), j = Math.floor(y), fx = x - i, fy = y - j;
  const ph = mod(i + j, 4);
  // the yarn's ply twist: a faint slant along each float
  if (ph < 3) {
    const s = (ph + fy) / 3;
    return yarn(fx, s) * (0.86 + 0.14 * Math.sin(2 * Math.PI * (fy * 3 + fx * 0.8)));
  }
  return 0.8 * yarn(fy, fx) * (0.86 + 0.14 * Math.sin(2 * Math.PI * (fx + fy * 0.8)));
}

function plain(u, v) {
  const n = 32, x = u * n, y = v * n;
  const i = Math.floor(x), j = Math.floor(y), fx = x - i, fy = y - j;
  // slubs: each yarn's own thickness, swelling and thinning along it
  const warpT = 0.8 + 0.4 * hash(i, 0, 5) + 0.25 * (vnoise(i / n, v, 6, 9) - 0.5);
  const weftT = 0.8 + 0.4 * hash(0, j, 6) + 0.25 * (vnoise(u, j / n, 6, 10) - 0.5);
  if ((i + j) % 2 === 0) return yarn(fx, fy) * warpT;
  return yarn(fy, fx) * weftT * 0.94;
}

// tileable Worley F1 / F2 over a k x k grid of jittered points
function worley(u, v, k, s) {
  const x = u * k, y = v * k;
  const xi = Math.floor(x), yi = Math.floor(y);
  let f1 = 9, f2 = 9;
  for (let dj = -1; dj <= 1; dj++) for (let di = -1; di <= 1; di++) {
    const ci = xi + di, cj = yi + dj;
    const px = ci + 0.15 + 0.7 * hash(mod(ci, k), mod(cj, k), s);
    const py = cj + 0.15 + 0.7 * hash(mod(ci, k), mod(cj, k), s + 1);
    const d = Math.hypot(px - x, py - y);
    if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) f2 = d;
  }
  return [f1, f2];
}

function pebble(u, v) {
  const [f1, f2] = worley(u, v, 22, 31);
  const crease = smooth(Math.min(1, (f2 - f1) / 0.32));
  const dome = 1 - Math.min(1, f1 / 0.75);
  const [g1, g2] = worley(u, v, 57, 47);
  const fine = smooth(Math.min(1, (g2 - g1) / 0.3));
  return 0.62 * crease + 0.22 * dome + 0.16 * fine + 0.06 * (vnoise(u, v, 64, 3) - 0.5);
}

const ch = [new Float32Array(N * N), new Float32Array(N * N), new Float32Array(N * N), new Float32Array(N * N)];
for (let y = 0; y < N; y++) {
  for (let x = 0; x < N; x++) {
    // supersample the woven patterns 3x3 (their yarn edges stay smooth in the base mip)
    let r = 0, g = 0;
    for (let sy = 0; sy < 3; sy++) for (let sx = 0; sx < 3; sx++) {
      const u = (x + (sx + 0.5) / 3) / N, v = (y + (sy + 0.5) / 3) / N;
      r += twill(u, v); g += plain(u, v);
    }
    const u = (x + 0.5) / N, v = (y + 0.5) / N;
    const fuzz = fbm(u, v, 64, 2, 71) - 0.5;
    const k = y * N + x;
    ch[0][k] = r / 9 + 0.12 * fuzz;
    ch[1][k] = g / 9 + 0.08 * fuzz;
    ch[2][k] = pebble(u, v);
    // fibre: broad soft patches + a fine directional tooth (felted fibres)
    ch[3][k] = 0.75 * fbm(u, v, 4, 5, 101) + 0.25 * fbm(fract(u + 0.37 * v), v, 32, 2, 131);
  }
}
// each channel to mean 0.5 and a common spread (std 0.16), clamped to [0, 1]
const data = new Uint8Array(N * N * 4);
for (let c = 0; c < 4; c++) {
  const a = ch[c];
  let m = 0; for (const t of a) m += t; m /= a.length;
  let s = 0; for (const t of a) s += (t - m) * (t - m); s = Math.sqrt(s / a.length);
  const sd = c === 3 ? 0.13 : 0.16;
  for (let k = 0; k < a.length; k++) data[k * 4 + c] = Math.round(255 * Math.min(1, Math.max(0, 0.5 + (a[k] - m) / s * sd)));
}
writeFileSync(out, png(N, N, data));
console.log('wrote', out);
