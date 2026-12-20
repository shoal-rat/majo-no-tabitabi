import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {gzipSync} from 'node:zlib';
import {verify, verifySite, stageRelease} from './client-web.mjs';
import {checkAndroid} from './entry.mjs';

const android = JSON.parse(fs.readFileSync(new URL('../site/android.json', import.meta.url), 'utf8'));
const apk = 'majo-android-arm64.apk';

const sha = data => createHash('sha256').update(data).digest('hex');

test('Android preview requires a matching published APK and checksum', () => {
  const sums = android.sha256 + '  ' + apk + '\n';
  const assets = [
    {name:apk, state:'uploaded', size:android.bytes, digest:'sha256:' + android.sha256},
    {name:apk + '.sha256', state:'uploaded', size:Buffer.byteLength(sums), digest:'sha256:' + sha(sums)},
  ];
  const meta = {tag_name:android.tag, draft:false, assets};
  checkAndroid(meta);
  assert.throws(() => checkAndroid({...meta, draft:true}), /Unexpected/);
  assert.throws(() => checkAndroid({...meta, tag_name:'other'}), /Unexpected/);
  for (const file of assets) {
    assert.throws(() => checkAndroid({...meta, assets:[file]}), /Missing/);
    for (const change of [{size:1}, {state:'starter'}, {digest:'sha256:' + sha('incorrect')}]) {
      const bad = assets.map(a => a === file ? {...a, ...change} : a);
      assert.throws(() => checkAndroid({...meta, assets:bad}), /mismatched/);
    }
  }
});

