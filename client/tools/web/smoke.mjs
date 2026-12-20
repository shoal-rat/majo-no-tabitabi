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
    const handcast = process.argv.includes('--handcast') && !touch;
    const context = await browser.newContext({viewport:touch ? {width:852,height:393} : {width:1280,height:720},
        hasTouch:touch,deviceScaleFactor:dense ? 2 : 1});
    const page = await context.newPage();
    if (handcast) {
        const {sample}=await import('./hand.fixture.mjs');
        const frames = ['empty','palm','fist','split','palm','palm'].map((pose,i)=>
            Buffer.from(sample(pose,1,0,i===4 ? -0.21 : i===5 ? 0.34 : 0)).toString('base64'));
        // Aim below the right disk to exercise assistance, then directly at the centre disk.
        for(const [pose,x,y] of [['point',0,0],['point',-15,0],['forward',-11,1.5],['forward',-5,-2]]) {
            frames.push(Buffer.from(sample(pose,1,x,0,0,y)).toString('base64'));
        }
        await page.addInitScript(frames=>{
            const images = frames.map(src=>new ImageData(Uint8ClampedArray.from(atob(src),s=>s.charCodeAt(0)),96,96));
            window.probe={starts:0,pose:0,tracks:[],seen:[]};
            Object.defineProperty(navigator,'mediaDevices',{value:{
                async getUserMedia(options) {
                    if (options.audio!==false) throw Error('audio requested');
                    const canvas=document.createElement('canvas');
                    canvas.width=200;
                    canvas.height=128;
                    const ctx=canvas.getContext('2d');
                    // Synthetic camera chart, with a face-shaped colour swatch outside the hand ROI.
                    ctx.fillStyle='#32443e';
                    ctx.fillRect(0,0,200,128);
                    const oval=(x,y,w,h,c)=>{
                        ctx.fillStyle=c;
                        ctx.beginPath(); ctx.ellipse(x,y,w,h,0,0,2*Math.PI); ctx.fill();
                    };
                    oval(137,53,31,42,'#202331');
                    oval(137,132,46,46,'#568294');
                    oval(137,54,23,29,'#ddaa87');
                    oval(137,28,21,10,'#202331');
                    for(const x of [128,146]) {
                        oval(x,46,5,1.3,'#a38565');
                        oval(x,52,3.8,2,'#766e68');
                    }
                    oval(137,68,4,1.3,'#b45944');
                    const stream=canvas.captureStream(16);
                    const track=stream.getVideoTracks()[0];
                    window.probe.tracks.push(track);
                    window.probe.starts++;
                    const timer=setInterval(()=>{
                        if(track.readyState!=='live') {clearInterval(timer);return;}
                        ctx.putImageData(images[window.probe.pose],4,12);
                    },60);
                    return stream;
                }
            }});
        },frames);
    }
    if (trackpad) await page.addInitScript(() => {
        Object.defineProperty(navigator,'platform',{value:'MacIntel'});
        Object.defineProperty(navigator,'userAgentData',{value:undefined});
    });
    const key = 'majo_no_tabitabi_episodes_save_v1';
    const save = JSON.parse(fs.readFileSync('data/gen/core.save.json','utf8')).defaultState;
    if (process.argv.includes('--city')) Object.assign(save.player, {x:-2160, z:-500, y:null});
    if (handcast) {
        save.spells.wind=2;
        save.spells.ice=1;
        save.selectedSpell='wind';
        Object.assign(save.player,{x:2214.5,z:59.5,y:null});
    }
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
    await page.addInitScript(() => {
        window.worldStages = [];
        document.addEventListener('DOMContentLoaded', () => {
            const box = document.getElementById('detail');
            new MutationObserver(() => {
                const state = box.textContent.match(/ (\d+)%$/);
                if (state) window.worldStages.push(Number(state[1]));
            }).observe(box, {childList:true});
        });
    });
    await page.goto(url,{waitUntil:'domcontentloaded'});
    // The touch loader reveals its button after the module has initialized.
    // isVisible() only takes a snapshot and can miss the button on a fast reload.
    const start = page.locator('#begin');
    if (touch) await start.waitFor({state:'visible'});
    await shot('arrival');
    if (touch) await start.tap();
    else if (await start.isVisible()) await start.click();
    await mode('title');
    await page.waitForTimeout(900);
    assert.equal(await page.locator('#phase').textContent(), JSON.parse(fs.readFileSync('data/locales_client.json','utf8'))['web.awake']);
    assert.equal(await page.locator('html').getAttribute('data-quality'),'low');
    const stages = await page.evaluate(() => window.worldStages);
    assert.ok(stages.length >= 5 && stages[0] <= 20 && stages.at(-1) >= 90,
        'the loading page receives world construction progress after the file transfer');
    assert.deepEqual(stages, [...stages].sort((a,b) => a-b), 'monotonic world progress');
    log('Prepared world',stages.length,'stages');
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
    if (touch) {
        // Navigate to the final settings row, then exercise the actual touch
        // contact at the centre star. The native test checks the score as well.
        for (const key of ['6','ArrowUp','Enter']) {
            await page.keyboard.press(key);
            await page.waitForTimeout(540);
        }
        await page.waitForTimeout(1250);
        await shot('touch-range');
        await page.touchscreen.tap(426,176);
        await page.waitForTimeout(480);
        await shot('touch-hit');
        await page.waitForTimeout(1150);
        await shot('touch-respawn');
        await page.locator('.back').tap();
        await page.waitForTimeout(700);
        await mode('menu');
    }
    if (handcast) {
        assert.equal(await page.evaluate(()=>probe.starts),0);
        await page.evaluate(()=>{
            const read=MajoWeb.hand.read;
            MajoWeb.hand.read=()=>{
                const result=read();
                if (result>=0) {
                    const now=performance.now();
                    if (probe.last && now-probe.last>200) console.log('[debug] camera gap',result, Math.round(now-probe.last));
                    probe.last=now;
                    probe.seen.push(result);
                    const {ex,ey,es}=MajoWeb.hand;
                    if (result===10 && Math.abs(ex-0.115)<0.05 && Math.abs(ey-0.375)<0.05 && es>0.14 && es<0.24) {
                        probe.forwardPair=true;
                    }
                }
                return result;
            };
        });
        for (const key of ['6','PageUp','PageUp','ArrowRight']) {
            await page.keyboard.press(key);
            await page.waitForTimeout(425);
        }
        await shot('hand-settings');
        assert.equal(await page.evaluate(()=>probe.starts),0,'never open a camera in the menu');
        const present=async (id,wait=650)=>{
            await page.evaluate(v=>{probe.pose=v; probe.seen=[];},id);
            const pose=[0,1,2,3,1,1,9,9,10,10][id];
            await page.waitForFunction(v=>probe.seen.filter(n=>n===v).length>=4,pose,{timeout:15000});
            await page.waitForTimeout(wait);
            log('Hand',id,await page.evaluate(()=>probe.seen.slice(-12).join(',')));
        };
        for (const key of ['ArrowDown','ArrowDown','Enter']) {
            await page.keyboard.press(key);
            await page.waitForTimeout(300);
        }
        await page.waitForTimeout(900);
        await present(0,180);
        await shot('range-intro');
        assert.equal(await page.evaluate(()=>MajoWeb.hand.fw>0 && MajoWeb.hand.fh>0),true,'local preview oval');
        await present(1,370);
        await present(4,380);
        assert.ok(await page.evaluate(()=>MajoWeb.hand.roll>9));
        await shot('range-aim');
        await present(2,1030);
        await shot('range-draw');
        await present(1,360);
        await shot('range-cast');
        await present(5,300);
        assert.ok(await page.evaluate(()=>MajoWeb.hand.roll < -11));
        await present(3,1100);
        await shot('range-burst');
        await present(0,100);
        // Restore the two bearings used by the synthetic fingertip. Both may
        // have shattered during the previous burst.
        await page.keyboard.press('r');
        await page.waitForTimeout(770);
        await present(6,270);
        await present(7,0);
        await shot('range-wheel');
        await page.waitForTimeout(540);
        await present(0,100);
        await present(8,80);
        await shot('range-point');
        await page.waitForTimeout(670);
        await shot('range-locked');
        assert.equal(await page.evaluate(()=>probe.forwardPair),true,'forward point includes the mirrored eye pair');
        await present(1,270);
        await present(2,1040);
        await shot('range-ice');
        await present(1,530);
        await shot('range-hit');
        await present(0,120);
        await present(9,650);
        await shot('range-retarget');
        await present(0,130);
        await page.keyboard.press('Escape');
        await mode('menu');
        await page.waitForTimeout(400);
        assert.equal(await page.evaluate(()=>probe.tracks.every(t=>t.readyState==='ended')),true);
        assert.equal(await page.evaluate(()=>probe.starts),1);
        assert.equal(await page.evaluate(()=>MajoWeb.hand.takePreview()===null && MajoWeb.hand.fw===0),
            true,'exiting practice clears the mirror and face region');
        await page.evaluate(()=>{probe.pose=0;probe.starts=0;});
        await page.keyboard.press('Escape');
        await mode('play');
        await present(0);
        await present(1);
        await shot('hand-ready');
        await page.keyboard.down('a');
        await present(4,470);
        await page.keyboard.up('a');
        await present(1,370);
        await present(2,120);
        await page.waitForTimeout(1000);
        await shot('hand-draw');
        await present(1,180);
        await shot('hand-cast');
        await present(1,300);
        await present(3);
        await shot('hand-attack');
        await present(0,120);
        await present(6,340);
        await present(7,0);
        await shot('hand-wheel');
        await page.waitForTimeout(540);
        await shot('hand-selected');
        await present(0,120);
        await present(6,350);
        await page.evaluate(()=>window.dispatchEvent(new Event('blur')));
        await page.waitForTimeout(500);
        assert.equal(await page.evaluate(()=>probe.tracks.every(t=>t.readyState==='ended')),true);
        assert.equal(await page.evaluate(()=>probe.starts),1,'stay off while another window has focus');
        await page.evaluate(()=>{probe.pose=0; window.dispatchEvent(new Event('focus'));});
        await page.waitForFunction(()=>probe.starts===2,null,{timeout:5000});
        await page.keyboard.press('m');
        await mode('menu');
        assert.equal(await page.evaluate(()=>probe.tracks.every(t=>t.readyState==='ended')),true);
        assert.equal(await page.evaluate(()=>probe.starts),2);
        log('Hand camera opt-in, local recognition, movement, blur and menu suspension');
    }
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
        // Settings remembers the last section. In the combined run we
        // just used the hand controls, one section before the trackpad.
        await page.keyboard.press(handcast ? 'PageDown' : 'PageUp');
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
    if (touch) await start.tap();
    else if (await start.isVisible()) await start.click();
    await mode('title');
    log('Warm bytes',bytes-prev);
    assert.equal(bytes,prev);
    if (touch) {
        await page.waitForTimeout(850);
        await page.touchscreen.tap(105, 222);
    } else await page.keyboard.press('Enter');
    await mode('play');
    if (handcast) assert.equal(await page.evaluate(()=>probe.starts),0,'a reload must start disarmed');
    assert.deepEqual(errors,[]);
    log('PASS');
} finally {
    await browser?.close();
    srv.close();
}
