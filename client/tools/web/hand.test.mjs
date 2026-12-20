import test from 'node:test';
import assert from 'node:assert/strict';
import {createHandCamera,createRecognizer,faceOval,createEyeLocator,eyeGuide,Pose,Hint,CAMERA_SIDE,CAMERA_ROWS,SIDE} from './hand.mjs';
import {createPersonMask} from './person.mjs';
import {sample} from './hand.fixture.mjs';

function calibrated() {
    const read=createRecognizer();
    for(let i=0;i<14;i++) assert.equal(read(sample('empty'),i*100),Pose.preparing);
    assert.equal(read(sample('empty'),1500),Pose.absent);
    return read;
}

test('open palm, fist, split fingers across sizes, position, tilt and exposure',()=>{
    for(const scale of [0.75,1,1.22]) for(const angle of [-0.14,0,0.12]) {
        const read = calibrated();
        const hand = (pose,dx=0)=>read(sample(pose,scale,dx,angle,9),2200);
        assert.equal(hand('fist'),Pose.uncertain,'closed hand cannot arm');
        for (const [pose,dx,want] of [['palm',-4,Pose.palm],['fist',0,Pose.fist],
            ['palm',2,Pose.palm],['split',5,Pose.split],['point',5,Pose.upright],['forward',5,Pose.pointing]]) {
            assert.equal(hand(pose,dx),want,pose+' '+scale+' '+angle);
        }
    }
});

test('an index alone is a mirrored pointer before the palm arms a spell',()=>{
    const aim={}, read=createRecognizer(aim);
    for(let i=0;i<15;i++) read(sample('empty'),i*100);
    assert.equal(read(sample('point'),1700),Pose.upright);
    const origin=aim.tx;
    assert.equal(read(sample('point',1,-14),1800),Pose.upright);
    assert.ok(aim.tx-origin>0.13);
    for(const dy of [-12,0,15]) {
        assert.equal(read(sample('forward',1,5,0,0,dy),2000+dy),Pose.pointing);
        assert.ok(Math.abs(aim.ty-(36+dy)/95)<0.035);
    }
    assert.equal(read(sample('fist'),2200),Pose.uncertain,'pointing cannot arm a cast');
    assert.equal(read(sample('box'),2300),Pose.uncertain);
});

test('roll follows the mirrored right hand and does not change the open gesture',()=>{
    for (const angle of [-0.5,-0.36,-0.2,0,0.2,0.36,0.5]) {
        const aim={}, read=createRecognizer(aim);
        for(let i=0;i<15;i++) read(sample('empty'),i*100);
        assert.equal(read(sample('palm',1,0,angle),1750), Pose.palm, 'open at '+angle);
        assert.ok(Math.abs(aim.roll+angle*180/Math.PI)<6,'degrees '+aim.roll+' at '+angle);
    }
});

// Resample the chart at shipping resolution. Add a neutral cuff wider than
// the palm, a shadow covering the edge and an exposure change in the room.
function room(pose,light=0,clutter=false,dx=0) {
    const src=sample(pose,1,dx);
    const out=new Uint8ClampedArray(CAMERA_SIDE*CAMERA_SIDE*4);
    for(let i=0;i<out.length/4;i++) {
        const x=Math.floor(i%CAMERA_SIDE*SIDE/CAMERA_SIDE);
        const y=Math.floor(i/CAMERA_SIDE*SIDE/CAMERA_SIDE);
        const hand=src[(y*SIDE+x)*4]>100;
        let rgb=hand ? [171,117,96] : [192,187,172];
        if (clutter && (x>76 || y>=67 && Math.abs(x-48)<17)) rgb=[84,83,90];
        if (clutter && (x-49)**2+(y-55)**2<12) rgb=[52,52,52];
        for(let c=0;c<3;c++) out[i*4+c]=rgb[c]+light+i%5;
        out[i*4+3]=255;
    }
    return out;
}

