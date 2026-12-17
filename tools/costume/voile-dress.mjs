#!/usr/bin/env node
// Build the reference-matching voile nightdress on the MMD Elaina rig:
//   Gathered satin bodice, fine shoulder straps, empire sash and a double voile hem.
// Reference: .tmp/ref-nightgown.jpg (three-view sheet supplied by the user).
//
//   node tools/costume/voile-dress.mjs [out.glb] [--game]
//   node tools/costume/voile-dress.mjs --game --install   # also refresh the catalogue
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { BufferAttribute, BufferGeometry } from 'three';
import { KHRMaterialsEmissiveStrength } from '@gltf-transform/extensions';
import { tintPortrait } from './voile-finish.mjs';
import { weave } from './voile-fabric.mjs';
import { fitVoileMotion } from './voile-motion.mjs';
import { NodeIO } from '@gltf-transform/core';
import { prune } from '@gltf-transform/functions';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const SRC = path.join(ROOT, '.tmp/mmd/elaina_mmd_baked.glb');
const INSTALL = process.argv.includes('--install');
const outArg = process.argv.slice(2).find(a => !a.startsWith('--'));
if (INSTALL && (outArg || !process.argv.includes('--game'))) throw Error('Install with --game --install and no output path.');
const OUT = path.resolve(outArg || path.join(ROOT, '.tmp/costume/out', INSTALL ? 'voile_game.glb' : 'voile_dress.glb'));
// --game: in-engine variant. The game's cel pipeline turns newly named/transparent
// materials black, so every added material opts out (skipCel) and carries its own
// emissive shading instead of relying on scene lights.
const FOR_GAME = process.argv.includes('--game');
fs.mkdirSync(path.dirname(OUT), { recursive: true });

const io = new NodeIO().registerExtensions([KHRMaterialsEmissiveStrength]);
const doc = await io.read(SRC);
const root = doc.getRoot();
const scene = root.listScenes()[0];
const skin = root.listSkins()[0];
const buf = root.listBuffers()[0];

// ---- keep face/eyes/hair/body/shorts only; drop MMD top + pleated skirt ----------------------
const KEEP = new Set([
  'g_脸', 'g_口腔', 'g_舌头', 'g_牙齿', 'g_眉毛', 'g_眼睛', 'g_眼睛睫毛', 'g_眼白', 'g_脸红',
  'g_表情1', 'g_表情2', 'g_表情3', 'g_表情4', 'g_表情5', 'g_表情6',
  'g_身体', 'g_头发', 'g_内裤',
]);
const meshNode = root.listNodes().find((n) => n.getMesh() && n.getMesh().listPrimitives().length > 5);
if (!meshNode) throw Error('MMD mesh node not found');
const mesh = meshNode.getMesh();
for (const p of [...mesh.listPrimitives()]) if (!KEEP.has(p.getMaterial()?.getName() || '')) p.dispose();

