// Run through tools/play.mjs: --script tools/acceptance/guild-play.js
// --params 'nowarm=1&foes=1&allspells=1&pos=620,-150&outfit=apprentice'
const C = G.combat, P = G.player, V = G.THREE.Vector3;
const draw = G.renderFrame;
G.renderFrame = () => {}; // Simulate each frame, draw only for the desktop visual check.
const check = (v, why) => { if (!v) throw new Error(why); };
const until = async (test, why, n = 150) => {
  for (let i = 0; i < n; i++) { if (test()) return; await T.frames(1); }
  throw new Error(why);
};
const guild = (c) => [...c.alive].filter((e) => !e.dead);
const camps = C.encounters.camps.filter((c) => c.id.startsWith('antique_'));
const small = G.quality.mobile || G.quality.name === 'low';
check(camps.length === 4, 'expected four camps');
check(!Object.keys(G.sys).some((n) => n.startsWith('mod:')) || G.sys['mod:guild-probe'], 'unexpected bundled mods');
const mods = G.sys['mod:guild-probe'];
if (mods) check(mods.booted && mods.started, 'opt-in system lifecycle failed');

const sizes = {};
for (const c of camps) {
  T.teleport(c.x, c.z);
  await until(() => c.spawned, 'camp did not stream: ' + c.id);
  const group = guild(c), want = (small ? c.mobileKinds : c.kinds).reduce((n, k) => n + k[1], 0);
  check(group.length === want, 'wrong quality-tier count: ' + c.id);
  check(group.every((e) => e.def.faction === 'antiquarian' && !e.elite && !G.world.isWater(e.pos.x, e.pos.z)),
    'invalid guild spawn: ' + c.id);
  sizes[c.id] = group.length;
}
const camp = camps[0];
T.teleport(camp.x, camp.z);
await until(() => camp.spawned && guild(camp).every((e) => !e.actor.placeholder),
  'production village rig did not load', 250);
const e = guild(camp)[0];
check(P.outfit === 'apprentice', 'probe needs the everyday outfit');
check(!e.data.revealed && !e.aggro && !e.actor._antiquarianParts?.some((x) => x.visible), 'disguise is visible or hostile');
let reveals = 0, traps = 0, last;
G.events.on('encounter:revealed', (ev) => { if (ev.enemy === e) reveals++; });
G.events.on('encounter:trapResolved', (ev) => { if (ev.enemy === e) { traps++; last = ev; } });

// A real cast, but well outside the perception radius of this already streamed camp.
T.teleport(e.pos.x + 23, e.pos.z);
const cast = () => G.spells.cast('wind', 'small', { caster: P, dir: new V(0, 0, 1) });
check(cast(), 'distant wind cast failed');
check(!e.data.revealed, 'a distant cast exposed the merchant');
T.teleport(e.pos.x - 3.8, e.pos.z);
check(cast(), 'nearby wind cast failed');
await until(() => e.data.revealed && e.actor._antiquarianParts?.length, 'nearby cast did not reveal the merchant');
check(reveals === 1 && e.actor._antiquarianParts.every((x) => x.visible && x.parent), 'reveal did not attach costume exactly once');
if (mods) check(mods.reveals > 0, 'opt-in system did not receive guild event');
if (!small) {
  const { x, y, z } = e.pos;
  T.viewCam(x + 2.4, y + 1.65, z + 2.6, x, y + 1, z);
  G.renderFrame = draw;
  await T.shot('guild-revealed');
  G.renderFrame = () => {};
  T.cam();
}

// Exhaust the cooldown and dodge the fixed, telegraphed location.
const before = e.data.attackToken;
e.data.cooldown = 0;
await until(() => e.data.attackToken > before, 'a revealed merchant did not throw');
T.teleport(P.pos.x, P.pos.z + 3);
await until(() => traps > 0, 'trap did not resolve');
check(last.hit === 0, 'trap followed the heroine after she dodged');
T.teleport(e.pos.x - 4, e.pos.z);
const from = traps;
e.data.cooldown = 0;
await until(() => traps > from, 'second trap did not resolve');
check(last.hit > 0, 'trap did no damage to a grounded target who stayed in the circle');

// Leave stream range and check a reused actor cannot leak the revealed outfit into a fresh encounter.
T.teleport(950, 340);
await until(() => !camp.spawned, 'guild camp did not stream out');
T.teleport(camp.x, camp.z);
await until(() => camp.spawned && guild(camp).every((x) => !x.actor.placeholder), 'guild camp did not stream back in');
check(guild(camp).every((x) => !x.data.revealed && !x.actor._antiquarianParts?.some((part) => part.visible)),
  'previous disguise leaked into a pooled actor');
check(!Object.hasOwn(G.settings, 'mature') && !Object.hasOwn(G.state.quests, 'arousal_source'), 'out-of-scope game data present');
G.renderFrame = draw;
check(G.save.disabled, 'the acceptance test must not write a save');
return { quality: G.quality.key, sizes, reveals, traps, saved: !G.save.disabled, modProbe: !!mods };
