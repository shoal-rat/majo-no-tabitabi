// The generated store, including the real transfer module, with an inert payload.
// No network or player profile. Use the same PW/BIN settings as smoke.mjs.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
import {entry, scripts} from '../../../tools/entry.mjs';

const {chromium} = createRequire(import.meta.url)(process.env.PW || 'playwright');
const root = new URL('../../../site/', import.meta.url);
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const bytes = Buffer.from('An inert download sample, not an installer');
const name = 'majo-android-arm64.apk';
const hash = sha(bytes);
const plan = Buffer.from(JSON.stringify({name, sha256:hash, bytes:bytes.length, step:4194304,
    hashes:[hash], parts:[[hash, bytes.length, 0, [[0, 0, bytes.length]]]]}));
const home = entry({wasm:{parts:[['',12582912]]}, pck:{parts:[['',492830720]]}});
const fixture = home.replace(/(class="file android"[^>]+data-sha=")[^"]+" data-plan="[^"]*" data-plan-size="[^"]*"/,
    (_, prefix) => prefix + hash + '" data-plan="' + sha(plan) + '" data-plan-size="' + plan.length + '"');
assert.ok(fixture.includes(sha(plan)));
const types = new Map([['entry.css','text/css'], ['sea.webp','image/webp']]), modules = scripts();
const agent = 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/133.0.0.0 Mobile Safari/537.36';

