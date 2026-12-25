// A bad line from end to end: the generated shell and the real loader in a browser, over HTTP/2,
// behind connections of very different speed which end without notice. The first one goes silent for
// good while both sides still believe in it, as long-distance lines do. The later ones hang up.
// The game has to come up without anyone touching the page. Only Godot and the payload are replaced.
//   node tools/web/slow_smoke.mjs [builds/web] [picture folder] [--worst] [--limit=seconds]
// Uses the same PW/BIN settings as smoke.mjs, BROWSER=webkit for the other engine.
// A browser takes 20 seconds to give up a silent connection. With --worst they all go silent and
// have a twentieth of the speed. That is meant for comparing two loaders over some minutes.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import {createSecureServer} from 'node:http2';
import {createRequire} from 'node:module';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';

const browsers = createRequire(import.meta.url)(process.env.PW || 'playwright');
const [dir = 'builds/web', out] = process.argv.slice(2).filter(a => !a.startsWith('--'));
const site = path.resolve(dir), worst = process.argv.includes('--worst');
const limit = 1000 * Number(process.argv.find(a => a.startsWith('--limit='))?.slice(8) ?? 55);
const speed = worst ? 1e5 : 2e6;
let seed = 20261225;
const random = () => {
    seed = seed + 0x6d2b79f5 | 0;
    let x = Math.imul(seed ^ seed >>> 15, 1 | seed);
    x = x + Math.imul(x ^ x >>> 7, 61 | x) ^ x;
    return ((x ^ x >>> 14) >>> 0) / 4294967296;
};

const kind = process.env.BROWSER || 'chromium';
const pieces = new Map();
function spec(count) {
    const parts = [];
    let bytes = 0;
    for (let i = 0; i < count; i++) {
        const data = Buffer.alloc(4 * Math.floor((worst ? 75e3 : 225e3) + random() * (worst ? 15e4 : 375e3)));
        for (let k = 0; k < data.length; k += 4) data.writeUInt32LE(random() * 4294967296 >>> 0, k);
        const key = createHash('sha256').update(data).digest('hex');
        pieces.set(key, data);
        parts.push([key, data.length, data.length]);
        bytes += data.length;
    }
    return {bytes, parts};
}
const wasm = spec(1), pck = spec(14), total = wasm.bytes + pck.bytes;
const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8').replace(
    /(<script id="build" type="application\/json">)([^<]+)/,
    (_, tag, json) => tag + JSON.stringify({runtime:JSON.parse(json).runtime, wasm, pck}));
const engine = `window.bindMajoEngine = () => class {
    static getMissingFeatures() { return []; }
    async init() {}
    copyToFS(name, bytes) { window.received = bytes.length; }
    async start() { window.MajoWeb.ready('title', 'low'); }
};`;

const keys = fs.mkdtempSync(path.join(os.tmpdir(), 'majo-line-'));
execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=localhost',
    '-keyout', path.join(keys, 'key.pem'), '-out', path.join(keys, 'cert.pem')], {stdio:'ignore'});
const server = createSecureServer({key:fs.readFileSync(path.join(keys, 'key.pem')), cert:fs.readFileSync(path.join(keys, 'cert.pem'))});
fs.rmSync(keys, {recursive:true});

const lines = new Map(), jobs = new Set();
let opened = 0, silent = 0, cut = 0, sent = 0, asked = 0, resumed = 0;
server.on('stream', (stream, headers) => {
    stream.on('error', () => {});
    const name = headers[':path'].split('?')[0].slice('/island/'.length);
    const send = (type, body) => { stream.respond({':status':200, 'content-type':type}); stream.end(body); };
    if (name === '') return send('text/html;charset=utf-8', html);
    if (name.endsWith('/index.js')) return send('text/javascript', engine);
    if (/^engine-[0-9a-f]+\/\w+\.mjs$/.test(name)) return send('text/javascript', fs.readFileSync(path.join(site, name)));
    const data = pieces.get(name.slice(7, -4));
    if (!data) { stream.respond({':status':404}); return stream.end(); }
    const from = Number(headers.range?.match(/^bytes=(\d+)-$/)[1] ?? 0);
    asked++;
    if (from) resumed++;
    stream.respond({':status':from ? 206 : 200, 'content-type':'application/octet-stream', 'content-length':data.length - from,
        ...(from ? {'content-range':`bytes ${from}-${data.length - 1}/${data.length}`} : {})});
    const job = {stream, data, at:from, line:lines.get(stream.session.socket.remotePort)};
    jobs.add(job);
    stream.on('close', () => jobs.delete(job));
});
await new Promise(done => server.listen(0, '127.0.0.1', done));

