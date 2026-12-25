extends RefCounted
## The sand sledge: two runners, a deck and a leaf of canvas, her broom laid in its forks. Dunes give it its way: it
## slides down them, the wind at its back carries it up the next, over a sharp crest it leaves the ground, and what is
## fast enough skims the rain water like a flat stone. (systems/regions/places/white_combs.gd sets it out and times it.)
##
## It takes the reins of the broom (systems/player/broom.gd `reins`): she stays in her riding seat and state, only what
## moves her is this file. Steer with left and right, forward sheets the sail in, back brakes, the jump key hops, the broom
## key or a stop on the sand ends the ride. Speeds stay below the broom's own cruise on average: no short cut.

const Kit := preload("res://systems/world/wonder_mesh.gd")
const Forms := preload("res://systems/regions/forms.gd")
const PULL := 13.0                       # m/s2 down
const WIND := Vector2(0.8645, 0.5026)    # where the island's wind goes (mv_wind.xy)
const DECK := 0.42                       # her feet over the sand (Broom.CLEAR)
const HOP := 4.6
const SINK := 4.2                        # m/s: slower than this over water it goes under

var G
var P
var W
var level := 4.6                         # the rain water's
var riding := false
var speed := 0.0
var in_air := false
var air_t := 0.0
var on_water := false
var slip := 0.0                          # how hard the runners scrape sideways, 0..1
var distance := 0.0
var time := 0.0
var leaps := 0
var longest := 0.0
var slope := Vector3.UP
var puff: Callable                       # (what: String, at: Vector3, k: float): "land", "splash", "hop", "gust"
var _v := Vector3.ZERO
var _at := Vector3.ZERO                  # where the runners stand
var _heading := 0.0
var _still := 0.0
var _node: Node3D
var _sail: MeshInstance3D
var _fill := 0.0
var _swing := 0.0
var _tack := 1.0
var _gust := 0.0
var _hop := 0.0


func _init(game, player, world) -> void:
	G = game
	P = player
	W = world


## Lifts her onto the sledge standing at `at`, looking along `yaw`.
func board(at: Vector3, yaw: float, into: Node3D, wood: Material, canvas: Material) -> bool:
	if riding or P.dead:
		return false
	if P.on_broom:
		P.dismount_broom("ground")
	P.teleport(at + Vector3.UP * 0.05)
	P.yaw = yaw
	if not P.mount_broom():
		return false
	var b = P.broom
	b.reins = steer
	b.launch = false
	b.flight_t = 1.0
	b.heading = yaw
	b.course = yaw
	_heading = yaw
	_at = Vector3(at.x, W.height_at(at.x, at.z), at.z)
	slope = _normal(_at, false)
	P.set_pos(_at + slope * DECK)
	P._cur_pos = P.pos
	P._prev_pos = P.pos
	_v = Vector3(sin(yaw), 0, cos(yaw)) * 2.0
	riding = true
	in_air = false
	on_water = false
	distance = 0.0
	time = 0.0
	leaps = 0
	longest = 0.0
	_still = 0.0
	_gust = 0.0
	if _node == null:
		_build(wood, canvas)
		into.add_child(_node)
	_node.visible = true
	place(0.0)
	return true


## A push from a gate or a gust: m/s along the way she is going.
func push(k: float) -> void:
	_gust = minf(_gust + k, 9.0)


func stop(reason := "ground") -> void:
	if not riding:
		return
	riding = false
	if P.broom.active:
		P.broom.reins = Callable()
		P.dismount_broom(reason)
	if _node:
		_node.visible = false


