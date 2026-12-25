import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {gzipSync} from 'node:zlib';
import {connect} from './line.mjs';
import {assemble, cacheFor, digest, prune} from './download.mjs';
import {reconstruct} from '../../../site/transfer.mjs';

const plain = Buffer.from('a meadow before dawn');
const raw = Buffer.from('a cold breeze across the river '.repeat(200));
const zipped = gzipSync(raw);
const a = [await digest(plain), plain.length, plain.length];
const b = [await digest(zipped), zipped.length, raw.length];
const pack = {bytes:plain.length + raw.length, parts:[a, b]};
const small = {bytes:plain.length, parts:[a]};
const joined = Buffer.concat([plain, raw]);
const compare = (bytes, expected = joined) => assert.deepEqual(Buffer.from(bytes), expected);

// Real HTTP bodies exercise streaming, aborts, decompression and retry backoff.
async function fixture(t, handler) {
    const requests = [], ranges = [];
    const srv = createServer((req, res) => {
        const key = req.url.split('/').at(-1).split('.')[0];
        requests.push(key);
        ranges.push(req.headers.range);
        handler(key, res, requests.length, req);
    });
    await new Promise(resolve => srv.listen(0, '127.0.0.1', resolve));
    t.after(() => { srv.closeAllConnections(); srv.close(); });
    const base = new URL('http://127.0.0.1:' + srv.address().port + '/game/');
    const db = new Map();
    const cache = {
        match: key => db.get(key)?.clone(),
        put: (key, value) => db.set(key, value),
        delete: key => db.delete(key.url || key),
        keys: () => Array.from(db.keys(), url => ({url})),
    };
    const states = [], counts = [];
    const options = {base, cache, backoff:2, report:(i, n, state) => { states.push(state); counts.push(n); }};
    return {options, db, requests, ranges, states, counts};
}
// Answers like the published site: the rest of a file when asked for it.
function rest(res, body, range, end = body.length) {
    const from = Number(range?.match(/^bytes=(\d+)-$/)[1] ?? 0);
    res.writeHead(range ? 206 : 200, {'Content-Length':body.length - from,
        ...(range ? {'Content-Range':`bytes ${from}-${body.length - 1}/${body.length}`} : {})});
    if (end === body.length) res.end(body.subarray(from));
    else res.write(body.subarray(from, end), () => setTimeout(() => res.destroy(), 5));
}
const pause = ms => new Promise(done => setTimeout(done, ms));
async function plainPieces(count) {
    const list = await Promise.all(Array.from({length:count}, async (_, n) => {
        const body = Buffer.alloc(20, n + 1);
        return {body, key:await digest(body)};
    }));
    return {list, whole:Buffer.concat(list.map(p => p.body)), spec:{bytes:20 * count, parts:list.map(p => [p.key, 20, 20])}};
}
// One byte at a time, so the connection is alive for as long as it takes.
function drip(res, body, ms, at = 0, done = () => {}) {
    if (at) res.write(body.subarray(0, at));
    const timer = setInterval(() => {
        res.write(body.subarray(at, ++at));
        if (at < body.length && !res.destroyed) return;
        clearInterval(timer);
        done();
        res.end();
    }, ms);
}
// One piece after the other.
const single = () => ({...connect(1, {backoff:2}), workers:1});
const climbs = counts => counts.every((n, i) => !i || n >= counts[i-1]);

test('a web revision reads verified plain and gzip slices once, even on a warm upgrade', async t => {
    const {options, requests, states} = await fixture(t, (key, res) => res.end(key === b[0] ? zipped : plain));
    compare(await assemble(small, options), plain);
    const revised = {bytes:14, parts:[
        [...b, [[2, 0, 5], [2, 9, 5]]],
        [...a, [[3, 5, 4]]],
    ]};
    const expected = Buffer.concat([raw.subarray(2, 7), plain.subarray(3, 7), raw.subarray(2, 7)]);
    compare(await assemble(revised, options), expected);
    compare(await assemble(revised, options), expected);
    assert.deepEqual(requests, [a[0], b[0]]);
    assert.equal(states.filter(s => s === 'cache').length, 3);
});

