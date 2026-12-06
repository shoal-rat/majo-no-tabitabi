#!/usr/bin/env node
// World bake: runs the web edition headless (its tools/play.mjs, throwaway profile) and exports its procedural world
// into assets/world/ for systems/world. Nothing in the web repo is changed.
//
//   node tools/bake/bake.mjs [--web ../majo-no-tabitabi-public] [--out assets/world] [--only terrain,static,instances,
//                            colliders,water,anchors,flooded] [--force] [--keep]
//
// How it works: this script starts a small HTTP receiver on 127.0.0.1 (CORS open), bundles three + GLTFExporter from
// the web repo's node_modules into one ES module the page imports from the receiver, writes tools/bake/page.js with its
// config into .tmp/bake/, and runs `node tools/play.mjs --script <that file>` in the web repo. The page script reads
// G (the running game) and POSTs every file back to the receiver, which writes it under --out.
//
// Re-runnable and cached per chunk: each chunk file carries a content hash in the index (chunks.json, instances.json,
// colliders.json); a chunk whose hash is unchanged and whose file exists is not exported or uploaded again.
// --force re-exports everything. Output layout: docs/systems/world.md.
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '../..');
const args = process.argv.slice(2);
const opt = (n, d = null) => { const i = args.indexOf('--' + n); return i >= 0 ? args[i + 1] : d; };
const WEB = path.resolve(ROOT, opt('web', '../majo-no-tabitabi-public'));
const OUT = path.resolve(ROOT, opt('out', 'assets/world'));
const ONLY = (opt('only', '') || '').split(',').map((s) => s.trim()).filter(Boolean);
const FORCE = args.includes('--force');
const KEEP = args.includes('--keep');
const TMP = path.join(ROOT, '.tmp/bake');
if (!fs.existsSync(path.join(WEB, 'tools/play.mjs'))) { console.error('web repo not found at ' + WEB + ' (pass --web)'); process.exit(1); }
fs.mkdirSync(OUT, { recursive: true });
fs.mkdirSync(TMP, { recursive: true });

// ---- three + GLTFExporter, bundled from the web repo's own node_modules (same three version as the game) ----
const req = createRequire(path.join(WEB, 'package.json'));
const esbuild = req('esbuild');
const lib = await esbuild.build({
  stdin: {
    contents: "export * as THREE from 'three';\nexport { GLTFExporter } from 'three/addons/exporters/GLTFExporter.js';\n",
    resolveDir: WEB, sourcefile: 'bake-lib.js', loader: 'js',
  },
  bundle: true, format: 'esm', write: false, logLevel: 'silent', minify: true,
});
const LIB = lib.outputFiles[0].text;

// ---- previous indexes (per-chunk cache) ----
const readJSON = (p, d) => { try { return JSON.parse(fs.readFileSync(p, 'utf8')); } catch (e) { return d; } };
function prevHashes(indexFile, sub) {
  const idx = readJSON(path.join(OUT, indexFile), null);
  const out = {};
  if (!idx || FORCE) return out;
  for (const c of idx.chunks || []) if (c.file && fs.existsSync(path.join(OUT, sub || '', c.file))) out[c.key] = c.hash;
  return out;
}

