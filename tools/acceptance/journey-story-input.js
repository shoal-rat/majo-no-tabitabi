// This script is injected into the test page. The main route only sends player inputs.
// Separate postgame regression cases may place the player back at Fran's clearing.
// 'first' = a new game up to the lodge in episode two; 'last' = from that save through episode three to the credits.
window.playTwo = async function (part) {
  const G = __game,
    R = __rigClock,
    T = __T,
    P = G.player,
    S = G.story,
    Q = G.quests;
  const log = [],
    pictures = {},
    notes = [],
    keys = new Set();
  let impacts = 0;
  G.events.on('journey:trial-impact', () => {
    impacts++;
  });
  // every toast, with the step and whether a dialogue was open: the lesson toasts wait while the story has the stage,
  // and nothing learned in episode one is announced again in episode three
  const toasts = [];
  const toast0 = G.ui.toast;
  G.ui.toast = function (text, o) {
    toasts.push({ text: String(text), step: S.current()?.id || '', talk: !!G.dialogue?.active });
    return toast0.apply(this, arguments);
  };
  const lessonToasts = () => {
    const cast = G.input?.keyLabel?.('cast') || '', journal = G.input?.keyLabel?.('journal') || 'J';
    return [G.t('elements.grant.thunder'), G.t('elements.grant.big', { key: cast }), G.t('elements.grant.oldSave', { key: cast }), G.t('elements.ui.first', { key: journal }), G.t('craft.art.thread.desc'), G.t('craft.art.rewind.desc')];
  };
  const errors = () => T.errors();
  const frame = G.renderFrame.bind(G);
  G.renderFrame = function () {};
  const tick = async (n = 1) => {
    for (let i = 0; i < n; i++) await R.step(50);
  };
  const key = (k, b) => {
    if (b === keys.has(k)) return;
    T.key(k, b);
    if (b) keys.add(k);
    else keys.delete(k);
  };
  const tap = async (k) => {
    key(k, true);
    await tick(2);
    key(k, false);
    await tick(2);
  };
  const off = () => {
    for (const k of [...keys]) key(k, false);
  };
  const snap = (tag) => {
    frame();
    pictures[tag] = G.renderer.domElement.toDataURL('image/jpeg', 0.9);
  };
  function fightPhoto(tag) {
    const camera = G.camera,
      cp = camera.position.clone(),
      cq = camera.quaternion.clone(),
      fov = camera.fov;
    const a = P.pos,
      b = S.npcs.get('fran').pos,
      center = a.clone().lerp(b, 0.53);
    center.y += 1.05;
    const side = b.clone().sub(a);
    side.y = 0;
    side.normalize();
    const right = new G.THREE.Vector3(-side.z, 0, side.x);
    // Offset towards the heroine and frame both casters. The simulation retains its normal aim and input camera.
    camera.position.copy(a).addScaledVector(side, -2.35).addScaledVector(right, 3.6);
    camera.position.y += 1.85;
    camera.fov = 51;
    camera.lookAt(center);
    camera.updateProjectionMatrix();
    camera.updateMatrixWorld(true);
    snap(tag);
    camera.position.copy(cp);
    camera.quaternion.copy(cq);
    camera.fov = fov;
    camera.updateProjectionMatrix();
    camera.updateMatrixWorld(true);
  }
  const setCam = (a, pitch = -0.1) => {
    G.cam.yaw = a;
    G.cam.pitch = pitch;
  };
  const get = (id) => S.anchor(id);
  async function walk(to, r = 1.8) {
    off();
    if (P.onBroom) {
      await tap('KeyF');
      await tick(18);
    }
    let walked = 0;
    const W = G.world;
    function navigate() {
      const stride = 1.1,
        sx = P.pos.x,
        sz = P.pos.z,
        endX = to.x,
        endZ = to.z;
      const key = (i, j) => i + ',' + j;
      const cost = new Map(),
        queue = [],
        state = new Map(),
        visited = new Set();
      const h = (i, j) => Math.hypot(sx + i * stride - endX, sz + j * stride - endZ);
      function offer(i, j, g, parent) {
        const id = key(i, j);
        if ((cost.get(id) ?? Infinity) <= g) return;
        const x = sx + i * stride,
          z = sz + j * stride;
        if (
          x < Math.min(sx, endX) - 30 ||
          x > Math.max(sx, endX) + 30 ||
          z < Math.min(sz, endZ) - 30 ||
          z > Math.max(sz, endZ) + 30
        )
          return;
        const v = new G.THREE.Vector3(x, W.heightAt(x, z) + 0.14, z);
        if (parent && W.resolveCollisions(v, 0.59, 1.6)) return;
        const f = g + h(i, j) / stride;
        const node = { i, j, x, z, parent, f };
        cost.set(id, g);
        state.set(id, node);
        let lo = 0,
          hi = queue.length;
        while (lo < hi) {
          const m = (lo + hi) >> 1;
          if (queue[m].f > f) lo = m + 1;
          else hi = m;
        }
        queue.splice(lo, 0, node);
      }
      offer(0, 0, 0, null);
      for (let n = 0; n < 30000 && queue.length; n++) {
        const curr = queue.pop(),
          id = key(curr.i, curr.j);
        if (visited.has(id)) continue;
        visited.add(id);
        if (Math.hypot(curr.x - endX, curr.z - endZ) < r) {
          const route = [];
          for (let next = curr; next.parent; next = next.parent) route.unshift(next);
          return route;
        }
        for (const [di, dj] of [
          [1, 0],
          [-1, 0],
          [0, 1],
          [0, -1],
          [1, 1],
          [1, -1],
          [-1, 1],
          [-1, -1],
        ])
          offer(curr.i + di, curr.j + dj, cost.get(id) + Math.hypot(di, dj), curr);
      }
      throw Error('no walk path: ' + [sx, sz, endX, endZ]);
    }
    for (const point of navigate()) {
      let prev = Infinity,
        stuck = 0;
      for (let i = 0; i < 45; i++) {
        const dx = point.x - P.pos.x,
          dz = point.z - P.pos.z,
          dist = Math.hypot(dx, dz);
        if (dist < 0.58) break;
        setCam(Math.atan2(-dx, -dz));
        key('KeyW', true);
        if (i > 4 && Math.abs(dist - prev) < 0.025) stuck++;
        else stuck = 0;
        if (stuck === 7) {
          key('Space', true);
        } else if (stuck > 7) {
          key('Space', false);
        }
        const b = P.pos.clone();
        await tick();
        walked += b.distanceTo(P.pos);
        prev = dist;
        if (i === 44 && dist > 1.5) {
          off();
          throw Error(
            'walk stuck ' + P.pos.toArray() + ' waypoint ' + [point.x, point.z] + ' dest ' + to.toArray(),
          );
        }
      }
    }
    off();
    await tick(3);
    notes.push({ walk: Math.round(walked * 10) / 10, to: to.toArray() });
  }
  const V3 = G.THREE.Vector3;
  const inInn = () => Math.abs(P.pos.x + 2119) < 8 && Math.abs(P.pos.z + 515) < 10.5 && P.pos.y < 35;
  /** Into the cheap inn by its street door (from anywhere in town: down from the roofs first). */
  async function enterInn() {
    if (inInn()) return;
    const door = get('innDoor');
    if (P.pos.y > 33 || P.onBroom) {
      await flyTo(door.clone().add(new V3(0, 0, 3.5)), 62, 0.2, 1.2);
      if (P.onBroom) {
        await tap('KeyF');
        await tick(18);
      }
    }
    await walk(door.clone().add(new V3(0, 0, 2.5)), 1.2);
    await walk(door.clone().add(new V3(0, 0, -2)), 1.3);
  }
  /** Out of the inn by its street door. */
  async function leaveInn() {
    if (!inInn()) return;
    const door = get('innDoor');
    await walk(door.clone().add(new V3(0, 0, -1.5)), 1.2);
    await walk(door.clone().add(new V3(0, 0, 3)), 1.3);
  }
  /** Over the roofs: climb to `cruise`, cross at that height, stop above p and settle `hover` metres over it. */
  async function flyTo(p, cruise = 62, hover = 1.2, r = 1.6) {
    off();
    if (!P.onBroom) {
      await tap('KeyF');
      await tick(15);
    }
    await altitude(Math.max(cruise, P.pos.y));
    let meters = 0;
    const prev = P.pos.clone();
    for (let i = 0; i < 4000; i++) {
      const dx = p.x - P.pos.x,
        dz = p.z - P.pos.z,
        dist = Math.hypot(dx, dz);
      if (dist < r) break;
      setCam(Math.atan2(-dx, -dz), -0.2);
      const dir = Math.atan2(dx, dz),
        ang = Math.abs(Math.atan2(Math.sin(dir - P.broom.heading), Math.cos(dir - P.broom.heading)));
      const goalV = Math.max(1.5, Math.min(15, dist * 0.6)) * (ang > 1.0 ? 0.4 : 1);
      key('KeyW', P.broom.speed < goalV + 0.05);
      key('KeyS', P.broom.speed > goalV + 1.4);
      key('Space', P.pos.y < cruise - 0.8);
      key('KeyC', P.pos.y > cruise + 0.8);
      await tick();
      meters += P.pos.distanceTo(prev);
      prev.copy(P.pos);
      if (!P.onBroom) throw Error('flyTo dismounted at ' + P.pos.toArray());
      if (i === 3999) throw Error('flyTo timeout ' + dist);
    }
    off();
    for (let i = 0; i < 80 && Math.abs(P.broom.speed) > 0.5; i++) {
      key('KeyS', true);
      await tick();
    }
    off();
    await altitude(p.y + hover);
    return meters;
  }
  async function talk(id) {
    const step = S.current();
    let p = S.target(step);
    if (P.onBroom && !['heal', 'roofWindow', 'searchEnd', 'inquire', 'room'].includes(id)) {
      await tap('KeyF');
      await tick(10);
    }
    if (id === 'lodge' || id === 'return' || id === 'room') await enterInn();
    if (id === 'teach' || id === 'depart' || id === 'clue' || id === 'jeweller' || id === 'grandInn') await leaveInn();
    if (id === 'roofWindow' || id === 'searchEnd') {
      await flyTo(p, 62, 1.0, 1.4);
      p = S.target(step);
    }
    if (id === 'inquire' && P.pos.y > 38) {
      await flyTo(get('shop').add(new V3(0, 0, 1.4)), 62, 0.2, 1.4);
      if (P.onBroom) await tap('KeyF');
      await tick(40);
    }
    if (id === 'repair' || id === 'heal' || id === 'roofWindow' || id === 'searchEnd') {
      await tick(3);
    } else {
      await walk(p, 2.85);
    }
    await tick(8);
    if (!G.interact.current)
      throw Error(id + ' no interact at ' + P.pos.toArray() + ' target ' + p.toArray());
    await tap('KeyE');
    for (let k = 0; k < 160 && S.current()?.id === id; k++) {
      await tap('Enter');
    }
  }
  async function fly(p, clearance = 5, observe = null) {
    if (!P.onBroom) {
      await tap('KeyF');
      await tick(15);
    }
    key('KeyW', true);
    let traveled = 0,
      limit = 13000,
      prev = P.pos.clone();
    for (let i = 0; i < limit; i++) {
      observe?.();
      const dx = p.x - P.pos.x,
        dz = p.z - P.pos.z,
        dist = Math.hypot(dx, dz);
      setCam(Math.atan2(-dx, -dz), -0.2);
      const dir = Math.atan2(dx, dz),
        ang = Math.abs(Math.atan2(Math.sin(dir - P.broom.heading), Math.cos(dir - P.broom.heading)));
      const goalV = Math.max(2, Math.min(16, dist * 0.7)) * (ang > 1.0 ? 0.45 : 1);
      key('KeyW', P.broom.speed < goalV + 0.05);
      key('KeyS', P.broom.speed > goalV + 1.4);
      const h = G.world.groundAt(P.pos.x, P.pos.z) + clearance,
        goal = dist < 38 ? p.y + clearance : h;
      key('Space', P.pos.y < goal - 0.9);
      key('KeyC', P.pos.y > goal + 1.1);
      // a scene that starts mid-flight (the crash, the lesson after the last hoop) takes the controls: stop steering
      if ((S.busy && S.current()?.id === 'collision') || G.dialogue.active || dist < 2.3) {
        off();
        break;
      }
      await tick();
      traveled += P.pos.distanceTo(prev);
      prev.copy(P.pos);
      if (!P.onBroom) throw Error('dismounted at ' + P.pos.toArray() + ' d=' + dist);
      if (i === limit - 1) throw Error('flight timeout ' + dist);
    }
    return traveled;
  }
  // ---- episode three -------------------------------------------------------------------------------------------------
  /** Read through whatever scene is running (dialogue, a staged shot, a fade) until `done()` or it ends. */
  async function through(done, n = 220) {
    off();
    for (let k = 0; k < n && !done(); k++) {
      if (G.dialogue.active) await tap('Enter');
      else await tick();
    }
  }
  const ground = () => G.world.groundAt(P.pos.x, P.pos.z, P.pos.y + 0.5);
  /** Down onto the ground from a flight (talk() would otherwise step off the broom high up). */
  async function land() {
    if (!P.onBroom) return;
    await altitude(ground() + 0.5);
    await tap('KeyF');
    await tick(18);
  }
  const crownInside = () => Math.abs(P.pos.x + 1266) < 7.5 && Math.abs(P.pos.z - 459) < 10 && P.pos.y < 56;
  async function castAt(p) {
    const side = new G.THREE.Vector3(0, 0, 6);
    const q = p.clone().add(side);
    q.y = G.world.heightAt(q.x, q.z) + 0.03;
    await walk(q, 0.96);
    await tick(4);
    const from = P.pos.clone();
    from.y += 1.43;
    setCam(0, 0);
    T.cam(from.x, from.y, from.z, p.x, p.y, p.z);
    await tick(7);
    await tap('Mouse2');
    await tick(16);
    T.cam();
  }
  async function altitude(y) {
    off();
    for (let i = 0; i < 240; i++) {
      key('Space', P.pos.y < y - 0.35);
      key('KeyC', P.pos.y > y + 0.35);
      if (Math.abs(P.pos.y - y) < 0.48) break;
      await tick();
    }
    off();
    await tick(3);
  }
  async function bout() {
    let parried = false,
      evaded = false,
      hadHit = false,
      samples = [];
    const lake = G.world.trialLake,
      originalFloor = G.world.heightAt(lake.x, lake.z);
    let leaveAim = false;
    await tick(8);
    // 120 s of game time (ticks of 50 ms): the spar plus the lake finale; the spar runs about three times as long since
    // the "longer fights" round (126 hp, hold at 20 casts), so the old 48 s budget no longer covers it
    let lessonsSkipped = false;
    for (let i = 0; i < 2400 && S.current()?.id === 'duel'; i++) {
      // the first bout teaches (src/story/spar-lessons.js); this scripted duellist skips the lessons with {interact}
      if (!lessonsSkipped && S.spar.lessons?.state?.shown) {
        lessonsSkipped = true;
        off();
        await tap('KeyE');
        if (S.spar.lessons.active || !G.state.flags.spar_lessons) throw Error('lesson skip ' + JSON.stringify(S.spar.lessons.state));
        notes.push({ sparLessons: 'skipped with interact' });
      }
      const st = S.spar.stats,
        n = S.npcs.get('fran');
      if (!st) {
        if (S.finale.active) {
          if (!leaveAim) {
            off();
            T.cam();
            leaveAim = true;
          }
          const time = S.finale.time;
          if (time > 3.37 && !pictures.fallingStone) snap('fallingStone');
          if (time > 5.26 && !pictures.firstWave) snap('firstWave');
          if (time > 8 && !pictures.settledLake) snap('settledLake');
        }
        await tick();
        continue;
      }
      const from = P.pos.clone();
      from.y += 1.32;
      const target = n.pos.clone();
      target.y += 1.05;
      T.cam(from.x, from.y, from.z, target.x, target.y, target.z);
      setCam(Math.atan2(from.x - target.x, from.z - target.z));
      const bolts = G.spells.projectiles.filter((o) => o.data?.franSpar && o.team === 'enemy');
      const closest = Math.min(99, ...bolts.map((o) => o.pos.distanceTo(P.pos)));
      if (st.fired >= 1 && i % 4 === 0) samples.push({ ...st, hp: P.hp, dist: closest });

      if (st.blocked > 0) parried = true;
      if (st.dodged > 0) evaded = true;
      if (st.taken > 0) hadHit = true;
      if (st.fired >= 1 && hadHit && !parried) {
        key('KeyR', closest < 3.4);
        if (P.guarding && closest < 3.4 && !pictures.duelShield) fightPhoto('duelShield');
      } else if (st.fired >= 2 && !evaded && closest < 3.7) {
        key('KeyR', false);
        key('KeyA', true);
        key('KeyQ', true);
      } else {
        key('KeyQ', false);
        key('KeyA', false);
        key('KeyR', false);
      }
      if (st.phase && st.stage === 'opening' && (parried || st.fired >= 4)) {
        key('Mouse0', true);
      } else key('Mouse0', false);
      await tick();
    }
    off();
    T.cam();
    const lakeFloor = G.world.heightAt(lake.x, lake.z);
    if (impacts !== 1 || !G.state.flags.majo_trial_lake || originalFloor < 1 || lakeFloor >= -5)
      throw Error('lake formation ' + JSON.stringify({ impacts, originalFloor, lakeFloor }));
    notes.push({ lakeFormation: { impacts, originalFloor, lakeFloor } });
    notes.push({
      duel: S.vars()?.franDuel,
      hadHit,
      parried,
      evaded,
      sample: samples.filter((q, i) => i % 25 === 0),
    });
  }
  let failed = null;
  try {
    await tick(10);
    if (part === 'first' && S.current()?.id !== 'book') throw Error('new game step ' + S.current()?.id);
    // pre-novel saves kept the step index of the 14-step episode two: they resume at the same step id, once
    if (part === 'first') {
      const legacy = {};
      for (const [old, want] of [[3, 'collision'], [6, 'lodge'], [10, 'clue'], [13, 'depart']]) {
        const st = { quests: { mages: { state: 'active', step: old, vars: {} } } };
        S.migrateSteps(st);
        const got = Q.defs.mages.steps[st.quests.mages.step]?.id;
        if (got !== want || st.quests.mages.sid !== want || S.migrateSteps(st)) throw Error('legacy step ' + old + ' -> ' + got);
        legacy[old] = got;
      }
      notes.push({ legacySteps: legacy });
    }
    if (part === 'last' && S.current()?.id !== 'lodge') throw Error('continue step ' + S.current()?.id);
    // a named save loads with the small forms it had: nothing is raised to the charged forms on load any more
    if (part === 'last' && Object.values(G.state.spells).some((n) => n > 1)) throw Error('load raised spells ' + JSON.stringify(G.state.spells));
    let count = 0;
    while (S.current() && ++count < 140) {
      const step = S.current(),
        id = step.id;
      if (part === 'first' && id === 'lodge') {
        if (!pictures.duelShield) throw Error('did not capture defensive spell');
        S.save();
        break;
      }
      console.log('[episode] ' + part + ' ' + id + ' ' + P.pos.toArray().map(Math.round));
      log.push({
        id,
        chapter: S.chapter(),
        vars: { ...S.vars() },
        position: P.pos.toArray(),
        elaina: G.player.rig?.assetId || G.player.rig?.model?.userData?.assetId,
        brooch: G.player.rig?.model?.getObjectByName('Journey_Brooch')?.scale.x,
        sayaHat: S.npcs.get('saya')?.actor?.model?.getObjectByName('Journey_ApprenticeHat')?.scale.x,
      });
      if (['book', 'duel', 'promise', 'lodge', 'woods', 'paper'].includes(id)) {
        const expected = G.state.flags.majo_named ? 'elaina' : 'apprentice';
        for (let i = 0; i < 140 && P.outfit !== expected; i++) {
          await tick();
          await new Promise((resolve) => R.realST(resolve, 10));
        }
        if (P.outfit !== expected) throw Error(id + ' outfit ' + P.outfit + ', expected ' + expected);
        notes.push({ id, outfit: P.outfit });
      }
      // episode three: the talk and look steps need a way in first (the inn, out over the wall, down from the flight)
      if (id === 'inn') {
        await flyTo(get('crownInn').add(new V3(0, 0, 1.5)), 76, 0.3, 1.2);
        await land();
        await walk(get('crownInn').add(new V3(0, 0, -4.5)), 1.2);
      }
      if (id === 'dawnGate') {
        if (crownInside()) await walk(get('crownInn').add(new V3(0, 0, 1)), 1.2);
        await flyTo(get('seniorGuard').add(new V3(0, 0, -3)), 76, 0.4, 1.5);
        await land();
      }
      if (id === 'paper') await through(() => !S.busy && G.mode === 'play', 120);
      if (['girl', 'stopped', 'field'].includes(id)) await land();
      if (step.action) {
        await talk(id);
        if (id === 'girl' && S.flowers.bouquet() !== 'elaina') throw Error('bouquet not given: ' + S.flowers.bouquet());
        if (id === 'girl') notes.push({ girlFade: S.flowers.fade, bouquet: S.flowers.bouquet() });
        if (id === 'field') {
          // the return is drained of colour around the field (flowers-beats.js grey grade): only the girl's bloom stays red
          if (S.flowers.grey < 0.9) throw Error('field not greyed: ' + S.flowers.grey);
          snap('greyField');
        }
        if (id === 'contraband' && (!G.state.flags.majo_crown || S.flowers.bouquet() === 'elaina')) throw Error('bouquet kept at the gate');
        if (id === 'paper' && (S.current() || !Q.isDone('flowers'))) throw Error('paper step did not end the episode');
        if (id === 'paper' && S.flowers.grey) throw Error('the grey grade outlived the field');
        if (id === 'invest') {
          // spell-tiers: Fran teaches small forms only. Thunder and earth at level 1; nothing charged
          // (tier 2 comes from the page trials, src/gameplay/wilds-pages.js)
          const sp = { ...G.state.spells };
          if (['wind', 'water', 'fire', 'ice', 'thunder', 'earth'].some((e) => sp[e] !== 1)) throw Error('invest grant ' + JSON.stringify(sp));
          notes.push({ investSpells: sp });
        }
      } else if (id === 'storm') {
        const p = get('franTrial');
        await walk(p, 1.9);
        await tick(6);
        setCam(0);
        key('KeyD', true);
        for (let i = 0; i < 250 && S.current()?.id === id; i++) {
          if (i % 20 === 0) {
            key('KeyD', !keys.has('KeyD'));
            key('KeyA', !keys.has('KeyD'));
          }
          await tick();
        }
        off();
      } else if (id === 'practice') {
        for (let k = 0; k < 9 && S.current()?.id === id; k++) await castAt(S.target(step));
      } else if (id === 'duel') {
        await bout();
      } else if (id === 'lake') {
        const p = get('lakeCrossing');
        let maxEclipse = 0;
        function observe() {
          maxEclipse = Math.max(maxEclipse, G.journeyWeather.state.eclipse || 0);
          if (maxEclipse < 0.92 || pictures.lakeEclipse) return;
          const camera = G.camera,
            heading = G.env.sunDir.clone(),
            flat = heading.clone();
          flat.y = 0;
          flat.normalize();
          const side = new G.THREE.Vector3(flat.z, 0, -flat.x);
          const pos = camera.position.clone(),
            orientation = camera.quaternion.clone();
          camera.position.copy(P.pos).addScaledVector(flat, -6).addScaledVector(side, 2.6);
          camera.position.y += 2.4;
          const look = camera.position.clone().addScaledVector(flat, 68);
          look.y += Math.max(0, heading.y * 45 - 8);
          camera.lookAt(look);
          camera.updateMatrixWorld(true);
          snap('lakeEclipse');
          camera.position.copy(pos);
          camera.quaternion.copy(orientation);
          camera.updateMatrixWorld(true);
        }
        const meters = await fly(p, 21, observe);
        off();
        for (let i = 0; i < 1100 && S.current()?.id === 'lake'; i++) {
          await tick();
          observe();
        }
        if (!G.state.flags.journey_eclipse_peak || !G.state.flags.majo_trial_lake || maxEclipse < 0.92)
          throw Error('lake eclipse failed: ' + maxEclipse);
        notes.push({
          lakeCrossing: { meters, maxEclipse, position: P.pos.toArray(), inputEnabled: G.mode === 'play' },
        });
      } else if (id === 'wilds' || id === 'gate') {
        const p = get(step.anchor);
        p.y = G.world.heightAt(p.x, p.z);
        let approach = 0;
        if (id === 'gate') {
          const out = p.clone();
          out.z += 22;
          approach = await fly(out, 18);
          await altitude(p.y + 3.8);
        }
        notes.push({ id, meters: approach + (await fly(p, id === 'wilds' ? 27 : 3.3)) });
        await tick(10);
      } else if (id === 'roofs') {
        // the four shop plaques on the roofs, in the order the marker lists them
        for (let k = 0; k < 6 && S.current()?.id === id; k++) {
          const left = Q.targets('mages');
          if (!left.length) break;
          notes.push({ plaque: k, meters: await flyTo(left[0], 62, 1.5, 3) });
          await tick(4);
        }
        if (!pictures.roofSigns) snap('roofSigns');
      } else if (id === 'collision') {
        const p = get('roof'),
          g = get('gate');
        if (!P.onBroom) await tap('KeyF');
        const lane = g.clone();
        lane.z -= 13;
        await flyTo(lane, 62, 3, 2);
        const center = g.clone();
        center.z = p.z;
        await fly(center, 3);
        await altitude(p.y + 7);
        await fly(p, 5);
        await tick(40);
        for (let k = 0; k < 45 && S.current()?.id === id; k++) await tap('Enter');
      } else if (id === 'search') {
        // the moonlit search: out of the inn, then each glint from above (street, balcony, eaves, ridge)
        await leaveInn();
        const order = ['alley', 'balcony', 'eaves', 'ridge'];
        for (const sid of order) {
          if (S.vars()?.spots?.[sid]) continue;
          const g = S.beats.glints.find((x) => x.id === sid);
          await flyTo(g.pos.clone().setY(g.pos.y - 0.35), 62, 1.0, 1.0);
          await tick(6);
          if (!G.interact.current) throw Error('search spot ' + sid + ' no interact at ' + P.pos.toArray());
          await tap('KeyE');
          for (let k = 0; k < 40 && !S.vars()?.spots?.[sid]; k++) await tap('Enter');
          if (sid === 'balcony' && !pictures.nightSearch) snap('nightSearch');
        }
      } else if (id === 'course') {
        const p = get('practice');
        await walk(p, 1.8);
        await tick(6);
        for (let j = 0; j < 5; j++) {
          const g = S.scenes.hoopPos(j);
          notes.push({ hoop: j, meters: await fly(g, 0) });
          await tick(6);
        }
        for (let k = 0; k < 60 && (G.dialogue.active || S.current()?.id === id); k++) await tap('Enter');
      } else if (id === 'stopStart') {
        // full speed into the coral ring, stop dead inside it, kick off again
        for (let n = 0; n < 5 && S.current()?.id === id; n++) {
          const ring = S.beats.stopRing().position.clone();
          const start = ring.clone().add(new V3(-24, 0, 9));
          await flyTo(start, ring.y, 0, 1.5);
          for (let i = 0; i < 400 && !S.beats.lesson.armed; i++) {
            const dx = ring.x - P.pos.x,
              dz = ring.z - P.pos.z;
            setCam(Math.atan2(-dx, -dz), -0.1);
            key('KeyW', true);
            key('Space', P.pos.y < ring.y - 0.6);
            key('KeyC', P.pos.y > ring.y + 0.6);
            await tick();
          }
          off();
          for (let i = 0; i < 80 && S.beats.lesson.phase !== 'held'; i++) {
            key('KeyS', true);
            await tick();
          }
          off();
          for (let i = 0; i < 60 && S.beats.lesson.phase === 'held'; i++) {
            key('KeyW', true);
            await tick();
          }
          off();
          await tick(4);
          notes.push({ stop: n, stops: S.vars()?.stops });
        }
        for (let k = 0; k < 60 && (G.dialogue.active || S.current()?.id === id); k++) await tap('Enter');
      } else if (id === 'letGo') {
        // high over the field: let go of the broom, call it back before the ground
        for (let n = 0; n < 5 && S.current()?.id === id; n++) {
          if (!P.onBroom) {
            await tap('KeyF');
            await tick(15);
          }
          await altitude(G.world.heightAt(P.pos.x, P.pos.z) + 12);
          for (let i = 0; i < 60 && Math.abs(P.broom.speed) > 0.5; i++) {
            key('KeyS', true);
            await tick();
          }
          off();
          await tick(4);
          await tap('KeyF');
          await tick(12);
          if (n === 0 && !pictures.letGo) snap('letGo');
          await tap('KeyF');
          await tick(14);
          notes.push({ drop: n, drops: S.vars()?.drops, onBroom: P.onBroom });
        }
      } else if (id === 'bottle') {
        await tap('Digit4');
        const bp = new V3();
        for (let k = 0; k < 8 && S.current()?.id === id; k++) {
          S.beats.bottle().getWorldPosition(bp);
          bp.y += 0.18;
          await castAt(bp);
          await tick(10);
        }
      } else if (id === 'woods') {
        // over the plain to the deep wood's west edge; her thought there, then she sinks under the canopy
        notes.push({ id, meters: await fly(get('woodEdge'), 24) });
        await through(() => S.current()?.id !== id && !S.busy);
        const under = P.pos.y - G.world.heightAt(P.pos.x, P.pos.z);
        if (under > 9) throw Error('not under the canopy: ' + under);
      } else if (id === 'canopy') {
        // the four light shafts along the lane, low under the leaves
        for (let k = 0; k < 6 && S.current()?.id === id; k++) {
          const left = Q.targets('flowers');
          if (!left.length) break;
          notes.push({ glint: k, meters: await fly(left[0], 3) });
          await through(() => !G.dialogue.active, 40);
          if (k === 1) {
            if (!pictures.underCanopy) snap('underCanopy');
            // the soft ceiling: climbing hard does not take her out through the leaves
            key('Space', true);
            await tick(60);
            key('Space', false);
            const over = P.pos.y - G.world.heightAt(P.pos.x, P.pos.z);
            if (over > 11.6) throw Error('climbed through the canopy: ' + over);
            notes.push({ ceiling: Math.round(over * 10) / 10 });
            await altitude(G.world.heightAt(P.pos.x, P.pos.z) + 4);
          }
        }
        await through(() => S.current()?.id !== id && !S.busy);
      } else if (id === 'snag') {
        await fly(get('snag'), 3.5);
        await through(() => S.flowers.snag.on && !S.busy && !G.dialogue.active, 120);
        if (!S.flowers.snag.on) throw Error('snag did not hook');
        if (!pictures.snag) snap('snag');
        // forward is held fast; backing off frees the hat
        const at = P.pos.clone();
        key('KeyW', true);
        await tick(30);
        key('KeyW', false);
        if (P.pos.distanceTo(at) > 1.2) throw Error('snag let her through');
        for (let i = 0; i < 160 && !S.vars()?.freed && !S.busy; i++) {
          key('KeyS', true);
          await tick();
        }
        off();
        await through(() => S.current()?.id !== id && !S.busy);
      } else if (id === 'meadow') {
        // on along the lane (the trunks keep off it), out into the clearing
        for (const [x, z] of [[-1458, 226], [-1414, 244]]) if (!S.busy) await fly(new V3(x, G.world.heightAt(x, z), z), 3.5);
        await fly(get('meadow'), 4);
        await through(() => G.dialogue.active, 120);
        if (!pictures.meadowReveal) snap('meadowReveal');
        await through(() => S.current()?.id !== id && !S.busy);
      } else if (id === 'crown') {
        notes.push({ id, meters: await fly(get('crownGate'), 30) });
        await tick(6);
      } else if (id === 'tour') {
        const hover = { well: 1.2, belfry: 0.2, rampart: 0.8 };
        for (const spot of S.flowers.tour) {
          if (S.vars()?.spots?.[spot.id]) continue;
          await flyTo(new V3(spot.x, spot.y, spot.z), 78, hover[spot.id], 3.2);
          await through(() => !!S.vars()?.spots?.[spot.id] && !S.busy, 160);
          if (!S.vars()?.spots?.[spot.id]) throw Error('tour stop ' + spot.id + ' at ' + P.pos.toArray());
          if (spot.id === 'belfry' && !pictures.belfry) snap('belfry');
        }
      } else if (id === 'grey') {
        await fly(get('flowerGirl'), 28);
        await through(() => S.current()?.id !== id && !S.busy);
        notes.push({ greyFade: S.flowers.fade, cover: Math.round(G.journeyWeather.state.cover * 100) / 100 });
        if (S.flowers.fade !== 1) throw Error('field not faded on the return');
      } else if (id === 'rain') {
        // east over the plain into the rain, past the walker
        const w = S.npcs.get('walker');
        let rain = 0;
        await fly(w?.anchor ? w.pos.clone() : get('walker'), 12, () => (rain = Math.max(rain, G.journeyWeather.state.rain)));
        await through(() => S.current()?.id !== id && !S.busy);
        notes.push({ rain: Math.round(rain * 100) / 100 });
        if (rain < 0.4) throw Error('no rain on the plain: ' + rain);
      } else if (id === 'residents') {
        if (P.pos.z > -462) {
          await walk(get('gate').add(new V3(0, 0, -6)), 1.6);
          await walk(get('gate').add(new V3(0, 0, -28)), 2);
        }
        for (const rid of ['resident1', 'resident2', 'resident3']) {
          const p = G.npcs.posOf(rid, new V3()) || get(rid);
          await walk(p, 2.0);
          await tick(8);
          if (!G.interact.current) throw Error('resident ' + rid + ' no interact');
          await tap('KeyE');
          for (let k = 0; k < 60 && !S.vars()?.asked?.[rid]; k++) await tap('Enter');
        }
        await tick(10);
      }
      if (id === S.current()?.id)
        throw Error('step stuck ' + id + ' ' + JSON.stringify(S.debug()) + ' mode ' + G.mode);
    }
    if (part === 'last') {
      // half a year on, the paper ends episode three (the trial edition's last) with an epilogue and the credits roll;
      // read through it. Its last card carries the way to the desktop client: not yet (no link) while the setting is empty,
      // a link to the download page once it names one (journey-story.mjs checks it against the setting)
      let endSeen = false,
        download = null;
      for (let k = 0; k < 1500 && !(endSeen && G.mode === 'play'); k++) {
        const b = document.querySelector('.en-dl .dlb');
        if (b && !download) download = { tag: b.tagName, off: b.classList.contains('off'), href: b.getAttribute('href'), text: b.textContent };
        if (G.mode === 'ending') { endSeen = true; await tap('Enter'); } else await tick();
      }
      if (!endSeen || G.mode !== 'play') throw Error('credits roll ' + JSON.stringify({ endSeen, mode: G.mode }));
      const dlOk = download && (download.tag === 'A' ? !download.off && /^https:\/\/\S+$/.test(download.href || '') : download.tag === 'SPAN' && download.off && !download.href);
      if (!dlOk) throw Error('download button ' + JSON.stringify(download));
      const lessons = lessonToasts(), ep3 = new Set(Q.defs.flowers.steps.map((x) => x.id));
      const stray = toasts.filter((x) => lessons.includes(x.text) && (x.talk || ep3.has(x.step)));
      if (stray.length) throw Error('lesson toasts during the story ' + JSON.stringify(stray));
      notes.push({ toasts: toasts.length, lessonToasts: toasts.filter((x) => lessons.includes(x.text)).map((x) => x.step) });
      notes.push({ creditsRoll: true, download });
      if (
        !Q.isDone('mages') ||
        !Q.isDone('apprentice') ||
        !Q.isDone('flowers') ||
        !G.state.flags.majo_saya_hat ||
        !G.state.flags.majo_brooch ||
        !G.state.flags.majo_finished ||
        !G.state.flags.majo_bouquet ||
        !G.state.flags.majo_crown ||
        !G.state.flags.majo_paper
      )
        throw Error('ending state ' + JSON.stringify(S.debug()));
      const canonical = JSON.stringify(G.state.quests),
        location = get('franTrial');
      T.teleport(location.x, location.z, location.y + 0.01);
      await tick(8);
      await tap('KeyE');
      await tick(8);
      if (!S.spar.memory) throw Error('forest rematch interaction unavailable');
      P.hp = 18;
      let seenHp = 18;
      for (let i = 0; i < 1150 && S.spar.active; i++) {
        await tick();
        seenHp = Math.min(seenHp, P.hp);
      }
      if (
        S.spar.active ||
        !G.state.story.practiceBouts ||
        S.spar.last?.result !== 'yield' ||
        !S.spar.last?.taken ||
        canonical !== JSON.stringify(G.state.quests)
      )
        throw Error('rematch did not restore campaign');
      notes.push({
        isolatedRecollection: {
          scenarios: 'low health against live projectiles',
          initialHp: 18,
          lowestHp: seenHp,
          last: S.spar.last,
          cleared: G.state.story.practiceBouts,
          canonicalQuestsIdentical: true,
        },
      });
      if (impacts || !G.world.trialLakeActive()) throw Error('recollection altered the lake');
      const finale = structuredClone(G.state);
      delete G.state.flags.majo_trial_lake;
      G.world.setTrialLake(false);
      Q.debugSkipTo('apprentice', 'duel');
      delete G.state.flags.majo_brooch;
      delete G.state.flags.majo_named;
      P.hp = 16;
      await tick(10);
      if (!S.spar.active) throw Error('isolated alternate evaluation failed to start');
      for (let i = 0; i < 750 && S.current()?.id === 'duel'; i++) {
        if (S.finale.time > 0.85) {
          await tap('Enter');
        } else await tick();
      }
      if (impacts !== 1 || !G.world.trialLakeActive()) throw Error('skipping finale missed impact');
      if (S.current()?.id !== 'invest' || S.vars().franResult !== 'yield' || !S.spar.last.taken)
        throw Error('yield result ' + JSON.stringify(S.spar.last));
      await talk('invest');
      if (!G.state.flags.majo_brooch || !G.state.flags.majo_named || S.current()?.id !== 'promise')
        throw Error('alternate diploma missing');
      notes.push({
        isolatedCampaignYield: {
          setup: 're-enter saved first-episode duel; initial HP 16',
          last: S.spar.last,
          badge: true,
          next: S.current().id,
        },
      });
      G.state = finale;
      S.save();
    }
    if (errors().length) throw Error('Runtime errors: ' + errors().join('|'));
    const talkLessons = toasts.filter((x) => x.talk && lessonToasts().includes(x.text));
    if (talkLessons.length) throw Error('lesson toasts during dialogue ' + JSON.stringify(talkLessons));
    notes.push({ part, lessonToastSteps: toasts.filter((x) => lessonToasts().includes(x.text)).map((x) => x.step) });
  } catch (e) {
    failed = String(e.stack);
    snap('failure-' + part);
  }
  off();
  G.ui.toast = toast0;
  return {
    failure: failed,
    log,
    pictures,
    notes,
    errors: errors(),
    state: G.mode,
    flags: G.state.flags,
    quests: G.state.quests,
  };
};
