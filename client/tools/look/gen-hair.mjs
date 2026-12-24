// The people's hair: locks combed over the real skull, and the sheet of strands they are cut from.
//   tools/godot.sh --headless --path . -s res://tools/look/hair_forms.gd      the fitted heads, hats and coats → .tmp/hair_forms
//   node tools/look/gen-hair.mjs [style ...]
// Output: render/tex/hair_strands.png and data/hair/<style>.bin; actors/groom.gd puts them on, render/cel.gdshader draws them.
//
// A lock is a curved ribbon. Its spine starts at the whorl or the parting, lies on the skull at a given height ("lift"),
// leaves it and falls; whatever would run into the head, the hat or the coat is pushed out. Its cross-section is bent
// round the head and its normals lean toward the whole head's roundness, so a style shades as one volume with locks in
// it and not as a heap of planks. The strands, the thin lines between them and the split points are on the sheet
// (u across one of eight tiles, v root to tip). Three batches a style: the locks, what lies under them (the cast's rigs
// have a part of its own colour for it), single hairs for near by, and a band of cloth where the cut is tied.
//
// Vertex colour: r tone of the lock, g how deep it lies (0 under others, 1 on top), b a number per lock, a how free it
// hangs (0 at the root, 1 at a loose tip: the wind's share). Bind space, metres, x her left, z forward.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(here, '../..');
const FORMS = resolve(ROOT, '.tmp/hair_forms');
const OUT = resolve(ROOT, 'data/hair');
const ONLY = process.argv.slice(2).filter((a) => !a.startsWith('--'));

const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const len = (a) => Math.hypot(a[0], a[1], a[2]);
const norm = (a) => mul(a, 1 / Math.max(len(a), 1e-9));
const lerp = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];
const RAD = Math.PI / 180;
const rng = (seed) => () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};

// ---- the strand sheet ---------------------------------------------------------------------------------------------
// 1024 x 512, eight tiles across, each one painted lock: a few broad strands close in tone (r), dark grooves that run
// into the gaps between its points and a soft shade along its flanks (g), how a strand takes the gloss (b: high in the
// middle of a lock, broken here and there), and the lock's shape (a): whole at the root, split into points at the tip.
// points: [centre at the root, where it ends]; split: where each gap between two points opens; strands: how many.
const SW = 1024, SH = 512;
const TILES = [
  { points: [[0.15, 0.90], [0.50, 1.00], [0.86, 0.84]], split: [0.74, 0.66], strands: 5 },                                          // 0 broad, the middle leads
  { points: [[0.11, 0.84], [0.35, 0.95], [0.65, 1.00], [0.90, 0.89]], split: [0.68, 0.82, 0.72], strands: 6 },                       // 1 broad, four uneven points
  { points: [[0.38, 1.00], [0.88, 0.82]], split: [0.64], strands: 4 },                                                               // 2 slim, a short one beside it
  { points: [[0.11, 0.80], [0.52, 1.00], [0.92, 0.91]], split: [0.60, 0.78], strands: 5 },                                           // 3 slim, uneven
  { points: [[0.09, 0.93], [0.27, 0.98], [0.47, 1.00], [0.68, 0.95], [0.89, 0.90]], split: [0.87, 0.80, 0.89, 0.82], strands: 7 },   // 4 long
  { points: [[0.13, 0.94], [0.40, 1.00], [0.67, 0.92], [0.90, 0.96]], split: [0.77, 0.87, 0.83], strands: 6 },                       // 5 long
  { points: [[0.30, 1.00], [0.76, 0.84]], split: [0.32], strands: 3 },                                                               // 6 a wisp
  { points: [[0.50, 1.00]], split: [], strands: 2 },                                                                                 // 7 one strand, thinning all the way
];

function strandSheet() {
  const px = new Uint8Array(SW * SH * 4);
  const W = SW / TILES.length;
  TILES.forEach((tile, ti) => {
    const R = rng(411 + ti * 97);
    const np = tile.points.length, single = np === 1;
    // borders between the points at the root: half way between their centres
    const edge = [0, ...tile.split.map((_, i) => (tile.points[i][0] + tile.points[i + 1][0]) / 2), 1];
    const bend = tile.points.map(() => (R() - 0.5) * 0.07);
    // strands: borders at irregular distances; some are drawn as a stroke that swells and thins again
    const cuts = [];
    for (let s = 1; s < tile.strands; s++) {
      cuts.push({ u: (s + (R() - 0.5) * 0.7) / tile.strands, a: R() * 0.45 - 0.05, b: 0.55 + R() * 0.55, k: s % 2 ? 0.05 + 0.08 * R() : 0.16 + 0.20 * R(), w: 0.8 + 1.4 * R(), ph: R() * 6.28, lean: (R() - 0.5) * 0.07 });
    }
    const tone = [], gloss = [];
    for (let s = 0; s <= tile.strands; s++) { tone.push(0.5 + (R() - 0.5) * 0.5); gloss.push(s && R() < 0.24 ? 0.25 : 0.7 + 0.3 * R()); }
    const fibre = Array.from({ length: 40 }, R), n = 34;
    const across = (x) => { const i = Math.floor(x), f = x - i; return mix(fibre[(i + 40) % 40], fibre[(i + 41) % 40], f * f * (3 - 2 * f)); };
    // one or two hairs of its own on every lock, light or dark
    const hairs = [];
    for (let s = 0; s < (single ? 1 : 3); s++) hairs.push({ u: 0.15 + 0.7 * R(), lean: (R() - 0.5) * 0.2, bow: (R() - 0.5) * 0.06, a: R() * 0.4 - 0.1, b: 0.5 + R() * 0.5, light: s < 2, k: 0.5 + 0.4 * R() });
    for (let y = 0; y < SH; y++) {
      const v = (y + 0.5) / SH;
      for (let x = 0; x < W; x++) {
        const u = (x + 0.5) / W;
        // the shape: how far inside the nearest point's outline (in u); a border between points counts only near its gap
        let inside = -1, flank = -1, line = 0;
        for (let p = 0; p < np; p++) {
          const [cu, end] = tile.points[p];
          const open = single ? 0.25 : ti === 6 ? 0.45 : end - 0.24, L = p ? tile.split[p - 1] : open, M = p < np - 1 ? tile.split[p] : open;
          // each side runs from its border toward the point's own tip, first slowly, then fast
          const tl = clamp((v - L) / (end - L)), tr = clamp((v - M) / (end - M)), tip = cu + bend[p];
          const left = mix(edge[p], tip, Math.pow(tl, 1.25)), right = mix(edge[p + 1], tip, Math.pow(tr, 1.25));
          if (v >= end) continue;
          const near = Math.min(u - left, right - u);
          if (near <= inside) continue;
          const shut = (q) => 0.5 * (1 - smooth(-0.26, 0, v - q));
          inside = near;
          flank = Math.min(u - left + (p ? shut(L) : 0), right - u + (p < np - 1 ? shut(M) : 0));
        }
        // the grooves: from nothing at the root, wider and darker down to the gap they open into
        for (let p = 1; p < np; p++) {
          const s = tile.split[p - 1], d = Math.abs(u - edge[p] - 0.012 * Math.sin(v * 7 + p * 2)) * W, g = smooth(0.05 + 0.08 * p, s, v);
          line = Math.max(line, (1 - smooth(0.4 + 0.9 * g, 1.6 + 3.0 * g, d)) * mix(0.12, 1, g) * (1 - smooth(s + 0.01, s + 0.07, v)));
        }
        // the flanks turn away: a thin line at the very edge, a soft shade before it
        line = Math.max(line, (1 - smooth(0.6, 3.6, flank * W)) * mix(0.85, 0.55, v), (1 - smooth(0, 20, flank * W)) * 0.36 * (1 - 0.6 * smooth(0.6, 0.9, v)));
        // strands
        let k = 0;
        for (const c of cuts) {
          const cu = c.u + c.lean * v + 0.010 * Math.sin(v * 5 + c.ph);
          if (u > cu) k++;
          const swell = smooth(c.a, c.a + 0.3, v) * (1 - smooth(c.b - 0.3, c.b, v));
          line = Math.max(line, (1 - smooth(0.2, 0.5 + 1.5 * c.w * swell, Math.abs(u - cu) * W)) * c.k * swell);
        }
        const q = (y * SW + ti * W + x) * 4, wave = 0.5 + 0.5 * Math.sin(v * 4 + k * 2.1), fine = across((u + 0.012 * Math.sin(v * 5 + k)) * n) - 0.5;
        let r = 0.45 + 0.42 * (mix(tone[k], wave, 0.2) - 0.5) + 0.09 * fine;
        for (const h of hairs) {
          const on = (1 - smooth(0.35, 1.2, Math.abs(u - h.u - h.lean * v - h.bow * Math.sin(v * 5)) * W)) * h.k * smooth(h.a, h.a + 0.2, v) * (1 - smooth(h.b - 0.25, h.b, v));
          if (h.light) { r = mix(r, 1, on); line *= 1 - on; } else line = Math.max(line, on * 0.35);
        }
        px[q] = Math.round(255 * clamp(r));
        px[q + 1] = Math.round(255 * clamp(line));
        px[q + 2] = Math.round(255 * clamp((gloss[k] + 0.30 * fine) * smooth(0, 0.16, flank)));
        px[q + 3] = Math.round(255 * smooth(-0.7, 1.0, flank * W));   // whole above its splits: a border there is no slit
      }
    }
  });
  return px;
}

function png(w, h, data) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) Buffer.from(data.buffer, y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
  const chunk = (tag, body) => {
    const size = Buffer.alloc(4); size.writeUInt32BE(body.length);
    const tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
    return Buffer.concat([size, tb, crc]);
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(w, 0); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 6;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head),
    chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// ---- what the hair lies on ----------------------------------------------------------------------------------------
// The fitted rest figures (actors/rest_fit.gd), as tools/look/hair_forms.gd wrote them.
function figure(rig) {
  const j = JSON.parse(readFileSync(resolve(FORMS, rig + '.json'))), d = readFileSync(resolve(FORMS, rig + '.bin'));
  const cut = ([at, size], T) => new T(d.buffer.slice(d.byteOffset + at, d.byteOffset + at + size));
  return j.parts.map((p) => ({ mesh: p.name, mat: p.mat, pos: cut(p.pos, Float32Array), idx: cut(p.idx, Int32Array) }));
}
const soup = (parts) => {
  const o = [];
  for (const p of parts) for (const i of p.idx) o.push(p.pos[i * 3], p.pos[i * 3 + 1], p.pos[i * 3 + 2]);
  return new Float64Array(o);
};
function ray(o, d, tris, far) {
  let best = far ? 0 : Infinity;
  for (let t = 0; t < tris.length; t += 9) {
    const ax = tris[t], ay = tris[t + 1], az = tris[t + 2];
    const e1x = tris[t + 3] - ax, e1y = tris[t + 4] - ay, e1z = tris[t + 5] - az, e2x = tris[t + 6] - ax, e2y = tris[t + 7] - ay, e2z = tris[t + 8] - az;
    const px = d[1] * e2z - d[2] * e2y, py = d[2] * e2x - d[0] * e2z, pz = d[0] * e2y - d[1] * e2x;
    const det = e1x * px + e1y * py + e1z * pz;
    if (Math.abs(det) < 1e-12) continue;
    const k = 1 / det, tx = o[0] - ax, ty = o[1] - ay, tz = o[2] - az, u = (tx * px + ty * py + tz * pz) * k;
    if (u < 0 || u > 1) continue;
    const qx = ty * e1z - tz * e1y, qy = tz * e1x - tx * e1z, qz = tx * e1y - ty * e1x, v = (d[0] * qx + d[1] * qy + d[2] * qz) * k;
    if (v < 0 || u + v > 1) continue;
    const s = (e2x * qx + e2y * qy + e2z * qz) * k;
    if (s > 1e-4) best = far ? Math.max(best, s) : Math.min(best, s);
  }
  return best;
}

// Head centre (m). Directions: th round the head from her nose toward her left, ph down from the crown (degrees).
const C = [0, 1.412, -0.008];
const dirOf = (th, ph) => [Math.sin(ph * RAD) * Math.sin(th * RAD), Math.cos(ph * RAD), Math.sin(ph * RAD) * Math.cos(th * RAD)];
class Polar {   // a distance per direction, 7.5 degrees apart, read smoothly
  constructor(fn) {
    this.w = 48; this.h = 21; this.d = new Float64Array(this.w * this.h);
    for (let y = 0; y < this.h; y++) for (let x = 0; x < this.w; x++) this.d[y * this.w + x] = fn(x * 7.5, y * 7.5);
  }
  at(th, ph) {
    const x = (((th % 360) + 360) % 360) / 7.5, y = clamp(ph / 7.5, 0, this.h - 1.001), i = Math.floor(x), j = Math.floor(y);
    const g = (a, b) => this.d[Math.min(b, this.h - 1) * this.w + (a % this.w)];
    return mix(mix(g(i, j), g(i + 1, j), x - i), mix(g(i, j + 1), g(i + 1, j + 1), x - i), y - j);
  }
}
const thOf = (p) => Math.atan2(p[0] - C[0], p[2] - C[2]) / RAD;
const phOf = (p) => Math.acos(clamp((p[1] - C[1]) / Math.max(len(sub(p, C)), 1e-6), -1, 1)) / RAD;

/** The head of a rig, its hat and what it wears round the neck and shoulders. */
class Body {
  constructor(rig, { hat = '', lid = hat, wear = [], extra = [] } = {}) {
    const parts = figure(rig);
    const skull = soup(parts.filter((p) => p.mat === 'Face' || (p.mat === 'Body' && p.mesh === 'akari_body')));
    this.face = soup(parts.filter((p) => p.mat === 'Face'));
    // ears and open eyes left out: a band between neighbours' values
    this.skull = new Polar((th, ph) => { const r = ray(C, dirOf(th, ph), skull, true); return ph > 135 ? 0.066 : clamp(r || 0.094, 0.066, 0.104); });
    for (let k = 0; k < 2; k++) this.even(this.skull);
    // hat: the locks are laid under it; lid: it only comes and goes, and nothing may stand through it when it is on
    this.felt = lid ? soup(parts.filter((p) => p.mesh.startsWith(lid))) : null;
    this.lid = lid ? new Polar((th, ph) => Math.min(ray(C, dirOf(th, ph), this.felt, false), 0.6)) : null;
    this.hat = hat ? this.lid : null;
    // cloth: the farthest surface from the spine per height (1 cm) and direction (10 degrees)
    this.cloth = new Map();
    for (const [src, res] of [[parts, wear], ...extra.map((e) => [figure(e[0]), e[1]])]) {
      for (const p of src) {
        if (!res.some((r) => p.mesh.startsWith(r))) continue;
        for (let i = 0; i < p.pos.length; i += 3) {
          const x = p.pos[i], y = p.pos[i + 1], z = p.pos[i + 2];
          if (Math.abs(x) > (p.mesh.endsWith('_collar') ? 0.20 : 0.15) || y > 1.36 || y < 0.85) continue;
          const key = Math.round(y * 100) * 100 + Math.floor((((Math.atan2(x, z + 0.01) / RAD) + 360) % 360) / 10);
          this.cloth.set(key, Math.max(this.cloth.get(key) || 0, Math.hypot(x, z + 0.01)));
        }
      }
    }
  }
  even(m) {
    const d = m.d.slice();
    for (let y = 0; y < m.h; y++) for (let x = 0; x < m.w; x++) {
      const g = (a, b) => d[clamp(b, 0, m.h - 1) * m.w + ((a + m.w) % m.w)];
      m.d[y * m.w + x] = 0.4 * g(x, y) + 0.15 * (g(x - 1, y) + g(x + 1, y) + g(x, y - 1) + g(x, y + 1));
    }
  }
  /** a point over the skull: lift in mm */
  over(th, ph, lift) { return add(C, mul(dirOf(th, ph), this.skull.at(th, ph) + lift / 1000)); }
  clothAt(x, y, z) {
    const a = Math.floor((((Math.atan2(x, z + 0.01) / RAD) + 360) % 360) / 10);
    let r = 0;
    for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) r = Math.max(r, this.cloth.get((Math.round(y * 100) + j) * 100 + ((a + i + 36) % 36)) || 0);
    return r;
  }
  /** pushes a point out of the head, the coat and into the hat; gap in m */
  clear(p, gap, cloth = 0.006) {
    let q = p;
    if (q[1] > 1.30) {
      const r = len(sub(q, C)), th = thOf(q), ph = phOf(q), d = norm(sub(q, C));
      const least = (ph < 128 ? this.skull.at(th, ph) : 0) + gap;
      let to = Math.max(r, least);
      if (this.hat && ph < 75) {
        const bone = this.skull.at(th, ph), room = this.hat.at(th, ph) - 0.005 - bone, lift = to - bone;
        to = bone + lift * mix(clamp(room / 0.032, 0.06, 1), 1, smooth(62, 75, ph));
      }
      q = add(C, mul(d, to));
    }
    if (q[1] < 1.33 && Math.abs(q[0]) > 0.07) {   // the shoulder: hair falls in front of it or behind it
      const x = clamp(Math.abs(q[0]), 0.085, 0.24), axis = [Math.sign(q[0]) * x, mix(1.250, 1.222, (x - 0.085) / 0.155), -0.008], d = sub(q, axis), r = len(d), least = 0.060 + cloth;
      if (r < least) q = add(axis, mul(r > 1e-4 ? d : [0, 1, 0], least / Math.max(r, 1e-4)));
    }
    if (q[1] < 1.345) {
      const r = Math.hypot(q[0], q[2] + 0.01), least = this.clothAt(...q);
      const k = smooth(1.345, 1.315, q[1]);
      if (least && r < least + cloth) { const f = mix(1, (least + cloth) / Math.max(r, 1e-4), k); q = [q[0] * f, q[1], (q[2] + 0.01) * f - 0.01]; }
    }
    return q;
  }
}

