extends RefCounted
## A small wayside scene, independent of the errand counters. Save the outcome,
## never an interpolated transform. All three routes work before meeting Nera.
const Geo := preload("res://systems/life/ambient_geo.gd")
const Plants := preload("res://systems/world/field_plants.gd")
# The gravel shore where the east brook runs into the Mirror Lake, its other bank 32 m across. The map's generator knows
# nothing of this scene (tools/map/gen-map.mjs keeps the ground of data, not of code): test_ferry.gd looks at the ground.
const HOME := Vector2(422.0, 356.7)
const LOST := Vector3(438.0, 0.0, 358.15)
const BOW := Vector3(422.9, 0.74, 359.1)
const ACROSS := Vector2(434.0, 390.5)
const KEY := "journey_ferry"
const NPC := "nera"
const ACTOR := {"asset": "char_elaina_father", "face": 1.15,
	"tint": [["coat", 0x56798a], ["blouse|collar", 0xffe6bc], ["Hair", 0xaf9076]]}

var E
var home: Vector3
var scene: Node3D
var boat: Node3D
var lamp: Node3D
var reply: Node3D
var tray: MeshInstance3D
var light: OmniLight3D
var route := ""
var elapsed := 0.0
var ripple_t := 0.0
var launch := Vector3.ZERO
var carrying: bool:
	get: return stage() in ["held", "found"]
var done: bool:
	get: return stage() in ["wind", "walk", "thread"]


func _init(errands) -> void:
	E = errands
	home = Vector3(HOME.x, G.sys("world").height_at(HOME.x, HOME.y), HOME.y)
	var I = G.sys("interact")
	if I:
		I.add({"pos": LOST, "radius": 2.55, "priority": 2, "prompt": G.t("client.ferry.pick"),
			"enabled": available, "on_interact": take})
	var craft = G.sys("craft")
	if craft:
		craft.add_reel(thread_point, pull)


func stage() -> String:
	var sv = G.sys("save")
	return str(sv.flags().get(KEY, "")) if sv else ""


func _remember(value: String) -> void:
	var sv = G.sys("save")
	sv.flags()[KEY] = value
	sv.flags()["journey_ferry_at"] = float(sv.state.get("playTime", 0.0))
	E.dirty()
	E.save_quiet()


func available() -> bool:
	return scene != null and scene.visible and route == "" and stage() in ["", "seen", "promise"]


func restore() -> void:
	route = ""
	elapsed = 0.0
	if scene:
		_place()


func _place() -> void:
	lamp.visible = not carrying
	tray.visible = not done
	lamp.position = BOW if done else LOST
	reply.visible = done


func take() -> void:
	if not available():
		return
	_remember("held" if stage() == "promise" else "found")
	_place()
	E.burst("pickup", LOST)
	E.sfx("bell_small", {"pos": LOST})
	E.toast(G.t("client.ferry.held"), {"dur": 4})


func talk() -> void:
	var S = G.sys("story")
	if not S or not S.dialogue or route != "":
		return
	var lines := []
	if carrying:
		var first := stage() == "found"
		_finish("walk")
		lines.append({"who": "elaina", "text": G.t("client.ferry.ask" if first else "client.ferry.hand")})
		lines.append({"who": NPC, "text": G.t("client.ferry.recognize" if first else "client.ferry.walk")})
	elif done:
		lines.append({"who": NPC, "text": G.t("client.ferry.after")})
		lines.append({"who": NPC, "text": G.t("client.ferry.reeds")})
	elif stage() == "promise":
		lines.append({"who": NPC, "text": G.t("client.ferry.wait")})
	else:
		lines.append({"who": NPC, "text": G.t("client.ferry.offer")})
		lines.append({"who": "elaina", "text": G.t("client.ferry.reply")})
		lines.append({"who": NPC, "text": G.t("client.ferry.wait")})
	var res = await S.dialogue.play(lines, {"npc": NPC, "id": KEY})
	if not res.get("aborted", false) and available():
		_remember("promise")


func thread_point():
	if route == "thread" or available():
		return lamp.global_position + Vector3.UP * 0.38
	return null


func pull() -> bool:
	if not available():
		return false
	_start("thread")
	return true


