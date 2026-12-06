// Episode two as the novel tells it (story round 2026-12): the beats the old sketch skipped, between the gate and the
// parting. Props (the two signs inside the gate, shop plaques on the roofs, roof windows, the cheap inn's roof hatch and
// ladder, the field shed with its bottle, the night's glints, the moon), the playable lessons (stop dead / kick off, let go
// of the broom and call it back, wind at the bottle), the roof sign tour, the moonlit search, asking round the market,
// the old witch's coin, and the story clock (dusk, night, morning: `hour` on a quest step, docs/api/story.md).
// Nothing here owns quest state: progress goes into the step's vars and the quest engine advances on its checks.
import * as T from 'three';
import { G } from '../core/game.js';
import { t } from '../core/i18n.js';
import { mat, texMat } from '../world/builders/kit.js';
import { glow } from '../core/mats.js';
import { CITY } from '../data/journey-map.js';

// shop plaques on the roofs round the gate street (the roof pads of CITY_LIFE, a step to the street side of each)
export const ROOF_SIGNS = [
  { id: 'inn', x: -2192.3, z: -479.6, side: 1 },
  { id: 'greens', x: -2151.4, z: -493, side: -1 },
  { id: 'butcher', x: -2195.4, z: -491.7, side: 1 },
  { id: 'jewels', x: -2127.3, z: -493, side: -1 },
];
// where she looks for the brooch that night: [x, y above the street, z] round the accident roof (bellcrown.js accident())
export const SEARCH_SPOTS = [
  { id: 'ridge', x: -2172.4, y: 9.2, z: -481.6 },
  { id: 'eaves', x: -2177.9, y: 7.6, z: -486.0 },
  { id: 'balcony', x: -2174.0, y: 4.3, z: -477.2 },
  { id: 'alley', x: -2181.0, y: 0.05, z: -489.0 },
];
export const RESIDENTS = ['resident1', 'resident2', 'resident3'];
// the lessons on the practice field (offsets from the practice anchor, metres)
const STOP_RING = [15, 4.2, -17];
const LETGO_MIN = 6.5;            // she has to let go at least this high over the ground
// the story clock (journey-weather angle: 0.85 + time · 2π / 1440 s): target and the band that already counts as it
const HOURS = {
  morning: { at: 0.5, lo: 0.25, hi: 1.05 },
  afternoon: { at: 2.25, lo: 1.85, hi: 2.6 },
  dusk: { at: 2.9, lo: 2.72, hi: 3.12 },
  night: { at: 4.2, lo: 3.65, hi: 5.75 },
  dawn: { at: 6.1, lo: 5.95, hi: 6.35 },
};
const TAU = Math.PI * 2;
const V = (x = 0, y = 0, z = 0) => new T.Vector3(x, y, z);
const _a = V(), _b = V(), _c = V();
const burst = (p, color, scale = 0.7) => G.fx?.burst?.('summon', p, { color, scale });

