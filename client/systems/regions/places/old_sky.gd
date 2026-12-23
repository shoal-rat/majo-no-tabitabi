extends "res://systems/regions/wayside.gd"
## A round water no wider than a cart, that is a day behind: at noon the stars stand in it, at night a blue sky with
## clouds. Whoever puts a hand in gets back one star of last night, or a piece of yesterday's light.
## Learnt from the dew ponds on the chalk of Sussex and the mirror basins of Kyoto's temples.

const WIDE := [2.5, 2.2, 2.7, 2.35]
const DOWN := 0.05                              # m the water lies below the ground
const FLY := 3.4                                # s the star needs

var level := 0.0
var _sky: ShaderMaterial
var _t := 0.0
var _star := -1.0
var _from := Vector3.ZERO
var _mote: MeshInstance3D
var _lamp: OmniLight3D


func make_materials() -> void:
	_sky = ShaderMaterial.new()
	_sky.shader = preload("res://render/old_sky.gdshader")


func plant() -> void:
	super()
	var sum := 0.0
	for i in 16:                                             # the generator has laid it level all round (row.basin)
		var a := TAU * i / 16.0
		sum += ground(foot.x + cos(a) * (WIDE[k_] + 1.5), foot.z + sin(a) * (WIDE[k_] + 1.5))
	level = sum / 16.0 - DOWN


func far() -> void:
	plant()
	var r: float = WIDE[k_]
	var k = part("water", {"to": 420.0, "finish": _sky, "shadow": false})
	var n := 40
	var f: int = k._p.size()
	k.point(Vector3.ZERO, U_, Color.WHITE, 0, 0.0)
	for i in n:
		var a := TAU * i / n
		k.point(Vector3(cos(a), 0, sin(a)) * r * 1.03, U_, Color.WHITE, 0, 0.0)
	for i in n:
		k._tri.append_array(PackedInt32Array([f, f + 1 + i, f + 1 + (i + 1) % n]))
	k = part("rim", {"to": 420.0, "finish": stone()})
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + k_
	var a := 0.0
	var i := 0
	while a < TAU - 0.12:                                    # flat stones set in a ring, one missing where one kneels
		var w := rng.randf_range(0.17, 0.31)
		var mid := a + w * 0.5
		a += w + 0.02
		var d := Vector3(cos(mid), 0, sin(mid))
		var p := foot + d * (r + 0.24)
		p.y = level + 0.02
		F.crag(k, p, Vector3(0.24 + 0.05 * (i % 3), rng.randf_range(0.10, 0.16), w * (r + 0.24) * 0.54), -mid, Color("99a0a9").lightened(rng.randf_range(-0.05, 0.14)), 40 + i, level + 0.02, 2)
		i += 1
	for q in k._p.size():
		k._uvs[q] = Vector2(0.0, 0.16 + maxf(0.0, (k._p[q] as Vector3).y - level))
	k = part("bank", {"to": 260.0})
	# earth under them: the ground's own grid is too wide for so small a round
	var c := Color("b3967a")
	for j in n:
		var a0 := TAU * j / n
		var a1 := TAU * (j + 1) / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var y := level + 0.05
		var o0 := foot + d0 * (r + 1.10)
		var o1 := foot + d1 * (r + 1.10)
		o0.y = minf(ground(o0.x, o0.z), level) - 0.16
		o1.y = minf(ground(o1.x, o1.z), level) - 0.16
		var i0 := Vector3(foot.x + d0.x * r, y, foot.z + d0.z * r)
		var i1 := Vector3(foot.x + d1.x * r, y, foot.z + d1.z * r)
		k.face(i0, i1, o1, o0, c, 0)
		k.face(i0 - U_ * 0.30, i1 - U_ * 0.30, i1, i0, c.darkened(0.35), 0)
	k = part("mote", {"to": 260.0, "shadow": false})
	for q in 4:
		var turn := Basis(Vector3.BACK, PI * 0.5 * q)
		F.sheet(k, PackedVector2Array([Vector2(-0.030, 0.0), Vector2(0.0, 0.17), Vector2(0.030, 0.0)]), Transform3D(turn, Vector3.ZERO), Color("fff3c4"), 2)
		F.sheet(k, PackedVector2Array([Vector2(-0.030, 0.0), Vector2(0.0, 0.17), Vector2(0.030, 0.0)]), Transform3D(Basis(U_, PI * 0.5) * turn, Vector3.ZERO), Color("fff3c4"), 2)
	k.bead(Vector3.ZERO, 0.052, 0.052, Color("fffbe6"), 2)


