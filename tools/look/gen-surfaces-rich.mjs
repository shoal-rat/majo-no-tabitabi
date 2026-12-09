// The client's surface-detail library (r17, "not plastic"): the web's 12 layers (tools/look/gen-surfaces.mjs, web
// src/render/surfaces.js) with paint, plaster, stone and metal painted anew. The web's versions are "a few big soft
// washes" with almost no grain: on the client's sharper, more saturated picture the stone's camouflage blotches read as
// smudges on plastic and the paint wash as stains. Here each of the four carries the grain of its material at the
// scale of its tile, with the broad wash kept low:
//   paint    long brush strokes along the board, a faint wash, a fine tooth
//   plaster  trowel clouds (~0.5 m), sand grain, faint run-off streaks down the wall, rare hairlines
//   stone    granular stone (fine grain, light and dark mineral flecks, small pits), low tonal drift, rare cracks
//   metal    hammered / brushed sheet: fine streaks along one axis, patina spots
//   node tools/look/gen-surfaces-rich.mjs [path to the web repo, default ../majo-no-tabitabi-public]
// render/tex/surfaces_rich.png  256 x 3072 RGBA, the same layout as surfaces.png (SURFACES order; R albedo modulation
// re-centred on 0.5, G height, B / A height gradient d/du, d/dv x4 around 0.5). Every pattern wraps over the tile.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(process.argv[2] || resolve(here, '../../../majo-no-tabitabi-public'));
const out = resolve(here, '../../render/tex');
const { surfaceTexture, SURFACE_NAMES } = await import(pathToFileURL(resolve(web, 'src/render/surfaces.js')));

const S = 256;
function hash2(x, y, s) {
  let h = (x * 374761393 + y * 668265263 + s * 2147483647) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
const fade = (t) => t * t * (3 - 2 * t);
const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);
const sstep = (a, b, x) => { const t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); };
// periodic value noise, separate x / y periods (lattice cells per tile)
function vn(x, y, Px, Py, s) {
  const x0 = Math.floor(x), y0 = Math.floor(y), tx = fade(x - x0), ty = fade(y - y0);
  const xa = ((x0 % Px) + Px) % Px, ya = ((y0 % Py) + Py) % Py, xb = (xa + 1) % Px, yb = (ya + 1) % Py;
  const a = hash2(xa, ya, s), b = hash2(xb, ya, s), c = hash2(xa, yb, s), d = hash2(xb, yb, s);
  return a + (b - a) * tx + (c - a) * ty + (a - b - c + d) * tx * ty;
}
function fbm(u, v, Px, Py, oct, s, gain = 0.5) {
  let sum = 0, amp = 1, tot = 0;
  for (let o = 0; o < oct; o++) { sum += amp * vn(u * Px, v * Py, Px, Py, s + o * 31); tot += amp; amp *= gain; Px *= 2; Py *= 2; }
  return sum / tot;
}
// periodic cellular noise: nearest / second nearest feature distance (cell units), nearest id
function cell(u, v, N, s) {
  const x = u * N, y = v * N, xi = Math.floor(x), yi = Math.floor(y);
  let d1 = 9, d2 = 9, id = 0;
  for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
    const cx = xi + i, cy = yi + j, wx = ((cx % N) + N) % N, wy = ((cy % N) + N) % N;
    const px = cx + hash2(wx, wy, s), py = cy + hash2(wx, wy, s + 7);
    const d = Math.hypot(px - x, py - y);
    if (d < d1) { d2 = d1; d1 = d; id = hash2(wx, wy, s + 13); } else if (d < d2) d2 = d;
  }
  return [d1, d2, id];
}
// a thin crack network: the edges of large cells where a mask lets them show
function cracks(u, v, N, s, keep) {
  const [d1, d2] = cell(u + (fbm(u, v, 4, 4, 2, s + 5) - 0.5) * 0.06, v + (fbm(u, v, 4, 4, 2, s + 9) - 0.5) * 0.06, N, s);
  const edge = 1 - sstep(0.0, 0.035, d2 - d1);
  return edge * sstep(keep, keep + 0.08, fbm(u, v, 3, 3, 2, s + 21));
}

