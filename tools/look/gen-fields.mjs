// Regenerate the countryside's painted crop fields from the web edition's own plan (exact same parcels):
//   node tools/look/gen-fields.mjs [path to the web repo, default ../majo-no-tabitabi-public]
// render/tex/fields.json  the web's countryPlan(world).fields that flora/fields.js paints (orchards are left to their
// trees): kind, centre x / z, axis cos / sin, half width / depth (m), seed. The plan needs the web's world (heights,
// roads, rivers), so it is read from the running game: the web's own tools/play.mjs (a private headless Chrome).
import { writeFileSync, rmSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';

const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(process.argv[2] || resolve(here, '../../../majo-no-tabitabi-public'));
const out = resolve(here, '../../render/tex/fields.json');
const code = "return G.flora.plan.fields.filter((f) => f.kind !== 'orchard').map((f) => ({ kind: f.kind, x: +f.x.toFixed(3), " +
  'z: +f.z.toFixed(3), c: +f.c.toFixed(6), s: +f.s.toFixed(6), hw: +f.hw.toFixed(3), hd: +f.hd.toFixed(3), seed: f.seed }))';
const log = execFileSync('node', ['tools/play.mjs', '--name', 'gen-fields', '--quality', 'low', '--timeout', '200', '--eval', code],
  { cwd: web, encoding: 'utf8', maxBuffer: 64 << 20 });
const body = log.slice(log.indexOf('result:') + 7, log.indexOf('\nOK') >= 0 ? log.indexOf('\nOK') : undefined);
const fields = JSON.parse(body);
writeFileSync(out, JSON.stringify({ note: 'web flora/countryside-plan.js countryPlan(world).fields painted by flora/fields.js (tools/look/gen-fields.mjs)', fields }) + '\n');
rmSync(resolve(web, '.tmp/play/gen-fields'), { recursive: true, force: true });
console.log('wrote', out, fields.length, 'fields');
