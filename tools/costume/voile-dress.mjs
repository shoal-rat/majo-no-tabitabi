// The voile pattern is in the existing traveller bind space, in metres.
// Run node tools/costume/voile-dress.mjs --install to remake the catalogue.
import { readFileSync, writeFileSync, mkdtempSync, statSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';
import { NodeIO, PropertyType } from '@gltf-transform/core';
import { prune } from '@gltf-transform/functions';
import { Tailor, TAU, chest, hips, arm } from '../journey/tailor.mjs';

const io = new NodeIO();
const catalog = JSON.parse(readFileSync('assets/manifest.json', 'utf8'));
// This variant has the full forearm, ankle, unveiled hair and the shared face.
const donor = catalog.char_elaina_swim_b;
const doc = await io.read('assets/' + donor.file);
const root = doc.getRoot(), skin = root.listSkins()[0];
const keep = ['akari_face', 'akari_body', 'akari_hair', 'akari_ribbon', 'apprentice_hair', 'apprentice_hairGlint'];
for (const node of root.listNodes()) {
  const m = node.getMesh();
  if (m && !keep.includes(m.getName())) {
    node.dispose();
    m.dispose();
  }
}
const { PI, sin, cos, abs, min, max } = Math;
const clamp = (x) => min(1, max(0, x));
const mix = (a, b, t) => a + (b - a) * t;
const fade = (x) => (x = clamp(x), x * x * (3 - 2 * x));
const at = (mesh) => root.listMeshes().find(m => m.getName() === mesh).listPrimitives()[0];
// Retain only the visible islands, with overlap inside the collar, cuffs,
// lower skirt and slippers. Nothing underneath the bodice can poke through.
const body = at('akari_body');
const xyz = body.getAttribute('POSITION').getArray(), ix = body.getIndices().getArray(), visible = [];
function exposed(i) {
  const x = abs(xyz[3 * i]), y = xyz[3 * i + 1], z = xyz[3 * i + 2];
  return (y > 1.244 && x < .083) || x > .186 ||
    (y < .375 && y > .045 && z < .029);
}
for (let i = 0; i < ix.length; i += 3)
  if (exposed(ix[i]) || exposed(ix[i + 1]) || exposed(ix[i + 2])) visible.push(ix[i], ix[i+1], ix[i+2]);
body.setIndices(doc.createAccessor().setType('SCALAR').setArray(Uint16Array.from(visible)).setBuffer(root.listBuffers()[0]));

const g = new Tailor(doc, skin, 'voile');
g.palette = {
  linen: ['#fff0dc'], pleats: ['#fff2e4'], ruffle: ['#f3dbd1'],
  ribbon: ['#ac86bd'], piping: ['#99699b'], sheen: ['#e7cced'],
  star: ['#ffc158', 'brass'], satin: ['#c19fce'], sole: ['#885e86'],
};
const mid = 'J_Bip_C_Chest', spine = 'J_Bip_C_Spine';
function blend(a, b, t) { return [[a, 1 - t], [b, t]]; }
function upper(_x, y) {
  if (y >= 1.19) return chest;
  if (y >= 1.075) return blend(mid, chest, fade((y - 1.075) / .115));
  if (y >= .955) return blend(spine, mid, fade((y - .955) / .120));
  return blend(hips, spine, fade((y - .895) / .060));
}
// One rotating section at each support. Cuffs, sprigs, ribbons and the
// gathered underskirt interpolate the same two adjacent sections as the shell.
const sections = [
  // height, radii, centre forward
  [.84985, .167, .133, -.004], [.805, .176, .144, -.004], [.75, .190, .155, -.003],
  [.694, .201, .165, -.002], [.631, .214, .174, -.002], [.57, .225, .185, -.001],
  [.51879, .235, .193, -.001], [.46, .247, .201, -.002], [.395, .26, .212, -.005],
  [.331, .272, .22, -.008], [.272, .283, .229, -.012], [.218, .292, .236, -.015],
  [.165, .299, .24, -.018],
];
const h = skin.listJoints()[g.joints.get(hips)];
const [hx, hy, hz] = h.getWorldTranslation();
const point = (name) => skin.listJoints()[g.joints.get('J_Bip_L_' + name)].getWorldTranslation();
const [ux, uy, uz] = point('UpperLeg'), [, ky, kz] = point('LowerLeg'), [, fy, fz] = point('Foot');
if (abs(uy - sections[0][0]) > .001 || abs(ky - sections[6][0]) > .001 || ux < .05) throw Error('Re-fit leg guides');
const binds = [...skin.getInverseBindMatrices().getArray()];
const guides = sections.map(([y, rx, rz, z], i) => {
  const thigh = clamp((uy - y) / (uy - ky)), shin = clamp((ky - y) / (ky - fy));
  const offset = z - mix(mix(uz, kz, thigh), fz, shin), ease = .092 - .032 * thigh + .004 * shin;
  const name = 'VoileRow_' + i;
  h.addChild(doc.createNode(name).setTranslation([-hx, y - hy, z - hz])
    .setExtras({voileRing: {rx, rz, thigh, shin, offset, ease}}));
  g.joints.set(name, skin.listJoints().length);
  skin.addJoint(h.listChildren().at(-1));
  binds.push(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,-y,-z,1);
  return [y, name];
});
skin.getInverseBindMatrices().setArray(Float32Array.from(binds));
guides.unshift([.895, hips]);
function cloth(x, y) {
  if (y >= guides[0][0]) return upper(x, y);
  for (let i = 1; i < guides.length; i++) {
    const [high, a] = guides[i-1], [low, b] = guides[i];
    if (y >= low) return blend(a, b, (high - y) / (high - low));
  }
  return guides.at(-1)[1];
}
function sample(rows, y) {
  const i = rows.findIndex(([h]) => h <= y);
  if (i <= 0) return rows.at(i);
  const a = rows[i-1], b = rows[i];
  return a.map((v, k) => mix(v, b[k], (a[0] - y) / (a[0] - b[0])));
}
function rings(material, rows, cols, shape, bind, reverse = false) {
  g.surface(material, rows.length-1, cols, (u, v) => shape(TAU*u, rows[Math.round(v*(rows.length-1))], v), bind, reverse);
}
// Low, broad godets under close gathers. Rotate their phase down the
// bias instead of scaling a single rigid cone. The narrow twin welts follow
// the undulating edge, including the alternating long and short panels.
const skirt = [
  [1.083, .108, .087, .007], [1.052, .114, .093, .006],
  [1.032, .119, .100, .003], [1.001, .128, .108, -.002],
  [.967, .14, .114, -.004], [.932, .15, .12, -.004], [.895, .159, .126, -.004],
  ...sections, [.125,.308,.248,-.019],
];
const bias = (a, t) => a + .039 * sin(a * 3 + t * 1.9) + .038 * sin(t * PI + a);
function panel(a, y, lift = 0) {
  const [, rx, rz, z] = sample(skirt, y), t = clamp((1.08 - y) / .88);
  const phi = bias(a, t);
  const wave = cos(14*phi) - .22*cos(28*phi) + .53*sin(7*a+.84*t) + .3*sin(4*a-1.6*t);
  const r = (.0046 + .0065*t) * wave + lift;
  const dy = fade((.63-y)/.38) * (.006*sin(4*a) + .003*cos(9*a+.2) + .011*cos(a));
  return [(rx+r)*sin(a), y+dy, (rz+r)*cos(a)+z];
}
const hem = .215;
rings('pleats', [...skirt.filter(([y])=>y >= .272), [.252],[.239],[.23],[hem]], 112,
  (a,[y])=>panel(a,y), cloth);
for (const y of [.253, .238])
  rings('piping', [[y+.0026],[y-.0026]],112,(a,[level])=>panel(a,level,.0016),cloth);
rings('ruffle', [.245,.222,.204,.188,.18,.176],144,(a,y,t)=>{
  const flounce = fade((.226-y)/.05);
  return panel(a, y+.0035*cos(31*a)*flounce, -.013+.013*flounce+.008*flounce*sin(32*a));
},cloth);
rings('linen',[hem+.002,hem,hem-.003,hem-.004],112,(a,y,t)=>panel(a,y,.001-.004*t*t),cloth);
// A second inner return closes the turn-up; floors and the sky cannot be
// seen straight through the hem from above or through a gap at the waist.
rings('ruffle', [.186,.205,.26,.38,.55,.72,.90], 64, (a,y)=>panel(a,y,-.022), cloth);
g.rings('ruffle', [[.907,.14,.106,-.004],[.916,.001,.001,0]],{seg:48,weight:cloth});
// Embroidered four-leaf sprigs, each sewn to its own panel. Their edges
// curl off the surface just enough for the line to survive a grazing view.
for(let k=0;k<14;k++) {
  const a = TAU*(k+.19)/14;
  for (const sign of [-1,1]) {
    const vein = .03*sign;
    for(let i=0;i<2;i++) g.surface('piping',4,2,(u,v)=>{
      const t = sin(PI*v);
      return panel(a + vein*(.15 + 1.6*v + .4*i) + (u-.5)*.043*t,
        .282+.018*i+.017*v+.002*sign,.0035+.001*sin(u*PI)*t);
    },cloth,true);
  }
  g.surface('piping',4,1,(u,v)=>panel(a+.014*v+(u-.5)*.009,.276+.047*v,.003),cloth,true);
  g.surface('sheen', 4, 8, (u,v)=>panel(a+.017*cos(TAU*u)*sin(v*PI),
    .324+.005*sin(TAU*u)*sin(v*PI),.0035+.0027*cos(v*PI)),cloth);
}

// A rear collar stand covers the seam even with the neck turned. The two
// rounded leaves are curved surfaces with a narrow turned binding.
const bodice = [
  [1.291,.044,.043,-.014],[1.278,.062,.054,-.012],[1.263,.095,.064,-.009],
  [1.252,.119,.074,-.005],[1.224,.127,.089,-.001],[1.195,.126,.100,.003],
  [1.165,.124,.103,.005],[1.13,.117,.096,.006],[1.104,.112,.090,.006],
  [1.083,.108,.088,.007],[1.057,.107,.087,.007],
];
function shirt(a, y, extra = 0) {
  const [,rx,rz,z] = sample(bodice,y);
  const t = clamp((1.29-y)/.23);
  const fold = .0026*fade(3*t)*(.65+.35*t)*sin(20*a+.63*t);
  return [sin(a)*(rx+extra+fold),y,z+cos(a)*(rz+extra+fold)];
}
rings('linen',bodice,80,(a,[y])=>shirt(a,y),upper);
for(const s of [-1,1]) {
  const leaf = (u, v, depth=0) => {
    const a = s*(u*PI+.028+.073*(v**5)*(1-u)**7);
    const y = 1.286 + .006*u - (.073-.044*u+.006*sin(6*u))*v
        + (.012*(1-u)**8+.004*cos(6*PI*u)) * v**5;
    return shirt(a,y,.004+v*.007+depth);
  };
  g.surface('pleats',8,44,leaf,upper,s<0);
  g.surface('piping',1,44,(u,v)=>leaf(u,.88+.052*v,.0014),upper,s<0);
  for (let k=0;k<3;k++) {
    g.surface('piping',2,6,(u,v)=>leaf(.09+.014*cos(TAU*u)*sin(v*PI)+.033*k,.71-.1*sin(TAU*u)*sin(v*PI),.001),upper);
  }
  for(const x of [.18,.27]) {
    const seam = Array.from({length:8},(_,i)=>shirt(s*(x+.10*(i/7)),1.225-.147*i/7,.001));
    g.sweep('ruffle',seam,.00155,.0017,[0,0,1],upper,10,5);
  }
  // The sleeve changes direction at the armhole. Blend the upper rows
  // with the clavicle; leave the folds at the cuff on the upper arm.
  const puff = [
    [.068,.04,.040],[.087,.059,.059],[.112,.067,.067],[.136,.069,.069],
    [.16,.065,.067],[.184,.061,.061],[.203,.053,.054],[.217,.040,.043],
    [.223,.039,.041],[.231,.04,.041],[.244,.053,.054],[.253,.055,.057],
  ];
  const sleeve = (a,[x,rz,ry],v) => {
    const tr = fade((x-.19)/.05);
    const k = 1+(.033+.079*tr)*sin(a*10+v*.6)+.02*cos(5*a-v);
    return [s*(x+.004*tr*sin(10*a)), 1.231-.005*v+ry*k*sin(a),-.004+rz*k*cos(a)];
  };
  rings('linen',puff,48,sleeve,arm,s<0);
  rings('piping',puff.slice(7,9).map(([x,rz,ry])=>[x,rz+.0018,ry+.0018]),48,
    (a,row,v)=>sleeve(a,row,(7+v)/11),arm,s<0);
  rings('ruffle',[puff.at(-1),[.245,.049,.051],[.221,.034,.035]],48,
    (a,row,v)=>sleeve(a,row,1-.26*v),arm,s<0);
}
for (const y of [1.19,1.151,1.114]) {
  g.orb('ruffle',shirt(0,y,.003),[.007,.007,.003],upper);
  g.orb('pleats',shirt(0,y,.005),[.005,.005,.0028],upper);
}
// A satin sash and gathered bow with shaped loops. Its fluttering ends
// are cut on a bias and share the skirt guides, rather than a second rig.
const sash = [[1.098,.114,.094,.007],[1.091,.116,.0945,.007],
  [1.068,.116,.096,.007],[1.054,.119,.098,.006],[1.049,.119,.099,.006]];
g.rings('ribbon',sash,{seg:72,weight:upper,fold:.012,warp:a=>.003*sin(2*a)});
g.rings('sheen',[[1.093,.117,.096,.007],[1.09,.118,.096,.007]],
  {seg:72,weight:upper,warp:a=>.003*sin(2*a)});
function bow(x,y,z,scale,bind) {
  for (const s of [-1,1]) {
    g.surface('ribbon',14,8,(u,v)=>{
      const r = PI*(v-.5);
      const width = (.01+.021*cos(r))*(u*2-1);
      return [x+s*scale*(.006+.057*cos(r)-.005*width*30),
        y+scale*(width+.004*cos(r)-.003*sin(2*r)),z+scale*(.014*sin(2*r)+.003*cos(PI*3*u))];
    },bind,s<0);
    g.sweep('sheen',[[x,y,z+.004*scale],[x+s*.031*scale,y+.017*scale,z+.014*scale],
      [x+s*.057*scale,y+.026*scale,z+.004*scale]],.00155*scale,.0014*scale,[0,0,1],bind,9,5);
  }
  g.orb('satin',[x,y,z+.006*scale],[.016*scale,.016*scale,.012*scale],bind);
}
bow(.009,1.073,.115,1,upper);
g.surface('star',3,8,(u,v)=>{
  const t=TAU*u, r=(Math.round(u*8)%2?.009:.022)*(.004+.996*v);
  return [.009+r*sin(t),1.073+r*cos(t)*1.21,.145-.012*v];
},upper);
g.orb('star',[.009,1.073,.143],[.004,.004,.004],upper);
for (const s of [-1,1]) {
  const ribbon = (u,v) => {
    const y = 1.074 - (.265+.022*s)*v + .012*(.5-abs(u-.5))*v**16;
    const a = .061 + s*(.08+.245*v+.062*sin(v*9+s*.7)) + (u-.5)*(.21-.05*v);
    return panel(a,y,.014+.006*sin(v*13+.5*s)+.0023*sin(PI*u));
  };
  g.surface('ribbon',28,5,ribbon,cloth);
  g.surface('sheen',28,1,(u,v)=>{const p=ribbon(.074+.064*u,v);p[2]+=.00095;return p;},cloth);

  // Soft house shoes wrap the ankle instead of following a hard boot.
  const shoe = 'J_Bip_' + (s>0?'L':'R') + '_Foot';
  const foot = (a,[y,rx,rz,cz,h],v) => [
    s*.047+sin(a)*rx*(1+.12*cos(a))+s*.005*cos(a),
    y + (h || 0)*cos(a),cz+rz*cos(a),
  ];
  const last = [[.103,.031,.042,-.031,-.017],[.099,.036,.053,-.026,-.019],
    [.083,.038,.071,-.011,-.019],[.067,.041,.092,.008,-.021],
    [.047,.043,.104,.021,-.014],[.027,.043,.112,.029,-.006],
    [.016,.042,.113,.03],[.01,.04,.11,.031]];
  rings('satin',last,40,foot,shoe);
  rings('sole',[[.018,.043,.114,.03],[.009,.043,.113,.03],[.003,.039,.107,.029],[.002,.001,.001,0]],40,foot,shoe);
  rings('piping',[[.104,.032,.043,-.031,-.017],[.100,.036,.05,-.028,-.018]],40,foot,shoe);
  bow(s*.053,.052,.098,.36,shoe);
}
await g.bake();
// Glaze the inward folds on the same vertices as the gathers. This stays
// attached at the knees and reads in the low tier without an extra texture.
for (const part of ['pleats', 'linen', 'satin', 'ribbon']) {
  const mesh = at('voile_' + part);
  const pos = mesh.getAttribute('POSITION').getArray();
  const uv = mesh.getAttribute('TEXCOORD_0').getArray();
  const rgb = new Uint8Array(pos.length);
  for (let i=0; i<pos.length/3; ++i) {
    const x=pos[3*i], y=pos[3*i+1], z=pos[3*i+2];
    const u=uv[2*i], v=uv[2*i+1];
    let shadow=0;
    if (part==='pleats' && y<1.10) {
      const t=clamp((1.08-y)/.88), a=bias(TAU*u,t);
      const valley=fade(.46-.49*cos(14*a)-.13*sin(7*TAU*u+.84*t));
      shadow=(.21+.16*t)*valley + .17*fade((y-.94)/.13);
    } else if (part==='linen' && y>1.10) {
      const cuff=abs(x)>.128;
      const embroidery=fade((y-1.177)/.042);
      shadow=cuff ? .19*fade(.5-.5*sin(10*TAU*u+(1-v)*.6))+.13*fade((abs(x)-.19)/.035)
        : .15*fade(.5-.5*sin(20*TAU*u+.6*(1-v)))+.13*embroidery;
    } else if (part==='satin') {
      shadow=.18*fade((.087-y)/.07);
    } else if (part==='ribbon') {
      shadow=.21*fade(.45-.45*sin(TAU*(u+v*.6)))+.11*fade((.098-z)/.1);
    }
    const tone=clamp(shadow);
    rgb.set([1-.85*tone,1-tone,1-.48*tone].map(c=>Math.round(c*255)),3*i);
  }
  mesh.setAttribute('COLOR_0',doc.createAccessor().setType('VEC3').setArray(rgb)
    .setNormalized(true).setBuffer(root.listBuffers()[0]));
}
// One skin for all the panels; keep the names stable for the lighting
// atlas, hand envelope, release optimizer and the posed clearance tests.
root.listScenes()[0].setName('char_elaina_voile');
await doc.transform(prune({keepLeaves:true,keepAttributes:true,propertyTypes:[
  PropertyType.ACCESSOR, PropertyType.MATERIAL, PropertyType.TEXTURE, PropertyType.PRIMITIVE, PropertyType.MESH]}));
const meshes=root.listMeshes();
const prims=meshes.flatMap(m=>m.listPrimitives());
for (const n of [...keep, ...Object.keys(g.palette).map(m => 'voile_'+m)]) {
  if (!meshes.some(m=>m.getName()===n)) throw Error('Missing layer '+n);
}
const tris=prims.reduce((acc,p)=>acc+p.getIndices().getCount()/3,0);
const size=[0,1,2].map(i=>{
  const a=prims.map(p=>p.getAttribute('POSITION'));
  return +(max(...a.map(p=>p.getMax([])[i]))-min(...a.map(p=>p.getMin([])[i]))).toFixed(3);
});
const file='models/journey/elaina_voile.glb';
const install=process.argv.includes('--install');
const dest=install ? 'assets/'+file : (process.argv[2] || '.tmp/elaina_voile.glb');
if (tris>84000 || skin.listJoints().length>256) throw Error('Dress exceeds the mobile rig budget');
await io.write(dest,doc);
const bytes=statSync(dest).size;
console.log(dest,bytes,'bytes',tris,'triangles',size,'m',skin.listJoints().length,'joints');
if (install) {
  const patch={
    char_elaina_voile:{
      ...donor, file, bytes, tris, size,
      source: 'tools/costume/voile-dress.mjs on the project traveller rig ('+donor.file+').',
      author: 'Journey character team, with the wardrobe and drape contribution by Mortis77',
      meshes: meshes.map(m=>m.getName()), materials:root.listMaterials().map(m=>m.getName()),
      notes: 'Ankle-length cotton nightdress. Shared motions and face with dedicated post-IK skirt guides. No external prototype assets.',
      preload: false, voileDrape: true,
      // Godot does not import glTF joint extras. Share the authored values
      // with its pose modifier without a second copy of the cutting pattern.
      voileSections: guides.slice(1).map(([,name]) =>
        skin.listJoints()[g.joints.get(name)].getExtras().voileRing),
    },
    ui_outfit_voile:{
      file:'textures/ui/ui_outfit_voile.webp',type:'texture',size_px:[384,640],preload:false,
      license:'Original generated 2D wardrobe illustration for this game.',
      author:'Journey character team with OpenAI Image Gen',
      source:'Generated on transparent using this project’s ui_outfit_apprentice as the reference. No 3D render.',
    },
    ui_portrait_elaina_voile:{
      file:'textures/ui/ui_portrait_elaina_voile.webp',type:'texture',size_px:[320,400],preload:false,
      license:'Original generated 2D dialogue portrait for this game.',
      author:'Journey character team with OpenAI Image Gen',
      source:'Head-and-shoulders framing of the ui_outfit_voile artwork.',
    },
  };
  const dir=mkdtempSync(join(tmpdir(),'voile-'));
  try {
    const name=join(dir,'voile.json');
    writeFileSync(name,JSON.stringify(patch));
    execFileSync(process.execPath,['tools/manifest-patch.mjs',name,'--replace'],{stdio:'inherit'});
  } finally { rmSync(dir,{recursive:true,force:true}); }
}
