extends Node3D
## ep1_year — chapter one's second half (docs/story/scripts/ep1-05.md … ep1-08.md): the props and playable tasks the
## scenes ep1_05.gd … ep1_08.gd use. A child of the ep1 stage (ep1_stage.gd), which forwards reset / tick / casts; it
## builds its pieces the first time a step of theirs comes up and reuses the stage's meshes, materials and helpers.
##   ep1-05: Fran's storm taunts (captions), the ice butterfly, the crown of weeds (dodge or wear it), the fireball, the
##           fire bowl on the porch (the hearth)
##   ep1-06: the spring bottles on two stumps (the kit's K2 precision props: rattle and stand, or topple), the summer
##           rain cloud over the sheets (wind pushes it, ice turns it to hail), the autumn leaf fire in a stone ring (the
##           world's real grass fire round it), the winter porch (snow, the teacup, the ember, the smoke, the icicle over
##           the door, snow on the bench) and the captions while Fran leads (the kit's K4 leader flies her)
##   ep1-07: Fran's trunk on her broom, the test turn, the butterflies round her (lifted off a K2 clover patch), her
##           flight away
##   ep1-08: the newspaper, the mirror, the purse, the spare hat; on the road out the baker's bread on a crate and the
##           gardener's flower bed (the pinwheel is the stage props' own, ep1_props.gd)
## Text only through locale keys (data/locales_client/story_ep1.json). Counts scale with G.quality; nothing allocates
## per frame.
##
##   var Y = B.year · Y.reset(id, restore) · Y.tick(dt) · Y.on_cast(p) · await Y.crown_task(ok) → "dodged" | "worn"
##   await Y.bottle_task(ok) · Y.pass_task(ok) · Y.rain_task(ok) · Y.autumn.play(ok) · Y.goodbye.lift(ok) · Y.goodbye.wave(ok) · Y.mirror_task(ok)

const Goodbye := preload("res://systems/story/client/glade_goodbye.gd")
const Luggage := preload("res://systems/story/client/luggage.gd")
const Kitchen := preload("res://systems/story/client/hearth_craft.gd")
const Vapor := preload("res://systems/story/client/hearth_vapor.gdshader")
const Craft := preload("res://systems/story/client/clearing_craft.gd")
const Tricks := preload("res://systems/story/client/clearing_magic.gd")
const Hearth := preload("res://systems/fx/hearth.gd")   # the story fires (fx flame cards, smoke, embers, light)
const STEPS := ["storm", "c_e1_clap", "c_e1_breakdown", "honest", "c_e1_hearth", "c_e1_cook", "c_e1_kettle", "c_e1_stove",
	"c_e1_weeds", "c_e1_spring", "c_e1_springThaw", "c_e1_summer", "c_e1_summerIce",
	"c_e1_autumn", "c_e1_autumnSteam", "c_e1_winter", "c_e1_theory1", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4", "c_e1_theory5",
	"c_e1_theory6", "c_e1_eave", "c_e1_winterRime", "c_e1_chase",
	"c_e1_chaseRun", "c_e1_night", "c_e1_nightFly", "c_e1_nightSky", "practice", "duel", "invest", "c_e1_walkBack", "c_e1_packing", "c_e1_trunk", "c_e1_turn", "c_e1_glade", "c_e1_home",
	"c_e1_pack", "c_e1_mirror", "c_e1_door", "c_e1_roadBread", "c_e1_roadCool", "c_e1_roadGarden", "c_e1_roadWater",
	"c_e1_roadPin", "promise"]
const WINTER := ["c_e1_winter", "c_e1_theory1", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4", "c_e1_theory5",
	"c_e1_theory6", "c_e1_eave", "c_e1_winterRime"]
const HEARTH := ["c_e1_hearth", "c_e1_winter", "c_e1_theory1", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4",
	"c_e1_theory5", "c_e1_theory6", "c_e1_eave", "c_e1_winterRime"]
const HOME := ["c_e1_home", "c_e1_pack", "c_e1_mirror", "c_e1_door"]
const COOK := ["c_e1_cook", "c_e1_kettle", "c_e1_stove", "c_e1_weeds"]
const ROAD := ["c_e1_roadBread", "c_e1_roadCool", "c_e1_roadGarden", "c_e1_roadWater", "c_e1_roadPin", "promise"]
const BED_N := 7                  # flowers in the gardener's bed by the road
const WEEDS := [Vector2(0.44, 0.95), Vector2(1.3, 0.98), Vector2(-0.94, 1.63)]   # the bitter clumps round c_e1_weedPatch
const ICE_CATCH := 7.0            # s the ice butterfly circles her before it melts on its own
const TAUNT_EVERY := 4.0          # s between Fran's taunts in the storm
const CROWN_FLIGHT := 2.6         # s the crown of weeds is in the air
const CROWN_DODGE := 1.6          # m from where it was aimed: dodged
## the spring bottles are K2 precision props (data/story/ep1/props.json, tilt: topple 24.6°, rattle 6.8°): her wind
## cone (19 × (1 − d / 14) m/s) rattles one from about 3.5 … 9 m and knocks it over from closer; widened, it cannot fall
const BOTTLES := ["c_e1_bottleL", "c_e1_bottleR"]
const PASS_SPEED := 4.0          # m/s on the broom: the bottle pass counts only while she flies by
const PASS_SPEED_WIDE := 2.0
var pass_speed := 0.0             # her speed at the pass that worked (the test reads it)
var _cast_state := {"fly": false, "v": 0.0}   # on the broom and how fast at her last wind cast
## rain cloud: speed toward the line, push per gust, the distance that breaks it up, wetting per second over the sheets
const CLOUD_SPEED := 1.1
const CLOUD_PUSH := 5.0
const CLOUD_GONE := 16.0       # m off the line: pushed away (the clouds come in from ~13.5 m)
const CLOUD_WET := 0.22
const RAIN_R := 30.0           # m from the line: she is there for the lesson
const CLOUD_HAIL := 6.0
const CLOUD_FROM := [Vector2(-13.0, 3.0), Vector2(9.0, 10.0), Vector2(4.0, -13.0)]   # offsets from the line (x, z)
const MIRROR_R := 2.0
const MIRROR_TURN := deg_to_rad(330.0)
## Fran leading (chase, night flight, walk back) is the kit's K4 leader; the stage only shows the points' captions
const LEADS := ["c_e1_chaseRun", "c_e1_nightFly", "c_e1_walkBack"]
const CAP_DT := 0.15              # s between looks at where the leader is
const Roof := preload("res://systems/story/client/eave_lesson.gd")

var B          # the stage
var PR         # the stage's props (meshes, materials)
var S
var key := ""
var _built := {}
var _t := 0.0
var _mats := {}

# ep1-05
var _taunt_t := 0.0
var _taunt_i := 0
var ice_fly: Node3D
var crown: Node3D
var _crown := {"on": false, "t": 0.0, "from": Vector3.ZERO, "to": Vector3.ZERO, "worn": false, "head": false}
var fireballs: Array = []
var _fire_t := -1.0
var tricks := Tricks.new()
var pair := preload("res://systems/story/client/clearing_pair.gd").new()
var bowl: Node3D
var bowl_fire: Hearth               # the fire in the bowl (systems/fx/hearth.gd), heat = _bowl_lit
var _bowl_lit := 0.0               # 0 out, 0.35 embers, 1 lit
# ep1-06
var spring_set: Node3D
const Shower := preload("res://systems/story/client/passing_shower.gd")
const RAIN_SAVE := "summer_clouds"
var rain: Shower
var _rain := {"on": false, "i": 0, "pos": Vector3.ZERO, "home": Vector3.ZERO, "wet": 0.0, "hail": 0.0, "push": Vector3.ZERO,
	"gone": false, "how": ""}
