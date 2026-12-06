#!/usr/bin/env node
// City-life export: runs the web edition headless (its tools/play.mjs, throwaway profile), waits until the City of
// Magic's life layout is built, and writes data/life_city.json for systems/life (the plan of web
// src/world/life/city-flyers-plan.js plus the CITY_DRESS spots of builders/city-dressing.js and the city mist puffs).
// These are filled while the web builds the city (balconies, shop fronts, chimneys …), so they are not in the
// converted data (data/gen/city-life.json has CITY_LIFE before the build). Nothing in the web repo is changed.
//
//   node tools/life/export-city.mjs [--web ../majo-no-tabitabi-public] [--out data/life_city.json]
//
// dress.windows is base64 int16 × 5 per window (x, y, z dm; yaw, width scale in thousandths).
// Grids are base64: sky / top = little-endian int16 decimetres (n × n, 4 m cells, row j = z), walk = one byte per
// 2 m cell (nw × nw, 1 = blocked at street level), inside = one byte per 4 m cell (1 = inside the walls).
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
const OUT = path.resolve(ROOT, opt('out', 'data/life_city.json'));
const TMP = path.join(ROOT, '.tmp/life');
fs.mkdirSync(TMP, { recursive: true });

const PAGE = String.raw`
const r1 = (v) => Math.round(v * 10) / 10, r2 = (v) => Math.round(v * 100) / 100, r3 = (v) => Math.round(v * 1000) / 1000;
const b64 = (u8) => { let s = ''; for (let i = 0; i < u8.length; i += 0x8000) s += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000)); return btoa(s); };
const dm = (f32) => { const a = new Int16Array(f32.length); for (let i = 0; i < f32.length; i++) a[i] = Math.max(-32768, Math.min(32767, Math.round(f32[i] * 10))); return b64(new Uint8Array(a.buffer)); };
T.teleport(-2134, -346);
await T.frames(20);
const C = G.life && G.life.city;
if (!C) return { err: 'no G.life.city' };
for (let i = 0; i < 900 && C.phase !== 'live'; i++) {
  if (C.phase === 'wait') { try { await C.load(); } catch (e) {} }
  await T.wait(100);
}
const p = C.plan;
if (!p) return { err: 'no plan, phase ' + C.phase };
await T.frames(10);
const inside = new Uint8Array(p.n * p.n);
for (let j = 0; j < p.n; j++) for (let i = 0; i < p.n; i++) inside[j * p.n + i] = p.inCity(p.x0 + (i + 0.5) * 4, p.z0 + (j + 0.5) * 4) ? 1 : 0;
const D = p.data || {};
const out = {
  note: 'web ' + G.version + ' City of Magic life layout (tools/life/export-city.mjs). Plan = web city-flyers-plan.js buildCityPlan; dress = builders/city-dressing.js CITY_DRESS (recovered from the built city-ambient instances); mist = city-mist.js puffs.',
  plan: {
    cx: p.cx, cz: p.cz, R: p.R, ground: p.ground, x0: p.x0, z0: p.z0, n: p.n, nw: p.nw, sky_cell: 4, walk_cell: 2, levels: p.levels,
    sky: dm(p.sky), top: dm(p.top), walk: b64(p.walk), inside: b64(inside),
    perches: p.perches.map((q) => ({ x: r2(q.x), y: r2(q.y), z: r2(q.z), face: r3(q.face), w: r2(q.w), kind: q.kind })),
    spires: p.spires.map((s) => ({ x: r2(s.x), z: r2(s.z), top: r2(s.top), r: r2(s.r) })),
    towers: p.towers.map((s) => ({ x: r2(s.x), z: r2(s.z), top: r2(s.top), r: r2(s.r) })),
    streets: p.streets.map((l) => l.map((q) => [r2(q.x), r2(q.z)])),
    squares: p.squares.map((s) => ({ x: r2(s.x), z: r2(s.z), r: r2(s.r) })),
    shops: p.shops.map((s) => ({ x: r2(s.x), z: r2(s.z), face: r3(s.face) })),
    lanes: p.lanes.map((l) => ({ width: l.width, trusted: !!l.trusted, gate: !!l.gate, pts: l.map((q) => [r2(q.x), r2(q.y), r2(q.z)]) })),
    gate: p.gate, practice: p.practice, keepOut: p.keepOut,
  },
  data: { bounds: D.bounds || null, center: D.center || null, roofPads: (D.roofPads || []).length, bridges: (D.bridges || []).length, balconies: (D.balconies || []).length, shopFronts: (D.shopFronts || []).length },
  dress: {}, mist: [], counts: {},
};
let amb = null, mist = null;
G.scene.traverse((o) => { if (o.name === 'city-ambient') amb = o; if (o.name === 'city-mist') mist = o; });
const m = new G.THREE.Matrix4(), P = new G.THREE.Vector3(), Q = new G.THREE.Quaternion(), S = new G.THREE.Vector3(), E = new G.THREE.Euler();
const inst = (im) => { const a = []; for (let i = 0; i < im.count; i++) { im.getMatrixAt(i, m); m.decompose(P, Q, S); E.setFromQuaternion(Q, 'YXZ'); a.push([P.x, P.y, P.z, E.y, S.x]); } return a; };
if (amb) {
  const by = {};
  for (const c of amb.children) by[c.name.replace('cityAmbient:', '')] = c;
  out.counts = Object.fromEntries(Object.entries(by).map(([k, v]) => [k, v.count]));
  const groups = (a, k) => { const g = []; for (let i = 0; i + k <= a.length; i += k) g.push(a.slice(i, i + k)); return g; };
  if (by.smoke) out.dress.smoke = groups(inst(by.smoke), 6).map((g) => { const xs = g.map((q) => q[0]); const fl = new Set(xs.map((x) => Math.round(x * 100))).size; return [r2((Math.min(...xs) + Math.max(...xs)) / 2), r2(g[0][1]), r2(g[0][2]), fl]; });
  if (by.lanterns) out.dress.lanterns = inst(by.lanterns).map((q) => [r2(q[0]), r2(q[1]), r2(q[2])]);
  if (by.pigeons) out.dress.pigeons = groups(inst(by.pigeons), 18).map((g) => [r2(g.reduce((s, q) => s + q[0], 0) / g.length), r2(Math.min(...g.map((q) => q[1]))), r2(g.reduce((s, q) => s + q[2], 0) / g.length), 3.9]);
  if (by.cats) out.dress.cats = inst(by.cats).map((q) => [r2(q[0]), r2(q[1]), r2(q[2]), r3(q[3])]);
  if (by.glints) out.dress.glints = groups(inst(by.glints), 5).map((g) => [r2(g.reduce((s, q) => s + q[0], 0) / 5), r2(g.reduce((s, q) => s + q[1], 0) / 5), r2(g.reduce((s, q) => s + q[2], 0) / 5 - 0.15)]);
  if (by.bookCart) out.dress.books = inst(by.bookCart).map((q) => [r2(q[0]), r2(q[1]), r2(q[2]), r3(q[3])]);
  if (by.windows) { // packed: int16 per value, x y z in decimetres, yaw and width scale in thousandths
    const w = inst(by.windows), a = new Int16Array(w.length * 5);
    w.forEach((q, i) => { a[i * 5] = Math.round(q[0] * 10); a[i * 5 + 1] = Math.round(q[1] * 10); a[i * 5 + 2] = Math.round(q[2] * 10); a[i * 5 + 3] = Math.round(q[3] * 1000); a[i * 5 + 4] = Math.round(q[4] * 1000); });
    out.dress.windows_n = w.length; out.dress.windows = b64(new Uint8Array(a.buffer));
  }
} else out.dress.err = 'city-ambient group not found';
if (mist) { const a = mist.geometry.attributes.aPuff.array; for (let i = 0; i < a.length; i += 4) out.mist.push([r1(a[i]), r1(a[i + 1]), r1(a[i + 2]), r1(a[i + 3])]); }
out.stats = C.stats();
const body = JSON.stringify(out);
await fetch(__RECV__ + '/put', { method: 'POST', body });
return { ok: true, bytes: body.length };
`;
// the result is far larger than play.mjs's stdout carries (it exits mid-write): the page POSTs it here instead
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
const scriptFile = path.join(TMP, 'export-city.page.js');
fs.writeFileSync(scriptFile, PAGE.replace('__RECV__', JSON.stringify('http://127.0.0.1:' + server.address().port)));
console.log('export-city: web ' + WEB);
const child = spawn(process.execPath, ['tools/play.mjs', '--name', 'export-city-life', '--script', scriptFile, '--size', '640x360',
  '--timeout', '900', '--boot-timeout', '300', '--quality', 'high'], { cwd: WEB, stdio: ['ignore', 'pipe', 'pipe'] });
let all = '';
child.stdout.on('data', (d) => { all += d.toString(); });
child.stderr.on('data', (d) => process.stderr.write(d));
const code = await new Promise((r) => child.on('close', r));
fs.rmSync(path.join(WEB, '.tmp/play/export-city-life'), { recursive: true, force: true });
server.close();
if (!got) { fs.writeFileSync(path.join(TMP, 'export.log'), all); console.error('no result (play.mjs exit ' + code + ', see .tmp/life/export.log)'); process.exit(2); }
const res = JSON.parse(got);
if (res.err) { console.error('page: ' + res.err); process.exit(3); }
fs.writeFileSync(OUT, JSON.stringify(res));
const d = res.dress || {};
console.log(`wrote ${path.relative(ROOT, OUT)} (${(fs.statSync(OUT).size / 1024).toFixed(0)} KB): ${res.plan.perches.length} perches, ${res.plan.lanes.length} lanes, ${res.plan.streets.length} streets, ${res.plan.shops.length} shops; dress ` + Object.entries(d).map(([k, v]) => k + ' ' + (Array.isArray(v) ? v.length : v)).join(', ') + `; mist ${res.mist.length}`);
