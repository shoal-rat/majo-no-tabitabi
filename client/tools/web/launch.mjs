import {t} from './text.mjs';
import {assemble, cacheFor, prune} from './download.mjs';
import {canvasExtent, connectHost} from './host.mjs';

const $ = id => document.getElementById(id);
const canvas = $('game');
const shell = $('arrival');
const build = JSON.parse($('build').textContent);
const base = new URL('.', document.baseURI);
const specs = [build.wasm, build.pck];
const total = specs.flatMap(x => x.parts).reduce((s, p) => s + p[1], 0);
const root = document.documentElement;
const mb = n => (n / 1048576).toFixed(1);
const small = matchMedia('(pointer: coarse)').matches;
const slow = navigator.connection?.saveData || /(^|-)2g|3g/.test(navigator.connection?.effectiveType);
const transfer = new AbortController();
const verified = new Map();
const waiting = new Set();
let now = 0, fromCache = 0, repaint = false, running = false, stopped = false;
// Unlike a wall-clock cap on the whole pack, slow but advancing loads stay alive.
// Waiting for the initial tap or leaving the tab in the background isn't a stall.
let idle;
function heartbeat() {
    clearTimeout(idle);
    if (running || stopped || document.hidden) return;
    idle = setTimeout(() => {
        if (!document.hidden && !running && !stopped) fail(Error(t('loadTimeout', $('phase').textContent)));
    }, 120000);
}
function stopWatching() {
    clearTimeout(idle);
    document.removeEventListener('visibilitychange', heartbeat);
}
function phase(text) {
    $('phase').textContent = text;
}
function progress() {
    repaint = false;
    if (stopped) return;
    const pct = Math.min(100, 100 * now / total);
    $('track').value = pct;
    $('percent').textContent = Math.floor(pct) + '%';
    $('bytes').textContent = mb(now) + ' / ' + mb(total) + ' MiB';
    $('detail').textContent = waiting.size ? t('retrying', waiting.size) :
        (fromCache ? t('cacheHit', mb(fromCache)) : t('cacheIntro'));
}
function meter(name) {
    return (i, n, state) => {
        if (stopped) return;
        const id = name + i;
        if (n > (verified.get(id) || 0) || state === 'verified') heartbeat();
        now += n - (verified.get(id) || 0);
        verified.set(id, n);
        if (state === 'cache') fromCache += n;
        if (state === 'retry') waiting.add(id);
        else waiting.delete(id);
        if (!repaint) { repaint = true; requestAnimationFrame(progress); }
    };
}
let hideNotice;
function warn(message, duration = 0) {
    clearTimeout(hideNotice);
    if (duration) hideNotice = setTimeout(() => { $('notice').hidden = true; }, duration);
    $('notice').textContent = message;
    $('notice').hidden = false;
}
function fail(err) {
    if (stopped) return;
    stopped = true;
    stopWatching();
    shell.classList.add('failed');
    transfer.abort(err);
    console.error(err);
    shell.hidden = false;
    root.classList.remove('playing');
    phase(navigator.onLine ? t('interrupted') : t('offline'));
    $('reason').textContent = t('recover', err.message || String(err));
    $('retry').hidden = false;
    $('begin').hidden = true;
}
function viewport() {
    const [width, height] = canvasExtent(innerWidth, innerHeight, devicePixelRatio,
        small, navigator.deviceMemory);
    // Reassigning even the current size clears a WebGL drawing buffer.
    if (width === canvas.width && height === canvas.height) return;
    if (canvas.width !== width) canvas.width = width;
    if (canvas.height !== height) canvas.height = height;
    window.MajoWeb?.resized();
}
function reveal() {
    if (running || stopped) return;
    running = true;
    stopWatching();
    root.classList.add('playing');
    setTimeout(() => { if (!stopped) shell.hidden = true; }, 650);
    canvas.focus({preventScroll:true});
}
// init runs alongside the pack download. New bytes can mask a stalled init,
// so give it its own foreground deadline and release it on failure elsewhere.
async function initialize(task) {
    let timer, expired;
    function arm() {
        clearTimeout(timer);
        if (!document.hidden) timer = setTimeout(() => expired(Error(t('initTimeout'))), 120000);
    }
    function cancel() { expired(transfer.signal.reason); }
    try {
        const timeout = new Promise((_, reject) => { expired = reject; });
        document.addEventListener('visibilitychange', arm);
        transfer.signal.addEventListener('abort', cancel, {once:true});
        arm();
        return await Promise.race([task, timeout]);
    } finally {
        clearTimeout(timer);
        document.removeEventListener('visibilitychange', arm);
        transfer.signal.removeEventListener('abort', cancel);
    }
}
async function begin() {
    $('begin').hidden = true;
    document.addEventListener('visibilitychange', heartbeat);
    heartbeat();
    phase(t('mapPhase'));
    if (!globalThis.isSecureContext || !crypto.subtle) throw Error(t('secure'));
    if (!window.DecompressionStream) throw Error(t('decompress'));
    if (!window.bindMajoEngine) throw Error(t('noEngine'));
    if (!document.createElement('canvas').getContext('webgl2')) throw Error(t('enableGL'));
    addEventListener('resize', viewport);
    // Moving to a different display can change DPR without changing CSS size.
    function density() {
        matchMedia('(resolution: ' + devicePixelRatio + 'dppx)').addEventListener('change', density, {once:true});
        viewport();
    }
    density();
    canvas.addEventListener('webglcontextlost', () => fail(Error(t('lostGL'))));
    // The byte counter remains at the measured download size. After transfer,
    // the detail line follows the client as it assembles its initial region.
    connectHost(canvas, reveal, warn, (fraction, label) => {
        if (stopped || running || !label || !Number.isFinite(fraction)) return;
        const pct = Math.round(Math.max(0, Math.min(1, fraction)) * 100);
        const line = label + ' ' + pct + '%';
        if ($('detail').textContent !== line) heartbeat();
        $('detail').textContent = line;
    });
    const cache = await cacheFor(base);
    const protocol = performance.getEntriesByType('navigation')[0]?.nextHopProtocol;
    const options = {base, cache, signal:transfer.signal, slots: small || slow ? 3 : (/^h[23]/.test(protocol) ? 7 : 5)};
    let wasm = await assemble(build.wasm, {...options, report: meter('w')});
    transfer.signal.throwIfAborted();
    const executable = build.runtime + '/index';
    const wasmUrl = new URL(executable + '.wasm', base).href;
    const Engine = window.bindMajoEngine((uri, init) => {
        if (wasm && new URL(uri, base).href === wasmUrl) {
            return Promise.resolve(new Response(wasm, {headers: {'Content-Type': 'application/wasm'}}));
        }
        return window.fetch(uri, init);
    });
    const missing = Engine.getMissingFeatures({threads:false});
    if (missing.length) throw Error(t('needs', missing.join(', ')));
    const engine = new Engine({executable, canvas, canvasResizePolicy:0, focusCanvas:true,
        onExit: () => fail(Error(t('exit'))), onPrintError: text => {
            console.error(text);
            if (/^SCRIPT ERROR:|^FATAL|^USER ERROR:.*(?:load|start)/.test(text) && !running) fail(Error(t('failed')));
        }});
    heartbeat();
    phase(t('world'));
    const init = initialize(engine.init(executable)).then(() => { wasm = null; });
    let [pck] = await Promise.all([assemble(build.pck, {...options, report: meter('p')}), init]);
    transfer.signal.throwIfAborted();
    progress();
    heartbeat();
    phase(t('awake'));
    prune(cache, base, specs).catch(() => {});
    await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
    transfer.signal.throwIfAborted();
    engine.copyToFS('journey.pck', pck);
    pck = null;
    // World progress may start before start() resolves. Its idle watchdog
    // already covers this wait and resets on each real preparation step.
    const args = ['--main-pack', 'journey.pck'];
    if (build.version) args.push('--', '--web-version=' + build.version);
    await engine.start({args});
    heartbeat();
}

export function launch() {
    $('retry').onclick = () => location.reload();
    $('begin').onclick = () => begin().catch(fail);
    $('notice').onclick = () => { $('notice').hidden = true; };
    $('full').onclick = async () => {
        try {
            if (document.fullscreenElement) await document.exitFullscreen();
            else await root.requestFullscreen();
            canvas.focus();
        } catch { warn(t('noFull')); }
    };
    if (!document.fullscreenEnabled) $('full').hidden = true;
    progress();
    if (slow || small) {
        phase(t('size', Math.ceil(total / 1048576)));
        $('begin').hidden = false;
    } else begin().catch(fail);
}
