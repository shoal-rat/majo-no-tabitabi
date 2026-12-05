// Episode three's deep wood (2026-12): the broadleaf forest she flies UNDER, its canopy closed overhead, with the flower
// sea in a clearing at its east end. Planted with the world's own tree models (flora/procgen.js) by these rules, not by
// the generic stands (forest-stands.js gave up its ellipse here). The structure borrows from two real forests
// (docs/api/story.md "Episode three: places and what they borrow"):
//   · the west half reads as a young beech high forest (the Hallerbos, Belgium): one storey of tall, evenly aged trees
//     whose crowns meet, so the floor is shaded and almost bare; spring flowers carpet it in patches where light gets in;
//   · the east half as mixed old growth (Białowieża): big oaks over a shade-tolerant middle storey (hornbeam, lime),
//     fallen trunks with moss, and low side branches;
//   · the edge thins the way a wood meets open land: closed interior → a shrub belt → a fringe of tall herbs → meadow.
// Spacing and sizes are RELATIVE (denser, taller, sparser), set from photos and the terrain: no sourced figure fixed them.
// The flight lane (DEEPWOOD.lane) stays clear of trunks and of the middle storey, so the canopy closes over it but she can
// weave through below.
import { mulberry32, noise2, smoothstep } from '../../core/util.js';
import { DEEPWOOD, FLOWER_SEA } from '../../data/journey-map.js';

const { x: CX, z: CZ, rx: RX, rz: RZ, angle: ANG } = DEEPWOOD;
const CS = Math.cos(ANG), SN = Math.sin(ANG);
/** 0 at the wood's centre, 1 on its edge (elliptical). */
export function deepwoodEllipse(x, z) {
  const dx = x - CX, dz = z - CZ;
  return Math.hypot((dx * CS + dz * SN) / RX, (dz * CS - dx * SN) / RZ);
}
/** -1 at the west end, +1 at the east end (along the long axis). */
const along = (x, z) => ((x - CX) * CS + (z - CZ) * SN) / RX;
/** Distance (m) to the flight lane under the canopy. */
export function laneDist(x, z) {
  const L = DEEPWOOD.lane;
  let best = 1e9;
  for (let i = 0; i + 1 < L.length; i++) {
    const [ax, az] = L[i], [bx, bz] = L[i + 1];
    const ux = bx - ax, uz = bz - az, len2 = ux * ux + uz * uz;
    const k = Math.max(0, Math.min(1, ((x - ax) * ux + (z - az) * uz) / len2));
    best = Math.min(best, Math.hypot(x - ax - ux * k, z - az - uz * k));
  }
  return best;
}
/** True inside the wood (its edge belt included). */
export const inDeepwood = (x, z, pad = 0) => deepwoodEllipse(x, z) < 1.05 + pad / Math.min(RX, RZ);
const meadowDist = (x, z) => Math.hypot(x - FLOWER_SEA.x, z - FLOWER_SEA.z) - FLOWER_SEA.r;

/**
 * plant(key, x, z, size, tones, tilt?, mineral?) is flora/scatter.js plant(); tones = its palettes
 * { crowns: { green, … }, petals, undergrowth, stone, bluebell, shrub }.
 */
export function plantDeepwood(world, plant, tones) {
  const pitch = 3.7;
  const beechKeys = ['beech', 'beech', 'broad4'];
  const oakKeys = ['broad3', 'oak', 'broad3'];
  const midKeys = ['broad2', 'broad5'];
  const x0 = CX - RX * 1.15, x1 = CX + RX * 1.15, z0 = CZ - RX * 0.8, z1 = CZ + RX * 0.8;
  for (let j = Math.floor(z0 / pitch); j * pitch < z1; j++) {
    for (let i = Math.floor(x0 / pitch); i * pitch < x1; i++) {
      const rnd = mulberry32(Math.imul(i + 4127, 73856093) ^ Math.imul(j - 911, 19349663) ^ 0x5eed3);
      const x = (i + 0.1 + 0.8 * rnd()) * pitch + 1.6 * noise2(i * 0.15, j * 0.15);
      const z = (j + 0.1 + 0.8 * rnd()) * pitch + 1.6 * noise2(i * 0.15 + 51, j * 0.15 - 7);
      const e = deepwoodEllipse(x, z) + 0.12 * noise2(x * 0.02 + 5, z * 0.02 - 3);
      if (e > 1.06) continue;
      const md = meadowDist(x, z) + 4 * noise2(x * 0.05, z * 0.05);
      if (md < 0) continue;
      const lane = laneDist(x, z);
      const u = along(x, z);
      const mixed = smoothstep(-0.25, 0.25, u + 0.15 * noise2(x * 0.01, z * 0.01));   // 0 beech (west) .. 1 mixed (east)
      const edge = Math.min(1 - smoothstep(0.84, 1.02, e), smoothstep(0, 16, md));      // 1 deep inside .. 0 at a margin
      const gap = smoothstep(0.32, 0.62, noise2(x * 0.03 - 17, z * 0.03 + 23));          // windthrow gaps: light reaches the floor
      // ---- the margins: a shrub belt, then tall herbs (no trees in the outer belt)
      if (edge < 0.35) {
        if (lane < 3.5) continue;
        const r = rnd();
        if (edge > 0.12 && r < 0.55) plant(r < 0.3 ? 'bush1' : r < 0.45 ? 'bush3' : 'hawthorn', x, z, 0.8 + rnd() * 0.6, tones.shrub);
        else if (r < 0.8) plant(rnd() < 0.6 ? 'fern1' : 'flower1', x, z, 0.7 + rnd() * 0.5, rnd() < 0.6 ? tones.undergrowth : tones.petals);
        continue;
      }
      // ---- trees: one closed storey; in the mixed half, oaks above and a middle storey below
      const keep = (0.93 - 0.35 * gap) * (0.55 + 0.45 * edge);
      if (rnd() > keep) {
        // the floor where a tree is missing: bluebells in the beech half's light, mossy fallen trunks in the old growth
        if (lane > 3 && rnd() < 0.5) {
          if (mixed > 0.5 && rnd() < 0.45) plant('logMoss', x, z, 0.9 + rnd() * 0.7, tones.stone, 0.1, true);
          else if (gap > 0.3 && mixed < 0.6) plant('flower1', x, z, 0.55 + rnd() * 0.3, tones.bluebell);
          else plant('fern1', x, z, 0.6 + rnd() * 0.5, tones.undergrowth);
        }
        continue;
      }
      if (lane < 4.6) continue;                                   // trunks keep off the lane
      const r = rnd();
      if (mixed > 0.5 && r < 0.28 && lane > 8.5) {
        // the middle storey (hornbeam, lime): low crowns, kept well back from the lane
        plant(midKeys[(rnd() * midKeys.length) | 0], x, z, 1.1 + rnd() * 0.55, tones.crowns.green);
      } else if (mixed > 0.5 && r < 0.62) {
        plant(oakKeys[(rnd() * oakKeys.length) | 0], x, z, 2.2 + rnd() * 0.7, tones.crowns.green);
      } else {
        plant(beechKeys[(rnd() * beechKeys.length) | 0], x, z, 2.3 + rnd() * 0.6, tones.crowns.green);
      }
      if (rnd() < 0.18 && lane > 3) plant(mixed > 0.5 ? 'fern1' : 'fern2', x + (rnd() - 0.5) * 3, z + (rnd() - 0.5) * 3, 0.55 + rnd() * 0.4, tones.undergrowth);
    }
  }
}
