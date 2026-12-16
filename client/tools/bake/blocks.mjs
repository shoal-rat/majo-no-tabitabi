// A single wall or roof batch can span hundreds of metres. Keep paired
// triangles together (the window and door extractors use quad edges).
// The chunk is still the I/O unit. Only the renderer sees more than one
// mesh of a material. Change LAYOUT if the packed result changes.
export const LAYOUT = 1;

export function streetBatch(row, indices) {
  return indices >= 3 * 18000 && row.name === '+vc' && row.vertexColors && !row.transparent &&
    !row.alphaTest && ['wood', 'stone', 'tile', 'paint', 'metal'].includes(row.userData?.surface);
}

export function blocks(THREE, full) {
  const p = full.attributes.position.array, ix = full.index.array;
  const x = [], z = [];
  for (let i = 0; i < ix.length; i += 6) {
    let sx = 0, sz = 0;
    const count = Math.min(6, ix.length - i);
    for (let k = 0; k < count; k++) {
      sx += p[3 * ix[i+k]];
      sz += p[3 * ix[i+k] + 2];
    }
    x.push(sx / count);
    z.push(sz / count);
  }
  const meshes = [];
  function divide(pairs) {
    if (pairs.length > 14800) {
      let x0 = Infinity, x1 = -Infinity, z0 = Infinity, z1 = -Infinity;
      for (const j of pairs) {
        x0 = Math.min(x0, x[j]); x1 = Math.max(x1, x[j]);
        z0 = Math.min(z0, z[j]); z1 = Math.max(z1, z[j]);
      }
      const wide = x1 - x0 >= z1 - z0;
      if (Math.max(x1 - x0, z1 - z0) > 55) {
        const values = wide ? x : z, mid = wide ? (x0+x1)/2 : (z0+z1)/2;
        const a = [], b = [];
        for (const j of pairs) (values[j] < mid ? a : b).push(j);
        // A spire or a stray piece at the tile boundary does not need a draw.
        if (Math.min(a.length, b.length) >= 2800) {
          divide(a); divide(b);
          return;
        }
      }
    }
    meshes.push(compact(THREE, full, pairs));
  }
  divide(Array.from(x.keys()));
  return meshes;
}

// Share only byte-identical corners. Normals, colours and UV seams are
// significant. Hash over whole words, with collision checks on every stream.
function compact(THREE, full, pairs) {
  const ix = full.index.array;
  const size = pairs.length * 6;
  const mask = (1 << Math.ceil(Math.log2(2 * size))) - 1;
  const slots = new Uint32Array(mask + 1), keep = new Uint32Array(size);
  const indices = new Uint32Array(size);
  const attrs = Object.entries(full.attributes);
  const streams = attrs.map(([, a]) => {
    const n = a.itemSize * a.array.BYTES_PER_ELEMENT / 4;
    if (!Number.isInteger(n)) throw Error('Unaligned building attribute');
    return { data: new Uint32Array(a.array.buffer, a.array.byteOffset, a.count*n), n };
  });
  function equal(i, j) {
    for (const {data, n} of streams)
      for (let d = 0; d < n; d++) if (data[i*n+d] !== data[j*n+d]) return false;
    return true;
  }
  let vertices = 0, count = 0;
  for (const j of pairs) {
    const end = Math.min(j*6+6, ix.length);
    for (let k = j*6; k < end; k++) {
      const i = ix[k];
      let h = 2166136261;
      for (const {data, n} of streams)
        for (let d = 0; d < n; d++) h = Math.imul(h ^ data[i*n+d], 16777619);
      let key = (h ^ (h >>> 16)) & mask;
      while (slots[key] && !equal(i, keep[slots[key]-1])) key = (key + 1) & mask;
      if (!slots[key]) {
        keep[vertices] = i;
        slots[key] = ++vertices;
      }
      indices[count++] = slots[key] - 1;
    }
  }
  const out = new THREE.BufferGeometry();
  for (const [name, a] of attrs) {
    const n = a.itemSize, values = new a.array.constructor(vertices * n);
    for (let v = 0; v < vertices; v++)
      for (let d = 0; d < n; d++) values[n*v+d] = a.array[n*keep[v]+d];
    out.setAttribute(name, new THREE.BufferAttribute(values, n, a.normalized));
  }
  const used = indices.subarray(0, count);
  out.setIndex(new THREE.BufferAttribute(vertices < 65535 ? new Uint16Array(used) : used, 1));
  return out;
}
