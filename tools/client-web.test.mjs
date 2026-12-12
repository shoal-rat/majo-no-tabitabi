import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {gzipSync} from 'node:zlib';
import {verify, verifySite} from './client-web.mjs';

const sha = data => createHash('sha256').update(data).digest('hex');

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
  verifySite(root, true);
  const home = fs.readFileSync(path.join(root,'index.html'),'utf8');
  assert.match(home, /href="\.\/play\/"/);
  for (const platform of ['windows','macos'])
    assert.ok(home.includes('/majo-' + platform + '.zip'));
  assert.doesNotMatch(home, /\.bin|\.wasm|engine-|{{/);
  const feed = JSON.parse(fs.readFileSync(path.join(root,'client-update.json'), 'utf8'));
  const release = JSON.parse(Buffer.from(feed.data,'base64').toString('utf8'));
  assert.ok(home.includes('/download/'+release.tag+'/majo-windows.zip'));
  assert.equal(release.files.macos.sha256.length,64);
  write('site/client-update.json', JSON.stringify({...feed,signature:'bad'}));
  assert.throws(() => verifySite(root), /update feed/);
  verifySite(root, true);
  write('site/index.html', home.replace('./play/', './stale/'));
  assert.throws(() => verifySite(root), /Stale/);
  verifySite(root, true);
  verifySite(root);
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
