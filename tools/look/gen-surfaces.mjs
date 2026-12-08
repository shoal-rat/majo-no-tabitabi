// Regenerate the surface-detail library from the web edition's own generator (exact same bytes):
//   node tools/look/gen-surfaces.mjs [path to the web repo, default ../majo-no-tabitabi-public]
// render/tex/surfaces.png  256 x 3072 RGBA: the 12 layers of web src/render/surfaces.js surfaceTexture(), stacked top
// to bottom in SURFACES order (paint, wood, plaster, stone, rock, thatch, tile, cloth, paper, metal, earth, bark).
// Per texel: R albedo modulation (0.5 neutral, re-centred), G height, B / A height gradient d/du, d/dv (0.5 flat).
// Imported as a Texture2DArray (12 vertical slices, lossless, mipmaps); linear data, read without source_color.
import { writeFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import zlib from 'node:zlib';

const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(process.argv[2] || resolve(here, '../../../majo-no-tabitabi-public'));
const out = resolve(here, '../../render/tex');
const { surfaceTexture, SURFACE_NAMES } = await import(pathToFileURL(resolve(web, 'src/render/surfaces.js')));

function png(w, h, data) {
  const rows = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    rows[y * (w * 4 + 1)] = 0;
    Buffer.from(data.buffer, data.byteOffset + y * w * 4, w * 4).copy(rows, y * (w * 4 + 1) + 1);
  }
  const chunk = (tag, body) => {
    const len = Buffer.alloc(4); len.writeUInt32BE(body.length);
    const tb = Buffer.concat([Buffer.from(tag, 'ascii'), body]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(tb) >>> 0);
    return Buffer.concat([len, tb, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(rows, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

const t = surfaceTexture();
const { width: S, height: H, depth: L } = t.image;
// the DataArrayTexture's layers follow each other in memory: layer k = rows k*S .. k*S + S - 1 of the strip
writeFileSync(resolve(out, 'surfaces.png'), png(S, H * L, t.image.data));
console.log('wrote', resolve(out, 'surfaces.png'), `${S}x${H * L}`, SURFACE_NAMES.join(','));
