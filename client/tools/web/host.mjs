import {t} from './text.mjs';
import {createHandCamera} from './hand.mjs';
// The root holds text and controls at display density. The scene starts at
// the previous area budget and can grow into this buffer on faster hardware.
export function canvasExtent(w, h, dpr, coarse, memory) {
    const constrained = memory && memory <= 4;
    const pixels = coarse ? (constrained ? 1100000 : 1600000) :
        (constrained ? 2400000 : 4147200);
    const ratio = Math.min(dpr || 1, Math.sqrt(pixels / Math.max(1, w * h)),
        (coarse ? 2560 : 4096) / Math.max(1, w, h));
    return [Math.max(1, Math.round(w * ratio)), Math.max(1, Math.round(h * ratio))];
}

// A pixel wheel in Chromium can be either a trackpad or a conventional
// mouse. Preserve line/page wheels and common discrete ticks. Safari reports
// pinch as an absolute scale, Chromium and Firefox as Ctrl + pixel wheel.
export function connectTrackpad(canvas, enabled, post) {
    const opts = {capture:true, passive:false};
    let previousScale = 0, lastPinch = -Infinity, lastPan = -Infinity;
    function emit(e, dx, dy, factor) {
        const rect = canvas.getBoundingClientRect();
        if (!(rect.width > 0 && rect.height > 0)) return;
        const x = Number.isFinite(e.clientX) ? (e.clientX - rect.left) / rect.width : 0.5;
        const y = Number.isFinite(e.clientY) ? (e.clientY - rect.top) / rect.height : 0.5;
        e.preventDefault();
        e.stopImmediatePropagation();
        post('trackpad', x, y, dx, dy, factor);
    }
    canvas.addEventListener('wheel', e => {
        if (!enabled() || e.deltaMode !== 0 || e.metaKey || e.altKey) return;
        const dx = e.deltaX, dy = e.deltaY;
        if (!Number.isFinite(dx + dy) || !(dx || dy)) return;
        if (e.ctrlKey) {
            if (previousScale || e.timeStamp - lastPinch < 80) {
                e.preventDefault();
                e.stopImmediatePropagation();
                return;
            }
            emit(e, 0, 0, Math.exp(-Math.max(-40, Math.min(40, dy)) * 0.01));
            return;
        }
        const tick = Math.abs(dy);
        if (!dx && e.timeStamp - lastPan >= 185 && (tick === 40 || tick === 80 ||
                (tick >= 100 && (tick % 100 === 0 || tick % 120 === 0)))) return;
        lastPan = e.timeStamp;
        emit(e, dx, dy, 0);
    }, opts);
    function pinch(e) {
        if (!enabled()) { previousScale = 0; return; }
        if (e.type === 'gesturestart') previousScale = 1;
        if (!previousScale) return;
        e.preventDefault();
        e.stopImmediatePropagation();
        lastPinch = e.timeStamp;
        if (e.type === 'gestureend') { previousScale = 0; return; }
        if (Number.isFinite(e.scale) && e.scale > 0 && e.scale !== previousScale) {
            const ratio = e.scale / previousScale;
            previousScale = e.scale;
            emit(e, 0, 0, ratio);
        }
    }
    for (const kind of ['gesturestart','gesturechange','gestureend']) canvas.addEventListener(kind, pinch, opts);
    return () => { previousScale = 0; lastPan = lastPinch = -Infinity; };
}