// The door passes everything on until its connection is due. From then on nothing gets through,
// not even the answer to a ping, while both ends still believe in an open connection.
const door = net.createServer(client => {
    const far = net.connect(server.address().port, '127.0.0.1');
    const one = {dead:false, left:(worst ? 3e5 : 3e6) + random() * (worst ? 9e5 : 6e6)};
    one.close = () => { one.dead = true; client.destroy(); far.destroy(); };
    opened++;
    far.on('connect', () => lines.set(far.localPort, one));
    client.on('data', b => { if (!one.dead) far.write(b); });
    far.on('data', b => { if (!one.dead) client.write(b); });
    for (const s of [client, far]) s.on('error', one.close).on('close', one.close);
});
// The pieces on a connection share its speed. Nothing piles up in front of the slow line.
// Next to a living fast connection any other one only gets a twentieth.
let together = 0;
const beat = setInterval(() => {
    const live = [...jobs].filter(j => !j.line.dead && !j.stream.destroyed);
    for (const {line} of live) line.speed ??= [...lines.values()].some(l => !l.dead && l.speed === speed) ? speed / 20 : speed;
    together = Math.max(together, new Set(live.map(j => j.line)).size);
    for (const job of live) {
        const share = job.line.speed / 25 / live.filter(j => j.line === job.line).length;
        const part = job.data.subarray(job.at, job.at + Math.ceil(share));
        job.stream.write(part);
        job.at += part.length;
        job.line.left -= part.length;
        sent += part.length;
        if (job.at < job.data.length) continue;
        job.stream.end();
        jobs.delete(job);
    }
    for (const line of new Set(live.map(j => j.line))) {
        if (line.left > 0) continue;
        if (worst || !silent) {
            line.dead = true;
            silent++;
        } else {
            line.close();
            cut++;
        }
    }
}, 40);
await new Promise(done => door.listen(0, '127.0.0.1', done));

const browser = await browsers[kind].launch({headless:true, executablePath:process.env.BIN,
    args:kind === 'chromium' ? ['--mute-audio'] : []});
let verdict = 'time is up';
const rows = [], t0 = Date.now(), seconds = () => ((Date.now() - t0) / 1000).toFixed(0);
try {
    const page = await (await browser.newContext({ignoreHTTPSErrors:true, viewport:{width:1280, height:720}})).newPage();
    await page.addInitScript(() => { HTMLCanvasElement.prototype.getContext = () => ({}); });
    await page.goto(`https://localhost:${door.address().port}/island/`, {waitUntil:'commit'});
    let next = 0;
    while (Date.now() - t0 < limit) {
        const now = await page.evaluate(() => ({failed:document.getElementById('arrival')?.classList.contains('failed'),
            playing:document.documentElement.classList.contains('playing'),
            percent:document.getElementById('percent')?.textContent})).catch(() => ({}));
        if (Date.now() - t0 >= next) { rows.push(seconds() + ' s ' + now.percent); next += limit / 10; }
        if (now.playing) { verdict = 'playing'; break; }
        if (now.failed) { verdict = 'stopped, waiting for the player'; break; }
        await page.waitForTimeout(250);
    }
    if (out) { fs.mkdirSync(out, {recursive:true}); await page.screenshot({path:path.join(out, 'line.png')}); }
    rows.push(seconds() + ' s ' + verdict);
    console.log(rows.join(' · '));
    console.log(`pack ${(total/1e6).toFixed(1)} MB, sent ${(sent/1e6).toFixed(1)} MB in ${asked} requests, ${resumed} of them for a rest;`,
        `connections ${opened}, ${together} at a time, gone silent ${silent}, cut ${cut}`);
    assert.equal(verdict, 'playing');
    assert.equal(await page.evaluate(() => window.received), pck.bytes);
    assert.ok(silent && silent + cut > 2, 'the line has to break for this to mean anything');
    if (kind === 'chromium') assert.ok(together > 1, 'requests without credentials have their own connection');
    assert.ok(sent < total * 1.1, 'received bytes are not fetched twice');
    console.log('PASS');
} finally {
    await browser.close();
    clearInterval(beat);
    for (const line of lines.values()) line.close();
    door.close();
    server.close();
}
process.exit();
