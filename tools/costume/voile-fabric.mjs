// Cloth-only UVs for the fitted bodice and skirt. The reference is a front / profile /
// back turnaround. Resample the value of the painted folds in the unobstructed panels,
// not the figure. Continue the gathers procedurally under the hair, sash and arms.
// All coordinates below refer to the 2047 x 1152 source drawing. The GLB is self-contained.
import sharp from 'sharp';

const TAU = Math.PI * 2;
const mix = (a, b, t) => a + (b - a) * t;
const clamp = t => Math.max(0, Math.min(1, t));
const smooth = t => clamp(t) ** 2 * (3 - 2 * clamp(t));
const wave = x => .5 + .5 * Math.cos(x);
const bell = x => Math.exp(-x * x);
const srgb = x => Math.round(255 * (x < .0031308 ? 12.92 * clamp(x) : 1.055 * clamp(x) ** (1 / 2.4) - .055));

export async function texture(doc, name, width, height, color) {
  const pixels = Buffer.alloc(width * height * 4);
  for (let j = 0; j < height; j++) {
    for (let i = 0; i < width; i++) {
      const rgb = color((i + .5) / width, (j + .5) / height);
      const p = (j * width + i) * 4;
      pixels[p+3] = Math.round(255 * clamp(rgb[3] ?? 1));
      for (let k = 0; k < 3; k++) pixels[p + k] = srgb(rgb[k]);
    }
  }
  const image = await sharp(pixels, { raw: { width, height, channels: 4 } }).png().toBuffer();
  return doc.createTexture(name).setImage(image).setMimeType('image/png');
}