const GEN = {
  paint(u, v) {
    const wash = fbm(u, v, 2, 2, 3, 5);
    const stroke = fbm(u, v, 3, 56, 3, 11, 0.55);          // long strokes along u, ~7 cm wide
    const tooth = fbm(u, v, 64, 64, 2, 17);
    const a = 0.5 + (wash - 0.5) * 0.3 + (stroke - 0.5) * 0.2 + (tooth - 0.5) * 0.08;
    return [a, 0.5 + (stroke - 0.5) * 0.3 + (tooth - 0.5) * 0.25];
  },
  plaster(u, v) {
    const trowel = fbm(u, v, 6, 6, 4, 41);
    const sand = fbm(u, v, 80, 80, 2, 47);
    const run = fbm(u, v, 14, 1, 3, 53);                     // faint streaks down the wall
    const crack = cracks(u, v, 4, 59, 0.62);
    const a = 0.5 + (trowel - 0.5) * 0.42 + (sand - 0.5) * 0.16 + (run - 0.5) * 0.22 - crack * 0.22;
    return [a, 0.5 + (trowel - 0.5) * 0.3 + (sand - 0.5) * 0.5 - crack * 0.3];
  },
  stone(u, v) {
    const drift = fbm(u, v, 3, 3, 3, 71);
    const grain = fbm(u, v, 40, 40, 3, 73, 0.6);
    const [f1, , fid] = cell(u, v, 52, 79);                  // mineral flecks
    const fleck = 1 - sstep(0.16, 0.3, f1);
    const [p1, , pid] = cell(u, v, 22, 83);                  // small pits
    const pit = (1 - sstep(0.04, 0.11, p1)) * (pid > 0.8 ? 1 : 0);
    const crack = cracks(u, v, 3, 89, 0.66);
    const a = 0.5 + (drift - 0.5) * 0.26 + (grain - 0.5) * 0.5 + fleck * (fid > 0.62 ? 0.16 : fid < 0.3 ? -0.18 : 0)
      - pit * 0.3 - crack * 0.32;
    return [a, 0.5 + (grain - 0.5) * 0.45 + (drift - 0.5) * 0.12 - pit * 0.35 - crack * 0.4];
  },
  metal(u, v) {
    const wash = fbm(u, v, 3, 3, 3, 101);
    const brush = fbm(u, v, 2, 90, 2, 103);
    const spot = sstep(0.6, 0.75, fbm(u, v, 5, 5, 4, 107));   // patina patches
    const a = 0.5 + (wash - 0.5) * 0.3 + (brush - 0.5) * 0.18 - spot * 0.16;
    return [a, 0.5 + (brush - 0.5) * 0.2 + (wash - 0.5) * 0.1 - spot * 0.1];
  },
};

const t = surfaceTexture();
const L = SURFACE_NAMES.length;
const data = new Uint8Array(t.image.data);
const A = new Float32Array(S * S), H = new Float32Array(S * S);
for (const name of Object.keys(GEN)) {
  const layer = SURFACE_NAMES.indexOf(name);
  let mean = 0;
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    const [a, h] = GEN[name](x / S, y / S);
    A[y * S + x] = a; H[y * S + x] = clamp01(h); mean += a;
  }
  mean /= S * S;
  const o = layer * S * S * 4;
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    const i = y * S + x;
    const hx = H[y * S + ((x + 1) % S)] - H[y * S + ((x + S - 1) % S)];
    const hy = H[((y + 1) % S) * S + x] - H[((y + S - 1) % S) * S + x];
    const p = o + i * 4;
    data[p] = Math.round(clamp01(A[i] - mean + 0.5) * 255);
    data[p + 1] = Math.round(H[i] * 255);
    data[p + 2] = Math.round(clamp01(0.5 + hx * 4) * 255);
    data[p + 3] = Math.round(clamp01(0.5 + hy * 4) * 255);
  }
}

function png(w, h, px) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    rows[y * (w * 4 + 1)] = 0;
    Buffer.from(px.buffer, px.byteOffset + y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
  }
  const chunk = (tag, body) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(body.length);
    const tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
    return Buffer.concat([len, tb, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}
writeFileSync(resolve(out, 'surfaces_rich.png'), png(S, S * L, data));
console.log('wrote', resolve(out, 'surfaces_rich.png'), `${S}x${S * L}`, Object.keys(GEN).join(','), 'repainted');
