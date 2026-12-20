// A coarse, transient upper-body matte for a front camera. The complete
// sensor frame is unmirrored. Use half-resolution cells for the room and
// the original shoulder resolution for fine edges. All buffers belong to
// one camera session and one video geometry.
export function createPersonMask(width, height, cols, rows, cropWidth, cropHeight) {
    const w=width>>1, h=height>>1, n=w*h;
    const grey=new Uint8Array(n), red=new Int16Array(n), blue=new Int16Array(n);
    const cost=new Uint16Array(n), person=new Uint8Array(n);
    const labels=new Uint8Array(n), thick=new Uint16Array(n), queue=new Int32Array(n);
    const prev=new Uint8Array(n), active=new Uint8Array(n);
    let last=-Infinity, hx=0, hy=0, hr=0;

    // Approximate geodesic distance from the room. Gentle shading costs
    // little. A strong brightness or chroma edge costs more to cross.
    function travel(i,j) {
        return cost[j]+Math.max(0,Math.abs(grey[i]-grey[j])-5,
            Math.abs(red[i]-red[j])*2-6,Math.abs(blue[i]-blue[j])*2-6);
    }

    function estimate(rgb,now) {
        let average=0, warmth=0, border=0, change=0;
        const reset=now-last>250 || now<last;
        if(reset) known.fill(0);
        for(let y=0,i=0;y<h;y++) for(let x=0;x<w;x++,i++){
            const p=8*(width*y+x), q=p+4*width;
            const r=(rgb[p]+rgb[p+4]+rgb[q]+rgb[q+4])>>2;
            const g=(rgb[p+1]+rgb[p+5]+rgb[q+1]+rgb[q+5])>>2;
            const b=(rgb[p+2]+rgb[p+6]+rgb[q+2]+rgb[q+6])>>2;
            grey[i]=(r+2*g+b)>>2;
            average+=grey[i];
            change+=grey[i]-prev[i];
            red[i]=r-g;
            blue[i]=b-g;
            // Do not seed the lower edge where the torso and wrists enter.
            const edge=y<3 || ((x<2 || x>=w-2) && y<h*0.72);
            cost[i]=edge?0:5000;
            if(edge) { warmth+=r-g; border++; }
        }
        for(let k=0;k<2;k++){
            for(let i=w;i<n;i++) if(cost[i])
                cost[i]=Math.min(cost[i],travel(i,i-w),i%w?travel(i,i-1):5000);
            for(let i=n-1;i>=0;i--) if(cost[i])
                cost[i]=Math.min(cost[i],i<n-w?travel(i,i+w):5000,(i+1)%w?travel(i,i+1):5000);
        }

        // Colour and contrast can keep a still hand. Recent motion adds
        // evidence for lower-contrast regions after a global exposure shift.
        average/=n;
        change/=n;
        const tint=Math.max(14,warmth/border+6);
        for(let i=0;i<n;i++){
            const warm=red[i]>Math.max(tint,-blue[i]) && red[i]-blue[i]>10 && red[i]<104;
            const contrast=cost[i]>35 && (grey[i]<average*0.68 || cost[i]>80);
            if(reset) active[i]=0;
            else if(Math.abs(grey[i]-prev[i]-change)>22) active[i]=7;
            else if(active[i]) active[i]--;
            prev[i]=grey[i];
            labels[i]=+(warm || contrast || (cost[i]>26 && active[i]>0));
            const rim=i<w || i>=n-w || i%w===0 || (i+1)%w===0;
            thick[i]=labels[i] ? (rim?1:1000) : 0;
        }
        last=now;
        silhouette();
        return person;
    }

    function silhouette() {
        // Find a broad central core before testing any eye pairs. Fit a
        // loose head and shoulder envelope to bridge hair, glasses and fabric.
        for(let i=w+1;i<n;i++) if(thick[i]>1)
            thick[i]=1+Math.min(thick[i-1],thick[i-w]);
        hx=hy=hr=0;
        let best=0;
        for(let i=n-w-2;i>w;i--) if(thick[i]>1){
            const x=i%w,y=Math.floor(i/w);
            const d=thick[i]=Math.min(thick[i],thick[i+1]+1,thick[i+w]+1);
            if(x<w*0.36 || x>w*0.79 || y<h*0.17 || y>h*0.77) continue;
            const score=d/(1+5*((x/w-0.56)**2+(y/h-0.51)**2));
            if(score>best) {hx=x; hy=y; hr=d; best=score;}
        }
        hr=hr<h*0.05 ? 0 : Math.min(hr,h*0.18);
        person.fill(0);
        if(hr) {
            for(let i=0;i<n;i++){
                const x=Math.abs(i%w-hx),y=Math.floor(i/w)-hy;
                const head=x*x+0.69*y*y<hr*hr*1.03;
                const shoulders=y>0.84*hr && x<Math.min(2.40*hr,hr*0.62+1.35*(y-0.84*hr));
                if(head || shoulders) person[i]=1;
            }
        }
        // Keep components supported by the body, or a substantial arm
        // reaching up from below. The face may be outside the camera.
        for(let i=0;i<n;i++){
            if(!labels[i]) continue;
            let area=1, radius=0, near=0, moves=0, minX=w, minY=h, maxX=0, maxY=0;
            labels[i]=0;
            queue[0]=i;
            for(let j=0;j<area;j++){
                const v=queue[j], x=v%w, y=Math.floor(v/w);
                if(x<w*0.54) radius=Math.max(radius,thick[v]);
                minX=Math.min(minX,x); maxX=Math.max(maxX,x);
                minY=Math.min(minY,y); maxY=Math.max(maxY,y);
                if(active[v]) moves++;
                if(person[v]) near++;
                for(let k=0;k<4;k++){
                    if((x===0 && k===0)||(x===w-1 && k===1)) continue;
                    const u=v+(k===0?-1:k===1?1:k===2?w:-w);
                    if(labels[u]) {queue[area++]=u; labels[u]=0;}
                }
            }
            if(area<n*0.0025 || area>n*0.72 || (minY<2 && moves<area*0.02 && maxY<h*0.72)) continue;
            const fill=area/((maxX-minX+1)*(maxY-minY+1));
            const limb=(fill<0.91 || moves>area*0.04) && (maxY>h*0.74 || near>0) &&
                minX<w*0.5 && radius>=Math.max(3,0.038*h) && maxY>h*0.37;
            if(limb || (near>0.34*area && maxX-minX<w*0.52))
                for(let j=0;j<area;j++) person[queue[j]]=1;
        }
    }

    function head(x,y,d){
        if(!hr || Math.abs(y/2-hy)>hr*1.25 || Math.abs(x/2-hx)+d/4>hr*1.4) return false;
        // Test both sockets. A point on a wall and one eye can otherwise
        // form a convincing pair whose midpoint still lies on the face.
        const row=(y>>1)*w;
        return person[row+((x-d/2)>>1)] && person[row+((x+d/2)>>1)];
    }

    const count=cols*rows, guide=new Uint8Array(count);
    const map=new Uint16Array(count);
    for(let y=0;y<rows;y++){
        const start=w*Math.min(h-1,Math.floor(((y+0.5)/rows*cropHeight+(1-cropHeight)*0.5)*h));
        for(let x=0;x<cols;x++) map[y*cols+x]=start+Math.floor((x+0.5)/cols*cropWidth*w);
    }
    function project(rgb) {
        // Keep roughly one finger-width around the coarse silhouette.
        // Tight cropping can turn a rotating index into a fist. Reuse
        // the distance buffer without widening the eye search region.
        const margin=Math.max(2,Math.round(h*0.04));
        for(let i=0;i<n;i++) thick[i]=person[i]?0:1+Math.min(
            i%w?thick[i-1]:margin,i>=w?thick[i-w]:margin,margin);
        for(let i=n-1;i>=0;i--) if(thick[i])
            thick[i]=Math.min(thick[i],(i+1)%w?thick[i+1]+1:margin+1,
                i<n-w?thick[i+w]+1:margin+1);
        for(let i=0;i<count;i++) guide[i]=+(thick[map[i]]<=margin);
        removeTrim(rgb);
        return guide;
    }

    // Long nearly uniform strips (e.g. wooden trim) can connect to a
    // real finger. Remember their colour only while visible. A hand
    // crossing in front of one takes precedence on the very same frame.
    const history=new Uint8Array(count*3), known=new Uint8Array(count);
    const visited=new Uint8Array(count), region=new Uint16Array(count);
    function removeTrim(rgb) {
        visited.fill(0);
        for(let i=0;i<count;i++){
            const p=i*4;
            if(known[i] && Math.abs(rgb[p]-history[3*i])<14 &&
                    Math.abs(rgb[p+1]-history[3*i+1])<14 && Math.abs(rgb[p+2]-history[3*i+2])<14) {
                guide[i]=0;
                known[i]=30;
            } else if(known[i]) known[i]--;
        }
        for(let i=0;i<count;i++) {
            if(visited[i]) continue;
            const r=rgb[i*4],g=rgb[i*4+1],b=rgb[i*4+2];
            if(r-g<6 || r-b<8) continue;
            let seen=0,size=1,left=cols,right=0,top=rows,bottom=0;
            let sx=0,sy=0,xx=0,xy=0,yy=0;
            region[0]=i;
            visited[i]=1;
            for(let j=0;j<size;j++){
                const v=region[j],x=v%cols,y=Math.floor(v/cols);
                if(known[v]===30) seen++;
                sx+=x; sy+=y; xx+=x*x; xy+=x*y; yy+=y*y;
                left=Math.min(x,left); right=Math.max(x,right);
                top=Math.min(y,top); bottom=Math.max(y,bottom);
                for(let k=0;k<4;k++){
                    if((x===0 && k===0)||(x===cols-1 && k===1)) continue;
                    const u=v+(k===0?-1:k===1?1:k===2?cols:-cols);
                    if(u<0 || u>=count || visited[u]) continue;
                    const p=u*4;
                    if(Math.abs(rgb[p]-r)>14 || Math.abs(rgb[p+1]-g)>14 || Math.abs(rgb[p+2]-b)>14) continue;
                    visited[u]=1;
                    region[size++]=u;
                }
            }
            const dx=right-left+1,dy=bottom-top+1,span=Math.max(dx,dy);
            if(size<22 || span<rows*0.19 && seen<0.24*size) continue;
            let breadth=Math.min(dx,dy);
            if(breadth<3) continue;
            if(span<3*breadth || size<span*breadth*0.79) {
                // Check sloping trim in sheared coordinates. Keep the actual
                // outer edges: a tapering finger is not a filled rectangle.
                if(span<rows*0.27 || size>span*span/3) continue;
                const vertical=dy>dx;
                const slope=(xy-sx*sy/size)/(vertical?yy-sy*sy/size:xx-sx*sx/size);
                let lo=Infinity,hi=-Infinity;
                for(let j=0;j<size;j++){
                    const x=region[j]%cols,y=Math.floor(region[j]/cols);
                    const d=vertical?x-slope*y:y-slope*x;
                    lo=Math.min(lo,d); hi=Math.max(hi,d);
                }
                breadth=hi-lo+1;
                if(breadth<3 || span<3*breadth || size<span*breadth*0.79) continue;
            }
            for(let j=0;j<size;j++) {
                const v=region[j];
                guide[v]=0;
                known[v]=30;
                history[3*v]=rgb[4*v];
                history[3*v+1]=rgb[4*v+1];
                history[3*v+2]=rgb[4*v+2];
            }
        }
    }
    return {estimate,project,head};
}