// The dress, its seams and the tie share one profile. +Z is the front, Y is in metres.
const TAU = Math.PI * 2, ZC = .004;
const KEYS = [ // y, half-width, half-depth, centre z
  [1.30,.107,.078,.000], [1.26,.115,.094,.006], [1.21,.123,.113,.024],
  [1.17,.121,.110,.028], [1.13,.111,.098,.032], [1.10,.106,.094,.030],
  [1.065,.109,.100,.027], [.995,.130,.117,.022], [.94,.145,.129,.018],
  [.897,.157,.137,.017], [.80,.179,.152,.022], [.69,.204,.172,.017],
  [.58,.224,.193,.011], [.52,.237,.203,.007], [.43,.257,.2165,.001],
  [.37,.271,.225,-.005], [.30,.278,.232,-.009],
];
const mix = (a, b, t) => a + (b - a) * t;
const clamp = t => Math.max(0, Math.min(1, t));
const smooth = t => clamp(t) ** 2 * (3 - 2 * clamp(t));
function profile(y) {
  for (let i = 1; i < KEYS.length; i++) {
    const [hi, x0, z0, c0] = KEYS[i-1], [lo, x1, z1, c1] = KEYS[i];
    if (y >= lo) {
      const t = clamp((hi - y) / (hi - lo));
      return [mix(x0, x1, t), mix(z0, z1, t), mix(c0, c1, t)];
    }
  }
  return KEYS.at(-1).slice(1);
}
function neckY(th) {
  const a = Math.acos(Math.cos(th));
  if (a <= .86) return 1.209 + .058 * Math.sin(a / .86 * 1.46);
  return 1.199 + .068 * (1 - smooth((a - .86) / .71));
}
const waist = th => 1.085 + .018 * Math.cos(th);
const hem = th => .3975 + .003 * Math.cos(th) + .017 * Math.sin(th) ** 2 + .004 * Math.cos(10 * th + .5);
const lining = th => .3385 + .003 * Math.cos(th) + .016 * Math.sin(th) ** 2 + .004 * Math.cos(9 * th + .7);
function shell(th, y, bias = 0) {
  const [rx, rz, center] = profile(y);
  const h = clamp((waist(th) - y) / .70);
  const pleat = .027 * Math.cos(10 * th + h * .3) + .014 * Math.cos(16 * th - h) + .009 * Math.cos(22 * th);
  const pinch = .006 * Math.exp(-((Math.acos(Math.cos(th)) / .10) ** 2)) * smooth((y - 1.12) / .04);
  const fold = 1 + pleat * Math.sqrt(h) + .013 * Math.cos(31 * th + 6 * h) * Math.exp(-h * 12);
  return [Math.sin(th) * (rx * fold + bias), y, center + Math.cos(th) * (rz * fold + bias) - pinch];
}

// ---- skinned-mesh emitter -------------------------------------------------------------------
const jointNames = skin.listJoints().map((j) => j.getName());
const jHips = jointNames.indexOf('J_Bip_C_Hips');
const jSpine = jointNames.indexOf('J_Bip_C_Spine');
const jMid = jointNames.indexOf('J_Bip_C_Chest');
const jChest = jointNames.indexOf('J_Bip_C_UpperChest');
if (jHips < 0 || jSpine < 0 || jMid < 0 || jChest < 0) throw Error('core joints missing');
const acc = (type, arr) => doc.createAccessor().setType(type).setArray(arr).setBuffer(buf);
function emit(name, positions, uvs, indices, material, weightFn) {
  const J = new Uint16Array(positions.length * 4), W = new Float32Array(positions.length * 4);
  for (let i = 0; i < positions.length; i++) {
    const [j0, w0, j1, w1, j2 = 0, w2 = 0, j3 = 0, w3 = 0] = weightFn(positions[i], i);
    J.set([j0, j1, j2, j3], i * 4);
    W.set([w0, w1, w2, w3], i * 4);
  }
  const prim = doc.createPrimitive().setMaterial(material)
    .setAttribute('POSITION', acc('VEC3', new Float32Array(positions.flat())))
    .setAttribute('TEXCOORD_0', acc('VEC2', new Float32Array(uvs.flat())))
    .setAttribute('JOINTS_0', acc('VEC4', J))
    .setAttribute('WEIGHTS_0', acc('VEC4', W))
    .setIndices(acc('SCALAR', new Uint16Array(indices)));
  const geom = new BufferGeometry();
  geom.setAttribute('position', new BufferAttribute(prim.getAttribute('POSITION').getArray(), 3));
  geom.setIndex(new BufferAttribute(prim.getIndices().getArray(), 1));
  geom.computeVertexNormals();
  prim.setAttribute('NORMAL', acc('VEC3', geom.getAttribute('normal').array));
  const m = doc.createMesh(name).addPrimitive(prim);
  const n = doc.createNode(name).setMesh(m).setSkin(skin);
  scene.addChild(n);
  return indices.length / 3;
}
// Additional controls belong to the game copy only. The display model has no live solver.
const hipY = FOR_GAME ? await fitVoileMotion(doc, io, ROOT) : null;
const rings = [];
if (FOR_GAME) {
  const hips = skin.listJoints()[jHips], matrices = [...skin.getInverseBindMatrices().getArray()];
  for (const [y, rx, rz] of KEYS.filter(([y]) => y <= .897)) {
    const thigh = clamp((.897 - y) / .376), shin = clamp((.521 - y) / .435);
    const offset = .008 - .010 * thigh + .035 * shin;
    const ease = mix(.065, .086, clamp((.897 - y) * 10));
    const ring = doc.createNode('VoileRing_' + rings.length).setTranslation([0, y - hipY, ZC - .005])
      .setExtras({ voileRing: { rx, rz, thigh, shin, offset: offset + ZC - .005, ease } });
    hips.addChild(ring);
    rings.push([y, skin.listJoints().length]);
    skin.addJoint(ring);
    matrices.push(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,-y,-ZC,1);
  }
  skin.getInverseBindMatrices().setArray(Float32Array.from(matrices));
}
const weights = [[1.23, jChest], [1.118, jMid], [1.0, jSpine], [.952, jHips], ...rings];
function clothWeight([, y]) {
  for (let i = 1; i < weights.length; i++) {
    const [hi, a] = weights[i - 1], [lo, b] = weights[i];
    if (y >= lo) {
      const t = clamp((hi - y) / (hi - lo));
      return [a, 1 - t, b, t];
    }
  }
  const j = weights.at(-1)[1];
  return [j, 1, j, 0];
}