test('reject holes, overlaps, mixed layouts and out-of-bounds copies before fetching', async t => {
    const {options, requests} = await fixture(t, (_, res) => res.end(plain));
    for (const ranges of [[], null, [[0, 0, 3]], [[0, 0, 2], [1, 1, 2]], [[0, 1, 4]],
        [[plain.length - 1, 0, 4]], [[-1, 0, 4]], [[0.5, 0, 4]], [[0, 0, 4], [0, 4, 0]], [[0, 0]]]) {
        await assert.rejects(assemble({bytes:4, parts:[[...a, ranges]]}, options), /manifest/);
    }
    await assert.rejects(assemble({...pack, parts:[a,[...b, [[0, plain.length, raw.length]]]]}, options), /manifest/);
    assert.equal(requests.length, 0);
});

test('parallel completion keeps pack order, including gzip and raw chunks', async t => {
    const {options, requests, db, states} = await fixture(t, (key, res) => {
        if (key === b[0]) res.end(zipped);
        else setTimeout(() => res.end(plain), 35);
    });
    compare(await assemble(pack, options));
    compare(await assemble(pack, options));
    assert.equal(requests.length, 2);
    assert.equal(states.filter(s => s === 'cache').length, 2);
    const first = new URL('pieces/' + a[0] + '.bin', options.base).href;
    db.set(first, new Response(Buffer.alloc(plain.length)));
    compare(await assemble(pack, options));
    assert.equal(requests.length, 3);
    assert.equal(requests.at(-1), a[0]);
    await prune(options.cache, options.base, [small]);
    assert.deepEqual([...db.keys()], [first]);
});

test('retry 503, same-size corruption and truncation without caching them', async t => {
    const {options, states, db} = await fixture(t, (_, res, n) => {
        if (n === 1) res.writeHead(503).end();
        else if (n === 2) res.end(Buffer.alloc(plain.length));
        else if (n === 3) res.end(plain.subarray(1));
        else res.end(plain);
    });
    compare(await assemble(small, options), plain);
    assert.equal(states.filter(s => s === 'retry').length, 3);
    assert.equal(db.size, 1);
});

test('a body which stops mid-stream times out and only that chunk is asked for again', async t => {
    const {options, requests} = await fixture(t, (_, res, n) => {
        if (n === 1) res.write(plain.subarray(0, 5));
        else res.end(plain);
    });
    compare(await assemble(small, {...options, quiet:250}), plain);
    assert.equal(requests.length, 2);
});

test('a missing file stops immediately, next launch reuses the verified prefix', async t => {
    const {options, requests, db} = await fixture(t, (key, res, n) => {
        if (n === 2) res.writeHead(404).end();
        else res.end(key === a[0] ? plain : zipped);
    });
    await assert.rejects(assemble(pack, {...options, line:single()}), /404/);
    assert.equal(db.size, 1);
    compare(await assemble(pack, options));
    assert.deepEqual(requests, [a[0], b[0], b[0]]);
});

test('denied cache access and quota errors do not prevent play', async t => {
    const {options, requests} = await fixture(t, (key, res) => res.end(key === a[0] ? plain : zipped));
    const deny = () => { throw Error('denied'); };
    compare(await assemble(pack, {...options, cache:{match:deny, delete:deny, put:deny}}));
    compare(await assemble(pack, {...options, cache:null}));
    assert.equal(requests.length, 4);
});

test('an unresponsive browser cache cannot hold a verified transfer hostage', {timeout:3000}, async t => {
    const pending = () => new Promise(() => {});
    const {options} = await fixture(t, (key, res) => res.end(key === b[0] ? zipped : plain));
    const original = Object.getOwnPropertyDescriptor(globalThis, 'caches');
    Object.defineProperty(globalThis, 'caches', {configurable:true, value:{open:pending}});
    t.after(() => original ? Object.defineProperty(globalThis, 'caches', original) : delete globalThis.caches);
    assert.equal(await cacheFor(options.base, 20), null);
    for (const stalled of ['match','body','put','delete']) {
        let waits = 0;
        const halt = () => { waits++; return pending(); };
        const cache = {
            match: stalled === 'match' ? halt : () => {
                if (stalled === 'body') return {arrayBuffer:halt};
                if (stalled === 'delete') return new Response('bad bytes');
            },
            put: stalled === 'put' ? halt : () => {},
            delete: stalled === 'delete' ? halt : () => {},
        };
        compare(await assemble(pack, {...options, cache, line:single(), cacheTimeout:20}));
        assert.equal(waits, 1, stalled + ' did not impose a second timeout');
    }
});

