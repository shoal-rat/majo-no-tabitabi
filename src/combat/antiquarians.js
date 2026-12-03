// Antiquarian Guild inspired by Mortis77's PR #63. Use the existing village rigs
// so a merchant actually looks ordinary until they put on the guild's colors.
import * as THREE from 'three';
import { G } from '../core/game.js';
import { t } from '../core/i18n.js';
import { TAU } from '../core/util.js';
import { after, hurtPlayer, playerAlive, warnAt } from './attacks.js';
import { dressRogue } from './bodies.js';

const GUILD = 'antiquarian';
const WITCH_RANGE = 10.2, SPELL_RANGE = 14, LEASH = 18, HEIGHT = 2.8;
const WINDUP = 0.7, RADIUS = 1.65, GOLD = 0xe7bd66;
const _v = new THREE.Vector3();
const costumes = {
  antiquarian:       { cloak: 0x605775, scarf: 0xe5dac9, hat: null, wand: false },
  antiquarian_guard: { cloak: 0x473d63, scarf: 0xcbbed7, hat: null, wand: false },
  antiquarian_lead:  { cloak: 0x67507e, scarf: 0xf0e3c9, hat: 0x4e3e68, band: 0xb99558, wand: false },
};

function setVisible(e, revealed) {
  const a = e.actor;
  if (!a || a.placeholder) return;
  if (revealed && !a._antiquarianParts) a._antiquarianParts = dressRogue(a, costumes[e.type]);
  if (a._antiquarianParts) for (const part of a._antiquarianParts) part.visible = revealed;
}

function expose(e) {
  if (e.data.revealed || e.dead) return;
  e.data.revealed = true;
  e.aggro = true;
  setVisible(e, true);
  e.playState('cast_raise', { layer: 'upper', restart: true });
  G.fx?.burst?.('charge_done', e.centerOut(_v), { color: GOLD, scale: 0.85 });
  G.events.emit('enemy:aggro', { enemy: e });
  G.events.emit('encounter:revealed', { faction: GUILD, enemy: e });
  if (!e.camp?.guildAnnounced) {
    if (e.camp) e.camp.guildAnnounced = true;
    G.ui?.toast?.(t('combat.antiquarian.revealed'), { dur: 2.6 });
  }
}

function walk(e, x, z, speed, dt) {
  const dx = x - e.pos.x, dz = z - e.pos.z, d = Math.hypot(dx, dz);
  if (d > 0.55) {
    const s = speed * e.speedMul * e.slow / d;
    e.move.set(dx * s, 0, dz * s);
    e.face(x, z, dt, 6);
  } else e.move.set(0, 0, 0);
  e.actor?.move?.(Math.hypot(e.move.x, e.move.z));
}

function toss(e, P) {
  const D = e.data;
  D.cooldown = 5.5 + Math.random() * 2.5;
  e.move.set(0, 0, 0);
  const at = P.pos.clone();
  at.y = G.world.groundAt(at.x, at.z, at.y + 0.75);
  const turn = ++D.attackToken;
  e.playState('cast_throw', { layer: 'upper', restart: true });
  warnAt(at, RADIUS, WINDUP, GOLD);
  G.audio?.sfx?.('charge', { pos: e.pos, vol: 0.5 });
  after(WINDUP, () => {
    if (turn !== D.attackToken || e.dead || !e.aggro || !playerAlive() ||
        G.mode !== 'play' || G.combat?.encounters?.calm?.()) return;
    G.fx?.burst?.('dust_ring', at, { color: GOLD, scale: 0.9 });
    G.fx?.ring?.(at, { color: GOLD, radius: RADIUS, dur: 0.45, thickness: 0.08 });
    const p = G.player.pos;
    const hit = Math.abs(p.y - at.y) < 1.1 && Math.hypot(p.x - at.x, p.z - at.z) <= RADIUS
      ? hurtPlayer(e, e.def.tossDamage, { element: 'earth', from: at }) : 0;
    G.events.emit('encounter:trapResolved', { faction: GUILD, enemy: e, pos: at, hit });
  }, e);
}

function think(e, dt) {
  const P = G.player, D = e.data;
  // Also covers actors that finished lazy loading after the reveal.
  setVisible(e, D.revealed);
  if (!playerAlive() || G.mode !== 'play' || G.combat?.calm) {
    if (e.aggro) { e.aggro = false; D.attackToken++; }
    e.move.set(0, 0, 0);
    e.playState('idle');
    return;
  }
  const nearGround = Math.abs(P.pos.y - e.pos.y) < HEIGHT;
  const d = Math.hypot(P.pos.x - e.pos.x, P.pos.z - e.pos.z);
  const inReach = nearGround && Math.hypot(P.pos.x - D.x, P.pos.z - D.z) < LEASH;
  if (!D.revealed && inReach && P.outfit === 'elaina' && d < WITCH_RANGE) expose(e);
  if (!D.revealed || !inReach) {
    if (e.aggro) { e.aggro = false; D.attackToken++; }
    D.wander -= dt;
    if (D.wander <= 0) {
      const yaw = Math.random() * TAU;
      D.tx = D.x + 1.8 * Math.sin(yaw);
      D.tz = D.z + 1.8 * Math.cos(yaw);
      D.wander = 2.5 + Math.random() * 3;
    }
    walk(e, D.tx, D.tz, 1.25, dt);
    return;
  }
  // An already revealed guard resumes if approached again. They never pursue across the journey.
  e.aggro = true;
  D.cooldown -= dt;
  if (D.cooldown <= 0 && d < 8.5) { toss(e, P); return; }
  if (d > 3.3) walk(e, P.pos.x, P.pos.z, e.def.speed, dt);
  else {
    e.move.set(0, 0, 0);
    e.face(P.pos.x, P.pos.z, dt, 7);
    e.playState('idle');
  }
}

export function installAntiquarians(types) {
  const variants = [
    ['antiquarian', 'char_villager_b', 95, 10, 3.25],
    ['antiquarian_guard', 'char_villager_a', 125, 12, 3.45],
    ['antiquarian_lead', 'char_town_a', 175, 15, 3.35],
  ];
  for (const [id, asset, hp, tossDamage, speed] of variants) {
    types[id] = {
      faction: GUILD, disguise: true, humanoid: true, asset, tint: id, hp, tossDamage, speed,
      radius: 0.44, height: 1.66, sight: WITCH_RANGE, material: 'flesh', ranged: true, poise: 30,
      drops: { stardust: [5, 9], heart: 0.35 },
      onSpawn(e) {
        const { x, z } = e.pos;
        Object.assign(e.data, { x, z, tx: x, tz: z, revealed: false, wander: 0, cooldown: 1.5 + Math.random() * 2, attackToken: 0 });
        setVisible(e, false);
      },
      onDamaged(e) { if (e.hp > 0) expose(e); },
      think,
    };
  }
  G.events.on('spell:cast', ({ caster, pos, team }) => {
    if (caster !== G.player || team !== 'player' || !pos || G.mode !== 'play' || G.combat?.encounters?.calm?.()) return;
    for (const e of G.combat.enemies) {
      if (e.def.faction !== GUILD || e.dead || e.data.revealed) continue;
      if (Math.abs(e.pos.y - G.player.pos.y) < HEIGHT && Math.hypot(e.pos.x - pos.x, e.pos.z - pos.z) < SPELL_RANGE) expose(e);
    }
  });
}
