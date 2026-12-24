extends "res://systems/regions/wayside.gd"
## A fire beside the path for whoever comes by: a shelter under turf open to it, a kettle on a long pole, a rack of split
## wood that nobody leaves empty, a striped pennant that shows it over the hedges by day and a lantern by night. She can sit
## down at it (systems/campfire). Inside the kettle's lid somebody has scratched what is good together, and beside each
## grows one of the two things that are found nowhere else: glowshrooms at the even ones, picked after dark, sunflowers at
## the odd ones, ripe by day; once a day.
## Learnt from the laavu of the Finnish hiking paths, where whoever used some wood splits as much again.

const Props := preload("res://systems/campfire/props.gd")
const Hearth := preload("res://systems/fx/hearth.gd")
const LIDS := ["lamp", "night", "warm", "soft", "joke1", "road", "feed", "joke0"]
const CLOTH := [Color("b8483e"), Color("d9902f"), Color("2f6f8f"), Color("6a8f3f"), Color("8a4f7d"), Color("c2553a"), Color("3f7f78"), Color("a8632f")]
const POT := [Color("b8483e"), Color("3f7391"), Color("d9a441"), Color("5e8a5b"), Color("efe2c6"), Color("7a5a86"), Color("c9713f"), Color("4d5b72")]
const ALL := 8
const PATCH := Vector3(-3.35, 0.0, 0.35)       # where the four plants stand, in the fire's frame
const RACK := Vector3(3.15, 0.0, -2.35)        # the wood stands against the outside of the shelter's wall
const RACK_YAW := 1.45
const TROD := Vector3(0.75, 0.0, -0.35)        # the middle of the ground that feet have trodden bare
const ROOM := 4.1                              # m round it the meadow is kept short (systems/world/understory.gd: no flowers)
const DAY := 1440.0
const GIVES := 2                               # of them a day

var _b := Basis()
var _fire: Node3D
var _at_fire                                   # the campfire system's handle
var _crop: Node3D
var _pick
var _slow := 0.0


func plant() -> void:
	super()
	_b = Basis(U_, float(row.get("yaw", 0.0)))


func _to(v: Vector3) -> Vector3:
	var p := foot + _b * v
	return on_ground(p.x, p.z, v.y)


func far() -> void:
	plant()
	var k = part("shelter", {"to": 420.0})
	Props.shelter(k, CLOTH[k_ % 8].lightened(0.1))
	Props.put(k, 0, Transform3D(_b, _mean([Vector3(2.35, 0, -1.55), Vector3(2.35, 0, 1.55), Vector3(4.35, 0, -1.55), Vector3(4.35, 0, 1.55)])))
	k = part("pennant", {"to": 700.0})
	Props.pennant(k, _to(Vector3(2.1, 0, -2.35)), 5.6, CLOTH[k_ % 8], WIND)


## The fire's own spot at the middle height of these corners.
func _mean(at: Array) -> Vector3:
	var h := 0.0
	for v: Vector3 in at:
		h += _to(v).y
	return Vector3(foot.x, h / at.size(), foot.z)


func near() -> void:
	plant()
	var k = part("fire", {"to": 120.0})
	Props.ring(k)
	Props.crane(k, POT[k_ % 8])
	Props.mat(k)
	Props.put(k, 0, Transform3D(_b, foot))
	if not row.get("sand", false):
		Props.earth(k, foot + _b * TROD, _b, Vector2(3.3, 2.9), ground)
	k = part("rack", {"to": 170.0})
	Props.rack(k, _to(RACK), float(row.get("yaw", 0.0)) + RACK_YAW)
	k = part("crop", {"to": 110.0})
	for i in 4:
		var p := _to(PATCH + Vector3(0.62 * sin(i * 2.1), 0, 0.55 * cos(i * 2.1)))
		if k_ % 2:
			_sunflower(k, p, i)
		else:
			_glowshrooms(k, p, i)
	solid_box(Transform3D(_b, _to(Vector3(3.35, 0.95, 1.55))), Vector3(2.1, 1.9, 0.25))
	solid_box(Transform3D(_b, _to(Vector3(3.35, 0.95, -1.55))), Vector3(2.1, 1.9, 0.25))
	solid_box(Transform3D(_b, _to(Vector3(4.38, 0.45, 0))), Vector3(0.25, 0.9, 3.0))
	solid_box(Transform3D(_b, _to(Vector3(3.30, 0.17, 0))), Vector3(2.1, 0.36, 2.9))
	var a := atan2(1.30, 2.0)
	solid_box(Transform3D(_b * Basis(Vector3.BACK, -a), _to(Vector3(3.30, 1.50, 0))), Vector3(2.95, 0.12, 3.6))
	solid_box(Transform3D(_b * Basis(U_, RACK_YAW), _to(RACK + U_ * 0.55)), Vector3(0.55, 1.1, 1.35))
	solid_cylinder(foot - U_ * 0.1, 0.50, 0.42)


