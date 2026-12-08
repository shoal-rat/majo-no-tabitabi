// Paint the flower sea's heads and petals (chapter three) once, procedurally: no photos, no downloads.
//   node tools/look/gen-flowers.mjs
// render/tex/flower_heads.png    2048x1024 RGBA. Left half: 2x2 tiles of 512 px, each one head seen from above (centre
//                                of the tile, radius 0.94 of the half tile): 0 poppy (red band) · 1 cornflower (blue,
//                                violet) · 2 buttercup (yellow) · 3 ox-eye daisy (the pale heads). Right half: the same
//                                four as a bunch seen from the side (a 0.55 x 0.55 m card: 22–46 heads crowding its
//                                upper half on their stems, life size, cups and the backs of the petals). rgb = colour, a = coverage.
// render/tex/flower_heads_m.png  the same layout: r = how much the instance colour tints the texel (1 petals, 0 the
//                                centres and stems keep their own colour), g = gloss (buttercup sheen), b = petal
//                                thickness (0 centre .. 1 thin petal: how much the light shines through it), a = which
//                                flower of a bunch (a random 0..1 each: the card lets them go one by one near the eye).
// render/tex/flower_bed.png      1024x1024 RGBA, 2x2 tiles of 512 px in the same order: a bed of heads seen from above (a
//                                1 m tile: life-size heads apart over the band's dark leaves, a ragged looser edge), the
//                                band's lower layer under the clumps. flower_bed_m.png: the same mask channels.
// render/tex/flower_petals.png   512x128 RGBA, 4 tiles of 128 px: one loose petal of each head (same order), pointing up
//                                (+v toward the tip), white-ish value x the band colour, a = coverage.
// Tinted texels store a value (grey, a touch of hue drift) the shader multiplies by the band colour; the paint is
// value-led like a watercolour: dark at the petal base, a lighter rim, veins and crinkles, overlap shadows.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const out = resolve(here, '../../render/tex');
const T = 512;          // head tile
const PT = 128;         // petal tile
const SS = 3;           // supersamples per axis
const SS3 = SS;
const BT = 512;         // bed tile

const fract = (x) => x - Math.floor(x);
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const mix3 = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];
const ss = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const TAU = Math.PI * 2;
function h11(n) { return fract(Math.sin(n * 127.1 + 311.7) * 43758.5453); }
function h21(x, y) { return fract(Math.sin(x * 127.1 + y * 311.7) * 43758.5453); }
function vn(x, y) {
  const ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy;
  const ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
  const a = h21(ix, iy), b = h21(ix + 1, iy), c = h21(ix, iy + 1), d = h21(ix + 1, iy + 1);
  return mix(mix(a, b, ux), mix(c, d, ux), uy);
}
function fbm(x, y) { return vn(x, y) * 0.5 + vn(x * 2.03 + 7.1, y * 2.03 - 3.3) * 0.3 + vn(x * 4.1 - 1.7, y * 4.1 + 9.2) * 0.2; }
// angle difference in (-pi, pi]
const adiff = (a, b) => { let d = (a - b) % TAU; if (d > Math.PI) d -= TAU; if (d < -Math.PI) d += TAU; return d; };
// sRGB encode of a linear value
const enc = (v) => { v = clamp(v, 0, 1); return v <= 0.0031308 ? v * 12.92 : 1.055 * Math.pow(v, 1 / 2.4) - 0.055; };
const hex = (h) => [((h >> 16) & 255) / 255, ((h >> 8) & 255) / 255, (h & 255) / 255].map((c) => (c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)));

// A layer stack: paint(x, y) returns {a, col (linear rgb), tint, gloss, thin} of the topmost layer, composited
// "over" the ones under it. Each flower is a list of layers drawn bottom to top.
function over(dst, src) {
  const a = src.a;
  if (a <= 0) return dst;
  if (!dst || dst.a <= 0) return Object.assign({}, src);
  const k = a;
  return { a: a + dst.a * (1 - a), col: mix3(dst.col, src.col, k), tint: mix(dst.tint, src.tint, k), gloss: mix(dst.gloss, src.gloss, k), thin: mix(dst.thin, src.thin, k) };
}