export async function weave(doc, reference) {
  const { data, info } = await sharp(reference).removeAlpha().raw().toBuffer({ resolveWithObject: true });
  if (Math.abs(info.width / info.height - 16 / 9) > .01) throw Error('Expected the landscape three-view reference');
  function value(x, y) {
    const u = x * info.width / 2047, v = y * info.height / 1152;
    const k = (Math.floor(v) * info.width + Math.floor(u)) * 3 + 1, stride = info.width * 3;
    return mix(mix(data[k], data[k + 3], u % 1), mix(data[k + stride], data[k + stride + 3], u % 1), v % 1);
  }
  // Warm pearl highlights and cooler half-tones, with room for the in-game key light.
  function ivory(g) {
    const s = clamp((g - 185) / 57);
    const light = Math.max(.045, Math.min(1, .193 * Math.exp((g - 191) / 31)));
    return [light, light * mix(.87, .95, s), light * mix(.98, .88, s)];
  }

  const bodice = await texture(doc, 'gathered_satin', 1024, 256, (u, v) => {
    const a = u * TAU, x = Math.sin(a), c = Math.cos(a);
    const w = Math.abs(x), f = Math.min(1, w / .72);
    const y = mix(349 - f * 36, 406 + 4 * w * w, v);
    const dx = x * (74 - 9 * smooth((y - 360) / 48));
    const side = 220 - 8 * x + 20 * c + 8 * Math.cos(10 * a - 3 * v) -
      13 * Math.pow(wave(32 * a + 3 * v), 3) + 13 * wave(20 * a - 5 * v) - 9 * bell((v - .81) / .08);
    const clear = smooth((c - .18) / .28) * (1 - smooth((Math.abs(dx) - 31) / 14) * smooth((350 - y) / 13));
    const here = value(532 + dx, y);
    const folds = here + .37 * (2*here - value(532 + dx, y-1.5) - value(532 + dx, y+1.5));
    let g = mix(side, folds, clear);
    // Centre stitching, the curved under-bust seam and narrow rolled top edge.
    if (c > 0) {
      g += (23 * bell(dx / 2.6) - 41 * bell(dx / .8)) * (.72 + .28 * Math.cos(y * .89));
      g -= 20 * bell((y - 374 - 18 * w) / .7) * smooth(c * 4);
      const tie = Math.cos((y - 349) * .94 + 5 * w);
      g += (12 * tie - 12 * Math.sin(y * .80 - 8 * w)) * Math.exp(-w * 5);
      g += 30 * bell((Math.abs(dx) - 2.1 - .50 * tie) / .8) - 21 * bell(dx / 1.1);
    } else {
      g += (26 * Math.cos(55 * a + v * 4) - 9) * Math.exp(-v * 9);
      g += (10 * Math.cos(33 * a - 6 * v) - 7) * smooth((v - .48) / .35) - 4 * bell((v - .68 - .04 * x) / .018);
    }
    g += 18 * bell((v - .039) / .016) - 41 * bell((v - .01) / .01) - 34 * bell((v - .075) / .010);
    return ivory(g);
  });

  const skirt = await texture(doc, 'pressed_pleats', 1024, 768, (u, v) => {
    const a = u * TAU, c = Math.cos(a), front = c >= 0;
    const x = Math.sin(a) * (front ? 1 : -1), w = Math.abs(x);
    const y = mix(front ? 423 + 6 * w : 444, 870, v);
    // Stop at the lining, then continue those last folds straight down in the veil.
    const sy = Math.min(y, 735 + Math.max(0, y - 735) * .1);
    const t = (sy - (front ? 423 : 444)) / (front ? 447 : 426);
    const dx = x * (64 + (front ? 102 : 97) * t + 13 * (1 - Math.exp(-t * 10)) * (1 - t));
    const cx = (front ? 532 : 1505) + dx;
    let g = value(cx, sy);
    g += .52 * (2*g - value(cx-1.4,sy) - value(cx+1.4,sy));
    // No trace of the drawn bow in the fabric: the real tie stands proud and casts its own shadow.
    if (front && sy < 558 && Math.abs(dx) < 41) {
      const mask = smooth((22 + 16 * smooth((471 - sy) / 14) - Math.abs(dx)) / 5) * smooth((558 - sy) / 12);
      g = mix(g, 229 - 18 * x - 25 * wave(44 * a - v * 6) + 10 * Math.cos(17 * a), mask);
    }
    // In profile the front panel catches the light, and falls into cool shade
    // behind the arm. Carry that diagonal fold around the sides of the mesh.
    const turn = c + .18 - v * .26;
    const side = 205 + 39 * smooth((turn + .16) / .37)
      + 6 * Math.cos(12 * a + v * 2) - 12 * bell((turn + .23) / .075)
      - 14 * wave(16 * a - v) ** 4 + 14 * Math.cos(44 * a + v * 7) * Math.exp(-7 * v);
    g = mix(side, g, smooth((Math.abs(c) - (front && x > 0 ? .34 : .52)) / .26));
    const flute = Math.abs(x) - mix(.43, .15, smooth((v+.24)/1.24));
    g += (8 * bell((flute+.020)/.015) - 20 * bell(flute/.007)) * smooth(v) * Math.abs(c);
    g += (10 * Math.cos(31 * a - 3*v) - 9 * wave(43 * a + v) ** 5) * smooth((v-.62)/.22);
    g += 8 * Math.cos(10 * a + .3 * v) * smooth(v) - 13 * Math.exp(-v * 38);
    g += 15 * bell((v - .993) / .004) - 38 * bell((v - .999) / .0016);
    const rgb = ivory(g);
    const cool = smooth((.04 - turn) / .35) * smooth((.95 - Math.abs(c)) / .31);
    // A denser weave at the lining edge makes the transition to tulle gradual.
    const alpha = .72 + .28 * bell((v - .794) / .071) - .20 * smooth((v - .83) / .14);
    return [rgb[0] * (1 - .04 * cool), rgb[1], rgb[2] * (1 + .10 * cool), alpha];
  });

  const ribbon = await texture(doc, 'lilac_satin', 128, 128, (u, v) => {
    const edge = Math.min(u, 1-u);
    const g = (.62 + .20 * Math.cos(TAU * v) + .18 * wave(3 * TAU * v)) *
      (.17 + .83 * smooth(edge / .12) + .62 * bell((u - .22) / .13) - .10 * u);
    return [g, g * .628, g * 1.08];
  });
  const rolled = await texture(doc, 'rolled_edge', 512, 32, (u,v) => {
    const g = (.94 - .29 * wave(TAU * (10*u + .4))) * (1 - .925 * smooth((v-.41)/.30));
    return [g, g*.95, g*.93];
  });
  return { bodice, skirt, ribbon, rolled };
}
