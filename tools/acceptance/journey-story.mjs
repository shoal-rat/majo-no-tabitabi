// Walk the web edition's three episodes in a private browser (title → episode one → episode two → episode three →
// credits), reload a real save, and check both outcomes of Fran's field trial; then a save from before episode three
// (episode two done) is offered the new episode on load. Use MV_JOURNEY_QA to choose the screenshot/report directory.
// --mobile: the phones' tier (quality=mobile: people's models on demand and let go again, smaller caches).
import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build, serveGame } from '../../build.mjs';
import { launch, TMP } from '../cdp.mjs';
import { clientDownloadUrl } from '../../src/data/client-download.js';

const testDir = path.dirname(fileURLToPath(import.meta.url));
const output = path.resolve(process.env.MV_JOURNEY_QA || path.join(TMP, 'journey-story'));
await fs.mkdir(output, { recursive: true });
const bundle = await build({});
if (!bundle.ok) throw new Error(bundle.errors);
const { url, server } = await serveGame({ getBuild: async () => bundle });
let page;
let failed = false;
try {
  page = await launch({ width: 1440, height: 810 });
  const clock = await fs.readFile(path.join(testDir, '../trailer/clock.js'), 'utf8');
  const drive = await fs.readFile(path.join(testDir, 'journey-story-input.js'), 'utf8');
  await page.send('Page.addScriptToEvaluateOnNewDocument', { source: clock });
  page.on('Runtime.consoleAPICalled', (message) => {
    const line = message.args.map((a) => a.value ?? a.description).join(' ');
    if (message.type === 'error' || line.startsWith('[episode]')) console.log(line.slice(0, 680));
  });
  const base = url + '?quality=' + (process.argv.includes('--mobile') ? 'mobile' : 'medium') + '&pr=1&mute=1&dynres=0';
  async function waitFor(expression) {
    const deadline = Date.now() + 150000;
    while (!(await page.evaluate(expression))) {
      if (Date.now() > deadline) throw new Error('Timed out waiting for ' + expression);
      await new Promise((resolve) => setTimeout(resolve, 120));
    }
  }
  async function run(chapterPart) {
    await page.evaluate(drive + ';true');
    const data = await page.evaluate('window.playTwo(' + JSON.stringify(chapterPart) + ')', {
      timeout: 900000,
    });
    for (const [key, image] of Object.entries(data.pictures)) {
      await fs.writeFile(path.join(output, key + '.jpg'), Buffer.from(image.split(',')[1], 'base64'));
    }
    delete data.pictures;
    if (data.failure) {
      await fs.writeFile(
        path.join(output, 'failure-' + chapterPart + '.json'),
        JSON.stringify(data, null, 2),
      );
      throw new Error(data.failure);
    }
    return data;
  }
  await page.goto(base);
  await waitFor('window.__game?.bootReady === true && window.__game.mode === "title"');
  // the title: 「浏览器试玩」 first (Enter starts it), 「客户端下载」 second: disabled with no link while the setting is empty,
  // live (no 「制作中」 tag) once src/data/client-download.js names the download page
  const title = await page.evaluate(`(() => {
    const items = [...document.querySelectorAll('.tt-menu .btn')].map((b) => {
      const tag = b.querySelector('.soon'), label = [...b.childNodes].filter((n) => n !== tag).map((n) => n.textContent).join('').trim();
      const box = b.getBoundingClientRect(), cs = getComputedStyle(b);
      return { text: label, tag: tag?.textContent.trim() || null, off: b.classList.contains('off'), sel: b.classList.contains('sel'), h: Math.round(box.height), alpha: +(cs.color.slice(cs.color.indexOf('(') + 1, -1).split(',')[3] ?? 1) * +cs.opacity };
    });
    return { items, links: document.querySelectorAll('.tt-menu a[href]').length };
  })()`);
  const dlLive = !!clientDownloadUrl();
  if (title.items[0]?.text !== '浏览器试玩' || title.items[1]?.text !== '客户端下载' || title.items[1].off === dlLive || title.links)
    throw new Error('title entries ' + JSON.stringify({ dlLive, ...title }));
  // two clear entries of the same height: the download one says 「制作中」 and stays legible while disabled, and drops
  // the tag once it is live
  if (title.items[1].tag !== (dlLive ? null : '制作中') || Math.abs(title.items[1].h - title.items[0].h) > 1 || title.items[1].alpha < 0.6)
    throw new Error('download entry not clear ' + JSON.stringify({ dlLive, ...title }));
  await page.evaluate("window.__T.press('Enter',80).catch(()=>{});true");
  await waitFor('window.__mvReady === true');
  const first = await run('first');
  await page.goto(base + '&continue=1');
  await waitFor('window.__mvReady === true');
  const last = await run('last');
  // the credits' download button leads to the same page as the title entry (or to none while the setting is empty)
  const endDl = last.notes.find((n) => n.creditsRoll)?.download;
  if ((endDl?.href || null) !== clientDownloadUrl()) throw new Error('credits download ' + JSON.stringify(endDl));
  // a save from before episode three: episode two done, no state for the new episode. It loads into free travel with
  // episode three offered (tracked, at its first step), nothing replayed
  await page.evaluate('delete window.__game.state.quests.flowers; window.__game.save.write(true); true');
  await page.goto(base + '&continue=1');
  await waitFor('window.__mvReady === true');
  const offer = await page.evaluate(`(() => { const G = window.__game; return { mode: G.mode, mages: G.quests.isDone('mages'), finished: !!G.state.flags.majo_finished,
    active: G.quests.isActive('flowers'), step: G.quests.stepId('flowers'), outfit: G.player.outfit }; })()`);
  if (offer.mode !== 'play' || !offer.mages || !offer.finished || !offer.active || offer.step !== 'woods')
    throw new Error('episode three offer ' + JSON.stringify(offer));
  const report = { title, first, last, offer };
  await fs.writeFile(path.join(output, 'journey-story.json'), JSON.stringify(report, null, 2) + '\n');
  console.log('Title entries, three episodes to the credits, persisted progress, diploma branches, optional rematch and the episode-three offer passed. ' + output);
} catch (error) {
  failed = true;
  console.error(error);
} finally {
  if (page) await page.close();
  server.close();
}

// The shared CDP driver leaves its long evaluation watchdog pending after success.
process.exit(failed ? 1 : 0);
