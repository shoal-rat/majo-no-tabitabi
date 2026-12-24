// The crown atlas: painted clumps of small leaves for the tree crowns and shrubs (render/crown.gdshader).
//   node tools/look/gen-canopy.mjs
// 4 x 4 tiles of 512 px, linear data: R shade (leaf over leaf, veins, folds, each leaf's drop shadow), G tint mask
// (1 leaf, 0 twig), B a number per leaf (hue drift), A coverage. Everything is drawn here, leaf by leaf, from seeded
// random layouts: no photo, no outside art. Rows (top to bottom):
//   0  oval leaves, dense round clump | the same, looser | small round leaves | long pointed leaves
//   1  fine toothed leaves on hanging twigs | bare twigs (winter) | five-lobed leaves | fan leaves
//   2  needle bough A | needle bough B | long-needle tufts | short-needle tufts
//   3  hanging strands A | hanging strands B | blossom clump | shrub clump
// Output: render/tex/canopy_atlas.png, 2048 x 4095: level 0 on top, each next level under the last, left aligned (the
// layout of tools/look/gen-flora-mips.mjs). Every level averages colour by coverage and rescales each tile's alpha so
// the share of texels over the cut-off stays that of level 0: far crowns keep their body instead of breaking into dots.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';
import { Worker, isMainThread, parentPort, workerData } from 'node:worker_threads';

const here = dirname(fileURLToPath(import.meta.url));
const OUT = resolve(here, '../../render/tex/canopy_atlas.png');
const CELL = 512, SS = 2, W = CELL * SS, N = 4, CUT = 0.42;

const rng = (seed) => () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };

