// The barks of the kit's trees (render/wood.gdshader): five painted, tiling layers, drawn here from seeded cells.
//   node tools/look/gen-bark.mjs
// Output: render/tex/bark.png, 512 x 2560 = five 512 px tiles from top to bottom, linear data:
//   0 furrowed (oak, linden, willow)  1 birch  2 pine plates  3 smooth (beech, cherry, maple)  4 strips (cedar)
// R shade of the plate, G height (0 crevice .. 1 plate), B the bark's own colour (1) or its dark marks (0).
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';
import { Worker, isMainThread, parentPort, workerData } from 'node:worker_threads';

const OUT = resolve(dirname(fileURLToPath(import.meta.url)), '../../render/tex/bark.png');
const N = 512;
const rng = (seed) => () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const wrap = (x, n) => ((x % n) + n) % n;

// tiling value noise: a lattice of nx by ny
function noise(seed, nx, ny) {
  const R = rng(seed), g = Float32Array.from({ length: nx * ny }, () => R());
  return (u, v) => {
    const x = u * nx, y = v * ny, i = Math.floor(x), j = Math.floor(y), a = x - i, b = y - j, s = a * a * (3 - 2 * a), t = b * b * (3 - 2 * b);
    const q = (p, r) => g[wrap(r, ny) * nx + wrap(p, nx)];
    return mix(mix(q(i, j), q(i + 1, j), s), mix(q(i, j + 1), q(i + 1, j + 1), s), t);
  };
}
// tiling cells, nx by ny of them: distance to the border between the two nearest, the nearest one's number, offset in it,
// how level that border runs, and the border's own number (`pair`, the same from both sides)
function cells(seed, nx, ny, jit) {
  const R = rng(seed), pts = Array.from({ length: nx * ny }, (_, k) => [(k % nx) + 0.5 + (R() - 0.5) * jit + (Math.floor(k / nx) % 2) * 0.5, Math.floor(k / nx) + 0.5 + (R() - 0.5) * jit, R()]);
  return (u, v) => {
    const x = u * nx, y = v * ny; let a = 9, b = 9, id = 0, id2 = 0, ox = 0, oy = 0, qx = 0, qy = 0;
    for (let j = -2; j <= 2; j++) for (let i = -2; i <= 2; i++) {
      const cx = Math.floor(x) + i, cy = Math.floor(y) + j, p = pts[wrap(cy, ny) * nx + wrap(cx, nx)];
      const dx = p[0] - wrap(cx, nx) + cx - x, dy = p[1] - wrap(cy, ny) + cy - y, d = Math.hypot(dx, dy);
      if (d < a) { b = a; id2 = id; qx = -ox; qy = -oy; a = d; id = p[2]; ox = -dx; oy = -dy; } else if (d < b) { b = d; id2 = p[2]; qx = dx; qy = dy; }
    }
    const ex = qx + ox, ey = qy + oy;   // from this cell's middle to its neighbour's
    return { edge: b - a, id, ox, oy, level: Math.abs(ey) / Math.max(1e-6, Math.hypot(ex, ey)), pair: ((id + id2) * 977.31) % 1 };
  };
}

