// The browser release consumes the client build. Keep the JS world-bake entry in build.mjs.
import fs from 'node:fs';
import {copyRanges, layout} from '../client/tools/web/download.mjs';
import {stage as stageEntry, checkEntry} from './entry.mjs';
import path from 'node:path';
import {createHash} from 'node:crypto';
import {gunzipSync} from 'node:zlib';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const site = path.join(root, 'dist');
const build = 'tools/web/build.py';

function clientPath() {
  const choices = process.env.MAJO_CLIENT ? [process.env.MAJO_CLIENT] :
    ['client'].map(p => path.resolve(root, p));
  const ready = choices.find(p => fs.existsSync(path.join(p, build)));
  if (!ready) throw Error('Set MAJO_CLIENT to the prepared Godot checkout with tools/web/build.py.');
  return path.resolve(ready);
}

export function verify(dir) {
  const index = fs.readFileSync(path.join(dir, 'index.html'), 'utf8');
  const marker = index.match(/<script id="build" type="application\/json">([^<]+)<\/script>/);
  if (!marker) throw Error('Missing client resource manifest');
  const pack = JSON.parse(marker[1]);
  if (!/^engine-[a-f0-9]{20}$/.test(pack.runtime)) throw Error('Invalid runtime');
  for (const file of ['index.js', 'index.audio.worklet.js', 'index.audio.position.worklet.js',
    'launch.mjs', 'download.mjs', 'host.mjs', 'text.mjs']) {
    if (!fs.statSync(path.join(dir, pack.runtime, file)).size) throw Error('Missing runtime file ' + file);
  }
  for (const name of ['pck','wasm']) {
    const spec = pack[name], hash = createHash('sha256');
    let runs;
    try { runs = layout(spec); }
    catch (cause) { throw Error('Invalid part layout for ' + name, {cause}); }
    const mapped = spec.parts[0].length === 4 ? Buffer.alloc(spec.bytes) : null;
    for (const [i, [key, size, raw]] of spec.parts.entries()) {
      const data = fs.readFileSync(path.join(dir, 'pieces', key + '.bin'));
      if (size !== data.length || createHash('sha256').update(data).digest('hex') !== key)
        throw Error('Corrupt ' + key);
      const bytes = size === raw ? data : gunzipSync(data, {maxOutputLength:raw});
      if (bytes.length !== raw) throw Error('Invalid length ' + key);
      if (mapped) copyRanges(mapped, bytes, runs[i]);
      else hash.update(bytes);
    }
    if (mapped) hash.update(mapped);
    if (hash.digest('hex') !== spec.sha256) throw Error('Invalid ' + name);
    console.log('Verified', name, spec.bytes, 'bytes');
  }
  return pack;
}

function finishSite(dir, pack, write) {
  const play = path.join(dir, 'play');
  if (write) stageEntry(dir, pack);
  checkEntry(dir, pack);
  const art = fs.readFileSync(path.join(root, 'docs/images/city-bank.webp'));
  const version = createHash('sha256').update(art).digest('hex').slice(0, 16);
  if (!fs.readFileSync(path.join(play, 'journey.webp')).equals(art) ||
      !fs.readFileSync(path.join(play, 'index.html'), 'utf8').includes('url(journey.webp?v=' + version + ')'))
    throw Error('Stale loading artwork or URL');
}

export function verifySite(dir, write = false) {
  finishSite(dir, verify(path.join(dir, 'play')), write);
}

// Pages unpacks a signed release, which can predate the current loading screen.
// Update only the staged copy. Keep the verified engine, game pieces and manifest intact.
export function stageRelease(dir) {
  const play = path.join(dir, 'play');
  const pack = verify(play);
  const result = spawnSync(process.env.PYTHON || 'python3', [
    path.join(root, 'client', build), '--restyle', '--out', play, '--web', root,
  ], {stdio:'inherit'});
  if (result.error) throw result.error;
  if (result.status !== 0) throw Error('Could not refresh the loading screen');
  finishSite(dir, pack, true);
}

export function release(out = site) {
  const dir = clientPath();
  fs.mkdirSync(path.dirname(out), {recursive:true});
  const tmp = path.join(root,'.tmp');
  fs.mkdirSync(tmp,{recursive:true});
  const stage = fs.mkdtempSync(path.join(tmp,'client-web-'));
  const next = path.join(stage,'next');
  const result = spawnSync(process.env.PYTHON || 'python3', [path.join(dir,build),
    '--out',path.join(next,'play'),'--web',path.resolve(process.env.MAJO_WEB || root)], {cwd:dir,stdio:'inherit'});
  if (result.error) throw result.error;
  if (result.status !== 0) throw Error('Godot export failed. The existing site was left in place.');
  verifySite(next, true);
  const previous = path.join(stage,'previous');
  if (fs.existsSync(out)) {
    if (!fs.statSync(out).isDirectory() || fs.lstatSync(out).isSymbolicLink() ||
        (fs.readdirSync(out).length && !fs.existsSync(path.join(out,'index.html'))))
      throw Error('Expected a generated site directory at ' + out);
    fs.renameSync(out,previous);
  }
  try { fs.renameSync(next,out); }
  catch (err) {
    if (fs.existsSync(previous)) fs.renameSync(previous,out);
    throw err;
  }
  // Discard only a previous generated game we own in this scratch directory.
  // Preserve an unrecognized or legacy site for the first handoff.
  if (fs.existsSync(previous)) {
    if (out === site && fs.existsSync(path.join(previous,'index.html')) &&
        fs.readFileSync(path.join(previous,'index.html'), 'utf8').includes('data-majo-entry'))
      fs.rmSync(previous,{recursive:true});
    else console.log('Previous site retained at',previous);
  }
  if (!fs.existsSync(previous)) fs.rmdirSync(stage);
  console.log('Client web release',out);
}

export function serve(port=8751) {
  if (!fs.existsSync(path.join(site, 'index.html')) ||
      !fs.existsSync(path.join(site, 'play', 'index.html'))) release();
  else stageRelease(site);
  const result = spawnSync(process.env.PYTHON || 'python3',
    ['-m','http.server',String(port),'--bind','127.0.0.1','--directory',site],{stdio:'inherit'});
  if (result.error) throw result.error;
  if (result.status !== 0 && !result.signal) throw Error('Web server failed to start');
}

if (path.resolve(process.argv[1] || '') === fileURLToPath(import.meta.url)) {
  const cmd = process.argv[2];
  if (cmd === 'serve') serve(Number(process.argv[3]) || 8751);
  else if (cmd === 'verify') verifySite(site);
  else if (cmd === 'stage') stageRelease(site);
  else if (cmd === 'release') release();
  else throw Error('Use release, stage, serve or verify');
}
