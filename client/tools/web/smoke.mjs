import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import {createRequire} from 'node:module';

const {chromium} = createRequire(import.meta.url)(process.env.PW || 'playwright');
const site = path.resolve(process.argv[2] || 'builds/web');
const out = path.resolve(process.argv[3] || '.tmp/web-check');
fs.mkdirSync(out, {recursive:true});
const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8');
const list = JSON.parse(html.match(/<script id="build" type="application\/json">([^<]+)<\/script>/)[1]);
const broken = list.pck.parts[4][0], flaky = list.wasm.parts[1][0];
const seen = new Map();
let bytes = 0;
const srv = createServer((req,res) => {
    const rel = new URL(req.url,'http://localhost').pathname.slice('/island/'.length) || 'index.html';
    const file = path.resolve(site, rel);
    if (!file.startsWith(site + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
        res.writeHead(404).end();
        return;
    }
    const type = {'.html':'text/html;charset=utf-8','.js':'text/javascript','.mjs':'text/javascript',
        '.webp':'image/webp'}[path.extname(file)] || 'application/octet-stream';
    const size = fs.statSync(file).size;
    if (rel.endsWith('.bin')) {
        const id = path.basename(file,'.bin');
        seen.set(id, (seen.get(id)||0) + 1);
        if (seen.get(id) === 1 && id === flaky) return res.writeHead(503).end();
        if (seen.get(id) === 1 && id === broken) {
            const corrupt = fs.readFileSync(file);
            corrupt[0] ^= 1;
            return res.writeHead(200,{'Content-Type':type}).end(corrupt);
        }
        bytes += size;
    }
    res.writeHead(200,{'Content-Type':type,'Content-Length':size,'Cache-Control':'no-store'});
    fs.createReadStream(file).pipe(res);
});
await new Promise(r => srv.listen(0,'127.0.0.1',r));
const url = 'http://127.0.0.1:' + srv.address().port + '/island/';
const clock = Date.now(), log = (...args) => console.log(((Date.now()-clock)/1000).toFixed(1), ...args);
const errors = [];
let browser;
try {
    browser = await chromium.launch({headless:true,executablePath:process.env.BIN,
        args:['--mute-audio','--enable-webgl','--ignore-gpu-blocklist',
            ...(process.platform==='darwin'?['--use-gl=angle','--use-angle=metal']:['--enable-unsafe-swiftshader'])]});
    const touch = process.argv.includes('--touch');
    const dense = process.argv.includes('--dense');
    const trackpad = process.argv.includes('--trackpad') && !touch;
    const context = await browser.newContext({viewport:touch ? {width:852,height:393} : {width:1280,height:720},
        hasTouch:touch,deviceScaleFactor:dense ? 2 : 1});
    const page = await context.newPage();
    if (trackpad) await page.addInitScript(() => {
        Object.defineProperty(navigator,'platform',{value:'MacIntel'});
        Object.defineProperty(navigator,'userAgentData',{value:undefined});
    });
    const key = 'majo_no_tabitabi_episodes_save_v1';
    const save = JSON.parse(fs.readFileSync('data/gen/core.save.json','utf8')).defaultState;
    if (process.argv.includes('--city')) Object.assign(save.player, {x:-2160, z:-500, y:null});
    save.playTime = 321;
    save.flags.web_probe = true;
    await page.addInitScript(({key, save})=>{
        if (!localStorage.getItem(key)) localStorage.setItem(key,JSON.stringify(save));
    },{key,save});
    page.on('pageerror',err=>{ errors.push(String(err)); log('ERROR',err); });
    page.on('console',m=>{
        const text=m.text();
        if (process.env.WEB_LOG) log(m.type(),text.slice(0,195));
        if (/ERROR:|Exception|shader compilation|WebGL: INVALID|FATAL/i.test(text)) {
            log(text.slice(0,340)); errors.push(text);
        } else if (text.includes('[debug]')) log(text);
    });
    page.on('crash',()=>errors.push('renderer crashed'));
    const mode = async name => {
        await page.locator('html.playing[data-mode="'+name+'"]').waitFor({timeout:150000});
        log(name);
    };
    const shot = async label => page.screenshot({path:path.join(out,label+'.png'),timeout:75000});
    await page.goto(url,{waitUntil:'domcontentloaded'});
    if (await page.locator('#begin').isVisible()) {
        await shot('arrival');
        await page.locator('#begin').click();
    } else await shot('arrival');
    await mode('title');
    await page.waitForTimeout(900);
    assert.equal(await page.locator('#phase').textContent(), JSON.parse(fs.readFileSync('data/locales_client.json','utf8'))['web.awake']);
    assert.equal(await page.locator('html').getAttribute('data-quality'),'low');
    const pixels = () => page.evaluate(() => {
        const c = document.querySelector('#game');
        return [c.width,c.height,MajoWeb.sceneWidth,MajoWeb.sceneHeight];
    });
    const check = async label => {
        const [w,h,x,y] = await pixels();
        log(label,'canvas',w,h,'scene',x,y);
        assert.ok(x>0 && y>0 && x<=w && y<=h);
        assert.ok(Math.abs(w/h-x/y)<0.008);
        return [w,h,x,y];
    };
    const [w,h,x,y] = await check('Before play');
    if (dense) {
        assert.ok(w*h > (touch ? 950000 : 2100000));
        assert.ok(Math.abs(x*y - (touch ? 950000 : 2100000)) < 3500);
    }
    await shot('title');
    assert.equal(seen.get(flaky),2);
    assert.equal(seen.get(broken),2);
    log('Cold bytes',bytes,'recovered HTTP 503 and checksum failure');
    if (touch) await page.touchscreen.tap(105, 222); // continue at 852 x 393
    else await page.keyboard.press('Enter');
    await mode('play');
    await page.waitForTimeout(process.argv.includes('--city') ? 5600 : 1700);
    if (dense) {
        // Wait for multiple cost windows on a real WebGL view, including warm-up.
        for (let i=0; i<4; i++) {
            await page.waitForTimeout(3300);
            const sample = await check('Playing ' + (i+1));
            assert.deepEqual(sample.slice(0,2), [w,h]);
        }
    }
    await shot('play');
    const play = await check('After play');
    assert.deepEqual(play.slice(0,2),[w,h]);
    if (touch) {
        await page.locator('[data-action=map]').tap();
    } else await page.keyboard.press('m');
    await mode('menu');
    await page.waitForTimeout(900);
    await shot('map');
    if (trackpad) {
        assert.equal(await page.evaluate(()=>window.MajoWeb.trackpadEnabled),true);
        const gesture = (dx,dy,pinch=false) => page.evaluate(([dx,dy,pinch])=>{
            const canvas = document.querySelector('#game');
            const r = canvas.getBoundingClientRect();
            const e = new WheelEvent('wheel',{cancelable:true,bubbles:true,deltaX:dx,deltaY:dy,
                clientX:r.left+r.width*.5,clientY:r.top+r.height*.54,ctrlKey:pinch});
            return !canvas.dispatchEvent(e);
        },[dx,dy,pinch]);
        assert.ok(await gesture(26,12));
        assert.ok(await gesture(0,-32,true));
        await page.waitForTimeout(650);
        await shot('map-gesture');
        await page.keyboard.press('6');
        await page.waitForTimeout(500);
        await page.keyboard.press('PageUp');
        await page.waitForTimeout(500);
        await shot('trackpad');
        // Toggle the live bridge from settings. Keyboard labels and input
        // change together without a reload or a second set of listeners.
        for (const [key, active] of [['ArrowRight',true],['ArrowRight',false],['ArrowLeft',true],['ArrowLeft',true]]) {
            await page.keyboard.press(key);
            await page.waitForTimeout(250);
            assert.equal(await page.evaluate(()=>window.MajoWeb.trackpadEnabled),active);
        }
        await page.keyboard.press('F1');
        await page.waitForTimeout(650);
        await shot('trackpad-help');
        await page.keyboard.press('Escape');
        await page.waitForTimeout(400);
        log('Mac gestures, trackpad settings and guide');
    }
    if (dense) {
        const original = page.viewportSize();
        const resize = async size => {
            await page.setViewportSize(size);
            await page.waitForFunction(([a,b]) => {
                const c = document.querySelector('#game');
                return Math.abs(c.width/c.height - a/b) < .008 &&
                    Math.abs(MajoWeb.sceneWidth/MajoWeb.sceneHeight - a/b) < .008;
            },[size.width,size.height],{timeout:10000});
            return check('Resized');
        };
        await resize(touch ? {width:393,height:852} : {width:1024,height:768});
        const restored = await resize(original);
        assert.deepEqual(restored.slice(0,2),[w,h]);
    }
    if (touch) await page.locator('.back').tap();
    else await page.keyboard.press('Escape');
    await mode('play');
    if (!touch) {
        await page.evaluate(() => {
            // Some headless browser builds deny pointer lock even on an empty canvas.
            document.addEventListener('pointerlockerror', () => window.lockDenied = true);
            const canvas = document.getElementById('game');
            canvas.addEventListener('mousedown', () => window.gameClicks = (window.gameClicks || 0) + 1);
        });
        await page.mouse.click(550, 350);
        await page.waitForFunction(() => window.lockDenied || document.pointerLockElement, null, {timeout:8000});
        const locked = await page.evaluate(() => document.pointerLockElement === document.getElementById('game'));
        log(locked ? 'Canvas captured' : trackpad ? 'Pointer lock denied, testing pointer motion without dragging' :
            'Pointer lock denied, testing drag + click fallback');
        assert.equal(await page.evaluate(() => window.gameClicks || 0), 0);
        await page.mouse.click(550, 350);
        assert.equal(await page.evaluate(() => window.gameClicks), 1);
        if (!locked && !trackpad) await page.mouse.down({button:'right'});
        await page.mouse.move(682, 357, {steps:6});
        if (!locked && !trackpad) await page.mouse.up({button:'right'});
        if (trackpad) {
            await page.waitForTimeout(600);
            await shot('orbit');
        }
        await page.keyboard.press('m');
        await mode('menu');
        await page.waitForFunction(() => !document.pointerLockElement, null, {timeout:5000});
        await page.waitForTimeout(850);
        await page.keyboard.press('Escape');
        await mode('play');
    }
    if (touch) {
        const cdp = await context.newCDPSession(page);
        const r = await page.locator('#move').boundingBox();
        const point = {x:r.x + r.width/2, y:r.y + 5};
        await cdp.send('Input.dispatchTouchEvent', {type:'touchStart', touchPoints:[point]});
        await page.waitForTimeout(900);
        await cdp.send('Input.dispatchTouchEvent', {type:'touchEnd', touchPoints:[]});
    } else {
        await page.keyboard.down('w');
        await page.waitForTimeout(900);
        await page.keyboard.up('w');
    }
    if (process.argv.includes('--city')) await shot('street');
    await page.evaluate(()=>window.dispatchEvent(new PageTransitionEvent('pagehide')));
    const current = await page.evaluate(k=>JSON.parse(localStorage.getItem(k)),key);
    assert.equal(current.flags.web_probe,true);
    assert.ok(current.playTime>321);
    const moved = Math.hypot(current.player.x - save.player.x, current.player.z - save.player.z);
    log('Legacy continue + write',current.playTime,'moved',moved);
    assert.ok(moved > 0.1);
    if (process.argv.includes('--city')) await shot('market');
    const prev=bytes;
    await page.reload({waitUntil:'domcontentloaded'});
    if (await page.locator('#begin').isVisible()) await page.locator('#begin').click();
    await mode('title');
    log('Warm bytes',bytes-prev);
    assert.equal(bytes,prev);
    if (touch) {
        await page.waitForTimeout(850);
        await page.touchscreen.tap(105, 222);
    } else await page.keyboard.press('Enter');
    await mode('play');
    assert.deepEqual(errors,[]);
    log('PASS');
} finally {
    await browser?.close();
    srv.close();
}
