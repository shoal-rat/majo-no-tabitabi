extends RefCounted
## Outside-only content occupies rendering layer 14. These four exported
## rooms have solid opaque window panels and a single south-facing opening.
## Test the opening against the final shot each draw, never the player.
## Frustum edges and the wall fringe always favour drawing more.
const GARDEN := 1 << 13
const GRASS := 1 << 17
const HALF := [Vector3(7.75, 5.45, 8.0), Vector3(7.7, 7.75, 8.0),
	Vector3(8.0, 5.8, 10.5), Vector3(8.0, 5.8, 10.5)]
const OPENING := Vector3(2.72, 2.27, 0.62)


static func _outside(ray: Vector3, offset: Vector3) -> bool:
	# Facing out, the entire padded rectangle lies beyond this side plane.
	return ray.dot(offset) + ray.abs().dot(OPENING) < 0.0


static func enclosed(at: Transform3D, vf: float, hf: float, room: Array, span: Vector3) -> bool:
	var local := at.origin - Vector3(room[0], room[2], room[1])
	if local.y < 0.14 or local.y > span.y - 0.66 or absf(local.x) >= span.x - 0.65 or absf(local.z) >= span.z - 0.65:
		return false
	var d := Vector3(0, 1.90, span.z) - local
	var f := -at.basis.z
	# When standing on the threshold a tilted near plane can touch the
	# lintel, even though no ray in the frustum can actually reach it.
	if f.z + hf * absf(at.basis.x.z) + vf * absf(at.basis.y.z) <= 0.0:
		return true
	return _outside(f, d) or _outside(f * hf + at.basis.x, d) or _outside(f * hf - at.basis.x, d) \
		or _outside(f * vf + at.basis.y, d) or _outside(f * vf - at.basis.y, d)


static func mask(c: Camera3D, size: Vector2i, rooms: Array) -> int:
	if c.projection != Camera3D.PROJECTION_PERSPECTIVE or c.h_offset != 0.0 or c.v_offset != 0.0:
		return 0
	var at := c.global_transform
	for i in rooms.size():
		var r: Array = rooms[i]
		if absf(at.origin.x - float(r[0])) > 8.0 or absf(at.origin.z - float(r[1])) > 11.0:
			continue
		var aspect := size.x / maxf(1, size.y)
		var vf := tan(deg_to_rad(c.fov) * 0.5)
		var hf := vf * aspect
		if c.keep_aspect == Camera3D.KEEP_WIDTH:
			hf = vf
			vf /= maxf(0.01, aspect)
		if enclosed(at, vf, hf, r, HALF[i]):
			return GARDEN | GRASS
	return 0