// Keep the source materials for the game rig. The extra cloth needs smooth, lit
// normals as well as its UV folds so that the side panel still turns in sunlight.
const silk = await weave(doc, path.join(ROOT, '.tmp/ref-nightgown.jpg'));
const strength = doc.createExtension(KHRMaterialsEmissiveStrength);
function fabric(name, tint, map, gain = 1, alpha = 1) {
  const k = map ? .12 : .04;
  const m = doc.createMaterial(name)
    .setBaseColorFactor([...tint.map(v => v * k), alpha])
    .setEmissiveFactor(tint).setMetallicFactor(0).setRoughnessFactor(.84)
    .setDoubleSided(true).setAlphaMode(alpha < 1 ? 'BLEND' : 'OPAQUE')
    .setExtras({ skipCel: true, finish: alpha === 1 ? 'cloth' : 'voile' });
  if (map) m.setBaseColorTexture(map).setEmissiveTexture(map);
  if (gain !== 1) m.setExtension('KHR_materials_emissive_strength', strength.createEmissiveStrength().setEmissiveStrength(gain));
  return m;
}
const pearl = [1, 1, 1];
const bodiceMat = fabric('dress_bodice', pearl, silk.bodice, 2.55);
const slipMat = fabric('dress_slip', pearl, silk.skirt, 2.28);
const veilMat = fabric('voile_dress', pearl, silk.skirt, 2.38, .60);
const insideMat = fabric('voile_underlay', [1,.96,.99], silk.skirt, 1.69, .36);
const strapMat = fabric('dress_strap', [1,.93,.82], null, 1.85);
const hemMat = fabric('rolled_hem', [1,.95,.91], silk.rolled, 2.4, .89).setDoubleSided(false);
const edgeMat = fabric('stitched_edge', [.32,.22,.20]);
const yokeMat = fabric('dress_yoke', [.89,.60,.50]);
const ribbonMat = fabric('ribbon_lavender', [.203,.218,.217], silk.ribbon);
const endMat = fabric('ribbon_satin', [.50,.485,.51], silk.ribbon);
const knotMat = fabric('ribbon_knot', [.38,.33,.41], silk.ribbon);
const shadedMat = fabric('ribbon_fold', [.110,.064,.124]);

let tris = 0;
function band(name, material, rows, cols, sample, mapUV, weightFn = clothWeight) {
  const pos = [], uv = [], idx = [];
  for (let i = 0; i <= rows; i++) for (let j = 0; j <= cols; j++) {
    const u = j / cols, v = i / rows;
    pos.push(sample(u, v)); uv.push(mapUV ? mapUV(u, v) : [u, v]);
    if (i === rows || j === cols) continue;
    const a = i * (cols + 1) + j, c = a + cols + 1;
    idx.push(a, c, a + 1, a + 1, c, c + 1);
  }
  tris += emit(name, pos, uv, idx, material, weightFn);
}