// ---- locks ---------------------------------------------------------------------------------------------------------
class Batch {
  constructor() { this.p = []; this.n = []; this.uv = []; this.c = []; this.b = []; this.w = []; this.i = []; }
  get count() { return this.p.length / 3; }
}

/** the smooth curve through points, resampled evenly (or as `at` says: share of the rows → share of the length): n + 1 points */
function curve(pts, n, at = (s) => s) {
  const P = [add(pts[0], sub(pts[0], pts[1])), ...pts, add(pts.at(-1), sub(pts.at(-1), pts.at(-2)))];
  const fine = [];
  for (let s = 1; s < P.length - 2; s++) {
    for (let k = 0; k < 16; k++) {
      const t = k / 16, t2 = t * t, t3 = t2 * t, o = [0, 0, 0];
      for (let e = 0; e < 3; e++) {
        o[e] = 0.5 * (2 * P[s][e] + (P[s + 1][e] - P[s - 1][e]) * t + (2 * P[s - 1][e] - 5 * P[s][e] + 4 * P[s + 1][e] - P[s + 2][e]) * t2
          + (3 * P[s][e] - P[s - 1][e] - 3 * P[s + 1][e] + P[s + 2][e]) * t3);
      }
      fine.push(o);
    }
  }
  fine.push(pts.at(-1));
  const run = [0];
  for (let k = 1; k < fine.length; k++) run.push(run[k - 1] + len(sub(fine[k], fine[k - 1])));
  const out = [];
  let k = 0;
  for (let s = 0; s <= n; s++) {
    const want = run.at(-1) * at(s / n);
    while (k < fine.length - 2 && run[k + 1] < want) k++;
    out.push(lerp(fine[k], fine[k + 1], clamp((want - run[k]) / Math.max(run[k + 1] - run[k], 1e-9))));
  }
  return { pts: out, length: run.at(-1) };
}

class Style {
  constructor(body, weigh, seed) {
    this.body = body; this.weigh = weigh; this.R = rng(seed);
    this.locks = new Batch(); this.under = new Batch(); this.fine = new Batch(); this.tie = new Batch(); this.bones = [];
  }
  bone(name) { let i = this.bones.indexOf(name); if (i < 0) i = this.bones.push(name) - 1; return i; }
  j(a, b) { return mix(a, b, this.R()); }

  /** the outward direction the whole head of hair has at a point */
  hull(p) {
    const ball = norm(sub(p, [0, 1.395, -0.012]));
    const col = norm([p[0], 0.0, p[2] + 0.02]);
    return norm(lerp(col, ball, smooth(1.27, 1.40, p[1])));
  }

  /**
   * One lock. pts: its spine (m). o: w half width (mm), tile, rows, cols, arc (how far the edges bend in, x w), fan (how
   * far the normals turn across it), taper [from, to] of the width's fall toward the tip, tip width there, root width at
   * the root, rise: the share of its length over which it gets to the full width, wave [mm, turns, phase], tone, depth,
   * gap (mm off the head), cloth (mm off the coat), dense (0..0.9: rows closer toward the tip), hub (the middle its normals lean from, else the head's), free (0..1
   * of the wind at the tip), hold (weights as if at this point's side), bared: the depth
   * it has above the shoulder, where the locks over it part when she bows or runs, lean: share of the head's own normal,
   * groove: how dark (0..1) the edge is that runs under its neighbour, on its left (< 0) or right along its way
   */
  lock(pts, o = {}) {
    const { w = 12, tile = 0, cols = 4, arc = 0.42, fan = 0.95, taper = [0.55, 1], tip = [0.60, 0.62, 0.42, 0.50, 0.66, 0.64, 0.5, 0.4][tile], root = 0.45, rise = 0.24, wave = null, tone = 0.5, depth = 1,
      gap = 3, cloth = 6, free = 0, lean = 0.36, twist = 0, hub = null, across = [0.012, 0.988], batch = this.locks, v = [0, 1], cut = null, swell = 0, dull = false, thread = false, dense = 0, bared = 0, groove = 0 } = o;
    const rough = curve(pts, 12), out = (q) => (hub ? norm(sub(q, hub)) : this.hull(q));
    const rows = o.rows || clamp(Math.round(rough.length / (o.step || 0.019)), 7, 30);
    const along = (s) => s + dense * s * (1 - s);   // dense: the rows lie closer toward the tip, where a lock curls
    const spine = curve(pts, rows, along).pts;
    const seed = this.R();
    const B = batch, base = B.count;
    const u0 = (tile + across[0]) / 8, u1 = (tile + across[1]) / 8, flip = seed > 0.5;
    // the wave goes sideways, more toward the tip
    if (wave) {
      const [a, turns, ph] = wave;
      for (let i = 1; i <= rows; i++) {
        const s = along(i / rows), t = norm(sub(spine[Math.min(i + 1, rows)], spine[i - 1])), side = norm(cross(t, this.hull(spine[i])));
        spine[i] = add(spine[i], mul(side, a / 1000 * Math.sin((s * turns + ph) * Math.PI * 2) * smooth(0, 0.5, s)));
      }
    }
    // off the head and the coat, then eased: where a lock meets the collar it bends, it does not break
    const off = (k) => { for (let i = 0; i <= rows; i++) spine[i] = this.body.clear(spine[i], gap / 1000 * k, cloth / 1000 * k); };
    const ease = (times, k) => { for (; times; times--) for (let i = 1, was = spine.slice(); i < rows; i++) spine[i] = lerp(was[i], lerp(was[i - 1], was[i + 1], 0.5), k); };
    off(1); ease(3, 0.5); off(0.6); ease(2, 0.5);
    let first = -1;
    for (let i = 0; i <= rows; i++) {
      const s = along(i / rows), q = spine[i];
      const t = norm(sub(spine[Math.min(i + 1, rows)], spine[Math.max(i - 1, 0)]));
      const H = out(q);
      let nn = norm(sub(H, mul(t, dot(H, t))));
      if (twist) { const s0 = norm(cross(t, nn)), a = twist * smooth(0.15, 1, s); nn = norm(add(mul(nn, Math.cos(a)), mul(s0, Math.sin(a)))); }
      const side = norm(cross(t, nn));
      // a pointed lock closes like a leaf; eased at the end it would run out into a wire
      const point = tip <= 0.12 ? 1 - Math.cos(clamp((s - taper[0]) / (taper[1] - taper[0])) * Math.PI / 2) : smooth(taper[0], taper[1], s);
      const wide = w / 1000 * mix(root, 1, smooth(0, rise, s)) * (1 + swell * Math.sin(Math.PI * s)) * mix(1, tip, point);
      const hide = cut && cut(q);
      for (let k = 0; k <= cols; k++) {
        const x = k / cols * 2 - 1;
        let p = add(add(q, mul(side, x * wide)), mul(nn, -arc * wide * x * x));
        if (this.capped && !thread && !hub && batch !== this.under) p = this.capped(p);
        const n = norm(lerp(norm(add(nn, mul(side, x * fan))), out(p), lean));
        B.p.push(...(thread ? q : p)); B.n.push(...(thread ? t : n));
        const u = flip ? 1 - k / cols : k / cols;
        B.uv.push(mix(u0, u1, u), mix(v[0], v[1], s));
        B.c.push(tone, thread ? wide * 1000 : bared ? mix(depth, bared, smooth(1.22, 1.31, q[1])) : depth * (1 - Math.abs(groove) * smooth(-0.9, 0.2, x * Math.sign(groove))), dull ? 0 : seed, free * smooth(0.15, 1, s));   // number 0 takes no gloss
        const bw = this.weigh(p, s, o);
        B.b.push(...bw.map((e) => this.bone(e[0]))); B.w.push(...bw.map((e) => e[1]));
      }
      if (hide) { first = -1; continue; }
      if (first >= 0) {
        for (let k = 0; k < cols; k++) {
          const a = base + (i - 1) * (cols + 1) + k, c = a + cols + 1;
          B.i.push(a, a + 1, c, a + 1, c + 1, c);
        }
      }
      first = i;
    }
    return spine;
  }

  /**
   * A tuft: n locks that share one flow and part toward their points. pts: the middle of the flow; o as for lock(), and
   * wide: half width of the tuft (mm), part: how far the outer points stray (mm), uneven: how much shorter some are (0..1)
   */
  tuft(pts, n, o = {}) {
    const { wide = 14, part = 5, uneven = 0.22, w = wide * 1.25 / Math.sqrt(n), tone = 0.6, tiles = [0, 1, 3, 2] } = o, N = 9, flow = curve(pts, N).pts;
    for (let k = 0; k < n; k++) {
      const x = n > 1 ? (k / (n - 1)) * 2 - 1 : 0, end = 1 - uneven * this.R() * (0.4 + 0.6 * Math.abs(x)), up = this.j(-0.8, 1.6), stray = x * part + this.j(-2, 2), path = [];
      for (let i = 0; i <= N; i++) {
        const f = i / N * end * N, a = Math.min(Math.floor(f), N - 1), q = lerp(flow[a], flow[a + 1], f - a), s = i / N;
        const t = norm(sub(flow[a + 1], flow[a])), side = norm(cross(t, this.hull(q)));
        path.push(add(add(q, mul(side, (x * wide * 0.62 * mix(0.55, 1, smooth(0, 0.5, s)) + stray * s * s) / 1000)), mul(this.hull(q), up * smooth(0, 0.4, s) / 1000)));
      }
      this.lock(path, { ...o, w: w * this.j(0.82, 1.12), tile: tiles[Math.floor(this.R() * tiles.length)], tone: clamp(tone + this.j(-0.2, 0.2)) });
    }
  }

  /** a single hair, cut from the middle of a tile. In the part of its own it is a thread: its middle twice, its run for a
   *  normal, its half width in mm for a depth; the shader makes the ribbon and turns it to the eye */
  hair(pts, o = {}) { return this.lock(pts, { w: 0.32, thread: !o.batch, tile: 5, across: [0.42, 0.58], v: [0.1, 0.6], cols: 1, arc: 0, fan: 0, taper: [0.5, 1], tip: 0.15, root: 0.4, batch: this.fine, lean: 0.9, step: 0.014, free: 1, gap: 5, tone: this.j(0.6, 1), ...o }); }

  /** three strands plaited along a path; o.w half width of the plait (mm) */
  plait(pts, o) {
    const { w = 11, turns = 5, sides = 8, tone = 0.5, depth = 1, end = 0.55 } = o;
    const rows = o.rows || Math.round(turns * 11), spine = curve(pts, rows).pts, B = o.batch || this.locks;
    for (let i = 0; i <= rows; i++) spine[i] = this.body.clear(spine[i], 0.012, (o.cloth || 8) / 1000);
    for (let k = 0; k < 3; k++) {
      const base = B.count, seed = this.R(), centre = [], frame = [];
      for (let i = 0; i <= rows; i++) {
        const s = i / rows, t = norm(sub(spine[Math.min(i + 1, rows)], spine[Math.max(i - 1, 0)]));
        const face = norm(o.face || this.hull(spine[i])), nn = norm(sub(face, mul(t, dot(face, t)))), side = norm(cross(t, nn));
        const a = (s * turns + k / 3) * Math.PI * 2, W = w / 1000 * mix(0.72, 1, smooth(0, 0.2, s)) * mix(1, end, smooth(0.5, 1, s));
        centre.push(add(spine[i], add(mul(side, W * 0.52 * Math.sin(a)), mul(nn, W * 0.36 * Math.sin(2 * a)))));
        frame.push([nn, Math.sin(2 * a), W]);
      }
      for (let i = 0; i <= rows; i++) {
        const s = i / rows, [nn, over, W] = frame[i], t = norm(sub(centre[Math.min(i + 1, rows)], centre[Math.max(i - 1, 0)]));
        const n1 = norm(sub(nn, mul(t, dot(nn, t)))), s1 = norm(cross(t, n1));
        for (let e = 0; e <= sides; e++) {
          const a = e / sides * Math.PI * 2, out = add(mul(s1, Math.cos(a)), mul(n1, Math.sin(a)));
          const p = add(centre[i], add(mul(s1, Math.cos(a) * W * 0.50), mul(n1, Math.sin(a) * W * 0.40)));
          B.p.push(...p); B.n.push(...norm(add(out, mul(nn, 0.25))));
          B.uv.push((4.03 + 0.94 * (e / sides)) / 8, 0.06 + 0.42 * s);
          B.c.push(tone + (k - 1) * 0.12, depth * mix(0.30, 1, smooth(-0.8, 0.25, over)), seed, 0);   // dark where it dives under the other two
          const bw = this.weigh(p, s, o);
          B.b.push(...bw.map((q) => this.bone(q[0]))); B.w.push(...bw.map((q) => q[1]));
          if (i && e) { const c = base + i * (sides + 1) + e; B.i.push(c - sides - 2, c - 1, c - sides - 1, c - sides - 1, c - 1, c); }
        }
      }
    }
    return spine;
  }

  /** a curl that stands by itself, round enough to be seen from every side: thin at the root, full in the middle, pointed */
  horn(pts, o) {
    const { w = 4, sides = 6, rows = 20, tone = 0.7, tile = 4 } = o, spine = curve(pts, rows).pts, B = this.locks, base = B.count, seed = this.R();
    for (let i = 0; i <= rows; i++) {
      const s = i / rows, t = norm(sub(spine[Math.min(i + 1, rows)], spine[Math.max(i - 1, 0)])), side = norm(cross(t, [0.3, 0, 1])), front = cross(side, t);
      const W = w / 1000 * (mix(0.30, 1, smooth(0, 0.42, s)) * Math.pow(1 - smooth(0.42, 1, s), 0.8) + 0.03);
      for (let e = 0; e <= sides; e++) {
        const a = e / sides * Math.PI * 2, n = norm(add(mul(side, Math.cos(a)), mul(front, Math.sin(a)))), p = add(spine[i], add(mul(side, Math.cos(a) * W), mul(front, Math.sin(a) * W * 0.6)));
        B.p.push(...p); B.n.push(...n); B.uv.push((tile + 0.06 + 0.86 * (e / sides)) / 8, 0.05 + 0.6 * s); B.c.push(tone, 1, seed, 0.4 * smooth(0.2, 1, s));
        const bw = this.weigh(p, s, { kind: 'head' });
        B.b.push(...bw.map((q) => this.bone(q[0]))); B.w.push(...bw.map((q) => q[1]));
        if (i && e) { const c = base + i * (sides + 1) + e; B.i.push(c - sides - 2, c - 1, c - sides - 1, c - sides - 1, c - 1, c); }
      }
    }
  }

  /** the last pass: what still stands through the hat goes back inside */
  tuck() {
    const near = [-4, 0, 4], over = (th, ph) => Math.min(...near.flatMap((a) => near.map((b) => this.body.lid.at(th + a, Math.max(ph + b, 0)))));
    if (this.body.lid) for (const B of [this.locks, this.under, this.fine]) {
      for (let i = 0; i < B.p.length; i += 3) {
        const p = B.p.slice(i, i + 3), ph = phOf(p), r = len(sub(p, C));
        const cloth = ph < 75 ? ray(C, norm(sub(p, C)), this.body.felt, false) : 1, room = Math.min(ph < 70 ? over(thOf(p), ph) - 0.0065 : 1, cloth - 0.004);
        // but never into the head: from behind and below one sees her crown under the brim (its inner edge lies 65 mm over C), and it was bare skin
        const skin = ph < 75 ? this.body.skull.at(thOf(p), ph) + 0.0022 : 0, least = skin * Math.cos(ph * RAD) < 0.0745 ? skin : Math.min(skin, cloth - 0.0015);
        const to = Math.max(Math.min(r, room), least);
        if (to !== r) { const q = add(C, mul(sub(p, C), to / r)); for (let k = 0; k < 3; k++) B.p[i + k] = q[k]; }
      }
    }
  }

  /** the other way round: only for a cut that hangs on the head alone */
  mirror() {
    for (const B of [this.locks, this.under, this.fine]) {
      for (let i = 0; i < B.p.length; i += 3) { B.p[i] *= -1; B.n[i] *= -1; }
      for (let i = 0; i < B.i.length; i += 3) [B.i[i + 1], B.i[i + 2]] = [B.i[i + 2], B.i[i + 1]];
    }
  }

  /** a gathered band of cloth round a lock: centre, axis, radius and half height (mm) */
  band(c, axis, r, h, o = {}) {
    const B = this.tie, base = B.count, t = norm(axis), s0 = norm(cross(t, [0, 0, 1])), s1 = cross(t, s0), W = 20, H = 6;
    for (let y = 0; y <= H; y++) for (let x = 0; x <= W; x++) {
      const a = x / W * Math.PI * 2, b = (y / H - 0.5) * Math.PI, fold = 1 + 0.10 * Math.sin(a * 7 + y);
      const out = add(mul(s0, Math.cos(a)), mul(s1, Math.sin(a)));
      const p = add(c, add(mul(out, (r + 2.6 * Math.cos(b) * fold) / 1000), mul(t, h * Math.sin(b) / 1000)));
      B.p.push(...p); B.n.push(...norm(add(mul(out, Math.cos(b)), mul(t, Math.sin(b) * 0.8)))); B.uv.push(x / W, y / H); B.c.push(1, 1, 1, 1);
      const bw = this.weigh(c, 0, o);
      B.b.push(...bw.map((e) => this.bone(e[0]))); B.w.push(...bw.map((e) => e[1]));
      if (x && y) { const k = base + y * (W + 1) + x; B.i.push(k - W - 2, k - W - 1, k - 1, k - W - 1, k, k - 1); }
    }
  }

