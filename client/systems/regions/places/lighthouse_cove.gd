extends "res://systems/regions/shore.gd"
## Tidepool Cove, under the lighthouse: five basins in the rock that keep a little of the sea when it goes, and in one of
## them a hermit crab who lives in a brass thimble and rings with every step. Three empty shells lie along the beach.
## Learnt from Botanical Beach (Vancouver Island) and Yaquina Head: round pools in a shelf, pink crust, green anemones.

const F := Forms
const POOLS := [[-0.44, 5.5, 1.75, 3], [-0.33, 9.5, 1.25, 8], [-0.24, 4.6, 2.25, 11], [-0.12, 8.6, 1.45, 17], [-0.03, 4.8, 1.9, 29]]
const HOME := 2                 # the pool the crab lives by
const SHELLS_AT := [["whelk", 0.11, 6.5], ["moon", -0.56, 7.5], ["turret", -0.34, 18.5]]
const ROCK := Color("aaa396")

var levels: Array = []
var bowls: Array = []
var crab_at := Vector3.ZERO
var held := ""
var _t := 0.0
var _try := -1.0                # s since a shell was put down beside it
var _what := ""


func _home() -> String:
	return str(state().get("home", "thimble"))


func _spot(name_: String) -> Vector3:
	for s: Array in SHELLS_AT:
		if s[0] == name_:
			return beach(s[1], s[2])
	return Vector3.ZERO


func far() -> void:
	measure()


func near() -> void:
	measure()
	levels.clear()
	bowls.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	wrack(rng, 620, 16.0)
	var k = part("rocks", {"to": 520.0})
	for q: Array in POOLS:
		var at := beach(q[0], q[1])
		var got := F.basin(k, at, q[2], q[3], 0.34)
		levels.append([at, got[0], q[2], got[2]])
		bowls.append(got[1])
	for i in 26:                                             # boulders between them and out into the water
		var u := rng.randf_range(-0.50, 0.04)
		var v := rng.randf_range(-9.0, 13.0)
		var at := beach(u, v)
		var clear := true
		for l: Array in levels:
			if Vector2(at.x - l[0].x, at.z - l[0].z).length() < float(l[2]) * 1.35:
				clear = false
		if not clear:
			continue
		var s := rng.randf_range(0.35, 1.05) * (1.35 if v < 0.0 else 1.0)
		var deep: float = W.height_at(at.x, at.z)
		bowls.append(F.crag(k, Vector3(at.x, maxf(deep, -0.7) + s * 0.18, at.z), Vector3(s * 1.2, s * rng.randf_range(0.55, 0.9), s), rng.randf() * TAU, ROCK.darkened(rng.randf_range(-0.08, 0.12)), i, 0.35))
	k = part("life", {"to": 60.0, "shadow": false})
	for i in levels.size():
		var at: Vector3 = levels[i][0]
		var r: float = levels[i][2]
		var foot: float = levels[i][1]
		for j in 5 + i % 3:
			var a := rng.randf() * TAU
			var t := rng.randf_range(0.12, 0.40)
			var p := at + Vector3(cos(a), 0, sin(a)) * r * t
			p.y = foot + lerpf(-0.45, -0.24, smoothstep(0.16, 0.42, t)) * clampf(r / 1.7, 0.75, 1.3)
			match (i * 3 + j) % 6:
				0, 3: F.anemone(k, p, rng.randf_range(0.9, 1.5), [Color("7fc38e"), Color("e08aa6"), Color("f0b27a")][j % 3])
				1: F.starfish(k, p, Basis(U_, rng.randf() * TAU), rng.randf_range(0.8, 1.2), [Color("e07a4a"), Color("8a6bb8"), Color("d9566a")][i % 3])
				2: F.urchin(k, p, rng.randf_range(0.9, 1.4))
				4: F.anemone(k, p, rng.randf_range(0.7, 1.0), Color("9fd8c8"))
				_: F.turret(k, p, Basis(Vector3.BACK, 1.3).rotated(U_, a), 0.5, SHELLS[j % 5])
		if i % 2 == 0:
			var a := rng.randf() * TAU
			var rim := at + Vector3(cos(a), 0, sin(a)) * r * 0.80
			rim.y = foot + 0.10
			F.crab(k, rim, a + 1.2, 0.9, Color("c8553f") if i else Color("6f7f5a"))
	for i in 2:                                              # small fish, going round
		k = part("fish%d" % i, {"to": 34.0, "shadow": false})
		var r: float = levels[[0, 2][i]][2] * 0.34
		for j in 4:
			var a := j * 1.5 + i
			var out_ := r * (0.7 + 0.12 * j)
			F.fish(k, Vector3(cos(a), 0, sin(a)) * out_ + Vector3.UP * (0.05 * (j % 3)), Basis(U_, -a), 0.9, [Color("f2c14e"), Color("5aa7c8")][i], [Color("e9763f"), Color("e8eef2")][i])
	k = part("crab", {"to": 40.0, "shadow": false})
	F.crab(k, Vector3.ZERO, 0.0, 0.95, Color("d98a5f"))
	k = part("thimble", {"to": 40.0, "shadow": false})
	k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.050, 0.0), Vector2(0.052, 0.008), Vector2(0.044, 0.014), Vector2(0.036, 0.085), Vector2(0.026, 0.104), Vector2(0.002, 0.110)]), Color("dfb45f"), 14, 4)
	for i in 22:
		var a := i * 2.39996
		k.bead(Vector3(cos(a) * 0.040, 0.030 + 0.0026 * i, sin(a) * 0.040), 0.004, 0.004, Color("8f6a30"), 0)
	k = part("whelk", {"to": 60.0})
	F.turret(k, Vector3.ZERO, Basis(), 3.1, Color("e6c7a2"))
	k = part("moon", {"to": 60.0})
	k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.03, 0.0), Vector2(0.11, 0.03), Vector2(0.13, 0.08), Vector2(0.10, 0.13), Vector2(0.05, 0.155), Vector2(0.045, 0.165), Vector2(0.004, 0.18)]), Color("cfc3d8"), 14, F.WORN)
	k.bead(Vector3(0.0, 0.10, -0.118), 0.024, 0.02, Color("3a2c33"))
	k = part("turret", {"to": 60.0})
	F.turret(k, Vector3.ZERO, Basis(), 1.05, Color("d98f6f"))


