import local from './local.js';

/** Append trusted, build-time extensions to the regular game lifecycle. */
export function withLocalMods(systems) {
  if (!local.length) return systems;
  const names = new Set(systems.map((s) => s?.name));
  const result = systems.slice();
  for (const mod of local) {
    if (!mod || typeof mod.name !== 'string' || !/^mod:[a-z0-9][a-z0-9-]*$/.test(mod.name) || names.has(mod.name)) {
      console.warn('Skipping unnamed, duplicate or invalid local mod.');
      continue;
    }
    names.add(mod.name);
    result.push(mod);
  }
  return result;
}