func gust(origin: Vector3, direction: Vector3) -> bool:
	if not available() or origin.distance_squared_to(LOST) > 24.0 * 24.0:
		return false
	var delta := lamp.global_position + Vector3.UP * 0.26 - origin
	var along := direction.dot(delta)
	if along < 0.05 or (delta - direction * along).length() > 1.25 + 0.085 * along:
		return false
	# Keep a gust on the far side of the bank from passing through the hillside.
	var world = G.sys("world")
	for i in range(1, 8):
		var p := origin + delta * (i / 8.0)
		if world.height_at(p.x, p.z) > p.y + 0.15:
			return false
	_start("wind")
	return true


func _start(how: String) -> void:
	route = how
	launch = lamp.position
	elapsed = 0.0
	ripple_t = 0.0
	E.burst("hit_wind" if how == "wind" else "pickup", launch)
	E.sfx("splash", {"pos": launch, "vol": 0.55})


func _finish(how: String) -> void:
	route = ""
	_remember(how)
	_place()
	E.burst("lantern_ignite", BOW)
	E.sfx("bell_small", {"pos": BOW})
	var player = G.sys("player")
	if how != "walk" and player and player.pos.distance_squared_to(home) <= 35.0 * 35.0:
		E.toast(G.t("client.ferry.voice", {"words": G.t("client.ferry." + how)}), {"dur": 5})


func update(dt: float, p: Vector3) -> void:
	var dist := p.distance_squared_to(home)
	if dist > 100.0 * 100.0 and route == "":
		if scene:
			scene.visible = false
		return
	if scene == null:
		_build()
		_place()
	scene.visible = true
	var t: float = E.time
	if dist < 22.0 * 22.0 and stage() == "" and route == "":
		_remember("seen")
		E.toast(G.t("client.ferry.find"), {"dur": 4})
	var bob := sin(t * 2.4) * 0.035
	light.light_energy = 0.85 + sin(t * 5.7) * 0.08
	lamp.rotation.z = 0.045 * sin(t * 2.0)
	if route == "":
		if not done:
			lamp.position = LOST + Vector3(sin(t * 0.78) * 0.34, bob, cos(t * 0.78) * 0.19)
		return
	elapsed += dt
	var u := clampf(elapsed / (2.65 if route == "wind" else 1.85), 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, u)
	var q := launch.lerp(BOW, s)
	if route == "wind":
		q.z += sin(s * PI) * 1.85
		q.y = bob + BOW.y * smoothstep(0.82, 1.0, s)
		ripple_t -= dt
		var water = G.sys("water")
		if ripple_t <= 0.0 and water:
			water.ripple(q.x, q.z, 0.6)
			ripple_t = 0.13
	else:
		q.y += sin(s * PI) * 1.6
	lamp.position = q
	if u >= 1.0:
		_finish(route)


func _build() -> void:
	scene = Node3D.new()
	scene.name = "ReedFerry"
	E.root.add_child(scene)
	_jetty()
	boat = TrialSculpt.make("rowboat")
	if boat:
		scene.add_child(boat)
		boat.position = Vector3(BOW.x, -0.25, BOW.z + 2.2)
		boat.rotation.y = PI
		# A solid bench and two sides leave the inside of the hull accessible.
		var hull := StaticBody3D.new()
		boat.add_child(hull)
		_board(hull, Vector3(0, 0.34, 0), Vector3(1.7, 0.32, 3.6))
		for side in [-1, 1]:
			_board(hull, Vector3(0.94 * side, 0.52, 0), Vector3(0.16, 0.5, 2.8))
	lamp = _lantern(scene)
	tray = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.3
	disc.bottom_radius = 0.24
	disc.height = 0.12
	disc.radial_segments = 12
	tray.mesh = disc
	tray.material_override = TrialSculpt.toon(Color("#9e4a33"))
	lamp.add_child(tray)
	tray.position.y = 0.035
	var thread := Geo.new()
	thread.colour(Geo.hex(0xe9b870))
	thread.tube([Vector3(-0.15, 0.09, 0.0), Vector3(-0.32, 0.03, 0.1),
		Vector3(-0.52, 0.02, 0.26), Vector3(-0.82, 0.025, 0.22)], 0.016, 5)
	var cord := MeshInstance3D.new()
	cord.mesh = thread.mesh()
	cord.material_override = TrialSculpt.toon(Color.WHITE, {"vertex_color": true})
	tray.add_child(cord)
	light = OmniLight3D.new()
	light.light_color = Color("#ffb35a")
	light.omni_range = 2.7
	light.shadow_enabled = false
	lamp.add_child(light)
	light.position.y = 0.36
	reply = _lantern(scene)
	var world = G.sys("world")
	reply.position = Vector3(ACROSS.x, world.height_at(ACROSS.x, ACROSS.y), ACROSS.y)