// ---- receiver ----
const files = [];
let doneResolve;
const done = new Promise((r) => { doneResolve = r; });
const server = http.createServer((rq, rs) => {
  rs.setHeader('Access-Control-Allow-Origin', '*');
  rs.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  rs.setHeader('Access-Control-Allow-Headers', '*');
  rs.setHeader('Access-Control-Allow-Private-Network', 'true');
  if (rq.method === 'OPTIONS') { rs.writeHead(204); rs.end(); return; }
  const u = new URL(rq.url, 'http://x');
  if (rq.method === 'GET' && u.pathname === '/lib.mjs') { rs.writeHead(200, { 'content-type': 'text/javascript' }); rs.end(LIB); return; }
  const chunks = [];
  rq.on('data', (c) => chunks.push(c));
  rq.on('end', () => {
    const body = Buffer.concat(chunks);
    try {
      if (u.pathname === '/log') { console.log('  [page] ' + body.toString('utf8')); rs.end('ok'); return; }
      if (u.pathname === '/done') { rs.end('ok'); doneResolve(body.toString('utf8')); return; }
      if (u.pathname === '/put') {
        const rel = String(u.searchParams.get('p') || '');
        if (!rel || rel.includes('..') || path.isAbsolute(rel) || !/^[\w./-]+$/.test(rel)) throw new Error('bad path ' + rel);
        const file = path.join(OUT, rel);
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.writeFileSync(file + '.part', body);
        fs.renameSync(file + '.part', file);
        files.push([rel, body.length]);
        rs.end('ok'); return;
      }
      if (u.pathname === '/copy-cache') { // the web's own terrain cache (assets/_terrain_cache/<hash>.gz)
        const name = path.basename(String(u.searchParams.get('f') || ''));
        const src = path.join(WEB, 'assets/_terrain_cache', name);
        if (!/^[0-9a-f]+\.gz$/.test(name) || !fs.existsSync(src)) throw new Error('no terrain cache ' + name);
        fs.mkdirSync(path.join(OUT, 'terrain'), { recursive: true });
        fs.copyFileSync(src, path.join(OUT, 'terrain', 'web_terrain_cache.gz'));
        files.push(['terrain/web_terrain_cache.gz', fs.statSync(src).size]);
        rs.end('ok'); return;
      }
      rs.writeHead(404); rs.end('no');
    } catch (e) { console.error('receiver: ' + e.message); rs.writeHead(500); rs.end(String(e.message)); }
  });
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const RECV = 'http://127.0.0.1:' + server.address().port;

const cfg = {
  url: RECV,
  only: ONLY,
  chunk: 256,
  half: 2560,
  prev: {
    static: prevHashes('chunks.json', ''),
    instances: prevHashes('instances.json', 'instances'),
    colliders: prevHashes('colliders.json', 'colliders'),
    floodedStatic: prevHashes('flooded/chunks.json', 'flooded'),
  },
};
const page = fs.readFileSync(path.join(HERE, 'page.js'), 'utf8').replace('__BAKE_CFG__', JSON.stringify(cfg));
const scriptFile = path.join(TMP, 'page.run.js');
fs.writeFileSync(scriptFile, page);

console.log(`bake: web ${WEB}\n      out ${OUT}\n      receiver ${RECV}${ONLY.length ? '\n      only ' + ONLY.join(',') : ''}`);
const t0 = Date.now();
// --size: the game's window. The bake reads the scene, not the picture, but the game keeps rendering while the script
// runs; with software rendering (SwiftShader on CI runners) a small window keeps those frames cheap.
const child = spawn(process.execPath, ['tools/play.mjs', '--name', 'bake-world', '--script', scriptFile, '--size', opt('size', '960x540'),
  '--timeout', opt('timeout', '5400'), '--boot-timeout', '300', '--quality', 'high'], { cwd: WEB, stdio: ['ignore', 'pipe', 'pipe'] });
let tail = '';
const keep = (d) => { tail = (tail + d.toString()).slice(-20000); };
child.stdout.on('data', (d) => { keep(d); const s = d.toString(); if (!s.startsWith('result:')) process.stdout.write(s.split('\n').filter((l) => !/^ {1,}/.test(l)).join('\n')); });
child.stderr.on('data', (d) => { keep(d); process.stderr.write(d); });
const code = await new Promise((r) => child.on('close', r));
server.close();
const summary = await Promise.race([done, new Promise((r) => setTimeout(() => r(null), 100))]);
const bytes = files.reduce((a, f) => a + f[1], 0);
console.log(`\nbake finished in ${((Date.now() - t0) / 1000).toFixed(0)} s, play.mjs exit ${code}, ${files.length} files written (${(bytes / 1048576).toFixed(1)} MB this run)`);
if (summary) { fs.writeFileSync(path.join(TMP, 'last-summary.json'), summary); console.log('summary: ' + TMP + '/last-summary.json'); }
else console.log('the page did not report done; last output:\n' + tail.slice(-4000));
if (!KEEP) {
  fs.rmSync(scriptFile, { force: true });
  fs.rmSync(path.join(WEB, '.tmp/play/bake-world'), { recursive: true, force: true }); // play.mjs output folder (screenshots) of this run
}
process.exit(summary ? 0 : 2);