const Autumn := preload("res://systems/story/client/autumn_lesson.gd")
var autumn: Autumn
const Porch := preload("res://systems/story/client/winter_lesson.gd")
var winter_set: Porch
var roof: Roof
var _cap := {"on": false, "n": -1, "t": 0.0}   # the leader's captions: points passed so far (-1: not looked yet)
var _caps: Array = []              # per point [bark, line, who]
var cap_shown := 0                 # captions shown in the last leader step (the route test reads it)
# ep1-07
var luggage: Luggage
var goodbye: Goodbye
# The morning after the test.
var kettle: Node3D
var lid: MeshInstance3D
var steam: MeshInstance3D
var water: MeshInstance3D
var salad: MeshInstance3D
var _close_lid := 0.0
var _sleepy: ActorPose
var _stream := -1.0
var _stream_start := Vector3.ZERO
var _stream_end := Vector3.ZERO
var _stream_tint := Color.WHITE
var _pouring := false
var _ribbon
var weed_clumps: Array = []
var _cook := {"on": false, "n": 0, "bread": false}
var _ice := {"on": false, "fly": false, "caught": false, "t": 0.0, "from": Vector3.ZERO}
# ep1-08
var mirror: Node3D
var paper: Node3D
var spare_hat: Node3D
var _in_hand := {}                # prop -> [who holds it, where in front of them]
var _brim := {}                    # her mother's hands on the spare hat's brim (actor_pose.gd reach)
var purse: Node3D
var _turn := {"on": false, "sum": 0.0, "last": 0.0}
var bread_set: Node3D
var bread_steam: Array = []
var bed_set: Node3D
var bed_stems: Array = []         # pivots at the stems' feet; the heads hang until the bed is watered
var _bloom := {"k": 0.0, "to": 0.0}


func _init(stage) -> void:
	B = stage
	S = stage.S
	PR = stage.props
	name = "year"


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# These props are unparented between appearances. The actor frees
		# anything it still carries, the stage owns the rest.
		for prop in [paper, spare_hat]:
			if is_instance_valid(prop) and prop.get_parent() == null:
				prop.free()


# ---- materials of its own (the stage's toon set covers wood, stone, cloth …) ---------------------------------------------