## One physics tick in the broom's stead. Returns what Broom.fly returns.
func steer(dt: float, inp: Dictionary) -> String:
	var b = P.broom
	if b.braking:                                         # the broom key
		stop("ground")
		return "landed"
	time += dt
	var p := _at
	var bed: float = W.height_at(p.x, p.z)
	var wet: bool = bed < level - 0.05 and P.world_is_water(p.x, p.z)
	var floor_y: float = P.water_surface_at(p.x, p.z) if wet else bed
	on_water = wet and not in_air
	var flat := Vector2(_v.x, _v.z)
	speed = flat.length()
	# the nose: the keys turn it and take the view along; without them it comes round to where she looks
	var cam = G.sys("camera")
	var turn := -float(inp.mx) * (1.95 - 0.028 * speed)
	if absf(inp.mx) < 0.05 and cam and G.mode == "play":
		turn = clampf(angle_difference(_heading, cam.yaw + PI) * 3.0, -1.5, 1.5)
	elif cam:
		cam.yaw += turn * dt * 0.9
	turn *= 0.35 if in_air else 1.0
	b.yaw_rate = lerpf(b.yaw_rate, turn, 1.0 - exp(-7.0 * dt))
	_heading += b.yaw_rate * dt
	var f := Vector2(sin(_heading), cos(_heading))
	var n := _normal(p, wet) if not in_air else Vector3.UP
	if not in_air:
		# down the slope
		flat += Vector2(n.x, n.z) * n.y * PULL * dt
		# the sail
		var along := flat.dot(f)
		var sheet := 1.0 if inp.my >= 0.0 else 0.0
		var drive := 4.7 * maxf(0.12, f.dot(WIND)) * maxf(0.0, 1.0 - along / 26.0) * sheet * (1.12 if inp.my > 0.0 else 1.0)
		var give := minf(_gust, 14.0 * dt)
		_gust -= give
		flat += f * (drive * dt + give)
		# sand and water hold it back, the brake too
		var s := flat.length()
		var drag := 1.5 + 0.010 * s * s if wet else 0.35 + 0.0035 * s * s
		if inp.my < 0.0:
			drag += 7.5
		flat *= maxf(0.0, 1.0 - drag * dt / maxf(s, 0.01))
		# the runners bite
		var side := flat.x * f.y - flat.y * f.x
		var bite := side * (1.0 - exp(-(2.0 if wet else 4.0) * dt))
		flat -= Vector2(f.y, -f.x) * bite
		slip = lerpf(slip, clampf(absf(side) / 5.0, 0.0, 1.0), 1.0 - exp(-8.0 * dt))
	else:
		_v.y -= PULL * 1.05 * dt
		air_t += dt
		slip = 0.0
	_hop = maxf(0.0, _hop - dt)
	if not in_air and (inp.up or false) and _hop <= 0.0:
		_hop = 0.7
		_leave(maxf(_v.y, 0.0) + HOP)
		_tell("hop", p, 0.6)
	# move her: the body sweeps against whatever stands in the sand
	var want := Vector3(flat.x, 0.0, flat.y)
	var from: Vector3 = P.pos
	P.vel = want
	P.move_body(want, 0.0)
	if P.body.is_on_wall():
		for i in P.body.get_slide_collision_count():
			want = P.broom.slide_velocity(want, P.body.get_slide_collision(i).get_normal())
		if want.length() < speed * 0.55:
			_tell("land", p, 0.5)
	_v.x = want.x
	_v.z = want.z
	var q := Vector3(p.x + P.pos.x - from.x, p.y, p.z + P.pos.z - from.z)
	var bed1: float = W.height_at(q.x, q.z)
	var wet1: bool = bed1 < level - 0.05 and P.world_is_water(q.x, q.z)
	var g1: float = P.water_surface_at(q.x, q.z) if wet1 else bed1
	if in_air:
		q.y += _v.y * dt
		if q.y <= g1:
			q.y = g1
			_touch(q, wet1, dt)
	else:
		var rise := (g1 - p.y) / maxf(dt, 0.001)
		var free := _v.y - PULL * 1.05 * dt
		if rise < free - 0.6 and p.y + free * dt > g1 + 0.02 and speed > 5.0:
			_leave(free)                                  # the crest falls away under it
			q.y = p.y + free * dt
		else:
			_v.y = clampf(rise, -22.0, 14.0)
			q.y = g1
	_at = q
	slope = slope.lerp(n, 1.0 - exp(-(4.0 if in_air else 10.0) * dt)).normalized()
	P.set_pos(q + slope * DECK)
	var went := Vector2(q.x - p.x, q.z - p.z).length()
	distance += went
	speed = Vector2(_v.x, _v.z).length()
	# what the rest of the game reads off a flying broom
	b.heading = _heading
	b.course = _heading
	b.speed = speed
	b.strafe = 0.0
	b.vy = _v.y
	b.look = clampf(b.yaw_rate * 0.4, -0.6, 0.6)
	var ahead := Vector3(f.x, 0, f.y)
	var right := Vector3(-f.y, 0, f.x)
	b.pitch = lerpf(b.pitch, clampf(asin(clampf(slope.dot(ahead), -0.7, 0.7)) + (-0.10 if in_air and _v.y > 0.0 else 0.0), -0.6, 0.6), 1.0 - exp(-14.0 * dt))
	b.bank = lerpf(b.bank, clampf(asin(clampf(slope.dot(right), -0.6, 0.6)) - b.yaw_rate * speed * 0.016, -0.6, 0.6), 1.0 - exp(-10.0 * dt))
	P.yaw = _heading
	P.speed = speed
	P.vel = _v
	# the end: the broom key, too slow over water, or stood still on the sand
	if wet1 and not in_air and speed < SINK:
		stop("water")
		return "landed"
	_still = _still + dt if speed < 0.7 and time > 2.0 else 0.0
	if _still > 0.8:
		stop("ground")
		return "landed"
	return "fly"


