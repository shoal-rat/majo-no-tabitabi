import {t} from './text.mjs';
// The transfer unit is one immutable piece. Nothing reaches persistent storage before
// validation. Cache API failures (quota, private browsing) never block play.
export const digest = async bytes => Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)),
    x => x.toString(16).padStart(2, '0')).join('');

async function checked(data, key, length) {
    if (data.byteLength !== length || await digest(data) !== key) throw Error(t('mismatch'));
    return data;
}

async function request(url, key, length, signal, stall, progress, retry) {
    const abort = new AbortController();
    const cancel = () => abort.abort(signal.reason);
    signal.addEventListener('abort', cancel, {once: true});
    let timer;
    const reset = () => {
        clearTimeout(timer);
        timer = setTimeout(() => abort.abort(Error(t('stall'))), stall);
    };
    reset();
    try {
        const response = await fetch(url, {signal: abort.signal, cache: retry ? 'reload' : 'default'});
        if (!response.ok) {
            const error = Error('HTTP ' + response.status);
            error.permanent = [401, 403, 404, 410].includes(response.status);
            throw error;
        }
        const data = new Uint8Array(length);
        const stream = response.body.getReader();
        let at = 0;
        for (;;) {
            const {done, value} = await stream.read();
            if (done) break;
            if (!value.byteLength) continue;
            if (value.byteLength > length - at) {
                await stream.cancel();
                throw Error(t('invalidSize'));
            }
            data.set(value, at);
            at += value.byteLength;
            progress(at);
            reset();
        }
        return await checked(data.subarray(0, at), key, length);
    } finally {
        clearTimeout(timer);
        signal.removeEventListener('abort', cancel);
    }
}

function wait(ms, signal) {
    return new Promise((resolve, reject) => {
        const done = () => { clearTimeout(timer); reject(signal.reason); };
        const timer = setTimeout(() => {
            signal.removeEventListener('abort', done);
            resolve();
        }, ms);
        signal.addEventListener('abort', done, {once: true});
    });
}

// Some WebViews leave CacheStorage promises pending without rejecting. Disable a
// stalled store for this page, not once per piece. Leave verified bytes on disk.
const stalled = new WeakSet();
async function optional(storage, work, ms) {
    if (!storage || stalled.has(storage)) return null;
    let timer;
    try {
        return await Promise.race([work(), new Promise(resolve => {
            timer = setTimeout(() => { stalled.add(storage); resolve(null); }, ms);
        })]);
    } finally { clearTimeout(timer); }
}

export async function cacheFor(base, ms = 5000) {
    try {
        return await optional(caches, () => caches.open('majo-journey-1-' + new URL('.', base).href), ms);
    } catch { return null; }
}

// A web-only revision can reuse ranges of the signed preview's pieces.
// Prove exact coverage before any requests. The browser only allocates the
// final output and a few in-flight pieces, even for an upgrade from cache.
export function layout(spec) {
    const fail = () => { throw Error(t('manifest')); };
    if (!Array.isArray(spec.parts) || !Number.isSafeInteger(spec.bytes) ||
        spec.bytes <= 0 || spec.bytes > 1 << 30 || spec.parts.length === 0) fail();
    const mapped = spec.parts[0]?.length === 4;
    let cursor = 0;
    const runs = spec.parts.map(row => {
        if (!Array.isArray(row) || row.length !== (mapped ? 4 : 3)) fail();
        const [key, size, raw, copies] = row;
        if (typeof key !== 'string' || !/^[a-f0-9]{64}$/.test(key) ||
            !Number.isSafeInteger(raw) || !Number.isSafeInteger(size) ||
            raw > 4194304 || size <= 0 || raw < size) fail();
        const ranges = mapped ? copies : [[0, cursor, raw]];
        if (!Array.isArray(ranges) || ranges.length === 0) fail();
        for (const range of ranges) {
            if (!Array.isArray(range) || range.length !== 3 || !range.every(Number.isSafeInteger)) fail();
            const [from, to, n] = range;
            if (from < 0 || to < 0 || n <= 0 || from + n > raw || to + n > spec.bytes) fail();
        }
        cursor += raw;
        return ranges;
    });
    let written = 0;
    for (const [, to, n] of runs.flat().sort((a, b) => a[1] - b[1])) {
        if (written !== to) fail();
        written += n;
    }
    if (written !== spec.bytes) fail();
    return runs;
}

export function copyRanges(target, source, runs) {
    for (const [from, to, n] of runs) target.set(source.subarray(from, from + n), to);
}

export async function assemble(spec, {base, cache, signal, report = () => {}, slots = 4,
    tries = 4, stall = 18000, backoff = 1000, cacheTimeout = 5000}) {
    const runs = layout(spec);
    const target = new Uint8Array(spec.bytes);
    let next = 0;
    const stop = new AbortController();
    const cancel = () => stop.abort(signal.reason);
    if (signal?.aborted) throw signal.reason;
    signal?.addEventListener('abort', cancel, {once: true});
    let writable = !!cache;
    async function one() {
        while (next < spec.parts.length && !stop.signal.aborted) {
            const id = next++;
            const [key, size, raw] = spec.parts[id];
            const url = new URL('pieces/' + key + '.bin', base).href;
            let data;
            if (cache) {
                try {
                    data = await optional(cache, async () => {
                        const found = await cache.match(url);
                        if (found) return checked(new Uint8Array(await found.arrayBuffer()), key, size);
                    }, cacheTimeout);
                } catch {
                    try { await optional(cache, () => cache.delete(url), cacheTimeout); } catch { /* private mode */ }
                }
            }
            const hit = !!data;
            for (let n = 0; !data; n++) {
                stop.signal.throwIfAborted();
                try {
                    data = await request(url, key, size, stop.signal, stall, at => report(id, at, 'fetch'), n > 0);
                } catch (error) {
                    if (error.permanent || n + 1 >= tries || stop.signal.aborted) throw error;
                    report(id, 0, 'retry', n + 1);
                    await wait(Math.min(15000, backoff * 2 ** n), stop.signal);
                }
            }
            stop.signal.throwIfAborted();
            let bytes = data;
            if (size !== raw) {
                const stream = new Response(data).body.pipeThrough(new DecompressionStream('gzip'));
                bytes = new Uint8Array(await new Response(stream).arrayBuffer());
                if (bytes.byteLength !== raw) throw Error(t('length'));
            }
            copyRanges(target, bytes, runs[id]);
            if (!hit && writable) {
                try { await optional(cache, () => cache.put(url, new Response(data)), cacheTimeout); }
                catch { writable = false; }
            }
            report(id, size, hit ? 'cache' : 'verified');
        }
    }
    try {
        await Promise.all(Array.from({length: Math.min(slots, spec.parts.length)}, one));
        stop.signal.throwIfAborted();
        return target;
    } catch (error) {
        stop.abort(error);
        throw error;
    } finally {
        signal?.removeEventListener('abort', cancel);
    }
}

// Only prune this site's obsolete pieces after a complete, verified load.
export async function prune(cache, base, specs) {
    if (!cache || stalled.has(cache)) return;
    const keep = new Set(specs.flatMap(s => s.parts.map(([key]) => new URL('pieces/' + key + '.bin', base).href)));
    for (const request of await cache.keys()) {
        if (!keep.has(request.url)) await cache.delete(request);
    }
}
