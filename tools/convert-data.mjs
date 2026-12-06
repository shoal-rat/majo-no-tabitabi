#!/usr/bin/env node
// Converts the web edition's data, story tables and zh-CN text into JSON for the Godot client.
//
//   node tools/convert-data.mjs [--web <path to the web repo>] [--out data/gen] [--quiet]
//
// Run from the client repo. The web repo defaults to the sibling folder `../majo-no-tabitabi-public` (or $MAJO_WEB).
// It imports the web ES modules by path under Node (they resolve `three` from the web repo's own node_modules), with
// the browser globals stubbed, so every table is the value the game computes at load time, not a regex guess.
//
// Output (data/gen/ is gitignored, the run is deterministic and re-runnable: same web commit → same bytes):
//   data/gen/<table>.json         one file per web module: its exported values plus its top-level constants that are
//                                 not exported (captured by a load hook). src/data/x.js → `x`, src/a/b/x.js → `a.b.x`.
//   data/gen/quests.json          the quest definitions (src/story/questdefs.js makeQuests()), logic kept as JS source.
//   data/gen/index.json           the summary: every table, its source, its top-level keys and their counts.
//   data/gen/locales/zh_CN.json   src/locales/zh-CN/* flattened to {"ns.key.sub": value} like the web i18n.flatten()
//                                 (arrays and empty objects kept as JSON values, placeholders unchanged).
// Encoding of values that JSON lacks (docs/systems/data.md): three.js vectors → arrays, colours → "#rrggbb",
// ±Infinity → ±1e308, NaN → null, Map → object, Set → array, RegExp → {"$re", "flags"}, a function inside a table →
// {"$fn": "<its JS source>"} (quest checks, step targets …), long multi-line strings (GLSL, CSS) are dropped and listed.
import { registerHooks } from 'node:module';
import { readFileSync, writeFileSync, mkdirSync, readdirSync, statSync, rmSync, existsSync } from 'node:fs';
import { join, resolve, relative, dirname, sep } from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const argv = process.argv.slice(2);
const arg = (name, dflt) => { const i = argv.indexOf('--' + name); return i >= 0 ? argv[i + 1] : dflt; };
const WEB = resolve(ROOT, arg('web', process.env.MAJO_WEB || '../majo-no-tabitabi-public'));
const OUT = resolve(ROOT, arg('out', 'data/gen'));
const QUIET = argv.includes('--quiet');
const SRC = join(WEB, 'src');
if (!existsSync(join(SRC, 'data'))) { console.error(`[convert] no web repo at ${WEB} (pass --web <path>)`); process.exit(1); }

// ---- which modules ----------------------------------------------------------------------------------------------
// Every module in these folders is converted; a module that yields no data (only functions, meshes, shaders) is left
// out of the output and listed as "empty" in the summary.
const DIRS = ['data', 'story', 'combat', 'spells', 'elements', 'gameplay', 'craft', 'player', 'audio', 'core', 'ui',
  'physics', 'props', 'world', 'world/life', 'actors'];
// Single files from the rendering / world-building folders that hold tables other systems read.
const EXTRA = ['fx/recipes.js', 'render/post.js', 'render/surfaces.js', 'world/flora/species.js', 'world/flora/countryside-plan.js',
  'world/flora/life.js', 'world/builders/city-trades.js', 'world/builders/mage-city.js', 'world/landforms/pools.js', 'world/water/water.js'];
// Never converted: rendering-only modules whose "tables" are shader code, canvas atlases or style sheets.
const SKIP = new Set(['ui/style.js', 'core/game.js', 'core/i18n.js', 'core/bakecache.js', 'core/boottime.js', 'actors/face-shading.js', 'actors/hair-shading.js']);
// Exported functions that return a table: called once (with the given arguments) and stored under the function's name.
const CALLS = {
  'core/save.js': { defaultState: [], defaultSettings: [] },
  'gameplay/common.js': { DEFAULT_GP: [] },
  'world/landforms/pools.js': { POOL_LANDMARKS: [] },
};