  /** the dark cap under everything, so no skin shows between the locks: from the whorl down to the hairline line(th) in degrees */
  cap(line, lift = 3.5, o = {}) {
    const B = o.batch || this.locks, base = B.count, W = 30, H = 9;
    const at = (th, ph) => this.body.clear(this.body.over(th, ph, lift * (1 - 0.6 * smooth(0.85, 1, ph / line(th)))), 0.0008);
    // from here on no edge of a lock dips under it: the dark cap would show as a tear in the hair. (The layers under the
    // locks are as dark as the cap, they may.)
    this.capped = (p) => {
      const th = (thOf(p) + 360) % 360, ph = phOf(p), d = sub(p, C), least = ph < line(th) ? len(sub(at(th, ph), C)) + 0.001 : 0;
      return len(d) < least ? add(C, mul(d, least / len(d))) : p;
    };
    for (let y = 0; y <= H; y++) for (let x = 0; x <= W; x++) {
      const th = x / W * 360, ph = line(th) * y / H;
      const p = at(th, ph), n = this.hull(p);
      B.p.push(...p); B.n.push(...n); B.uv.push((4.05 + 0.9 * ((x * 5 % W) / W)) / 8, 0.05 + 0.3 * y / H); B.c.push(0.3, 0, 0.5, 0);
      const bw = this.weigh(p, 0, { kind: 'head' });
      B.b.push(...bw.map((e) => this.bone(e[0]))); B.w.push(...bw.map((e) => e[1]));
      if (x && y) { const c = base + y * (W + 1) + x; B.i.push(c - W - 2, c - 1, c - W - 1, c - W - 1, c - 1, c); }
    }
  }
}

/** weights: [[bone, w] x 4], summing to 1 */
function four(list) {
  const by = new Map();
  for (const [b, w] of list) if (w > 1e-4) by.set(b, (by.get(b) || 0) + w);
  const top = [...by].sort((a, b) => b[1] - a[1]).slice(0, 4), sum = top.reduce((s, e) => s + e[1], 0);
  const out = top.map(([b, w]) => [b, w / sum]);
  while (out.length < 4) out.push([out[0][0], 0]);
  return out;
}
const table = (rows, y) => {   // [[y, ...values]] from top to bottom
  if (y >= rows[0][0]) return rows[0].slice(1);
  for (let i = 1; i < rows.length; i++) if (y >= rows[i][0]) { const t = (rows[i - 1][0] - y) / (rows[i - 1][0] - rows[i][0]); return rows[i].slice(1).map((v, k) => mix(rows[i - 1][k + 1], v, t)); }
  return rows.at(-1).slice(1);
};
const HEAD = 'J_Bip_C_Head', NECK = 'J_Bip_C_Neck', CHEST = 'J_Bip_C_UpperChest', SPINE = 'J_Bip_C_Spine';

// ---- her hair: silver, to the hips; five chains down the back, one in the plait on her left, one on her right ------
// head, chest, spine, then the chain's four bones, by height (the shares the model's own hair had: a coat and a collar
// lie between it and a turning head)
const BACK = [[1.425, 1, 0, 0, 0, 0, 0, 0], [1.385, 0.45, 0.03, 0, 0.52, 0, 0, 0], [1.345, 0.08, 0.25, 0, 0.45, 0.22, 0, 0], [1.30, 0.02, 0.46, 0, 0.10, 0.42, 0, 0],
  [1.26, 0, 0.60, 0, 0, 0.34, 0.06, 0], [1.22, 0, 0.60, 0.02, 0, 0.08, 0.30, 0], [1.18, 0, 0.50, 0.12, 0, 0, 0.30, 0.08], [1.14, 0, 0.34, 0.24, 0, 0, 0.06, 0.36],
  [1.10, 0, 0.17, 0.36, 0, 0, 0, 0.47], [1.06, 0, 0.05, 0.43, 0, 0, 0, 0.52], [0.98, 0, 0, 0.45, 0, 0, 0, 0.55]];
const SIDE = [[1.40, 1, 0, 0, 0], [1.36, 0.6, 0.4, 0, 0], [1.33, 0.1, 0.84, 0.06, 0], [1.30, 0, 0.36, 0.64, 0], [1.26, 0, 0.02, 0.84, 0.14], [1.22, 0, 0, 0.28, 0.72], [1.18, 0, 0, 0, 1]];
const CHAIN_X = [[5, -0.092], [3, -0.045], [1, 0], [2, 0.045], [4, 0.092]];
function herWeights(p, s, o) {
  if (o.kind === 'back') {
    const r = table(BACK, p[1]), on = o.curtain ? between(p[0]) : [[o.chain, 1]];
    if (o.hold) { const [h, c, sp, ...b] = r, free = b.reduce((a, v) => a + v, 0); r.splice(0, 7, h, c + free * o.hold, sp, ...b.map((v) => v * (1 - o.hold))); }   // hold: a short lock lifts less than the long hair it lies on, or its end stands out of it like a thorn
    return four([[HEAD, r[0]], [CHEST, r[1]], [SPINE, r[2]], ...on.flatMap(([chain, m]) => [1, 2, 3, 4].map((k) => [`J_Sec_HairBack_${chain}_0${k}`, r[2 + k] * m]))]);
  }
  if (o.kind === 'left' || o.kind === 'right') {
    const r = table(SIDE, p[1]), id = o.kind === 'left' ? 'L' : 'R';
    return four([[HEAD, r[0]], ...[1, 2, 3].map((k) => [`J_Sec_HairSide${id}_1_0${k}`, r[k]])]);
  }
  return four([[HEAD, 1]]);
}
/** the two chains a point of the back lies between, and its share of each */
function between(x) {
  const i = clamp(CHAIN_X.findIndex((c) => c[1] >= x), 1, CHAIN_X.length - 1), [a, xa] = CHAIN_X[i - 1], [b, xb] = CHAIN_X[i], t = x > xb ? 1 : clamp((x - xa) / (xb - xa));
  return [[a, 1 - t], [b, t]];
}
const chainAt = (x) => CHAIN_X.reduce((a, b) => (Math.abs(b[1] - x) < Math.abs(a[1] - x) ? b : a))[0];

/** From the part of the sheet above its points: such a lock keeps its body and closes to one tip, like a brush. */
const WHOLE = { v: [0, 0.60], tip: 0.03, taper: [0.72, 1] };

/** One of the locks that fall over the forehead: from the whorl over [th, ph, lift] waypoints, then through points (m). */
function bang(S, th0, way, ends, o) {
  const pts = [S.body.over(th0, 9, 13)];
  for (const [th, ph, lift] of way) pts.push(S.body.over(th, ph, lift));
  pts.push(...ends);
  return S.lock(pts, { kind: 'head', step: 0.0125, gap: 4, free: 0.2, ...o });
}

function her(hat) {
  const body = new Body('elaina', { hat: hat ? 'akari_witch_hat' : '', wear: ['traveller_coat', 'traveller_blouse', 'elaina_overcoat', 'elaina_turnback'], extra: [['elaina_voile', ['voile_']], ['elaina_apprentice', ['apprentice_blouse']]] });
  const S = new Style(body, herWeights, 20261224);
  const cut = hat ? (p) => phOf(p) < 38 : null;
  const L = (pts, o) => S.lock(pts, { cut, ...o });
  // under everything
  S.cap((th) => { const a = Math.abs(((th + 180) % 360) - 180); return mix(58, 104, smooth(15, 95, a)) + 26 * smooth(110, 160, a); }, 5);

  // ---- the long back, to the hips: a dark layer, a full one, and broad tresses over them. They leave the head together,
  // spread behind the shoulders and run in one slow wave, the neighbours a little out of step; every tress narrows like a
  // brush and rolls up at its end, one outward, the next one in, at a height of its own
  const curl = (pts, turn, r, dz = -0.08) => { const e = pts.at(-1); return [...pts, [e[0] + turn * r * 0.34, e[1] - r * 0.52, e[2] + r * dz], [e[0] + turn * r * 0.86, e[1] - r * 0.72, e[2] + r * dz * 1.4], [e[0] + turn * r * 1.22, e[1] - r * 0.44, e[2] + r * dz]]; };
  const long = (th, xe, hem, { lift = 23, amp = 0.012, turns = 0.85, ph = 0, roll = 0, turn = Math.sign(xe) || 1, back = 0, ...o } = {}) => {
    const side = Math.sin(th * RAD), rear = -Math.cos(th * RAD), beside = smooth(0.80, 0.97, Math.abs(side)), up = lift - 9 * beside * clamp((lift - 16) / 7);
    const Z = (y) => -mix(0.118, 0.178, smooth(1.41, 1.22, y)) * mix(0.50, 1, clamp(rear * 1.25 + 0.55 * smooth(1.30, 1.10, y))) - 0.024 * smooth(1.2, 0.95, y) - (up - 8) / 1000 * 0.8 - back;
    const pts = [body.over(180 + (th - 180) * 0.9, 9, 11 + up * 0.15), body.over(th, 34, up), body.over(th, 62, up + 2), body.over(th, 86, up + 2)];
    const x0 = side * 0.112, n = 7;
    for (let i = 1; i <= n; i++) {
      const t = i / n, y = mix(1.365, hem, t), k = smooth(0.05, 0.55, t), a = (t * turns + ph) * Math.PI * 2;
      pts.push([mix(x0, xe, Math.pow(t, 0.85)) + amp * k * Math.sin(a), y, Z(y) - amp * 0.5 * k * Math.cos(a)]);
    }
    return L(roll ? curl(pts, turn, roll) : pts, { kind: 'back', chain: chainAt(mix(x0, xe, 0.5)), gap: 3, cloth: 6 + up * 0.35, free: 0.6, dense: 0.35, step: 0.023, ...o });
  };
  const flow = (th) => 0.10 + 0.30 * Math.sin(th * RAD * 1.5);   // where in the wave a lock is, by its place on the head
  for (let i = 0; i < 10; i++) { const th = mix(80, 280, i / 9), x = Math.sin(th * RAD); long(th, x * 0.165, 0.985 + 0.05 * x * x + S.j(-0.015, 0.015), { lift: 9, cloth: 6, w: 30, tile: 4, depth: 0.05, bared: 0.7, tone: S.j(0.2, 0.4), cols: 3, curtain: true, taper: [0.75, 1], tip: 0.5, amp: 0.016, turns: 1.05, ph: flow(th), dense: 0 }); }
  for (let i = 0; i < 10; i++) { const th = mix(78, 282, i / 9) + S.j(-3, 3), x = Math.sin(th * RAD); long(th, x * 0.208, 0.915 + 0.06 * x * x + S.j(-0.02, 0.03), { lift: 15, cloth: 12, w: S.j(24, 28), tile: any(S, [0, 5, 4]), depth: 0.40, bared: 0.85, tone: S.j(0.25, 0.5), ...WHOLE, taper: [0.78, 1], curtain: true, amp: 0.024, turns: 1.05, ph: flow(th) + S.j(-0.05, 0.05), roll: 0.030, turn: S.R() < 0.7 ? Math.sign(x) || 1 : -(Math.sign(x) || 1) }); }
  for (const [th, xe, low, w, tone, roll, turn] of [[84, 0.196, 1.040, 17, 0.55, 0.046, 1], [99, 0.232, 0.945, 22, 0.9, 0.056, 1], [116, 0.190, 0.888, 24, 0.6, 0.050, 1], [133, 0.144, 0.925, 21, 0.95, 0.040, 1], [150, 0.100, 0.872, 25, 0.62, 0.048, 1],
    [167, 0.046, 0.905, 22, 0.92, 0.038, -1], [181, -0.004, 0.868, 25, 0.6, 0.044, -1], [195, -0.052, 0.905, 22, 0.95, 0.040, -1], [211, -0.106, 0.875, 25, 0.64, 0.050, -1], [228, -0.150, 0.925, 21, 0.92, 0.040, -1],
    [245, -0.196, 0.885, 24, 0.6, 0.052, -1], [261, -0.238, 0.955, 22, 0.9, 0.058, -1], [276, -0.200, 1.048, 17, 0.55, 0.046, -1]]) {
    const at = th + S.j(-2, 2), ph = flow(th) + S.j(-0.05, 0.05), o = { cloth: 20, free: 0.85, amp: S.j(0.028, 0.034), turns: S.j(1.0, 1.12), turn, roll, ...WHOLE };
    long(at, xe, low, { ...o, w, tone, tile: any(S, [2, 1, 5, 3]), ph });
    const by = S.R() < 0.5 ? -1 : 1;   // the slimmer lock beside it, shorter, over or under
    long(at + by * 9, xe + by * 0.030, low + S.j(0.03, 0.08), { ...o, lift: 26, cloth: 25, w: w * 0.55, tone: clamp(tone + S.j(-0.25, 0.25)), tile: any(S, [2, 7]), v: [0, 0.45], cols: 3, ph: ph + S.j(0.04, 0.12), turn: S.R() < 0.7 ? turn : -turn });
  }
  // slim locks that leave the mass behind the shoulder and swing out by themselves
  for (const s of [-1, 1]) for (const [d, xe, low, w, back, roll] of [[104, 0.236, 1.090, 8, 0.00, 0.046], [112, 0.270, 0.985, 10, 0.01, 0.054]]) {
    const m = S.j(0.94, 1.06); long(s > 0 ? d : 360 - d, s * xe * m, low + S.j(-0.02, 0.02), { lift: 15, w, back, tile: 2, v: [0, 0.45], cols: 3, tone: S.j(0.6, 0.95), taper: [0.40, 1], tip: 0.03, amp: 0.026, turns: S.j(0.95, 1.15), ph: s > 0 ? 0.40 : 0.90, roll: roll * m, free: 1 });
  }

  // behind the ear, under them: when her head bows and the long hair swings away from it, a seam opens there. These follow
  // both by halves and close it with hair instead of shade
  for (const s of [-1, 1]) for (const [d, hold, low] of [[104, 0.75, 1.262], [119, 0.55, 1.246], [134, 0.38, 1.240], [149, 0.22, 1.236]]) {
    const T = s > 0 ? d : 360 - d, x = 0.110 * Math.sin(d * RAD), z = 0.112 * Math.cos(d * RAD) - 0.016;
    L([body.over(T, 40, 9), body.over(T, 62, 12), body.over(T, 86, 12), [s * x, 1.352, z], [s * x, 1.300, z - 0.012], [s * x * 0.98, low, z - 0.020]], { kind: 'back', chain: s > 0 ? 4 : 5, hold, w: 26, tile: any(S, [0, 1, 5]), tone: S.j(0.45, 0.62), depth: 0.72, cols: 4, taper: [0.8, 1], tip: 0.15, step: 0.020, free: 0.2 });
  }

  // ---- the sides of the head: from the whorl over the ear, the ends flicked out at jaw and shoulder height
  for (const s of [-1, 1]) {
    const T = (d) => (s > 0 ? d : 360 - d);
    for (const [d, lift, low, w, out, tile, tone] of [[80, 17, 1.255, 14, 0.030, 0, 0.45], [97, 18, 1.215, 15, 0.040, 1, 0.55], [114, 18, 1.180, 14, 0.036, 0, 0.5],
      [72, 23, 1.300, 11, 0.020, 2, 0.75], [90, 24, 1.262, 12, 0.052, 3, 0.8], [106, 24, 1.225, 11, 0.058, 2, 0.7]]) {
      const x = 0.111 * Math.sin(d * RAD), z = 0.100 * Math.cos(d * RAD) - 0.012, k = S.j(-0.006, 0.006);
      const far = Math.max(0, 1.29 - low) * 1.0;   // the longer ones run out behind the shoulder
      L([body.over(T(d + 14), 9, 13), body.over(T(d + 5), 36, lift), body.over(T(d), 62, lift + 2), body.over(T(d), 86, lift), [s * (x + 0.004), 1.352, z - 0.006],
        [s * (x + 0.003 + out * 0.2), mix(1.352, low, 0.5), z - 0.020 - far * 0.3], [s * (x + 0.002 + out + k), low + k, z - 0.026 - out * 0.12 - far * 0.45]],
      { kind: 'back', chain: s > 0 ? 4 : 5, hold: 0.88, w: w * 1.15, tile, tone, depth: lift > 20 ? 1 : 0.6, step: 0.015, wave: [2, 0.8, S.R()], free: 0.7, dense: 0.25, ...WHOLE, taper: [0.50, 1] });
    }
  }

  // ---- fringe: broad crescents from the crown, each narrowing to one long point. Two cross before the bridge of the nose,
  // one on each side sweeps out over the brow, slimmer ones between them stop above the iris; the forehead shows in the
  // open angles between them. The temples: one broad lock past the cheek that turns in at the jaw, a longer one behind it
  const F = (th0, way, ends, o) => bang(S, th0, way, ends, { cut, tile: 2, cols: 5, v: [0, 0.72], taper: [0.48, 1], tip: 0.03, swell: 0.12, dense: 0.15, ...o });
  for (const [th, x, y, z] of [[-60, -0.071, 1.420, 0.054], [-42, -0.056, 1.440, 0.069], [-27, -0.040, 1.448, 0.080], [-12, -0.016, 1.440, 0.089], [2, 0.002, 1.436, 0.091], [16, 0.022, 1.443, 0.087], [30, 0.044, 1.448, 0.077], [45, 0.058, 1.438, 0.067], [62, 0.072, 1.418, 0.053]]) {
    F(th, [[th, 34, 12], [th, 50, 14], [th, 62, 12]], [[x, y, z]], { w: S.j(15, 17), depth: 0.55, tone: S.j(0.45, 0.6), taper: [0.62, 1], tip: 0.04, cols: 4 });
  }
  for (const [s, k, t] of [[-1, 1, 0.58], [1, 0.97, 0.72]]) {
    // behind: before the ear down to the neck; then the temple; then the arc over the brow
    F(s * 74, [[s * 76, 38, 19], [s * 81, 61, 23], [s * 84, 84, 20]], [[s * 0.097, 1.358, 0.024], [s * 0.095, 1.318, 0.036], [s * 0.089, 1.284, 0.051], [s * 0.081, 1.264, 0.062]], { w: 13, tone: t - 0.08, depth: 0.85, free: 0.45, dense: 0.3 });
    F(s * 58, [[s * 62, 36, 20], [s * 69, 58, 24], [s * 72, 78, 21]], [[s * 0.087, 1.372, 0.044], [s * 0.085, 1.334, 0.055], [s * 0.072, 1.304, 0.072], [s * 0.058, 1.294, 0.082]], { w: 13.5, tone: t + 0.10, free: 0.35, dense: 0.3 });
    F(s * 40, [[s * 45, 34, 20], [s * 54, 53, 25], [s * 60, 69, 23]], [[s * 0.081, 1.404, 0.057], [s * 0.084, 1.368, 0.056], [s * 0.076, 1.330, 0.067]], { w: 15.5, tone: t, dense: 0.2 });
    F(s * 24, [[s * 29, 31, 20], [s * 35, 47, 25], [s * 42, 62, 25]], [[s * 0.060 * k, 1.426, 0.081], [s * 0.071 * k, 1.402, 0.069], [s * 0.078 * k, 1.380, 0.060]], { w: 17, tone: t + 0.16, dense: 0.2 });
    F(s * 19 + 3, [[s * 23 + 2, 33, 19], [s * 25 + 1, 50, 23], [s * 25 + 1, 64, 22]], [[s * 0.040, 1.424, 0.089], [s * 0.044 - 0.002, 1.404, 0.088]], { w: 9, tile: 7, tone: t - 0.05, depth: 0.9 });
  }
  F(-9, [[-13, 31, 20], [-13, 48, 25], [-7, 63, 24]], [[0.003, 1.418, 0.099], [0.013, 1.396, 0.101], [0.024, 1.378, 0.098]], { w: 15.5, tone: 0.62, dense: 0.2 });
  F(17, [[19, 30, 22], [16, 47, 28], [9, 62, 27]], [[-0.001, 1.420, 0.103], [-0.011, 1.398, 0.104], [-0.024, 1.384, 0.100]], { w: 15.5, tone: 0.86, dense: 0.2 });
  // slim ones over them
  for (const [th, a, b, x, y, z, w] of [[-20, -27, -34, -0.050, 1.402, 0.086, 3.8], [26, 34, 40, 0.060, 1.392, 0.080, 3.8]]) {
    F(th, [[mix(th, a, 0.6), 32, 21], [a, 50, 25.5], [b, 65, 25]], [[x * 0.93, y + 0.022, z + 0.002], [x, y, z]], { w, tile: 7, cols: 2, tone: 0.92, taper: [0.4, 1] });
  }

  // ---- in front of the shoulders: the plait through its gold ring on her left, a long loose lock on her right
  const ring = [0.093, 1.218, 0.145];
  S.lock([body.over(78, 26, 14), body.over(80, 52, 19), body.over(80, 80, 16), [0.094, 1.356, 0.026]], { kind: 'left', cut, w: 12, tile: 5, tone: 0.6, taper: [0.7, 1], v: [0, 0.5] });
  S.plait([[0.092, 1.372, 0.016], [0.096, 1.335, 0.046], [0.100, 1.290, 0.098], [0.098, 1.250, 0.132], ring], { kind: 'left', w: 10.5, turns: 5, tone: 0.62 });
  for (const [w, tone, dep, turn, r, ...way] of [[10, 0.55, 0.7, 1, 0.034, [0.108, 1.160, 0.160], [0.104, 1.108, 0.163], [0.122, 1.056, 0.160]], [9, 0.8, 1, 1, 0.030, [0.120, 1.162, 0.164], [0.132, 1.116, 0.166], [0.130, 1.082, 0.164]], [7.5, 0.65, 1, -1, 0.026, [0.092, 1.160, 0.162], [0.090, 1.126, 0.165], [0.102, 1.086, 0.166]]]) {
    S.lock(curl([[0.092, 1.232, 0.141], [ring[0] + 0.002, 1.206, 0.149], ...way], turn, r), { kind: 'left', w, tile: any(S, [2, 3, 5]), root: 0.7, tone, depth: dep, free: 0.6, twist: 0.2, step: 0.015, dense: 0.35, ...WHOLE });
  }
  for (const [d, w, tone, dep, turn, r, ...way] of [[-72, 14, 0.52, 0.7, -1, 0.040, [-0.116, 1.272, 0.082], [-0.112, 1.215, 0.112], [-0.092, 1.158, 0.138], [-0.086, 1.108, 0.150], [-0.100, 1.066, 0.152]], [-78, 11, 0.66, 1, -1, 0.034, [-0.124, 1.272, 0.072], [-0.130, 1.215, 0.098], [-0.114, 1.160, 0.128], [-0.118, 1.118, 0.138]],
    [-66, 9.5, 0.85, 1, 1, 0.030, [-0.106, 1.280, 0.090], [-0.096, 1.226, 0.120], [-0.074, 1.180, 0.143], [-0.072, 1.146, 0.150]]]) {
    L(curl([body.over(d, 22, 14), body.over(d - 2, 48, 20), body.over(d - 4, 76, 19), [-0.104, 1.345, 0.036], ...way], turn, r, 0.1), { kind: 'right', w, tile: any(S, [2, 5, 1]), tone, depth: dep, step: 0.017, free: 0.6, dense: 0.35, ...WHOLE });
  }

  // ---- single hairs: off the outline of the long back, below the jaw. On the crown they read as wires
  const H = (pts, o) => S.hair(pts, { cut, w: 0.55, root: 0.8, taper: [0.7, 1], tip: 0.35, ...o });
  for (const s of [-1, 1]) {
    for (let i = 0; i < 2; i++) {
      const d = S.j(72, 118), out = S.j(0.016, 0.040), low = S.j(1.14, 1.29), T = s > 0 ? d : 360 - d, x = 0.112 * Math.sin(d * RAD), z = 0.100 * Math.cos(d * RAD) - 0.012;
      H(curl([[s * (x - 0.010), 1.392, z], [s * (x + 0.006), 1.352, z - 0.004], [s * (x + 0.012 + out), mix(1.35, low, 0.45), z - 0.020], [s * (x + 0.006 + out * 0.7), mix(1.35, low, 0.8), z - 0.028 - out * 0.3], [s * (x + 0.010 + out * 1.1), low, z - 0.030 - out * 0.4]], s, S.j(0.020, 0.036)), { kind: 'back', chain: s > 0 ? 4 : 5 });
    }
    for (let i = 0; i < 2; i++) {
      const y0 = S.j(1.18, 1.32), y1 = S.j(0.95, 1.08), x = S.j(0.11, 0.150), z = -S.j(0.11, 0.20), out = S.j(0.016, 0.050);
      H(curl([[s * x * 0.5, y0 + 0.05, z], [s * x * 0.86, y0, z], [s * (x + out), mix(y0, y1, 0.35), z - 0.018], [s * (x + out * 0.5), mix(y0, y1, 0.7), z - 0.026], [s * (x + out * 1.3), y1, z - 0.024]], s, S.j(0.024, 0.044)), { kind: 'back', chain: s > 0 ? 4 : 5 });
    }
  }
  H([[0.092, 1.232, 0.146], [0.110, 1.180, 0.166], [0.150, 1.135, 0.160], [0.172, 1.090, 0.140]], { kind: 'left' });
  H([[-0.114, 1.290, 0.074], [-0.132, 1.230, 0.106], [-0.118, 1.180, 0.128], [-0.146, 1.130, 0.116]], { kind: 'right' });

  // ---- the one curl that never lies down: a thin crescent, up and over to her left, thickest in the middle
  if (!hat) {
    S.horn([[-0.004, 1.498, -0.006], [-0.015, 1.517, -0.002], [-0.020, 1.537, 0.005], [-0.010, 1.555, 0.013], [0.013, 1.560, 0.021], [0.034, 1.547, 0.027], [0.045, 1.524, 0.031]], { w: 4.2, tone: 0.85 });
  }
  if (!hat) whorl(S, 15);
  return S;
}

