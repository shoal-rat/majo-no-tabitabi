// World bake, page side. Runs INSIDE the web game as the body of an async function (web tools/play.mjs --script), with
// `T` (test helpers) and `G` (the running game) in scope. tools/bake/bake.mjs replaces the config token below and
// receives every file this script POSTs. Layout of the output: docs/systems/world.md.
const CFG = __BAKE_CFG__;
const R = CFG.url;
const want = (k) => !CFG.only.length || CFG.only.includes(k);
const { THREE, GLTFExporter } = await import(R + '/lib.mjs');
const { LAYOUT, blocks: streetMeshes, streetBatch } = await import(R + '/blocks.mjs');
const W = G.world, S = G.structures;
const log = (s) => fetch(R + '/log', { method: 'POST', body: String(s) }).catch(() => {});
async function put(p, data) {
  for (let k = 0; ; k++) {
    try {
      const r = await fetch(R + '/put?p=' + encodeURIComponent(p), { method: 'POST', body: data });
      if (r.ok) return typeof data === 'string' ? data.length : data.byteLength;
      throw new Error(await r.text());
    } catch (e) { if (k >= 2) throw e; await T.wait(400); }
  }
}
const putJSON = (p, o) => put(p, JSON.stringify(o));
// raw RGBA → the receiver writes the PNG (stored deflate: the bytes depend on the pixels only); returns the PNG's size
async function putRGBA(p, w, h, px) {
  for (let k = 0; ; k++) {
    try {
      const r = await fetch(R + '/put-rgba?' + new URLSearchParams({ p, w, h }), { method: 'POST', body: px });
      if (r.ok) return Number(await r.text());
      throw new Error(await r.text());
    } catch (e) { if (k >= 2) throw e; await T.wait(400); }
  }
}
const SUM = { started: new Date().toISOString(), webVersion: G.version, quality: G.quality?.name, ms: {}, warnings: [] };
const warn = (s) => { SUM.warnings.push(s); log('WARN ' + s); };
const tick = () => performance.now();
const r3 = (v) => Math.round(v * 1000) / 1000;

// ---- grid ----
const CH = CFG.chunk, HALF = CFG.half, NC = Math.round((HALF * 2) / CH);
const cIdx = (v) => Math.max(0, Math.min(NC - 1, Math.floor((v + HALF) / CH)));
const cKey = (i, j) => i + '_' + j;
const cMid = (i) => -HALF + (i + 0.5) * CH;

// ---- hashing (FNV-1a over 32-bit words) ----
function fnvArr(h, a) {
  if (!a) return h;
  const u = new Uint32Array(a.buffer, a.byteOffset, (a.byteLength / 4) | 0);
  for (let i = 0; i < u.length; i++) { h ^= u[i]; h = Math.imul(h, 16777619); }
  return h >>> 0;
}
function fnvStr(h, s) { for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }
const hex8 = (h) => (h >>> 0).toString(16).padStart(8, '0');
/** Bump when the file layout changes: it is part of every chunk hash, so old cached chunks are written again. */
const FORMAT = 2;

// The game keeps running while this script reads the scene. Its pictures are not needed except while a wait below lets
// the game settle, and with software rendering (SwiftShader on the CI runners) every frame costs seconds: outside those
// waits the renderer draws nothing (the game's systems still update). Restored before the script ends.
const realRender = G.renderer.render;
let drawing = true;
G.renderer.render = function (...a) { if (drawing) return realRender.apply(this, a); };
const settle = async (ms) => { drawing = true; await T.wait(ms); drawing = false; };

await settle(2500); // let start()-time work (wall mask, trial basin, flora repack) finish
log(`web ${G.version}, quality ${G.quality?.name}, ${W.colliders.length} colliders, ${G.flora?.store?.n} flora instances`);

// =====================================================================================================================
// materials and textures (shared tables: materials.json, textures/t<id>.png)
// =====================================================================================================================
const WRAP = { 1000: 'repeat', 1001: 'clamp', 1002: 'mirror' };
const SIDE = ['front', 'back', 'double'];
const matIds = new Map(), matRows = [];
const texIds = new Map(), texRows = [], texJobs = [];
function texId(t) {
  if (!t || !t.isTexture) return null;
  if (texIds.has(t)) return texIds.get(t);
  const id = texRows.length;
  texIds.set(t, id);
  const im = t.image || {};
  texRows.push({ id, file: 'textures/t' + id + '.png', name: t.name || '', w: im.width | 0, h: im.height | 0, wrapS: WRAP[t.wrapS] || t.wrapS,
    wrapT: WRAP[t.wrapT] || t.wrapT, repeat: t.repeat.toArray(), offset: t.offset.toArray(), rotation: t.rotation, colorSpace: t.colorSpace,
    kind: t.isDataTexture ? 'data' : t.isCanvasTexture ? 'canvas' : 'image', nearest: t.magFilter === 1003 });
  texJobs.push([id, t]);
  return id;
}
const plain = (v) => v === null || ['string', 'number', 'boolean'].includes(typeof v);
function jsonish(v) {
  if (plain(v)) return v;
  if (v && v.isColor) return '#' + v.getHexString();
  if (v && (v.isVector2 || v.isVector3 || v.isVector4)) return v.toArray();
  if (v && v.isTexture) return { tex: texId(v) };
  // three's uuids are random per run: left out so the output depends on the scene only
  try { const s = JSON.stringify(v, (k, x) => (k === 'uuid' ? undefined : x)); if (s && s.length < 1500) return JSON.parse(s); } catch (e) { /* not serialisable */ }
  return v && v.constructor ? '<' + v.constructor.name + '>' : String(v);
}
function matId(m) {
  if (!m) return -1;
  if (matIds.has(m)) return matIds.get(m);
  const id = matRows.length;
  matIds.set(m, id);
  const ud = m.userData || {};
  const row = {
    id, name: m.name || '', type: m.type,
    color: m.color ? '#' + m.color.getHexString() : null, colorLinear: m.color ? [r3(m.color.r), r3(m.color.g), r3(m.color.b)] : null,
    emissive: m.emissive ? '#' + m.emissive.getHexString() : null, emissiveIntensity: m.emissiveIntensity ?? null,
    opacity: m.opacity, transparent: !!m.transparent, alphaTest: m.alphaTest || 0, side: SIDE[m.side] || m.side,
    vertexColors: !!m.vertexColors, flatShading: !!m.flatShading, depthWrite: m.depthWrite, depthTest: m.depthTest,
    blending: m.blending, fog: m.fog !== false, toneMapped: m.toneMapped !== false,
    toon: !!m.isMeshToonMaterial, gradient: m.gradientMap?.image?.data ? Array.from(m.gradientMap.image.data) : null,
    map: texId(m.map), emissiveMap: texId(m.emissiveMap), alphaMap: texId(m.alphaMap), normalMap: texId(m.normalMap),
    custom: !!m.onBeforeCompile && m.onBeforeCompile.toString().length > 30,
    userData: {},
  };
  for (const [k, v] of Object.entries(ud)) if (k !== 'uniforms') row.userData[k] = jsonish(v);
  if (m.isShaderMaterial || m.isRawShaderMaterial) {
    const u = {};
    for (const [k, v] of Object.entries(m.uniforms || {})) {
      const x = v?.value;
      if (x === undefined) continue;
      if (Array.isArray(x) && x.length > 16) { u[k] = '<array ' + x.length + '>'; continue; }
      u[k] = jsonish(x);
    }
    row.shader = { uniforms: u, defines: jsonish(m.defines || {}) };
    if (!row.color) { // a colour for the placeholder material: the first colour uniform
      for (const v of Object.values(m.uniforms || {})) if (v?.value?.isColor) { row.color = '#' + v.value.getHexString(); row.colorLinear = [v.value.r, v.value.g, v.value.b].map(r3); break; }
    }
  }
  matRows.push(row);
  return id;
}
const exportMats = new Map(); // web material id -> placeholder material for the GLB (the real look comes from materials.json)
function glbMat(id, hasColor) {
  const k = id + (hasColor ? 'c' : '');
  if (exportMats.has(k)) return exportMats.get(k);
  const row = matRows[id] || {};
  const m = new THREE.MeshStandardMaterial({ name: 'wm' + id, roughness: 1, metalness: 0 });
  if (row.colorLinear) m.color.setRGB(row.colorLinear[0], row.colorLinear[1], row.colorLinear[2]);
  m.vertexColors = !!hasColor;
  m.side = row.side === 'double' ? THREE.DoubleSide : row.side === 'back' ? THREE.BackSide : THREE.FrontSide;
  if (row.transparent) { m.transparent = true; m.opacity = row.opacity; }
  if (row.alphaTest) m.alphaTest = row.alphaTest;
  m.userData = { wm: id };
  exportMats.set(k, m);
  return m;
}
// a texture's pixels as straight RGBA, top row first (glTF / Godot sample the image's top row at v = 0). PNG encoding is
// left to the receiver so the file depends on the pixels only; canvas sources are read from their CanvasKit mirror.
function texRGBA(t) {
  const im = t.image;
  if (!im || !(im.width > 0)) return null;
  const w = im.width, h = im.height;
  let px;
  if (im.data) { // DataTexture: three samples data row 0 at v = 0, so the rows go out as they are
    const d = im.data;
    if (!(d instanceof Uint8Array || d instanceof Uint8ClampedArray)) return null;
    const ch = d.length / (w * h);
    px = new Uint8Array(w * h * 4);
    for (let i = 0, n = w * h; i < n; i++) {
      const o = i * 4, s = i * ch;
      if (ch === 4) { px[o] = d[s]; px[o + 1] = d[s + 1]; px[o + 2] = d[s + 2]; px[o + 3] = d[s + 3]; }
      else if (ch === 3) { px[o] = d[s]; px[o + 1] = d[s + 1]; px[o + 2] = d[s + 2]; px[o + 3] = 255; }
      else if (ch === 2) { px[o] = d[s]; px[o + 1] = d[s + 1]; px[o + 2] = 0; px[o + 3] = 255; }
      else { px[o] = px[o + 1] = px[o + 2] = d[s]; px[o + 3] = 255; }
    }
  } else {
    // a canvas's pixels come from its CanvasKit mirror (tools/bake/canvas2d.js): getImageData reads the mirror
    if (im instanceof HTMLCanvasElement) {
      const taint = window.__bakeCanvas ? window.__bakeCanvas.taintOf(im) : 'no canvas mirror';
      if (taint) console.error('bake: texture ' + (t.name || '') + ' ' + w + 'x' + h + ' cannot be reproduced: ' + taint);
    }
    let cx = (typeof HTMLCanvasElement !== 'undefined' && im instanceof HTMLCanvasElement) || (typeof OffscreenCanvas !== 'undefined' && im instanceof OffscreenCanvas)
      ? im.getContext('2d') : null;
    if (!cx) { cx = new OffscreenCanvas(w, h).getContext('2d'); cx.drawImage(im, 0, 0, w, h); }
    px = new Uint8Array(cx.getImageData(0, 0, w, h).data.buffer);
    if (t.flipY) { // the image's top row lands at v = 1 in three: flip so it matches GLTFExporter.processImage
      const row = w * 4, tmp = new Uint8Array(row);
      for (let y = 0; y < h >> 1; y++) {
        const a = y * row, b = (h - 1 - y) * row;
        tmp.set(px.subarray(a, a + row)); px.copyWithin(a, b, b + row); px.set(tmp, b);
      }
    }
  }
  return { w, h, px };
}

