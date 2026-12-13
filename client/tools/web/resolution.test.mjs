import test from 'node:test';
import assert from 'node:assert/strict';
import {canvasExtent} from './host.mjs';

test('physical pixels are bounded on high-DPI and narrow devices', () => {
    assert.deepEqual(canvasExtent(1024, 768, 1, false), [1024, 768]);
    assert.deepEqual(canvasExtent(1280, 720, 2, false), [2560, 1440]);
    assert.deepEqual(canvasExtent(0, 0, 2, false), [1, 1]);
    for (const [w,h,coarse,ram,cap] of [[1920,1080,false,8,4147200],
        [1800,1024,false,4,2400000],[844,390,true,8,1600000],[390,844,true,4,1100000]]) {
        const [x,y] = canvasExtent(w,h,3,coarse,ram);
        assert.ok(Math.abs(x*y-cap) < 3000);
        assert.ok(Math.abs(x/y-w/h) < .004);
    }
    assert.equal(canvasExtent(10000, 380, 2, false)[0], 4096);
    assert.equal(canvasExtent(320, 4200, 2, true)[1], 2560);
});
