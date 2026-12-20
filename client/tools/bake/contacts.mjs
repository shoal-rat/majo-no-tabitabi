// Extract contact faces from baked buildings. Read uncompressed GLTFExporter
// triangles directly, without a renderer or a dependency on an editor version.
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));

function triangles(file, visit, origin) {
    const bytes = fs.readFileSync(file);
    const end = 20 + bytes.readUInt32LE(12);
    const glb = JSON.parse(bytes.toString('utf8', 20, end));
    const pos = origin || glb.nodes[0].matrix.slice(12, 15);
    function data(id) {
        const a = glb.accessors[id], b = glb.bufferViews[a.bufferView];
        const Type = {5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array}[a.componentType];
        if (!Type || (b.byteStride && b.byteStride !== (a.type === 'VEC3' ? 12 : Type.BYTES_PER_ELEMENT))) throw Error('Unexpected mesh layout ' + file);
        return new Type(bytes.buffer, bytes.byteOffset + end + 8 + (b.byteOffset || 0) +
            (a.byteOffset || 0), a.count * (a.type === 'VEC3' ? 3 : 1));
    }
    for (const mesh of glb.meshes) for (const p of mesh.primitives) {
        if (p.mode !== 4) continue;
        const v = data(p.attributes.POSITION), ids = data(p.indices);
        const point = i => [v[i * 3] + pos[0], v[i * 3 + 1] + pos[1], v[i * 3 + 2] + pos[2]];
        const mat = Number(glb.materials[p.material].name.slice(2));
        for (let j = 0; j < ids.length; j += 3) {
            const a = point(ids[j]), b = point(ids[j + 1]), c = point(ids[j + 2]);
            const x = b[0]-a[0], y = b[1]-a[1], z = b[2]-a[2];
            const u = c[0]-a[0], v = c[1]-a[1], w = c[2]-a[2];
            const nx = y*w-z*v, ny = z*u-x*w, nz = x*v-y*u;
            const area2 = Math.sqrt(nx*nx + ny*ny + nz*nz);
            if (area2 > 0.0001) visit(a, b, c, area2 * 0.5, ny / area2, mat);
        }
    }
}

// Split across world tiles by the original exporters. A five-strip roof can
// straddle a seam, so match the strips in world space before building any tile.
const rooms = new Set(['elainaHome', 'franHouse', 'sayaInn', 'crownInn']);
const places = new Set(['landOfMages', 'peacefulCountry', 'crown']);
const gridKey = (x,z) => (Math.floor(x/8) + 400) * 1024 + Math.floor(z/8) + 400;