test('abort stops the pending read and cancels retries', async t => {
    const controller = new AbortController();
    const {options, requests, db} = await fixture(t, (_, res) => {
        res.write(plain.subarray(0, 1));
        controller.abort(Error('cancelled'));
    });
    await assert.rejects(assemble(small, {...options, signal:controller.signal}), /cancelled/);
    assert.equal(requests.length, 1);
    assert.equal(db.size, 0);
});

test('oversize response respects the retry limit and cannot poison the cache', async t => {
    const {options, requests, db} = await fixture(t, (_, res) => res.end(Buffer.concat([plain, plain])));
    await assert.rejects(assemble(small, {...options, tries:2}));
    assert.equal(requests.length, 2);
    assert.equal(db.size, 0);
});

test('a piece cut off again and again goes on from the last byte', async t => {
    const cuts = [3, 8, 8, 13];
    const {options, ranges, counts, states} = await fixture(t, (_, res, n, req) =>
        rest(res, plain, req.headers.range, cuts[n-1]));
    compare(await assemble(small, options), plain);
    assert.deepEqual(ranges, [undefined, 'bytes=3-', 'bytes=8-', 'bytes=8-', 'bytes=13-']);
    assert.ok(climbs(counts), 'received bytes are never given back: ' + counts);
    assert.equal(states.filter(s => s === 'retry').length, 4);
});

test('without Range support the whole piece comes again but nothing is lost', async t => {
    const {options, requests, counts} = await fixture(t, (_, res, n) => {
        if (n > 2) return res.end(plain);
        res.writeHead(200, {'Content-Length':plain.length});
        res.write(plain.subarray(0, n === 1 ? 9 : 4), () => setTimeout(() => res.destroy(), 5));
    });
    compare(await assemble(small, options), plain);
    assert.equal(requests.length, 3);
    assert.ok(climbs(counts), String(counts));
});

test('a dead or overloaded line is waited out, however many tries it takes', {timeout:8000}, async t => {
    const {options, requests, states} = await fixture(t, (_, res, n) => {
        if (n < 5) return; // Silence: neither headers nor an end.
        if (n < 8) res.writeHead([503, 429, 408][n-5]).end();
        else if (n === 8) res.destroy();
        else res.end(plain);
    });
    compare(await assemble(small, {...options, quiet:25}), plain);
    assert.equal(requests.length, 9);
    assert.equal(states.filter(s => s === 'retry').length, 8);
});

test('a server which always takes long to answer gets the time it needs', {timeout:5000}, async t => {
    const {options, requests} = await fixture(t, (_, res) => setTimeout(() => res.end(plain), 104));
    compare(await assemble(small, {...options, quiet:20}), plain);
    assert.ok(requests.length < 9, String(requests.length));
});

test('a piece only waits for its turn while others on its connection get bytes', async t => {
    const {list, whole, spec} = await plainPieces(3);
    const {options, requests} = await fixture(t, (key, res) => {
        const {body} = list.find(p => p.key === key);
        res.writeHead(200, {'Content-Length':body.length});
        if (key === list[2].key) setTimeout(() => res.end(body), 380);
        else drip(res, body, 20);
    });
    compare(await assemble(spec, {...options, slots:3, quiet:200}), whole);
    assert.equal(requests.length, 3);
});

test('a piece that never gets its turn is asked for again while its connection lives', {timeout:5000}, async t => {
    const {list, whole, spec} = await plainPieces(2), lanes = watchLanes(t);
    let alive = true, early;
    const {options} = await fixture(t, (key, res, n, req) => {
        const {body} = list.find(p => p.key === key);
        if (req.headers.range) rest(res, body, req.headers.range);
        else if (key === list[0].key) drip(res, body, 60, 0, () => { alive = false; });
        else if (n > 2) {
            early = alive;
            res.end(body);
        }
    });
    compare(await assemble(spec, {...options, slots:2, quiet:150}), whole);
    assert.deepEqual(lanes[list[1].key], ['same-origin', 'omit']);
    assert.ok(early, 'the other piece is still on its way');
});

