// Antiquarian Guild browser acceptance, with the same private Chrome and virtual clock as journey tests.
// Run `node tools/acceptance/guild.mjs [--mobile] [--full]`.
import fs from 'node:fs/promises';
import { build, serveGame } from '../../build.mjs';
import { launch } from '../cdp.mjs';

const mobile = process.argv.includes('--mobile');
const systems = process.argv.includes('--full') ? null
  : ['fx', 'ui', 'physics', 'elements', 'terrain', 'player', 'spells', 'combat'];
const width = 640, height = 360;
const bundle = await build({ systems });
if (!bundle.ok) throw Error(bundle.errors);
const { url, server } = await serveGame({ getBuild: async () => bundle });
let page;
try {
  page = await launch({ width, height });
  if (mobile) {
    await page.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: true });
    await page.send('Emulation.setTouchEmulationEnabled', { enabled: true });
  }
  const clock = await fs.readFile(new URL('../trailer/clock.js', import.meta.url), 'utf8');
  const scenario = await fs.readFile(new URL('./guild-play.js', import.meta.url), 'utf8');
  await page.send('Page.addScriptToEvaluateOnNewDocument', { source: clock });
  const params = 'autostart=1&mute=1&nowarm=1&pr=0.65&dynres=0&foes=1&allspells=1&pos=620,-150&outfit=apprentice';
  await page.goto(url + '?' + params + '&quality=' + (mobile ? 'mobile' : 'med'));
  const deadline = Date.now() + 200000;
  while (!(await page.evaluate('window.__mvReady === true'))) {
    if (Date.now() > deadline) throw Error('boot timeout');
    await new Promise((resolve) => setTimeout(resolve, 150));
  }
  const result = await page.evaluate(`(async () => {
    const G = window.__game, clock = window.__rigClock;
    const T = {
      ...window.__T,
      frames: async () => { await clock.step(45); await new Promise((resolve) => clock.realST(resolve, 8)); },
      shot: async () => { await clock.step(45); await clock.present(); },
    };
    ${scenario}
  })()`, { timeout: 150000 });
  const errors = await page.evaluate('({engine: __game.debug.errors(), clock: __rigClock.errors})');
  console.log(JSON.stringify({ result, errors }, null, 2));
  if (errors.engine.length || errors.clock.length) process.exitCode = 1;
} finally {
  await page?.close();
  server.close();
}