test('a hand already up at startup works, removing it never leaves a phantom release',()=>{
    for(const [pose,want] of [['palm',Pose.palm],['point',Pose.upright],['short',Pose.pointing]]) {
        const read=createRecognizer({},CAMERA_SIDE);
        const raised=room(pose);
        for(let i=0;i<15;i++) read(raised,i*100);
        assert.equal(read(raised,1500),want);
        if (pose==='palm') assert.equal(read(room('fist'),1600),Pose.fist);
        for(let j=0;j<12;j++) assert.equal(read(room('empty'),1700+j*65),Pose.absent);
        assert.equal(read(room('fist'),2600),Pose.uncertain,'lowering cancels the anchor');
    }
});

test('the cuff cannot become a pointer on an empty wall after a hand-up start',()=>{
    for(const gap of [65,390]) {
        const read=createRecognizer({},CAMERA_SIDE);
        const first=room('palm',0,true);
        const wall=room('empty');
        for(let i=0;i<16;i++) read(first,i*100);
        assert.equal(read(first,1600),Pose.palm);
        assert.equal(read(room('fist',0,true),1680),Pose.fist);
        for(let i=0;i<15;i++) assert.equal(read(wall,1680+gap+i*65),Pose.absent);
        assert.equal(read(room('point'),3100),Pose.upright,'a fresh finger can reacquire');
    }
});

test('exposure change, sleeve, interior shadows and large edge motion do not swallow the hand',()=>{
    const aim={}, read=createRecognizer(aim,CAMERA_SIDE);
    for(let i=0;i<16;i++) read(room('empty'),i*100);
    let at=1600;
    for(const [pose,want] of [['palm',Pose.palm],['fist',Pose.fist],['palm',Pose.palm],
        ['split',Pose.split],['point',Pose.upright],['short',Pose.pointing]]) {
        for(let j=0;j<5;j++) assert.equal(read(room(pose,-37+j,true),at+=65),want,pose);
    }
    assert.ok(aim.tx>0.4 && aim.tx<0.5 && aim.ty>0.33 && aim.ty<0.47);
    assert.equal(read(room('empty'),at+70),Pose.absent);
});

test('colour is optional, a clipped hand gives feedback and a distant fist cannot fire',()=>{
    const aim={}, read=createRecognizer(aim);
    for(let i=0;i<16;i++) read(sample('empty'),i*100);
    const glove=sample('palm');
    for(let i=0;i<glove.length;i+=4) if (glove[i]>100) glove.set([68,134,160],i);
    assert.equal(read(glove,1650),Pose.palm);
    assert.equal(read(sample('fist'),2040),Pose.uncertain,'no fist across a gap');
    assert.equal(aim.hint,Hint.spread);
    assert.equal(read(sample('palm',1,-34),2110),Pose.uncertain);
    assert.equal(aim.hint,Hint.frame);
    assert.equal(read(sample('empty'),2170),Pose.absent);
    assert.equal(aim.hint,Hint.none);
});

test('a short fist track expires beyond 550 ms even with a matching silhouette',()=>{
    const read=calibrated();
    assert.equal(read(sample('palm'),1600),Pose.palm);
    assert.equal(read(sample('fist'),1680),Pose.fist);
    assert.equal(read(sample('fist'),1999),Pose.fist);
    assert.equal(read(sample('fist'),2550),Pose.uncertain);
    assert.equal(read(sample('empty'),2600),Pose.absent);
});

test('a long render hitch needs three prior closed frames and a fresh matching fist',()=>{
    for (const [gap,dx,scale,want] of [[671,0,1,Pose.fist],[671,10,1,Pose.uncertain],
            [671,0,0.75,Pose.uncertain],[870,0,1,Pose.uncertain]]) {
        const read=calibrated();
        assert.equal(read(sample('palm'),1600),Pose.palm);
        for(let i=1;i<=3;i++) assert.equal(read(sample('fist'),1600+i*100),Pose.fist);
        assert.equal(read(sample('fist',scale,dx),1900+gap),want);
        assert.equal(read(sample('empty'),2000+gap),Pose.absent);
    }
});