for (const [name, answer] of [['streams', (res, body) => drip(res, body, 4)], ['has long finished', (res, body) => res.end(body)]]) {
    test('a crawling connection carries the spare pieces until the good one has room: it ' + name, {timeout:5000}, async t => {
        const {list, whole, spec} = await plainPieces(6), lanes = watchLanes(t);
        const {options, ranges, states} = await fixture(t, (key, res, n, req) => {
            const {body} = list.find(p => p.key === key);
            if (req.headers.range) return rest(res, body, req.headers.range);
            res.writeHead(200, {'Content-Length':body.length});
            if (req.headers['x-lane'] === 'omit') drip(res, body, 150, 3);
            else answer(res, body);
        });
        const start = performance.now();
        compare(await assemble(spec, {...options, slots:2, quiet:400}), whole);
        assert.ok(performance.now() - start < 1800, 'a piece on the slow connection takes 2.5 seconds');
        const ways = list.map(p => lanes[p.key]);
        assert.deepEqual(ways.slice(0, 4).map(way => way[0]), ['same-origin', 'same-origin', 'omit', 'omit']);
        for (const way of ways) assert.ok(way.length < 3 && way.at(-1) === 'same-origin', String(way));
        const moved = ranges.filter(Boolean);
        assert.equal(moved.length, ways.filter(way => way.length > 1).length);
        for (const range of moved) assert.match(range, /^bytes=([3-9]|1\d)-$/, 'what the slow one brought is kept');
        assert.ok(!states.includes('retry'), 'nothing is wrong with a piece that moves');
    });
}

for (const [name, answer] of [['falls silent', () => {}], ['keeps breaking', res => res.destroy()]]) {
    test('the better connection loses its rank when it ' + name, {timeout:5000}, async t => {
        const {list, whole, spec} = await plainPieces(8);
        let good = 0, bad = 0;
        const {options} = await fixture(t, (key, res, n, req) => {
            const {body} = list.find(p => p.key === key), {range} = req.headers;
            // The other one needs a moment before its first byte, and gets it.
            if (req.headers['x-lane'] === 'omit') setTimeout(() => range ? rest(res, body, range) : drip(res, body, 3), 40);
            else if (++good < 4) res.end(body);
            else { bad++; answer(res); }
        });
        watchLanes(t);
        compare(await assemble(spec, {...options, slots:2, quiet:400, backoff:20}), whole);
        assert.ok(bad < 16, bad + ' requests in vain');
    });
}

test('the main load follows the faster connection', {timeout:5000}, async t => {
    const {list, whole, spec} = await plainPieces(20), lanes = watchLanes(t);
    const {options} = await fixture(t, (key, res, n, req) => {
        const {body} = list.find(p => p.key === key);
        if (req.headers.range) return rest(res, body, req.headers.range);
        res.writeHead(200, {'Content-Length':body.length});
        drip(res, body, req.headers['x-lane'] === 'omit' ? 2 : 100);
    });
    const start = performance.now();
    compare(await assemble(spec, {...options, slots:3, quiet:200}), whole);
    assert.ok(performance.now() - start < 1500, 'one piece on the slow connection takes two seconds');
    const slow = Object.values(lanes).flat().filter(lane => lane === 'same-origin').length;
    assert.ok(slow < 9, slow + ' requests on the slow connection');
});

test('a piece without the end of its answer is complete all the same', async t => {
    const {options, requests, db} = await fixture(t, (_, res) => res.write(plain));
    compare(await assemble(small, {...options, quiet:60}), plain);
    assert.equal(requests.length, 1);
    assert.equal(db.size, 1);
});

test('a digest that fails after a resumed piece throws every byte away', async t => {
    const {options, ranges, counts} = await fixture(t, (_, res, n, req) => {
        if (n === 1) rest(res, Buffer.from(plain).fill(42), req.headers.range, 6);
        else rest(res, plain, req.headers.range);
    });
    compare(await assemble(small, options), plain);
    assert.deepEqual(ranges, [undefined, 'bytes=6-', undefined]);
    assert.ok(counts.includes(0));
});

test('a server that refuses the rest gets asked for the whole piece', async t => {
    const {options, ranges} = await fixture(t, (_, res, n, req) => {
        if (req.headers.range) res.writeHead(416).end();
        else rest(res, plain, undefined, n === 1 ? 6 : undefined);
    });
    compare(await assemble(small, options), plain);
    assert.deepEqual(ranges, [undefined, 'bytes=6-', undefined]);
});

test('foreign pages and other people\'s ranges are refused after the usual tries', async t => {
    const page = '<html>Please sign in to this network</html>';
    const portal = await fixture(t, (_, res) => res.end(page));
    await assert.rejects(assemble(small, portal.options), /invalidSize/);
    assert.equal(portal.requests.length, 4);
    const other = await fixture(t, (_, res, n, req) => {
        if (n % 2) return rest(res, plain, undefined, 7);
        res.writeHead(206, {'Content-Range':'bytes 7-98/99'}).end(plain.subarray(7));
    });
    await assert.rejects(assemble(small, {...other.options, tries:2}), /invalidSize/);
    assert.deepEqual(other.ranges, [undefined, 'bytes=7-', undefined, 'bytes=7-']);
    assert.equal(other.db.size, 0);
});