// ---- the cast: no chains of their own, so long hair hands over from the head to the chest below the jaw ------------
function castWeights(p, s, o) {
  if (o.kind === 'head') return four([[HEAD, 1]]);
  const c = o.kind === 'long' ? 0.95 * (1 - smooth(1.285, 1.415, p[1])) : 0.45 * (1 - smooth(1.26, 1.39, p[1])), n = 0.9 * c * (1 - c);
  return four([[HEAD, 1 - c - n / 2], [NECK, n], [CHEST, c - n / 2]]);
}
/** a lock over [th, ph, lift] waypoints on the skull, then through points (m) */
const sweep = (S, way, ends, o) => S.lock([...way.map((w) => S.body.over(...w)), ...ends], { kind: 'head', gap: 4, step: 0.0125, free: 0.2, taper: [0.5, 1], ...o });
/** a point r (m) from the neck's axis in direction th */
const at = (th, y, r) => [r * Math.sin(th * RAD), y, -0.012 + r * Math.cos(th * RAD)];
const any = (S, list) => list[Math.floor(S.R() * list.length)];

/** Fran: black-blue, parted on her right, one long sweep over her left eye, straight to the waist. */
function fran() {
  const body = new Body('fran', { hat: 'fran_hat', wear: ['fran_coat', 'fran_blouse', 'fran_collar', 'fran_lining', 'fran_accent', 'fran_edge'] });
  const S = new Style(body, castWeights, 7001), cut = (p) => phOf(p) < 24;
  S.cap((th) => { const a = Math.abs(((th + 180) % 360) - 180); return mix(56, 106, smooth(10, 80, a)) + 26 * smooth(110, 160, a); }, 8, { batch: S.under });
  const long = (way, ends, o) => sweep(S, way, ends, { kind: 'long', cut, step: 0.022, tile: 4, taper: [0.62, 1], cloth: 8, free: 0.5, ...o });
  // n locks of one flow
  const T = (way, ends, n, o) => S.tuft([...way.map((w) => body.over(...w)), ...ends], n, { cut, kind: 'head', gap: 4, step: 0.0125, free: 0.25, taper: [0.5, 1], ...o });
  // (cloth: a turned head swings them a centimetre nearer to the wing of the collar)
  const tress = (way, ends, o) => T(way, ends, 3, { kind: 'long', step: 0.0205, cloth: 19, free: 0.7, wide: 15, part: 9, wave: [S.j(3, 7), S.j(0.8, 1.2), S.R()], tiles: [5, 2, 1, 0], ...WHOLE, taper: [0.55, 1], uneven: 0.30, dense: 0.15, ...o });
  const run = (th, lift, hem, out = 0, sway = 0) => {
    const a = th * RAD, side = Math.sin(a), rear = -Math.cos(a);
    const X = (y) => side * mix(0.110, 0.152, smooth(1.40, 1.12, y)) * mix(1, 0.9, smooth(1.08, 0.92, y)), Z = (y) => -mix(0.118, 0.180, smooth(1.41, 1.20, y)) * mix(0.42, 1, clamp(rear * 1.25)) - (lift - 8) / 1000 * 0.8;
    const ends = [];
    for (const y of [1.33, 1.24, 1.15, 1.05]) if (y > hem + 0.04) ends.push([X(y) + sway * 0.012 * Math.sin((y - 1.33) * 14), y, Z(y)]);
    ends.push([X(hem) + out * 0.016 - sway * 0.010, hem, Z(hem)]);
    return [[[180 + (th - 180) * 0.9, 20, lift], [th, 38, lift], [th, 62, lift + 2], [th, 86, lift + 2]], ends];
  };
  // the long back: a dark layer that ends first, a full one, then broad tresses. Each narrows like a brush to one point at a
  // height of its own, in one slow shallow wave, and leans its end to one side; slim ones run between them
  const hem = (th) => 0.915 + 0.07 * Math.pow(Math.abs(th - 180) / 100, 2);
  const tail = (th, w, lift, low, { amp = 0.009, turns = 0.9, ph = 0, out = 0, ...o } = {}) => {
    const [way, ends] = run(th, lift, low), a = th * RAD, sx = Math.sin(a), n = 7, pts = way.map((q) => body.over(...q)), first = ends[0], last = ends.at(-1), mid = ends[Math.min(1, ends.length - 2)];
    for (let i = 0; i <= n; i++) {
      const t = i / n, y = mix(1.36, low, t), k = smooth(0.05, 0.6, t), v = (t * turns + ph) * Math.PI * 2, u = smooth(0, 0.35, t);
      pts.push([mix(mix(first[0], mid[0], u), last[0], smooth(0.3, 1, t)) + amp * k * Math.sin(v) + out * smooth(0.55, 1, t), y, mix(mix(first[2], mid[2], u), last[2], smooth(0.3, 1, t)) - amp * 0.4 * k * Math.cos(v) - 0.006 * smooth(0.8, 1, t)]);
    }
    return S.lock(pts, { kind: 'long', cut, w, gap: 4, step: 0.023, cloth: 8 + lift * 0.4, free: 0.6, dense: 0.2, ...WHOLE, ...o });
  };
  const beat = (th) => 0.10 + 0.24 * Math.sin(th * RAD * 1.4);   // where in the wave a lock is, by its place on the head
  for (let i = 0; i < 12; i++) { const th = mix(80, 280, i / 11); tail(th, 25, 9, hem(th) + 0.075 + S.j(-0.01, 0.02), { depth: 0.12, tone: S.j(0.25, 0.45), tile: 4, v: [0, 1], cols: 3, batch: S.under, free: 0.25, taper: [0.72, 1], tip: 0.45, ph: beat(th) }); }
  const lean = (th) => (S.R() < 0.72 ? Math.sign(Math.sin(th * RAD)) || 1 : -(Math.sign(Math.sin(th * RAD)) || 1));
  for (let i = 0; i < 11; i++) { const th = mix(76, 284, i / 10) + S.j(-3, 3); tail(th, S.j(20, 24), 15, hem(th) + S.j(0.00, 0.07), { depth: 0.55, tone: S.j(0.35, 0.6), tile: any(S, [4, 5, 0]), taper: [0.58, 1], ph: beat(th) + S.j(-0.05, 0.05), out: lean(th) * S.j(0.006, 0.020) }); }
  for (let i = 0; i < 12; i++) {
    const th = mix(80, 280, i / 11) + S.j(-3, 3), ph = beat(th) + S.j(-0.06, 0.06), low = hem(th) + [-0.030, 0.045, 0.005, 0.075][i % 4] + S.j(-0.012, 0.012), by = S.R() < 0.5 ? -7 : 7;
    tail(th, i % 2 ? S.j(14, 17) : S.j(18, 21), 20, low, { tone: i % 2 ? S.j(0.7, 0.9) : S.j(0.5, 0.65), tile: any(S, [2, 1, 5, 3]), taper: [0.52, 1], amp: 0.014, turns: S.j(0.95, 1.2), ph, out: lean(th) * S.j(0.010, 0.032), cloth: 18, free: 0.8 });
    tail(th + by, S.j(5, 8), 23, low + S.j(0.02, 0.10), { tone: S.j(0.55, 0.95), tile: 2, v: [0, 0.45], cols: 3, taper: [0.42, 1], amp: 0.016, turns: S.j(0.95, 1.25), ph: ph + S.j(0.04, 0.12), out: lean(th) * S.j(0.010, 0.040), cloth: 23, free: 0.9 });
  }

  // beside the neck, dark: seen from the side the front and the back are one mass
  for (const s of [-1, 1]) for (const [d, z] of [[84, 0.006], [100, -0.030]]) sweep(S, [[s * d, 26, 9], [s * d, 54, 12], [s * d, 80, 12]], [[s * 0.088, 1.345, z], [s * 0.080, 1.305, z - 0.004], [s * 0.077, 1.278, z - 0.008]], { cut, kind: 'short', w: 23, tile: 5, cols: 3, depth: 0.2, tone: 0.3, free: 0.25, batch: S.under });
  for (const s of [-1, 1]) sweep(S, [[s * 78, 34, 8], [s * 81, 50, 11], [s * 84, 66, 17], [s * 86, 80, 20]], [[s * 0.106, 1.346, 0.006], [s * 0.104, 1.310, 0.004]], { cut, kind: 'short', w: 19, tile: 5, tone: 0.4, depth: 0.3, batch: S.under });   // over the ear

  // the sweep: under locks that close it, then three tufts, the lowest one leaving the parting first
  sweep(S, [[-42, 22, 7], [-47, 44, 8], [-55, 62, 8]], [[-0.078, 1.418, 0.064], [-0.082, 1.372, 0.056]], { cut, w: 19, tile: 5, depth: 0.45, tone: 0.35, batch: S.under });
  sweep(S, [[-20, 22, 10], [2, 42, 13]], [[0.025, 1.452, 0.093], [0.047, 1.401, 0.087], [0.068, 1.351, 0.072], [0.090, 1.298, 0.054]], { cut, w: 20, tile: 5, depth: 0.45, tone: 0.38, batch: S.under });
  sweep(S, [[-14, 20, 10], [22, 42, 14]], [[0.058, 1.440, 0.083], [0.076, 1.392, 0.070], [0.090, 1.342, 0.052]], { cut, w: 22, tile: 5, depth: 0.45, tone: 0.35, batch: S.under });
  sweep(S, [[-34, 22, 8], [-16, 42, 11]], [[0.006, 1.452, 0.095], [0.027, 1.400, 0.095], [0.050, 1.352, 0.083], [0.080, 1.306, 0.060]], { cut, w: 20, tile: 5, depth: 0.45, tone: 0.35, batch: S.under });
  sweep(S, [[-4, 22, 11], [20, 42, 15]], [[0.044, 1.452, 0.088], [0.066, 1.402, 0.076], [0.084, 1.350, 0.060], [0.098, 1.290, 0.052]], { cut, w: 21, tile: 5, depth: 0.45, tone: 0.4, batch: S.under });
  T([[-37, 22, 11], [-22, 42, 15]], [[-0.002, 1.456, 0.104], [0.020, 1.404, 0.104], [0.043, 1.357, 0.095], [0.076, 1.314, 0.072]], 3, { wide: 14, part: 8, tone: 0.6, uneven: 0.16, tiles: [0, 5, 1] });
  T([[-27, 22, 14], [-9, 42, 19]], [[0.019, 1.458, 0.107], [0.042, 1.408, 0.101], [0.065, 1.356, 0.085], [0.098, 1.302, 0.055]], 3, { wide: 15, part: 9, tone: 0.8, uneven: 0.18, tiles: [0, 1, 5] });
  tress([[-12, 22, 17], [10, 42, 24]], [[0.046, 1.456, 0.102], [0.070, 1.406, 0.090], [0.093, 1.352, 0.070], [0.109, 1.296, 0.058], [0.121, 1.226, 0.072]], { wide: 14, tone: 0.55, taper: [0.45, 1], tiles: [2, 0, 1] });
  tress([[8, 22, 18], [30, 42, 26], [48, 62, 28]], [[0.097, 1.394, 0.054], [0.111, 1.336, 0.046], [0.124, 1.270, 0.060], [0.134, 1.190, 0.090], [0.150, 1.075, 0.096]], { tone: 0.75 });
  tress([[34, 24, 18], [56, 46, 25], [70, 66, 27]], [[0.110, 1.386, 0.024], [0.121, 1.330, 0.022], [0.135, 1.272, 0.036], [0.148, 1.200, 0.066], [0.163, 1.090, 0.070]], { wide: 14, tone: 0.5 });
  tress([[52, 24, 15], [74, 46, 21], [86, 66, 23]], [[0.112, 1.384, -0.004], [0.121, 1.326, -0.034], [0.134, 1.250, -0.092], [0.142, 1.150, -0.116], [0.140, 1.030, -0.112]], { wide: 17, tone: 0.65 });
  // her right: straight down past the cheek and over the shoulder
  long([[-46, 22, 9], [-54, 44, 13], [-62, 64, 14]], [[-0.088, 1.390, 0.044], [-0.096, 1.336, 0.046], [-0.102, 1.268, 0.070], [-0.101, 1.190, 0.100], [-0.110, 1.110, 0.112]], { w: 19, tile: 5, tone: 0.4, depth: 0.45, batch: S.under });
  T([[-41, 24, 13], [-46, 46, 17]], [[-0.076, 1.430, 0.074], [-0.080, 1.382, 0.068], [-0.076, 1.334, 0.064], [-0.090, 1.280, 0.068]], 2, { wide: 9, part: 5, tone: 0.75, tiles: [2, 0] });
  tress([[-46, 22, 13], [-54, 44, 19], [-62, 64, 21]], [[-0.092, 1.392, 0.050], [-0.099, 1.338, 0.053], [-0.105, 1.268, 0.077], [-0.104, 1.190, 0.109], [-0.116, 1.092, 0.121]], { wide: 14, tone: 0.6 });
  tress([[-60, 24, 14], [-68, 46, 21], [-78, 68, 23]], [[-0.106, 1.380, 0.022], [-0.114, 1.326, 0.038], [-0.120, 1.270, 0.070], [-0.122, 1.196, 0.097], [-0.131, 1.092, 0.100]], { wide: 14, tone: 0.72 });
  tress([[-72, 24, 15], [-82, 46, 21], [-90, 66, 23]], [[-0.112, 1.384, -0.006], [-0.121, 1.326, -0.036], [-0.134, 1.250, -0.094], [-0.142, 1.150, -0.118], [-0.140, 1.028, -0.114]], { wide: 17, tone: 0.5 });

  // single hairs loose beside the long ones; laid over the sweep they read as scratches
  const H = (pts, o) => S.hair(pts, { cut, kind: 'long', w: 0.6, root: 0.8, taper: [0.7, 1], tip: 0.35, ...o });
  for (let i = 0; i < 7; i++) { const th = S.j(70, 290), sd = Math.sin(th * RAD), y1 = S.j(1.02, 1.24), k = S.j(1.0, 1.05); H([body.over(th, 88, 20), [sd * 0.120 * k, 1.32, -0.150 + 0.09 * (1 - Math.abs(Math.cos(th * RAD)))], [sd * 0.142 * k, mix(1.32, y1, 0.6), -0.178 + 0.10 * (1 - Math.abs(Math.cos(th * RAD)))], [sd * 0.150 * k, y1, -0.186 + 0.10 * (1 - Math.abs(Math.cos(th * RAD)))]], { w: 0.7, free: 0.5 }); }
  // two slim locks a side leave the mass below the shoulder and hang free in a bow
  for (const s of [-1, 1]) for (const [x, out, y1, z, w, tone] of [[0.112, 0.034, 1.10, -0.012, 3.6, 0.8], [0.116, 0.052, 0.99, -0.050, 4.4, 0.5]]) {
    S.lock([[s * 0.094, 1.43, z], [s * x, 1.37, z], [s * (x + 0.004), 1.29, z - 0.006], [s * (x + out * 0.62), 1.29 - (1.29 - y1) * 0.45, z - 0.014], [s * (x + out), 1.29 - (1.29 - y1) * 0.8, z - 0.018], [s * (x + out * 0.72), y1, z - 0.016]],
      { cut, kind: 'long', w, tile: any(S, [2, 3]), tone, depth: 1, root: 0.3, step: 0.012, free: 0.85, dense: 0.15, ...WHOLE, taper: [0.45, 1] });
  }
  return S;
}

