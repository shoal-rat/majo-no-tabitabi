// Fit the exported skirt rings to the posed legs in hip space after IK.
// A split stride needs its widest section at the knees. On the broom the
// knees move together and the whole skirt turns gradually onto the shins.
import { Vector3, Quaternion } from 'three';

// Skeleton clones share the asset's materials. Retain their original values
// across outfit changes, including when the model is first worn at night.
const daylight = new WeakMap();

export function createVoileDrape(b, model) {
  const rings = b.hips?.children.filter(n => n.userData.voileRing);
  if (!rings?.length || !b.footL || !b.footR || !b.kneeL || !b.kneeR || !b.thighL || !b.thighR) return null;
  const materials = new Set();
  model?.traverse(o => {
    if (!o.isMesh) return;
    for (const m of [].concat(o.material)) {
      if (!m?.userData?.skipCel || !m.emissive) continue;
      if (!daylight.has(m)) daylight.set(m, m.emissiveIntensity);
      materials.add(m);
      // Draw the two translucent shells inside out. Keep their real surface
      // depth for ambient occlusion, or the ground behind the calves gets
      // shaded as a deep crease across the tulle. The edging is coplanar.
      if (m.userData.finish === 'voile') {
        const edge = m.name === 'rolled_hem';
        o.renderOrder = edge ? 3 : m.name === 'voile_dress' ? 2 : 1;
        m.depthWrite = !edge;
        if (edge) {
          m.polygonOffset = true;
          m.polygonOffsetFactor = -1;
          m.polygonOffsetUnits = -1;
        }
      }
    }
  });
  const legs = [b.thighL, b.thighR], knees = [b.kneeL, b.kneeR], feet = [b.footL, b.footR];
  const knee = [new Vector3(), new Vector3()], ankle = [new Vector3(), new Vector3()];
  const down = new Vector3(0, -1, 0), pair = [new Vector3(), new Vector3()];
  const along = new Vector3(), span = new Vector3(), normal = new Vector3(), inv = new Quaternion();
  const thigh = new Quaternion(), shin = new Quaternion(), tilt = new Quaternion();
  return function updateDrape(sunlight = 1) {
    // Keep the painted folds legible in shade, and dim them with the sky at dusk.
    const v = 1 - sunlight;
    const light = 1 - .86 * v * v * (3 - 2 * v);
    for (const m of materials) m.emissiveIntensity = daylight.get(m) * light;
    for (let i = 0; i < 2; i++) {
      knee[i].copy(knees[i].position).applyQuaternion(legs[i].quaternion).add(legs[i].position);
      ankle[i].copy(feet[i].position).applyQuaternion(knees[i].quaternion).applyQuaternion(legs[i].quaternion).add(knee[i]);
    }
    along.addVectors(knee[0], knee[1]).sub(legs[0].position).sub(legs[1].position);
    const wide = Math.max(0, 1 - along.length() / .753);
    thigh.setFromUnitVectors(down, along.normalize());
    along.addVectors(ankle[0], ankle[1]).sub(knee[0]).sub(knee[1]);
    shin.setFromUnitVectors(down, along.normalize());
    const bend = 1 - Math.abs(thigh.dot(shin));
    const split = Math.min(1, Math.max(0, (Math.abs(knee[0].z - knee[1].z) - .10) / .30));
    const seated = Math.max(0, (normal.copy(down).applyQuaternion(thigh).z - .54) / .46) * (1 - split);
    const fold = bend * (1 - split);
    const extension = .062 * fold + .036 * seated - .027 * split;
    const drop = .013 + .515 * bend + .072 * split;
    const ease = Math.max(0, .20 * wide + .10 * split + .180 * bend);
    for (let i = 0; i < rings.length; i++) {
      const ring = rings[i], p = ring.userData.voileRing;
      for (let s = 0; s < 2; s++) {
        if (p.shin > 0) pair[s].lerpVectors(knee[s], ankle[s], p.shin);
        else pair[s].lerpVectors(legs[s].position, knee[s], p.thigh);
      }
      // Keep the plane perpendicular to the thighs at full stride. Chasing a
      // raised heel with a wide ring would flip its back edge inside out.
      const turn = .30 * p.thigh * (1 - split) + (.59 - .40 * split) * p.shin;
      tilt.slerpQuaternions(thigh, shin, turn);
      span.subVectors(pair[0], pair[1]);
      if (split > 0) {
        // The raised foot must leave through the opening and not the back panel.
        // Tilt the hem through the two calf centres as the trailing heel lifts.
        normal.copy(down).applyQuaternion(tilt);
        normal.addScaledVector(span, -split * normal.dot(span) / Math.max(1e-6, span.lengthSq()));
        if (normal.lengthSq() > 1e-4) tilt.setFromUnitVectors(down, normal.normalize());
      }
      ring.quaternion.identity().slerp(tilt, Math.min(1, p.thigh * (1.24 + split * 1.40) + .204 * seated * (1 - p.thigh)));
      span.applyQuaternion(inv.copy(ring.quaternion).invert());
      const dx = Math.abs(span.x) * .5, dz = Math.abs(span.z) * .5;
      const gather = Math.sin(Math.PI * (.77 * p.thigh + .42 * p.shin));
      const sx = Math.max(1, (dx + p.ease + split * .020) / p.rx) + gather * (.30 * wide + .048 * split + .68 * fold);
      // The knees sit off the centreline of an ellipse. Leave clearance at
      // their actual lateral position, including the troughs of the pleats.
      const unit = Math.min(.81, dx / (p.rx * sx));
      const depth = (dz + p.ease + split * .022 + gather * (.103 * wide + .043 * split)) / Math.sqrt(1 - unit * unit);
      // When both knees fold (jump or side-saddle) the calves angle back
      // toward the seat. Ease the rear panel without pulling the front taut.
      const sweep = .181 * fold * p.thigh * p.thigh;
      ring.scale.set(sx, 1, (Math.max(p.rz, depth) + sweep) / p.rz);
      ring.position.addVectors(pair[0], pair[1]).multiplyScalar(.5);
      ring.position.z += p.offset * (1 - split * .80) + extension * p.thigh - gather * .034 * split - sweep * .52;
      ring.position.y -= .030 * seated * Math.sin(Math.PI * p.thigh) + p.shin * drop + Math.max(0, p.thigh - .56) * ease;
    }
  };
}
