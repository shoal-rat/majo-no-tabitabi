extends "res://systems/regions/place.gd"
## 墨湾, the Ink Cove under the Cinder Crown's flank to the sea (docs/systems/regions.md): sand black as ink between black
## walls, raked in rings like a dry garden, and on the flat above the tide a board of nine lines by nine, laid out in
## white shell. The crab it belongs to
## plays five in a row, dark pebbles against her pale shells, and is not above missing something. A wave clears the board.
## Learnt from Reynisfjara and Punaluʻu.

const F := Forms
const Five := preload("res://systems/regions/five.gd")
const U_ := Vector3.UP
const HEART := Vector2(-1621.0, -1498.2)       # the board's middle
const STEP := 0.56                             # m between its lines
const YAW := 0.0
const INK := Color("2b2a31")
const SHELLWHITE := Color("f3ead9")
const PEBBLE := Color("17161c")
const N := Five.N
enum { IDLE, HERS, WALKS, THINKS, OVER, WASH }

var board := Five.fresh()
var turn := HERS
var rng := RandomNumberGenerator.new()
var raked: ShaderMaterial                      # the black sand with its rings
var _lie := PackedVector3Array()               # where the points of the board are
var _pieces: Array = [null, null]              # MultiMeshInstance3D: hers, the crab's
var _mark: MeshInstance3D
var _put = null                                # the hotspot that goes with her
var _talk = null                               # and the one that goes with the crab
var _aim := -1
var _crab: Node3D
var _load: Node3D
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _move := -1
var _t := 0.0
var _five := PackedInt32Array()
var _wash := 0.0
var _show_t := 0.0
var _joy := 0.0


func make_materials() -> void:
	raked = ShaderMaterial.new()                             # here, not on the worker that builds: a load there waits for the main thread
	raked.shader = load("res://render/raked_sand.gdshader")
	rng.randomize()


func _spot_of(i: int) -> Vector2:
	return HEART + Vector2(i % N - (N - 1) * 0.5, i / N - (N - 1) * 0.5) * STEP


func near() -> void:
	_lie.clear()
	for i in N * N:
		var p := _spot_of(i)
		_lie.append(on_ground(p.x, p.y, 0.012))
	_sand()
	_shingle()
	_lines(part("board", {"to": 90.0, "shadow": false}))
	_rocks(part("rocks", {"to": 420.0}))
	var k = part("crab", {"to": 90.0})                         # about its own middle; it walks along its x
	F.crab(k, Vector3.ZERO, 0.0, 2.6, Color("c4552f"))
	k.lathe(U_ * 0.17, PackedVector2Array([Vector2(0.115, 0.0), Vector2(0.075, 0.030), Vector2(0.035, 0.085), Vector2(0.002, 0.100)]), Color("e9dcc0"), 10, F.STRAW)     # a hat: a limpet's shell
	k = part("load", {"to": 60.0})
	k.bead(Vector3.ZERO, 0.105, 0.055, PEBBLE, F.WORN)


## Stones standing in the raked sand: x, z, half its size, how far its rings go (m).
const STONES := [[-1628.9, -1501.6, Vector3(0.62, 1.10, 0.50), 1.7], [-1627.5, -1503.1, Vector3(0.42, 0.34, 0.52), 1.1], [-1613.9, -1493.4, Vector3(0.75, 0.46, 0.55), 1.5]]


