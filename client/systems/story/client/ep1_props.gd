extends Node3D
## ep1_props — chapter one's small set pieces and task props (docs/story/scripts/ep1-0N.md), built once from primitives
## in the toon look, shown per step, animated only while something moves (no allocations per frame).
##   hometown: the results easel, the child's pinwheel, the yard table under a lamp, her window over the back garden
##             (five volumes, the notice, the scorch mark, the bench, the loose page), the herb stall and its blue jar,
##             the clock face and the weathervane, the fountain, the corsage on her chest
##   forest:   the washing line, the butterfly cloud and its trail, Fran's yard table and porch bench, the bath shed and
##             its spider, five geckos (and the plank one hides under), six plants by the sketchbook, the fallen trunk
## Places come from data/story/ep1/places.json (S.anchor). Real places behind them: see the scripts docs.

const BONE_CHEST := "J_Bip_C_UpperChest"
const BONE_CHEST2 := "J_Bip_C_Chest"
## the corsage on her left breast (the upper chest's frame: +y up, +z forward)
static var CORSAGE_XF := Transform3D(Basis.from_euler(Vector3(-0.2, 0.0, 0.25)), Vector3(0.07, 0.03, 0.115))

const STEPS_TOWN := ["book", "c_e1_results", "c_e1_walkHome", "c_e1_pinwheel", "c_e1_dinner", "c_e1_room", "c_e1_tea",
	"refusal", "c_e1_herbs", "c_e1_vane", "c_e1_gossip"]
const PLANTS := {"garlic": [true, Vector2(-1.5, 1.4)], "lily": [false, Vector2(-0.4, 0.6)], "sorrel": [true, Vector2(1.8, -0.9)],
	"arum": [false, Vector2(2.6, 0.4)], "chick": [true, Vector2(-2.4, -1.4)], "pimp": [false, Vector2(-1.1, -2.2)]}
## the five geckos: [kind, x, y offset over the ground (or absolute y when > 10), z, yaw]
const GECKOS := [["wall", 2049.5, 1.7, -26.66, 0.0], ["roof", 2060.1, 33.5, -31.0, 1.1], ["rock", 2094.5, 27.86, -66.4, 0.6],
	["tree", 2074.3, 2.5, -21.25, 0.0], ["plank", 2084.0, 0.08, -50.0, 0.4]]

var B   # ep1_beats
var _mats := {}
var _meshes := {}
var _built := {}
var _key := ""
var _t := 0.0

# nodes
var corsage: Node3D
var _bones := {}
var easel: Node3D
var pin_stick: Node3D
var pin_head: Node3D
var _pin := {"spin": 0.0, "fly": -1.0, "from": Vector3.ZERO, "to": Vector3.ZERO, "loose": false}
var yard: Node3D
var window: Node3D
var page: Node3D
var _page := {"mode": "off", "t": 0.0, "from": Vector3.ZERO, "drift": 0.0}
var forest_light: MeshInstance3D
var stall: Node3D
var jar: Node3D
var _jar := {"mode": "shelf", "t": 0.0, "from": Vector3.ZERO, "to": Vector3.ZERO}
var shards: Array = []
var vane: Node3D
var vane_arrow: Node3D
var fountain: Node3D
var line_set: Node3D
var cloud: Node3D
var flies: Array = []           # [Node3D] with wings as children 0 and 1
var _fly_seed: PackedFloat32Array = PackedFloat32Array()
var _cloud := {"pos": Vector3.ZERO, "moving": false, "on": false, "perch": null}
var fran_yard: Node3D
var shed: Node3D
var spider: Node3D
var _spider := {"mode": "rim", "t": 0.0, "from": Vector3.ZERO, "to": Vector3.ZERO}
var geckos: Array = []          # [{node, home: Vector3, pos: Vector3, yaw, free, darts, kind}]
var plank = null                # CraftPart (the fifth gecko's roof)
var _plank_home := Vector3.ZERO
var plants := {}                # id -> {node, pos, there}
var trunk: Node3D
var branches: Array = []        # [{node, pos: Vector3, marked, cut, shake}]
var _last_cast := {"pos": Vector3.ZERO, "dir": Vector3.FORWARD}
var _aimed := -1


func _init(beats) -> void:
	B = beats
	name = "ep1_props"


func _S():
	return B.S


func _ground(x: float, z: float, top := 2000.0) -> float:
	var S = _S()
	return S.ground(x, z, top) if S else 0.0


