// The site pins the plan digest. The plan in turn pins every input part
// and each 4 MiB slice of the exact published file, including its signature.
const sha = async bytes => Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)),
    v => v.toString(16).padStart(2, '0')).join('');
const MIB = 1048576;
const valid = hash => /^[0-9a-f]{64}$/.test(hash);

// A failed integrity check must never trigger an unverified download.
class Unavailable extends Error {}

async function checked(response, size, hash, report, reset) {
    if (!response.ok) throw new Unavailable('HTTP ' + response.status);
    const reader = response.body.getReader();
    const parts = [];
    let n = 0;
    for (;;) {
        const {value, done} = await reader.read();
        if (done) break;
        n += value.length;
        if (n > (size || MIB)) {
            await reader.cancel();
            throw Error('Length');
        }
        parts.push(value);
        reset?.();
        report?.(n);
    }
    const blob = new Blob(parts);
    if ((size && n !== size) || await sha(await blob.arrayBuffer()) !== hash) throw Error('Digest');
    return blob;
}

// Download support on embedded browsers varies independently of CacheStorage.
// A stuck storage service must not leave the button on “preparing” forever.
let skipCache = false;
async function cacheStep(work) {
    if (skipCache) return null;
    let timeout;
    try {
        return await Promise.race([work(), new Promise(resolve => {
            timeout = setTimeout(() => { skipCache = true; resolve(null); }, 5000);
        })]);
    } finally { clearTimeout(timeout); }
}

async function obtain(url, hash, size, cache, signal, progress) {
    if (cache) {
        try {
            const blob = await cacheStep(async () => {
                const response = await cache.match(url);
                return response ? checked(response, size, hash) : null;
            });
            if (blob) return {blob, hit:true};
        } catch { /* Corrupt cached bytes are replaced by a fresh copy. */ }
    }
    for (let attempt = 0; ; attempt++) {
        signal.throwIfAborted();
        const abort = new AbortController();
        const cancel = () => abort.abort();
        signal.addEventListener('abort', cancel, {once:true});
        let timer;
        const reset = () => {
            clearTimeout(timer);
            timer = setTimeout(cancel, 20000);
        };
        try {
            reset();
            const r = await fetch(url, {signal:abort.signal, cache:attempt ? 'reload' : 'default'});
            const blob = await checked(r, size, hash, progress, reset);
            clearTimeout(timer);
            signal.throwIfAborted();
            if (cache) {
                try { await cacheStep(() => cache.put(url, new Response(blob))); } catch { /* Storage is optional. */ }
            }
            return {blob, hit:false};
        } catch (e) {
            signal.throwIfAborted();
            if (attempt === 3) {
                if (abort.signal.aborted || e instanceof TypeError) throw new Unavailable('Network');
                throw e;
            }
            progress?.(0);
        } finally {
            clearTimeout(timer);
            signal.removeEventListener('abort', cancel);
        }
        await new Promise(resolve => setTimeout(resolve, 450 * 2 ** attempt));
    }
}

// Use native Blob slices to avoid allocating the entire installer in JS memory.
export async function reconstruct(plan, {base, slots, signal, stores, update}) {
    const {parts, step, bytes, hashes} = plan;
    if (step !== 4*MIB || !Number.isSafeInteger(bytes) || bytes <= 0 ||
        hashes.length !== Math.ceil(bytes/step)) throw Error('Manifest');
    const total = parts.reduce((sum, p) => sum + p[1], 0);
    const pieces = [], active = new Map();
    let next = 0, loaded = 0, reused = 0;
    function report() {
        let n = loaded;
        for (const i of active.values()) n += i;
        update(n, total, reused, false);
    }
    async function worker() {
        while (next < parts.length) {
            signal.throwIfAborted();
            const id = next++;
            const [hash, size, raw, copies] = parts[id];
            if (!valid(hash) || !Number.isSafeInteger(size) || size <= 0 || size > step ||
                !Number.isSafeInteger(raw) || raw < 0 || raw > step) throw Error('Piece');
            const url = new URL((raw ? 'play/pieces/' : 'downloads/') + hash + '.bin', base).href;
            const result = await obtain(url, hash, size, raw ? stores.web : stores.extra, signal,
                n => { active.set(id, n); report(); });
            signal.throwIfAborted();
            let block = result.blob;
            if (raw && raw !== size) {
                block = await new Response(block.stream().pipeThrough(new DecompressionStream('gzip'))).blob();
                if (block.size !== raw) throw Error('Decode');
            }
            for (const [at, dest, length] of copies) {
                if (at < 0 || length <= 0 || at + length > block.size) throw Error('Range');
                pieces.push([dest, block.slice(at, at+length)]);
            }
            loaded += size;
            if (result.hit) reused += size;
            active.delete(id);
            report();
        }
    }
    await Promise.all(Array.from({length:slots}, worker));
    signal.throwIfAborted();
    pieces.sort((a,b) => a[0]-b[0]);
    let cursor = 0;
    const blocks = pieces.map(([offset, blob]) => {
        if (offset !== cursor) throw Error('Coverage');
        cursor += blob.size;
        return blob;
    });
    if (cursor !== bytes) throw Error('Size');
    const type = plan.name.endsWith('.apk') ? 'application/vnd.android.package-archive' : 'application/zip';
    const file = new Blob(blocks, {type});
    for (let i=0; i<hashes.length; i++) {
        signal.throwIfAborted();
        update(i, hashes.length, reused, true);
        if (await sha(await file.slice(i*step, (i+1)*step).arrayBuffer()) !== hashes[i])
            throw Error('Output digest');
    }
    signal.throwIfAborted();
    return file;
}