function canvas(size = 256) {
  const cv = document.createElement('canvas');
  cv.width = cv.height = size;
  return [cv, cv.getContext('2d')];
}
function tex(cv) {
  const tx = new T.CanvasTexture(cv);
  tx.colorSpace = T.SRGBColorSpace;
  tx.anisotropy = 4;
  return tx;
}
// the pictograms are drawn, not written: the city's signs speak to anyone who can fly
function figureOnBroom(g, cx, cy, s) {
  g.lineCap = g.lineJoin = 'round';
  g.lineWidth = 9 * s;
  g.beginPath(); g.moveTo(cx - 60 * s, cy + 30 * s); g.lineTo(cx + 64 * s, cy + 12 * s); g.stroke();       // broom handle
  g.beginPath(); g.moveTo(cx - 60 * s, cy + 30 * s); g.lineTo(cx - 84 * s, cy + 20 * s); g.lineTo(cx - 80 * s, cy + 44 * s); g.closePath(); g.fill();
  g.beginPath(); g.arc(cx + 4 * s, cy - 34 * s, 12 * s, 0, TAU); g.fill();                                 // head
  g.beginPath(); g.moveTo(cx - 14 * s, cy - 46 * s); g.lineTo(cx + 20 * s, cy - 48 * s); g.lineTo(cx + 2 * s, cy - 84 * s); g.closePath(); g.fill(); // hat
  g.beginPath(); g.moveTo(cx + 2 * s, cy - 22 * s); g.lineTo(cx - 6 * s, cy + 20 * s); g.lineTo(cx + 22 * s, cy + 44 * s); g.stroke(); // body, leg
  g.beginPath(); g.moveTo(cx, cy - 10 * s); g.lineTo(cx + 26 * s, cy + 12 * s); g.stroke();               // arm on the handle
}
function walker(g, cx, cy, s) {
  g.lineCap = g.lineJoin = 'round';
  g.lineWidth = 9 * s;
  g.beginPath(); g.arc(cx, cy - 46 * s, 12 * s, 0, TAU); g.fill();
  g.fillRect(cx - 14 * s, cy - 66 * s, 28 * s, 8 * s);                                                       // cap
  g.beginPath(); g.moveTo(cx, cy - 32 * s); g.lineTo(cx, cy + 8 * s); g.stroke();
  g.beginPath(); g.moveTo(cx, cy + 8 * s); g.lineTo(cx - 18 * s, cy + 46 * s); g.moveTo(cx, cy + 8 * s); g.lineTo(cx + 20 * s, cy + 44 * s); g.stroke();
  g.beginPath(); g.moveTo(cx, cy - 22 * s); g.lineTo(cx - 20 * s, cy - 2 * s); g.moveTo(cx, cy - 22 * s); g.lineTo(cx + 22 * s, cy - 6 * s); g.stroke();
  g.lineWidth = 5 * s;
  g.beginPath(); g.moveTo(cx + 30 * s, cy - 70 * s); g.lineTo(cx + 30 * s, cy + 44 * s); g.stroke();      // spear
}
function signFace(kind) {
  const [cv, g] = canvas(256);
  g.fillStyle = '#f3ead6'; g.fillRect(0, 0, 256, 256);
  g.strokeStyle = '#3c2f26'; g.lineWidth = 6; g.strokeRect(6, 6, 244, 244);
  if (kind === 'circle') {
    g.strokeStyle = '#2f5aa0'; g.lineWidth = 18;
    g.beginPath(); g.arc(128, 132, 98, 0, TAU); g.stroke();
    g.fillStyle = g.strokeStyle = '#2b2a33';
    figureOnBroom(g, 132, 146, 0.95);
  } else {
    g.strokeStyle = '#b63a2e'; g.lineWidth = 16;
    g.beginPath(); g.moveTo(128, 30); g.lineTo(232, 222); g.lineTo(24, 222); g.closePath(); g.stroke();
    g.fillStyle = g.strokeStyle = '#2b2a33';
    walker(g, 124, 166, 0.82);
  }
  return tex(cv);
}
function plaqueFace(id) {
  const [cv, g] = canvas(256);
  g.fillStyle = '#e9d9b4'; g.fillRect(0, 0, 256, 256);
  g.strokeStyle = '#5a3e25'; g.lineWidth = 10; g.strokeRect(10, 10, 236, 236);
  g.lineCap = g.lineJoin = 'round';
  if (id === 'inn') {          // a bed under a crescent
    g.fillStyle = '#6a4a30'; g.fillRect(44, 150, 168, 22); g.fillRect(44, 108, 18, 92); g.fillRect(194, 132, 18, 68);
    g.fillStyle = '#d6e2ef'; g.fillRect(64, 124, 128, 28); g.fillStyle = '#f7f3ea'; g.fillRect(66, 112, 40, 18);
    g.fillStyle = '#d9a23d'; g.beginPath(); g.arc(150, 64, 30, 0, TAU); g.fill();
    g.fillStyle = '#e9d9b4'; g.beginPath(); g.arc(164, 54, 28, 0, TAU); g.fill();
  } else if (id === 'greens') { // a cabbage and two carrots
    g.fillStyle = '#e07a2a';
    for (const [x, r] of [[78, -0.5], [176, 0.45]]) { g.save(); g.translate(x, 150); g.rotate(r); g.beginPath(); g.moveTo(-14, -40); g.lineTo(14, -40); g.lineTo(0, 52); g.closePath(); g.fill(); g.fillStyle = '#4f8a3a'; g.fillRect(-10, -64, 6, 24); g.fillRect(4, -62, 6, 22); g.restore(); g.fillStyle = '#e07a2a'; }
    g.fillStyle = '#7fb24f'; g.beginPath(); g.arc(128, 132, 52, 0, TAU); g.fill();
    g.strokeStyle = '#4f7f34'; g.lineWidth = 6;
    for (const a of [-0.9, 0, 0.9]) { g.beginPath(); g.moveTo(128, 182); g.quadraticCurveTo(128 + 60 * Math.sin(a), 130, 128 + 30 * Math.sin(a), 86); g.stroke(); }
  } else if (id === 'butcher') { // a ham on the bone
    g.fillStyle = '#b5473a'; g.beginPath(); g.ellipse(112, 136, 66, 52, -0.5, 0, TAU); g.fill();
    g.fillStyle = '#e8b9a2'; g.beginPath(); g.ellipse(100, 146, 34, 24, -0.5, 0, TAU); g.fill();
    g.fillStyle = '#f4ecdc'; g.fillRect(150, 84, 52, 18); g.beginPath(); g.arc(206, 84, 12, 0, TAU); g.arc(206, 104, 12, 0, TAU); g.fill();
  } else {                       // a cut gem
    g.fillStyle = '#5bb3c9'; g.beginPath(); g.moveTo(80, 92); g.lineTo(176, 92); g.lineTo(206, 124); g.lineTo(128, 214); g.lineTo(50, 124); g.closePath(); g.fill();
    g.strokeStyle = '#2d6a7c'; g.lineWidth = 5; g.beginPath(); g.moveTo(50, 124); g.lineTo(206, 124); g.moveTo(80, 92); g.lineTo(104, 124); g.lineTo(128, 214); g.lineTo(152, 124); g.lineTo(176, 92); g.stroke();
    g.fillStyle = '#ffffff'; g.beginPath(); g.arc(98, 108, 6, 0, TAU); g.fill();
  }
  return tex(cv);
}
function moonFace() {
  const [cv, g] = canvas(256);
  const halo = g.createRadialGradient(128, 128, 30, 128, 128, 128);
  halo.addColorStop(0, 'rgba(236,240,255,0.55)'); halo.addColorStop(0.45, 'rgba(190,206,255,0.16)'); halo.addColorStop(1, 'rgba(160,180,255,0)');
  g.fillStyle = halo; g.fillRect(0, 0, 256, 256);
  const disc = g.createRadialGradient(118, 116, 6, 128, 128, 38);
  disc.addColorStop(0, '#fffdf4'); disc.addColorStop(1, '#e4e6ee');
  g.fillStyle = disc; g.beginPath(); g.arc(128, 128, 36, 0, TAU); g.fill();
  g.fillStyle = 'rgba(150,158,178,0.35)';
  for (const [x, y, r] of [[116, 118, 9], [140, 136, 7], [124, 146, 5], [142, 112, 4]]) { g.beginPath(); g.arc(x, y, r, 0, TAU); g.fill(); }
  return tex(cv);
}
function glintFace() {
  const [cv, g] = canvas(64);
  const r = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  r.addColorStop(0, 'rgba(255,250,220,1)'); r.addColorStop(0.25, 'rgba(255,230,160,0.6)'); r.addColorStop(1, 'rgba(255,220,150,0)');
  g.fillStyle = r; g.fillRect(0, 0, 64, 64);
  return tex(cv);
}

