// Silhouette fixtures for Node and the isolated Web export smoke test.
// This module is never shipped with the game. No live camera is used.
import {SIDE} from './hand.mjs';

export function sample(pose, scale=1, dx=0, angle=0, brightness=0, dy=0) {
    const buf = new Uint8ClampedArray(SIDE*SIDE*4);
    const capsule = (x,y,x0,y0,x1,y1,r) => {
        const a=x1-x0, b=y1-y0;
        const t=Math.max(0,Math.min(1,((x-x0)*a+(y-y0)*b)/(a*a+b*b)));
        return Math.hypot(x-x0-t*a,y-y0-t*b)<=r;
    };
    for(let i=0; i<SIDE*SIDE; i++) {
        const u=(i%SIDE-48-dx)/scale, v=(Math.floor(i/SIDE)-54-dy)/scale;
        const x=u*Math.cos(angle)+v*Math.sin(angle), y=v*Math.cos(angle)-u*Math.sin(angle);
        let fg = false;
        if (pose==='box') fg = Math.abs(x)<20 && Math.abs(y)<22;
        else if (pose!=='empty') {
            fg = capsule(x,y,0,-2,0,3,11) || capsule(x,y,0,9,1,55,6);
            if(pose==='palm') {
                fg ||= capsule(x,y,-7,-4,-14,-26,2.4) || capsule(x,y,-2,-5,-4,-30,2.4)
                    || capsule(x,y,3,-6,6,-27,2.3) || capsule(x,y,7,-4,15,-21,2.1)
                    || capsule(x,y,-8,2,-19,-10,2.9);
            }
            if(pose==='split') fg ||= capsule(x,y,-5,-6,-12,-28,2.6) || capsule(x,y,2,-9,10,-29,2.7);
            if(pose==='point') fg ||= capsule(x,y,4,-6,6,-27,2.5);
            if(pose==='forward') fg ||= capsule(x,y,2,-6,4,-18,2.5);
            if(pose==='short') fg ||= capsule(x,y,2,-6,4,-16,2.5);
        }
        const noise = i*73%9 + brightness;
        buf[i*4]=(fg ? 172 : 52)+noise;
        buf[i*4+1]=(fg ? 109 : 67)+noise;
        buf[i*4+2]=(fg ? 88 : 63)+noise;
        buf[i*4+3]=255;
    }
    return buf;
}