// Stitch to the open edge of the MMD top. Use the existing vertex weights on
// the body side of each seam (the upper arms and collarbones move separately).
// Indices describe half of the 50-point opening on this specific source mesh.
function closeNeck() {
  const body = mesh.listPrimitives().find(p => p.getMaterial()?.getName() === 'g_身体');
  const vp = body.getAttribute('POSITION'), js = body.getAttribute('JOINTS_0'), ws = body.getAttribute('WEIGHTS_0');
  const edge = [398,387,82,66,43,39,2517,829,809,2503,2514,2509,2508,2512,2491,2474,2475,2464,2368,2369,2371,2370,2363,2364,2384,549];
  const run = [0,1,2,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25];
  const angle = [0,.125,.345,.69,.82,.92,1.06,1.27,1.53,1.86,2.15,2.47,2.57,2.64,2.7,2.78,2.90,Math.PI];
  const vertex = new Map();
  const key = (x,y,z) => [x,y,z].map(x => Math.round(x * 1e5)).join(',');
  for (let i = 0; i < vp.getCount(); i++) vertex.set(key(...vp.getElement(i,[])),i);
  const pos = [], uv = [], idx = [], controls = [];
  function add(p, w) {
    const id = pos.length;
    pos.push(p); uv.push([p[0] * 3 + .5, (1.36 - p[1]) * 5]); controls.push(w);
    return id;
  }
  for (const side of [-1,1]) {
    const tri = (a,b,c) => side > 0 ? idx.push(a,b,c) : idx.push(a,c,b);
    const ids = edge.map(k => {
      const [x,y,z] = vp.getElement(k,[]);
      const i = side < 0 ? vertex.get(key(-x,y,z)) : k;
      if (i == null) throw Error('Changed MMD shoulder contour at ' + k);
      const weights = ws.getElement(i,[]);
      return add(vp.getElement(i,[]),js.getElement(i,[]).flatMap((j,k) => [j,weights[k]]));
    });
    const centre = add([side * .059,1.308,.062], [jChest,1,jChest,0]);
    for (let k = 2; k < 11; k++) tri(centre,ids[k],ids[k+1]);
    tri(centre,ids[11],ids[2]);
    let last = run.map(i => ids[i]);
    for (let row = 1; row <= 5; row++) {
      const next = [], t = row / 5;
      for (let k = 0; k < run.length; k++) {
        const th = side * angle[k], from = pos[ids[run[k]]];
        const to = shell(th, neckY(th) - .010, -.003);
        const p = from.map((v,i) => mix(v,to[i],t));
        p[2] += .0045 * Math.cos(th) * Math.sin(t * Math.PI);
        next.push(add(p,clothWeight(p)));
        if (k) {
          tri(last[k-1],next[k-1],last[k]);
          tri(last[k],next[k-1],next[k]);
        }
      }
      last = next;
    }
  }
  tris += emit('shoulder_inset',pos,uv,idx,yokeMat,(_,i) => controls[i]);
}
closeNeck();
band('dress_bodice', bodiceMat, 20, 112, (u, v) => shell(u * TAU, mix(neckY(u * TAU), waist(u * TAU), v)));
band('neck_binding', edgeMat, 1, 112, (u, v) => shell(u * TAU, neckY(u * TAU) - .0012 * v, .0007));

// Cut the opaque lining at the knee. The outer and the longer, narrower inner
// veil move with the same rings so their rolled edges never drift off the cloth.
const slip = a => .536 + .010 * Math.sin(a) ** 2;
const outer = (a, v) => shell(a, mix(waist(a), hem(a), v));
const inner = (a, v) => shell(a, mix(.561, lining(a), v), -.037 - .034 * v);
band('dress_slip', slipMat, 16, 96, (u, v) => shell(u * TAU, mix(waist(u * TAU), slip(u * TAU), v), -.004),
  (u, v) => [u, v * (waist(u * TAU) - slip(u * TAU)) / (waist(u * TAU) - hem(u * TAU))]);
