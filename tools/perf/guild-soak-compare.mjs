// Compare two completed, matching mobile-emulation runs. No invented measurements.
import fs from 'node:fs/promises';
import path from 'node:path';
const [a,b]=process.argv.slice(2);if(!a||!b)throw Error('usage: node guild-soak-compare.mjs <base-output-dir> <main-output-dir>');
async function load(dir){const r=JSON.parse(await fs.readFile(path.join(dir,'report.json'),'utf8'));const rows=(await fs.readFile(path.join(dir,'samples.ndjson'),'utf8')).trim().split('\n').filter(Boolean).map(JSON.parse);return {r,rows};}
const A=await load(a),B=await load(b);
if(A.r.meta.variant!=='base'||B.r.meta.variant!=='main')throw Error('expected base then main');
const warnings=[];
for(const {r} of [A,B]){
  if(r.status!=='passed'||r.report?.status!=='passed')warnings.push(`${r.meta.variant}: FAILED or incomplete; numerical differences are diagnostic only`);
  if(r.meta.smoke)warnings.push(`${r.meta.variant}: smoke, not a long soak`);
  if(!r.meta.device)warnings.push(`${r.meta.variant}: no device metadata`);
}
const comparable=['width','height','dpr','flags','smoke','platform','arch'];for(const k of comparable)if(A.r.meta[k]!==B.r.meta[k])warnings.push(`mismatch: ${k}`);
for(const k of ['rounds','fight','away','drain','stable'])if(A.r.meta.options?.[k]!==B.r.meta.options?.[k])warnings.push(`mismatch: ${k}`);
if(A.r.meta.browser?.product!==B.r.meta.browser?.product)warnings.push('browser version mismatch');
if(A.r.meta.device?.renderer!==B.r.meta.device?.renderer)warnings.push('GPU backend mismatch');
if(JSON.stringify(A.r.meta.device?.canvas)!==JSON.stringify(B.r.meta.device?.canvas))warnings.push('canvas mismatch');
if(JSON.stringify(A.r.meta.device?.viewport)!==JSON.stringify(B.r.meta.device?.viewport))warnings.push('viewport mismatch');
for(const {r,rows} of [A,B]){
  const stable=rows.filter(x=>x.phase==='stable');
  if(stable.length<2||stable.at(-1).hostWallS-stable[0].hostWallS<r.meta.options.stable-8)warnings.push(`${r.meta.variant}: insufficient stable samples`);
  if(!rows.some(x=>Number.isFinite(x.combinedEstimateBytes)))warnings.push(`${r.meta.variant}: CDP backingStorageSize or GPU estimate unavailable; combined memory N/A`);
  const n=rows.at(-1)?.gpu?.unsupported;if(n)warnings.push(`${r.meta.variant}: ${n} unsupported GL allocation operations; GPU estimate incomplete`);
  if(rows.at(-1)?.gpu?.probeErrors)warnings.push(`${r.meta.variant}: GL probe errors`);
}
const finite=v=>v.filter(Number.isFinite), mean=v=>{v=finite(v);return v.length?v.reduce((s,n)=>s+n,0)/v.length:null;}, max=v=>{v=finite(v);return v.length?Math.max(...v):null;};
const mb=x=>Number.isFinite(x)?x/1e6:null;
function slope(rows,get){const a=rows.map(r=>[r.hostWallS,get(r)]).filter(x=>x.every(Number.isFinite));if(a.length<2)return null;const t=mean(a.map(x=>x[0])),v=mean(a.map(x=>x[1]));const d=a.reduce((s,x)=>s+(x[0]-t)**2,0);return d?a.reduce((s,x)=>s+(x[0]-t)*(x[1]-v),0)/d*60:null;}
function metrics({r,rows}){
  const play=rows.filter(x=>x.wallS!==null), stable=play.filter(x=>x.phase==='stable'), combat=play.filter(x=>x.phase==='combat'), away=play.filter(x=>x.phase==='away');
  const last=rows.at(-1)||{},firstStable=stable[0]||{},p=r.report?.pool||{},e=r.report?.events||{};
  const vals={};
  const add=(name,get)=>{vals[`${name}: boot+play peak`]=max(rows.map(get));vals[`${name}: play peak`]=max(play.map(get));vals[`${name}: combat peak`]=max(combat.map(get));vals[`${name}: stable mean`]=mean(stable.map(get));vals[`${name}: stable slope/min`]=slope(stable,get);vals[`${name}: final`]=get(last);};
  add('Combined estimate MB',x=>mb(x.combinedEstimateBytes));add('CDP JS heap MB',x=>mb(x.cdp?.jsHeapBytes));add('CDP backing storage MB',x=>mb(x.cdp?.backingStorageBytes));
  add('GPU estimate MB',x=>mb(x.gpu?.estimatedBytes));add('GPU buffers MB',x=>mb(x.gpu?.bufferBytes));add('GPU textures MB',x=>mb(x.gpu?.textureBytes));add('GPU renderbuffers MB',x=>mb(x.gpu?.renderbufferBytes));
  add('Reclaimable budget MB',x=>x.mem?.totalMB??null);add('Resident geometry MB',x=>x.residency?.resident??null);add('People MB',x=>x.mem?.peopleMB??null);add('Decoded audio MB',x=>mb(x.decodedAudioBytes));
  Object.assign(vals,{
    'GPU allocation peak (excl canvas), MB':mb(last.gpu?.trackedPeakBytes),'GL explicit buffer deletes':last.gpu?.deleted.buffer??null,'GL explicitly deleted buffer MB':mb(last.gpu?.freedBytes.buffer),
    'GL explicit texture deletes':last.gpu?.deleted.texture??null,'GL explicitly deleted texture MB':mb(last.gpu?.freedBytes.texture),
    'Renderer geometries final':last.renderer?.geometries??null,'Renderer textures final':last.renderer?.textures??null,
    'Budget actions final':last.mem?.acted??null,'Budget gave MB cumulative':last.mem?.gaveMB??null,'Residency freed MB cumulative':last.residency?.freedMB??null,'Residency freed geometry count':last.residency?.freedN??null,
    'People models released cumulative':last.assets?.released??null,'Creature pool final (NOT humanoids)':last.combat?.pooled??null,
    'Observed humanoids unique':p.seen??null,'Observed humanoids reused':p.reused??null,'Observed humanoids returned':p.returned??null,'Observed humanoids peak pool':p.peakPooled??null,'Observed humanoids idle disposed':p.drained??null,'Observed humanoids pooled final':p.pooled??null,'Observed pool mean idle age (engine seconds)':mean(p.drainAges||[]),
    'Reveals':e.reveals??null,'Traps resolved':e.traps??null,'Costume mesh draw submissions':e.costumeDraws??null,'Raw casts':e.casts??null,'Total WebGL draws':last.gpu?.draws??null,
    'Away samples':away.length,'Stable samples':stable.length,'Elapsed engine seconds':last.engineS??null,'Elapsed wall seconds':last.wallS??null,
    'Stable initial GPU MB':mb(firstStable.gpu?.estimatedBytes),
  });return vals;
}
const ma=metrics(A),mbb=metrics(B),round=x=>Number.isFinite(x)?+x.toFixed(2):null;
const result={base:A.r.meta.revision,main:B.r.meta.revision,comparable:warnings.length===0,warnings,metrics:Object.keys(ma).map(k=>({metric:k,base:round(ma[k]),main:round(mbb[k]),delta:round(Number.isFinite(ma[k])&&Number.isFinite(mbb[k])?mbb[k]-ma[k]:null)}))};
console.log(JSON.stringify(result,null,2));if(warnings.length)process.exitCode=2;