class Tile {
  constructor() {
    this.s = new Float32Array(W * W); this.m = new Float32Array(W * W);
    this.b = new Float32Array(W * W); this.a = new Uint8Array(W * W);
  }
  // half-width profiles along a leaf (u 0 stem .. 1 tip), 1 = the leaf's own half width
  static shape = {
    oval: (u) => Math.pow(Math.sin(Math.PI * Math.pow(u, 0.82)), 0.72),
    round: (u) => Math.pow(clamp(1 - (2 * u - 1) ** 2), 0.42),
    pointed: (u) => Math.pow(Math.sin(Math.PI * Math.pow(u, 0.62)), 0.9) * (1 - 0.12 * u),
    toothed: (u) => Math.pow(Math.sin(Math.PI * Math.pow(u, 0.66)), 0.8) * (0.9 + 0.1 * Math.abs(((u * 9) % 1) * 2 - 1)),
    needle: (u) => Math.pow(clamp(u * 9), 0.5) * Math.pow(1 - u, 0.42),
    petal: (u) => Math.pow(Math.sin(Math.PI * Math.pow(u, 1.35)), 0.6),
  };
  each(x, y, r, fn) {
    const x0 = Math.max(0, Math.floor((x - r) * W)), x1 = Math.min(W - 1, Math.ceil((x + r) * W));
    const y0 = Math.max(0, Math.floor((y - r) * W)), y1 = Math.min(W - 1, Math.ceil((y + r) * W));
    for (let j = y0; j <= y1; j++) for (let i = x0; i <= x1; i++) fn((i + 0.5) / W - x, (j + 0.5) / W - y, j * W + i);
  }
  // one leaf from its stem at (x, y) along `ang` (0 = right, clockwise on screen)
  leaf(x, y, ang, len, wid, kind, tone, id, o = {}) {
    const c = Math.cos(ang), s = Math.sin(ang), f = Tile.shape[kind], cut = o.shadow ?? 0.7;
    const bend = o.bend ?? 0;
    if (cut < 1) {   // the soft dark edge this leaf throws on what lies under it
      const g = 0.16 * wid + 0.004;
      this.each(x + c * len * 0.5 + g * 0.5, y + s * len * 0.5 + g * 1.3, len * 0.62 + g * 2, (dx, dy, k) => {
        if (!this.a[k]) return;
        const px = dx + c * len * 0.5, py = dy + s * len * 0.5;
        const u = (px * c + py * s) / len; if (u < -0.05 || u > 1.05) return;
        const v = Math.abs(-px * s + py * c - bend * len * u * u), h = f(clamp(u, 0.001, 0.999)) * wid + g;
        if (v < h) this.s[k] *= mix(1, cut, smooth(0, 1, (h - v) / (g * 2)));
      });
    }
    this.each(x + c * len * 0.5, y + s * len * 0.5, len * 0.62 + wid, (dx, dy, k) => {
      const px = dx + c * len * 0.5, py = dy + s * len * 0.5;
      const u = (px * c + py * s) / len; if (u <= 0 || u >= 1) return;
      const vv = -px * s + py * c - bend * len * u * u, h = f(u) * wid; if (Math.abs(vv) > h) return;
      const v = vv / Math.max(h, 1e-5);
      let t = tone * mix(0.84, 1.1, u);
      if (kind !== 'needle') {
        t *= v * (s > 0 ? -1 : 1) > 0 ? 1.05 : 0.93;                                  // folded along the midrib
        t *= mix(0.84, 1, smooth(0, 0.3, 1 - Math.abs(v)));                           // a darker rim keeps leaves apart
        if (Math.abs(vv) < 0.0045 * (1.2 - u)) t *= 1.1;                              // the midrib
        else if (o.veins && Math.abs(((u * 7 - Math.abs(v) * 1.3) % 1) - 0.5) > 0.44) t *= 1.045;
      }
      this.s[k] = t; this.m[k] = o.mask ?? 1; this.b[k] = id; this.a[k] = 1;
    });
  }
  // a hand-shaped leaf: five pointed lobes round its middle
  lobed(x, y, ang, r, tone, id) {
    const lob = [[0, 1], [0.92, 0.86], [-0.92, 0.86], [1.95, 0.58], [-1.95, 0.58]];
    const inside = (px, py, grow) => {
      const d = Math.hypot(px, py), a = Math.atan2(py, px) - ang;
      let e = 0.3;
      for (const [la, lr] of lob) {
        let q = Math.abs(((a - la + Math.PI * 3) % (Math.PI * 2)) - Math.PI);
        e = Math.max(e, lr * (1 - Math.pow(clamp(q / 0.47), 0.75)) + 0.3 * clamp(q / 0.47));
      }
      return e * r * grow - d;
    };
    this.each(x + 0.004, y + 0.01, r * 1.25, (dx, dy, k) => { if (this.a[k]) this.s[k] *= mix(1, 0.7, smooth(0, 0.02, inside(dx, dy, 1.14))); });
    this.each(x, y, r * 1.05, (dx, dy, k) => {
      const e = inside(dx, dy, 1); if (e <= 0) return;
      const d = Math.hypot(dx, dy) / r, a = Math.atan2(dy, dx) - ang;
      let t = tone * mix(0.86, 1.1, d) * mix(0.86, 1, smooth(0, 0.014, e));
      for (const [la] of lob) if (Math.abs(Math.sin(a - la)) * d < 0.03 && Math.cos(a - la) > 0) t *= 1.09;
      this.s[k] = t; this.m[k] = 1; this.b[k] = id; this.a[k] = 1;
    });
  }
  // a fan on a short stalk, notched in the middle, veins running out from the stalk
  fan(x, y, ang, r, tone, id) {
    const inside = (dx, dy, grow) => {
      const d = Math.hypot(dx, dy), q = Math.atan2(dy, dx) - ang, a = ((q + Math.PI * 3) % (Math.PI * 2)) - Math.PI, k = Math.abs(a) / 1.12;
      if (k > 1.25) return -d;
      const e = (1 - 0.10 * k * k - 0.30 * Math.exp(-((a / 0.10) ** 2)) + 0.03 * Math.cos(a * 17)) * smooth(1.22, 0.92, k);
      return Math.min(e * r * grow - d, (1.18 - k) * d * 1.2);
    };
    this.each(x + 0.004, y + 0.01, r * 1.25, (dx, dy, k) => { if (this.a[k]) this.s[k] *= mix(1, 0.7, smooth(0, 0.02, inside(dx, dy, 1.14))); });
    this.each(x, y, r * 1.05, (dx, dy, k) => {
      const e = inside(dx, dy, 1); if (e <= 0) return;
      const d = Math.hypot(dx, dy) / r, a = Math.atan2(dy, dx) - ang;
      this.s[k] = tone * mix(0.80, 1.10, d) * mix(0.84, 1, smooth(0, 0.012, e)) * (1 + 0.045 * Math.cos(a * 34));
      this.m[k] = 1; this.b[k] = id; this.a[k] = 1;
    });
  }
  twig(x0, y0, x1, y1, w0, w1, tone = 0.42) {
    const n = Math.ceil(Math.hypot(x1 - x0, y1 - y0) * W / 2);
    for (let i = 0; i <= n; i++) {
      const t = i / n, r = mix(w0, w1, t);
      this.each(mix(x0, x1, t), mix(y0, y1, t), r, (dx, dy, k) => {
        if (Math.hypot(dx, dy) > r) return;
        this.s[k] = tone * (dx < 0 ? 1.15 : 0.9); this.m[k] = 0; this.b[k] = 0.5; this.a[k] = 1;
      });
    }
  }
}