band('voile_underlay', insideMat, 10, 96, (u, v) => inner(u * TAU, v), (u, v) => [u, .76 + .24 * v]);
band('voile_dress', veilMat, 32, 112, (u, v) => outer(u * TAU, v));
band('hem_inner', hemMat, 1, 96, (u, v) => inner(u * TAU, .977 + .023 * v));
band('hem_outer', hemMat, 1, 112, (u, v) => outer(u * TAU, .9925 + .0075 * v));

// Follow the actual shoulder line. At the crown the strap inherits the same
// shoulder / upper arm blend as the neighbouring skin rather than floating on
// a torso-only arch. The narrow border is stitched down on both edges.
const shoulders = [
  // height, depth, lateral position, shoulder and arm weights
  [1.284, .064, .085, .14, .04], [1.309, .048, .084, .27, .10],
  [1.329, .0295,.084, .50, .24], [1.341, .017, .084, .64, .21],
  [1.352, .002, .086, .75, .16], [1.359,-.013, .086, .79, .14],
  [1.361,-.029, .086, .76, .15], [1.357,-.046, .086, .72, .20],
  [1.346,-.059, .086, .66, .27], [1.329,-.066, .086, .58, .33],
  [1.306,-.065, .085, .35, .27], [1.276,-.059, .085, .18, .14],
  [1.247,-.054, .086, .08, .05], [1.217,-.052, .087, 0, 0],
];
for (const side of [-1, 1]) {
  const suffix = side > 0 ? 'L' : 'R';
  const arm = jointNames.indexOf('J_Bip_' + suffix + '_UpperArm');
  const shoulder = jointNames.indexOf('J_Bip_' + suffix + '_Shoulder');
  const rim = [[.11,.001],[0,.00075],[0,-.0006],[1,-.0006],[1,.00075],[.89,.001]];
  const cols = rim.length-1, rows = shoulders.length + 1;
  const weights = (_, i) => {
    const [, , , sw, aw] = shoulders[Math.floor(i / (cols + 1)) - 1] || [];
    if (!sw || !FOR_GAME) return clothWeight(_);
    return [shoulder, sw, arm, aw, jChest, 1 - sw - aw];
  };
  function sample(u, v, extra) {
    const i = Math.round(v * rows), dx = (u - .5) * .010;
    if (i === 0 || i === rows) {
      const a = i ? (Math.PI - .81) * side - dx * 12 : .86 * side + dx * 13;
      return shell(a, neckY(a) - .005, .0015 + extra);
    }
    const [y,z,x] = shoulders[i - 1];
    const slope = i === 1 ? .75 : i === 2 ? .48 : i === 3 ? .16 : 0;
    return [side * x + dx, y + extra * Math.sin(Math.PI * v),
      z + extra * Math.cos(Math.PI * v) - slope * dx * side];
  }
  // A closed ribbon keeps a continuous edge even in strict profile.
  band('strap_seam_' + suffix, edgeMat, rows, cols, (u,v) => {
    const [across, thickness] = rim[Math.round(u * cols)];
    return sample(across,v,thickness);
  }, null, weights);
  band('dress_strap_' + suffix, strapMat, rows, cols, (u,v) => sample(.11 + u * .78,v,.001), null, weights);
}

// Ribbon is slightly higher at the front. Its central knot sits over the
// shirring, with two folded loops pointing down and two independently cut ends.
band('waist_ribbon', ribbonMat, 4, 112, (u, v) => shell(u * TAU, waist(u * TAU) + (.5 - v) * .015, .003),
  (u, v) => [v, .11 + u + .04 * Math.cos(TAU * u * 6)]);