func _normal(p: Vector3, wet: bool) -> Vector3:
	if wet:
		return Vector3.UP
	var e := 1.3
	return Vector3(W.height_at(p.x - e, p.z) - W.height_at(p.x + e, p.z), 2.0 * e, W.height_at(p.x, p.z - e) - W.height_at(p.x, p.z + e)).normalized()


func _leave(up: float) -> void:
	in_air = true
	air_t = 0.0
	_v.y = up


func _touch(at: Vector3, wet: bool, _dt: float) -> void:
	in_air = false
	if air_t > 0.35:
		leaps += 1
		longest = maxf(longest, air_t)
	var hard := clampf(-_v.y / 12.0, 0.0, 1.0)
	if wet:
		_tell("splash", at, maxf(0.35, hard))
		# a fast sledge bounces off the water once or twice
		if speed > 9.0 and _v.y < -3.5:
			_leave(-_v.y * 0.34)
			return
	elif air_t > 0.2:
		_tell("land", at, maxf(0.3, hard))
		var cam = G.sys("camera")
		if cam and hard > 0.45:
			cam.fov_kick(0.25)
	# what was falling into the slope runs on along it: a lee that is met well gives speed, a rise takes it
	var n := _normal(at, wet)
	var into := _v.dot(n)
	if into < 0.0:
		_v -= n * into


func _tell(what: String, at: Vector3, k: float) -> void:
	if puff.is_valid():
		puff.call(what, at, k)


## Every drawn frame: the sledge under her, its sail.
func place(dt: float) -> void:
	if _node == null or not riding:
		return
	var b = P.broom
	var f := Vector2(sin(b.heading), cos(b.heading))
	var astern := f.dot(WIND)
	_fill = lerpf(_fill, clampf(0.35 + 0.65 * astern + _gust * 0.1, 0.12, 1.0), 1.0 - exp(-3.0 * dt))
	# it stands out on the side away from the wind, the wider the more the wind comes from behind; at a gybe it goes over
	var side := f.x * WIND.y - f.y * WIND.x
	if absf(side) > 0.10:
		_tack = signf(side)
	_swing = lerpf(_swing, _tack * lerpf(0.55, 1.22, clampf(0.5 + 0.5 * astern, 0.0, 1.0)) - b.yaw_rate * 0.10, 1.0 - exp(-4.0 * dt))
	var lie := Basis(Vector3.UP, P.yaw) * Basis.from_euler(Vector3(P.pitch, 0.0, P.bank))     # as the player draws her
	_node.transform = Transform3D(lie, P.visual_pos - lie.y * DECK)
	_sail.rotation.y = _swing
	_sail.set_instance_shader_parameter("fill", _fill * clampf(_swing * 3.0, -1.0, 1.0))


# ---- its make --------------------------------------------------------------------------------------------------------
func _build(wood: Material, canvas: Material) -> void:
	_node = Node3D.new()
	_node.name = "sand_sledge"
	_node.top_level = true
	var k = Kit.new()
	k.rng.seed = 41
	sledge(k, Transform3D.IDENTITY, true)
	var hull := MeshInstance3D.new()
	hull.mesh = k.build()
	hull.material_override = wood
	_node.add_child(hull)
	_sail = MeshInstance3D.new()
	_sail.mesh = sail_mesh()
	_sail.material_override = canvas
	_sail.position = MAST
	_node.add_child(_sail)


const MAST := Vector3(0.0, 0.16, 0.92)
const ASH := Color("b98f5e")
const TAR := Color("5d4636")