## The black sand, laid over the ground's own and thinning out at its rim; raked round the board and the stones.
func _sand() -> void:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var tri := PackedInt32Array()
	var c := Vector2(-1621.0, -1502.0)
	const A := 56
	const R := 22
	for j in R + 1:
		for i in A:
			var a := TAU * i / A
			var r := 0.05 + 16.2 * pow(j / float(R), 0.9)
			var x := c.x + sin(a) * r
			var z := c.y - cos(a) * r * 1.18
			p.append(Vector3(x, _top(x, z) + 0.03, z))
			n.append(Vector3(ground(x - 0.6, z) - ground(x + 0.6, z), 1.2, ground(x, z - 0.6) - ground(x, z + 0.6)).normalized())
			var tone := INK.lightened(0.05 * sin(x * 1.3 + z * 0.7) * sin(z * 0.9))
			var steep := smoothstep(0.72, 0.88, n[-1].y)
			col.append(Color(tone.r, tone.g, tone.b, (1.0 - smoothstep(0.62, 1.0, j / float(R))) * steep))
			if j:
				var o := (j - 1) * A
				tri.append_array(PackedInt32Array([o + i, j * A + i, j * A + (i + 1) % A, o + i, j * A + (i + 1) % A, o + (i + 1) % A]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = tri
	var m := raked
	var half := STEP * (N - 1) * 0.5 + 0.22
	var things: Array[Vector4] = [Vector4(HEART.x, HEART.y, half - 0.3, 0.3)]
	var rings := PackedFloat32Array([2.1])
	for q: Array in STONES:
		things.append(Vector4(q[0], q[1], 0.0, maxf(q[2].x, q[2].z) * 0.86))
		rings.append(q[3])
	m.set_shader_parameter("thing", things)
	m.set_shader_parameter("rings", rings)
	m.set_shader_parameter("things", things.size())
	m.set_shader_parameter("field", Vector4(HEART.x, HEART.y - 1.0, 11.5, 0.17))
	surface("sand", a, {"finish": m, "shadow": false, "to": 420.0})


## Where the sand goes under the water the sea has laid down its stones: cobbles in a loose line, pebbles between them, here in
## a heap and there hardly any.
func _shingle() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	var rows := [PackedFloat32Array(), PackedFloat32Array()]
	var turn_ := -1.3
	while turn_ < 1.35:
		var out := Vector2(sin(turn_), -cos(turn_) * 1.18)
		var r := 5.0
		while r < 17.0 and _top(-1621.0 + out.x * r, -1502.0 + out.y * r) > 0.16:
			r += 0.2
		var heap := 0.5 + 0.5 * sin(turn_ * 7.3) * sin(turn_ * 3.1 + 1.0)
		for e in dice.randi_range(1, 2 + int(4.0 * heap)):
			var size := dice.randf_range(0.05, 0.13) if dice.randf() < 0.72 else dice.randf_range(0.14, 0.24 + 0.22 * heap)
			var off := r + dice.randf_range(-1.3, 0.9) * (0.5 + 0.5 * heap) - 0.8 * size
			var x := -1621.0 + out.x * off + dice.randf_range(-0.2, 0.2)
			var z := -1502.0 + out.y * off + dice.randf_range(-0.2, 0.2)
			var lean := Basis(Vector3(dice.randf_range(-1, 1), 0, dice.randf_range(-1, 1)).normalized(), dice.randf_range(0.0, 0.25)) * Basis(U_, dice.randf() * TAU)
			rows[dice.randi() % 2].append_array(row_of(Transform3D(lean.scaled(Vector3.ONE * size), Vector3(x, _top(x, z) + size * 0.22, z))))
		turn_ += 0.026
	for i in 2:
		var k = Kit.new()
		F.sack(k, Vector3.ZERO, [Vector3(1.0, 0.56, 0.78), Vector3(0.86, 0.68, 1.0)][i], Basis(), Color("3b3640").lerp(Color("514a50"), i), 31 + i, 3, 2.7, 0.8)
		for q in k._p.size():
			k._uvs[q] = Vector2(F.WORN, 0.0)
		sow("shingle %d" % i, k.build(), rows[i], {"to": 120.0 if not low else 60.0, "cell": 40.0})


## The ground's surface as it is drawn: the higher of its two ways of reading it.
func _top(x: float, z: float) -> float:
	return maxf(W.terrain_top_at(x, z), ground(x, z)) if W and W.has_method("terrain_top_at") else ground(x, z)


## The board's lines: crushed shell, a hand's breadth of nothing where two would meet too neatly.
func _lines(k) -> void:
	k.rng.seed = 3
	for i in N:
		for way in 2:
			for q in N - 1:
				var a: Vector3 = _lie[i * N + q] if way == 0 else _lie[q * N + i]
				var b: Vector3 = _lie[i * N + q + 1] if way == 0 else _lie[(q + 1) * N + i]
				var d := (b - a).normalized()
				var side := d.cross(U_).normalized()
				for e in 6:
					var at: Vector3 = a.lerp(b, (e + k.jitter(0.2, 0.8)) / 6.0) + side * k.jitter(-0.010, 0.010) + U_ * 0.036
					var long: float = k.jitter(0.030, 0.052)
					var wide: float = k.jitter(0.008, 0.015)
					k.face(at - d * long - side * wide, at + d * long - side * wide * 0.7, at + d * long * 0.9 + side * wide, at - d * long * 0.8 + side * wide * 0.8, SHELLWHITE.darkened(k.jitter(0.0, 0.14)), F.WORN)
	for q: int in [2 * N + 2, 2 * N + 6, 4 * N + 4, 6 * N + 2, 6 * N + 6]:
		k.bead(_lie[q] + U_ * 0.038, 0.034, 0.010, SHELLWHITE, F.WORN)


## Black needles at the water's edge, and where she and the crab keep what they play with.
func _rocks(k) -> void:
	k.rng.seed = 77
	for q: Array in [[-1637.0, -1513.0, 2.1, 4.4], [-1640.5, -1518.0, 1.6, 6.8], [-1634.2, -1517.8, 1.2, 2.6], [-1604.5, -1511.5, 1.9, 3.8], [-1601.0, -1516.0, 1.5, 5.6], [-1607.8, -1517.0, 0.9, 1.9]]:
		var p := Vector3(q[0], maxf(ground(q[0], q[1]), -3.0), q[1])
		solid_faces(F.crag(k, p + U_ * q[3] * 0.32, Vector3(q[2], q[3], q[2] * 0.85), q[0] * 0.7, Color("3a3239"), int(-q[0]), 0.5, 2))
	for q: Array in STONES:
		var size: Vector3 = q[2]
		solid_faces(F.crag(k, on_ground(q[0], q[1], size.y * 0.42), size, q[0] * 1.3, Color("403843"), int(-q[1]) + 7, -1000.0, 2))
	var half := STEP * N * 0.5
	for q: Array in [[Vector2(-half - 0.42, 0.9), SHELLWHITE], [Vector2(half + 0.42, -0.9), PEBBLE]]:     # two bowls of driftwood
		var c := HEART + (q[0] as Vector2)
		var at := on_ground(c.x, c.y, 0.03)
		k.lathe(at, PackedVector2Array([Vector2(0.16, 0.0), Vector2(0.25, 0.10), Vector2(0.27, 0.19), Vector2(0.235, 0.19), Vector2(0.20, 0.09), Vector2(0.002, 0.07)]), F.DRIFT, 14, F.WOOD)
		for e in 13:
			var a: float = e * 2.399
			var r := 0.19 * sqrt(e / 13.0)
			k.bead(at + Vector3(cos(a) * r, 0.15 + 0.05 * (1.0 - r * 4.0) + 0.02 * (e % 3), sin(a) * r), 0.062, 0.034, (q[1] as Color).lightened(0.06 * (e % 3)), F.WORN)
	F.drift(k, on_ground(HEART.x - 1.4, HEART.y + half + 0.75, 0.13), on_ground(HEART.x + 1.7, HEART.y + half + 0.95, 0.15), 0.15, 12)      # a log to sit on


# ---- in her presence -------------------------------------------------------------------------------------------------
func _pile(colour: Color, r: float, high: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = orb(r, high, 14, 6)
	mm.instance_count = N * N
	mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.55
	mat.rim_enabled = true
	mat.rim = 0.25
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.visibility_range_end = 90.0
	mi.custom_aabb = AABB(Vector3(HEART.x - 4, _lie[0].y - 2, HEART.y - 4), Vector3(8, 4, 8))
	near_root.add_child(mi)
	return mi


func wake() -> void:
	_pieces = [_pile(SHELLWHITE, 0.175, 0.13), _pile(PEBBLE, 0.170, 0.15)]
	_mark = MeshInstance3D.new()                             # a ring where hers would lie
	_mark.mesh = band(0.1925, 0.0225)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("ffe9b8")
	_mark.material_override = glow
	_mark.scale = Vector3(1, 0.35, 1)
	_mark.visible = false
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_root.add_child(_mark)
	_crab = near_root.get_node_or_null("crab")
	_load = near_root.get_node_or_null("load")
	if _load:
		_load.visible = false
	_put = hotspot(_lie[0], 0.62, "regions.ink_cove.put", _play, func() -> bool: return _aim >= 0)
	_talk = hotspot(_home() + U_ * 0.4, 1.0, "regions.ink_cove.ask", _ask, func() -> bool: return turn == HERS or turn == OVER)
	_stand(_home(), PI)
	_restore()
	guests("gulls", PackedVector2Array([Vector2(-1640, -1518), Vector2(-1601, -1516)]), 6.0, 18.5)


func sleep() -> void:
	_crab = null
	_load = null
	_mark = null
	_put = null
	_talk = null
	_pieces = [null, null]
	_aim = -1
	if turn == WALKS or turn == THINKS:                      # it finishes its move without her
		if _move >= 0 and board[_move] == 0:
			board[_move] = 2
		turn = HERS
		_keep()
	elif turn == WASH:
		_clear()


func begin() -> void:
	_restore()


func _home() -> Vector3:
	return on_ground(HEART.x + STEP * N * 0.5 + 0.25, HEART.y - 0.2, 0.03)


func _keep() -> void:
	var line := ""
	for v in board:
		line += str(v)
	state()["board"] = line


func _restore() -> void:
	var line := str(state().get("board", ""))
	board = Five.fresh()
	if line.length() == N * N:
		for i in N * N:
			board[i] = clampi(line.unicode_at(i) - 48, 0, 2)
	_five = Five.won(board)
	turn = HERS
	if not _five.is_empty() or Five.full(board):
		_clear()
	_draw()


func _clear() -> void:
	board = Five.fresh()
	_five = PackedInt32Array()
	turn = HERS
	_wash = 0.0
	_keep()
	_draw()


## The pieces as they lie. A wave takes them down the beach and under (k 0..1).
func _draw(k := 0.0) -> void:
	for side in 2:
		var mi: MultiMeshInstance3D = _pieces[side]
		if mi == null or not is_instance_valid(mi) or _lie.is_empty():
			continue
		var n := 0
		for i in N * N:
			if board[i] != side + 1:
				continue
			var late := clampf(k * 1.6 - 0.6 * (1.0 - float(i / N) / N), 0.0, 1.0)
			var p := _lie[i] + Vector3(sin(i * 7.7) * 0.6 * late, 0.075 - 0.05 * late, -2.6 * late * late)
			if late > 0.0:
				p.y = ground(p.x, p.z) + 0.07 - 0.10 * late
			var s := 1.0 - smoothstep(0.55, 1.0, late)
			mi.multimesh.set_instance_transform(n, Transform3D(Basis(U_, i * 1.3).scaled(Vector3(1.0, 0.8, 0.92) * maxf(s, 0.001)), p))
			n += 1
		mi.multimesh.visible_instance_count = n


func _stand(at: Vector3, yaw: float) -> void:
	if _crab:
		_crab.transform = Transform3D(Basis(U_, yaw), at)


func _play() -> void:
	if turn != HERS or _aim < 0 or board[_aim] != 0:
		return
	var P = G.sys("player")
	if P:
		P.act("pickup")
	board[_aim] = 1
	sound("hit_wood", _lie[_aim], 0.35, 1.5, 0.15)
	_aim = -1
	_draw()
	_after(1)


func _after(who: int) -> void:
	_five = Five.won(board)
	if not _five.is_empty():
		_end(who)
	elif Five.full(board):
		_end(0)
	elif who == 1:
		turn = THINKS
		_t = randf_range(0.5, 1.1)
		_move = Five.think(board, 2, _care(), rng)
	else:
		turn = HERS
	_keep()


## How well the crab looks: it learns with every game it loses.
func _care() -> float:
	return clampf(0.42 + 0.07 * float(state().get("wins", 0)), 0.0, 0.90)


func _end(who: int) -> void:
	turn = OVER
	_t = 0.0
	_joy = 0.0
	var st := state()
	if who == 1:
		st["wins"] = int(st.get("wins", 0)) + 1
		say("win%d" % mini(int(st.wins) - 1, 2), {}, 6.0)
		if int(st.wins) == 1:
			done()
		var fx = G.sys("fx")
		for q in _five.size():
			if fx:
				fx.burst("moon_motes", _lie[_five[q]] + U_ * 0.2, {})
			sound("crystal_chime", _lie[_five[q]], 0.5, 1.0 + 0.125 * q, 0.10 * q)
	elif who == 2:
		st["lost"] = int(st.get("lost", 0)) + 1
		say("lose%d" % (int(st.lost) % 2), {}, 6.0)
	else:
		say("even", {}, 5.0)


func _ask() -> void:
	var P = G.sys("player")
	if P:
		P.act("interact")
	if turn == OVER:
		_t = 99.0
		return
	var empty := board.count(0) == N * N
	say("rules" if empty else "count", {"n": int(state().get("wins", 0)), "m": int(state().get("lost", 0))}, 7.0)


func tick(dt: float, her: Vector3) -> void:
	if _crab == null or _lie.is_empty():
		return
	_show_t += dt
	match turn:
		HERS:
			if _show_t > 0.08:
				_show_t = 0.0
				var P = G.sys("player")
				var best := -1
				if P and not P.on_broom and absf(her.x - HEART.x) < 3.4 and absf(her.z - HEART.y) < 3.4:
					var f := her + Vector3(sin(P.yaw), 0, cos(P.yaw)) * 0.42      # the point before her feet
					var i := clampi(roundi((f.x - HEART.x) / STEP + (N - 1) * 0.5), 0, N - 1) + N * clampi(roundi((f.z - HEART.y) / STEP + (N - 1) * 0.5), 0, N - 1)
					if board[i] == 0 and Vector2(f.x - _lie[i].x, f.z - _lie[i].z).length() < 0.62:
						best = i
				if best != _aim:
					_aim = best
					_mark.visible = best >= 0
					if best >= 0:
						_mark.position = _lie[best] + U_ * 0.06
						if _put:
							_put.o.pos = _lie[best] + U_ * 0.1
			_sway(dt)
		THINKS:
			_mark.visible = false
			_t -= dt
			_sway(dt * 2.0)
			if _t < 0.0:
				turn = WALKS
				_t = 0.0
				_from = _crab.position
				_to = _lie[_move] + Vector3(0.24, 0.02, 0.0)
				if _load:
					_load.visible = true
		WALKS:
			var long := maxf(_from.distance_to(_to), 0.2)
			_t += dt * 2.3 / long
			var u := minf(_t, 1.0)
			var p := _from.lerp(_to, u)
			p.y = ground(p.x, p.z) + 0.045 + 0.012 * absf(sin(_t * long * 26.0))
			_stand(p, atan2(-(_to.z - _from.z), _to.x - _from.x) + 0.05 * sin(_t * long * 26.0))
			if _load:
				_load.position = p + U_ * 0.36
			if u >= 1.0:
				if _load:
					_load.visible = false
				if board[_move] == 0:
					board[_move] = 2
				sound("hit_wood", _lie[_move], 0.35, 1.15)
				_draw()
				_move = -1
				if _talk:
					_talk.o.pos = p + U_ * 0.4
				_after(2)
		OVER:
			_t += dt
			_joy += dt
			var home := _crab.position                       # it dances, whoever has won
			home.y = ground(home.x, home.z) + 0.045 + 0.10 * absf(sin(_joy * 7.0))
			_stand(home, 0.7 * sin(_joy * 3.5))
			if _t > 6.0:
				turn = WASH
				_wash = 0.0
				sound("splash_big", Vector3(HEART.x, 1.0, HEART.y - 5.0), 0.5, 0.8)
				say("wash", {}, 4.6)
		WASH:
			_wash += dt / 2.4
			_draw(_wash)
			if _wash >= 1.0:
				_clear()


func _sway(dt: float) -> void:
	_joy += dt
	var p := _crab.position
	p.y = ground(p.x, p.z) + 0.045
	_stand(p, _crab.rotation.y + 0.10 * dt * sin(_joy * 1.3))
