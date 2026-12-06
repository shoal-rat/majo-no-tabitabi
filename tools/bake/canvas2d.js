// Deterministic 2D canvas for the world bake. Evaluated in the game's page before any of its scripts: bake.mjs holds
// game.js back until window.__bakeCanvas.ready.
//
// Chrome draws 2D canvases with Skia's native code, and that differs between machines: x86 and ARM blend 8-bit colour
// with different rounding, and macOS (CoreText) and Linux (FreeType) rasterise glyphs differently. So the same game
// code painted a few canvas textures a few levels apart on a Mac and on a CI runner. Here every 2D context of the page
// gets a mirror drawn by CanvasKit (Skia compiled to WebAssembly, whose arithmetic is the same on every machine, with
// FreeType built in), fed the same calls; every pixel the page reads back (getImageData, so the flora atlas and every
// canvas texture the bake exports) and every text measurement comes from the mirror. The page's own canvases still
// draw as usual, so the game runs as it always does.
//
// Fonts: faces the game adds with new FontFace(...) are loaded into the mirror from the same files; text in a family
// the page did not load (a system font) cannot be reproduced, so it taints the canvas (window.__bakeCanvas.taintOf),
// as does any other source the mirror cannot reproduce. Images enter the mirror as their decoded bytes (read back
// through a WebGL texture, a copy with no arithmetic); an ImageBitmap is reproduced when it is a plain decode or a
// copy of a mirrored canvas, and taints when the browser cropped or resized it. Errors, early contexts and tainted reads are counted in
// window.__bakeCanvas; the bake fails on them.
(() => {
  'use strict';
  const CFG = __CANVAS_CFG__;
  const B = (window.__bakeCanvas = { ready: false, error: null, contexts: 0, early: 0, nErrors: 0, errors: [], warnings: {}, taintedReads: {}, fonts: [] });
  const warn = (k) => { B.warnings[k] = (B.warnings[k] || 0) + 1; };
  const fail = (where, e) => { B.nErrors++; if (B.errors.length < 20) B.errors.push(where + ': ' + String((e && (e.stack || e.message)) || e).slice(0, 400)); };
  let CK = null, scratch = null, ckResolve;
  const ckReady = new Promise((r) => { ckResolve = r; });

  const C2D = CanvasRenderingContext2D.prototype, HCE = HTMLCanvasElement.prototype;
  const O = {};
  for (const k of Object.getOwnPropertyNames(C2D)) { const d = Object.getOwnPropertyDescriptor(C2D, k); if (d && typeof d.value === 'function') O[k] = d.value; }
  const getCtx = HCE.getContext;
  const MIR = new WeakMap();     // CanvasRenderingContext2D → Mirror
  const ELM = new WeakMap();     // HTMLCanvasElement → Mirror
  const GRAD = new WeakMap();    // CanvasGradient → { kind, a, stops: [[offset, rgba]] }
  const P2D = new WeakMap();     // Path2D → recorded ops
  const IMGS = new WeakMap();    // image element → { key, img }
  const BITMAP = new WeakMap();  // ImageBitmap → { premul, taint, img } (from the createImageBitmap hook)
  const FONTS = new Map();       // family → [{ tf, lo, hi, italic }]
  const FONT_OBJ = new Map();    // 'face#|size' → CK.Font
  const FREE = new FinalizationRegistry((h) => { try { if (h.surf) h.surf.dispose(); } catch (e) { /* gone */ } });

  // ---- 2×3 matrices [a, b, c, d, e, f] (x' = a x + c y + e, y' = b x + d y + f), in JS doubles: Math.sin/cos are
  // V8's own, the same everywhere ----
  const I = [1, 0, 0, 1, 0, 0];
  const mul = (m, n) => [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
    m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]];
  const inv = (m) => {
    const det = m[0] * m[3] - m[1] * m[2];
    if (!det || !Number.isFinite(det)) return null;
    return [m[3] / det, -m[1] / det, -m[2] / det, m[0] / det, (m[2] * m[5] - m[3] * m[4]) / det, (m[1] * m[4] - m[0] * m[5]) / det];
  };
  const ap = (m, x, y) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];
  const m9 = (m) => [m[0], m[2], m[4], m[1], m[3], m[5], 0, 0, 1];
  const fin = (...v) => v.every((x) => Number.isFinite(x));
  const TAU = Math.PI * 2, DEG = 180 / Math.PI;

  const OPS = { 'source-over': 'SrcOver', 'source-in': 'SrcIn', 'source-out': 'SrcOut', 'source-atop': 'SrcATop', 'destination-over': 'DstOver',
    'destination-in': 'DstIn', 'destination-out': 'DstOut', 'destination-atop': 'DstATop', lighter: 'Plus', copy: 'Src', xor: 'Xor',
    multiply: 'Multiply', screen: 'Screen', overlay: 'Overlay', darken: 'Darken', lighten: 'Lighten', 'color-dodge': 'ColorDodge',
    'color-burn': 'ColorBurn', 'hard-light': 'HardLight', 'soft-light': 'SoftLight', difference: 'Difference', exclusion: 'Exclusion',
    hue: 'Hue', saturation: 'Saturation', color: 'Color', luminosity: 'Luminosity' };
  // composite modes that also clear what the shape does not cover (Canvas draws them through a full-canvas layer)
  const UNBOUNDED = new Set(['source-in', 'source-out', 'destination-in', 'destination-atop', 'copy']);

  /** Chrome's own serialisation of a colour ('#rrggbb' / 'rgba(r, g, b, a)') → [r, g, b, a] in 0..1. */
  function rgba(s) {
    let m = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(s);
    if (m) return [parseInt(m[1], 16) / 255, parseInt(m[2], 16) / 255, parseInt(m[3], 16) / 255, 1];
    m = /^rgba?\(\s*([\d.]+)[\s,]+([\d.]+)[\s,]+([\d.]+)(?:[\s,/]+([\d.]+))?\s*\)$/i.exec(s);
    if (m) return [m[1] / 255, m[2] / 255, m[3] / 255, m[4] === undefined ? 1 : Number(m[4])];
    warn('colour ' + String(s).slice(0, 40));
    return null;
  }
  const fillDesc = Object.getOwnPropertyDescriptor(C2D, 'fillStyle');
  function normColour(c) { fillDesc.set.call(scratch, '#000000'); fillDesc.set.call(scratch, c); return rgba(fillDesc.get.call(scratch)) || [0, 0, 0, 1]; }

  // ---- fonts ----
  function parseFont(s) {
    const m = /(?:^|\s)(\d*\.?\d+(?:e[+-]?\d+)?)px(?:\s*\/\s*\S+)?\s+(.+)$/.exec(s);
    if (!m) return null;
    let weight = 400, italic = false;
    for (const t of s.slice(0, m.index).split(/\s+/)) {
      if (t === 'bold' || t === 'bolder') weight = 700; else if (t === 'lighter') weight = 300;
      else if (/^\d+$/.test(t)) weight = Number(t); else if (t === 'italic' || t === 'oblique') italic = true;
    }
    return { size: Number(m[1]), weight, italic, fams: m[2].split(',').map((x) => x.trim().replace(/^["']|["']$/g, '')) };
  }
  function pickFace(fam, weight, italic) {
    const list = FONTS.get(fam);
    if (!list) return null;
    let best = null, bd = Infinity;
    for (const f of list) {
      const d = (weight < f.lo ? f.lo - weight : weight > f.hi ? weight - f.hi : 0) + (f.italic !== italic ? 1000 : 0);
      if (d < bd) { bd = d; best = f; }
    }
    return best;
  }
  function fontFor(face, size) {
    const k = face.id + '|' + size;
    let f = FONT_OBJ.get(k);
    if (!f) {
      f = new CK.Font(face.tf, size);
      f.setEdging(CK.FontEdging.AntiAlias); f.setHinting(CK.FontHinting.None); f.setSubpixel(true); f.setLinearMetrics(true);
      FONT_OBJ.set(k, f);
    }
    return f;
  }
  let faceIds = 0;
  async function registerFace(family, source, desc) {
    await ckReady;
    let bytes;
    if (typeof source === 'string') {
      const m = /url\(\s*["']?([^"')]+)["']?\s*\)/.exec(source);
      if (!m) { warn('font source ' + source.slice(0, 40)); return; }
      bytes = await (await fetch(new URL(m[1], document.baseURI))).arrayBuffer();
    } else if (source instanceof ArrayBuffer) bytes = source;
    else if (source && source.buffer) bytes = source.buffer.slice(source.byteOffset, source.byteOffset + source.byteLength);
    else { warn('font source'); return; }
    const tf = CK.Typeface.MakeTypefaceFromData(bytes);
    if (!tf) { warn('font unreadable ' + family); return; }
    const w = String((desc && desc.weight) || '400').trim().split(/\s+/).map((x) => (x === 'bold' ? 700 : x === 'normal' ? 400 : Number(x)));
    const fam = String(family).trim().replace(/^["']|["']$/g, '');
    if (!FONTS.has(fam)) FONTS.set(fam, []);
    FONTS.get(fam).push({ id: ++faceIds, tf, lo: w[0], hi: w.length > 1 ? w[1] : w[0], italic: /italic|oblique/.test((desc && desc.style) || '') });
    B.fonts.push(fam);
  }
  if (window.FontFace) {
    const FF = window.FontFace, load = FF.prototype.load, pending = new WeakMap();
    window.FontFace = new Proxy(FF, {
      construct(T, args, nt) {
        const ff = Reflect.construct(T, args, nt);
        pending.set(ff, registerFace(args[0], args[1], args[2] || {}).catch((e) => fail('FontFace', e)));
        return ff;
      },
    });
    // the game awaits load() before it draws text: the mirror has the face by then too
    FF.prototype.load = function () { const p = load.call(this); const r = pending.get(this); return r ? Promise.all([p, r]).then(() => p) : p; };
  }

  // ---- paths: built in device space, as Canvas does (points go through the transform current when they are added) ----
  class Sink {
    constructor() { this.pb = new CK.PathBuilder(); this.has = false; this.start = [0, 0]; this.last = [0, 0]; }
    del() { this.pb.delete(); }
    moveTo(m, x, y) { if (!fin(x, y)) return; const p = ap(m, x, y); this.pb.moveTo(p[0], p[1]); this.has = true; this.start = this.last = p; }
    lineTo(m, x, y) {
      if (!fin(x, y)) return;
      if (!this.has) { this.moveTo(m, x, y); return; }
      const p = ap(m, x, y); this.pb.lineTo(p[0], p[1]); this.last = p;
    }
    quadraticCurveTo(m, cx, cy, x, y) {
      if (!fin(cx, cy, x, y)) return;
      if (!this.has) this.moveTo(m, cx, cy);
      const c = ap(m, cx, cy), p = ap(m, x, y); this.pb.quadTo(c[0], c[1], p[0], p[1]); this.last = p;
    }
    bezierCurveTo(m, ax, ay, bx, by, x, y) {
      if (!fin(ax, ay, bx, by, x, y)) return;
      if (!this.has) this.moveTo(m, ax, ay);
      const a = ap(m, ax, ay), b = ap(m, bx, by), p = ap(m, x, y); this.pb.cubicTo(a[0], a[1], b[0], b[1], p[0], p[1]); this.last = p;
    }
    closePath() { if (this.has) { this.pb.close(); this.last = this.start; } }
    rect(m, x, y, w, h) {
      if (!fin(x, y, w, h)) return;
      this.moveTo(m, x, y); this.lineTo(m, x + w, y); this.lineTo(m, x + w, y + h); this.lineTo(m, x, y + h); this.closePath();
    }
    /** a user-space path, moved into device space by m and appended (extend: joined to the current point) */
    append(m, userPath, extend) {
      const b = new CK.PathBuilder(userPath); b.transform(m9(m)); const p = b.detachAndDelete();
      this.pb.addPath(p, !!(extend && this.has));
      p.delete();
    }
    ellipse(m, x, y, rx, ry, rot, a0, a1, ccw) {
      if (!fin(x, y, rx, ry, rot, a0, a1) || rx < 0 || ry < 0) return;
      let sw;
      if (!ccw && a1 - a0 >= TAU) sw = TAU;
      else if (ccw && a0 - a1 >= TAU) sw = -TAU;
      else { sw = (a1 - a0) % TAU; if (!ccw && sw < 0) sw += TAU; else if (ccw && sw > 0) sw -= TAU; }
      const L = mul(m, [Math.cos(rot), Math.sin(rot), -Math.sin(rot), Math.cos(rot), x, y]);
      const t = new CK.PathBuilder();
      if (rx === 0 || ry === 0) { t.moveTo(rx * Math.cos(a0), ry * Math.sin(a0)); t.lineTo(rx * Math.cos(a0 + sw), ry * Math.sin(a0 + sw)); }
      else {
        const oval = CK.LTRBRect(-rx, -ry, rx, ry);
        if (Math.abs(sw) >= TAU) { t.arcToOval(oval, a0 * DEG, sw / 2 * DEG, true); t.arcToOval(oval, (a0 + sw / 2) * DEG, sw / 2 * DEG, false); }
        else t.arcToOval(oval, a0 * DEG, sw * DEG, true);
      }
      t.transform(m9(L));
      const p = t.detachAndDelete();
      this.pb.addPath(p, this.has);
      p.delete();
      this.last = ap(L, rx * Math.cos(a0 + sw), ry * Math.sin(a0 + sw));
      if (!this.has) this.start = ap(L, rx * Math.cos(a0), ry * Math.sin(a0));
      this.has = true;
    }
    arc(m, x, y, r, a0, a1, ccw) { this.ellipse(m, x, y, r, r, 0, a0, a1, ccw); }
    arcTo(m, x1, y1, x2, y2, r) {
      if (!fin(x1, y1, x2, y2, r) || r < 0) return;
      if (!this.has) { this.moveTo(m, x1, y1); return; }
      const iv = inv(m);
      if (!iv) return;
      const p0 = ap(iv, this.last[0], this.last[1]);
      const t = new CK.PathBuilder(); t.moveTo(p0[0], p0[1]); t.arcToTangent(x1, y1, x2, y2, r);
      const up = t.detachAndDelete();
      const n = up.countPoints(), e = n ? up.getPoint(n - 1) : p0;
      this.append(m, up, true); up.delete();
      this.last = ap(m, e[0], e[1]);
    }
    roundRect(m, x, y, w, h, radii) {
      if (!fin(x, y, w, h)) return;
      let rs = radii === undefined ? [0] : Array.isArray(radii) || (radii && typeof radii[Symbol.iterator] === 'function') ? Array.from(radii) : [radii];
      rs = rs.map((r) => (typeof r === 'number' ? [r, r] : [Number(r.x) || 0, Number(r.y) || 0]));
      const [tl, tr, br, bl] = rs.length === 1 ? [rs[0], rs[0], rs[0], rs[0]] : rs.length === 2 ? [rs[0], rs[1], rs[0], rs[1]]
        : rs.length === 3 ? [rs[0], rs[1], rs[2], rs[1]] : rs;
      const l = Math.min(x, x + w), r = Math.max(x, x + w), tp = Math.min(y, y + h), bt = Math.max(y, y + h);
      const rr = new Float32Array([l, tp, r, bt, tl[0], tl[1], tr[0], tr[1], br[0], br[1], bl[0], bl[1]]);
      const t = new CK.PathBuilder(); t.addRRect(rr); const up = t.detachAndDelete();
      this.append(m, up, false); up.delete();
      this.moveTo(m, x, y);
    }
  }
  /** replay a Path2D's recorded ops into a new Sink, in device space through m */
  function replay(ops, m, sink = new Sink()) {
    for (const [op, a] of ops) {
      if (op === 'svg') { const p = CK.Path.MakeFromSVGString(a[0]); if (p) { sink.append(m, p, false); p.delete(); sink.has = true; } }
      else if (op === 'addPath') {
        const t = a[1] ? [a[1].a ?? a[1].m11 ?? 1, a[1].b ?? a[1].m12 ?? 0, a[1].c ?? a[1].m21 ?? 0, a[1].d ?? a[1].m22 ?? 1, a[1].e ?? a[1].m41 ?? 0, a[1].f ?? a[1].m42 ?? 0] : I;
        const s = replay(a[0], mul(m, t)); const p = s.pb.detachAndDelete(); sink.pb.addPath(p, false); p.delete(); sink.has = sink.has || s.has;
      } else if (op === 'closePath') sink.closePath();
      else if (sink[op]) sink[op](m, ...a);
    }
    return sink;
  }

  // ---- image pixels: a WebGL texture upload and read-back copies the decoded bytes (no premultiply, no colour
  // conversion), where drawing into a 2D canvas would go through Skia's machine-specific arithmetic ----
  let gl = null, glTex = null, glFb = null;
  function glPixels(src, w, h, premul) {
    if (!gl) {
      gl = getCtx.call(document.createElement('canvas'), 'webgl2', { antialias: false, depth: false, stencil: false });
      if (!gl) throw new Error('no WebGL2 context for image read-back');
      glTex = gl.createTexture(); glFb = gl.createFramebuffer();
    }
    gl.bindTexture(gl.TEXTURE_2D, glTex);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, !!premul);
    gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, src);
    gl.bindFramebuffer(gl.FRAMEBUFFER, glFb);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, glTex, 0);
    const out = new Uint8Array(w * h * 4);
    gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, out);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    const e = gl.getError();
    if (e) throw new Error('WebGL read-back error ' + e);
    return out;
  }
  // ImageBitmaps: a plain decode (three's GLTFLoader: premultiplyAlpha 'none') is read back exactly; one made from a
  // mirrored canvas takes the mirror's pixels; a resized one would carry Chrome's scaler, so it taints what it touches
  if (typeof window.createImageBitmap === 'function') {
    const cib = window.createImageBitmap;
    window.createImageBitmap = function (src, ...rest) {
      const opts = rest.length === 1 || rest.length === 5 ? rest[rest.length - 1] || {} : {};
      const crop = rest.length >= 4;
      let rec;
      if (src instanceof HTMLCanvasElement) {
        const mm = ELM.get(src);
        rec = mm && mm.surf && !crop && !opts.resizeWidth && !opts.resizeHeight && opts.imageOrientation !== 'flipY'
          ? { img: mm.surf.makeImageSnapshot(), taint: mm.taint } : { taint: 'ImageBitmap of a canvas' + (mm ? ' (cropped, resized or flipped)' : ' without a 2D mirror') };
      } else if (typeof OffscreenCanvas !== 'undefined' && src instanceof OffscreenCanvas) rec = { taint: 'ImageBitmap of an OffscreenCanvas' };
      else if (crop || opts.resizeWidth || opts.resizeHeight) rec = { taint: 'ImageBitmap cropped or resized by the browser' };
      else if (typeof ImageBitmap !== 'undefined' && src instanceof ImageBitmap) rec = BITMAP.get(src) || { taint: 'ImageBitmap of an unknown ImageBitmap' };
      else rec = { premul: opts.premultiplyAlpha !== 'none', taint: null };
      return cib.call(this, src, ...rest).then((bm) => { BITMAP.set(bm, rec); return bm; });
    };
  }

  // ---- the mirror of one canvas ----
  const fresh = () => ({ m: I, fill: { c: [0, 0, 0, 1] }, stroke: { c: [0, 0, 0, 1] }, alpha: 1, op: 'source-over', lw: 1, cap: 'butt', join: 'miter',
    miter: 10, dash: [], dashOff: 0, font: '10px sans-serif', align: 'start', base: 'alphabetic', filter: 'none', smooth: true, quality: 'low',
    shBlur: 0, shColor: [0, 0, 0, 0], shX: 0, shY: 0 });
  const wDesc = Object.getOwnPropertyDescriptor(HCE, 'width'), hDesc = Object.getOwnPropertyDescriptor(HCE, 'height');

  class Mirror {
    constructor(el) { this.el = el; this.hold = { surf: null }; FREE.register(el, this.hold); this.path = null; this.alloc(); }
    alloc() {
      if (this.hold.surf) { this.hold.surf.dispose(); this.hold.surf = null; }
      const w = wDesc.get.call(this.el), h = hDesc.get.call(this.el);
      this.w = w; this.h = h; this.taint = null;
      this.surf = w > 0 && h > 0 ? CK.MakeSurface(w, h) : null;
      if (w > 0 && h > 0 && !this.surf) throw new Error(`no ${w}x${h} surface`);
      this.hold.surf = this.surf;
      this.cv = this.surf ? this.surf.getCanvas() : null;
      if (this.cv) this.cv.clear(CK.TRANSPARENT);
      this.st = fresh(); this.stack = [];
      this.beginPath();
    }
    beginPath() { if (this.path) this.path.del(); this.path = new Sink(); }
    blurSigma() {
      const f = this.st.filter;
      if (!f || f === 'none') return 0;
      const m = /^blur\(\s*(\d*\.?\d+)px\s*\)$/.exec(f);
      if (m) return Number(m[1]);
      this.taint = this.taint || 'canvas filter ' + f; warn('filter ' + f);
      return 0;
    }
    shader(g, local) {
      const st = g.stops.slice().sort((p, q) => p[0] - q[0]);
      if (!st.length) return null;
      let pos = st.map((s) => s[0]), cols = st.map((s) => s[1]);
      if (st.length === 1) { pos = [0, 1]; cols = [cols[0], cols[0]]; }
      const colors = new Float32Array(cols.length * 4);
      cols.forEach((c, i) => colors.set(c, i * 4));
      const lm = m9(local || I), PREMUL = 1;
      const a = g.a;
      if (g.kind === 'linear') {
        if (a[0] === a[2] && a[1] === a[3]) return null;
        return CK.Shader.MakeLinearGradient([a[0], a[1]], [a[2], a[3]], colors, pos, CK.TileMode.Clamp, lm, PREMUL);
      }
      if (g.kind === 'radial') {
        if (a[0] === a[3] && a[1] === a[4] && a[2] === a[5]) return null;
        return CK.Shader.MakeTwoPointConicalGradient([a[0], a[1]], a[2], [a[3], a[4]], a[5], colors, pos, CK.TileMode.Clamp, lm, PREMUL);
      }
      const r = mul(local || I, [Math.cos(a[0]), Math.sin(a[0]), -Math.sin(a[0]), Math.cos(a[0]), a[1], a[2]]);
      return CK.Shader.MakeSweepGradient(0, 0, colors, pos, CK.TileMode.Clamp, m9(r), PREMUL);
    }
    /** paint for a fill / stroke style; local: the matrix the style's coordinates are in (null: the canvas matrix) */
    paint(style, local) {
      const p = new CK.Paint(); p.setAntiAlias(true);
      const a = this.st.alpha;
      if (style.c) p.setColor(CK.Color4f(style.c[0], style.c[1], style.c[2], style.c[3] * a));
      else {
        const sh = this.shader(style.g, local);
        if (!sh) p.setColor(CK.Color4f(0, 0, 0, 0));
        else { p.setColor(CK.Color4f(0, 0, 0, a)); p.setShader(sh); sh.delete(); }
      }
      return p;
    }
    strokeOpts(p) {
      const st = this.st;
      p.setStyle(CK.PaintStyle.Stroke); p.setStrokeWidth(st.lw);
      p.setStrokeCap(st.cap === 'round' ? CK.StrokeCap.Round : st.cap === 'square' ? CK.StrokeCap.Square : CK.StrokeCap.Butt);
      p.setStrokeJoin(st.join === 'round' ? CK.StrokeJoin.Round : st.join === 'bevel' ? CK.StrokeJoin.Bevel : CK.StrokeJoin.Miter);
      p.setStrokeMiter(st.miter);
      if (st.dash.length) { const e = CK.PathEffect.MakeDash(st.dash, st.dashOff); p.setPathEffect(e); e.delete(); }
    }
    /** run a draw with the canvas's compositing: filter and shadow in device space, unbounded modes through a layer */
    composite(draw) {
      const st = this.st, cv = this.cv;
      const blur = this.blurSigma(), shadow = st.shColor[3] > 0 && (st.shBlur > 0 || st.shX !== 0 || st.shY !== 0);
      const mode = CK.BlendMode[OPS[st.op] || 'SrcOver'];
      if (!UNBOUNDED.has(st.op) && !blur && !shadow) { draw(mode); return; }
      const lp = new CK.Paint();
      lp.setBlendMode(mode);
      let f = blur ? CK.ImageFilter.MakeBlur(blur, blur, CK.TileMode.Decal, null) : null;
      if (shadow) {
        const s = CK.ImageFilter.MakeDropShadow(st.shX, st.shY, st.shBlur / 2, st.shBlur / 2, CK.Color4f(...st.shColor), f);
        if (f) f.delete();
        f = s;
      }
      if (f) { lp.setImageFilter(f); f.delete(); }
      cv.saveLayer(lp, null); lp.delete();
      draw(CK.BlendMode.SrcOver);
      cv.restore();
    }
    devPath(a) {
      let path;
      const p2 = a[0] instanceof Path2D ? a[0] : null;
      const rule = p2 ? a[1] : a[0];
      if (p2) path = replay(P2D.get(p2) || [], this.st.m).pb.detachAndDelete();
      else path = this.path.pb.snapshot();
      path.setFillType(rule === 'evenodd' ? CK.FillType.EvenOdd : CK.FillType.Winding);
      return path;
    }
    fillPath(path) {
      this.composite((mode) => { const p = this.paint(this.st.fill, this.st.m); p.setBlendMode(mode); this.cv.drawPath(path, p); p.delete(); });
    }
    strokeUser(user) {
      this.composite((mode) => {
        const p = this.paint(this.st.stroke, null); this.strokeOpts(p); p.setBlendMode(mode);
        this.cv.save(); this.cv.concat(m9(this.st.m)); this.cv.drawPath(user, p); this.cv.restore(); p.delete();
      });
    }
    devRect(x, y, w, h) {
      const t = new CK.PathBuilder(), m = this.st.m;
      for (const [i, [px, py]] of [[x, y], [x + w, y], [x + w, y + h], [x, y + h]].entries()) { const q = ap(m, px, py); if (i) t.lineTo(q[0], q[1]); else t.moveTo(q[0], q[1]); }
      t.close();
      return t.detachAndDelete();
    }
    // -- the API --
    fill(a) { if (!this.cv) return; const path = this.devPath(a); this.fillPath(path); path.delete(); }
    stroke(a) {
      if (!this.cv) return;
      let user;
      if (a[0] instanceof Path2D) user = replay(P2D.get(a[0]) || [], I).pb.detachAndDelete();
      else {
        const iv = inv(this.st.m);
        if (!iv) return;
        const snap = this.path.pb.snapshot(), b = new CK.PathBuilder(snap); snap.delete(); b.transform(m9(iv)); user = b.detachAndDelete();
      }
      this.strokeUser(user); user.delete();
    }
    clip(a) { if (!this.cv) return; const path = this.devPath(a); this.cv.clipPath(path, CK.ClipOp.Intersect, true); path.delete(); }
    fillRect(x, y, w, h) { if (!this.cv || !fin(x, y, w, h) || !w || !h) return; const p = this.devRect(x, y, w, h); this.fillPath(p); p.delete(); }
    strokeRect(x, y, w, h) {
      if (!this.cv || !fin(x, y, w, h) || (!w && !h)) return;
      const t = new CK.PathBuilder();
      if (!w || !h) { t.moveTo(x, y); t.lineTo(x + w, y + h); } else t.addRect(CK.XYWHRect(x, y, w, h));
      const u = t.detachAndDelete(); this.strokeUser(u); u.delete();
    }
    clearRect(x, y, w, h) {
      if (!this.cv || !fin(x, y, w, h) || !w || !h) return;
      const path = this.devRect(x, y, w, h), p = new CK.Paint();
      p.setAntiAlias(true); p.setBlendMode(CK.BlendMode.Clear);
      this.cv.drawPath(path, p); p.delete();
      const b = path.getBounds(); path.delete();
      if (b[0] <= 0 && b[1] <= 0 && b[2] >= this.w && b[3] >= this.h) this.taint = null; // the whole canvas is fresh again
    }
    imageOf(src) {
      if (src instanceof HTMLCanvasElement) {
        const mm = ELM.get(src);
        if (mm) return mm.surf ? { img: mm.surf.makeImageSnapshot(), taint: mm.taint, own: true } : null;
        return { taint: 'drawn from a canvas without a 2D mirror' };
      }
      if (typeof ImageBitmap !== 'undefined' && src instanceof ImageBitmap) {
        const rec = BITMAP.get(src);
        if (!rec) return { taint: 'drawn from an ImageBitmap made before the hook' };
        if (rec.taint) return { taint: rec.taint };
        if (rec.img) return { img: rec.img, taint: null, own: false };
        return this.decoded(src, rec.premul, false);
      }
      if (src instanceof HTMLImageElement) return this.decoded(src, false, true);
      return { taint: 'drawn from ' + ((src && src.constructor && src.constructor.name) || 'an unknown source') };
    }
    /** pixels of a decoded image as the page decoded them, read through a WebGL texture: a byte copy, no arithmetic */
    decoded(src, premul, cache) {
      const key = cache ? src.currentSrc || src.src || '' : null;
      const hit = cache && IMGS.get(src);
      if (hit && hit.key === key) return { img: hit.img, taint: null, own: false };
      const w = src.naturalWidth || src.width, h = src.naturalHeight || src.height;
      if (!(w > 0 && h > 0)) return null;
      const px = glPixels(src, w, h, premul);
      const img = CK.MakeImage({ width: w, height: h, alphaType: premul ? CK.AlphaType.Premul : CK.AlphaType.Unpremul, colorType: CK.ColorType.RGBA_8888,
        colorSpace: CK.ColorSpace.SRGB }, px, w * 4);
      if (!img) throw new Error('MakeImage failed');
      if (cache) { const old = IMGS.get(src); if (old) old.img.delete(); IMGS.set(src, { key, img }); return { img, taint: null, own: false }; }
      return { img, taint: null, own: true };
    }
    drawImage(a) {
      if (!this.cv) return;
      const im = this.imageOf(a[0]);
      if (!im) return;
      if (!im.img) { this.taint = this.taint || im.taint; warn(im.taint); return; }
      try {
        const iw = im.img.width(), ih = im.img.height();
        let sx = 0, sy = 0, sw = iw, sh = ih, dx, dy, dw, dh;
        if (a.length >= 9) [sx, sy, sw, sh, dx, dy, dw, dh] = a.slice(1, 9).map(Number);
        else if (a.length >= 5) [dx, dy, dw, dh] = a.slice(1, 5).map(Number);
        else { [dx, dy] = a.slice(1, 3).map(Number); dw = iw; dh = ih; }
        if (!fin(sx, sy, sw, sh, dx, dy, dw, dh)) return;
        if (sw < 0) { sx += sw; sw = -sw; } if (sh < 0) { sy += sh; sh = -sh; }
        if (dw < 0) { dx += dw; dw = -dw; } if (dh < 0) { dy += dh; dh = -dh; }
        if (!sw || !sh || !dw || !dh) return;
        // clip the source rectangle to the image, moving the destination with it
        const kx = dw / sw, ky = dh / sh;
        if (sx < 0) { dx -= sx * kx; dw += sx * kx; sw += sx; sx = 0; }
        if (sy < 0) { dy -= sy * ky; dh += sy * ky; sh += sy; sy = 0; }
        if (sx + sw > iw) { dw -= (sx + sw - iw) * kx; sw = iw - sx; }
        if (sy + sh > ih) { dh -= (sy + sh - ih) * ky; sh = ih - sy; }
        if (sw <= 0 || sh <= 0 || dw <= 0 || dh <= 0) return;
        this.composite((mode) => {
          const p = new CK.Paint(); p.setAntiAlias(true); p.setAlphaf(this.st.alpha); p.setBlendMode(mode);
          this.cv.save(); this.cv.concat(m9(this.st.m));
          const S = CK.XYWHRect(sx, sy, sw, sh), D = CK.XYWHRect(dx, dy, dw, dh);
          const fm = this.st.smooth ? CK.FilterMode.Linear : CK.FilterMode.Nearest;
          const mm = this.st.smooth && this.st.quality !== 'low' ? CK.MipmapMode.Linear : CK.MipmapMode.None;
          this.cv.drawImageRectOptions(im.img, S, D, fm, mm, p);
          this.cv.restore(); p.delete();
        });
        if (im.taint) { this.taint = this.taint || im.taint; warn(im.taint); }
      } finally { if (im.own) im.img.delete(); }
    }
    putImageData(a) {
      if (!this.cv) return;
      const d = a[0];
      const dx = Math.trunc(a[1]), dy = Math.trunc(a[2]);
      let x0 = 0, y0 = 0, w = d.width, h = d.height;
      if (a.length >= 7) {
        let X = Math.trunc(a[3]), Y = Math.trunc(a[4]), Wd = Math.trunc(a[5]), Hd = Math.trunc(a[6]);
        if (Wd < 0) { X += Wd; Wd = -Wd; } if (Hd < 0) { Y += Hd; Hd = -Hd; }
        if (X < 0) { Wd += X; X = 0; } if (Y < 0) { Hd += Y; Y = 0; }
        if (X + Wd > d.width) Wd = d.width - X; if (Y + Hd > d.height) Hd = d.height - Y;
        if (Wd <= 0 || Hd <= 0) return;
        x0 = X; y0 = Y; w = Wd; h = Hd;
      }
      const src = d.data;
      let buf;
      if (x0 === 0 && w === d.width) buf = new Uint8Array(src.buffer, src.byteOffset + y0 * d.width * 4, w * h * 4);
      else {
        buf = new Uint8Array(w * h * 4);
        for (let r = 0; r < h; r++) buf.set(src.subarray(((y0 + r) * d.width + x0) * 4, ((y0 + r) * d.width + x0 + w) * 4), r * w * 4);
      }
      this.cv.writePixels(buf, w, h, dx + x0, dy + y0, CK.AlphaType.Unpremul, CK.ColorType.RGBA_8888, CK.ColorSpace.SRGB);
    }
    getImageData(a, real) {
      const W = real.width, H = real.height;
      let x = Math.trunc(a[0]), y = Math.trunc(a[1]);
      if (Math.trunc(a[2]) < 0) x -= W;
      if (Math.trunc(a[3]) < 0) y -= H;
      const out = new Uint8ClampedArray(W * H * 4);
      if (this.cv) {
        const ix0 = Math.max(x, 0), iy0 = Math.max(y, 0), ix1 = Math.min(x + W, this.w), iy1 = Math.min(y + H, this.h);
        if (ix1 > ix0 && iy1 > iy0) {
          const iw = ix1 - ix0, px = this.cv.readPixels(ix0, iy0, { width: iw, height: iy1 - iy0, colorType: CK.ColorType.RGBA_8888, alphaType: CK.AlphaType.Unpremul, colorSpace: CK.ColorSpace.SRGB });
          if (!px) throw new Error('readPixels failed');
          for (let r = 0; r < iy1 - iy0; r++) out.set(px.subarray(r * iw * 4, (r + 1) * iw * 4), ((iy0 - y + r) * W + (ix0 - x)) * 4);
        }
      }
      if (this.taint) B.taintedReads[this.taint] = (B.taintedReads[this.taint] || 0) + 1;
      return new ImageData(out, W, H);
    }
    /** text laid out with the faces the page loaded: [{ font, ids, adv }], width, primary ascent / descent */
    layout(text) {
      const f = parseFont(this.st.font);
      if (!f) return null;
      const faces = f.fams.map((n) => pickFace(n, f.weight, f.italic)).filter(Boolean);
      if (!faces.length) return null;
      const runs = [];
      let missing = 0;
      for (const ch of Array.from(text)) {
        let face = null, id = 0;
        for (const fc of faces) { const ids = fc.tf.getGlyphIDs(ch); if (ids.length === 1 && ids[0]) { face = fc; id = ids[0]; break; } }
        if (!face) { if (!/\s/.test(ch)) missing++; face = faces[0]; }
        const last = runs[runs.length - 1];
        if (last && last.face === face) last.ids.push(id); else runs.push({ face, ids: [id] });
      }
      let width = 0;
      for (const r of runs) { r.font = fontFor(r.face, f.size); r.adv = Array.from(r.font.getGlyphWidths(r.ids)); for (const a of r.adv) width += a; }
      const mt = fontFor(faces[0], f.size).getMetrics();
      return { runs, width, ascent: -mt.ascent, descent: mt.descent, missing };
    }
    /** offset of the alphabetic baseline below the textBaseline line */
    baseShift(L) {
      const b = this.st.base;
      return b === 'top' ? L.ascent : b === 'hanging' ? L.ascent * 0.8 : b === 'middle' ? (L.ascent - L.descent) / 2 : b === 'bottom' || b === 'ideographic' ? -L.descent : 0;
    }
    alignShift(w) { const a = this.st.align; return a === 'center' ? -w / 2 : a === 'right' || a === 'end' ? -w : 0; }
    text(kind, a) {
      if (!this.cv) return;
      const s = String(a[0]).replace(/[\t\n\f\r]/g, ' ');
      const x = Number(a[1]), y = Number(a[2]), maxW = a.length > 3 && a[3] !== undefined ? Number(a[3]) : Infinity;
      if (!fin(x, y) || !(maxW > 0)) return;
      const L = this.layout(s);
      if (!L) { this.taint = this.taint || 'text in a font the page did not load'; warn('text without a loaded face: ' + this.st.font); return; }
      if (L.missing) { this.taint = this.taint || 'glyph missing from the loaded faces'; warn('missing glyphs: ' + this.st.font); }
      const k = L.width > maxW ? maxW / L.width : 1;
      const x0 = x + this.alignShift(L.width * k), y0 = y + this.baseShift(L);
      this.composite((mode) => {
        const p = this.paint(kind === 'fill' ? this.st.fill : this.st.stroke, null);
        if (kind === 'stroke') this.strokeOpts(p);
        p.setBlendMode(mode);
        this.cv.save(); this.cv.concat(m9(this.st.m));
        let pen = 0;
        for (const r of L.runs) {
          const pos = new Float32Array(r.ids.length * 2);
          for (let i = 0; i < r.ids.length; i++) { pos[i * 2] = pen; pen += r.adv[i] * k; }
          if (k !== 1) r.font.setScaleX(k);
          this.cv.drawGlyphs(r.ids, pos, x0, y0, r.font, p);
          if (k !== 1) r.font.setScaleX(1);
        }
        this.cv.restore(); p.delete();
      });
    }
    measure(text) {
      const L = this.layout(String(text).replace(/[\t\n\f\r]/g, ' '));
      if (!L) { warn('measureText without a loaded face: ' + this.st.font); return null; }
      let left = Infinity, right = -Infinity, top = Infinity, bottom = -Infinity, pen = 0;
      for (const r of L.runs) {
        const b = r.font.getGlyphBounds(r.ids);
        for (let i = 0; i < r.ids.length; i++) {
          const l = b[i * 4], t = b[i * 4 + 1], rr = b[i * 4 + 2], bb = b[i * 4 + 3];
          if (rr > l && bb > t) { left = Math.min(left, pen + l); right = Math.max(right, pen + rr); top = Math.min(top, t); bottom = Math.max(bottom, bb); }
          pen += r.adv[i];
        }
      }
      if (left === Infinity) left = right = top = bottom = 0;
      const ax = -this.alignShift(L.width), oy = this.baseShift(L);
      return {
        width: L.width,
        actualBoundingBoxLeft: ax - left, actualBoundingBoxRight: right - ax,
        actualBoundingBoxAscent: -(oy + top), actualBoundingBoxDescent: oy + bottom,
        fontBoundingBoxAscent: L.ascent - oy, fontBoundingBoxDescent: L.descent + oy,
        emHeightAscent: L.ascent - oy, emHeightDescent: L.descent + oy,
        alphabeticBaseline: -oy, hangingBaseline: L.ascent * 0.8 - oy, ideographicBaseline: -L.descent - oy,
      };
    }
    set(p, v) {
      const st = this.st;
      switch (p) {
        case 'fillStyle': case 'strokeStyle': {
          let s;
          if (typeof v === 'string') s = { c: rgba(v) || [0, 0, 0, 1] };
          else if (GRAD.has(v)) s = { g: GRAD.get(v) };
          else { s = { c: [0, 0, 0, 0] }; this.taint = this.taint || 'pattern style'; warn('pattern style'); }
          if (p === 'fillStyle') st.fill = s; else st.stroke = s;
          break;
        }
        case 'globalAlpha': st.alpha = v; break;
        case 'globalCompositeOperation': if (OPS[v]) st.op = v; else warn('composite ' + v); break;
        case 'lineWidth': st.lw = v; break;
        case 'lineCap': st.cap = v; break;
        case 'lineJoin': st.join = v; break;
        case 'miterLimit': st.miter = v; break;
        case 'lineDashOffset': st.dashOff = v; break;
        case 'font': st.font = v; break;
        case 'textAlign': st.align = v; break;
        case 'textBaseline': st.base = v; break;
        case 'filter': st.filter = v; break;
        case 'imageSmoothingEnabled': st.smooth = v; break;
        case 'imageSmoothingQuality': st.quality = v; break;
        case 'shadowBlur': st.shBlur = v; break;
        case 'shadowColor': st.shColor = rgba(v) || [0, 0, 0, 0]; break;
        case 'shadowOffsetX': st.shX = v; break;
        case 'shadowOffsetY': st.shY = v; break;
        case 'direction': if (v === 'rtl') { this.taint = this.taint || 'right-to-left text'; warn('direction rtl'); } break;
        case 'letterSpacing': case 'wordSpacing': if (v && v !== '0px') { this.taint = this.taint || p; warn(p); } break;
        default: break;
      }
    }
  }

  // ---- hooks: the page's own call first (it validates and throws as before), then the mirror ----
  HCE.getContext = function (type, opts) {
    const ctx = getCtx.call(this, type, opts);
    if (ctx && type === '2d' && !MIR.has(ctx)) {
      if (!CK) B.early++;
      else {
        try { const m = new Mirror(this); MIR.set(ctx, m); ELM.set(this, m); B.contexts++; } catch (e) { fail('getContext', e); }
      }
    }
    return ctx;
  };
  for (const [p, d] of [['width', wDesc], ['height', hDesc]]) {
    Object.defineProperty(HCE, p, {
      configurable: true, enumerable: d.enumerable, get: d.get,
      set(v) { d.set.call(this, v); const m = ELM.get(this); if (m) { try { m.alloc(); } catch (e) { fail('resize', e); } } },
    });
  }
  for (const p of ['fillStyle', 'strokeStyle', 'globalAlpha', 'globalCompositeOperation', 'lineWidth', 'lineCap', 'lineJoin', 'miterLimit',
    'lineDashOffset', 'font', 'textAlign', 'textBaseline', 'filter', 'imageSmoothingEnabled', 'imageSmoothingQuality', 'shadowBlur', 'shadowColor',
    'shadowOffsetX', 'shadowOffsetY', 'direction', 'letterSpacing', 'wordSpacing']) {
    const d = Object.getOwnPropertyDescriptor(C2D, p);
    if (!d || !d.set) continue;
    Object.defineProperty(C2D, p, {
      configurable: true, enumerable: d.enumerable, get: d.get,
      set(v) { d.set.call(this, v); const m = MIR.get(this); if (m) { try { m.set(p, d.get.call(this)); } catch (e) { fail(p, e); } } },
    });
  }
  const hook = (name, fn, replace = false) => {
    const orig = O[name];
    if (!orig) return;
    C2D[name] = function (...a) {
      const r = orig.apply(this, a);
      const m = MIR.get(this);
      if (m) {
        try { const v = fn(m, a, r, this); if (replace && v != null) return v; } catch (e) { fail(name, e); }
      }
      return r;
    };
  };
  for (const n of ['moveTo', 'lineTo', 'quadraticCurveTo', 'bezierCurveTo', 'rect', 'arcTo']) hook(n, (m, a) => m.path[n](m.st.m, ...a.map(Number)));
  hook('arc', (m, a) => m.path.arc(m.st.m, Number(a[0]), Number(a[1]), Number(a[2]), Number(a[3]), Number(a[4]), !!a[5]));
  hook('ellipse', (m, a) => m.path.ellipse(m.st.m, ...a.slice(0, 7).map(Number), !!a[7]));
  hook('roundRect', (m, a) => m.path.roundRect(m.st.m, Number(a[0]), Number(a[1]), Number(a[2]), Number(a[3]), a[4]));
  hook('closePath', (m) => m.path.closePath());
  hook('beginPath', (m) => m.beginPath());
  hook('save', (m) => { m.stack.push({ ...m.st, dash: m.st.dash.slice() }); if (m.cv) m.cv.save(); });
  hook('restore', (m) => { if (!m.stack.length) return; m.st = m.stack.pop(); if (m.cv) m.cv.restore(); });
  hook('translate', (m, a) => { const [x, y] = a.map(Number); if (fin(x, y)) m.st.m = mul(m.st.m, [1, 0, 0, 1, x, y]); });
  hook('scale', (m, a) => { const [x, y] = a.map(Number); if (fin(x, y)) m.st.m = mul(m.st.m, [x, 0, 0, y, 0, 0]); });
  hook('rotate', (m, a) => { const t = Number(a[0]); if (fin(t)) m.st.m = mul(m.st.m, [Math.cos(t), Math.sin(t), -Math.sin(t), Math.cos(t), 0, 0]); });
  hook('transform', (m, a) => { const v = a.slice(0, 6).map(Number); if (fin(...v)) m.st.m = mul(m.st.m, v); });
  hook('setTransform', (m, a, r, ctx) => { const t = O.getTransform.call(ctx); m.st.m = [t.a, t.b, t.c, t.d, t.e, t.f]; }); // set from values: exact
  hook('resetTransform', (m) => { m.st.m = I; });
  hook('setLineDash', (m, a, r, ctx) => { m.st.dash = O.getLineDash.call(ctx).slice(); });
  hook('reset', (m) => m.alloc());
  hook('fill', (m, a) => m.fill(a));
  hook('stroke', (m, a) => m.stroke(a));
  hook('clip', (m, a) => m.clip(a));
  hook('fillRect', (m, a) => m.fillRect(...a.map(Number)));
  hook('strokeRect', (m, a) => m.strokeRect(...a.map(Number)));
  hook('clearRect', (m, a) => m.clearRect(...a.map(Number)));
  hook('fillText', (m, a) => m.text('fill', a));
  hook('strokeText', (m, a) => m.text('stroke', a));
  hook('drawImage', (m, a) => m.drawImage(a));
  hook('putImageData', (m, a) => m.putImageData(a));
  hook('getImageData', (m, a, r) => m.getImageData(a, r), true);
  hook('measureText', (m, a) => m.measure(a[0]), true);
  hook('createPattern', () => warn('createPattern'));
  for (const [name, kind] of [['createLinearGradient', 'linear'], ['createRadialGradient', 'radial'], ['createConicGradient', 'conic']]) {
    const orig = O[name];
    if (!orig) continue;
    C2D[name] = function (...a) { const g = orig.apply(this, a); GRAD.set(g, { kind, a: a.map(Number), stops: [] }); return g; };
  }
  const addStop = CanvasGradient.prototype.addColorStop;
  CanvasGradient.prototype.addColorStop = function (off, col) {
    addStop.call(this, off, col);
    const g = GRAD.get(this);
    if (g && CK) { try { g.stops.push([Number(off), normColour(col)]); } catch (e) { fail('addColorStop', e); } }
  };
  if (window.Path2D) {
    const P = window.Path2D, PP = P.prototype;
    window.Path2D = new Proxy(P, {
      construct(T, args, nt) {
        const p = Reflect.construct(T, args, nt), a0 = args[0];
        P2D.set(p, a0 instanceof P ? (P2D.get(a0) || []).slice() : typeof a0 === 'string' ? [['svg', [a0]]] : []);
        return p;
      },
    });
    for (const n of ['moveTo', 'lineTo', 'quadraticCurveTo', 'bezierCurveTo', 'arc', 'arcTo', 'ellipse', 'rect', 'roundRect', 'closePath', 'addPath']) {
      const o = PP[n];
      if (!o) continue;
      PP[n] = function (...a) {
        const r = o.apply(this, a);
        const ops = P2D.get(this);
        if (ops) {
          if (n === 'addPath') ops.push(['addPath', [(P2D.get(a[0]) || []).slice(), a[1]]]);
          else if (n === 'roundRect') ops.push([n, [...a.slice(0, 4).map(Number), a[4]]]);
          else ops.push([n, n === 'arc' ? [...a.slice(0, 5).map(Number), !!a[5]] : n === 'ellipse' ? [...a.slice(0, 7).map(Number), !!a[7]] : a.map(Number)]);
        }
        return r;
      };
    }
  }
  B.taintOf = (el) => { const m = ELM.get(el); return m ? m.taint : 'no 2D mirror'; };
  B.stats = () => ({ ready: B.ready, error: B.error, contexts: B.contexts, early: B.early, nErrors: B.nErrors, errors: B.errors, warnings: B.warnings, taintedReads: B.taintedReads, fonts: B.fonts });

  // ---- load CanvasKit (bake.mjs serves it) ----
  (async () => {
    try {
      const code = await (await fetch(CFG.ck + 'canvaskit.js')).text();
      const init = new Function('module', 'exports', code + '\n;return CanvasKitInit;')({ exports: {} }, {});
      CK = await init({ locateFile: (f) => CFG.ck + f });
      scratch = getCtx.call(document.createElement('canvas'), '2d');
      B.ready = true;
      ckResolve();
    } catch (e) { B.error = String((e && e.stack) || e); }
  })();
})();