/** Saya: a loose short black cut with stray points, one bold curl, a plait before her right ear. */
function saya() {
  const body = new Body('saya', { lid: 'saya_hat', wear: ['saya_coat', 'saya_blouse', 'saya_collar', 'saya_lining'] });
  const S = new Style(body, castWeights, 7002);
  // the hat comes and goes: over the forehead and behind the crown the hair stays low where its band sits
  const band = (th, ph, lift) => { const a = Math.abs(((th + 180) % 360) - 180), low = 1 - smooth(48, 80, a) + smooth(105, 125, a); return mix(lift, Math.min(lift, 12 + lift * 0.12), clamp(low) * smooth(20, 36, ph) * (1 - smooth(46, 60, ph))); };
  const L = (way, ends, o) => sweep(S, way.map(([th, ph, lift]) => [th, ph, band(th, ph, lift)]), ends, o);
  S.cap((th) => { const a = Math.abs(((th + 180) % 360) - 180); return mix(58, 106, smooth(15, 90, a)) + 26 * smooth(110, 160, a); }, 4, { batch: S.under });
  // round over the ears, then in toward the neck; every third end flicks out
  const fall = (th, w, lift, hem, r, o = {}) => {
    const u = ((th % 360) + 360) % 360, up = (lift - 16) / 1000;
    L([[u > 180 ? th + 14 : th - 14, 9, 10], [th, 36, lift], [th, 60, lift + 3], [th, 83, lift + 4]], [at(th, 1.372, 0.120 + up), at(th, 1.338, 0.117 + up), at(th + (o.turn ?? 0) * 0.5, mix(1.338, hem, 0.55), mix(0.112, r, 0.45) + up * 0.6), at(th + (o.turn ?? 0), hem, r)],
      { kind: 'short', w, taper: [0.55, 1], cloth: 5, free: 0.7, wave: [S.j(0.5, 2.5), S.j(0.6, 1), S.R()], ...o });
  };
  for (let i = 0; i < 12; i++) { const th = mix(66, 294, i / 11); fall(th, 22, 10, S.j(1.306, 1.318), 0.076, { depth: 0.15, tone: S.j(0.25, 0.5), cols: 3, batch: S.under, tile: 4, free: 0.3 }); }
  for (let i = 0; i < 12; i++) { const th = mix(68, 292, i / 11) + S.j(-3, 3); fall(th, S.j(17, 21), 17, S.j(1.296, 1.314), S.j(0.074, 0.084), { depth: 0.6, tone: i % 2 ? S.j(0.2, 0.4) : S.j(0.45, 0.7), tile: any(S, [0, 1, 3]), ...WHOLE, turn: S.j(-9, 9) }); }
  for (let i = 0; i < 12; i++) { const th = mix(74, 286, i / 11) + S.j(-7, 7), out = i % 3 === 1; fall(th, out ? S.j(12, 15) : S.j(16, 21), 22, out ? S.j(1.292, 1.318) : [1.288, 1.313, 1.299][i % 3] + S.j(-0.005, 0.005), out ? S.j(0.112, 0.128) : S.j(0.072, 0.084), { tone: i % 2 ? S.j(0.75, 1) : S.j(0.4, 0.65), tile: [0, 2, 3][i % 3], ...WHOLE, taper: [0.64, 1], dense: 0.3, turn: S.j(-12, 12) }); }

  // fringe: seven bold locks swept to her left, each closing to one long point, uneven lengths; a dark layer between them
  // ends above the brows
  for (const [th, x, y, z] of [[-62, -0.064, 1.404, 0.056], [-45, -0.050, 1.428, 0.073], [-27, -0.033, 1.442, 0.085], [-9, -0.012, 1.432, 0.094], [9, 0.010, 1.436, 0.094], [27, 0.035, 1.440, 0.086], [46, 0.055, 1.424, 0.070]]) {
    L([[th - 8, 9, 8], [th - 5, 34, 7], [th, 56, 11], [th + 3, 70, 11]], [[x, y, z]], { w: 15, tile: 2, v: [0, 0.6], depth: 0.6, tone: S.j(0.4, 0.55), taper: [0.40, 1], tip: 0.02, batch: S.under });
  }
  const T = (way, ends, n, o) => S.tuft([...way.map(([th, ph, lift]) => body.over(th, ph, band(th, ph, lift))), ...ends], n, { kind: 'head', gap: 4, step: 0.0125, free: 0.25, taper: [0.45, 1], ...o });
  // pointed strands from the crown, nearly straight, in six loose tufts of two or three: [x, y of the point (m), half width
  // (mm), tone, lean: how many degrees nearer to her right its root lies]. The short ones end over the irises, the long ones
  // between the eyes and beside them; between the tufts the forehead shows
  const F = (x, y, w, tone, lean, { tile = 2, lift = 22, ...o } = {}) => {
    const a = Math.asin(clamp(x / 0.086, -0.96, 0.96)) / RAD, z = 0.100 * Math.sqrt(1 - Math.min((x / 0.087) ** 2, 0.9));
    L([[a * 0.7 - lean * 0.9, 9, 12], [a * 0.84 - lean, 34, 13], [a * 0.94 - lean * 0.62, 54, lift], [a - lean * 0.24, 69, lift - 1]], [[x, y, z]], { w, tile, tone, v: [0, 0.72], cols: 4, taper: [0.34, 1], tip: 0.03, dense: 0.2, free: 0.3, ...o });
  };
  for (const [x, y, w, tone, lean] of [[-0.060, 1.376, 11, 0.50, -6], [-0.039, 1.413, 10, 0.72, 0], [-0.018, 1.400, 11, 0.56, 15], [0.025, 1.411, 11, 0.55, 10], [0.042, 1.410, 11, 0.76, 2], [0.063, 1.368, 11, 0.52, -4]]) F(x, y, w, tone, lean, { lift: 19, depth: 0.85 });
  for (const [x, y, w, tone, lean] of [[-0.072, 1.350, 12, 0.72, -8], [-0.051, 1.390, 12, 0.60, -3], [-0.006, 1.376, 13, 0.80, 17], [0.012, 1.388, 12, 0.62, 13], [0.054, 1.386, 12.5, 0.66, -2], [0.072, 1.347, 12, 0.78, -6]]) F(x, y, w, tone, lean);
  for (const [x, y, lean] of [[-0.031, 1.398, 24], [0.029, 1.394, -6]]) F(x, y, 3, 0.9, lean, { tile: 7, lift: 25, cols: 2, taper: [0.3, 1] });   // two thin ones cross the gaps
  for (const s of [-1, 1]) {
    T([[s * 64, 9, 12], [s * 68, 38, 18], [s * 73, 61, 22], [s * 75, 83, 19]], [[s * 0.084, 1.362, 0.038], [s * 0.078, 1.330, 0.053], [s * 0.066, 1.309, 0.066]], 2, { wide: 13, part: 5, tone: 0.7, tiles: [2, 3], v: [0, 0.62], tip: 0.05, taper: [0.6, 1] });
    T([[s * 80, 9, 12], [s * 84, 40, 19], [s * 88, 64, 23], [s * 89, 87, 21]], [[s * 0.099, 1.348, 0.020], [s * 0.096, 1.308, 0.030], [s * 0.082, 1.280, 0.048]], 2, { kind: 'short', wide: 15, part: 7, tone: 0.52, depth: 0.85, free: 0.5, tiles: [2, 3], v: [0, 0.62], tip: 0.05, taper: [0.6, 1] });
  }
  // the plait and its loose end below the band
  S.plait([[-0.092, 1.402, 0.038], [-0.102, 1.370, 0.050], [-0.106, 1.340, 0.063], [-0.104, 1.312, 0.079], [-0.103, 1.298, 0.085]], { kind: 'short', w: 12.5, turns: 2.7, rows: 34, tone: 0.6, end: 0.70, cloth: 4 });
  S.band([-0.103, 1.301, 0.084], [0.01, -1, 0.35], 8.6, 5.4, { kind: 'short' });
  for (const [w, tone, dep, ...way] of [[10, 0.5, 0.75, [-0.108, 1.262, 0.096], [-0.120, 1.240, 0.098], [-0.119, 1.222, 0.094]], [9, 0.8, 1, [-0.099, 1.266, 0.100], [-0.095, 1.240, 0.105], [-0.104, 1.218, 0.104]], [6, 0.65, 1, [-0.114, 1.268, 0.094], [-0.128, 1.254, 0.094], [-0.136, 1.250, 0.090]]]) {
    S.lock([[-0.103, 1.306, 0.083], [-0.103, 1.286, 0.091], ...way], { kind: 'short', w, tile: any(S, [2, 3]), root: 0.7, tone, depth: dep, free: 0.7, twist: 0.2, step: 0.010, dense: 0.2, ...WHOLE, taper: [0.50, 1] });
  }
  // the curl: one bold crescent
  S.horn([[-0.004, 1.498, -0.006], [0.004, 1.520, -0.002], [0.003, 1.541, 0.006], [-0.014, 1.558, 0.014], [-0.040, 1.560, 0.022], [-0.063, 1.545, 0.028], [-0.078, 1.520, 0.031]], { w: 6.4, tone: 0.7 });

  const H = (way, ends, o) => S.hair([...way.map(([th, ph, lift]) => body.over(th, ph, band(th, ph, lift))), ...ends], { kind: 'short', ...o });
  for (let i = 0; i < 4; i++) { const th = S.j(80, 280), r = S.j(0.104, 0.130); H([[th, 84, 19]], [at(th, 1.345, 0.122), at(th + S.j(-6, 6), S.j(1.272, 1.310), r)], { w: 0.55, root: 0.8, taper: [0.7, 1], tip: 0.35 }); }
  return S;
}

/** Short strands laid across the whorl, where every lock begins and the dark cap would look out between them. */
function whorl(S, lift) {
  for (const [a, w, tone] of [[24, 9, 0.45], [82, 8, 0.7], [-34, 7.5, 0.6]]) {
    S.lock([S.body.over(a, 19, lift - 2), S.body.over(a, 8, lift), S.body.over(a + 176, 6, lift + 0.6), S.body.over(a + 192, 21, lift - 2)], { kind: 'head', w, tone, tile: 2, root: 0.2, tip: 0.15, taper: [0.35, 1], step: 0.007, depth: 0.85, dull: true });
  }
}

/** The sides and the back of a bob in three layers: out over the ears, round, then in to the neck. hem(th): how low.
 *  Every lock keeps its width down to the last fifth and closes to one tip: a hem of many split points is a saw. */