// A round clump as twigs carry it: sprigs of six to nine leaves, large at the foot and small at the tip, each sprig of one
// value and its own way. The back ones are dim and stick out of the edge, the front ones bright and toward the top; between
// them the crown's dark shows. (Leaves strewn evenly round a middle lie like the scales of an artichoke.)
function clump(seed, o) {
  const T = new Tile(), R = rng(seed);
  const k1 = R() * 6.28, k2 = R() * 6.28;
  const edge = (a) => 1 + o.ragged * (0.6 * Math.sin(a * 3 + k1) + 0.4 * Math.sin(a * 5 + k2));
  for (let i = 0; i < (o.twigs ?? 6); i++) {
    const a = -Math.PI / 2 + (R() - 0.5) * 4.2, r = o.r * (0.6 + 0.35 * R());
    T.twig(0.5, 0.58, 0.5 + Math.cos(a) * r, 0.54 + Math.sin(a) * r, 0.007, 0.003);
  }
  const L = o.sprig ?? 0.20, per = o.per ?? 7;
  const leaf = (x, y, a, len, tone, id, side) => {
    if (o.lobed) T.lobed(x + Math.cos(a) * len * 0.55, y + Math.sin(a) * len * 0.55, a, len * 0.62, tone, id);
    else if (o.fan) T.fan(x, y, a, len, tone, id);
    else T.leaf(x, y, a, len, len * o.wid * mix(0.84, 1.12, R()), o.kind, tone, id, { veins: o.veins, bend: side * 0.10 + (R() - 0.5) * 0.14 });
  };
  const layers = [[0.42, 0.90, 0.02, 0.44, 0.58], [0.33, 0.66, -0.015, 0.62, 0.80], [0.25, 0.46, -0.06, 0.82, 1.02]];
  for (const [share, reach, up, lo, hi] of layers) {
    const n = Math.max(3, Math.round(o.n * share / per)), pts = [];
    for (let i = 0; i < n; i++) {   // best of a few tries: even spread, no holes and no piles
      let best = null, bd = -1;
      for (let j = 0; j < 9; j++) {
        const a = R() * Math.PI * 2, d = Math.sqrt(R()) * o.r * reach * edge(a);
        const q = [0.5 + Math.cos(a) * d, 0.5 + up + Math.sin(a) * d * 0.94];
        const m = pts.reduce((v, p) => Math.min(v, Math.hypot(p[0] - q[0], p[1] - q[1])), 9);
        if (m > bd) { bd = m; best = q; }
      }
      pts.push(best);
    }
    pts.sort((p, q) => q[1] - p[1] + (R() - 0.5) * 0.10);   // lower sprigs first: the upper ones overlap them
    for (let [mx, my] of pts) {
      const away = Math.hypot(mx - 0.5, my - 0.60) / o.r;
      const dir = Math.atan2(my - 0.64, mx - 0.5) + (R() - 0.5) * mix(2.2, 1.0, clamp(away)), long = L * (0.75 + 0.5 * R());
      const tip = long * 0.5 + o.len * (o.lobed ? 1.25 : 0.95), side = o.len * 0.8;      // no leaf over the tile's edge
      const wx = Math.abs(Math.cos(dir)) * tip + Math.abs(Math.sin(dir)) * side, wy = Math.abs(Math.sin(dir)) * tip + Math.abs(Math.cos(dir)) * side;
      mx = clamp(mx, 0.02 + wx, 0.98 - wx); my = clamp(my, 0.02 + wy, 0.98 - wy);
      const tone = mix(lo, hi, R()) * (1 - 0.14 * clamp((my - 0.5) / o.r, -1, 1)), id = 0.15 + 0.7 * R(), curl = (R() - 0.5) * 0.9;
      const k = Math.max(4, per - 2 + Math.round(R() * 4));
      // the twig's way, its middle on the point
      const at = (t) => { const a = dir + curl * (t - 0.5); return [mx + Math.cos(a) * long * (t - 0.55), my + Math.sin(a) * long * (t - 0.55), a]; };
      for (let q = 0; q < 6; q++) { const [ax, ay] = at(q / 6), [bx, by] = at((q + 1) / 6); T.twig(ax, ay, bx, by, 0.0042 * (1 - q / 8), 0.0036 * (1 - q / 8), 0.40); }
      for (let q = 0; q < k; q++) {
        const t = (q + 0.4) / k, side = q & 1 ? 1 : -1, [x, y, a] = at(t);
        const len = o.len * mix(1.16, 0.70, t) * (0.84 + 0.32 * R());
        if (R() < 0.06) continue;
        leaf(x, y, a + side * mix(1.15, 0.55, t) * (0.8 + 0.4 * R()), len, tone * (0.92 + 0.16 * R()) * mix(0.90, 1.06, t), clamp(id + 0.3 * (R() - 0.5)), side);
      }
      const [ex, ey, ea] = at(0.94);
      leaf(ex, ey, ea + (R() - 0.5) * 0.4, o.len * 0.84, tone * 1.08, id, 0);
    }
  }
  return T;
}

