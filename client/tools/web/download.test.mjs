import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {gzipSync} from 'node:zlib';
import {assemble, cacheFor, digest, prune} from './download.mjs';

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
    const requests = [];
    const srv = createServer((req, res) => {
        const key = req.url.split('/').at(-1).split('.')[0];
        requests.push(key);
        handler(key, res, requests.length);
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
    const states = [];
    const options = {base, cache, backoff:2, report:(i, n, state) => states.push(state)};
    return {options, db, requests, states};
}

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

test('a body which stops mid-stream times out and restarts only that chunk', async t => {
    const {options, requests} = await fixture(t, (_, res, n) => {
        if (n === 1) res.write(plain.subarray(0, 5));
        else res.end(plain);
    });
    compare(await assemble(small, {...options, stall:250}), plain);
    assert.equal(requests.length, 2);
});

test('a missing file stops immediately, next launch reuses the verified prefix', async t => {
    const {options, requests, db} = await fixture(t, (key, res, n) => {
        if (n === 2) res.writeHead(404).end();
        else res.end(key === a[0] ? plain : zipped);
    });
    await assert.rejects(assemble(pack, {...options, slots:1}), /404/);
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
        compare(await assemble(pack, {...options, cache, slots:1, cacheTimeout:20}));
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