function roundCut(S, cut, hem) {
  const fall = (th, w, lift, low, r, o = {}) => {
    const up = (lift - 16) / 1000, u = ((th + 180) % 360 + 360) % 360 - 180;
    sweep(S, [[u < 0 ? th + 16 : th - 16, 9, 13], [th, 36, lift], [th, 60, lift + 4], [th, 82, lift + 4]], [at(th, 1.374, 0.117 + up), at(th, 1.342, 0.110 + up * 0.9), at(th + (o.turn ?? 0) * 0.5, mix(1.342, low, 0.55), mix(0.106, r, 0.45) + up * 0.7), at(th + (o.turn ?? 0), low, r + up * 0.4)],
      { cut, kind: 'short', w, taper: [0.55, 1], cloth: 5, free: 0.45, wave: [S.j(0.5, 2), S.j(0.6, 1), S.R()], ...o });
  };
  for (let i = 0; i < 12; i++) { const th = mix(64, 296, i / 11); fall(th, 23, 11, hem(th) + S.j(-0.004, 0.005) + 0.012 * smooth(70, 100, Math.abs(th - 180)), 0.066, { depth: 0.15, tone: S.j(0.25, 0.5), cols: 3, batch: S.under, tile: 4, free: 0.2, v: [0, 0.60], taper: [0.76, 1], tip: 0.10 }); }   // down to the collar, or the nape shows between the points of the hem
  for (let i = 0; i < 12; i++) { const th = mix(66, 294, i / 11) + S.j(-3, 3); fall(th, S.j(17, 21), 17, hem(th) + S.j(-0.010, 0.010), S.j(0.070, 0.078), { depth: 0.6, tone: i % 2 ? S.j(0.2, 0.4) : S.j(0.45, 0.7), tile: any(S, [0, 1, 3]), ...WHOLE, taper: [0.80, 1], tip: 0.06, turn: S.j(-9, 9) }); }
  // on top locks of unequal width, wide beside narrow, some of them starting below the crown; in runs of a few that lean
  // the same way. Even ones side by side read as the ribs of a pumpkin
  const W = [19, 10, 15, 23, 9, 17, 12, 21, 8, 16, 24, 11, 18, 9, 20], run = W.map((w, i) => w + (W[i - 1] ?? 0)), all = run.reduce((a, b) => a + b) - W[0];
  let gone = 0, way = 1, tone = 0.7;
  for (let i = 0; i < W.length; i++) {
    if (i) gone += run[i];
    if (S.R() < 0.4) way = -way;
    tone = clamp(tone + S.j(-0.24, 0.24), 0.45, 0.95);
    const th = mix(74, 286, gone / all) + S.j(-2, 2), slim = W[i] < 13, w = W[i] * S.j(0.94, 1.06);
    fall(th, w, slim ? 24 : 21.5, hem(th) + (slim ? S.j(0.002, 0.024) : S.j(-0.012, 0.012)), slim && Math.abs(th - 180) < 75 ? S.j(0.084, 0.096) : S.j(0.070, 0.082),
      { tone: slim ? clamp(tone + 0.12) : tone, tile: slim ? 2 : any(S, [0, 3, 1]), ...WHOLE, taper: [slim ? 0.64 : 0.78, 1], tip: 0.05, dense: 0.3, turn: way * S.j(5, 15), lean: 0.6, arc: 0.30, cols: slim ? 3 : 4 });
  }
}

/**
 * Mother and the innkeeper: a soft round bob. The locks come forward from the crown, part over her right brow and fall to
 * both sides in a few broad crescents: a short one between the brows, the sweep past the outer corner of her left eye, long
 * ones before the ears that turn in at the jaw. The examiner under her hat and the clerk wear it with the sweep down to the
 * eye (deep), the clerk's a little longer (hem, m).
 */
function bob(rig, wear, { hat = '', seed = 7003, deep = false, hem = 1.312 } = {}) {
  const body = new Body(rig, { wear, hat });
  const S = new Style(body, castWeights, seed), cut = hat ? (p) => phOf(p) < 24 : undefined;
  S.cap((th) => { const a = Math.abs(((th + 180) % 360) - 180); return mix(56, 106, smooth(15, 90, a)) + 26 * smooth(110, 160, a); }, 10, { batch: S.under });   // a grown face carries its forehead higher (render/face_shape.gdshaderinc)
  roundCut(S, cut, (th) => hem + 0.010 * Math.max(0, -Math.cos(th * RAD)));   // longest beside the jaw, above the collar
  const low = ([x, y, z]) => [x, y + (hem - 1.312) * smooth(1.40, 1.33, y), z];   // the locks beside the jaw end with the hem
  const F = (th0, way, ends, o) => bang(S, th0, way, o.kind === 'short' ? ends.map(low) : ends, { cut, tile: any(S, [2, 3]), cols: 6, v: [0, o.kind === 'short' ? 0.60 : 0.72], taper: [o.kind === 'short' ? 0.74 : 0.46, 1], tip: 0.05, swell: 0.12, dense: 0.2, ...o });   // beside the jaw full to the end, and whole
  // under them, as light as they are: no dark wedge in the parting
  for (const [th, x, y, z] of [[-70, -0.080, 1.408, 0.040], [-54, -0.069, 1.424, 0.060], [-38, -0.052, 1.444, 0.076], [-24, -0.034, 1.452, 0.087], [-10, -0.012, 1.448, 0.093], [6, 0.012, 1.444, 0.093], [22, 0.036, 1.436, 0.086], [38, 0.056, 1.424, 0.074], [54, 0.074, 1.406, 0.057], [70, 0.086, 1.388, 0.038]]) {
    F(th, [[th, 34, 14], [th, 48, 17], [th, 58, 15]], [[x, y, z]], { w: S.j(16, 18), depth: 0.6, tone: S.j(0.45, 0.6), tip: 0.05, cols: 4 });
  }
  for (const [s, x, w] of [[1, 0.094, 26], [-1, 0.094, 24]]) F(s * 72, [[s * 78, 44, 16], [s * 84, 66, 18], [s * 88, 88, 17]], [[s * x, 1.350, 0.014], [s * 0.084, 1.322, 0.026]], { w, tile: 5, depth: 0.45, tone: 0.42, batch: S.under, kind: 'short' });   // or the ear looks through
  // her left
  F(64, [[70, 38, 21], [80, 62, 26], [84, 84, 23]], [[0.102, 1.352, 0.018], [0.098, 1.328, 0.026], [0.084, 1.311, 0.040]], { kind: 'short', w: 15, tone: 0.45 });
  F(44, [[50, 34, 23], [62, 54, 28], [70, 74, 26]], [[0.099, 1.372, 0.034], [0.098, 1.342, 0.037], [0.086, 1.318, 0.050], [0.073, 1.309, 0.060]], { kind: 'short', w: 16.5, tone: 0.78 });
  F(20, [[26, 31, 24], [40, 50, 29], [54, 67, 28]], [[0.086, 1.398, 0.056], [0.092, 1.360, 0.047], [0.082, 1.328, 0.058]], { w: 17, tone: 0.5 });
  F(0, [[4, 30, 24], [18, 48, 30], [35, 63, 29]], [[0.067, 1.412, 0.079], [0.081, 1.380, 0.064], [0.082, 1.350, 0.060]], { w: 17, tone: 0.85 });
  F(-14, [[-12, 31, 24], [-3, 47, 30], [14, 61, 29]], deep ? [[0.041, 1.425, 0.092], [0.064, 1.399, 0.078], [0.076, 1.368, 0.066]] : [[0.036, 1.426, 0.096], [0.057, 1.402, 0.086], [0.070, 1.380, 0.073]], { w: 16, tone: 0.6 });
  // her right
  F(-76, [[-76, 38, 21], [-82, 62, 25], [-85, 84, 22]], [[-0.102, 1.352, 0.018], [-0.098, 1.326, 0.027], [-0.084, 1.309, 0.041]], { kind: 'short', w: 15, tone: 0.5 });
  F(-60, [[-62, 36, 22], [-68, 57, 26], [-73, 77, 24]], [[-0.097, 1.366, 0.036], [-0.095, 1.336, 0.041], [-0.082, 1.311, 0.055], [-0.069, 1.302, 0.065]], { kind: 'short', w: 15, tone: 0.82 });
  F(-42, [[-44, 33, 23], [-50, 51, 27], [-57, 67, 25]], [[-0.080, 1.402, 0.058], [-0.085, 1.364, 0.053], [-0.076, 1.334, 0.063]], { w: 15.5, tone: 0.58 });
  F(-28, [[-30, 31, 24], [-34, 47, 28], [-42, 61, 27]], [[-0.059, 1.424, 0.081], [-0.071, 1.398, 0.069], [-0.077, 1.374, 0.061]], { w: 14, tone: 0.9 });
  // the short one that falls between the brows
  F(-20, [[-22, 31, 26], [-22, 47, 32], [-14, 61, 31]], [[-0.011, 1.424, 0.105], [0.002, 1.402, 0.107], [0.017, 1.389, 0.103]], { w: 11, tone: 0.95, taper: [0.5, 1] });
  if (!hat) whorl(S, 15.5);
  return S;
}

/** Drawn back over the ears into a low knot. The old witch, under her hat: parted in the middle, two long thin strands let go.
 *  Bare: parted on her right, a soft sweep over the brow and wavy locks before the ears. */
function bun(hat) {
  const body = hat ? new Body('exam_witch', { wear: ['exam_blouse', 'exam_collar', 'exam_coat', 'exam_edge'], hat: 'exam_hat' }) : new Body('innkeeper', { wear: ['innkeeper_blouse', 'innkeeper_collar'] });
  const S = new Style(body, castWeights, hat ? 7007 : 7014), cut = hat ? (p) => phOf(p) < 24 : undefined, F = (way, ends, o) => sweep(S, way, ends, { cut, ...o });
  const part = hat ? 0 : -16, top = hat ? 23 : 7, rows = hat ? 11 : 13;
  const B = (th0, way, ends, o) => bang(S, th0, way, ends, { cut, tile: any(S, [2, 3]), cols: 6, v: [0, 0.68], taper: [o.kind === 'short' ? 0.66 : 0.46, 1], tip: 0.05, swell: 0.12, dense: 0.2, ...o });
  S.cap((th) => { const a = Math.abs(((th + 180) % 360) - 180); return mix(46, 84, smooth(6, 70, a)) + 38 * smooth(100, 150, a); }, 8, { batch: S.under });
  const K = [0, 1.343, -0.110], R = 0.032, back = norm([0, -0.35, -1]), e1 = [1, 0, 0], e2 = cross(back, e1);
  for (const s of [-1, 1]) {
    for (let i = 0; i < rows; i++) {   // from the brow up to the crown
      const k = i / (rows - 1), j = S.j(-2, 2);
      F([[part * (1 - k * 0.6) + s * 2, mix(46, top, k), mix(8, 11, k)], [s * mix(26, 64, k), mix(58, top + 15, k) + j, mix(13, 16, k)], [s * mix(66, 128, k), mix(75, 60, k) + j, mix(14, 16, k)], [s * mix(116, 172, k), mix(95, 86, k) + j, 12]], [[s * mix(0.030, 0.005, k), mix(1.348, 1.374, k), -0.094]],
        { w: S.j(11, 15), tile: any(S, [0, 4, 5]), tone: S.j(0.4, 0.9), depth: i % 2 ? 0.7 : 1, v: [0, 0.75], gap: 9 + 3.5 * (i % 2), root: 0.2 });
    }
    // the curtain: from the parting down over the temple and the top of the ear
    for (const [h, w, tone, tile, depth] of [[4, 14, 0.42, 5, 0.6], [-5, 14, 0.82, 4, 1], [10, 11, 0.62, 2, 0.8]]) {
      F([[part + s * 1.5, 43, 9], [part * 0.5 + s * 22, 59 + h * 0.5, 14], [s * 58, 81 + h, 17], [s * 90, 98 + h, 15], [s * 128, 103 + h * 0.4, 12]], [[s * 0.030, 1.345, -0.093]], { w, tile, tone, depth, v: [0, 0.75], gap: 3, root: 0.2 });
    }
    F([[180 - s * 26, top - 1, 11], [180 - s * 20, 52, 13], [180 - s * 9, 82, 12]], [[s * 0.004, 1.372, -0.096]], { w: 16, tile: 5, tone: 0.5, v: [0, 0.75], gap: 3, depth: 0.8 });
    // the short hair at the nape, drawn up
    for (const [d, w] of [[128, 12], [148, 12], [168, 12]]) F([[s * d, 126, 2], [s * (d + 6), 112, 7], [s * mix(d, 180, 0.5), 100, 10]], [], { w, tile: 1, tone: S.j(0.3, 0.6), depth: 0.4, root: 0.9, v: [0.93, 0.3], batch: S.under });
    if (hat) {   // two long thin locks let go, one crescent from the parting past the brow
      B(s * 6, [[s * 16, 40, 18], [s * 32, 56, 22], [s * 46, 70, 22]], [[s * 0.078, 1.388, 0.064], [s * 0.086, 1.350, 0.056], [s * 0.078, 1.318, 0.064]], { w: 10, tone: s > 0 ? 0.9 : 0.6 });
      B(s * 5, [[s * 26, 46, 19], [s * 46, 66, 21]], [[s * 0.076, 1.380, 0.060], [s * 0.088, 1.330, 0.058], [s * 0.078, 1.270, 0.082], [s * 0.094, 1.215, 0.104], [s * 0.082, 1.180, 0.122]], { kind: 'long', w: 7.5, tone: 0.8, free: 0.8, taper: [0.5, 1] });
    }
  }
  if (!hat) {
    // soft waves let go on both sides: over the brow, past the cheek, before the ear to the jaw and out again
    for (const [th, x, y, z] of [[-52, -0.066, 1.426, 0.062], [-34, -0.046, 1.446, 0.080], [-16, -0.022, 1.452, 0.092], [2, 0.006, 1.446, 0.094], [20, 0.034, 1.436, 0.088], [38, 0.056, 1.422, 0.074], [54, 0.074, 1.404, 0.057]]) B(th, [[th, 40, 14], [th, 50, 16], [th, 58, 14]], [[x, y, z]], { w: 16, depth: 0.6, tone: S.j(0.45, 0.6), tip: 0.05 });
    B(-8, [[-4, 38, 19], [10, 52, 24], [28, 65, 24]], [[0.059, 1.412, 0.082], [0.077, 1.384, 0.066], [0.081, 1.356, 0.060]], { w: 15, tone: 0.85 });
    B(12, [[20, 36, 20], [36, 53, 25], [52, 69, 24]], [[0.086, 1.390, 0.054], [0.092, 1.352, 0.046], [0.080, 1.318, 0.060], [0.088, 1.294, 0.066]], { kind: 'short', w: 14, tone: 0.5 });
    B(34, [[44, 38, 19], [62, 58, 23], [74, 78, 21]], [[0.100, 1.368, 0.028], [0.099, 1.340, 0.031], [0.087, 1.316, 0.047], [0.090, 1.302, 0.051]], { kind: 'short', w: 14, tone: 0.72, tip: 0.10 });
    B(-26, [[-30, 38, 19], [-38, 53, 23], [-46, 67, 23]], [[-0.071, 1.408, 0.070], [-0.081, 1.376, 0.058], [-0.076, 1.346, 0.063]], { w: 14, tone: 0.6 });
    B(-40, [[-48, 38, 19], [-60, 57, 23], [-70, 76, 22]], [[-0.096, 1.370, 0.036], [-0.095, 1.338, 0.040], [-0.081, 1.314, 0.055], [-0.084, 1.300, 0.059]], { kind: 'short', w: 14.5, tone: 0.85, tip: 0.10 });
    B(-14, [[-16, 38, 21], [-16, 52, 27], [-9, 64, 27]], [[-0.004, 1.418, 0.104], [0.008, 1.399, 0.104]], { w: 9, tone: 0.95, taper: [0.5, 1] });
  }
  // the knot: strands wound round it into its middle
  for (let i = 0; i < 13; i++) {
    const from = i / 13 * 360, r = R * S.j(0.95, 1.08), pts = [];
    for (let q = 0; q <= 5; q++) { const t = q / 5, pol = mix(112, 3, t) * RAD, az = (from + t * 170) * RAD; pts.push(add(K, add(mul(back, r * Math.cos(pol)), add(mul(e1, r * Math.sin(pol) * Math.cos(az) * 1.12), mul(e2, r * Math.sin(pol) * Math.sin(az)))))); }
    S.lock(pts, { kind: 'head', w: 10.5, tile: any(S, [4, 5]), tone: S.j(0.35, 0.9), depth: S.j(0.6, 1), hub: K, gap: 0, step: 0.009, arc: 0.12, taper: [0.7, 1], tip: 0.5, root: 0.8, v: [0.05, 0.6] });
  }
  return S;
}

/** How far an older man's forehead stands off the skull (mm; render/face_shape.gdshaderinc, "grow"): roots that show start on it. */
const skin = (ph) => 8.2 * Math.exp(-(((ph - 59.5) / (ph < 59.5 ? 15 : 11)) ** 2));

/**
 * Men's short cuts. The base every one of them has: the sides run in front of the ear, stop over it and go down behind
 * it, close on the skull into the neck. What the top does is each cut's own. whorl: [th, ph]; grey: the temples alone
 * take the second colour.
 */
