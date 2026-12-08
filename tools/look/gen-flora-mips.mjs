// The foliage atlas' mip chain with the web's coverage mips (web src/world/flora/atlas.js coverageMips):
//   node tools/look/gen-flora-mips.mjs
// Input: the bake's atlas assets/world/textures/t5.png (1024 x 1024 RGBA, linear data: R shade, G tint mask, B glow,
// A coverage; 4 x 4 tiles of 256 px). The bake keeps level 0 only, so far crowns cut out of a full-size alpha read went
// to speckle. Each level here averages colour by coverage (no dark or pale fringes) and rescales every tile's alpha so
// the share of texels over the leaves' cut-off (0.42) stays what it is at full size while a tile is >= 2 px wide.
// Output: render/tex/flora_atlas_mips.png, 1024 x 2047: level 0 at the top, each next level under the last, left
// aligned (Look.flora_atlas builds the mipmapped texture from it; imported lossless, no mipmaps of its own).
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const src = resolve(here, '../../assets/world/textures/t5.png');
const out = resolve(here, '../../render/tex/flora_atlas_mips.png');
const N = 4, CUT = 0.42 * 255;

// 8-bit RGBA, non-interlaced PNG → { w, h, data }
function readPng(buf) {
  let o = 8, w = 0, h = 0;
  const idat = [];
  while (o < buf.length) {
    const len = buf.readUInt32BE(o), tag = buf.toString('ascii', o + 4, o + 8), body = buf.subarray(o + 8, o + 8 + len);
    if (tag === 'IHDR') {
      w = body.readUInt32BE(0); h = body.readUInt32BE(4);
      if (body[8] !== 8 || body[9] !== 6 || body[12] !== 0) throw new Error('need 8-bit RGBA, non-interlaced');
    } else if (tag === 'IDAT') idat.push(body);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)), s = w * 4, data = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (s + 1)], row = raw.subarray(y * (s + 1) + 1, (y + 1) * (s + 1));
    for (let x = 0; x < s; x++) {
      const a = x >= 4 ? data[y * s + x - 4] : 0, b = y > 0 ? data[(y - 1) * s + x] : 0, c = x >= 4 && y > 0 ? data[(y - 1) * s + x - 4] : 0;
      let p = row[x];
      if (f === 1) p += a;
      else if (f === 2) p += b;
      else if (f === 3) p += (a + b) >> 1;
      else if (f === 4) { const q = a + b - c, pa = Math.abs(q - a), pb = Math.abs(q - b), pc = Math.abs(q - c); p += pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
      data[y * s + x] = p & 255;
    }
  }
  return { w, h, data };
}

function png(w, h, data) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) Buffer.from(data.buffer, data.byteOffset + y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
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

// web coverageMips, line for line (the bake's t5 is the web's atlas after its flip and dilation)
function coverageMips(base, W) {
  const TS = W / N, mips = [{ data: base, width: W }];
  const cov0 = new Float64Array(N * N);
  for (let y = 0; y < W; y++) for (let x = 0; x < W; x++) if (base[(y * W + x) * 4 + 3] > CUT) cov0[Math.floor(y / TS) * N + Math.floor(x / TS)]++;
  for (let i = 0; i < N * N; i++) cov0[i] /= TS * TS;
  let w = W;
  let P = new Float32Array(w * w * 3), Q = new Float32Array(w * w * 3), A = new Float32Array(w * w);
  for (let i = 0; i < w * w; i++) {
    const a = base[i * 4 + 3] / 255;
    for (let k = 0; k < 3; k++) { P[i * 3 + k] = base[i * 4 + k] * a; Q[i * 3 + k] = base[i * 4 + k]; }
    A[i] = base[i * 4 + 3];
  }
  while (w > 1) {
    const w2 = w >> 1;
    const P2 = new Float32Array(w2 * w2 * 3), Q2 = new Float32Array(w2 * w2 * 3), A2 = new Float32Array(w2 * w2);
    for (let y = 0; y < w2; y++) for (let x = 0; x < w2; x++) {
      const o = y * w2 + x;
      let a = 0;
      for (let dy = 0; dy < 2; dy++) for (let dx = 0; dx < 2; dx++) {
        const j = (y * 2 + dy) * w + x * 2 + dx;
        a += A[j];
        for (let k = 0; k < 3; k++) { P2[o * 3 + k] += P[j * 3 + k] * 0.25; Q2[o * 3 + k] += Q[j * 3 + k] * 0.25; }
      }
      A2[o] = a * 0.25;
    }
    const lv = new Uint8Array(w2 * w2 * 4), ts = w2 / N, scale = new Float32Array(N * N).fill(1);
    if (ts >= 2) {
      for (let t = 0; t < N * N; t++) {
        const tx = (t % N) * ts, ty = Math.floor(t / N) * ts;
        const frac = (s) => { let n = 0; for (let y = ty; y < ty + ts; y++) for (let x = tx; x < tx + ts; x++) if (A2[y * w2 + x] * s > CUT) n++; return n / (ts * ts); };
        if (cov0[t] <= 0 || frac(1) >= cov0[t]) continue;
        let lo = 1, hi = 4;
        for (let it = 0; it < 10; it++) { const m = (lo + hi) / 2; if (frac(m) < cov0[t]) lo = m; else hi = m; }
        scale[t] = hi;
      }
    }
    for (let y = 0; y < w2; y++) for (let x = 0; x < w2; x++) {
      const o = y * w2 + x, a = A2[o] / 255;
      const t = ts >= 1 ? Math.floor(y / ts) * N + Math.floor(x / ts) : 0;
      for (let k = 0; k < 3; k++) lv[o * 4 + k] = Math.round(a > 0.004 ? Math.min(255, P2[o * 3 + k] / a) : Q2[o * 3 + k]);
      lv[o * 4 + 3] = Math.round(Math.min(255, A2[o] * scale[t]));
    }
    mips.push({ data: lv, width: w2 });
    P = P2; Q = Q2; A = A2; w = w2;
  }
  return mips;
}

const img = readPng(readFileSync(src));
if (img.w !== img.h) throw new Error('square atlas expected');
const mips = coverageMips(img.data, img.w);
const H = mips.reduce((s, m) => s + m.width, 0);
const strip = new Uint8Array(img.w * H * 4);
let row = 0;
for (const m of mips) {
  for (let y = 0; y < m.width; y++) strip.set(m.data.subarray(y * m.width * 4, (y + 1) * m.width * 4), (row + y) * img.w * 4);
  row += m.width;
}
writeFileSync(out, png(img.w, H, strip));
console.log('wrote', out, `${img.w}x${H}`, `${mips.length} levels`);
