extends "res://systems/regions/shore.gd"
## Seal Cove on the north coast: six seals asleep on the sand and an old one on watch. When it lifts its head, a person
## who keeps still is a stone to it. Whoever gets close that way and sits down is looked at from very near, by the pup.
## Learnt from Blakeney Point in Norfolk and the Farne Islands.

const F := Forms
const U_ := Vector3.UP
const LIE := [[-0.17, 8.0, 0.3, 1.0], [-0.115, 6.2, -0.5, 0.92], [-0.055, 8.6, 0.15, 1.08], [0.005, 6.6, 0.8, 0.95], [0.055, 9.0, -0.25, 1.0], [-0.03, 4.4, 2.2, 0.62], [-0.075, 11.4, 1.1, 1.18]]
const PUP := 5
const USED := Vector2(-0.30, 0.34)      # the part of the beach things stand on (tests)
const WATCH := 6                # the old one, on the landward side
const HIDES := [Color("a8a09b"), Color("b8ab99"), Color("978d86"), Color("c6baaa"), Color("9f958c"), Color("f0e8d9"), Color("8b817b")]
const HEARS := 34.0             # m
const CLOSE := 6.5
const LOOK := Vector2(1.6, 2.4) # s it keeps its head up
const REST := Vector2(2.6, 4.8) # s between

var _t := 0.0
var _phase := 0.0
var _up := false
var _warn := 0.0                # s she has moved while it looked
var _gone := -1.0               # s since they went into the water
var _sit := 0.0
var _calm := false              # they have got used to her on this visit
var _heads := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _heart := Vector3.ZERO


func far() -> void:
	measure()


func near() -> void:
	measure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	wrack(rng, 520, 15.0)
	var k = part("rocks", {"to": 560.0})
	var rocks: Array = []
	for i in 17:                                             # a skerry in the shallows, slabs along the left side
		var u := rng.randf_range(0.14, 0.30) if i < 9 else rng.randf_range(-0.36, -0.25)
		var v := rng.randf_range(-16.0, -4.0) if i < 9 else rng.randf_range(-5.0, 7.0)
		var p := beach(u, v)
		var s := rng.randf_range(0.7, 2.1)
		p.y = maxf(W.height_at(p.x, p.z), -1.1) + s * 0.16
		rocks.append(F.crag(k, p, Vector3(s * 1.4, s * 0.62, s), rng.randf() * TAU, Color("a7a9aa").darkened(rng.randf_range(-0.06, 0.12)), 20 + i, 0.45))
	for f: PackedVector3Array in rocks:
		solid_faces(f)
	for i in LIE.size():
		var s: float = LIE[i][3]
		k = part("body%d" % i, {"to": 190.0})
		_body_of(k, s, HIDES[i], i)
		k = part("head%d" % i, {"to": 190.0})
		_head_of(k, s, HIDES[i], i)


## Belly on the sand, nose along +z: the trunk to the shoulders. The head is its own part, hung at the neck.
func _body_of(k, s: float, col: Color, seed: int) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var cols := []
	var bend := 0.24 * sin(seed * 2.1)
	var girth := [0.05, 0.13, 0.23, 0.31, 0.36, 0.365, 0.33, 0.27, 0.20]
	for i in girth.size():
		var u: float = i / float(girth.size() - 1)
		path.append(Vector3(bend * sin(u * 2.6) * 0.5, float(girth[i]) * 0.80 - 0.02, lerpf(-0.98, 0.52, u)) * s)
		radii.append(Vector2(float(girth[i]), float(girth[i]) * 0.84) * s)
		cols.append(col.darkened(0.05 + 0.07 * sin(i * 2.3 + seed)))
	F.tube(k, path, radii, cols, F.WORN, 14)
	for i in 16:                                             # its spots
		var a := i * 2.39996 + seed
		var u := 0.25 + 0.6 * fposmod(i * 0.618, 1.0)
		var r := lerpf(0.30, 0.22, absf(u - 0.5) * 2.0)
		var d := Vector3(cos(a) * 0.9, absf(sin(a)) * 0.9 + 0.1, 0.0).normalized()
		var p := Vector3(bend * sin(u * 2.6) * 0.5, r * 0.98, lerpf(-0.98, 0.52, u))
		k.lathe((p + Vector3(d.x, d.y * 0.84, 0) * (r + 0.055)) * s, PackedVector2Array([Vector2(0.05 * s, -0.012), Vector2(0.004, 0.008)]), col.darkened(0.30), 6, F.WORN, k.axis_basis(d))
	for x in [-1.0, 1.0]:
		k.lathe(Vector3(x * 0.30, 0.11, 0.24) * s, F._scaled([Vector2(0.004, -0.03), Vector2(0.10, 0.02), Vector2(0.075, 0.18), Vector2(0.004, 0.28)], s), col.darkened(0.14), 8, F.WORN, Basis(U_, x * 0.5) * Basis(Vector3.BACK, -x * 1.75) * Basis().scaled(Vector3(0.42, 1.0, 1.0)))
		k.lathe(Vector3(x * 0.05, 0.10, -0.98) * s, F._scaled([Vector2(0.03, -0.02), Vector2(0.065, 0.10), Vector2(0.10, 0.20), Vector2(0.004, 0.27)], s), col.darkened(0.12), 7, F.WORN, Basis(U_, x * 0.32) * Basis(Vector3.RIGHT, -1.62) * Basis().scaled(Vector3(1.0, 1.0, 0.35)))


