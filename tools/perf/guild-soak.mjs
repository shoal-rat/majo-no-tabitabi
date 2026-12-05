// Full-game mobile soak. Run from a checked-out revision with its own assets/node_modules.
// This imports the revision's existing build/serveGame and tools/cdp.mjs. Never writes the game tree.
import fs from 'node:fs/promises';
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
const options={variant,rounds:smoke?1:3,fight:smoke?8:12,away:smoke?1:4,drain:smoke?1:135,stable:smoke?5:120};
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
const meta={revision,variant,smoke,options,width,height,dpr,flags:flags.toString(),started:new Date().toISOString(),node:process.version,platform:process.platform,arch:process.arch,chromeBin:process.env.CHROME_BIN||null,measurement:'CDP mobile emulation (not iPhone)'};
await fs.writeFile(path.join(out,'meta.json'),JSON.stringify(meta,null,2));
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function bounded(p,ms=30000){let alarm;try{return await Promise.race([p,new Promise((_,reject)=>{alarm=setTimeout(()=>reject(Error('CDP command timeout')),ms);})]);}finally{clearTimeout(alarm);}}
let page,server,report=null,failure=null,bootId=null,last=null,rows=0,crashed=false,started=false,exceptions=[];
const wall0=performance.now();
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
  const nav=performance.now(), bootDeadline=nav+300000, deadline=nav+timeoutMs;
  let phase=null;
  while(performance.now()<deadline){
    if(crashed)throw Error('Chromium renderer crashed');
    const s=await page.evaluate('window.__guildSoak?.sample() || null',{timeout:30000});
    if(s){
      if(bootId&&s.bootId!==bootId)throw Error('unexpected document reload; initial boot '+bootId+', current '+s.bootId);
      bootId=s.bootId;
      if(s.bootReady==='failed')throw Error('game boot failed');
      const heap=await bounded(page.send('Runtime.getHeapUsage'));
      // CDP usedSize and backingStorageSize are distinct. If a browser omits the latter, total is unavailable.
      const row={...s,hostWallS:(performance.now()-nav)/1000,cdp:{jsHeapBytes:heap.usedSize??null,backingStorageBytes:heap.backingStorageSize??null,embedderHeapBytes:heap.embedderHeapUsedSize??null},
        combinedEstimateBytes:Number.isFinite(heap.usedSize)&&Number.isFinite(heap.backingStorageSize)&&Number.isFinite(s.gpu?.estimatedBytes)?heap.usedSize+heap.backingStorageSize+s.gpu.estimatedBytes:null};
      await file.write(JSON.stringify(row)+'\n');rows++;last=row;
      if(s.phaseSeq!==phase){phase=s.phaseSeq;console.log(`[${variant}] ${s.phase} r${s.round} ${s.site||''} ${s.visit||''} game=${s.engineS?.toFixed(1)||'boot'}s draws=${s.gpu?.draws??0}`);}
      if(!started&&s.bootReady===true){
        meta.device=await page.evaluate(`(()=>{const g=__game,gl=g.renderer.getContext(),e=gl.getExtension('WEBGL_debug_renderer_info');return {ua:navigator.userAgent,viewport:[innerWidth,innerHeight,devicePixelRatio],quality:g.quality,canvas:[gl.drawingBufferWidth,gl.drawingBufferHeight],renderer:e?gl.getParameter(e.UNMASKED_RENDERER_WEBGL):gl.getParameter(gl.RENDERER)}})()`);
        if(meta.device.viewport.join(',')!==[width,height,dpr].join(','))throw Error('viewport differs from intended mobile viewport');
        await fs.writeFile(path.join(out,'meta.json'),JSON.stringify(meta,null,2));
        await page.evaluate(`window.__guildSoak.start(${JSON.stringify(options)})`);started=true;
      }
      if(s.status==='failed'||s.status==='passed'){
        report=await page.evaluate('window.__guildSoak.report()',{timeout:30000});
        if(s.status==='failed')throw Error(report.error||'page scenario failed');
        if(exceptions.length)throw Error('uncaught browser exceptions: '+exceptions.join('; '));
        break;
      }
    }
    if(!started&&performance.now()>bootDeadline)throw Error('boot timeout');
    await sleep(2000);
  }
  if(!report||report.status!=='passed')throw Error('soak timeout/incomplete');
}catch(e){failure=e?.stack||String(e);process.exitCode=1;console.error(failure);if(page){try{report=await page.evaluate('window.__guildSoak?.report()',{timeout:5000});}catch{};try{await bounded(page.screenshot(path.join(out,'failure.png')),5000);}catch{}}}
finally{
  await file.close();
  await fs.writeFile(path.join(out,'report.json'),JSON.stringify({meta,status:failure?'failed':'passed',failure,exceptions,rows,elapsedS:(performance.now()-wall0)/1000,last,report},null,2));
  await page?.close();server?.close();
  console.log(`Report: ${out} (${failure?'FAILED':'PASS'}, ${rows} samples)`);
}