async function store(name) {
    try { return await cacheStep(() => caches.open(name)); } catch { return null; }
}

function install() {
    const $ = sel => document.querySelector(sel);
    const dialog = $('dialog');
    if (!dialog) return;
    const choices = [...document.querySelectorAll('.file')];
    if (!globalThis.crypto?.subtle || !globalThis.DecompressionStream || !globalThis.AbortSignal?.prototype.throwIfAborted) return;
    const base = new URL('.', document.baseURI);
    const panel = $('#transfer');
    const stat = $('#transfer-info'), progress = $('#transfer-meter');
    const pause = $('#pause-transfer'), save = $('#save-file');
    const text = panel.dataset;
    const hint = $('.updates span'), install = hint.textContent;
    const guide = $('.updates').dataset.help;
    const webKey = 'majo-journey-1-' + new URL('play/', base).href;
    const prefix = 'majo-files-1-' + base.href + '|';
    const extraKey = prefix + choices.map(link => link.dataset.plan).join('.');
    let job, current, ready, paint;
    function stop() {
        job?.abort();
        job = null;
        cancelAnimationFrame(paint);
    }
    function clear() {
        stop();
        if (ready) URL.revokeObjectURL(ready);
        ready = null;
        panel.hidden = true;
        hint.textContent = install;
        current?.removeAttribute('aria-current');
    }
    dialog.addEventListener('close', clear);
    function paused(message) {
        stop();
        stat.textContent = message;
        pause.textContent = text.resume;
    }
    pause.onclick = () => job ? paused(text.paused) : begin(current);
    async function begin(link) {
        clear();
        current = link;
        current.setAttribute('aria-current', 'true');
        const controller = job = new AbortController();
        const {signal} = controller;
        panel.hidden = pause.hidden = false;
        save.hidden = true;
        pause.textContent = text.pause;
        progress.value = 0;
        stat.textContent = text.start;
        panel.scrollIntoView({block:'nearest'});
        const start = performance.now();
        const name = new URL(link.href).pathname.split('/').pop();
        const android = link.classList.contains('android');
        save.textContent = android ? save.dataset.apk : save.dataset.again;
        const kind = link.querySelector('span').firstChild.textContent.trim();
        let received = false;
        function update(done, total, reused, checking) {
            if (!checking && done > reused) received = true;
            cancelAnimationFrame(paint);
            paint = requestAnimationFrame(() => {
                if (signal.aborted) return;
                progress.value = done / total;
                const seconds = Math.max(.25, (performance.now()-start)/1000);
                const rate = (Math.max(0, done-reused)/MIB/seconds).toFixed(1);
                const cached = reused ? ' · ' + text.cached + ' ' + Math.floor(reused/MIB) + ' MiB' : '';
                const label = checking ? text.check : kind;
                stat.textContent = label + ' ' + Math.floor(100*done/total) + '%' +
                    (checking ? '' : ' · ' + rate + ' MiB/s' + cached);
            });
        }
        try {
            const url = new URL('downloads/' + link.dataset.sha + '.json', base);
            const {blob} = await obtain(url.href, link.dataset.plan, 0, null, signal);
            const plan = JSON.parse(await blob.text());
            if (plan.name !== name || plan.sha256 !== link.dataset.sha) throw Error('Wrong release');
            const [web, extra] = await Promise.all([store(webKey), store(extraKey)]);
            const stores = {web, extra};
            const slow = navigator.connection?.saveData || /2g|3g/.test(navigator.connection?.effectiveType);
            const slots = slow ? 3 : matchMedia('(pointer:coarse)').matches ? 5 : 8;
            const file = await reconstruct(plan, {base, slots, signal, stores, update});
            signal.throwIfAborted();
            cancelAnimationFrame(paint);
            job = null;
            progress.value = 1;
            stat.textContent = kind + ' · ' + text.ok;
            pause.hidden = true;
            save.hidden = false;
            if (android) hint.textContent = guide;
            save.download = name;
            save.href = ready = URL.createObjectURL(file);
            if (android) panel.scrollIntoView({block:'nearest'});
            save.click();
            if (stores.extra) {
                caches.keys().then(keys => Promise.all(keys
                    .filter(key => key.startsWith(prefix) && key !== extraKey)
                    .map(key => caches.delete(key)))).catch(() => {});
            }
        } catch (error) {
            if (signal.aborted) return;
            // Do not start a second full transfer after spending the player's bandwidth.
            if (!(error instanceof Unavailable) || received || navigator.onLine === false) {
                paused(text.fail);
                return;
            }
            stop();
            pause.hidden = true;
            stat.textContent = text.backup;
            save.removeAttribute('download');
            save.hidden = false;
            save.textContent = save.dataset.again;
            if (android) hint.textContent = guide;
            save.href = link.href;
            save.click();
        }
    }
    for (const link of choices) link.addEventListener('click', event => {
        if (event.defaultPrevented || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
        // A missing plan affects only that platform. Its release URL remains usable.
        if (!valid(link.dataset.plan)) {
            clear();
            return;
        }
        event.preventDefault();
        if (link === current && (job || ready)) {
            if (ready) save.click();
            return;
        }
        begin(link);
    });
}

if (typeof document !== 'undefined') install();
