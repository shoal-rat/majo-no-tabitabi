import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';
import {registerLocale, t, has} from '../src/core/i18n.js';
import strings from '../src/locales/zh-CN/site.js';
import {feed} from './update-feed.mjs';

const site = fileURLToPath(new URL('../site/', import.meta.url));
const release = JSON.parse(fs.readFileSync(path.join(site, 'release.json'), 'utf8'));
const repo = 'https://github.com/shoal-rat/majo-no-tabitabi/releases';
const assets = ['entry.css', 'sea.webp'];
registerLocale('zh-CN', 'site', strings);

function size(bytes) {
  return Math.ceil(bytes / 1048576) + ' MiB';
}

export function entry(pack) {
  const {tag, files} = release;
  if (!/^client-v[\w.-]+$/.test(tag)) throw Error('Invalid release tag');
  const bytes = [...pack.pck.parts,...pack.wasm.parts].reduce((n, row) => n + row[1], 0);
  const download = repo + '/download/' + tag + '/';
  const data = {
    release: repo + '/tag/' + tag,
    versionId: tag.slice(7).split('-')[0],
    loading: t('site.loading', {size:size(bytes)}),
    sums: download + 'SHA256SUMS',
  };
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
  fs.writeFileSync(path.join(dir,'client-update.json'), feed());
  fs.writeFileSync(path.join(dir,'index.html'), entry(pack));
}

export function checkEntry(dir, pack) {
  if (fs.readFileSync(path.join(dir,'client-update.json'),'utf8') !== feed())
    throw Error('The update feed does not match the published downloads');
  if (fs.readFileSync(path.join(dir,'index.html'), 'utf8') !== entry(pack))
    throw Error('Stale landing page or download links');
  for (const file of assets) {
    if (!fs.readFileSync(path.join(dir,file)).equals(fs.readFileSync(path.join(site,file))))
      throw Error('Wrong landing asset ' + file);
  }
}

// Check the exact binary before extraction. Desktop links and Pages use the same release.
if (path.resolve(process.argv[1] || '') === fileURLToPath(import.meta.url)) {
  const [target, archive] = process.argv.slice(2);
  if (target === 'metadata') {
    feed();
    const meta = JSON.parse(fs.readFileSync(archive, 'utf8'));
    if (meta.draft || meta.tag_name !== release.tag || meta.target_commitish !== release.commit)
      throw Error('Unexpected release or source commit');
    for (const [kind, file] of Object.entries(release.files)) {
      const asset = meta.assets.find(a => a.name === 'majo-' + kind + '.zip');
      if (!asset || asset.state !== 'uploaded' || asset.size !== file.bytes || asset.digest !== 'sha256:' + file.sha256)
        throw Error('Missing or mismatched preview for ' + kind);
    }
    if (!meta.assets.some(a => a.name === 'SHA256SUMS' && a.state === 'uploaded'))
      throw Error('Missing checksums');
    process.exit(0);
  }
  const expected = release.files[target];
  if (!expected || fs.statSync(archive).size !== expected.bytes) throw Error('Wrong archive size');
  const hash = createHash('sha256');
  for await (const data of fs.createReadStream(archive)) hash.update(data);
  if (hash.digest('hex') !== expected.sha256) throw Error('Wrong digest for ' + target);
  console.log('Verified', release.tag, target);
}
