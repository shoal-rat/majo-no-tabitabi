extends "res://systems/regions/place.gd"
## 海豹冰场, the seals' rink: the sheltered corner of the Calf Water freezes hard, and the seals have swept a sheet on it
## (docs/systems/regions.md). Stones of clear ice, berries frozen into hers and mussels into theirs; three ends, two stones
## a side, whoever lies nearest the middle scores. She sets the way with the camera and the weight with the moment she
## lets go; while a stone runs, a gust along its way does what a broom does on other rinks.

const F := Forms
const Ice := preload("res://systems/regions/ice.gd")
const Shore := preload("res://systems/regions/shore.gd")
const Seal := preload("res://systems/regions/seal.gd")
const U_ := Vector3.UP
const LEVEL := 0.42                              # the ice over the sea, m
const HACK := Vector2(245.5, -1338.6)            # from here the stones go …
const HOUSE := Vector2(212.0, -1330.0)           # … to here
const RINGS := [[2.40, "b0413c"], [1.66, "f1ece0"], [0.92, "3d78a6"], [0.28, "e2b04e"]]
const STONE := 0.29                              # a stone's radius
const DRAG := 1.25                               # m/s2 that the ice takes from it
const FREE := Vector2(22.0, 45.0)                # how far the weight may be, m
const SWEEP := 2.7                               # s for the ring to go out and back
const HALF := 3.9                                # half the sheet's width
const LONG := 46.0
const ENDS := 3
const WATCH := [[2, 1.0, Vector2(206.4, -1335.2)], [1, 1.08, Vector2(204.6, -1328.6)], [3, 0.94, Vector2(208.6, -1322.9)], [4, 0.56, Vector2(211.4, -1321.8)]]
const RIVAL := [0, 1.12, Vector2(248.4, -1334.6)]

enum { IDLE, AIM, RUN, SEAL, COUNT, OVER }

var glass: ShaderMaterial
var plate: ShaderMaterial
var phase := IDLE
var stones: Array = []                           # {node, at, v, hers, live}
var seals: Array = []
var score := [0, 0]                              # hers, theirs
var end_no := 0
var thrown := 0                                  # stones of this end
var _first := 0                                  # who throws first in this end: 0 she
var _swing := 0.0
var _wait := 0.0
var _sweep := 0.0
var _scrape := 0.0
var _hit := 0.0
var _dots: MultiMeshInstance3D
var _mark: MeshInstance3D
var _grip = null
var _off: Array = []
var _dice := RandomNumberGenerator.new()


func make_materials() -> void:
	var make := func(clear: float, still: float) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = load("res://render/glacier_ice.gdshader")
		m.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
		m.set_shader_parameter("clear", clear)
		m.set_shader_parameter("still", still)
		m.set_shader_parameter("inner", 0.16)
		return m
	glass = ShaderMaterial.new()                    # one sees the ring through the stone that lies on it
	glass.shader = load("res://render/clear_ice.gdshader")
	glass.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	glass.set_shader_parameter("girth", 0.42)
	glass.set_shader_parameter("inner", 0.16)
	plate = make.call(0.0, 1.0)


static func way() -> Vector2:
	return (HOUSE - HACK).normalized()


## Along the sheet and across it, from the hack.
static func on_sheet(p: Vector2) -> Vector2:
	var d := way()
	return Vector2((p - HACK).dot(d), (p - HACK).dot(Vector2(-d.y, d.x)))


static func off_sheet(q: Vector2) -> Vector2:
	var d := way()
	return HACK + d * q.x + Vector2(-d.y, d.x) * q.y


func _wet(x: float, z: float) -> bool:
	return ground(x, z) < LEVEL + 0.35 and x > 152.0 + 5.0 * sin(z * 0.21) + 3.0 * sin(z * 0.57 + 1.0) and x < 282.0


