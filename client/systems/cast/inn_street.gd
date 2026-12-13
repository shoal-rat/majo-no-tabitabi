extends RefCounted
## The baker carries a real tray between the shop and the street. The porter
## walks through the door in both directions. No quest steps own these actors.
const M = preload("res://systems/world/atelier_mesh.gd")
const U := Vector3.UP
const SHOP := Vector3(-2123.62, 30, -504.53)
const INN := Vector3(-2119, 30, -504.5)
const CORNER := Vector3(-2112.1, 30, -502.25)
const TABLE := Vector3(-2117.34, 30, -507.45)
const WALK := [CORNER, Vector3(-2119, 30, -502.35), INN, TABLE]
const FOLK := {"loaves": "char_elaina_mother", "doorhost": "char_innkeeper",
	"porter": "char_elaina_father", "herder": "char_elaina_father"}
const WOOD := Color("814632")
const LINEN := Color("ffe6bb")
const AWNING := Color("be5241")
var people := {}
var supper: Node3D
var tray: Node3D
var light: OmniLight3D
var room: OmniLight3D
var glow: MeshInstance3D
var wet := false
var late := false
var sheltered := 0.0
var dinner := 0.0
var host := 0.0
var _pointed := false
var _near := false


func setup(cast) -> void:
	var w = G.sys("world")
	if not w:
		return
	var I = G.sys("interact")
	for id in FOLK:
		cast._add(id, FOLK[id])
		var n = cast.by_id[id]
		n.anchor = id
		people[id] = n
		cast._faces[id] = 0.0
		if I:
			I.add({"get_pos": _position.bind(n), "enabled": _available.bind(n), "priority": -2,
				"prompt": G.t("street.prompt", {"name": G.t("story.name." + id)}), "radius": 2.45,
				"on_interact": _talk.bind(id)})
	cast.paint_set["loaves"] = [["(?i)cloth|dress", 0x983b35]]
	cast.paint_set["porter"] = [["(?i)cloth|coat", 0x245578]]
	cast.paint_set["herder"] = [["(?i)cloth|coat", 0x557037]]
	cast.paint_set["doorhost"] = [["(?i)cloth|coat", 0x573450]]
	cast.hair["porter"] = 0x753829
	cast.hair["herder"] = 0xc3b593
	cast.hair["loaves"] = 0x6a392a
	var site := Node3D.new()
	site.name = "InnCorner"
	G.world_root.add_child(site)
	_build(site, w.details.material())
	G.on("game:start", _reset)
	_reset(null)


func _reset(_event) -> void:
	_pointed = false
	_near = false
	for n in people.values():
		n.sep = Vector3.ZERO
	var sky = G.sys("sky")
	if sky:
		update(0.0, sky.hour(), sky.weather.rain, true)
	var bells = G.sys("windbells")
	if bells and bells.scenery.shepherd != Vector3.ZERO:
		people.herder.pos = bells.scenery.shepherd


static func _position(_p, n) -> Vector3:
	return n.pos + n.sep


static func _available(n) -> bool:
	var story = G.sys("story")
	return n.actor != null and not n.walking and story and not story.busy and not story.dialogue.active


func line(id: String) -> String:
	if id == "herder":
		var sv = G.sys("save")
		return G.t("street.herder.open" if sv and sv.flag("wind_south_awake") else "street.herder.path")
	return G.t("street." + id + (".night" if late else (".rain" if wet else ".day")))


func _talk(id: String) -> void:
	var story = G.sys("story")
	if not story or not _available(people[id]):
		return
	story.dialogue.play([{"who": id, "text": line(id), "act": "talk"}],
		{"id": "street_" + id, "npc": id, "skippable": true})