// A clump of blossom: open flowers in loose clusters, the back ones in shade, and a young leaf here and there
function blossoms(seed, o) {
  const T = new Tile(), R = rng(seed);
  const k1 = R() * 6.28, edge = (a) => 1 + o.ragged * Math.sin(a * 3 + k1);
  for (const [share, reach, up, lo, hi] of [[0.42, 1.0, 0.0, 0.58, 0.70], [0.33, 0.82, -0.01, 0.74, 0.88], [0.25, 0.62, -0.045, 0.90, 1.04]]) {
    const n = Math.round(o.n * share), pts = [];
    for (let i = 0; i < n; i++) {
      let best = null, bd = -1;
      for (let j = 0; j < 5; j++) {
        const a = R() * Math.PI * 2, d = Math.sqrt(R()) * o.r * reach * edge(a), q = [0.5 + Math.cos(a) * d, 0.5 + up + Math.sin(a) * d * 0.94];
        const m = pts.reduce((v, p) => Math.min(v, Math.hypot(p[0] - q[0], p[1] - q[1])), 9);
        if (m > bd) { bd = m; best = q; }
      }
      pts.push(best);
    }
    pts.sort((p, q) => q[1] - p[1] + (R() - 0.5) * 0.08);
    for (const [x, y] of pts) {
      // five petals round a middle a little deeper than they, seen from a side of its own (a dark middle is a dot from afar)
      const r = o.len * (0.40 + 0.18 * R()), a0 = R() * 6.28, tone = mix(lo, hi, R()), id = R(), lean = 0.62 + 0.38 * R(), turn = R() * 3.14;
      for (let p = 0; p < 5; p++) {
        const a = a0 + p * 1.2566, q = Math.hypot(Math.cos(a - turn) * lean, Math.sin(a - turn));
        T.leaf(x, y, a, r * q, r * 0.44, 'petal', tone * (0.98 + 0.08 * R()), id, { shadow: 0.90 });
      }
      T.each(x, y, r * 0.17, (dx, dy, k) => { if (Math.hypot(dx, dy) < r * 0.17) T.s[k] = tone * 0.86; });
    }
  }
  return T;
}