const wide = noise(1, 5, 3), fine = noise(2, 40, 12), grain = noise(3, 96, 20), warpX = noise(4, 7, 5), warpY = noise(5, 6, 6);
const LAYERS = [
  (() => {   // long ridges that split and join: only the upright cracks are open, the level ones close up
    const big = cells(11, 8, 2, 0.9), small = cells(12, 20, 5, 0.95);
    return (u, v) => {
      const x = u + (warpX(u, v) - 0.5) * 0.11, y = v + (warpY(u, v) - 0.5) * 0.12, a = big(x, y), b = small(x + 0.3, y);
      const deep = Math.max(smooth(0.02, 0.36, a.edge), smooth(0.45, 0.9, a.level) * 0.92), hair = Math.max(smooth(0.0, 0.30, b.edge), smooth(0.4, 0.85, b.level));
      const h = deep * (0.70 + 0.30 * hair), side = clamp(0.5 - a.ox * 0.95);   // the left flank catches the light
      const s = mix(0.30, mix(0.62, 1.0, side) * (0.88 + 0.20 * a.id) * mix(0.80, 1, hair) * (0.92 + 0.16 * fine(u, v)), deep);
      return [s, h, mix(0.25, 1, deep)];
    };
  })(),
  (() => {   // white sheets, dark dashes, a few black chevrons
    const R = rng(21), dash = Array.from({ length: 92 }, () => [R(), R(), 0.02 + 0.085 * R() * R(), 0.0022 + 0.004 * R(), 0.4 + 0.5 * R()]);
    const scar = Array.from({ length: 5 }, (_, i) => [(i * 0.37 + R() * 0.1) % 1, (i + 0.5 * R()) / 5, 0.07 + 0.06 * R(), 0.028 + 0.02 * R()]);
    return (u, v) => {
      let dark = 0;
      for (const [x, y, w, h, k] of dash) {
        const dx = Math.abs(wrap(u - x + 0.5, 1) - 0.5) / w, dy = Math.abs(wrap(v - y + 0.5, 1) - 0.5 + 0.0015 * Math.sin(u * 60 + x * 20)) / h;
        if (dx < 1) dark = Math.max(dark, k * smooth(1, 0.55, dy / Math.sqrt(1 - dx * dx + 0.02)));
      }
      for (const [x, y, w, h] of scar) {
        const dx = (wrap(u - x + 0.5, 1) - 0.5) / w, dy = (wrap(v - y + 0.5, 1) - 0.5) / h + Math.abs(dx) * 0.8;
        const e = Math.hypot(dx, dy * (dy > 0 ? 1.1 : 1.7)) + 0.35 * (fine(u, v * 2) - 0.5);
        dark = Math.max(dark, 0.95 * smooth(1.0, 0.72, e));
      }
      const s = 0.80 + 0.16 * wide(u, v) + 0.08 * (grain(v * 0.4, u) - 0.5);
      return [mix(s, 0.22, dark), 1 - 0.5 * dark, 1 - dark];
    };
  })(),
  (() => {   // long scales of all sizes: a third of the cracks between them gape, a third are hair lines, a third have closed
    const big = cells(36, 11, 4, 0.92), flake = cells(32, 25, 13, 0.98), bend = noise(34, 13, 9), tone = noise(35, 9, 4);
    return (u, v) => {
      const w = bend(u, v) - 0.5, x = u + (warpX(u, v) - 0.5) * 0.12 + w * 0.030, y = v + (warpY(u, v) - 0.5) * 0.14 + w * 0.045, a = big(x, y), b = flake(x + 0.21, y);
      const gape = smooth(0.15, 0.85, a.pair) * mix(1, 0.5, smooth(0.6, 0.95, a.level)), shut = smooth(0.24, 0.16, a.pair);
      const deep = Math.max(smooth(0.0, 0.06 + 0.25 * gape, a.edge), shut * 0.92), rim = Math.max(smooth(0.0, 0.16, b.edge), smooth(0.35, 0.55, b.pair) * 0.95);
      const lip = smooth(0.30, 0.04, a.edge) * (1 - shut) * clamp(0.5 - 1.6 * a.oy);        // the upper rim lifts off and is light
      const s = mix(0.24, (0.56 + 0.36 * a.id + 0.24 * (tone(u, v) - 0.5)) * mix(0.80, 1.0, rim) * (0.92 + 0.16 * fine(u, v)) + 0.16 * lip, deep);
      return [s, deep * (0.72 + 0.20 * rim + 0.08 * lip), mix(0.12, 1, Math.max(deep, 0.75 * (1 - gape)))];
    };
  })(),
  (() => {   // smooth skin: long soft flutes and short level lines
    const R = rng(41), line = Array.from({ length: 46 }, () => [R(), R(), 0.03 + 0.08 * R(), 0.0025 + 0.0025 * R(), 0.10 + 0.24 * R()]);
    return (u, v) => {
      let dark = 0;
      for (const [x, y, w, h, k] of line) {
        const dx = Math.abs(wrap(u - x + 0.5, 1) - 0.5) / w, dy = Math.abs(wrap(v - y + 0.5, 1) - 0.5) / h;
        if (dx < 1) dark = Math.max(dark, k * smooth(1, 0.3, dy / Math.sqrt(1 - dx * dx + 0.02)));
      }
      const s = 0.70 + 0.26 * wide(u, v) + 0.12 * (fine(u, v * 0.5) - 0.5);
      return [mix(s, 0.38, dark), 0.8 + 0.2 * wide(u, v) - 0.5 * dark, 1 - 0.5 * dark];
    };
  })(),
  (() => {   // long strips that part and close again, their ends lifting, finer fibres on each
    const strip = cells(51, 9, 1, 0.85), thin = cells(52, 23, 2, 0.95), hair = noise(53, 120, 7), sway = noise(54, 4, 3);
    return (u, v) => {
      const x = u + (sway(u, v) - 0.5) * 0.10 + (warpX(u, v) - 0.5) * 0.03, a = strip(x, v), b = thin(x + 0.13, v + 0.4 * a.id);
      const deep = Math.max(smooth(0.03, 0.30, a.edge), smooth(0.55, 0.95, a.level) * 0.9), split = Math.max(smooth(0.0, 0.26, b.edge), smooth(0.35, 0.8, b.level) * 0.9);
      const h = deep * (0.62 + 0.38 * split), side = clamp(0.5 - a.ox * 0.8);
      const s = mix(0.28, mix(0.66, 1.0, side) * (0.86 + 0.24 * a.id) * mix(0.74, 1, split) * (0.86 + 0.26 * hair(x, v)), deep);
      return [s, h, mix(0.30, 1, deep * mix(0.7, 1, split))];
    };
  })(),
];

if (!isMainThread) {
  const f = LAYERS[workerData], px = new Uint8Array(N * N * 4);
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) px.set([...f((x + 0.5) / N, (y + 0.5) / N), 1].map((c) => Math.round(clamp(c) * 255)), (y * N + x) * 4);
  parentPort.postMessage(px);
  process.exit(0);
}
const img = new Uint8Array(N * N * LAYERS.length * 4);
await Promise.all(LAYERS.map((_, l) => new Promise((done, fail) => {
  const w = new Worker(fileURLToPath(import.meta.url), { workerData: l });
  w.on('message', (px) => img.set(px, l * N * N * 4)); w.on('error', fail); w.on('exit', done);
})));
const rows = Buffer.alloc((N * 4 + 1) * N * LAYERS.length);
for (let y = 0; y < N * LAYERS.length; y++) Buffer.from(img.buffer, y * N * 4, N * 4).copy(rows, y * (N * 4 + 1) + 1);
const chunk = (tag, body) => {
  const len = Buffer.alloc(4), tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]), crc = Buffer.alloc(4);
  len.writeUInt32BE(body.length); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
  return Buffer.concat([len, tb, crc]);
};
const head = Buffer.alloc(13); head.writeUInt32BE(N, 0); head.writeUInt32BE(N * LAYERS.length, 4); head[8] = 8; head[9] = 6;
writeFileSync(OUT, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
console.log('bark.png');