// =====================================================================================================================
// geometry helpers
// =====================================================================================================================
const _v = new THREE.Vector3(), _n = new THREE.Vector3();
const _m4 = new THREE.Matrix4(), _nm = new THREE.Matrix3();
/** Accumulates triangles of one material into flat arrays (positions relative to an origin). */
class Acc {
  // card: the geometry is camera-facing foliage cards (web flora FLORA_BILL: position = card centre, aCard = corner x/y,
  // size, spin). Each corner is moved by its card offset in the object XY plane (a real quad, not a point) and the offset
  // is kept as the second UV set (TEXCOORD_1), so a client shader can turn the card to the camera again.
  // leaf: the leaf clump each vertex belongs to (web procgen.js aLeaf: clump centre in model space, its phase), kept as
  // TEXCOORD_2 (x, y) and TEXCOORD_3 (z, phase), and the vertex colour's green as TEXCOORD_4 (x; y 0): Godot's glTF
  // import puts them in CUSTOM0 and CUSTOM1 (protos only). The client's instance colour (the tint) is multiplied into
  // COLOR, so the green is what lets a shader take the vertex shade back out (web VERT_CROWN hueC).
  constructor(color, uv, card = false, leaf = false) { this.color = color; this.uv = uv; this.card = card; this.leaf = leaf; this.pos = []; this.nor = []; this.col = []; this.tex = []; this.tex2 = []; this.lf = []; this.lg = []; this.idx = []; this.nv = 0; this.ni = 0; }
  /** g: game BufferGeometry; M: world matrix (game Matrix4 elements); tris: index list of triangle corners (vertex ids). */
  add(g, M, tris, ox, oz) {
    const P = g.attributes.position, N = g.attributes.normal, C = this.color ? g.attributes.color : null, U = this.uv ? g.attributes.uv : null;
    const map = new Int32Array(P.count).fill(-1);
    const e = M.elements;
    _m4.fromArray(e); _nm.getNormalMatrix(_m4);
    let nv = 0;
    for (let k = 0; k < tris.length; k++) if (map[tris[k]] < 0) map[tris[k]] = nv++;
    const pos = new Float32Array(nv * 3), nor = new Float32Array(nv * 3), col = this.color ? new Float32Array(nv * 4) : null, tex = this.uv ? new Float32Array(nv * 2) : null;
    const K = this.card ? g.attributes.aCard : null, tex2 = this.card ? new Float32Array(nv * 2) : null;
    const L = this.leaf ? g.attributes.aLeaf : null, lf = this.leaf ? new Float32Array(nv * 4) : null, lg = this.leaf ? new Float32Array(nv * 2) : null;
    for (let v = 0; v < P.count; v++) {
      const o = map[v];
      if (o < 0) continue;
      _v.set(P.getX(v), P.getY(v), P.getZ(v)).applyMatrix4(_m4);
      pos[o * 3] = _v.x - ox; pos[o * 3 + 1] = _v.y; pos[o * 3 + 2] = _v.z - oz;
      if (N) { _n.set(N.getX(v), N.getY(v), N.getZ(v)).applyMatrix3(_nm).normalize(); nor[o * 3] = _n.x; nor[o * 3 + 1] = _n.y; nor[o * 3 + 2] = _n.z; }
      if (col) {
        if (C) { col[o * 4] = C.getX(v); col[o * 4 + 1] = C.getY(v); col[o * 4 + 2] = C.getZ(v); col[o * 4 + 3] = C.itemSize > 3 ? C.getW(v) : 1; }
        else { col[o * 4] = col[o * 4 + 1] = col[o * 4 + 2] = col[o * 4 + 3] = 1; }
      }
      if (tex && U) { tex[o * 2] = U.getX(v); tex[o * 2 + 1] = U.getY(v); }
      if (K) {
        const cx = K.getX(v), cy = K.getY(v), sz = K.getZ(v), cr = Math.cos(K.getW(v)), sr = Math.sin(K.getW(v));
        const qx = (cx * cr - cy * sr) * sz, qy = (cx * sr + cy * cr) * sz;
        pos[o * 3] += qx; pos[o * 3 + 1] += qy; tex2[o * 2] = qx; tex2[o * 2 + 1] = qy;
      }
      if (L) {
        _v.set(L.getX(v), L.getY(v), L.getZ(v)).applyMatrix4(_m4);
        lf[o * 4] = _v.x - ox; lf[o * 4 + 1] = _v.y; lf[o * 4 + 2] = _v.z - oz; lf[o * 4 + 3] = L.getW(v);
        lg[o * 2] = col ? col[o * 4 + 1] : 1;
      }
    }
    const flip = _m4.determinant() < 0; // mirrored instance: keep the winding facing out
    const idx = new Uint32Array(tris.length);
    for (let k = 0; k < tris.length; k += 3) {
      idx[k] = map[tris[k]] + this.nv;
      idx[k + 1] = map[tris[flip ? k + 2 : k + 1]] + this.nv;
      idx[k + 2] = map[tris[flip ? k + 1 : k + 2]] + this.nv;
    }
    this.pos.push(pos); this.nor.push(nor); if (col) this.col.push(col); if (tex) this.tex.push(tex); if (tex2) this.tex2.push(tex2); if (lf) { this.lf.push(lf); this.lg.push(lg); } this.idx.push(idx);
    this.nv += nv; this.ni += idx.length;
    if (!N) this.needNormals = true;
  }
  build() {
    const cat = (list, n, T0 = Float32Array) => { const a = new T0(n); let o = 0; for (const p of list) { a.set(p, o); o += p.length; } return a; };
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(cat(this.pos, this.nv * 3), 3));
    g.setAttribute('normal', new THREE.BufferAttribute(cat(this.nor, this.nv * 3), 3));
    if (this.color) { // 16-bit normalised when every channel is in 0..1 (half the size of float), float otherwise (glow over 1)
      const c = cat(this.col, this.nv * 4);
      let inRange = true;
      for (let k = 0; k < c.length; k++) if (!(c[k] >= 0 && c[k] <= 1)) { inRange = false; break; }
      if (inRange) { const u = new Uint16Array(c.length); for (let k = 0; k < c.length; k++) u[k] = Math.round(c[k] * 65535); g.setAttribute('color', new THREE.BufferAttribute(u, 4, true)); }
      else g.setAttribute('color', new THREE.BufferAttribute(c, 4));
    }
    if (this.uv) g.setAttribute('uv', new THREE.BufferAttribute(cat(this.tex, this.nv * 2), 2));
    if (this.card) g.setAttribute('uv1', new THREE.BufferAttribute(cat(this.tex2, this.nv * 2), 2));
    if (this.leaf) {
      const a = cat(this.lf, this.nv * 4), xy = new Float32Array(this.nv * 2), zw = new Float32Array(this.nv * 2);
      for (let k = 0; k < this.nv; k++) { xy[k * 2] = a[k * 4]; xy[k * 2 + 1] = a[k * 4 + 1]; zw[k * 2] = a[k * 4 + 2]; zw[k * 2 + 1] = a[k * 4 + 3]; }
      g.setAttribute('uv2', new THREE.BufferAttribute(xy, 2));
      g.setAttribute('uv3', new THREE.BufferAttribute(zw, 2));
      g.setAttribute('TEXCOORD_4', new THREE.BufferAttribute(cat(this.lg, this.nv * 2), 2));   // the exporter keeps an upper-case spec name
    }
    g.setIndex(new THREE.BufferAttribute(cat(this.idx, this.ni, Uint32Array), 1));
    if (this.needNormals) g.computeVertexNormals();
    return g;
  }
  hash(h) { for (const a of [this.pos, this.nor, this.col, this.tex, this.tex2, this.lf, this.lg, this.idx]) for (const p of a) h = fnvArr(h, p); return h; }
}
/** Triangle corner list (vertex ids) of one draw range of a geometry. */
function cornerList(g, start, count) {
  const n = g.index ? g.index.count : g.attributes.position.count;
  const s = Math.max(0, start | 0), e = Math.min(n, count === Infinity ? n : s + count);
  const out = new Uint32Array(Math.max(0, e - s) - (Math.max(0, e - s) % 3));
  if (g.index) { const a = g.index; for (let k = 0; k < out.length; k++) out[k] = a.getX(s + k); }
  else for (let k = 0; k < out.length; k++) out[k] = s + k;
  return out;
}
const exporter = new GLTFExporter();
async function toGLB(root) { return exporter.parseAsync(root, { binary: true, onlyVisible: false }); }
const trisOf = (g) => ((g.index ? g.index.count : g.attributes.position.count) / 3) | 0;

