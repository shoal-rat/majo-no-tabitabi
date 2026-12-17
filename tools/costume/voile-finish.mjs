// Match the soft painted values in the turnaround while retaining the MMD
// maps, expression targets and real-time lights. Secondary UVs are fitted in
// bind space, so the shading follows a moving lock or limb without sliding.
import { texture } from './voile-fabric.mjs';

const clamp = v => Math.min(1, Math.max(0, v));
const ease = x => clamp(x) ** 2 * (3 - 2 * clamp(x));
const mix = (a,b,t) => a + (b-a)*t;
const bell = x => Math.exp(-x*x);
const stripe = x => .5 + .5 * Math.cos(x);

export async function tintPortrait(doc, mesh, strength) {
  const root = doc.getRoot();
  const part = name => mesh.listPrimitives().find(p => p.getMaterial()?.getName() === name);
  function shade(prim, tex, gain, fn) {
    const pos = prim.getAttribute('POSITION'), normal = prim.getAttribute('NORMAL');
    const uv = new Float32Array(pos.getCount() * 2), p = [], n = [];
    for (let i = 0; i < pos.getCount(); i++) {
      uv.set(fn(pos.getElement(i,p), normal.getElement(i,n)), 2*i);
    }
    prim.setAttribute('TEXCOORD_1', doc.createAccessor().setType('VEC2').setArray(uv).setBuffer(root.listBuffers()[0]));
    const mat = prim.getMaterial();
    mat.setEmissiveTexture(tex).setEmissiveFactor([1,1,1])
      .setExtension('KHR_materials_emissive_strength', strength.createEmissiveStrength().setEmissiveStrength(gain))
      .setExtras({ ...mat.getExtras(), skipCel: true });
    mat.getEmissiveTextureInfo().setTexCoord(1);
  }

  // Long silver locks have a soft crown highlight, an offset cluster of fine
  // glints and a little reflected light near the tips.
  const hair = await texture(doc, 'silver_locks', 512, 768, (u,v) => {
    const x = (u - .5) * .45, y = 1.73 - v * .74;
    const s = x + .008 * Math.sin(16 * y + 27 * x) * ease((1.62-y) / .30);
    const comb = s * 226 + 1.65 * Math.cos(70 * s + 6*y) + 8 * y;
    const strand = .044 * Math.cos(comb) + .035 * Math.cos(2.82 * comb + y * 10)
      + .023 * Math.cos(4.94 * comb - y * 7) + .020 * Math.cos(7.2 * comb);
    const light = .41 + .22 * ease((y - 1.12) / .52) - .095 * Math.sin(s * 18)
      + .28 * ease((y - 1.58) / .10) + .24 * bell((s+.091) / .022)
      + .07 * Math.cos(s * 93 - y*9) + .09 * ease((1.22-y)/.11);
    const arc = y - 1.582 - x*x * 1.7 - .005 * Math.cos(54*s);
    const flash = bell(arc / (.009 + .015 * stripe(comb))) * bell((s + .043) / .085);
    const g = light - .035 + strand * .85 + .76 * flash * (.07 + .93 * stripe(comb * 2.1 + s * 109));
    const tint = ease((g - .35) / .6);
    return [g * mix(.94,1,tint), g * .89, g * mix(1.12,1.02,tint)];
  });
  const locks = part('g_头发');
  locks.getMaterial().setBaseColorFactor([.18,.17,.21,1]);
  shade(locks, hair, 1.27, ([x,y]) => [.5 + x/.45,(1.73-y)/.74]);

  const tones = await texture(doc, 'warm_half_tones', 256, 8, u => {
    const t = .58 * ease(u) + .42 * ease((u-.29)/.39);
    return [mix(.30,.98,t), mix(.16,.68,t), mix(.144,.55,t)];
  });
  const body = part('g_身体');
  // The shoulder is sewn to an open contour. Evaluate the same light field
  // on both sides, including every shared vertex along that contour.
  const complexion = ([x,y,z], [nx,ny,nz]) => {
    const arm = ease((Math.abs(x)-.1)/.064) * ease((y-.81)/.10);
    const across = mix(nx, nx * .77 + Math.sign(x) * ny * .64, arm);
    const shade = .53 - .17 * across + .18 * nz + .1 * ny
      - .112 * Math.tanh(x * 19) - .18 * bell((y-.39)/.16);
    const shoulder = .66 - .092 * Math.tanh(x * 25) - .15 * ease((Math.abs(x)-.063)/.067)
      + .066 * Math.tanh(z*27) - .19 * bell((y-1.341+.14*Math.abs(x))/.011) * bell((Math.abs(x)-.046)/.039)
      - .42 * ease((y-1.345)/.064);
    const transition = ease((y-1.11)/.1) * (1-ease((Math.abs(x)-.11)/.069));
    return [clamp(mix(shade, shoulder, transition)) * .98 + .01,.5];
  };
  body.getMaterial().setBaseColorFactor([.15,.11,.10,1]);
  shade(body, tones, 1.57, complexion);
  const inset = root.listMeshes().find(m => m.getName() === 'shoulder_inset').listPrimitives()[0];
  inset.getMaterial().setBaseColorFactor([.13,.08,.065,1]);
  shade(inset, tones, 1.57, complexion);

  for (const [name, factor, base] of [
    ['g_脸', [1,.93,.92], [.28,.20,.19,1]],
    ['g_眼睛', [.56,.28,.39], [.27,.12,.19,1]],
    ['g_眼白', [.86,.79,.80], [.19,.18,.18,1]],
  ]) {
    const mat = part(name).getMaterial();
    if (name === 'g_脸') mat.setExtension('KHR_materials_emissive_strength', strength.createEmissiveStrength().setEmissiveStrength(1.34));
    mat.setEmissiveTexture(mat.getBaseColorTexture()).setEmissiveFactor(factor)
      .setBaseColorFactor(base).setExtras({ ...mat.getExtras(), skipCel: true });
  }
}