// ---- a deterministic Node stand-in for the browser --------------------------------------------------------------
function mulberry32(a) {
  return () => { a |= 0; a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
Math.random = mulberry32(0x6d616a6f);
// One object that answers every property read, call and `new` with itself: document.createElement('canvas')
// .getContext('2d').fillRect(…) all "work" and do nothing. Numbers read from it are 0.
const STUB = (() => {
  const f = function () {};
  const P = new Proxy(f, {
    get(t, k) {
      if (k === Symbol.toPrimitive) return () => 0;
      if (k === 'then') return undefined;
      if (k === Symbol.iterator) return function* () {};
      if (k === 'length') return 0;
      return P;
    },
    apply: () => P, construct: () => P, set: () => true,
  });
  return P;
})();
for (const k of ['document', 'localStorage', 'sessionStorage', 'matchMedia', 'Image', 'OffscreenCanvas', 'HTMLCanvasElement',
  'createImageBitmap', 'AudioContext', 'webkitAudioContext', 'screen', 'visualViewport', 'location', 'Worker', 'ImageData', 'indexedDB'])
  globalThis[k] = STUB;
Object.assign(globalThis, {
  window: globalThis, self: globalThis, devicePixelRatio: 1, innerWidth: 1920, innerHeight: 1080,
  requestAnimationFrame: () => 0, cancelAnimationFrame: () => {}, addEventListener: () => {}, removeEventListener: () => {},
});
const warn = console.warn;
console.warn = () => {};   // modules warn about the stubbed browser (missing WebGL …); not ours to report
console.log = (() => { const log = console.log; return (...a) => { if (String(a[0]).startsWith('[convert]')) log(...a); }; })();

// ---- the load hook: expose each web module's top-level constants --------------------------------------------------
const SRC_URL = pathToFileURL(SRC + sep).href;
const LOCALS = '__convertLocals__';
const KINDS = new Map();   // module url -> { local name: 'const' | 'let' | 'var' }
registerHooks({
  load(url, ctx, next) {
    const r = next(url, ctx);
    if (!url.startsWith(SRC_URL) || !url.endsWith('.js') || url.includes('/locales/')) return r;
    const src = typeof r.source === 'string' ? r.source : Buffer.from(r.source).toString('utf8');
    const decls = topLevelNames(src), seen = new Set();
    const names = decls.filter((d) => !seen.has(d.name) && seen.add(d.name));
    KINDS.set(url, Object.fromEntries(names.map((d) => [d.name, d.kind])));
    const getters = names.map((d) => `get ${d.name}() { return ${d.name}; }`).join(', ');
    return { ...r, format: 'module', source: `${src}\nexport const ${LOCALS} = { ${getters} };\n`, shortCircuit: true };
  },
});

/** Names declared by top-level `const|let|var` statements that are not exported. A small tokenizer (strings, templates,
 *  comments, regex literals, bracket depth) finds the declarators at depth 0; the hook then exposes them by getters. */
function topLevelNames(src) {
  const toks = [];   // { t: text, d: bracket depth, nl: a newline came before it }
  const stack = [];  // '{' '(' '[' or '${' (a template expression)
  const n = src.length;
  let i = 0, nl = true;
  const push = (t) => { toks.push({ t, d: stack.length, nl }); nl = false; };
  const prevT = () => (toks.length ? toks[toks.length - 1].t : ';');
  const KW = /^(return|typeof|case|in|of|void|yield|await|else|do|instanceof|new|delete|throw)$/;
  const regexAllowed = () => { const p = prevT(); return KW.test(p) || (p !== 'STR' && !/^[\w$)\]}]/.test(p)); };
  function template() {   // after the opening backtick or a closing } of ${…}: scan to ` or ${
    while (i < n) {
      const c = src[i];
      if (c === '\\') { i += 2; continue; }
      if (c === '`') { i++; return; }
      if (c === '$' && src[i + 1] === '{') { i += 2; stack.push('${'); return; }
      i++;
    }
  }
  while (i < n) {
    const c = src[i];
    if (c === '\n') { nl = true; i++; continue; }
    if (/\s/.test(c)) { i++; continue; }
    if (c === '/' && src[i + 1] === '/') { while (i < n && src[i] !== '\n') i++; continue; }
    if (c === '/' && src[i + 1] === '*') { const e = src.indexOf('*/', i + 2); if (src.slice(i, e < 0 ? n : e).includes('\n')) nl = true; i = e < 0 ? n : e + 2; continue; }
    if (c === '"' || c === "'") { i++; while (i < n && src[i] !== c) { if (src[i] === '\\') i++; i++; } i++; push('STR'); continue; }
    if (c === '`') { push('STR'); i++; template(); continue; }
    if (c === '/' && regexAllowed()) {
      i++; let cls = false;
      while (i < n && (src[i] !== '/' || cls) && src[i] !== '\n') { if (src[i] === '\\') i++; else if (src[i] === '[') cls = true; else if (src[i] === ']') cls = false; i++; }
      i++; while (i < n && /[a-z]/.test(src[i])) i++;
      push('STR'); continue;
    }
    if (c === '{' || c === '(' || c === '[') { push(c); stack.push(c); i++; continue; }
    if (c === '}' && stack[stack.length - 1] === '${') { stack.pop(); i++; template(); continue; }
    if (c === '}' || c === ')' || c === ']') { stack.pop(); push(c); i++; continue; }
    if (/[\w$]/.test(c)) { let j = i; while (j < n && /[\w$]/.test(src[j])) j++; push(src.slice(i, j)); i = j; continue; }
    push(c); i++;
  }
  const out = [];
  const CONT_PREV = new Set([',', '=', '+', '-', '*', '/', '?', ':', '&', '|', '(', '[', '{', '<', '>', '.', '!', '%', '^', '~']);
  const CONT_NEXT = new Set(['.', ',', '?', ':', '+', '-', '*', '/', '&', '|', '=', ')', ']', '}', '%', '^', '<', '>']);
  for (let k = 0; k < toks.length; k++) {
    const tk = toks[k];
    if (tk.d !== 0 || !/^(const|let|var)$/.test(tk.t) || (k > 0 && toks[k - 1].t === 'export')) continue;
    if (k > 0 && toks[k - 1].t === '.') continue;
    let j = k + 1;
    for (;;) {
      const id = toks[j];
      if (!id || !/^[A-Za-z_$][\w$]*$/.test(id.t)) break;   // destructuring or junk: skip
      out.push({ name: id.t, kind: tk.t });
      j++;
      let more = false;
      for (; j < toks.length; j++) {
        const x = toks[j];
        if (x.d === 0 && x.t === ',') { more = true; j++; break; }
        if (x.d === 0 && x.t === ';') break;
        if (x.d === 0 && x.nl && !CONT_PREV.has(toks[j - 1].t) && !CONT_NEXT.has(x.t)) break;
      }
      if (!more) break;
    }
    k = j - 1;
  }
  return out;
}

