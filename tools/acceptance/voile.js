// Run with node tools/play.mjs --name voile --script tools/acceptance/voile.js
// Add --mobile --size 844x390 for the touch path. Uses only the throwaway autostart state.
const P = G.player, W = P._S.wardrobe;
const check = (ok, why) => { if (!ok) throw Error(why); };
const until = async (test, why) => {
  const end = performance.now() + 45000;
  while (!test() && performance.now() < end) await T.frames(1);
  check(test(), why);
};
const card = id => document.querySelectorAll('.wd-card')[W.list.findIndex(o => o.id === id)];
const choose = async id => {
  const c = card(id);
  c.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  await T.frames(3);
  if (T.tap) {
    const r = c.getBoundingClientRect();
    await T.tap(r.x + r.width / 2, r.y + r.height / 2);
  } else c.click();
};
const open = async () => { G.ui.openMenu('wardrobe'); await T.frames(5); };
const close = async () => { G.ui.closeMenu(); await T.frames(4); };
const verify = async id => {
  await until(() => !W.pending && P.outfit === id && card(id).classList.contains('worn'), 'Failed to wear ' + id);
  check(G.state.outfit === id && !P.rig.placeholder, 'Incorrect state: ' + id);
  check(P.gohei.parent === P.rig.bones.handR && P._S.wings.root.parent === P.rig.bones.upperChest, 'Detached props: ' + id);
};
const mobile = !!G.quality.mobile;
const initial = P.outfit;
check(!W.list.some(o => o.id === 'nightgown') && W.list.filter(o => o.id === 'voile').length === 1, 'Wrong sleepwear roster');
check(!G.assets.has('char_elaina_nightgown') && !G.assets.has('ui_outfit_nightgown'), 'Retired assets still registered');
check(!(await P.setOutfit('nightgown')) && !W.pending && P.outfit === initial, 'Retired outfit still equipable');
G.state.flags.majo_finished = false;
await open();
check(card('voile').classList.contains('lock') && !card('voile').querySelector('img'), 'Premature reveal');
await choose('voile');
check(!W.pending && P.outfit === initial, 'Locked card changed the outfit');
await close();
G.state.flags.majo_named = G.state.flags.majo_finished = true;
await open();
const pic = card('voile').querySelector('img');
check(document.querySelectorAll('.wd-card').length === W.list.length, 'Unexpected card count');
check(pic && pic.src.endsWith('/' + G.assets.info('ui_outfit_voile').file), 'Wrong nightdress picture');
await pic.decode();
check(pic.naturalWidth === 384 && pic.naturalHeight === 640, 'Incorrect card size');
await choose('voile'); await verify('voile');
const desc = card('voile').querySelector('.wd-desc');
await T.frames(3);
await T.shot('wardrobe');
const overflow = desc.scrollHeight - desc.clientHeight;
check(overflow <= 2, 'Description overflow by ' + overflow);
await close();
const style = document.createElement('style');
style.textContent = '.mv-ui,.mv-ui *{visibility:hidden!important}';
document.head.appendChild(style);
P.rig.fidgets = false;
const clips = G.assets.clips(P.rig.assetId);
check(clips.length && clips.every(c => c.tracks.every(tr => !tr.name.includes('VoileRow_'))), 'A clip overrides the skirt controls');
check(G.assets.info(P.rig.assetId).clipsFrom.join() === 'anim_ual,anim_miko', 'Missing shared motion library');
const rings = P.rig.bones.hips.children.filter(n => n.userData.voileRing);
check(rings.length === 13, 'Missing skirt controls');
const shot = async (name, angle, d=2.08) => {
  T.orbitCam(angle, d, 1.04, .86); await T.shot(name); T.cam();
};
const waitGame = async seconds => {
  const end = G.time.t + seconds;
  await until(() => G.time.t >= end, 'Simulation did not advance');
};
await waitGame(1.3);
const ankle = b => P.rig.group.worldToLocal(b.getWorldPosition(new G.THREE.Vector3()));
const a = ankle(P.rig.bones.footL), b = ankle(P.rig.bones.footR);
check(a.x - b.x > .045 && a.x - b.x < .135 && Math.abs(a.y - b.y) < .13, 'Incorrect idle stance');
check(!P.gohei.visible, 'Wand across the skirt at rest');
await shot('front', -.23); await shot('back', 2.9);
T.key('KeyW',true);
let min = Infinity, max = -Infinity, spread = 0;
for (let i = 0; i < 60 && (i < 16 || max - min < .22 || spread < 1.1); i++) {
  await T.frames(1);
  const z = P.rig.bones.thighL.quaternion.x;
  min = Math.min(min,z); max = Math.max(max,z);
  for (const ring of rings) {
    check(Number.isFinite(ring.position.y + ring.scale.z + ring.quaternion.w), 'Invalid drape');
    spread = Math.max(spread, ring.scale.z);
  }
}
check(P.gohei.visible, 'Wand missing on the move');
T.key('KeyW',false);
check(max - min > .06 && spread > 1.03, 'Static stride or skirt');
T.teleport(P.pos.x, P.pos.z, P.pos.y + 30);
T.key('Space',true);
await until(() => P.gliding && P._S.wings.root.visible, 'Glide unavailable');
await waitGame(.6); T.key('Space',false);
await shot('glide', 2.9, 3.35);
check(P.mountBroom(), 'Broom unavailable');
await until(() => P.rig.current === 'sit_broom', 'No seated action');
await waitGame(1.15); await shot('broom', .3, 2.7);
style.remove();
await open();
for (const id of ['elaina','voile','apprentice']) {
  await choose(id); await verify(id);
  if (mobile && id === 'elaina') {
    G.assets.releaseIdle();
    check(!G.assets.ready('char_elaina_voile'), 'Unused HD outfit retained');
  }
  if (mobile && id === 'voile') {
    G.assets.releaseIdle();
    check(G.assets.ready('char_elaina_voile') && G.assets.held().held.includes(P.rig.assetId), 'Active HD outfit released');
  }
  check(!!P.rig.bones.hips.children.find(n => n.userData.voileRing) === (id === 'voile'), 'Wrong skirt after switching');
}
await close();
return { mobile, ankleSpacing: a.x - b.x, clips: clips.length, thighMotion: max - min, spread, swaps: W.swaps, overflow, outfit: P.outfit, errors: T.errors() };
