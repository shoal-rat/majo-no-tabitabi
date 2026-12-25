import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';
import {registerLocale, t, has} from '../src/core/i18n.js';
import strings from '../src/locales/zh-CN/site.js';
import {feed, migrationFeed} from './update-feed.mjs';

const site = fileURLToPath(new URL('../site/', import.meta.url));
const release = JSON.parse(fs.readFileSync(path.join(site, 'release.json'), 'utf8'));
// Android uses a distinct signing identity and may ship after the desktop feed.
const android = JSON.parse(fs.readFileSync(path.join(site, 'android.json'), 'utf8'));
const apk = 'majo-android-arm64.apk';
const repo = 'https://github.com/shoal-rat/majo-no-tabitabi/releases';
const assets = ['entry.css', 'sea.webp', 'sea-flight.mp4'];
const line = '../client/tools/web/line.mjs';
const digest = file => createHash('sha256').update(fs.readFileSync(file)).digest('hex');
registerLocale('zh-CN', 'site', strings);

function size(bytes) {
  return Math.ceil(bytes / 1048576) + ' MiB';
}

// The installer download follows the browser edition's rules for bad lines. Its import points
// into the source tree and gets the published address here, with a version like all the others.
export function scripts() {
  const transfer = fs.readFileSync(path.join(site, 'transfer.mjs'), 'utf8');
  if (!transfer.includes(line)) throw Error('Missing import of the connection rules');
  return new Map([
    ['line.mjs', fs.readFileSync(path.join(site, line), 'utf8')],
    ['transfer.mjs', transfer.replace(line, './line.mjs?v=' + digest(path.join(site, line)).slice(0, 16))],
  ]);
}

export function checkAndroid(meta) {
  if (meta.draft || meta.tag_name !== android.tag) throw Error('Unexpected Android release');
  const sums = android.sha256 + '  ' + apk + '\n';
  const expected = [
    [apk, android.bytes, android.sha256],
    [apk + '.sha256', Buffer.byteLength(sums), createHash('sha256').update(sums).digest('hex')],
  ];
  for (const [name, bytes, hash] of expected) {
    const file = meta.assets.find(a => a.name === name);
    if (!file || file.state !== 'uploaded' || file.size !== bytes || file.digest !== 'sha256:' + hash)
      throw Error('Missing or mismatched Android file ' + name);
  }
}

export function entry(pack, dir) {
  const {tag, files} = release;
  if (!/^client-v[\w.-]+$/.test(tag)) throw Error('Invalid release tag');
  if (!/^client-v[\w.-]+$/.test(android.tag) || !/^[0-9a-f]{64}$/.test(android.sha256) ||
      !/^\d+\.\d+\.\d+-preview\.\d+$/.test(android.version) ||
      !Number.isSafeInteger(android.bytes) || android.bytes <= 0) throw Error('Invalid Android metadata');
  const bytes = [...pack.pck.parts,...pack.wasm.parts].reduce((n, row) => n + row[1], 0);
  const download = repo + '/download/' + tag + '/';
  const data = {
    release: repo + '/tag/' + tag,
    styleId: digest(path.join(site, 'entry.css')).slice(0, 16),
    scriptId: createHash('sha256').update(scripts().get('transfer.mjs')).digest('hex').slice(0, 16),
    version: t(pack.version ? 'site.webEdition' : 'site.version'),
    versionId: pack.version ? 'v' + pack.version : tag.slice(7).split('-')[0],
    loading: t('site.loading', {size:size(bytes)}),
    sums: download + 'SHA256SUMS',
    androidUrl: repo + '/download/' + android.tag + '/' + apk,
    androidName: apk,
    androidSize: size(android.bytes),
    androidVersion: android.version,
  };
  // Plain local builds and old releases retain the original GitHub links.
  for (const kind of ['windows', 'macos', 'android']) {
    const hash = kind === 'android' ? android.sha256 : files[kind].sha256;
    const plan = dir && path.join(dir,'downloads',hash+'.json');
    data[kind+'Sha'] = hash;
    const ready = plan && fs.existsSync(plan);
    data[kind+'Plan'] = ready ? digest(plan) : '';
    data[kind+'PlanSize'] = ready ? String(fs.statSync(plan).size) : '';
  }
  for (const key of ['macos', 'windows']) {
    data[key] = download + 'majo-' + key + '.zip';
    data[key+'Size'] = size(files[key].bytes);
  }
  return fs.readFileSync(path.join(site, 'index.html'), 'utf8').replace(/{{(\w+)}}/g, (_, key) => {
    if (!Object.hasOwn(data,key) && !has('site.'+key)) throw Error('Missing text ' + key);
    return (data[key] ?? t('site.'+key)).replaceAll('&','&amp;').replaceAll('"','&quot;')
      .replaceAll('<','&lt;').replaceAll('>','&gt;');
  });
}