function eyeChart(centres=[122],single=false) {
    const data=new Uint8ClampedArray(240*180*4).fill(160);
    for(const mid of centres) for(const dx of single?[-14]:[-14,14]) {
        for(let x=-7;x<=7;x++) for(let y=-11;y<=3;y++) {
            const p=4*((92+y)*240+mid+dx+x);
            if(y<=-8) data[p+1]=130;
            if(x*x/25+y*y/6.25<=1) data[p+1]=105;
        }
    }
    return data;
}

function portrait(centres=[158]) {
    const frame=eyeChart(centres);
    for(let y=0;y<180;y++) for(let x=120;x<240;x++){
        if(((x-158)/28)**2+((y-92)/37)**2<=1) {
            const i=4*(y*240+x);
            frame[i]=196;
            frame[i+2]=139;
        }
    }
    return frame;
}

// The wide view and the fine crop must describe the same frame.
function sensorView(hand,centres) {
    const frame=portrait(centres);
    for(let y=0;y<180;y++) for(let x=0;x<120;x++){
        const j=4*(Math.floor(y/0.75)*CAMERA_SIDE+Math.floor(x/0.75));
        frame.set(hand.subarray(j,j+4),4*(y*240+x));
    }
    return frame;
}

function shoulderWithTrim(pose,slope) {
    const hand=shoulder(pose);
    for(let y=12;y<187;y++) for(let x=59;x<=69;x++){
        const i=4*(y*CAMERA_SIDE+x+Math.round((y-162)*slope));
        if (hand[i]===183) hand.set([167,112,92],i);
    }
    return hand;
}

test('isolate the player before choosing between the real eye pair and matching wall marks',()=>{
    const matte=createPersonMask(240,180,CAMERA_SIDE,CAMERA_ROWS,0.5,1);
    const frame=portrait([94,158]);
    const locate=createEyeLocator();
    assert.equal(locate(frame,240,180),null);
    matte.estimate(frame,0);
    assert.deepEqual(locate(frame,240,180,matte),[158,92,28]);
    const blank=eyeChart([94]);
    matte.estimate(blank,500);
    assert.equal(locate(blank,240,180,matte),null);
});

test('a moving patch away from the head and arms cannot enter the hand proposals',()=>{
    const matte=createPersonMask(240,180,CAMERA_SIDE,CAMERA_ROWS,0.5,1);
    const hand=shoulder('empty'),run=createRecognizer({},CAMERA_SIDE,CAMERA_ROWS);
    for(let i=0;i<24;i++){
        const crop=hand.slice(), x=40+2*i;
        if(i>=16) for(let u=-21;u<=21;u++) for(let v=-25;v<=25;v++)
            if((u/21)**2+(v/25)**2<1) crop.set([158,98,77],4*((70+v)*CAMERA_SIDE+x+u));
        matte.estimate(sensorView(crop),i*100);
        const mask=matte.project(crop);
        assert.equal(mask[70*CAMERA_SIDE+x],0);
        const pose=run(crop,i*100,mask);
        if(i>=16) assert.equal(pose,Pose.absent);
    }
});

for(const slope of [0,0.3]) test(`warm trim (slope ${slope}) cannot extend an index, cover the hand or linger`,()=>{
    const matte=createPersonMask(240,180,CAMERA_SIDE,CAMERA_ROWS,.5,1);
    const aim={},run=createRecognizer(aim,CAMERA_SIDE,CAMERA_ROWS);
    let at=0;
    for(const [pose,expected,n] of [
        ['empty',Pose.absent,18],['point',Pose.upright,20],['forward',Pose.pointing,6],
        ['palm',Pose.palm,5],['fist',Pose.fist,5],['empty',Pose.absent,6]
    ]){
        const hand=shoulderWithTrim(pose,slope);
        const full=sensorView(hand);
        for(let i=0;i<n;i++){
            at+=100;
            matte.estimate(full,at);
            const guide=matte.project(hand);
            assert.equal(guide[42*CAMERA_SIDE+64-Math.round(120*slope)],0);
            if(pose!=='empty') assert.equal(guide[162*CAMERA_SIDE+64],1);
            const result=run(hand,at,guide);
            if(i===n-1) assert.equal(result,expected,pose);
        }
    }
});

