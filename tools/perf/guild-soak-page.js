/* Standalone page scenario. Requires the full game, normal rAF and the GPU probe.
 * No virtual clock, no manual frame stepping, no forced GC/trim/sweep, no save.
 */
(() => {
  'use strict';
  if (window.__guildSoak) return;
  const bootId = `${Date.now()}-${Math.random()}`;
  const route = [
    {id:'brook_mage',x:700,z:-40,slots:1,control:true},
    {id:'antique_stall',x:620,z:-150,slots:1},
    {id:'antique_den',x:-180,z:-260,slots:1},
    {id:'antique_grove',x:1180,z:60,slots:1},
    {id:'antique_quarry',x:-620,z:-520,slots:2},
  ];
  const away = [950,340], sleep = ms => new Promise(r=>setTimeout(r,ms));
  const check = (v,why) => {if(!v)throw Error(why);};
  const S={status:'waiting',bootId,phase:'boot',phaseSeq:0,round:0,site:null,visit:null,checkpoints:[],visits:[],samples:[],error:null};
  // Browser frame clock from rAF timestamps, kept apart from the game clock. The game loop clamps each step to
  // 50 ms (src/core/boot.js), so on a slow renderer engine time runs slower than wall time; this shows by how much.
  const FB=[20,40,60,100,250,500,1000,2000,4000,8000,16000,32000];
  const F={n:0,sumMs:0,maxMs:0,hist:Array(FB.length+1).fill(0),ring:new Float64Array(240),slow:[],last:0,t0:performance.now()};
  function frameTick(now){
    if(F.last){
      const d=now-F.last;F.ring[F.n%F.ring.length]=d;F.n++;F.sumMs+=d;if(d>F.maxMs)F.maxMs=d;
      let i=0;while(i<FB.length&&d>FB[i])i++;F.hist[i]++;
      if(d>=1000&&F.slow.length<400)F.slow.push({ms:Math.round(d),atS:Math.round((now-F.t0)/100)/10,phase:S.phase,round:S.round,site:S.site,visit:S.visit,gameFrame:window.__game?.time?.frame??null});
    }
    F.last=now;requestAnimationFrame(frameTick);
  }
  requestAnimationFrame(frameTick);
  function frames(){
    const k=Math.min(F.n,F.ring.length), r=Array.from(F.ring.subarray(0,k)).sort((a,b)=>a-b), at=q=>k?Math.round(r[Math.min(k-1,Math.floor(k*q))]):null;
    return {n:F.n,sumMs:Math.round(F.sumMs),maxMs:Math.round(F.maxMs),recentN:k,recentP50Ms:at(0.5),recentP95Ms:at(0.95),recentMaxMs:k?Math.round(r[k-1]):null,
      gameFrame:window.__game?.time?.frame??null,cpuMs:window.__game?.debug?.cpuMs??null};
  }
  // Watchdog knobs (start() options). wallScale multiplies every wall-clock limit below; stallS fails the run when the
  // game draws no frame at all for that long (a hung renderer), however slow the frames before it were.
  let wallScale=1, stallMs=30000;
  let P,G,C,T,gl, opts, startWall=0, startEngine=0, phaseDraws=0, lastPhase=null, lastPhaseMeta=null, sampleTimer, unhooks=[], enemyDisposePatched=false;
  const actorMeta=new WeakMap(), costumeMeshes=new WeakSet();
  const pool={seen:0,reused:0,pooled:0,peakPooled:0,returned:0,disposed:0,drained:0,drainAges:[],keys:{}, unclassified:0};
  const events={reveals:0,traps:0,aggro:0,casts:0,costumeDraws:0,respawns:0};
  const plain = o => JSON.parse(JSON.stringify(o));
  const live = c => [...(c?.alive||[])].filter(e=>!e.dead);
  const gameTime=()=>G?.time?.real??0;
  const glStats=()=>window.__guildSoakGPU?.snapshot(gl||window.__game?.renderer?.getContext?.())||null;
  function sample(){
    const g=window.__game, r=g?.renderer, info=r?.info, time=g?.time, combat=g?.combat;
    return {bootId,status:S.status,phase:S.phase,phaseSeq:S.phaseSeq,round:S.round,site:S.site,visit:S.visit,
      wallS:startWall?(performance.now()-startWall)/1000:null,engineS:startWall?gameTime()-startEngine:null,
      frame:time?.frame??null,mode:g?.mode??null,visible:document.visibilityState,quality:g?.quality?.mobile??null,
      viewport:[innerWidth,innerHeight,devicePixelRatio],position:g?.player?.pos?[g.player.pos.x,g.player.pos.z]:null,
      mem:g?.mem?.stats?.()??null,residency:g?.residency?.stats?.()??null,assets:g?.assets?.held?.()??null,
      decodedAudioBytes:g?.audio?.decodedBytes?.()??null,audioContext:g?.audio?.debug?.()?.ctxState??null,
      renderer:info?{geometries:info.memory.geometries,textures:info.memory.textures,programs:info.programs?.length??null,calls:info.render.calls,triangles:info.render.triangles}:null,
      combat:combat?.stats?.()??null, pool:plain(pool),events:{...events},gpu:glStats(),
      jsHeapBytes:performance.memory?.usedJSHeapSize??null,contextLost:!!g?.contextLost,
      bootReady:window.__mvReady??null,saveDisabled:g?.save?.disabled??null,frames:frames()};
  }
  function ensure(){
    check(G.mode==='play'&&!G.paused&&!P.dead,'game left active play');
    check(!G.contextLost&&!gl.isContextLost(),'WebGL context lost');
    check(document.visibilityState==='visible','page hidden; invalid soak');
    check(G.save.disabled,'save unexpectedly enabled');
    check(G.renderFrame===S.renderFrameRef,'renderFrame replaced');
    const errs=G.debug.errors();check(errs.length===0,`engine errors: ${errs.join('; ')}`);
  }
  async function until(fn,why,wallLimit=90000){
    const t0=performance.now(), limit=wallLimit*wallScale, e0=gameTime(), f0=G.time.frame;
    let seen=f0, seenAt=t0;
    while(!fn()){
      ensure();
      const now=performance.now(), f=G.time.frame;
      if(f!==seen){seen=f;seenAt=now;}
      const detail=()=>`after ${((now-t0)/1000).toFixed(1)} s wall: engine +${(gameTime()-e0).toFixed(2)} s, ${f-f0} game frames; recent frame p50 ${frames().recentP50Ms} ms, max ${frames().recentMaxMs} ms`;
      check(now-seenAt<stallMs,`renderer stalled: no game frame for ${(stallMs/1000).toFixed(0)} s while waiting: ${why}; ${detail()}`);
      check(now-t0<limit,`${why}; wall limit ${(limit/1000).toFixed(0)} s reached ${detail()}`);
      await sleep(100);
    }
    ensure();
  }
  async function engineWait(sec){
    if(sec<=0)return;
    const target=gameTime()+sec;
    await until(()=>gameTime()>=target,`engine time did not advance ${sec} s`,Math.max(30000,sec*20000+30000));
  }
  function checkpoint(label){const s=sample();S.checkpoints.push({label,...s});return s;}
  function phase(name){
    if(lastPhase!==null){const draws=glStats().draws-phaseDraws;check(draws>0,`no WebGL draws during ${lastPhase}`);checkpoint('end:'+lastPhase);Object.assign(S.checkpoints.at(-1),lastPhaseMeta);}
    S.phase=name;S.phaseSeq++;lastPhase=name;lastPhaseMeta={round:S.round,site:S.site,visit:S.visit};phaseDraws=glStats().draws;checkpoint('start:'+name);
  }
  const keyStats = key => pool.keys[key]??(pool.keys[key]={seen:0,reused:0,pooled:0,returned:0,disposed:0,drained:0});
  function reuseActor(e){
    const m=e?.actor&&actorMeta.get(e.actor);
    if(m?.state==='pooled'){
      m.state='live';m.reusedEnemyId=e.id;pool.pooled--;pool.reused++;keyStats(m.key).pooled--;keyStats(m.key).reused++;
    }
  }
  function observe(e){
    const a=e.actor;if(!a||a.placeholder)return false;
    // Observe the actual Enemy.dispose path, including deaths and streaming despawn.
    if(!enemyDisposePatched){
      const proto=Object.getPrototypeOf(e), orig=proto.dispose;
      proto.dispose=function(...args){
        const actor=this.actor,m=actor&&actorMeta.get(actor),ret=Reflect.apply(orig,this,args);
        if(m&&m.state==='live'){
          if(this.actor===null&&typeof actor._pooledAt==='number'&&!actor.group.parent){
            m.state='pooled';m.pooledAt=actor._pooledAt;pool.returned++;pool.pooled++;pool.peakPooled=Math.max(pool.peakPooled,pool.pooled);
            const k=keyStats(m.key);k.returned++;k.pooled++;if(k.pooled>4)pool.unclassified++;
          }else pool.unclassified++;
        }
        return ret;
      };
      enemyDisposePatched=true;unhooks.push(()=>{proto.dispose=orig;});
    }
    reuseActor(e);
    let m=actorMeta.get(a);
    if(m){check(m.state!=='disposed','disposed actor reused');return m.reusedEnemyId===e.id;}
    m={key:e._actorKey||e.def.asset||e.type,state:'live',pooledAt:null};actorMeta.set(a,m);pool.seen++;keyStats(m.key).seen++;
    const orig=a.dispose;
    a.dispose=function(...args){
      const ret=Reflect.apply(orig,this,args);
      if(m.state!=='disposed'){
        pool.disposed++;keyStats(m.key).disposed++;
        if(m.state==='pooled'){
          pool.pooled--;keyStats(m.key).pooled--;pool.drained++;keyStats(m.key).drained++;
          pool.drainAges.push(gameTime()-m.pooledAt);
        }
        m.state='disposed';
      }
      return ret;
    };
    return false;
  }
  function installObservers(){
    // Reuse of a tracked ordinary actor by any other camp must update its state too.
    const oldSpawn=C.spawn;
    C.spawn=function(...args){const e=Reflect.apply(oldSpawn,this,args);reuseActor(e);return e;};
    unhooks.push(()=>{C.spawn=oldSpawn;});
    const oldDraw=G.renderer.renderBufferDirect;
    G.renderer.renderBufferDirect=function(camera,scene,geometry,material,object,group){
      const ret=Reflect.apply(oldDraw,this,arguments);if(costumeMeshes.has(object))events.costumeDraws++;return ret;
    };
    unhooks.push(()=>{G.renderer.renderBufferDirect=oldDraw;});
    for(const [name,fn] of [
      ['encounter:revealed',e=>{if(e.faction==='antiquarian')events.reveals++;}],
      ['encounter:trapResolved',e=>{if(e.faction==='antiquarian')events.traps++;}],
      ['enemy:aggro',()=>events.aggro++],['player:respawn',()=>events.respawns++],
    ])unhooks.push(G.events.on(name,fn));
  }
  function castAway(e){
    const dx=e?P.pos.x-e.pos.x:0,dz=e?P.pos.z-e.pos.z:1;
    const dir=new G.THREE.Vector3(dx,0,dz||0.001).normalize();
    const ok=G.spells.cast('wind','small',{caster:P,dir});check(ok,'wind cast failed');events.casts++;
  }
  function near(e,site){
    if(e){const {x,y,z}=e.pos;T.teleport(x-3.8,z);T.viewCam(x+2.4,y+1.65,z+2.6,x,y+1,z);}
    else{T.teleport(site.x-3.8,site.z);const {x,y,z}=P.pos;T.viewCam(x+6.2,y+1.65,z+2.6,x+3.8,y+1,z);}
  }
  async function visitSite(site,c,visit){
    S.visit=visit;phase('enter');T.cam();T.teleport(site.x,site.z);
    // Equal minimum dwell at the waypoint; actual asset readiness may take longer in one revision.
    await engineWait(3);
    let reuse=0;
    if(c){
      await until(()=>c.spawned&&live(c).length>0,'camp did not stream: '+site.id);
      const wanted=site.control?c.kinds.reduce((n,k)=>n+k[1],0):site.slots;
      await until(()=>live(c).length===wanted&&live(c).every(e=>!e.actor?.placeholder),'wrong camp size or lazy rig not ready: '+site.id);
      const group=live(c);check(group.some(e=>e.actor&&!e.actor.placeholder),'no real humanoid: '+site.id);
      for(const e of group){if(observe(e))reuse++;if(!site.control){
        check(e.def.faction==='antiquarian'&&!e.data.revealed&&!e.aggro,'fresh disguise hostile: '+site.id);
        check(!e.actor._antiquarianParts?.some(p=>p.visible),'pooled costume leaked: '+site.id);
      }}
    }
    const b={...events};phase('combat');
    // Reveal each real guild actor with a production spell; baseline executes the same number of casts.
    for(let i=0;i<site.slots;i++){
      const group=live(c), e=site.control?group.find(x=>x.actor):group[i];
      near(e,site);await engineWait(0.5);castAway(e);
      if(e&&!site.control){
        await until(()=>e.data.revealed&&e.actor._antiquarianParts?.length&&e.actor._antiquarianParts.every(p=>p.visible&&p.parent),'costume reveal failed: '+site.id);
        for(const p of e.actor._antiquarianParts)p.traverse(x=>{if(x.isMesh)costumeMeshes.add(x);});
        const before=events.costumeDraws;
        await until(()=>events.costumeDraws>before,'revealed costume never submitted to renderer: '+site.id,30000);
      }else if(e&&site.control){await until(()=>live(c).some(x=>x.aggro),'control combat never aggroed');}
      await engineWait(1);
    }
    const target=live(c).find(x=>x.actor)||null;near(target,site);
    const start=gameTime();let next=0;
    while(gameTime()-start<opts.fight){
      if(gameTime()-start>=next){castAway(live(c).find(x=>x.actor)||null);next+=3;}
      await engineWait(Math.min(0.5,Math.max(0.01,opts.fight-(gameTime()-start))));
    }
    if(c&&!site.control){
      check(events.reveals-b.reveals>=site.slots,'guild reveal count too low: '+site.id);
      check(events.traps>b.traps,'no real trap resolved: '+site.id);
      check(events.costumeDraws>b.costumeDraws,'no rendered costume: '+site.id);
      check(live(c).length===site.slots,'guild unexpectedly killed during streaming workload: '+site.id);
    }
    if(c&&site.control)check(live(c).some(e=>e.actor),'control humanoid disappeared');
    S.visits.push({round:S.round,site:site.id,visit,exists:!!c,reused:reuse,casts:events.casts-b.casts,reveals:events.reveals-b.reveals,
      traps:events.traps-b.traps,costumeDraws:events.costumeDraws-b.costumeDraws,alive:live(c).length});
    phase('leave');T.cam();T.teleport(...away);
    await engineWait(2);
    if(c)await until(()=>!c.spawned&&c.alive.size===0,'camp did not stream out: '+site.id);
    phase('away');await engineWait(opts.away);
  }
  async function run(o){
    check(S.status==='waiting','one run per page');S.status='running';opts=o;
    try{
      G=window.__game;T=window.__T;C=G.combat;P=G.player;gl=G.renderer.getContext();
      check(window.__mvReady===true&&G.quality.mobile,'full mobile game not ready');
      check(G.mem?.stats&&G.residency?.stats&&G.assets?.held,'missing memory budget or residency API');
      check(window.__guildSoakGPU&&glStats(),'GPU probe missing');
      check(P.outfit==='apprentice','need everyday outfit');
      check(G.params.god&&G.params.foes==='1'&&!G.params.mute,'use documented test flags (sound on)');
      check(o.variant==='main'||o.variant==='base','variant must be main or base');
      check(o.rounds>=1&&o.fight>=8&&o.away>=1&&o.drain>=1&&o.stable>=1,'invalid soak durations');
      if(o.wallScale!==undefined){check(Number.isFinite(o.wallScale)&&o.wallScale>=1,'invalid wallScale');wallScale=o.wallScale;}
      if(o.stallS!==undefined){check(Number.isFinite(o.stallS)&&o.stallS>0,'invalid stallS');stallMs=o.stallS*1000;}
      const map=new Map(C.encounters.camps.map(c=>[c.id,c]));
      check(map.has('brook_mage'),'missing common control camp');
      check(C.encounters.camps.filter(c=>c.id.startsWith('antique_')).length===(o.variant==='main'?4:0),'wrong revision / guild camp count');
      for(const site of route){const c=map.get(site.id);if(c)check(c.x===site.x&&c.z===site.z,'route coordinates changed');}
      Object.defineProperty(S,'renderFrameRef',{value:G.renderFrame,enumerable:false});
      installObservers();startWall=performance.now();startEngine=gameTime();ensure();
      if(o.pageSamples)sampleTimer=setInterval(()=>{try{S.samples.push(sample());}catch(e){S.error=String(e);}},2000);
      phase('warm');T.cam();T.teleport(...away);await engineWait(8);
      for(let round=1;round<=o.rounds;round++){
        S.round=round;
        for(const site of route){
          S.site=site.id;const c=map.get(site.id);
          await visitSite(site,c,'first');await visitSite(site,c,'return');
          if(c&&!site.control)check(S.visits.at(-1).reused>0,'no actor reused on short guild return: '+site.id);
        }
      }
      S.site=null;S.visit=null;phase('drain');T.cam();T.teleport(...away);
      await engineWait(o.drain);
      for(const site of route){const c=map.get(site.id);if(c)check(!c.spawned,'target camp still spawned after leaving: '+site.id);}
      if(o.drain>=130){check(pool.pooled===0,'observed humanoid pool did not drain');check(pool.drained>0,'no observed idle pool disposal');}
      phase('stable');
      const end=performance.now()+o.stable*1000;
      await until(()=>performance.now()>=end,'stable interval timed out',o.stable*1000+30000);
      ensure();check(events.respawns===0,'player respawned');check(pool.unclassified===0,'pool transitions unclassified');
      check(!S.error,'sample error: '+S.error);check(glStats().probeErrors===0,'GPU instrumentation exception');
      if(o.variant==='base')check(events.reveals===0&&events.traps===0,'baseline has guild events');
      phase('done');S.status='passed';checkpoint('final');
    }catch(e){S.status='failed';S.error=e?.stack||String(e);try{checkpoint('failure');}catch{}}
    finally{clearInterval(sampleTimer);T?.cam();for(const off of unhooks.reverse())try{off();}catch{};}
    return S.status;
  }
  const api=window.__guildSoak={sample,start(o){void run(o);return true;},report(){return {status:S.status,error:S.error,bootId,options:opts,frames:{...frames(),boundsMs:FB,histogram:[...F.hist],slow:[...F.slow]},checkpoints:S.checkpoints,visits:S.visits,pageSamples:S.samples,pool:plain(pool),events:{...events},meta:{userAgent:navigator.userAgent,visibility:document.visibilityState,renderer:gl?.getParameter(gl.RENDERER)??null,gameVersion:G?.version??null}};}};
  // Optional local iPhone harness: only on an explicitly enabled test URL.
  const q=new URLSearchParams(location.search);
  if(q.has('guildSoak')){
    const key='guild-soak-test:'+ (q.get('guildRun')||'default');
    let prior=null;try{prior=sessionStorage.getItem(key);sessionStorage.setItem(key,bootId);}catch{}
    if(prior){S.status='failed';S.error='test document reloaded (previous boot '+prior+'); start a new guildRun ID';}
    const timer=setInterval(()=>{if(prior){clearInterval(timer);return;}if(window.__mvReady==='failed'){clearInterval(timer);S.status='failed';S.error='boot failed';}else if(window.__mvReady===true){clearInterval(timer);api.start({variant:q.get('guildSoak'),rounds:3,fight:12,away:4,drain:135,stable:120,pageSamples:true});}},250);
    const button=document.createElement('button');button.textContent='Export soak report';button.style.cssText='position:fixed;top:3px;right:3px;z-index:2147483647;font:11px sans-serif;opacity:.65';
    button.onclick=()=>{const url=URL.createObjectURL(new Blob([JSON.stringify(api.report(),null,2)],{type:'application/json'}));const a=document.createElement('a');a.href=url;a.download='guild-soak-iphone.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),2000);};
    addEventListener('DOMContentLoaded',()=>document.body.append(button),{once:true});
  }
})();