const yTie = waist(0);
for (const side of [-1, 1]) {
  const suffix = side < 0 ? 'L' : 'R';
  function loop(u, v, under) {
    const w = (u - .5) * (.012 + .009 * v);
    const x = side * (.003 + .033 * v + w * .84);
    const y = yTie - .003 - .054 * v + w * .55 - .002 * Math.sin(u * Math.PI) * v;
    const z = (under ? .006 : .013) + (under ? .002 : .008) * Math.sin(v * Math.PI) + .004 * (u - .5);
    return [x, y, shell(0, y)[2] + z];
  }
  band('bow_fold_' + suffix, shadedMat, 10, 4, (u, v) => loop(u, v, true));
  band('bow_loop_' + suffix, ribbonMat, 12, 4, (u, v) => loop(u, v, false));
  band('bow_end_' + suffix, shadedMat, 2, 4, (u, v) => {
    const a = loop(u, 1, true), b = loop(u, 1, false);
    return [a[0], a[1] - .004 * Math.sin(Math.PI * v), mix(a[2], b[2], v)];
  });
  band('bow_tail_' + suffix, endMat, 24, 4, (u, v) => {
    const x = side * (.004 + .017 * Math.sin(v * 1.6)) + (u - .5) * .014;
    const y = yTie - v * (.189 + .002 * side) + (u - .5) * .007 * v * side;
    const twist = .006 * (u - .5) * side + .0018 * Math.sin(Math.PI * u);
    return [x, y, shell(0, y)[2] + .0065 + .003 * Math.sin(v * TAU + .25 * side) + twist];
  }, (u, v) => [u, .73 + .30 * v]);
}
band('waist_bow', knotMat, 10, 16, (u,v) => {
  const k = Math.sin(Math.PI * v) ** .48 * (.89 + .16 * Math.sin(u * TAU * 3 + v));
  return [.0088 * Math.sin(u * TAU) * k, yTie + .0085 * Math.cos(Math.PI * v),
    shell(0, yTie)[2] + .010 + .012 * Math.cos(u * TAU) * k];
}, (u,v) => [v,.92 + u]);

// The long front locks in the source follow the head all the way down. Their
// ends now rest over the bodice. Blend those ends onto the upper spine so a
// look-at turn can't thread them through the straps or through the neckline.
function fitLocks() {
  const hair = mesh.listPrimitives().find(p => p.getMaterial()?.getName() === 'g_头发');
  const pos = hair.getAttribute('POSITION'), js = hair.getAttribute('JOINTS_0');
  const ws = hair.getAttribute('WEIGHTS_0'), p = [], j = [], w = [];
  for (let i = 0; i < pos.getCount(); i++) {
    const [x,y,z] = pos.getElement(i,p);
    if (y > 1.422) continue;
    if (z < -.07) {
      const fall = smooth((1.450 - y) / .32);
      // Let the hair finish just above the back of the sash.
      const sweep = .022 * Math.sin((1.40 - y) * 18) * fall;
      const tuck = smooth((1.436 - y) / .212);
      const central = smooth((.118 - Math.abs(x)) / .096);
      pos.setElement(i, [x * (1 - .465 * tuck) + sweep, y + (.088 + .010 * central) * fall,
        z + (.045 + .048 * central) * fall]);
      continue;
    }
    if (z < .012 || y > 1.39) continue;
    const right = x < 0;
    const curl = !right && y < 1.348;
    const t = smooth((1.39 - y) / (right ? .108 : .18));
    const px = right ? mix(x, x * .84 + .003, t) : curl
      ? .061 + .025 * smooth((1.305 - y) / .188) + (x - .09) * .53 : x * (1 - .30 * t);
    const py = right ? y - t * .071 : curl ? 1.215 + (y - 1.114) * .72 : y - .013 * t;
    const pz = curl ? .097 + (1.34 - y) * .100 + (z - .105) * .16 : mix(z, .11 + (z - .11) * .36, t);
    pos.setElement(i, [px,py,pz]);
    if (!FOR_GAME || t === 0) continue;
    js.getElement(i,j); ws.getElement(i,w);
    const dominant = j[w.indexOf(Math.max(...w))];
    js.setElement(i,[dominant,jChest,0,0]);
    const tuck = curl ? smooth((1.365 - py) / .137) : t;
    ws.setElement(i,[1-tuck,tuck,0,0]);
  }

}
fitLocks();

