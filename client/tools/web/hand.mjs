// A local, short-lived foreground model for a fixed laptop camera. Samples a small
// square on the player's right. No photo, device label or permission state is saved.
// The only values exposed to the game match systems/input/hand_source.gd.
export const Pose = Object.freeze({none:-1, absent:0, palm:1, fist:2, split:3,
    uncertain:4, preparing:5, denied:6, unavailable:7, stopped:8, upright:9, pointing:10});
export const SIDE = 96;
const N = SIDE * SIDE;

export function createRecognizer(aim={}) {
    const bg = new Float32Array(N*4);
    const mask = new Uint8Array(N);
    const queue = new Int32Array(N);
    const part = new Int32Array(N);
    const depth = new Int16Array(N);
    let count = 0, start = -1, washedOut = -1, anchor = null;
    return function recognize(rgb, now) {
        if (start < 0) start = now;
        if (now - start < 1450 || count < 7) {
            // Let exposure settle before giving the last few frames the most weight.
            const k = count++ ? 0.42 : 1;
            for (let i=0; i<rgb.length; i++) bg[i] += (rgb[i]-bg[i])*k;
            return Pose.preparing;
        }
        mask.fill(0);
        let area = 0;
        for (let i=SIDE+1; i<N-SIDE-1; i++) {
            if (i%SIDE===0 || i%SIDE===SIDE-1) continue;
            const p = i*4;
            const r = rgb[p]-bg[p], g = rgb[p+1]-bg[p+1], b = rgb[p+2]-bg[p+2];
            if (r*r+g*g+b*b > 2600 || Math.max(r,g,b)-Math.min(r,g,b)>36) {
                mask[i] = 1;
                area++;
            } else {
                // Follow slow daylight changes without learning a stationary hand.
                for (let c=p; c<p+3; c++) bg[c] += (rgb[c]-bg[c]) * 0.025;
            }
        }
        if (area < 110) { anchor = null; washedOut = -1; return Pose.absent; }
        if (area > N*0.58) {
            // Moving the laptop or switching on a lamp invalidates the background.
            anchor = null;
            if (washedOut < 0) washedOut = now;
            if (now-washedOut < 700) return Pose.uncertain;
            washedOut = start = -1;
            count = 0;
            return Pose.preparing;
        }
        washedOut = -1;

        // Retain a single connected foreground object. Reject tiny motion, the
        // whole room changing brightness, and features cut off by a side edge.
        let best = 0;
        for (let i=0; i<N; i++) {
            if (!mask[i]) continue;
            let n = 1;
            queue[0] = i;
            mask[i] = 0;
            for (let j=0; j<n; j++) {
                const q = queue[j];
                for (let k=0; k<4; k++) {
                    const v = q + (k===0 ? -1 : k===1 ? 1 : k===2 ? -SIDE : SIDE);
                    if (mask[v]) { mask[v] = 0; queue[n++] = v; }
                }
            }
            if (n > best) {
                best = n;
                part.set(queue.subarray(0,n));
            }
        }
        if (best < 110) return Pose.absent;
        depth.fill(0);
        let top = SIDE, left = SIDE, right = 0, bottom = 0;
        for (let i=0; i<best; i++) {
            const v = part[i], x = v%SIDE, y = Math.floor(v/SIDE);
            depth[v] = 2000;
            top = Math.min(top,y);
            bottom = Math.max(bottom,y);
            left = Math.min(left,x);
            right = Math.max(right,x);
        }
        if (top < 2 || left < 2 || right >= SIDE-2) return Pose.uncertain;
        // Chamfer distance to the contour. Use the palm as the scale and
        // centre, so a long sleeve below the wrist cannot simulate fingers.
        for (let i=SIDE+1; i<N-SIDE-1; i++) {
            if (depth[i]) depth[i] = Math.min(depth[i-1]+3,depth[i-SIDE]+3,
                depth[i-SIDE-1]+4,depth[i-SIDE+1]+4);
        }
        let center = 0;
        for (let i=N-SIDE-2; i>SIDE; i--) {
            if (!depth[i]) continue;
            depth[i] = Math.min(depth[i],depth[i+1]+3,depth[i+SIDE]+3,
                depth[i+SIDE-1]+4,depth[i+SIDE+1]+4);
            if (depth[i] >= depth[center]) center = i;
        }
        const radius = depth[center]/3, cx = center%SIDE, cy = Math.floor(center/SIDE);
        if (radius < 5 || radius > 21 || bottom-cy < radius*1.1) return Pose.uncertain;
        // Measure the direction of extended fingers, excluding the thumb and sleeve.
        // Rotate the scan rows back into palm space before counting finger gaps.
        let dx=0, dy=0;
        for (let i=0; i<best; i++) {
            const x=part[i]%SIDE-cx, y=cy-Math.floor(part[i]/SIDE);
            const reach=Math.hypot(x,y);
            if (y<radius*0.65 || reach < radius*1.68 || reach>radius*3.6) continue;
            const weight=Math.max(0,reach/radius-1.6);
            dx+=x*weight;
            dy+=y*weight;
        }
        const fingers=Math.atan2(dx,dy);
        // Counterbalance the longer middle finger with the short visible segment
        // just below the palm. Bound the correction when only the wrist turns.
        let wx=0, wy=0;
        for (let i=0; i<best; i++) {
            const x=part[i]%SIDE-cx, y=Math.floor(part[i]/SIDE)-cy;
            const r=Math.hypot(x,y);
            if (r<radius*1.25 || r>radius*1.92 || y<radius*0.68) continue;
            wx-=x;
            wy+=y;
        }
        const offset=wy ? Math.atan2(wx,wy)-fingers : 0;
        const theta=fingers+Math.max(-0.15,Math.min(0.15,offset*0.66));
        const cs=Math.cos(theta), sn=Math.sin(theta);
        aim.roll=-theta*180/Math.PI;
        const height = (cy-top)/radius;
        let spread = 0, split = 0, single = 0;
        for (let y=cy-Math.ceil(radius*3.6); y<=cy-radius*0.76; y++) {
            let runs = 0, a = SIDE, b = 0, width = 0;
            const reach=Math.ceil(radius*2.9);
            for (let x=cx-reach; x<=cx+reach; x++) {
                const px=Math.round(cx+(x-cx)*cs-(y-cy)*sn);
                const py=Math.round(cy+(x-cx)*sn+(y-cy)*cs);
                if (px>=0 && px<SIDE && py>=0 && py<SIDE && depth[py*SIDE+px]) { width++; continue; }
                if (width >= 2 && width <= radius*0.88) {
                    runs++;
                    a = Math.min(a,x-width);
                    b = x;
                }
                width = 0;
            }
            if (runs===1 && cy-y>radius*1.17) single++;
            if (runs>=3 && b-a>radius*1.2) spread++;
            if (runs===2 && b-a>radius && cy-y>radius*1.4) split++;
        }
        if (spread >= Math.max(2,radius*0.25) && height > 1.55 && height < 4.5) {
            if (Math.abs(aim.roll)>48) return Pose.uncertain;
            anchor = {cx,cy,radius};
            return Pose.palm;
        }
        // A long upright silhouette invokes the wheel. A shorter projected index
        // or an oblique one moves the screen cursor. Never infer depth from a fist.
        if (single>=Math.max(3,radius*0.3) && spread<2 && split<radius*0.32) {
            let far=0, tip=0;
            for (let i=0; i<best; i++) {
                const v=part[i], x=v%SIDE-cx, y=cy-Math.floor(v/SIDE);
                if (y<radius*0.65) continue;
                const d=x*x+y*y;
                if (d>far) { far=d; tip=v; }
            }
            const reach=Math.sqrt(far)/radius;
            if (reach>1.55 && reach<3.95) {
                // Average a small patch at the tip to suppress pixel jitter.
                let n=0, tx=0, ty=0;
                for(let i=0;i<best;i++) {
                    const x=part[i]%SIDE, y=Math.floor(part[i]/SIDE);
                    if ((x-tip%SIDE)**2+(y-Math.floor(tip/SIDE))**2>radius*radius*0.12) continue;
                    tx+=x; ty+=y; n++;
                }
                tx/=n; ty/=n;
                aim.tx=1-tx/(SIDE-1);
                aim.ty=ty/(SIDE-1);
                return reach>2.32 && Math.abs(tx-cx)<0.55*(cy-ty) ? Pose.upright : Pose.pointing;
            }
        }
        // A compact object alone is never enough to cast. It must remain
        // near the hand that opened, with a similar palm width.
        if (!anchor || Math.hypot(cx-anchor.cx,cy-anchor.cy) > anchor.radius*1.45 ||
            radius < anchor.radius*0.6 || radius > anchor.radius*1.6) return Pose.uncertain;
        if (split >= radius*0.55 && height > 1.9 && spread < 2) return Pose.split;
        if (height < 1.52 && right-left < radius*3.4 && !spread && !split) return Pose.fist;
        return Pose.uncertain;
    };
}

