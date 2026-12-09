// r8 sweep web capture (runs inside WEB tools/play.mjs: T, G in scope). SETUPS + PREFIX are prepended by gen.sh.
// setup fields: name, hour, cam [x,y,z], look [x,y,z], abs (y absolute, else over heightAt), fov,
//   story [quest, webStep, clientStep?], weather 'story' | {cover, rain} (default calm: rain 0, cloud .3),
//   hero [x,y?,z] (teleport here instead of 7 m behind the camera), npc {id, face, d, h, lh, side},
//   cast {el, form, hero [x,z], yaw, ahead, at [s of game time,...], drop (m: fall onto the point)}, fly {...; end [x,z]:
//   read by probe.gd only, the end of flight this capture logs}
// out[name].wTime: the water's clock at the shot (s), logged by shoot.sh; a row's wtime field carries it to probe.gd,
//   which holds the client's water clock there (the web's clock runs: nothing here changes how a frame is taken)
const st = document.createElement('style'); st.textContent = '#ui{visibility:hidden!important;opacity:0!important}'; document.head.appendChild(st);
const u0 = G.cam.update.bind(G.cam);
let FOV = 50;
G.cam.update = (dt, rdt) => { u0(dt, rdt); if (G.camera.fov !== FOV) { G.camera.fov = FOV; G.camera.updateProjectionMatrix(); } };
try { const c = G.combat; if (c) { c.campsEnabled = false; c.nestsEnabled = false; c.wildlifeEnabled = false; } } catch (e) {}
const sun = (h) => { const a = (h - 6) / 12 * Math.PI; G.state.playTime = 10000; G.state.flags.journey_sun_offset = (a - 0.85) * 1440 / (2 * Math.PI) - 10000; };
let WX = null;
const wx = () => {
  if (WX === 'story') return;
  const w = WX || { cover: 0.3, rain: 0 };
  G.sky.setWeather({ rain: w.rain, cloud: w.cover });
  try { const s = G.journeyWeather?.state; if (s) { s.rain = w.rain; s.cover = w.cover; } } catch (e) {}
  // no G.elements.clear here: the web's clear() takes no argument and wipes everything (ground fire, burning, the flame
  // cards of a blast's bloom) — run every frame it erased the fire rows' flames and ground fire (r11). Rain zones go
  // with the one clear at the start of a cast row (below).
};
const V = G.camera.position.constructor;
// freeze game time while the screenshot is taken: T.shot round-trips through CDP while the game runs on, and a shot
// asked for at 0.3 s of a heavy cast lands up to ~1 s later (r11: the 0.3 s fire rows were really ~1.2 s)
let shotW = null;   // the water's clock (wTime) in the last shot
const shot = async (n) => { const s = G.time.scale; G.time.scale = 0; try { await T.frames(1); shotW = +(G.water?.uniforms?.wTime?.value ?? -1).toFixed(3); await T.shot(n); } finally { G.time.scale = s; } };
// the tracked face box of an NPC row (r12; client: probe.gd _face_box): the eyes' midpoint (J_Adj_L/R_FaceEye) lowered
// 4.5 cm, w = 1.0 and h = 0.5 times the eyes' projected spacing, projected through the view camera (T.viewCam gives
// G.camera back to the game between frames, so a clone is posed at the view)
const faceBox = (id, c, l) => {
  const g = G.npcs.actor(id)?.group;
  const e = g ? ['J_Adj_L_FaceEye', 'J_Adj_R_FaceEye'].map((n) => g.getObjectByName(n)) : [];
  if (!e[0] || !e[1]) return null;
  g.updateMatrixWorld(true);
  const W = innerWidth, Hh = innerHeight, cam = G.camera.clone();
  cam.fov = FOV; cam.aspect = W / Hh; cam.up.set(0, 1, 0); cam.position.set(c[0], c[1], c[2]); cam.lookAt(l[0], l[1], l[2]);
  cam.updateProjectionMatrix(); cam.updateMatrixWorld(true);
  const px = (v) => { const p = v.clone().project(cam); return [(p.x + 1) / 2 * W, (1 - p.y) / 2 * Hh]; };
  const a = e[0].getWorldPosition(new V()), b = e[1].getWorldPosition(new V());
  const pa = px(a), pb = px(b), m = px(a.clone().add(b).multiplyScalar(0.5).setY((a.y + b.y) / 2 - 0.045));
  const sp = Math.hypot(pa[0] - pb[0], pa[1] - pb[1]), w = Math.max(4, sp * 1.0), h = Math.max(3, sp * 0.5);
  return [Math.round(m[0] - w / 2), Math.round(m[1] - h / 2), Math.round(w), Math.round(h)];
};
const RND0 = Math.random;
const out = { log: [] };
const H = (x, z) => G.world.heightAt(x, z);
let lastStory = '';
for (const s of SETUPS) {
  shotW = null;
  try {
    FOV = s.fov || 50;
    if (s.story) {
      const key = s.story[0] + '/' + s.story[1];
      if (key !== lastStory) {
        const ok = G.quests.debugSkipTo(s.story[0], s.story[1]);
        out.log.push(`${s.name}: story ${key} ${ok}`);
        lastStory = key;
        await T.wait(1500);
      }
    }
    if (s.lake) { G.state.flags.majo_trial_lake = true; try { G.world.setTrialLake(true); } catch (e) { out.log.push('lake ' + e.message); } }
    WX = s.weather === 'story' ? 'story' : (s.weather || null);
    if (WX === 'story') G.sky.setWeather({ rain: 0, cloud: null });
    let cx, cy, cz, lx, ly, lz;
    if (s.npc) {
      // place her 5 m out along the npc's facing so the npc turns to her, then frame the npc from 1.9 m on that line
      await T.wait(500);
      const n = s.npc, p = G.npcs.posOf(n.id, new V());
      if (!p) { out.log.push(`${s.name}: npc ${n.id} absent`); continue; }
      const dx = Math.sin(n.face), dz = Math.cos(n.face), sx = dz, sz = -dx;
      T.teleport(p.x + dx * 5, p.z + dz * 5);
      sun(s.hour); wx();
      await T.wait(1500);
      const q = G.npcs.posOf(n.id, new V());
      cx = q.x + dx * (n.d || 1.9) + sx * (n.side || 0); cz = q.z + dz * (n.d || 1.9) + sz * (n.side || 0); cy = q.y + (n.h || 1.5);
      lx = q.x; ly = q.y + (n.lh || 1.35); lz = q.z;
      out[s.name + '_npc'] = { pos: q.toArray().map((v) => +v.toFixed(2)), yaw: +(G.npcs.actor(n.id)?.group?.rotation.y ?? NaN).toFixed(3) };
    } else {
      [cx, cy, cz] = s.cam; [lx, ly, lz] = s.look;
      if (!s.abs) { cy += H(cx, cz); if (!s.labs) ly += H(lx, lz); }
      if (s.hero) T.teleport(s.hero[0], s.hero[2], s.hero[1] ?? undefined);
      else if (s.cast) { T.teleport(s.cast.hero[0], s.cast.hero[1]); try { G.elements?.clear?.(); G.fx?.clear?.(); } catch (e) {} }   // a clean ground per cast
      else if (s.fly) T.teleport(s.fly.start[0], s.fly.start[1], s.fly.alt);
      else {
        const dx = lx - cx, dz = lz - cz, dl = Math.hypot(dx, dz) || 1;
        T.teleport(cx - dx / dl * 7, cz - dz / dl * 7);
      }
    }
    sun(s.hour); wx();
    T.viewCam(cx, cy, cz, lx, ly, lz);
    await T.wait(2500);
    // the web's sun follows a clock change at 0.54/s (world/veil.js advanceSky; it snaps only on load) where the client
    // snaps: wait until it has settled (a frame's step under 1e-5, i.e. within ~0.1 deg) or 15 s, else a row after an
    // hour jump keeps ~10 % of the old sun (noon -> 17.1 h: elevation 11 deg instead of 6.6)
    for (let i = 0, prev = G.env.sunDir.clone(); i < 900; i++) {
      sun(s.hour); wx(); T.viewCam(cx, cy, cz, lx, ly, lz); await T.frames(1);
      if (i > 10 && G.env.sunDir.distanceTo(prev) < 1e-5) break;
      prev.copy(G.env.sunDir);
    }
    for (let i = 0; i < 90; i++) { sun(s.hour); wx(); T.viewCam(cx, cy, cz, lx, ly, lz); await T.frames(1); }
    try { G.terrain?.settle?.(); } catch (e) {}
    for (let i = 0; i < 20; i++) { sun(s.hour); wx(); T.viewCam(cx, cy, cz, lx, ly, lz); await T.frames(1); }
    if (s.fly) {
      const f = s.fly, P = G.player, B = P.broom, fx = Math.sin(f.yaw), fz = Math.cos(f.yaw);
      P.yaw = f.yaw; P.mountBroom();
      const t0 = performance.now();
      let n = 0;
      while (performance.now() - t0 < f.t * 1000) {
        B.speed = f.speed; B.heading = B.course = f.yaw; B.vy = 0; P.pos.y = f.alt; P.yaw = f.yaw;
        const p = P.pos;
        cx = p.x - fx * f.back + fz * f.side; cz = p.z - fz * f.back - fx * f.side; cy = p.y + f.up;
        lx = p.x + fx * 3; lz = p.z + fz * 3; ly = p.y + 0.5;
        sun(s.hour); wx(); T.viewCam(cx, cy, cz, lx, ly, lz); await T.frames(1); n++;
      }
      out.log.push(`${s.name}: fly frames ${n} pos ${P.pos.toArray().map((v) => v.toFixed(1))} broom ${P.onBroom}`);
      await shot(PREFIX + s.name);
    } else if (s.cast) {
      // a seeded Math.random from the cast on (r12): the flames' and embers' scatter repeats from run to run (unseeded,
      // two runs of vfx_fire_30 differed by d 43); the frame timing still varies, the web steps by wall-clock frames
      let seed = 0x2f6b3c1d;
      Math.random = () => { seed = (seed + 0x6d2b79f5) | 0; let t = seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
      const c = s.cast, yaw = c.yaw, hp = G.player.pos;
      G.player.yaw = yaw; try { G.player.group && (G.player.group.rotation.y = yaw); } catch (e) {}
      G.player.yaw = yaw;
      const pt = new V(hp.x + Math.sin(yaw) * c.ahead, 0, hp.z + Math.cos(yaw) * c.ahead); pt.y = H(pt.x, pt.z) + (c.up ?? 0.3);
      let h = null;
      // drop: the cast falls straight onto the point from c.drop m above it (the same impact on both sides; aimed from
      // her chest the web's big fireball flies ~26 m, out of the frame)
      const o = c.drop ? { origin: pt.clone().setY(pt.y + c.drop), dir: new V(0, -1, 0) } : { dir: pt.clone().sub(new V(hp.x, hp.y + 1.2, hp.z)).normalize() };
      try { h = G.spells.cast(c.el, c.form || 'small', { caster: G.player, team: 'player', point: pt, ...o }); } catch (e) { out.log.push(`${s.name}: cast err ${e.message}`); }
      out.log.push(`${s.name}: cast ${c.el} ${!!h} at ${pt.toArray().map((v) => v.toFixed(1))}`);
      const t0 = G.time.t;   // game time: a first cast compiles its shaders, and the wall clock runs ahead of the game
      for (const at of c.at) {
        while (G.time.t - t0 < at - 0.5 / 60) { sun(s.hour); wx(); T.viewCam(cx, cy, cz, lx, ly, lz); await T.frames(1); }
        await shot(PREFIX + s.name + '_' + Math.round(at * 100));
      }
      Math.random = RND0;
    } else {
      await shot(PREFIX + s.name);
      if (s.npc) {
        out[s.name + '_face'] = faceBox(s.npc.id, [cx, cy, cz], [lx, ly, lz]);
        const eye = G.npcs.actor(s.npc.id)?.group?.getObjectByName('J_Adj_L_FaceEye'), q = G.npcs.posOf(s.npc.id, new V());
        if (eye && q) out[s.name + '_eye_h'] = +(eye.getWorldPosition(new V()).y - q.y).toFixed(3);   // probe.gd _eye_height
      }
    }
    out[s.name] = { cam: [cx, +cy.toFixed(2), cz].map((v) => +(+v).toFixed(2)), look: [lx, +ly.toFixed(2), lz].map((v) => +(+v).toFixed(2)), fov: FOV, info: G.sky.info, sunDir: G.env.sunDir.toArray().map((v) => +v.toFixed(4)), cover: G.journeyWeather?.state?.cover, sunOff: G.state.flags.journey_sun_offset, playTime: G.state.playTime, rain: G.journeyWeather?.state?.rain, wTime: shotW ?? +(G.water?.uniforms?.wTime?.value ?? -1).toFixed(3), stats: T.stats?.() };
  } catch (e) { out.log.push(`${s.name}: ERROR ${e.message}`); }
}
T.cam();
return out;
