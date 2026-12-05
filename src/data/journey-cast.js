// The journey's story cast: each person's model (story/episode-cast.js spawns them) and every anchor (JOURNEY_ANCHORS)
// the story puts them at. core/assets.js loads the ones standing near the save's position right after her own clothes,
// so the people around her are there when play starts.
import { JOURNEY_ANCHORS } from './journey-map.js';

export const CAST_ASSETS = {
  father: 'char_elaina_father',
  mother: 'char_elaina_mother',
  exam: 'char_exam_witch',
  fran: 'char_fran',
  saya: 'char_saya',
  innkeeper: 'char_innkeeper',
  // episode two as the novel tells it: journey-cast bodies recoloured per cel slot (CAST_TINT), as the roadside travellers are
  gateGuard: 'char_elaina_father',
  jeweller: 'char_elaina_father',
  clerk: 'char_elaina_mother',
  oldWitch: 'char_exam_witch',
  resident1: 'char_innkeeper',
  resident2: 'char_elaina_father',
  resident3: 'char_elaina_mother',
  roofFlyer: 'char_innkeeper',
  // episode three: the girl in the flower sea (a body of the apprentice's age, her clothes and hair set outright), the
  // two guards of 塔冠之国 in black, the young one again out of uniform, the walker in the rain, a bookstall keeper
  flowerGirl: 'char_saya',
  youngGuard: 'char_elaina_father',
  seniorGuard: 'char_elaina_father',
  brother: 'char_elaina_father',
  walker: 'char_innkeeper',
  bookseller: 'char_elaina_mother',
};
/** Cel slot recolours (gameplay/errands-npc.js paintActor rules: [regex source of slot names, colour multiplier]). */
export const CAST_TINT = {
  gateGuard: [['coat', 0x5d6f9a], ['blouse|collar', 0xe9e2d2], ['skirt', 0x3f4656], ['Hair', 0x7a6a5a]],
  jeweller: [['coat', 0x7d5a8a], ['blouse|collar', 0xf0e6cf], ['skirt', 0x4a3c4e], ['Hair', 0xb8b0a6]],
  clerk: [['skirt|sash', 0x8a3f4a], ['blouse|collar', 0xf6efe2], ['Hair', 0x6a5040]],
  oldWitch: [['coat|hat$|hatUnder|hatEdge|skirt|lining', 0x5f5866], ['Hair', 0xefeae2], ['hatRibbon|accent', 0x9a8a5a]],
  resident1: [['skirt|sash', 0x7f9a74], ['blouse|collar', 0xefe6d4], ['Hair', 0xb89a74]],
  resident2: [['coat', 0x8a6a48], ['blouse|collar', 0xe2d8c4], ['skirt', 0x5a5248], ['leather', 0x6a5a4a]],
  resident3: [['skirt|sash', 0x6f86a8], ['blouse|collar', 0xf2ebdc], ['Hair', 0x4a3a30]],
  roofFlyer: [['skirt|sash', 0xa86a4a], ['blouse|collar', 0xf0e8d8], ['Hair', 0x5a4434]],
  // the flower girl: every slot of her own (her clothes and hair are then set outright, CAST_SET / CAST_HAIR)
  flowerGirl: [['.', 0xffffff]],
  youngGuard: [['coat|skirt', 0x2c2c33], ['blouse', 0x4a4a52], ['collar', 0xb9b2a4], ['leather', 0x3a3430], ['Hair', 0x6a5444]],
  seniorGuard: [['coat|skirt', 0x2f2f36], ['blouse', 0x4d4c54], ['collar', 0xc4bca8], ['leather', 0x3a3430], ['Hair', 0x9a9088]],
  brother: [['coat', 0x8a7458], ['blouse|collar', 0xe6dcc8], ['skirt', 0x5a5246], ['Hair', 0x6a5444]],
  walker: [['skirt|sash|edge', 0x6a6e72], ['blouse|collar', 0x8a8c8e], ['Hair', 0x5a5a5a]],
  bookseller: [['skirt|sash', 0x6f5a7a], ['blouse|collar', 0xefe6d6], ['Hair', 0x8a6a4a]],
};
/** Hair colours set outright (episode-cast.js hair()): the old witch's grey cannot come from a tint of red. */
export const CAST_HAIR = { oldWitch: 0xd6d2ca, flowerGirl: 0xc29466 };
/** Clothes set outright (a tint cannot lighten the apprentice's dark coat into the flower girl's pale dress). */
export const CAST_SET = { flowerGirl: [['coat|lining|edge', 0xeae4d0], ['skirt', 0xd8e3c4], ['blouse|collar', 0xf7f2e6], ['sash|accent|leather', 0xc85a5e], ['stockings', 0xf1ebe0]] };
/** Cast members who ride a broom in their scenes (episode-cast.js gives them one). */
export const CAST_FLYERS = ['saya', 'fran', 'roofFlyer'];
// keep in step with episode-cast.js homes(): a missing anchor only costs a later load, never a wrong placement
const CAST_PLACES = {
  father: ['home', 'farewell'],
  mother: ['home', 'farewell'],
  exam: ['townWitch'],
  fran: ['franDoor', 'franLesson', 'franTrial'],
  saya: ['gate', 'roof', 'innDesk', 'innRoom', 'practice'],
  innkeeper: ['shop'],
  gateGuard: ['gateGuard'],
  jeweller: ['jeweller'],
  clerk: ['grandInn'],
  oldWitch: ['oldWitch'],
  resident1: ['resident1'],
  resident2: ['resident2'],
  resident3: ['resident3'],
  roofFlyer: ['market'],
  flowerGirl: ['flowerGirl'],
  youngGuard: ['youngGuard'],
  seniorGuard: ['seniorGuard'],
  brother: ['brother'],
  walker: ['walker'],
  bookseller: ['bookstall'],
};

/** Models of the cast members who can stand within `r` metres of (x, z), nearest first. */
export function castNear(x, z, r = 450) {
  const out = [];
  for (const [who, places] of Object.entries(CAST_PLACES)) {
    let d = Infinity;
    for (const p of places) { const a = JOURNEY_ANCHORS[p]; if (a) d = Math.min(d, Math.hypot(a.x - x, a.z - z)); }
    if (d <= r) out.push([d, CAST_ASSETS[who]]);
  }
  return out.sort((a, b) => a[0] - b[0]).map((e) => e[1]).filter((a, i, l) => l.indexOf(a) === i);
}