// ---- the poppy (Papaver rhoeas): four broad crinkled petals in two pairs, a black blotch at each base, the grey-green
// seed box with its dark rayed lid, a ring of black stamens
function poppy(x, y) {
  const r = Math.hypot(x, y), th = Math.atan2(y, x);
  let acc = null;
  const petals = [[0.18, 0, 0], [Math.PI + 0.12, 0, 1], [Math.PI / 2 + 0.25, 1, 2], [-Math.PI / 2 + 0.05, 1, 3]];
  for (const [phi, inner, i] of petals) {
    // petal frame: u along the petal from the centre, v across
    const u = x * Math.cos(phi) + y * Math.sin(phi), v = -x * Math.sin(phi) + y * Math.cos(phi);
    const R = inner ? 0.86 : 0.96;
    // a broad fan: half-width grows fast from the base, the outline rounded and crinkled
    const ang = Math.atan2(v, u + 0.12);
    const wob = 0.05 * (fbm(ang * 5 + i * 3.1, i) - 0.5) + 0.025 * Math.sin(ang * 13 + i);
    const rr = Math.hypot(u + 0.12, v);
    const half = inner ? 0.98 : 1.08;          // angular half-width (rad) seen from the base point
    const edge = R + wob - 0.22 * Math.pow(Math.abs(ang) / half, 3);
    const inside = rr < edge && Math.abs(ang) < half + 0.15 && u > -0.12;
    if (!inside) continue;
    const d = clamp(edge - rr, 0, 1);
    // value: deep at the base, full in the middle, a pale-lit rim; crinkle streaks fan out from the base
    const t = rr / R;
    const streak = 0.5 + 0.5 * Math.sin(ang * 38 + 6 * fbm(rr * 3 + i, ang * 2));
    const crinkle = fbm(ang * 9 + i * 5.3, rr * 7);
    let val = mix(0.42, 1.0, ss(0.05, 0.5, t)) * (0.9 + 0.1 * streak) * (0.88 + 0.2 * crinkle);
    val *= 1 - 0.18 * ss(0.035, 0.0, d);                // a darker line just inside the outline (the overlap shadow)
    val = Math.min(1.05, val + 0.08 * ss(0.75, 1.0, t));
    if (!inner) val *= 0.86;                            // the outer pair sits lower, in the inner pair's shade
    // the hue drifts to orange in the light and to crimson at the base (applied as a multiplier on the band colour)
    let col = [val * mix(1.0, 1.0, t), val * mix(0.7, 1.35, t), val * mix(1.6, 1.0, t)];
    // the black blotch at the base, ragged, with a thin pale margin on the inner pair
    const bl = 0.34 + 0.07 * (fbm(ang * 4 + i * 2, 1.3) - 0.5) - 0.09 * Math.abs(ang) / half;
    let tint = 1;
    if (rr < bl + 0.03 && inner) { col = mix3(col, [0.75, 0.72, 0.66], ss(bl + 0.03, bl + 0.005, rr) * 0.8); tint = mix(1, 0, ss(bl + 0.03, bl + 0.005, rr) * 0.8); }
    if (rr < bl) { const k = ss(bl, bl - 0.03, rr); col = mix3(col, [0.025, 0.02, 0.03], k); tint = mix(tint, 0, k); }
    acc = over(acc, { a: 1, col, tint, gloss: 0, thin: 1 });
  }
  // stamens: a fuzzy ring of dark anthers on fine filaments
  if (r < 0.27) {
    const n = 46, a = th / TAU * n, k = Math.floor(a), f = a - k;
    const len = 0.2 + 0.05 * h11(k);
    const dot = Math.hypot((f - 0.5) * TAU * r / n * 1.0, r - len) < 0.022;
    if (dot) acc = over(acc, { a: 1, col: [0.03, 0.025, 0.04], tint: 0, gloss: 0, thin: 0 });
  }
  // the seed box: grey-green dome with a flat dark lid of 9 rays
  if (r < 0.12) {
    let col = mix3([0.2, 0.25, 0.14], [0.34, 0.4, 0.22], ss(0.12, 0.02, r));
    const ray = Math.abs(Math.sin(th * 4.5 + 0.3));
    if (r < 0.1 && r > 0.015) col = mix3(col, [0.08, 0.05, 0.1], ss(0.3, 0.0, ray) * ss(0.015, 0.05, r));
    acc = over(acc, { a: ss(0.12, 0.112, r), col, tint: 0, gloss: 0, thin: 0 });
  }
  return acc;
}

