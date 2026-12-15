import {createPersonMask} from './person.mjs';

// A local, short-lived foreground model over the player's right shoulder.
// No photo, device label or permission state is saved.
// The only values exposed to the game match systems/input/hand_source.gd.
export const Pose = Object.freeze({none:-1, absent:0, palm:1, fist:2, split:3,
    uncertain:4, preparing:5, denied:6, unavailable:7, stopped:8, upright:9, pointing:10, joined:11});
export const SIDE = 96;
// The visible square is for aiming. Keep the knuckles and wrist below it
// in the analysis crop without rescaling the hand into an oval.
export const CAMERA_SIDE = 160;
export const CAMERA_ROWS = 240;
export const Hint = Object.freeze({none:0, seen:1, frame:2, closer:3, spread:4, light:5});

export function createRecognizer(aim={}, resolution=SIDE, rows=resolution) {
    const SIDE=resolution, N=SIDE*rows, unit=SIDE/96;
    const bg = new Float32Array(N*4);
    const motion = new Uint8Array(N);
    const colour = new Uint8Array(N);
    const mask = new Uint8Array(N);
    const queue = new Int32Array(N);
    const part = new Int32Array(N);
    const depth = new Int16Array(N);
    const levels = new Uint16Array(511);
    const reds = new Uint16Array(511);
    const minArea = Math.round(N*0.0075);
    let count = 0, start = -1, washedOut = -1;
    let ax=0, ay=0, ar=0, lastSeen=-Infinity, trackedColour=false;
    let lastPose=Pose.absent, refreshOnExit=false, folding=false;
    let lastX=0, lastY=0, amberRoom=false, fistFrames=0;

    function median(hist, n) {
        let left = n>>1;
        for (let i=0; i<hist.length; i++) {
            left -= hist[i];
            if (left<0) return i-255;
        }
        return 0;
    }

    return function recognize(rgb, now, foreground=null) {
        aim.hint=Hint.none;
        aim.lateClose=false;
        if (start < 0) start = now;
        if (now - start < 1450 || count < 7) {
            // Let exposure settle before giving the last few frames the most weight.
            const k = count++ ? 0.42 : 1;
            for (let i=0; i<rgb.length; i++) bg[i] += (rgb[i]-bg[i])*k;
            return Pose.preparing;
        }
        // Estimate exposure drift separately from local changes. Use a second,
        // spatial colour proposal even when a raised hand was in the first frame.
        levels.fill(0);
        reds.fill(0);
        let samples=0, amber=0, all=0;
        for (let y=2;y<rows;y+=5) for (let x=2;x<SIDE;x+=5) {
            // Sample colour over the crop. Use only its border for exposure.
            const p=(y*SIDE+x)*4;
            const r=rgb[p]-rgb[p+1], yellow=rgb[p+1]-rgb[p+2];
            if (rgb[p+1]>105 && r>15 && yellow>25 && r<=1.1*yellow+1) amber++;
            all++;
            if (x>SIDE*0.16 && x<SIDE*0.84 && y>rows*0.15 && y<rows*0.91) continue;
            levels[255+Math.round(rgb[p+1]-bg[p+1])]++;
            reds[255+rgb[p]-rgb[p+1]]++;
            samples++;
        }
        // An amber wall or sunlit frame can connect to a real fist
        // and make its top edge look like a vertical index. Separate
        // red from yellow only in that light, with hysteresis at entry.
        amberRoom=amber>all*(amberRoom ? 0.012 : 0.03);
        const drift=median(levels,samples);
        const warmth=Math.max(0,Math.min(31,median(reds,samples)));
        const shift=Math.abs(drift)<=48 ? drift : 0;
        let area=0, warm=0;
        for (let i=SIDE+1; i<N-SIDE-1; i++) {
            if (i%SIDE===0 || i%SIDE===SIDE-1) continue;
            const p = i*4;
            // Use room pixels for exposure only. Both hand proposals
            // must be inside the current person's silhouette.
            if (foreground && !foreground[i]) {
                colour[i]=motion[i]=0;
                continue;
            }
            const R=rgb[p], G=rgb[p+1], B=rgb[p+2];
            const r=R-bg[p]-shift, g=G-bg[p+1]-shift, b=B-bg[p+2]-shift;
            const delta=Math.max(r,g,b)-Math.min(r,g,b);
            const moved=r*r+g*g+b*b>2600 || delta>23;
            // Relative chroma separates a hand from its shadow and an attached
            // cuff. The independent motion path also works with gloves or cool light.
            const red=R-G;
            const candidate=red>Math.max(5,Math.min(18,warmth*1.35+4),G*0.05) && R-B>Math.max(8,red*0.48) &&
                red<105 && G-B<red*1.6+12 && R>15 &&
                (!amberRoom || red>1.1*(G-B)+1);
            colour[i]=+candidate;
            if (candidate) warm++;
            motion[i]=+moved;
            if (moved) area++;
            else {
                for (let c=p; c<p+3; c++) bg[c]+=(rgb[c]-bg[c])*0.025;
            }
        }
        // The first charge can stall rendering. Match hand_cast.gd and keep
        // the geometry a little longer only for a confirmed, stationary fist.
        // Never replay an old pose or accept an opening across the gap.
        const gap=now-lastSeen;
        const resumeFist=lastPose===Pose.fist && fistFrames>=3 && gap>550 && gap<=850;
        // A slow WebGL frame can coincide with the start of a close.
        // Demand the same position and scale as for a resumed fist.
        const lateClose=trackedColour && lastPose===Pose.palm && gap>250 && gap<=350;
        const resume=resumeFist || lateClose;
        // A closing palm can briefly look like neither an open hand
        // nor a fist. Only keep its scale while the outline stays in view.
        const closing=folding && lastPose===Pose.uncertain && gap<=400;
        folding=false;
        if (!resume && !closing && gap>(lastPose===Pose.fist ? 550 : 250)) {
            ar=0;
            trackedColour=false;
            lastPose=Pose.absent;
        }
        let pose=Pose.absent;
        if (warm>=minArea && warm<N*0.60 && Math.abs(drift)<=72) {
            pose=propose(colour,rgb,resume,closing);
            if (pose!==Pose.uncertain && pose!==Pose.absent) {
                fistFrames=pose===Pose.fist ? (gap<=250 ? fistFrames+1 : 1) : 0;
                aim.lateClose=lateClose && pose===Pose.fist;
                trackedColour=true;
                refreshOnExit=true;
                lastSeen=now;
                lastPose=pose;
                washedOut=-1;
                return pose;
            }
        }
        fistFrames=0;
        // Restoring the hand pixels alone leaves an inverse silhouette of
        // the cuff. Rebase the whole crop on the first clear observation
        // after colour tracking, before allowing motion-only acquisition.
        if (refreshOnExit && pose===Pose.absent && Math.abs(drift)<=48) {
            refreshOnExit=false;
            bg.set(rgb);
            area=0;
        }
        if (area>N*0.58) {
            ar=0;
            trackedColour=false;
            aim.hint=Hint.light;
            if (washedOut<0) washedOut=now;
            if (now-washedOut<700) return Pose.uncertain;
            refreshOnExit=false;
            washedOut=start=-1;
            count=0;
            return Pose.preparing;
        }
        washedOut=-1;
        // Do not replace a measured hand in transition with the moving
        // sleeve or the negative imprint left by its previous position.
        if (area>=minArea && !trackedColour && !refreshOnExit && aim.hint!==Hint.spread) {
            const other=propose(motion,rgb);
            if (other!==Pose.absent) pose=other;
        }
        if (pose===Pose.absent) { ar=0; trackedColour=false; }
        else if (pose!==Pose.uncertain) lastSeen=now;
        lastPose=pose;
        return pose;
    };

    // When the index passes across the knuckles, its tip is inside the
    // silhouette. For the unmirrored right hand it extends down and
    // left. Require a continuous highlight well inside the contour.
    function crossing(rgb, best, radius) {
        let sum=0;
        for (let j=0; j<best; j++) sum+=rgb[4*part[j]+1];
        const gate=sum/best+24;
        mask.fill(0);
        for (let j=0; j<best; j++) {
            const v=part[j], p=4*v;
            if (rgb[p+1]>gate && depth[v]>radius*0.20 && rgb[p]-rgb[p+1]>12) mask[v]=1;
        }
        let win=0, endpoint=0;
        for(let i=0;i<best;i++) {
            const u=part[i];
            if (!mask[u]) continue;
            let n=1, lo=Infinity,hi=-Infinity, end=0;
            queue[0]=u;
            mask[u]=0;
            for(let j=0;j<n;j++){
                const v=queue[j];
                const d=Math.floor(v/SIDE)-v%SIDE;
                if (d>hi) { hi=d; end=v; }
                lo=Math.min(lo,d);
                for(let k=0;k<4;k++){
                    const next=v+(k===0?-1:k===1?1:k===2?-SIDE:SIDE);
                    if (mask[next]) {mask[next]=0;queue[n++]=next;}
                }
            }
            if (hi-lo>radius && n>radius*radius*0.3 && n>win) {
                win=n;
                endpoint=end;
            }
        }
        return endpoint;
    }

    // A foreshortened finger can cross the knuckles instead of reaching
    // the outer contour. Locate the pad by its local colour contrast.
    // A uniform glove or a weak patch leaves the contour path in charge.
    function forwardTip(rgb,best,cy,radius,height) {
        // As the finger rises, exclude more of the knuckles below it.
        const limit=cy-radius*(0.15+1.4*(height-1.10));
        let mean=0, count=0;
        for(let i=0;i<best;i++) {
            const v=part[i], p=4*v;
            if (Math.floor(v/SIDE)>limit || depth[v]<radius*0.16) continue;
            mean+=rgb[p]-rgb[p+1];
            count++;
        }
        if (!count) return 0;
        const threshold=mean/count+10;
        let sx=0,sy=0,weight=0,n=0;
        for(let i=0;i<best;i++) {
            const v=part[i], y=Math.floor(v/SIDE), p=4*v;
            if (y>limit || depth[v]<radius*0.16) continue;
            const contrast=rgb[p]-rgb[p+1]-threshold;
            if (contrast<=0) continue;
            const w=contrast*contrast;
            sx+=v%SIDE*w;
            sy+=y*w;
            weight+=w;
            n++;
        }
        if (n<Math.max(3,radius*radius*0.004)) return 0;
        const v=Math.round(sy/weight)*SIDE+Math.round(sx/weight);
        return depth[v] ? v : 0;
    }

    function propose(src,rgb,resume=false,closing=false) {
        // Majority filter removes small holes and isolated sensor noise.
        for (let i=SIDE+1;i<N-SIDE-1;i++) {
            if (i%SIDE===0 || i%SIDE===SIDE-1) continue;
            const sum=src[i-1]+src[i]+src[i+1]+src[i-SIDE-1]+src[i-SIDE]+src[i-SIDE+1]+
                src[i+SIDE-1]+src[i+SIDE]+src[i+SIDE+1];
            mask[i]=+(sum>=5);
        }
        // Restore enclosed knuckle shadows without closing the external gaps
        // between fingers. Flood from the rim through all exterior pixels.
        let tail=1;
        queue[0]=0;
        mask[0]=2;
        for(let j=0;j<tail;j++) {
            const q=queue[j];
            for(let k=0;k<4;k++) {
                const v=q+(k===0?-1:k===1?1:k===2?-SIDE:SIDE);
                if (mask[v]===0) { mask[v]=2; queue[tail++]=v; }
            }
        }
        for(let i=0;i<N;i++) mask[i]=+(mask[i]!==2);
        // Reject border clutter per component. A face or moving curtain at the
        // edge must not veto an otherwise complete hand inside the guide.
        let best=0, score=0;
        for (let i=0;i<N;i++) {
            if (!mask[i]) continue;
            let n=1, sx=0, sy=0, clipped=false, edge=0;
            queue[0]=i;
            mask[i]=0;
            for (let j=0;j<n;j++) {
                const q=queue[j], x=q%SIDE, y=Math.floor(q/SIDE);
                sx+=x; sy+=y;
                if (y<2) clipped=true;
                if (x<2 || x>=SIDE-2) edge++;
                for (let k=0;k<4;k++) {
                    const v=q+(k===0?-1:k===1?1:k===2?-SIDE:SIDE);
                    if (mask[v]) { mask[v]=0; queue[n++]=v; }
                }
            }
            if (n<minArea) continue;
            // A near hand may graze the side with a wrist or a pinky.
            // Keep the mass of the hand inside and exclude broad edge patches.
            const offSide=edge && (sx/n<SIDE*0.15 || sx/n>SIDE*0.85 ||
                n<SIDE*SIDE*0.14 || edge>rows*0.55 || (src===motion && n>N*0.2));
            if (n>N*0.50 || offSide || clipped) {
                aim.hint=Hint.frame;
                continue;
            }
            const d=Math.hypot(sx/n-(ar?ax:SIDE*0.5),sy/n-(ar?ay:rows*0.62));
            const weight=Math.min(n,N*0.13)/(1+d*d*24/N);
            if (weight>score) {
                score=weight;
                best=n;
                for(let j=0;j<n;j++) part[j]=queue[j];
            }
        }
        if (!best) return aim.hint===Hint.frame ? Pose.uncertain : Pose.absent;
        aim.hint=Hint.seen;
        depth.fill(0);
        let top = rows, left = SIDE, right = 0, bottom = 0;
        for (let i=0; i<best; i++) {
            const v = part[i], x = v%SIDE, y = Math.floor(v/SIDE);
            depth[v] = 2000;
            top = Math.min(top,y);
            bottom = Math.max(bottom,y);
            left = Math.min(left,x);
            right = Math.max(right,x);
        }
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
        if (radius<SIDE*0.07 && Math.abs(cx-SIDE*0.5)>SIDE*0.3) {
            aim.hint=Hint.closer;
            return Pose.uncertain;
        }
        if (radius < 4.1*unit) { aim.hint=Hint.closer; return Pose.uncertain; }
        if (radius>Math.min(rows*0.25,SIDE*0.35) || bottom-cy<radius*0.8) { aim.hint=Hint.frame; return Pose.uncertain; }
        aim.hint=Hint.spread;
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
        let spread = 0, split = 0, single = 0, broad = 0;
        for (let y=cy-Math.ceil(radius*3.6); y<=cy-radius*0.76; y++) {
            let runs = 0, a = SIDE, b = 0, width = 0;
            const reach=Math.ceil(radius*2.9);
            for (let x=cx-reach; x<=cx+reach; x++) {
                const px=Math.round(cx+(x-cx)*cs-(y-cy)*sn);
                const py=Math.round(cy+(x-cx)*sn+(y-cy)*cs);
                if (px>=0 && px<SIDE && py>=0 && py<rows && depth[py*SIDE+px]) { width++; continue; }
                if (cy-y>radius*1.55 && width>radius*0.73) broad++;
                if (width >= 2 && width <= radius*0.88) {
                    runs++;
                    a = Math.min(a,x-width);
                    b = x;
                }
                width = 0;
            }
            if (runs===1 && cy-y>radius*1.04) single++;
            if (runs>=3 && b-a>radius*1.2) spread++;
            if (runs===2 && b-a>radius && cy-y>radius*1.4) split++;
        }
        // A closed hand has a low, broad ridge. An index tilted towards the
        // camera can be shorter than a palm radius beyond that ridge.
        let far=0, tip=0, scoreTip=-Infinity;
        // Use the previous tip relative to the moving palm as a tie-breaker.
        // Every reported point still has to be present in this contour.
        const following=lastPose===Pose.pointing;
        const continuity=(following || lastPose===Pose.upright) ? 0.8 : 0;
        for (let i=0; i<best; i++) {
            const v=part[i], x=v%SIDE-cx, y=cy-Math.floor(v/SIDE);
            if (y<radius*0.65) continue;
            const d=x*x+y*y;
            far=Math.max(far,d);
            const score=d-continuity*((x-lastX*radius)**2+(y-lastY*radius)**2);
            if (score>scoreTip) { scoreTip=score; tip=v; }
        }
        const reach=Math.sqrt(far)/radius;
        const wrist=(bottom-cy)/radius;
        const aspect=(right-left)/(bottom-top);
        const incline=Math.abs(tip%SIDE-cx)/Math.max(1,cy-Math.floor(tip/SIDE));
        // Count runs relative to palm size. Two long fingers can brush a
        // third contour at the edge without turning the V into a palm.
        const fork=split>=radius*0.70 && split>spread*1.35 && height>1.9 &&
            (broad<=radius*0.55 || split>=radius*1.12);
        if (!fork && spread>=Math.max(2,radius*0.20) && height>1.6 && height<4.5) {
            if (Math.abs(aim.roll)>48) return Pose.uncertain;
            ax=cx; ay=cy; ar=radius;
            return Pose.palm;
        }
        const anchored=ar && Math.hypot(cx-ax,cy-ay)<=ar*1.45 && radius>=ar*0.6 && radius<=ar*1.6;
        // Two fingers touching after a V pause the attack. Keep that
        // shape distinct from acquiring an upright index or a new spell.
        const pair=lastPose===Pose.split || lastPose===Pose.joined;
        if (src===colour && anchored && pair && !fork && height>2.25 && height<3.9 &&
                spread<radius*0.08 && (broad>radius*0.55 || (lastPose===Pose.joined && single>radius*1.6))) {
            ax=cx; ay=cy; ar=radius;
            return Pose.joined;
        }
        folding=src===colour && anchored && (lastPose===Pose.palm || closing) &&
            height<2.8 && wrist>1.3 && Math.hypot(cx-ax,cy-ay)<ar*0.8;
        if (fork) {
            // Let the controller enforce open-palm arming. Keep following a
            // moving V so a whole new palm is not needed after a small shift.
            if (anchored) { ax=cx; ay=cy; ar=radius; }
            return Pose.split;
        }
        // An open hand viewed edge-on can look like one broad index.
        // Leave that transition uncommitted until a narrow tip is visible.
        if (broad>radius*0.55 && height>2) return Pose.uncertain;
        // Near the bottom a folded thumb or a profile passing behind
        // the shoulder can briefly look like a short finger. Require
        // a clear extension to acquire a small hand in that region.
        if (!following && !anchored && cy>rows*0.70 && radius<SIDE*0.15 &&
                (height<1.6 || (height<1.9 && single<radius*0.50))) return Pose.uncertain;
        if (!following && bottom>=rows-2 && cy>rows*0.8 &&
                (cy>rows*0.9 || (height<1.68 && single<radius*0.52))) return Pose.uncertain;
        const foreshortened=src===colour && following && !anchored && radius>SIDE*0.12 &&
            (wrist<1.46 || (height<1.24 && wrist<1.80)) && height<1.85 &&
            spread<radius*0.08 && split<radius*0.16 && broad<radius*0.44 ?
            forwardTip(rgb,best,cy,radius,height) : 0;
        const overlap=src===colour && following && !anchored && height<=2 && incline>1.2 &&
            single>radius*0.08 && spread<radius*0.15 && split<radius*0.32 ? crossing(rgb,best,radius) : 0;
        const upright=height>2.08 && incline<0.95 && single>radius*0.8;
        // As the player tilts an extended finger towards the lens, the
        // visible section shortens. Keep a narrow, measured protrusion.
        const extended=(single>radius*0.60 && height>1.5) ||
            (following && height>1.35 && single>=radius*0.25 && incline<0.9);
        const short=height>(following ? 1.12 : 1.24) && wrist<1.46 &&
            single>=Math.max(3,radius*0.08);
        // Horizontal foreshortening can leave a narrow lobe to one side.
        const lateral=aspect>1.12 && reach>1.62 && single>=radius*0.30;
        // Favour a folded thumb on a tracked fist over a spurious pointer.
        // Narrow fingers are still visible at a distance on a raised wrist.
        const narrow=(right-left)<radius*2.35 && single>=Math.max(3,radius*0.25) &&
            (!anchored || (height>=1.46 && (wrist<1.6 || single>=radius*0.5)));
        const protrusion=(overlap || extended || lateral || short || narrow) &&
            spread<Math.max(2,radius*0.15) && split<radius*0.32 && reach>(following ? 1.26 : 1.42) && reach<3.95;
        if (foreshortened || protrusion) {
            const patch=foreshortened && !overlap ? 0.012 : 0.12;
            tip=overlap || foreshortened || tip;
            // Average a small patch at the tip to suppress pixel jitter.
            let n=0, tx=0, ty=0;
            for(let i=0;i<best;i++) {
                const x=part[i]%SIDE, y=Math.floor(part[i]/SIDE);
                if ((x-tip%SIDE)**2+(y-Math.floor(tip/SIDE))**2>radius*radius*patch) continue;
                tx+=x; ty+=y; n++;
            }
            if (lastPose===Pose.upright || following) ar=0;
            lastX=(tx/n-cx)/radius;
            lastY=(cy-ty/n)/radius;
            aim.radius=radius/SIDE;
            aim.tx=1-tx/n/(SIDE-1);
            aim.ty=ty/n/(rows-1);
            return upright ? Pose.upright : Pose.pointing;
        }
        if (anchored && height<1.68 && right-left<radius*3.65 && spread<radius*0.18 && split<radius*0.18) {
            if (resume && (Math.hypot(cx-ax,cy-ay)>ar*0.5 || radius<ar*0.8 || radius>ar*1.25))
                return Pose.uncertain;
            ax=cx; ay=cy; ar=radius;
            return Pose.fist;
        }
        return Pose.uncertain;
    }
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


// Estimate the midpoint of a pair of eyes, not gaze or identity. Look for
// two dark valleys between the brows and cheeks on either side of a lighter
// bridge. The entire search uses one downsampled, unretouched camera frame.
export function createEyeLocator() {
    const stride=241;
    const sum=new Int32Array(stride*181);
    function average(x,y,w,h) {
        const a=(y-h)*stride+x-w, b=(y+h+1)*stride+x-w, dx=2*w+1;
        return (sum[b+dx]-sum[b]-sum[a+dx]+sum[a])/(dx*(2*h+1));
    }
    function contrast(x,y,d,w,h) {
        const dark=average(x,y,w,h);
        const lower=average(x,y+Math.round(d*0.32),w*2,h*2);
        const upper=average(x,y-Math.round(d*0.16),w,h);
        if (lower-dark<8 || upper-dark<3 || upper-dark>80 || lower-dark>100) return 0;
        const brow=average(x,y-Math.round(d*0.32),w*2,h);
        if (lower-brow<5) return 0;
        return (lower-dark)*0.55+(upper-dark)*0.25+(lower-brow)*0.20;
    }
    return function locate(rgba,width,height,foreground=null) {
        if (width<64 || width>240 || height<64 || height>180 || rgba.length!==width*height*4) return null;
        for(let y=0;y<height;y++) {
            let line=0, p=(y+1)*stride;
            for(let x=0;x<width;x++) {
                line+=rgba[4*(y*width+x)+1];
                p++;
                sum[p]=sum[p-stride]+line;
            }
        }
        let best=0,bx=0,by=0,bd=0,runner=0;
        for(let d=12;d<=Math.min(height*0.33,width*0.20);d+=4) {
            const w=Math.max(1,Math.round(d*0.10)),h=Math.max(1,Math.round(d*0.04));
            const x0=Math.max(d,Math.floor(width*0.31)),x1=Math.min(width-d,width*0.79);
            const y0=Math.max(Math.round(d*0.55),Math.floor(height*0.18)),y1=Math.min(height-d,height*0.8);
            for(let y=y0;y<y1;y+=2) for(let x=x0;x<x1;x+=2) {
                if (foreground && !foreground.head(x,y,d)) continue;
                const l=contrast(x-d/2,y,d,w,h);
                if (l<8) continue;
                const r=contrast(x+d/2,y,d,w,h);
                if (r<8 || Math.min(l,r)<Math.max(l,r)*0.34) continue;
                const mid=average(x,y-h,w,h*2);
                const eyes=average(x-d/2,y,w,h)+average(x+d/2,y,w,h);
                const bridge=mid-eyes*0.5;
                if (bridge<7) continue;
                const row=y+Math.round(d*0.44);
                const a=average(x-d/2,row,w*2,h*2), b=average(x+d/2,row,w*2,h*2);
                if (Math.abs(a-b)>55 || Math.abs(mid-(a+b)*0.5)>68) continue;
                const nose=average(x,row,w,h);
                if (Math.abs(nose-(a+b)*0.5)>30 || Math.abs(nose-mid)>32 ||
                        Math.abs(average(x-d/2,y,w,h)-average(x+d/2,y,w,h))>37) continue;
                const y2=y+Math.round(d*0.66);
                const pair=average(x-d/2,y2,w*2,h*2)+average(x+d/2,y2,w*2,h*2);
                if (Math.abs(pair-(a+b))>40 || Math.abs(nose*2-pair)>60) continue;
                // Background edges on either side of the hand often have
                // stronger contrast than a face. Check that the lower half
                // is continuous before accepting the two dark patches.
                const p=(row*width+x)*4;
                let lo=255,hi=0;
                for(let z=-2;z<=2;z++){
                    const j=p+Math.round(z*d*0.26)*4;
                    lo=Math.min(lo,rgba[j+1]); hi=Math.max(hi,rgba[j+1]);
                }
                if (hi-lo>60 || bridge>69) continue;
                const score=(l+r)*0.28+Math.min(l,r)*0.44+Math.min(bridge,38)*0.28-Math.abs(a-b)*0.14-Math.abs(nose-mid)*0.23-(hi-lo)*0.12;
                const separate=Math.abs(x-bx)>d*0.44 || Math.abs(y-by)>d*0.38;
                if (score>best) {
                    if (separate) runner=best;
                    bx=x; by=y; bd=d; best=score;
                } else if (separate && score>runner) runner=score;
            }
        }
        sum.fill(0);
        if (best<15 || runner>=best*0.88) return null;
        return [bx,by,bd];
    };
}

// The raw sensor is unmirrored. Centre the two measurements on the lens,
// then express offsets and eye spacing in the same units as the fingertip.
export function eyeGuide(pair,width,height,side,output) {
    output.ex=output.ey=output.es=0;
    if (!pair || !(side>0)) return;
    output.ex=0.5+(width*0.5-pair[0])/side;
    output.ey=0.5+(pair[1]-height*0.5)/side;
    output.es=pair[2]/side;
}

export function createHandCamera() {
    const eyes=createEyeLocator();
    let person=null, sensorWidth=0, sensorHeight=0, fullContext=null;
    function sensorFrame(now,width,height) {
        let pixels;
        if (mirror && lastPreview===now && width===240 && mirror.canvas.height===height) {
            pixels=latest;
        } else {
            if (!fullContext) {
                const c=document.createElement('canvas');
                fullContext=c.getContext('2d',{willReadFrequently:true});
            }
            if (!fullContext) return;
            if (fullContext.canvas.width!==width) fullContext.canvas.width=width;
            if (fullContext.canvas.height!==height) fullContext.canvas.height=height;
            fullContext.drawImage(video,0,0,width,height);
            pixels=fullContext.getImageData(0,0,width,height).data;
            fullContext.clearRect(0,0,width,height);
        }
        return pixels;
    }
    const api={start,read,stop,hint:Hint.none,lateClose:false,roll:0,tx:0,ty:0,radius:0,
        ex:0,ey:0,es:0,fx:0,fy:0,fw:0,fh:0,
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
        if (fullContext) fullContext.canvas.width=0;
        mirror=latest=detector=fullContext=person=null;
        sensorWidth=sensorHeight=0;
        api.ex=api.ey=api.es=0;
        busy=smooth=false;
        lastPreview=lastFace=-Infinity;
        api.hint=Hint.none;
        api.lateClose=false;
        api.roll=api.tx=api.ty=api.radius=0;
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
            canvas.width = CAMERA_SIDE;
            context = canvas.getContext('2d',{willReadFrequently:true});
            if (!context) { stop(Pose.unavailable); return; }
            video = document.createElement('video');
            video.muted = video.playsInline = true;
            video.srcObject = opened;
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
        api.ex=api.ey=api.es=0;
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
        if (!w || !h) return Pose.none;
        const width=Math.min(w*0.50,h*0.94);
        const height=Math.min(h,width*CAMERA_ROWS/CAMERA_SIDE);
        const rows=Math.round(CAMERA_SIDE*height/width);
        const top=(h-height)/2;
        try {
            preview(now,w,h);
            const scale=Math.min(240/w,180/h);
            const fw=Math.round(w*scale), fh=Math.round(h*scale);
            if (!person || w!==sensorWidth || h!==sensorHeight) {
                sensorWidth=w;
                sensorHeight=h;
                context.canvas.height=rows;
                person=createPersonMask(fw,fh,CAMERA_SIDE,rows,width/w,height/h);
                recognize=createRecognizer(api,CAMERA_SIDE,rows);
            }
            // Only reuse a preview captured on this very sample. Segment
            // the entire frame before the shoulder or eye search.
            const frame=sensorFrame(now,fw,fh);
            if (!frame) return Pose.uncertain;
            person.estimate(frame,now);
            context.drawImage(video,0,top,width,height,0,0,CAMERA_SIDE,rows);
            const crop=context.getImageData(0,0,CAMERA_SIDE,rows).data;
            const pose=recognize(crop,now,person.project(crop));
            if (pose===Pose.upright || pose===Pose.pointing) {
                // Invert the crop into the mirror shader's original guide space.
                const side=Math.min(w*0.48,h*0.90);
                if (pose===Pose.pointing) {
                    // Failure of the optional eye cue cannot stop hand input.
                    try { eyeGuide(eyes(frame,fw,fh,person),fw,fh,side*scale,api); }
                    catch { api.ex=api.ey=api.es=0; }
                }
                api.radius*=width/side;
                api.tx=1-((1-api.tx)*width-w*0.02)/side;
                api.ty=0.5+(top+api.ty*height-h*0.47)/side;
            }
            return pose;
        } catch {
            stop(Pose.unavailable);
            return state;
        }
    }
    return api;
}
