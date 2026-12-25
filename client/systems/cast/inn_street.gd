extends RefCounted
## The baker carries a real tray between the shop and the street. The porter
## walks through the door in both directions. No quest steps own these actors.
const M = preload("res://systems/world/atelier_mesh.gd")
const Bakery = preload("res://systems/cast/bakery.gd")
const SHOP := Vector3(-2123.62, 30.078, -504.53)
const INN := Vector3(-2119, 30.066, -504.5)
const CORNER := Vector3(-2112.1, 30, -502.25)
const TABLE := Vector3(-2117.34, 30.031, -507.45)
const WALK := [CORNER, Vector3(-2119, 30.062, -502.35), INN, TABLE]
const FOLK := {"loaves": "char_elaina_mother", "doorhost": "char_innkeeper",
	"porter": "char_elaina_father", "herder": "char_elaina_father"}
const HANDS := ["R", "L"]
const DRY := 1.69
const WET := 0.607
var _contacts := {"R": {"crossbar": true}, "L": {"crossbar": true}, "FR": {"plant": true}, "FL": {"plant": true}}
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
var _hour := -1.0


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
	# Preserve the cut of each outfit: the apron ties, leather, soles,
	# fasteners and collars must not take the colour of the whole dress.
	cast.paint_set["loaves"] = [["_blouse$", 0xffe6be], ["_skirt$", 0x8e3039],
		["_sash$", 0x285667], ["_collar$|_edge$", 0xb64c38]]
	cast.paint_set["porter"] = [["_coat$", 0x245578], ["_skirt$", 0x283440],
		["_blouse$", 0xf3c583], ["_collar$", 0xb15b3b]]
	cast.paint_set["herder"] = [["_coat$", 0x557037], ["_skirt$", 0x574436], ["_collar$", 0xb68540]]
	cast.paint_set["doorhost"] = [["_blouse$", 0xfcdcc0], ["_skirt$", 0x573450],
		["_edge$|_sash$", 0xb8883f], ["_collar$", 0x723957]]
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
	var errands = G.sys("errands")
	if errands and errands.guild and not late and not wet:
		var aside: String = errands.guild.comment(id)
		if not aside.is_empty():
			return aside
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
	if not sky:
		return
	# The story moves the clock behind a black picture (night, then breakfast): by then everybody is where the hour has
	# them. Nobody sets out from last night's table through the middle of her talk.
	var hour: float = sky.hour()
	var cut := _hour >= 0.0 and absf(wrapf(hour - _hour, -12.0, 12.0)) > 0.25
	_hour = hour
	if cut or G.mode == "play":
		update(dt, hour, sky.weather.rain, cut or not _near)
		_near = true


# Reach before the load moves. Both shoes have a planted half-beat.
# Evaluating an absolute phase makes a mid-step reversal continuous even
# if the shower ends before the baker reaches the back of the counter.
func _serve(n) -> void:
	var a = n.actor
	if not a or not a.pose:
		return
	if not n.walking:
		if is_same(a.reach.L, _contacts.L):
			for side in _contacts:
				if is_same(a.reach[side], _contacts[side]):
					a.reach[side] = null
			a.fidgets = true
		return
	a.fidgets = false
	var grip := smoothstep(0.046, 0.172, minf(sheltered, 1.0 - sheltered))
	var weight := smoothstep(0.022, 0.144, minf(sheltered, 1.0 - sheltered))
	var phase := clampf((sheltered - 0.164) / 0.672, 0.0, 1.0) * 3.0
	# the walk under the load stands almost straight: a little lower, both legs reach the ground a sidestep apart
	n.pos.y -= 0.016 * weight
	for side in HANDS:
		var left: bool = side == "L"
		var s := 1.0 if left else -1.0
		var h = _contacts[side]
		h.target = tray.global_position + Vector3(0.728, 0.121, 0.127 * s)
		h.w = grip
		a.reach[side] = h
		var shoe := "FL" if left else "FR"
		var foot = _contacts[shoe]
		var step := smoothstep(0.425 if left else 0.0, 1.0 if left else 0.575, fposmod(phase, 1.0))
		var z := lerpf(DRY, WET, (floorf(phase) + step) / 3.0)
		foot.target = SHOP + Vector3(0.944 - s * 0.032, 0.115 + 0.078 * sin(PI * step), z + 0.06 + s * 0.096)
		foot.w = weight
		a.reach[shoe] = foot


func update(dt: float, hour: float, rain: float, snap := false) -> void:
	wet = rain > (0.08 if wet and not snap else 0.2)
	late = hour >= 17.75 or hour < 5.75
	var target := 1.0 if wet or late else 0.0
	sheltered = target if snap else move_toward(sheltered, target, dt * 0.48)
	var n = people.loaves
	var carrying := sheltered != target
	var u := clampf((sheltered - 0.164) / 0.672, 0.0, 1.0)
	var a := lerpf(u, smoothstep(0.0, 1.0, u), 0.19)
	# Only move the two smooth collision shapes while the tray is in transit.
	var at := SHOP + Vector3(0, Bakery.TOP + 0.023 + 0.084 * sin(PI * u), lerpf(DRY, WET, a))
	if tray.position != at:
		tray.position = at
	n.pos = at + Vector3(0.937, 0, 0.06)
	n.pos.y = SHOP.y - 0.012
	n.walking = carrying
	n.yaw = -PI / 2
	n.pose = "carry" if carrying else null
	_serve(n)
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
	# Street asphalt, the raised flagstones, then the lower hall.
	# Compensate for the seated clip's lower heel on the last half-step.
	if k > 0.0:
		guest.pos.y = 30.0 + 0.062 * smoothstep(0.0, 1.52, k) + 0.002 * smoothstep(9.05, 12.45, k)
	guest.walking = dinner != end
	if guest.walking and old != dinner:
		guest.yaw = atan2(guest.pos.x - previous.x, guest.pos.z - previous.z)
	var eating := dinner == 1.0
	supper.visible = eating
	if eating:
		guest.yaw = PI * 0.5
	guest.pose = "sit" if eating else ("walk" if guest.walking else null)


static func _mesh(site: Node3D, mat: Material, g, pos: Vector3, limit := 122.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = g.build()
	m.material_override = mat
	m.position = pos
	m.visibility_range_end = limit
	site.add_child(m)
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
	var shop := Bakery.new()
	shop.shop()
	Bakery.shop_bounds(_mesh(site, mat, shop, SHOP))
	var bread := Bakery.new()
	bread.rolls()
	tray = _mesh(site, mat, bread, SHOP, 62.0)
	Bakery.tray_bounds(tray)
	var g := M.new()
	g.lamp(Vector3(-1.25, 2.02, 0.28), 1.24)
	g.lamp(Vector3(1.24, 2.02, 0.28), 1.24)
	g.lamp(Vector3(-3.46, 2.18, 1.1), 0.99)
	glow = _mesh(site, mat, g, INN)
	light = _lamp(site, SHOP + Vector3(0.35, 2.14, 1.41))
	room = _lamp(site, INN + Vector3(0, 1.98, -0.58))
	var counter := Bakery.new()
	counter.place()
	Bakery.seat_bounds(_mesh(site, mat, counter, TABLE))
	var food := Bakery.new()
	food.dinner()
	supper = _mesh(site, mat, food, TABLE, 46.0)
	var table_lamp := _lamp(supper, Vector3(0.51, 1.6, 0.68))
	table_lamp.light_energy = 0.75
	table_lamp.omni_range = 2.56
	# whoever passes the table has it half a metre from her face: a soft lamp, not a white one
	table_lamp.omni_attenuation = 0.45