function city(root, tags, chunks) {
    const cells = new Map(), strips = [];
    function insert(body) {
        const {x,z,r} = body;
        for (let i=Math.floor((x-r)/8); i<=Math.floor((x+r)/8); ++i) {
            for (let j=Math.floor((z-r)/8); j<=Math.floor((z+r)/8); ++j) {
                const key = gridKey(i*8,j*8);
                if (!cells.has(key)) cells.set(key,[]);
                cells.get(key).push(body);
            }
        }
    }
    const selected = new Map(), rocks = new Map();
    for (const row of chunks) {
        if (!row.plats && !row.boxes && !row.cyls) continue;
        const skip = [], data = read(path.join(root,'colliders',row.file));
        for (const kind of ['boxes','plats','cyls']) {
            data[kind].forEach((b,index) => {
                const tag = tags[b.at(-2)];
                // The climbing field has a branching silhouette. Its cylinders
                // cover air on one side and stop inside the stone on the other.
                if (kind === 'cyls' && tag === 'trialRocks') {
                    if (!rocks.has(row.key)) rocks.set(row.key,[]);
                    rocks.get(row.key).push({x:b[0],z:b[3],radius:b[4],faces:0});
                    selected.set(row.key,skip);
                    skip.push(~index); // negative indices encode cylinders
                    return;
                }
                const room = rooms.has(tag);
                if (!places.has(tag) && !(room && kind === 'plats' && Math.abs(b[2]-b[1]-.20) < .002)) return;
                selected.set(row.key,skip);
                const [x,y0,y1,z,w] = b;
                const d = kind === 'cyls' || b[5] < 0 ? 0 : b[5];
                const angle = d ? b[6] : 0;
                const body = {x,z,y0,y1,w,d,angle,cos:Math.cos(angle),sin:Math.sin(angle),
                    r:Math.hypot(w,d)+0.7, key:row.key, skip, index};
                // The old single nave box sealed the air over both lower aisles.
                // Keep its middle as a solid core. The mesh supplies the sides.
                if (kind === 'boxes' && x === -2160 && z === -680 && w === 20.155) {
                    body.w = 10.15;
                    body.d = 18.85;
                }
                insert(body);
                if (kind === 'plats' && z === -680 && Math.abs(x+2160) < 9 && d === 18.85) {
                    body.removed = true;
                    skip.push(index);
                }
                if (kind !== 'plats' || !d) return;
                const thick = y1-y0;
                if (tag === 'landOfMages' && Math.abs(thick-.35)<.002) body.half=2;
                if (tag !== 'landOfMages' && Math.abs(thick-.22)<.002) body.half=3;
                if (room) body.half=4;
                if (body.half) strips.push(body);
            });
        }
    }
    let roofs=0;
    for (const b of strips) {
        if (b.removed) continue;
        const dx = b.w < b.d ? b.w*b.cos : b.d*b.sin;
        const dz = b.w < b.d ? -b.w*b.sin : b.d*b.cos;
        const group=[b];
        for (let i=1;i<=b.half;i++) for (const dir of [-1,1]) {
            const x=b.x+dx*i*dir*2, z=b.z+dz*i*dir*2;
            const p=cells.get(gridKey(x,z))?.find(s => s.half === b.half && !s.removed &&
                s.w === b.w && s.d === b.d && s.angle === b.angle && s.y1 < b.y1 - .04 &&
                Math.abs(s.x-x)<.05 && Math.abs(s.z-z)<.05);
            if (p) group.push(p);
        }
        if (group.length !== 2*b.half+1) continue;
        for (const p of group) {
            p.removed=true;
            p.roof=b;
            p.skip.push(p.index);
        }
        b.rise = (b.y1-group[1].y1)*(b.half+.5);
        b.span = Math.min(b.d,b.w)*(2*b.half+1);
        b.depth = Math.max(b.w,b.d);
        ++roofs;
    }
    console.log('city roofs',roofs,'in',selected.size,'chunks');
    return {selected,cells,rocks, ridges:strips.filter(s=>s.span)};
}

function contains(b,p,margin) {
    if (p[1] > b.y1 + margin || p[1] < b.y0 - margin) return false;
    const dx=p[0]-b.x, dz=p[2]-b.z;
    if (!b.d) return dx*dx+dz*dz <= (b.w+margin)**2;
    return Math.abs(dx*b.cos-dz*b.sin) <= b.w+margin &&
        Math.abs(dx*b.sin+dz*b.cos) <= b.d+margin;
}

const length2 = (a,b) => (a[0]-b[0])**2 + (a[1]-b[1])**2 + (a[2]-b[2])**2;
// Hipped town houses have a turned metal finial at the apex. A pair of
// gables can have the same strip heights, but has no such central finial.
function findHips(file, cells, materials) {
    triangles(file, (a,b,c,area,uy,t) => {
        if (materials[t].userData?.surface !== 'metal') return;
        for (const p of [a,b,c]) {
            const local = cells.get(gridKey(p[0],p[2]));
            if (!local) continue;
            for (const s of local) {
                if (s.span && s.half === 2 && p[1] > s.y1+.80 && p[1] < s.y1+2.18 &&
                    (s.x-p[0])**2 + (s.z-p[2])**2 < .025) s.hip = true;
            }
        }
    });
}

// One continuous slope under each row of roof tiles. Strip centres and pitch
// are measured in world space. Keep the end walls and chimney masonry.
function profile(s) {
    const home = s.half === 3;
    s.side = s.w > s.d;
    if (s.half === 4) {
        // journey-rooms.js measures nine supports from the wall centres.
        // The eave is 55 cm outside the wall, 6 cm beyond the support.
        s.width = s.span + .55;
        s.length = s.depth + .06;
        s.top = s.y1;
        s.drop = s.rise * s.width / s.span;
        return;
    }
    s.width = s.span + (home ? .425 : s.hip ? .55 : .5);
    s.length = s.depth + (home ? .42 : s.hip ? .55 : .42);
    s.top = s.y1 + (home ? 0 : .028);
    s.drop = s.hip ? s.rise + .275 : s.rise * s.width / s.span;
}