test('a foreign page that hides its length leaves nothing behind', async t => {
    const page = res => { res.write('<html>'); res.end('blocked'); };
    const wall = await fixture(t, (_, res) => page(res));
    await assert.rejects(assemble(small, wall.options), /invalidSize/);
    assert.equal(wall.requests.length, 4);
    const passing = await fixture(t, (_, res, n, req) => n === 1 ? rest(res, plain, undefined, 9) :
        n < 4 ? page(res) : rest(res, plain, req.headers.range));
    compare(await assemble(small, passing.options), plain);
    assert.deepEqual(passing.ranges, [undefined, 'bytes=9-', 'bytes=9-', 'bytes=9-']);
});

// Notes which connection each request takes and tells the server.
function watchLanes(t, answer = () => {}) {
    const seen = {}, real = globalThis.fetch;
    t.mock.method(globalThis, 'fetch', (url, init) => {
        const key = url.split('/').at(-1).split('.')[0];
        (seen[key] ??= []).push(init.credentials);
        return answer(init) ?? real(url, {...init, headers:{...init.headers, 'x-lane':init.credentials}});
    });
    return seen;
}

test('pieces leave a silent connection together and do not come back to it', async t => {
    const lanes = watchLanes(t);
    const {options} = await fixture(t, (key, res, n, req) => {
        if (req.headers['x-lane'] === 'omit') res.end(key === b[0] ? zipped : plain);
    });
    compare(await assemble(pack, {...options, slots:2, quiet:40}));
    assert.deepEqual(lanes[a[0]], ['same-origin', 'omit']);
    assert.deepEqual(lanes[b[0]], ['same-origin', 'omit']);
});

test('a connection that falls silent after a good start is left for one nobody knows yet', {timeout:3000}, async t => {
    const lanes = watchLanes(t);
    const {options, ranges} = await fixture(t, (_, res, n, req) => {
        if (req.headers['x-lane'] === 'omit') return rest(res, plain, req.headers.range);
        if (n > 1) return;
        res.writeHead(200, {'Content-Length':plain.length});
        for (let at = 0; at < 8; at++) setTimeout(() => res.write(plain.subarray(at, at + 1)), at * 10);
    });
    compare(await assemble(small, {...options, quiet:100}), plain);
    assert.deepEqual(lanes[a[0]], ['same-origin', 'omit']);
    assert.equal(ranges[1], 'bytes=8-');
});

test('a login only bars the connection without credentials', async t => {
    const {list, whole, spec} = await plainPieces(9);
    const {options} = await fixture(t, (key, res) => setTimeout(() => res.end(list.find(p => p.key === key)?.body ?? plain), 10));
    const no = () => Promise.resolve(new Response(null, {status:401}));
    const lanes = watchLanes(t, init => init.credentials === 'omit' ? no() : null);
    compare(await assemble(spec, {...options, slots:1}), whole);
    assert.equal(Object.values(lanes).flat().filter(lane => lane === 'omit').length, 2, 'only the two spare pieces try');
    t.mock.restoreAll();
    watchLanes(t, no);
    await assert.rejects(assemble(small, {...options, cache:null}), /401/);
});

test('nothing is asked for after the load has ended, not even by a slot in a pause or the cache', {timeout:3000}, async t => {
    const paused = await fixture(t, (_, res) => res.writeHead(503).end());
    const stop = new AbortController();
    const load = assemble(small, {...paused.options, signal:stop.signal, backoff:9000});
    setTimeout(() => stop.abort(Error('cancelled')), 40);
    await assert.rejects(load, /cancelled/);
    const cached = await fixture(t, (_, res) => res.writeHead(404).end());
    const cache = {match:url => url.includes(b[0]) ? pause(60) : undefined, put() {}, delete() {}};
    await assert.rejects(assemble(pack, {...cached.options, cache, slots:2}), /404/);
    await pause(150);
    assert.equal(paused.requests.length, 1);
    assert.deepEqual(cached.requests, [a[0]]);
});