## The ice over the cove: flat, a wall of a metre where it breaks off to the open water.
func _plate(top_only := false) -> Array:
	var cell := 2.0
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var tri := PackedInt32Array()
	var at := {}
	var open: Array[Vector2i] = []             # its edges towards the water, the plate on their left
	for j in 46:
		for i in 68:
			var x := 146.0 + i * cell
			var z := -1376.0 + j * cell
			if not _wet(x + 1.0, z + 1.0):
				continue
			var q := PackedInt32Array()
			for e: Array in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var key := Vector2i(i + e[0], j + e[1])
				if not at.has(key):
					at[key] = p.size()
					var v := Vector2(x + e[0] * cell, z + e[1] * cell)
					var s := on_sheet(v)
					var swept := smoothstep(HALF + 1.6, HALF - 0.4, absf(s.y)) * smoothstep(-5.0, -2.5, s.x) * smoothstep(LONG + 3.0, LONG, s.x)
					var drift_ := 0.5 + 0.5 * sin(v.x * 0.17 + 1.7 * sin(v.y * 0.13)) * cos(v.y * 0.21 - v.x * 0.05)
					p.append(Vector3(v.x, LEVEL, v.y))
					n.append(U_)
					c.append(Color(1.0, (0.10 + 0.85 * drift_) * (1.0 - swept), 0.82, 0.37))
				q.append(at[key])
			tri.append_array(PackedInt32Array([q[0], q[1], q[2], q[0], q[2], q[3]]))
			for e: Array in [[-1, 0, 3, 0], [1, 0, 1, 2], [0, -1, 0, 1], [0, 1, 2, 3]]:
				var nx: float = x + 1.0 + e[0] * cell
				var nz: float = z + 1.0 + e[1] * cell
				if not _wet(nx, nz) and ground(nx, nz) <= 0.0:
					open.append(Vector2i(q[e[2]], q[e[3]]))
	# towards the open water its edge runs in curves, not along the cells
	var sum := PackedVector3Array()
	sum.resize(p.size())
	var many := PackedInt32Array()
	many.resize(p.size())
	for turn in 14:
		sum.fill(Vector3.ZERO)
		many.fill(0)
		for e in open:
			sum[e.x] += p[e.y]
			sum[e.y] += p[e.x]
			many[e.x] += 1
			many[e.y] += 1
		for i in p.size():
			if many[i] == 2:
				p[i] = p[i] * 0.5 + sum[i] * 0.25
	if not top_only:
		for e in open:
			var a := p[e.x]
			var b := p[e.y]
			var o := p.size()
			var out := U_.cross(b - a).normalized()
			for v: Vector3 in [a, b, b - U_ * 1.0, a - U_ * 1.0]:
				p.append(v)
				n.append(out)
				c.append(Color(0.9, 0.0, 0.35, 0.37))
			tri.append_array(PackedInt32Array([o, o + 2, o + 1, o, o + 3, o + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = tri
	return arrays


func far() -> void:
	surface("frozen cove", _plate(), {"finish": plate, "to": 1500.0, "shadow": false})


func near() -> void:
	var top := _plate(true)
	var faces := PackedVector3Array()
	for i: int in top[Mesh.ARRAY_INDEX]:
		faces.append(top[Mesh.ARRAY_VERTEX][i])
	solid_faces(faces)
	var k := part("rink", {"to": 190.0, "shadow": false})
	k.rng.seed = 6
	var d := way()
	var yaw := atan2(d.x, d.y)
	var at := Vector3(HOUSE.x, LEVEL, HOUSE.y)
	for i in RINGS.size():
		k.lathe(at, PackedVector2Array([Vector2(RINGS[i][0], 0.006 + 0.004 * i), Vector2(0.0, 0.008 + 0.004 * i)]), Color(RINGS[i][1]), 44)
	var b := F.basis(yaw)
	for q: Array in [[7.0, "b0413c", 0.10], [HACK.distance_to(HOUSE), "3d4a5c", 0.045], [HACK.distance_to(HOUSE) + 2.4, "3d4a5c", 0.045]]:
		var m := off_sheet(Vector2(q[0], 0.0))
		k.block(Vector3(m.x, LEVEL + 0.003, m.y), Vector3(HALF * 2.0 - 0.3, 0.008, q[2]), Color(q[1]), b)
	k.block(Vector3((HACK.x + HOUSE.x) * 0.5, LEVEL + 0.002, (HACK.y + HOUSE.y) * 0.5), Vector3(0.035, 0.007, HACK.distance_to(HOUSE) + 5.0), Color("3d4a5c"), b)
	var g := part("rink things", {"to": 230.0})
	var h := Vector3(HACK.x, LEVEL, HACK.y)
	g.block(h - b * Vector3(0, 0, 0.55) + U_ * 0.05, Vector3(0.70, 0.10, 0.26), F.PALE_WOOD, b * Basis(Vector3.RIGHT, -0.25), F.WOOD)
	# a rack with the stones that wait, a broom she will not need, a lamp for the long nights
	for s in [-1.0, 1.0]:
		var r := h + b * Vector3(s * 2.9, 0, -0.9)
		g.block(r + U_ * 0.10, Vector3(0.85, 0.10, 1.7), F.PALE_WOOD, b, F.WOOD)
		for x in [-0.36, 0.36]:
			g.beam(r + b * Vector3(x, 0, -0.8), r + b * Vector3(x, 0, 0.8), 0.09, F.OAK, F.WOOD)
	F.path_lamp(g, h + b * Vector3(4.3, 0, 0.6), 1.05, true)
	F.path_lamp(g, at + b * Vector3(4.9, 0, 1.0), 1.05, true)
	F.path_lamp(g, at + b * Vector3(-4.9, 0, 2.2), 1.05, true)
	var bank := Ice.new()
	bank.block(Transform3D(Basis(), U_ * 0.06), Vector3(0.62, 0.19, 0.34), Ice.cut(k.rng, 6), 0.3, 4.0, 1.0, 10, 6)
	var rows := PackedFloat32Array()
	for s in [-1.0, 1.0]:                          # what they swept aside
		var x := -2.0
		while x < LONG:
			var q := off_sheet(Vector2(x, s * (HALF + 0.35 + k.jitter(-0.12, 0.2))))
			rows.append_array(row_of(Transform3D(Basis(U_, yaw + PI * 0.5 + k.jitter(-0.3, 0.3)).scaled_local(Vector3.ONE * k.rng.randf_range(0.7, 1.25)), Vector3(q.x, LEVEL, q.y))))
			x += 0.92
	sow("swept snow", bank.mesh(), rows, {"finish": plate, "to": 170.0, "cell": 60.0, "shadow": false})


func _stone(hers: bool) -> Node3D:
	var node := Node3D.new()
	var body := Ice.new()
	var planes: Array = [[U_, 1.0], [-U_, 1.0]]
	for i in 10:
		planes.append([Vector3(cos(TAU * i / 10.0), 0, sin(TAU * i / 10.0)), 1.0])
	body.block(Transform3D(Basis(), U_ * 0.105), Vector3(STONE, 0.105, STONE), planes, 0.6 if hers else 0.2, 7.0, 0.0, 20, 8)
	var skin := MeshInstance3D.new()
	skin.mesh = body.mesh()
	skin.material_override = glass
	node.add_child(skin)
	var k = Kit.new()
	k.rng.seed = 4
	var col := Color("c8362f") if hers else Color("2d5f93")
	for i in 7:                                    # what is frozen into it
		var a := TAU * i / 7.0
		k.bead(Vector3(cos(a) * 0.20, 0.205, sin(a) * 0.20), 0.034, 0.05, col, 0)
	k.hoop(U_ * 0.212, 0.115, 0.020, col, Basis(), 18, 0)
	k.limb(Vector3(-0.09, 0.21, 0), Vector3(0, 0.33, 0), Vector3(0.09, 0.21, 0), 0.019, 0.019, 7, col.lightened(0.15))
	var grip := MeshInstance3D.new()
	grip.mesh = k.build()
	grip.material_override = paint()
	node.add_child(grip)
	near_root.add_child(node)
	return node


func wake() -> void:
	_dice.randomize()
	stones.clear()
	seals.clear()
	phase = IDLE
	for i in 4:
		stones.append({"node": _stone(i % 2 == 0), "at": Vector2.ZERO, "v": Vector2.ZERO, "hers": i % 2 == 0, "live": false})
	_rack()
	for q: Array in [RIVAL] + WATCH:
		var look := (HOUSE - (q[2] as Vector2)) if q != RIVAL else (HACK - (q[2] as Vector2))
		var s := Seal.new(q[0], q[1], q[2], atan2(look.x, look.y), paint())
		near_root.add_child(s.node)
		seals.append(s)
	var dot := orb(0.055, 0.02, 8, 4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.90, 0.62, 0.9)
	_dots = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dot
	mm.instance_count = 18
	_dots.multimesh = mm
	_dots.material_override = m
	_dots.custom_aabb = AABB(Vector3(150, -2, -1390), Vector3(130, 6, 100))
	_mark = MeshInstance3D.new()
	_mark.mesh = band(STONE + 0.10, 0.028, 26, 5)
	_mark.material_override = m
	for v: GeometryInstance3D in [_dots, _mark]:
		v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.visible = false
		near_root.add_child(v)
	_grip = hotspot(Vector3(HACK.x, LEVEL + 0.8, HACK.y), 2.6, "regions.seal_rink.play", use, func() -> bool: return phase == IDLE or phase == AIM)
	var on := func(e) -> void: _gust(e)
	G.on("spell:cast", on)
	_off = [["spell:cast", on]]


func sleep() -> void:
	for e in _off:
		G.off(e[0], e[1])
	_off.clear()
	stones.clear()
	seals.clear()
	phase = IDLE
	_grip = null
	_dots = null
	_mark = null


## The four stones on their racks, hers on the right.
func _rack() -> void:
	var b := F.basis(atan2(way().x, way().y))
	for i in stones.size():
		var s: Dictionary = stones[i]
		s.live = false
		s.v = Vector2.ZERO
		var q := Vector3(HACK.x, LEVEL, HACK.y) + b * Vector3((-2.9 if s.hers else 2.9), 0.15, -1.3 + 0.8 * (i / 2))
		s.at = Vector2(q.x, q.z)
		s.node.position = q


# ---- the game --------------------------------------------------------------------------------------------------------
func use() -> void:
	match phase:
		IDLE:
			score = [0, 0]
			end_no = 0
			thrown = 0
			_first = 0
			_rack()
			if not bool(state().get("rules", false)):
				state()["rules"] = true
				say("rules", {}, 9.0)
			_next()
		AIM:
			if _swing > 0.25:
				release()


func _next() -> void:
	if thrown >= 4:
		phase = COUNT
		_wait = 0.9
		return
	var hers := (thrown + _first) % 2 == 0
	var s := _free(hers)
	s.live = true
	s.v = Vector2.ZERO
	s.at = off_sheet(Vector2(0.55, 0.0))
	s.node.position = Vector3(s.at.x, LEVEL, s.at.y)
	if hers:
		phase = AIM
		_swing = 0.0
		if _grip:
			_grip.o.prompt = G.t("regions.seal_rink.push")
	else:
		phase = SEAL
		_wait = 1.5
		seals[0].to = off_sheet(Vector2(-0.95, 0.0))
		if end_no == 0 and thrown < 2 and not bool(state().get("met", false)):
			state()["met"] = true
			say("rival", {}, 5.0)


func _free(hers: bool) -> Dictionary:
	for s: Dictionary in stones:
		if s.hers == hers and not s.live:
			return s
	return stones[0]


## Where she looks, held to the sheet.
func aim() -> Vector2:
	var cam: Camera3D = near_root.get_viewport().get_camera_3d() if near_root and near_root.is_inside_tree() else null
	var look := -cam.global_basis.z if cam else Vector3(way().x, 0, way().y)
	return way().rotated(clampf(way().angle_to(Vector2(look.x, look.z)), -0.13, 0.13))


func weight() -> float:
	return lerpf(FREE.x, FREE.y, 0.5 - 0.5 * cos(_swing / SWEEP * TAU))


func release() -> void:
	var P = G.sys("player")
	if P:
		P.act("offer")
	_let_go(_running(), aim(), weight())


## The stone that has just been set at the hack.
func _running() -> Dictionary:
	var hers := (thrown + _first) % 2 == 0
	for s: Dictionary in stones:
		if s.live and s.hers == hers and s.at.distance_to(HACK) < 1.5:
			return s
	return stones[0]


func _let_go(s: Dictionary, to: Vector2, far_: float) -> void:
	s.v = to * sqrt(2.0 * DRAG * far_)
	thrown += 1
	phase = RUN
	_sweep = 0.0
	if _grip:
		_grip.o.prompt = G.t("regions.seal_rink.play")
	sound("step_ice", Vector3(s.at.x, LEVEL, s.at.y), 0.6, 0.7)


## What the seal means to do: to the middle, or, where hers lies well, against hers.
func _seal_throws() -> void:
	var goal := HOUSE
	var extra := 0.0
	var err := Vector2(_dice.randfn(0.0, 1.15), _dice.randfn(0.0, 0.021))
	var best := _nearest()
	if not best.is_empty() and best.hers and best.at.distance_to(HOUSE) < 1.3 and _dice.randf() < 0.55:
		goal = best.at
		extra = 6.5
		err.y *= 0.7
	var d := goal - off_sheet(Vector2(0.55, 0.0))
	_let_go(_running(), d.normalized().rotated(err.y), d.length() + extra + err.x)
	seals[0].want_yaw = atan2(d.x, d.y)


func _nearest() -> Dictionary:
	var best := {}
	for s: Dictionary in stones:
		if s.live and (best.is_empty() or s.at.distance_to(HOUSE) < best.at.distance_to(HOUSE)):
			best = s
	return best


func _gust(e) -> void:
	if phase != RUN:
		return
	var g := Shore.cast_of(e, "wind")
	if g.is_empty():
		return
	for s: Dictionary in stones:
		if s.live and s.v.length() > 0.4:
			var d: Vector2 = s.v.normalized()
			if d.dot(g.to) > 0.35:
				_sweep = 2.2 if g.big else 1.5
				s.v += Vector2(-d.y, d.x) * (g.to as Vector2).dot(Vector2(-d.y, d.x)) * 0.7
				var fx = G.sys("fx")
				if fx:
					fx.burst("snow", Vector3(s.at.x + d.x, LEVEL + 0.1, s.at.y + d.y), {"scale": 0.8, "count": 16})
			return


## One step of the stones. Returns true while one of them still moves.
func slide(dt: float) -> bool:
	_sweep = maxf(0.0, _sweep - dt)
	var moving := false
	for s: Dictionary in stones:
		if not s.live:
			continue
		var v: float = s.v.length()
		if v < 0.03:
			s.v = Vector2.ZERO
			continue
		moving = true
		var drag := DRAG * (0.42 if _sweep > 0.0 else 1.0)
		s.v *= maxf(0.0, 1.0 - drag * dt / v)
		s.at += s.v * dt
		var q := on_sheet(s.at)
		if absf(q.y) > HALF or q.x > LONG - 1.0:             # into the swept snow: out of this end
			s.live = false
			s.v = Vector2.ZERO
			var fx = G.sys("fx")
			if fx:
				fx.burst("snow", Vector3(s.at.x, LEVEL + 0.2, s.at.y), {"scale": 1.2, "count": 22})
	for i in stones.size():
		for j in range(i + 1, stones.size()):
			var a: Dictionary = stones[i]
			var b: Dictionary = stones[j]
			if not a.live or not b.live:
				continue
			var d: Vector2 = b.at - a.at
			var l := d.length()
			if l >= STONE * 2.0 or l < 0.001:
				continue
			var n := d / l
			var over := STONE * 2.0 - l
			a.at -= n * over * 0.5
			b.at += n * over * 0.5
			var hit: float = (a.v - b.v).dot(n)
			if hit > 0.0:
				a.v -= n * hit * 0.95
				b.v += n * hit * 0.95
				if hit > 0.3:
					sound("slab_ring", Vector3(b.at.x, LEVEL + 0.1, b.at.y), clampf(0.2 + hit * 0.12, 0.2, 0.8), 0.72)
					_hit = 0.8
	return moving


func tick(dt: float, her: Vector3) -> void:
	var here := Vector2(her.x, her.z)
	if phase != IDLE and here.distance_to(HACK) > 34.0 and here.distance_to(HOUSE) > 30.0:
		phase = IDLE
		_rack()
		if _grip:                                                # she may have been about to push
			_grip.o.prompt = G.t("regions.seal_rink.play")
		say("left")
	match phase:
		AIM:
			if here.distance_to(HACK) < 9.0:
				_swing += dt
		SEAL:
			_wait -= dt
			if seals[0].to == Vector2.INF:
				seals[0].want_yaw = atan2(way().x, way().y)
				if _wait <= 0.0:
					_seal_throws()
		RUN:
			var left := dt
			var moving := true
			while left > 0.0:
				moving = slide(minf(left, 1.0 / 60.0))
				left -= 1.0 / 60.0
			_scrape -= dt
			if moving and _scrape <= 0.0:
				_scrape = 0.24
				for s: Dictionary in stones:
					if s.live and s.v.length() > 0.5:
						sound("step_ice", Vector3(s.at.x, LEVEL, s.at.y), clampf(0.06 + 0.03 * s.v.length(), 0.05, 0.3), 0.5 + 0.06 * s.v.length())
			if not moving:
				seals[0].to = RIVAL[2]
				_next()
		COUNT:
			_wait -= dt
			if _wait <= 0.0:
				_count()
	for s: Dictionary in stones:
		if s.live:
			s.node.position = Vector3(s.at.x, LEVEL, s.at.y)
			s.node.rotation.y += s.v.length() * dt * 0.35
	_guide()
	_live(dt, here)


func _count() -> void:
	var best := _nearest()
	var n := 0
	end_no += 1
	if not best.is_empty() and best.at.distance_to(HOUSE) < RINGS[0][0] + STONE:
		var other := 1e9
		for s: Dictionary in stones:
			if s.live and s.hers != best.hers:
				other = minf(other, s.at.distance_to(HOUSE))
		var fx = G.sys("fx")
		for s: Dictionary in stones:
			if s.live and s.hers == best.hers and s.at.distance_to(HOUSE) < minf(other, RINGS[0][0] + STONE):
				n += 1
				if fx:
					fx.ring(Vector3(s.at.x, LEVEL + 0.05, s.at.y), {"radius": 1.1, "color": 0xffd77a if s.hers else 0x8fd0ff, "dur": 0.9, "intensity": 0.8})
		score[0 if best.hers else 1] += n
		_first = 0 if best.hers else 1                        # who scored goes first, the other has the last stone
		for i in range(1, seals.size()):
			seals[i].clap = 1.4 + 0.2 * i
		if best.hers:
			seals[0].pout = 2.4
		else:
			seals[0].clap = 2.0
		sound("lesson_clap", Vector3(HOUSE.x, LEVEL + 0.4, HOUSE.y), 0.6, 0.8)
	thrown = 0
	if end_no >= ENDS:
		_over()
		return
	say("end" if n > 0 else "blank", {"n": end_no, "a": score[0], "b": score[1]})
	for s: Dictionary in stones:
		s.live = false
	_rack()
	_next()


func _over() -> void:
	phase = IDLE
	_rack()
	var st := state()
	st["played"] = int(st.get("played", 0)) + 1
	var what := {"a": score[0], "b": score[1]}
	if score[0] > score[1]:
		st["won"] = int(st.get("won", 0)) + 1
		say("won", what, 6.5)
		sound("chime", Vector3(HACK.x, LEVEL + 1.0, HACK.y), 0.6)
		done()
	else:
		say("lost" if score[0] < score[1] else "draw", what, 6.5)


## The line of dots along her aim and the ring where the stone would come to rest.
func _guide() -> void:
	if _dots == null:
		return
	var on := phase == AIM
	_dots.visible = on
	_mark.visible = on
	if not on:
		return
	var d := aim()
	var from := off_sheet(Vector2(0.55, 0.0))
	var far_ := weight()
	for i in 18:
		var p := from + d * (1.2 + 2.4 * i)
		var s := 1.0 if 1.2 + 2.4 * i < far_ - 0.4 else 0.001
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), Vector3(p.x, LEVEL + 0.03, p.y)))
	var m := from + d * far_
	_mark.position = Vector3(m.x, LEVEL + 0.03, m.y)


func _live(dt: float, here: Vector2) -> void:
	var look := here
	for s: Dictionary in stones:
		if s.live and s.v.length() > 0.3:
			look = s.at
	_hit = maxf(0.0, _hit - dt)
	for i in seals.size():
		seals[i].live(dt, LEVEL if ground(seals[i].at.x, seals[i].at.y) < LEVEL else ground(seals[i].at.x, seals[i].at.y), look if i > 0 or phase == RUN else HOUSE)
		if _hit > 0.75 and i > 0:
			seals[i].clap = maxf(seals[i].clap, 0.9)
