// Episode three's places (2026-12): the flower sea in the deep wood's clearing, and 塔冠之国, the small country on the
// hill to its south. docs/api/story.md "Episode three: places and what they borrow" lists the real places behind them.
//   · the flower sea: a wild meadow nobody sows (the Valley of Flowers, Uttarakhand), its heads in broad colour bands of
//     red, blue and yellow with pale ones between, the way the sown plots of the Piano Grande round Castelluccio di Norcia
//     read from above. Every head leans toward the sun. One InstancedMesh of heads (a colour each) and one of stems;
//     count by quality tier. setFade(k) dulls and droops the whole field for the return visit (instance colours and
//     matrices are rewritten once per change, never per frame); the girl's great red bloom (story/flowers-beats.js) is
//     not part of it and keeps its colour.
//   · 塔冠之国: a hilltop ring wall with fourteen square towers and two gates (north toward the wood, south toward the
//     road), after Monteriggioni, at about two fifths of its size. Inside: a main street gate to gate, a small plaza
//     with a well, a church with a bell tower, houses of the hometown kind (home-house.js) and the inn (journey-rooms.js
//     crownInn, a room with a door). Walls, towers and houses have colliders; the wall walk is a platform.
import * as THREE from 'three';
import { G } from '../../core/game.js';
import { box, cyl, cone, sphere } from '../../core/geo.js';
import { Site, mat } from './kit.js';
import { homeHouse } from './home-house.js';
import { toonGradient, hookMaterial } from '../../core/mats.js';
import { mulberry32, noise2, smoothstep } from '../../core/util.js';
import { FLOWER_SEA, CROWN } from '../../data/journey-map.js';

// ---------------------------------------------------------------------------------------------- the flower sea
// band colours (sRGB): poppy red, cornflower blue, mustard yellow; pale lentil white and a rare violet between the bands
const BANDS = [[0xc8352e, 0xd84a3a, 0xb52a2a], [0x4f6fd0, 0x5d7fe0, 0x4560b8], [0xf0c43a, 0xf4d24e, 0xe6b52e]];
const PALE = [0xf2ead8, 0xe9e2f0, 0xf6efc6];
const VIOLET = [0x9a6ec8, 0xb27ccf];
const GREY = new THREE.Color(0xa49c8c);
const SUN = new THREE.Vector3(0.72, 0.59, 0.36).normalize();

/** A five-petal flower head facing +y (petal tips a little raised), radius 1. */
function headGeometry() {
  const pos = [0, 0, 0], idx = [];
  const N = 10;
  for (let i = 0; i < N; i++) {
    const a = (i / N) * Math.PI * 2, r = i % 2 ? 0.55 : 1;
    pos.push(Math.cos(a) * r, i % 2 ? 0.12 : 0.36, Math.sin(a) * r);
  }
  for (let i = 0; i < N; i++) idx.push(0, 1 + ((i + 1) % N), 1 + i);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}
