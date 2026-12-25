// Exercise the generated bootstrap, its actual module graph and its retry UI under faults.
// Replace only Godot and the two large payloads. smoke.mjs runs the full game separately.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';
import fs from 'node:fs';
import path from 'node:path';

const {chromium} = createRequire(import.meta.url)(process.env.PW || 'playwright');
const site = path.resolve(process.argv[2] || 'builds/web');
const out = process.argv[3];
if (out) fs.mkdirSync(out, {recursive:true});
const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8');
const bytes = Buffer.from('tiny test payload');
const hash = createHash('sha256').update(bytes).digest('hex');
const spec = {bytes:bytes.length, parts:[[hash, bytes.length, bytes.length]]};
const fixture = html.replace(/(<script id="build" type="application\/json">)([^<]+)/,
    (_, tag, json) => tag + JSON.stringify({runtime:JSON.parse(json).runtime, wasm:spec, pck:spec}));
const base = 'https://test.invalid/island/';
const engine = `window.bindMajoEngine = () => class {
    static getMissingFeatures() { return []; }
    async init() {
        if (window.holdInit) {
            window.initializing = true;
            await new Promise(() => {});
        }
    }
    copyToFS() {}
    async start() {
        window.started = true;
        window.MajoWeb.worldStep(0.25, 'Step');
        if (!window.waitWorld) window.MajoWeb.ready('title', 'low');
        if (window.slowStart) await new Promise(resolve => { window.finishStart = resolve; });
    }
};`;
async function bounded(promise, description) {
    let timer;
    try {
        return await Promise.race([promise, new Promise((_,reject) => {
            timer = setTimeout(() => reject(Error('Fixture timeout ' + description)), 10000);
        })]);
    } finally { clearTimeout(timer); }
}
async function exercise(browser, mode, width, height) {
    const mobile = width < 900;
    const page = await browser.newPage({viewport:{width, height}, hasTouch:mobile, isMobile:mobile});
    page.setDefaultTimeout(10000);
    const errors = [];
    page.on('pageerror', e => errors.push(String(e)));
    await page.clock.install();
    const fault = Promise.withResolvers();
    const entered = Promise.withResolvers();
    const released = Promise.withResolvers();
    let loads = 0, requests = 0, dead = mode === 'line';
    await page.route('**/*', async route => {
        const url = route.request().url();
        if (!url.startsWith(base)) return route.abort();
        const key = url.slice(base.length).split('?')[0];
        if (key === '') {
            loads++;
            return route.fulfill({contentType:'text/html;charset=utf-8', body:fixture});
        }
        if (key === 'journey.webp') return route.fulfill({path:path.join(site,key)});
        if (key === 'pieces/' + hash + '.bin') {
            requests++;
            return dead ? route.abort() : route.fulfill({body:bytes});
        }
        if (!/^engine-[0-9a-f]+\/[\w.]+\.m?js$/.test(key)) return route.abort();
        const script = key.endsWith('/index.js');
        if (loads === 1 && mode === 'missing' && script) return route.abort();
        const held = loads === 1 && ((mode === 'engine' && script) ||
            (mode === 'module' && key.endsWith('/download.mjs')));
        if (held) {
            entered.resolve();
            await fault.promise;
        }
        const body = script ? engine : fs.readFileSync(path.join(site,key));
        await route.fulfill({contentType:'text/javascript',body});
        if (held) released.resolve();
    });
    await page.addInitScript(mode => {
        HTMLCanvasElement.prototype.getContext = () => ({});
        if (sessionStorage.getItem('injected')) return;
        sessionStorage.setItem('injected','yes');
        window.holdInit = mode === 'init';
        window.slowStart = mode === 'slow';
        window.waitWorld = ['world','slow','background'].includes(mode);
        if (mode === 'unpack') {
            Object.defineProperty(crypto.subtle,'digest',{value:() => {
                window.stuck = true;
                return new Promise(() => {});
            }});
        }
    }, mode);
    const visibility = hidden => page.evaluate(value => {
        Object.defineProperty(document, 'hidden', {configurable:true, value});
        document.dispatchEvent(new Event('visibilitychange'));
    }, hidden);
    const background = async () => {
        await visibility(true);
        await page.clock.fastForward(240000);
        assert.ok(!await page.locator('#retry').isVisible(), mode + ' must pause while hidden');
        await visibility(false);
    };
    await page.goto(base,{waitUntil:'domcontentloaded'});
    const key = 'majo_no_tabitabi_episodes_save_v1';
    await page.evaluate(k => localStorage.setItem(k,'saved-before-fault'), key);
    const retry = page.locator('#retry'), begin = page.locator('#begin');
    if (mode === 'module' || mode === 'engine') {
        await bounded(entered.promise, mode+' request');
        if (mode === 'engine') await background();
        await page.clock.fastForward(45001);
        await retry.waitFor();
        fault.resolve();
        await bounded(released.promise, mode+' response');
        // A late success must not boot under the error message or start a transfer.
        await page.evaluate(() => import('./' + JSON.parse(document.getElementById('build').textContent).runtime + '/launch.mjs').then(() => null));
        assert.equal(requests, 0);
        assert.ok(!await begin.isVisible());
    } else if (['world','slow','unpack','background','init'].includes(mode)) {
        if (mobile) {
            await begin.waitFor();
            await page.clock.fastForward(180000);
            assert.ok(!await retry.isVisible() && await begin.isVisible());
            await begin.tap();
        }
        if (mode === 'init') {
            await page.waitForFunction(() => window.initializing);
            await background();
            await page.clock.fastForward(120001);
        } else if (mode === 'unpack') {
            await page.waitForFunction(() => window.stuck);
        } else {
            await page.waitForFunction(() => window.started);
            if (mode === 'background') {
                await background();
            }
            await page.clock.fastForward(70000);
            assert.ok(!await retry.isVisible());
            await page.evaluate(f => window.MajoWeb.worldStep(f, 'Step'), mode === 'slow' ? 0.5 : 0.25);
        }
        if (mode !== 'init') await page.clock.fastForward(mode === 'unpack' ? 120001 : 51000);
        if (mode === 'slow') {
            assert.ok(!await retry.isVisible());
            await page.evaluate(() => {
                window.finishStart();
                window.MajoWeb.ready('title', 'low');
            });
            await page.clock.fastForward(240000);
            assert.ok(!await retry.isVisible());
            assert.ok(await page.locator('html.playing').count());
        }
    }
    if (mode === 'line') {
        // Being offline shows at once and goes away by itself. A dead line names itself after a
        // while and offers a reload, but the load goes on without one.
        if (mobile) await begin.tap();
        const words = await page.evaluate(() => JSON.parse(document.getElementById('words').textContent));
        const phase = page.locator('#phase');
        const says = text => page.waitForFunction(text => document.getElementById('phase').textContent === text, text);
        await page.waitForFunction(() => /1/.test(document.getElementById('detail').textContent));
        await page.context().setOffline(true);
        await says(words.offline);
        assert.ok(!await retry.isVisible(), 'offline a reload would lose the page');
        await page.context().setOffline(false);
        await says(words.mapPhase);
        assert.ok(!await retry.isVisible());
        await page.clock.fastForward(121000);
        await retry.waitFor();
        assert.equal(await phase.innerText(), words.interrupted);
        assert.ok((await page.locator('#reason').innerText()).startsWith(words.stall));
        assert.ok(await retry.evaluate(el => {
            const r = el.getBoundingClientRect();
            return document.elementFromPoint(r.x+r.width/2,r.y+r.height/2) === el;
        }));
        if (out) await page.screenshot({path:path.join(out,mode+width+'.png')});
        await page.context().setOffline(true);
        await says(words.offline);
        assert.ok(!await retry.isVisible());
        dead = false;
        await page.context().setOffline(false);
        await page.waitForFunction(() => window.started);
        assert.equal(loads, 1);
        assert.ok(!await retry.isVisible() && await page.locator('html.playing').count());
        assert.equal(await page.locator('#reason').textContent(), '');
    } else if (mode !== 'slow') {
        await retry.waitFor();
        assert.ok((await page.locator('#reason').innerText()).length > 5);
        assert.ok(await retry.evaluate(el => {
            const r = el.getBoundingClientRect();
            return document.elementFromPoint(r.x+r.width/2,r.y+r.height/2) === el;
        }));
        if (out) await page.screenshot({path:path.join(out,mode+'.png')});
        await Promise.all([page.waitForEvent('domcontentloaded'), mobile ? retry.tap() : retry.click()]);
        if (mobile) await begin.tap();
        await page.waitForFunction(() => window.started);
        assert.equal(await page.evaluate(k => localStorage.getItem(k), key), 'saved-before-fault');
        assert.ok(!await retry.isVisible() && await page.locator('html.playing').count());
    }
    assert.deepEqual(errors, []);
    await page.close();
    console.log('PASS',mode,width,height);
}
const browser = await chromium.launch({headless:true,executablePath:process.env.BIN});
try {
    for (const test of [['missing',320,568],['engine',568,320],['module',1280,720],
        ['unpack',1280,720],['line',1280,720],['line',568,320],['init',844,390],['world',393,851],['slow',844,390],['background',393,851]]) await exercise(browser,...test);
} finally {
    await browser.close();
}
