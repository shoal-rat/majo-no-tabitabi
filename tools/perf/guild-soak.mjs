// Full-game mobile soak. Run from a checked-out revision with its own assets/node_modules.
// This imports the revision's existing build/serveGame and tools/cdp.mjs. Never writes the game tree.
//
//   node tools/perf/guild-soak.mjs --variant main|base --expect <full SHA of --root> [--root <checkout>] [--out <dir>]
//        [--smoke] [--pixel-ratio n] [--expect-renderer text] [--wall-scale n] [--stall-s s] [--boot-timeout-s s]
//        [--timeout-ms ms] [--heartbeat-s s]
//
// Output: meta.json, samples.ndjson (one row every ~2 s), report.json (written on pass, fail and SIGINT/SIGTERM),
// failure.png. Compare two runs: guild-soak-compare.mjs; Markdown summary of one: guild-soak-summary.mjs.
// CI: .github/workflows/long-soak.yml (weekly + manual, software Vulkan). Watchdog defaults suit a real GPU.
import fs from 'node:fs/promises';
import { writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath,pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';
import { performance } from 'node:perf_hooks';
const here=path.dirname(fileURLToPath(import.meta.url));
const args=process.argv.slice(2), opt=(key,fallback)=>{const i=args.indexOf('--'+key);return i<0?fallback:args[i+1];};
const ROOT=path.resolve(opt('root',process.cwd()));
const variant=opt('variant'), expected=opt('expect'), out=path.resolve(opt('out',path.join(ROOT,'.tmp','guild-soak',variant||'unknown')));
const smoke=args.includes('--smoke');
if(!['base','main'].includes(variant)||!expected)throw Error('Required: --variant base|main --expect <full commit SHA> [--root <checkout>] [--out <dir>]');
const git=(...a)=>execFileSync('git',['-C',ROOT,...a],{encoding:'utf8'}).trim();
const revision=git('rev-parse','HEAD');if(revision!==expected)throw Error(`Expected ${expected}, found ${revision}`);
const dirty=git('status','--porcelain','--untracked-files=no');if(dirty)throw Error('Tracked checkout is dirty: '+dirty);
// Watchdogs. Defaults suit a GPU. A software renderer (lavapipe, SwiftShader) takes 0.5-6 s a frame and the game clamps
// each step to 50 ms (src/core/boot.js), so engine time runs 10-100x slower than wall time there: pass --wall-scale
// (multiplies every wall-clock limit in the page scenario) and --stall-s (longest gap with no game frame at all) from
// measured frame times, and --boot-timeout-s for boot. All are recorded in meta.json and report.json.
const num=(key,fallback,min)=>{const v=Number(opt(key,fallback));if(!Number.isFinite(v)||v<min)throw Error(`invalid --${key}`);return v;};
// --expect-renderer <text>: fail unless the WebGL renderer string contains it, so a CI run never silently falls back
// to another backend (for example SwiftShader instead of lavapipe) and reports numbers for the wrong one.
const expectRenderer=opt('expect-renderer',null);
const wallScale=num('wall-scale',1,1), stallS=num('stall-s',30,1), bootTimeoutS=num('boot-timeout-s',300,1), beatS=num('heartbeat-s',60,1);
// A page busy in one long software-rendered frame answers CDP late: page commands wait as long as a frame may take.
const cdpMs=Math.max(30000,stallS*1000);
const options={variant,rounds:smoke?1:3,fight:smoke?8:12,away:smoke?1:4,drain:smoke?1:135,stable:smoke?5:120,wallScale,stallS};
const width=956,height=440,dpr=3;
const flags=new URLSearchParams({autostart:'1',nosave:'1',quality:'mobile',dynres:'0',fps:'30',foes:'1',allspells:'1',god:'1',pos:'950,340',outfit:'apprentice'});
// Optional resolution cap for software-rendered runners. Keep view/device emulation and game workload unchanged.
const pixelRatio=opt('pixel-ratio');
if(args.includes('--pixel-ratio')){
  if(!Number.isFinite(Number(pixelRatio))||Number(pixelRatio)<=0||Number(pixelRatio)>dpr)throw Error('invalid --pixel-ratio');
  flags.set('pr',String(Number(pixelRatio)));
}
const timeoutMs=Number(opt('timeout-ms',90*60*1000));if(!Number.isFinite(timeoutMs)||timeoutMs<=0)throw Error('invalid --timeout-ms');
const gpuSource=await fs.readFile(path.join(here,'guild-soak-gpu.js'),'utf8'), scenario=await fs.readFile(path.join(here,'guild-soak-page.js'),'utf8');
const { build,serveGame }=await import(pathToFileURL(path.join(ROOT,'build.mjs')).href);
const { launch }=await import(pathToFileURL(path.join(ROOT,'tools/cdp.mjs')).href);
await fs.mkdir(out,{recursive:true});
// Exclusive file creation prevents accidental overwrite or mixing the old and new samples.
const file=await fs.open(path.join(out,'samples.ndjson'),'wx');
const meta={revision,variant,smoke,options,bootTimeoutS,expectRenderer,width,height,dpr,flags:flags.toString(),started:new Date().toISOString(),node:process.version,platform:process.platform,arch:process.arch,chromeBin:process.env.CHROME_BIN||null,measurement:'CDP mobile emulation (not iPhone)'};
await fs.writeFile(path.join(out,'meta.json'),JSON.stringify(meta,null,2));
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function bounded(p,ms=30000){let alarm;try{return await Promise.race([p,new Promise((_,reject)=>{alarm=setTimeout(()=>reject(Error('CDP command timeout')),ms);})]);}finally{clearTimeout(alarm);}}
let page,server,report=null,failure=null,bootId=null,last=null,rows=0,crashed=false,started=false,exceptions=[];
const wall0=performance.now();
const finalReport=()=>JSON.stringify({meta,status:failure?'failed':'passed',failure,exceptions,rows,elapsedS:(performance.now()-wall0)/1000,last,report},null,2);
// A runner timeout or cancel signals the process: still leave a report (samples.ndjson is already on disk, row by row).
for(const sig of ['SIGINT','SIGTERM'])process.on(sig,()=>{
  failure=failure||`terminated by ${sig} (runner step/job timeout or cancel) in phase ${last?.phase??'boot'} after ${((performance.now()-wall0)/1000).toFixed(0)} s`;
  try{writeFileSync(path.join(out,'report.json'),finalReport());}catch{}
  console.error(failure);process.exit(1);
});
try{
  const b=await build({systems:null});if(!b.ok)throw Error(JSON.stringify(b.errors));
  ({server,url:meta.url}=await serveGame({getBuild:async()=>b}));
  page=await launch({width,height});
  await bounded(page.send('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:dpr,mobile:true,screenOrientation:{type:'landscapePrimary',angle:90}}));
  await bounded(page.send('Emulation.setTouchEmulationEnabled',{enabled:true,maxTouchPoints:5}));
  try{meta.browser=await bounded(page.send('Browser.getVersion'));}catch{}
  page.on('Runtime.exceptionThrown',p=>exceptions.push(p.exceptionDetails?.exception?.description||p.exceptionDetails?.text||'uncaught exception'));
  page.on('Inspector.targetCrashed',()=>{crashed=true;});page.on('Target.targetCrashed',()=>{crashed=true;});
  await bounded(page.send('Page.addScriptToEvaluateOnNewDocument',{source:gpuSource}));
  await bounded(page.send('Page.addScriptToEvaluateOnNewDocument',{source:scenario}));
  await bounded(page.goto(meta.url+'?'+flags));
  const nav=performance.now(), bootDeadline=nav+bootTimeoutS*1000, deadline=nav+timeoutMs;
  let phase=null, beat=null;
  while(performance.now()<deadline){
    if(crashed)throw Error('Chromium renderer crashed');
    const s=await page.evaluate('window.__guildSoak?.sample() || null',{timeout:cdpMs});
    if(s){
      if(bootId&&s.bootId!==bootId)throw Error('unexpected document reload; initial boot '+bootId+', current '+s.bootId);
      bootId=s.bootId;
      if(s.bootReady==='failed')throw Error('game boot failed');
      const heap=await bounded(page.send('Runtime.getHeapUsage'),cdpMs);
      // CDP usedSize and backingStorageSize are distinct. If a browser omits the latter, total is unavailable.
      const row={...s,hostWallS:(performance.now()-nav)/1000,cdp:{jsHeapBytes:heap.usedSize??null,backingStorageBytes:heap.backingStorageSize??null,embedderHeapBytes:heap.embedderHeapUsedSize??null},
        combinedEstimateBytes:Number.isFinite(heap.usedSize)&&Number.isFinite(heap.backingStorageSize)&&Number.isFinite(s.gpu?.estimatedBytes)?heap.usedSize+heap.backingStorageSize+s.gpu.estimatedBytes:null};
      await file.write(JSON.stringify(row)+'\n');rows++;last=row;
      if(s.phaseSeq!==phase){phase=s.phaseSeq;console.log(`[${variant}] ${s.phase} r${s.round} ${s.site||''} ${s.visit||''} game=${s.engineS?.toFixed(1)||'boot'}s draws=${s.gpu?.draws??0}`);}
      // Heartbeat: frame wall times and engine speed since the last beat, so a slow run shows why in the job log.
      const fr=s.frames||{};
      if(!beat||row.hostWallS-beat.hostWallS>=beatS){
        if(beat){
          const dn=fr.n-beat.n, dw=row.hostWallS-beat.hostWallS, de=Number.isFinite(s.engineS)&&Number.isFinite(beat.engineS)?s.engineS-beat.engineS:null;
          console.log(`[${variant}] beat wall=${row.hostWallS.toFixed(0)}s phase=${s.phase} r${s.round} ${s.site||''} frames+${dn} mean=${dn?((fr.sumMs-beat.sumMs)/dn).toFixed(0):'-'}ms p50=${fr.recentP50Ms}ms p95=${fr.recentP95Ms}ms max=${fr.recentMaxMs}ms script=${fr.cpuMs?.toFixed?.(0)??'-'}ms engine/wall=${de===null?'-':(de/dw).toFixed(3)} heap=${((heap.usedSize||0)/1e6).toFixed(0)}MB`);
        }
        beat={hostWallS:row.hostWallS,n:fr.n,sumMs:fr.sumMs,engineS:s.engineS};
      }
      if(!started&&s.bootReady===true){
        meta.device=await page.evaluate(`(()=>{const g=__game,gl=g.renderer.getContext(),e=gl.getExtension('WEBGL_debug_renderer_info');return {ua:navigator.userAgent,viewport:[innerWidth,innerHeight,devicePixelRatio],quality:g.quality,canvas:[gl.drawingBufferWidth,gl.drawingBufferHeight],renderer:e?gl.getParameter(e.UNMASKED_RENDERER_WEBGL):gl.getParameter(gl.RENDERER)}})()`);
        if(meta.device.viewport.join(',')!==[width,height,dpr].join(','))throw Error('viewport differs from intended mobile viewport');
        if(expectRenderer&&!String(meta.device.renderer).includes(expectRenderer))throw Error(`renderer "${meta.device.renderer}" does not contain "${expectRenderer}"`);
        console.log(`[${variant}] renderer ${meta.device.renderer}; canvas ${meta.device.canvas.join('x')}`);
        await fs.writeFile(path.join(out,'meta.json'),JSON.stringify(meta,null,2));
        await page.evaluate(`window.__guildSoak.start(${JSON.stringify(options)})`);started=true;
      }
      if(s.status==='failed'||s.status==='passed'){
        report=await page.evaluate('window.__guildSoak.report()',{timeout:cdpMs});
        if(s.status==='failed')throw Error(report.error||'page scenario failed');
        if(exceptions.length)throw Error('uncaught browser exceptions: '+exceptions.join('; '));
        break;
      }
    }
    if(!started&&performance.now()>bootDeadline)throw Error('boot timeout');
    await sleep(2000);
  }
  if(!report||report.status!=='passed')throw Error(`soak did not finish within --timeout-ms ${timeoutMs} ms (last phase ${last?.phase??'boot'}, engine ${last?.engineS?.toFixed?.(1)??'-'} s)`);
}catch(e){failure=e?.stack||String(e);process.exitCode=1;console.error(failure);if(page){try{report=await page.evaluate('window.__guildSoak?.report()',{timeout:Math.min(cdpMs,60000)});}catch{};try{await bounded(page.screenshot(path.join(out,'failure.png')),5000);}catch{}}}
finally{
  await file.close();
  await fs.writeFile(path.join(out,'report.json'),finalReport());
  await page?.close();server?.close();
  console.log(`Report: ${out} (${failure?'FAILED':'PASS'}, ${rows} samples)`);
}