/** Two crossed thin quads from y 0 to 1 (a stem with a leaf flare). */
function stemGeometry() {
  const w = 0.5, pos = [], idx = [];
  for (const [ax, az] of [[1, 0], [0, 1]]) {
    const b = pos.length / 3;
    pos.push(-w * ax, 0, -w * az, w * ax, 0, w * az, w * 0.35 * ax, 1, w * 0.35 * az, -w * 0.35 * ax, 1, -w * 0.35 * az);
    idx.push(b, b + 1, b + 2, b, b + 2, b + 3);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}
function flowerCount() {
  const q = G.quality || {};
  if (q.mobile) return 5000;
  return q.name === 'high' ? 36000 : q.name === 'med' ? 22000 : 11000;
}
/** The band a point of the field belongs to (0 red, 1 blue, 2 yellow): wavy strips at a slant, ~11 m wide. */
function bandAt(x, z) {
  const a = 0.62, u = x * Math.cos(a) + z * Math.sin(a) + 7 * noise2(x * 0.018 + 3, z * 0.018 - 5);
  return ((Math.floor(u / 11) % 3) + 3) % 3;
}
function buildFlowerSea(ctx) {
  const n = flowerCount(), rnd = mulberry32(0xf10e5);
  const heads = new THREE.InstancedMesh(headGeometry(), hookMaterial(Object.assign(new THREE.MeshToonMaterial({ color: 0xffffff, gradientMap: toonGradient(), side: THREE.DoubleSide }), { userData: { surface: 'none', look: { trans: 0, rim: 0, spec: 0 } } })), n);
  const stemMat = hookMaterial(Object.assign(new THREE.MeshToonMaterial({ color: 0x5f8a3c, gradientMap: toonGradient(), side: THREE.DoubleSide }), { userData: { surface: 'none', look: { trans: 0, rim: 0 } } }));
  const stems = new THREE.InstancedMesh(stemGeometry(), stemMat, n);
  heads.name = 'flowerSea:heads'; stems.name = 'flowerSea:stems';
  const base = new Float32Array(n * 3), place = new Float32Array(n * 6);   // x y z height size yaw
  const c = new THREE.Color(), m = new THREE.Matrix4(), q = new THREE.Quaternion(), s = new THREE.Vector3(), p = new THREE.Vector3();
  const lean = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), new THREE.Vector3(SUN.x * 0.45, 1, SUN.z * 0.45).normalize());
  const { x: CX, z: CZ, r: R } = FLOWER_SEA;
  let k = 0;
  for (let tries = 0; k < n && tries < n * 3; tries++) {
    const a = rnd() * Math.PI * 2, rr = R * Math.sqrt(rnd());
    const x = CX + Math.cos(a) * rr, z = CZ + Math.sin(a) * rr;
    const edge = rr / R + 0.12 * noise2(x * 0.06, z * 0.06);
    if (edge > 1 || (edge > 0.86 && rnd() < (edge - 0.86) / 0.14)) continue;   // the field thins out where the wood begins
    const y = G.world.heightAt(x, z);
    const band = bandAt(x, z), roll = rnd();
    const pal = roll < 0.8 ? BANDS[band] : roll < 0.93 ? PALE : roll < 0.97 ? BANDS[(band + 1 + (rnd() < 0.5 ? 1 : 0)) % 3] : VIOLET;
    c.set(pal[(rnd() * pal.length) | 0]);   // ColorManagement: set() already gives working (linear) colour
    const kind = pal === BANDS[2] ? 0.7 : pal === BANDS[0] ? 1.15 : 0.9;                       // poppies larger, mustard small
    const h = (0.62 + rnd() * 0.45) * (pal === BANDS[2] ? 1.12 : 1), size = (0.19 + rnd() * 0.1) * kind;
    base.set([c.r, c.g, c.b], k * 3);
    place.set([x, y, z, h, size, rnd() * Math.PI * 2], k * 6);
    k++;
  }
  heads.count = stems.count = k;
  const fade = { v: -1 };
  function write(v) {
    for (let i = 0; i < k; i++) {
      const o = i * 6, x = place[o], y = place[o + 1], z = place[o + 2], h = place[o + 3] * (1 - 0.28 * v), size = place[o + 4] * (1 - 0.3 * v), yaw = place[o + 5];
      // stem
      q.setFromAxisAngle(_up, yaw);
      m.compose(p.set(x, y, z), q, s.set(0.022 + size * 0.06, h, 0.022 + size * 0.06));
      stems.setMatrixAt(i, m);
      // head: leaning to the sun, or hanging when the field has gone to seed
      q.setFromAxisAngle(_up, yaw).premultiply(lean);
      if (v > 0) q.premultiply(_droop.setFromAxisAngle(_side.set(Math.cos(yaw), 0, Math.sin(yaw)), 1.1 * v));
      m.compose(p.set(x, y + h, z), q, s.setScalar(size));
      heads.setMatrixAt(i, m);
      c.setRGB(base[i * 3], base[i * 3 + 1], base[i * 3 + 2]).lerp(_grey, 0.8 * v).multiplyScalar(1 - 0.12 * v);
      heads.setColorAt(i, c);
    }
    heads.instanceMatrix.needsUpdate = stems.instanceMatrix.needsUpdate = true;
    if (heads.instanceColor) heads.instanceColor.needsUpdate = true;
    stemMat.color.set(v > 0.5 ? 0x7a7458 : 0x5f8a3c);
    heads.computeBoundingSphere(); stems.computeBoundingSphere();
  }
  const _grey = GREY.clone();
  write(0);
  fade.v = 0;
  heads.castShadow = false; heads.receiveShadow = true;
  stems.castShadow = false; stems.receiveShadow = true;
  G.scene.add(heads, stems);
  const at = new THREE.Vector3(CX, G.world.heightAt(CX, CZ), CZ);
  ctx.cull(heads, at, 520);
  ctx.cull(stems, at, 360);
  return {
    count: k,
    /** 0 the field as she first sees it .. 1 the grey return (dull, drooping). */
    setFade(v) {
      v = Math.max(0, Math.min(1, v));
      if (Math.abs(v - fade.v) < 0.01) return;
      fade.v = v;
      write(v);
    },
    get fade() { return fade.v; },
    bandAt,
  };
}
const _up = new THREE.Vector3(0, 1, 0), _side = new THREE.Vector3(), _droop = new THREE.Quaternion();