function isTile(s,x,y,z) {
    const u = (x-s.x)*s.cos - (z-s.z)*s.sin, v = (z-s.z)*s.cos + (x-s.x)*s.sin;
    const a = Math.abs(s.side ? v : u) / s.width;
    const b = Math.abs(s.side ? u : v) / s.length;
    return a < 1.04 && b < 1.04 && Math.abs(y - s.top + s.drop * (s.hip ? Math.max(a,b) : a)) < .46;
}

function surface(s, emit) {
    const {x,z,top,width:w,length:d,drop,cos,sin}=s;
    const point=(u,y,v)=>s.side ? [x+u*sin-v*cos,y,z+u*cos+v*sin] : [x+u*cos+v*sin,y,z-u*sin+v*cos];
    const apex=point(0,top,0);
    for(const dir of [-1,1]) {
        const a=point(dir*w,top-drop,dir*d), b=point(dir*w,top-drop,-dir*d);
        if(s.hip) {
            emit(a,b,apex);
            emit(b,point(-dir*w,top-drop,-dir*d),apex);
        } else {
            const c=point(0,top,-dir*d), e=point(0,top,dir*d);
            emit(a,b,c);
            emit(a,c,e);
        }
    }
    if (s.hip) {
        // The small cap is above the last complete tile course.
        for (let i=0;i<6;i++) {
            const at = (j,h) => point(.105*Math.sin(Math.PI*j/3), top+h, .105*Math.cos(Math.PI*j/3));
            emit(at(i,0),at(i+1,0),at(i,1.3));
            emit(at(i+1,0),at(i+1,1.3),at(i,1.3));
            emit(at(i,1.3),at(i+1,1.3),point(0,top+1.36,0));
        }
    }
}

// Enterable houses stream their roofs separately for the indoor cutaway.
// Keep the doorway and furniture independent from the upper shell.
function roomRoof(root, parts, s, emit) {
    const row=parts.find(p => p.cat === 'shell' && p.transform[9] === s.x &&
        p.transform[11] === s.z && p.box[1][1] > s.top + 1);
    if (!row || row.transform.slice(0,9).join() !== '1,0,0,0,1,0,0,0,1')
        throw Error('Missing or rotated room roof at ' + [s.x,s.z]);
    const pos=row.transform.slice(9);
    triangles(path.join(root,row.file), (a,b,c,area) => {
        if (area < .012) return;
        const x=(a[0]+b[0]+c[0])/3, y=(a[1]+b[1]+c[1])/3, z=(a[2]+b[2]+c[2])/3;
        // The inns already have a solid upper storey. Its thin finish at
        // ceiling height must not become a second landing inside the cutaway.
        const inn = s.depth > 10;
        if (inn && y < s.top - s.drop - 8.6) return;
        const rise = s.top - s.drop * Math.abs(x-s.x) / s.width;
        // The analytical pitch replaces overlapping tile courses. Preserve
        // chimney stacks, soffits, end walls and balcony rails below them.
        if (Math.abs(y-rise) < .205) return;
        if (area < .08 && y < rise && z <= s.z+s.depth-.7) return;
        emit(a,b,c);
    }, pos);
    // The thin open flues are too small for a capsule to enter. Close each
    // mouth at its visible rim, above the broad stone chimney cap.
    const top=row.box[1][1], z=s.z-(s.depth-.7)*.56;
    for (const sign of [-1,1]) {
        const x=s.x + s.span*.51 + sign*.275;
        const at=(i,h)=>[x+.14*Math.sin(i*Math.PI/4), top+h, z+.14*Math.cos(i*Math.PI/4)];
        for (let i=0;i<8;i++) {
            emit(at(i,0),at(i+1,0),[x,top,z]);
            emit(at(i,-.39),at(i+1,-.39),at(i,0));
            emit(at(i+1,-.39),at(i+1,0),at(i,0));
        }
    }
}

