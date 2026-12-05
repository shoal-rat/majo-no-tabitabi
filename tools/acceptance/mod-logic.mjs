// Local mod registration contract; no browser, dependencies or source edits.
import assert from 'node:assert/strict';
import { copyFileSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import local from '../../src/mods/local.js';
import { withLocalMods } from '../../src/mods/systems.js';

const base = Object.freeze([{ name: 'terrain' }, { name: 'combat' }]);
// Check the real, checked-in default even if an accidental mod would be skipped.
assert.deepEqual(local, [], 'Official builds must opt in to no local mods');
assert.strictEqual(withLocalMods(base), base, 'Default must preserve base systems');

// Import an unchanged copy of the registry beside an isolated local.js fixture.
// This exercises the real static import without touching the checkout or bundle.
const dir = mkdtempSync(join(tmpdir(), 'majo-mod-logic-'));
try {
  copyFileSync(new URL('../../src/mods/systems.js', import.meta.url), join(dir, 'systems.js'));
  writeFileSync(join(dir, 'package.json'), '{"type":"module"}\n');
  writeFileSync(join(dir, 'local.js'), `
    export const first = { name: 'mod:z-first', init() {} };
    export const second = { name: 'mod:2-second' };
    export const third = { name: 'mod:a-third' };
    export const invalid = [
      null, undefined, {}, { name: 7 }, { name: '' }, { name: 'guild' },
      { name: 'mod:' }, { name: 'Mod:upper-prefix' }, { name: 'mod:Upper' },
      { name: 'mod:-leading' }, { name: 'mod:under_score' },
      { name: 'mod:with space' }, { name: 'mod:../escape' },
    ];
    export default [
      first, { name: 'mod:occupied' }, ...invalid, second,
      { name: first.name, duplicate: true }, third,
    ];
  `);
  const { first, second, third, invalid } = await import(pathToFileURL(join(dir, 'local.js')).href);
  const { withLocalMods: register } = await import(pathToFileURL(join(dir, 'systems.js')).href);
  // Use a syntactically valid mod name in the base list to exercise that collision.
  const occupied = { name: 'mod:occupied' };
  const systems = Object.freeze([...base, occupied]);
  const warnings = [];
  const warn = console.warn;
  let result;
  try {
    console.warn = (...args) => warnings.push(args);
    result = register(systems);
  } finally {
    console.warn = warn;
  }
  const expected = [...systems, first, second, third];
  assert.deepEqual(result, expected, 'Keep base order, first registration and local list order');
  for (let i = 0; i < expected.length; i++) {
    assert.strictEqual(result[i], expected[i], 'Keep original system objects');
  }
  assert.deepEqual(systems, [...base, occupied], 'Do not mutate the base list');
  assert.equal(warnings.length, invalid.length + 2, 'Warn for every invalid or duplicate mod');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log('Local mod logic OK');
