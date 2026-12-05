// Episode three 「第三话　如花般的少女」 (story round 2026-12): the deep wood she flies under (the light shafts she follows,
// the soft ceiling of the canopy, the branch that hooks her hat), the flower sea opening out (an aerial reveal, a wake of
// petals), the girl and her bouquet, the guards of 塔冠之国 (the bouquet snatched, handed back, given up), the walk round
// the walls, the night at the inn, the return to a grey field and what the girl has become, the walker in the rain,
// and half a year on, the bookstall and the 魔法统合协会 paper. docs/api/story.md "Episode three".
// Nothing here owns quest state: progress goes into the step's vars and the quest engine advances on its checks.
import * as T from 'three';
import { G } from '../core/game.js';
import { smoothstep } from '../core/util.js';
import { t } from '../core/i18n.js';
import { mat } from '../world/builders/kit.js';
import { GRADES, lookOf } from '../render/post.js';
import { DEEPWOOD, FLOWER_SEA, CROWN } from '../data/journey-map.js';
import { deepwoodEllipse } from '../world/flora/deepwood.js';

const TAU = Math.PI * 2;
const V = (x = 0, y = 0, z = 0) => new T.Vector3(x, y, z);
const _a = V(), _b = V(), _c = V(), _q = new T.Quaternion();
const UP = V(0, 1, 0);
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const burst = (p, color, scale = 0.6) => G.fx?.burst?.('summon', p, { color, scale });

/** Height (m) over the wood's floor that the closed canopy lets her climb to. */
const CEIL = 11;
/** The light shafts she follows under the canopy (DEEPWOOD.glints), collected within this many metres. */
const GLINT_R = 5;
// the walk round 塔冠之国 (flower-lands.js crownTown / crownWall): the plaza's well, beside the open belfry, the south wall walk
const TOUR = [
  { id: 'well', x: CROWN.x, y: CROWN.y, z: CROWN.z + 2, view: [-5.5, 2.6, 6.5], look: [0, 1.0, 0] },
  // from high over the belfry, out over the north wall to the wood (the flower sea lies north-west, hidden in it)
  { id: 'belfry', x: CROWN.x + 10, y: CROWN.y + 13, z: CROWN.z - 11.5, view: [5, 11, 9], look: [-38, -16, -80] },
  { id: 'rampart', x: CROWN.x + Math.sin(0.3) * (CROWN.r - 0.3), y: CROWN.y + 7.5, z: CROWN.z + Math.cos(0.3) * (CROWN.r - 0.3), view: [-3, 2.2, -4], look: [8, -6, 60] },
];
// the steps of the return visit (the field faded, the girl as she now is)
const GREY = ['grey', 'field', 'rain', 'paper'];
const BRIGHT_PETALS = ['meadow', 'girl', 'crown'];
// the grey return's picture (a grade of its own): colour drains out of everything
// near the field (grass, wood, sky), so the red bloom on the girl is the one strong colour left in frame (G.post.setGrade)
const GREY_GRADE = { sat: 0.42, vib: 0, knee: 0, contrast: 0.97, midLift: 0, lift: [0.016, 0.018, 0.024], gain: [0.95, 0.96, 0.985], sh: [0.97, 0.99, 1.04], vig: 0.2, vigCol: [0.66, 0.68, 0.72] };

function canvas(w, h) {
  const cv = document.createElement('canvas');
  cv.width = w;
  cv.height = h;
  return [cv, cv.getContext('2d')];
}
function tex(cv) {
  const tx = new T.CanvasTexture(cv);
  tx.colorSpace = T.SRGBColorSpace;
  return tx;
}
// a shaft of light through a gap in the canopy: bright where it leaves the leaves, thinning toward the floor
function shaftFace() {
  const [cv, g] = canvas(16, 128);
  const r = g.createLinearGradient(0, 0, 0, 128);
  r.addColorStop(0, 'rgba(255,250,225,0)');
  r.addColorStop(0.12, 'rgba(255,248,220,0.85)');
  r.addColorStop(0.55, 'rgba(255,240,200,0.4)');
  r.addColorStop(1, 'rgba(255,236,190,0)');
  g.fillStyle = r;
  g.fillRect(0, 0, 16, 128);
  return tex(cv);
}
function glintFace() {
  const [cv, g] = canvas(64, 64);
  const r = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  r.addColorStop(0, 'rgba(255,252,230,1)');
  r.addColorStop(0.3, 'rgba(255,236,170,0.55)');
  r.addColorStop(1, 'rgba(255,226,150,0)');
  g.fillStyle = r;
  g.fillRect(0, 0, 64, 64);
  return tex(cv);
}

