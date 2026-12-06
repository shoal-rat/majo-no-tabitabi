#!/usr/bin/env node
// Herd-site export: runs the web edition headless (its tools/play.mjs, throwaway profile), waits for the countryside
// herds (web src/world/life/herds.js createHerds) and writes data/life_herds.json for systems/life/herds.gd.
// The sites are computed at runtime from the countryside plan (copse rims, wood edges by standEllipse, zone weights,
// hay fields) and the world's ground tests (height, slope, reserved ground, city and story clearances), so they are
// not in the converted data. Nothing in the web repo is changed.
//
//   node tools/life/export-herds.mjs [--web ../majo-no-tabitabi-public] [--out data/life_herds.json]
//
// Output: {note, version, sites: {deer|fox|rabbit|sheep: [[x, z], …]} (decimetre-rounded metres), stats}.
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import http from 'node:http';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '../..');
const args = process.argv.slice(2);
const opt = (n, d = null) => { const i = args.indexOf('--' + n); return i >= 0 ? args[i + 1] : d; };
const WEB = path.resolve(ROOT, opt('web', '../majo-no-tabitabi-public'));
const OUT = path.resolve(ROOT, opt('out', 'data/life_herds.json'));
const TMP = path.join(ROOT, '.tmp/life');
fs.mkdirSync(TMP, { recursive: true });

const PAGE = String.raw`
const r1 = (v) => Math.round(v * 10) / 10;
let H = null;
for (let i = 0; i < 600 && !H; i++) { H = G.life && G.life.herds; if (!H) await T.wait(100); }
if (!H) return { err: 'no G.life.herds' };
const sites = {};
for (const k in H.sites) sites[k] = H.sites[k].map((s) => [r1(s.x), r1(s.z)]);
const out = {
  note: 'web ' + G.version + ' countryside herd sites (tools/life/export-herds.mjs): web src/world/life/herds.js createHerds() sites, fixed per world.',
  version: G.version,
  sites,
  stats: H.stats(),
};
const body = JSON.stringify(out);
await fetch(__RECV__ + '/put', { method: 'POST', body });
return { ok: true, bytes: body.length };
`;
// the page POSTs the result here (play.mjs's stdout is not a reliable channel for data)
let got = null;
const server = http.createServer((rq, rs) => {
  rs.setHeader('Access-Control-Allow-Origin', '*');
  rs.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  rs.setHeader('Access-Control-Allow-Headers', '*');
  rs.setHeader('Access-Control-Allow-Private-Network', 'true');
  if (rq.method === 'OPTIONS') { rs.writeHead(204); rs.end(); return; }
  const parts = [];
  rq.on('data', (c) => parts.push(c));
  rq.on('end', () => { got = Buffer.concat(parts).toString('utf8'); rs.end('ok'); });
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const scriptFile = path.join(TMP, 'export-herds.page.js');
fs.writeFileSync(scriptFile, PAGE.replace('__RECV__', JSON.stringify('http://127.0.0.1:' + server.address().port)));
console.log('export-herds: web ' + WEB);
const child = spawn(process.execPath, ['tools/play.mjs', '--name', 'export-herds-life', '--script', scriptFile, '--size', '640x360',
  '--timeout', '300', '--boot-timeout', '240', '--quality', 'high'], { cwd: WEB, stdio: ['ignore', 'pipe', 'pipe'] });
let all = '';
child.stdout.on('data', (d) => { all += d.toString(); });
child.stderr.on('data', (d) => process.stderr.write(d));
const code = await new Promise((r) => child.on('close', r));
fs.rmSync(path.join(WEB, '.tmp/play/export-herds-life'), { recursive: true, force: true });
server.close();
if (!got) { fs.writeFileSync(path.join(TMP, 'export-herds.log'), all); console.error('no result (play.mjs exit ' + code + ', see .tmp/life/export-herds.log)'); process.exit(2); }
const res = JSON.parse(got);
if (res.err) { console.error('page: ' + res.err); process.exit(3); }
const lines = ['{', `"note": ${JSON.stringify(res.note)},`, `"version": ${JSON.stringify(res.version)},`, '"sites": {'];
const ks = Object.keys(res.sites);
ks.forEach((k, i) => lines.push(`${JSON.stringify(k)}: ${JSON.stringify(res.sites[k])}${i < ks.length - 1 ? ',' : ''}`));
lines.push('},', `"stats": ${JSON.stringify(res.stats)}`, '}');
fs.writeFileSync(OUT, lines.join('\n') + '\n');
console.log(`wrote ${path.relative(ROOT, OUT)} (${(fs.statSync(OUT).size / 1024).toFixed(0)} KB): ` + ks.map((k) => k + ' ' + res.sites[k].length).join(', '));