async function exercise(browser, mode, width, height) {
    const mobile = mode !== 'desk';
    const embedded = mode.startsWith('bili') || mode === 'webview';
    const ua = mode === 'webview' ? agent.replace('13)', '13; wv)') :
        embedded ? agent + ' BiliApp/8090000 mobi_app/android' : agent;
    const ctx = await browser.newContext({viewport:{width,height}, isMobile:mobile, hasTouch:mobile,
        userAgent:mobile ? ua : undefined, reducedMotion:'reduce', acceptDownloads:true});
    const page = await ctx.newPage();
    page.setDefaultTimeout(15000);
    const errors = [], saved = [], outgoing = [];
    let parts = 0;
    page.on('pageerror', e => errors.push(e.message));
    page.on('download', d => saved.push(d.suggestedFilename()));
    await page.route('**/*', route => {
        const url = new URL(route.request().url()), file = url.pathname.split('/').pop();
        if (url.hostname !== 'store.test') {
            outgoing.push([url.hostname, file]);
            return route.fulfill({body:bytes, headers:{'Content-Disposition':'attachment; filename="' + name + '"'}});
        }
        if (!file) return route.fulfill({body:fixture, contentType:'text/html; charset=utf-8'});
        if (file === 'transfer.mjs' && mode.endsWith('no-module')) return route.abort();
        if (modules.has(file)) return route.fulfill({body:modules.get(file), contentType:'text/javascript'});
        if (types.has(file)) return route.fulfill({path:fileURLToPath(new URL(file, root)), contentType:types.get(file)});
        if (file === hash + '.json') return mode === 'backup' ? route.fulfill({status:404}) :
            route.fulfill({body:plan, contentType:'application/json'});
        if (file === hash + '.bin') {
            parts++;
            return route.fulfill({body:mode === 'corrupt' ? Buffer.alloc(bytes.length) : bytes});
        }
        return route.abort();
    });
    if (mode === 'legacy' || mode.endsWith('no-module'))
        await page.addInitScript(() => { HTMLDialogElement.prototype.showModal = undefined; });
    if (mode === 'cache-timeout') await page.addInitScript(() => {
        Object.defineProperty(window, 'caches', {value:{open: () => new Promise(() => {})}});
    });
    if (embedded) await page.addInitScript(scenario => {
        // Never touch the host clipboard, even when the page requests a real write.
        Object.defineProperty(navigator, 'clipboard', {value:scenario === 'bili-pending' ? {
            writeText: () => new Promise(() => {})
        } : scenario === 'bili' ? {
            writeText: async value => { window.copied = value; }
        } : undefined});
    }, mode);
    const direct = ['legacy','no-module','hash','bili-no-module'].includes(mode);
    await page.goto('https://store.test/game/?from=test' + (direct ? '#download' : ''));
    const touch = selector => mobile ? page.tap(selector) : page.click(selector);
    if (!direct) await touch('#get');
    await page.waitForSelector('dialog[open]');
    assert.equal(await page.locator('.file').first().evaluate(a => a.classList.contains('android')), mobile);
    const visible = selector => page.locator(selector).evaluate(node => {
        const d = node.closest('dialog'), box = d.getBoundingClientRect(), r = node.getBoundingClientRect();
        return r.top >= Math.max(0,box.top)-1 && r.bottom <= Math.min(innerHeight,box.bottom)+1 &&
            r.width > 0 && r.height > 0 && d.scrollWidth === d.clientWidth && document.documentElement.scrollWidth <= innerWidth;
    });
    assert.ok(await visible('.android'));
    if (embedded) {
        await touch('.android');
        assert.ok(await visible('#copy-page'));
        assert.ok(await page.locator('.android + #handoff').isVisible());
        assert.ok(await page.locator('#transfer').isHidden());
        assert.deepEqual([parts,...outgoing,...saved], [0]);
        const canonical = 'https://store.test/game/#download';
        assert.equal(await page.inputValue('#page-link'), canonical);
        await touch('#copy-page');
        if (mode === 'bili-pending') await page.waitForSelector('#handoff output:not(:empty)');
        if (mode === 'bili') assert.equal(await page.evaluate(() => window.copied), canonical);
        else assert.ok(await page.locator('#page-link').evaluate(i =>
            document.activeElement === i && i.selectionStart === 0 && i.selectionEnd === i.value.length));
        if (mode === 'bili-here') {
            const download = page.waitForEvent('download');
            await touch('#try-here');
            await download;
            assert.deepEqual(saved, [name]);
            assert.equal(parts, 1);
        }
    } else if (mode === 'corrupt') {
        await touch('.android');
        await page.waitForFunction(() => {
            const button = document.querySelector('#pause-transfer');
            return button.offsetWidth && button.textContent === button.closest('section').dataset.resume;
        });
        assert.ok(await page.locator('#save-file').isHidden());
        assert.deepEqual(saved, []);
    } else {
        const download = page.waitForEvent('download');
        await touch('.android');
        await download;
        assert.deepEqual(saved, [name]);
        if (mode !== 'no-module') {
            assert.ok(await visible('#save-file'));
            if (mode !== 'backup') {
                const second = page.waitForEvent('download');
                await touch('#save-file');
                await second;
                assert.deepEqual(saved,[name,name]);
                assert.equal(parts,1);
            }
        }
    }
    const fallback = ['backup','no-module'].includes(mode);
    assert.deepEqual(outgoing, fallback ? [['github.com', name]] : []);
    await touch('dialog form button');
    await page.waitForSelector('dialog', {state:'hidden'});
    await touch('#get');
    assert.ok(await page.locator('#handoff').isHidden());
    assert.ok(await page.locator('#save-file').isHidden());
    assert.ok(await visible('.android'));
    assert.deepEqual(errors, []);
    await ctx.close();
    console.log('PASS',mode,width,height);
}

const browser = await chromium.launch({executablePath:process.env.BIN, headless:true});
try {
    for (const test of [['phone',320,568], ['legacy',360,640], ['no-module',320,536],
        ['wide',740,360], ['wide',568,320], ['hash',390,844], ['corrupt',360,740],
        ['bili',360,640], ['bili-pending',360,597], ['bili-no-module',320,536], ['webview',568,320], ['bili-here',393,851],
        ['cache-timeout',360,720], ['backup',393,801], ['desk',1152,677]]) await exercise(browser,...test);
} finally {
    await browser.close();
}