func mat(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m: Material
	match id:
		"flame", "flame2", "ice", "steam", "smoke", "mirror":
			var s := StandardMaterial3D.new()
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			s.cull_mode = BaseMaterial3D.CULL_DISABLED
			match id:
				"flame":
					s.albedo_color = Color(1.0, 0.55, 0.18, 0.9)
					s.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				"flame2":
					s.albedo_color = Color(1.0, 0.85, 0.4, 0.85)
					s.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				"ice":
					s.albedo_color = Color(0.78, 0.93, 1.0, 0.8)
					s.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				"steam":
					s.albedo_color = Color(1, 1, 1, 0.35)
				"smoke":
					s.albedo_color = Color(0.45, 0.43, 0.42, 0.45)
				"mirror":
					s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
					s.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					s.albedo_color = Color(0.78, 0.84, 0.9)
					s.metallic = 0.9
					s.roughness = 0.06
			m = s
		"ash": m = Look.toon(Color("4b4542"), {"surface": "stone"})
		"snow": m = Look.toon(Color("f3f6fa"), {"surface": "plaster"})
		"hat": m = Look.toon(Color("2f2b3d"), {"surface": "cloth"})
		"purse": m = Look.toon(Color("8d5a3a"), {"surface": "cloth"})
		"blossom": m = Look.toon(Color("f2c4d0"), {"surface": "petal"})
		"bread": m = Look.toon(Color("d39a55"), {"surface": "cloth"})
		"soil": m = Look.toon(Color("4b3526"), {"surface": "stone"})
		_:
			m = PR.mat(id)
	_mats[id] = m
	return m


func _mi(parent: Node3D, mesh: Mesh, mat_id: String, at: Vector3, sc := Vector3.ONE) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat(mat_id)
	o.position = at
	o.scale = sc
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(o)
	return o


var _mesh_cache := {}

func _box(parent: Node3D, sz: Vector3, id: String, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var o: MeshInstance3D = PR.box(parent, sz, "wood", at, rot)
	o.material_override = mat(id)
	return o


func _cyl(parent: Node3D, rt: float, rb: float, h: float, id: String, at: Vector3, seg := 10) -> MeshInstance3D:
	var o: MeshInstance3D = PR.cyl(parent, rt, rb, h, "wood", at, Vector3.ZERO, seg)
	o.material_override = mat(id)
	return o


func _ball(parent: Node3D, r: float, id: String, at: Vector3, sc := Vector3.ONE) -> MeshInstance3D:
	var o: MeshInstance3D = PR.ball(parent, r, "wood", at, sc)
	o.material_override = mat(id)
	return o


func _sphere(r: float) -> Mesh:
	var k := "s%.3f" % r
	if not _mesh_cache.has(k):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 10
		m.rings = 6
		_mesh_cache[k] = m
	return _mesh_cache[k]


func _cone(r: float, h: float) -> Mesh:
	var k := "k%.3f_%.3f" % [r, h]
	if not _mesh_cache.has(k):
		var m := CylinderMesh.new()
		m.top_radius = 0.0
		m.bottom_radius = r
		m.height = h
		m.radial_segments = 8
		m.rings = 1
		_mesh_cache[k] = m
	return _mesh_cache[k]


func _ground(x: float, z: float) -> float:
	return PR._terrain(x, z)


func _at(id: String, dy := 0.0) -> Vector3:
	var p: Vector3 = B.place(id)
	return Vector3(p.x, _ground(p.x, p.z) + dy, p.z)


func _density() -> float:
	var q = G.quality
	return clampf(float(q.get("density", 1.0)) if q is Dictionary else 1.0, 0.4, 2.0)


func _P():
	return G.sys("player")


func _C():
	return G.sys("cast")


# ---- per step ------------------------------------------------------------------------------------------------------------

func reset(id: String, _restore := false) -> void:
	key = id
	var mine: bool = STEPS.has(id)
	if not mine and _built.is_empty():
		return
	if mine:
		_build()
	if bowl:
		bowl.visible = HEARTH.has(id) or COOK.has(id)
		_bowl_lit = 1.0 if id in ["c_e1_hearth", "c_e1_weeds", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4",
				"c_e1_theory5", "c_e1_theory6"] \
			else (0.35 if id in ["c_e1_eave", "c_e1_winterRime"] else 0.0)
	if kettle:
		_end_stream()
		var spells = G.sys("spells")
		if spells:
			if id in ["c_e1_kettle","c_e1_stove"] or id.begins_with("c_e1_theory"):
				spells.prop_cast = _direct
			elif spells.prop_cast == _direct:
				spells.prop_cast = Callable()
		kettle.visible = COOK.has(id)
		steam.visible = id == "c_e1_weeds"
		water.visible = id in ["c_e1_stove", "c_e1_weeds"]
		_close_lid = 0.0
		_cover(1.0 if id in ["c_e1_cook","c_e1_kettle"] else 0.0)
		if salad:
			salad.hide()
		if id in ["c_e1_kettle", "c_e1_stove", "c_e1_weeds"]:
			_serve(B.lget("ep1_breakfast") == "weeds")
		if not COOK.has(id) or _restore:
			end_nap()
	for w in weed_clumps:
		(w as Node3D).visible = id == "c_e1_cook"
	_cook.on = false
	tricks.stop()
	pair.clear()
	_ice.on = false
	_ice.fly = false
	if not winter_set and WINTER.has(id):
		_build_winter()
	if winter_set:
		winter_set.stage(id,WINTER.has(id))
		roof.reset(id == Roof.STEP, id == Porch.AFTER)
	if spring_set:
		spring_set.visible = id in ["c_e1_spring", "c_e1_springThaw"]      # as long as the kit's bottles stand on them
		for stump in spring_set.get_children():
			stump.collision_layer = 1 if spring_set.visible else 0
	dry_out()
	if autumn:
		autumn.reset(id == Autumn.STEP)
	if ice_fly:
		ice_fly.visible = false
	if crown:
		crown.visible = false
		_crown.on = false
		_crown.head = false
	fire_stop()
	if luggage:
		luggage.reset(id, _restore)
	if goodbye:
		goodbye.reset(id == "c_e1_glade")
	if _cap.on and (id != "c_e1_packing" or _restore):
		var ui = G.sys("ui")
		if ui:
			ui.coach({}, &"walk")
	_cap.on = id in LEADS
	_cap.n = -1
	_cap.t = 0.0
	_caps.clear()
	if mirror:
		mirror.visible = id in ["c_e1_mirror", "c_e1_door"]
	if paper:
		_attach(paper, "father", Vector3(0, 1.12, 0.34), id == "c_e1_home")
	if spare_hat:
		_attach(spare_hat, "mother", Vector3(0.0, 0.98, 0.32), false)
	if purse:
		purse.visible = id == "c_e1_pack"
	_turn.on = false
	_theory_shown = false
	_road_set(id)
	_taunt_i = 0
	_taunt_t = 1.5


func _build() -> void:
	if not _built.is_empty():
		return
	_built["all"] = true
	_build_storm_bits()
	_build_bowl()
	_build_spring()
	autumn = Autumn.new(B)
	add_child(autumn)
	luggage = Luggage.new(self)
	goodbye = Goodbye.new(B)
	_build_home()
	_build_cook()
	_build_road()


# ---- ep1-05: the ice butterfly, the crown of weeds, the fireballs; the fire bowl -------------------------------------------

func _build_storm_bits() -> void:
	ice_fly = Craft.new().butterfly(self)
	crown = Craft.new().wreath(self)
	for i in 2:
		fireballs.append(Craft.new().ember(self))


func _build_bowl() -> void:
	bowl = Node3D.new()
	add_child(bowl)
	var at := _at("c_e1_markBowl")
	bowl.position = at
	var ring := Kitchen.new()
	ring.hearth()
	ring.put(bowl,"AshPit")
	# the fire on the logs: ~.42 m tongues, a thin smoke, embers, its light (the porch's dusk and winter evenings)
	bowl_fire = Hearth.new({"size": 0.42, "light": 0.45, "range": 8.0, "ground": 0.33, "embers": 3, "smoke": 0.8})
	bowl_fire.position = Vector3(0, 0.33, 0)
	bowl.add_child(bowl_fire)
	bowl.visible = false


func _bowl_tick() -> void:
	if bowl == null or not bowl.visible or bowl_fire == null:
		return
	# lit 1, embers .35 (low tongues, embers, no back tongue), out 0; the cards flicker on the GPU
	bowl_fire.visible = _bowl_lit > 0.05
	if bowl_fire.heat != _bowl_lit:
		bowl_fire.heat = _bowl_lit


## Fran's taunts float over her storm (captions; she keeps control).
func _storm_tick(dt: float) -> void:
	_taunt_t -= dt
	if _taunt_t > 0.0 or _taunt_i >= 3:
		return
	var p = _P()
	if p == null or S.dialogue.active or p.pos.distance_to(B.place("franTrial")) > 16.0:
		return
	_taunt_t = TAUNT_EVERY
	_taunt_i += 1
	B.coach({"who": "fran", "line": G.t("story.ep1.taunt.%d" % _taunt_i), "dur": 3.4})


## The ice butterfly flies over from Fran and circles her while Fran shows it off (c_e1_iceFly), then for up to
## ICE_CATCH s more: {interact} catches it and it melts in her palm. → caught?
func ice_task(ok: Callable) -> bool:
	var C = _C()
	var p = _P()
	if p == null:
		return false
	var from = C.pos_of("fran") if C else null
	_ice.t = 0.0
	tricks.start(p)
	_ice.from = (from as Vector3) + Vector3(0, 1.3, 0) if from is Vector3 else p.pos+Vector3.UP
	_ice.fly = true
	_ice.caught = false
	ice_fly.visible = true
	_ice_tick(0.0)
	var view := Tricks.pupil(p,true)
	await B.say("c_e1_iceFly",Tricks.frame(view))
	if not ok.call():
		_ice.fly = false
		ice_fly.visible = false
		return false
	var camera = G.sys("camera")
	if camera and not view.is_empty():
		camera.glance(view,view.aim,ICE_CATCH+0.29)
	p.set_control(true)
	_ice.on = true
	var catch_it := func(): _ice.caught = true
	var h = B.hot(func(): return ice_fly.global_position if _ice.on else null, "story.prompt.c_e1_catch", catch_it, 2.4)
	B.task_card("story.ep1.task.ice")
	var t := 0.0
	while t < ICE_CATCH and not bool(_ice.caught) and ok.call():
		var dt: float = await B.stepped
		if dt < 0.0:
			break
		t += dt
	_ice.on = false
	_ice.fly = false
	if h and h.has_method("remove"):
		h.remove()
	B._hot.erase(h)
	B.coach({})
	if ok.call() and _ice.caught:
		await tricks.catch_in_hand(B,ice_fly,p,ok)
	if ok.call():
		var combat = G.sys("combat")
		if combat:
			combat.fx.starburst(ice_fly.global_position,{"color":Color("ace8ff"),"radius":0.21,"dur":0.26})
		if camera:
			camera.end_glance()
	ice_fly.visible = false
	return bool(_ice.caught)


func _ice_tick(dt: float) -> void:
	if not bool(_ice.fly) or ice_fly == null:
		return
	_ice.t = float(_ice.t) + dt
	tricks.flutter(_ice.from,_ice.t,ice_fly)


# ---- ep1-05 the next morning: breakfast her way, the kettle on the fire bowl -------------------------------------------------

func _build_cook() -> void:
	kettle = Node3D.new()
	kettle.name = "MorningKettle"
	bowl.add_child(kettle)
	var stand := Kitchen.new()
	stand.trivet()
	stand.put(kettle, "IronFeet")
	var body := Kitchen.new()
	body.pot_body()
	var pot := body.put(kettle, "BlackenedCopper")
	pot.position = Vector3.UP*Kitchen.STAND
	pot.rotation.y = 0.9
	var cap := Kitchen.new()
	cap.cap()
	lid = cap.put(pot, "Cap")
	var surface := Kitchen.new()
	surface.lathe(Vector3.ZERO,[Vector2(0.074,0.0), Vector2(0.0002,0.0)], Color("78d0ed"),24,Kitchen.BRASS)
	water = surface.put(pot,"Water")
	water.position.y = 0.18
	var curls := Kitchen.new()
	curls.curls()
	var vapor := ShaderMaterial.new()
	vapor.shader = Vapor
	steam = curls.put(pot, "Steam", vapor)
	steam.position = Kitchen.LIP
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.extra_cull_margin = 0.15
	kettle.hide()
	var c := _at("c_e1_weedPatch")
	for i in WEEDS.size():
		var plants := Kitchen.new()
		plants.greens(i)
		var w := plants.put(self, "BitterGreen%d" % i)
		var x: float = c.x + WEEDS[i].x
		var z: float = c.z + WEEDS[i].y
		w.position = Vector3(x, _ground(x, z), z)
		w.hide()
		weed_clumps.append(w)


func _serve(gathered: bool) -> void:
	var table = PR.breakfast
	if not table:
		return
	if not salad:
		var plate := Kitchen.new()
		plate.plate()
		salad = plate.put(table.root, "DewSalad")
	salad.visible = gathered
	table.dishes.visible = not gathered


func _cover(amount: float) -> void:
	# Pivot the back lip around the hinge. The inside of the pot is
	# visible while aiming water and the cover settles before boiling.
	var turn := -amount * 1.16
	lid.rotation.x = turn
	lid.position = Vector3(0,0.189,-0.081) + Vector3.BACK.rotated(Vector3.RIGHT,turn)*0.081


func weed_pos(i: int) -> Vector3:
	return (weed_clumps[i] as Node3D).global_position


## Breakfast her way: yesterday's bread from the table, or the three bitter clumps; the first she takes decides
## (ep1_breakfast). → true when done.
func cook_task(ok: Callable) -> bool:
	_cook.on = true
	_cook.n = 0
	_cook.bread = false
	var hs: Array = []
	var table := _at("c_e1_table", 0.84)
	var take_bread := func():
		if int(_cook.n) == 0:
			_cook.bread = true
	hs.append(B.hot(func(): return table if int(_cook.n) == 0 and _cook.on else null, "story.prompt.c_e1_bread", take_bread, 2.2))
	for i in weed_clumps.size():
		var w: Node3D = weed_clumps[i]
		w.visible = true
		var pick := func():
			if w.visible and not bool(_cook.bread):
				w.visible = false
				_cook.n = int(_cook.n) + 1
				B.burst(w.global_position + Vector3(0, 0.3, 0), Color("9fd27a"), 0.2)
				B.task_card("story.ep1.task.weeds", int(_cook.n), weed_clumps.size())
		hs.append(B.hot(func(): return w.global_position + Vector3(0, 0.3, 0) if w.visible and _cook.on else null,
			"story.prompt.c_e1_weed", pick, 1.8))
	B.task_card("story.ep1.task.cook")
	while _cook.on:
		await G.frame
		if not ok.call():
			break
		if bool(_cook.bread) or int(_cook.n) >= weed_clumps.size():
			break
	_cook.on = false
	for h in hs:
		if h and h.has_method("remove"):
			h.remove()
		B._hot.erase(h)
	B.coach({})
	if not ok.call():
		return false
	B.lset("ep1_breakfast", "bread" if bool(_cook.bread) else "weeds")
	_serve(not bool(_cook.bread))
	return true


## Household magic uses the same range, angular tolerance and widening
## as the quest. Give just the matching, unobstructed cast a local effect.
## No elemental field or secondary reaction should cover a nearby face.
func _direct(c: Dictionary) -> Dictionary:
	if key.begins_with("c_e1_theory") and S.current_id() == key and winter_set:
		return winter_set.direct(c)
	if not kettle or not kettle.is_visible_in_tree() or c.form != "small" \
			or key not in ["c_e1_kettle","c_e1_stove"] or S.current_id() != key:
		return {}
	var kit = S.layer.kit
	if not kit or not kit.aims_at_mark(c.id, c.origin, c.dir, c.get("reticle", false)):
		return {}
	var filling := key == "c_e1_kettle"
	var center := bowl.global_position
	var focus := center + Vector3.UP*(Kitchen.STAND + 0.178 if filling else 0.316)
	var player = _P()
	if not player or not player.ray(c.origin,focus,true).is_empty():
		return {}
	var sp = c.S
	sp.sfx("cast_water" if filling else "cast_fire", c.origin, 0.67)
	_stream_start = c.origin
	_stream_end = focus
	_stream = 0.0
	_pouring = filling
	_stream_tint = Color("57cfed") if filling else Color("ff9840")
	var fx = G.sys("fx")
	if fx:
		if _ribbon:
			_ribbon.stop()
		_ribbon = fx.trail({"pos":c.origin, "color":_stream_tint, "width":0.067 if filling else 0.041,
			"life":0.166,"intensity":1.1})
	var eye := center + (Vector3(0.82,1.254,-0.87) if filling else Vector3(0.98,0.708,-1.16))
	var shot := {"eye":eye,"aim":center + Vector3.UP*(0.62 if filling else 0.49),
		"fov":31.0 if filling else 38.0,"object_only":true}
	return {"prop_shot":shot}


func _stream_tick(dt: float) -> void:
	if _stream < 0.0:
		return
	var last := _stream
	_stream = minf(1.0, _stream + dt / (0.25 if _pouring else 0.188))
	if _ribbon:
		# Sample at fixed spatial intervals even with a long mobile frame.
		var n := maxi(1, ceili((_stream-last)*24.0))
		for i in n:
			var u := lerpf(last, _stream, (i+1.0)/n)
			_ribbon.push(_stream_start.lerp(_stream_end,u) + Vector3.UP*(u*(1.0-u)*0.78))
	if _stream >= 1.0:
		var sp = G.sys("spells")
		if sp:
			sp.burst("hit_water" if _pouring else "embers", _stream_end, {"scale":0.21 if _pouring else 0.26,
				"normal":Vector3.UP,"dir":Vector3.UP,"grounded":false})
			sp.flash(_stream_end,_stream_tint,2.1,0.21,1.26)
			sp.sfx("splash" if _pouring else "cast_fire_2", _stream_end,0.37,1.24)
		if _pouring:
			water.show()
		else:
			_bowl_lit = 1.0
			steam.show()
		_end_stream()


func _end_stream() -> void:
	if _ribbon:
		_ribbon.stop()
		_ribbon = null
	_stream = -1.0


func _cook_tick(dt: float) -> void:
	if kettle == null or not kettle.visible:
		return
	_stream_tick(dt)
	if _close_lid > 0.0:
		_close_lid = maxf(_close_lid-dt,0.0)
		_cover(smoothstep(0.0,0.45,_close_lid))
	if steam.visible:
		steam.material_override.set_shader_parameter("elapsed", _t)


func end_nap() -> void:
	if is_instance_valid(_sleepy):
		_sleepy.doze = 0.0
	_sleepy = null


func _resting(dt: float) -> void:
	var resting := key in ["c_e1_cook", "c_e1_kettle", "c_e1_stove"] or (winter_set != null and winter_set.dozing)
	if not resting and not is_instance_valid(_sleepy):
		return
	var teacher = _C().actor("fran")
	var pose = teacher.pose if teacher else null
	if pose != _sleepy:
		end_nap()
		_sleepy = pose
	if _sleepy:
		_sleepy.doze = move_toward(_sleepy.doze, 1.0 if resting else 0.0, dt*2.9)
		if not resting and _sleepy.doze <= 0.0:
			_sleepy = null


## The crown of weeds: Fran sends it on a breeze to where she stands now; she may step away (dodged) or not (worn).
func crown_task(ok: Callable) -> String:
	var C = _C()
	var p = _P()
	if p == null:
		return "dodged"
	if p.has_method("set_control"):
		p.set_control(true)
	p.lock_t = 0.0          # up from the grass: she may step aside
	p.play_action("idle")
	var from = C.pos_of("fran") if C else null
	_crown.from = (from as Vector3 if from is Vector3 else p.pos + Vector3(2, 0, 0)) + Vector3(0, 1.4, 0)
	_crown.to = p.pos + Vector3(0, 1.62, 0)
	_crown.floor = Vector3(p.pos.x,_ground(p.pos.x,p.pos.z)+0.04,p.pos.z)
	_crown.t = 0.0
	_crown.on = true
	_crown.head = false
	crown.visible = true
	B.task_card("story.ep1.task.crown")
	if C:
		C.gesture("fran", "cast_raise")
	while _crown.on and ok.call():
		if await B.stepped < 0:
			break
	B.coach({})
	return "worn" if _crown.head else "dodged"


func _crown_tick(dt: float) -> void:
	if _crown.head:
		_crown_on_head()
		return
	if not _crown.on:
		return
	_crown.t += dt
	var k: float = clampf(float(_crown.t) / CROWN_FLIGHT, 0.0, 1.0)
	var pos: Vector3 = (_crown.from as Vector3).lerp(_crown.to, k)
	pos.y += sin(k * PI) * 1.4
	# Ease toward a moving head without changing the original dodge test.
	if k > 0.78 and k < 1.0:
		var player = _P()
		if player and player.actor is Actor:
			var gap: Vector3 = (player.pos - _crown.to).slide(Vector3.UP)
			var follow := 1.0-smoothstep(CROWN_DODGE-0.42,CROWN_DODGE,gap.length())
			var arc := Vector3.UP*(pos.y-float(_crown.to.y))
			var head: Vector3 = player.actor.bone_pos("head") + Vector3.UP*0.163
			var ground: Vector3 = _crown.floor
			pos = pos.lerp(ground.lerp(head,follow)+arc,smoothstep(0.78,1.0,k))
	crown.position = pos
	crown.rotation.y = _crown.t * 2.5
	if k < 1.0:
		return
	_crown.on = false
	var p = _P()
	var d := Vector2(p.pos.x - _crown.to.x, p.pos.z - _crown.to.z).length() if p else 9.0
	if d < CROWN_DODGE:
		_crown.head = true
		_crown_on_head()
		B.lset("ep1_crown", "worn")
	else:
		crown.position = _crown.floor
		B.lset("ep1_crown", "dodged")


func _crown_on_head() -> void:
	var p = _P()
	var rig = p.actor if p else null
	if rig == null or rig.get("skeleton") == null:
		return
	var sk: Skeleton3D = rig.skeleton
	var b := sk.find_bone("J_Bip_C_Head")
	if b < 0:
		return
	var xf: Transform3D = sk.global_transform * sk.get_bone_global_pose(b)
	crown.global_transform = Transform3D(xf.basis.orthonormalized() * Basis(Vector3.RIGHT,0.088),xf * Vector3(0,0.163,-0.009))


## She takes the crown off and lays it on the grass.
func crown_off() -> void:
	_crown.head = false
	var p = _P()
	if p:
		var at: Vector3 = p.pos + Vector3(0.5, 0, 0.3)
		crown.position = Vector3(at.x, _ground(at.x, at.z) + 0.04, at.z)


## Fran juggles two little fireballs, and one pops over her head.
func fireball_show() -> Dictionary:
	var C = _C()
	var performer = C.actor("fran") if C else null
	if not performer is Actor:
		return {}
	_fire_t = 0.0
	_fire_tick(0.0)
	return Tricks.shot(performer,Vector3(0,1.261,0.212),Vector3(-0.707,0.083,1.936),40.0)


func _fire_tick(dt: float) -> void:
	if _fire_t < 0.0:
		return
	var C = _C()
	var performer = C.actor("fran") if C else null
	_fire_t += dt
	if _fire_t >= 2.43 or not performer is Actor or not performer.skeleton:
		fire_stop()
		return
	var sk: Skeleton3D = performer.skeleton
	for i in 2:
		var age := _fire_t - 0.248 - 0.36*i
		var cycle := maxf(age,0.0)/0.745
		var u := fposmod(cycle,1.0)
		var ph := TAU*cycle
		var retreat := smoothstep(1.71,1.89,_fire_t) * (1.0-smoothstep(1.94,2.18,_fire_t))
		var weight := smoothstep(0.0,0.235,_fire_t-0.14*i)*(1.0-smoothstep(1.975,2.41,_fire_t))
		var p := tricks.toss(performer,Tricks.SIDES[i],ph,sin(ph),retreat if i == 0 else 0.0,weight)
		var f: Node3D = fireballs[i]
		var finish := 2.16 if i == 0 else 2.08
		if age < -0.07 or _fire_t >= finish:
			if f.visible and i == 0:
				B.sfx("hit_fire")
				var combat = G.sys("combat")
				if combat:
					combat.fx.starburst(f.global_position,{"color":Color("ffbb55"),"radius":0.48,"dur":0.24})
			f.visible = false
			continue
		p.y += 0.095 + 1.88*u*(1.0-u)
		p.z += 0.051*sin(PI*u)
		if i == 0:
			p += Vector3(-0.15,0.26,0.025)*smoothstep(1.74,2.13,_fire_t)
		f.global_position = sk.to_global(p)
		f.visible = true
		f.rotation.y = 2.31*ph
		var size := smoothstep(-0.07,0.08,age)
		if i == 1:
			size *= 1.0-smoothstep(1.84,finish,_fire_t)
		f.scale = Vector3(1.0,1.11+0.18*sin(ph*3.1),1.0)*maxf(size,0.016)


func fire_stop() -> void:
	tricks.end_toss()
	_fire_t = -1.0
	for f in fireballs:
		f.visible = false


# ---- ep1-06 spring: two stumps (the bottles on them are the kit's K2 props) --------------------------------------------------------------------------

func _build_spring() -> void:
	spring_set = Node3D.new()
	add_child(spring_set)
	for i in 2:
		var at := _at("c_e1_stumpA" if i == 0 else "c_e1_stumpB")
		preload("res://systems/story/client/lesson_birch.gd").new().place(spring_set, at, _ground, i)
	spring_set.visible = false


## The middle of a spring bottle (the kit's prop; its stump's top while the kit has not put it up).
func bottle_top(i: int) -> Vector3:
	var KP = B.kit_props()
	var c: Vector3 = KP.center(BOTTLES[i]) if KP else Vector3.INF
	return c if c != Vector3.INF else _at("c_e1_stumpA" if i == 0 else "c_e1_stumpB", 0.94)


func _bottle(i: int):
	var KP = B.kit_props()
	return KP.precise(BOTTLES[i]) if KP else null


func other_bottle(id: String):
	return _bottle(1-BOTTLES.find(id)) if BOTTLES.has(id) else null


## Put the second stump over the shoulder of the selected bottle.
## Start the camera sweep clear of the glass, above the rim of the wood.
func bottle_view(i: int) -> Dictionary:
	var at := bottle_top(i)
	var back := (at - bottle_top(1-i)).normalized()
	var eye := at + back * 1.04 + Vector3(0, 0.29, -0.462)
	var aim := at - Vector3.UP*0.055
	return {"eye": eye, "aim": aim.move_toward(eye, 0.43), "fov": 32.0, "object_only": true}


## Spring: make her bottle rattle and stand (the kit's K2 verdict on each gust of her wind). The first fall brings
## Fran's own bottle and how she does it.
func bottle_task(ok: Callable) -> bool:
	var st := {"fell": 0, "gusts": 0}
	var on := func(kind: String, misses: int) -> bool:
		st.gusts += 1
		if kind == "strong":
			st.fell += 1
			if st.fell == 1:
				await B.wait(0.6)
				await _bottle_demo(ok)
			elif misses % 2 == 0:
				await B.say("c_e1_bottleFell" if st.fell % 2 == 0 else "c_e1_bottleFell2")
			return false
		if kind == "weak":
			if misses % 2 == 0:
				await B.say("c_e1_bottleWeak")
			return false
		B.lset("ep1_bottle", int(st.gusts))
		S.save()
		await B.wait(0.4)
		return true
	return await B.precise_task(ok, {"prop": BOTTLES[0], "task": "story.ep1.task.bottle", "hint": "c_e1_bottleHint",
		"on": on})


## Fran's bottle, by Fran: a greeting, not a push (a good gust from where she stands).
func _bottle_demo(ok: Callable) -> void:
	var perform := func(_who, act, _actor) -> bool:
		if act != "show_bottle" or not ok.call():
			return false
		var C = _C()
		var fr = C.pos_of("fran") if C else null
		var pr = _bottle(1)
		if pr:
			pr.push(10.0, (bottle_top(1) - (fr as Vector3)) if fr is Vector3 else Vector3.FORWARD, "wind", 3.5)
		B.burst(bottle_top(1), Color("d8f5e4"), 0.18)
		return true
	await B.say("c_e1_bottleDemo", {"insert": bottle_view(1), "insert_line": 1, "perform": perform})


## Spring, then from the broom: fly past and make Fran's bottle rattle as she goes (a pass: on the broom and moving at
## PASS_SPEED or more when she cast; the kit judges the gust as on foot). Standing is not a pass; after five misses
## 2 m/s will do.
func pass_task(ok: Callable) -> bool:
	pass_speed = 0.0   # no pass yet: the module outlives a journey (a new one or a load plays the task again)
	var st := {"foot": 0, "slow": 0, "fell": 0}
	var on := func(kind: String, misses: int) -> bool:
		var flying: bool = bool(_cast_state.fly)
		var v: float = float(_cast_state.v)
		if not flying:
			st.foot += 1
			if st.foot == 1:
				await B.say("c_e1_bottlePassFoot")
			else:
				B.toast(G.t("story.ep1.passFoot"))
			return false
		if kind == "weak":
			if misses % 2 == 0:
				await B.say("c_e1_bottleWeak")
			return false
		if kind == "strong":
			st.fell += 1
			if st.fell == 1:
				await B.say("c_e1_bottlePassFell")
			return false
		if v < (PASS_SPEED_WIDE if misses + int(st.slow) >= 5 else PASS_SPEED):
			st.slow += 1
			if st.slow == 1:
				await B.say("c_e1_bottlePassSlow")
			else:
				B.toast(G.t("story.ep1.passSlow"))
			return false
		B.burst(bottle_top(1), Color("d8f5e4"), 0.25)
		pass_speed = v
		await B.wait(0.4)
		return true
	return await B.precise_task(ok, {"prop": BOTTLES[1], "task": "story.ep1.task.bottlePass",
		"hint": "c_e1_bottlePassHint", "on": on})


# ---- ep1-06 summer: the rain cloud over the sheets ---------------------------------------------------------------------------

## The shower exists only for this one lesson. The renderer never
## changes the size of the precipitation field with the actor it follows.
func dry_out() -> void:
	if rain:
		rain.clear()
		_set_wet(0.0)
	_rain.on = false
	_line_t = -99.0


func linen_view() -> Dictionary:
	if not PR.line_set:
		return {}
	var line: Node3D = PR.line_set
	return {"eye": line.to_global(Vector3(0.90, 2.10, 5.34)),
		"aim": line.to_global(Vector3(0, 1.26, 0.0)), "fov": 43.0, "object_only": true}


func rain_goal() -> String:
	if _rain.hail > 0.0:
		return G.t("story.ep1.rainIce")
	if _rain.wet > 0.0:
		return G.t("story.ep1.rainWet")
	return G.t("story.ep1.rainLook")


func _rain_progress(i: int) -> void:
	var q = S.vars()
	if q is Dictionary:
		q[RAIN_SAVE] = i
		S.save()


func _set_wet(k: float) -> void:
	if PR.linen:
		PR.linen.soak(k)


func _line_center() -> Vector3:
	return _at("c_e1_line", 1.5)


## Three clouds from three sides; each must be pushed back out (16 m off the line) or rained out as hail before the sheets are soaked.
func rain_task(ok: Callable) -> bool:
	var line := _line_center()
	var misses := 0
	var hinted := false
	if not rain:
		rain = Shower.new()
		add_child(rain)
		rain.setup(clampi(int(57*_density()), 29, 85))
	var record = S.vars()
	var count = record.get(RAIN_SAVE, 0) if record is Dictionary else 0
	var i := clampi(int(count),0,3) if count is int or count is float else 0
	B.task_card("story.ep1.task.rain", i, 3)
	while i < 3:
		var off: Vector2 = CLOUD_FROM[i]
		var home := line + Vector3(off.x, 3.2, off.y)
		_rain.home = home
		_rain.pos = home
		_rain.wet = 0.0
		_rain.hail = 0.0
		_rain.push = Vector3.ZERO
		_rain.gone = false
		_rain.how = ""
		_rain.i = i
		_set_wet(0.0)
		rain.enter(home, PR.line_set)
		_rain.on = true
		var C = _C()
		if C:
			C.gesture("fran", "cast_water")
		while _rain.on:
			await G.frame
			if not ok.call():
				return false
		if not ok.call():
			return false
		rain.finish()
		if _rain.gone:
			if i == 0:
				B.lset("ep1_sheets", "hail" if _rain.how == "hail" else "pushed")
			i += 1
			_rain_progress(i)
			B.task_card("story.ep1.task.rain", i, 3)
			if i == 1:
				await B.say("c_e1_rainHail" if _rain.how == "hail" else "c_e1_rainWind")
				if not ok.call():
					return false
			continue
		# soaked: Fran laughs, dries them, the same cloud again
		misses += 1
		await B.say("c_e1_rainSoaked", {"insert": linen_view()})
		if not ok.call():
			return false
		_set_wet(0.0)
		if misses >= 3 and not hinted:
			hinted = true
			await B.say("c_e1_rainHint")
		if not ok.call():
			return false
		B.task_card("story.ep1.task.rain", i, 3)
	B.coach({})
	return ok.call()


func _rain_tick(dt: float) -> void:
	if not _rain.on:
		return
	var line := _line_center()
	# the cloud hangs where it is while somebody talks or a page is open, and while she is somewhere else
	var P = _P()
	if P == null or S.dialogue.active or G.mode != "play" or P.pos.distance_to(line) > RAIN_R:
		return
	var pos: Vector3 = _rain.pos
	# drift toward the line, plus any push still running
	var to := Vector3(line.x - pos.x, 0, line.z - pos.z)
	var slow := 0.55 if _rain.hail > 0.0 else 1.0
	if to.length() > 0.3 and (_rain.push as Vector3).length() < 0.05:
		pos += to.normalized() * CLOUD_SPEED * slow * dt
	var push: Vector3 = _rain.push
	if push.length() > 0.01:
		var step := push * minf(1.0, dt * 2.2)
		pos += step
		_rain.push = push - step
	_rain.pos = pos
	var flat := Vector2(pos.x - line.x, pos.z - line.z).length()
	if flat > CLOUD_GONE:
		_rain.gone = true
		_rain.how = "wind"
		_rain.on = false
		B.burst(pos, Color("dfe6ee"), 0.5)
		return
	if _rain.hail > 0.0:
		_rain.hail -= dt
		if _rain.hail <= 0.0:
			_rain.gone = true
			_rain.how = "hail"
			_rain.on = false
			B.burst(pos, Color("eef6ff"), 0.4)
			return
	# over the sheets: wet them (hail bounces off)
	var over: bool = _over_line(pos)
	if over and _rain.hail <= 0.0:
		_rain.wet += CLOUD_WET * dt
		_set_wet(_rain.wet)
		if _rain.wet >= 1.0:
			_rain.on = false


func _over_line(pos: Vector3) -> bool:
	if PR.line_set == null:
		return false
	var l: Vector3 = PR.line_set.to_local(Vector3(pos.x, PR.line_set.global_position.y, pos.z))
	return absf(l.x) < 3.4 and absf(l.z) < 1.6


## A cast of hers into the cloud: wind pushes it along the gust, ice turns its rain to hail, fire and water get a line.
func _rain_cast(p: Dictionary) -> void:
	if not _rain.on:
		return
	var from: Vector3 = p.get("pos", Vector3.ZERO)
	var dir: Vector3 = (p.get("dir", Vector3.FORWARD) as Vector3).normalized()
	var c: Vector3 = _rain.pos
	var along := (c - from).dot(dir)
	if along < 0.0 or along > 30.0 or ((c - from) - dir * along).length() > 2.6:
		return
	match str(p.get("spell", "")):
		"wind":
			var d := Vector3(dir.x, 0, dir.z)
			if d.length() < 0.05:
				d = Vector3(c.x - from.x, 0, c.z - from.z)
			_rain.push = (_rain.push as Vector3) + d.normalized() * CLOUD_PUSH
			rain.gust(d.normalized())
			B.burst(c, Color("d8f5e4"), 0.3)
		"ice":
			if _rain.hail <= 0.0:
				_rain.hail = CLOUD_HAIL
				B.burst(c, Color("cfefff"), 0.4)
		"fire":
			_line_once("c_e1_rainFog")
		"water":
			rain.swell()
			_line_once("c_e1_rainMore")


var _line_t := -99.0

func _line_once(id: String) -> void:
	if _t - _line_t < 6.0 or S.dialogue.active:
		return
	_line_t = _t
	B.say(id)

# ---- ep1-06 winter: snow on the porch, the teacup, the ember, the smoke ---------------------------------------------------------

func _build_winter() -> void:
	winter_set = Porch.new(B)
	add_child(winter_set)
	winter_set.build()
	roof = Roof.new(B)
	winter_set.add_child(roof)
	roof.build()

## React to a successful cast only once per step.
## A theory answer landed: its mark shows it (the kit judges the cast; this is only the look).
func theory_done(step_id: String) -> void:
	match step_id:
		"c_e1_kettle":
			_close_lid = 0.87
			if _stream < 0.0:
				water.show()
		"c_e1_stove":
			if _stream < 0.0:
				_bowl_lit = 1.0
				steam.show()
		"c_e1_theory1","c_e1_theory2","c_e1_theory3","c_e1_theory4","c_e1_theory5","c_e1_theory6":
			winter_set.accepted()
		"c_e1_roadCool":
			for st in bread_steam:
				(st.node as Node3D).visible = false
			B.burst(bread_set.global_position + Vector3(0, 0.6, 0), Color("dff3ff"), 0.25)
		"c_e1_roadWater":
			_bloom.to = 1.0
			B.burst(bed_set.global_position + Vector3(0, 0.4, 0), Color("bfe3ff"), 0.3)


# ---- Fran leading (the kit's K4 leader): the captions of the points she passes ---------------------------------------------

func _kit_companions():
	var kit = S.layer.get("kit") if S and S.layer else null
	return kit.get("companions") if kit is Object else null


## Per point of the step: [bark, line, who] (barks are the chase's calls, lines the talk on the way).
func _cap_points() -> Array:
	var out: Array = []
	var st = S.current()
	if not (st is Dictionary) or not (st.get("points") is Array):
		return out
	for p in st.points:
		if p is Dictionary:
			out.append([str(p.get("bark", "")), str(p.get("line", "")), str(p.get("who", "fran"))])
		else:
			out.append(["", "", ""])
	return out


## Every CAP_DT s: how many points the leader has passed; a caption for each point newly passed (none for the points
## a load skipped).
func _cap_tick(dt: float) -> void:
	if not _cap.on:
		return
	_cap.t = float(_cap.t) - dt
	if float(_cap.t) > 0.0:
		return
	_cap.t = CAP_DT
	var K = _kit_companions()
	if K == null:
		return
	var s: Dictionary = K.state("fran")
	if str(s.mode) != "leader":
		return
	if _caps.is_empty():
		_caps = _cap_points()
	var passed: int = int(s.at) + (1 if bool(s.done) else 0)
	if key == "c_e1_walkBack":
		_homeward(passed)
		return
	if int(_cap.n) < 0:
		_cap.n = passed
		cap_shown = 0
		return
	if passed - int(_cap.n) > 2:
		_cap.n = passed
	for k in range(int(_cap.n), mini(passed, _caps.size())):
		var c: Array = _caps[k]
		if str(c[0]) != "":
			B.coach({"who": "fran", "line": G.t("story.ep1.chase." + str(c[0])), "dur": 1.8})
			cap_shown += 1
		if str(c[1]) != "":
			var line: String = G.t("story.ep1.lead." + str(c[1]))
			B.coach({"who": str(c[2]), "line": line, "dur": 2.4 + 0.12 * line.length()})
			cap_shown += 1
	_cap.n = maxi(int(_cap.n), passed)


## On foot the two voices keep their place even when a bend is cut.
## Let each thought finish. A sprint never has to wait for the words
## at the door: the whole exchange stays with the pin in the journal.
func _homeward(passed: int) -> void:
	var v = S.vars()
	if not (v is Dictionary):
		return
	if int(_cap.n) < 0:
		_cap.n = clampi(int(v.get("heard", passed)), 0, _caps.size())
		v["heard"] = _cap.n
		cap_shown = 0
	var at := int(_cap.n)
	# When she catches up on the last bend, the teacher calls back
	# before turning for the door. Do not speak over the prior reply.
	if at + 2 == _caps.size() and int(v.get("next", 0)) > at and passed >= at:
		passed = maxi(passed, at + 1)
	if at >= mini(passed, _caps.size()):
		return
	var c: Array = _caps[at]
	_cap.n = at + 1
	v["heard"] = _cap.n
	if str(c[1]).is_empty():
		return
	var line: String = G.t("story.ep1.lead." + str(c[1]))
	var dur := clampf(1.05 + 0.102 * line.length(), 1.85, 3.8)
	var ui = G.sys("ui")
	if ui:
		ui.coach({"who": str(c[2]), "line": line, "dur": dur + 0.45, "subtitle": true}, &"walk")
	_cap.t = dur
	cap_shown += 1


# ---- ep1-07: the trunk on Fran's broom, the turn, the butterflies, her flight away -----------------------------------------

func fran_turn(sec := 4.5) -> void:
	await luggage.turn(sec)


## Leave the conversation looking along the route. Release the camera
## immediately and never correct the player's subsequent steering.
func fran_mount() -> void:
	var C = _C()
	var home = C.pos_of("fran") if C else null
	var p = _P()
	if not (home is Vector3) or not p:
		return
	var night := key == "c_e1_night"
	var dest: Vector3 = B.place("c_e1_night1" if night else "c_e1_chase1")
	var apron: Vector3 = B.place("c_e1_nightLaunch") if night else home
	var heading := atan2(dest.x-apron.x,dest.z-apron.z)
	var duration := 1.26 if night else 0.8
	var from := atan2(p.pos.x-home.x,p.pos.z-home.z)
	var cam = G.sys("camera")
	var launch := atan2(dest.x-p.pos.x,dest.z-p.pos.z)
	var pupil: float = p.yaw
	var follow: bool = cam and not cam.free_fly and cam.track == null and cam.rig == null
	if follow:
		cam.set_behind(launch)
		cam.snap()
	var start := key
	var t := 0.0
	if follow and night:
		var head: Vector3 = home+Vector3.UP*0.94
		var first := head.lerp(p.pos+Vector3.UP*1.03,0.29)
		var end := apron.lerp(p.pos,0.34) + Vector3.UP*1.42
		# Start outside the scalloped canopy. Look input or a mount
		# immediately gives the lens back to the usual follow camera.
		cam.glance({"eye":home+Vector3(5.89,2.52,7.36),"aim":first,"fov":43.0,"pair":true},end,duration)
	while t < duration and is_inside_tree() and key == start:
		var dt: float = await B.stepped
		if dt < 0.0 or key != start:
			return
		t += dt
		# Grounded take-off inherits the rider's last heading. Turn out of
		# conversation with her teacher, then leave all steering to the rider.
		if follow:
			var inp = G.sys("input")
			if p.on_broom or p.speed > 0.3 or absf(angle_difference(launch,cam.yaw+PI)) > 0.09 \
					or (p.control and inp and absf(inp.move_x)+absf(inp.move_y)>0.01):
				follow = false
			else:
				p.yaw = lerp_angle(pupil,launch,smoothstep(0.10,0.72,t))
		var yaw := lerp_angle(from,heading,smoothstep(0.13,0.69,t))
		var h := smoothstep(0.08,0.74,t)
		var at: Vector3 = home
		if night:
			# Rise clear of the bench before the tail turns under the sail.
			# Follow the open side of the pupil rather than cutting through her.
			var slide := smoothstep(0.103,1.25,t)
			var bend: Vector3 = home + Vector3(-0.15,0.0,3.54)
			at = (home as Vector3).lerp(bend,slide).lerp(bend.lerp(apron,slide),slide)
			h = smoothstep(0.123,1.15,t)
			yaw = lerp_angle(0.0,heading,smoothstep(0.26,1.17,t))
		C.air_pose("fran",at+Vector3.UP*(h*1.2 + sin(h*PI)*0.169),yaw,true)


# ---- ep1-08: the newspaper, the mirror, the purse, the spare hat ---------------------------------------------------------------

func _build_home() -> void:
	paper = Node3D.new()
	_box(paper, Vector3(0.46, 0.32, 0.01), "paper", Vector3.ZERO)
	for i in 4:
		_box(paper, Vector3(0.18, 0.01, 0.012), "char", Vector3(-0.1, 0.1 - i * 0.05, 0.0))
	add_child(paper)
	paper.visible = false
	spare_hat = Node3D.new()
	add_child(spare_hat)
	spare_hat.visible = false
	mirror = Node3D.new()
	add_child(mirror)
	var m := _at("c_e1_mirror")
	mirror.position = m
	mirror.rotation.y = S.layer.face("c_e1_mirror") if S and S.layer else 0.0
	_box(mirror, Vector3(0.74, 1.74, 0.07), "dark", Vector3(0, 0.95, 0))
	var g := _box(mirror, Vector3(0.6, 1.58, 0.01), "paper", Vector3(0, 0.95, 0.04))
	g.material_override = mat("mirror")
	for x in [-0.3, 0.3]:
		_box(mirror, Vector3(0.06, 0.1, 0.4), "dark", Vector3(x, 0.05, -0.12))
	mirror.visible = false
	purse = Node3D.new()
	add_child(purse)
	var sill = PR.at("sill")
	purse.position = (sill as Vector3) + Vector3(0.35, 0.04, 0.0) if sill is Vector3 else _at("c_e1_window", 1.1)
	_box(purse, Vector3(0.14, 0.08, 0.05), "purse", Vector3.ZERO)
	_ball(purse, 0.012, "yellow", Vector3(0, 0.045, 0.026))
	purse.visible = false


## Hold a small prop on a cast member (in front of the father's face, in the mother's hands). Their models come and go
## with her distance (cast.gd): _hands_tick() puts it there whenever there is one.
func _attach(n: Node3D, who: String, at: Vector3, on: bool) -> void:
	_in_hand.erase(n)
	n.visible = false
	if on:
		_in_hand[n] = [who, Transform3D(Basis.IDENTITY, at)]
		_hands_tick()
	elif n == spare_hat:
		var npc = _C().get_npc(who) if _C() else null
		for side: String in _brim:
			if npc and is_instance_valid(npc.actor) and is_same(npc.actor.reach[side], _brim[side]):
				npc.actor.reach[side] = null


func _hands_tick() -> void:
	var C = _C()
	for n: Node3D in _in_hand:
		var npc = C.get_npc(_in_hand[n][0]) if C else null
		var holder: Node3D = npc.holder if npc and is_instance_valid(npc.holder) else null
		n.visible = holder != null
		if holder:
			n.global_transform = holder.global_transform * (_in_hand[n][1] as Transform3D)
			if n == spare_hat and is_instance_valid(npc.actor):
				for side: String in _brim:
					_brim[side].target = n.global_transform * (_brim[side].at as Vector3)
					npc.actor.reach[side] = _brim[side]


## Her mother holds it out by the brim in both hands.
func show_spare_hat(on: bool) -> void:
	if not spare_hat:
		return
	if on and spare_hat.get_child_count() == 0:
		_copy_hat()
	_attach(spare_hat, "mother", Vector3(0.0, 0.98, 0.40), on)


## The spare is the very hat she has on: its cloth and its colours as they are at this moment, set down on the brim.
func _copy_hat() -> void:
	var p = _P()
	var worn: MeshInstance3D = p.actor.find_child("akari_witch_hat", true, false) if p and p.get("actor") is Node3D else null
	var sk := worn.get_node_or_null(worn.skeleton) as Skeleton3D if worn and worn.mesh is ArrayMesh else null
	var head := sk.find_bone("J_Bip_C_Head") if sk else -1
	var cloth := worn.bake_mesh_from_current_skeleton_pose() if head >= 0 else null
	if not cloth or cloth.get_surface_count() == 0:
		return
	var o := MeshInstance3D.new()
	o.mesh = cloth
	for i in cloth.get_surface_count():
		o.set_surface_override_material(i, worn.get_active_material(i))
	var upright := sk.get_bone_global_pose(head).affine_inverse()
	var box := upright * cloth.get_aabb()
	o.transform = Transform3D(Basis(), -Vector3(0.0, box.position.y, 0.0)) * upright
	spare_hat.add_child(o)
	# where the brim is widest, a little towards her who holds it: palms inwards, the fingers under it, the thumbs on top
	var edge := {"R": Vector3.ZERO, "L": Vector3.ZERO}
	for i in cloth.get_surface_count():
		for v: Vector3 in cloth.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var p1 := o.transform * v
			var side := "R" if p1.x < 0.0 else "L"
			if absf(p1.z + 0.08) < 0.06 and absf(p1.x) > absf(edge[side].x):
				edge[side] = p1
	for side: String in edge:
		var s := -1.0 if side == "R" else 1.0
		var along := Vector3(-0.42 * s, 0.10, 0.90).normalized() * s
		var back := Vector3(0.80 * s, -0.60, 0.0).slide(along).normalized()
		_brim[side] = {"w": 1.0, "at": edge[side] - Vector3(0.035 * s, 0.0, 0.0), "target": Vector3.ZERO, "grip": Vector3(0.085 * s, -0.022, 0.0),
			"palm": Basis(along, back, along.cross(back)), "curl": 0.55}


## Turn all the way round in front of the mirror (her own yaw summed while within 2 m of it).
func mirror_task(ok: Callable) -> bool:
	_turn.sum = 0.0
	_turn.last = _yaw()
	_turn.on = true
	B.task_card("story.ep1.task.mirror")
	while _turn.on:
		await G.frame
		if not ok.call():
			_turn.on = false
			return false
	B.coach({})
	return true


func _yaw() -> float:
	var p = _P()
	if p == null:
		return 0.0
	if p.get("actor") is Node3D:
		return (p.actor as Node3D).global_rotation.y
	return float(p.get("yaw")) if p.get("yaw") != null else 0.0


func _turn_tick() -> void:
	if not _turn.on:
		return
	var p = _P()
	if p == null or mirror == null:
		return
	var y := _yaw()
	var d := wrapf(y - float(_turn.last), -PI, PI)
	_turn.last = y
	if Vector2(p.pos.x - mirror.global_position.x, p.pos.z - mirror.global_position.z).length() > MIRROR_R:
		return
	_turn.sum = float(_turn.sum) + absf(d)
	if float(_turn.sum) >= MIRROR_TURN:
		_turn.on = false


# ---- the road out: the baker's bread on a crate, the gardener's flower bed ----------------------------------------------------

func _build_road() -> void:
	bread_set = Node3D.new()
	add_child(bread_set)
	bread_set.position = _at("c_e1_bakerCrate")
	bread_set.rotation.y = S.layer.face("c_e1_bakerCrate") if S and S.layer else 0.0
	_box(bread_set, Vector3(0.56, 0.44, 0.42), "wood", Vector3(0, 0.22, 0))
	_box(bread_set, Vector3(0.58, 0.04, 0.44), "dark", Vector3(0, 0.3, 0))
	_box(bread_set, Vector3(0.22, 0.24, 0.14), "paper", Vector3(0.04, 0.56, 0))
	for k in 3:
		_ball(bread_set, 0.055, "bread", Vector3(-0.02 + k * 0.05, 0.69, -0.01 + (k % 2) * 0.03), Vector3(1.0, 0.8, 1.0))
	for i in 3:
		var st := _mi(bread_set, _sphere(0.04), "steam", Vector3(0.04, 0.72, 0))
		bread_steam.append({"node": st, "ph": i / 3.0})
	bread_set.visible = false
	bed_set = Node3D.new()
	add_child(bed_set)
	bed_set.position = _at("c_e1_flowerBed")
	bed_set.rotation.y = S.layer.face("c_e1_flowerBed") if S and S.layer else 0.0
	# a plank box of earth beside him, seven flowers in a row
	_box(bed_set, Vector3(1.9, 0.26, 0.56), "wood", Vector3(0, 0.13, 0))
	_box(bed_set, Vector3(1.8, 0.04, 0.46), "soil", Vector3(0, 0.25, 0))
	var cols := ["pink", "yellow", "white", "blossom", "pink", "yellow", "white"]
	for i in BED_N:
		var pv := Node3D.new()
		bed_set.add_child(pv)
		pv.position = Vector3(-0.78 + i * 0.26, 0.26, (i % 2) * 0.1 - 0.05)
		_cyl(pv, 0.01, 0.013, 0.44, "green2", Vector3(0, 0.22, 0), 6)
		_ball(pv, 0.075, cols[i], Vector3(0, 0.46, 0), Vector3(1.0, 0.55, 1.0))
		_ball(pv, 0.03, "dark" if cols[i] == "yellow" else "yellow", Vector3(0, 0.49, 0))
		var leaf := _mi(pv, _cone(0.045, 0.15), "leafdark", Vector3(0.035, 0.12, 0))
		leaf.rotation.z = -0.8
		bed_stems.append(pv)
	bed_set.visible = false


func _road_set(id: String) -> void:
	if bread_set:
		bread_set.visible = id in ["c_e1_roadBread", "c_e1_roadCool"]
		for st in bread_steam:
			(st.node as Node3D).visible = bread_set.visible
	if bed_set:
		bed_set.visible = ROAD.has(id)
		_bloom.k = 1.0 if ROAD.find(id) > ROAD.find("c_e1_roadWater") else 0.0
		_bloom.to = _bloom.k
		_bloom_pose()


func _bloom_pose() -> void:
	for i in bed_stems.size():
		var hang := 1.25 + (i % 3) * 0.12
		(bed_stems[i] as Node3D).rotation = Vector3(lerpf(hang, 0.0, float(_bloom.k)), 0.0, 0.0)


func _road_tick(dt: float) -> void:
	if bread_set and bread_set.visible:
		for st in bread_steam:
			var n: Node3D = st.node
			if not n.visible:
				continue
			var ph := fmod(_t * 0.5 + float(st.ph), 1.0)
			n.position = Vector3(0.04 + sin(ph * 6.0) * 0.03, 0.72 + ph * 0.36, 0.0)
			n.scale = Vector3.ONE * (0.5 + ph)
	if float(_bloom.k) != float(_bloom.to):
		_bloom.k = move_toward(float(_bloom.k), float(_bloom.to), dt / 1.2)
		_bloom_pose()


# ---- tick and casts ------------------------------------------------------------------------------------------------------------

var _theory_shown := false

func tick(dt: float) -> void:
	if _built.is_empty():
		return
	_t += dt
	if key == "storm":
		_storm_tick(dt)
	_crown_tick(dt)
	_fire_tick(dt)
	pair.tick(dt)
	luggage.tick(dt)
	goodbye.hover(dt)
	_ice_tick(dt)
	_bowl_tick()
	_rain_tick(dt)
	if rain and rain.visible:
		rain.tick(_rain.pos, dt, maxf(0.0, _rain.hail/CLOUD_HAIL))
	autumn.tick(dt)
	if winter_set:
		winter_set.tick(dt)
	if roof:
		roof.tick(dt)
	_cap_tick(dt)
	_turn_tick()
	_hands_tick()
	_resting(dt)
	_cook_tick(dt)
	_road_tick(dt)
	if (key.begins_with("c_e1_theory") or key in ["c_e1_kettle", "c_e1_stove", "c_e1_roadCool", "c_e1_roadWater"]) \
			and not _theory_shown:
		var v = S.vars()
		if v is Dictionary and v.get("kit_step") == key and int(v.get("hits", 0)) > 0:
			_theory_shown = true
			theory_done(key)


func on_cast(p: Dictionary) -> void:
	if _built.is_empty():
		return
	if str(p.get("spell", "")) == "wind":
		var P = _P()
		_cast_state.fly = P != null and bool(P.on_broom)
		_cast_state.v = Vector2(P.vel.x, P.vel.z).length() if P else 0.0
		if roof:
			roof.wind()
	_rain_cast(p)
	autumn._rake_cast(p)


func on_applied(p: Dictionary) -> void:
	if _built.is_empty():
		return
	autumn.applied(p)