// ---- the cornflower (Centaurea cyanus): eight outer florets, open funnels with five to seven ragged teeth, around a
// tuft of small dark-violet disc florets with blue-black anthers
function cornflower(x, y) {
  const r = Math.hypot(x, y), th = Math.atan2(y, x);
  let acc = null;
  const N = 9;
  for (let pass = 0; pass < 2; pass++) {
    for (let i = pass; i < N; i += 2) {
      const phi = (i / N) * TAU + 0.17 * (h11(i + 3) - 0.5);
      const u = x * Math.cos(phi) + y * Math.sin(phi), v = -x * Math.sin(phi) + y * Math.cos(phi);
      const L = 0.9 + 0.07 * h11(i * 7.7);
      if (u < 0.12 || u > L + 0.02) continue;
      const t = (u - 0.12) / (L - 0.12);                    // 0 base .. 1 tip
      const w = mix(0.035, 0.24, Math.pow(t, 0.75));      // the funnel widens to its mouth
      if (Math.abs(v) > w) continue;
      // the ragged mouth: 6 teeth with a deep cut between them
      const sv = v / w;                                    // -1..1 across
      const teeth = 6, ph = (sv * 0.5 + 0.5) * teeth;
      const tooth = Math.abs(fract(ph) - 0.5) * 2;         // 0 at a tooth's point .. 1 at a cut
      const tip = L - 0.13 * Math.pow(tooth, 1.3) - 0.05 * sv * sv - 0.02 * h11(i * 13 + Math.floor(ph));
      if (u > tip) continue;
      // value: deep violet throat, bright blue mouth; dark veins run along each tooth
      const vein = Math.pow(1 - Math.abs(fract(ph) - 0.5) * 2, 6);
      let val = mix(0.5, 1.02, ss(0.05, 0.75, t)) * (1 - 0.22 * vein * ss(0.2, 0.7, t)) * (0.92 + 0.12 * fbm(u * 9 + i, v * 9));
      val *= 1 - 0.22 * ss(0.02, 0.0, w - Math.abs(v));    // the funnel's edges roll under
      if (pass === 0) val *= 0.85;
      const col = [val * mix(1.9, 1.0, ss(0.0, 0.6, t)), val * mix(0.8, 1.0, t), val];
      acc = over(acc, { a: 1, col, tint: 1, gloss: 0, thin: 0.8 });
    }
  }
  // the disc: small tubular florets (violet, tinted) with dark anthers poking out
  if (r < 0.3) {
    const g = 0.5 + 0.5 * Math.sin(x * 70) * Math.sin(y * 70);
    let val = mix(0.32, 0.55, g) * (0.85 + 0.3 * fbm(x * 12, y * 12));
    let col = [val * 1.7, val * 0.6, val * 0.9];
    let tint = 1;
    const ph = Math.floor(th / TAU * 20 + 20);
    const ring = Math.abs(r - (0.16 + 0.06 * h11(ph))) < 0.025 && fract(th / TAU * 20) < 0.5;
    if (ring || r < 0.05) { col = [0.05, 0.04, 0.09]; tint = 0; }
    acc = over(acc, { a: ss(0.3, 0.27, r + 0.02 * Math.sin(th * 14)), col, tint, gloss: 0, thin: 0.1 });
  }
  return acc;
}

// ---- the buttercup (Ranunculus acris): five broad round petals in a cup, glossy as lacquer, a green knot of pistils
// in a ring of golden stamens
function buttercup(x, y) {
  const r = Math.hypot(x, y), th = Math.atan2(y, x);
  let acc = null;
  const N = 5;
  for (let j = 0; j < N; j++) {
    const i = (j * 2) % N;                                 // overlap order: every petal tucks under one neighbour
    const phi = (i / N) * TAU + 0.12 * (h11(i + 9) - 0.5);
    const u = x * Math.cos(phi) + y * Math.sin(phi), v = -x * Math.sin(phi) + y * Math.cos(phi);
    const cx = 0.5, R = 0.46 + 0.03 * h11(i * 3.3);
    const dx = u - cx, dv = v * (1.0 + 0.25 * ss(0.5, 0.0, u));
    const d = Math.hypot(dx, dv);
    const ang = Math.atan2(dv, dx);
    const edge = R * (1 + 0.025 * Math.sin(ang * 5 + i) ) - 0.05 * ss(0.3, -0.4, dx);
    if (d > edge || u < 0.02) continue;
    const t = clamp(u / (cx + R), 0, 1);
    // value: greenish at the claw, lacquered gold, a pale shine band across the middle, fine veins
    const vein = Math.pow(Math.abs(Math.sin(Math.atan2(v, u + 0.05) * 22)), 18);
    let val = mix(0.62, 1.0, ss(0.04, 0.45, t)) * (1 - 0.1 * vein) * (0.95 + 0.08 * fbm(u * 6 + i, v * 6));
    val *= 1 - 0.2 * ss(0.035, 0.0, edge - d);              // overlap shadow at the outline
    const shine = ss(0.11, 0.0, Math.abs(t - 0.6 - 0.08 * Math.sin(v * 6))) * ss(0.8, 0.2, Math.abs(v) / R) * 0.7;
    let col = [val * mix(0.8, 1.0, t), val * mix(1.25, 1.0, t), val * mix(0.6, 1.0, t)];
    let tint = 1 - 0.55 * shine;
    col = mix3(col, [1.0, 0.95, 0.72], 0.45 * shine);
    acc = over(acc, { a: 1, col, tint, gloss: shine, thin: 0.7 });
  }
  // stamens: a ring of golden anthers
  if (r < 0.28) {
    const n = 34, a = th / TAU * n + 34, k = Math.floor(a), f = a - k;
    const len = 0.17 + 0.07 * h11(k);
    if (Math.hypot((f - 0.5) * TAU * r / n, r - len) < 0.026) acc = over(acc, { a: 1, col: [0.85, 0.55, 0.05], tint: 0, gloss: 0.2, thin: 0 });
  }
  // the pistils: a green-yellow knot
  if (r < 0.13) {
    const g = 0.5 + 0.5 * Math.sin(x * 90 + 1) * Math.sin(y * 90);
    const col = mix3([0.3, 0.42, 0.05], [0.55, 0.62, 0.1], g * ss(0.13, 0.0, r));
    acc = over(acc, { a: ss(0.13, 0.12, r), col, tint: 0, gloss: 0.1, thin: 0 });
  }
  return acc;
}

