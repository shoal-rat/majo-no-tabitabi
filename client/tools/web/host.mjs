import {t} from './text.mjs';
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

// Web platform events enter the same virtual input channel as gamepads and tests.
export function connectHost(canvas, onReady, warn) {
    let send = null;
    let storage = true;
    try { localStorage.getItem('majo'); } catch { storage = false; }
    const root = document.documentElement;
    const pad = document.querySelector('#touch');
    const stick = pad.querySelector('#stick');
    const pointers = new Map();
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
        for (const id of pointers.keys()) end(id);
    }
    function mode(value) {
        clear();
        root.dataset.mode = value;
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
        clear();
        if (document.pointerLockElement === canvas) document.exitPointerLock();
        send?.('hidden');
    }
    window.addEventListener('pagehide', suspend);
    window.addEventListener('pageshow', () => { hidden = false; });
    window.addEventListener('blur', clear);
    document.addEventListener('visibilitychange', () => {
        if (document.hidden) suspend();
        else hidden = false;
    });
    // Pointer lock needs a real mouse gesture. If a browser denies it let the
    // game use right-drag look, without swallowing subsequent attack clicks.
    let dragOnly = false;
    const denied = () => {
        if (!dragOnly) {
            warn(t('fallback'), 5000);
            dragOnly = true;
            send?.('unlocked');
        }
    };
    canvas.addEventListener('mousedown', e => {
        if (!send || dragOnly || e.button !== 0 || root.dataset.mode !== 'play' ||
            document.pointerLockElement || e.sourceCapabilities?.firesTouchEvents || !canvas.requestPointerLock) return;
        e.preventDefault();
        e.stopImmediatePropagation();
        canvas.focus({preventScroll:true});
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
        storage,
        coarse: matchMedia('(pointer: coarse)').matches,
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