func _terrain(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W and W.has_method("height_at") else 0.0


func _place(id: String) -> Vector3:
	return B.place(id)


func _face(id: String) -> float:
	var S = _S()
	return S.layer.face(id) if S and S.layer else 0.0


# ---- materials and meshes ----------------------------------------------------------------------------------------------

func mat(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m: Material
	match id:
		"wood": m = Look.toon(Color("7a5a3e"), {"surface": "wood"})
		"dark": m = Look.toon(Color("4a3828"), {"surface": "wood"})
		"pale": m = Look.toon(Color("c9a77c"), {"surface": "wood"})
		"stone": m = Look.toon(Color("b3a996"), {"surface": "stone"})
		"iron": m = Look.toon(Color("3d3a38"), {"surface": "metal"})
		"plaster": m = Look.toon(Color("efe3cc"), {"surface": "plaster"})
		"cloth": m = Look.toon(Color("f4efe4"), {"surface": "cloth"})
		"cloth2": m = Look.toon(Color("dfe8ee"), {"surface": "cloth"})
		"paper": m = Look.toon(Color("f6f0df"), {"surface": "paper"})
		"red": m = Look.toon(Color("b4473d"), {"surface": "cloth"})
		"blue": m = Look.toon(Color("4a74b0"), {"surface": "glaze"})
		"jar": m = Look.toon(Color("c58d5a"), {"surface": "glaze"})
		"green": m = Look.toon(Color("5e8f45"), {"surface": "leaf"})
		"green2": m = Look.toon(Color("7fae58"), {"surface": "leaf"})
		"leafdark": m = Look.toon(Color("3f6e3a"), {"surface": "leaf"})
		"violet": m = Look.toon(Color("a99ad8"), {"surface": "petal", "emission": Color("a99ad8"), "emission_k": 0.12})
		"white": m = Look.toon(Color("f7f4ee"), {"surface": "petal"})
		"pink": m = Look.toon(Color("d9614f"), {"surface": "petal"})
		"yellow": m = Look.toon(Color("f1df8a"), {"surface": "petal"})
		"gecko": m = Look.toon(Color("8c9a5a"), {"surface": "skin"})
		"spider": m = Look.toon(Color("5a4330"), {"surface": "skin"})
		"water": m = Look.toon(Color("7fb3c4"), {"surface": "water"})
		"char": m = Look.toon(Color("2b2622"), {"surface": "stone"})
		"book1": m = Look.toon(Color("8a3b34"), {"surface": "cloth"})
		"book2": m = Look.toon(Color("355c7d"), {"surface": "cloth"})
		"book3": m = Look.toon(Color("6b7d3a"), {"surface": "cloth"})
		"book4": m = Look.toon(Color("a0743c"), {"surface": "cloth"})
		"book5": m = Look.toon(Color("5d4a7a"), {"surface": "cloth"})
		"lamp", "glow":
			var s := StandardMaterial3D.new()
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.albedo_color = Color("ffd99a") if id == "lamp" else Color(1.0, 0.93, 0.7, 0.85)
			if id == "glow":
				s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				s.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				s.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m = s
		"wing", "wing2", "wing3":
			# the world's toon light (its own ambient: a plain lit material goes black in the wood's shade) and a little
			# glow of their own, so they read as wings at any hour: brimstone yellow, a pale blue, an orange tip
			var col := Color("f5dc58") if id == "wing" else (Color("a8c8f8") if id == "wing2" else Color("f4a85e"))
			m = Look.toon(col, {"surface": "petal", "emission": col, "emission_k": 0.45})
		"thread":
			var t := StandardMaterial3D.new()
			t.albedo_color = Color(0.95, 0.95, 0.95, 0.5)
			t.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			t.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m = t
		_:
			m = Look.toon(Color("999999"), {})
	_mats[id] = m
	return m


func box(parent: Node3D, sz: Vector3, mat_id: String, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var k := "b%.3f_%.3f_%.3f" % [sz.x, sz.y, sz.z]
	if not _meshes.has(k):
		var bm := BoxMesh.new()
		bm.size = sz
		_meshes[k] = bm
	return _mi(parent, _meshes[k], mat_id, at, rot)


func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, mat_id: String, at: Vector3, rot := Vector3.ZERO, seg := 10) -> MeshInstance3D:
	var k := "c%.3f_%.3f_%.3f_%d" % [r_top, r_bot, h, seg]
	if not _meshes.has(k):
		var cm := CylinderMesh.new()
		cm.top_radius = r_top
		cm.bottom_radius = r_bot
		cm.height = h
		cm.radial_segments = seg
		cm.rings = 1
		_meshes[k] = cm
	return _mi(parent, _meshes[k], mat_id, at, rot)


func ball(parent: Node3D, r: float, mat_id: String, at: Vector3, sc := Vector3.ONE) -> MeshInstance3D:
	var k := "s%.3f" % r
	if not _meshes.has(k):
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		_meshes[k] = sm
	var o := _mi(parent, _meshes[k], mat_id, at)
	o.scale = sc
	return o


func quad(parent: Node3D, sz: Vector2, mat_id: String, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var k := "q%.3f_%.3f" % [sz.x, sz.y]
	if not _meshes.has(k):
		var q := QuadMesh.new()
		q.size = sz
		_meshes[k] = q
	return _mi(parent, _meshes[k], mat_id, at, rot)


func _mi(parent: Node3D, mesh: Mesh, mat_id: String, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat(mat_id)
	o.position = at
	o.rotation = rot
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mesh is QuadMesh else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(o)
	return o


func _root_at(id: String, extra_yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	var p := _place(id)
	n.position = Vector3(p.x, _terrain(p.x, p.z), p.z)
	n.rotation.y = _face(id) + extra_yaw
	add_child(n)
	return n


# ---- per step -----------------------------------------------------------------------------------------------------------

func show_for(id: String) -> void:
	_key = id
	var Q = G.sys("quests")
	var in_ep1: bool = Q != null and Q.tracked_id() == "apprentice"
	if not in_ep1 and _built.is_empty():
		return
	var town: bool = in_ep1 and STEPS_TOWN.has(id)
	if town or in_ep1:
		_build_town()
	if in_ep1 and not town:
		_build_forest()
	if easel:
		easel.visible = id == "c_e1_results"
	if pin_stick:
		pin_stick.visible = id in ["c_e1_walkHome", "c_e1_pinwheel", "c_e1_roadPin"]
		pin_head.visible = pin_stick.visible
		_pin.loose = false
		_pin.fly = -1.0
	if page:
		page.visible = id == "c_e1_room" and _page.mode != "sill"
	if jar:
		jar.visible = true
		_jar_home()
	if cloud:
		cloud.visible = id in ["c_e1_forest", "c_e1_butterflies"]
		if cloud.visible and not _cloud.on:
			var rest: Array = trail()
			if rest.size():
				set_cloud(rest[0], false)
	if spider:
		spider.visible = id == "c_e1_spider"
		_spider.mode = "rim"
		_spider_home()
	for g in geckos:
		g.node.visible = id == "c_e1_geckos" and g.free
	for k in plants:
		plants[k].node.visible = id in ["c_e1_day15", "c_e1_greens"] and plants[k].there
	if trunk:
		trunk.visible = id in ["c_e1_day29", "c_e1_drill"] or (Q != null and Q.passed("apprentice", "c_e1_day29"))
	if forest_light:
		forest_light.visible = false


func tick(dt: float) -> void:
	_t += dt
	_corsage()
	if pin_head and pin_head.visible:
		_pin_tick(dt)
	if page and page.visible:
		_page_tick(dt)
	if jar and _jar.mode != "shelf":
		_jar_tick(dt)
	if cloud and cloud.visible:
		_cloud_tick(dt)
	if spider and spider.visible:
		_spider_tick(dt)
	if trunk and trunk.visible:
		_branch_tick(dt)


func at(what: String):
	match what:
		"scorch":
			return window.to_global(Vector3(0.78, 1.55, 0.12)) if window and _key == "c_e1_room" else null
		"notice":
			return window.to_global(Vector3(-0.95, 1.4, 0.3)) if window and _key == "c_e1_room" else null
		"vane":
			return vane_arrow.global_position if vane_arrow else null
		"jar":
			return jar.global_position if jar else null
		"page":
			return page.global_position if page else null
		"pinwheel":
			return pin_head.global_position if pin_head and pin_head.visible else null
		"pinhead":
			return pin_head.global_position if pin_head and _pin.loose else null
		"spider":
			return spider.global_position if spider else null
		"window":
			return window.to_global(Vector3(0, 1.3, 0)) if window else null
		"shedWindow":
			return shed.to_global(Vector3(-1.62, 1.65, 0.0)) if shed else null
		"sill":
			return window.to_global(Vector3(0, 1.02, 0.25)) if window else null
	return null


func on_cast(p: Dictionary) -> void:
	_last_cast.pos = p.get("pos", Vector3.ZERO)
	_last_cast.dir = (p.get("dir", Vector3.FORWARD) as Vector3).normalized()


# ---- hometown -----------------------------------------------------------------------------------------------------------

func _build_town() -> void:
	if _built.has("town"):
		return
	_built["town"] = true
	_build_corsage()
	_build_easel()
	_build_pinwheel()
	_build_yard()
	_build_window()
	_build_stall()
	_build_vane()
	_build_fountain()


func _build_corsage() -> void:
	corsage = Node3D.new()
	corsage.name = "corsage"
	add_child(corsage)
	# a bellflower: three nodding violet bells on a short stem, a green leaf behind
	for i in 3:
		var a := -0.5 + i * 0.5
		var bell := ball(corsage, 0.018, "violet", Vector3(sin(a) * 0.022, -0.004 - absf(a) * 0.01, cos(a) * 0.006), Vector3(1.0, 1.25, 1.0))
		bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leaf := box(corsage, Vector3(0.016, 0.05, 0.004), "green", Vector3(-0.012, 0.018, -0.006), Vector3(0, 0, 0.5))
	leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corsage.visible = false


func _corsage() -> void:
	if corsage == null:
		return
	var sv = G.sys("save")
	var want: bool = sv != null and bool(B.lget("ep1_corsage")) and not sv.flag("majo_brooch")
	var p = G.sys("player")
	var rig = p.actor if p else null
	if not want or rig == null or not is_instance_valid(rig) or rig.get("skeleton") == null or not rig.is_inside_tree():
		if corsage.visible:
			corsage.visible = false
		return
	var sk: Skeleton3D = rig.skeleton
	var sid := sk.get_instance_id()
	if not _bones.has(sid):
		var bi := sk.find_bone(BONE_CHEST)
		_bones[sid] = bi if bi >= 0 else sk.find_bone(BONE_CHEST2)
	var b: int = _bones[sid]
	if b < 0:
		corsage.visible = false
		return
	corsage.global_transform = sk.global_transform * sk.get_bone_global_pose(b) * CORSAGE_XF
	corsage.visible = true


func _build_easel() -> void:
	var a := _place("townWitch")
	easel = Node3D.new()
	easel.position = Vector3(a.x + 2.6, _terrain(a.x + 2.6, a.z + 0.8), a.z + 0.8)
	easel.rotation.y = -0.35
	add_child(easel)
	for x in [-0.42, 0.42]:
		box(easel, Vector3(0.06, 1.7, 0.06), "wood", Vector3(x, 0.85, 0.0), Vector3(0.12, 0, 0))
	box(easel, Vector3(0.06, 1.6, 0.06), "wood", Vector3(0, 0.8, -0.32), Vector3(-0.28, 0, 0))
	var panel := box(easel, Vector3(1.0, 0.75, 0.04), "dark", Vector3(0, 1.32, 0.06), Vector3(0.12, 0, 0))
	panel.add_to_group(&"dialogue_foreground")
	_results_card(panel)
	box(easel, Vector3(0.7, 0.5, 0.01), "paper", Vector3(0, 1.34, 0.09), Vector3(0.12, 0, 0))
	easel.visible = false


func _results_card(panel: MeshInstance3D) -> void:
	var world = G.sys("world")
	if not world:
		return
	var card := MeshInstance3D.new()
	card.name = "Certificate"
	card.mesh = preload("res://systems/world/illuminated_page.gd").new().certificate()
	card.material_override = world.details.material()
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.visibility_range_end = 36.0
	panel.add_child(card)
	var label := Label3D.new()
	label.name = "Candidate"
	label.font = preload("res://ui/theme/mv_fonts.gd").display(640, 0.075, 72)
	label.font_size = 72
	label.text = G.t("story.name.elaina")
	label.modulate = Color("493041")
	label.outline_size = 0
	label.pixel_size = 0.00121
	label.position = Vector3(0, -0.015, 0.054)
	label.double_sided = false
	label.visibility_range_end = 17.0
	card.add_child(label)


func _build_pinwheel() -> void:
	pin_stick = Node3D.new()
	add_child(pin_stick)
	cyl(pin_stick, 0.009, 0.011, 0.62, "pale", Vector3(0, -0.3, 0))
	pin_head = Node3D.new()
	add_child(pin_head)
	var cols := ["red", "yellow", "blue", "white"]
	for i in 4:
		var blade := Node3D.new()
		blade.rotation.z = i * PI / 2.0
		pin_head.add_child(blade)
		var q := quad(blade, Vector2(0.13, 0.13), cols[i], Vector3(0.05, 0.05, 0.0), Vector3(0, 0.45, 0.785))
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball(pin_head, 0.012, "yellow", Vector3.ZERO)
	pin_stick.visible = false
	pin_head.visible = false


func _pin_anchor() -> Transform3D:
	var C = G.sys("cast")
	var at = C.pos_of("c_e1_child") if C else null
	var p: Vector3 = at if at is Vector3 else _place("c_e1_corner")
	var n = C.get_npc("c_e1_child") if C else null
	var yaw: float = float(n.yaw) if n else _face("c_e1_corner")
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	return Transform3D(Basis(Vector3.UP, yaw), p + fwd * 0.32 - side * 0.12 + Vector3(0, 1.22, 0))


func _pin_tick(dt: float) -> void:
	var xf := _pin_anchor()
	pin_stick.global_transform = xf
	if float(_pin.fly) >= 0.0:
		_pin.fly = float(_pin.fly) + dt
		var k := minf(1.0, float(_pin.fly) / 0.9)
		var hop := sin(k * PI) * 1.2
		pin_head.global_position = (_pin.from as Vector3).lerp(_pin.to, k) + Vector3(0, hop, 0)
		pin_head.rotation.x += dt * 9.0
		if k >= 1.0:
			_pin.fly = -1.0
		return
	if _pin.loose:
		return
	pin_head.global_transform = xf
	pin_head.rotate_object_local(Vector3.FORWARD, _t * 0.0 + float(_pin.spin))
	_pin.spin = float(_pin.spin) + dt * 0.0
	pin_head.rotation.z = fposmod(pin_head.rotation.z + dt * _pin.get("w", 0.0), TAU)
	_pin["w"] = maxf(0.0, float(_pin.get("w", 0.0)) - dt * 3.5)


func pin_spin(power: float) -> void:
	_pin["w"] = power


## The head tears off the stick and rolls away along the cobbles (she picks it up).
func pin_snap(dir: Vector3) -> void:
	_pin.loose = true
	_pin.from = pin_head.global_position
	var d := Vector3(dir.x, 0, dir.z).normalized() if Vector3(dir.x, 0, dir.z).length() > 0.01 else Vector3.FORWARD
	var to: Vector3 = _pin.from + d * 3.2
	to.y = _ground(to.x, to.z, to.y + 2.0) + 0.08
	_pin.to = to
	_pin.fly = 0.0


func pin_fix() -> void:
	_pin.loose = false
	_pin.fly = -1.0


func _build_yard() -> void:
	yard = _root_at("c_e1_yard")
	# a trestle table, two benches, a lamp on a post, cups and dishes
	box(yard, Vector3(1.9, 0.07, 0.9), "wood", Vector3(0, 0.76, 0))
	for x in [-0.8, 0.8]:
		box(yard, Vector3(0.08, 0.74, 0.7), "dark", Vector3(x, 0.37, 0))
	for z in [-0.78, 0.78]:
		box(yard, Vector3(1.8, 0.06, 0.3), "wood", Vector3(0, 0.45, z))
		for x in [-0.7, 0.7]:
			box(yard, Vector3(0.07, 0.44, 0.24), "dark", Vector3(x, 0.22, z))
	cyl(yard, 0.05, 0.06, 2.4, "dark", Vector3(1.25, 1.2, -0.2))
	box(yard, Vector3(0.5, 0.05, 0.05), "dark", Vector3(1.05, 2.36, -0.2))
	var lamp := cyl(yard, 0.1, 0.13, 0.22, "lamp", Vector3(0.84, 2.2, -0.2))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color("ffd7a0")
	light.light_energy = 0.9
	light.omni_range = 5.5
	light.position = Vector3(0.84, 2.05, -0.2)
	light.shadow_enabled = false
	yard.add_child(light)
	for xz in [[-0.55, -0.22], [0.0, 0.25], [0.5, -0.2]]:
		cyl(yard, 0.11, 0.08, 0.03, "plaster", Vector3(xz[0], 0.81, xz[1]))
	for xz in [[-0.3, 0.1], [0.28, 0.05], [0.62, 0.22]]:
		cyl(yard, 0.04, 0.035, 0.07, "plaster", Vector3(xz[0], 0.835, xz[1]))
	cyl(yard, 0.07, 0.08, 0.13, "blue", Vector3(0.05, 0.86, -0.05))


func _build_window() -> void:
	window = _root_at("c_e1_window")
	# the frame proud of the wall, two open shutters, a deep sill with five volumes and a lamp; the bench below
	var w := 1.3
	box(window, Vector3(w + 0.2, 0.12, 0.42), "stone", Vector3(0, 0.95, 0.12))
	box(window, Vector3(w + 0.2, 0.12, 0.14), "wood", Vector3(0, 2.35, 0.04))
	for x in [-w / 2.0 - 0.05, w / 2.0 + 0.05]:
		box(window, Vector3(0.12, 1.4, 0.14), "wood", Vector3(x, 1.65, 0.04))
	var glass := box(window, Vector3(w, 1.28, 0.02), "dark", Vector3(0, 1.66, -0.06))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in [-1.0, 1.0]:
		var sh := Node3D.new()
		sh.position = Vector3(s * (w / 2.0 + 0.1), 1.65, 0.08)
		sh.rotation.y = s * -1.25
		window.add_child(sh)
		box(sh, Vector3(0.66, 1.34, 0.04), "red", Vector3(s * 0.33, 0, 0))
		for y in [-0.4, 0.0, 0.4]:
			box(sh, Vector3(0.6, 0.05, 0.05), "dark", Vector3(s * 0.33, y, 0.02))
	# the notice pinned on the left shutter, the scorch on the right post
	box(window, Vector3(0.22, 0.3, 0.01), "paper", Vector3(-0.96, 1.4, 0.32), Vector3(0, -0.3, 0))
	var scorch := box(window, Vector3(0.1, 0.32, 0.01), "char", Vector3(w / 2.0 + 0.05, 1.56, 0.115))
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 5:
		var h := 0.24 + (i % 3) * 0.025
		box(window, Vector3(0.05, h, 0.17), "book%d" % (i + 1), Vector3(-0.42 + i * 0.065, 1.01 + h / 2.0, 0.17), Vector3(0, 0, -0.06 if i == 4 else 0.0))
	var lamp := cyl(window, 0.06, 0.08, 0.16, "lamp", Vector3(0.42, 1.09, 0.17))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color("ffd7a0")
	light.light_energy = 0.7
	light.omni_range = 4.0
	light.position = Vector3(0.42, 1.25, 0.4)
	window.add_child(light)
	# the bench under the window
	box(window, Vector3(1.6, 0.07, 0.38), "wood", Vector3(0, 0.45, 1.25))
	for x in [-0.65, 0.65]:
		box(window, Vector3(0.07, 0.44, 0.32), "dark", Vector3(x, 0.22, 1.25))
	# the loose page
	page = Node3D.new()
	add_child(page)
	var q := quad(page, Vector2(0.2, 0.27), "paper", Vector3.ZERO)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var back := quad(page, Vector2(0.2, 0.27), "paper", Vector3.ZERO, Vector3(0, PI, 0))
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	page.visible = false
	# the light deep in the forest, one breath at the end of the night
	forest_light = quad(self, Vector2(2.2, 2.2), "glow", Vector3(2090, 31.0, -20.0))
	forest_light.visible = false


## The page: "sill" (on the sill, hidden), "float" (over the garden, drifting away), "home" (flying back), "eaves" (blown
## up against the gable for a moment).
func page_start() -> void:
	_page.mode = "float"
	_page.t = 0.0
	_page.drift = 0.0
	page.visible = true
	page.global_position = _page_float()


func _page_float() -> Vector3:
	var w: Vector3 = at("sill")
	var out := window.global_basis.z.normalized()
	var d := 3.6 + float(_page.drift)
	return w + out * d + Vector3(0, 0.45 + sin(_t * 1.3) * 0.18, 0) + window.global_basis.x * sin(_t * 0.4) * 0.6


func page_floating() -> bool:
	return page != null and page.visible and str(_page.mode) == "float"


func page_back() -> void:
	_page.mode = "home"
	_page.t = 0.0
	_page.from = page.global_position


func page_eaves() -> void:
	_page.mode = "eaves"
	_page.t = 0.0
	_page.from = page.global_position


func page_wobble() -> void:
	_page["wob"] = 1.0


func _page_tick(dt: float) -> void:
	_page.t = float(_page.t) + dt
	match str(_page.mode):
		"float":
			_page.drift = minf(3.0, float(_page.drift) + dt * 0.12)
			page.global_position = page.global_position.lerp(_page_float(), minf(1.0, dt * 2.0))
			page.rotation = Vector3(sin(_t * 1.7) * 0.5 + float(_page.get("wob", 0.0)) * sin(_t * 30.0) * 0.4, _t * 0.6, sin(_t * 1.1) * 0.4)
			_page["wob"] = maxf(0.0, float(_page.get("wob", 0.0)) - dt * 1.5)
		"home":
			var k := minf(1.0, float(_page.t) / 1.3)
			page.global_position = (_page.from as Vector3).lerp(at("sill"), smoothstep(0.0, 1.0, k)) + Vector3(0, sin(k * PI) * 0.6, 0)
			page.rotation = Vector3(-PI / 2.0 * k, 0, 0)
			if k >= 1.0:
				_page.mode = "sill"
				page.visible = false
		"eaves":
			var k2 := float(_page.t)
			var top: Vector3 = window.to_global(Vector3(0, 5.6, 0.4))
			if k2 < 0.7:
				page.global_position = (_page.from as Vector3).lerp(top, smoothstep(0.0, 1.0, k2 / 0.7))
			elif k2 > 1.6:
				var k3 := minf(1.0, (k2 - 1.6) / 1.6)
				page.global_position = top.lerp(_page_float(), k3)
				page.rotation.z = sin(_t * 6.0) * 0.6
				if k3 >= 1.0:
					_page.mode = "float"


func light_in_forest(on: bool) -> void:
	if forest_light:
		forest_light.visible = on


func _build_stall() -> void:
	stall = _root_at("c_e1_stall")
	# against the west house's front wall: an awning, a drying rack of herb bunches, a dresser of jars, a counter
	box(stall, Vector3(0.5, 0.06, 3.6), "red", Vector3(0.25, 2.75, 0), Vector3(0, 0, -0.35))
	for z in [-1.7, 1.7]:
		box(stall, Vector3(0.08, 3.6, 0.08), "dark", Vector3(0.05, 1.8, z))
	box(stall, Vector3(0.08, 0.08, 3.5), "dark", Vector3(0.05, 3.55, 0))
	box(stall, Vector3(0.36, 0.05, 1.6), "wood", Vector3(0.18, 1.02, 0.85))
	box(stall, Vector3(0.36, 0.05, 1.6), "wood", Vector3(0.18, 2.02, 0.85))
	box(stall, Vector3(0.36, 0.05, 1.6), "wood", Vector3(0.18, 3.02, 0.85))
	for z in [0.07, 1.63]:
		box(stall, Vector3(0.36, 3.1, 0.05), "wood", Vector3(0.18, 1.55, z))
	var cols := ["jar", "jar", "blue", "jar", "jar"]
	for row in 2:
		for i in 5:
			cyl(stall, 0.08, 0.09, 0.2 + (i % 2) * 0.06, cols[(i + row) % 5], Vector3(0.18, 1.15 + row * 1.0 + (i % 2) * 0.03, 0.25 + i * 0.3))
	# herb bunches hanging head-down under the bar
	for i in 9:
		var z := -1.5 + i * 0.36
		cyl(stall, 0.07, 0.01, 0.42, "green" if i % 3 else "green2", Vector3(0.12, 3.25, z), Vector3(PI, 0, 0), 6)
	box(stall, Vector3(0.8, 0.95, 1.6), "wood", Vector3(1.3, 0.48, -0.75))
	box(stall, Vector3(0.9, 0.05, 1.7), "pale", Vector3(1.3, 0.97, -0.75))
	jar = Node3D.new()
	add_child(jar)
	cyl(jar, 0.09, 0.11, 0.26, "blue", Vector3(0, 0.13, 0))
	cyl(jar, 0.06, 0.06, 0.05, "pale", Vector3(0, 0.285, 0))
	_jar_home()
	for i in 6:
		var s := box(self, Vector3(0.07, 0.03, 0.06), "blue", Vector3.ZERO, Vector3(0, i, 0))
		s.visible = false
		shards.append(s)


func _jar_shelf() -> Vector3:
	return stall.to_global(Vector3(0.18, 3.05, 1.2))


func _jar_home() -> void:
	if jar == null:
		return
	_jar.mode = "shelf"
	jar.global_position = _jar_shelf()
	jar.rotation = Vector3.ZERO
	jar.visible = true


## The jar: "ok" floats down into the herbalist's hands; "strong" leaps off and smashes; "weak" rocks.
func jar_gust(kind: String, dir: Vector3) -> void:
	_jar.t = 0.0
	_jar.from = jar.global_position
	if kind == "ok":
		_jar.mode = "down"
		_jar.to = _place("c_e1_herbShop") + Vector3(-0.45, 1.05, 0.0)
	elif kind == "strong":
		_jar.mode = "smash"
		var d := Vector3(dir.x, 0, dir.z).normalized() if Vector3(dir.x, 0, dir.z).length() > 0.01 else Vector3.RIGHT
		var to: Vector3 = _jar.from + d * 3.4
		to.y = _ground(to.x, to.z, to.y + 4.0)
		_jar.to = to
	else:
		_jar.mode = "rock"


func _jar_tick(dt: float) -> void:
	_jar.t = float(_jar.t) + dt
	var k: float = _jar.t
	match str(_jar.mode):
		"rock":
			jar.rotation.x = sin(k * 22.0) * 0.18 * maxf(0.0, 1.0 - k)
			if k > 1.0:
				_jar.mode = "shelf"
				jar.rotation = Vector3.ZERO
		"down":
			var u := minf(1.0, k / 2.4)
			jar.global_position = (_jar.from as Vector3).lerp(_jar.to, smoothstep(0.0, 1.0, u)) + Vector3(sin(u * PI * 2.0) * 0.25, 0, 0)
			jar.rotation.z = sin(u * PI * 3.0) * 0.2
			if u >= 1.0:
				_jar.mode = "held"
		"smash":
			var u2 := minf(1.0, k / 0.55)
			jar.global_position = (_jar.from as Vector3).lerp(_jar.to, u2) + Vector3(0, sin(u2 * PI) * 0.9, 0)
			jar.rotation.x += dt * 12.0
			if u2 >= 1.0:
				jar.visible = false
				for i in shards.size():
					var s: MeshInstance3D = shards[i]
					var a := i * TAU / shards.size()
					s.global_position = (_jar.to as Vector3) + Vector3(cos(a) * (0.25 + i * 0.07), 0.03, sin(a) * (0.3 + i * 0.05))
					s.visible = true
				B.burst((_jar.to as Vector3) + Vector3(0, 0.2, 0), Color("9fd38a"), 0.45)
				_jar.mode = "broken"
				_jar.t = 0.0
		"broken":
			if k > 1.6:
				for s in shards:
					s.visible = false
				_jar_home()


func jar_busy() -> bool:
	return str(_jar.mode) in ["down", "smash", "broken", "rock"]


func _build_vane() -> void:
	var h := _place("c_e1_clockHouse")
	vane = Node3D.new()
	add_child(vane)
	# the clock face under the north gable, the vane on the ridge's north end
	var face := Node3D.new()
	face.position = Vector3(h.x, 25.3, 69.82)
	add_child(face)
	cyl(face, 0.5, 0.5, 0.06, "plaster", Vector3.ZERO, Vector3(PI / 2.0, 0, 0), 16)
	cyl(face, 0.56, 0.56, 0.04, "dark", Vector3(0, 0, 0.02), Vector3(PI / 2.0, 0, 0), 16)
	box(face, Vector3(0.04, 0.32, 0.02), "iron", Vector3(0, 0.13, -0.05))
	box(face, Vector3(0.24, 0.04, 0.02), "iron", Vector3(0.1, 0, -0.05))
	vane.position = Vector3(h.x, 28.9, 70.6)
	cyl(vane, 0.03, 0.04, 1.4, "iron", Vector3(0, 0.7, 0))
	for k in 4:
		var a := k * PI / 2.0
		box(vane, Vector3(0.03, 0.03, 0.5), "iron", Vector3(sin(a) * 0.22, 1.0, cos(a) * 0.22), Vector3(0, a, 0))
	vane_arrow = Node3D.new()
	vane_arrow.position = Vector3(0, 1.45, 0)
	vane.add_child(vane_arrow)
	box(vane_arrow, Vector3(0.03, 0.03, 1.1), "iron", Vector3.ZERO)
	# the rooster: body, tail plate, head and beak (the beak points +z of the arrow)
	box(vane_arrow, Vector3(0.03, 0.3, 0.36), "iron", Vector3(0, 0.18, 0.12))
	box(vane_arrow, Vector3(0.03, 0.34, 0.16), "iron", Vector3(0, 0.26, -0.16), Vector3(0.4, 0, 0))
	box(vane_arrow, Vector3(0.03, 0.12, 0.1), "iron", Vector3(0, 0.38, 0.3))
	box(vane_arrow, Vector3(0.03, 0.03, 0.08), "iron", Vector3(0, 0.37, 0.38))
	box(vane_arrow, Vector3(0.03, 0.1, 0.18), "iron", Vector3(0, 0.0, -0.5))
	set_vane(-PI / 2.0)


## yaw of the beak (0 = +z, PI = -z: north).
func set_vane(yaw: float) -> void:
	if vane_arrow:
		vane_arrow.rotation.y = yaw


func _build_fountain() -> void:
	fountain = _root_at("c_e1_fountain")
	cyl(fountain, 1.6, 1.7, 0.55, "stone", Vector3(0, 0.27, 0), Vector3.ZERO, 20)
	cyl(fountain, 1.42, 1.42, 0.06, "water", Vector3(0, 0.48, 0), Vector3.ZERO, 20)
	cyl(fountain, 0.2, 0.26, 1.5, "stone", Vector3(0, 0.95, 0), Vector3.ZERO, 10)
	cyl(fountain, 0.5, 0.25, 0.18, "stone", Vector3(0, 1.72, 0), Vector3.ZERO, 14)
	cyl(fountain, 0.44, 0.44, 0.04, "water", Vector3(0, 1.8, 0), Vector3.ZERO, 14)
	# a flower trough on the rim, the Alsatian way
	box(fountain, Vector3(0.9, 0.22, 0.26), "wood", Vector3(0, 0.66, 1.55))
	for i in 5:
		ball(fountain, 0.09, "pink" if i % 2 else "white", Vector3(-0.34 + i * 0.17, 0.82, 1.55))


# ---- forest -------------------------------------------------------------------------------------------------------------

func _build_forest() -> void:
	if _built.has("forest"):
		return
	_built["forest"] = true
	_build_line()
	_build_cloud()
	_build_fran_yard()
	_build_shed()
	_build_geckos()
	_build_plants()
	_build_trunk()


func _build_line() -> void:
	line_set = _root_at("c_e1_line")
	# each pole stands on its own ground (the meadow falls 0.6 m along the line) and is set 0.12 m into it; the line
	# stays level 2.2 m over the middle
	for x in [-3.2, 3.2]:
		var w: Vector3 = line_set.transform * Vector3(x, 0, 0)
		var foot := _terrain(w.x, w.z) - line_set.position.y - 0.12
		cyl(line_set, 0.05, 0.06, 2.2 - foot, "wood", Vector3(x, (2.2 + foot) * 0.5, 0))
	box(line_set, Vector3(6.4, 0.012, 0.012), "cloth", Vector3(0, 2.02, 0))
	for i in 3:
		var s := box(line_set, Vector3(1.2, 1.0, 0.02), "cloth" if i != 1 else "cloth2", Vector3(-2.0 + i * 1.6, 1.5, 0))
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	box(line_set, Vector3(1.2, 0.02, 1.0), "cloth", Vector3(0.6, 0.02, 0.9), Vector3(0, 0.3, 0))


## The trail's rests (places c_e1_rest0 … c_e1_rest5): the first by the forest edge, the last by the washing line.
func trail() -> Array:
	var out: Array = []
	for i in 6:
		var p := _place("c_e1_rest%d" % i)
		if p != Vector3.ZERO:
			out.append(Vector3(p.x, _terrain(p.x, p.z) + 0.9, p.z))
	return out


func _build_cloud() -> void:
	cloud = Node3D.new()
	add_child(cloud)
	var n: int = 9 + int(clampf(float(G.quality.get("density", 1.0)) if G.quality is Dictionary else 1.0, 0.5, 2.0) * 4.0)
	_fly_seed.resize(n * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 711
	for i in n:
		var f := Node3D.new()
		cloud.add_child(f)
		var wid: String = ["wing2", "wing", "wing3"][i % 3]
		for s in [-1.0, 1.0]:
			var w := Node3D.new()
			f.add_child(w)
			# a broad forewing ahead, a smaller hindwing behind: the shape reads as a butterfly, not a scrap
			for face in [-PI / 2.0, PI / 2.0]:
				var sw: float = s * (1.0 if face < 0.0 else -1.0)   # the back face's sweep mirrors with its turn
				var q := quad(w, Vector2(0.12, 0.085), wid, Vector3(s * 0.062, 0, -0.022), Vector3(face, 0, sw * 0.25))
				q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var h := quad(w, Vector2(0.075, 0.06), wid, Vector3(s * 0.042, 0, 0.04), Vector3(face, 0, -sw * 0.3))
				h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flies.append(f)
		_fly_seed[i * 4] = rng.randf() * TAU
		_fly_seed[i * 4 + 1] = rng.randf_range(0.4, 1.3)
		_fly_seed[i * 4 + 2] = rng.randf_range(0.6, 1.4)
		_fly_seed[i * 4 + 3] = rng.randf_range(-0.3, 0.6)
	cloud.visible = false


func set_cloud(p: Vector3, moving: bool) -> void:
	_cloud.pos = p
	_cloud.moving = moving
	_cloud.on = true


func scatter_fx(p: Vector3) -> void:
	_cloud["burst"] = 1.0
	B.burst(p, Color("fbf3c8"), 0.3)


func _cloud_tick(dt: float) -> void:
	var c: Vector3 = _cloud.pos
	var spread := 0.7 + (1.6 if _cloud.moving else 0.0) + float(_cloud.get("burst", 0.0)) * 3.0
	_cloud["burst"] = maxf(0.0, float(_cloud.get("burst", 0.0)) - dt * 0.8)
	for i in flies.size():
		var f: Node3D = flies[i]
		var ph: float = _fly_seed[i * 4]
		var sp: float = _fly_seed[i * 4 + 1]
		var r: float = _fly_seed[i * 4 + 2] * spread
		var a := ph + _t * sp
		f.position = c + Vector3(cos(a) * r, _fly_seed[i * 4 + 3] + sin(a * 1.7) * 0.35, sin(a * 0.9) * r)
		f.rotation.y = -a
		var flap := sin(_t * (14.0 + sp * 6.0) + ph) * 1.0
		(f.get_child(0) as Node3D).rotation.z = flap
		(f.get_child(1) as Node3D).rotation.z = -flap


## The cloud comes down on Fran at the end of the trail (her hat and fingers).
func cloud_on(p: Vector3) -> void:
	set_cloud(p, false)


func _build_fran_yard() -> void:
	fran_yard = _root_at("c_e1_table")
	box(fran_yard, Vector3(1.4, 0.07, 0.8), "pale", Vector3(0, 0.76, 0))
	for x in [-0.6, 0.6]:
		for z in [-0.32, 0.32]:
			box(fran_yard, Vector3(0.07, 0.74, 0.07), "wood", Vector3(x, 0.37, z))
	# benches; Fran's (-z, c_e1_tableFran) 12 cm further out than Elaina's: seated at 0.72 m her forearms and hands
	# went into the table's edge
	for z in [-0.84, 0.72]:
		box(fran_yard, Vector3(1.3, 0.06, 0.3), "wood", Vector3(0, 0.45, z))
	# yesterday's bread, two cups
	box(fran_yard, Vector3(0.26, 0.1, 0.14), "jar", Vector3(0, 0.84, 0), Vector3(0, 0.3, 0))
	for x in [-0.4, 0.4]:
		cyl(fran_yard, 0.04, 0.035, 0.07, "plaster", Vector3(x, 0.835, 0.12))
	var porch := _root_at("c_e1_porch")
	box(porch, Vector3(1.6, 0.07, 0.42), "wood", Vector3(0, 0.45, 0))
	for x in [-0.66, 0.66]:
		box(porch, Vector3(0.07, 0.44, 0.36), "dark", Vector3(x, 0.22, 0))
	box(porch, Vector3(1.6, 0.4, 0.06), "wood", Vector3(0, 0.75, -0.2))


func _build_shed() -> void:
	shed = _root_at("c_e1_bath")
	# a timber lean-to: floor, back (north) and front (south) walls, the west wall with a small high window, a sloping
	# roof; open to the east (the doorway she blows from)
	box(shed, Vector3(3.2, 0.1, 2.6), "dark", Vector3(0, 0.05, 0))
	box(shed, Vector3(3.2, 2.3, 0.08), "wood", Vector3(0, 1.15, -1.3))
	box(shed, Vector3(3.2, 2.0, 0.08), "wood", Vector3(0, 1.0, 1.3))
	box(shed, Vector3(0.08, 1.4, 2.6), "wood", Vector3(-1.6, 0.7, 0))
	box(shed, Vector3(0.08, 0.5, 2.6), "wood", Vector3(-1.6, 2.15, 0))
	for z in [-0.75, 0.75]:
		box(shed, Vector3(0.08, 0.5, 1.1), "wood", Vector3(-1.6, 1.65, z))
	box(shed, Vector3(3.5, 0.08, 3.0), "dark", Vector3(0, 2.38, 0), Vector3(0.12, 0, 0))
	box(shed, Vector3(0.12, 2.3, 0.12), "dark", Vector3(1.58, 1.15, -1.25))
	box(shed, Vector3(0.12, 2.3, 0.12), "dark", Vector3(1.58, 1.15, 1.25))
	cyl(shed, 0.62, 0.55, 0.56, "wood", Vector3(-0.5, 0.38, 0), Vector3.ZERO, 14)
	cyl(shed, 0.55, 0.55, 0.04, "water", Vector3(-0.5, 0.6, 0), Vector3.ZERO, 14)
	box(shed, Vector3(0.36, 0.4, 0.36), "pale", Vector3(0.7, 0.2, -0.8))
	spider = Node3D.new()
	add_child(spider)
	ball(spider, 0.055, "spider", Vector3.ZERO, Vector3(1.0, 0.8, 1.25))
	ball(spider, 0.035, "spider", Vector3(0, 0.01, 0.07))
	for s in [-1.0, 1.0]:
		for i in 4:
			box(spider, Vector3(0.11, 0.008, 0.008), "spider", Vector3(s * 0.06, -0.01, -0.04 + i * 0.03), Vector3(0, s * (0.5 - i * 0.3), s * 0.5))
	var thread := box(spider, Vector3(0.004, 1.0, 0.004), "thread", Vector3(0, 0.5, 0))
	thread.name = "thread"
	_spider_home()
	spider.visible = false


func _spider_home() -> void:
	if spider and shed:
		spider.global_position = shed.to_global(Vector3(-0.5, 0.7, 0.58))
		spider.rotation = Vector3.ZERO


## "ok": out through the window on its thread like a seed; "strong": flat against the planks, then back; "weak": swings.
func spider_gust(kind: String, dir: Vector3) -> void:
	_spider.t = 0.0
	_spider.from = spider.global_position
	match kind:
		"ok":
			_spider.mode = "out"
			_spider.to = at("shedWindow") + shed.global_basis.x * -3.0 + Vector3(0, -0.6, 0)
		"strong":
			_spider.mode = "slam"
			var d := Vector3(dir.x, 0, dir.z).normalized()
			_spider.to = spider.global_position + d * 1.0 + Vector3(0, 0.4, 0)
		_:
			_spider.mode = "swing"


func _spider_tick(dt: float) -> void:
	_spider.t = float(_spider.t) + dt
	var k: float = _spider.t
	match str(_spider.mode):
		"rim":
			spider.rotation.y = sin(_t * 0.7) * 0.3
		"swing":
			spider.rotation.z = sin(k * 6.0) * 0.5 * maxf(0.0, 1.0 - k / 1.5)
			if k > 1.5:
				_spider.mode = "rim"
		"slam":
			var u := minf(1.0, k / 0.25)
			if k < 1.6:
				spider.global_position = (_spider.from as Vector3).lerp(_spider.to, u)
			else:
				var u2 := minf(1.0, (k - 1.6) / 1.4)
				spider.global_position = (_spider.to as Vector3).lerp(_spider.from, u2)
				if u2 >= 1.0:
					_spider.mode = "rim"
		"out":
			var u3 := minf(1.0, k / 2.6)
			var w: Vector3 = at("shedWindow")
			var p: Vector3
			if u3 < 0.5:
				p = (_spider.from as Vector3).lerp(w, smoothstep(0.0, 1.0, u3 * 2.0))
			else:
				p = w.lerp(_spider.to, smoothstep(0.0, 1.0, (u3 - 0.5) * 2.0)) + Vector3(0, sin((u3 - 0.5) * PI * 2.0) * 0.4, 0)
			spider.global_position = p
			spider.rotation.z = sin(k * 5.0) * 0.4
			if u3 >= 1.0:
				_spider.mode = "gone"
				spider.visible = false


func spider_busy() -> bool:
	return str(_spider.mode) in ["swing", "slam", "out"]


func _build_geckos() -> void:
	for row in GECKOS:
		var n := Node3D.new()
		add_child(n)
		ball(n, 0.035, "gecko", Vector3(0, 0, 0), Vector3(0.8, 0.45, 2.0))
		ball(n, 0.024, "gecko", Vector3(0, 0.005, 0.085), Vector3(1.0, 0.7, 1.2))
		cyl(n, 0.004, 0.014, 0.12, "gecko", Vector3(0, 0, -0.12), Vector3(PI / 2.0, 0, 0), 5)
		for s in [-1.0, 1.0]:
			for z in [-0.035, 0.04]:
				box(n, Vector3(0.05, 0.008, 0.012), "gecko", Vector3(s * 0.035, -0.008, z), Vector3(0, s * 0.4, 0))
		var y: float = row[2] if float(row[2]) > 10.0 else _terrain(row[1], row[3]) + float(row[2])
		var home := Vector3(row[1], y, row[3])
		n.position = home
		var kind: String = row[0]
		if kind == "wall":
			n.rotation = Vector3(-PI / 2.0, 0, 0)        # flat on the south face, head up
		elif kind == "tree":
			n.rotation = Vector3(-PI / 2.0, 0, 0)
		else:
			n.rotation.y = float(row[4])
		n.visible = false
		geckos.append({"node": n, "home": home, "pos": home, "free": true, "darts": 0, "kind": kind, "t": -1.0, "from": home, "to": home})


func geckos_reset() -> void:
	_build_forest()
	for g in geckos:
		g.free = true
		g.darts = 0
		g.pos = g.home
		g.node.position = g.home
		g.node.visible = true
	_spawn_plank()


func _spawn_plank() -> void:
	var C = G.sys("craft")
	if C == null:
		return
	if plank != null and is_instance_valid(plank):
		return
	var g: Dictionary = geckos[4]
	_plank_home = (g.home as Vector3) + Vector3(0, 0.12, 0)
	plank = C.spawn("plank", _plank_home, {"yaw": 0.4, "sleep": true})


func gecko_count() -> int:
	return geckos.size()


func gecko_free(i: int) -> bool:
	if i < 0 or i >= geckos.size() or not geckos[i].free:
		return false
	# the fifth hides under a plank: free once the plank has been lifted off it with the star thread
	if geckos[i].kind == "plank" and plank != null and is_instance_valid(plank):
		return (plank as Node3D).global_position.distance_to(_plank_home) > 0.6
	return true


func gecko_pos(i: int) -> Vector3:
	return geckos[i].node.global_position


## A dart 2–3 m along its surface (alternating sides); false when it has nowhere to go (it stays).
func gecko_dart(i: int) -> bool:
	var g: Dictionary = geckos[i]
	if g.kind == "plank" and not gecko_free(i):
		return false
	g.darts = int(g.darts) + 1
	var s := 1.0 if int(g.darts) % 2 else -1.0
	var off := Vector3(s * 2.4, 0, 0)
	if g.kind == "wall":
		off = Vector3(s * 2.2, 0.0, 0.0)
	elif g.kind == "tree":
		off = Vector3(0, s * 0.6, 0)
	elif g.kind == "roof":
		off = Vector3(0, 0, s * 2.4)
	elif g.kind == "rock":
		off = Vector3(s * 0.8, 0, s * 0.6)
	var to: Vector3 = (g.home as Vector3) + off * (0.5 + 0.5 * float(int(g.darts) % 2))
	if g.kind == "plank":
		to = (g.home as Vector3) + Vector3(s * 1.2, 0, 0.8)
		to.y = _terrain(to.x, to.z) + 0.06
	g.node.position = to
	B.burst(to + Vector3(0, 0.05, 0), Color("c8d8a0"), 0.15)
	return true


func gecko_catch(i: int) -> void:
	geckos[i].free = false
	geckos[i].node.visible = false
	B.burst(geckos[i].node.global_position, Color("f6e7a6"), 0.25)


func _build_plants() -> void:
	var c := _place("c_e1_greens")
	for k in PLANTS:
		var row: Array = PLANTS[k]
		var p := Vector3(c.x + row[1].x, 0.0, c.z + row[1].y)
		p.y = _terrain(p.x, p.z)
		var n := Node3D.new()
		n.position = p
		add_child(n)
		match k:
			"garlic", "lily":
				for i in 5:
					var a := i * TAU / 5.0
					box(n, Vector3(0.07, 0.26, 0.01), "green" if k == "garlic" else "leafdark", Vector3(cos(a) * 0.05, 0.13, sin(a) * 0.05), Vector3(0.25 * sin(a), a, 0.25 * cos(a)))
				if k == "garlic":
					ball(n, 0.04, "white", Vector3(0, 0.3, 0), Vector3(1.0, 0.6, 1.0))
				else:
					for i in 4:
						ball(n, 0.014, "white", Vector3(0.03, 0.2 - i * 0.03, 0.02))
			"sorrel", "arum":
				for i in 6:
					var a := i * TAU / 6.0
					box(n, Vector3(0.05 if k == "sorrel" else 0.09, 0.2, 0.01), "green2" if k == "sorrel" else "leafdark", Vector3(cos(a) * 0.04, 0.1, sin(a) * 0.04), Vector3(0.35 * sin(a), a, 0.35 * cos(a)))
			"chick", "pimp":
				for i in 7:
					var a := i * TAU / 7.0
					box(n, Vector3(0.02, 0.02, 0.14), "green2", Vector3(cos(a) * 0.07, 0.04, sin(a) * 0.07), Vector3(0, a, 0))
					if i % 2 == 0:
						ball(n, 0.014, "white" if k == "chick" else "pink", Vector3(cos(a) * 0.12, 0.06, sin(a) * 0.12))
		n.visible = false
		plants[k] = {"node": n, "pos": p + Vector3(0, 0.2, 0), "there": true, "edible": bool(row[0])}


func greens_reset() -> void:
	_build_forest()
	for k in plants:
		plants[k].there = true
		plants[k].node.visible = true


func plant_ids() -> Array:
	return plants.keys()


func plant_pos(id: String) -> Vector3:
	return plants[id].pos


func plant_there(id: String) -> bool:
	return plants.has(id) and plants[id].there


func plant_edible(id: String) -> bool:
	return plants.has(id) and plants[id].edible


func plant_pick(id: String) -> void:
	plants[id].there = false
	plants[id].node.visible = false
	B.burst(plants[id].pos, Color("cfe8a8"), 0.2)


func _build_trunk() -> void:
	trunk = _root_at("c_e1_trunk")
	# the 6.4 m log lies along the slope under it (both ends on the ground; tools/audit/clip_audit.gd)
	var e0: Vector3 = trunk.transform * Vector3(-3.2, 0, 0)
	var e1: Vector3 = trunk.transform * Vector3(3.2, 0, 0)
	var h0 := _terrain(e0.x, e0.z)
	var h1 := _terrain(e1.x, e1.z)
	trunk.position.y = minf(trunk.position.y, (h0 + h1) * 0.5)
	trunk.rotation.z = atan2(h1 - h0, 6.4)
	cyl(trunk, 0.4, 0.48, 6.4, "wood", Vector3(0, 0.42, 0), Vector3(0, 0, PI / 2.0), 12)
	cyl(trunk, 0.5, 0.5, 0.06, "pale", Vector3(-3.2, 0.42, 0), Vector3(0, 0, PI / 2.0), 12)
	# seven branches; four marked with a charcoal cross
	var rows := [[-2.4, 0.5, true], [-1.5, -0.4, false], [-0.6, 0.7, true], [0.3, -0.6, true], [1.1, 0.3, false], [1.9, -0.5, false], [2.6, 0.6, true]]
	for r in rows:
		var bn := Node3D.new()
		bn.position = Vector3(r[0], 0.75, 0.0)
		bn.rotation = Vector3(float(r[1]), 0, 0.15)
		trunk.add_child(bn)
		cyl(bn, 0.05, 0.08, 1.4, "wood", Vector3(0, 0.7, 0), Vector3.ZERO, 7)
		for s in [-1.0, 1.0]:
			cyl(bn, 0.02, 0.035, 0.55, "wood", Vector3(s * 0.15, 1.05, 0), Vector3(0, 0, s * -0.7), 5)
		if r[2]:
			box(bn, Vector3(0.012, 0.2, 0.012), "char", Vector3(0, 0.55, 0.085), Vector3(0, 0, 0.7))
			box(bn, Vector3(0.012, 0.2, 0.012), "char", Vector3(0, 0.55, 0.085), Vector3(0, 0, -0.7))
		branches.append({"node": bn, "marked": r[2], "cut": false, "shake": 0.0, "fall": -1.0, "rest": bn.rotation})
	trunk.visible = false


func trunk_reset() -> void:
	_build_forest()
	trunk.visible = true
	for b in branches:
		b.cut = false
		b.fall = -1.0
		b.shake = 0.0
		b.node.rotation = b.rest
		b.node.position.y = 0.75


## The uncut branch nearest the last gust's line (its middle), or null.
func branch_aimed():
	_aimed = -1
	var best := 1.6
	for i in branches.size():
		var b: Dictionary = branches[i]
		if b.cut:
			continue
		var p: Vector3 = (b.node as Node3D).to_global(Vector3(0, 0.6, 0))
		var c: Vector3 = p - (_last_cast.pos as Vector3)
		var along := c.dot(_last_cast.dir)
		if along < 0.0:
			continue
		var miss := (c - (_last_cast.dir as Vector3) * along).length()
		if miss < best:
			best = miss
			_aimed = i
	return (branches[_aimed].node as Node3D).to_global(Vector3(0, 0.6, 0)) if _aimed >= 0 else null


## The branch the last gust hit: its index when marked; -2 when it was an unmarked one (it shakes); -1 none.
func branch_hit() -> int:
	if _aimed < 0:
		return -1
	if not branches[_aimed].marked:
		branch_shake(_aimed)
		return -2
	return _aimed


func branch_shake(i: int) -> void:
	if i >= 0:
		branches[i].shake = 1.0


func branch_cut(i: int, rough: bool) -> void:
	var b: Dictionary = branches[i]
	b.cut = true
	b.fall = 0.0
	B.burst((b.node as Node3D).to_global(Vector3(0, 0.2, 0)), Color("e8d8b0") if not rough else Color("b09070"), 0.3)


func _branch_tick(dt: float) -> void:
	for b in branches:
		var n: Node3D = b.node
		if float(b.fall) >= 0.0:
			b.fall = float(b.fall) + dt
			var k := minf(1.0, float(b.fall) / 0.7)
			n.rotation.x = lerpf((b.rest as Vector3).x, PI / 2.0 * signf((b.rest as Vector3).x + 0.01), k)
			n.position.y = lerpf(0.75, 0.15, k)
			n.position.z = lerpf(0.0, 0.9 * signf((b.rest as Vector3).x + 0.01), k)
			if k >= 1.0:
				b.fall = -2.0
		elif float(b.shake) > 0.0:
			b.shake = maxf(0.0, float(b.shake) - dt * 1.6)
			n.rotation.z = 0.15 + sin(_t * 30.0) * 0.12 * float(b.shake)


# ---- small set moves for the scenes ---------------------------------------------------------------------------------------

func thump() -> void:
	var at_p := _place("c_e1_porch") + Vector3(0, 0.6, 0)
	B.burst(at_p, Color("f3e2b8"), 0.12)