// Leaves on fine hanging twigs that fan out from the top
function sprays(seed, o) {
  const T = new Tile(), R = rng(seed);
  for (let l = 0; l < 3; l++) {
    for (let i = 0; i < o.n; i++) {
      // each strand from its own place on the arched twig above, leaning out and swaying its own way: from one point they
      // would spread like the ribs of an umbrella
      let x = 0.5 + ((i + R()) / o.n - 0.5) * 0.60, y = 0.09 + 0.62 * (x - 0.5) * (x - 0.5) + 0.09 * R() + l * 0.015;
      let a = Math.PI / 2 - (x - 0.5) * 1.1 + (R() - 0.5) * 0.36;
      const L = o.reach * (0.34 + 0.70 * R()), steps = Math.max(4, Math.round(L / 0.047)), tone = 0.50 + 0.16 * l + 0.12 * R();
      for (let j = 0; j <= steps; j++) {
        const nx = x + Math.cos(a) * L / steps, ny = y + Math.sin(a) * L / steps;
        T.twig(x, y, nx, ny, 0.0022, 0.0018, tone * 0.8);
        x = nx; y = ny; a += (Math.PI / 2 - a) * 0.15 + (0.5 - x) * (Math.abs(x - 0.5) > 0.36 ? -0.8 : 0) + (R() - 0.5) * 0.34;
        for (const side of R() < 0.45 ? [-1, 1] : [j & 1 ? 1 : -1]) {
          const la = a + side * (0.30 + 0.85 * R()), len = o.len * (0.74 + 0.5 * R());
          if (x + Math.cos(la) * len > 0.035 && x + Math.cos(la) * len < 0.965 && y + Math.sin(la) * len < 0.965)
            T.leaf(x, y, la, len, len * o.wid, o.kind, tone * (0.88 + 0.24 * R()) * mix(1.06, 0.9, y), R(), { bend: side * 0.08 });
        }
      }
    }
    for (let i = 0; i < 12; i++) {   // leaves of the twig itself, over the strands' ties
      const x = 0.5 + (R() - 0.5) * 0.62, y = 0.10 + 0.62 * (x - 0.5) * (x - 0.5) + 0.06 * R(), la = Math.PI / 2 - (x - 0.5) * 2.4 + (R() - 0.5) * 2.0, len = o.len * (0.8 + 0.4 * R());
      T.leaf(x, y, la, len, len * o.wid, o.kind, 0.58 + 0.14 * l + 0.1 * R(), R(), {});
    }
  }
  return T;
}

// Bare twigs, forking three times over, for a crown that has dropped its leaves
function twigs(seed) {
  const T = new Tile(), R = rng(seed);
  const grow = (x, y, a, L, w, depth) => {
    const n = 5;
    for (let i = 0; i < n; i++) {
      a += (R() - 0.5) * 0.36;
      const nx = x + Math.cos(a) * L / n, ny = y + Math.sin(a) * L / n, w0 = w * (1 - 0.5 * i / n), w1 = w * (1 - 0.5 * (i + 1) / n);
      T.twig(x, y, nx, ny, w0, w1, 0.66 + 0.2 * R());
      x = nx; y = ny;
      if (depth && (i || R() < 0.5)) grow(x, y, a + (i & 1 ? 1 : -1) * (0.42 + 0.42 * R()), L * (0.46 + 0.22 * R()), w1 * 0.72, depth - 1);
    }
  };
  for (let i = 0; i < 6; i++) { const a = -Math.PI / 2 + (i / 5 - 0.5) * 3.1; grow(0.5 + Math.cos(a) * 0.05, 0.60, a, 0.36 + 0.10 * R(), 0.0068, 3); }
  return T;
}