## The sledge into a kit, standing at xf (looking along +z).
static func sledge(k, xf: Transform3D, forks := true) -> void:
	var t := func(v: Vector3) -> Vector3: return xf * v
	for s: float in [-1.0, 1.0]:
		var line := PackedVector3Array()
		var wide := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 15:
			var u := i / 14.0
			var z := lerpf(-1.55, 1.75, u)
			var up := 0.045 + 0.62 * pow(clampf((u - 0.72) / 0.28, 0.0, 1.0), 1.8) + 0.10 * pow(clampf((0.1 - u) / 0.1, 0.0, 1.0), 2.0)
			line.append(t.call(Vector3(s * (0.46 - 0.05 * u), up, z)))
			wide.append(Vector2(0.045, 0.028))
			cols.append(ASH.lerp(TAR, 0.35 if i % 2 else 0.2))
		Forms.tube(k, line, wide, cols, Forms.WOOD, 6, 0.2)
		# posts and the rail over them
		for z: float in [-1.05, -0.25, 0.6]:
			k.limb(t.call(Vector3(s * 0.45, 0.05, z)), t.call(Vector3(s * 0.42, 0.18, z)), t.call(Vector3(s * 0.38, 0.29, z)), 0.026, 0.02, 5, TAR)
		k.limb(t.call(Vector3(s * 0.38, 0.3, -1.3)), t.call(Vector3(s * 0.385, 0.31, -0.2)), t.call(Vector3(s * 0.33, 0.33, 0.95)), 0.028, 0.02, 6, ASH)
		k.limb(t.call(Vector3(s * 0.33, 0.33, 0.95)), t.call(Vector3(s * 0.36, 0.44, 1.35)), t.call(Vector3(s * 0.40, 0.62, 1.70)), 0.02, 0.016, 5, ASH)
	var b := xf.basis
	for i in 9:                                                     # the deck
		var z := -1.2 + i * 0.235
		var w := 0.84 - 0.02 * absf(i - 4.0) + 0.03 * sin(i * 2.3)
		k.block(t.call(Vector3(0.012 * sin(i * 1.7), 0.335, z)), Vector3(w, 0.028, 0.17), ASH.lerp(TAR, 0.12 + 0.2 * absf(sin(i * 3.1))), b, Forms.WOOD)
	k.beam(t.call(Vector3(-0.42, 0.60, 1.66)), t.call(Vector3(0.42, 0.60, 1.66)), 0.05, TAR, Forms.WOOD, 0.05)
	for s: float in [-1.0, 1.0]:                                      # lashings
		k.hoop(t.call(Vector3(s * 0.40, 0.58, 1.655)), 0.045, 0.012, Forms.ROPE_PALE, b * Basis(Vector3.UP, PI * 0.5), 8, 0)
		k.hoop(t.call(Vector3(s * 0.385, 0.31, -0.2)), 0.045, 0.012, Forms.ROPE_PALE, b * Basis(Vector3.RIGHT, PI * 0.5), 8, 0)
	if forks:                                                       # the two forks that hold her broom
		for z: float in [-0.75, 0.62]:
			k.limb(t.call(Vector3(0, 0.33, z)), t.call(Vector3(0, 0.50, z)), t.call(Vector3(0, 0.66, z)), 0.03, 0.026, 6, TAR)
			for s: float in [-1.0, 1.0]:
				k.limb(t.call(Vector3(0, 0.65, z)), t.call(Vector3(s * 0.055, 0.71, z)), t.call(Vector3(s * 0.06, 0.80, z)), 0.02, 0.013, 5, TAR)
	# the mast: a thin ash pole that rakes back a little, its step and two stays
	var foot := MAST
	k.block(t.call(foot + Vector3(0, 0.2, 0)), Vector3(0.16, 0.08, 0.16), TAR, b, Forms.WOOD)
	var pole := PackedVector3Array()
	var girth := PackedVector2Array()
	var tint := PackedColorArray()
	for i in 9:
		var u := i / 8.0
		pole.append(t.call(foot + Vector3(0, 3.35 * u, -0.30 * u * u)))
		girth.append(Vector2.ONE * lerpf(0.036, 0.014, u))
		tint.append(ASH)
	Forms.tube(k, pole, girth, tint, Forms.WOOD, 6, 0.1)
	for s: float in [-1.0, 1.0]:
		k.cord(PackedVector3Array([t.call(foot + Vector3(0, 2.75, -0.20)), t.call(Vector3(s * 0.40, 0.34, 0.35))]), 0.006, Forms.ROPE_PALE, 0, 3)


## The canvas: a leaf on its mast, foot along the deck. UV: x from the mast to the leech, y from foot to head;
## render/sand_sail.gdshader lets it fill.
static func sail_mesh() -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var tri := PackedInt32Array()
	var nu := 10
	var nv := 16
	for j in nv + 1:
		var v := float(j) / nv
		var wide := 1.72 * pow(sin(PI * clampf(0.12 + 0.86 * v, 0.0, 1.0)), 0.8) * (1.0 - 0.28 * v)
		for i in nu + 1:
			var u := float(i) / nu
			var y := 0.62 + 2.55 * v - 0.16 * sin(PI * u) * (1.0 - v)
			p.append(Vector3(0.0, y, -0.30 * pow((y) / 3.35, 2.0) - wide * u))
			n.append(Vector3.RIGHT)
			uv.append(Vector2(u, v))
			if i and j:
				var a := (j - 1) * (nu + 1) + i - 1
				var b := a + nu + 1
				tri.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