// Web platform events enter the same virtual input channel as gamepads and tests.
export function connectHost(canvas, onReady, warn, worldStep) {
    let send = null;
    let storage = true;
    try { localStorage.getItem('majo'); } catch { storage = false; }
    const root = document.documentElement;
    const pad = document.querySelector('#touch');
    const stick = pad.querySelector('#stick');
    const pointers = new Map();
    const hand = createHandCamera();
    const coarse = matchMedia('(pointer: coarse)').matches;
    const resetGestures = connectTrackpad(canvas, () => !!send && window.MajoWeb?.trackpadEnabled &&
        !coarse && ['play','menu','title'].includes(root.dataset.mode), (...args) => send(...args));
    const end = id => {
        const p = pointers.get(id);
        if (!p) return;
        pointers.delete(id);
        p.button?.classList.remove('held');
        if (p.action === 'move') {
            stick.style.transform = '';
            send?.('move', 0, 0);
        } else if (p.action !== 'look') send?.('up', p.action);
    };
    function clear() {
        resetGestures();
        for (const id of pointers.keys()) end(id);
    }
    function mode(value) {
        clear();
        root.dataset.mode = value;
        if (value !== 'play') hand.stop();
        if (value !== 'play' && document.pointerLockElement === canvas) document.exitPointerLock();
    }
    function change(e) {
        const p = pointers.get(e.pointerId);
        if (!p) return;
        const dx = e.clientX - p.x, dy = e.clientY - p.y;
        if (p.action === 'move') {
            const extent = p.button.offsetWidth * 0.38;
            const k = Math.max(extent, Math.hypot(dx, dy));
            stick.style.transform = 'translate(' + dx * extent / k + 'px,' + dy * extent / k + 'px)';
            send?.('move', dx / k, -dy / k);
        } else if (p.action === 'wheel') {
            send?.('wheel', dx * 2, dy * 2);
        } else if (p.action === 'look') {
            send?.('look', dx * 1.8, dy * 1.8);
            p.x = e.clientX;
            p.y = e.clientY;
        }
    }
    pad.addEventListener('pointerdown', e => {
        const button = e.target.closest('[data-action]');
        const action = button?.dataset.action;
        if (!send || !action) return;
        e.preventDefault();
        if (Array.from(pointers.values()).some(p => p.action === action)) return;
        const r = button.getBoundingClientRect();
        const move = action === 'move';
        pointers.set(e.pointerId, {button, action,
            x: move ? r.x + r.width / 2 : e.clientX, y: move ? r.y + r.height / 2 : e.clientY});
        button.setPointerCapture(e.pointerId);
        button.classList.add('held');
        if (!move && action !== 'look') send('down', action);
        change(e);
    });
    pad.addEventListener('pointermove', change);
    for (const event of ['pointerup', 'pointercancel', 'lostpointercapture']) {
        pad.addEventListener(event, e => end(e.pointerId));
    }
    let hidden = false;
    function suspend() {
        if (hidden) return;
        hidden = true;
        handFocus(false);
        clear();
        if (document.pointerLockElement === canvas) document.exitPointerLock();
        send?.('hidden');
    }
    window.addEventListener('pagehide', suspend);
    function handFocus(active) {
        if (!active) hand.stop();
        send?.('handFocus', active);
    }
    window.addEventListener('pageshow', () => { hidden = false; handFocus(document.hasFocus()); });
    window.addEventListener('blur', () => { handFocus(false); clear(); });
    window.addEventListener('focus', () => handFocus(!document.hidden));
    document.addEventListener('visibilitychange', () => {
        if (document.hidden) suspend();
        else { hidden = false; handFocus(document.hasFocus()); }
    });
    // Pointer lock needs a real mouse gesture. After denial the game takes
    // over pointer movement, including one-finger orbit on a Mac.
    let lockUnavailable = false;
    const denied = () => {
        if (!lockUnavailable) {
            warn(window.MajoWeb?.trackpadEnabled ? t('padFallback') : t('fallback'), 5000);
            lockUnavailable = true;
            send?.('denied');
        }
    };
    canvas.addEventListener('mousedown', e => {
        if (!send || lockUnavailable || e.button !== 0 || root.dataset.mode !== 'play' ||
            document.pointerLockElement || e.sourceCapabilities?.firesTouchEvents) return;
        e.preventDefault();
        e.stopImmediatePropagation();
        canvas.focus({preventScroll:true});
        if (!canvas.requestPointerLock) { denied(); return; }
        try { Promise.resolve(canvas.requestPointerLock()).catch(denied); }
        catch { denied(); }
    }, true);
    document.addEventListener('pointerlockchange', () => {
        const locked = document.pointerLockElement === canvas;
        if (locked && root.dataset.mode !== 'play') document.exitPointerLock();
        else send?.(locked ? 'locked' : 'unlocked');
    });
    document.addEventListener('pointerlockerror', denied);
    canvas.addEventListener('contextmenu', e => e.preventDefault());
    // Keep the original same-origin localStorage keys. The client's Save system still owns
    // the schema, sanitization, autosave scheduling and explicit overwrite confirmation.
    window.MajoWeb = {
        hand,
        storage,
        coarse,
        trackpadMac: /^Mac/i.test(navigator.userAgentData?.platform || navigator.platform || '') &&
            !coarse && !(navigator.maxTouchPoints > 1),
        trackpadEnabled: false,
        get bufferWidth() { return canvas.width; },
        get bufferHeight() { return canvas.height; },
        resized() { send?.('resize', canvas.width, canvas.height); },
        connectGame(callback) { clear(); send = callback; },
        ready(value, quality) {
            root.dataset.quality = quality;
            mode(value);
            onReady();
        },
        mode,
        worldStep,
        read(key) {
            try { return localStorage.getItem(key); }
            catch { warn(t('noRead')); return null; }
        },
        write(key, data) {
            try { localStorage.setItem(key, data); return true; }
            catch { warn(t('noWrite')); return false; }
        },
        erase(key) {
            try { localStorage.removeItem(key); }
            catch { warn(t('noErase')); }
        },
    };
    if (!storage) warn(t('noStorage'));
}