// =====================================================================================================================
// scene classification: what is static world, what is left for systems
// =====================================================================================================================
const farSet = new Set(), forced = new Set(), skipSet = new Set(), leaveOut = new Map();
for (const l of S.lods || []) { if (l.far) farSet.add(l.far); if (l.near && l.near.isObject3D) forced.add(l.near); }
for (const c of S.culls || []) if (c.obj?.isObject3D) forced.add(c.obj);
for (const id in S.places) {
  const p = S.places[id];
  if (p.far) farSet.add(p.far);
  if (p.placeFar) farSet.add(p.placeFar);
  for (const f of p.fars || []) farSet.add(f);
  if (p.group) forced.add(p.group);
  for (const b of p.blocks || []) forced.add(b);
}
for (const p of G.landforms?.setpieces?.pieces || []) { if (p.far) farSet.add(p.far); if (p.near) forced.add(p.near); if (p.group) forced.add(p.group); }
const inter = (cat, o) => { if (o && o.isObject3D) leaveOut.set(o, cat); };
for (const k in S.stoneLanterns) inter('stone_lantern', S.stoneLanterns[k]?.group);
for (const k in S.greatLanterns) inter('great_lantern', S.greatLanterns[k]?.group);
for (const k in S.chests) inter('chest', S.chests[k]?.group);
for (const c of S.crystalPedestals || []) inter('crystal_pedestal', c?.group);
G.scene.traverse((o) => { if (o.isLOD) for (let k = 1; k < o.levels.length; k++) skipSet.add(o.levels[k].object); });
const ROOT_RULES = [
  [/^(fx|elements-|water:|craft:)|^inkBlot$|^actorBlob$/, 'fx'],
  [/^player$/, 'player'],
  [/^life$|^city-ambient$|^BellcrownWindCouriers$/, 'life'],
  [/^journey:/, 'story_scene'],
  [/^gp:pickup/, 'pickup'],
  [/^wilds_page/, 'page_trial'],
  [/^wilds_stars$/, 'stray_star'],
  [/^wilds_(briar|rubble|runes)$/, 'wilds_puzzle'],
  [/^wildsChestHolder$/, 'chest'],
  [/^raceRing$/, 'ring_gate'],
  [/^errand_/, 'errand'],
  [/^props:/, 'prop'],
  [/^destruction:/, 'destruction'],
  [/^mvSkyDome$|^water$|^city-mist$/, 'sky_water_fx'],
  [/^terrain/, 'terrain'],
  [/^flora:/, 'flora'],
  [/^paddy:(young|ripe)/, 'crops_gpu'],
  [/^cityBays$/, 'city_bays_near'],
  [/^sculpt:warm:/, 'warmup'],
];
function rootCat(o) {
  const n = o.name || '';
  for (const [re, cat] of ROOT_RULES) if (re.test(n)) return cat;
  if (o.isLight || o.isCamera) return 'light_camera';
  if (!n) { let e = null; o.traverse((c) => { if (!e && /^errand_/.test(c.name || '')) e = 'errand'; }); if (e) return e; }
  return null;
}
const hiddenUp = (o) => { for (let a = o; a && a !== G.scene; a = a.parent) if (!a.visible && !forced.has(a)) return true; return false; };
const meshTris = (o) => (o.geometry?.attributes?.position ? trisOf(o.geometry) * (o.isInstancedMesh ? o.count : 1) : 0);
const leftRows = new Map(); // category -> { objects, tris, names{} }
const placements = []; // left-out objects with their world placement, for the systems that rebuild them
function noteLeft(cat, o, place = true) {
  let r = leftRows.get(cat);
  if (!r) leftRows.set(cat, (r = { objects: 0, meshes: 0, tris: 0, names: {} }));
  r.objects++;
  o.traverse((c) => { if (c.isMesh) { r.meshes++; r.tris += meshTris(c); } });
  const nm = (o.name || '<' + o.type + '>').replace(/[0-9]+/g, '#');
  r.names[nm] = (r.names[nm] || 0) + 1;
  if (!place) return;
  o.updateWorldMatrix(true, false);
  const p = new G.THREE.Vector3(), q = new G.THREE.Quaternion(), s = new G.THREE.Vector3();
  o.matrixWorld.decompose(p, q, s);
  const bb = new G.THREE.Box3().setFromObject(o);
  placements.push({ cat, name: o.name || '', pos: p.toArray().map(r3), quat: q.toArray().map(r3), scale: s.toArray().map(r3),
    box: bb.isEmpty() ? null : [bb.min.toArray().map(r3), bb.max.toArray().map(r3)] });
}
const statics = [], instancers = [], hidden = {}, partSrc = [];
const noteHidden = (o) => { const k = (o.name || o.parent?.name || '?').replace(/[0-9]+/g, '#'); hidden[k] = (hidden[k] || 0) + meshTris(o); };
function walk(o) {
  if (farSet.has(o) || skipSet.has(o)) return;
  if (leaveOut.has(o)) { noteLeft(leaveOut.get(o), o); return; }
  if (o.layers.mask === 1 << 5) return; // shadow proxies (structures PROXY_LAYER)
  if (/_LOD[1-9]$/.test(o.name || '')) return;
  if (o.isInstancedMesh) { if (hiddenUp(o)) noteHidden(o); else instancers.push(o); return; }
  if (o.userData?.dynamic || o.userData?.tick) { if (!hiddenUp(o)) partSrc.push(['animated', o]); else noteHidden(o); return; }
  if (o.isMesh) {
    if (o.isSkinnedMesh) { noteLeft('skinned', o); return; }
    if (o.isBatchedMesh) { noteLeft('batched', o, false); return; }
    if (hiddenUp(o)) noteHidden(o);
    else if (o.geometry?.attributes?.position) statics.push(o);
  } else if (o.isPoints || o.isLine || o.isSprite) noteLeft('points_lines', o, false);
  for (const c of o.children) walk(c);
}
const included = {};
for (const o of G.scene.children) {
  const cat = rootCat(o);
  if (cat) { noteLeft(cat, o, !['fx', 'light_camera', 'terrain', 'flora', 'sky_water_fx', 'player', 'life', 'crops_gpu', 'city_bays_near', 'warmup'].includes(cat)); continue; }
  if (farSet.has(o) || /_far$|_shadowProxy$/.test(o.name || '')) continue;
  if (o.name === 'baked') { partSrc.push(['shell', o]); continue; } // journey-rooms shells (walls / roof): hidden by the indoor cutaway and beyond 480 m
  const n0 = statics.length + instancers.length;
  walk(o);
  const k = (o.name || '<' + o.type + '>').replace(/-?[0-9]+:-?[0-9]+/g, '#:#');
  included[k] = (included[k] || 0) + statics.length + instancers.length - n0;
}
// material ids in a fixed order (static meshes, then parts; flora and instanced protos follow when they are exported),
// so a partial run (--only instances) numbers the materials like a full run
function registerMaterials() {
  for (const o of statics) {
    const g = o.geometry, mats = [].concat(o.material);
    const ranges = Array.isArray(o.material) && g.groups.length ? g.groups : [{ materialIndex: 0 }];
    for (const rg of ranges) { const m = mats[rg.materialIndex || 0] || mats[0]; if (m && m.visible !== false) matId(m); }
  }
  for (const [, o] of partSrc) o.traverse((c) => {
    if (!c.isMesh || c.isInstancedMesh || c.isSkinnedMesh || !c.geometry?.attributes?.position) return;
    const mats = [].concat(c.material), g = c.geometry;
    const ranges = Array.isArray(c.material) && g.groups.length ? g.groups : [{ materialIndex: 0 }];
    for (const rg of ranges) { const m = mats[rg.materialIndex || 0] || mats[0]; if (m) matId(m); }
  });
}
registerMaterials();
log(`classified: ${statics.length} static meshes, ${instancers.length} instanced meshes, ${placements.length} left-out placements`);
SUM.included = included;
SUM.hiddenSkipped = Object.fromEntries(Object.entries(hidden).sort((a, b) => b[1] - a[1]));