const U_ := Vector3.UP


func wake() -> void:
	for f: PackedVector3Array in bowls:
		solid_faces(f)
	for l: Array in levels:
		pool(l[0].x, l[0].z, l[3], l[1], 1.0)
	var h: Array = levels[HOME]
	var a := landward() + 0.5
	crab_at = h[0] + Vector3(sin(a), 0, cos(a)) * float(h[2]) * 0.90
	crab_at.y = float(h[1]) + 0.02
	hotspot(crab_at, 2.0, "regions.lighthouse_cove.look", _look, func(): return _try < 0.0 and held == "")
	hotspot(crab_at, 2.4, "regions.lighthouse_cove.give", _give, func(): return _try < 0.0 and held != "")
	for s: Array in SHELLS_AT:
		var name_: String = s[0]
		hotspot(_spot(name_) + Vector3.UP * 0.2, 1.7, "regions.lighthouse_cove.take_" + name_, _take.bind(name_), func(): return held == "" and _try < 0.0 and _home() != name_)
	guests("gulls", PackedVector2Array([flat(-0.2, 12.0), flat(-0.55, 4.0)]), 5.5, 19.0)
	guests("crabs", PackedVector2Array([flat(-0.40, 14.0), flat(0.0, 12.0)]), 0.0, 24.0)
	held = ""
	_try = -1.0


func begin() -> void:
	held = ""
	_try = -1.0


func _look() -> void:
	say("home_" + _home())
	sound("bell_small" if _home() == "thimble" else "step_stone", crab_at, 0.35, 1.9)


func _take(name_: String) -> void:
	held = name_
	var P = G.sys("player")
	if P:
		P.act("pickup")
	say("took_" + name_)


func _give() -> void:
	_what = held
	held = ""
	_try = 0.0
	var P = G.sys("player")
	if P:
		P.act("pickup")


func _said() -> void:
	say("try_" + _what)
	if _what == "turret":
		state()["home"] = "turret"
		sound("ui_chime", crab_at, 0.5)
		done()


func tick(dt: float, her: Vector3) -> void:
	_t += dt
	for i in 2:
		var n: Node3D = near_root.get_node_or_null("fish%d" % i)
		if n:
			var l: Array = levels[[0, 2][i]]
			n.position = Vector3(l[0].x, float(l[1]) - 0.24 + 0.02 * sin(_t * 1.3 + i), l[0].z)
			n.rotation.y = _t * (0.55 if i else -0.45) + 0.4 * sin(_t * 0.7 + i * 2.0)
	if her.distance_squared_to(crab_at) > 45.0 * 45.0:
		return
	# it walks up and down its bit of rim, stops, listens
	var body: Node3D = near_root.get_node_or_null("crab")
	if body == null:
		return
	var house := _home()
	var go := sin(_t * 0.35) * 0.55 + sin(_t * 0.83) * 0.12
	var step := absf(cos(_t * 0.35))
	var in_shell := false
	if _try >= 0.0:
		var was := _try
		_try += dt
		go = 0.0
		house = "none" if _try < 1.6 or (_try > 4.2 and _what != "turret") else _what
		in_shell = _try > 1.6
		if was < 2.6 and _try >= 2.6:
			_said()
		if _try > 5.6:
			_try = -1.0
	var h: Array = levels[HOME]
	var r: float = float(h[2]) * 0.90
	var a: float = atan2(crab_at.x - h[0].x, crab_at.z - h[0].z) + go / r
	var p := Vector3(h[0].x + sin(a) * r, crab_at.y + 0.012 * absf(sin(_t * 9.0)) * step, h[0].z + cos(a) * r)
	var yaw := a + PI * 0.5 * signf(cos(_t * 0.35)) + 0.2 * sin(_t * 0.5)
	body.transform = Transform3D(Basis(U_, yaw), p)
	for name_ in ["thimble", "whelk", "moon", "turret"]:
		var n: Node3D = near_root.get_node_or_null(name_)
		if n == null:
			continue
		n.visible = held != name_
		if house == name_:
			var lean := 0.9 if name_ != "whelk" else 0.35
			n.transform = Transform3D(Basis(U_, yaw) * Basis(Vector3.RIGHT, -lean + 0.05 * sin(_t * 9.0) * step), p + Basis(U_, yaw) * Vector3(0, 0.055, -0.03))
		elif name_ == "thimble":
			n.transform = Transform3D(Basis(Vector3.BACK, 1.45), crab_at + Vector3(0.0, 0.05, 0.42))
		elif _try >= 0.0 and _what == name_ and not in_shell:
			n.transform = Transform3D(Basis(Vector3.BACK, 1.1), crab_at + Basis(U_, a) * Vector3(0.0, 0.05, 0.30))
		else:
			var at := _spot(name_)
			n.transform = Transform3D(lie(at, 0.7) * Basis(Vector3.BACK, 1.25), at + Vector3.UP * 0.06)