test('only an isolated pair supplies a mirrored eye centre in guide units',()=>{
    const find=createEyeLocator(), cue={};
    const pair=find(eyeChart(),240,180);
    assert.deepEqual(pair,[122,92,28]);
    eyeGuide(pair,240,180,120,cue);
    const start=cue.ex;
    assert.ok(start<0.5 && cue.ey>0.5 && cue.es===28/120);
    eyeGuide(find(eyeChart([140]),240,180),240,180,120,cue);
    assert.ok(Math.abs(cue.ex-start+18/120)<1e-6);
    for(const frame of [eyeChart([],false),eyeChart([130],true),eyeChart([94,160]),new Uint8Array(0)]) {
        const missing=find(frame,240,180);
        assert.equal(missing,null);
        eyeGuide(missing,240,180,120,cue);
        assert.deepEqual(cue,{ex:0,ey:0,es:0});
    }
});

test('both mirror settings measure a fresh point without storing eye cues across frames',async()=>{
    const camera=createHandCamera(), track={readyState:'live',stop(){},addEventListener(){}};
    const video={currentTime:0,readyState:4,videoWidth:640,videoHeight:480,play(){},pause(){}};
    const original=Object.getOwnPropertyDescriptor(navigator,'mediaDevices');
    let hand,clock=0,eyes;
    globalThis.window={isSecureContext:true};
    globalThis.document={hidden:false,createElement(tag) {
        if(tag==='video') return video;
        return {getContext() {return {canvas:this,drawImage(){},clearRect(){},
            getImageData:()=>({data:this.width===CAMERA_SIDE?hand:sensorView(hand,eyes)})};}};
    }};
    Object.defineProperty(navigator,'mediaDevices',{configurable:true,value:{getUserMedia:async()=>({
        getTracks:()=>[track],getVideoTracks:()=>[track]
    })}});
    const now=Object.getOwnPropertyDescriptor(performance,'now');
    Object.defineProperty(performance,'now',{configurable:true,value:()=>clock});
    function read() {
        clock+=100;
        video.currentTime+=0.1;
        return camera.read();
    }
    try {
        for(const mirror of [false,true]) {
            eyes=[158];
            await camera.start(mirror,false);
            hand=shoulder('point');
            for(let i=0;i<16;i++) read();
            assert.equal(read(),Pose.upright);
            assert.equal(camera.es,0);
            hand=shoulder('forward');
            assert.equal(read(),Pose.pointing);
            assert.ok(camera.es>0.2 && camera.ex<0.5);
            assert.equal(!!camera.takePreview(),mirror);
            assert.equal(camera.read(),Pose.none);
            assert.equal(camera.es,0);
            eyes=[];
            assert.equal(read(),Pose.pointing);
            assert.equal(camera.es,0);
            camera.stop();
            assert.equal(camera.ex,0);
        }
    } finally {
        camera.stop();
        if(now) Object.defineProperty(performance,'now',now);
        else delete performance.now;
        if(original) Object.defineProperty(navigator,'mediaDevices',original);
        else delete navigator.mediaDevices;
        delete globalThis.window;
        delete globalThis.document;
    }
});

test('preview estimate ignores flat backgrounds and locates a central oval',()=>{
    const pixels=new Uint8ClampedArray(240*180*4);
    assert.equal(faceOval(pixels,240,180),null);
    for(let y=0;y<180;y++) for(let x=0;x<240;x++)
        if (((x-132)/28)**2+((y-70)/36)**2<1) pixels.set([161,109,88,255],(y*240+x)*4);
    const [x,y,w,h]=faceOval(pixels,240,180);
    assert.ok(Math.abs(x-0.55)<0.02 && Math.abs(y-0.389)<0.02 && w>0.20 && h>0.32);
});