## A clump of three with pale lit caps.
func _glowshrooms(k, p: Vector3, i: int) -> void:
	for j in 3:
		var d := Vector3(sin(j * 2.2 + i), 0, cos(j * 2.2 + i)) * (0.03 + 0.085 * j)
		var h: float = [0.26, 0.19, 0.14][j] * k.jitter(0.9, 1.15)
		var r := h * 0.42
		k.lathe(p + d - U_ * 0.02, PackedVector2Array([Vector2(0.024, 0.0), Vector2(0.016, h * 0.6), Vector2(0.012, h)]), Color("d8efe2"), 7)
		k.lathe(p + d + U_ * (h - 0.02), PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.94, r * 0.42), Vector2(r * 0.55, r * 0.86), Vector2(0.002, r)]), Color("7ff0c4"), 11, 2)
		k.lathe(p + d + U_ * (h - 0.02), PackedVector2Array([Vector2(0.014, 0.012), Vector2(r, 0.0)]), Color("bff7df"), 11, 2)


func _sunflower(k, p: Vector3, i: int) -> void:
	var h: float = k.jitter(1.25, 1.65)
	var way := (_b * Vector3(0.25 * sin(i * 1.7), 0.35, 1.0)).normalized()      # they look where she looks
	var top := p + U_ * h
	k.cord(PackedVector3Array([p - U_ * 0.05, p + U_ * h * 0.5 + way * 0.03, top - U_ * 0.05, top + way * 0.06]), 0.017, Color("6f8f45"), 0, 5)
	for j in 5:
		var d := Vector3(sin(j * 2.4 + i), 0.25, cos(j * 2.4 + i))
		k.leaf(p + U_ * h * (0.28 + 0.12 * j), d * 0.27, 0.13, Color("5f8a3e") if j % 2 else Color("78a24a"), U_)
	var f: Basis = k.axis_basis(way)
	k.lathe(top + way * 0.055, PackedVector2Array([Vector2(0.095, -0.025), Vector2(0.115, 0.010), Vector2(0.085, 0.030), Vector2(0.002, 0.024)]), Color("5b3a26"), 13, 0, f)
	for j in 15:
		var a := TAU * j / 15.0
		var out: Vector3 = f * Vector3(sin(a), 0.10 + 0.08 * (j % 2), cos(a))
		k.leaf(top + way * 0.060 + out * 0.100, out * k.jitter(0.115, 0.145), 0.055, Color("ffc52e") if j % 3 else Color("f7a81e"), way)


func wake() -> void:
	_fire = Hearth.new({"size": 0.62, "light": 0.8, "smoke": 1.35, "embers": 5})
	near_root.add_child(_fire)
	_fire.global_position = foot + U_ * 0.10
	_crop = near_root.get_node_or_null("crop")
	var F_ = G.sys("campfire")
	if F_:
		_at_fire = F_.add({"id": id, "kind": "wayside", "pos": foot, "out": float(row.get("yaw", 0.0)), "side": 1.0, "fire": _fire, "mat": true,
			"spout": foot + _b * Props.SPOUT, "hint": LIDS[k_ % 8]})
		G.on("campfire:sit", _sat)
	var mid := foot + _b * Vector3(1.4, 0, -0.35)
	W.set_grass_zone("fire_" + id, {"kind": "paved", "x": mid.x, "z": mid.z, "r": ROOM, "band": [-1.0, 1.7], "inside": 0.2})
	_pick = hotspot(_to(PATCH) + U_ * 0.7, 1.9, "regions.fireside.do.%s" % ("seeds" if k_ % 2 else "shrooms"), _gather, _ripe)
	_show_crop()


func sleep() -> void:
	G.off("campfire:sit", _sat)
	W.set_grass_zone("fire_" + id, null)
	if _at_fire:
		_at_fire.remove()
		_at_fire = null
	_fire = null
	_crop = null


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	_slow += dt
	if _slow > 1.0:
		_slow = 0.0
		_show_crop()


## Whoever sat there before left something else at each of the eight.
func say(what: String, args := {}, seconds := 4.6) -> void:
	super("meet.%d" % k_ if what == "meet" and k_ > 0 else what, args, seconds)


func _sat(e: Dictionary) -> void:
	if str(e.id) == id and not bool(state().get("done", false)):
		done()
		if kin() == ALL:
			say("all", {}, 7.0)


# ---- what grows beside it ----------------------------------------------------------------------------------------------

func _today() -> int:
	var B = G.sys("byways")
	return floori(B.clock() / DAY) if B else 0


func _there() -> bool:
	return int(state().get("picked", -1)) != _today()


func _ripe() -> bool:
	if not _there():
		return false
	var sky = G.sys("sky")
	return sky == null or (float(sky.weather.get("night", 0.0)) > 0.35) == (k_ % 2 == 0)


func _show_crop() -> void:
	if _crop:
		_crop.visible = _there()


func _gather() -> void:
	if not _ripe():
		return
	state()["picked"] = _today()
	var P = G.sys("player")
	P.act("interact")
	var C_ = G.sys("collect")
	var what := "sunseed" if k_ % 2 else "glowshroom"
	for i in GIVES:
		C_.grant_reward(what, _to(PATCH) + U_ * 0.6, 1)
	sound("leaves", foot, 0.5)
	_show_crop()
