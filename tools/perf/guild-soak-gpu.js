/* Inject before game.js. WebGL logical allocation estimate, NOT physical VRAM.
 * Weak keys: the probe does not keep GL resources alive. No readPixels/finish/GC.
 * Deletion counts explicit delete calls; implicit driver/GC lifetime is unknown.
 */
(() => {
  'use strict';
  if (window.__guildSoakGPU) return;
  const contexts = new WeakMap(), patched = Symbol('guildSoakGPU');
  function state(gl) {
    let s = contexts.get(gl);
    if (!s) {
      s = { resources: { buffer: new WeakMap(), texture: new WeakMap(), renderbuffer: new WeakMap() },
        bytes: { buffer: 0, texture: 0, renderbuffer: 0 },
        peak: { buffer: 0, texture: 0, renderbuffer: 0, total: 0 },
        allocated: { buffer: 0, texture: 0, renderbuffer: 0 },
        deleted: { buffer: 0, texture: 0, renderbuffer: 0 },
        freedBytes: { buffer: 0, texture: 0, renderbuffer: 0 }, draws: 0, unsupported: 0, errors: 0 };
      contexts.set(gl, s);
    }
    return s;
  }
  function peaks(s, kind) {
    s.peak[kind] = Math.max(s.peak[kind], s.bytes[kind]);
    s.peak.total = Math.max(s.peak.total, Object.values(s.bytes).reduce((a,b) => a+b, 0));
  }
  function rec(gl, kind, object) {
    if (!object) return null;
    const s = state(gl), map = s.resources[kind];
    let r = map.get(object);
    if (!r) { r = { bytes: 0, levels: new Map(), immutable: false }; map.set(object, r); s.allocated[kind]++; }
    return r;
  }
  function size(gl, kind, r, bytes) {
    if (!r || !Number.isFinite(bytes) || bytes < 0) { state(gl).unsupported++; return; }
    const s = state(gl);
    s.bytes[kind] += bytes-r.bytes; r.bytes = bytes; peaks(s, kind);
  }
  function remove(gl, kind, object) {
    const s = state(gl), r = object && s.resources[kind].get(object);
    if (!r) return;
    s.bytes[kind] -= r.bytes; s.deleted[kind]++; s.freedBytes[kind] += r.bytes;
    s.resources[kind].delete(object);
  }
  // Sized internal formats (core GL/WebGL2). Unsized formats use format/type.
  const sized = new Map(Object.entries({
    33321:1,33323:2,32849:3,32856:4,35905:3,35907:4, // R8 RG8 RGB8 RGBA8 sRGB8 sRGB8_ALPHA8
    36756:1,36757:2,36758:3,36759:4, // SNORM8
    33325:2,33327:4,34843:6,34842:8,33326:4,33328:8,34837:12,34836:16,
    33329:1,33330:1,33331:2,33332:2,33333:4,33334:4,
    33335:2,33336:2,33337:4,33338:4,33339:8,33340:8,
    36239:3,36221:3,36233:6,36215:6,36227:12,36209:12,
    36238:4,36220:4,36232:8,36214:8,36226:16,36208:16,
    32854:2,32855:2,36194:2,32857:4,36975:4,35898:4,35901:4,
    33189:2,33190:3,36012:4,35056:4,36013:8,36168:1,
  }).map(([k,v])=>[Number(k),v]));
  const channels = new Map([[6403,1],[36244,1],[6406,1],[6409,1],[33319,2],[33320,2],[6410,2],[6407,3],[36248,3],[6408,4],[36249,4],[6402,1]]);
  const typeBytes = new Map([[5120,1],[5121,1],[5122,2],[5123,2],[5124,4],[5125,4],[5126,4],[5131,2],[36193,2]]);
  const packed = new Map([[32819,2],[32820,2],[33635,2],[33640,4],[35899,4],[35902,4],[34042,4],[36269,8]]);
  const bpp = (internal, format, type) => sized.get(internal) ?? packed.get(type) ?? ((channels.get(format) || channels.get(internal)) * typeBytes.get(type));
  const bufferBinding = new Map([[34962,34964],[34963,34965],[36662,36662],[36663,36663],[35051,35053],[35052,35055],[35345,35368],[35982,35983]]);
  function textureObject(gl, target) {
    const binding = target === 3553 ? 32873 : (target===34067 || target>=34069 && target<=34074) ? 34068 : target===32879 ? 32874 : target===35866 ? 35869 : null;
    return binding == null ? null : gl.getParameter(binding);
  }
  function tex(gl, target) { return rec(gl, 'texture', textureObject(gl, target)); }
  function sumLevels(gl, r) { if(r) size(gl,'texture',r,[...r.levels.values()].reduce((a,v)=>a+v.bytes,0)); }
  function setLevel(gl, target, level, w,h,d,bytesPerPixel, explicitBytes) {
    const r=tex(gl,target); if(!r || r.immutable) return;
    const bytes=explicitBytes ?? w*h*d*bytesPerPixel;
    if(!Number.isFinite(bytes) || bytes<0) {state(gl).unsupported++;return;}
    r.levels.set(`${target}:${level}`,{target,level,w,h,d,bpp:bytesPerPixel,bytes}); sumLevels(gl,r);
  }
  function storage(gl,a,three) {
    const [target,levels,internal,w,h,d=1]=a, r=tex(gl,target), p=bpp(internal);
    if(!r || !Number.isFinite(p)){state(gl).unsupported++;return;}
    let total=0;
    for(let i=0;i<levels;i++) total+=Math.max(1,w>>i)*Math.max(1,h>>i)*(three?(target===32879?Math.max(1,d>>i):d):1)*p*(target===34067?6:1);
    r.immutable=true; r.levels.clear(); size(gl,'texture',r,total);
  }
  function dimensions(o) { return [o?.videoWidth || o?.naturalWidth || o?.displayWidth || o?.width, o?.videoHeight || o?.naturalHeight || o?.displayHeight || o?.height]; }
  function image2(gl,a) {
    const [target,level,internal]=a; let w,h,format,type;
    if(a.length>=9) {w=a[3];h=a[4];format=a[6];type=a[7];}
    else {format=a[3];type=a[4];[w,h]=dimensions(a[5]);}
    setLevel(gl,target,level,w,h,1,bpp(internal,format,type));
  }
  function mipmaps(gl,target) {
    const r=tex(gl,target); if(!r || r.immutable)return;
    const bases=[...r.levels.values()].filter(x=>x.level===0);
    for(const base of bases){
      if(!Number.isFinite(base.bpp)){state(gl).unsupported++;continue;}
      let {w,h,d}=base, level=0;
      while(w>1||h>1||(target===32879&&d>1)){
        w=Math.max(1,w>>1);h=Math.max(1,h>>1);if(target===32879)d=Math.max(1,d>>1);level++;
        r.levels.set(`${base.target}:${level}`,{target:base.target,level,w,h,d,bpp:base.bpp,bytes:w*h*d*base.bpp});
      }
    }
    sumLevels(gl,r);
  }
  const hooks = {
    createBuffer(gl,a,o){if(o)rec(gl,'buffer',o);}, createTexture(gl,a,o){if(o)rec(gl,'texture',o);}, createRenderbuffer(gl,a,o){if(o)rec(gl,'renderbuffer',o);},
    deleteBuffer(gl,a){remove(gl,'buffer',a[0]);}, deleteTexture(gl,a){remove(gl,'texture',a[0]);}, deleteRenderbuffer(gl,a){remove(gl,'renderbuffer',a[0]);},
    bufferData(gl,a){const binding=bufferBinding.get(a[0]), o=binding&&gl.getParameter(binding), v=a[1];const n=typeof v==='number'?v:(a.length>=4&&v?.BYTES_PER_ELEMENT?(a[4]||v.length-a[3])*v.BYTES_PER_ELEMENT:v?.byteLength);size(gl,'buffer',rec(gl,'buffer',o),n);},
    texStorage2D(gl,a){storage(gl,a,false);},texStorage3D(gl,a){storage(gl,a,true);},
    texImage2D: image2, texImage3D(gl,a){setLevel(gl,a[0],a[1],a[3],a[4],a[5],bpp(a[2],a[7],a[8]));},
    copyTexImage2D(gl,a){setLevel(gl,a[0],a[1],a[5],a[6],1,bpp(a[2],a[2],5121));},
    compressedTexImage2D(gl,a){const v=a[6];setLevel(gl,a[0],a[1],a[3],a[4],1,NaN,typeof v==='number'?v:(a[8]||((v?.byteLength??NaN)-(a[7]||0)*(v?.BYTES_PER_ELEMENT||1))));},
    compressedTexImage3D(gl,a){const v=a[7];setLevel(gl,a[0],a[1],a[3],a[4],a[5],NaN,typeof v==='number'?v:(a[9]||((v?.byteLength??NaN)-(a[8]||0)*(v?.BYTES_PER_ELEMENT||1))));},
    generateMipmap(gl,a){mipmaps(gl,a[0]);},
    renderbufferStorage(gl,a){size(gl,'renderbuffer',rec(gl,'renderbuffer',gl.getParameter(36007)),a[2]*a[3]*bpp(a[1]));},
    renderbufferStorageMultisample(gl,a){size(gl,'renderbuffer',rec(gl,'renderbuffer',gl.getParameter(36007)),Math.max(1,a[1])*a[3]*a[4]*bpp(a[2]));},
    drawArrays(gl){state(gl).draws++;},drawElements(gl){state(gl).draws++;},drawRangeElements(gl){state(gl).draws++;},drawArraysInstanced(gl){state(gl).draws++;},drawElementsInstanced(gl){state(gl).draws++;},
  };
  for(const cls of [window.WebGLRenderingContext,window.WebGL2RenderingContext]){
    if(!cls)continue;
    for(const [name,fn] of Object.entries(hooks)){
      const orig=cls.prototype[name];if(typeof orig!=='function'||orig[patched])continue;
      const wrap=function(...a){const ret=Reflect.apply(orig,this,a);try{fn(this,a,ret);}catch{state(this).errors++;}return ret;};
      wrap[patched]=true;cls.prototype[name]=wrap;
    }
  }
  window.__guildSoakGPU={snapshot(gl){
    if(!gl)return null;const s=state(gl), canvas=gl.drawingBufferWidth*gl.drawingBufferHeight*4*3;
    const bytes=Object.values(s.bytes).reduce((a,b)=>a+b,0);
    return {bufferBytes:s.bytes.buffer,textureBytes:s.bytes.texture,renderbufferBytes:s.bytes.renderbuffer,canvasEstimateBytes:canvas,
      estimatedBytes:bytes+canvas, trackedPeakBytes:s.peak.total, peakByKind:{...s.peak},allocated:{...s.allocated},deleted:{...s.deleted},freedBytes:{...s.freedBytes},
      draws:s.draws,unsupported:s.unsupported,probeErrors:s.errors,contextLost:gl.isContextLost(),width:gl.drawingBufferWidth,height:gl.drawingBufferHeight};
  }};
})();
