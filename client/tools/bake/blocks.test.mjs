import assert from 'node:assert/strict';
import { test } from 'node:test';
import { pathToFileURL } from 'node:url';
import path from 'node:path';
import { blocks, streetBatch } from './blocks.mjs';

const root = path.resolve(process.env.MAJO_WEB || '..');
const THREE = await import(pathToFileURL(path.join(root, 'node_modules/three/build/three.module.js')).href);

test('only sizable opaque building families', () => {
  const wall = {name: '+vc', vertexColors: true, userData: {surface: 'stone'}};
  assert.equal(streetBatch(wall, 100000), true);
  assert.equal(streetBatch(wall, 99), false);
  assert.equal(streetBatch({...wall, transparent: true}, 100000), false);
  assert.equal(streetBatch({...wall, userData: {surface: 'cloth'}}, 100000), false);
});

test('spatial draws keep quad pairs, winding, odd tail, and exact shading seams', () => {
  const src = new THREE.BufferGeometry(), vertices = [], colors = [], normals = [];
  const group = (base, blue, sign) => {
    for (const x of base) {
      vertices.push(x - Math.floor(x % 4 / 2) * 2, 1, Math.floor(x % 4 / 2));
      colors.push(0, 2, blue, 65535);
      normals.push(0, sign, 0);
    }
  };
  for (let j = 0; j < 16000; j++) {
    const x = j % 2 ? 100 : 0;
    group([x,x+1,x+2,x+2,x+1,x+3], j % 4, j % 8 < 4 ? -1 : 1);
  }
  group([0,1,2], 0, -1);
  src.setAttribute('position', new THREE.Float32BufferAttribute(vertices, 3));
  src.setAttribute('normal', new THREE.Float32BufferAttribute(normals, 3));
  src.setAttribute('color', new THREE.Uint16BufferAttribute(colors, 4, true));
  src.setIndex(Array.from({length: vertices.length / 3}, (_, i) => i));
  const parts = blocks(THREE, src);
  assert.equal(parts.length, 2);
  for (const [k, part] of parts.entries()) {
    assert.equal(part.attributes.position.count, 16);
    assert.equal(part.index.count, 48000 + (k ? 0 : 3));
    assert.equal(part.attributes.color.normalized, true);
    for (let n = 0; n < part.index.count; n++) {
      const old = (2 * Math.floor(n / 6) + k) * 6 + n % 6;
      const v = part.index.array[n];
      for (const key of ['position', 'normal', 'color']) {
        const {itemSize: d, array} = part.attributes[key];
        for (let i = 0; i < d; i++) assert.equal(array[v*d+i], src.attributes[key].array[old*d+i]);
      }
    }
  }
});