test('rejects motion elsewhere, a wall, lighting change and a lost hand',()=>{
    const read=calibrated();
    assert.equal(read(sample('box'),1600),Pose.uncertain);
    assert.equal(read(sample('palm'),1700),Pose.palm);
    assert.equal(read(sample('fist',1,27),1800),Pose.uncertain);
    assert.equal(read(sample('empty',1,0,0,66),1900),Pose.uncertain);
    assert.equal(read(sample('empty'),2000),Pose.absent);
    assert.equal(read(sample('fist'),2100),Pose.uncertain);
    assert.equal(read(sample('empty',1,0,0,66),2200),Pose.uncertain);
    assert.equal(read(sample('empty',1,0,0,66),3000),Pose.preparing);
    for(let i=0;i<16;i++) read(sample('empty',1,0,0,66),3100+i*100);
    assert.equal(read(sample('empty',1,0,0,66),4800),Pose.absent);
});

test('consent is opt-in and a late permission grant never reopens a stopped camera',async()=>{
    let requests=0, stops=0, grant;
    const camera=createHandCamera();
    assert.equal(camera.read(),Pose.stopped);
    globalThis.window={isSecureContext:true};
    globalThis.document={hidden:false};
    const original=Object.getOwnPropertyDescriptor(navigator,'mediaDevices');
    Object.defineProperty(navigator,'mediaDevices',{configurable:true,value:{getUserMedia(options) {
        requests++;
        assert.equal(options.audio,false);
        assert.equal(options.video.facingMode,'user');
        return new Promise(resolve=>{grant=resolve;});
    }}});
    try {
        assert.equal(requests,0);
        const pending=camera.start();
        assert.equal(requests,1);
        camera.stop();
        grant({getTracks:()=>[{stop(){stops++;}}]});
        await pending;
        assert.equal(stops,1);
        assert.equal(camera.read(),Pose.stopped);
        navigator.mediaDevices.getUserMedia=async()=>{throw new DOMException('Denied','NotAllowedError');};
        await camera.start();
        assert.equal(camera.read(),Pose.denied);
        window.isSecureContext=false;
        await camera.start();
        assert.equal(camera.read(),Pose.unavailable);
    } finally {
        if (original) Object.defineProperty(navigator,'mediaDevices',original);
        else delete navigator.mediaDevices;
        delete globalThis.window;
        delete globalThis.document;
    }
});

// A near hand fills a laptop guide. At this scale a square crop loses the
// wrist, and a folded thumb projects slightly beyond the other knuckles.
// These are geometric charts. No recorded camera pixels are test fixtures.
function shoulder(pose,dx=0,tilt=0) {
    const chart=sample(pose,1,0,tilt);
    const buf=new Uint8ClampedArray(CAMERA_SIDE*CAMERA_ROWS*4);
    for(let i=0;i<buf.length/4;i++) {
        const x=i%CAMERA_SIDE, y=Math.floor(i/CAMERA_SIDE);
        const u=(x-70-dx)/3.2, v=(y-167)/3.2;
        const col=Math.round(u+48), row=Math.round(v+54);
        const finger=col>=0 && col<SIDE && row>=0 && row<SIDE && chart[(row*SIDE+col)*4]>100;
        const thumb=pose==='fist' && (u-8)**2+(v+11)**2<13;
        const bg=x>141 && y>139 ? [100,71,55] : [183,173,151];
        buf.set(finger || thumb ? [117,86,67] : bg,i*4);
        buf[i*4+3]=255;
    }
    return buf;
}

function foreshortened(lit=true) {
    const buf=shoulder('empty');
    for(let y=120;y<208;y++) for(let x=28;x<130;x++) {
        const pad=lit && (x-101)**2+(y-150)**2<8**2;
        if (((x-76)/40)**2+((y-166)/32)**2<1)
            buf.set(pad ? [156,99,80] : [117,86,67],4*(y*CAMERA_SIDE+x));
    }
    return buf;
}