func _head_of(k, s: float, col: Color, seed: int) -> void:
	var path := PackedVector3Array([Vector3(0, 0.0, -0.06), Vector3(0, 0.03, 0.10), Vector3(0, 0.05, 0.22), Vector3(0, 0.05, 0.33), Vector3(0, 0.025, 0.42), Vector3(0, 0.012, 0.475)])
	var radii := PackedVector2Array([Vector2(0.20, 0.17), Vector2(0.165, 0.150), Vector2(0.150, 0.140), Vector2(0.128, 0.118), Vector2(0.078, 0.066), Vector2(0.024, 0.020)])
	for i in path.size():
		path[i] *= s
		radii[i] *= s
	F.tube(k, path, radii, [col.darkened(0.06), col, col, col.lightened(0.05), col.lightened(0.12), col.darkened(0.2)], F.WORN, 14)
	k.bead(Vector3(0, 0.040, 0.478) * s, 0.028 * s, 0.022 * s, Color("2a2430"))
	for x in [-1.0, 1.0]:
		k.bead(Vector3(x * 0.082, 0.108, 0.335) * s, 0.031 * s, 0.034 * s, Color("17131c"), 4)
		k.bead(Vector3(x * 0.093, 0.124, 0.352) * s, 0.008 * s, 0.009 * s, Color("ffffff"))
		k.bead(Vector3(x * 0.036, 0.010, 0.448) * s, 0.040 * s, 0.032 * s, col.lightened(0.18), F.WORN)
		for j in 4:
			var from := Vector3(x * 0.055, 0.012 - 0.010 * j, 0.462) * s
			k.beam(from, from + Vector3(x * (0.13 + 0.01 * j), 0.03 - 0.028 * j, 0.03) * s, 0.0035 * s, Color("f3ece0"))


func wake() -> void:
	_rng.seed = 7
	_heads.resize(LIE.size())
	_heads.fill(0.0)
	_heart = beach(-0.05, 7.4)
	_gone = -1.0
	_warn = 0.0
	_sit = 0.0
	_calm = false
	_up = false
	_phase = 3.0
	hotspot(_heart, CLOSE + 1.0, "regions.silver_cove.sit", _sit_down, func(): return _gone < 0.0 and _sit <= 0.0)
	guests("gulls", PackedVector2Array([flat(0.22, 5.0), flat(-0.4, 9.0)]), 5.5, 19.0)


func _sit_down() -> void:
	_sit = 0.01
	var P = G.sys("player")
	if P:
		P.act("sit_ground")


