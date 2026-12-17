// Adapt this outfit's MMD skeleton once, at export. The source has a separate weighted
// leg chain and most of its animation names point at static poses. The player, IK and
// grip solver expect local XYZ axes aligned with the game and horizontal arms at rest.
import fs from 'node:fs';
import path from 'node:path';
import { Matrix4, Vector3, Quaternion, Euler } from 'three';

const translation = (v) => new Matrix4().makeTranslation(v.x, v.y, v.z);
const position = (m) => new Vector3().setFromMatrixPosition(m);
const control = (n) => n?.getName().startsWith('J_Bip_');

// Keep the original timing and breathing, but bring the feet under the hips and
// soften both hands. This applies only to the baked idle in this outfit.
function idleTrack(original, name, prop) {
  const values = original.getArray().slice();
  if (prop === 'translation') {
    for (let i = 1; i < values.length; i += 3) values[i] = .888 + (values[i] - .845) * .45;
    return original.clone().setArray(values);
  }
  const [, , side, part] = name.split('_'), sign = side === 'L' ? 1 : -1;
  const offsets = {
    Hips: [0, -.25, 0], Chest: [1, 0, 0], UpperChest: [1, 0, 0],
    Head: [1, 0, 0], Neck: [-1, 0, 0], Shoulder: [0, 0, 0],
    UpperLeg: [-2.1, 0, -sign * 3.05], LowerLeg: [3, 0, 0],
    Foot: [-1, sign * 4, sign * 3.05],
    UpperArm: [0, sign * 2, -sign * 74], LowerArm: [0, -sign * 7, sign * 9.5],
    Hand: [-sign * 30, -sign * 3, sign * 2],
  };
  const angles = offsets[part];
  const freeFingers = /^(Index|Middle|Ring|Little)/.test(part);
  if (!angles && !freeFingers) return original;
  const target = angles ? new Quaternion().setFromEuler(new Euler(...angles.map(d => d * Math.PI / 180))) : new Quaternion();
  const q = new Quaternion();
  for (let i = 0; i < values.length; i += 4) {
    q.fromArray(values, i).slerp(target, freeFingers ? .70 : .96).normalize().toArray(values, i);
  }
  return original.clone().setArray(values);
}

// The source run swings the airborne knee almost to the belt. Ease the high
// part of that swing into a shorter arc for the long skirt. Keep all contact
// times, root displacements, and the supporting leg's stance keys unchanged.
function runningTrack(original, name, sprint) {
  if (!name.endsWith('_UpperLeg') && !name.endsWith('_Chest')) return original;
  const values = original.getArray().slice();
  const axis = new Vector3(1,0,0), q = new Quaternion(), correction = new Quaternion();
  const forward = (sprint ? 23 : 6) * Math.PI / 180;
  const start = 32 * Math.PI / 180;
  for (let i = 0; i < values.length; i += 4) {
    q.fromArray(values, i);
    const x = 2 * Math.atan2(q.w < 0 ? -q.x : q.x, Math.abs(q.w));
    const extra = Math.max(0, -x - forward - start);
    const angle = name.endsWith('_Chest') ? -x * .20 : extra * .65;
    correction.setFromAxisAngle(axis, angle);
    q.premultiply(correction).normalize().toArray(values, i);
  }
  return original.clone().setArray(values);
}