// ---- serialising a value the game computed ----------------------------------------------------------------------
const SKIP_VALUE = Symbol('skip');
const isUpper = (k) => /^[A-Z][A-Z0-9_]*$/.test(k);
function serialise(v, notes, path, seen = new Map(), depth = 0) {
  if (v === STUB) return SKIP_VALUE;
  if (v === undefined) return SKIP_VALUE;
  if (v === null) return null;
  switch (typeof v) {
    case 'number':
      if (Number.isNaN(v)) return null;
      if (!Number.isFinite(v)) return v > 0 ? 1e308 : -1e308;
      return Object.is(v, -0) ? 0 : v;
    case 'string':
      if (v.includes('\n') && (v.length > 400 || /\b(uniform|varying|gl_\w+|vec[234]|#include)\b/.test(v))) { notes.dropped.push(path + ' (multi-line string: shader / style)'); return SKIP_VALUE; }
      return v;
    case 'boolean': return v;
    case 'bigint': return String(v);
    case 'symbol': return SKIP_VALUE;
    case 'function': {
      if (depth === 0) return SKIP_VALUE;
      let s = Function.prototype.toString.call(v);
      if (s.includes('[native code]')) return SKIP_VALUE;
      notes.fns++;
      // short functions are logic worth porting (quest checks, step targets, row predicates) and keep their source;
      // long ones inside tables are mesh / effect builders: only their name is kept
      if (s.length > 900 && !notes.keepCode) return { $fn: `[function ${v.name || 'anonymous'}: ${s.length} chars, see the web source]` };
      return { $fn: s };
    }
  }
  if (depth > 40) { notes.dropped.push(path + ' (too deep)'); return SKIP_VALUE; }
  // three.js value types
  if (v.isVector2) return [v.x, v.y];
  if (v.isVector3) return [v.x, v.y, v.z];
  if (v.isVector4 || v.isQuaternion) return [v.x, v.y, v.z, v.w];
  if (v.isEuler) return [v.x, v.y, v.z];
  if (v.isColor) return '#' + v.getHexString();
  if (v.isMatrix3 || v.isMatrix4) return Array.from(v.elements);
  if (v.isBox3) return { min: [v.min.x, v.min.y, v.min.z], max: [v.max.x, v.max.y, v.max.z] };
  if (v.isMaterial) {   // a palette entry made of materials (roof tints, trade awnings): keep what can be re-made
    const m = { $material: v.type };
    for (const k of ['color', 'emissive']) if (v[k]?.isColor) m[k] = '#' + v[k].getHexString();
    for (const k of ['opacity', 'roughness', 'metalness', 'transparent']) if (typeof v[k] === 'number' || typeof v[k] === 'boolean') m[k] = v[k];
    return m;
  }
  if (v.isObject3D || v.isBufferGeometry || v.isTexture || v.isBufferAttribute || v.isCurve || v.isShape) {
    notes.dropped.push(path + ' (three.js object)');
    return SKIP_VALUE;
  }
  if (v instanceof RegExp) return { $re: v.source, flags: v.flags };
  if (ArrayBuffer.isView(v)) {
    if (v.length > 4096) { notes.dropped.push(`${path} (typed array of ${v.length})`); return SKIP_VALUE; }
    return Array.from(v, (x) => serialise(x, notes, path, seen, depth + 1));
  }
  if (typeof WeakMap !== 'undefined' && (v instanceof WeakMap || v instanceof WeakSet || v instanceof Promise)) return SKIP_VALUE;
  if (seen.has(v)) return { $ref: seen.get(v) };
  seen.set(v, path);
  try {
    if (Array.isArray(v)) {
      if (v.length > 20000) { notes.dropped.push(`${path} (array of ${v.length})`); return SKIP_VALUE; }
      return v.map((x, i) => { const s = serialise(x, notes, `${path}[${i}]`, seen, depth + 1); return s === SKIP_VALUE ? null : s; });
    }
    if (v instanceof Set) return [...v].map((x, i) => serialise(x, notes, `${path}[${i}]`, seen, depth + 1)).filter((x) => x !== SKIP_VALUE);
    if (v instanceof Map) {
      const o = {};
      for (const [k, x] of v) { const s = serialise(x, notes, `${path}.${k}`, seen, depth + 1); if (s !== SKIP_VALUE) o[String(k)] = s; }
      return o;
    }
    // a top-level "code object" (a system, a factory's API) is not data: half or more of its own values are functions
    const keys = Object.keys(v);
    if (depth === 0 && !notes.keepCode) {
      let fns = 0;
      for (const k of keys) { try { if (typeof v[k] === 'function') fns++; } catch {} }
      if (fns >= 2 && fns * 2 >= keys.length) return SKIP_VALUE;
    }
    const proto = Object.getPrototypeOf(v);
    if (proto && proto !== Object.prototype && keys.length === 0) return SKIP_VALUE;   // a class instance with no data
    const o = {};
    for (const k of keys) {
      let x;
      try { x = v[k]; } catch { continue; }
      const s = serialise(x, notes, `${path}.${k}`, seen, depth + 1);
      if (s !== SKIP_VALUE) o[k] = s;
    }
    return o;
  } finally {
    seen.delete(v);
  }
}

/** Is this top-level local worth keeping? Constants (UPPER_CASE) always; other names only when declared `const` and
 *  holding plain, non-empty data (a `let` is module state: counters, caches, timers). */
function keepLocal(name, v, kind) {
  if (name.startsWith('_') || v === undefined || typeof v === 'function' || v === STUB) return false;
  if (isUpper(name)) return true;
  if (kind !== 'const') return false;
  if (v === null || typeof v !== 'object') return typeof v === 'number' || typeof v === 'string' || typeof v === 'boolean';
  if (Array.isArray(v)) return v.length > 0 && v.every((x) => x === null || typeof x !== 'object' || Array.isArray(x) || Object.getPrototypeOf(x) === Object.prototype);
  return Object.getPrototypeOf(v) === Object.prototype && Object.keys(v).length > 0;
}

const blank = (v) => (v && typeof v === 'object' ? Object.values(v).every(blank) : !v || v === 1e308 || v === -1e308);
const count = (v) => (Array.isArray(v) ? v.length : v && typeof v === 'object' ? Object.keys(v).length : 1);

// ---- the stand-in story context for makeQuests(S) ---------------------------------------------------------------
const STORY_S = new Proxy({}, { get: (t, k) => (k === 'then' ? undefined : (...a) => null) });

// ---- run ----------------------------------------------------------------------------------------------------------
function listModules() {
  const files = [];
  for (const d of DIRS) {
    const dir = join(SRC, d);
    if (!existsSync(dir)) continue;
    for (const f of readdirSync(dir).sort()) if (f.endsWith('.js') && statSync(join(dir, f)).isFile()) files.push(`${d}/${f}`);
  }
  for (const f of EXTRA) if (existsSync(join(SRC, f))) files.push(f);
  return [...new Set(files)].filter((f) => !SKIP.has(f)).sort();
}
const tableName = (rel) => (rel.startsWith('data/') ? rel.slice(5) : rel).replace(/\.js$/, '').replace(/\//g, '.');

function writeJson(file, value) {
  mkdirSync(dirname(file), { recursive: true });
  const text = JSON.stringify(value, null, 1) + '\n';
  writeFileSync(file, text);
  return text.length;
}

const index = { generator: 'tools/convert-data.mjs', web: { version: JSON.parse(readFileSync(join(WEB, 'package.json'), 'utf8')).version }, tables: {}, empty: [], failed: {} };
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
let bytes = 0, fnTotal = 0;
const say = (...a) => { if (!QUIET) process.stdout.write(a.join(' ') + '\n'); };

for (const rel of listModules()) {
  const name = tableName(rel);
  let mod;
  try { mod = await import(pathToFileURL(join(SRC, rel)).href); }
  catch (e) { index.failed[name] = String(e?.message || e).split('\n')[0]; continue; }
  const notes = { dropped: [], fns: 0 };
  const table = {}, exported = [], locals = [], functions = [], called = [];
  for (const k of Object.keys(mod).sort()) {
    if (k === LOCALS || k === 'default') continue;
    let v = mod[k];
    const calls = CALLS[rel]?.[k];
    if (calls && typeof v === 'function') { try { v = v(...calls); called.push(k); } catch (e) { notes.dropped.push(`${k}() threw: ${e.message}`); continue; } }
    if (typeof v === 'function') { functions.push(k); continue; }
    if (/System$/.test(k)) continue;   // the web system object (init / update): code, not data
    const s = serialise(v, notes, k);
    if (s === SKIP_VALUE) continue;
    if (!isUpper(k) && s && typeof s === 'object' && !Array.isArray(s) && blank(s)) continue;   // an exported scratch record
    table[k] = s; exported.push(k);
  }
  const loc = mod[LOCALS] || {}, kinds = KINDS.get(pathToFileURL(join(SRC, rel)).href) || {};
  for (const k of Object.keys(loc)) {
    if (k in table) continue;
    let v;
    try { v = loc[k]; } catch { continue; }   // declared later than a TDZ read, or not really top level
    if (!keepLocal(k, v, kinds[k])) continue;
    const before = notes.fns;
    const s = serialise(v, notes, k);
    if (s === SKIP_VALUE) continue;
    // a non-exported lowercase or one-letter object holding functions is module state with its methods (the spells' S,
    // combat's C …; tables of rows with predicates such as BEATS stay), and a
    // lowercase object of only zeros / blanks is a scratch record: neither is data
    if (notes.fns > before && s && typeof s === 'object' && (!isUpper(k) || k.length === 1) && !Array.isArray(s)) { notes.fns = before; continue; }
    if (!isUpper(k) && s && typeof s === 'object' && blank(s)) continue;
    table[k] = s; locals.push(k);
  }
  // the quest definitions: makeQuests(S) with a stand-in S; checks and step logic stay as JS source
  if (rel === 'story/questdefs.js' && typeof mod.makeQuests === 'function') {
    const q = serialise(mod.makeQuests(STORY_S), { ...notes, keepCode: true }, 'quests', new Map(), 1);
    bytes += writeJson(join(OUT, 'quests.json'), q);
    index.tables.quests = { source: 'src/story/questdefs.js makeQuests()', keys: Object.fromEntries(Object.entries(q).map(([k, v]) => [k, count(v.steps)])), exported: [], locals: [], functions: [], dropped: [] };
    called.push('makeQuests');
  }
  if (!Object.keys(table).length) { index.empty.push(name); continue; }
  fnTotal += notes.fns;
  bytes += writeJson(join(OUT, name + '.json'), table);
  index.tables[name] = {
    source: 'src/' + rel,
    keys: Object.fromEntries(Object.entries(table).map(([k, v]) => [k, count(v)])),
    exported, locals, functions, called, dropped: notes.dropped,
  };
}

// the web's systems manifest (init / update order) for reference
{
  const m = JSON.parse(readFileSync(join(WEB, 'systems.manifest.json'), 'utf8'));
  bytes += writeJson(join(OUT, 'web.systems.json'), { systems: m });
  index.tables['web.systems'] = { source: 'systems.manifest.json', keys: { systems: m.length }, exported: ['systems'], locals: [], functions: [], called: [], dropped: [] };
}

// ---- locales -----------------------------------------------------------------------------------------------------
const flat = {};
const locNotes = { fns: [] };
function flatten(prefix, obj) {
  for (const k of Object.keys(obj)) {
    const v = obj[k], key = prefix + '.' + k;
    if (typeof v === 'function') { locNotes.fns.push(key); flat[key] = { $fn: Function.prototype.toString.call(v) }; continue; }
    if (v && typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length) flatten(key, v);
    else flat[key] = v === undefined ? null : JSON.parse(JSON.stringify(v));
  }
}
const locDir = join(SRC, 'locales', 'zh-CN');
const namespaces = readdirSync(locDir).filter((f) => f.endsWith('.js')).sort();
const nsKeys = {};
for (const f of namespaces) {
  const ns = f.slice(0, -3);
  const mod = await import(pathToFileURL(join(locDir, f)).href);
  const before = Object.keys(flat).length;
  flatten(ns, mod.default || {});
  nsKeys[ns] = Object.keys(flat).length - before;
}
const sortedFlat = Object.fromEntries(Object.keys(flat).sort().map((k) => [k, flat[k]]));
bytes += writeJson(join(OUT, 'locales', 'zh_CN.json'), sortedFlat);
index.locales = { zh_CN: { keys: Object.keys(sortedFlat).length, namespaces: nsKeys, functions: locNotes.fns } };

// ---- summary -----------------------------------------------------------------------------------------------------
const names = Object.keys(index.tables).sort();
index.tables = Object.fromEntries(names.map((k) => [k, index.tables[k]]));
index.counts = { tables: names.length, empty: index.empty.length, failed: Object.keys(index.failed).length, functionsAsSource: fnTotal };
writeJson(join(OUT, 'index.json'), index);
const hash = createHash('sha1');
for (const k of names) hash.update(readFileSync(join(OUT, k + '.json')));
hash.update(readFileSync(join(OUT, 'locales', 'zh_CN.json')));

say(`[convert] web ${index.web.version} at ${relative(ROOT, WEB) || '.'} → ${relative(ROOT, OUT)}/`);
for (const k of names) {
  const t = index.tables[k];
  const ks = Object.entries(t.keys).map(([a, b]) => `${a}:${b}`).join(' ');
  say(`  ${k.padEnd(30)} ${ks.length > 96 ? ks.slice(0, 93) + '…' : ks}`);
}
say(`[convert] ${names.length} tables, ${index.empty.length} modules without data, ${Object.keys(index.failed).length} failed` +
  `${Object.keys(index.failed).length ? ': ' + Object.keys(index.failed).join(', ') : ''}`);
say(`[convert] locales zh_CN: ${index.locales.zh_CN.keys} keys in ${namespaces.length} namespaces` +
  `${locNotes.fns.length ? `, ${locNotes.fns.length} function values (kept as source)` : ''}`);
say(`[convert] ${fnTotal} functions kept as source, ${(bytes / 1024 / 1024).toFixed(2)} MB written, content sha1 ${hash.digest('hex').slice(0, 12)}`);
process.exit(0);
