// Build-time companion to bake_people.gd. The input is a private scratch
// stream. Only indices are returned. Skin, palette, UVs and normals stay
// on the original fitted vertices. The game never ships the optimizer.
import { readFileSync } from 'node:fs';
import { MeshoptSimplifier } from 'three/addons/libs/meshopt_simplifier.module.js';

// Near / walking across the street / skyline. No global pruning: the eyes, shoes,
// head and forearms are separate islands. Even a tiny group gets its own budget.
const budget = {
  FaceMouth: [172, 23, 0], EyeWhite: [376, 49, 0], FaceEyelash: [174, 36, 0], EyeIris: [200, 32, 0],
  Face: [1620, 344, 99], Body: [1810, 446, 140],
  stockings: [1120, 268, 86], leather: [528, 155, 47], sole: [232, 80, 30],
  // near by the combed cut (actors/groom.gd crowd), farther off the model's own closed shell
  combed: [2540, 0, 0], combedShade: [1000, 0, 0], hair: [0, 550, 197], hairShade: [0, 112, 24], hairGlint: [0, 0, 0],
  coat: [1390, 439, 156], lining: [429, 110, 37], skirt: [609, 196, 68], blouse: [685, 229, 78],
  accent: [303, 59, 0], sash: [408, 94, 28], edge: [626, 152, 32], collar: [431, 96, 20],
  metal: [150, 0, 0], gem: [91, 0, 0], starDust: [72, 0, 0], wool: [392, 132, 44],
  hat: [843, 275, 102], hatEdge: [282, 64, 0], hatUnder: [252, 70, 22], hatRibbon: [537, 156, 0],
};

// Include three actual skinning poses in the error metric. A sleeve
// that looks smooth in bind pose still has to bend at the elbow.
function poseSamples(pos, nrm, bi, bw, rows, nb, frames) {
  const attr = new Float32Array(pos.length * 4);
  for (let v = 0; v < pos.length / 3; v++) {
    const x = pos[v*3], y = pos[v*3+1], z = pos[v*3+2];
    for (let d = 0; d < 3; d++) attr[v*12+d] = nrm[v*3+d];
    for (let j = 0; j < 4; j++) {
      const weight = bw[v*4+j];
      if (weight <= 0) continue;
      for (let f = 0; f < 3; f++) {
        const base = (frames[f] * nb + bi[v*4+j]) * 12;
        for (let d = 0; d < 3; d++) {
          const k = base + 4*d;
          attr[v*12+3+3*f+d] += weight * (rows[k]*x + rows[k+1]*y + rows[k+2]*z + rows[k+3]);
        }
      }
    }
  }
  return attr;
}

function allowance(name, level, role, count) {
  const kind = name.split('_').at(-1);
  let n = budget[kind]?.[level];
  if (n === undefined) throw Error('Unmeasured surface ' + name);
  // Without a hat and cloak the silhouette is carried by blouses, hair and shoes.
  if (role >= 3 && ['skirt', 'leather', 'blouse', 'sash', 'coat', 'hair', 'combed'].includes(kind)) {
    n *= level === 0 ? 1.65 : 1.44;
  }
  if (role === 0 && kind === 'Body') n *= 1.1;
  // Keep the seam connected on the skyline as well.
  if ((role === 1 || role === 2) && level === 2 && kind === 'lining') n = 86;
  // Reserve room for the inner face of the short moving hem.
  if (role === 0 && level === 0) n -= ({combed: 176, combedShade: 73, hatRibbon: 88}[kind] || 0);
  return Math.min(Math.round(n), count);
}

// A single triangle from shoulder to hem cuts the fingers when the hips
// sway. Keep the sideways arc in the two long coats at street distance.
function sideSeams(pos, vertices) {
  const anchors = new Uint8Array(pos.length / 3);
  for (const side of [-1, 1]) {
    for (const z of [-0.093, -0.057, -0.012, 0.045, 0.081]) {
      let best = -1, error = 0.003;
      for (const v of vertices) {
        if (pos[v*3] * side < 0.145) continue;
        const e = (pos[v*3+1]-0.79)**2 + (pos[v*3+2]-z)**2;
        if (e < error) { best = v; error = e; }
      }
      if (best >= 0) anchors[best] = 1;
    }
  }
  return anchors;
}

function reduce(pos, attr, groups, meta, level) {
  const normal = [0.0015, 0.002, 0.004][level];
  const pose = [0.16, 0.16, 0.13][level];
  const weights = [normal, normal, normal, ...Array(9).fill(pose)];
  const result = [];
  for (const [id, vertices] of groups.entries()) {
    const name = meta.names[id];
    const goal = allowance(name, level, meta.role, vertices.length / 3);
    if (!goal) continue;
    const lock = level > 0 && [1, 2].includes(meta.role) && /_(lining|coat)$/.test(name)
      ? sideSeams(pos, vertices) : null;
    const [indices] = MeshoptSimplifier.simplifyWithAttributes(
      Uint32Array.from(vertices), pos, 3, attr, 12, weights, lock, 3 * goal, 1,
      ['Sparse', 'Permissive', 'RegularizeLight']
    );
    if (indices.length === 0 || indices.length > 4.5 * goal) {
      throw Error('Invalid reduction of ' + name + ' at level ' + level);
    }
    result.push(Buffer.from(indices.buffer, indices.byteOffset, indices.byteLength));
  }
  return Buffer.concat(result).toString('base64');
}

await MeshoptSimplifier.ready;
const bytes = readFileSync(process.argv[2]);
let cursor = 0;
function read(Type) {
  const size = bytes.readUInt32LE(cursor);
  cursor += 4;
  const part = new Type(bytes.buffer, bytes.byteOffset + cursor, size / Type.BYTES_PER_ELEMENT);
  cursor += size;
  return part;
}

const pos = read(Float32Array);
const nrm = read(Float32Array);
const uv = read(Float32Array);
const bi = read(Float32Array);
const bw = read(Float32Array);
const idx = read(Uint32Array);
const rows = read(Float32Array);
const meta = JSON.parse(bytes.toString('utf8', cursor));
if (rows.length !== meta.bones * 12 * meta.rows || idx.length % 3) throw Error('Invalid pose stream');
const groups = meta.names.map(() => []);
for (let j = 0; j < idx.length; j += 3) {
  const id = uv[2 * idx[j]] >> 4;
  groups[id].push(idx[j], idx[j + 1], idx[j + 2]);
}
const attr = poseSamples(pos, nrm, bi, bw, rows, meta.bones, meta.frames);
const levels = [0, 1, 2].map(level => reduce(pos, attr, groups, meta, level));
process.stdout.write(JSON.stringify(levels));