func near() -> void:
	plant()
	var rng := RandomNumberGenerator.new()
	rng.seed = 740 + k_
	var r: float = WIDE[k_]
	var k = part("green", {"to": 130.0, "shadow": false})
	for i in 26:                                             # irises, moss and small flowers between the stones
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var p := foot + d * (r + rng.randf_range(0.42, 0.95))
		p.y = ground(p.x, p.z)
		if i % 3 == 0:
			k.flowers(p, rng.randf_range(0.22, 0.34), i, Color(["cfe0ff", "e6d2ff", "fff0c4", "ffd6de"][k_]))
		else:
			for j in 4:
				var q := p + Vector3(rng.randf_range(-0.07, 0.07), 0, rng.randf_range(-0.07, 0.07))
				F.petal(k, q, q + Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(0.24, 0.46), rng.randf_range(-0.14, 0.14)), 0.045, Color("6f9a52").lightened(rng.randf() * 0.2), Vector3(sin(j), 0.2, cos(j)))
	k = part("seat", {"to": 160.0, "finish": stone()})       # one flat stone to kneel on
	var s := foot + Vector3(0.0, 0, r + 0.80)
	s.y = level + 0.07
	F.crag(k, s, Vector3(0.62, 0.09, 0.42), 0.2, Color("aeb3b8"), 7, -1000.0, 3)
	for q in k._p.size():
		k._uvs[q] = Vector2(0.0, 0.5)


func wake() -> void:
	hotspot(Vector3(foot.x, level + 0.4, foot.z + WIDE[k_] + 0.5), 2.1, "regions.old_sky.touch", _touch, func(): return _star < 0.0)
	_lamp = OmniLight3D.new()
	_lamp.omni_range = 9.0
	_lamp.light_color = Color("cfe6ff")
	_lamp.light_energy = 0.0
	_lamp.position = Vector3(foot.x, level + 0.9, foot.z)
	_lamp.shadow_enabled = false
	near_root.add_child(_lamp)
	solid_box(Transform3D(Basis(U_, 0.2), Vector3(foot.x, level + 0.05, foot.z + WIDE[k_] + 0.80)), Vector3(1.10, 0.22, 0.74))      # the stone one kneels on
	guests("dragonflies", PackedVector2Array([Vector2(foot.x + 1.0, foot.z)]), 8.0, 17.0)
	guests("glowmoths", PackedVector2Array([Vector2(foot.x + 2.0, foot.z + 2.0)]), 19.0, 5.0)


func sleep() -> void:
	_lamp = null


func begin() -> void:
	super()
	var w: MeshInstance3D = root.get_node_or_null("water")
	if w:
		w.position = Vector3(foot.x, level, foot.z)
		_sky.set_shader_parameter("radius", WIDE[k_])
	_mote = root.get_node_or_null("mote")
	if _mote:
		_mote.visible = false
	_star = -1.0


func _night() -> float:
	var sky = G.sys("sky")
	return float(sky.weather.get("night", 0.0)) if sky else 0.0


func _touch() -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("kneel")
	var her: Vector3 = P.pos if P else foot + Vector3(0, 0, 3)
	var to := Vector2(her.x - foot.x, her.z - foot.z)
	var at := to.normalized() * minf(to.length(), WIDE[k_] - 0.45) if to.length() > 0.1 else Vector2(0, 1)
	var sky = G.sys("sky")
	_sky.set_shader_parameter("rings", Vector4(at.x, at.y, float(sky.time) if sky and "time" in sky else 0.0, 1.0))
	sound("splash", Vector3(foot.x + at.x, level, foot.z + at.y), 0.28, 1.5)
	_from = Vector3(foot.x + at.x * 0.3, level, foot.z + at.y * 0.3)
	_star = 0.0


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	_t += dt
	if _lamp:
		_lamp.light_energy = 1.5 * _night()
	if _star < 0.0 or _mote == null:
		return
	_star += dt
	var u := clampf((_star - 0.9) / FLY, 0.0, 1.0)
	_mote.visible = _star > 0.9
	var e := u * u * (3.0 - 2.0 * u)
	var over := _from + U_ * (0.2 + 1.7 * minf(1.0, u * 1.6))
	var p := over.lerp(her + U_ * 1.25, smoothstep(0.35, 1.0, u)) + Vector3(sin(_star * 3.1), 0, cos(_star * 2.7)) * 0.22 * (1.0 - e)
	_mote.transform = Transform3D(Basis(U_, _star * 1.6).scaled(Vector3.ONE * (1.0 - smoothstep(0.90, 1.0, u)) * (0.8 + 0.3 * sin(_star * 7.0))), p)
	if u >= 1.0:
		_star = -1.0
		_mote.visible = false
		sound("sparkle", her, 0.6)
		if bool(state().get("done", false)):
			say("again_day" if _night() > 0.5 else "again_night")
		else:
			finish("k%d" % k_)