// ---- the ox-eye daisy (Leucanthemum vulgare): ~21 white rays with a notched tip and a crease, two rows, round a
// raised golden disc packed with florets in a sunflower spiral
function daisy(x, y) {
  const r = Math.hypot(x, y), th = Math.atan2(y, x);
  let acc = null;
  const N = 22;
  for (let pass = 0; pass < 2; pass++) {
    for (let i = pass; i < N; i += 2) {
      const phi = (i / N) * TAU + 0.12 * (h11(i * 1.7) - 0.5);
      const u = x * Math.cos(phi) + y * Math.sin(phi), v = -x * Math.sin(phi) + y * Math.cos(phi);
      const L = 0.86 + 0.1 * h11(i * 5.1);
      if (u < 0.2 || u > L) continue;
      const t = (u - 0.2) / (L - 0.2);
      const w = 0.085 * Math.sqrt(Math.sin(Math.min(1, t * 1.15 + 0.08) * Math.PI * 0.62)) + 0.015;
      if (Math.abs(v) > w) continue;
      // a rounded tip with a small notch
      const sv = v / w;
      const tip = L - 0.06 * (1 - Math.sqrt(Math.max(0, 1 - sv * sv))) - 0.03 * Math.pow(1 - Math.abs(sv), 6) * ss(0.4, 1, t);
      if (u > tip) continue;
      const crease = Math.pow(1 - Math.abs(sv), 10);
      let val = mix(0.7, 1.0, ss(0.0, 0.35, t)) * (1 - 0.12 * crease) * (0.95 + 0.07 * fbm(u * 10 + i, v * 30));
      val *= 1 - 0.18 * ss(0.012, 0.0, w - Math.abs(v));
      if (pass === 0) val *= 0.84;
      acc = over(acc, { a: 1, col: [val, val, val], tint: 1, gloss: 0, thin: 1 });
    }
  }
  // the disc: golden florets in a phyllotaxis spiral, darker toward the rim and in the gaps
  if (r < 0.26) {
    const ga = 2.39996, n = Math.floor((r / 0.26) ** 2 * 260);
    let best = 1;
    for (let k = Math.max(0, n - 14); k < n + 14; k++) {
      const rk = 0.26 * Math.sqrt(k / 260), ak = k * ga;
      best = Math.min(best, Math.hypot(x - rk * Math.cos(ak), y - rk * Math.sin(ak)));
    }
    const pip = ss(0.014, 0.004, best);
    let col = mix3([0.55, 0.3, 0.02], [0.98, 0.7, 0.08], 0.35 + 0.65 * pip);
    col = mix3(col, [0.75, 0.55, 0.05], ss(0.1, 0.0, r) * 0.4);   // the green-gold eye in the middle
    col = col.map((c) => c * mix(1.0, 0.7, ss(0.15, 0.26, r)));
    acc = over(acc, { a: ss(0.26, 0.25, r), col, tint: 0, gloss: 0, thin: 0 });
  }
  return acc;
}

