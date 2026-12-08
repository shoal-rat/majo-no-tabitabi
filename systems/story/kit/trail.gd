extends Node3D
## trail — the marks of a `follow_trail` step without an npc (K1): footprints on the ground on foot, star glints on the
## broom, along the path from the last point she reached through the next three. One MultiMesh; rebuilt only when the
## next point changes (never per frame). The count scales with the quality tier.
##   trail.show_path(points: PackedVector3Array, from: Vector3, kind: "steps" | "glints") · trail.clear() · trail.count

const STEP_GAP := 1.1
const GLINT_GAP := 4.0
const MAX_MARKS := 40

var S
var count := 0
var _mm: MultiMesh
var _mi: MultiMeshInstance3D
var _kind := ""


func _init(story) -> void:
	S = story
	name = "kit_trail"


func _ensure(kind: String) -> void:
	if _mi and _kind == kind:
		return
	if _mi:
		_mi.queue_free()
	_kind = kind
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if kind == "glints":
		var m := SphereMesh.new()
		m.radius = 0.16
		m.height = 0.32
		m.radial_segments = 8
		m.rings = 4
		mat.albedo_color = Color(1.0, 0.9, 0.6, 0.85)
		m.material = mat
		_mm.mesh = m
	else:
		var q := QuadMesh.new()
		q.size = Vector2(0.13, 0.26)
		q.orientation = PlaneMesh.FACE_Y
		mat.albedo_color = Color(0.33, 0.27, 0.2, 0.55)
		q.material = mat
		_mm.mesh = q
	_mi = MultiMeshInstance3D.new()
	_mi.multimesh = _mm
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)


func _cap() -> int:
	var q := 1.0
	if G.quality is Dictionary:
		q = clampf(float(G.quality.get("particles", G.quality.get("life", 1.0))), 0.4, 1.0)
	return maxi(8, roundi(MAX_MARKS * q))


func show_path(points: PackedVector3Array, from: Vector3, kind: String) -> void:
	_ensure("glints" if kind == "glints" else "steps")
	var cap := _cap()
	var xf: Array[Transform3D] = []
	var gap := GLINT_GAP if _kind == "glints" else STEP_GAP
	var prev := from
	var side := 1.0
	for p in points:
		var seg := p - prev
		var flat := Vector3(seg.x, 0, seg.z)
		var ln := flat.length() if _kind == "steps" else seg.length()
		if ln < 0.01:
			prev = p
			continue
		var dir := flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
		var yaw := atan2(dir.x, dir.z)
		var n := int(ln / gap)
		for i in range(1, n + 1):
			if xf.size() >= cap:
				break
			var at := prev + seg * (float(i) * gap / ln)
			if _kind == "steps":
				var right := Vector3(dir.z, 0, -dir.x)
				at += right * (0.12 * side)
				side = -side
				at.y = (S.ground(at.x, at.z, at.y + 2.0) if S else at.y) + 0.03
			xf.append(Transform3D(Basis(Vector3.UP, yaw), at))
		if _kind == "glints" and xf.size() < cap:
			xf.append(Transform3D(Basis().scaled(Vector3.ONE * 1.6), p))
		prev = p
	_mm.instance_count = xf.size()
	for i in xf.size():
		_mm.set_instance_transform(i, xf[i])
	count = xf.size()
	visible = count > 0


func clear() -> void:
	if _mm:
		_mm.instance_count = 0
	count = 0
	visible = false