export function createFlowersBeats(S) {
  const root = new T.Group();
  root.name = 'journey:flowers-beats';
  G.scene.add(root);
  const wood = mat.wood(0x5b4532), leafM = mat.paint(0x4f7a3a), shawl = mat.cloth(0xeae4d0), knot = mat.cloth(0xc85a5e),
    stemM = mat.paint(0x5d8a3e), vineM = mat.paint(0x46683a), spotM = new T.MeshBasicMaterial({ color: 0x9fc08a, transparent: true, opacity: 0.5, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2 }),
    bloomM = mat.paint(0xb3172b), bloomIn = mat.paint(0x7e0f22);
  const PETAL = [mat.paint(0xd8303a), mat.paint(0x4f6fd0), mat.paint(0xf0c43a)];
  const sphere = new T.SphereGeometry(1, 10, 7), cylinder = new T.CylinderGeometry(1, 1, 1, 7);
  const mesh = (geo, m, parent, x = 0, y = 0, z = 0, sx = 1, sy = 1, sz = 1) => {
    const o = new T.Mesh(geo, m);
    o.position.set(x, y, z);
    o.scale.set(sx, sy, sz);
    o.castShadow = true;
    parent.add(o);
    return o;
  };

  // ---- the bouquet: her flowers wrapped in the girl's shawl, knotted at the stems (held against the chest) ------------
  function makeBouquet() {
    const g = new T.Group();
    g.add(new T.Mesh(new T.CylinderGeometry(0.15, 0.06, 0.34, 10), shawl));
    mesh(sphere, knot, g, 0, -0.16, 0, 0.07, 0.05, 0.07);
    for (let i = 0; i < 17; i++) {
      const a = i * 2.39996, r = 0.04 + 0.1 * Math.sqrt(i / 17);
      const x = Math.cos(a) * r, z = Math.sin(a) * r, y = 0.2 + 0.07 * (1 - r / 0.14);
      mesh(cylinder, stemM, g, x * 0.8, y - 0.06, z * 0.8, 0.007, 0.12, 0.007);
      mesh(sphere, PETAL[i % 3], g, x, y, z, 0.045, 0.028, 0.045);
    }
    g.visible = false;
    return g;
  }
  const bouquet = makeBouquet(), bunch = makeBouquet();
  // who holds the bouquet: 'elaina' | an episode-three cast id | null (gone)
  const held = { who: null, rig: null };
  function rigOf(who) {
    return who === 'elaina' ? G.player?.rig : S.npcs.get(who)?.actor || null;
  }
  function hold(who) {
    held.rig?.detach?.(bouquet);
    bouquet.removeFromParent();
    held.who = who;
    held.rig = null;
    bouquet.visible = false;
    attachBouquet();
  }
  function attachBouquet() {
    const rig = held.who ? rigOf(held.who) : null;
    if (!rig || rig === held.rig) return;
    held.rig?.detach?.(bouquet);
    held.rig = rig;
    // in her arms, against the chest (the upper chest's frame is the body's: +y up, +z forward)
    rig.attach(bouquet, rig.bones?.upperChest ? 'upperChest' : 'chest', { pos: [0.04, -0.12, 0.2], rot: [0.35, 0, -0.2] });
    bouquet.visible = true;
  }

  // ---- the branch that hooks her hat ------------------------------------------------------------------------------------
  const branch = new T.Group(), sway = new T.Group();
  branch.add(sway);
  {
    const L = 2.8;
    mesh(new T.CylinderGeometry(0.018, 0.055, L, 7), wood, sway, 0, L / 2, 0);
    for (const [y, a, l] of [[0.9, 0.9, 0.7], [1.6, -1.1, 0.55], [2.2, 0.7, 0.45], [2.6, -0.5, 0.3]]) {
      const tw = new T.Group();
      tw.position.y = y;
      tw.rotation.z = a;
      sway.add(tw);
      mesh(new T.CylinderGeometry(0.008, 0.018, l, 5), wood, tw, 0, l / 2, 0);
      for (let k = 0; k < 4; k++) mesh(sphere, leafM, tw, (k % 2 ? 0.05 : -0.05), l * (0.35 + k * 0.18), 0.02, 0.07, 0.012, 0.045).rotation.z = k % 2 ? 0.6 : -0.6;
    }
    for (let k = 0; k < 6; k++) mesh(sphere, leafM, sway, (k % 2 ? 0.06 : -0.06), 1.2 + k * 0.26, 0, 0.08, 0.012, 0.05);
    branch.visible = false;
    root.add(branch);
  }
  const snag = { on: false, pin: V(), dir: V(), perp: V(), wob: 0, told: false };

  // ---- the light shafts under the canopy ------------------------------------------------------------------------------
  const shaftTex = shaftFace(), glintTex = glintFace();
  const shaftMat = new T.MeshBasicMaterial({ map: shaftTex, color: 0xfff0c8, transparent: true, opacity: 0.5, blending: T.AdditiveBlending, depthWrite: false, side: T.DoubleSide });
  const shaftGeo = new T.CylinderGeometry(1.1, 2.3, 18, 14, 1, true);
  const glints = DEEPWOOD.glints.map(([x, z], i) => {
    const g = new T.Group();
    const sh = new T.Mesh(shaftGeo, shaftMat);
    sh.position.y = 9;
    g.add(sh);
    const sp = new T.Sprite(new T.SpriteMaterial({ map: glintTex, color: 0xfff2c4, transparent: true, depthWrite: false, blending: T.AdditiveBlending }));
    sp.scale.setScalar(2.2);
    sp.position.y = 3.6;
    g.add(sp);
    g.visible = false;
    root.add(g);
    return { i, x, z, g, sp, pos: V(x, 0, z) };
  });

  // ---- petals stirred up by the broom over the flower sea (first visit) ----------------------------------------------
  const PN = G.quality?.mobile ? 60 : G.quality?.name === 'low' ? 90 : G.quality?.name === 'high' ? 200 : 140;
  const pPos = new Float32Array(PN * 3).fill(-1e4), pCol = new Float32Array(PN * 3), pVel = new Float32Array(PN * 3), pLife = new Float32Array(PN);
  const pGeo = new T.BufferGeometry();
  pGeo.setAttribute('position', new T.BufferAttribute(pPos, 3).setUsage(T.DynamicDrawUsage));
  pGeo.setAttribute('color', new T.BufferAttribute(pCol, 3));
  const COLS = [new T.Color(0xe0414a), new T.Color(0x5a7ee0), new T.Color(0xf4cc44), new T.Color(0xf6efe4)];
  for (let i = 0; i < PN; i++) COLS[i % 4].toArray(pCol, i * 3);
  const petals = new T.Points(pGeo, new T.PointsMaterial({ size: 0.16, vertexColors: true, transparent: true, depthWrite: false }));
  petals.frustumCulled = false;
  petals.visible = false;
  root.add(petals);
  let pNext = 0, pAcc = 0, pAlive = 0;

  // ---- the bookstall (half a year on) -----------------------------------------------------------------------------------
  let stall = null;
  function buildStall() {
    if (stall || !G.world) return;
    const a = S.anchor('bookstall'), f = G.world.ANCHORS.bookstall?.face || 0;
    stall = new T.Group();
    stall.position.set(a.x + Math.sin(f) * 1.1, G.world.heightAt(a.x + Math.sin(f) * 1.1, a.z + Math.cos(f) * 1.1), a.z + Math.cos(f) * 1.1);
    stall.rotation.y = f;
    root.add(stall);
    const plank = mat.wood(0x7a5a3c), cloth = mat.cloth(0x8a5a7a), cloth2 = mat.cloth(0xefe6d6), paper = mat.paper(0xf1ead8);
    const box = (w, h, d, m, x, y, z) => mesh(new T.BoxGeometry(1, 1, 1), m, stall, x, y, z, w, h, d);
    box(2.2, 0.08, 0.85, plank, 0, 0.86, 0);
    for (const x of [-1.0, 1.0]) for (const z of [-0.35, 0.35]) box(0.07, 0.86, 0.07, plank, x, 0.43, z);
    for (const x of [-1.12, 1.12]) for (const z of [-0.42, 0.42]) box(0.05, 2.25, 0.05, plank, x, 1.12, z);
    const awn = box(2.5, 0.04, 1.2, cloth, 0, 2.3, 0.08);
    awn.rotation.x = -0.18;
    for (let i = 0; i < 5; i++) box(0.5, 0.045, 1.21, i % 2 ? cloth2 : cloth, -1.0 + i * 0.5, 2.31, 0.08).rotation.x = -0.18;
    // the books in stacks and leaning rows, the paper in a pile with a stone on it
    const spines = [0x6a3a2e, 0x2e4a6a, 0x5a6a3a, 0x8a6a3a, 0x4a3a5a, 0x7a2e3a];
    for (let i = 0; i < 9; i++) box(0.05 + (i % 3) * 0.012, 0.24 + (i % 2) * 0.05, 0.17, mat.cloth(spines[i % 6]), -0.95 + i * 0.075, 1.02 + (i % 2) * 0.025, -0.18);
    for (let i = 0; i < 4; i++) box(0.24, 0.05, 0.18, mat.cloth(spines[(i + 2) % 6]), 0.0, 0.925 + i * 0.05, -0.12).rotation.y = i * 0.2;
    for (let i = 0; i < 6; i++) box(0.42, 0.012, 0.3, paper, 0.62, 0.91 + i * 0.012, 0.12).rotation.y = (i % 2 ? 0.04 : -0.05);
    mesh(sphere, mat.stone(0x9a9488), stall, 0.62, 0.99, 0.12, 0.07, 0.045, 0.06);
    stall.visible = false;
  }

  // ---- the girl as she now is: vines, faint spots, a red bloom round her waist; the brother's legs held by vines ------
  function helix(len, r, turns, axis, phase = 0) {
    const pts = [];
    for (let i = 0; i <= 28; i++) {
      const k = i / 28, a = phase + k * turns * TAU, u = (k - 0.5) * len, c = Math.cos(a) * r, s = Math.sin(a) * r;
      pts.push(axis === 'x' ? V(u, c, s) : axis === '-y' ? V(c, -u, s) : V(c, u, s));
    }
    return new T.TubeGeometry(new T.CatmullRomCurve3(pts), 48, 0.011, 5, false);
  }
  let vineGeo = null, bloomGroup = null;
  function vines() {
    if (vineGeo) return vineGeo;
    vineGeo = {
      chest: helix(0.42, 0.15, 2.3, 'y'),
      neck: helix(0.12, 0.065, 1.5, 'y', 1),
      arm: helix(0.26, 0.048, 2.6, 'x'),
      upper: helix(0.26, 0.06, 2.0, 'x', 2),
      thigh: helix(0.38, 0.085, 2.4, '-y'),
      shin: helix(0.36, 0.06, 2.6, '-y', 1.4),
    };
    return vineGeo;
  }
  function leaves(parent, n, len, axis, r) {
    for (let k = 0; k < n; k++) {
      const u = (k / (n - 1) - 0.5) * len, a = k * 2.1;
      const l = mesh(sphere, vineM, parent, 0, 0, 0, 0.032, 0.007, 0.02);
      if (axis === 'x') l.position.set(u, Math.cos(a) * r, Math.sin(a) * r);
      else l.position.set(Math.cos(a) * r, axis === '-y' ? -u : u, Math.sin(a) * r);
      l.rotation.set(a, a * 0.7, 0.4);
    }
  }
  function bloom() {
    if (bloomGroup) return bloomGroup.clone();
    // a cup of petals too big for any flower: outer ring spread wide, inner ring standing up round her waist
    const g = new T.Group();
    const petal = new T.SphereGeometry(1, 12, 8);
    for (let i = 0; i < 13; i++) {
      const a = (i / 13) * TAU, p = new T.Group();
      p.rotation.y = a;
      g.add(p);
      const m = mesh(petal, bloomM, p, 0, 0.12, 0.6, 0.3, 0.05, 0.5);
      m.rotation.x = -0.55;
    }
    for (let i = 0; i < 9; i++) {
      const a = ((i + 0.5) / 9) * TAU, p = new T.Group();
      p.rotation.y = a;
      g.add(p);
      const m = mesh(petal, i % 2 ? bloomIn : bloomM, p, 0, 0.26, 0.3, 0.2, 0.04, 0.34);
      m.rotation.x = -1.1;
    }
    mesh(sphere, mat.paint(0x6a7a3a), g, 0, -0.02, 0, 0.36, 0.08, 0.36);
    bloomGroup = g;
    return g.clone();
  }
  /** Episode-cast spawn: the girl and her brother in the grey field (recolor(re, hex) sets a cel slot outright). */
  function dress(n, recolor) {
    const rig = n.actor;
    if (!rig) return;
    const id = S.current()?.id || '';
    const grey = G.quests?.isActive?.('flowers') && GREY.includes(id);
    if (n.id === 'flowerGirl' && grey) {
      n.still = true;
      n.age = 0;
      rig.blinkEnabled = false;
      rig.fidgets = false;
      rig.setExpression?.('surprised', 0.18);
      recolor?.(/^(Face|Body)$/, 0xd3dcbf);
      const v = vines(), B = rig.bones || {};
      const at = (bone, geo, axis, r, n2 = 4) => {
        if (!B[bone]) return;
        const o = new T.Mesh(geo, vineM);
        rig.attach(o, bone, {});
        leaves(o, n2, 0.3, axis, r + 0.01);
      };
      at('upperChest', v.chest, 'y', 0.15, 6);
      at('neck', v.neck, 'y', 0.065, 2);
      at('armL', v.upper, 'x', 0.06);
      at('armR', v.upper, 'x', 0.06);
      at('foreL', v.arm, 'x', 0.048);
      at('foreR', v.arm, 'x', 0.048);
      at('thighL', v.thigh, '-y', 0.085);
      at('thighR', v.thigh, '-y', 0.085);
      // faint spots: cheeks, throat, the backs of the hands
      const spot = (bone, pos, s) => {
        if (!B[bone]) return;
        const d = new T.Mesh(sphere, spotM);
        rig.attach(d, bone, { pos, scale: [s, s * 0.8, s * 0.35] });
      };
      spot('head', [0.045, 0.045, 0.075], 0.022);
      spot('head', [-0.05, 0.03, 0.07], 0.017);
      spot('head', [0.0, 0.11, 0.08], 0.015);
      spot('neck', [0.02, 0.04, 0.045], 0.018);
      spot('foreL', [0.12, 0.03, 0.03], 0.022);
      spot('foreR', [-0.1, 0.035, 0.03], 0.02);
      if (B.hips) rig.attach(bloom(), 'hips', { pos: [0, -0.05, 0.08] });
    } else if (n.id === 'brother' && grey) {
      n.still = true;
      const v = vines(), B = rig.bones || {};
      for (const [bone, geo, r] of [['thighL', v.thigh, 0.085], ['thighR', v.thigh, 0.085], ['kneeL', v.shin, 0.06], ['kneeR', v.shin, 0.06]]) {
        if (!B[bone]) continue;
        const o = new T.Mesh(geo, vineM);
        rig.attach(o, bone, {});
        leaves(o, 4, 0.3, '-y', r + 0.01);
      }
    }
  }

  // ---- step bookkeeping ------------------------------------------------------------------------------------------------
  let key = null, clock = 0, fadeWant = 0, fadeHad = -1, guardLeft = false;
  const told = {};
  const count = (map) => (map ? Object.keys(map).length : 0);
  const vars = () => (G.quests?.trackedId() === 'flowers' ? S.vars() || {} : {});
  function mark(name, id) {
    const v = vars();
    v[name] ||= {};
    if (v[name][id]) return false;
    v[name][id] = 1;
    G.quests.refresh();
    S.save();
    return true;
  }
  function flag(name) {
    const v = vars();
    if (v[name]) return;
    v[name] = 1;
    G.quests.refresh();
    S.save();
  }
  const active = () => G.quests?.trackedId() === 'flowers';
  // anchors read every frame (copies taken once: the anchors never move)
  const fixed = {};
  const anchor = (id) => (fixed[id] ||= S.anchor(id));
  function reset(id, restore = false) {
    key = active() ? id : '';
    clock = 0;
    guardLeft = false;
    leaving.t = -1;
    walker.t = -1;
    for (const k in told) delete told[k];
    snag.on = false;
    branch.visible = false;
    for (const gl of glints) {
      gl.g.visible = key === 'canopy' && !vars().glints?.[gl.i];
      if (gl.g.visible) gl.g.position.set(gl.x, (gl.pos.y = G.world.heightAt(gl.x, gl.z)), gl.z);
    }
    // the field: bright and saturated on the first visit, faded and drooping from the return on (and ever after)
    fadeWant = (key && GREY.includes(key)) || G.quests?.isDone?.('flowers') ? 1 : 0;
    // the bouquet: in the girl's lap while she talks, then with Elaina until she gives it up at the gate
    hold(['crown', 'stopped', 'contraband'].includes(key) ? 'elaina' : null);
    bunch.removeFromParent();
    bunch.visible = false;
    walker.rig = null;
    // the girl and her brother are dressed for the step on their next spawn
    if (key === 'grey' || (restore && GREY.includes(key))) { S.npcs.respawn?.('flowerGirl'); S.npcs.respawn?.('brother'); }
    if (key === 'paper' || G.quests?.isDone?.('flowers')) buildStall();
    if (stall) stall.visible = key === 'paper' || !!G.quests?.isDone?.('flowers');
    if (key === 'paper' && (!restore || !vars().moved)) halfYear(restore);
  }

  /** A scene takes the controls mid-flight: lift her a little so the broom does not settle and drop her off (broom.js
   *  lands a slow broom that is skimming the ground). */
  function steady(P) {
    if (P.onBroom && P.broom) P.broom.vy = Math.max(P.broom.vy, 2.5);
  }

  // ---- the walk into the wood, the canopy, the snag --------------------------------------------------------------------
  const laneYaw = (i) => {
    const L = DEEPWOOD.lane, [ax, az] = L[i], [bx, bz] = L[Math.min(L.length - 1, i + 1)];
    return Math.atan2(bx - ax, bz - az);
  };
  /** The woods step is done at the wood's west edge: her thought, then she sinks under the canopy at the lane's mouth. */
  async function enterWood() {
    if (S.busy) return;
    S.busy = true;
    const session = S.session;
    try {
      await G.dialogue.play('woods');
      if (session !== S.session) return;
      const P = G.player, [x0, z0] = DEEPWOOD.lane[0], yaw = laneYaw(0);
      const x = x0 - Math.sin(yaw) * 8, z = z0 - Math.cos(yaw) * 8, gy = G.world.heightAt(x, z);
      if (P.pos.y - gy > CEIL - 2 || Math.hypot(P.pos.x - x, P.pos.z - z) > 30) {
        P.setControl(false);
        G.ui?.fade?.(1, 0.45, '#000');
        await wait(520);
        if (session !== S.session) return;
        P.teleport(x, gy + (P.onBroom ? 3.2 : 0.05), z);
        P.yaw = yaw;
        if (P.onBroom) { P.broom.heading = P.broom.course = yaw; P.broom.speed = 0; }
        G.cam?.snap?.();
        G.ui?.fade?.(0, 0.8, '#000');
        P.setControl(true);
      }
    } finally {
      if (session === S.session) S.busy = false;
    }
  }
  function canopy(dt) {
    const P = G.player;
    for (const gl of glints) {
      if (!gl.g.visible) continue;
      gl.sp.material.opacity = 0.6 + 0.4 * Math.sin(clock * 2.6 + gl.i);
      if (Math.hypot(P.pos.x - gl.x, P.pos.z - gl.z) < GLINT_R && P.pos.y - gl.pos.y < CEIL + 1 && mark('glints', gl.i)) {
        gl.g.visible = false;
        burst(_a.set(gl.x, P.pos.y + 0.4, gl.z), 0xfff0c0, 0.55);
        G.audio?.sfx?.('ui_chime');
        G.ui?.toast?.(t('story.ui.glint'), { icon: 'sun', dur: 1.8 });
      }
    }
  }
  /** The closed canopy: she cannot climb out of the wood until it opens on the flower sea. */
  function ceiling(dt) {
    const P = G.player, x = P.pos.x, z = P.pos.z;
    if (deepwoodEllipse(x, z) > 0.95 || Math.hypot(x - FLOWER_SEA.x, z - FLOWER_SEA.z) < FLOWER_SEA.r + 12) return;
    const lim = G.world.heightAt(x, z) + CEIL;
    if (P.pos.y <= lim) return;
    // pressed down softly from above (a player who came in high is not snapped through the crowns)
    P.pos.y = Math.max(lim, P.pos.y - 14 * dt);
    if (P.onBroom) P.broom.vy = Math.min(P.broom.vy, 0);
    else if (P.vel.y > 0) P.vel.y = 0;
    if (!told.ceiling) {
      told.ceiling = 1;
      G.ui?.toast?.(t('story.ui.ceiling'), { dur: 2.6 });
    }
  }
  async function snagStart() {
    const P = G.player, L = DEEPWOOD.lane;
    if (S.busy) return;
    S.busy = true;
    const session = S.session;
    try {
      snag.on = true;
      snag.pin.copy(P.pos);
      snag.dir.set(L[4][0] - L[2][0], 0, L[4][1] - L[2][1]).normalize();
      snag.perp.set(-snag.dir.z, 0, snag.dir.x);
      if (P.onBroom) { P.broom.speed = 0; P.broom.strafe = 0; P.broom.vy = 0; }
      P.vel.set(0, 0, 0);
      steady(P);
      // the branch reaches in from her left, its tip at the brim of her hat
      const head = P.rig?.bones?.head;
      if (head) head.getWorldPosition(_a).add(_b.set(0, 0.2, 0));
      else _a.copy(P.pos).add(_b.set(0, 1.75, 0));
      _a.addScaledVector(snag.dir, 0.12);
      _b.copy(_a).addScaledVector(snag.perp, 2.45).add(_c.set(0, 1.3, 0));
      branch.position.copy(_b);
      branch.quaternion.setFromUnitVectors(UP, _c.subVectors(_a, _b).normalize());
      branch.visible = true;
      snag.wob = 1;
      G.audio?.sfx?.('hit_body', { pos: P.pos });
      await G.dialogue.play('snag');
      if (session !== S.session) return;
      G.ui?.toast?.(G.dialogue.fill(t('story.ui.snagged')), { dur: 4.5 });
    } finally {
      if (session === S.session) S.busy = false;
    }
  }
  function snagHold() {
    const P = G.player;
    _a.subVectors(P.pos, snag.pin);
    const along = _a.x * snag.dir.x + _a.z * snag.dir.z, lat = _a.x * snag.perp.x + _a.z * snag.perp.z;
    if (along > 0.35) {
      P.pos.addScaledVector(snag.dir, 0.35 - along);
      if (P.onBroom && P.broom.speed > 0) P.broom.speed = 0;
      snag.wob = Math.min(1, snag.wob + 0.08);
    }
    if (Math.abs(lat) > 0.7) P.pos.addScaledVector(snag.perp, (Math.sign(lat) * 0.7 - lat));
    if (P.pos.y > snag.pin.y + 0.5) { P.pos.y = snag.pin.y + 0.5; if (P.onBroom) P.broom.vy = Math.min(P.broom.vy, 0); }
    if (along < -1.6 && !S.busy) snagFree();
  }
  async function snagFree() {
    snag.on = false;
    snag.wob = 1.6;
    S.busy = true;
    const session = S.session;
    try {
      G.audio?.sfx?.('ui_chime');
      G.ui?.toast?.(t('story.ui.freed'), { icon: 'item', dur: 2.4 });
      await G.dialogue.play('snagFree');
      if (session === S.session) flag('freed');
    } finally {
      if (session === S.session) S.busy = false;
    }
  }

  // ---- the flower sea opens out ------------------------------------------------------------------------------------------
  async function reveal() {
    if (S.busy) return;
    S.busy = true;
    const session = S.session, P = G.player;
    try {
      if (P.onBroom) P.broom.speed = Math.min(P.broom.speed, 5);
      P.setControl(false);
      steady(P);
      // the camera swings out over the wood's open edge beside her and climbs: she sits low in the frame and the bands
      // of colour open out ahead of her across the clearing (behind her the crowns close in, so it never goes there)
      let ux = FLOWER_SEA.x - P.pos.x, uz = FLOWER_SEA.z - P.pos.z;
      const d = Math.max(1, Math.hypot(ux, uz));
      ux /= d; uz /= d;
      const cx = P.pos.x - ux * 3 + uz * 8, cz = P.pos.z - uz * 3 - ux * 8;
      _a.set(cx, Math.max(P.pos.y, G.world.heightAt(cx, cz)) + 9, cz);
      const lx = P.pos.x + ux * 26, lz = P.pos.z + uz * 26;
      _b.set(lx, G.world.heightAt(lx, lz) + 0.5, lz);
      await G.cam?.cinematic?.({ pos: _a.clone(), look: _b.clone(), dur: 2.4 });
      if (session !== S.session) return;
      await G.dialogue.play('meadow', { cam: false, keepCam: true });
      if (session !== S.session) return;
      G.cam?.release?.();
      flag('seen');
    } finally {
      if (session === S.session) { S.busy = false; P.setControl(true); }
    }
  }
  function petalWake(dt) {
    const P = G.player;
    let emit = 0;
    if (P.onBroom && BRIGHT_PETALS.includes(key) && fadeHad === 0) {
      const sp = Math.abs(P.broom.speed || 0), d = Math.hypot(P.pos.x - FLOWER_SEA.x, P.pos.z - FLOWER_SEA.z);
      if (sp > 3.5 && d < FLOWER_SEA.r - 2 && P.pos.y - G.world.heightAt(P.pos.x, P.pos.z) < 3.8) emit = Math.min(60, sp * 3.2);
    }
    if (emit) {
      pAcc += emit * dt;
      const fx = Math.sin(P.yaw), fz = Math.cos(P.yaw), gy = G.world.heightAt(P.pos.x, P.pos.z);
      while (pAcc >= 1) {
        pAcc -= 1;
        const i = pNext;
        pNext = (pNext + 1) % PN;
        if (pLife[i] <= 0) pAlive++;
        pLife[i] = 1.8 + Math.random() * 1.2;
        pPos[i * 3] = P.pos.x - fx * 0.9 + (Math.random() - 0.5) * 1.6;
        pPos[i * 3 + 1] = gy + 0.5 + Math.random() * 0.4;
        pPos[i * 3 + 2] = P.pos.z - fz * 0.9 + (Math.random() - 0.5) * 1.6;
        pVel[i * 3] = -fx * 1.2 + (Math.random() - 0.5) * 2.4;
        pVel[i * 3 + 1] = 1.6 + Math.random() * 1.8;
        pVel[i * 3 + 2] = -fz * 1.2 + (Math.random() - 0.5) * 2.4;
      }
    }
    if (!pAlive) { petals.visible = false; return; }
    petals.visible = true;
    for (let i = 0; i < PN; i++) {
      if (pLife[i] <= 0) continue;
      pLife[i] -= dt;
      if (pLife[i] <= 0) { pPos[i * 3 + 1] = -1e4; pAlive--; continue; }
      pVel[i * 3 + 1] -= 1.3 * dt;
      const k = 1 - Math.min(1, 1.2 * dt);
      pVel[i * 3] *= k;
      pVel[i * 3 + 2] *= k;
      pPos[i * 3] += (pVel[i * 3] + Math.sin(clock * 3 + i) * 0.4) * dt;
      pPos[i * 3 + 1] += Math.max(-0.7, pVel[i * 3 + 1]) * dt;
      pPos[i * 3 + 2] += (pVel[i * 3 + 2] + Math.cos(clock * 2.6 + i) * 0.4) * dt;
    }
    pGeo.attributes.position.needsUpdate = true;
  }

  // ---- 塔冠之国: the young guard walks off, the tour, the night ----------------------------------------------------------
  const leaving = { t: -1, from: V(), to: V() };
  function leave() {
    const n = S.npcs.get('youngGuard');
    if (!n?.anchor) { guardLeft = true; return; }
    leaving.t = 0;
    leaving.from.copy(n.pos);
    // through the north gate into the town (gate at CROWN.r north of the centre)
    leaving.to.set(CROWN.x, CROWN.y, CROWN.z - CROWN.r + 6);
    n.pose = 'walk';
    S.npcs.setPose('youngGuard', 'walk');
  }
  function leavingTick(dt) {
    leaving.t += dt;
    const d = leaving.from.distanceTo(leaving.to), k = Math.min(1, (leaving.t * 1.35) / d);
    _a.lerpVectors(leaving.from, leaving.to, k);
    _a.y = G.world.groundAt(_a.x, _a.z, CROWN.y + 1);
    S.npcs.walkPose('youngGuard', _a, Math.atan2(leaving.to.x - leaving.from.x, leaving.to.z - leaving.from.z));
    if (k >= 1) {
      leaving.t = -1;
      guardLeft = true;
      S.npcs.stage(true);
    }
  }
  function tour() {
    const P = G.player;
    for (const s of TOUR) {
      if (vars().spots?.[s.id] || S.busy) continue;
      if (Math.hypot(P.pos.x - s.x, P.pos.z - s.z) < 4.5 && Math.abs(P.pos.y - s.y) < 4) tourStop(s);
    }
  }
  async function tourStop(s) {
    S.busy = true;
    const session = S.session, P = G.player;
    try {
      P.setControl(false);
      if (P.onBroom) P.broom.speed = 0;
      steady(P);
      _a.set(s.x + s.view[0], s.y + s.view[1], s.z + s.view[2]);
      _b.set(s.x + s.look[0], s.y + s.look[1], s.z + s.look[2]);
      await G.cam?.cinematic?.({ pos: _a.clone(), look: _b.clone(), dur: 1.4 });
      if (session !== S.session) return;
      await G.dialogue.play('tour_' + s.id, { cam: false, keepCam: true });
      if (session !== S.session) return;
      G.cam?.release?.();
      mark('spots', s.id);
      G.ui?.toast?.(t('story.ui.tour.' + s.id), { icon: 'map', dur: 2.4 });
    } finally {
      if (session === S.session) { S.busy = false; P.setControl(true); }
    }
  }
  /** The inn: lying on the bed, counting the boards of the ceiling until the morning. */
  async function rest() {
    const b = S.anchor('crownBed');
    G.ui?.fade?.(1, 0.4, '#000');
    await wait(450);
    G.cam?.cinematic?.({ pos: V(b.x, b.y + 0.8, b.z), look: V(b.x + 0.5, b.y + 6, b.z + 1.4), dur: 0 });
    G.ui?.fade?.(0, 0.9, '#000');
    await G.dialogue.play('inn', { cam: false, keepCam: true });
    S.beats.hour('dawn', true);
    await wait(500);
    G.cam?.release?.();
  }

  // ---- the return: the grey field --------------------------------------------------------------------------------------
  async function greyArrive() {
    S.busy = true;
    const session = S.session, P = G.player;
    try {
      if (P.onBroom) P.broom.speed = Math.min(P.broom.speed, 4);
      P.setControl(false);
      steady(P);
      const g = S.anchor('flowerGirl');
      _c.set(g.x - P.pos.x, 0, g.z - P.pos.z).normalize();
      _a.set(P.pos.x - _c.x * 5, Math.max(P.pos.y, g.y) + 7, P.pos.z - _c.z * 5);
      _b.set(g.x, g.y + 0.6, g.z);
      await G.cam?.cinematic?.({ pos: _a.clone(), look: _b.clone(), dur: 2.2 });
      if (session !== S.session) return;
      await G.dialogue.play('grey', { cam: false, keepCam: true });
      if (session !== S.session) return;
      G.cam?.release?.();
      flag('arrived');
    } finally {
      if (session === S.session) { S.busy = false; P.setControl(true); }
    }
  }

  // ---- the walker in the rain ---------------------------------------------------------------------------------------------
  const walker = { t: -1, from: V(), dir: V(), yaw: 0, rig: null };
  function walkerTick(dt) {
    const n = S.npcs.get('walker');
    if (!n?.anchor) return;
    if (walker.t < 0) {
      if (Math.hypot(G.player.pos.x - n.pos.x, G.player.pos.z - n.pos.z) > 170) return;
      const a = S.anchor('walker');
      walker.t = 0;
      walker.from.copy(a);
      walker.yaw = G.world.ANCHORS.walker?.face || 0;
      walker.dir.set(Math.sin(walker.yaw), 0, Math.cos(walker.yaw));
    }
    walker.t += dt;
    _a.copy(walker.from).addScaledVector(walker.dir, Math.min(120, walker.t * 0.6));
    _a.y = G.world.heightAt(_a.x, _a.z);
    S.npcs.walkPose('walker', _a, walker.yaw);
    if (n.actor && n.actor !== walker.rig) {
      walker.rig = n.actor;
      bunch.removeFromParent();
      n.actor.attach(bunch, n.actor.bones?.upperChest ? 'upperChest' : 'chest', { pos: [0, -0.1, 0.24], rot: [0.5, 0, 0] });
      bunch.visible = true;
    }
    if (G.mode === 'play' && !S.busy && !vars().passed && Math.hypot(G.player.pos.x - _a.x, G.player.pos.z - _a.z) < 30) passWalker(n);
  }
  async function passWalker(n) {
    S.busy = true;
    const session = S.session, P = G.player;
    try {
      P.setControl(false);
      steady(P);
      const w = n.pos, d = walker.dir;
      _a.set(w.x + d.x * 6 - d.z * 3, w.y + 1.3, w.z + d.z * 6 + d.x * 3);
      _b.set(w.x + d.x * 2.5, w.y + 1.0, w.z + d.z * 2.5);
      await G.cam?.cinematic?.({ pos: _a.clone(), look: _b.clone(), dur: 1.3 });
      if (session !== S.session) return;
      await G.dialogue.play('walker', { cam: false, keepCam: true });
      if (session !== S.session) return;
      G.cam?.release?.();
      flag('passed');
    } finally {
      if (session === S.session) { S.busy = false; P.setControl(true); }
    }
  }

  // ---- half a year on ---------------------------------------------------------------------------------------------------
  async function halfYear(restore) {
    const a = S.anchor('bookstall'), f = G.world.ANCHORS.bookstall?.face || 0, P = G.player;
    if (restore && P && Math.hypot(P.pos.x - a.x, P.pos.z - a.z) < 250) { flag('moved'); return; }
    const session = S.session;
    S.busy = true;
    try {
      P?.setControl?.(false);
      if (!restore) {
        G.ui?.fade?.(1, 0.8, '#000');
        await wait(900);
      } else G.ui?.fade?.(1, 0, '#000');
      if (session !== S.session || !P) return;
      if (P.onBroom) P.dismountBroom();
      const x = a.x + Math.sin(f) * 7.5, z = a.z + Math.cos(f) * 7.5;
      P.teleport(x, undefined, z);
      P.yaw = f + Math.PI;
      S.beats.hour('afternoon', false);
      G.cam?.snap?.();
      G.ui?.banner?.(t('story.ui.halfYear'), '');
      await wait(1400);
      if (session !== S.session) return;
      G.ui?.fade?.(0, 1.4, '#000');
      flag('moved');
    } finally {
      if (session === S.session) { S.busy = false; P?.setControl?.(true); }
    }
  }

  // ---- the talk and look steps (story.js interact) ----------------------------------------------------------------------
  const PLAYED = ['girl', 'stopped', 'contraband', 'inn', 'dawnGate', 'field', 'paper'];
  async function play(step, ok) {
    const id = step.id;
    if (id === 'inn') return rest();
    if (id === 'field') {
      G.player.playAction?.('interact', { face: S.target(step) });
      await G.dialogue.play('field', { npc: 'brother' });
      if (ok() && !G.player.onBroom) G.player.mountBroom?.();
      return;
    }
    if (id === 'paper') {
      await G.dialogue.play('paper', { npc: 'bookseller' });
      if (!ok()) return;
      await G.ui?.showNewspaper?.();
      if (!ok()) return;
      await G.dialogue.play('paperEnd', { npc: 'bookseller' });
      return;
    }
    await G.dialogue.play(id, { npc: step.npc });
    if (!ok()) return;
    if (id === 'girl') G.ui?.toast?.(t('story.ui.bouquet'), { icon: 'item', dur: 3 });
    if (id === 'contraband') { hold(null); G.ui?.toast?.(t('story.ui.handover'), { icon: 'item', dur: 3 }); }
  }

  // ---- dialogue hooks --------------------------------------------------------------------------------------------------------
  G.dialogue.hook('pick', () => hold('flowerGirl'));
  G.dialogue.hook('give', () => {
    hold('elaina');
    G.player.playAction?.('offer', { face: S.npcs.get('flowerGirl')?.pos });
  });
  G.dialogue.hook('snatch', () => {
    hold('youngGuard');
    G.npcs.gesture?.('youngGuard', 'point');
  });
  G.dialogue.hook('wand', () => G.player.playAction?.('cast_raise', { face: S.npcs.get('youngGuard')?.pos }));
  G.dialogue.hook('senior', () => {
    hold('seniorGuard');
    G.player.playAction?.('stop');
  });
  G.dialogue.hook('leave', leave);
  G.dialogue.hook('return', () => hold('elaina'));
  G.dialogue.hook('handover', () => {
    hold('seniorGuard');
    G.player.playAction?.('offer', { face: S.npcs.get('seniorGuard')?.pos });
  });
  G.dialogue.hook('paperCoin', () => {
    G.player.playAction?.('offer', { face: S.npcs.get('bookseller')?.pos });
    G.audio?.sfx?.('coin');
    G.ui?.toast?.(t('story.ui.paperCoin'), { icon: 'item', dur: 2.6 });
  });

  // ---- targets of the steps with several places to go -----------------------------------------------------------------
  function targets(c) {
    const id = c.step?.id, v = c.vars || {};
    if (id === 'canopy') {
      const left = glints.filter((g) => !v.glints?.[g.i]).map((g) => V(g.x, g.pos.y + 3.6, g.z));
      return left.length ? left : null;
    }
    if (id === 'tour') {
      const left = TOUR.filter((s) => !v.spots?.[s.id]).map((s) => V(s.x, s.y + 1, s.z));
      return left.length ? left : null;
    }
    if (id === 'rain') {
      const n = S.npcs.get('walker');
      return n?.anchor ? [n.pos.clone()] : null;
    }
    return null;
  }

  // the grey grade: eased in near the field from the return on (grey, field, the rain beyond), fading with distance as
  // she flies off; handed back to the sky's own grade after
  const greyLook = { k: 0, on: false, out: null };
  function greyTint(dt) {
    const post = G.post, P = G.player;
    if (!post?.setGrade) return;
    const want = (key === 'grey' || key === 'field' || key === 'rain') && P
      ? 1 - smoothstep(FLOWER_SEA.r + 90, FLOWER_SEA.r + 280, Math.hypot(P.pos.x - FLOWER_SEA.x, P.pos.z - FLOWER_SEA.z)) : 0;
    greyLook.k += (want - greyLook.k) * Math.min(1, dt * 0.7);
    if (want === 0 && greyLook.k < 0.01) {
      greyLook.k = 0;
      if (greyLook.on) { greyLook.on = false; if (post.grade === 'storyGrey') post.setGrade('auto'); }
      return;
    }
    if (!greyLook.on) {
      greyLook.on = true;
      greyLook.out = GRADES.storyGrey ||= JSON.parse(JSON.stringify(GRADES.soft_sun));
    }
    // taken back once a passing grade (a beam struggle's tint) hands the Veil's back
    if (post.grade === 'auto') post.setGrade('storyGrey');
    // from the daytime grade of the look the player chose toward the grey one
    const A = GRADES[lookOf(G.settings?.look).sun], o = greyLook.out, k = greyLook.k;
    for (const f in o) {
      const a = A[f] ?? o[f], b = GREY_GRADE[f] ?? a;
      if (Array.isArray(a)) for (let i = 0; i < a.length; i++) o[f][i] = a[i] + (b[i] - a[i]) * k;
      else o[f] = a + (b - a) * k;
    }
  }

  function update(dt) {
    const id = active() ? S.current()?.id || '' : '';
    if (key !== id) reset(id);
    clock += dt;
    // the field's colour (the sea is built after the story starts: applied once it exists)
    const sea = G.structures?.places?.flowerSea;
    if (sea && fadeHad !== fadeWant) {
      sea.setFade(fadeWant);
      fadeHad = fadeWant;
    }
    if (held.who) attachBouquet();
    if (snag.wob > 0) {
      snag.wob = Math.max(0, snag.wob - dt * 1.4);
      sway.rotation.x = Math.sin(clock * 21) * 0.05 * snag.wob;
      sway.rotation.z = Math.sin(clock * 17) * 0.04 * snag.wob;
    }
    if (pAlive || key === 'meadow' || key === 'girl' || key === 'crown') petalWake(dt);
    if (greyLook.on || key === 'grey' || key === 'field' || key === 'rain') greyTint(dt);
    if (!key) return;
    if (leaving.t >= 0) leavingTick(dt);
    if (key === 'rain') walkerTick(dt);
    // the girl in the grey field stops moving once her pose has settled
    if (key === 'grey' || key === 'field') {
      const g = S.npcs.get('flowerGirl');
      if (g?.actor && g.still) {
        g.age = (g.age || 0) + dt;
        if (g.age > 1.2) g.actor.timeScale = 0;
      }
    }
    if (G.mode !== 'play') return;
    const P = G.player;
    if (key === 'canopy') canopy(dt);
    if (key === 'canopy' || key === 'snag' || key === 'meadow') ceiling(dt);
    if (key === 'snag') {
      if (snag.on) snagHold();
      else if (!vars().freed && !S.busy && Math.hypot(P.pos.x - anchor('snag').x, P.pos.z - anchor('snag').z) < 6) snagStart();
    }
    if (key === 'meadow' && !vars().seen && !S.busy && Math.hypot(P.pos.x - FLOWER_SEA.x, P.pos.z - FLOWER_SEA.z) < FLOWER_SEA.r + 2) reveal();
    if (key === 'tour') tour();
    if (key === 'grey' && !vars().arrived && !S.busy) {
      const g = anchor('flowerGirl');
      if (Math.hypot(P.pos.x - g.x, P.pos.z - g.z) < 55) greyArrive();
    }
  }

  return {
    update, reset, targets, dress, play, enterWood, count,
    handles: (id) => active() && PLAYED.includes(id),
    get guardLeft() { return guardLeft; },
    /** How far the grey grade has come in (0 off .. 1 full: the grey, field and rain steps near the field). */
    get grey() { return greyLook.on ? greyLook.k : 0; },
    /** The flower sea's colour as last applied: 0 bright (first visit), 1 faded (the return and after). */
    get fade() { return fadeHad; },
    glints, tour: TOUR, snag, bouquet: () => held.who,
  };
}