// =====================================================================================================================
// static chunks: chunks/<i>_<j>.glb, draws grouped by web material, positions relative to the chunk centre
// =====================================================================================================================
/** Buckets: chunk key -> material id -> [{ o, g, M, tris }] */
function bucketStatics(filter) {
  const buckets = new Map();
  const bb = new G.THREE.Box3();
  const push = (key, mid, rec) => { let c = buckets.get(key); if (!c) buckets.set(key, (c = new Map())); let l = c.get(mid); if (!l) c.set(mid, (l = [])); l.push(rec); };
  for (const o of statics) {
    o.updateWorldMatrix(true, false);
    const g = o.geometry;
    if (!g.boundingBox) g.computeBoundingBox();
    bb.copy(g.boundingBox).applyMatrix4(o.matrixWorld);
    if (bb.isEmpty() || !Number.isFinite(bb.min.x)) continue;
    const mats = [].concat(o.material);
    const ranges = Array.isArray(o.material) && g.groups.length ? g.groups : [{ start: 0, count: Infinity, materialIndex: 0 }];
    const split = bb.max.x - bb.min.x > CH * 1.5 || bb.max.z - bb.min.z > CH * 1.5;
    for (const rg of ranges) {
      const mat = mats[rg.materialIndex || 0] || mats[0];
      if (!mat || mat.visible === false) continue;
      const mid = matId(mat);
      const all = cornerList(g, rg.start, rg.count);
      if (!split) {
        const i = cIdx((bb.min.x + bb.max.x) / 2), j = cIdx((bb.min.z + bb.max.z) / 2);
        if (filter && !filter(i, j)) continue;
        push(cKey(i, j), mid, { o, g, tris: all });
        continue;
      }
      // a mesh larger than a chunk: its triangles go to the chunk of their centroid
      const P = g.attributes.position, e = o.matrixWorld.elements;
      const per = new Map();
      for (let k = 0; k < all.length; k += 3) {
        let x = 0, z = 0;
        for (let c = 0; c < 3; c++) { const v = all[k + c]; const px = P.getX(v), py = P.getY(v), pz = P.getZ(v); x += e[0] * px + e[4] * py + e[8] * pz + e[12]; z += e[2] * px + e[6] * py + e[10] * pz + e[14]; }
        const i = cIdx(x / 3), j = cIdx(z / 3);
        if (filter && !filter(i, j)) continue;
        const key = cKey(i, j);
        let l = per.get(key); if (!l) per.set(key, (l = [])); l.push(all[k], all[k + 1], all[k + 2]);
      }
      for (const [key, l] of per) push(key, mid, { o, g, tris: Uint32Array.from(l) });
    }
  }
  return buckets;
}
async function exportStatics(prefix, filter, prev) {
  const t0 = tick();
  const buckets = bucketStatics(filter);
  const rows = [];
  let up = 0, skipped = 0, bytes = 0, tris = 0;
  for (const [key, byMat] of [...buckets].sort()) {
    const [i, j] = key.split('_').map(Number), ox = cMid(i), oz = cMid(j);
    const grp = new THREE.Group(); grp.name = 'chunk_' + key; grp.position.set(ox, 0, oz);
    let h = fnvStr(2166136261, key + ':v' + FORMAT), nt = 0, nv = 0;
    const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
    const mats = [];
    const accs = [];
    for (const [mid, recs] of [...byMat].sort((a, b) => a[0] - b[0])) {
      const row = matRows[mid];
      const hasUV = recs.some((r) => r.g.attributes.uv) && (row.map != null || row.emissiveMap != null || row.alphaMap != null || !!row.shader);
      const acc = new Acc(!!row.vertexColors, hasUV);
      for (const r of recs) acc.add(r.g, r.o.matrixWorld, r.tris, ox, oz);
      if (!acc.ni) continue;
      h = fnvStr(h, 'm' + mid); h = acc.hash(h);
      accs.push([mid, acc]);
    }
    const hs = hex8(h);
    for (const [mid, acc] of accs) {
      nt += acc.ni / 3; nv += acc.nv;
      for (const p of acc.pos) for (let k = 0; k < p.length; k += 3) {
        const x = p[k] + ox, y = p[k + 1], z = p[k + 2] + oz;
        if (x < lo[0]) lo[0] = x; if (y < lo[1]) lo[1] = y; if (z < lo[2]) lo[2] = z;
        if (x > hi[0]) hi[0] = x; if (y > hi[1]) hi[1] = y; if (z > hi[2]) hi[2] = z;
      }
      mats.push(mid);
    }
    if (!nt) continue;
    const file = 'chunks/' + key + '.glb';
    // Layout changes do not invalidate content-derived attachments (window trim).
    const layout = accs.some(([mid, a]) => streetBatch(matRows[mid], a.ni)) ? LAYOUT : undefined;
    let size = 0;
    if (prev[key]?.h === hs && prev[key].layout === layout) {
      skipped++; size = prev[key].b; nv = prev[key].verts ?? nv;
    } else {
      nv = 0;
      for (const [mid, acc] of accs) {
        const full = acc.build();
        const pieces = streetBatch(matRows[mid], acc.ni) ? streetMeshes(THREE, full) : [full];
        for (const [n, geometry] of pieces.entries()) {
          const mesh = new THREE.Mesh(geometry, glbMat(mid, acc.color));
          mesh.name = 'wm' + mid + (pieces.length > 1 ? '_' + n : '');
          nv += geometry.attributes.position.count;
          grp.add(mesh);
        }
        if (pieces[0] !== full) full.dispose();
      }
      const glb = await toGLB(grp);
      size = await put(prefix + file, glb);
      bytes += size; up++;
      for (const m of grp.children) m.geometry.dispose();
    }
    tris += nt;
    rows.push({ key, i, j, file, hash: hs, layout, tris: nt, verts: nv, mats, centre: [ox, oz], aabb: [lo.map(r3), hi.map(r3)], bytes: size || null });
    if (rows.length % 10 === 0) log(`${prefix}static: ${rows.length} chunks (${up} written, ${skipped} cached)`);
  }
  SUM.ms[prefix + 'static'] = Math.round(tick() - t0);
  return { rows, up, skipped, bytes, tris };
}