function man(seed, whorl = [150, 15], grey = false) {
  const body = new Body('elaina_father', { wear: ['father_collar', 'father_coat', 'father_blouse'] });
  const S = new Style(body, castWeights, seed), dark = grey ? S.locks : S.under, temple = grey ? S.under : S.locks, away = (th) => Math.abs(((th % 360) + 540) % 360 - 180);   // degrees from the nose
  const L = (way, o) => sweep(S, way, [], { step: o.batch === dark && !grey ? 0.016 : 0.0125, cols: o.batch === dark && !grey ? 4 : 5, taper: [0.62, 1], tip: 0.72, gap: 1.2, free: 0.12, ...o });
  // where the hair ends: over the ear, straight down behind it, square at the nape
  const hem = (th) => { const a = away(th); return a < 113 ? 88 : mix(112, 150, smooth(108, 138, a)); };
  // the cap stays behind the hairline: the locks draw the edge
  S.cap((th) => { const a = away(th); return a < 88 ? 44 + 26 * smooth(36, 62, a) + 16 * smooth(62, 78, a) : a < 113 ? 85 : hem(th) - 9; }, 3, { batch: dark });
  // the nape and the back: three rows, each longer one closer to the skull. The nape is a close barbed edge; the two rows
  // over it end in points at heights of their own and lean the way the hair turns round the whorl, or the head is an acorn
  const P = { ...WHOLE, v: [0, 0.66], taper: [0.52, 1], cols: 5, tip: 0.04 };
  for (let i = 0; i < 9; i++) {
    const th = mix(118, 242, i / 8) + S.j(-3, 3), e = hem(th) + S.j(-4, 3);
    L([[th, e - 48, 4], [th, e - 24, 4], [180 + (th - 180) * 0.95, e, 0.6]], { w: 12 * S.j(0.9, 1.15), tile: any(S, [4, 5]), tone: S.j(0.3, 0.5), depth: 0.55, batch: dark });
  }
  for (let i = 0; i < 11; i++) {
    const th = mix(84, 276, i / 10) + S.j(-3, 3), a = away(th), e = a < 113 ? hem(th) + S.j(-3, 6) : Math.min(hem(th) - 6, [126, 114, 134, 121, 129, 111, 136, 118, 131, 115, 124][i]), w = [14, 18, 12, 17, 21, 11, 16, 20, 13, 18, 14][i];
    L([[th - 6, 50, 10], [th - 2, mix(50, e, 0.5), 14], [th + 1, mix(50, e, 0.8), 12], [th + 5, e, 7]], { ...P, w, tile: any(S, [1, 5, 0]), tone: S.j(0.3, 0.65), depth: 0.75, batch: i % 2 ? dark : S.locks });
  }
  for (let i = 0; i < 11; i++) {
    const th = mix(76, 284, i / 10) + S.j(-3, 3), a = away(th), e = a < 113 ? hem(th) + S.j(-4, 4) : [90, 98, 84, 104, 92, 108, 87, 101, 94, 82, 90][i], from = (whorl[0] + (((th - whorl[0]) % 360 + 540) % 360 - 180) * 0.45), w = [18, 14, 21, 12, 23, 15, 19, 13, 22, 16, 18][i];
    L([[from, whorl[1], 7], [mix(from, th, 0.7), 34, 21], [th, mix(34, e, 0.5), 22], [th + 3, mix(34, e, 0.8), 18], [th + 8, e, a < 113 ? 11 : 14]], { ...P, w, tile: any(S, [1, 0, 5]), tone: 0.35 + 0.5 * ((i * 5) % 3) / 2, depth: 0.95 });
  }
  // the sides: from the parting or the top down in front of the ear, a barbed edge along the temple
  for (const s of [-1, 1]) {
    L([[s * (grey ? 58 : 50), grey ? 54 : 36, 9], [s * 64, 66, 8], [s * 72, 86, 5], [s * 78, 106, 1]], { ...WHOLE, w: 10.5, tone: 0.5, depth: 0.8, tile: 3, taper: [0.5, 1], tip: 0.06, root: 0.12, batch: temple });
    L([[s * 60, grey ? 48 : 32, 16], [s * 76, 58, 21], [s * 86, 78, 17], [s * 92, 93, 7]], { w: 15, tone: 0.6, depth: 0.85, tile: 5, batch: temple });
    L([[s * 74, 28, 18], [s * 96, 54, 25], [s * 106, 76, 20], [s * 110, 92, 8]], { w: 16.5, tone: 0.4, depth: 0.9, tile: 1 });
    for (const [a, h, d, l] of [[66, 70, 7, 16], [70, 80, 5, 16], [73, 89, 3, 15]]) L([[s * a, h - 8, 5], [s * (a - d * 0.4), h + l * 0.35, 4], [s * (a - d), h + l * S.j(0.85, 1.1), 0.8]], { w: 5, cols: 3, tile: 7, tone: S.j(0.4, 0.65), depth: 0.85, root: 0.06, rise: 0.5, batch: temple });
  }
  // single hairs that stand off the crown, none along the parting; his model has no part of its own for them
  const H = (way, o) => S.hair(way.map((w) => body.over(...w)), { kind: 'head', gap: 1.5, w: 0.9, free: 0.5, taper: [0.3, 1], tip: 0.1, batch: S.locks, ...o });
  for (let i = 0; i < 4; i++) { const th = mix(80, 280, (i + S.R()) / 4), d = S.j(-26, 26); H([[th + d, 16, 18], [th + d * 0.4, 34, 25], [th, 52, S.j(24, 28)], [th - d * 0.4, 66, S.j(24, 30)]]); }
  // short roots along the hairline, which leave the skin at its edge and go the way the top does
  const roots = (turn, line, n = 20) => {
    for (let i = 0; i < n; i++) {
      const th = mix(56, -56, i / (n - 1)) + S.j(-2, 2), e = line(th) + S.j(-2, 1.5);
      L([[th + turn * 0.1, e, 0.8], [th, e - 8, 7], [th - turn * 0.3, e - 18, 14]], { w: S.j(6, 9), cols: 3, tile: any(S, [2, 3, 7]), tone: S.j(0.3, 0.5), depth: 0.45, root: 0.75, v: [0.9, 0.15], dull: true });
    }
  };
  // slim points that leave the outline of a cut parted on his left; they begin inside the hair and come out between the
  // locks: over the far side, the crown's back, the near side
  const flicks = (up) => {
    for (const [way, tone] of [
      [[[-97, 38, 18], [-93, 54, 25], [-91, 69, 28], [-93, 81, 33]], 0.8], [[[-77, 36, 23], [-74, 52, 30], [-73, 67, 32], [-76, 79, 36]], 0.45],
      [[[-57, 36, 30], [-56, 53, 35], [-56, 67, 35], [-60, 78, 39]], 0.85], [[[-146, 24, 15], [-136, 40, 23], [-131, 56, 27], [-130, 67, 32]], 0.6],
      [[[152, 26, 13], [166, 42, 20], [173, 57, 24], [176, 67, 29]], 0.75], [[[80, 32, 17], [94, 48, 23], [102, 62, 24], [108, 73, 28]], 0.5],
    ]) L(way.map(([a, b, c], i) => [a + S.j(-3, 3), b + S.j(-2, 2), c + up + (i > 2 ? S.j(-2, 3) : 0)]), { w: S.j(4.5, 6), cols: 3, tile: any(S, [7, 2]), tone, depth: 0.9, root: 0.06, rise: 0.7, taper: [0.5, 1], free: 0.3 });
  };
  return { S, L, H, roots, dark, flicks };
}

/**
 * Parted on his left: broad crescents leave the parting one behind the other, rise, fall over the brow and sweep on to the
 * other side, each closing to one point; the one at the hairline on top. On the near side the same, over the temple into
 * the sideburn, so the skin ends where the parting begins.
 * low: how much farther the fringe comes down, full: how much higher the crown stands (mm).
 */
function parted(seed, low, full, grey = false) {
  const { S, L, H, roots, dark, flicks } = man(seed, [62, 17], grey);
  const D = low, U = full;
  const M = (way, w, tone, o = {}) => L(way.map(([a, b, c], i) => [a + S.j(-1.5, 1.5), b, i && i < way.length - 1 ? c + U : c]), { ...WHOLE, v: [0, 0.68], taper: [0.48, 1], w, tone, tile: any(S, [1, 5, 0]), cols: 6, swell: 0.14, depth: 1, dense: 0.2, ...o });
  roots(24, (th) => 56 + 5 * smooth(20, 50, Math.abs(th - 36)), 16);
  // a dark layer closes them from below
  for (const [a, b, c, y] of [[36, 16, 6, 62], [38, -4, -16, 68], [46, -28, -46, 76]]) L([[mix(a, b, 0.45), 37, 9], [mix(a, b, 0.75), 36, 15], [b, 47, 17], [c, y + D - 5, 10]], { w: 20, tile: 5, v: [0, 0.65], taper: [0.55, 1], tip: 0.05, tone: 0.3, depth: 0.4, root: 0.15, batch: dark });
  M([[118, 15, 9], [-128, 20, 25], [-104, 46, 23], [-98, 70, 15], [-97, 89, 6]], 19, 0.45);
  M([[88, 14, 9], [-92, 14, 28], [-84, 40, 27], [-80, 66, 20], [-82, 94 + D * 0.4, 8]], 18, 0.85);
  M([[68, 17, 9], [-34, 13, 31], [-60, 38, 31], [-66, 64, 24], [-68, 92 + D, 11]], 18, 0.38);
  M([[56, 21, 9], [6, 18, 32], [-34, 35, 34], [-48, 60, 27], [-54, 87 + D, 13]], 18, 0.88);
  M([[50, 30, 9], [18, 23, 31], [-10, 35, 35], [-29, 57, 29], [-39, 82 + D, 14]], 18, 0.42);
  M([[45, 40, 8], [28, 28, 28], [7, 37, 33], [-11, 56, 28], [-23, 77 + D, 14]], 17, 0.90);
  M([[40, 50, 7], [31, 38, 22], [16, 42, 28], [2, 57, 24], [-9, 73 + D, 13]], 15, 0.5);
  M([[37, 58, skin(58) + 0.6], [31, 48, 19], [21, 48, 24], [11, 58, 21], [3, 69 + D * 0.8, 13]], 11.5, 0.75, { root: 0.2 });
  // along the bottom of the parting, as light as its two sides: the dark cap looked out between their roots like a crack
  L([[38, 57, skin(57) + 0.4], [41, 46, 9], [48, 35, 11], [58, 24, 12], [84, 15, 11]], { w: 17, cols: 4, tile: 4, tone: 0.55, depth: 0.85, root: 0.45, rise: 0.1, taper: [0.8, 1], tip: 0.6, lean: 0.7, dull: true });
  for (const [a, b, c, tone] of [[36, 42, 52, 0.6], [43, 52, 66, 0.75]]) L([[a, 58, skin(58) + 0.5], [a + 1, 47, 11], [b, 34, 13], [c, 22, 14], [c + 26, 15, 12]], { w: 14, cols: 4, tile: 5, tone, depth: 0.9, root: 0.2, rise: 0.1, taper: [0.7, 1], tip: 0.4, lean: 0.7, dull: true });
  // where the parting ends all the roots meet in a knot: strands rise from its floor and run over the whorl to the back
  for (const [way, w, tone] of [[[[48, 32, 11], [57, 22, 14], [76, 14, 21], [128, 11, 27], [176, 20, 27], [184, 34, 23]], 11, 0.62], [[[58, 30, 12], [68, 20, 17], [94, 14, 23], [138, 17, 26], [154, 31, 23]], 9, 0.8], [[[42, 30, 13], [44, 20, 18], [30, 9, 25], [-120, 6, 28], [-152, 20, 27]], 9, 0.5]]) L(way, { w, cols: 4, tile: 2, tone, depth: 0.95, root: 0.12, rise: 0.4, taper: [0.5, 1], tip: 0.05, step: 0.008, lean: 0.6, dull: true });
  // over the parting to the side
  M([[52, 26, 8], [74, 28, 20], [94, 50, 19], [104, 77, 11]], 16, 0.8);
  M([[44, 42, 8], [54, 36, 20], [72, 44, 22], [85, 62, 17], [91, 84, 8]], 14.5, 0.4);
  M([[39, 53, 8], [45, 46, 17], [57, 47, 20], [69, 61, 17], [76, 84, 8]], 12.5, 0.75, { root: 0.2 });
  for (const [a, b, y] of [[-10, -34, 72], [4, -16, 66], [-36, -62, 80]]) H([[36, 26, 26 + U], [a, 34, 36 + U], [b, y + D, 15]]);
  flicks(U - 6);
  return S;
}

/**
 * A young man's mop: it falls from the crown to every side, full over the ears; over the forehead broad crescents down to
 * the brow, swept a little to his right, one gap off the middle.
 */
function mop(seed) {
  const { S, L, H, dark, flicks } = man(seed, [150, 13]);
  const M = (way, w, tone, o = {}) => L(way.map(([a, b, c]) => [a + S.j(-1.5, 1.5), b, c]), { ...WHOLE, v: [0, 0.68], taper: [0.48, 1], w, tone, tile: any(S, [1, 5, 0]), cols: 6, swell: 0.14, depth: 1, dense: 0.2, ...o });
  for (const a of [-52, -30, -8, 14, 36, 56]) L([[a, 22, 10], [a, 40, 18], [a - 4, 60, 16], [a - 8, 78, 10]], { w: 19, tile: 5, v: [0, 0.65], taper: [0.55, 1], tip: 0.05, tone: 0.3, depth: 0.4, batch: dark });
  // the sides first, then the forehead from both sides to the gap: way = crown, top, over the forehead, tip
  M([[120, 10, 10], [98, 30, 25], [92, 56, 26], [94, 80, 20], [99, 100, 9]], 17, 0.5);
  M([[-140, 10, 10], [-100, 30, 25], [-92, 56, 26], [-94, 80, 20], [-99, 100, 9]], 17, 0.7);
  M([[80, 10, 10], [74, 30, 28], [72, 56, 29], [76, 80, 22], [82, 102, 12]], 17, 0.85);
  M([[-90, 10, 10], [-74, 30, 28], [-72, 56, 29], [-78, 80, 22], [-85, 102, 12]], 17, 0.4);
  M([[50, 10, 10], [56, 28, 30], [55, 52, 32], [58, 74, 26], [65, 95, 15]], 16.5, 0.4);
  M([[-60, 10, 10], [-54, 28, 30], [-54, 52, 32], [-61, 74, 26], [-69, 97, 15]], 17, 0.9);
  M([[30, 10, 10], [38, 27, 31], [38, 50, 34], [38, 71, 28], [44, 90, 18]], 15.5, 0.85);
  M([[-30, 10, 10], [-34, 27, 31], [-36, 50, 34], [-43, 72, 28], [-53, 93, 17]], 17, 0.42);
  M([[0, 10, 10], [-12, 26, 32], [-17, 49, 35], [-25, 70, 29], [-37, 90, 18]], 16.5, 0.88);
  M([[20, 10, 10], [20, 26, 32], [18, 48, 35], [13, 68, 30], [1, 86, 19]], 16.5, 0.45);
  M([[10, 10, 11], [6, 26, 33], [2, 48, 37], [-6, 68, 31], [-19, 87, 19]], 14, 0.7);
  M([[24, 11, 11], [30, 28, 32], [29, 50, 35], [26, 68, 29], [18, 83, 19]], 10, 0.95);
  for (const [a, b, y] of [[-10, -34, 84], [14, 0, 80], [44, 52, 88]]) H([[a, 20, 32], [a, 40, 39], [b, y, 21]]);
  for (const [a, turn, w, tone] of [[14, 176, 12, 0.5], [74, 188, 11, 0.7], [-46, 170, 11, 0.6]]) L([[a, 24, 29], [a, 12, 21], [a + turn, 5, 17], [a + turn + 14, 17, 22], [a + turn + 20, 30, 23]], { w, cols: 4, tile: 2, tone, depth: 0.95, root: 0.12, rise: 0.4, taper: [0.5, 1], tip: 0.05, step: 0.007, dull: true });
  flicks(2);
  return S;
}

/**
 * Father's: parted on his right; at the parting the front stands up from the hairline and rolls over to both sides. Seven pointed
 * locks run over to his left one behind the other, light beside dark; the nearer the temple, the lower they end, and the last ones
 * leave the outline. Between them the dark layer shows.
 */
