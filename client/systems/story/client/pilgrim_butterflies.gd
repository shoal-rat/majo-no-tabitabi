extends MultiMeshInstance3D
## A small moving landmark. Flight and the fold of each pair of wings
## are phase-locked to game time. One surface replaces eight per insect.
const Lens := preload("res://systems/camera/conversation.gd")
const Loom := preload("res://systems/world/atelier_mesh.gd")
const Wings := preload("res://systems/story/client/pilgrim_butterflies.gdshader")
const FORE := [[5,-17], [23,-43], [69,-66], [111,-80], [121,-77], [115,-53], [111,-33], [101,-15], [90,-5], [72,5], [47,8]]
const HIND := [[61,-2], [81,14], [78,33], [66,39], [56,52], [49,52], [43,74], [36,56], [23,50], [10,34], [4,17]]
const INK := Color("262552")
const VEIN := Color("454573")
const PEARL := Color("fff9ba")
var _seed := PackedVector4Array()
var _spread := 0.86
var _lift := 0.0
var _away := 0.0


func _init() -> void:
	var mesh := Loom.new()
	for side in [-1, 1]:
		_fan(mesh, side, FORE, 0.002)
		_fan(mesh, side, HIND, 0.0)
		mesh.beam(Vector3(0.0, 0.001, -0.02), Vector3(0.015 * side, 0.009, -0.042), 0.0017, INK)
	mesh.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0, -0.026), Vector2(0.006, -0.016),
		Vector2(0.004, 0.012), Vector2(0, 0.042)]), INK, 6, 0, Basis(Vector3.RIGHT, PI / 2))
	var mat := ShaderMaterial.new()
	mat.shader = Wings
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh.build()
	var n := 9 + int(clampf(float(G.quality.get("density", 1.0)), 0.5, 2.0) * 4.0)
	multimesh.instance_count = n
	multimesh.custom_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 7, 16))
	var rng := RandomNumberGenerator.new()
	rng.seed = 711
	for i in n:
		_seed.append(Vector4(rng.randf() * TAU, rng.randf_range(0.42, 1.26),
			rng.randf_range(0.6, 1.4), rng.randf_range(-0.2, 0.6)))


## Each fore- and hindwing is a fan of tapered cells. The dark outer
## margin, little cream spots and fine veins are in the same mesh.
func _fan(a: Loom, side: int, points: Array, height: float) -> void:
	var root := Vector3(0.003 * side, height, -0.009 if height > 0.0 else 0.009)
	for i in range(1, points.size()):
		var p := Vector3(side * points[i - 1][0] * 0.001, height, points[i - 1][1] * 0.001)
		var q := Vector3(side * points[i][0] * 0.001, height, points[i][1] * 0.001)
		var u := root.lerp(p, 0.74 if i in [3, 4, 6, 7] else 0.86)
		var v := root.lerp(q, 0.74 if (i + 1) in [3, 4, 6, 7] else 0.86)
		var vein := u.lerp(v, 0.935)
		a.face(root.lerp(vein, 0.055), root.lerp(v, 0.055), v, vein, VEIN, 1)
		a.face(root.lerp(u, 0.055), root.lerp(vein, 0.055), vein, u, Color.WHITE, 2, 0.2, 1.0)
		a.face(u, v, q, p, INK, 1)
		if i >= 2 and i % 3 != 1:
			var start := u.lerp(v, 0.46)
			var end := p.lerp(q, 0.46)
			var dy := Vector3.UP * 0.00036
			var r := (p - q).normalized() * 0.0039
			for offset in [dy, -dy]:
				var c: Vector3 = (start + end) * 0.5 + offset
				var d := (end - start) * 0.33
				a.face(c + r, c + d, c - r, c - d, PEARL, 3)


func fly(center: Vector3, moving: bool, scatter: float, clock: float, dt: float, distance: float) -> void:
	position = center
	_away = lerpf(_away, smoothstep(2.7, 7.5, distance), 1.0 - exp(-dt * 3.8))
	_spread = lerpf(_spread, 1.8 if moving else 0.89 + 0.37 * _away, 1.0 - exp(-dt * 6.0))
	_lift = lerpf(_lift, 0.81 if moving else 0.18 + 0.55 * _away, 1.0 - exp(-dt * 5.0))
	var talking := G.mode == "talk"
	var eye := Vector3.ZERO
	var student := Vector3.ZERO
	var teacher := Vector3.ZERO
	if talking:
		var player = G.sys("player")
		var cast = G.sys("cast")
		eye = G.sys("camera").cam.global_position - center
		student = Lens.eyes(player.actor, player.pos) - center
		var teacher_pos = cast.pos_of("fran") if cast else null
		teacher = Lens.eyes(cast.actor("fran"), teacher_pos) - center if teacher_pos is Vector3 else student
	for i in _seed.size():
		var s := _seed[i]
		var a := s.x + clock * s.y
		var r := s.z * (_spread + 3.0 * scatter)
		var p := Vector3(cos(a) * r, _lift + s.w + 0.28 * sin(a * 1.7), sin(a) * r)
		var turn := Basis(Vector3.UP, PI - a) * Basis(Vector3.BACK, sin(1.3 * a) * 0.5)
		var flap := 0.5 + 0.5 * sin(clock * (13.0 + s.y * 6.0) + s.x)
		var shine := pow(0.5 + 0.5 * sin(a * 2.4), 5.0)
		# Keep the flutter around the shoulders, never across a speaking face.
		var size := 0.63 + 0.34 * s.z
		if talking:
			var gap := minf(p.distance_squared_to(Geometry3D.get_closest_point_to_segment(p, eye, student)),
				p.distance_squared_to(Geometry3D.get_closest_point_to_segment(p, eye, teacher)))
			size *= smoothstep(0.055, 0.155, gap)
		multimesh.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * maxf(0.002, size)), p))
		multimesh.set_instance_custom_data(i, Color(flap, (i % 3) * 0.5, shine, 1.0))
