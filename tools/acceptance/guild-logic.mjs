// Deterministic encounter logic and terrain placement; use guild-play.js for browser/rig coverage.
import assert from 'node:assert/strict';
import { G } from '../../src/core/game.js';
import { installAntiquarians } from '../../src/combat/antiquarians.js';
import { updateTimers } from '../../src/combat/attacks.js';
import { createEncounters, spotOk } from '../../src/combat/encounters.js';
import { withLocalMods } from '../../src/mods/systems.js';
import { world } from '../../src/world/ground.js';
import { CAMPS } from '../../src/data/camps.js';
import metadata from '../../assets/manifest.json' with { type: 'json' };
const V=G.THREE.Vector3;
const C={enemies:[],forceArmed:true,campsEnabled:true,MAX_ACTIVE:24,after(){},};
Object.assign(G,{combat:C,mode:'play',settings:{},state:{playTime:1},world:{groundAt:()=>0,isWater:()=>false},
 player:{pos:new V(),hp:100,outfit:'apprentice',takeDamage(hp){this.hp-=hp;return hp;}}});
const defs={}; installAntiquarians(defs);
let revealed=0, resolved=[];
G.events.on('encounter:revealed',()=>revealed++);
G.events.on('encounter:trapResolved',e=>resolved.push(e.hit));
function actor(){
  const p=new G.THREE.Group();
  return {p,attach(o){p.add(o);},move(){},play(){}};
}
function enemy(type,x,y,z,camp=null,a=actor()){
  const e={type,def:defs[type],camp,actor:a,dead:false,data:{},pos:new V(x,y,z), move:new V(),speedMul:1,slow:1,
    playState(){},face(){},centerOut(o){return o.copy(this.pos);},hp:100};
  e.def.onSpawn(e);return e;
}
const a=enemy('antiquarian',0,0,0); C.enemies.push(a);
const t=(e,dt=0.1)=>e.def.think(e,dt);
G.player.pos.set(4,0,0); t(a); assert.equal(a.data.revealed,false);
G.events.emit('spell:cast',{caster:G.player,pos:new V(22,0,0),team:'player'});assert.equal(a.data.revealed,false);
G.events.emit('spell:cast',{caster:G.player,pos:new V(4,0,0),team:'player'});assert(a.data.revealed&&a.aggro);assert.equal(revealed,1);
assert(a.actor._antiquarianParts.every(x=>x.visible));
const b=enemy('antiquarian',0,0,0,null,a.actor);assert(b.actor._antiquarianParts.every(x=>!x.visible));
C.enemies=[b];G.player.outfit='elaina';G.player.pos.set(4,5,0); t(b);assert(!b.data.revealed);
G.player.pos.set(4,0,0);t(b);assert(b.data.revealed&&b.aggro);
b.data.cooldown=0;t(b);G.player.pos.z=4;updateTimers(1);assert.deepEqual(resolved,[0]);
G.player.pos.z=0;b.data.cooldown=0;t(b);updateTimers(1);assert.equal(resolved[1],10);
b.data.cooldown=0;t(b);G.combat.calm=true;t(b);updateTimers(1);assert.equal(resolved.length,2);
G.combat.calm=false;G.player.pos.set(100,0,0);t(b);assert(!b.aggro);
for (const d of Object.values(defs)) assert(metadata[d.asset],d.asset);
assert.equal(withLocalMods([]).length,0);
const sizes={};
for(const q of ['med','mobile']){
 C.enemies=[];C.spawn=(type,pos,{camp})=>{if(!defs[type])return null;const e=enemy(type,pos.x,0,pos.z,camp);C.enemies.push(e);return e;};
 C.despawn=e=>{e.dead=true;C.enemies=C.enemies.filter(x=>x!==e);};
 G.quality={name:q,mobile:q==='mobile'};
 const E=createEncounters(C);C.encounters=E;
 sizes[q]=[];
 for (const c of E.camps.filter(c=>c.id.startsWith('antique_'))) {
  G.player.pos.set(c.x,0,c.z);
  E.update(0.55);
  assert(c.spawned);
  assert.equal(c.alive.size,(q==='med'?c.kinds:c.mobileKinds).reduce((s,[,n])=>s+n,0));
  sizes[q].push(c.alive.size);
 }
}
G.world = world;
const guild = CAMPS.filter(c => c.id.startsWith('antique_'));
assert.equal(guild.length, 4);
for (const c of guild) {
  assert(spotOk(c.x, c.z), c.id + ': invalid camp center');
  for (let a = 0; a < 48; a++) for (let r = 3; r <= c.r; r += 0.5) {
    const yaw = a * Math.PI / 24;
    assert(spotOk(c.x + r * Math.cos(yaw), c.z + r * Math.sin(yaw)), c.id + ': invalid camp spawn');
  }
}
assert.deepEqual(G.errors,[]);
console.log({revealed,resolved,sizes,errors:G.errors.length});