func tick(dt: float, p: Vector3) -> void:
	if not tray:
		return
	var bells = G.sys("windbells")
	if bells and absf(p.x - 1660.0) < 190.0:
		var sc = bells.scenery
		var n = people.herder
		n.pos = sc.shepherd
		if sc.pointing and not sc.mill_open and not _pointed and n.actor and G.mode == "play":
			n.walking = true
			n.yaw = 2.05 if sc.lowered < 0.79 else -0.75
			if sc.lowered < 0.79:
				if n.actor.upper_state != "carry":
					n.actor.play("carry", {"layer": "upper"})
			else:
				n.actor.stop()
				n.actor.play("point", {"layer": "upper", "restart": true})
				_pointed = true
				var ui = G.sys("ui")
				if ui and not sc.mill_open:
					ui.toast(line("herder"), {"dur": 4.5})
		elif _pointed and n.actor and n.actor.upper_state != "point":
			n.walking = false
	if p.distance_squared_to(INN) > 176.0 * 176.0:
		_near = false
		return
	var sky = G.sys("sky")
	if sky and G.mode == "play":
		update(dt, sky.hour(), sky.weather.rain, not _near)
		_near = true


func update(dt: float, hour: float, rain: float, snap := false) -> void:
	wet = rain > (0.08 if wet and not snap else 0.2)
	late = hour >= 17.75 or hour < 5.75
	var target := 1.0 if wet or late else 0.0
	sheltered = target if snap else move_toward(sheltered, target, dt * 0.48)
	var n = people.loaves
	var carrying := sheltered != target
	var a := smoothstep(0.0, 1.0, sheltered)
	tray.position = SHOP + Vector3(0, 0.88 + 0.28 * sin(PI * sheltered), lerpf(1.69, 0.52, a))
	n.pos = tray.position + Vector3(0.79, 0, 0.06)
	n.pos.y = SHOP.y
	n.walking = carrying
	n.yaw = -PI / 2
	n.pose = "carry" if carrying else null
	var end := 1.0 if late else 0.0
	host = end if snap else move_toward(host, end, dt * 0.56)
	var innkeeper = people.doorhost
	innkeeper.pos = INN + Vector3(1.29, 0, lerpf(0.56, -0.65, host))
	innkeeper.walking = host != end
	innkeeper.yaw = PI if late else 0.0
	innkeeper.pose = "walk" if innkeeper.walking else null
	light.visible = late
	room.visible = late
	glow.visible = late
	var old := dinner
	dinner = end if snap else move_toward(dinner, end, dt / 8.3)
	var guest = people.porter
	var previous: Vector3 = guest.pos
	var k := 12.45 * dinner
	if k < 6.9:
		guest.pos = WALK[0].lerp(WALK[1], k / 6.9)
	elif k < 9.05:
		guest.pos = WALK[1].lerp(WALK[2], (k - 6.9) / 2.15)
	else:
		guest.pos = WALK[2].lerp(WALK[3], (k - 9.05) / 3.40)
	guest.walking = dinner != end
	if guest.walking and old != dinner:
		guest.yaw = atan2(guest.pos.x - previous.x, guest.pos.z - previous.z)
	var eating := dinner == 1.0
	supper.visible = eating
	if eating:
		guest.yaw = PI * 0.5
	guest.pose = "sit" if eating else ("walk" if guest.walking else null)