// =====================================================================================================================
// instances: flora store + static InstancedMeshes, protos/<id>.glb + instances/<i>_<j>.bin
// =====================================================================================================================
const protoRows = [];
const protoIds = new Map();
async function writeProto(id, parts, extra) {
  // parts: [{ name, geo (game geometry, local space), mat }]
  const grp = new THREE.Group(); grp.name = id;
  const rows = [];
  for (const p of parts) {
    const mid = matId(p.mat);
    const row = matRows[mid] || {};
    const g = p.geo;
    const hasUV = !!g.attributes.uv && (row.map != null || p.map != null || !!row.shader || row.custom);
    const card = !!g.attributes.aCard;
    const acc = new Acc(!!g.attributes.color, hasUV, card, !!g.attributes.aLeaf);
    acc.add(g, new G.THREE.Matrix4(), cornerList(g, 0, Infinity), 0, 0);
    if (!acc.ni) continue;
    const mesh = new THREE.Mesh(acc.build(), glbMat(mid, acc.color));
    mesh.name = p.name;
    grp.add(mesh);
    rows.push({ mesh: p.name, wm: mid, tris: acc.ni / 3, attrs: Object.keys(g.attributes), card, map: p.map != null ? texId(p.map) : row.map, ...(p.info || {}) });
  }
  const file = 'protos/' + id + '.glb';
  const size = await put(file, await toGLB(grp));
  for (const m of grp.children) m.geometry.dispose();
  protoRows.push({ id, file, parts: rows, bytes: size, ...extra });
}
/** per chunk key: list of { proto, kind, stride, data: Float32Array[] } */
const instChunks = new Map();
function instPush(key, proto, kind, stride, rec, source = '') {
  let c = instChunks.get(key); if (!c) instChunks.set(key, (c = new Map()));
  // The field's heads and stems used to fill the whole tile in one batch.
  // Bake smaller, contiguous beds so the loader and story fade can still read
  // one byte interval per draw. Preserve every row in the other sources.
  const bed = source === 'flowerSea:heads' || source === 'flowerSea:stems';
  const slot = bed ? proto + ':' + Math.floor(Math.fround(rec[3]) / 24) + ':' + Math.floor(Math.fround(rec[11]) / 24) : proto;
  let b = c.get(slot); if (!b) c.set(slot, (b = { proto, kind, stride, list: [] }));
  b.list.push(rec);
}
const _M = new THREE.Matrix4(), _P = new THREE.Vector3(), _Q = new THREE.Quaternion(), _S = new THREE.Vector3(), _E = new THREE.Euler();
const basis12 = (e) => [e[0], e[1], e[2], e[4], e[5], e[6], e[8], e[9], e[10], e[12], e[13], e[14]];
/** Godot MultiMesh 3D transform layout: the 3x4 matrix by rows (x axis, y axis, z axis columns; origin last in a row). */
const rows12 = (e) => [e[0], e[4], e[8], e[12], e[1], e[5], e[9], e[13], e[2], e[6], e[10], e[14]];
async function collectFlora(filter) {
  const F = G.flora, st = F?.store;
  if (!st) { warn('no flora store'); return 0; }
  const sp = F.species;
  if (!protoIds.has('flora')) {
    protoIds.set('flora', true);
    for (const s of sp) {
      const m = s.model;
      const parts = m.parts.map((p, k) => ({ name: 'part' + k, geo: p.geo, mat: p.mat, map: p.map, info: { rule: jsonish(p.rule), side: p.side } }));
      const info = { kind: 'flora', key: s.key, def: jsonish(s.def), height: r3(m.height || 0), crown: jsonish(m.crown), box: jsonish(m.box), count: s.n };
      await writeProto('flora_' + s.key, parts, info);
      if (m.closeParts?.length) {
        const cp = m.closeParts.map((p, k) => ({ name: 'part' + k, geo: p.geo, mat: p.mat, map: p.map, info: { rule: jsonish(p.rule), side: p.side } }));
        await writeProto('flora_' + s.key + '_detail', cp, { kind: 'flora_detail', key: s.key, of: 'flora_' + s.key });
      }
    }
  }
  let n = 0;
  for (let i = 0; i < st.n; i++) {
    const state = st.state[i];
    if (state === 1 || state === 3) continue;
    const ci = cIdx(st.x[i]), cj = cIdx(st.z[i]);
    if (filter && !filter(ci, cj)) continue;
    _E.set(st.tx[i], st.rot[i], st.tz[i]);
    _Q.setFromEuler(_E);
    _M.compose(_P.set(st.x[i], st.y[i], st.z[i]), _Q, _S.setScalar(st.s[i]));
    const rec = rows12(_M.elements);
    // colour = tint c0 (linear) + glow hue; custom = land multiplier c1 + glow strength (phase / crown are not kept)
    rec.push(st.c0[i * 3], st.c0[i * 3 + 1], st.c0[i * 3 + 2], st.fx[i * 4 + 1]);
    rec.push(st.c1[i * 3], st.c1[i * 3 + 1], st.c1[i * 3 + 2], state === 2 ? -1 : st.fx[i * 4]);
    instPush(cKey(ci, cj), 'flora_' + sp[st.sp[i]].key, 'flora', 20, rec);
    n++;
  }
  return n;
}
async function collectInstancers(filter) {
  let n = 0;
  const empty = {};
  for (const o of instancers) {
    if (!(o.count > 0)) { const k = (o.name || o.parent?.name || '?').replace(/[0-9]+/g, '#'); empty[k] = (empty[k] || 0) + 1; continue; }
    const mats = [].concat(o.material);
    const key = o.geometry.uuid + ':' + mats.map((m) => m.uuid).join(',');
    let id = protoIds.get(key);
    if (!id) {
      id = 'im_' + ((o.name || o.parent?.name || 'inst').replace(/[^\w]+/g, '_').slice(0, 40)) + '_' + protoIds.size;
      protoIds.set(key, id);
      const g = o.geometry;
      const ranges = Array.isArray(o.material) && g.groups.length ? g.groups : [{ start: 0, count: Infinity, materialIndex: 0 }];
      const parts = ranges.map((rg, k) => {
        let geo = g;
        if (ranges.length > 1) { geo = g.clone(); geo.setIndex(Array.from(cornerList(g, rg.start, rg.count))); geo.clearGroups(); }
        return { name: 'part' + k, geo, mat: mats[rg.materialIndex || 0] || mats[0] };
      });
      await writeProto(id, parts, { kind: 'instanced', source: o.name || '', sourceParent: o.parent?.name || '' });
    }
    o.updateWorldMatrix(true, false);
    const im = new G.THREE.Matrix4(), wm = new G.THREE.Matrix4(), c = new G.THREE.Color();
    for (let i = 0; i < o.count; i++) {
      o.getMatrixAt(i, im);
      wm.multiplyMatrices(o.matrixWorld, im);
      const e = wm.elements;
      if (Math.abs(e[0]) + Math.abs(e[5]) + Math.abs(e[10]) < 1e-6) continue; // hidden instance (zero scale)
      const ci = cIdx(e[12]), cj = cIdx(e[14]);
      if (filter && !filter(ci, cj)) continue;
      const rec = rows12(e);
      if (o.instanceColor) { o.getColorAt(i, c); rec.push(c.r, c.g, c.b, 1); } else rec.push(1, 1, 1, 1);
      rec.push(0, 0, 0, 0);
      instPush(cKey(ci, cj), id, 'inst', 20, rec, o.name);
      n++;
    }
  }
  SUM.instancedEmpty = empty;
  return n;
}
async function exportInstances(prefix, prev) {
  const rows = [];
  let up = 0, skipped = 0, bytes = 0, total = 0;
  for (const [key, blocks] of [...instChunks].sort()) {
    const [i, j] = key.split('_').map(Number);
    let floats = 0;
    const list = [...blocks.values()].sort((a, b) => (a.proto < b.proto ? -1 : a.proto > b.proto ? 1 : 0));
    for (const b of list) floats += b.list.length * b.stride;
    const buf = new Float32Array(floats);
    let o = 0;
    const idx = [];
    for (const b of list) {
      idx.push({ proto: b.proto, kind: b.kind, stride: b.stride, offset: o * 4, count: b.list.length });
      for (const r of b.list) { buf.set(r, o); o += b.stride; }
      total += b.list.length;
    }
    const hs = hex8(fnvStr(fnvArr(2166136261, buf), JSON.stringify(idx) + ':v' + FORMAT));
    const file = key + '.bin';
    let size = null;
    if (prev[key]?.h === hs) { skipped++; size = prev[key].b; }
    else { size = await put(prefix + 'instances/' + file, buf.buffer); bytes += size; up++; }
    rows.push({ key, i, j, file, hash: hs, count: idx.reduce((a, b) => a + b.count, 0), blocks: idx, bytes: size });
  }
  instChunks.clear();
  return { rows, up, skipped, bytes, total };
}

