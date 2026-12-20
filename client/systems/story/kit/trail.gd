extends Node3D
## The marks of a follow_trail step. Footprints follow the slope,
## folded glints point down the next three legs. A single MultiMesh
## rebuilds only on a change of checkpoint.
##   trail.show_path(points: PackedVector3Array, from: Vector3, kind: "steps" | "glints") · trail.clear() · trail.count

const Fold := preload("res://systems/story/kit/trail_fold.gd")
const LIGHT := preload("res://systems/story/kit/trail_light.gdshader")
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
	_mm.use_custom_data = true
	_mm.mesh = Fold.wing() if kind == "glints" else Fold.print_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = LIGHT
	_mm.mesh.surface_set_material(0,mat)
	_mi = MultiMeshInstance3D.new()
	_mi.multimesh = _mm
	_mi.extra_cull_margin = 1.2
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)


func _cap() -> int:
	var q := 1.0
	if G.quality is Dictionary:
		q = clampf(float(G.quality.get("particles", G.quality.get("life", 1.0))), 0.4, 1.0)
	return maxi(8, roundi(MAX_MARKS * q))


func show_path(points: PackedVector3Array, from: Vector3, kind: String) -> void:
	_ensure("glints" if kind == "glints" else "steps")
	var path := layout(points,from,_kind == "glints",_cap())
	var xf: Array[Transform3D] = path.frames
	_mm.instance_count = xf.size()
	for i in xf.size():
		_mm.set_instance_transform(i,xf[i])
		_mm.set_instance_custom_data(i,path.tags[i])
	count = xf.size()
	visible = count > 0


## Kept separate from upload so headless tests exercise the real transforms
## even when the rendering driver does not implement MultiMesh readback.
func layout(points: PackedVector3Array, from: Vector3, air: bool, cap: int) -> Dictionary:
	var xf: Array[Transform3D] = []
	var custom := PackedColorArray()
	var prev := from
	var foot := 1.0
	var player = G.sys("player") if not air and S else null
	var normal: Vector3 = player.ground_normal if player else Vector3.UP
	var length_left := 0.0
	if air:
		for p in points:
			length_left += p.distance_to(prev)
			prev = p
		prev = from
	for j in points.size():
		var p := points[j]
		var seg := p - prev
		var flat := Vector3(seg.x,0,seg.z)
		var ln := seg.length() if air else flat.length()
		if ln < 0.01:
			prev = p
			continue
		var dir := seg.normalized() if air else flat.normalized()
		var right := Vector3.UP.cross(dir).normalized() if flat.length() > 0.01 else Vector3.RIGHT
		var n := floori(ln/STEP_GAP)
		# Reserve a mark at every bend even on a phone. An exact multiple
		# of the spacing never draws a second glint at the same point.
		if air:
			var budget := maxi(0,cap-xf.size()-(points.size()-j))
			var share := roundi(budget * ln / maxf(ln,length_left))
			n = 1 + mini(maxi(0,roundi(ln/GLINT_GAP)-1),share)
			length_left -= ln
		var waves := maxi(1,roundi(ln/18.0))
		for i in range(1,n+1):
			if xf.size() >= cap:
				break
			var u := float(i)/n if air else float(i)*STEP_GAP/ln
			var at := prev + seg*u
			var frame: Basis
			var bend := air and i == n
			if air:
				var aim := dir
				if bend and j+1 < points.size():
					var next := points[j+1]-p
					if next.length_squared() > 0.001:
						aim = next.normalized()
				var across := Vector3.UP.cross(aim).normalized() if absf(aim.y) < 0.999 else right
				across = across.slide(aim).normalized()
				frame = Basis(across,aim.cross(across),aim)
				if bend:
					frame = frame.scaled(Vector3.ONE*(1.72 if j == 0 else 1.26))
			else:
				at += right*(0.112*foot)
				at.y = S.ground(at.x,at.z,at.y+2.0) if S else at.y
				var up: Vector3 = player.ground_normal if player and player.ground_normal.y > 0.4 else Vector3.UP
				at += up*0.022
				var toe := dir.slide(up).normalized().rotated(up,foot*0.066)
				frame = Basis(up.cross(toe),up,toe)
			xf.append(Transform3D(frame,at))
			custom.append(Color(fposmod(u*waves,1.0),maxf(0.0,1.0-j*0.42),float(bend),0.5+foot*0.5))
			foot = -foot
		prev = p
	if player:
		player.ground_normal = normal
	return {"frames":xf,"tags":custom}


func clear() -> void:
	if _mm:
		_mm.instance_count = 0
	count = 0
	visible = false