static func _mesh(site: Node3D, mat: Material, g, pos: Vector3, solid := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = g.build()
	m.material_override = mat
	m.position = pos
	m.visibility_range_end = 122.0
	site.add_child(m)
	if solid:
		m.create_trimesh_collision()
	return m


static func _lamp(site: Node3D, p: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = p
	l.light_color = Color("ffc076")
	l.light_energy = 2.2
	l.omni_range = 5.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 38.0
	l.distance_fade_length = 10.0
	site.add_child(l)
	return l


func _build(site: Node3D, mat: Material) -> void:
	var g := M.new()
	# Narrow shelf leaves the central lane to arrivals and quest traffic.
	g.block(Vector3(0, 0.78, 1.13), Vector3(1.26, 0.15, 1.95), WOOD)
	for side in [-1, 1]:
		for z in [0.26, 1.91]:
			g.beam(Vector3(side * 0.49, 0, z), Vector3(side * 0.49, 0.76, z), 0.085, WOOD)
		g.beam(Vector3(side * 1.49, 0, 0.41), Vector3(side * 1.49, 2.94, 0.41), 0.11, WOOD)
		g.beam(Vector3(side * 1.49, 2.86, 0.38), Vector3(side * 1.49, 2.46, 1.59), 0.095, WOOD)
		g.pot(Vector3(side * 1.47, 0, 0.83), 1.23, side + 5, AWNING)
	for i in 11:
		var edge := -1.62 + i * 0.294
		var shade := AWNING if i % 2 == 0 else LINEN
		g.block(Vector3(edge + 0.147, 2.72, 0.8), Vector3(0.296, 0.057, 1.71), shade, Basis(Vector3.RIGHT, 0.31))
		g.block(Vector3(edge + 0.147, 2.36, 1.61), Vector3(0.296, 0.22, 0.052), shade)
		g.bead(Vector3(edge + 0.147, 2.26, 1.61), 0.148, 0.125, shade)
	g.beam(Vector3(-1.72, 2.5, 1.61), Vector3(1.72, 2.5, 1.61), 0.072, WOOD)
	_mesh(site, mat, g, SHOP, true)
	g = M.new()
	for side in [-1, 1]:
		var basket := Vector3(side * 0.282, 0, 0)
		g.lathe(basket, PackedVector2Array([Vector2(0.18, 0), Vector2(0.27, 0.2)]), Color("c58447"))
		for j in 4:
			g.hoop(basket + U * (0.045 + 0.046 * j), 0.2 + j * 0.022, 0.017, Color("f5bb6e"))
		for j in 6:
			var a := j * PI * 0.4
			var p := basket + Vector3(0.153 * cos(a), 0.243, 0.153 * sin(a)) if j < 5 else basket + U * 0.35
			g.bead(p, 0.112, 0.117, Color("df8432"))
			for k in [-1, 1]:
				g.beam(p + Vector3(-0.049, 0.082, 0.023 * k), p + Vector3(0.035, 0.085, 0.023 * k), 0.018, LINEN)
	tray = _mesh(site, mat, g, SHOP)
	g = M.new()
	g.lamp(Vector3(-1.25, 2.02, 0.28), 1.24)
	g.lamp(Vector3(1.24, 2.02, 0.28), 1.24)
	g.lamp(Vector3(-3.46, 2.18, 1.1), 0.99)
	glow = _mesh(site, mat, g, INN)
	light = _lamp(site, SHOP + Vector3(0.35, 2.14, 1.41))
	room = _lamp(site, INN + Vector3(0, 1.98, -0.58))
	g = M.new()
	g.block(Vector3(0, 0.397, 0), Vector3(0.48, 0.09, 0.64), WOOD)
	g.block(Vector3(0.78, 0.73, 0), Vector3(0.76, 0.08, 1.2), WOOD)
	for s in [-1, 1]:
		g.block(Vector3(0, 0.18, s * 0.22), Vector3(0.36, 0.36, 0.06), WOOD)
		g.block(Vector3(0.78, 0.35, s * 0.48), Vector3(0.49, 0.7, 0.07), WOOD)
	_mesh(site, mat, g, TABLE, true)
	g = M.new()
	g.block(Vector3(0.8, 0.778, 0), Vector3(0.7, 0.01, 0.87), LINEN)
	g.lathe(Vector3(0.71, 0.78, 0), PackedVector2Array([Vector2(0.09, 0), Vector2(0.18, 0.12),
		Vector2(0.175, 0.135), Vector2(0.156, 0.12)]), AWNING)
	g.bead(Vector3(0.71, 0.886, 0), 0.155, 0.014, Color("df9431"))
	g.beam(Vector3(0.68, 0.9, 0.06), Vector3(0.52, 0.97, 0.17), 0.019, WOOD)
	g.bead(Vector3(0.65, 0.85, -0.29), 0.11, 0.09, Color("da8135"))
	supper = _mesh(site, mat, g, TABLE)
	var table_lamp := _lamp(supper, Vector3(0.51, 1.6, 0.68))
	table_lamp.light_energy = 0.75
	table_lamp.omni_range = 2.56