test('coming back online ends the pause at once', {timeout:3000}, async t => {
    const bus = new EventTarget();
    for (const name of ['addEventListener', 'removeEventListener']) {
        globalThis[name] = bus[name].bind(bus);
        t.after(() => delete globalThis[name]);
    }
    const {options, requests} = await fixture(t, (_, res, n) => {
        if (n > 1) return res.end(plain);
        res.destroy();
        setTimeout(() => bus.dispatchEvent(new Event('online')), 60);
    });
    compare(await assemble(small, {...options, backoff:60000}), plain);
    assert.equal(requests.length, 2);
});

// The landing page rebuilds the installers from pieces under the same rules.
const quick = slots => connect(slots, {backoff:40});
test('an installer goes on after broken connections and names its state', {timeout:8000}, async t => {
    const cuts = {[a[0]]:[4, 11], [b[0]]:[9]}, seen = {};
    const {options, ranges} = await fixture(t, (key, res, n, req) => {
        const turn = seen[key] = (seen[key] ?? 0) + 1;
        rest(res, key === b[0] ? zipped : plain, req.headers.range, cuts[key][turn-1]);
    });
    const plan = {name:'game.zip', step:4194304, bytes:joined.length, hashes:[await digest(joined)],
        parts:[[...a.slice(0, 2), 0, [[0, 0, plain.length]]], [...b, [[0, plain.length, raw.length]]]]};
    const shown = [], waits = [];
    const file = await reconstruct(plan, {base:options.base, line:quick(2), signal:new AbortController().signal, stores:{},
        update:(done, total, reused, checking, waiting) => { if (!checking) { shown.push(done); waits.push(waiting); } }});
    compare(await file.arrayBuffer());
    assert.deepEqual(ranges.filter(Boolean).sort(), ['bytes=11-', 'bytes=4-', 'bytes=9-']);
    assert.ok(climbs(shown), String(shown));
    assert.ok(waits.includes(true) && waits.at(-1) === false);
});

test('an unreachable site gives the installer up for the release page, a missing file at once', {timeout:4000}, async t => {
    const plan = {name:'game.zip', step:4194304, bytes:plain.length, hashes:[a[0]], parts:[[...a.slice(0, 2), 0, [[0, 0, plain.length]]]]};
    for (const [status, tries] of [[503, 4], [404, 1]]) {
        const {options, requests} = await fixture(t, (_, res) => res.writeHead(status).end());
        await assert.rejects(reconstruct(plan, {base:options.base, line:quick(1), signal:new AbortController().signal,
            stores:{}, update() {}}), e => e.constructor.name === 'Unavailable');
        assert.equal(requests.length, tries);
    }
    const later = await fixture(t, (_, res, n, req) => n > 1 && n < 9 ? res.writeHead(503).end() :
        rest(res, plain, req.headers.range, n === 1 ? 5 : undefined));
    const file = await reconstruct(plan, {base:later.options.base, line:connect(1, {backoff:2}), signal:new AbortController().signal,
        stores:{}, update() {}});
    compare(await file.arrayBuffer(), plain);
    assert.equal(later.requests.length, 9, 'after the first byte it waits as long as it takes');
});

test('a paused installer asks for nothing more, and a finished piece no longer counts as waiting', async t => {
    const {list, whole, spec} = await plainPieces(3);
    const plan = {name:'game.zip', step:4194304, bytes:whole.length, hashes:[await digest(whole)],
        parts:spec.parts.map(([key, size], n) => [key, size, 0, [[0, 20 * n, 20]]])};
    const {options, requests} = await fixture(t, (_, res) => res.destroy());
    const stop = new AbortController();
    const load = reconstruct(plan, {base:options.base, line:connect(3, {backoff:200}), signal:stop.signal, stores:{}, update() {}});
    setTimeout(() => stop.abort(), 50);
    await assert.rejects(load, /abort/i);
    await pause(250);
    assert.equal(requests.length, 3);
    // Every byte of the first piece arrives, but the end of its answer gets lost.
    const second = await fixture(t, (key, res) => {
        const {body} = list.find(p => p.key === key);
        if (key !== list[0].key) return res.end(body);
        res.write(body, () => setTimeout(() => res.destroy(), 5));
    });
    const waits = [];
    const file = await reconstruct(plan, {base:second.options.base, line:quick(1), signal:new AbortController().signal, stores:{},
        update:(done, total, reused, checking, waiting) => { if (!checking && done > 20) waits.push(waiting); }});
    compare(await file.arrayBuffer(), whole);
    assert.ok(waits.length && !waits.includes(true));
});
