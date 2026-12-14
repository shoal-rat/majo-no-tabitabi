import test from 'node:test';
import assert from 'node:assert/strict';
import {connectTrackpad} from './host.mjs';

function surface() {
    const canvas = new EventTarget();
    canvas.getBoundingClientRect = () => ({left:10, top:20, width:1000, height:500});
    const posts = [];
    let on = true;
    const reset = connectTrackpad(canvas, () => on, (...args) => posts.push(args));
    let clock = 800;
    function fire(props = {}, type = 'wheel') {
        const e = new Event(type, {cancelable:true});
        Object.defineProperty(e, 'timeStamp', {value: clock += 16});
        Object.assign(e,{deltaMode:0, deltaX:0, deltaY:0, clientX:260, clientY:420},props);
        return !canvas.dispatchEvent(e);
    }
    return {posts, fire, reset, disable() { on = false; }};
}

test('high-resolution pans use the canvas rectangle, keeping both axes', () => {
    const t = surface();
    assert.ok(t.fire({deltaX:3.75,deltaY:-8.5}));
    assert.deepEqual(t.posts[0],['trackpad',0.25,0.8,3.75,-8.5,0]);
    assert.ok(t.fire({deltaY:100})); // a fling within the same stroke
    t.reset();
    assert.equal(t.fire({deltaY:100}),false);
});

test('disabled mode, normal wheel notches and keyboard modifiers bypass the bridge', () => {
    const t = surface();
    for (const props of [{deltaMode:1,deltaY:3},{deltaMode:2,deltaY:1},{deltaY:120},
        {deltaY:-100},{deltaY:1,metaKey:true},{deltaY:NaN}]) assert.equal(t.fire(props),false);
    t.disable();
    assert.equal(t.fire({deltaY:3.1}),false);
    assert.equal(t.fire({deltaY:4,ctrlKey:true}),false);
    assert.equal(t.fire({scale:1.1},'gesturestart'),false);
    assert.equal(t.posts.length,0);
});

test('Chromium and WebKit pinches are incremental and cannot also pan', () => {
    const t = surface();
    assert.ok(t.fire({deltaY:-10,ctrlKey:true}));
    assert.ok(t.posts[0][5] > 1);
    assert.ok(t.fire({scale:1},'gesturestart'));
    assert.ok(t.fire({scale:1.2},'gesturechange'));
    assert.ok(t.fire({deltaY:5,ctrlKey:true}));
    assert.ok(t.fire({scale:1.5},'gesturechange'));
    assert.ok(t.fire({},'gestureend'));
    assert.ok(t.fire({deltaY:-2,ctrlKey:true}));
    assert.deepEqual(t.posts.slice(1).map(p=>p[5]),[1.2,1.25]);
    for (const p of t.posts) assert.deepEqual(p.slice(3,5),[0,0]);
    t.reset();
    assert.equal(t.fire({scale:2},'gesturechange'),false);
});