// A flat bough of needles: stem at the bottom edge, tip at the top; paired side shoots that carry shoots of their own, short
// needles all along them (long ones on bare shoots read as the lobes of a fern)
function bough(seed, o) {
  const T = new Tile(), R = rng(seed);
  const spine = (t) => [0.5 + o.sway * Math.sin(t * 2.4 + 0.3) * t, mix(0.985, 0.05, t)];
  const shoot = (x, y, a, L, tone, dens, fine = 1) => {
    const n = Math.max(4, Math.round(L * dens));
    for (let j = 0; j <= n; j++) {
      const t = j / n, px = x + Math.cos(a) * L * t, py = y + Math.sin(a) * L * t;
      for (const side of [-1, 1]) {
        const na = a + side * mix(0.98, 0.42, t) * (0.8 + 0.4 * R()), nl = o.needle * fine * mix(1, 0.72, t) * (0.75 + 0.5 * R());
        T.leaf(px, py, na, nl, o.thick, 'needle', tone * (0.86 + 0.28 * R()) * mix(0.86, 1.12, t), R(), { shadow: 0.84 });
      }
    }
    T.leaf(x + Math.cos(a) * L * 0.97, y + Math.sin(a) * L * 0.97, a, o.needle * 0.9 * fine, o.thick, 'needle', tone * 1.12, R(), { shadow: 0.9 });
  };
  // the branch lies under its shoots: a dark line down the middle would make a leaf of it
  for (let i = 0; i < 40; i++) { const [a, b] = spine(i / 40), [c, d] = spine((i + 1) / 40); T.twig(a, b, c, d, 0.0070 * (1 - i / 46), 0.0066 * (1 - i / 45), 0.34); }
  for (const [l, tone] of [[0, 0.44], [1, 0.62], [2, 0.84]]) {
    const n = o.pairs + (l ? 0 : 2);
    for (let i = 0; i < n; i++) for (const side of [-1, 1]) {
      // by turns left and right, broad near the stem and thin toward the tip, every shoot of its own length and way: gaps
      // stay open between them, and the outline is a branch's, not a frond's
      if (l && R() > 0.84) continue;
      const t = clamp((i + 0.3 + l * 0.3 + side * 0.22 + (R() - 0.5) * 0.3) / n), [x, y] = spine(t * 0.93);
      const L = o.wide * Math.pow(1.02 - t, 0.72) * (0.50 + 0.50 * smooth(0, 0.22, t)) * [1.0, 0.92, 0.66][l];
      const a = -Math.PI / 2 + side * mix(1.12, 0.46, t) + (R() - 0.5) * 0.5, long = L * (0.42 + 0.66 * R()), light = tone * (0.86 + 0.26 * R());
      for (let k = 0; k < 4; k++) {       // the lesser shoots first, the leader over them
        const q = (k + 0.5 + 0.5 * R()) / 4.6, w = k & 1 ? 1 : -1;
        shoot(x + Math.cos(a) * long * q, y + Math.sin(a) * long * q, a + w * (0.62 + 0.25 * R()), long * mix(0.40, 0.20, q) * (0.8 + 0.4 * R()), light * (0.84 + 0.2 * R()), o.dens, 0.86);
      }
      shoot(x, y, a, long, light, o.dens);
    }
  }
  for (let i = 0; i < 5; i++) { const [x, y] = spine(0.10 + 0.17 * i); shoot(x, y, -Math.PI / 2 + (R() - 0.5) * 0.3, 0.19, 0.66 + 0.05 * i, o.dens); }
  const [tx, ty] = spine(0.86); shoot(tx, ty, -Math.PI / 2, 0.1, 0.9, o.dens);
  return T;
}

// A rounded cloud of needle tufts, each a burst of needles in every direction, the back ones dim
function tufts(seed, o) {
  const T = new Tile(), R = rng(seed);
  for (const [share, reach, up, lo, hi] of [[0.44, 1.0, 0.02, 0.46, 0.60], [0.34, 0.8, -0.01, 0.64, 0.82], [0.22, 0.58, -0.05, 0.84, 1.02]]) {
    const n = Math.max(3, Math.round(o.n * share)), pts = [];
    for (let i = 0; i < n; i++) {
      let best = null, bd = -1;
      for (let j = 0; j < 9; j++) {
        const a = R() * Math.PI * 2, d = Math.sqrt(R()) * o.r * reach;
        const q = [0.5 + Math.cos(a) * d * 1.08, 0.5 + up + Math.sin(a) * d * 0.86];
        const m = pts.reduce((v, p) => Math.min(v, Math.hypot(p[0] - q[0], p[1] - q[1])), 9);
        if (m > bd) { bd = m; best = q; }
      }
      pts.push(best);
    }
    pts.sort((p, q) => q[1] - p[1]);
    for (const [x, y] of pts) {
      T.twig(mix(0.5, x, 0.45), mix(0.62, y, 0.45), x, y, 0.006, 0.0035, 0.4);
      const face = Math.atan2(y - 0.66, x - 0.5), id = R();
      for (let i = 0; i < o.each; i++) {
        const q = i / o.each, a = face + (R() - 0.5) * mix(6.1, 2.2, q), nl = o.needle * mix(1, 0.6, q) * (0.78 + 0.4 * R());
        const lift = 0.94 - 0.14 * Math.sin(a);   // needles that point up catch the sky
        T.leaf(x, y, a, nl, o.thick, 'needle', mix(lo, hi, 0.35 + 0.5 * q + 0.15 * R()) * lift, clamp(id + 0.2 * (R() - 0.5)), { shadow: 0.9, bend: (R() - 0.5) * 0.16 });
      }
    }
  }
  return T;
}