// ---- loose petals (the wake and the whirl): one of each head's, tip up (+v), base at the bottom of the tile
function petalCard(kind, x, y) {
  // x across (-1..1), y along (-1 base .. 1 tip)
  const t = (y + 1) / 2;
  let a = 0, val = 1, col;
  if (kind === 0) {           // poppy: a broad fan, crinkled, black spot at the base
    const half = 0.25 + 0.75 * Math.sqrt(ss(0.0, 0.55, t)) - 0.25 * ss(0.8, 1.0, t);
    const edge = half + 0.05 * (fbm(t * 6, 3) - 0.5);
    a = Math.abs(x) < edge * Math.sqrt(Math.max(0, 1 - Math.pow(Math.max(0, t - 0.75) / 0.27, 2))) && t > 0.02 ? 1 : 0;
    val = mix(0.55, 1.0, ss(0.0, 0.4, t)) * (0.9 + 0.12 * Math.sin(Math.atan2(x, t + 0.1) * 30));
    col = [val, val * mix(0.7, 1.3, t), val * 1.2];
    if (t < 0.16 - 0.04 * Math.abs(x)) col = [0.03, 0.02, 0.03].map((c) => c / 0.58);   // the blotch, pre-divided
  } else if (kind === 1) {    // cornflower floret: a funnel with a toothed mouth
    const w = mix(0.08, 0.75, Math.pow(t, 0.8));
    const ph = (x / Math.max(w, 1e-3) * 0.5 + 0.5) * 5, tooth = Math.abs(fract(ph) - 0.5) * 2;
    a = Math.abs(x) < w && t < 0.97 - 0.2 * tooth && t > 0.02 ? 1 : 0;
    val = mix(0.55, 1.0, t) * (1 - 0.25 * Math.pow(1 - tooth, 6));
    col = [val * mix(1.8, 1.0, t), val, val];
  } else if (kind === 2) {    // buttercup: round, glossy
    const d = Math.hypot(x / 0.85, (t - 0.55) / 0.45);
    a = d < 1 && t > 0.04 ? 1 : 0;
    val = mix(0.7, 1.0, t);
    const shine = ss(0.25, 0.0, Math.abs(t - 0.6)) * ss(0.9, 0.3, Math.abs(x));
    col = mix3([val * 0.85, val * 1.15, val * 0.7], [1.0, 1.0, 1.0], 0.45 * shine);
  } else {                    // daisy ray: narrow, notched
    const w = 0.32 * Math.sqrt(Math.sin(Math.min(1, t * 1.1 + 0.05) * Math.PI * 0.6)) + 0.04;
    a = Math.abs(x) < w && t < 0.96 - 0.12 * Math.pow(1 - Math.abs(x / w), 5) && t > 0.02 ? 1 : 0;
    val = mix(0.75, 1.0, t) * (1 - 0.12 * Math.pow(1 - Math.abs(x / w), 10));
    col = [val, val, val];
  }
  return { a, col };
}

const PAINT = [poppy, cornflower, buttercup, daisy];