## Everything they do: 0 on the sand, 1 in the water.
func _place(i: int, away: float) -> void:
	var body: Node3D = near_root.get_node_or_null("body%d" % i)
	var head: Node3D = near_root.get_node_or_null("head%d" % i)
	if body == null or head == null:
		return
	var u: float = LIE[i][0]
	var v := lerpf(LIE[i][1], -13.0 - 2.0 * (i % 3), away)
	var pup := 0.0
	if i == PUP and _sit > 2.0 and _gone < 0.0:             # it comes to see what this is
		pup = smoothstep(2.0, 7.0, _sit)
	var p := beach(u, v)
	var wet := smoothstep(0.02, -0.7, W.height_at(p.x, p.z))
	p.y = lerpf(p.y, -0.34 + 0.06 * sin(_t * 1.1 + i), wet)
	var yaw: float = seaward() + float(LIE[i][2])
	if away > 0.0 and away < 1.0:
		yaw = lerp_angle(yaw, seaward(), smoothstep(0.0, 0.12, away))
	elif away >= 1.0:
		yaw = landward() + 0.3 * sin(_t * 0.4 + i)
	if pup > 0.0:
		var P = G.sys("player")
		var her: Vector3 = P.pos if P else _heart
		var d := Vector2(her.x - p.x, her.z - p.z)
		var stop := maxf(d.length() - 1.15, 0.0)
		var q := Vector2(p.x, p.z) + d.normalized() * stop * pup
		p = Vector3(q.x, ground(q.x, q.y), q.y)
		yaw = lerp_angle(yaw, atan2(d.x, d.y), smoothstep(0.0, 0.25, pup))
	var hop := 0.0
	if (away > 0.0 and away < 1.0 and wet < 0.5) or (pup > 0.0 and pup < 1.0):
		hop = absf(sin(_t * 7.0 + i))
	var b := lie(p, yaw, 0.9 * (1.0 - wet)) * Basis(Vector3.RIGHT, -0.12 * hop)
	var breath := 1.0 + 0.012 * sin(_t * 1.4 + i * 1.9)
	body.transform = Transform3D(b.scaled_local(Vector3(breath, breath, 1.0)), p + b.y * 0.05 * hop)
	var s: float = LIE[i][3]
	var lift := clampf(_heads[i] + (0.75 if away >= 1.0 else 0.0) + (0.55 if pup > 0.0 else 0.0), 0.0, 1.0)
	var look := 0.0
	if lift > 0.05:
		look = 0.5 * sin(_t * 0.9 + i * 2.0) * (1.0 if i != WATCH else 0.35)
	var hb := Basis(U_, look * lift) * Basis(Vector3.RIGHT, lerpf(0.16, -0.62, lift))
	head.transform = body.transform * Transform3D(hb, Vector3(0.10 * sin(i * 2.1) * 0.5, lerpf(0.16, 0.30, lift), 0.52) * s)


func tick(dt: float, her: Vector3) -> void:
	var d := her.distance_to(_heart)
	if d > 170.0:
		return
	_t += dt
	var P = G.sys("player")
	var pace: float = P.speed if P else 0.0
	if _gone < 0.0:
		_phase -= dt
		if _phase <= 0.0:
			_up = not _up
			var span := LOOK if _up else REST
			_phase = _rng.randf_range(span.x, span.y)
			if _up and d < HEARS + 12.0 and not _calm:
				sound("step_stone", _heart, 0.12, 2.2)
		var hears: bool = d < HEARS and not _calm
		if hears and (P.on_broom if P else false) and d < 20.0:
			_warn += dt * 2.0
		elif hears and pace > 6.4:                             # a sprint is heard with the head down, too
			_warn += dt * 0.8
		elif hears and _up and _phase < LOOK.y - 0.45 and pace > 0.5:
			_warn += dt * 1.6
		else:
			_warn = maxf(0.0, _warn - dt * 0.35)
		if _warn > 0.85:
			_warn = 0.0
			_sit = 0.0
			_gone = 0.0
			say("away")
			sound("splash_big", beach(-0.05, -4.0), 0.5, 1.1, 1.6)
	else:
		_gone += dt
		if _gone > 26.0 and (d > 26.0 or pace < 0.5) or _gone > 70.0:
			_gone = -8.0                                     # they come out again: from here up to -1
	if _gone < -1.0:
		_gone += dt
		if _gone >= -1.0:
			_gone = -1.0
	if _sit > 0.0:
		if pace > 0.6 or _gone >= 0.0:
			_sit = 0.0
		else:
			_sit += dt
			if _sit > 6.5 and not _calm:
				_calm = true
				say("done")
				sound("ui_chime", _heart, 0.4)
				done()
	for i in LIE.size():
		var want := 0.0
		if i == WATCH and _up:
			want = 1.0
		elif _warn > 0.25:
			want = 0.6 + 0.4 * sin(i * 3.0)
		_heads[i] = move_toward(_heads[i], want, dt * 3.2)
		var away := 0.0
		if _gone >= 0.0:
			away = smoothstep(0.0, 6.0, _gone - 0.35 * i)
		elif _gone < -1.0:
			away = 1.0 - smoothstep(-8.0, -1.2, _gone)
		_place(i, away)