test('verify the client artifact before replacing the public site', t => {
  fs.mkdirSync('.tmp', {recursive:true});
  const dir = fs.mkdtempSync('.tmp/check-site-');
  t.after(() => fs.rmSync(dir, {recursive:true,force:true}));
  const write = (name, data) => {
    const file = path.join(dir,name);
    fs.mkdirSync(path.dirname(file), {recursive:true});
    fs.writeFileSync(file,data);
  };
  write('index.html','<html></html>');
  assert.throws(() => verify(dir), /manifest/);
  const runtime = 'engine-0123456789abcdef0123';
  for (const f of ['index.js','index.audio.worklet.js','index.audio.position.worklet.js',
    'host.mjs','launch.mjs','download.mjs','text.mjs']) write(runtime+'/'+f,'/* runtime */');
  const a = Buffer.from('untouched');
  const b = Buffer.from('compressed'.repeat(80));
  const packed = gzipSync(b);
  const first = [sha(a),a.length,a.length];
  const second = [sha(packed),packed.length,b.length];
  const pack = {runtime,
    pck:{sha256:sha(Buffer.concat([a,b])),bytes:a.length+b.length,parts:[first,second]},
    wasm:{sha256:sha(b),bytes:b.length,parts:[second]}};
  const index = () => write('index.html','<script id="build" type="application/json">'+JSON.stringify(pack)+'</script>');
  index();
  write('pieces/'+first[0]+'.bin',a);
  write('pieces/'+second[0]+'.bin',packed);
  verify(dir);
  const root = path.join(dir, 'site');
  fs.mkdirSync(root);
  for (const file of fs.readdirSync(dir)) {
    if (file !== 'site') fs.cpSync(path.join(dir,file), path.join(root,'play',file), {recursive:true});
  }
  // Pages starts with an already signed archive, including its old inline style.
  const play = path.join(root, 'play');
  const oldStyle = '<style>#arrival{background:url(journey.webp)}</style>';
  const body = '<main id="arrival"></main>' + fs.readFileSync(path.join(play,'index.html'),'utf8');
  write('site/play/index.html', oldStyle + body);
  write('site/play/journey.webp', 'previous artwork');
  write('site/play/pieces/' + first[0] + '.bin', 'corrupt');
  assert.throws(() => stageRelease(root), /Corrupt/);
  assert.equal(fs.readFileSync(path.join(play,'index.html'),'utf8'), oldStyle + body);
  write('site/play/pieces/' + first[0] + '.bin', a);
  stageRelease(root);
  const art = fs.readFileSync(new URL('../docs/images/city-bank.webp', import.meta.url));
  const styled = fs.readFileSync(path.join(play,'index.html'),'utf8');
  assert.deepEqual(fs.readFileSync(path.join(play,'journey.webp')), art);
  assert.ok(styled.endsWith('</style>' + body));
  assert.ok(styled.includes('url(journey.webp?v=' + sha(art).slice(0,16) + ')'));
  assert.doesNotMatch(styled, /@@JOURNEY@@|url\(journey\.webp\)/);
  write('site/play/journey.webp', 'stale');
  assert.throws(() => verifySite(root), /loading art/);
  write('site/play/journey.webp', art);
  write('site/play/index.html', oldStyle + body);
  assert.throws(() => verifySite(root), /loading art/);
  write('site/play/index.html', styled);
  stageRelease(root);
  assert.equal(fs.readFileSync(path.join(play,'index.html'),'utf8'), styled);
  const home = fs.readFileSync(path.join(root,'index.html'),'utf8');
  const prior = JSON.stringify(pack);
  pack.version = '8.7.6';
  write('site/play/index.html', styled.replace(prior, JSON.stringify(pack)));
  stageRelease(root);
  const updated = fs.readFileSync(path.join(root,'index.html'),'utf8');
  assert.match(updated, /v8\.7\.6/);
  const downloadLinks = html => html.match(/<a class="file\b[^>]+>/g);
  assert.deepEqual(downloadLinks(updated), downloadLinks(home));
  delete pack.version;
  write('site/play/index.html', styled);
  stageRelease(root);
  assert.match(home, /href="\.\/play\/"/);
  assert.equal((home.match(/<a class="file\b/g) || []).length, 3);
  assert.doesNotMatch(home, /type="radio"|id="(?:routes|direct-file)"/);
  assert.match(home, /id="pause-transfer"/);
  assert.match(home, /<video [^>]*muted loop playsinline[^>]*poster="\.\/sea\.webp"[^>]*data-src="\.\/sea-flight\.mp4"/);
  const film = fs.readFileSync(path.join(root, 'sea-flight.mp4'));
  assert.equal(film.toString('ascii', 4, 8), 'ftyp');
  assert.ok(film.indexOf('moov') > 0 && film.indexOf('moov') < film.indexOf('mdat'), 'fast-start movie');
  write('site/sea-flight.mp4', 'stale');
  assert.throws(() => verifySite(root), /Wrong landing asset/);
  stageRelease(root);
  for (const platform of ['windows','macos'])
    assert.ok(home.includes('/majo-' + platform + '.zip'));
  assert.doesNotMatch(home, /\.bin|\.wasm|engine-|{{/);
  const compat = JSON.parse(fs.readFileSync(path.join(root,'client-update.json'), 'utf8'));
  const old = JSON.parse(Buffer.from(compat.data,'base64'));
  assert.equal(old.kind,'migration');
  assert.equal(old.serial,4);
  for (const name of ['macos','windows']) assert.ok(old.files[name].bytes < 24*1048576);
  write('site/client-update.json', '{}');
  assert.throws(() => verifySite(root), /migration feed/);
  stageRelease(root);
  const feed = JSON.parse(fs.readFileSync(path.join(root,'client-update-v2.json'), 'utf8'));
  const release = JSON.parse(Buffer.from(feed.data,'base64').toString('utf8'));
  assert.ok(home.includes('/download/'+release.tag+'/majo-windows.zip'));
  assert.equal(release.files.macos.sha256.length,64);
  assert.ok(!Object.hasOwn(release.files, 'android'));
  const url = 'https://github.com/shoal-rat/majo-no-tabitabi/releases/download/' + android.tag + '/' + apk;
  assert.ok(home.includes('href="' + url + '"'));
  assert.ok(home.includes('href="' + url + '.sha256"'));
  assert.ok(home.includes(android.version));
  write('site/client-update-v2.json', JSON.stringify({...feed,signature:'bad'}));
  assert.throws(() => verifySite(root), /update feed/);
  verifySite(root, true);
  write('site/index.html', home.replace('./play/', './stale/'));
  assert.throws(() => verifySite(root), /Stale/);
  verifySite(root, true);
  verifySite(root);
  // Coverage is necessary but not sufficient. A valid permutation with the
  // wrong content must fail against the export's independent whole-PCK hash.
  const plain = pack.pck;
  pack.pck = {bytes:6, sha256:sha(Buffer.concat([b.subarray(1,5), a.subarray(2,4)])),
    parts:[[...first, [[2,4,2]]], [...second, [[1,0,4]]]]};
  index();
  verify(dir);
  pack.pck.parts[0][3][0][1] = 3;
  index();
  assert.throws(() => verify(dir), /Invalid part layout/);
  pack.pck.parts[0][3][0] = [1,4,2];
  index();
  assert.throws(() => verify(dir), /Invalid pck/);
  pack.pck = plain;
  pack.pck.parts.reverse();
  index();
  assert.throws(() => verify(dir), /Invalid pck/);
  pack.pck.parts.reverse();
  index();
  write('pieces/'+second[0]+'.bin',Buffer.alloc(packed.length));
  assert.throws(() => verify(dir), /Corrupt/);
  first[0] = '../forbidden';
  index();
  assert.throws(() => verify(dir), /Invalid part/);
});

test('accelerated archive reuses compressed and decoded bytes and rejects invalid output', async () => {
  const {reconstruct} = await import('../site/transfer.mjs');
  const raw = Buffer.from('rain and sunlight'.repeat(60));
  const gzip = gzipSync(raw);
  const extra = Buffer.from('verified header');
  const output = Buffer.concat([extra, raw.subarray(5,400), gzip]);
  const plan = {
    name:'majo-android-arm64.apk', bytes:output.length, step:4194304,
    hashes:[sha(output)],
    parts:[
      [sha(gzip), gzip.length, raw.length, [[5,extra.length,395]]],
      [sha(extra), extra.length, 0, [[0,0,extra.length]]],
      [sha(gzip), gzip.length, gzip.length, [[0,extra.length+395,gzip.length]]],
    ],
  };
  const makeCache = (name, data) => ({
    match:async url => {
      assert.equal(url, 'https://example.test/a/' + name + '/' + sha(data) + '.bin');
      return new Response(data);
    }
  });
  const options = {base:'https://example.test/a/', slots:2, signal:new AbortController().signal,
    stores:{web:makeCache('play/pieces',gzip),extra:makeCache('downloads',extra)}, update() {}};
  const blob = await reconstruct(plan, options);
  assert.equal(blob.type, 'application/vnd.android.package-archive');
  assert.deepEqual(Buffer.from(await blob.arrayBuffer()), output);
  await assert.rejects(reconstruct({...plan,hashes:[sha(raw)]}, options), /Output digest/);
  const bad = structuredClone(plan);
  bad.parts[1][3][0][1] = 1;
  await assert.rejects(reconstruct(bad, options), /Coverage/);
  const aborted = new AbortController();
  aborted.abort();
  await assert.rejects(reconstruct(plan, {...options,signal:aborted.signal}), {name:'AbortError'});
});