function touching() {
    const buf=shoulder('point');
    for(let y=60;y<148;y++) for(let x=42;x<105;x++) {
        if ((x-78)**2+Math.min(0,y-82)**2<17**2)
            buf.set([117,86,67],4*(y*CAMERA_SIDE+x));
    }
    return buf;
}

test('a foreshortened pad can continue a measured point but cannot start one',()=>{
    const aim={}, read=createRecognizer(aim,CAMERA_SIDE,CAMERA_ROWS);
    const wall=shoulder('empty');
    for(let i=0;i<15;i++) read(wall,i*100);
    const compact=foreshortened();
    assert.equal(read(compact,1600),Pose.uncertain);
    assert.equal(read(shoulder('forward'),1700),Pose.pointing);
    assert.equal(read(compact,1800),Pose.pointing);
    assert.ok(Math.abs(aim.tx-(1-101/159))<0.015 && Math.abs(aim.ty-150/239)<0.015);
    assert.equal(read(foreshortened(false),1900),Pose.uncertain);
    assert.equal(read(compact,2000),Pose.uncertain);
    assert.equal(read(shoulder('forward'),2100),Pose.pointing);
    assert.equal(read(compact,2500),Pose.uncertain);
});

test('touching fingers pause a tracked V without opening the wheel or acquiring a point',()=>{
    const read=createRecognizer({},CAMERA_SIDE,CAMERA_ROWS);
    const wall=shoulder('empty'), joined=touching();
    for(let i=0;i<15;i++) read(wall,i*100);
    assert.equal(read(joined,1600),Pose.uncertain);
    assert.equal(read(shoulder('palm'),1700),Pose.palm);
    assert.equal(read(shoulder('split'),1800),Pose.split);
    for(let i=0;i<4;i++) assert.equal(read(joined,1900+i*100),Pose.joined);
    assert.equal(read(shoulder('split'),2300),Pose.split);
    assert.equal(read(joined,2700),Pose.uncertain);
});

function lowContour(extra) {
    const buf=shoulder('empty');
    for(let y=126;y<204;y++) for(let x=50;x<113;x++) {
        const oval=((x-80)/18)**2+((y-180)/15)**2<1;
        const lobe=(x-87)**2+Math.min(0,y-(161-extra))**2<8**2 && y<181;
        if (oval || lobe) buf.set([117,86,67],4*(y*CAMERA_SIDE+x));
    }
    return buf;
}

test('a short lobe on a small low silhouette cannot acquire the cursor',()=>{
    const read=createRecognizer({},CAMERA_SIDE,CAMERA_ROWS);
    const wall=shoulder('empty');
    for(let i=0;i<15;i++) read(wall,i*100);
    for(let i=0;i<3;i++) assert.equal(read(lowContour(i*2),1600+i*80),Pose.uncertain);
    assert.equal(read(lowContour(8),1850),Pose.pointing);
});

test('a late close needs a new measurement in the same position at the same scale',()=>{
    const aim={}, read=createRecognizer(aim,CAMERA_SIDE,CAMERA_ROWS);
    const wall=shoulder('empty');
    for(let i=0;i<15;i++) read(wall,i*100);
    const palm=shoulder('palm',0,-0.21), fist=shoulder('fist');
    for(let i=0;i<4;i++) assert.equal(read(palm,1500+i*100),Pose.palm);
    assert.equal(read(fist,2079),Pose.fist);
    assert.equal(aim.lateClose,true);
    assert.equal(read(fist,2179),Pose.fist);
    assert.equal(aim.lateClose,false);
    assert.equal(read(palm,2279),Pose.palm);
    assert.equal(read(shoulder('fist',29),2560),Pose.uncertain);
    assert.equal(aim.lateClose,false);
    assert.equal(read(palm,2660),Pose.palm);
    assert.equal(read(fist,3020),Pose.uncertain);
    assert.equal(aim.lateClose,false);
});