// ---- a bunch seen from the side (a camera-facing card W x H m, its foot on the ground of the clump's stems): each
// flower is its top-down head squashed to the angle it is seen at (q = how open its face looks), a cup's outer wall
// under the rim, the cornflower's scaly green cup, a stem to the card's foot. The heads crowd the card's upper half
// (the shader draws only its top 60 %: colour mass for the least overdraw)
const BW = 0.55, BH = 0.55;
// per flower: radius (m), count, cup depth (x radius), cup power, under-cup kind (0 none, 1 involucre, 2 green disc)
const BUNCH = [[0.045, 22, 0.72, 1.7, 0], [0.023, 46, 0.2, 1.0, 1], [0.025, 40, 0.6, 1.4, 0], [0.0275, 22, 0.06, 1.0, 2]];
function rng(seed) { let s = seed >>> 0; return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; }
const bunches = BUNCH.map(([r, n], sp) => {
  const R = rng(0x5eed + sp * 977), out = [];
  for (let k = 0; k < n; k++) {
    const fr = r * (0.82 + 0.36 * R());
    out.push({ x: (R() * 2 - 1) * (BW / 2 - fr * 1.1), y: BH * (0.5 + 0.44 * R()), r: fr, q: 0.4 + 0.45 * R(), rot: (R() - 0.5) * 0.7,
      drift: (R() - 0.5) * 0.08, id: 0, spin: R() * Math.PI * 2 });
  }
  out.sort((a, b) => b.y - a.y);   // the higher heads stand farther back: painted first
  const ids = out.map((_, i) => (i + 0.5) / n);
  for (let i = ids.length - 1; i > 0; i--) { const j = Math.floor(R() * (i + 1)); [ids[i], ids[j]] = [ids[j], ids[i]]; }
  out.forEach((f, i) => { f.id = ids[i]; });
  return out;
});
function bunch(sp, X, Y) {
  const [, , depth, pw, under] = BUNCH[sp];
  let acc = null;
  for (const f of bunches[sp]) {
    const cosE = Math.sqrt(1 - f.q * f.q);
    const bowl = depth * cosE;                       // how far the cup's outside shows under the rim (x r)
    // the stem: from under the head to the card's foot, bowed
    const top = f.y - f.r * (bowl + 0.15);
    if (Y < top && Y > 0 && X > f.x - 0.1 && X < f.x + 0.1) {
      const u = 1 - Y / top;
      const sx = f.x + f.drift * u * u + 0.01 * Math.sin(u * 3 + f.spin);
      const w = 0.0016 + 0.0008 * u;
      if (Math.abs(X - sx) < w) {
        const lt = 1 - Math.abs(X - sx) / w;
        acc = over(acc, { a: 1, col: [0.16 * (0.7 + 0.3 * lt), 0.3 * (0.7 + 0.3 * lt), 0.08], tint: 0, gloss: 0, thin: 0.3, id: f.id });
      }
    }
    // the head: rotate into the flower's frame
    const c = Math.cos(f.rot), s2 = Math.sin(f.rot);
    const dx = ((X - f.x) * c + (Y - f.y) * s2) / f.r, dy = (-(X - f.x) * s2 + (Y - f.y) * c) / f.r;
    // under the rim: the cup's outer wall (poppy, buttercup), the cornflower's involucre, the daisy's green disc
    if (dy < 0 && bowl > 0.08 && under === 0) {
      const h = -dy / bowl;                            // 0 at the rim .. 1 at the bottom of the cup
      if (h < 1) {
        const half = Math.pow(1 - h, 1 / pw) * 1.0;
        if (Math.abs(dx) < half) {
          const streak = 0.5 + 0.5 * Math.sin(Math.atan2(dx, h + 0.2) * 14 + f.spin);
          const val = (0.5 + 0.3 * (1 - h)) * (0.9 + 0.1 * streak) * (1 - 0.25 * Math.pow(Math.abs(dx) / half, 3));
          acc = over(acc, { a: 1, col: sp === 0 ? [val, val * 1.2, val * 1.3] : [val * 0.9, val * 1.15, val * 0.7], tint: 1, gloss: sp === 2 ? 0.3 : 0, thin: 1, id: f.id });
        }
      }
    }
    if (under === 1 && dy < 0.05) {                    // the involucre: a green-brown scaly bulb under the florets
      const h = -dy / 0.55;
      if (h < 1 && Math.abs(dx) < 0.36 * Math.sqrt(Math.max(0, 1 - h * h)) + 0.02) {
        const scale = 0.5 + 0.5 * Math.sin(dx * 40 + dy * 25);
        acc = over(acc, { a: 1, col: [0.22 + 0.06 * scale, 0.3 + 0.05 * scale, 0.12], tint: 0, gloss: 0, thin: 0.2, id: f.id });
      }
    }
    if (under === 2 && dy < 0 && dy > -0.16 && Math.abs(dx) < 0.3 * (1 + dy * 2)) {
      acc = over(acc, { a: 1, col: [0.18, 0.3, 0.1], tint: 0, gloss: 0, thin: 0.2, id: f.id });
    }
    // the face: the top-down head seen at q (its far half up the card)
    const u = dx, v = dy / Math.max(f.q, 0.05);
    if (u * u + v * v < 1.1) {
      const cs = Math.cos(f.spin), sn = Math.sin(f.spin);
      const p = PAINT[sp](u * cs - v * sn, u * sn + v * cs);
      if (p && p.a > 0) {
        // the far inner wall catches more light than the near one in a cup
        const lift = 1 + 0.12 * Math.max(-1, Math.min(1, v)) * (depth > 0.3 ? 1 : 0);
        acc = over(acc, Object.assign({}, p, { col: p.col.map((k) => k * lift), id: f.id }));
      }
    }
  }
  return acc;
}