// =====================================================================================================================
// parts: static-looking objects a system still drives (room shells: indoor cutaway; animated: mill sails, boats, the
// swing). parts/<id>.glb in the object's own frame + parts.json with the world transform.
// =====================================================================================================================
const partRows = [];
async function exportParts(prefix, filter) {
  const rows = [];
  let bytes = 0;
  const inv = new G.THREE.Matrix4(), rel = new G.THREE.Matrix4();
  for (const [cat, o] of partSrc) {
    o.updateWorldMatrix(true, true);
    const e = o.matrixWorld.elements;
    const bb = new G.THREE.Box3().setFromObject(o);
    if (bb.isEmpty()) continue;
    const cx = (bb.min.x + bb.max.x) / 2, cz = (bb.min.z + bb.max.z) / 2, ci = cIdx(cx), cj = cIdx(cz);
    if (filter && !filter(ci, cj)) continue;
    inv.copy(o.matrixWorld).invert();
    const byMat = new Map();
    o.traverse((c) => {
      if (!c.isMesh || c.isInstancedMesh || c.isSkinnedMesh || !c.geometry?.attributes?.position) return;
      for (let a = c; a && a !== o; a = a.parent) if (!a.visible) return;
      c.updateWorldMatrix(true, false);
      const M = new G.THREE.Matrix4().multiplyMatrices(inv, c.matrixWorld);
      const mats = [].concat(c.material), g = c.geometry;
      const ranges = Array.isArray(c.material) && g.groups.length ? g.groups : [{ start: 0, count: Infinity, materialIndex: 0 }];
      for (const rg of ranges) {
        const mat = mats[rg.materialIndex || 0] || mats[0];
        if (!mat) continue;
        const mid = matId(mat);
        let l = byMat.get(mid); if (!l) byMat.set(mid, (l = [])); l.push({ g, M, tris: cornerList(g, rg.start, rg.count) });
      }
    });
    if (!byMat.size) continue;
    const id = cat + '_' + (o.name && o.name !== 'baked' ? o.name.replace(/[^\w]+/g, '_') + '_' : '') + (o.parent?.name ? o.parent.name.replace(/[^\w]+/g, '_') + '_' : '') + partRows.length;
    const grp = new THREE.Group(); grp.name = id;
    let tris = 0;
    for (const [mid, recs] of byMat) {
      const row = matRows[mid];
      const acc = new Acc(!!row.vertexColors, recs.some((r) => r.g.attributes.uv) && (row.map != null || !!row.shader));
      for (const r of recs) acc.add(r.g, r.M, r.tris, 0, 0);
      if (!acc.ni) continue;
      const mesh = new THREE.Mesh(acc.build(), glbMat(mid, acc.color)); mesh.name = 'wm' + mid; grp.add(mesh);
      tris += acc.ni / 3;
    }
    const file = prefix + 'parts/' + id + '.glb';
    bytes += await put(file, await toGLB(grp));
    for (const m of grp.children) m.geometry.dispose();
    let root = o; while (root.parent && root.parent !== G.scene) root = root.parent;
    const row = { id, cat, name: o.name || '', place: root.name || '', key: cKey(ci, cj), file: file.replace(prefix, ''), transform: basis12(e).map(r3), tris,
      box: [bb.min.toArray().map(r3), bb.max.toArray().map(r3)], tick: !!o.userData?.tick, dynamic: !!o.userData?.dynamic };
    partRows.push(row); rows.push(row);
  }
  return { rows, bytes };
}

// =====================================================================================================================
// colliders: colliders/<i>_<j>.json (G.world.colliders + platforms, finite spans like the web's physics mirror)
// =====================================================================================================================
const tagIds = new Map(), tagRows = [];
const tagOf = (t) => { const k = String(t ?? ''); if (!tagIds.has(k)) { tagIds.set(k, tagRows.length); tagRows.push(k); } return tagIds.get(k); };
const sense = G.physics?.rotSense ?? -1;
function span(e, plat) {
  if (plat) return [e.top - (e.thick > 0.05 ? e.thick : 1.2), e.top];
  let y0 = e.y0, y1 = e.y1;
  const lo = !(y0 > -1e5), hi = !(y1 < 1e5);
  if (lo || hi) {
    const r = e.box ? Math.max(e.hw, e.hd) : e.r;
    let a = W.heightAt(e.x, e.z), b = a;
    for (const [dx, dz] of [[r, 0], [-r, 0], [0, r], [0, -r]]) { const h = W.heightAt(e.x + dx, e.z + dz); if (h < a) a = h; if (h > b) b = h; }
    if (lo) y0 = (hi ? a : Math.min(a, y1 - 0.5)) - 2;
    if (hi) y1 = Math.max(b, y0) + 30;
  }
  if (!(y1 > y0 + 0.04)) y1 = y0 + 0.04;
  return [y0, y1];
}
async function exportColliders(prefix, filter, prev) {
  const per = new Map();
  const get = (k) => { let c = per.get(k); if (!c) per.set(k, (c = { boxes: [], cyls: [], plats: [] })); return c; };
  let n = 0;
  for (const [arr, plat] of [[W.colliders, false], [W.platforms, true]]) {
    for (const e of arr) {
      if (!e || e.dead || e.tag === 'physics-probe' || !Number.isFinite(e.x) || !Number.isFinite(e.z)) continue;
      const i = cIdx(e.x), j = cIdx(e.z);
      if (filter && !filter(i, j)) continue;
      const [y0, y1] = span(e, plat);
      const c = get(cKey(i, j)), tg = tagOf(e.tag), yaw = r3((e.rot || 0) * sense);
      if (e.box) { if (!(e.hw > 0 && e.hd > 0)) continue; (plat ? c.plats : c.boxes).push([r3(e.x), r3(y0), r3(y1), r3(e.z), r3(e.hw), r3(e.hd), yaw, tg, e.climb === false ? 0 : 1]); }
      else { if (!(e.r > 0)) continue; (plat ? c.plats : c.cyls).push(plat ? [r3(e.x), r3(y0), r3(y1), r3(e.z), r3(e.r), -1, 0, tg, 1] : [r3(e.x), r3(y0), r3(y1), r3(e.z), r3(e.r), tg, e.climb === false ? 0 : 1]); }
      n++;
    }
  }
  const rows = [];
  let up = 0, skipped = 0, bytes = 0;
  for (const [key, c] of [...per].sort()) {
    const [i, j] = key.split('_').map(Number);
    const s = JSON.stringify(c);
    const hs = hex8(fnvStr(2166136261, s + ':v' + FORMAT));
    const file = key + '.json';
    let size = null;
    if (prev[key]?.h === hs) { skipped++; size = prev[key].b; }
    else { size = await put(prefix + 'colliders/' + file, s); bytes += size; up++; }
    rows.push({ key, i, j, file, hash: hs, boxes: c.boxes.length, cyls: c.cyls.length, plats: c.plats.length, bytes: size });
  }
  return { rows, up, skipped, bytes, n };
}
const COLLIDER_FORMAT = {
  boxes: '[x, y0, y1, z, halfWidth(x), halfDepth(z), yaw(rad, Godot/three sense: Basis(UP, yaw)), tag, climbable]',
  cyls: '[x, y0, y1, z, r, tag, climbable]',
  plats: 'walkable slabs, box: [x, y0, y1, z, hw, hd, yaw, tag, 1]; disc: [x, y0, y1, z, r, -1, 0, tag, 1] (y1 = walkable top)',
};

