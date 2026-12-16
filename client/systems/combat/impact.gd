extends Node3D
## Event-driven, bounded combat geometry. Windups live in a separate pool
## so a flurry of cosmetic sparks cannot displace a gameplay warning.
const CARDINAL := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const Patterns := preload("res://systems/combat/patterns.gd")
const Tells := preload("res://systems/combat/tells.gd")
var tells := Tells.new()
var _mat := ShaderMaterial.new()
var _slash: ArrayMesh
var _wave: ArrayMesh
var _impact: ArrayMesh
var _guard: ArrayMesh
var _wake: ArrayMesh
var _fracture: ArrayMesh
var _pool: Array[MeshInstance3D] = []
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _cursor := 0
var live := 0


func _ready() -> void:
	name = "accents"
	var fine := float(G.quality.get("particles", 1.0)) >= 0.7
	var builder := Patterns.new()
	_slash = builder.slash(fine)
	_wave = builder.wave(fine)
	_impact = builder.impact(fine)
	_guard = builder.guard(fine)
	_wake = builder.wake(fine)
	_fracture = builder.fracture(fine)
	_mat.shader = preload("res://systems/combat/impact.gdshader")
	var n := 22 if fine else 10
	_age.resize(n)
	_life.resize(n)
	for i in n:
		var mi := MeshInstance3D.new()
		mi.material_override = _mat
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
		add_child(mi)
		_pool.append(mi)
	add_child(tells)


func _show(mesh: ArrayMesh, at: Vector3, dir: Vector3, size: float, hue: Color, duration: float, ice := false, grade := Vector4.ZERO) -> void:
	var slot := _cursor
	var oldest := -1.0
	for j in _pool.size():
		var i := (_cursor + j) % _pool.size()
		if not _pool[i].visible:
			slot = i
			live += 1
			break
		var f := _age[i] / _life[i]
		if f > oldest:
			oldest = f
			slot = i
	_cursor = (slot + 1) % _pool.size()
	_life[slot] = duration
	_age[slot] = 0.0
	var mi := _pool[slot]
	mi.mesh = mesh
	mi.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)).scaled(Vector3.ONE * size), at)
	MvDrawParam.put(mi, "age", 0.0)
	MvDrawParam.put(mi, "pigment", hue)
	MvDrawParam.put(mi, "crystal", 1.0 if ice else 0.0)
	MvDrawParam.put(mi, "grade", grade)
	mi.visible = true


func claw(e: Foe, hue: Color, reach: float) -> void:
	_show(_slash, e.pos + Vector3.UP * minf(1.15, e.height * 0.57),
		Vector3(sin(e.yaw), 0, cos(e.yaw)), reach, hue, 0.365)


func hit(at: Vector3, dir: Vector3, size: float, hue: Color, duration := 0.41) -> void:
	_show(_impact, at, dir, size, hue, duration)


func wave(C, at: Vector3, radius: float, hue: Color, icy: bool) -> void:
	var wind = G.sys("wake")
	if wind:
		wind.gust(at, radius, 0.93)
	# Four slope samples bend the outgoing rim and its shards together.
	# Limit discontinuities at ledges, parapets and overhangs.
	var grade := Vector4.ZERO
	for i in 4:
		var v: Vector3 = CARDINAL[i] * radius
		var y: float = C.ground_at(at.x + v.x, at.z + v.z, at.y + radius * 0.56)
		grade[i] = clampf((y - at.y) / radius, -0.55, 0.55)
	_show(_wave, at, Vector3.BACK, radius, hue, 0.87 if icy else 0.64, icy, grade)


func fracture(at: Vector3, radii: Vector3, hue: Color) -> void:
	_show(_fracture, at, Vector3.BACK, radii.x, hue, 0.78, false,
		Vector4(radii.y / maxf(0.01, radii.x), 0, 0, 0))


func shield(at: Vector3, dir: Vector3, hue: Color) -> void:
	_show(_guard, at, dir, 1.3, hue, 0.56)


func wake(e: Foe, hue: Color, size: float) -> void:
	_show(_wake, e.pos + Vector3.UP * 0.29, Vector3(sin(e.yaw), 0, cos(e.yaw)), size, hue, 0.32)


func clear() -> void:
	for mi in _pool:
		mi.visible = false
	live = 0
	tells.clear()


func step(dt: float) -> void:
	tells.step()
	if live == 0:
		return
	for i in _pool.size():
		var mi := _pool[i]
		if mi.visible:
			_age[i] += dt
			if _age[i] >= _life[i]:
				mi.visible = false
				live -= 1
			else:
				MvDrawParam.put(mi, "age", _age[i] / _life[i])