// Browsers without Shape Detection use a conservative central oval estimate for
// the small mirror. Reject broad flat backgrounds. No identity or history is kept.
export function faceOval(pixels,w,h) {
    let n=0, sx=0, sy=0, xx=0, yy=0;
    for(let y=2;y<h*0.77;y+=3) for(let x=Math.round(w*0.32);x<w*0.78;x+=3) {
        const i=(y*w+x)*4, r=pixels[i], g=pixels[i+1], b=pixels[i+2];
        const cr=128+0.5*r-0.4187*g-0.0813*b, cb=128-0.1687*r-0.3313*g+0.5*b;
        if (r<37 || cr<133 || cr>183 || cb<73 || cb>130 || r<=b) continue;
        n++; sx+=x; sy+=y; xx+=x*x; yy+=y*y;
    }
    if (n<35) return null;
    const x=sx/n, y=sy/n;
    const width=4*Math.sqrt(xx/n-x*x), height=4*Math.sqrt(yy/n-y*y);
    if (!(width>w*0.075 && width<w*0.39 && height>width*0.86 && height<width*1.96 &&
        n*9 > width*height*0.28 && height<h*0.74)) return null;
    return [x/w,y/h,width/w,height/h];
}

export function createHandCamera() {
    const api={start,read,stop,roll:0,tx:0,ty:0,fx:0,fy:0,fw:0,fh:0,
        takePreview() { const data=latest; latest=null; return data; }};
    let mirror=null, latest=null, detector=null, busy=false, smooth=false;
    let lastPreview=-Infinity, lastFace=-Infinity;
    function region(box) {
        [api.fx,api.fy,api.fw,api.fh]=box || [0,0,0,0];
    }
    function preview(now,w,h) {
        if (!mirror || now-lastPreview<75) return;
        lastPreview=now;
        const height=Math.min(320,Math.round(h*240/w));
        if (mirror.canvas.height!==height) mirror.canvas.height=height;
        mirror.drawImage(video,0,0,240,height);
        latest=mirror.getImageData(0,0,240,height).data;
        if (!smooth || busy || now-lastFace<330) return;
        lastFace=now;
        if (!detector) { region(faceOval(latest,240,height)); return; }
        const id=epoch;
        busy=true;
        detector.detect(mirror.canvas).then(faces=>{
            if (epoch!==id) return;
            const box=faces[0]?.boundingBox;
            region(box && [(box.x+box.width/2)/240,(box.y+box.height/2)/height,box.width/240,box.height/height]);
        }).catch(()=>{ if (epoch===id) { detector=null; region(null); } })
            .finally(()=>{ if (epoch===id) busy=false; });
    }
    let epoch = 0, stream = null, video = null, context = null, recognize = null;
    let state = Pose.stopped, fresh = false, previous = -1, sampled = -Infinity;
    function stop(status=Pose.stopped) {
        epoch++;
        state = status;
        stream?.getTracks().forEach(track=>track.stop());
        if (video) { video.pause(); video.srcObject = null; }
        if (context) context.canvas.width = 0;
        stream = video = context = recognize = null;
        if (mirror) mirror.canvas.width=0;
        mirror=latest=detector=null;
        busy=smooth=false;
        lastPreview=lastFace=-Infinity;
        api.roll=api.tx=api.ty=0;
        region(null);
        fresh = false;
        previous = -1;
        sampled = -Infinity;
    }
    async function start(show=false,retouch=false) {
        stop(Pose.none);
        const id = epoch;
        if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia || document.hidden) {
            stop(Pose.unavailable);
            return;
        }
        try {
            const opened = await navigator.mediaDevices.getUserMedia({audio:false,video:{
                facingMode:'user',width:{ideal:640},height:{ideal:480},frameRate:{ideal:18,max:24}}});
            if (epoch !== id || document.hidden) {
                opened.getTracks().forEach(track=>track.stop());
                return;
            }
            stream = opened;
            const track = stream.getVideoTracks()[0];
            if (!track || track.readyState !== 'live') { stop(Pose.unavailable); return; }
            track.addEventListener('ended',()=>{ if (id===epoch) stop(Pose.unavailable); });
            const canvas = document.createElement('canvas');
            canvas.width = canvas.height = SIDE;
            context = canvas.getContext('2d',{willReadFrequently:true});
            if (!context) { stop(Pose.unavailable); return; }
            video = document.createElement('video');
            video.muted = video.playsInline = true;
            video.srcObject = opened;
            recognize = createRecognizer(api);
            if (show) {
                const c=document.createElement('canvas');
                c.width=240;
                mirror=c.getContext('2d',{willReadFrequently:true});
                smooth=retouch;
                if (smooth && window.FaceDetector) {
                    try { detector=new window.FaceDetector({fastMode:true,maxDetectedFaces:1}); }
                    catch { detector=null; }
                }
            }
            function update() {
                if (epoch !== id) return;
                fresh = true;
                video.requestVideoFrameCallback(update);
            }
            if (video.requestVideoFrameCallback) video.requestVideoFrameCallback(update);
            await video.play();
        } catch (e) {
            if (epoch === id) stop(e.name==='NotAllowedError' ? Pose.denied : Pose.unavailable);
        }
    }
    function read() {
        if (!video) return state;
        if (stream.getVideoTracks()[0]?.muted) return Pose.none;
        const now = performance.now();
        if (now - sampled < 50 || video.readyState < 2) return Pose.none;
        if (video.requestVideoFrameCallback) {
            if (!fresh) return Pose.none;
            fresh = false;
        } else {
            const frame = video.getVideoPlaybackQuality?.().totalVideoFrames ?? video.currentTime;
            if (previous === frame) return Pose.none;
            previous = frame;
        }
        sampled = now;
        // Raw front video is not mirrored. The right shoulder is on the left.
        const w = video.videoWidth, h = video.videoHeight;
        const side = Math.floor(Math.min(w*0.48,h*0.90));
        try {
            preview(now,w,h);
            context.drawImage(video,w*0.02,h*0.47-side*0.5,side,side,0,0,SIDE,SIDE);
            return recognize(context.getImageData(0,0,SIDE,SIDE).data,now);
        } catch {
            stop(Pose.unavailable);
            return state;
        }
    }
    return api;
}