export async function fitVoileMotion(doc, io, dir) {
  const root = doc.getRoot(), skin = root.listSkins()[0], joints = skin.listJoints();
  const joint = (name) => {
    const node = joints.find((j) => j.getName() === name);
    if (!node) throw Error('Voile joint missing: ' + name);
    return node;
  };
  const hips = joint('J_Bip_C_Hips');
  const world = new Map(joints.map(j => [j, new Matrix4().fromArray(j.getWorldMatrix())]));
  const arm = new Map();
  for (const side of ['L', 'R']) {
    const prefix = 'J_Bip_' + side + '_';
    // Expose the actual fingers to the broom and grip solvers.
    for (const [source, name] of [['親','Thumb'], ['人','Index'], ['中','Middle'], ['薬','Ring'], ['小','Little']]) {
      const suffix = name === 'Thumb' ? '０１２先' : '１２３先';
      for (let i = 0; i < 4; i++) joint(source + '指' + suffix[i] + '.' + side).setName(prefix + name + (i === 3 ? '3_end' : i + 1));
    }
    const upper = joint(prefix + 'UpperArm'), pivot = position(world.get(upper));
    const fore = position(world.get(joint(prefix + 'LowerArm'))).sub(pivot);
    const angle = Math.atan2(-fore.y, Math.abs(fore.x)) * (side === 'L' ? 1 : -1);
    const lift = translation(pivot).multiply(new Matrix4().makeRotationZ(angle)).multiply(translation(pivot.clone().negate()));
    upper.traverse(n => arm.set(n, lift));
    // MMD's leg constraints are absent in glTF. Preserve the weighted joints'
    // bind frames but make each one follow the corresponding animated segment.
    for (const [name, parent] of [['足D','UpperLeg'], ['ひざD','LowerLeg'], ['足首D','Foot'], ['足先EX','ToeBase']]) {
      joint(prefix + parent).addChild(joint(name + '.' + side));
    }
  }
  // Bypass the unkeyed twist / shoulder helpers on the control chains. They remain
  // in the skin, so hair, twist weights and authored finger geometry survive.
  for (const n of joints) if (control(n) && n !== hips) {
    let p = n.getParentNode();
    while (p && !control(p)) p = p.getParentNode();
    if (!p) throw Error('Orphan control ' + n.getName());
    if (n.getParentNode() !== p) p.addChild(n);
  }
  const frames = new Map();
  const inv = skin.getInverseBindMatrices();
  const hipY = position(world.get(joint('J_Bip_L_UpperLeg'))).y + 0.037;
  for (const [i, n] of joints.entries()) {
    const lift = arm.get(n) || new Matrix4();
    const frame = lift.clone().multiply(world.get(n));
    if (control(n)) {
      const p = position(frame);
      if (n === hips) p.set(0, hipY, 0.005);
      frame.copy(translation(p));
    }
    frames.set(n, frame);
    inv.setElement(i, frame.clone().invert().multiply(lift).toArray());
  }
  for (const [n, frame] of frames) {
    const parent = n.getParentNode();
    const parentFrame = frames.get(parent) || new Matrix4().fromArray(parent.getWorldMatrix());
    n.setMatrix(parentFrame.clone().invert().multiply(frame).toArray());
  }

  // Bake only the source outfit's named actions. No runtime clipsFrom override,
  // no MMD helper tracks, no second A-pose correction. rig.js scales hip motion.
  const needed = new Set(root.listAnimations().map(a => a.getName()));
  for (const anim of root.listAnimations()) anim.dispose();
  const manifest = JSON.parse(fs.readFileSync(path.join(dir, 'assets/manifest.json'), 'utf8'));
  const targets = new Map(joints.filter(control).map(j => [j.getName(), j]));
  for (const id of ['anim_ual', 'anim_miko']) {
    const lib = await io.read(path.join(dir, 'assets', manifest[id].file));
    const copied = new Map();
    const copy = (a) => {
      if (!copied.has(a)) copied.set(a, doc.createAccessor().setType(a.getType()).setArray(a.getArray().slice()).setBuffer(root.listBuffers()[0]));
      return copied.get(a);
    };
    for (const src of lib.getRoot().listAnimations()) {
      if (!needed.delete(src.getName())) continue;
      const dest = doc.createAnimation(src.getName());
      for (const ch of src.listChannels()) {
        const target = targets.get(ch.getTargetNode()?.getName()), prop = ch.getTargetPath();
        if (!target || !(prop === 'rotation' || (target === hips && prop === 'translation'))) continue;
        const s = ch.getSampler();
        const output = copy(s.getOutput());
        const clip = src.getName();
        let curve = output;
        if (clip === 'Idle_Loop') curve = idleTrack(output, target.getName(), prop);
        if (clip === 'Jog_Fwd_Loop' || clip === 'Sprint_Loop') curve = runningTrack(output, target.getName(), clip === 'Sprint_Loop');
        const sampler = doc.createAnimationSampler().setInterpolation(s.getInterpolation()).setInput(copy(s.getInput())).setOutput(curve);
        dest.addSampler(sampler).addChannel(doc.createAnimationChannel().setTargetNode(target).setTargetPath(prop).setSampler(sampler));
      }
      if (!dest.listChannels().length) throw Error('Empty action ' + dest.getName());
    }
  }
  if (needed.size) throw Error('Missing actions: ' + [...needed].join(', '));
  return hipY;
}
