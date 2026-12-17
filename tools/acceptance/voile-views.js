// Compare the actual skinned outfit with the supplied 720-line turnaround.
// node tools/play.mjs --name voile-views --systems fx,ui,physics,sky,player --params "dynres=0&outfit=voile&nowarm=1&plate=1" --script tools/acceptance/voile-views.js --size 640x1440 --quality high
// Omit --systems and plate=1 to see it in the world, with a shorter lens.
const P = G.player, rig = P.rig, camera = G.camera, THREE = G.THREE;
const check = (ok, why) => { if (!ok) throw Error(why); };
check(P.outfit === 'voile' && !rig.placeholder, 'Load with outfit=voile');
G.state.flags.majo_finished = true;
rig.fidgets = false;
rig.blinkEnabled = false;
const style = document.createElement('style');
style.textContent = '.mv-ui,.mv-ui *{visibility:hidden!important}';
document.head.appendChild(style);
const end = G.time.t + 1.4;
while (G.time.t < end) await T.frames(2);
const plate = G.params.plate === '1', scale = G.time.scale;
G.time.scale = 0;
await T.frames(3);
check(!P.gohei.visible, 'Wand visible across the dress');
const meshes = {};
rig.model.traverse(o => {
  if (o.isSkinnedMesh && o.material?.userData?.skipCel) meshes[o.material.name] = o;
});
if (plate) {
  // Isolate the actor and existing lights. Keep the live model, idle and materials.
  const layer = 7;
  rig.group.traverse(o => { if (o.layers.test(camera.layers)) o.layers.enable(layer); });
  G.scene.traverse(o => { if (o.isLight) o.layers.enable(layer); });
  camera.layers.set(layer);
  if (G.post?.pipe?.scenePass) G.post.pipe.scenePass.shafts = false;
  G.scene.background = new THREE.Color().setRGB(.68,.81,1.04);
}
const fov = plate ? 8 : 30;
Object.defineProperty(camera,'fov',{ get:()=>fov, set:()=>{}, configurable:true });
camera.updateProjectionMatrix();
const h = .854, half = .891, d = half / Math.tan(fov * Math.PI / 360);
const photos = [['front',0],['side',Math.PI/2],['back',Math.PI],['turn',-.56]];
for (const [name,angle] of photos) {
  T.orbitCam(angle,d,h,h);
  await T.frames(2);
  await T.shot(name);
}

const measured = {};
if (plate) {
  // Positions come from the posed vertices in the same player-relative camera
  // frame as T.orbitCam, normalised to the height of the owner's drawing.
  const column = (name, i, angle = 0) => {
    const mesh = meshes[name], v = mesh.getVertexPosition(i,new THREE.Vector3());
    mesh.localToWorld(v).sub(P.pos).applyAxisAngle(new THREE.Vector3(0,1,0),-P.yaw - angle);
    const k = (360 / half) * d / (d - v.z);
    return [k*v.x,360 + (h - v.y)*k];
  };
  const extents = (name, angle = 0) => {
    let x0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (let i = 0; i < meshes[name].geometry.attributes.position.count; i++) {
      const [x,y] = column(name,i,angle);
      x0 = Math.min(x,x0); x1 = Math.max(x,x1); y1 = Math.max(y,y1);
    }
    return { width:x1-x0, bottom:y1 };
  };
  const outer = extents('voile_dress'), inner = extents('voile_underlay');
  const match = (name, actual, reference, tolerance = 6) => {
    measured[name] = +actual.toFixed(1);
    check(Math.abs(actual-reference) <= tolerance, name+' = '+actual+', expected '+reference+' ± '+tolerance);
  };
  match('neckline',column('dress_bodice',0)[1],216);
  match('frontSash',column('ribbon_knot',5*17)[1],259);
  match('backSash',column('ribbon_lavender',2*113+56,Math.PI)[1],272);
  match('tails',extents('ribbon_satin').bottom,337);
  match('slip',extents('dress_slip').bottom,489);
  match('frontHem',outer.bottom,550);
  match('innerHem',inner.bottom,574);
  match('frontWidth',outer.width,217,9);
  match('sideWidth',extents('voile_dress',Math.PI/2).width,186,10);
  match('backWidth',extents('voile_dress',Math.PI).width,208,10);
  match('innerWidth',inner.width,166,9);
  for (const [name,angle] of [['seam',0],['shoulder',Math.PI/2],['strap',-2.1]]) {
    T.orbitCam(angle,d*.39,1.17,1.17);
    await T.frames(2);
    await T.shot(name);
  }
}
G.time.scale = scale;
return {asset:rig.assetId,measured,errors:T.errors()};