// ---------------------------------------------------------------------------------------------- 塔冠之国
const stoneW = mat.stone(0xc2b08f), stoneT = mat.stone(0xb7a382), stoneD = mat.stone(0x9c8a6c), cap = mat.stone(0xd8c9aa),
  pave = mat.stone(0xb9ab93), paveD = mat.stone(0xa0927b), woodD = mat.wood(0x5a4130), roofR = mat.tile(0xa65a3e), iron = mat.metal(0x4a4440),
  bronze = mat.metal(0xb08a4a), water = mat.paint(0x4d6f7a);
const TOWERS = 14, SEGS = 56, WALL_H = 7.5, WALL_T = 2.0, GATE_W = 5.2, GATE_H = 5.4;
/** Angle of a point round the ring: x = sin a, z = cos a (a = 0 the south gate, π the north gate toward the wood). */
const ringXZ = (a, r) => [Math.sin(a) * r, Math.cos(a) * r];

function crownWall(site) {
  const R = CROWN.r, H = CROWN.y, lite = G.quality?.mobile || G.quality?.name === 'low';
  const seg = (2 * Math.PI) / SEGS;
  for (let j = 0; j < SEGS; j++) {
    const a = j * seg, [x, z] = ringXZ(a, R), L = 2 * R * Math.sin(seg / 2) + 0.35;
    const outer = ringXZ(a, R + 1.6), foot = Math.min(H, site.h(outer[0], outer[1])) - 0.6;
    const gate = j === 0 || j === SEGS / 2;
    const g = new THREE.Group();
    const top = H + WALL_H;
    if (gate) {
      // the gate: two piers, the wall carried over the opening on a lintel, a pointed hood over it
      for (const s of [-1, 1]) {
        const pw = (L - GATE_W) / 2 + 0.9;
        g.add(box(pw, top - foot, WALL_T + 0.6, stoneT, s * (GATE_W / 2 + pw / 2), (top + foot) / 2 - H, 0));
        site.colBox(x + Math.cos(a) * s * (GATE_W / 2 + pw / 2), z - Math.sin(a) * s * (GATE_W / 2 + pw / 2), pw / 2, WALL_T / 2 + 0.3, a, foot, top);
      }
      g.add(box(GATE_W + 0.2, top - (H + GATE_H), WALL_T + 0.6, stoneT, 0, (top + H + GATE_H) / 2 - H, 0));
      g.add(box(GATE_W + 0.8, 0.5, WALL_T + 0.9, cap, 0, GATE_H + 0.25, 0));
      const hood = cone(GATE_W * 0.62, 1.6, stoneD, 0, GATE_H + 1.3, 0, 4);
      hood.rotation.y = Math.PI / 4; hood.scale.set(1, 1, 0.3);
      g.add(hood);
      site.colBox(x, z, GATE_W / 2 + 0.2, WALL_T / 2 + 0.3, a, H + GATE_H, top);
      // the road through: stone setts on the ground under the arch
      g.add(box(GATE_W, 0.12, WALL_T + 4, paveD, 0, 0.06, 0));
    } else {
      g.add(box(L, top - foot, WALL_T, stoneW, 0, (top + foot) / 2 - H, 0));
      site.colBox(x, z, L / 2, WALL_T / 2, a, foot, top);
    }
    // string course, wall walk and the crenellated parapet on the outer edge
    g.add(box(L, 0.22, WALL_T + 0.18, cap, 0, WALL_H - 0.11, 0));
    const merl = lite ? 2 : 3;
    for (let i = 0; i < merl; i++) g.add(box(L / (merl * 2) , 1.1, 0.5, stoneT, -L / 2 + (i + 0.5) * (L / merl), WALL_H + 0.55, WALL_T / 2 - 0.25));
    site.add(g, x, H, z, a);
    site.platBox(x, z, L / 2, WALL_T / 2, a, top, 0.4);
  }
  // fourteen square towers between the gates, standing half out of the wall
  for (let i = 0; i < TOWERS; i++) {
    const a = ((i + 0.5) / TOWERS) * Math.PI * 2, [x, z] = ringXZ(a, R + 0.9);
    const foot = Math.min(H, site.h(...ringXZ(a, R + 3.4))) - 0.8, top = H + 12.5 + (i % 3) * 0.6, w = 5.0;
    const g = new THREE.Group();
    g.add(box(w + 0.7, H + 1.6 - foot, w + 0.7, stoneD, 0, (H + 1.6 + foot) / 2 - H, 0));          // battered foot
    g.add(box(w, top - foot, w, stoneT, 0, (top + foot) / 2 - H, 0));
    g.add(box(w + 0.35, 0.3, w + 0.35, cap, 0, top - H - 0.15, 0));
    for (let s = 0; s < 4; s++) {
      const side = new THREE.Group();
      side.rotation.y = (s * Math.PI) / 2;
      for (let m = 0; m < (lite ? 2 : 3); m++) side.add(box(0.9, 1.15, 0.45, stoneT, -1.6 + m * (lite ? 3.2 : 1.6), top - H + 0.55, w / 2 - 0.2));
      // two arrow slits on each face
      for (const y of [4.5, 8.5]) side.add(box(0.16, 1.1, 0.08, mat.paint(0x2e2a26), 0, y, w / 2 + 0.02));
      g.add(side);
    }
    site.add(g, x, H, z, a);
    site.colBox(x, z, w / 2, w / 2, a, foot, top);
    site.platBox(x, z, w / 2, w / 2, a, top, 0.4);
  }
}