func _jetty() -> void:
	var deck := StaticBody3D.new()
	scene.add_child(deck)
	deck.position = Vector3(HOME.x - 1.15, 0.53, HOME.y + 2.65)
	var g := Geo.new()
	var oak := Geo.hex(0x865131)
	for i in 16:
		var z := i * 0.32 - 2.64
		g.colour(Geo.hex([0xa96a3b, 0x915834, 0xb2764c][i % 3]))
		g.box(-0.88, -0.13, z, 0.86 + 0.03 * sin(i), 0.0, z + 0.307)
		g.colour(Geo.hex(0x55403a))
		for x in [-0.71, 0.71]:
			g.box(x, 0.0, z + 0.12, x + 0.043, 0.006, z + 0.17)
	_board(deck, Vector3(0, -0.06, -0.08), Vector3(1.75, 0.13, 5.12))
	for x in [-0.79, 0.79]:
		g.colour(oak)
		g.box(x - 0.07, -0.25, -2.6, x + 0.07, -0.12, 2.5)
		for z in [-1.6, 0.25, 2.2]:
			var p := Vector3(x, 0.0, z)
			g.colour(oak)
			g.tube([p - Vector3.UP * 3.4, p + Vector3.UP * 0.54], 0.102, 9)
			g.colour(Geo.hex(0xddb06b))
			g.tube([p + Vector3.UP * 0.32, p + Vector3.UP * 0.43], 0.118, 9)
			_board(deck, p + Vector3.UP * 0.24, Vector3(0.2, 0.55, 0.2))
	g.colour(Geo.hex(0xc89355))
	g.tube([Vector3(0.8, 0.38, 0.25), Vector3(1.37, 0.12, -0.05), Vector3(2.05, 0.21, -0.24)], 0.026, 6)
	var mesh := MeshInstance3D.new()
	mesh.mesh = g.mesh()
	mesh.material_override = TrialSculpt.toon(Color.WHITE, {"vertex_color": true, "surface": "wood"})
	deck.add_child(mesh)
	var clumps := MultiMesh.new()
	clumps.mesh = Plants.new().make(2)
	clumps.transform_format = MultiMesh.TRANSFORM_3D
	clumps.instance_count = 28
	var world = G.sys("world")
	for i in clumps.instance_count:
		var x: float = HOME.x + [-4.0, 6.0, 11.3, 18.5][i / 7] + sin(i * 2.31) * 1.15
		var z := LOST.z - (x - HOME.x + 4.0) * 0.07 + 0.42 * cos(i * 1.95)
		var p := Vector3(x, world.height_at(x, z), z)
		var b := Basis(Vector3.UP, i * 2.4).scaled(Vector3.ONE * (0.89 + 0.31 * sin(i * 1.83)))
		clumps.set_instance_transform(i, Transform3D(b, p))
	var reeds := MultiMeshInstance3D.new()
	reeds.multimesh = clumps
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://render/understory.gdshader")
	mat.set_shader_parameter("reach", 65.0)
	reeds.material_override = mat
	scene.add_child(reeds)


func _board(hull: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	hull.add_child(col)
	col.position = at


func _lantern(parent: Node3D) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	var glow := TrialSculpt.glow_material(Color("#ffb856"), 1.25)
	var model := TrialSculpt.make("hip_lantern", {"k": 3.0, "glow": glow})
	if model:
		n.add_child(model)
		model.position.y = 0.36
		model.scale = Vector3.ONE * 3.0
		for mi in TrialSculpt._meshes(model):
			for i in mi.mesh.get_surface_count():
				var src: Material = mi.mesh.surface_get_material(i)
				if src and src.resource_name.begins_with("LanternPaper"):
					mi.set_surface_override_material(i, glow)
		return n
	var core := MeshInstance3D.new()
	var shell := CylinderMesh.new()
	shell.top_radius = 0.145
	shell.bottom_radius = 0.145
	shell.height = 0.4
	shell.radial_segments = 10
	core.mesh = shell
	core.material_override = glow
	n.add_child(core)
	core.position.y = 0.36
	return n