test('near palm, raised thumb on a fist, V, release and exit in the tall crop',()=>{
    const aim={}, read=createRecognizer(aim,CAMERA_SIDE,CAMERA_ROWS);
    const wall=shoulder('empty');
    for(let i=0;i<15;i++) read(wall,i*100);
    let at=1600;
    for(const [pose,want] of [['palm',Pose.palm],['fist',Pose.fist],['split',Pose.split],
            ['palm',Pose.palm],['fist',Pose.fist],['palm',Pose.palm]]) {
        const buf=shoulder(pose);
        for(let i=0;i<6;i++) assert.equal(read(buf,at+=80),want,pose);
    }
    for(let i=0;i<8;i++) assert.ok([Pose.absent,Pose.uncertain].includes(read(wall,at+=80)));
    assert.equal(read(shoulder('fist'),at+100),Pose.uncertain);
});

test('near index keeps up with lateral motion and a short projection is distinct from a fist',()=>{
    const aim={}, read=createRecognizer(aim,CAMERA_SIDE,CAMERA_ROWS);
    const initial=shoulder('point');
    for(let i=0;i<15;i++) read(initial,i*100);
    assert.equal(read(initial,1510),Pose.upright);
    const start=aim.tx;
    assert.ok(aim.radius>0.20 && aim.radius<0.29);
    assert.equal(read(shoulder('point',-19),1590),Pose.upright);
    assert.ok(aim.tx-start>0.09);
    assert.equal(read(shoulder('forward'),1690),Pose.pointing);
    assert.equal(read(shoulder('fist'),1790),Pose.uncertain);
});

test('a sunlit vertical frame touching the knuckles cannot become the index',()=>{
    const read=createRecognizer({},CAMERA_SIDE,CAMERA_ROWS);
    function lit(pose) {
        const buf=shoulder(pose);
        for(let y=33;y<148;y++) for(let x=65;x<87;x++) {
            const p=(y*CAMERA_SIDE+x)*4;
            if (buf[p]===183) buf.set([167,137,99],p);
        }
        return buf;
    }
    const empty=lit('empty');
    for(let i=0;i<15;i++) read(empty,100*i);
    let at=1500;
    for(const [pose,want] of [['palm',Pose.palm],['fist',Pose.fist],['split',Pose.split],
            ['point',Pose.upright],['forward',Pose.pointing]]) {
        const frame=lit(pose);
        for(let i=0;i<4;i++) assert.equal(read(frame,at+=80),want,pose);
    }
    for(let i=0;i<6;i++) assert.ok([Pose.absent,Pose.uncertain].includes(read(empty,at+=80)));
});

// Synthetic knuckles in the lower half of a right-shoulder crop.
// The bright diagonal is the visible part of a finger lying across them.
function knuckles(cy,diagonal=false) {
    const buf=shoulder('empty');
    for(let i=0;i<buf.length/4;i++) {
        const x=i%CAMERA_SIDE-81, y=Math.floor(i/CAMERA_SIDE)-cy;
        const fist=x*x+y*y<23**2 || (x-12)**2+(y+4)**2<21**2;
        const lobe=(x+24)**2+(y+17)**2<15**2;
        if(!fist && !lobe) continue;
        const lit=diagonal && Math.abs(x+y)<5 && x>-14 && x<15;
        buf.set(lit ? [185,143,117] : [117,86,67],i*4);
    }
    return buf;
}

test('a crossing finger follows the highlight on the hand, never a cached tip',()=>{
    const aim={}, read=createRecognizer(aim,CAMERA_SIDE,CAMERA_ROWS);
    const empty=shoulder('empty');
    for(let i=0;i<15;i++) read(empty,100*i);
    assert.equal(read(knuckles(166),1500),Pose.pointing);
    assert.ok(aim.ty<0.63);
    assert.equal(read(knuckles(166,true),1600),Pose.pointing);
    assert.ok(Math.abs(aim.ty-0.75)<0.035 && Math.abs(aim.tx-0.56)<0.035);
    assert.equal(read(empty,1700),Pose.uncertain);
    assert.equal(read(knuckles(218),1800),Pose.uncertain,'lowering cannot restart a cursor');
});