function crownTown(site) {
  const H = CROWN.y;
  // the main street gate to gate and the plaza with its well
  const g = new THREE.Group();
  g.add(box(5, 0.1, CROWN.r * 2 - 2, pave, 0, 0.05, 0));
  const plaza = cyl(7.5, 7.5, 0.12, pave, 0, 0.06, 2, 28);
  g.add(plaza);
  g.add(cyl(1.25, 1.35, 0.85, stoneD, 0, 0.45, 2, 14), cyl(1.0, 1.0, 0.06, water, 0, 0.8, 2, 14));
  for (const s of [-1, 1]) g.add(box(0.14, 2.2, 0.14, woodD, s * 1.05, 1.5, 2));
  g.add(box(2.4, 0.16, 0.18, woodD, 0, 2.6, 2), cyl(0.09, 0.09, 0.4, iron, 0, 2.3, 2, 8));
  site.add(g, 0, H, 0);
  site.colCyl(0, 2, 1.35, H, H + 1);
  // the church: a nave along x, its front to the plaza, and a bell tower with an open belfry
  const ch = new THREE.Group(), cw = 13, cd = 7, chh = 7;
  ch.add(box(cw, chh, cd, stoneW, 0, chh / 2, 0));
  const roof = new THREE.Shape();
  roof.moveTo(-cd / 2 - 0.5, 0); roof.lineTo(cd / 2 + 0.5, 0); roof.lineTo(0, 3.2); roof.closePath();
  const rg = new THREE.Mesh(new THREE.ExtrudeGeometry(roof, { depth: cw + 0.8, bevelEnabled: false }), roofR);
  rg.rotation.y = Math.PI / 2; rg.position.set(-(cw + 0.8) / 2, chh, 0);
  ch.add(rg);
  const front = new THREE.Shape();
  front.moveTo(-cd / 2, 0); front.lineTo(cd / 2, 0); front.lineTo(cd / 2, 1.2); front.lineTo(0, 4.4); front.lineTo(-cd / 2, 1.2); front.closePath();
  const fg = new THREE.Mesh(new THREE.ExtrudeGeometry(front, { depth: 0.5, bevelEnabled: false }), stoneT);
  fg.rotation.y = -Math.PI / 2; fg.position.set(-cw / 2, chh - 0.5, 0);
  ch.add(fg);
  ch.add(box(0.3, 3.2, 1.8, woodD, -cw / 2 - 0.05, 1.6, 0), cyl(0.9, 0.9, 0.18, mat.paint(0x9a8a6a), -cw / 2 - 0.12, chh + 1.6, 0, 16));
  ch.children[ch.children.length - 1].rotation.z = Math.PI / 2;
  site.add(ch, 15, H, -4);
  site.colBox(15, -4, cw / 2, cd / 2, 0, H, H + chh + 2.5);
  site.footprint(15, -4, 0, cw / 2, cd / 2, H + chh, 41);
  const bt = new THREE.Group(), bw = 3.2, bh = 15.5;
  bt.add(box(bw, bh - 3, bw, stoneT, 0, (bh - 3) / 2, 0));
  for (const [sx, sz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) bt.add(box(0.55, 3, 0.55, stoneT, sx * (bw / 2 - 0.27), bh - 1.5, sz * (bw / 2 - 0.27)));
  bt.add(box(bw + 0.3, 0.3, bw + 0.3, cap, 0, bh - 3, 0), box(bw + 0.3, 0.3, bw + 0.3, cap, 0, bh, 0));
  const spire = cone(bw * 0.78, 3.4, roofR, 0, bh + 1.85, 0, 4);
  spire.rotation.y = Math.PI / 4;
  bt.add(spire);
  const bell = new THREE.Group();
  bell.add(cyl(0.38, 0.62, 0.9, bronze, 0, 0, 0, 14), sphere(0.38, bronze, 0, 0.42, 0, 12, 8), box(1.6, 0.14, 0.14, woodD, 0, 0.9, 0));
  bell.position.set(0, bh - 1.7, 0);
  bt.add(bell);
  site.add(bt, 10, H, -11.5);
  site.colBox(10, -11.5, bw / 2, bw / 2, 0, H, H + bh - 3);
  site.platBox(10, -11.5, bw / 2 + 0.15, bw / 2 + 0.15, 0, H + bh + 0.15, 0.3);
  site.footprint(10, -11.5, 0, bw / 2, bw / 2, H + bh, 42);
  // houses of the hometown's kind, fronts to the street (rot: their +z face turned toward it)
  const E = -Math.PI / 2, W = Math.PI / 2;
  const houses = [
    [-7.5, -30, W], [-7.5, -20.5, W], [-7.5, -11.5, W], [-7.5, 22, W], [-7.5, 31, W],
    [7.5, -30, E], [7.5, -20.5, E], [7.5, 14, E], [7.5, 23, E], [7.5, 31.5, E],
    [-18, -24, W], [18, -23, E], [19, 20, E], [-17, 24, W], [24, 6, E],
  ];
  houses.forEach(([x, z, rot], i) => homeHouse(site, x, z, 7.4, 7.6, 6.6 + (i % 3) * 0.7, rot, 50 + i, H));
}

/** World builder: the flower sea and 塔冠之国 (structures.js list, place ids 'flowerSea' and 'crown'). */
export async function buildFlowerLands(ctx) {
  const sea = buildFlowerSea(ctx);
  await ctx.step('flowers:sea');
  const site = new Site('crown', CROWN.x, CROWN.z);
  crownWall(site);
  await ctx.step('crown:walls');
  crownTown(site);
  await ctx.step('crown:town');
  await site.bakeSliced(ctx.step);
  ctx.place('crown', { group: site.baked, site });
  ctx.place('flowerSea', { sea, noLOD: true, setFade: (v) => sea.setFade(v) });
}