// ---- a bed of heads seen from above (a BED m tile): the band's lower layer between the clumps. A ragged patch of
// heads at life size, each one apart over dark leaves (the gaps keep them legible as flowers from the
// broom; mipped far, the band's colour darkened a little), looser toward the patch's ragged edge; the shader lays it
// flat under the heads from a few metres out, so a band reads as one colour with only a thin dark green between
const BED = 1.0;
// per flower: radius (m), count, patch radius (m)
const BEDS = [[0.045, 140, 0.46], [0.022, 500, 0.46], [0.019, 680, 0.46], [0.025, 240, 0.4]];
const BED_CELL = 0.05;
const BED_N = Math.ceil(BED / BED_CELL);
const beds = BEDS.map(([r, n, R], sp) => {
  const rnd = rng(0xbed + sp * 131), list = [];
  // darts: a head lands where no other sits closer than 0.7 of their two radii
  for (let guard = 0; list.length < n && guard < n * 200; guard++) {
    const a = rnd() * TAU, rr = R * Math.sqrt(rnd());
    const edge = R * (0.78 + 0.34 * fbm(Math.cos(a) * 1.6 + sp * 5.3, Math.sin(a) * 1.6 + sp * 2.1));
    if (rr > edge || rnd() < 0.85 * ss(0.45, 1.0, rr / edge)) continue;
    const f = { x: Math.cos(a) * rr, y: Math.sin(a) * rr, r: r * (0.8 + 0.4 * rnd()), spin: rnd() * TAU, id: 0, k: 1 - ss(0.85, 1.05, rr / edge) };
    if (list.some((g) => Math.hypot(g.x - f.x, g.y - f.y) < 0.6 * (g.r + f.r))) continue;
    list.push(f);
  }
  const ids = list.map((_, i) => (i + 0.5) / list.length);
  for (let i = ids.length - 1; i > 0; i--) { const j = Math.floor(rnd() * (i + 1)); [ids[i], ids[j]] = [ids[j], ids[i]]; }
  list.forEach((f, i) => { f.id = ids[i]; });
  // a grid of the heads (in paint order) whose leafy halo (1.6 r) reaches each cell
  const grid = Array.from({ length: BED_N * BED_N }, () => []);
  for (const f of list) {
    const e = f.r * 1.6;
    for (let cy = Math.max(0, Math.floor((f.y - e + BED / 2) / BED_CELL)); cy <= Math.min(BED_N - 1, Math.floor((f.y + e + BED / 2) / BED_CELL)); cy++)
      for (let cx = Math.max(0, Math.floor((f.x - e + BED / 2) / BED_CELL)); cx <= Math.min(BED_N - 1, Math.floor((f.x + e + BED / 2) / BED_CELL)); cx++)
        grid[cy * BED_N + cx].push(f);
  }
  return grid;
});
function bed(sp, X, Y) {
  const cx = Math.floor((X + BED / 2) / BED_CELL), cy = Math.floor((Y + BED / 2) / BED_CELL);
  if (cx < 0 || cy < 0 || cx >= BED_N || cy >= BED_N) return null;
  const cands = beds[sp][cy * BED_N + cx];
  if (!cands.length) return null;
  // the leaves: a dark halo round each head (the nearest one's id, so they go with it)
  let dmin = 9, idn = 1, kn = 0;
  for (const f of cands) { const d = Math.hypot(X - f.x, Y - f.y) / f.r; if (d < dmin) { dmin = d; idn = f.id; kn = f.k; } }
  const nz = fbm(X * 70 + sp * 3, Y * 70);
  const la = (1 - ss(1.15, 1.6, dmin + 0.35 * (nz - 0.5))) * kn;
  let acc = null;
  if (la > 0) {
    const v = 0.55 + 0.6 * nz;
    const lv = v * (sp === 2 ? 3.6 : sp === 3 ? 2.0 : 1.0);   // a yellow band's shade stays light (dark yellow reads olive)
    acc = { a: la, col: [0.075 * lv, 0.095 * lv, 0.055 * lv], tint: 0.75, gloss: 0, thin: 0.25, id: idn };   // leaves in the heads' shade: mostly the band's own dark
  }
  for (const f of cands) {
    const dx = (X - f.x) / f.r, dy = (Y - f.y) / f.r, d = Math.hypot(dx, dy);
    if (d > 1.25) continue;
    // its shadow on what lies under it (the sun high and a little behind: the shadow falls toward +y)
    if (acc) { const sd = Math.hypot(dx, dy - 0.18); if (sd < 1.2) { const k = 0.6 + 0.4 * ss(0.85, 1.2, sd); acc = Object.assign({}, acc, { col: acc.col.map((c) => c * k) }); } }
    const cs = Math.cos(f.spin), sn = Math.sin(f.spin);
    const p = PAINT[sp](dx * cs - dy * sn, dx * sn + dy * cs);
    if (p && p.a > 0) {
      // the tinted petals as value only (the band colour alone gives the hue: far, the bed is the band's colour)
      const l = p.col[0] * 0.2126 + p.col[1] * 0.7152 + p.col[2] * 0.0722;
      const col = p.tint > 0.5 ? mix3(p.col, sp === 2 ? [l * 1.06, l * 0.97, l * 0.88] : [l, l, l], 0.85) : p.col;   // the buttercups a touch warm
      const id0 = acc ? acc.id : f.id;
      acc = over(acc, Object.assign({}, p, { col, id: f.id }));
      acc.id = p.a > 0.5 ? f.id : id0;
    }
  }
  return acc;
}

function paintTile(fn, alb, msk, W, ox, oy, size, SS = SS3) {
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      let a = 0, col = [0, 0, 0], tint = 0, gloss = 0, thin = 0, id = 0, wsum = 0;
      for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
        const p = fn((px + (sx + 0.5) / SS) / size, (py + (sy + 0.5) / SS) / size);
        if (p && p.a > 0) {
          a += p.a; wsum += p.a;
          col = [col[0] + p.col[0] * p.a, col[1] + p.col[1] * p.a, col[2] + p.col[2] * p.a];
          tint += p.tint * p.a; gloss += p.gloss * p.a; thin += p.thin * p.a; id += (p.id ?? 1) * p.a;
        }
      }
      const o = ((oy + py) * W + ox + px) * 4;
      const n = SS * SS;
      if (wsum > 0) { col = col.map((c) => c / wsum); tint /= wsum; gloss /= wsum; thin /= wsum; id /= wsum; } else id = 1;
      alb[o] = Math.round(enc(col[0]) * 255); alb[o + 1] = Math.round(enc(col[1]) * 255); alb[o + 2] = Math.round(enc(col[2]) * 255);
      alb[o + 3] = Math.round(a / n * 255);
      msk[o] = Math.round(clamp(tint, 0, 1) * 255); msk[o + 1] = Math.round(clamp(gloss, 0, 1) * 255);
      msk[o + 2] = Math.round(clamp(thin, 0, 1) * 255); msk[o + 3] = Math.round(clamp(id, 0, 1) * 255);
    }
  }
}

