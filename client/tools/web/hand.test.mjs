import test from 'node:test';
import assert from 'node:assert/strict';
import {createHandCamera,createRecognizer,faceOval,Pose} from './hand.mjs';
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