// =====================================================================================================================
// terrain: terrain/height_f32.bin (2 m corner grid), the web's data / noise / woodland textures, accuracy check
// =====================================================================================================================
const STEP = 2, NT = Math.round((HALF * 2) / STEP) + 1;
function sampleHeights(x0, z0, nx, nz) {
  const a = new Float32Array(nx * nz);
  for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) a[j * nx + i] = W.heightAt(x0 + i * STEP, z0 + j * STEP);
  return a;
}
function bilin(H, nx, x0, z0, x, z) {
  const u = (x - x0) / STEP, v = (z - z0) / STEP;
  const i = Math.max(0, Math.min(nx - 2, Math.floor(u))), j = Math.max(0, Math.min(nx - 2, Math.floor(v)));
  const fu = u - i, fv = v - j, k = j * nx + i;
  return (1 - fv) * ((1 - fu) * H[k] + fu * H[k + 1]) + fv * ((1 - fu) * H[k + nx] + fu * H[k + nx + 1]);
}
let HEIGHTS = null;
async function exportTerrain() {
  const t0 = tick();
  const H = (HEIGHTS = sampleHeights(-HALF, -HALF, NT, NT));
  let mn = 1e9, mx = -1e9;
  for (let k = 0; k < H.length; k++) { if (H[k] < mn) mn = H[k]; if (H[k] > mx) mx = H[k]; }
  SUM.ms.terrainSample = Math.round(tick() - t0);
  const size = await put('terrain/height_f32.bin', H.buffer);
  // accuracy of the 2 m grid against the analytic heightAt (random land points, deterministic)
  let seed = 12345;
  const rnd = () => ((seed = (Math.imul(seed, 1103515245) + 12345) >>> 0) / 4294967296);
  const errs = [];
  const samples = [];
  for (let k = 0; errs.length < 4000 && k < 40000; k++) {
    const x = -2450 + rnd() * 4900, z = -1600 + rnd() * 3200;
    const h = W.heightAt(x, z);
    if (h < 0.5) continue;
    errs.push(Math.abs(bilin(H, NT, -HALF, -HALF, x, z) - h));
    if (samples.length < 300) samples.push([r3(x), r3(z), r3(h)]);
  }
  errs.sort((a, b) => a - b);
  const acc = { n: errs.length, mean: r3(errs.reduce((a, b) => a + b, 0) / errs.length), p50: r3(errs[errs.length >> 1]), p95: r3(errs[(errs.length * 0.95) | 0]), p99: r3(errs[(errs.length * 0.99) | 0]), max: r3(errs[errs.length - 1]) };
  // named spots for the tests (anchor ground heights)
  const spots = {};
  for (const id of Object.keys(W.ANCHORS)) { const a = W.ANCHORS[id]; spots[id] = [a.x, a.z, r3(W.heightAt(a.x, a.z))]; }
  await putJSON('terrain/samples.json', { note: 'web heightAt at random land points [x, z, h] and at every anchor; for tests/test_world.gd', points: samples, anchors: spots });
  // the web's own textures that drive the terrain colour
  const out = { half: HALF, step: STEP, n: NT, file: 'terrain/height_f32.bin', format: 'float32 little-endian, row-major: row j is z = -half + j*step, column i is x = -half + i*step',
    min: r3(mn), max: r3(mx), bytes: size, accuracy: acc, seaLevel: W.seaLevel };
  const dt = G.terrain?.dataTexture?.image;
  if (dt?.data) {
    await put('terrain/data_rgba16f.bin', dt.data.buffer.slice(dt.data.byteOffset, dt.data.byteOffset + dt.data.byteLength));
    out.data = { file: 'terrain/data_rgba16f.bin', n: dt.width, cell: (HALF * 2) / dt.width, origin: 'texel centres at -half + (i + 0.5) * cell',
      format: 'half float RGBA, row-major (row = z)', channels: ['ground height (m)', 'footpath distance (m, cap 30)', 'river distance (m, cap 120)', 'wall shade 0..1'] };
  }
  const nt = G.terrain?.noiseTexture?.image;
  if (nt?.data) { await put('terrain/noise_rgba8.bin', nt.data.buffer.slice(0)); out.noise = { file: 'terrain/noise_rgba8.bin', n: nt.width, format: 'RGBA8 tileable: R/G/B fbm at three base periods, A ridged vein noise' }; }
  const sc = G.terrain?.uniforms?.trScorch?.value?.image;
  if (sc?.data && sc.data.length === sc.width * sc.height * 4) {
    const a = new Uint8Array(sc.width * sc.height);
    for (let k = 0; k < a.length; k++) a[k] = sc.data[k * 4 + 3];
    await put('terrain/woodland_r8.bin', a.buffer);
    out.woodland = { file: 'terrain/woodland_r8.bin', n: sc.width, format: 'R8, forest floor under established crowns (web scorch texture alpha), same grid as data' };
  }
  const cache = performance.getEntriesByType('resource').map((e) => e.name).find((n) => n.includes('_terrain_cache/'));
  if (cache) {
    const f = cache.split('/').pop().split('?')[0];
    const r = await fetch(R + '/copy-cache?f=' + encodeURIComponent(f), { method: 'POST', body: '' });
    if (r.ok) out.webCache = { file: 'terrain/web_terrain_cache.gz', source: f, format: 'gzip of half-float RGBA ' + (dt?.width || 2560) + '² (data texture without the wall shade)' };
  }
  out.regions = { note: 'G.world.regionAt / majorAt / veilAt are analytic in the web; regions.json has the named places (POI)' };
  SUM.ms.terrain = Math.round(tick() - t0);
  SUM.terrain = { n: NT, min: out.min, max: out.max, accuracy: acc };
  return out;
}

// =====================================================================================================================
// water, anchors, placements
// =====================================================================================================================
function waterInfo() {
  const pools = [];
  G.landforms?.root?.traverse((o) => {
    if (!o.isMesh || o.name !== 'setpiece_pool') return;
    o.updateWorldMatrix(true, false);
    const bb = new G.THREE.Box3().setFromObject(o);
    pools.push({ landmark: o.parent?.name || '', x: r3((bb.min.x + bb.max.x) / 2), z: r3((bb.min.z + bb.max.z) / 2), r: r3((bb.max.x - bb.min.x) / 2), level: r3((bb.min.y + bb.max.y) / 2) });
  });
  const TL = W.trialLake;
  return {
    seaLevel: W.seaLevel,
    rule: 'Every point whose ground (terrain height) is below seaLevel is water: the sea, 镜湖 (lake), the rivers, 雾见泉 (spring), 月池 (moat), and the flooded trial lake in its state. One flat surface at seaLevel covers them all (web water.js).',
    kinds: 'web water.kindAt: land if h >= 0; craterLake inside the flooded trial lake; river if riverDist < 24; else openWater',
    rivers: W.RIVERS, moat: W.MOAT, lake: W.POI.lake, lakeisle: W.POI.lakeisle, spring: W.POI.spring,
    pools, poolNote: 'rock-held pools above sea level: flat discs at `level` (landforms/pools.js poolOf); the disc mesh is part of the static chunk',
    trialLake: { ...TL, islands: TL.islands, note: 'flooded state only (flag majo_trial_lake, set at the start of episode two): heights in the survey rect come from flooded/height_patch_f32.bin; water at seaLevel' },
    left: { destructionPonds: 'crater ponds (web destruction-ponds.js) are made at run time by spells' },
  };
}
function anchorInfo() {
  const anchors = {};
  const v = new G.THREE.Vector3();
  for (const id of Object.keys(W.ANCHORS)) { const a = W.ANCHORS[id]; W.anchor(id, v); anchors[id] = { x: a.x, y: r3(v.y), z: a.z, face: a.face || 0, floor: a.floor || 'ground' }; }
  const places = {};
  for (const id in S.places) {
    const g = S.places[id].group;
    if (!g) continue;
    const bb = new G.THREE.Box3().setFromObject(g);
    if (bb.isEmpty()) continue;
    places[id] = { centre: bb.getCenter(new G.THREE.Vector3()).toArray().map(r3), size: bb.getSize(new G.THREE.Vector3()).toArray().map(r3), blocks: S.places[id].blocks?.length || 0 };
  }
  return {
    note: 'Anchors: JOURNEY_ANCHORS and the world anchors, y = G.world.anchor(id) (topmost surface for roof anchors). Places: bounds of every structures place.',
    world: W.WORLD, anchors, poi: W.POI, roads: W.ROADS, rivers: W.RIVERS, bridges: W.BRIDGES, stoneLanterns: W.STONE_LANTERNS, greatLanterns: W.GREAT_LANTERNS,
    skyIsles: W.SKY_ISLES, mountain: W.MOUNTAIN, moat: W.MOAT, veil: W.VEIL, sunDir: W.SUN_DIR, places,
    bouncePads: (G.flora?.bouncePads || []).map((p) => [r3(p.pos.x), r3(p.pos.y), r3(p.pos.z), r3(p.radius), r3(p.power)]),
  };
}

