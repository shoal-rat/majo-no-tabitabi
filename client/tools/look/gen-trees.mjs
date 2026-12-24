// The trees and shrubs: trunks with real limbs, crowns built from rounded masses of leaf cards (render/crown.gdshader).
//   node tools/look/gen-trees.mjs
// Output: data/flora/trees.bin (raw vertex arrays) + data/flora/trees.json (offsets, crown boxes, the recipe's looks).
// systems/world/tree_kit.gd turns them into meshes and hands them to the streamed world: every baked tree keeps its
// place, scale and tint and gets the new body. Model space: y up, the root at y 0, metres before the instance's scale.
//
// A crown is a set of "puffs" (ellipsoids) on limbs. Leaf cards cover the outside of every puff. Per card:
//   VERTEX the card's centre (all four corners; fixed bough cards: the corner itself), UV its atlas tile, UV2 the
//   corner's offset in the card's own plane (m; 0 on fixed cards), CUSTOM0 (sky light reaching it, height in the crown,
//   a number per card, rank), CUSTOM1 (its puff's centre, growth). rank: 1 = the few cards that stay when the tree is far
//   away and grow by "growth" while the others (rank < 1, in random order) shrink to nothing: one continuous level of
//   detail, and the far mesh is exactly its end state.
import { writeFileSync, mkdirSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const OUT = resolve(here, '../../data/flora');

export const rng = (seed) => () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const had = (a, b) => [a[0] * b[0], a[1] * b[1], a[2] * b[2]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const len = (a) => Math.hypot(a[0], a[1], a[2]);
const norm = (a) => mul(a, 1 / Math.max(len(a), 1e-9));
const lerp = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];
const TAU = Math.PI * 2, GOLD = Math.PI * (3 - Math.sqrt(5));

class Mesh {
  constructor() { this.p = []; this.n = []; this.uv = []; this.uv2 = []; this.c0 = []; this.c1 = []; this.i = []; }
  get count() { return this.p.length / 3; }
  vert(p, n, uv, uv2 = [0, 0], c0 = [1, 1, 0, 1], c1 = [0, 0, 0, 1]) {
    this.p.push(...p); this.n.push(...n); this.uv.push(...uv); this.uv2.push(...uv2);
    this.c0.push(...c0.map((v) => Math.round(clamp(v) * 255))); this.c1.push(...c1);
    return this.count - 1;
  }
  quad(a, b, c, d) { this.i.push(a, b, c, a, c, d); }
}

// ---- light: how much of the sky a point sees through the puffs ---------------------------------------------------
const SKY = Array.from({ length: 30 }, (_, i) => {   // cosine-weighted directions of the upper half and a little below
  const y = 1 - (i + 0.5) / 30 * 1.22, r = Math.sqrt(Math.max(0, 1 - y * y));
  return { d: [Math.cos(i * GOLD) * r, y, Math.sin(i * GOLD) * r], w: Math.max(0.10, y * 0.8 + 0.25) };
});
const SKY_W = SKY.reduce((s, k) => s + k.w, 0);
function sky(p, puffs, sigma) {
  let sum = 0;
  for (const { d, w } of SKY) {
    let path = 0;
    for (const q of puffs) {
      const o = [(p[0] - q.c[0]) / q.r[0], (p[1] - q.c[1]) / q.r[1], (p[2] - q.c[2]) / q.r[2]];
      const e = [d[0] / q.r[0], d[1] / q.r[1], d[2] / q.r[2]];
      const a = dot(e, e), b = dot(o, e), c = dot(o, o) - 1, h = b * b - a * c;
      if (h <= 0) continue;
      const s = Math.sqrt(h), t1 = Math.max(0, (-b + s) / a), t0 = Math.max(0, (-b - s) / a);
      path += (t1 - t0) / ((q.r[0] + q.r[1] + q.r[2]) / 3);
    }
    sum += w * Math.exp(-sigma * path);
  }
  return sum / SKY_W;
}

// ---- wood --------------------------------------------------------------------------------------------------------
// a tapered tube through points [x, y, z, radius]; ring normals follow the taper
function tube(M, pts, sides, o = {}) {
  let up = norm(sub(pts[1], pts[0])), side = norm(cross(up, Math.abs(up[0]) > 0.8 ? [0, 0, 1] : [1, 0, 0])), v = 0, prev = -1;
  for (let k = 0; k < pts.length; k++) {
    const a = pts[Math.max(0, k - 1)], b = pts[Math.min(pts.length - 1, k + 1)];
    up = norm(sub(b, a));
    side = norm(sub(side, mul(up, dot(side, up))));
    const fwd = cross(up, side), at = pts[k], slope = (a[3] - b[3]) / Math.max(1e-4, len(sub(b, a)));
    if (k) v += len(sub(at, pts[k - 1]));
    const first = M.count;
    for (let s = 0; s <= sides; s++) {
      const ang = s / sides * TAU, dir = add(mul(side, Math.cos(ang)), mul(fwd, Math.sin(ang)));
      const r = at[3] * (o.flute ? o.flute(ang, at[1], k) : 1);
      const p = add(at, mul(dir, r)), n = norm(add(dir, mul(up, slope)));
      M.vert(p, n, [s / sides * (o.turns ?? 1), v / 1.6], [o.ao ? o.ao(p, n) : 1, o.deep ? o.deep(p) : 0]);
    }
    if (prev >= 0) for (let s = 0; s < sides; s++) M.quad(prev + s, first + s, first + s + 1, prev + s + 1);
    prev = first;
  }
  if (o.cap) {   // a closed tip
    const c = M.vert(add(pts.at(-1), mul(up, pts.at(-1)[3])), up, [0.5, v / 1.6], [1, 0]);
    for (let s = 0; s < sides; s++) M.i.push(prev + s, c, prev + s + 1);
  }
}
const bez = (a, b, c, d, t) => {
  const u = 1 - t;
  return add(add(mul(a, u * u * u), mul(b, 3 * u * u * t)), add(mul(c, 3 * u * t * t), mul(d, t * t * t)));
};

// The bole's top: it runs on, thinning, into the middle of the crown, so nowhere under the leaves does it end like a post.
const boleTop = (sp) => sp.trunk.top ?? sp.C[1] + 0.12 * sp.R[1], boleTip = (sp) => sp.trunk.tip ?? 0.22;

// A tree's wood from one plan: "wood" for the trees close by (roots that grow out of the bole, forked limbs) and
// "trunk", a tenth of its triangles on the same lines, for all the others.
function timber(sp, puffs, R) {
  const t = sp.trunk, r = t.r, top = boleTop(sp), k1 = R() * TAU, k2 = R() * TAU, n = t.roots ?? 5;
  const near = new Mesh(), lite = new Mesh(), grain = t.grain ?? 1, turns = Math.max(1, Math.round(r * 1.2 * TAU / grain));   // grain: how much larger than life the bark is painted
  const bendX = (t.bend ?? 0.25) * Math.cos(k1), bendZ = (t.bend ?? 0.25) * Math.sin(k1);
  const spine = (y) => {
    const u = clamp(y / top);
    return [bendX * Math.sin(u * 2.6) * u + sp.C[0] * u * u, y, bendZ * Math.sin(u * 2.2 + 0.4) * u + sp.C[2] * u * u];
  };
  const taper = (y) => r * mix(1, boleTip(sp), Math.pow(clamp(y / top), 0.85));
  const shade = (p) => clamp(0.34 + 0.72 * sky(p, puffs, 0.62));
  // how deep in the crown a point stands: there the wood runs into dusk, else it would look sawn off at the lowest leaves
  const deep = (p) => smooth(1.12, 0.62, Math.hypot(...[0, 1, 2].map((i) => (p[i] - sp.C[i]) / sp.R[i])));

  // the bole: rings of four points per root low down, two per root above; the roots are ridges of the same skin
  const roots = Array.from({ length: n }, (_, i) => ({ a: k2 + (i + (R() - 0.5) * 0.42) / n * TAU, len: (0.50 + 0.48 * R()) * (t.flare ?? 0.6) / 0.6 * (r > 0.4 ? 0.78 : 1) }));
  const cols = [];
  for (let i = 0; i < n; i++) {
    const p = roots[i], q = i + 1 < n ? roots[i + 1] : { a: roots[0].a + TAU, len: roots[0].len };
    for (const k of [0, 1, 2, 3]) cols.push({ p, q, k, a: mix(p.a, q.a, k / 4), len: k < 2 ? p.len : k > 2 ? q.len : (p.len + q.len) / 2 });
  }
  cols.push({ ...cols[0], p: { ...cols[0].p, a: cols[0].p.a + TAU }, a: cols[0].a + TAU });
  // low down the two flanks of a root close in on its ridge, so it stays a slender root however far out it runs
  const turn = (c, h) => { const f = mix(0.085, 0.24, smooth(0.0, 1.3, h)); return mix(c.p.a, c.q.a, [0, f, 0.5, 1 - f][c.k]); };
  const ridge = (c, h) => [1, 1, 0, 1][c.k] * (c.k ? mix(0.62, 0.34, smooth(0.0, 1.0, h)) : 1);
  const point = (c, h, soft = 1) => {   // h = height / r; soft: how far the roots stand out
    const y = h * r, base = taper(Math.max(0, y)), lift = Math.max(0, h);
    const low = base * (1 + 0.24 * Math.exp(-lift / 0.8) - 0.05 * Math.exp(-lift / 6));
    const high = base * (1.04 + 0.04 * Math.exp(-lift / 6)) + r * c.len * soft * clamp(-Math.log((Math.max(h, 0.02) + 0.17) / 1.45), 0, 2.1);
    const ang = turn(c, h), d = mix(low, high, ridge(c, h)) * (h < -1.2 ? (t.deep ? 0.40 : 0.66) : h < -0.3 ? 0.97 : 1) * (1 + 0.035 * Math.cos(ang * 3 + y * 1.7 + k1)), o = spine(Math.max(0, y));
    return [o[0] + Math.cos(ang) * d, y, o[2] + Math.sin(ang) * d];
  };
  const skin = (M, rows, soft = 1) => {   // rows of columns, bottom to top; smooth normals over the whole skin
    const first = M.count, grid = [], acc = new Map(), key = (p) => p.map((v) => Math.round(v * 2e3)).join();
    for (const { h, step } of rows) {
      const line = [];
      for (let c = 0; c < cols.length; c += step) line.push({ c, p: point(cols[c], h, soft) });
      grid.push(line);
    }
    // texture height: metres along each column, from the first ring above the roots
    const bend = rows.findIndex((o) => o.step === 2);
    grid.forEach((line, j) => line.forEach((v) => { v.v = 0; }));
    for (let j = bend + 1; j < grid.length; j++) grid[j].forEach((v, i) => { v.v = grid[j - 1][i].v + len(sub(v.p, grid[j - 1][i].p)); });
    for (let j = bend - 1; j >= 0; j--) grid[j].forEach((v, i) => {
      const up = grid[j + 1], o = rows[j].step === rows[j + 1].step ? up[i] : up[Math.min(up.length - 1, Math.round(i / 2))];
      v.v = o.v - len(sub(v.p, o.p));
    });
    const tris = [], face = (a, b, c) => {
      tris.push([a, b, c]);
      const m = cross(sub(b.p, a.p), sub(c.p, a.p));
      for (const q of [a, b, c]) { const k = key(q.p); acc.set(k, add(acc.get(k) ?? [0, 0, 0], m)); }
    };
    for (let j = 0; j + 1 < grid.length; j++) {
      const lo = grid[j], hi = grid[j + 1];
      if (lo.length === hi.length) for (let i = 0; i + 1 < lo.length; i++) { face(lo[i], hi[i], hi[i + 1]); face(lo[i], hi[i + 1], lo[i + 1]); }
      else for (let i = 0; i + 1 < hi.length; i++) { face(lo[i * 2], hi[i], lo[i * 2 + 1]); face(lo[i * 2 + 1], hi[i], hi[i + 1]); face(lo[i * 2 + 1], hi[i + 1], lo[i * 2 + 2]); }
    }
    for (const line of grid) for (const v of line) {
      let m = norm(acc.get(key(v.p)) ?? [0, 1, 0]);
      const o = spine(Math.max(0, v.p[1]));
      if (m[0] * (v.p[0] - o[0]) + m[2] * (v.p[2] - o[2]) < 0) m = mul(m, -1);
      v.i = M.vert(v.p, m, [(cols[v.c].a - cols[0].a) / TAU * turns, v.v / 1.6 / (t.long ?? grain)], [shade(v.p) * mix(0.55, 1, smooth(-0.05, r * 1.5, v.p[1])), deep(v.p)]);
    }
    for (const f of tris) M.i.push(f[0].i, f[1].i, f[2].i);
    return first;
  };
  const segs = t.segs ?? 5, rows = [-(t.deep ?? 1.4), -0.45, 0.03, 0.22, 0.6, 1.15].map((h) => ({ h, step: 1 }));
  for (let i = 0; i <= segs; i++) rows.push({ h: mix(2.1, top / r, Math.pow(i / segs, 0.95)), step: 2 });
  skin(near, rows);
  const cap = (M, at, rad) => { const c = M.vert(add(at, [0, rad * 0.9, 0]), [0, 1, 0], [0.5, top / 1.6], [shade(at), 1]); return c; };
  { const at = spine(top), ring = near.count - ((cols.length - 1) / 2 + 1), c = cap(near, at, taper(top)); for (let i = 0; i < (cols.length - 1) / 2; i++) near.i.push(ring + i, c, ring + i + 1); }
  const flare = 1 + 0.9 * (t.flare ?? 0.6);
  if (t.stout) skin(lite, [-(t.deep ?? 1.4), 0.03, 0.5, 1.6, ...[0.28, 0.6, 1].map((u) => u * top / r)].map((h) => ({ h, step: 2 })), 0.5);   // a giant's bole stays round and rooted at any distance
  else tube(lite, [[...spine(0).map((v, i) => i === 1 ? -0.5 : v), r * flare], [...spine(r * 0.35), r * (1 + 0.45 * (t.flare ?? 0.6))], [...spine(r * 1.7), r * 1.04], [...spine(top * 0.6), taper(top * 0.6)], [...spine(top), taper(top)]], 5, { ao: shade, turns });

  for (let k = 1; k < (t.stems ?? 1); k++) {   // a clump of stems from one root
    const a = k1 + k * 2.3, dir = [Math.cos(a), 0.35, Math.sin(a)];
    const q = puffs.filter((o) => !o.core).sort((x, y) => dot(sub(y.c, sp.C), dir) - dot(sub(x.c, sp.C), dir))[0];
    const from = [Math.cos(a) * r * 0.9, -0.3, Math.sin(a) * r * 0.9], to = q.c;
    for (const [M, m, sides] of [[near, 7, 8], [lite, 3, 4]]) {
      const pts = [];
      for (let i = 0; i <= m; i++) pts.push([...bez(from, add(from, [Math.cos(a) * 0.3, to[1] * 0.35, Math.sin(a) * 0.3]), lerp(from, to, 0.62), to, i / m), r * mix(0.80, 0.2, i / m) * (i ? 1 : 1.35)]);
      tube(M, pts, sides, { ao: shade, deep });
    }
  }
  // limbs: from the bole under a puff, out and up into its middle; close by each forks into the puff's flanks
  const sprigs = [];
  const reach = [...puffs].filter((q) => q.limb !== false).sort((a, b) => b.w - a.w).slice(0, t.limbs ?? 7);
  let drawn = 0;
  for (const q of reach) {
    const flat = Math.hypot(q.c[0] - sp.C[0], q.c[2] - sp.C[2]);
    if (sp.conifer || (flat < 0.35 * q.r[0] && q.c[1] < top + 0.4 * q.r[1])) continue;
    const y0 = clamp(q.c[1] - flat * mix(0.75, 1.25, R()) * (t.rise ?? 1.15), (t.fork ?? 0.3) * top, top * 0.94);
    const a = spine(y0), r0 = taper(y0) * mix(0.42, 0.6, R()) * (t.thick ?? 1), d = sub(q.c, a), out = [d[0], 0, d[2]], end = add(a, mul(d, 0.95));
    const c1 = add(a, add(mul(out, 0.34), [0, d[1] * 0.10, 0])), c2 = add(a, add(mul(out, 0.76), [0, d[1] * 0.62, 0]));
    const m = t.limbSegs ?? 5, pts = [], L = len(d), w = r0 * 0.45 + 0.035 * L, wob = R() * TAU;
    for (let i = 0; i <= m; i++) {
      const u = i / m, e = Math.sin(u * Math.PI) * w * (0.8 + 0.4 * R());   // an elbow or two
      pts.push([...add(bez(a, c1, c2, end, u), [Math.cos(wob + u * 5) * e, Math.sin(wob * 2 + u * 6) * e * 0.6, Math.sin(wob + u * 5) * e]), r0 * mix(1, 0.13, Math.pow(u, 0.8)) * (i ? 1 : 1.35)]);
    }
    tube(near, pts, t.limbSides ?? 6, { ao: shade, deep });
    for (const u of [0.60, 0.77, 0.93]) sprigs.push([bez(a, c1, c2, end, u), q, norm([-out[2], 0, out[0]])]);
    for (const side of L > 0.9 ? [-1, 1] : []) {   // the fork
      const u = 0.42 + 0.2 * R(), from = bez(a, c1, c2, end, u), across = norm([-out[2], 0, out[0]]), rad = r0 * mix(1, 0.13, Math.pow(u, 0.8)) * 0.66;
      const to = add(q.c, had(q.r, add(mul(across, side * 0.44), [0, 0.02 + 0.22 * R(), 0]))), mid = add(lerp(from, to, 0.5), [0, -0.06 * L, 0]);
      tube(near, [[...from, rad], [...lerp(from, mid, 0.55), rad * 0.86], [...mid, rad * 0.62], [...to, rad * 0.14]], 4, { ao: shade, deep });
    }
    if (drawn++ < (t.liteLimbs ?? 5)) tube(lite, [[...a, r0], [...bez(a, c1, c2, end, 0.45), r0 * 0.56], [...bez(a, c1, c2, end, 0.92), r0 * 0.16]], 3, { ao: shade, deep });
  }
  // the engine's front face is clockwise seen from outside
  for (const M of [near, lite]) for (let i = 0; i < M.i.length; i += 3) {
    const at = (k) => M.p.slice(M.i[i + k] * 3, M.i[i + k] * 3 + 3), nn = M.n.slice(M.i[i] * 3, M.i[i] * 3 + 3);
    if (dot(cross(sub(at(1), at(0)), sub(at(2), at(0))), nn) > 0) { const k = M.i[i + 1]; M.i[i + 1] = M.i[i + 2]; M.i[i + 2] = k; }
  }
  return { wood: near, trunk: lite, sprigs, top: spine(top) };
}

// Leaves where the wood goes into the crown: small sprays on the outer half of every limb, left and right of it by turns, and
// a dim collar round the bole under the crown's middle. Without them the limbs stand bare before the leaves behind them.
function dress(sp, puffs, set, { sprigs, top }, R) {
  const lo = sp.C[1] - sp.R[1], span = 2 * sp.R[1], S = sp.card * 0.62, tile = () => TILE((sp.tiles)[Math.floor(R() * sp.tiles.length)], R() < 0.5);
  const put = (at, mass, size, dim, near) => {
    const c0 = [clamp((sky(at, puffs, sp.sigma ?? 0.8) - 0.10) / 0.62) * dim, clamp((at[1] - lo) / span), R(), 0.1 + 0.5 * R()], ro = (R() - 0.5) * 1.6, t = tile();
    card(set.near, at, mass, size, ro, t, c0, 1);
    if (near) card(set.mid, at, mass, size * 1.25, ro, t, c0, 1);
  };
  sprigs.forEach(([p, q, across], i) => {
    for (const side of i % 3 === 2 ? [-1, 1] : [i & 1 ? 1 : -1]) {
      const at = add(p, add(mul(across, side * S * (0.22 + 0.2 * R())), [0, S * (R() * 0.35 - 0.1), 0]));
      put(at, q.c, S * (0.8 + 0.4 * R()), 0.9, i % 3 > 0);
    }
  });
  if (sp.trunk.stout) return;
  const foot = Math.min(...puffs.filter((q) => !q.core).map((q) => q.c[1] - 0.55 * q.r[1])), y = Math.min(top[1] - 0.4 * S, foot + 0.35 * S), k = clamp(y / top[1]);
  for (let i = 0; i < 9; i++) {
    const a = i * GOLD, d = [Math.cos(a), 0, Math.sin(a)], w = sp.trunk.r * 0.9 + S * (0.34 + 0.22 * R());
    put([top[0] * k * k + d[0] * w, y + S * (R() - 0.35) * 0.9, top[2] * k * k + d[2] * w], [top[0] * k * k, y + 0.8, top[2] * k * k], S * (1.1 + 0.4 * R()), 0.75, i % 3 !== 2);
  }
}

// ---- crowns -----------------------------------------------------------------------------------------------------
// the masses of a crown by its habit
function puffsOf(sp, R) {
  const { C, R: E } = sp, out = [], put = (x, y, z, r, sq = sp.squash ?? 0.8, o = {}) => out.push({
    c: [C[0] + x * E[0], C[1] + y * E[1], C[2] + z * E[2]], r: [r, r * sq, r], w: r * (1 + 0.4 * (1 - Math.abs(y))), ...o });
  const m = (E[0] + E[2]) / 2, ph = R() * TAU, j = (k) => (R() - 0.5) * k;
  const ring = (n, y, rad, r, o = {}) => {
    for (let i = 0; i < n; i++) {
      const a = ph + y * 7 + (i + j(0.45)) / n * TAU;
      put(Math.cos(a) * rad * (1 + j(0.22)), y + j(0.2), Math.sin(a) * rad * (1 + j(0.22)), r * (1 + j(0.52)), (sp.squash ?? 0.8) * (1 + j(0.24)), o);
    }
  };
  const h = sp.habit;
  if (h === 'round') {          // a full egg: linden, chestnut
    put(j(0.2), 0.50, j(0.2), m * 0.50); ring(4, 0.16, 0.50, m * 0.46); ring(5, -0.24, 0.56, m * 0.44);
    put(0, -0.02, 0, m * 0.52, 0.9, { core: true });
  } else if (h === 'vase') {    // limbs that rise and open: elm
    ring(3, 0.52, 0.34, m * 0.42); ring(6, 0.18, 0.66, m * 0.36); ring(3, -0.42, 0.42, m * 0.32);
    put(0, 0.05, 0, m * 0.44, 0.9, { core: true });
  } else if (h === 'spread') {  // broad shelves with air between: oak, plane, old maple
    ring(3, 0.60, 0.26, m * 0.34); ring(6, 0.16, 0.56, m * 0.30); ring(8, -0.34, 0.76, m * 0.25);
    put(0, 0.05, 0, m * 0.36, 0.8, { core: true });
  } else if (h === 'layers') {  // flat sprays on a tall bole: beech
    put(j(0.2), 0.72, j(0.2), m * 0.34); ring(4, 0.38, 0.42, m * 0.38); ring(5, 0.0, 0.58, m * 0.37); ring(5, -0.42, 0.58, m * 0.32);
    put(0, 0.08, 0, m * 0.44, 1.2, { core: true });
  } else if (h === 'column') {  // hornbeam, ginkgo
    const n = sp.floors ?? 5;
    for (let f = 0; f < n; f++) {
      const y = mix(-0.66, 0.74, f / (n - 1)), w = Math.sqrt(Math.max(0.12, 1 - Math.pow(Math.abs(y + 0.18), 1.7)));
      if (f === n - 1) put(j(0.2), y, j(0.2), m * 0.40, 1.05);
      else ring(3, y, 0.42 * w, m * mix(0.62, 0.52, f / n) * (f % 2 ? 0.92 : 1.06), {});
    }
    put(0, -0.1, 0, m * 0.45, 1.6, { core: true });
  } else if (h === 'tiers') {   // ginkgo: broad clouds of fans on rising limbs, tier over tier, sky and limbs between them
    const n = sp.floors ?? 4;
    for (let f = 0; f < n; f++) {
      const u = f / (n - 1), w = Math.pow(Math.sin(Math.PI * mix(0.26, 0.84, u)), 0.8);
      ring(f === 0 ? 3 : f === n - 1 ? 3 : 4, mix(-0.66, 0.52, u), mix(0.62, 0.40, u) * w, m * mix(0.47, 0.40, u) * mix(0.86, 1.06, w));
    }
    put(j(0.12), 0.84, j(0.12), m * 0.36, 1.0);
    put(0, -0.05, 0, m * 0.36, 2.0, { core: true });
  } else if (h === 'weep') {    // birch: airy masses that hang and run into each other
    put(j(0.3), 0.70, j(0.3), m * 0.46, 1.25); ring(2, 0.34, 0.34, m * 0.54, { sq: 1.0 }); ring(3, -0.04, 0.46, m * 0.52); ring(4, -0.46, 0.54, m * 0.44);
    put(0, 0.05, 0, m * 0.44, 1.9, { core: true });
  } else if (h === 'dome') {    // shrubs
    put(j(0.2), 0.26, j(0.2), m * 0.56); ring(sp.lobes ?? 5, -0.18, 0.50, m * 0.50);
  } else if (h === 'cushion') { // clipped or wind-cut: hedges, heather
    const n = sp.lobes ?? 6;
    for (let i = 0; i < n; i++) put(mix(-0.62, 0.62, (i % 3) / 2) + j(0.14), j(0.26), (i < 3 ? -0.45 : 0.45) + j(0.14), m * 0.5, sp.squash ?? 0.85);
  } else if (h === 'umbrella') { // stone pine: a wide flat roof on a bare stem
    ring(3, 0.34, 0.26, m * 0.36); ring(7, -0.10, 0.66, m * 0.33);
    put(0, 0, 0, m * 0.4, 0.5, { core: true });
  } else if (h === 'clouds') {  // Scots pine: flat clouds of needles at uneven heights, open sky between them
    put(j(0.3), 0.70, j(0.3), m * 0.50, 0.62);
    for (const [y, rad, r] of [[0.42, 0.46, 0.44], [0.24, 0.50, 0.40], [-0.06, 0.62, 0.42], [-0.26, 0.58, 0.36], [-0.62, 0.66, 0.34], [-0.80, 0.60, 0.26]]) {
      const a = ph + out.length * 2.3 + j(0.7); put(Math.cos(a) * rad, y + j(0.1), Math.sin(a) * rad, m * r * (1 + j(0.2)), sp.squash * (1 + j(0.2)));
    }
    put(0, 0.2, 0, m * 0.34, 0.7, { core: true });
  } else if (h === 'giant') {   // an old cedar: a mast with clouds of needles at the ends of its limbs, tier over tier, open lower down
    const n = sp.floors ?? 8;
    for (let f = 0; f < n; f++) {
      const u = f / (n - 1), w = f === 0 ? 0.62 : mix(1.0, 0.42, Math.pow(u, 1.35)), k = f === 0 ? 2 : f < 3 ? 3 : 4;
      ring(k, mix(-0.90, 0.70, u), 0.60 * w, m * mix(0.37, 0.33, u) * mix(0.8, 1.08, w), (sp.squash ?? 0.8), {});
    }
    put(j(0.16), 0.86, j(0.16), m * 0.34, 0.95); put(j(0.3), 0.76, j(0.3), m * 0.30, 0.9);
    for (const y of [0.10, 0.36, 0.60]) put(0, y, 0, m * 0.28, 1.7, { core: true });
  } else if (h === 'fountain') { // willow
    put(j(0.15), 0.62, j(0.15), m * 0.42); ring(5, 0.36, 0.48, m * 0.38); ring(6, 0.06, 0.78, m * 0.28);
    put(0, 0.2, 0, m * 0.4, 0.8, { core: true });
  }
  return out;
}

const TILE = (t, flip) => [(t % 4) / 4, Math.floor(t / 4) / 4, flip];
// one card turned to the eye by the shader
function card(M, at, pc, size, roll, tile, c0, grow, aspect = 1) {
  const [u0, v0, flip] = tile, e = 0.0012, first = M.count, c = Math.cos(roll), s = Math.sin(roll), n = norm(sub(at, pc));
  for (const [x, y] of [[-1, 1], [1, 1], [1, -1], [-1, -1]]) {
    const ox = x * size * 0.5 * aspect, oy = y * size * 0.5, u = (flip ? -x : x) * 0.5 + 0.5, v = 0.5 - y * 0.5;
    M.vert(at, n, [u0 + mix(e, 0.25 - e, u), v0 + mix(e, 0.25 - e, v)], [ox * c - oy * s, ox * s + oy * c], c0, [...pc, grow]);
  }
  M.quad(first, first + 1, first + 2, first + 3);
}

// leaf cards over every puff; returns the mid, near and far crowns
function crown(sp, puffs, R) {
  const mid = new Mesh(), near = new Mesh(), far = new Mesh(), lo = sp.C[1] - sp.R[1], span = 2 * sp.R[1];
  const light = (p) => { const s = sky(p, puffs, sp.sigma ?? 0.8); return clamp((s - 0.10) / 0.62); };
  const tile = (list) => TILE(list[Math.floor(R() * list.length)], R() < 0.5);
  const inside = (p, q, k) => { const d = sub(p, q.c); return (d[0] / q.r[0]) ** 2 + (d[1] / q.r[1]) ** 2 + (d[2] / q.r[2]) ** 2 < k * k; };
  const roll = () => (R() - 0.5) * (sp.roll ?? 0.9);
  for (const q of puffs) {
    if (q.core) {   // a few dim cards keep the middle closed
      for (let i = 0; i < 5; i++) {
        const a = i * GOLD * 1.7, at = add(q.c, had(q.r, [Math.cos(a) * 0.4, mix(-0.5, 0.5, i / 4), Math.sin(a) * 0.4]));
        const c0 = [light(at) * 0.8, (at[1] - lo) / span, R(), i < 2 ? 1 : 0.6 + 0.3 * R()];
        card(mid, at, q.c, q.r[0] * 1.5, roll(), tile(sp.tiles), c0, 1.15);
        card(near, at, q.c, q.r[0] * 1.5, roll(), tile(sp.tiles), c0, 1);
        if (i < 2) card(far, at, q.c, q.r[0] * 1.5 * 1.15, roll(), tile(sp.tiles), c0, 1);
      }
      continue;
    }
    const seed = R() * TAU, mean = (q.r[0] * 2 + q.r[1]) / 3;
    for (const [M, S, over] of [[mid, sp.card, sp.cover ?? 1.5], [near, sp.card * (sp.fine ?? 0.68), (sp.cover ?? 1.5) * 1.12]]) {
      const n = Math.max(6, Math.round(4 * Math.PI * mean * mean * over / (S * S))), list = [];
      for (let i = 0; i < n; i++) {
        const y = 1 - (i + 0.5) / n * 2, r = Math.sqrt(1 - y * y), a = i * GOLD + seed;
        const d = [Math.cos(a) * r + (R() - 0.5) * 0.25, y + (R() - 0.5) * 0.25, Math.sin(a) * r + (R() - 0.5) * 0.25];
        const at = add(q.c, had(q.r, mul(norm(d), 0.70 + 0.16 * R())));
        if (puffs.some((o) => o !== q && inside(at, o, o.core ? 0.9 : 0.62))) continue;   // buried in a neighbour
        if (y < -0.35 && R() < 0.35) continue;                                            // the underside is thinner
        list.push([at, S * (0.84 + 0.34 * R()), y]);
      }
      const loose = Math.round(n * (sp.loose ?? 0.26));
      for (let i = 0; i < loose; i++) {   // sprays that break the outline
        const y = 0.94 - 1.5 * R(), a = R() * TAU, r = Math.sqrt(Math.max(0, 1 - y * y)), d = [Math.cos(a) * r, y, Math.sin(a) * r];
        const at = add(q.c, had(q.r, mul(d, 0.88 + 0.14 * R())));
        if (puffs.some((o) => o !== q && inside(at, o, o.core ? 1.0 : 0.86))) continue;
        list.push([at, S * (0.46 + 0.26 * R()), y]);
      }
      for (const o of puffs) {
        if (o === q || o.core) continue;
        const m = lerp(q.c, o.c, 0.5), gap = len(sub(o.c, q.c));
        if (gap > (q.r[0] + o.r[0]) * 1.25 || puffs.indexOf(o) < puffs.indexOf(q)) continue;
        const e = [(m[0] - sp.C[0]) / sp.R[0], (m[1] - sp.C[1]) / sp.R[1], (m[2] - sp.C[2]) / sp.R[2]], out = norm([e[0] / sp.R[0], e[1] / sp.R[1], e[2] / sp.R[2]]);
        const at = add(m, mul(out, Math.min(q.r[0], o.r[0]) * (0.46 + 0.16 * R())));
        list.push([at, S * (0.9 + 0.3 * R()), out[1]]);
      }
      // the cards that stay in the distance: spread over the puff, grown to close it
      const keep = Math.min(list.length, sp.farCards ?? (puffs.length > 14 ? 2 : 3)), grow = clamp(mean * 1.72 / S, 1, 2.6);
      const stay = new Set();
      for (let k = 0; k < keep; k++) {
        const want = [Math.cos(seed + k * TAU / keep), 0.25, Math.sin(seed + k * TAU / keep)];
        let best = -1, bd = -9;
        list.forEach(([at], i) => { const s = stay.has(i) ? -9 : dot(norm(sub(at, q.c)), want); if (s > bd) { bd = s; best = i; } });
        stay.add(best);
      }
      list.forEach(([at, size, y], i) => {
        const here = stay.has(i), t = tile(sp.low && y < 0.05 ? sp.low : sp.tiles), ro = roll() * (sp.low && y < 0.05 ? 0.4 : 1);
        const c0 = [light(at), (at[1] - lo) / span, R(), here ? 1 : 0.04 + 0.9 * R()];
        card(M, at, q.c, size, ro, t, c0, here ? grow : 1);
        if (M === mid && here) card(far, lerp(q.c, at, 0.82), q.c, size * grow, ro, t, c0, 1);
      });
    }
  }
  return { mid, near, far };
}

// A bough: a spray of needles along its own bent axis. NORMAL carries the axis and growth >= 4 tells the shader to turn
// the card round that axis to the eye, so no bough is ever seen as a plate from its edge. It shrinks toward its root.
function bough(M, a, out, length, width, droop, tile, c0, grow, segs) {
  const [u0, v0, flip] = tile, e = 0.0012;
  let last = -1;
  for (let k = 0; k <= segs; k++) {
    const t = k / segs, y = droop * length * (0.22 * t - t * t + 0.42 * t * t * t), dy = droop * length * (0.22 - 2 * t + 1.26 * t * t);
    const at = add(add(a, mul(out, length * t)), [0, y, 0]), axis = norm(add(mul(out, length), [0, dy, 0])), first = M.count;
    for (const x of [-1, 1]) M.vert(at, axis, [u0 + mix(e, 0.25 - e, (flip ? -x : x) * 0.5 + 0.5), v0 + mix(e, 0.25 - e, 1 - t)], [x * width * 0.5, 0],
      [c0[0] * mix(0.42, 1.08, t), c0[1], c0[2], c0[3]], [...a, 4 + grow]);
    if (last >= 0) M.quad(last, first, first + 1, last + 1);
    last = first;
  }
}
function conifer(sp, R) {
  const mid = new Mesh(), near = new Mesh(), far = new Mesh(), H = sp.H, base = sp.base, rad = sp.R[0];
  const width = (t) => rad * (Math.pow(1 - t, sp.taper ?? 0.86) * (1 - 0.22 * Math.exp(-t * 14)) + 0.03 + 0.05 * t);
  const wood = Array.from({ length: 6 }, (_, i) => { const t = i / 6; return { c: [0, mix(base, H, t + 0.06), 0], r: [width(t) * 0.8, (H - base) * 0.16, width(t) * 0.8] }; });
  const F = sp.floors, A = sp.arms, droop = sp.droop ?? 0.5, tile = (i) => TILE(sp.tiles[i % sp.tiles.length], R() < 0.5);
  for (const [M, floors, arms, segs, wide] of [[mid, F, A, 2, sp.wide ?? 0.62], [near, Math.round(F * 1.3), A + 3, 3, (sp.wide ?? 0.62) * 0.82], [far, Math.max(6, Math.round(F * 0.6)), 5, 1, 1.2]]) {
    for (let f = 0; f < floors; f++) {
      const t = Math.pow((f + 0.12) / floors, 0.94), y = mix(base, H * 0.975, t), L = width(t), n = Math.max(4, Math.round(arms * mix(1, 0.5, t))), turn = f * 2.4 + R(), step = (H - base) / floors;
      for (let i = 0; i < n; i++) {
        const a = turn + (i + (R() - 0.5) * 0.5) / n * TAU, out = [Math.cos(a), 0, Math.sin(a)], l = L * (0.80 + 0.36 * R());
        const root = [out[0] * 0.05, y + (R() - 0.5) * 0.6 * step, out[2] * 0.05], tip = add(root, mul(out, l * 0.8)), s = clamp((sky(tip, wood, 0.75) - 0.12) / 0.6);
        const stay = M !== mid || i % 2 === 0;
        bough(M, root, norm(add(out, [0, mix(sp.lift ?? 0.05, 0.55, t * t), 0])), l * 1.06, l * wide * mix(0.80, 1.12, t), droop * mix(1, 0.35, t), tile(i), [s, (y - base) / (H - base), R(), stay ? 1 : 0.25 + 0.65 * R()], M === mid && stay ? 1.3 : 1, segs);
      }
      if (M !== far || f % 2) for (let i = 0; i < (M === near ? 4 : 3); i++) {   // dim boughs hang close to the stem and shut out the sky
        const a = turn + 1 + i * TAU / (M === near ? 4 : 3), out = [Math.cos(a), 0, Math.sin(a)];
        bough(M, [0, y + step * 0.55, 0], norm(add(out, [0, -0.62, 0])), L * 0.70 + 0.12, L * 1.10 + 0.12, 0.3, tile(i), [0.26 + 0.24 * t, (y - base) / (H - base), R(), M === mid ? 0.4 + 0.5 * R() : 1], 1, 1);
      }
    }
    for (let k = 0; k < 7; k++) {   // the leader: two last whorls and a thin spike
      const a = k * 2.4 + 0.4, top = k > 5, up = k > 2 ? 1.1 : 0.62, out = top ? [0, 1, 0] : [Math.cos(a), up, Math.sin(a)], h = H * (top ? 0.062 : k > 2 ? 0.036 : 0.046);
      bough(M, [0, H * (top ? 0.930 : k > 2 ? 0.925 : 0.885), 0], norm(out), h, h * (top ? 0.40 : 0.62), 0, tile(k), [1, 1, 0.3 + 0.08 * k, 1], 1, 1);
    }
  }
  return { mid, near, far, wood };
}

// a willow's curtain: tresses, each a hanging mass of strand cards round its own axis, so light rounds every tress and
// shade falls between them. Growth < 0 tells the shader that a card turns about the vertical only.
function strands(sp, puffs, set, R) {
  const lo = sp.C[1] - sp.R[1], span = 2 * sp.R[1], n = sp.tresses ?? 27, list = [];
  for (let i = 0; i < n; i++) {
    const a = i * GOLD + 0.3, d = Math.sqrt((i + 0.75) / n) * (0.92 + 0.16 * R()), x = Math.cos(a) * d, z = Math.sin(a) * d;
    const top = sp.C[1] + sp.R[1] * (0.78 - 0.92 * d * d + (R() - 0.5) * 0.16), hem = sp.hem + (sp.C[1] - sp.hem) * (0.55 * R() * R() + 0.32 * (1 - d));
    list.push({ at: [sp.C[0] + x * sp.R[0] * 0.98, top, sp.C[2] + z * sp.R[2] * 0.98], drop: Math.max(1.0, top - hem), r: sp.R[0] * mix(0.10, 0.15, R()), a, d });
  }
  const masses = [...puffs, ...list.map((t) => ({ c: add(t.at, [0, -t.drop * 0.5, 0]), r: [t.r, t.drop * 0.5, t.r] }))];
  for (const [M, per, wide, only] of [[set.mid, 4, 1.9, 0], [set.near, 7, 1.45, 0], [set.far, 2, 2.8, 1]]) for (const t of list) for (let k = 0; k < per; k++) {
    const b = t.a + (k + 0.5 * R()) / per * TAU, ring = t.r * (k % 3 === 2 ? 0.35 : 0.8), at = add(t.at, [Math.cos(b) * ring, (R() - 0.7) * 0.22 * t.drop, Math.sin(b) * ring]);
    const drop = t.drop * mix(0.45, 1.06, Math.pow(R(), 0.7)), w = t.r * wide * (0.85 + 0.3 * R()), u = TILE(12 + (k & 1), R() < 0.5), e = 0.0012, first = M.count, id = R(), rank = M === set.mid ? (k < 2 ? 1 : 0.1 + 0.8 * R()) : 1;
    for (const [x, v] of [[-1, 0], [1, 0], [1, 1], [-1, 1]]) {
      const p = add(at, [0, -v * drop, 0]), s = clamp((sky(add(p, [Math.cos(b) * 0.25, 0.1, Math.sin(b) * 0.25]), masses, 0.62) - 0.08) / 0.6);
      M.vert(p, norm([Math.cos(b), 0.3, Math.sin(b)]), [u[0] + mix(e, 0.25 - e, (u[2] ? -x : x) * 0.5 + 0.5), u[1] + mix(e, 0.25 - e, v)], [x * w * 0.5, 0],
        [s, (p[1] - lo) / span, id, rank], [t.at[0], p[1] - 0.12, t.at[2], rank === 1 && M === set.mid ? -1.5 : -1]);
    }
    M.quad(first, first + 1, first + 2, first + 3);
  }
}

// The smallest body, for trees too far for single masses: one card per mass (at most twelve), or the whole outline of a
// conifer on one upright card.
function speck(sp, puffs, far) {
  const M = new Mesh(), lo = sp.C[1] - sp.R[1], span = 2 * sp.R[1];
  if (sp.conifer) {
    const H = sp.H - sp.base * 0.8, W = sp.R[0] * 2.35;
    for (const [k, w, h, y0, tile] of [[0, 1, 1, 0, sp.tiles[0]], [1, 1.12, 0.62, 0, sp.tiles[1]]]) {
      const u = TILE(tile, k === 1), e = 0.0012, first = M.count;
      for (const [x, v] of [[-1, 0], [1, 0], [1, 1], [-1, 1]]) M.vert([0, sp.base * 0.8 + y0 + (1 - v) * H * h, 0], [0, 0.4, 1], [u[0] + mix(e, 0.25 - e, (u[2] ? -x : x) * 0.5 + 0.5), u[1] + mix(e, 0.25 - e, v)],
        [x * W * w * 0.5, 0], [mix(0.45, 0.95, 1 - v), 1 - v, 0.3 + 0.4 * k, 1], [0, sp.base + (1 - v) * H * h - 0.8, 0, -1]);
      M.quad(first, first + 1, first + 2, first + 3);
    }
    return M;
  }
  let list = puffs.filter((q) => !q.core);
  const most = sp.weeping ? 7 : 11;
  if (list.length > most) {   // spread picks, grown to cover for the others
    const pick = [list.reduce((a, b) => (b.w > a.w ? b : a))];
    while (pick.length < most) pick.push(list.filter((q) => !pick.includes(q)).reduce((a, b) => { const f = (q) => Math.min(...pick.map((o) => len(sub(o.c, q.c)))); return f(b) > f(a) ? b : a; }));
    const g = Math.pow(list.length / most, 0.4); list = pick.map((q) => ({ ...q, r: mul(q.r, g) }));
  }
  const R = rng(sp.seed + 5), light = (p) => clamp((sky(p, puffs, sp.sigma ?? 0.8) - 0.10) / 0.62);
  for (const q of list) {
    const at = add(q.c, [0, q.r[1] * 0.12, 0]), size = (q.r[0] * 2 + q.r[1]) / 3 * 2.35;
    card(M, at, add(q.c, [0, -q.r[1] * 0.5, 0]), size, (R() - 0.5) * 0.9, TILE(sp.tiles[0], R() < 0.5), [light(add(q.c, [0, q.r[1] * 0.6, 0])), (at[1] - lo) / span, R(), 1], 1);
  }
  if (sp.weeping) for (let k = 0; k < 6; k++) {
    const a = k * TAU / 6 + 0.4, at = [sp.C[0] + Math.cos(a) * sp.R[0] * 0.72, sp.C[1] + 0.2, sp.C[2] + Math.sin(a) * sp.R[2] * 0.72], drop = at[1] - sp.hem - 0.3, w = sp.R[0] * 0.95, u = TILE(12, k & 1), e = 0.0012, first = M.count;
    for (const [x, v] of [[-1, 0], [1, 0], [1, 1], [-1, 1]]) M.vert(add(at, [0, -v * drop, 0]), norm([Math.cos(a), 0.3, Math.sin(a)]), [u[0] + mix(e, 0.25 - e, (u[2] ? -x : x) * 0.5 + 0.5), u[1] + mix(e, 0.25 - e, v)], [x * w * 0.5, 0], [mix(0.75, 0.5, v), (at[1] - v * drop - lo) / span, R(), 1], [sp.C[0], at[1] - v * drop - 0.4, sp.C[2], -1]);
    M.quad(first, first + 1, first + 2, first + 3);
  }
  return M;
}

// ---- species ----------------------------------------------------------------------------------------------------
// C, R: crown centre and radii; card: leaf card size (m, before scale); tiles: tools/look/gen-canopy.mjs; bark: sRGB
const OVAL = [0, 1], ROUND = [2, 0], LONG = [3, 1], SPRAY = [4], LOBED = [6], FAN = [7], FIR = [8, 9], PINE = [10, 11];
export const SPECIES = {
  broad1: { seed: 3, habit: 'round', C: [0, 4.6, 0.1], R: [3.15, 2.85, 3.0], card: 1.4, tiles: OVAL, bark: '#7a5f4b', trunk: { r: 0.27, limbs: 7 } },
  broad2: { seed: 8, habit: 'vase', C: [0.2, 5.2, 0], R: [3.85, 2.95, 3.3], card: 1.45, tiles: OVAL, bark: '#74604f', trunk: { r: 0.30, limbs: 9, fork: 0.26, rise: 1.25 } },
  broad3: { seed: 14, habit: 'spread', C: [0, 7.3, 0], R: [5.4, 2.9, 4.6], card: 1.65, tiles: [0, 1, 3], squash: 0.66, bark: '#86705a', trunk: { r: 0.44, limbs: 11, fork: 0.3, sides: 11, bend: 0.45 } },
  broad4: { seed: 21, habit: 'round', C: [0, 4.75, 0], R: [3.05, 3.1, 2.95], card: 1.4, tiles: [3, 0], squash: 0.88, bark: '#6f5646', trunk: { r: 0.30, limbs: 7 } },
  broad5: { seed: 27, habit: 'column', C: [0, 5.2, 0], R: [2.2, 3.8, 2.1], card: 1.3, tiles: ROUND, bark: '#7d6a59', trunk: { r: 0.26, limbs: 9, rise: 1.7, bend: 0.12 } },
  beech: { seed: 33, habit: 'layers', C: [0, 5.1, 0], R: [2.75, 2.75, 2.55], card: 0.82, tiles: ROUND, squash: 0.62, cover: 1.35, bark: '#8d8478', trunk: { r: 0.21, limbs: 12, flare: 0.95, bend: 0.12, rise: 1.2 } },
  oak: { seed: 41, habit: 'spread', C: [0, 6.6, 0], R: [6.6, 3.2, 6.0], card: 1.42, tiles: OVAL, squash: 0.7, cover: 1.3, fine: 0.74, bark: '#6b5747', trunk: { r: 0.62, limbs: 14, fork: 0.24, sides: 13, segs: 6, limbSides: 7, limbSegs: 6, bend: 0.3, thick: 1.15 } },
  hawthorn: { seed: 47, habit: 'vase', C: [0, 3.7, 0], R: [2.9, 1.75, 2.75], card: 1.05, tiles: [14], bark: '#6a4f43', trunk: { r: 0.20, limbs: 9, fork: 0.2, bend: 0.4 } },
  apple: { seed: 53, habit: 'round', C: [0, 2.95, 0], R: [2.35, 1.45, 2.2], card: 1.0, tiles: OVAL, bark: '#76604c', fruit: { n: 26, r: 0.075 }, trunk: { r: 0.18, limbs: 7, fork: 0.22, bend: 0.35 } },
  birch: { seed: 59, habit: 'weep', C: [0, 6.3, 0], R: [2.35, 3.8, 2.25], card: 1.12, tiles: ROUND, low: SPRAY, cover: 1.45, bark: '#efe9dc', trunk: { r: 0.165, limbs: 8, flare: 0.45, rise: 1.6, bend: 0.3, limbSides: 4, stems: 2, roots: 4 } },
  ginkgo1: { seed: 63, habit: 'tiers', floors: 4, C: [0, 7.0, 0], R: [2.7, 4.1, 2.6], card: 1.3, tiles: FAN, squash: 0.68, bark: '#8b7a64', trunk: { r: 0.25, limbs: 11, rise: 1.8, bend: 0.12 } },
  ginkgo2: { seed: 71, habit: 'tiers', floors: 5, C: [0, 8.1, 0], R: [2.9, 5.0, 2.8], card: 1.35, tiles: FAN, squash: 0.72, bark: '#8b7a64', trunk: { r: 0.27, limbs: 12, rise: 1.8, bend: 0.1 } },
  maple1: { seed: 77, habit: 'spread', C: [0, 5.7, 0], R: [5.0, 2.8, 5.2], card: 1.6, tiles: LOBED, squash: 0.6, bark: '#7b6455', trunk: { r: 0.38, limbs: 11, fork: 0.26, bend: 0.5 } },
  maple2: { seed: 83, habit: 'round', C: [0, 5.05, 0], R: [3.0, 2.9, 2.95], card: 1.45, tiles: LOBED, bark: '#7b6455', trunk: { r: 0.29, limbs: 7 } },
  maple3: { seed: 89, habit: 'vase', C: [0, 4.65, 0], R: [3.2, 2.55, 3.2], card: 1.4, tiles: LOBED, squash: 0.7, bark: '#7b6455', trunk: { r: 0.28, limbs: 9, fork: 0.25, bend: 0.35 } },
  willow1: { seed: 97, habit: 'fountain', C: [0, 4.5, 0], R: [3.4, 2.4, 3.2], card: 1.3, tiles: LONG, hem: 0.9, weeping: true, bark: '#76684f', trunk: { r: 0.36, limbs: 11, fork: 0.3, bend: 0.5, thick: 1.1 } },
  willow2: { seed: 101, habit: 'fountain', C: [0.2, 4.7, 0], R: [3.8, 2.5, 3.3], card: 1.35, tiles: LONG, hem: 0.7, weeping: true, bark: '#76684f', trunk: { r: 0.38, limbs: 11, fork: 0.28, bend: 0.65, thick: 1.1 } },
  pine1: { seed: 107, conifer: true, H: 8.2, base: 0.55, R: [2.35, 3.7, 2.35], C: [0, 4.4, 0], floors: 11, arms: 11, taper: 0.92, droop: 0.55, wide: 0.84, tiles: FIR, bark: '#6d5444', trunk: { r: 0.24 } },
  pine2: { seed: 113, conifer: true, H: 11.6, base: 1.3, R: [1.95, 5.2, 1.95], C: [0, 6.4, 0], floors: 15, arms: 8, taper: 0.80, droop: 1.25, lift: 0.22, wide: 0.92, tiles: FIR, bark: '#6a5143', trunk: { r: 0.29 } },
  pine3: { seed: 127, habit: 'clouds', evergreen: true, C: [0.25, 7.3, 0], R: [2.7, 2.5, 2.6], card: 1.12, tiles: PINE, squash: 0.52, cover: 1.75, bark: '#a86a48', trunk: { r: 0.29, limbs: 8, fork: 0.42, rise: 0.7, bend: 0.62, flare: 0.5, limbSides: 5 } },
  // new silhouettes for the regions (systems/world/regions.gd swaps them in): none of them is in the bake
  stonepine: { seed: 131, habit: 'umbrella', evergreen: true, C: [0.5, 8.6, 0.1], R: [4.2, 1.75, 4.0], card: 1.35, tiles: PINE, squash: 0.58, cover: 1.7, bark: '#a06c4e', trunk: { r: 0.30, limbs: 10, fork: 0.62, rise: 0.8, bend: 0.75, flare: 0.5 } },
  poplar: { seed: 137, habit: 'column', floors: 7, C: [0, 7.0, 0], R: [1.5, 6.1, 1.45], card: 1.1, tiles: [3, 0], squash: 1.7, bark: '#8d8272', trunk: { r: 0.24, limbs: 10, rise: 2.6, bend: 0.06 } },
  // in metres, not in the bake's small measure: the giants of the Hollow Cedars, and scaled down their young
  cedar: { seed: 191, habit: 'giant', evergreen: true, floors: 9, C: [0, 31.5, 0], R: [7.4, 16.8, 7.2], card: 3.3, tiles: [10, 8, 11], squash: 0.66, cover: 1.42, farCards: 2, loose: 0.34, bark: '#7e5a47',
    trunk: { r: 1.55, tip: 0.17, top: 45.5, limbs: 22, liteLimbs: 9, fork: 0.32, rise: 0.42, thick: 0.72, flare: 0.72, deep: 3.4, grain: 2, long: 2.6, stout: true, roots: 8, bend: 0.55, segs: 8, limbSides: 6, limbSegs: 5 } },
  cherry: { seed: 139, habit: 'spread', C: [0, 5.0, 0], R: [4.4, 2.4, 4.1], card: 1.3, tiles: [14], squash: 0.66, cover: 1.6, bark: '#5d4038', trunk: { r: 0.34, limbs: 12, fork: 0.22, bend: 0.6 } },
  // shrubs
  bush1: { seed: 149, habit: 'dome', C: [0, 0.42, 0], R: [0.72, 0.46, 0.68], card: 0.62, tiles: [15, 15, 2], bark: '#6f5646' },
  bush3: { seed: 151, habit: 'dome', lobes: 6, C: [0, 0.42, 0], R: [0.86, 0.44, 0.78], card: 0.66, tiles: [15, 15, 0], bark: '#6f5646' },
  bushBerry: { seed: 157, habit: 'dome', C: [0, 0.5, 0], R: [0.66, 0.54, 0.62], card: 0.60, tiles: [15, 0], fruit: { n: 30, r: 0.026 }, bark: '#6f5646' },
  hedge: { seed: 163, habit: 'cushion', C: [0, 0.80, 0], R: [0.80, 0.78, 0.80], card: 0.66, tiles: [15], cover: 1.6, bark: '#6f5646' },
  gorse: { seed: 167, habit: 'dome', C: [0, 0.42, 0], R: [0.62, 0.46, 0.6], card: 0.42, tiles: [11, 15], fruit: { n: 46, r: 0.03 }, bark: '#6f5646' },
  heather: { seed: 173, habit: 'cushion', lobes: 6, C: [0, 0.15, 0], R: [0.46, 0.2, 0.44], card: 0.26, tiles: [14, 11], bark: '#6f5646' },
};

// Height and stem radius of the bake's own trees (assets/world/protos.json): colliders, felling, stumps and perches go by
// them, so every body is brought to its height (a leaf's breadth over it) with a stem of that girth.
const SIZE = { broad1: [6.497, 0.32], broad2: [7.478, 0.32], broad3: [9.555, 0.5], broad4: [7.008, 0.32], broad5: [7.997, 0.32], beech: [7.171, 0.22],
  oak: [9.367, 0.62], hawthorn: [5.243, 0.22], apple: [4.149, 0.2], birch: [9.274, 0.25], ginkgo1: [10.902, 0.28], ginkgo2: [12.957, 0.28],
  maple1: [8.502, 0.4], maple2: [8.097, 0.32], maple3: [6.833, 0.32], willow1: [6.039, 0.32], willow2: [6.076, 0.32], pine1: [8.106, 0.3],
  pine2: [11.313, 0.3], pine3: [10.05, 0.3], bush1: [0.814], bush3: [0.807], bushBerry: [1.0], hedge: [1.494], gorse: [0.84], heather: [0.367] };
const topOf = (t) => { let y = 0; for (const M of [t.mid, t.near]) for (let i = 0; i < M.count; i++) y = Math.max(y, M.p[i * 3 + 1] + 0.84 * M.uv2[i * 2 + 1]); return y; };

export function build(id) {
  const size = SIZE[id], sp = structuredClone(SPECIES[id]);
  if (!size) return grow(sp);
  const f = size[0] * 1.05 / topOf(grow(structuredClone(sp)));
  if (sp.trunk) sp.trunk.r = size[1] / f * (sp.trunk.stems ? 0.8 : 1);
  const t = grow(sp);
  for (const M of [t.wood, t.trunk, t.near, t.mid, t.far, t.speck]) {
    M.p = M.p.map((v) => v * f); M.uv2 = M === t.wood || M === t.trunk ? M.uv2 : M.uv2.map((v) => v * f);
    M.c1 = M.c1.map((v, i) => (i % 4 < 3 ? v * f : v));
    if (M === t.wood || M === t.trunk) M.uv = M.uv.map((v, i) => (i & 1 ? v * f : v));
  }
  t.sp.C = mul(t.sp.C, f); t.sp.R = mul(t.sp.R, f); if (t.sp.trunk) t.sp.trunk.r *= f;
  return t;
}
function grow(sp) {
  const R = rng(sp.seed);
  let puffs, set;
  if (sp.conifer) {
    set = conifer(sp, R); puffs = set.wood;
    sp.trunk = { top: sp.H * 0.945, tip: 0.05, segs: 5, limbs: 0, bend: 0.05, roots: 5, ...sp.trunk };
  } else {
    puffs = puffsOf(sp, R); set = crown(sp, puffs, R);
    if (sp.weeping) strands(sp, puffs, set, R);
  }
  if (sp.fruit) {   // little round fruits (or flower heads) sit in the crown's skin
    for (const M of [set.mid, set.near]) for (let i = 0; i < sp.fruit.n; i += M === set.mid ? 3 : 1) {
      const y = 1 - (i + 0.5) / sp.fruit.n * 1.55, r = Math.sqrt(Math.max(0, 1 - y * y)), a = i * GOLD, d = [Math.cos(a) * r, y, Math.sin(a) * r];
      const q = puffs[i % puffs.length], at = add(q.c, had(q.r, mul(d, 1.02))), first = M.count, s = sp.fruit.r * (0.8 + 0.5 * R()) * (M === set.mid ? 1.5 : 1);
      for (const n of [[0, 1, 0], [1, 0, 0], [0, 0, 1], [-1, 0, 0], [0, 0, -1], [0, -1, 0]]) M.vert(add(at, mul(n, s)), n, [-1, 0], [0, 0], [0.9, 0.6, R(), 1], [...at, 1]);
      for (let k = 0; k < 4; k++) M.i.push(first, first + 1 + k, first + 1 + (k + 1) % 4, first + 5, first + 1 + (k + 1) % 4, first + 1 + k);
    }
  }
  const body = sp.trunk ? timber(sp, puffs, R) : { wood: new Mesh(), trunk: new Mesh() }, { wood, trunk } = body;
  if (sp.trunk && !sp.conifer) dress(sp, puffs, set, body, R);
  const stem = (M, sides, foot) => {   // the far trees' stem: UV.x -2 = bark
    const t = sp.trunk, top = sp.conifer ? sp.H * 0.9 : sp.C[1], first = M.count;
    for (let k = 0; k < sides; k++) for (const [y, r] of [[-0.3, t.r * foot], [top, t.r * 0.4]]) {
      const d = [Math.cos(k * TAU / sides), 0, Math.sin(k * TAU / sides)];
      M.vert(add(mul(d, r), [sp.C[0] * (y > 0 ? 1 : 0), y, sp.C[2] * (y > 0 ? 1 : 0)]), d, [-2, 0], [0, 0], [y > 0 ? 0.45 : 0.85, 0, 0, 1], [0, y, 0, 1]);
    }
    for (let k = 0; k < sides; k++) { const a = first + k * 2, b = first + ((k + 1) % sides) * 2; M.i.push(a, a + 1, b + 1, a, b + 1, b); }
  };
  const small = sp.trunk ? speck(sp, puffs, set.far) : new Mesh();
  if (sp.trunk) { stem(set.far, 4, 1.25); stem(small, 3, 1.35); }
  return { sp, puffs, trunk, wood, speck: small, mid: set.mid, near: set.near, far: set.far };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const head = { note: 'tools/look/gen-trees.mjs', species: {} }, parts = [];
  let off = 0;
  const push = (arr) => { const b = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength), pad = (4 - (b.length % 4)) % 4; parts.push(b, Buffer.alloc(pad)); off += b.length + pad; };
  for (const id of Object.keys(SPECIES)) {
    const t = build(id), row = { C: t.sp.C, R: t.sp.R, bark: t.sp.bark, conifer: !!t.sp.conifer, evergreen: !!(t.sp.conifer || t.sp.evergreen), weeping: !!t.sp.weeping, mesh: {} };
    let top = 0;
    for (const tier of ['wood', 'trunk', 'near', 'mid', 'far', 'speck']) {
      const M = t[tier];
      if (!M.count) continue;
      for (let i = 1; i < M.p.length; i += 3) top = Math.max(top, M.p[i]);
      row.mesh[tier] = [off, M.count, M.i.length];
      push(new Float32Array(M.p)); push(new Float32Array(M.n)); push(new Float32Array(M.uv)); push(new Float32Array(M.uv2));
      push(new Uint8Array(M.c0)); push(new Float32Array(M.c1)); push(new Uint32Array(M.i));
    }
    row.height = +top.toFixed(3); row.trunkR = t.sp.trunk?.r ?? 0;
    if (t.sp.trunk) row.taper = [+boleTop(t.sp).toFixed(2), boleTip(t.sp)];   // the bole's top (m), its girth there over trunkR
    head.species[id] = row;
    console.log(id.padEnd(11), ['wood', 'trunk', 'near', 'mid', 'far', 'speck'].map((k) => `${k} ${t[k].i.length / 3}`).join('  '), ` puffs ${t.puffs.length}`);
  }
  mkdirSync(OUT, { recursive: true });
  writeFileSync(resolve(OUT, 'trees.bin'), Buffer.concat(parts));
  writeFileSync(resolve(OUT, 'trees.json'), JSON.stringify(head) + '\n');
  console.log(`trees.bin ${(off / 1024).toFixed(0)} KB`);
}
