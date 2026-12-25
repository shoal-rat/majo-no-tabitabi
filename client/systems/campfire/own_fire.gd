extends RefCounted
## A fire of her own. Where a flame of hers has struck level open ground she can keep it: a ring of stones comes up round it, a
## kettle is hung over it, and it burns until she has gone or the rain has put it out. One at a time; not in the rain, in a
## fight, among houses or where water stands.

const Props := preload("res://systems/campfire/props.gd")
const Fire := preload("res://systems/fx/hearth.gd")
const Steam := preload("res://systems/regions/steam.gd")
const WINDOW := 9.0            # s she has to make up her mind
const NEAR := 9.0              # m: from where she stood when she cast it
const LEFT := 90.0             # m: further off than this it goes out
const FLAT := 0.22             # m the ground may rise or fall round it
const RISE := 0.45             # s the stones take
const DRENCH := 16.0           # s of rain until it is out; while she sits at it she keeps it going

var F
var at := Vector3.INF          # where a flame could be kept
var t := 0.0
var root: Node3D               # the one that burns
var _seen := -INF              # elements.own_fire_t of the last flame looked at
var _hot
var _ember: Fire
var _handle
var _age := 0.0
var _rained := 0.0
var _slow := 0.0


func _init(f) -> void:
	F = f


func update(dt: float) -> void:
	if root:
		_age += dt
		if _age < RISE + dt:
			_grow(minf(1.0, _age / RISE))
	_slow += dt
	if _slow < 0.12:
		return
	var step := _slow
	_slow = 0.0
	var P = G.sys("player")
	var E = G.sys("elements")
	if P == null or E == null:
		return
	if root and F.sitting.is_empty():
		_rained = _rained + step if raining(root.global_position) else 0.0
		if P.pos.distance_to(root.global_position) > LEFT:
			out()
		elif _rained > DRENCH:
			_drown()
	if at.is_finite():
		t -= step
		if t <= 0.0:
			_forget()
	if E.own_fire_t > _seen and E.time - E.own_fire_t > 0.25:       # it has landed and what it struck has caught
		_seen = E.own_fire_t
		if E.time - _seen < 3.0:
			_consider(E.own_fire_pos)


## Can a fire be kept at p? Level ground under the open sky, dry, with room to sit, away from houses, foes and other fires.
func good(p: Vector3) -> bool:
	var W = G.sys("world")
	var C = G.sys("combat")
	var P = G.sys("player")
	if W == null or C == null or not W.has_method("height_at") or C.is_water(p.x, p.z) or C.in_combat or P.pos.distance_to(p) > 14.0:
		return false
	var h: float = W.height_at(p.x, p.z)
	if absf(p.y - h) > 1.6 or raining(p) or C.encounters.in_no_foes(p.x, p.z, 0.0):
		return false
	var R = G.sys("regions")
	if R and R.wet(p.x, p.z):
		return false
	for k in 8:
		var d := Vector2.from_angle(TAU * k / 8.0)
		if absf(W.height_at(p.x + d.x * 1.7, p.z + d.y * 1.7) - h) > FLAT + 0.2 or absf(W.height_at(p.x + d.x * 0.7, p.z + d.y * 0.7) - h) > FLAT * 0.6:
			return false
	if not W.fit(Vector3(p.x, h, p.z), 0.9, 2.4):
		return false
	for s: Dictionary in F.spots:
		if s.kind != "own" and s.pos.distance_to(p) < 24.0:
			return false
	return true


static func raining(p: Vector3) -> bool:
	var E = G.sys("elements")
	var sky = G.sys("sky")
	return E != null and E.is_raining_at(p.x, p.z) or sky != null and float(sky.weather.get("rain", 0.0)) > 0.25


func _consider(p: Vector3) -> void:
	if not good(p):
		return
	_forget()
	at = Vector3(p.x, G.sys("world").height_at(p.x, p.z), p.z)
	t = WINDOW
	_ember = Fire.new({"size": 0.42, "light": 0.35, "smoke": 0.5, "embers": 2})
	G.world_root.add_child(_ember)
	_ember.global_position = at + Vector3.UP * 0.03
	_hot = G.sys("interact").add({"pos": at + Vector3.UP * 0.5, "radius": NEAR, "priority": -3, "prompt": G.t("campfire.do.keep"),
		"enabled": func(): return F.sitting.is_empty() and not G.sys("combat").in_combat, "on_interact": keep})


func _forget() -> void:
	at = Vector3.INF
	if _hot:
		_hot.remove()
		_hot = null
	if _ember:
		_ember.queue_free()
		_ember = null


## The flame is kept: the grass fire round it goes down, the stones come up.
func keep() -> void:
	if not at.is_finite():
		return
	var p := at
	_forget()
	out()
	var E = G.sys("elements")
	if E:
		E.extinguish_ground(p, 9.0)
	var P = G.sys("player")
	P.act("interact")
	root = Node3D.new()
	root.name = "own_fire"
	G.world_root.add_child(root)
	root.global_position = p
	root.rotation.y = atan2(P.pos.x - p.x, P.pos.z - p.z)
	var mat: Material = G.sys("world").details.material()
	for id in ["ring", "tripod"]:
		var mi := MeshInstance3D.new()
		mi.name = id
		mi.mesh = Props.piece(id)
		mi.material_override = mat
		root.add_child(mi)
	var fire := Fire.new({"size": 0.62, "light": 0.8, "smoke": 1.0, "embers": 5})
	fire.position.y = 0.10
	root.add_child(fire)
	_age = 0.0
	_rained = 0.0
	_grow(0.0)
	var W = G.sys("world")
	if W.has_method("set_grass_zone"):
		W.set_grass_zone("own_fire", {"x": p.x, "z": p.z, "r": 2.6, "band": [-1.2, 0.9], "inside": 0.12})
	var au = G.sys("audio")
	if au:
		for q in [["hit_stone", 0.0, 1.25], ["hit_stone", 0.12, 1.45], ["hit_metal", 0.34, 0.8]]:
			au.sfx(q[0], {"pos": p, "vol": 0.4, "pitch": q[2], "delay": q[1]})
	_handle = F.add({"id": "own", "kind": "own", "pos": p, "fire": fire, "spout": root.to_global(Props.SPOUT)})


func _drown() -> void:
	var p := root.global_position + Vector3.UP * 0.25
	var fx = G.sys("fx")
	if fx:
		fx.burst("steam", p, {"scale": 1.2})
	var au = G.sys("audio")
	if au:
		au.sfx("steam_sizzle", {"pos": p, "vol": 0.8})
	out()


func _grow(k: float) -> void:
	var up := 1.0 - pow(1.0 - k, 3.0)
	for n in root.get_children():
		if n is MeshInstance3D:
			var late := clampf(up * 1.6 - (0.6 if n.name == "tripod" else 0.0), 0.0, 1.0)
			n.scale = Vector3.ONE * maxf(0.01, late * (1.0 + 0.12 * sin(late * PI)))


func out() -> void:
	_forget()
	if _handle:
		_handle.remove()
		_handle = null
	if root:
		var W = G.sys("world")
		if W and W.has_method("set_grass_zone"):
			W.set_grass_zone("own_fire", null)
		root.queue_free()
		root = null
