import * as THREE from 'three';
import { G } from '../core/game.js';
import { createActor, makeActorShadowBlob } from '../actors/rig.js';
import { journeyWand } from '../actors/journey-props.js';
import { createBroom } from '../player/broom.js';
import { setJourneyAccessories } from '../actors/journey-accessories.js';
import { CAST_ASSETS as assets, CAST_TINT, CAST_FLYERS, CAST_HAIR, CAST_SET } from '../data/journey-cast.js';   // also read by core/assets.js (load order)
import { paintActor } from '../gameplay/errands-npc.js';
const vector = new THREE.Vector3();
export function createCast(story) {
  const list = Object.entries(assets).map(([id, asset]) => ({
    id,
    asset,
    pos: new THREE.Vector3(),
    anchor: null,
    actor: null,
    broom: null,
    shadow: null,
    loading: false,
    pose: null,
    posed: null,
    lift: 0,
  }));
  const byId = Object.fromEntries(list.map((n) => [n.id, n]));
  function homes(step) {
    const active = G.quests?.trackedId();
    const city = !!G.quests?.isDone?.('apprentice');
    const enrolled = ['invitation', 'storm', 'honest', 'practice', 'duel', 'invest'].includes(step);
    const ep3 = active === 'flowers', ep3Done = !!G.quests?.isDone?.('flowers');
    return {
      mother: step === 'promise' ? 'farewell' : 'home',
      father: step === 'promise' ? 'farewell' : 'home',
      exam: 'townWitch',
      fran: story.spar?.memory
        ? 'franTrial'
        : step === 'promise'
          ? 'franTrial'
          : active === 'apprentice' && enrolled
            ? step === 'invitation'
              ? 'franLesson'
              : 'franTrial'
            : 'franDoor',
      innkeeper: 'shop',
      // after episode two she stays in her city, by the gate (episode three included)
      saya: active === 'apprentice' ? null : active === 'mages' ? SAYA[step] || null : 'gate',
      // the people of the City of Magic in episode two (they stay in town afterwards)
      gateGuard: city ? 'gateGuard' : null,
      jeweller: city ? 'jeweller' : null,
      clerk: city ? 'grandInn' : null,
      oldWitch: city ? 'oldWitch' : null,
      resident1: city ? 'resident1' : null,
      resident2: city ? 'resident2' : null,
      resident3: city ? 'resident3' : null,
      roofFlyer: active === 'mages' && step === 'roofs' ? 'market' : null,
      // episode three (story/flowers-beats.js): the girl sits in the flower sea all through it; the guards at 塔冠之国's
      // north gate (the young one walks off mid-scene and is gone the next day); the young one again beside her in the
      // grey field; the walker in the rain; half a year on, a bookstall (it stays, like the senior guard)
      flowerGirl: ep3 ? 'flowerGirl' : null,
      youngGuard: ep3 && (step === 'crown' || (step === 'stopped' && !story.flowers?.guardLeft)) ? 'youngGuard' : null,
      seniorGuard: (ep3 && CROWN_STEPS.includes(step)) || ep3Done ? 'seniorGuard' : null,
      brother: ep3 && GREY_STEPS.includes(step) ? 'brother' : null,
      walker: ep3 && step === 'rain' ? 'walker' : null,
      bookseller: (ep3 && step === 'paper') || ep3Done ? 'bookstall' : null,
    };
  }
  const CROWN_STEPS = ['crown', 'stopped', 'contraband', 'tour', 'inn', 'dawnGate'];
  const GREY_STEPS = ['grey', 'field', 'rain', 'paper'];
  // whole-episode poses of the episode-three cast (the girl and her brother sit in the flowers; the walker carries)
  const POSE_ALL = { flowerGirl: 'sit_ground', brother: 'sit_ground', walker: 'carry' };
  // Saya through episode two (step -> anchor); the sitting / hugging-knees poses per step
  const SAYA = {
    collision: 'roof', repair: 'roof', heal: 'roof',
    inquire: 'innDesk', jeweller: 'innDesk', grandInn: 'innDesk', roofWindow: 'innDesk', lodge: 'innDesk',
    search: 'roof', searchEnd: 'roof', room: 'innRoom',
    teach: 'practice', course: 'practice', stopStart: 'practice', letGo: 'practice', praise: 'practice', bottle: 'practice', wrists: 'practice',
    residents: 'innDesk', clue: 'innDesk',
    return: 'innRoom', hat: 'innRoom', lastNight: 'innRoom', depart: 'gate',
  };
  const POSES = {
    saya: { room: 'sit', return: 'sit', hat: 'sit', lastNight: 'sit', teach: 'sit_ground' },
    oldWitch: {},
  };
  // a hair colour set outright (a tint only multiplies: the old witch's grey cannot come from red); runs after paintActor,
  // whose copies of the hair materials are this actor's own
  const _hc = new THREE.Color();
  function hair(rig, hex, re = /Hair/) {
    _hc.set(hex);
    rig.model?.traverse((m) => {
      if (!m.isMesh) return;
      for (const x of Array.isArray(m.material) ? m.material : [m.material]) {
        if (!x?.cel?.multi || !x.celU?.uSlC || x.userData.shared !== false) continue;
        x.cel.slots.forEach((s, i) => {
          if (!re.test(s.name)) return;
          const u = x.celU.uSlC.value[i];
          u.x = _hc.r;
          u.y = _hc.g;
          u.z = _hc.b;
        });
      }
    });
  }
  function locate(n, anchor) {
    n.anchor = anchor;
    n.air = false;
    n.walking = false;
    if (!anchor) return;
    standPoint(n.id, anchor, n.pos);
  }
  // Where an NPC stands at an anchor. A point moved aside from the anchor is set down on the surface under it (a step
  // of the roof, a slope of the land) instead of keeping the anchor's height.
  function standPoint(id, anchor, out = new THREE.Vector3()) {
    out.copy(story.anchor(anchor));
    const x = out.x,
      y = out.y,
      z = out.z;
    if (id === 'father') {
      out.x += anchor === 'home' ? 2.3 : 1.75;
      out.z -= 0.65;
    }
    if (id === 'mother' && anchor === 'home') {
      out.x -= 2.5;
      out.z += 0.9;
    }
    if (id === 'saya' && anchor === 'innDesk') out.x += 1;
    // on the edge of the bed in Elaina's room (journey-rooms.js sayaInn: the east bed, its top ~0.8 m)
    if (id === 'saya' && anchor === 'innRoom' && byId.saya.pose === 'sit') {
      out.x = -2115.55;
      out.z = -522.2;
    }
    // on the flat ridge of the accident roof, north of the broken patch, looking down at it (anchor face 0 = south)
    if (id === 'saya' && anchor === 'roof') out.z -= 2.3;
    if (id === 'fran' && anchor === 'franTrial') {
      out.x += 3;
      out.z -= 1;
    }
    if (out.x !== x || out.z !== z) out.y = G.world.groundAt(out.x, out.z, y + 0.75);
    if (id === 'saya' && anchor === 'innRoom' && byId.saya.pose === 'sit') out.y += 0.36;
    return out;
  }
  function spawn(n) {
    if (n.actor || n.loading || !G.assets.info(n.asset)) return;
    if (!G.assets.ready(n.asset)) {
      n.loading = true;
      G.assets.load(n.asset).finally(() => {
        n.loading = false;
      });
      return;
    }
    const rig = createActor(n.asset, { castShadow: true, animLod: true, fidgets: true });
    n.actor = rig;
    rig.group.name = 'journey:' + n.id;
    G.scene.add(rig.group);
    rig.group.position.copy(n.pos);
    rig.play('idle');
    if (n.id === 'fran') {
      n.wand = journeyWand();
      rig.attach(n.wand, 'handR', { pos: [-0.075, -0.025, 0], rot: [Math.PI / 2, 0, -0.25] });
    }
    n.shadow = makeActorShadowBlob(0.39, 0.3);
    G.scene.add(n.shadow);
    if (CAST_FLYERS.includes(n.id)) n.broom = createBroom({}, { tilt: rig.group, rig }).holder;
    if (n.id === 'saya') setJourneyAccessories(rig, { hat: !!G.state.flags.majo_saya_hat });
    if (CAST_TINT[n.id]) n.painted = paintActor(rig, CAST_TINT[n.id]);
    if (CAST_HAIR[n.id] != null) hair(rig, CAST_HAIR[n.id]);
    for (const [re, hex] of CAST_SET[n.id] || []) hair(rig, hex, new RegExp(re));
    if (n.id === 'flowerGirl') setJourneyAccessories(rig, { hat: false });
    n.still = false;
    story.flowers?.dress?.(n, (re, hex) => hair(rig, hex, re));
    n.posed = null;
  }
  function erase(n) {
    if (!n.actor) return;
    n.actor.group.removeFromParent();
    n.actor.dispose();
    n.actor = null;
    n.wand = null;
    n.broom = null;
    n.shadow.removeFromParent();
    n.shadow.geometry.dispose();
    n.shadow.material.dispose();
    n.shadow = null;
    for (const m of n.painted || []) m.dispose?.();
    n.painted = null;
  }
  let lastTag = '';
  function stage(force = false) {
    const step = story.current()?.id || 'free';
    const tag = (G.quests?.trackedId() || 'free') + '/' + step;
    if (force || tag !== lastTag) {
      lastTag = tag;
      const spots = homes(step);
      for (const n of list) {
        n.pose = POSES[n.id]?.[step] || (n.id in POSE_ALL && spots[n.id] ? POSE_ALL[n.id] : null);
        locate(n, spots[n.id]);
      }
    }
  }
  /** A walking member of the cast (episode three's walker): the story moves them, the rig keeps its loop. */
  function walkPose(id, place, yaw) {
    const n = byId[id];
    if (!n?.anchor) return;
    n.pos.copy(place);
    n.yaw = yaw;
    n.walking = true;
  }
  function airPose(id, place, yaw, airborne) {
    const n = byId[id];
    if (!n?.anchor) return;
    n.pos.copy(place);
    n.yaw = yaw;
    n.air = airborne;
  }
  function update(dt) {
    stage();
    const p = G.player.pos;
    for (const n of list) {
      const distance = Math.hypot(n.pos.x - p.x, n.pos.z - p.z);
      if (!n.anchor || distance > 165) {
        erase(n);
        continue;
      }
      if (distance < 140 && !n.actor) spawn(n);
      const rig = n.actor;
      if (!rig) continue;
      const airborne = !!n.air;
      if (n.broom && n.broom.visible !== airborne) {
        n.broom.visible = airborne;
        rig.travellerSeat = airborne ? n.broom : null;
        rig.play(airborne ? 'sit_broom' : n.pose || 'idle');
        n.posed = airborne ? 'sit_broom' : n.pose || 'idle';
      }
      if (!airborne && n.posed !== (n.pose || 'idle') && !G.dialogue?.active) {
        n.posed = n.pose || 'idle';
        rig.play(n.posed);
      }
      const dx = p.x - n.pos.x,
        dz = p.z - n.pos.z;
      // on the bed's edge she faces the room; to kneel or bow she gets down onto the floor in front of the bed, facing the heroine
      const seated = n.pose === 'sit' && n.anchor === 'innRoom',
        offBed = seated && (rig.current === 'kneel' || rig.current === 'bow');
      rig.group.position.copy(n.pos);
      if (offBed) {
        rig.group.position.x -= 0.72; // the floor in front of the bed (she sits facing -x)
        rig.group.position.y -= 0.36;
      }
      const yaw = airborne || n.walking
        ? n.yaw
        : n.still
          ? G.world.ANCHORS[n.anchor]?.face || 0
        : seated && !offBed
          ? -Math.PI / 2
          : distance < 7
          ? Math.atan2(dx, dz)
          : G.world.ANCHORS[n.anchor]?.face || 0;
      rig.group.rotation.y +=
        Math.atan2(Math.sin(yaw - rig.group.rotation.y), Math.cos(yaw - rig.group.rotation.y)) *
        Math.min(1, dt * 8);
      rig.lookAt?.(!airborne && !n.still && distance < 7 ? vector.copy(p).addScaledVector(G.scene.up, 1.45) : null);
      n.shadow.visible = !airborne;
      n.shadow.position.copy(n.pos);
      n.shadow.position.y += 0.018;
      rig.update(dt);
    }
  }
  // roadside travellers (gameplay/errands.js) speak through the same dialogue: unknown ids are asked there
  const extra = (id) => (byId[id] ? null : G.errands?.npc?.(id) || null);
  return {
    list,
    stage,
    update,
    airPose,
    walkPose,
    standPoint,
    get: (id) => byId[id],
    actor: (id) => byId[id]?.actor ?? extra(id)?.actor ?? null,
    isPresent: (id) => !!(byId[id]?.actor ?? extra(id)?.actor),
    posOf: (id, out) => (byId[id] ? (byId[id].anchor ? out.copy(byId[id].pos) : null) : extra(id)?.posOf(out) ?? null),
    nameOf: (id) => (byId[id] ? undefined : G.errands?.nameOf?.(id)),
    beginTalk() {},
    /** after a scene the people in it go back to the step's pose (a kneel in a dialogue does not stick) */
    endTalk() {
      for (const n of list) n.posed = null;
    },
    /** Dialogue hook 'pose:who=pose' (story/mages-beats.js): a full-body loop for the rest of the scene. */
    setPose(id, pose) {
      const n = byId[id];
      if (!n?.actor) return;
      n.actor.play(pose || n.pose || 'idle', { restart: true });
      n.posed = pose || n.pose || 'idle';
    },
    gesture(id, name) {
      (byId[id]?.actor ?? extra(id)?.actor)?.play(name, { restart: true });
    },
    speaking(id, on, text) {
      const a = byId[id]?.actor ?? extra(id)?.actor;
      if (a) {
        if (on) a.say(text);
        else a.speaking = false;
      }
    },
    /** Drop a member's model now; the next update builds it again (dressed for the current step: story/flowers-beats.js). */
    respawn(id) {
      if (byId[id]) erase(byId[id]);
    },
    /** The hat scene puts the spare hat on Saya mid-scene (the flag itself comes with the step's grant). */
    sayaHat() {
      if (byId.saya.actor) setJourneyAccessories(byId.saya.actor, { hat: true });
    },
    accessories() {
      const flags = G.state?.flags || {};
      if (G.player?.rig) setJourneyAccessories(G.player.rig, { brooch: !!flags.majo_brooch });
      if (byId.saya.actor) setJourneyAccessories(byId.saya.actor, { hat: !!flags.majo_saya_hat });
    },
  };
}