// Hanging strands, tied at the top edge, long narrow leaves all the way down
function strands(seed, o) {
  const T = new Tile(), R = rng(seed);
  for (let l = 0; l < 2; l++) {
    for (let i = 0; i < o.n; i++) {
      let x = 0.09 + 0.82 * (i + 0.2 + 0.6 * R()) / o.n, y = 0.004;
      const L = (0.62 + 0.36 * R()) * (l ? 0.86 : 1), lean = (R() - 0.5) * 0.11, ph = R() * 6.28, steps = Math.round(L / 0.021);
      for (let j = 0; j < steps; j++) {
        const t = j / steps, nx = x + (lean + 0.05 * Math.cos(ph + t * 5)) * L / steps, ny = y + L / steps;
        T.twig(x, y, nx, ny, 0.0026, 0.0022, 0.46);
        x = nx; y = ny;
        const side = j & 1 ? 1 : -1, a = Math.PI / 2 - side * (0.38 + 0.3 * R());
        const len = o.len * mix(1, 0.7, t) * (0.8 + 0.4 * R());
        T.leaf(x, y, a, len, len * 0.125, 'pointed', mix(0.55, 0.74, R()) + l * 0.2, R(), { shadow: 0.8, bend: side * 0.06 });
      }
    }
  }
  return T;
}

const oval = { kind: 'oval', wid: 0.33, len: 0.138, r: 0.410, n: 168, jit: 1.7, ragged: 0.16, veins: true };
const TILES = [
  () => clump(11, oval),
  () => clump(23, { ...oval, n: 118, r: 0.415, ragged: 0.28, len: 0.146, jit: 2.0 }),
  () => clump(37, { ...oval, kind: 'round', wid: 0.42, len: 0.126, n: 140, r: 0.375, ragged: 0.28, veins: true, jit: 2.0 }),
  () => clump(41, { ...oval, kind: 'pointed', wid: 0.25, len: 0.17, n: 150, ragged: 0.20 }),
  () => sprays(53, { n: 6, reach: 0.72, len: 0.076, wid: 0.44, kind: 'toothed' }),
  () => twigs(59),
  () => clump(61, { ...oval, lobed: true, len: 0.175, n: 112, r: 0.40, ragged: 0.18 }),
  () => clump(67, { ...oval, fan: true, len: 0.142, n: 128, r: 0.365, ragged: 0.30, jit: 2.0 }),
  () => bough(71, { pairs: 9, wide: 0.45, needle: 0.030, thick: 0.0042, dens: 88, sway: 0.03 }),
  () => bough(73, { pairs: 7, wide: 0.43, needle: 0.032, thick: 0.0044, dens: 84, sway: -0.05 }),
  () => tufts(79, { n: 34, r: 0.33, each: 44, needle: 0.125, thick: 0.0044 }),
  () => tufts(83, { n: 62, r: 0.37, each: 30, needle: 0.075, thick: 0.0046 }),
  () => strands(89, { n: 11, len: 0.10 }),
  () => strands(97, { n: 8, len: 0.108 }),
  () => blossoms(101, { len: 0.118, n: 230, r: 0.410, ragged: 0.10 }),
  () => clump(103, { ...oval, kind: 'oval', wid: 0.36, len: 0.118, n: 210, r: 0.42, ragged: 0.18, veins: true }),
];

