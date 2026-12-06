// The monthly paper of the 魔法统合协会 (episode three's last scene, story/flowers-beats.js): one printed sheet over the
// paused world. Masthead, issue line, the month's passers with their own short notes; Saya's entry comes last and is
// marked. show() resolves when the reader puts it down (Enter / Space / E / Esc or a click after a moment).
import { G } from '../core/game.js';
import { t, raw } from '../core/i18n.js';
import { K, el, tel, hintLine, pushModal, popModal, enterMenuMode, leaveMenuMode, sfx, codeLabel } from './dom.js';
import { addCss } from './style.js';

addCss(`
.mv-news { pointer-events: auto; display: flex; align-items: center; justify-content: center; background: rgba(8,10,18,.55); opacity: 0; transition: opacity .6s; }
.mv-news.on { opacity: 1; }
.np-sheet { position: relative; width: 640u; max-height: 86%; overflow: hidden; box-sizing: border-box; padding: 30u 40u 26u; color: #2a2419;
  background: linear-gradient(180deg, #f3ead6, #e9dcc0); box-shadow: 0 18u 48u rgba(0,0,0,.55), inset 0 0 60u rgba(120,96,60,.18); transform: rotate(-1.2deg) translateY(10u); transition: transform .8s; }
.mv-news.on .np-sheet { transform: rotate(-1.2deg); }
.np-mast { text-align: center; font: 700 40u/1.15 var(--fd); letter-spacing: .32em; margin-right: -.32em; border-bottom: 3u double #4a3f2c; padding-bottom: 8u; }
.np-issue { display: flex; justify-content: center; font: 400 12.5u/1.8 var(--fb); letter-spacing: .1em; border-bottom: 1u solid #6a5c44; margin-bottom: 16u; color: #4d4330; }
.np-sec { font: 700 18u/1.4 var(--fd); letter-spacing: .24em; margin: 0 0 12u; }
.np-ent { padding: 9u 0 10u; border-bottom: 1u dashed rgba(74,63,44,.35); }
.np-ent .nm { font: 700 17u/1.4 var(--fd); letter-spacing: .1em; }
.np-ent .fr { font: 400 12.5u/1.4 var(--fb); color: #5d5240; margin-left: 10u; }
.np-ent .nt { font: 400 14u/1.75 var(--fb); margin-top: 3u; text-indent: 2em; }
.np-ent.mark { background: linear-gradient(90deg, rgba(196,160,80,.22), rgba(196,160,80,0)); border-left: 3u solid #a8803a; padding-left: 12u; margin-left: -15u; border-bottom: none; }
.np-go { margin-top: 14u; text-align: center; font: 400 12.5u/22u var(--fb); color: #5d5240; letter-spacing: .12em; }
`);

export function createNewspaper(host) {
  let open = null;
  function show() {
    if (open) return open;
    open = new Promise((resolve) => {
      enterMenuMode();
      const R = el('div', 'layer mv-news', host);
      const S = el('div', 'np-sheet', R);
      tel('div', 'np-mast', S, 'story.paper.masthead');
      const is = el('div', 'np-issue', S);
      tel('span', '', is, 'story.paper.issue');
      tel('div', 'np-sec', S, 'story.paper.section');
      const entry = (e, mark) => {
        const d = el('div', 'np-ent' + (mark ? ' mark' : ''), S);
        const h = el('div', '', d);
        el('span', 'nm', h, e.name); el('span', 'fr', h, e.from);
        el('div', 'nt', d, '“' + e.note + '”');
      };
      for (const e of raw('story.paper.others') || []) entry(e, false);
      const saya = raw('story.paper.saya');
      if (saya) entry(saya, true);
      const go = el('div', 'np-go', S);
      hintLine(go, 'story.paper.close', { key: codeLabel('Enter') });
      sfx('ui_page');
      let age = 0, done = false;
      const modal = {
        el: R,
        update(rdt) {
          age += rdt;
          if (age > 0.8 && (K.confirm() || K.cancel())) finish();
          K.eat();
        },
      };
      R.addEventListener('click', () => { if (age > 0.8) finish(); });
      function finish() {
        if (done) return;
        done = true;
        popModal(modal);
        sfx('ui_select');
        R.classList.remove('on');
        setTimeout(() => { R.remove(); leaveMenuMode(true); open = null; resolve(); }, 600);
      }
      pushModal(modal);
      requestAnimationFrame(() => requestAnimationFrame(() => R.classList.add('on')));
    });
    return open;
  }
  return { show, get isOpen() { return !!open; } };
}