// =====================================================================================================================
// run
// =====================================================================================================================
// no timestamps here: world.json depends on the web commit and the bake tools only (bake-summary.json keeps the run's times)
const index = { version: FORMAT, web: { version: G.version, commit: CFG.webCommit || null, quality: G.quality?.name }, grid: { chunk: CH, half: HALF, n: NC, key: 'i_j, i = floor((x + half) / chunk), j = floor((z + half) / chunk); chunk centre = -half + (i + 0.5) * chunk' } };
if (want('terrain')) { index.terrain = await exportTerrain(); log(`terrain: ${NT}² heights, grid error p95 ${SUM.terrain.accuracy.p95} m, max ${SUM.terrain.accuracy.max} m`); }
if (want('static')) {
  const r = await exportStatics('', null, CFG.prev.static);
  await putJSON('chunks.json', { note: 'static world chunks (GLB, materials named wm<id>, dense buildings split into street blocks; positions relative to the chunk centre, the root node carries the centre)', chunks: r.rows });
  SUM.static = { chunks: r.rows.length, written: r.up, cached: r.skipped, mb: +(r.bytes / 1048576).toFixed(1), tris: r.tris, meshes: statics.length };
  log(`static: ${r.rows.length} chunks, ${r.tris} tris, ${r.up} written (${SUM.static.mb} MB), ${r.skipped} cached`);
  const rp = await exportParts('', null);
  await putJSON('parts.json', { note: 'objects a system still drives, drawn by systems/world until it exists: shell = journey-rooms walls / roofs (indoor cutaway, hidden beyond 480 m from the player); animated = parts with a tick (mill sails, boats, the swing). transform = basis (9) + origin (3) of the part frame; key = chunk.', parts: rp.rows });
  SUM.parts = { n: rp.rows.length, mb: +(rp.bytes / 1048576).toFixed(1), cats: rp.rows.reduce((a, r) => ((a[r.cat] = (a[r.cat] || 0) + 1), a), {}) };
}
if (want('instances')) {
  const t0 = tick();
  const nf = await collectFlora(null), ni = await collectInstancers(null);
  const r = await exportInstances('', CFG.prev.instances);
  await putJSON('instances.json', { note: 'instances per chunk: Float32 records in the Godot MultiMesh buffer layout (TRANSFORM_3D + colors + custom data), stride 20: transform 3x4 by rows (12), colour (4), custom (4). flora: colour = tint c0 (linear rgb) + glow hue, custom = land multiplier c1 (rgb) + glow strength (-1 = charred). inst: colour = instance colour, custom = 0. Each block is one proto (protos.json); offset in bytes.', chunks: r.rows });
  SUM.instances = { flora: nf, instanced: ni, chunks: r.rows.length, written: r.up, cached: r.skipped, mb: +(r.bytes / 1048576).toFixed(1), protos: protoRows.length };
  SUM.ms.instances = Math.round(tick() - t0);
  log(`instances: ${nf} flora + ${ni} other in ${r.rows.length} chunks, ${protoRows.length} protos`);
}
if (want('colliders')) {
  const r = await exportColliders('', null, CFG.prev.colliders);
  await putJSON('colliders.json', { note: 'static colliders per chunk (G.world.colliders + platforms)', format: COLLIDER_FORMAT, tags: tagRows, chunks: r.rows });
  SUM.colliders = { n: r.n, chunks: r.rows.length, written: r.up, cached: r.skipped, mb: +(r.bytes / 1048576).toFixed(1) };
  log(`colliders: ${r.n} in ${r.rows.length} chunks`);
}
if (want('water')) await putJSON('water.json', waterInfo());
if (want('anchors')) {
  await putJSON('anchors.json', anchorInfo());
  for (const c of G.combat?.encounters?.camps || []) placements.push({ cat: 'foe_camp', name: c.id || '', pos: [r3(c.x), r3(W.heightAt(c.x, c.z)), r3(c.z)], data: jsonish(Object.fromEntries(Object.entries(c).filter(([k, v]) => plain(v) || Array.isArray(v)))) });
  for (const c of G.combat?.encounters?.elites || []) placements.push({ cat: 'foe_elite', name: c.id || '', pos: [r3(c.x), r3(W.heightAt(c.x, c.z)), r3(c.z)], data: jsonish(Object.fromEntries(Object.entries(c).filter(([k, v]) => plain(v) || Array.isArray(v)))) });
  await putJSON('placements.json', { note: 'objects left for later systems (not in the static chunks), with their world placement at bake time', items: placements });
}
// ---- episode state: the flooded trial lake (flag majo_trial_lake, start of episode two) ----
if (want('flooded') && W.setTrialLake) {
  const TL = W.trialLake;
  const x0 = Math.floor((TL.x0 - 8 + HALF) / STEP), x1 = Math.ceil((TL.x1 + 8 + HALF) / STEP), z0 = Math.floor((TL.z0 - 8 + HALF) / STEP), z1 = Math.ceil((TL.z1 + 8 + HALF) / STEP);
  const before = { cols: W.colliders.length };
  W.setTrialLake(true);
  await settle(4000);
  const nx = x1 - x0 + 1, nz = z1 - z0 + 1;
  const P = sampleHeights(-HALF + x0 * STEP, -HALF + z0 * STEP, nx, nz);
  let changed = 0;
  if (HEIGHTS) for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) if (Math.abs(P[j * nx + i] - HEIGHTS[(z0 + j) * NT + x0 + i]) > 0.01) changed++;
  await put('flooded/height_patch_f32.bin', P.buffer);
  const ci0 = cIdx(TL.x0 - 8), ci1 = cIdx(TL.x1 + 8), cj0 = cIdx(TL.z0 - 8), cj1 = cIdx(TL.z1 + 8);
  const inRect = (i, j) => i >= ci0 && i <= ci1 && j >= cj0 && j <= cj1;
  // re-classify: the trial basin and flora may have changed
  statics.length = 0; instancers.length = 0;
  partSrc.length = 0;
  for (const o of G.scene.children) { if (rootCat(o) || farSet.has(o) || /_far$|_shadowProxy$/.test(o.name || '')) continue; if (o.name === 'baked') { partSrc.push(['shell', o]); continue; } walk(o); }
  const rs = await exportStatics('flooded/', inRect, CFG.prev.floodedStatic);
  const rp = await exportParts('flooded/', inRect);
  const nf = await collectFlora(inRect), ni = await collectInstancers(inRect);
  const ri = await exportInstances('flooded/', {});
  const rc = await exportColliders('flooded/', inRect, {});
  const flooded = {
    note: 'episode state: flooded trial lake. Chunks listed here REPLACE the base chunks of the same key while the flag majo_trial_lake is set.',
    flag: 'majo_trial_lake', rect: [TL.x0, TL.z0, TL.x1, TL.z1], chunkRange: [ci0, cj0, ci1, cj1],
    heightPatch: { file: 'flooded/height_patch_f32.bin', i0: x0, j0: z0, nx, nz, origin: [-HALF + x0 * STEP, -HALF + z0 * STEP], step: STEP, changedSamples: changed },
    chunks: rs.rows, instances: ri.rows, colliders: rc.rows, colliderTags: tagRows, parts: rp.rows,
  };
  await putJSON('flooded/flooded.json', flooded);
  await putJSON('flooded/chunks.json', { chunks: rs.rows });
  W.setTrialLake(false);
  SUM.flooded = { changedSamples: changed, chunks: rs.rows.length, instances: nf + ni, colliders: rc.n, collidersBefore: before.cols };
  log(`flooded: ${changed} height samples changed, ${rs.rows.length} chunks re-exported`);
}
// ---- shared tables (written last: everything above registered its materials / textures / protos) ----
if (texJobs.length) {
  let wrote = 0;
  for (const [id, t] of texJobs) {
    try { const r = texRGBA(t); if (r) { await putRGBA(texRows[id].file, r.w, r.h, r.px); wrote++; } else texRows[id].file = null; }
    catch (e) { texRows[id].file = null; warn('texture ' + id + ': ' + e.message); }
  }
  SUM.textures = { n: texRows.length, written: wrote };
}
await putJSON('materials.json', { note: 'every web material used by the baked meshes; GLB surfaces are named wm<id>. Colours: sRGB hex + linear floats. toon = MeshToonMaterial with the shared 4-step ramp (gradient).', materials: matRows, textures: texRows });
if (protoRows.length) await putJSON('protos.json', { note: 'instance prototypes: flora species (near model parts; *_detail = close-up parts) and static InstancedMesh prototypes', protos: protoRows });
SUM.leftForSystems = Object.fromEntries([...leftRows].map(([k, v]) => [k, { objects: v.objects, meshes: v.meshes, tris: v.tris, names: Object.fromEntries(Object.entries(v.names).sort((a, b) => b[1] - a[1]).slice(0, 12)) }]));
SUM.materials = matRows.length;
index.files = { parts: 'parts.json', chunks: 'chunks.json', instances: 'instances.json', protos: 'protos.json', colliders: 'colliders.json', materials: 'materials.json', water: 'water.json', anchors: 'anchors.json', placements: 'placements.json', flooded: 'flooded/flooded.json', summary: 'bake-summary.json' };
SUM.canvas = window.__bakeCanvas && window.__bakeCanvas.stats ? window.__bakeCanvas.stats() : null;
SUM.finished = new Date().toISOString();
// world.json carries the terrain block: a partial run without terrain keeps the previous one
if (want('terrain')) await putJSON('world.json', index);
await putJSON('bake-summary.json', SUM);
G.renderer.render = realRender;
await fetch(R + '/done', { method: 'POST', body: JSON.stringify(SUM) });
return { ok: true, static: SUM.static, instances: SUM.instances, colliders: SUM.colliders, warnings: SUM.warnings.length };