function extract(file, cells, materials, roofs, root, parts, rocks = []) {
    const faces=[], seen=new Set();
    function emit(a,b,c) {
        // Godot expects clockwise winding. Use a common 1/128 m grid at seams.
        const f=[...a,...c,...b].map(v=>Math.round(v*128)/128);
        const key=f.join(',');
        if (seen.has(key)) return;
        seen.add(key);
        faces.push(...f);
    }
    for (const s of roofs) {
        surface(s,emit);
        if (s.half === 4) roomRoof(root,parts,s,emit);
    }
    triangles(file,(a,b,c,area,uy,t)=>{
        const m=materials[t];
        if (m.transparent || m.alphaTest || m.name.startsWith('flora') || !m.userData?.surface) return;
        const x=(a[0]+b[0]+c[0])/3, y=(a[1]+b[1]+c[1])/3, z=(a[2]+b[2]+c[2])/3;
        const local = cells.get(gridKey(x,z));
        // Keep even the narrow bevels where a hand passes over the rim.
        // Include the mossy caps: they stand high enough to support a boot.
        if (rocks.length && m.name === '+svc' && ['stone','none'].includes(m.userData.surface)) {
            let site, distance=2.65**2;
            for (const o of rocks) {
                const d=((x-o.x)**2+(z-o.z)**2)/(o.radius**2);
                if (d<distance) { site=o; distance=d; }
            }
            if (site) {
                if (m.userData.surface==='stone') ++site.faces;
                emit(a,b,c);
                return;
            }
        }
        // A room-only cell also holds decorative furniture in the static GLB.
        // Its contact sources are the kit's existing walls and the shell above.
        if (!local || local.every(o => o.half === 4)) return;
        const high = y>69 && x < -1810 && z < -310;
        const roof = m.userData.surface === 'tile';
        if (area < (high && roof ? .03 : roof ? .065 : high ? .14 : .32)) return;
        const edge2 = Math.max(length2(a,b),length2(b,c),length2(c,a));
        if (4*area*area < edge2*(high ? .075 : .135)**2) return;
        if (local.some(o=>!o.removed && contains(o,a,.115) && contains(o,b,.115) && contains(o,c,.115))) return;
        if (roof && local.some(o => o.roof && isTile(o.roof,x,y,z))) return;
        emit(a,b,c);
    });
    if (rocks.some(o=>!o.faces)) throw Error('Missing climbing surface in '+file);
    return new Float32Array(faces);
}
export function bakeContacts(base) {
    const materials=read(path.join(base,'materials.json')).materials;
    const index=read(path.join(base,'colliders.json'));
    for (const dir of ['', 'flooded']) {
        const root=path.join(base,dir);
        const flood=dir ? read(path.join(root,'flooded.json')) : null;
        const rows=flood ? flood.colliders : index.chunks;
        const parts=flood ? flood.parts : read(path.join(root,'parts.json')).parts;
        const {selected,cells,ridges,rocks}=city(root,index.tags,rows);
        const source = k => path.join(root,'chunks',k+'.glb');
        for (const k of selected.keys()) findHips(source(k),cells,materials);
        for (const s of ridges) profile(s);
        const target=path.join(root,'contacts');
        fs.mkdirSync(target,{recursive:true});
        for (const [key,skip] of selected) {
            const mesh=source(key);
            if (!fs.existsSync(mesh)) throw Error('Missing city mesh '+mesh);
            const faces = extract(mesh,cells,materials,ridges.filter(s=>s.key===key),root,parts,rocks.get(key));
            if (!faces.length && !skip.length) continue;
            const header=new Int32Array([skip.length,...skip.sort((a,b)=>a-b)]);
            fs.writeFileSync(path.join(target,key+'.bin'),Buffer.concat([Buffer.from(header.buffer),Buffer.from(faces.buffer)]));
            console.log(dir || 'dry',key,faces.length/9,'tris',skip.length,'replaced shapes');
        }
    }
}
if (process.argv[1] && fileURLToPath(import.meta.url)===path.resolve(process.argv[1]))
    bakeContacts(process.argv[2] || 'assets/world');