function short() {
  const { S, L, H, roots, flicks } = man(7004, [70, 16]);   // written with the parting on his left
  const LEAF = { ...WHOLE, v: [0, 0.68], taper: [0.50, 1], dense: 0.2, cols: 6, swell: 0.14, depth: 1 }, SPLIT = { v: [0, 0.94], taper: [0.55, 1], tip: 0.85, rise: 0.22, dense: 0.2, cols: 6, swell: 0.10, depth: 1 };
  roots(24, (th) => 56 + 5 * smooth(20, 50, Math.abs(th - 26)));
  for (const [a, b, c, y, up] of [[38, 24, 12, 50, 14], [30, -2, -26, 64, 26], [44, -30, -50, 71, 27], [52, -48, -66, 78, 27]]) L([[mix(a, b, 0.45), 34, 11], [mix(a, b, 0.75), 33, up - 1], [b, 45, up + 1], [c, y - 7, 12]], { w: 20, tile: 5, v: [0, 0.65], taper: [0.55, 1], tip: 0.05, tone: 0.25, depth: 0.25, root: 0.15, batch: S.under });
  for (const [way, w, tone, tile, shape] of [
    [[[118, 15, 9], [-128, 20, 28], [-104, 46, 29], [-98, 70, 20], [-95, 89, 9]], 19, 0.40, 1, LEAF],
    [[[90, 14, 9], [-92, 14, 32], [-85, 40, 35], [-82, 66, 28], [-84, 92, 15]], 19, 0.85, 0, LEAF],
    [[[72, 15, 9], [-44, 12, 35], [-69, 38, 38], [-74, 63, 33], [-77, 96, 24]], 16, 0.45, 3, SPLIT],
    [[[62, 18, 9], [-16, 13, 38], [-53, 36, 42], [-63, 61, 36], [-66, 95, 20]], 17, 0.90, 1, LEAF],
    [[[55, 22, 9], [6, 17, 39], [-36, 34, 44], [-49, 58, 37], [-52, 89, 19]], 16.5, 0.35, 5, LEAF],
    [[[48, 28, 9], [16, 21, 39], [-20, 34, 45], [-35, 57, 36], [-40, 82, 18]], 15, 0.80, 1, LEAF],
    [[[42, 37, 8], [24, 27, 37], [-6, 35, 44], [-21, 56, 35], [-29, 80, 16]], 13.5, 0.42, 5, LEAF],
    [[[36, 49, 8], [28, 38, 31], [6, 38, 42], [-8, 54, 33], [-15, 74, 15]], 12.5, 0.92, 1, LEAF],
    [[[32, 56, 9], [28, 46, 23], [15, 43, 33], [3, 53, 27], [-3, 67, 14]], 9.5, 0.55, 5, LEAF],
  ]) L(way.map(([a, b, c]) => [a + S.j(-1.5, 1.5), b, c]), { ...shape, w, tone, tile, groove: 1, root: way[0][1] > 40 ? 0.13 : 0.45 });
  for (const e of [44, 54]) L([[30, e, 4], [44, e - 10, 13], [64, e + 2, 13], [82, e + 22, 7]], { w: 17, tile: 5, tone: 0.3, depth: 0.3, batch: S.under });
  // the other way: back over the side
  for (const [way, w, tone, tile] of [
    [[[33, 57, 9], [38, 47, 20], [50, 43, 26], [65, 56, 21], [77, 81, 8]], 12.5, 0.85, 5],
    [[[37, 50, 8], [47, 37, 27], [68, 42, 29], [84, 60, 22], [94, 82, 9]], 14, 0.40, 1],
    [[[50, 28, 9], [74, 28, 27], [94, 50, 25], [106, 76, 14]], 16, 0.85, 1],
  ]) L(way, { ...LEAF, w, tone, tile, groove: -1, root: way[0][1] > 40 ? 0.13 : 0.45 });
  // the parting itself: strands combed straight back along it and over the whorl, a little lower than its two sides and as
  // light as they are; dark ones read as a crack in the head
  for (const [a, b, up, tone, end] of [[27, 34, 23, 0.55, 22], [36, 50, 21, 0.8, 36], [32, 43, 25, 0.7, 29]]) {
    L([[a, 58, skin(58) + 0.5], [a, 50, 18], [mix(a, b, 0.4), 41, up], [mix(a, b, 0.8), 30, up], [b + 14, 20, 22], [b + 62, 15, 20], [b + 92, end, 19]], { w: 10.5, cols: 4, tile: 5, tone, depth: 0.9, root: 0.13, rise: 0.09, taper: [0.7, 1], tip: 0.4, lean: 0.6, dull: true });
  }
  L([[31, 57, skin(57) + 0.5], [29, 49, 17], [25, 42, 25], [12, 39, 33], [-5, 50, 29]], { w: 11, cols: 4, tile: 5, tone: 0.5, depth: 0.5, root: 0.13, rise: 0.15, dull: true });   // under the front arch
  for (const [a, b, y] of [[0, -22, 74], [-24, -44, 82], [14, -4, 66]]) H([[36, 32, 30], [a, 32, 43], [b, y, 15]]);
  flicks(0);
  S.mirror();
  return S;
}

/** Cropped and rough: tufts leave a whorl at the back, run forward over one another and end over the forehead in points of uneven
 *  length, swept to his right; on his left they turn back over the temple. A few slim ones stand off the outline. */
function spikes() {
  const { S, L, roots, dark, flicks } = man(7013, [168, 16]);
  roots(12, (th) => 53 + 4 * smooth(-10, 20, th) - 3 * smooth(26, 44, th) + 9 * smooth(44, 60, Math.abs(th)), 18);
  for (const a of [64, 40, 16, -8, -32, -56]) L([[a + 20, 22, 9], [a + 8, 40, 15], [a - 4, 57, 9]], { w: 19, tile: 5, v: [0, 0.65], taper: [0.55, 1], tip: 0.05, tone: 0.3, depth: 0.4, batch: dark });
  const M = (way, w, tone, o = {}) => L(way.map(([a, b, c]) => [a + S.j(-2.5, 2.5), b + S.j(-1.5, 1.5), c + S.j(-1, 1)]), { ...WHOLE, v: [0, 0.66], taper: [0.46, 1], w, tone, tile: any(S, [1, 5, 0]), cols: 5, swell: 0.12, depth: S.j(0.85, 1), dense: 0.15, root: 0.4, ...o });
  // tips in rows, [th, ph, how far the tip stands off]: the lowest first, each row over the roots of the one before
  const row = (tips, back, from, lift, w) => tips.forEach(([a, b, up = 0], i) => M([[a + back, from, lift - 9], [a + back * 0.55, mix(from, b, 0.4), lift], [a + back * 0.18, mix(from, b, 0.78), lift - 2 + up * 0.4], [a, b, lift - 13 + up]], w * S.j(0.85, 1.15), [0.5, 0.85, 0.38, 0.7, 0.95, 0.45][(i * 5) % 6]));
  for (const [way, tone] of [[[[52, 24, 18], [70, 44, 27], [80, 62, 22], [87, 80, 10]], 0.75], [[[40, 32, 18], [56, 46, 26], [68, 60, 20], [76, 74, 9]], 0.45], [[[-64, 26, 18], [-76, 46, 27], [-84, 66, 21], [-92, 85, 9]], 0.8], [[[-46, 32, 18], [-62, 48, 27], [-74, 64, 21], [-82, 79, 9]], 0.5]]) M(way, 14, tone);
  row([[46, 60, 2], [35, 66], [23, 61, 3], [12, 71], [0, 64, 2], [-11, 74, 1], [-24, 66, 3], [-36, 76], [-50, 69, 3], [-62, 80]], 30, 31, 26, 12.5);
  row([[62, 53, 8], [42, 47, 7], [22, 54, 6], [3, 47, 9], [-15, 56, 6], [-35, 49, 9], [-56, 58, 7], [-78, 52, 9]], 38, 17, 31, 13);
  // the whorl: a dark layer over it, tufts that go down behind it, then the ones that run forward over their roots
  for (const a of [110, 145, 180, -145, -110]) L([[a + 180, 6, 17], [a, 8, 20], [a, 26, 23], [a, 46, 20]], { w: 17, tile: 5, tone: 0.35, depth: 0.5, taper: [0.7, 1], batch: dark });
  for (const [a, b, w, tone] of [[128, 40, 14, 0.75], [-132, 42, 14, 0.45], [152, 48, 15, 0.4], [-158, 46, 15, 0.8], [178, 38, 14, 0.6]]) M([[a + 150, 12, 20], [a + 90, 4, 26], [a, 14, 28], [a, mix(14, b, 0.6), 28], [a + 6, b, 24]], w, tone, { root: 0.3 });
  row([[96, 36, 7], [54, 30, 6], [14, 36, 8], [-26, 31, 6], [-62, 38, 8], [-104, 34, 6]], 46, 8, 30, 12.5);
  flicks(1);
  return S;
}

/** Hair brushed back from a hairline: run(a, o) lays a lock from its thin root at a degrees and keeps it beside its neighbours. o.from: starts
 *  this many degrees over the head instead; reach: how far it runs; aside: how far it drifts; stand: 1 its tip stands off */
function brushed(S, L, edge) {
  return (a, { from = 0, reach = 100, up = 0, aside = 0.10, stand = 0, ...o }) => {
    const e = edge(a) + S.j(-1.5, 1.5), x = Math.sin(e * RAD) * Math.sin(a * RAD), front = Math.atan2(Math.cos(e * RAD), Math.sin(e * RAD) * Math.cos(a * RAD)) / RAD, f0 = Math.max(front, from), root = f0 === front;
    const at = (f, lift) => { const q = clamp(x + aside * (f - f0) / reach * (1 - Math.abs(x)), -0.97, 0.97), r = Math.sqrt(1 - q * q), y = r * Math.sin(f * RAD); return [Math.atan2(q, r * Math.cos(f * RAD)) / RAD, Math.acos(clamp(y, -1, 1)) / RAD, lift]; };
    const high = (f) => mix(29, 13, smooth(62, 128, f)) + up * smooth(150, 90, f), way = root ? [at(f0, skin(e) + 0.5), at(f0 + 3, skin(e) + 6), at(f0 + 8, 19 + up * 0.5), at(f0 + 18, 27 + up)] : [at(f0 - 6, high(f0) - 14), at(f0 + 4, high(f0) - 4), at(f0 + 16, high(f0 + 16))];
    for (let f = f0 + 34; f < f0 + reach - 8; f += 24) way.push(at(f, high(f)));
    way.push(at(f0 + reach, high(f0 + reach) + stand * 7));
    L(way, { tile: any(S, [1, 0, 5]), cols: 6, step: 0.0150, root: root ? 0.12 : 0.4, rise: 0.30, swell: 0.10, dense: 0.1, ...WHOLE, v: [0, 0.66], taper: [0.62, 1], ...o });
  };
}

/** Combed straight back from a peaked hairline: broad locks leave thin points at the skin, stand up and run side by side over the head. */
function back() {
  const { S, L } = man(7012, [180, 14]);
  const edge = (th) => 60 - 13 * smooth(3, 28, Math.abs(th)) + 19 * smooth(34, 66, Math.abs(th)), run = brushed(S, L, edge);
  // the sides are combed back too, from the corner of the forehead over the ear
  for (const t of [-1, 1]) for (const [way, w, tone] of [[[[52, 60, 0.6], [62, 61, 11], [80, 66, 20], [100, 78, 18], [118, 92, 10]], 14, 0.65], [[[57, 68, 0.6], [67, 69, 9], [84, 77, 15], [102, 90, 7]], 12, 0.42], [[[62, 77, 0.6], [71, 79, 6], [84, 86, 10], [97, 97, 4]], 10, 0.75]])
    L(way.map(([x, y, z]) => [t * x, y, z]), { ...WHOLE, v: [0, 0.66], taper: [0.5, 1], w, tone, tile: 1, root: 0.3, rise: 0.2, depth: 0.8, dense: 0.1 });
  // the locks set in broad and flat, side by side, or the hairline is a row of fingers; slimmer ones run over the seams
  const tones = [0.78, 0.45, 0.92, 0.6, 0.38, 0.85, 0.5];
  for (let i = 0; i < 13; i++) run(mix(74, -74, i / 12) + S.j(-2, 2), { reach: i % 2 ? 90 : 110, w: S.j(18, 21), root: 0.50, rise: 0.26, swell: 0.06, arc: 0.16, fan: 0.4, tone: tones[i % 7], depth: i % 2 ? 0.85 : 1, up: i % 2 ? -1 : 0, aside: 0.16, wave: [S.j(1.2, 2.2), 0.8, S.R()] });
  for (const [a, w, tone] of [[58, 9, 0.9], [36, 10, 0.5], [13, 9, 0.95], [-9, 11, 0.6], [-31, 9, 0.85], [-54, 10, 0.5]]) run(a, { reach: 84, w, root: 0.2, arc: 0.16, fan: 0.3, tone, up: 2, aside: 0.20, wave: [S.j(1.5, 2.5), 0.9, S.R()] });
  // a few fine hairs leave the skin before the locks and break the line
  for (let i = 0; i < 15; i++) {
    const th = mix(68, -68, i / 14) + S.j(-2.5, 2.5), e = edge(th) + S.j(-1.5, 1);
    L([[th, e, skin(e) + 0.2], [th * 0.99, e - 4, skin(e - 4) + 5], [th * 0.98, e - S.j(8, 12), 15]], { w: S.j(2.4, 3.4), cols: 3, tile: 7, tone: S.j(0.5, 0.8), depth: 0.8, root: 0.05, rise: 0.6, v: [0.05, 0.75] });   // they begin in a point: a blunt root hangs from the hairline like a drip
  }
  return S;
}

// ---- files ---------------------------------------------------------------------------------------------------------
const STYLES = { her: () => her(false), her_hat: () => her(true), fran, saya,
  bun: () => bun(true), knot: () => bun(false),
  short, short_left: () => parted(7005, 0, 0), senior: () => parted(7006, 3, 2, true), crop: () => mop(7011), spikes, back,
  bob: () => bob('elaina_mother', ['mother_blouse', 'mother_collar']), points: () => bob('elaina_mother', ['mother_blouse', 'mother_collar'], { seed: 7006, deep: true, hem: 1.306 }),
  bob_hat: () => bob('exam_witch', ['exam_blouse', 'exam_collar', 'exam_coat', 'exam_edge'], { hat: 'exam_hat', seed: 7005, deep: true, hem: 1.334 }) };

/**
 * Where a style hangs before the face, seen from the front: 128 x 128 over 19.2 cm, x from -9.6 cm, y from 1.500 m down;
 * 255 open, 0 covered. The face's shader moves it away from the light and lays it on the skin as the fringe's shade
 * (render/face_paint.gdshaderinc, face_fringe).
 */
let sheet = null;
function fringe(S) {
  const N = 512, M = 128, deep = new Float32Array(N * N).fill(-1), over = new Float32Array(N * N);
  const X = (x) => (x + 0.096) / 0.192 * N - 0.5, Y = (y) => (1.500 - y) / 0.192 * N - 0.5;
  sheet ||= strandSheet();
  const fill = (a, b, c, put) => {
    const x0 = X(a[0]), y0 = Y(a[1]), x1 = X(b[0]), y1 = Y(b[1]), x2 = X(c[0]), y2 = Y(c[1]), area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0);
    if (Math.abs(area) < 1e-9) return;
    for (let y = Math.max(0, Math.ceil(Math.min(y0, y1, y2))); y <= Math.min(N - 1, Math.max(y0, y1, y2)); y++) {
      for (let x = Math.max(0, Math.ceil(Math.min(x0, x1, x2))); x <= Math.min(N - 1, Math.max(x0, x1, x2)); x++) {
        const u = ((x - x0) * (y2 - y0) - (x2 - x0) * (y - y0)) / area, v = ((x1 - x0) * (y - y0) - (x - x0) * (y1 - y0)) / area;
        if (u >= 0 && v >= 0 && u + v <= 1) put(y * N + x, u, v);
      }
    }
  };
  const F = S.body.face;
  for (let t = 0; t < F.length; t += 9) {
    const [a, b, c] = [0, 3, 6].map((k) => [F[t + k], F[t + k + 1], F[t + k + 2]]);
    fill(a, b, c, (i, u, v) => { deep[i] = Math.max(deep[i], a[2] + (b[2] - a[2]) * u + (c[2] - a[2]) * v); });
  }
  for (const B of [S.locks, S.under]) {
    for (let t = 0; t < B.i.length; t += 3) {
      const [i, j, k] = [B.i[t], B.i[t + 1], B.i[t + 2]], [a, b, c] = [i, j, k].map((e) => B.p.slice(e * 3, e * 3 + 3));
      if (Math.max(a[2], b[2], c[2]) < 0) continue;
      const at = (e) => [B.uv[e * 2], B.uv[e * 2 + 1]], [ta, tb, tc] = [at(i), at(j), at(k)];
      fill(a, b, c, (q, u, v) => {
        if (over[q] || a[2] + (b[2] - a[2]) * u + (c[2] - a[2]) * v < deep[q] - 0.002) return;
        const s = clamp(Math.floor((ta[0] + (tb[0] - ta[0]) * u + (tc[0] - ta[0]) * v) * SW), 0, SW - 1), r = clamp(Math.floor((ta[1] + (tb[1] - ta[1]) * u + (tc[1] - ta[1]) * v) * SH), 0, SH - 1);
        if (sheet[(r * SW + s) * 4 + 3] > 110) over[q] = 1;
      });
    }
  }
  const out = Buffer.alloc(M * M), k = N / M;
  for (let y = 0; y < M; y++) for (let x = 0; x < M; x++) {
    let sum = 0;
    for (let j = 0; j < k; j++) for (let i = 0; i < k; i++) sum += over[(y * k + j) * N + x * k + i];
    out[y * M + x] = Math.round(255 * (1 - sum / (k * k)));
  }
  return out;
}

function write(name, S) {
  S.tuck();
  const head = { bones: S.bones, batches: {} }, parts = [];
  let at = 0;
  for (const key of ['locks', 'under', 'fine', 'tie']) {
    const B = S[key];
    if (!B.i.length) continue;
    const q = (a, k) => Float32Array.from(a, (x) => Math.round(x * k) / k);
    const turned = Int32Array.from(B.i, (_, k) => B.i[k % 3 ? k + 3 - 2 * (k % 3) : k]);   // Godot's front faces run clockwise
    const rows = [q(B.p, 65536), q(B.n, 1024), q(B.uv, 4096), q(B.c, 256), Int32Array.from(B.b), q(B.w, 4096), turned];
    head.batches[key] = { at, v: B.count, i: B.i.length };
    for (const r of rows) { parts.push(Buffer.from(r.buffer)); at += r.byteLength; }
  }
  const map = fringe(S);
  head.fringe = { at, n: 128 };
  parts.push(map); at += map.length;
  head.size = at;
  const h = Buffer.from(JSON.stringify(head)), n = Buffer.alloc(4);
  n.writeUInt32LE(h.length);
  const body = zlib.deflateSync(Buffer.concat(parts), { level: 9 });
  writeFileSync(resolve(OUT, name + '.bin'), Buffer.concat([n, h, body]));
  console.log(name, Object.entries(head.batches).map(([k, b]) => `${k} ${b.v} v ${b.i / 3} t`).join(', '), (body.length / 1024).toFixed(0) + ' KB');
}

mkdirSync(OUT, { recursive: true });
if (!ONLY.length || ONLY.includes('sheet')) writeFileSync(resolve(ROOT, 'render/tex/hair_strands.png'), png(SW, SH, strandSheet()));
for (const [name, make] of Object.entries(STYLES)) if (!ONLY.length || ONLY.includes(name)) write(name, make());
