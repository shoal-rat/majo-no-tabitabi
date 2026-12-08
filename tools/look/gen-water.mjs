// Regenerate the water's painted wave tile from the web edition's own generator (exact same bytes):
//   node tools/look/gen-water.mjs [path to the web repo, default ../majo-no-tabitabi-public]
// render/tex/water_wave.png  256x256 RGBA, tileable (web src/world/water/maps.js waveTexture): RG = stylised wave
//   normal (xz, 0.5 = flat), B = crest mask, A = caustic web. Linear data: imported with mipmaps, no alpha border fix.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(process.argv[2] || resolve(here, '../../../majo-no-tabitabi-public'));
const out = resolve(here, '../../render/tex');
const { waveTexture } = await import(pathToFileURL(resolve(web, 'src/world/water/maps.js')));

function png(w, h, data) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) Buffer.from(data.buffer, data.byteOffset + y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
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

const t = waveTexture();
writeFileSync(resolve(out, 'water_wave.png'), png(t.image.width, t.image.height, t.image.data));
console.log('wrote', resolve(out, 'water_wave.png'));