function paintHeads() {
  const W = T * 4, H = T * 2;
  const alb = new Uint8Array(W * H * 4), msk = new Uint8Array(W * H * 4);
  for (let tile = 0; tile < 4; tile++) {
    const ox = (tile % 2) * T, oy = Math.floor(tile / 2) * T;
    paintTile((u, v) => PAINT[tile]((u * 2 - 1) / 0.94, (v * 2 - 1) / 0.94), alb, msk, W, ox, oy, T);
    // the bunch: u across the card, v down from its top
    paintTile((u, v) => bunch(tile, (u - 0.5) * BW, (1 - v) * BH), alb, msk, W, 2 * T + ox, oy, T);
  }
  dilate(alb, W, H, 24);
  return { alb, msk, W, H };
}

function paintPetals() {
  const W = PT * 4, H = PT;
  const px4 = new Uint8Array(W * H * 4);
  for (let tile = 0; tile < 4; tile++) {
    for (let py = 0; py < H; py++) for (let px = 0; px < PT; px++) {
      let a = 0, col = [0, 0, 0];
      for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
        const x = ((px + (sx + 0.5) / SS) / PT * 2 - 1) / 0.92, y = 1 - ((py + (sy + 0.5) / SS) / H * 2) ;
        const p = petalCard(tile, x, y / 0.96);
        if (p.a > 0) { a += p.a; col = [col[0] + p.col[0], col[1] + p.col[1], col[2] + p.col[2]]; }
      }
      const o = (py * W + tile * PT + px) * 4;
      if (a > 0) col = col.map((c) => c / a);
      px4[o] = Math.round(enc(col[0]) * 255); px4[o + 1] = Math.round(enc(col[1]) * 255); px4[o + 2] = Math.round(enc(col[2]) * 255);
      px4[o + 3] = Math.round(a / (SS * SS) * 255);
    }
  }
  dilate(px4, W, H, 12);
  return { px4, W, H };
}

// Spread the colour of covered texels into the empty ones around them (mipmaps and filtering then fade into the petal's
// own colour at the cut instead of into black).
function dilate(img, w, h, steps) {
  let have = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) have[i] = img[i * 4 + 3] > 0 ? 1 : 0;
  for (let s = 0; s < steps; s++) {
    const next = have.slice();
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const i = y * w + x;
      if (have[i]) continue;
      let r = 0, g = 0, b = 0, n = 0;
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const xx = x + dx, yy = y + dy;
        if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
        const j = yy * w + xx;
        if (!have[j]) continue;
        r += img[j * 4]; g += img[j * 4 + 1]; b += img[j * 4 + 2]; n++;
      }
      if (n) { img[i * 4] = r / n; img[i * 4 + 1] = g / n; img[i * 4 + 2] = b / n; next[i] = 1; }
    }
    have = next;
  }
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

function paintBeds() {
  const W = BT * 2, H = BT * 2;
  const alb = new Uint8Array(W * H * 4), msk = new Uint8Array(W * H * 4);
  for (let tile = 0; tile < 4; tile++) {
    paintTile((u, v) => bed(tile, (u - 0.5) * BED, (v - 0.5) * BED), alb, msk, W, (tile % 2) * BT, Math.floor(tile / 2) * BT, BT, 2);
  }
  dilate(alb, W, H, 16);
  return { alb, msk, W, H };
}

const heads = paintHeads();
writeFileSync(resolve(out, 'flower_heads.png'), png(heads.W, heads.H, heads.alb));
writeFileSync(resolve(out, 'flower_heads_m.png'), png(heads.W, heads.H, heads.msk));
const beds4 = paintBeds();
writeFileSync(resolve(out, 'flower_bed.png'), png(beds4.W, beds4.H, beds4.alb));
writeFileSync(resolve(out, 'flower_bed_m.png'), png(beds4.W, beds4.H, beds4.msk));
const petals = paintPetals();
writeFileSync(resolve(out, 'flower_petals.png'), png(petals.W, petals.H, petals.px4));
console.log('wrote', out);