export function stage(dir, pack) {
  for (const file of assets) fs.copyFileSync(path.join(site,file), path.join(dir,file));
  for (const [file, text] of scripts()) fs.writeFileSync(path.join(dir,file), text);
  fs.writeFileSync(path.join(dir,'client-update.json'), migrationFeed());
  fs.writeFileSync(path.join(dir,'client-update-v2.json'), feed());
  fs.writeFileSync(path.join(dir,'index.html'), entry(pack, dir));
}

export function checkEntry(dir, pack) {
  if (fs.readFileSync(path.join(dir,'client-update.json'),'utf8') !== migrationFeed())
    throw Error('Incorrect v1 migration feed');
  if (fs.readFileSync(path.join(dir,'client-update-v2.json'),'utf8') !== feed())
    throw Error('The update feed does not match the published downloads');
  if (fs.readFileSync(path.join(dir,'index.html'), 'utf8') !== entry(pack, dir))
    throw Error('Stale landing page or download links');
  for (const file of assets) {
    if (!fs.readFileSync(path.join(dir,file)).equals(fs.readFileSync(path.join(site,file))))
      throw Error('Wrong landing asset ' + file);
  }
  for (const [file, text] of scripts()) {
    if (fs.readFileSync(path.join(dir,file),'utf8') !== text) throw Error('Wrong landing script ' + file);
  }
}

// Check the exact binary before extraction. Desktop links and Pages use the same release.
if (path.resolve(process.argv[1] || '') === fileURLToPath(import.meta.url)) {
  const [target, archive] = process.argv.slice(2);
  if (target === 'migration') {
    const meta = JSON.parse(fs.readFileSync(archive, 'utf8'));
    const expected = JSON.parse(Buffer.from(JSON.parse(migrationFeed()).data, 'base64'));
    if (meta.draft || meta.tag_name !== expected.tag || meta.target_commitish !== expected.commit)
      throw Error('Wrong migration metadata');
    for (const [kind, file] of Object.entries(expected.files)) {
      if (!meta.assets.some(a => a.name === 'majo-'+kind+'.zip' && a.state === 'uploaded' &&
          a.size === file.bytes && a.digest === 'sha256:'+file.sha256)) throw Error('Wrong migration asset '+kind);
    }
    process.exit(0);
  }
  if (target === 'metadata') {
    feed();
    const meta = JSON.parse(fs.readFileSync(archive, 'utf8'));
    if (meta.draft || meta.tag_name !== release.tag || meta.target_commitish !== release.commit)
      throw Error('Unexpected release or source commit');
    if (android.tag === release.tag) checkAndroid(meta);
    for (const [kind, file] of Object.entries(release.files)) {
      const asset = meta.assets.find(a => a.name === 'majo-' + kind + '.zip');
      if (!asset || asset.state !== 'uploaded' || asset.size !== file.bytes || asset.digest !== 'sha256:' + file.sha256)
        throw Error('Missing or mismatched preview for ' + kind);
    }
    if (!meta.assets.some(a => a.name === 'SHA256SUMS' && a.state === 'uploaded'))
      throw Error('Missing checksums');
    process.exit(0);
  }
  const expected = target === 'android' ? android : release.files[target];
  if (!expected || fs.statSync(archive).size !== expected.bytes) throw Error('Wrong archive size');
  const hash = createHash('sha256');
  for await (const data of fs.createReadStream(archive)) hash.update(data);
  if (hash.digest('hex') !== expected.sha256) throw Error('Wrong digest for ' + target);
  console.log('Verified', target === 'android' ? android.tag : release.tag, target);
}
