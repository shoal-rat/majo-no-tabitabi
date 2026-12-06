// Regenerate the look textures from the web edition's own generators (exact same bytes):
//   node tools/look/gen-noise.mjs [path to the web repo, default ../majo-no-tabitabi-public]
// render/tex/noise4.png   256x256 RGBA: four tileable gradient-noise octaves (web src/render/noise.js)
// render/tex/cloud3d.png  48x2304 L8: the 48^3 Worley billow volume (web src/render/cloudVolume.js), 48 slices stacked
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(process.argv[2] || resolve(here, '../../../majo-no-tabitabi-public'));
const out = resolve(here, '../../render/tex');
const { noiseTexture } = await import(pathToFileURL(resolve(web, 'src/render/noise.js')));
const { cloudNoise } = await import(pathToFileURL(resolve(web, 'src/render/cloudVolume.js')));

function png(w, h, channels, data) {
  const type = { 1: 0, 3: 2, 4: 6 }[channels];
  const rows = Buffer.alloc((w * channels + 1) * h);
  for (let y = 0; y < h; y++) {
    rows[y * (w * channels + 1)] = 0;
    Buffer.from(data.buffer, data.byteOffset + y * w * channels, w * channels).copy(rows, y * (w * channels + 1) + 1);
  }
  const chunk = (tag, body) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(body.length);
    const tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
    return Buffer.concat([len, tb, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = type; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

const n2 = noiseTexture();
writeFileSync(resolve(out, 'noise4.png'), png(256, 256, 4, n2.image.data));
const v3 = cloudNoise();
const n = v3.image.width; // 48: slice z occupies rows z*48 .. z*48+47 (x across, y down)
writeFileSync(resolve(out, 'cloud3d.png'), png(n, n * n, 1, v3.image.data));
console.log('wrote', out);