// Match the face to the existing skin material without erasing the painted features.
// The original MMD expression labels are not understood by the runtime blink controller.
if (FOR_GAME) {
  const meta = mesh.getExtras();
  if (meta.targetNames) mesh.setExtras({ ...meta, targetNames: meta.targetNames.map(n => n === 'まばたき' ? 'blink' : n) });
}

// ---- body: keep PBR skin instead of letting the cel shader turn bare skin grey --------------
{
  const m = root.listMaterials().find((x) => x.getName() === 'g_身体');
  if (m) {
    // Only trim triangles completely under the opaque dress in the bind pose.
    // Leave the visible legs, shoulders, arms and the original source file intact.
    const body = mesh.listPrimitives().find(p => p.getMaterial() === m);
    const pos = body.getAttribute('POSITION'), indices = body.getIndices(), src = indices.getArray();
    const hidden = new Set(), point = [];
    for (let i = 0; i < pos.getCount(); i++) {
      const [x, y] = pos.getElement(i, point);
      if (Math.abs(x) < .17 && y > .62 && y < 1.10) hidden.add(i);
    }
    const kept = [];
    for (let i = 0; i < src.length; i += 3) {
      if (hidden.has(src[i]) && hidden.has(src[i+1]) && hidden.has(src[i+2])) continue;
      kept.push(src[i], src[i+1], src[i+2]);
    }
    indices.setArray(src.constructor.from(kept));
    m.setAlphaMode('OPAQUE');
    m.setExtras({ ...m.getExtras(), finish: 'skin' });
  }
}
{
  const m = root.listMaterials().find((x) => x.getName() === 'g_内裤');
  if (m) m.setBaseColorTexture(null).setBaseColorFactor([0, 0, 0, 1])
    .setEmissiveFactor([.85, .80, .77]).setAlphaMode('OPAQUE').setDoubleSided(true)
    .setExtras({ ...(m.getExtras() || {}), skipCel: true, finish: 'cloth' });
}

if (FOR_GAME) await tintPortrait(doc, mesh, strength);
await doc.transform(prune({ keepLeaves: true, keepAttributes: true }));
await io.write(OUT, doc);
const allTris = root.listMeshes().flatMap(m => m.listPrimitives()).reduce((sum, p) => sum + p.getIndices().getCount() / 3, 0);
console.log('nightdress:', tris, 'garment triangles,', allTris, 'total ->', OUT, fs.statSync(OUT).size, 'bytes');

// Keep the on-demand asset row in sync with the entire model, not just the added fabric.
if (INSTALL) {
  const primitives = root.listMeshes().flatMap(m => m.listPrimitives());
  const positions = primitives.map(p => p.getAttribute('POSITION'));
  const size = [0,1,2].map(i => {
    const high = Math.max(...positions.map(p => p.getMax([])[i]));
    const low = Math.min(...positions.map(p => p.getMin([])[i]));
    return +(high - low).toFixed(3);
  });
  const row = {
    source: 'Project MMD mesh and supplied three-view nightdress design, fitted to anim_ual / anim_miko by tools/costume/voile-dress.mjs --game --install',
    bytes: fs.statSync(OUT).size, tris: allTris, size, meshes: root.listMeshes().map(m => m.getName()),
    materials: root.listMaterials().map(m => m.getName()), hipsHeight: +hipY.toFixed(3), voileDrape: true,
  };
  const file = path.join(ROOT, 'assets', 'models/journey/elaina_nightgown_mmd_game.glb');
  const fragment = path.join(path.dirname(OUT), 'voile-manifest.json');
  fs.writeFileSync(fragment, JSON.stringify({ char_elaina_voile: row }, null, 1));
  fs.copyFileSync(OUT, file);
  execFileSync(process.execPath, [path.join(ROOT, 'tools/manifest-patch.mjs'), fragment], { stdio: 'inherit' });
}