export function createMagesBeats(S) {
  const root = new T.Group();
  root.name = 'journey:mages-beats';
  G.scene.add(root);
  const wood = mat.wood(0x6e5138), dark = mat.wood(0x4a3828), iron = mat.metal(0x3f3b38), tileM = mat.tile(0x9c5a4a);
  const box = (w, h, d, m, x = 0, y = 0, z = 0, parent = root) => {
    const o = new T.Mesh(new T.BoxGeometry(w, h, d), m);
    o.position.set(x, y, z);
    o.castShadow = o.receiveShadow = true;
    parent.add(o);
    return o;
  };
  const sprite = (texture, scale, color = 0xffffff) => {
    const s = new T.Sprite(new T.SpriteMaterial({ map: texture, color, transparent: true, depthWrite: false, fog: false }));
    s.scale.setScalar(scale);
    return s;
  };

  // ---- the moon: up whenever the sun is down (a billboard far off, behind the city's roofs) ------------------------
  const moon = sprite(moonFace(), 150);
  moon.material.toneMapped = false;
  moon.renderOrder = -1;
  moon.visible = false;
  root.add(moon);
  const MOON_DIR = V(0.22, 0.52, 0.83).normalize();

  // ---- city dressing, built once the city's platforms exist (positions sit on them) --------------------------------
  let built = false;
  const plaques = [], hatches = [], glints = [];
  let ladderTop = null, shed = null, bottle = null, flyerHatch = null, stopRing = null, coin = null, lantern = null;
  function post(x, y, z, yaw, face, w = 1.25, h = 1.25, height = 2.3) {
    const g = new T.Group();
    g.position.set(x, y, z);
    g.rotation.y = yaw;
    root.add(g);
    for (const s of [-1, 1]) box(0.09, height, 0.09, dark, s * (w / 2 - 0.08), height / 2, -0.05, g);
    box(w + 0.1, h + 0.1, 0.06, wood, 0, height - h / 2, -0.03, g);
    const board = new T.Mesh(new T.PlaneGeometry(w, h), texMat(face));
    board.position.set(0, height - h / 2, 0.005);
    g.add(board);
    return g;
  }
  function hatch(x, y, z, yaw, open = false) {
    const g = new T.Group();
    g.position.set(x, y, z);
    g.rotation.y = yaw;
    root.add(g);
    box(1.0, 0.36, 1.1, wood, 0, 0.18, 0, g);
    box(0.84, 0.05, 0.94, dark, 0, 0.37, 0, g);
    const hinge = new T.Group();
    hinge.position.set(0, 0.38, -0.5);
    g.add(hinge);
    const lid = box(0.94, 0.07, 1.04, tileM, 0, 0.02, 0.5, hinge);
    lid.castShadow = true;
    hinge.rotation.x = open ? -1.2 : 0;
    return { g, hinge, open: open ? 1 : 0, want: open ? 1 : 0 };
  }
  function build() {
    if (built || !G.structures?.places?.landOfMages) return;
    built = true;
    const W = G.world;
    // the two signs side by side inside the gate
    const a = S.anchor('signs');
    post(a.x - 0.8, a.y, a.z, 0.15, signFace('circle'));
    post(a.x + 0.8, a.y, a.z, 0.15, signFace('triangle'));
    // shop plaques on the roofs, each beside a roof window
    const pads = G.structures.places.landOfMages.life?.roofPads || [];
    for (const s of ROOF_SIGNS) {
      const pad = pads.find((p) => Math.hypot(p.x - s.x, p.z - s.z) < 1);
      const y = pad ? pad.y : W.groundAt(s.x, s.z);
      const px = s.x + s.side * 1.9;
      const g = post(px, y, s.z, s.side * Math.PI / 2, plaqueFace(s.id), 1.5, 1.5, 2.6);
      plaques.push({ ...s, pos: V(px, y + 1.9, s.z), g });
      hatches.push(hatch(s.x - s.side * 1.4, y, s.z + 1.6, s.side * Math.PI / 2));
    }
    // one roof window over the gate street opens as she passes and a neighbour flies out of it
    const fy = W.groundAt(-2151.4, -493);
    flyerHatch = hatch(-2152.2, fy, -496.2, Math.PI);
    hatches.push(flyerHatch);
    // the cheap inn: a hatch on the roof, a ladder inside down to the front room (journey-rooms.js sayaInn)
    const r = S.anchor('innRoof');
    hatches.push(hatch(r.x, r.y - 0.25, r.z, -Math.PI / 2));
    const lx = -2121, lz = -507.5, floor = 30, ceil = 35.7;
    const ladder = new T.Group();
    ladder.position.set(lx, floor, lz);
    ladder.rotation.x = -0.12;
    root.add(ladder);
    for (const s of [-1, 1]) box(0.07, ceil - floor + 0.4, 0.07, wood, s * 0.24, (ceil - floor) / 2, 0, ladder);
    for (let y = 0.35; y < ceil - floor; y += 0.36) box(0.48, 0.05, 0.05, dark, 0, y, 0, ladder);
    box(1.1, 0.1, 1.1, dark, lx, ceil, lz - 0.6);
    ladderTop = { x: lx, z: lz + 0.32, top: ceil - 1.2, floor };
    // the field shed with the bottle on its ridge (the wind lesson)
    const b = S.anchor('bottle');
    shed = new T.Group();
    shed.position.set(b.x, W.heightAt(b.x, b.z), b.z);
    shed.rotation.y = 0.35;
    root.add(shed);
    // a half-timbered tool shed on a stone footing: plaster walls, corner posts, a plank door and a shuttered window,
    // filled gables under a tiled roof, logs stacked against the side wall
    box(3.4, 0.3, 2.6, mat.stone(0xa59c90), 0, 0.15, 0, shed);
    box(3.2, 1.95, 2.4, mat.plaster(0xe8d6b4), 0, 1.27, 0, shed);
    for (const x of [-1.56, 1.56]) for (const z of [-1.16, 1.16]) box(0.16, 1.95, 0.16, dark, x, 1.27, z, shed);
    for (const z of [-1.2, 1.2]) box(3.3, 0.14, 0.1, dark, 0, 2.2, z, shed);
    box(0.95, 1.65, 0.08, wood, 0.7, 1.12, 1.22, shed);
    for (const y of [0.6, 1.6]) box(0.98, 0.07, 0.1, dark, 0.7, y, 1.25, shed);
    box(0.62, 0.5, 0.06, iron, -0.75, 1.45, 1.22, shed);
    for (const x of [-1.15, -0.35]) box(0.3, 0.56, 0.06, wood, x, 1.45, 1.25, shed);
    const gable = new T.Shape();
    gable.moveTo(-1.2, 0);
    gable.lineTo(1.2, 0);
    gable.lineTo(0, 0.86);
    gable.closePath();
    const gableGeo = new T.ShapeGeometry(gable);
    for (const x of [-1.6, 1.6]) {
      const g = new T.Mesh(gableGeo, mat.plaster(0xe8d6b4));
      g.position.set(x, 2.22, 0);
      g.rotation.y = x < 0 ? -Math.PI / 2 : Math.PI / 2;
      shed.add(g);
    }
    for (const s of [-1, 1]) {
      const plane = box(3.7, 0.1, 1.66, tileM, 0, 2.66, s * 0.66, shed);
      plane.rotation.x = s * 0.62;
      plane.castShadow = true;
    }
    box(3.8, 0.12, 0.16, dark, 0, 3.1, 0, shed);
    const log = new T.CylinderGeometry(0.13, 0.13, 1.1, 8);
    for (const [x, y] of [[-1.88, 0.13], [-2.14, 0.13], [-2.4, 0.13], [-2.01, 0.36], [-2.27, 0.36], [-2.14, 0.59]]) {
      const m = new T.Mesh(log, wood);
      m.rotation.x = Math.PI / 2;
      m.position.set(x, y, -0.3);
      m.castShadow = true;
      shed.add(m);
    }
    bottle = new T.Group();
    const glass = new T.MeshStandardMaterial({ color: 0x6fae9a, roughness: 0.15, metalness: 0, transparent: true, opacity: 0.82 });
    const body = new T.Mesh(new T.CylinderGeometry(0.09, 0.1, 0.26, 12), glass);
    body.position.y = 0.13;
    const neck = new T.Mesh(new T.CylinderGeometry(0.035, 0.06, 0.12, 10), glass);
    neck.position.y = 0.32;
    bottle.add(body, neck);
    bottle.position.set(0.4, 3.16, 0);
    shed.add(bottle);
    // the stop ring of the second lesson (a hoop like the course's, coral)
    stopRing = new T.Mesh(new T.TorusGeometry(3.2, 0.08, 7, 44), glow(0xf2a48a, 1.4));
    stopRing.visible = false;
    root.add(stopRing);
    // the night's glints and Saya's lantern
    const gl = glintFace();
    for (const s of SEARCH_SPOTS) {
      const sp = sprite(gl, 0.9);
      sp.position.set(s.x, CITY.y + s.y + 0.35, s.z);
      sp.visible = false;
      root.add(sp);
      glints.push({ ...s, sprite: sp, pos: sp.position });
    }
    lantern = sprite(gl, 1.6, 0xffd9a0);
    lantern.visible = false;
    root.add(lantern);
    // the old witch's fee
    coin = new T.Mesh(new T.CylinderGeometry(0.05, 0.05, 0.012, 16), mat.metal(0xe2b54a));
    coin.visible = false;
    root.add(coin);
  }

  // ---- story clock ---------------------------------------------------------------------------------------------------
  const angleNow = () => 0.85 + ((G.state.playTime || 0) + (G.state.flags.journey_sun_offset || 0)) * TAU / 1440;
  /** Set the sky to a story hour unless it already is that hour. fade: a short black cut over the change. */
  function hour(name, fade) {
    const h = HOURS[name];
    if (!h || !G.state) return false;
    const a = ((angleNow() % TAU) + TAU) % TAU;
    if (a >= h.lo && a <= h.hi) return false;
    const apply = () => {
      const now = 0.85 + (G.state.playTime || 0) * TAU / 1440;
      let want = h.at - now;
      want = ((want % TAU) + TAU) % TAU;
      G.state.flags.journey_sun_offset = want * 1440 / TAU;
      G.journeyWeather?.snapSky?.();
    };
    if (!fade || !G.ui?.fade) { apply(); return true; }
    G.ui.fade(1, 0.45, '#000');
    setTimeout(() => { apply(); setTimeout(() => G.ui.fade(0, 0.9, '#000'), 260); }, 470);
    return true;
  }

  // ---- step bookkeeping --------------------------------------------------------------------------------------------
  let key = null, clock = 0;
  const lesson = { phase: 'idle', t: 0, armed: false, dropY: 0, airT: 0, wasOn: false, told: {} };
  const count = (map) => (map ? Object.keys(map).length : 0);
  function vars() { return S.vars() || {}; }
  function mark(name, id) {
    const v = S.vars();
    if (!v) return false;
    v[name] ||= {};
    if (v[name][id]) return false;
    v[name][id] = 1;
    G.quests.refresh();
    S.save();
    return true;
  }
  function bump(name) {
    const v = S.vars();
    if (!v) return;
    v[name] = (v[name] || 0) + 1;
    G.quests.refresh();
    S.save();
  }
  function reset(id, restore = false) {
    const prev = key;
    key = id;
    clock = 0;
    Object.assign(lesson, { phase: 'idle', t: 0, armed: false, airT: 0, wasOn: !!G.player?.onBroom, told: {} });
    const step = S.current();
    if (step?.hour && (restore || prev !== null)) hour(step.hour, !restore && prev !== null && G.mode === 'play');
    if (!built) return;
    for (const gl of glints) gl.sprite.visible = id === 'search' && !vars().spots?.[gl.id];
    stopRing.visible = id === 'stopStart';
    if (stopRing.visible) {
      const p = S.anchor('practice');
      stopRing.position.set(p.x + STOP_RING[0], G.world.heightAt(p.x + STOP_RING[0], p.z + STOP_RING[2]) + STOP_RING[1], p.z + STOP_RING[2]);
      stopRing.rotation.y = 0.9;
    }
    lantern.visible = id === 'search';
  }

  // ---- targets of the steps with several places to go -----------------------------------------------------------------
  function targets(c) {
    const id = c.step?.id, v = c.vars || {};
    if (id === 'roofs' && built) {
      const left = plaques.filter((p) => !v.signs?.[p.id]).map((p) => p.pos.clone());
      return left.length ? left : null;
    }
    if (id === 'search' && built) {
      const left = glints.filter((g) => !v.spots?.[g.id]).map((g) => g.pos.clone());
      return left.length ? left : null;
    }
    if (id === 'residents') {
      const left = RESIDENTS.filter((r) => !v.asked?.[r]).map((r) => (S.npcs.get(r)?.anchor ? S.npcs.get(r).pos.clone() : S.anchor(r)));
      return left.length ? left : null;
    }
    if (id === 'stopStart' && stopRing?.visible) return [stopRing.position.clone()];
    return null;
  }

  // ---- interactables: the search spots and the residents ------------------------------------------------------------
  let nearSpot = null;
  G.interact.add({
    getPos(out) {
      nearSpot = null;
      if (key !== 'search' || !built) return null;
      const P = G.player.pos, v = vars();
      let best = 1e9;
      for (const gl of glints) {
        if (v.spots?.[gl.id]) continue;
        const d = gl.pos.distanceToSquared(P);
        if (d < best) { best = d; nearSpot = gl; }
      }
      return nearSpot ? out.copy(nearSpot.pos).setY(nearSpot.pos.y - 0.35) : null;
    },
    radius: 2.8,
    priority: 9,
    broom: true,
    enabled: () => key === 'search' && !S.busy && !G.dialogue.active && !!nearSpot,
    prompt: () => t('story.prompt.search'),
    async onInteract() {
      const spot = nearSpot;
      if (!spot || S.busy) return;
      S.busy = true;
      const session = S.session;
      try {
        G.player.playAction?.('interact', { face: spot.pos });
        await G.dialogue.play('spot_' + spot.id, { npc: 'saya' });
        if (session !== S.session || key !== 'search') return;
        spot.sprite.visible = false;
        mark('spots', spot.id);
      } finally {
        if (session === S.session) S.busy = false;
      }
    },
  });
  for (const id of RESIDENTS) {
    G.interact.add({
      getPos: (out) => G.npcs.posOf(id, out),
      radius: 3,
      priority: 9,
      enabled: () => key === 'residents' && !S.busy && !G.dialogue.active && G.npcs.isPresent(id) && !vars().asked?.[id],
      prompt: () => t('story.prompt.ask', { name: t('story.name.' + id) }),
      async onInteract() {
        if (S.busy) return;
        S.busy = true;
        const session = S.session;
        try {
          await G.dialogue.play('ask_' + id, { npc: id });
          if (session === S.session && key === 'residents') mark('asked', id);
        } finally {
          if (session === S.session) S.busy = false;
        }
      },
    });
  }

  // ---- dialogue hooks ------------------------------------------------------------------------------------------------
  G.dialogue.hook('coin', () => {
    const w = S.npcs.get('oldWitch');
    G.player.playAction?.('offer', { face: w?.pos });
    if (!coin || !w) return;
    coin.position.copy(w.pos).add(_a.set(0, 1.05, 0));
    coin.visible = true;
    setTimeout(() => { if (coin) coin.visible = false; }, 2600);
    G.audio?.sfx?.('coin');
    G.ui?.toast?.(t('story.ui.coin'), { icon: 'item', dur: 3 });
  });
  G.dialogue.hook('glow', (who) => {
    const p = who === 'elaina' ? G.player.pos : S.npcs.get(who)?.pos;
    if (p) burst(_a.copy(p).setY(p.y + 1.1), 0xb4e6ec, 0.65);
    if (who === 'saya') S.npcs.sayaHat?.();
  });
  G.dialogue.hook('pose', (arg) => {
    const [who, pose] = String(arg).split('=');
    S.npcs.setPose?.(who, pose || null);
  });

  // ---- scenes --------------------------------------------------------------------------------------------------------
  /** Heal Saya (time turned back on her scrapes and her torn cape). */
  async function heal() {
    const n = S.npcs.get('saya');
    G.player.playAction?.('cast_raise', { face: n?.pos });
    await new Promise((r) => setTimeout(r, 300));
    if (n) {
      burst(_a.copy(n.pos).setY(n.pos.y + 1.0), 0xb4e6ec, 0.7);
      burst(_a.copy(n.pos).setY(n.pos.y + 0.4), 0xd6f2ff, 0.5);
    }
    G.audio?.sfx?.('heal');
  }
  let ladderScene = null;
  /** In through the cheap inn's roof window: down the ladder, bored halfway, a jump, a thud at the counter. */
  function ladder() {
    return new Promise((done) => {
      const P = G.player;
      for (const h of hatches) if (Math.hypot(h.g.position.x - P.pos.x, h.g.position.z - P.pos.z) < 4) h.want = 1;
      G.setMode('cutscene');
      P.setControl(false);
      ladderScene = { t: 0, done, phase: 0 };
    });
  }
  function ladderTick(dt) {
    const L = ladderScene, P = G.player;
    if (!L || !ladderTop) return;
    L.t += dt;
    if (L.phase === 0 && L.t > 0.5) {
      L.phase = 1;
      G.ui?.fade?.(1, 0.4, '#000');
    }
    if (L.phase === 1 && L.t > 1.0) {
      L.phase = 2;
      if (P.onBroom) P.dismountBroom();
      P.teleport(ladderTop.x, ladderTop.floor + ladderTop.top, ladderTop.z);
      P.yaw = Math.PI;
      P.rig?.play?.('climb_hold', { restart: true });
      G.cam?.cinematic?.({ pos: V(ladderTop.x + 3.2, ladderTop.floor + 2.4, ladderTop.z - 2.6), look: V(ladderTop.x, ladderTop.floor + 2.6, ladderTop.z), dur: 0.01 });
      G.ui?.fade?.(0, 0.5, '#000');
    }
    if (L.phase === 2) {
      // down a few rungs, slower and slower …
      const k = Math.min(1, (L.t - 1.0) / 2.2);
      const y = ladderTop.floor + ladderTop.top - 1.4 * (1 - (1 - k) * (1 - k));
      P.pos.set(ladderTop.x, y, ladderTop.z);
      P.vel.set(0, 0, 0);
      if (L.t > 3.6) { L.phase = 3; L.v = 0; L.y = y; }
    }
    if (L.phase === 3) {
      // … then she lets go
      L.v += 9.8 * dt;
      L.y -= L.v * dt;
      P.pos.set(ladderTop.x, Math.max(ladderTop.floor, L.y), ladderTop.z);
      P.vel.set(0, 0, 0);
      if (L.y <= ladderTop.floor) {
        L.phase = 4;
        L.end = L.t;
        P.teleport(ladderTop.x, ladderTop.floor, ladderTop.z);
        P.playAction?.('land_hard');
        G.fx?.shake?.(0.3, 0.3);
        G.audio?.sfx?.('hit_heavy', { pos: P.pos });
        G.ui?.toast?.(t('story.ui.thud'), { dur: 2.2 });
      }
    }
    if (L.phase === 4 && L.t > L.end + 1.3) {
      ladderScene = null;
      G.cam?.release?.();
      G.setMode('play');
      P.setControl(true);
      L.done();
    }
  }

  // ---- the lessons ---------------------------------------------------------------------------------------------------
  function told(id, text, dur = 2.6) {
    if (lesson.told[id]) return;
    lesson.told[id] = true;
    G.ui?.toast?.(text, { dur });
  }
  function stopStart(dt) {
    const P = G.player;
    if (!P.onBroom || !stopRing) { lesson.phase = 'idle'; lesson.armed = false; return; }
    const r = stopRing.position, inside = Math.hypot(P.pos.x - r.x, P.pos.z - r.z) < 4.6 && Math.abs(P.pos.y - r.y) < 4.2;
    const sp = Math.abs(P.broom?.speed ?? P.speed ?? 0);
    if (lesson.phase === 'idle') {
      if (inside && sp > 9.5) lesson.armed = true;
      if (lesson.armed && inside && sp < 1.5) { lesson.phase = 'held'; lesson.t = 0; told('stop' + (vars().stops || 0), t('story.ui.stopped')); }
      if (lesson.armed && !inside && sp > 3) lesson.armed = false;
    } else if (lesson.phase === 'held') {
      lesson.t += dt;
      if (sp > 10) {
        burst(_a.copy(P.pos).setY(P.pos.y + 0.6), 0xf2c3a8, 0.6);
        G.audio?.sfx?.('ui_chime');
        lesson.phase = 'idle';
        lesson.armed = false;
        bump('stops');
        lesson.told = {};
      } else if (lesson.t > 2.4) {
        G.ui?.toast?.(t('story.ui.tooSlow'), { dur: 2.6 });
        lesson.phase = 'idle';
        lesson.armed = false;
        lesson.told = {};
      }
    }
  }
  function letGo(dt) {
    const P = G.player, near = S.near(S.anchor('practice'), 70);
    if (!near) return;
    const ground = G.world.groundAt(P.pos.x, P.pos.z, P.pos.y + 0.2);
    if (lesson.wasOn && !P.onBroom && !P.grounded && P.pos.y - ground > LETGO_MIN) {
      lesson.phase = 'falling';
      lesson.airT = 0;
      told('fall', t('story.ui.falling'), 1.8);
    }
    if (lesson.phase === 'falling') {
      lesson.airT += dt;
      if (P.onBroom) {
        if (lesson.airT > 0.35) {
          burst(_a.copy(P.pos).setY(P.pos.y + 0.6), 0xbfe3f2, 0.6);
          G.audio?.sfx?.('ui_chime');
          bump('drops');
        }
        lesson.phase = 'idle';
        lesson.told = {};
      } else if (P.grounded || P.state === 'swim') {
        G.ui?.toast?.(G.dialogue.fill(t('story.ui.landed')), { dur: 2.8 });
        lesson.phase = 'idle';
        lesson.told = {};
      }
    }
    lesson.wasOn = P.onBroom;
  }
  function spell(p) {
    if (key !== 'bottle' || G.mode !== 'play' || p.caster !== G.player || p.spell !== 'wind' || !bottle) return;
    const v = S.vars();
    if (!v || v.rattled) return;
    bottle.getWorldPosition(_b);
    _b.y += 0.18;
    _c.copy(_b).sub(p.pos);
    const along = _c.dot(p.dir);
    if (along < 0 || along > 40 || _c.addScaledVector(p.dir, -along).length() > 1.9) return;
    wobble = 1.6;
    burst(_b, 0xd6f2e6, 0.45);
    G.audio?.sfx?.('ui_chime');
    v.rattled = 1;
    G.quests.refresh();
    S.save();
  }
  let wobble = 0;
  G.events.on('spell:cast', spell);

  // ---- the sign tour and the neighbour at the roof window ---------------------------------------------------------------
  const flyer = { t: -1 };
  function roofs(dt) {
    const P = G.player;
    for (const p of plaques) {
      if (vars().signs?.[p.id]) continue;
      if (Math.hypot(P.pos.x - p.pos.x, P.pos.z - p.pos.z) < 10 && Math.abs(P.pos.y - p.pos.y) < 9 && mark('signs', p.id)) {
        burst(p.pos, 0xffe3a8, 0.45);
        G.ui?.toast?.(t('story.ui.sign.' + p.id), { icon: 'map', dur: 3 });
      }
    }
    if (flyer.t < 0 && flyerHatch && Math.hypot(P.pos.x - flyerHatch.g.position.x, P.pos.z - flyerHatch.g.position.z) < 34) {
      flyer.t = 0;
      flyerHatch.want = 1;
    }
    if (flyer.t >= 0) {
      flyer.t += dt;
      const h = flyerHatch.g.position, k = Math.max(0, flyer.t - 0.6);
      const up = Math.min(1, k / 1.2), out = Math.max(0, k - 1.0);
      _a.set(h.x - out * 9, h.y + 0.2 + up * 3.2 + out * 1.4, h.z - out * 4);
      S.npcs.airPose('roofFlyer', _a, Math.atan2(-9, -4), true);
      if (flyer.t > 2.5) flyerHatch.want = 0;
    }
  }

  function update(dt) {
    const id = S.current()?.id || '';
    if (!built && G.player && Math.hypot(G.player.pos.x - CITY.x, G.player.pos.z - CITY.z) < 700) build();
    if (key !== id) reset(id);
    clock += dt;
    // the moon, and the sky clock's night
    const night = G.journeyWeather?.state?.night || 0;
    moon.visible = night > 0.35;
    if (moon.visible) {
      moon.position.copy(G.camera.position).addScaledVector(MOON_DIR, 1400);
      moon.material.opacity = Math.min(1, (night - 0.35) * 3) * (1 - 0.8 * (G.journeyWeather.state.cover || 0));
    }
    if (!built) return;
    for (const h of hatches) {
      if (h.open === h.want) continue;
      h.open = h.want > h.open ? Math.min(h.want, h.open + dt * 2.2) : Math.max(h.want, h.open - dt * 1.6);
      h.hinge.rotation.x = -1.2 * h.open;
    }
    if (wobble > 0) {
      wobble = Math.max(0, wobble - dt);
      bottle.rotation.z = Math.sin(clock * 26) * 0.12 * wobble;
    }
    if (ladderScene) ladderTick(dt);
    if (G.mode !== 'play') return;
    if (id === 'roofs') roofs(dt);
    if (id === 'stopStart') stopStart(dt);
    if (id === 'letGo') letGo(dt);
    if (id === 'search') {
      // Saya keeps watch over the roofs with a lamp while she looks
      const r = S.anchor('roof');
      _a.set(r.x + Math.sin(clock * 0.35) * 5, r.y + 5.5 + Math.sin(clock * 1.3) * 0.3, r.z + Math.cos(clock * 0.35) * 5);
      S.npcs.airPose('saya', _a, clock * 0.35 + Math.PI / 2, true);
      lantern.position.copy(_a).add(_b.set(0.3, 1.0, 0));
      for (const gl of glints) if (gl.sprite.visible) gl.sprite.material.opacity = 0.55 + 0.45 * Math.sin(clock * 3 + gl.x);
    }
  }
  return { update, reset, targets, count, heal, ladder, hour, build, get built() { return built; }, plaques, glints, lesson,
    stopRing: () => stopRing, bottle: () => bottle };
}