// supersampled tile -> CELL² of [R, G, B, A] floats, colour weighted by coverage
function shrink(T) {
  const o = new Float32Array(CELL * CELL * 4);
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    let r = 0, g = 0, b = 0, a = 0;
    for (let j = 0; j < SS; j++) for (let i = 0; i < SS; i++) {
      const k = (y * SS + j) * W + x * SS + i;
      if (T.a[k]) { r += T.s[k]; g += T.m[k]; b += T.b[k]; a++; }
    }
    const q = (y * CELL + x) * 4;
    if (a) { o[q] = r / a; o[q + 1] = g / a; o[q + 2] = b / a; o[q + 3] = a / (SS * SS); }
  }
  return o;
}
// spread colour into the empty texels, so filtering at an edge never pulls in black
function bleed(o, n, passes) {
  let have = new Uint8Array(n * n);
  for (let i = 0; i < n * n; i++) have[i] = o[i * 4 + 3] > 0 ? 1 : 0;
  for (let p = 0; p < passes; p++) {
    const next = have.slice();
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
      const i = y * n + x; if (have[i]) continue;
      let r = 0, g = 0, b = 0, c = 0;
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const u = x + dx, v = y + dy; if (u < 0 || v < 0 || u >= n || v >= n) continue;
        const k = v * n + u; if (!have[k]) continue;
        r += o[k * 4]; g += o[k * 4 + 1]; b += o[k * 4 + 2]; c++;
      }
      if (c) { o[i * 4] = r / c; o[i * 4 + 1] = g / c; o[i * 4 + 2] = b / c; next[i] = 1; }
    }
    have = next;
  }
}
function half(o, n) {
  const h = n >> 1, d = new Float32Array(h * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < h; x++) {
    let r = 0, g = 0, b = 0, a = 0, w = 0;
    for (const [i, j] of [[0, 0], [1, 0], [0, 1], [1, 1]]) {
      const k = ((y * 2 + j) * n + x * 2 + i) * 4, c = o[k + 3] + 1e-4;
      r += o[k] * c; g += o[k + 1] * c; b += o[k + 2] * c; w += c; a += o[k + 3];
    }
    const q = (y * h + x) * 4; d[q] = r / w; d[q + 1] = g / w; d[q + 2] = b / w; d[q + 3] = a / 4;
  }
  return d;
}
const share = (o, n, k) => { let c = 0; for (let i = 0; i < n * n; i++) if (o[i * 4 + 3] * k > CUT) c++; return c / (n * n); };

// one tile's whole mip chain, as bytes per level
function levels(i) {
  let o = shrink(TILES[i]()), n = CELL;
  bleed(o, n, 14);
  const want = share(o, n, 1), out = [];
  for (;; o = half(o, n), n >>= 1) {
    let k = 1;
    if (n < CELL && n >= 2) {   // the alpha gain that keeps the level's covered share
      let lo = 0.25, hi = 6;
      for (let s = 0; s < 18; s++) { k = (lo + hi) / 2; if (share(o, n, k) < want) lo = k; else hi = k; }
    }
    const px = new Uint8Array(n * n * 4);
    for (let q = 0; q < n * n * 4; q += 4) {
      for (let c = 0; c < 3; c++) px[q + c] = Math.round(clamp(o[q + c] * (c === 0 ? 0.88 : 1)) * 255);
      px[q + 3] = Math.round(clamp(o[q + 3] * k) * 255);
    }
    out.push(px);
    if (n === 1) return out;
  }
}
if (!isMainThread) {
  for (const i of workerData) parentPort.postMessage([i, levels(i)]);
  process.exit(0);
}

const size = CELL * N, H = size * 2 - 1, img = new Uint8Array(size * H * 4), t0 = Date.now(), THREADS = 6;
await Promise.all(Array.from({ length: THREADS }, (_, t) => new Promise((done, fail) => {
  const w = new Worker(fileURLToPath(import.meta.url), { workerData: TILES.map((_, i) => i).filter((i) => i % THREADS === t) });
  w.on('message', ([i, chain]) => {
    let n = CELL, y0 = 0, full = size;
    for (const px of chain) {
      const ox = (i % N) * n, oy = y0 + Math.floor(i / N) * n;
      for (let y = 0; y < n; y++) img.set(px.subarray(y * n * 4, (y + 1) * n * 4), ((oy + y) * size + ox) * 4);
      n >>= 1; y0 += full; full >>= 1;
    }
  });
  w.on('error', fail); w.on('exit', done);
})));
function png(w, h, data) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) Buffer.from(data.buffer, data.byteOffset + y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
  const chunk = (tag, body) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(body.length);
    const tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]), crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
    return Buffer.concat([len, tb, crc]);
  };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}
writeFileSync(OUT, png(size, H, img));
console.log(`canopy_atlas.png ${size} x ${H}, ${((Date.now() - t0) / 1000).toFixed(1)} s`);
