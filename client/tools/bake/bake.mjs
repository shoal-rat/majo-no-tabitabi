#!/usr/bin/env node
// World bake: runs the web edition headless (throwaway Chrome profile) and exports its procedural world into
// assets/world/ for systems/world. Nothing in the web repo is changed.
//
//   node tools/bake/bake.mjs [--web ../majo-no-tabitabi-public] [--out assets/world] [--only terrain,static,instances,
//                            colliders,water,anchors,flooded] [--force] [--keep] [--size 960x540] [--timeout 5400]
//
// How it works: this script starts a small HTTP receiver on 127.0.0.1 (CORS open), bundles three + GLTFExporter from
// the web repo's node_modules into one ES module the page imports from the receiver, builds and serves the game with
// the web repo's own build.mjs / tools/cdp.mjs (what its tools/play.mjs uses), and runs tools/bake/page.js inside it.
// The page script reads G (the running game) and POSTs every file back to the receiver, which writes it under --out.
//
// Deterministic: the same web commit and bake tools give the same bytes on any machine, GPU or not
// (docs/systems/ci.md, Determinism):
// - the game's clock is frozen from its first frame (every animation frame gets the same timestamp, so dt = 0): the
//   sun, the mill sails, the swing, animals and story actors stay in their authored starting state;
// - every 2D canvas is mirrored onto CanvasKit (Skia compiled to WebAssembly, tools/bake/canvas2d.js, from npm ci
//   --prefix tools/bake): the pixels the page reads back and the canvas textures come from the mirror, whose
//   arithmetic and font rasteriser are the same on every machine (Chrome's own canvas differs between x86 and ARM, and
//   between macOS and Linux text); textures leave the page as raw RGBA and are written here as PNG with stored
//   (uncompressed) deflate blocks;
// - no timestamps or random ids in the output; a chunk reused from an earlier bake keeps its row as a fresh bake
//   writes it.
//
// Re-runnable and cached per chunk: each chunk file carries a content hash in the index (chunks.json, instances.json,
// colliders.json); a chunk whose hash is unchanged and whose file exists is not exported or uploaded again.
// --force re-exports everything. Output layout: docs/systems/world.md.
import fs from 'node:fs';
import { bakeContacts } from './contacts.mjs';
import path from 'node:path';
import http from 'node:http';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';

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
if (!fs.existsSync(path.join(WEB, 'tools/cdp.mjs')) || !fs.existsSync(path.join(WEB, 'build.mjs'))) { console.error('web repo not found at ' + WEB + ' (pass --web)'); process.exit(1); }
const CK_BIN = path.join(HERE, 'node_modules/canvaskit-wasm/bin');
if (!fs.existsSync(path.join(CK_BIN, 'canvaskit.wasm'))) { console.error('CanvasKit is missing: run  npm ci --prefix tools/bake'); process.exit(1); }
let WEB_COMMIT = null;
try { WEB_COMMIT = execFileSync('git', ['-C', WEB, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim(); } catch (e) { /* not a git checkout */ }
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
  for (const c of idx.chunks || []) {
    const f = c.file && path.join(OUT, sub || '', c.file);
    if (f && fs.existsSync(f)) out[c.key] = { h: c.hash, b: fs.statSync(f).size, layout: c.layout, verts: c.verts }; // b: the row's bytes, as a fresh bake writes it
  }
  return out;
}

// ---- PNG from raw RGBA: stored (uncompressed) deflate blocks, so the bytes depend on the pixels only ----
const CRC = new Uint32Array(256).map((_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
const crc32 = (buf) => { let c = 0xffffffff; for (const b of buf) c = CRC[(c ^ b) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
function pngChunk(type, data) {
  const head = Buffer.alloc(8); head.writeUInt32BE(data.length, 0); head.write(type, 4, 'ascii');
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(Buffer.concat([head.subarray(4), data])), 0);
  return Buffer.concat([head, data, crc]);
}
function pngStored(w, h, rgba) {
  if (rgba.length !== w * h * 4) throw new Error(`rgba size ${rgba.length} != ${w}x${h}x4`);
  const raw = Buffer.alloc(h * (w * 4 + 1)); // filter byte 0 (none) per row
  for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const parts = [Buffer.from([0x78, 0x01])];
  for (let o = 0; o < raw.length; o += 65535) {
    const n = Math.min(65535, raw.length - o), hd = Buffer.alloc(5);
    hd[0] = o + n >= raw.length ? 1 : 0; hd.writeUInt16LE(n, 1); hd.writeUInt16LE(~n & 0xffff, 3);
    parts.push(hd, raw.subarray(o, o + n));
  }
  let a = 1, b = 0;
  for (const x of raw) { a = (a + x) % 65521; b = (b + a) % 65521; }
  const ad = Buffer.alloc(4); ad.writeUInt32BE(((b << 16) | a) >>> 0, 0); parts.push(ad);
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6; // 8-bit RGBA
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), pngChunk('IHDR', ihdr), pngChunk('IDAT', Buffer.concat(parts)), pngChunk('IEND', Buffer.alloc(0))]);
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
  if (rq.method === 'GET' && u.pathname === '/blocks.mjs') {
    rs.setHeader('content-type', 'text/javascript');
    rs.end(fs.readFileSync(path.join(HERE, 'blocks.mjs')));
    return;
  }
  if (rq.method === 'GET' && u.pathname === '/lib.mjs') { rs.writeHead(200, { 'content-type': 'text/javascript' }); rs.end(LIB); return; }
  if (rq.method === 'GET' && (u.pathname === '/ck/canvaskit.js' || u.pathname === '/ck/canvaskit.wasm')) {
    const name = path.basename(u.pathname);
    rs.writeHead(200, { 'content-type': name.endsWith('.wasm') ? 'application/wasm' : 'text/javascript' });
    fs.createReadStream(path.join(CK_BIN, name)).pipe(rs); return;
  }
  const chunks = [];
  rq.on('data', (c) => chunks.push(c));
  rq.on('end', () => {
    const body = Buffer.concat(chunks);
    try {
      if (u.pathname === '/log') { console.log('  [page] ' + body.toString('utf8')); rs.end('ok'); return; }
      if (u.pathname === '/done') { rs.end('ok'); doneResolve(body.toString('utf8')); return; }
      if (u.pathname === '/put' || u.pathname === '/put-rgba') {
        const rel = String(u.searchParams.get('p') || '');
        if (!rel || rel.includes('..') || path.isAbsolute(rel) || !/^[\w./-]+$/.test(rel)) throw new Error('bad path ' + rel);
        const data = u.pathname === '/put-rgba' ? pngStored(Number(u.searchParams.get('w')), Number(u.searchParams.get('h')), body) : body;
        const file = path.join(OUT, rel);
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.writeFileSync(file + '.part', data);
        fs.renameSync(file + '.part', file);
        files.push([rel, data.length]);
        rs.end(String(data.length)); return;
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
  webCommit: WEB_COMMIT,
  prev: {
    static: prevHashes('chunks.json', ''),
    instances: prevHashes('instances.json', 'instances'),
    colliders: prevHashes('colliders.json', 'colliders'),
    floodedStatic: prevHashes('flooded/chunks.json', 'flooded'),
  },
};
const pageScript = fs.readFileSync(path.join(HERE, 'page.js'), 'utf8').replace('__BAKE_CFG__', JSON.stringify(cfg));
const CANVAS = fs.readFileSync(path.join(HERE, 'canvas2d.js'), 'utf8').replace('__CANVAS_CFG__', JSON.stringify({ ck: RECV + '/ck/' }));

// ---- Chrome: the real browser; its own 2D canvas stays on the CPU (the mirror decides the pixels; this keeps the
// page's canvases off the GPU so the run does not depend on it either) ----
const CHROMES = ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/google-chrome', '/usr/bin/chromium', '/usr/bin/chromium-browser'];
const realChrome = process.env.CHROME_BIN || CHROMES.find((p) => fs.existsSync(p));
if (!realChrome) { console.error('No Chrome/Chromium found. Set CHROME_BIN.'); process.exit(1); }
const wrapper = path.join(TMP, 'chrome-bake.sh');
fs.writeFileSync(wrapper, `#!/bin/sh\nexec ${JSON.stringify(realChrome)} --disable-accelerated-2d-canvas "$@"\n`, { mode: 0o755 });
process.env.CHROME_BIN = wrapper;

// The game's clock, frozen: every animation frame gets the same timestamp, so the game loop's dt is 0 from the first
// frame on and nothing animated moves (sun, sails, swing, animals, story actors). Frames still run, so loading,
// streaming and the bake's own waits work as before.
const FREEZE = `(() => {
  const raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = (cb) => raf(() => cb(0));
})();`;

console.log(`bake: web ${WEB}${WEB_COMMIT ? ' @ ' + WEB_COMMIT.slice(0, 7) : ''}\n      out ${OUT}\n      receiver ${RECV}${ONLY.length ? '\n      only ' + ONLY.join(',') : ''}\n      chrome ${realChrome}`);
const t0 = Date.now();
const { launch } = await import(pathToFileURL(path.join(WEB, 'tools/cdp.mjs')).href);
const { build, serveGame } = await import(pathToFileURL(path.join(WEB, 'build.mjs')).href);
const built = await build({});
if (!built.ok) { console.error('web build failed\n' + built.errors); process.exit(1); }
const game = await serveGame({ getBuild: async () => built, port: 0 });
// --size: the game's window. The bake reads the scene, not the picture; a small window keeps the few frames it draws
// cheap under software rendering (SwiftShader on CI runners).
const [W, H] = String(opt('size', '960x540')).split('x').map(Number);
const page = await launch({ width: W, height: H });
const problems = [];
page.on('Runtime.exceptionThrown', (p) => { const d = p.exceptionDetails; problems.push('exception: ' + ((d.exception && d.exception.description) || d.text || '').slice(0, 900)); });
page.on('Runtime.consoleAPICalled', (p) => { if (p.type === 'error') problems.push('console.error: ' + p.args.map((a) => a.value !== undefined ? String(a.value) : (a.description || a.type)).join(' ').slice(0, 600)); });
await page.send('Page.addScriptToEvaluateOnNewDocument', { source: FREEZE });
await page.send('Page.addScriptToEvaluateOnNewDocument', { source: CANVAS });
// game.js waits until the canvas mirror has CanvasKit: no 2D context may be created before it can be mirrored
let canvasWait = null;
const waitCanvas = () => canvasWait || (canvasWait = (async () => {
  const tc = Date.now();
  for (;;) {
    const s = await page.evaluate('window.__bakeCanvas ? [window.__bakeCanvas.ready, window.__bakeCanvas.error] : null').catch(() => null);
    if (s && s[1]) throw new Error('CanvasKit did not load: ' + s[1]);
    if (s && s[0]) { console.log(`canvas mirror ready in ${((Date.now() - tc) / 1000).toFixed(1)} s`); return; }
    if (Date.now() - tc > 180000) throw new Error('CanvasKit did not load in 180 s');
    await new Promise((r) => setTimeout(r, 100));
  }
})());
page.on('Fetch.requestPaused', async (e) => {
  try { await waitCanvas(); } catch (err) { problems.push('bake: ' + err.message); }
  page.send('Fetch.continueRequest', { requestId: e.requestId }).catch(() => {});
});
await page.send('Fetch.enable', { patterns: [{ urlPattern: '*/game.js*', resourceType: 'Script', requestStage: 'Request' }] });
let result = null;
try {
  await page.goto(game.url + '?' + new URLSearchParams({ autostart: '1', mute: '1', quality: 'high', fps: '0' }));
  let ready = null;
  while (Date.now() - t0 < 300000 && ready !== true && ready !== 'failed') {
    ready = await page.evaluate('window.__mvReady === undefined ? null : window.__mvReady').catch(() => null);
    if (ready !== true) await new Promise((r) => setTimeout(r, 150));
  }
  if (ready !== true) throw new Error('the game did not become ready (' + ready + ')');
  console.log(`ready in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
  result = await page.evaluate(`(async () => { const T = window.__T, G = window.__game; ${pageScript}\n})()`, { timeout: Number(opt('timeout', '5400')) * 1000 });
  const gerr = await page.evaluate('window.__game && window.__game.debug ? window.__game.debug.errors() : []').catch(() => []);
  for (const e of gerr) problems.push('G.error: ' + e);
  // the canvas mirror: anything it could not reproduce would make the output depend on the machine again
  const cs = await page.evaluate('window.__bakeCanvas && window.__bakeCanvas.stats ? window.__bakeCanvas.stats() : null').catch(() => null);
  if (!cs || !cs.ready) problems.push('canvas mirror: not ready (' + (cs && cs.error) + ')');
  else {
    console.log(`canvas mirror: ${cs.contexts} contexts, fonts ${[...new Set(cs.fonts)].join(', ') || 'none'}`);
    for (const [k, n] of Object.entries(cs.warnings)) console.log(`  canvas: ${k} (${n}×)`);
    if (cs.early) problems.push(`canvas mirror: ${cs.early} 2D contexts were created before CanvasKit was ready`);
    if (cs.nErrors) problems.push(`canvas mirror: ${cs.nErrors} errors: ${cs.errors.join(' | ')}`);
    for (const [k, n] of Object.entries(cs.taintedReads)) problems.push(`canvas mirror: the page read pixels the mirror cannot reproduce (${k}, ${n}×)`);
  }
} catch (e) {
  problems.push('bake: ' + e.message);
} finally {
  await page.close();
  game.server.close();
  server.close();
}
const summary = await Promise.race([done, new Promise((r) => setTimeout(() => r(null), 100))]);
const bytes = files.reduce((a, f) => a + f[1], 0);
for (const p of problems) console.log('  ' + p);
console.log(`\nbake finished in ${((Date.now() - t0) / 1000).toFixed(0)} s, ${files.length} files written (${(bytes / 1048576).toFixed(1)} MB this run)${result ? '' : ', the script returned nothing'}`);
if (summary) { fs.writeFileSync(path.join(TMP, 'last-summary.json'), summary); console.log('summary: ' + TMP + '/last-summary.json'); }
else console.log('the page did not report done');
if (!KEEP) fs.rmSync(wrapper, { force: true });
if (summary && !problems.length && (!ONLY.length || ONLY.some(k => ['static','colliders','flooded','parts'].includes(k)))) {
  if (['chunks.json','colliders.json','parts.json','flooded/flooded.json'].every(f => fs.existsSync(path.join(OUT,f))))
    bakeContacts(OUT);
}
process.exit(summary && !problems.length ? 0 : 2);
