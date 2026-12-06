import { G } from '../core/game.js';
import { t, raw } from '../core/i18n.js';
import { CROWN } from '../data/journey-map.js';

export function makeQuests(S) {
  const talk = (id, npc, anchor = id, options = {}) => ({ id, npc, anchor, action: 'talk', ...options });
  const at = (anchor, radius) => S.near(S.anchor(anchor), radius);
  const seen = (id) => ({ id, anchor: id, prompt: id, action: 'object' });
  const wind = { spells: { wind: 1 }, abilities: { broom: true, guard: true } };
  const magic = { spells: { wind: 1, water: 1, fire: 1, ice: 1 }, abilities: { broom: true, guard: true } };
  const step = (s) => ({ ...s, target: (c) => S.beats?.targets?.(c) || [S.target(c.step)] });
  const step3 = (s) => ({ ...s, target: (c) => S.flowers?.targets?.(c) || [S.target(c.step)] });
  const count = (m) => (m ? Object.keys(m).length : 0);
  return {
    apprentice: {
      main: true,
      chapter: 0,
      next: 'mages',
      steps: [
        { ...seen('book'), grant: wind },
        talk('refusal', 'exam', 'townWitch'),
        talk('request', 'fran', 'franDoor'),
        { ...seen('chores'), anchor: 'franLesson' },
        talk('invitation', 'fran', 'franLesson'),
        {
          id: 'storm',
          anchor: 'franTrial',
          progress: (c) => [c.vars.evaded || 0, 2],
          check: (c) => c.vars.evaded >= 2 || c.vars.stormHits >= 3,
        },
        talk('honest', 'fran', 'franTrial', { grant: magic }),
        {
          id: 'practice',
          anchor: 'franTrial',
          progress: (c) => [c.vars.stars || 0, 3],
          check: (c) => c.vars.stars >= 3,
        },
        {
          id: 'duel',
          anchor: 'franTrial',
          check: (c) => !!c.vars.franResult && !!G.state.flags.majo_trial_lake && !S.finale.active,
        },
        // Fran's last lesson: the small forms of thunder and earth. The charged (tier-2) forms are not hers to give:
        // a witch finds them on the road, one page per element (src/gameplay/wilds-pages.js, 残页试炼)
        talk('invest', 'fran', 'franTrial', { grant: { spells: { earth: 1, thunder: 1 }, flags: ['majo_named', 'majo_brooch'] } }),
        talk('promise', 'mother', 'farewell', {
          done: () => G.ui?.banner?.(t('story.ui.next'), t('story.ui.road')),
        }),
      ].map(step),
    },
    mages: {
      main: true,
      chapter: 1,
      prev: 'apprentice',
      next: 'flowers',
      steps: [
        {
          id: 'lake',
          travel: true,
          anchor: 'lakeCrossing',
          check(c) {
            if (!c.vars.overLake && G.player.onBroom && at('lakeCrossing', 86)) {
              c.vars.overLake = true;
              G.journeyWeather.beginEclipse();
              G.ui?.toast?.(t('story.ui.observe'), { icon: 'sun', dur: 5 });
              S.save();
            }
            return c.vars.overLake && G.state.flags.journey_eclipse_peak;
          },
        },
        { id: 'wilds', travel: true, anchor: 'wilds', check: () => G.player.onBroom && at('wilds', 115) },
        {
          id: 'gate',
          travel: true,
          anchor: 'gate',
          check: () => {
            const a = S.anchor('gate'),
              p = G.player.pos;
            return (
              // the great gate's arch is 13 m wide and 22.5 m high (data/city-life.js GATE)
              G.player.onBroom && Math.abs(p.x - a.x) < 6 && Math.abs(p.z - a.z) < 8 && p.y < a.y + 21
            );
          },
        },
        talk('guard', 'gateGuard', 'gateGuard'),
        { ...seen('signs'), grant: { flags: ['majo_signs'] } },
        {
          id: 'roofs',
          anchor: 'roof',
          progress: (c) => [S.beats.count(c.vars.signs), 4],
          check: (c) => S.beats.count(c.vars.signs) >= 4,
        },
        {
          id: 'collision',
          anchor: 'roof',
          check: (c) => {
            if (
              !S.busy &&
              G.player.onBroom &&
              at('roof', 18) &&
              Math.abs(G.player.pos.y - S.anchor('roof').y - 4) < 11.5
            )
              S.crash(c);
            return false;
          },
        },
        { ...seen('repair') },
        talk('heal', 'saya', 'roof', { prompt: 'heal' }),
        talk('inquire', 'innkeeper', 'shop'),
        talk('jeweller', 'jeweller'),
        talk('grandInn', 'clerk', 'grandInn', { hour: 'dusk' }),
        { ...seen('roofWindow'), anchor: 'innRoof', hour: 'dusk' },
        talk('lodge', 'saya', 'innDesk', { hour: 'dusk' }),
        {
          id: 'search',
          anchor: 'roof',
          hour: 'night',
          progress: (c) => [S.beats.count(c.vars.spots), 4],
          check: (c) => S.beats.count(c.vars.spots) >= 4,
        },
        talk('searchEnd', 'saya', 'roof', { hour: 'night' }),
        talk('room', 'saya', 'innRoom', { hour: 'night' }),
        talk('teach', 'saya', 'practice', { hour: 'morning' }),
        {
          id: 'course',
          anchor: 'practice',
          hour: 'morning',
          progress: (c) => [c.vars.rings || 0, 5],
          check: (c) => c.vars.rings >= 5,
          done: () => G.dialogue.play('lesson2', { npc: 'saya' }),
        },
        {
          id: 'stopStart',
          anchor: 'practice',
          hour: 'morning',
          progress: (c) => [c.vars.stops || 0, 2],
          check: (c) => c.vars.stops >= 2,
          done: () => G.dialogue.play('lesson3', { npc: 'saya' }),
        },
        {
          id: 'letGo',
          anchor: 'practice',
          hour: 'morning',
          progress: (c) => [c.vars.drops || 0, 2],
          check: (c) => c.vars.drops >= 2,
        },
        talk('praise', 'saya', 'practice', { hour: 'morning' }),
        { id: 'bottle', anchor: 'bottle', hour: 'morning', check: (c) => !!c.vars.rattled && !S.busy },
        talk('wrists', 'saya', 'practice', { hour: 'morning' }),
        {
          id: 'residents',
          anchor: 'market',
          hour: 'afternoon',
          progress: (c) => [S.beats.count(c.vars.asked), 3],
          check: (c) => S.beats.count(c.vars.asked) >= 3 && !S.busy,
        },
        talk('clue', 'oldWitch', 'oldWitch', { hour: 'afternoon', grant: { flags: ['majo_coin'] } }),
        talk('return', 'saya', 'innRoom', { hour: 'night' }),
        talk('hat', 'saya', 'innRoom', { prompt: 'hat', hour: 'night', grant: { flags: ['majo_brooch', 'majo_brooch_returned', 'majo_saya_hat'] } }),
        talk('lastNight', 'saya', 'innRoom', { hour: 'night' }),
        talk('depart', 'saya', 'gate', { hour: 'morning' }),
      ].map(step),
      // the parting at the gate closes episode two (majo_finished: her wardrobe is hers again); the credits wait for the
      // end of episode three, which starts at once (next)
      onComplete(c, skipped) {
        S.grant({ flags: ['majo_finished'] });
        if (!skipped) G.ui?.banner?.(t('story.ui.ep2end'), t('story.ui.ep2next'));
      },
    },
    // Episode three, from the novel's second chapter (story/flowers-beats.js stages it; docs/api/story.md "Episode three")
    flowers: {
      main: true,
      chapter: 2,
      prev: 'mages',
      steps: [
        { id: 'woods', travel: true, anchor: 'woodEdge', hour: 'morning', check: () => !S.busy && at('woodEdge', 34), done: () => S.flowers?.enterWood() },
        {
          id: 'canopy',
          anchor: 'woodEdge',
          progress: (c) => [count(c.vars.glints), 4],
          check: (c) => count(c.vars.glints) >= 4 && !S.busy,
          done: () => G.dialogue.play('canopyDone'),
        },
        { id: 'snag', anchor: 'snag', check: (c) => !!c.vars.freed && !S.busy },
        { id: 'meadow', anchor: 'meadow', check: (c) => !!c.vars.seen && !S.busy },
        talk('girl', 'flowerGirl', 'flowerGirl', { grant: { flags: ['majo_bouquet'] } }),
        {
          id: 'crown',
          travel: true,
          anchor: 'crownGate',
          hour: 'afternoon',
          // at the north gate, or over the wall straight into the town (the guards are met at the gate all the same)
          check: () => !S.busy && (at('crownGate', 22) || S.near(CROWN, CROWN.r + 4)),
        },
        talk('stopped', 'youngGuard', 'youngGuard', { hour: 'afternoon' }),
        talk('contraband', 'seniorGuard', 'seniorGuard', { hour: 'afternoon', grant: { flags: ['majo_crown'] } }),
        {
          id: 'tour',
          anchor: 'crownGate',
          hour: 'afternoon',
          progress: (c) => [count(c.vars.spots), 3],
          check: (c) => count(c.vars.spots) >= 3 && !S.busy,
        },
        { ...seen('inn'), anchor: 'crownBed', prompt: 'rest', hour: 'night' },
        talk('dawnGate', 'seniorGuard', 'seniorGuard', { hour: 'dawn' }),
        { id: 'grey', travel: true, anchor: 'flowerGirl', hour: 'morning', check: (c) => !!c.vars.arrived && !S.busy },
        { ...seen('field'), anchor: 'flowerGirl', prompt: 'look', hour: 'morning' },
        { id: 'rain', travel: true, anchor: 'walker', check: (c) => !!c.vars.passed && !S.busy },
        talk('paper', 'bookseller', 'bookstall'),
      ].map(step3),
      // half a year on, the paper read: the epilogue, the credits (once, here: the web edition is a trial of episodes one
      // to three) with the way to the desktop client on the last card, then free travel
      onComplete(c, skipped) {
        S.grant({ flags: ['majo_paper'] });
        const banner = () => G.ui?.banner?.(t('story.ui.end'), t('story.ui.paths', { journal: G.input?.keyLabel?.('journal') || 'J' }));
        if (skipped || !G.ui?.showEnding) return banner();
        const session = S.session;
        setTimeout(async () => {
          if (session !== S.session) return;
          try { await G.ui.showEnding({ lines: raw('story.ui.epilogue') || [], download: true }); }
          catch (e) { G.reportError('story:ending', e); }
          if (session !== S.session) return;
          if (G.mode === 'ending') G.setMode('play');
          banner();
          S.save();
        }, 1200);
      },
    },
  };
}
