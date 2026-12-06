// Page script for the web edition's tools/play.mjs (runs INSIDE the running web game, `T` and `G` in scope).
// Exports where the open country's stray stars, cairns and the 17 landmark puzzles actually stand in the web build
// (their placement records resolved against the web world: site rotation, 'top' / 'clear' / 'pool' / 'lip' heights),
// so the client places them exactly where the web did. With SHOTS = true it also saves reference stills of every
// puzzle kind from the same cameras systems/wilds/shots.gd uses (the contact sheet's web column).
//
//   cd ../majo-no-tabitabi-public && node tools/play.mjs --name wilds-export --quality high --size 960x540 \
//     --params "pos=600,300" --script ../majo-client/tools/wilds/export-sites.js > out.txt
// then: python3 tools/wilds/import-sites.py out.txt   (writes data/wilds_sites.json)
const SHOTS = true;
const W = G.wilds;
for (let i = 0; i < 400 && !W?.ready; i++) await T.wait(100);
if (!W?.ready) return { error: 'wilds not ready' };
const r3 = (v) => [+v.x.toFixed(3), +v.y.toFixed(3), +v.z.toFixed(3)];
const out = { stars: [], cairns: [], puzzles: [], sites: {} };
for (const s of W.stars) out.stars.push({ id: s.id, lm: s.lm, region: s.region, p: r3(s.pos) });
for (const id of ['cairn_southeast', 'cairn_westcoast', 'cairn_brookhill', 'cairn_southhill', 'cairn_farwest']) out.cairns.push({ id, p: r3(W.resolveAt(id, { x: 0, z: 0, y: ['h0', 0] })) });
const places = G.structures?.places || {};
for (const k in places) if (k.startsWith('lm_') && places[k].site) out.sites[k.slice(3)] = +places[k].site.rot.toFixed(5);
const PZ = W.puzzles;
for (const p of PZ.list) {
  const d = p.def, o = { id: d.id, kind: d.kind, lm: d.lm };
  if (p.pos) o.pos = r3(p.pos);
  if (p.center) o.center = r3(p.center);
  if (p.home) o.home = r3(p.home);
  if (p.chest) { o.chest = r3(p.chest.group.position); o.chestYaw = +p.chest.group.rotation.y.toFixed(4); }
  if (d.kind === 'circle') { o.chestY = +p.chestY.toFixed(3); o.stones = p.stones.map((s) => [+s.x.toFixed(3), +s.g.toFixed(3), +s.z.toFixed(3), +s.h.toFixed(3), +s.a.toFixed(4), s.k]); }
  if (d.kind === 'drift') { o.orbit = +p.orbit.toFixed(3); o.poolR = +(p.pool?.r || 5).toFixed(3); o.bottom = +(Math.min(G.world.heightAt(p.center.x, p.center.z), p.center.y - 0.5)).toFixed(3); }
  if (d.kind === 'wheel') { o.rotor = r3(p.rotor.position); o.rotorYaw = +p.rotor.rotation.y.toFixed(4); }
  out.puzzles.push(o);
}
// reference stills: one per puzzle kind (+ a star close-up), cameras as in systems/wilds/shots.gd
if (SHOTS) {
  const V = G.THREE.Vector3;
  const view = async (name, at, off, lookUp = 0.8) => {
    const c = new V(at[0] + off[0], at[1] + off[1], at[2] + off[2]);
    T.teleport(at[0] + 60, at[2] + 60);
    await T.frames(30);
    T.viewCam(c.x, c.y, c.z, at[0], at[1] + lookUp, at[2]);
    await T.frames(40);
    await T.shot(name);
  };
  const P = (id) => out.puzzles.find((x) => x.id === id);
  const st = out.stars.find((s) => s.id === 'st_well_mouth');
  await view('web_star', st.p, [2.2, 0.9, 2.2], 0);
  await view('web_beacon', P('pz_beacon_keep').chest, [5, 3.5, 6], 2.5);
  await view('web_bramble', P('pz_hermit_briar').pos, [4.5, 2.6, 4.5]);
  await view('web_rubble', P('pz_pass_rubble').pos, [4.5, 2.6, 4.5]);
  await view('web_drift', P('pz_tarn_drift').center, [7, 4, 7], 0);
  await view('web_ember', P('pz_charcoal_ember').pos, [3.5, 2.2, 3.5], 0.4);
  await view('web_circle', P('pz_moor_circle').pos, [15, 7, 15], 1);
  await view('web_wheel', P('pz_mill_wheel').pos, [4.5, 2.8, 4.5], 2);
  await view('web_lantern', P('pz_tor_south_lantern').home, [3.2, 1.8, 3.2], 0.8);
  T.cam();
}
return out;
