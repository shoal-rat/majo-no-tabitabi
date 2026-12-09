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
##   await Y.bottle_task(ok) · Y.pass_task(ok) · Y.rain_task(ok) · Y.leaves_task(ok) · Y.lift_task(ok) · Y.wave_task(ok) · Y.mirror_task(ok)

const Hearth := preload("res://systems/fx/hearth.gd")   # the story fires (fx flame cards, smoke, embers, light)
const STEPS := ["storm", "c_e1_clap", "c_e1_breakdown", "honest", "c_e1_hearth", "c_e1_cook", "c_e1_kettle", "c_e1_stove",
	"c_e1_weeds", "c_e1_spring", "c_e1_summer",
	"c_e1_autumn", "c_e1_winter", "c_e1_theory1", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4", "c_e1_theory5",
	"c_e1_theory6", "c_e1_eave", "c_e1_chase",
	"c_e1_chaseRun", "c_e1_night", "c_e1_nightFly", "c_e1_nightSky", "practice", "duel", "invest", "c_e1_walkBack", "c_e1_packing", "c_e1_trunk", "c_e1_turn", "c_e1_glade", "c_e1_home",
	"c_e1_pack", "c_e1_mirror", "c_e1_door", "c_e1_roadBread", "c_e1_roadCool", "c_e1_roadGarden", "c_e1_roadWater",
	"c_e1_roadPin", "promise"]
const WINTER := ["c_e1_winter", "c_e1_theory1", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4", "c_e1_theory5",
	"c_e1_theory6", "c_e1_eave"]
const HEARTH := ["c_e1_hearth", "c_e1_winter", "c_e1_theory1", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4",
	"c_e1_theory5", "c_e1_theory6", "c_e1_eave"]
const HOME := ["c_e1_home", "c_e1_pack", "c_e1_mirror", "c_e1_door"]
const COOK := ["c_e1_cook", "c_e1_kettle", "c_e1_stove", "c_e1_weeds"]
const ROAD := ["c_e1_roadBread", "c_e1_roadCool", "c_e1_roadGarden", "c_e1_roadWater", "c_e1_roadPin", "promise"]
const BED_N := 7                  # flowers in the gardener's bed by the road
const WEEDS := [Vector2(0.0, 0.0), Vector2(1.3, 0.7), Vector2(-0.9, 1.2)]   # the bitter clumps round c_e1_weedPatch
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
const CLOUD_HAIL := 6.0
const CLOUD_FROM := [Vector2(-13.0, 3.0), Vector2(9.0, 10.0), Vector2(4.0, -13.0)]   # offsets from the line (x, z)
## leaf fire: the ring's radius, where a spark lands, how far the grass may burn before Fran sweeps it, the pile's burn
const RING_R := 1.4
const SPARK_R := 2.9
const FIRE_LIMIT := 6.0
const FIRE_WATCH := 12.0
const PILE_BURN := 9.0
## raking: three drifts of leaves round the ring, gusted in with wind before the fire
const RAKE_FROM := [Vector2(4.8, 1.5), Vector2(-3.0, 4.2), Vector2(-1.5, -4.8)]   # offsets from the ring (x, z)
const RAKE_A := 1.5               # m: a gust from closer than this scatters the drift
const RAKE_B := 7.0               # m: from farther it barely stirs it
const RAKE_WIDE := [1.0, 10.0]    # the band after five misses
const RAKE_PUSH := 2.6            # m a good gust carries a drift (3.4 m after five misses, bent toward the ring)
const RAKE_MAX := 9.0             # m from the ring a drift can be blown at most
## lift: the clover under the butterflies is a K2 window prop (props.json c_e1_liftFlowers: soft 6.5, hard 16.3 m/s on
## the wind cone) → a gust from about 2 … 9.2 m lifts them, closer scatters them
const LIFT := "c_e1_liftFlowers"
const MIRROR_R := 2.0
const MIRROR_TURN := deg_to_rad(330.0)
## Fran leading (chase, night flight, walk back) is the kit's K4 leader; the stage only shows the points' captions
const LEADS := ["c_e1_chaseRun", "c_e1_nightFly", "c_e1_walkBack"]
const CAP_DT := 0.15              # s between looks at where the leader is
# ep1-06 winter: the woodpile lean-to on the cottage's east wall. Snow on its roof in three runs (thin, middle, deep),
# an icicle under each run's edge (thin, middle, thick): all six the kit's K2 window props, so one gust is weighed at
# each by its own distance. A run clears at its snow's soft, an icicle drops past its hard (props.json).
const EAVE := ["c_e1_eaveA", "c_e1_eaveB", "c_e1_eaveC"]
const EAVE_ICE := ["c_e1_eaveIceA", "c_e1_eaveIceB", "c_e1_eaveIceC"]
const EAVE_Z := [2.2, 0.0, -2.2]        # m along the wall (+z: toward the porch) from c_e1_leanTo
const EAVE_SNOW := [0.08, 0.16, 0.27]   # m of snow on each run
const EAVE_ICE_LEN := [0.36, 0.55, 0.8]
const EAVE_ICE_R := [0.028, 0.05, 0.08]
const EAVE_WALL := 3.05                 # m: the roof's top at the wall, its edge 1.8 m out at 2.35 m
const EAVE_EDGE := 2.35
const EAVE_OUT := 1.8
const EAVE_REGROW := 2.4                # s until Fran freezes a fallen icicle back

signal crowned(result: String)
signal eave_gust(r: Dictionary)          # {cleared: [run], dropped: [icicle], weak: bool} after each wind cast at the lean-to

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
var bowl: Node3D
var bowl_fire: Hearth               # the fire in the bowl (systems/fx/hearth.gd), heat = _bowl_lit
var _bowl_lit := 0.0               # 0 out, 0.35 embers, 1 lit
# ep1-06
var spring_set: Node3D
var rain: Node3D
var cloud_balls: Array = []
var drops: MultiMeshInstance3D
var _drop_n := 0
var wet_quads: Array = []
var _rain := {"on": false, "i": 0, "pos": Vector3.ZERO, "home": Vector3.ZERO, "wet": 0.0, "hail": 0.0, "push": Vector3.ZERO,
	"gone": false, "how": ""}
var ring_set: Node3D
var pile: Node3D
var pile_fire: Hearth               # the leaf fire (hearth), heat follows the burn
var drifts: Array = []            # [{node: Node3D, pos: Vector3, from: Vector3, to: Vector3, t: float, in: bool}]
var _rake := {"on": false, "n": 0, "misses": 0}
var _leaves := {"on": false, "lit": false, "burn": 0.0, "sparks": 0, "spark_t": 0.0, "check_t": 0.0, "clear_t": 0.0,
	"swept": false, "wide": false}
var winter_set: Node3D
var cup_steam: Array = []
var ember: Node3D
var smoke: Array = []
var _smoke_up := false
var icicle: Node3D                 # the long icicle over the door (c_e1_theory5: warm its root and it drops)
var _icicle := {"fall": false, "v": 0.0, "y0": 0.0, "floor": 0.0}
const ICICLE_LEN := 0.85
var seat_snow: Node3D              # snow on the free end of the porch bench (c_e1_theory6: blow it off)
var lean_set: Node3D               # the woodpile lean-to (all winter); its snow runs and icicles below
var eave_runs: Array = []          # [{node, on, t, p0: Vector3, v, landed: Node3D}]
var eave_ice: Array = []           # [{node, state: "hang" | "fall" | "gone" | "grow", t, v, y0}]
var _eave := {"on": false, "t": {}, "hat": false, "hat_said": false, "drops": 0}
var _cap := {"on": false, "n": -1, "t": 0.0}   # the leader's captions: points passed so far (-1: not looked yet)
var _caps: Array = []              # per point [bark, line, who]
var cap_shown := 0                 # captions shown in the last leader step (the route test reads it)
# ep1-07
var trunk_ride: Node3D
var _fly := {"on": false, "t": 0.0, "from": Vector3.ZERO, "dir": Vector3.ZERO, "mode": ""}
# ep1-08
var kettle: Node3D
var kettle_steam: Array = []
var weed_clumps: Array = []
var _cook := {"on": false, "n": 0, "bread": false}
var _ice := {"on": false, "fly": false, "caught": false, "t": 0.0, "c": Vector3.ZERO, "from": Vector3.ZERO}
var mirror: Node3D
var paper: Node3D
var spare_hat: Node3D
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


# ---- materials of its own (the stage's toon set covers wood, stone, cloth …) ---------------------------------------------

func mat(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m: Material
	match id:
		"flame", "flame2", "ice", "steam", "smoke", "rain", "hail", "wet", "mirror", "cloud":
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
				"rain":
					s.albedo_color = Color(0.75, 0.85, 1.0, 0.55)
				"hail":
					s.albedo_color = Color(0.95, 0.98, 1.0, 0.95)
				"wet":
					s.albedo_color = Color(0.25, 0.32, 0.4, 0.0)
				"mirror":
					s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
					s.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					s.albedo_color = Color(0.78, 0.84, 0.9)
					s.metallic = 0.9
					s.roughness = 0.06
				"cloud":
					s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
					s.albedo_color = Color(0.86, 0.88, 0.92, 0.92)
					s.roughness = 1.0
			m = s
		"leaves": m = Look.toon(Color("a8662e"), {"surface": "leaf"})
		"leaves2": m = Look.toon(Color("c9923a"), {"surface": "leaf"})
		"ash": m = Look.toon(Color("4b4542"), {"surface": "stone"})
		"snow": m = Look.toon(Color("f3f6fa"), {"surface": "plaster"})
		"hat": m = Look.toon(Color("2f2b3d"), {"surface": "cloth"})
		"purse": m = Look.toon(Color("8d5a3a"), {"surface": "cloth"})
		"blossom": m = Look.toon(Color("f2c4d0"), {"surface": "petal"})
		"crown": m = Look.toon(Color("6f9a46"), {"surface": "leaf"})
		"trunkbox": m = Look.toon(Color("6e3b2c"), {"surface": "wood"})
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
			else (0.35 if WINTER.has(id) else 0.0)
	if kettle:
		kettle.visible = COOK.has(id)
		for st in kettle_steam:
			(st.node as Node3D).visible = id == "c_e1_weeds"
	for w in weed_clumps:
		(w as Node3D).visible = id == "c_e1_cook"
	_cook.on = false
	_ice.on = false
	_ice.fly = false
	if winter_set:
		winter_set.visible = WINTER.has(id)
		ember.visible = id == "c_e1_theory3"
		_smoke_up = false
		for s in smoke:
			(s.node as Node3D).visible = id == "c_e1_theory4"
		for st in cup_steam:
			(st.node as Node3D).visible = id in ["c_e1_theory3", "c_e1_theory4", "c_e1_theory5", "c_e1_theory6"]
		_icicle.fall = false
		var down := id in ["c_e1_theory6", "c_e1_eave"]
		icicle.position.y = (_icicle.floor + ICICLE_LEN - 0.3) if down else float(_icicle.y0)
		icicle.rotation = Vector3(0, 0, 0.18) if down else Vector3.ZERO
		seat_snow.visible = id != "c_e1_eave"
		_eave_reset()
	if spring_set:
		spring_set.visible = id == "c_e1_spring"
	if rain:
		rain.visible = false
		_rain.on = false
	if ring_set:
		ring_set.visible = id == "c_e1_autumn"
		_leaves.on = false
		_pile_reset()
	_rake.on = false
	for d in drifts:
		(d.node as Node3D).visible = false
	if ice_fly:
		ice_fly.visible = false
	if crown:
		crown.visible = false
		_crown.on = false
		_crown.head = false
	for f in fireballs:
		(f as Node3D).visible = false
	_fire_t = -1.0
	_ride(id in ["c_e1_turn", "c_e1_glade"])
	_fly.on = false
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
	_taunt_t = 1.5
	# the butterflies of ep1-03 come back for the parting
	if id == "c_e1_glade" and PR.cloud:
		PR.cloud.visible = true
		PR.set_cloud(_at("c_e1_liftFlowers", 0.7), false)   # over the clover patch (the K2 prop)


func _build() -> void:
	if not _built.is_empty():
		return
	_built["all"] = true
	_build_storm_bits()
	_build_bowl()
	_build_spring()
	_build_rain()
	_build_ring()
	_build_winter()
	_build_ride()
	_build_home()
	_build_cook()
	_build_road()


# ---- ep1-05: the ice butterfly, the crown of weeds, the fireballs; the fire bowl -------------------------------------------

func _build_storm_bits() -> void:
	ice_fly = Node3D.new()
	add_child(ice_fly)
	for s in [-1.0, 1.0]:
		var w := Node3D.new()
		ice_fly.add_child(w)
		var q: MeshInstance3D = PR.quad(w, Vector2(0.16, 0.12), "wing2", Vector3(s * 0.08, 0, 0), Vector3(-PI / 2.0, 0, 0))
		q.material_override = mat("ice")
	_mi(ice_fly, _sphere(0.015), "ice", Vector3.ZERO, Vector3(1, 1, 4))
	ice_fly.visible = false
	crown = Node3D.new()
	add_child(crown)
	for i in 12:
		var a := i * TAU / 12.0
		_mi(crown, _sphere(0.035), "crown", Vector3(cos(a) * 0.13, 0.0, sin(a) * 0.13), Vector3(1.4, 0.8, 1.0))
	for i in 3:
		var a := 0.4 + i * 2.1
		_mi(crown, _sphere(0.02), "yellow", Vector3(cos(a) * 0.13, 0.03, sin(a) * 0.13))
	crown.visible = false
	for i in 2:
		var f := _mi(self, _sphere(0.08), "flame", Vector3.ZERO)
		_mi(f, _sphere(0.05), "flame2", Vector3.ZERO)
		f.visible = false
		fireballs.append(f)


func _build_bowl() -> void:
	bowl = Node3D.new()
	add_child(bowl)
	var at := _at("c_e1_markBowl")
	bowl.position = at
	# a shallow stone bowl on three stones, logs in it
	for i in 3:
		var a := i * TAU / 3.0
		_box(bowl, Vector3(0.16, 0.14, 0.16), "stone", Vector3(cos(a) * 0.22, 0.07, sin(a) * 0.22))
	_cyl(bowl, 0.34, 0.22, 0.14, "stone", Vector3(0, 0.2, 0), 12)
	for i in 3:
		_box(bowl, Vector3(0.36, 0.06, 0.06), "dark", Vector3(0, 0.3, 0), Vector3(0, i * 1.05, 0.2))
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
	_ice.c = p.pos + Vector3(0, 1.3, 0)
	_ice.from = (from as Vector3) + Vector3(0, 1.3, 0) if from is Vector3 else _ice.c
	_ice.fly = true
	_ice.caught = false
	ice_fly.visible = true
	await B.say("c_e1_iceFly", {"keep_cam": true})
	if not ok.call():
		_ice.fly = false
		ice_fly.visible = false
		return false
	if p.has_method("set_control"):
		p.set_control(true)
	p.lock_t = 0.0          # her hands free: she may reach for it
	_ice.on = true
	var catch_it := func(): _ice.caught = true
	var h = B.hot(func(): return ice_fly.global_position if _ice.on else null, "story.prompt.c_e1_catch", catch_it, 2.4)
	B.task_card("story.ep1.task.ice")
	var t := 0.0
	while t < ICE_CATCH and not bool(_ice.caught) and is_inside_tree():
		if not ok.call():
			break
		t += get_process_delta_time()
		await get_tree().process_frame
	_ice.on = false
	_ice.fly = false
	if h and h.has_method("remove"):
		h.remove()
	B._hot.erase(h)
	B.coach({})
	if bool(_ice.caught):
		p.play_action("cast_raise")
		var yaw: float = float(p.get("yaw")) if p.get("yaw") != null else 0.0
		ice_fly.position = p.pos + Vector3(0, 1.15, 0.25).rotated(Vector3.UP, yaw)
		await B.wait(0.5)
	B.burst(ice_fly.position, Color("cfefff"), 0.35)
	ice_fly.visible = false
	return bool(_ice.caught)


func _ice_tick(dt: float) -> void:
	if not bool(_ice.fly) or ice_fly == null:
		return
	_ice.t = float(_ice.t) + dt
	var t: float = _ice.t
	var a := t * 2.6
	var to: Vector3 = (_ice.c as Vector3) + Vector3(cos(a) * 0.9, sin(t * 2.2) * 0.2, sin(a) * 0.9)
	if t < 0.6:
		to = (_ice.from as Vector3).lerp(to, t / 0.6)
	ice_fly.position = to
	ice_fly.rotation.y = -a
	var flap := sin(t * 16.0)
	(ice_fly.get_child(0) as Node3D).rotation.z = flap
	(ice_fly.get_child(1) as Node3D).rotation.z = -flap


# ---- ep1-05 the next morning: breakfast her way, the kettle on the fire bowl -------------------------------------------------

func _build_cook() -> void:
	kettle = Node3D.new()
	add_child(kettle)
	kettle.position = B.place("c_e1_markKettle")
	_cyl(kettle, 0.1, 0.13, 0.16, "iron", Vector3(0, 0.08, 0), 12)
	_cyl(kettle, 0.05, 0.1, 0.04, "iron", Vector3(0, 0.18, 0), 12)
	_box(kettle, Vector3(0.03, 0.03, 0.14), "iron", Vector3(0, 0.12, 0.15), Vector3(-0.6, 0, 0))
	_box(kettle, Vector3(0.18, 0.02, 0.02), "dark", Vector3(0, 0.27, 0))
	for i in 3:
		var st := _mi(kettle, _sphere(0.045), "steam", Vector3(0, 0.2, 0.22))
		kettle_steam.append({"node": st, "ph": i / 3.0})
	kettle.visible = false
	# three clumps of the bitter weed Fran served on her first morning, by the meadow edge
	var c := _at("c_e1_weedPatch")
	for o in WEEDS:
		var w := Node3D.new()
		var x: float = c.x + o.x
		var z: float = c.z + o.y
		w.position = Vector3(x, _ground(x, z), z)
		add_child(w)
		# tall enough to stand out of the meadow grass: a rosette of blades and three pale flower heads on stalks
		for k in 7:
			var a: float = k * TAU / 7.0 + float(o.x)
			var hk := 0.55 + (k % 3) * 0.07
			var blade := _mi(w, _cone(0.06, hk), "green2" if k % 2 else "leafdark", Vector3(cos(a) * 0.09, hk * 0.5, sin(a) * 0.09))
			blade.rotation = Vector3(sin(a) * 0.3, 0, cos(a) * 0.3)
		for k in 3:
			var a: float = k * TAU / 3.0 + 0.4
			_mi(w, _sphere(0.055), "white", Vector3(cos(a) * 0.08, 0.74 + k * 0.04, sin(a) * 0.08))
		w.visible = false
		weed_clumps.append(w)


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
		await get_tree().process_frame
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
	return true


func _cook_tick() -> void:
	if kettle == null or not kettle.visible:
		return
	for st in kettle_steam:
		var n: Node3D = st.node
		if not n.visible:
			continue
		var ph := fmod(_t * 0.6 + float(st.ph), 1.0)
		n.position = Vector3(sin(ph * 5.0) * 0.03, 0.22 + ph * 0.4, 0.22 + ph * 0.08)
		n.scale = Vector3.ONE * (0.6 + ph * 1.1)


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
	_crown.t = 0.0
	_crown.on = true
	_crown.head = false
	crown.visible = true
	B.task_card("story.ep1.task.crown")
	if C:
		C.gesture("fran", "cast_raise")
	var res: String = await crowned
	B.coach({})
	if not ok.call():
		return res
	return res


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
	crown.position = pos
	crown.rotation.y = _crown.t * 2.5
	if k < 1.0:
		return
	_crown.on = false
	var p = _P()
	var d := Vector2(p.pos.x - _crown.to.x, p.pos.z - _crown.to.z).length() if p else 9.0
	if d < CROWN_DODGE:
		_crown.head = true
		B.lset("ep1_crown", "worn")
		crowned.emit("worn")
	else:
		crown.position = Vector3(_crown.to.x, _ground(_crown.to.x, _crown.to.z) + 0.04, _crown.to.z)
		B.lset("ep1_crown", "dodged")
		crowned.emit("dodged")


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
	crown.global_position = xf.origin + Vector3(0, 0.2, 0)
	crown.rotation = Vector3(0, xf.basis.get_euler().y, 0)


## She takes the crown off and lays it on the grass.
func crown_off() -> void:
	_crown.head = false
	var p = _P()
	if p:
		var at: Vector3 = p.pos + Vector3(0.5, 0, 0.3)
		crown.position = Vector3(at.x, _ground(at.x, at.z) + 0.04, at.z)


## Fran juggles two little fireballs, and one pops over her head.
func fireball_show(sec := 2.0) -> void:
	var C = _C()
	var at = C.pos_of("fran") if C else null
	if not (at is Vector3):
		return
	var base: Vector3 = at + Vector3(0, 1.45, 0)
	for f in fireballs:
		(f as Node3D).visible = true
	var t := 0.0
	while t < sec and is_inside_tree():
		t += get_process_delta_time()
		for i in fireballs.size():
			var ph := t * 6.0 + i * PI
			(fireballs[i] as Node3D).position = base + Vector3(cos(ph) * 0.22, absf(sin(ph)) * 0.55, 0.15)
		await get_tree().process_frame
	B.burst(base + Vector3(0, 0.6, 0), Color("ff9a3c"), 0.45)
	for f in fireballs:
		(f as Node3D).visible = false


# ---- ep1-06 spring: two stumps (the bottles on them are the kit's K2 props) --------------------------------------------------------------------------

func _build_spring() -> void:
	spring_set = Node3D.new()
	add_child(spring_set)
	for id in ["c_e1_stumpA", "c_e1_stumpB"]:
		var at := _at(id)
		var stump := Node3D.new()
		stump.position = at
		spring_set.add_child(stump)
		_cyl(stump, 0.3, 0.36, 0.5, "wood", Vector3(0, 0.25, 0), 12)
		_cyl(stump, 0.29, 0.29, 0.02, "pale", Vector3(0, 0.505, 0), 12)
		for i in 5:
			var a := i * 1.3
			_mi(stump, _sphere(0.035), "blossom", Vector3(cos(a) * 0.36, 0.03, sin(a) * 0.4), Vector3(1, 0.4, 1))
	spring_set.visible = false


## The middle of a spring bottle (the kit's prop; its stump's top while the kit has not put it up).
func bottle_top(i: int) -> Vector3:
	var KP = B.kit_props()
	var c: Vector3 = KP.center(BOTTLES[i]) if KP else Vector3.INF
	return c if c != Vector3.INF else _at("c_e1_stumpA" if i == 0 else "c_e1_stumpB", 0.66)


func _bottle(i: int):
	var KP = B.kit_props()
	return KP.precise(BOTTLES[i]) if KP else null


## Spring: make her bottle rattle and stand (the kit's K2 verdict on each gust of her wind). The first fall brings
## Fran's own bottle and how she does it.
func bottle_task(ok: Callable) -> bool:
	var st := {"fell": 0, "gusts": 0}
	var on := func(kind: String, misses: int) -> bool:
		st.gusts += 1
		if kind == "strong":
			B.sfx("ui_back")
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
		await B.wait(0.4)
		return true
	return await B.precise_task(ok, {"prop": BOTTLES[0], "task": "story.ep1.task.bottle", "hint": "c_e1_bottleHint",
		"on": on})


## Fran's bottle, by Fran: a greeting, not a push (a good gust from where she stands).
func _bottle_demo(ok: Callable) -> void:
	var C = _C()
	if C:
		C.gesture("fran", "cast_wind")
	await B.say("c_e1_bottleDemo", {"keep_cam": true})
	if not ok.call():
		return
	var fr = C.pos_of("fran") if C else null
	var pr = _bottle(1)
	if pr:
		pr.push(10.0, (bottle_top(1) - (fr as Vector3)) if fr is Vector3 else Vector3.FORWARD, "wind", 3.5)
	B.burst(bottle_top(1), Color("d8f5e4"), 0.25)
	await B.wait(1.4)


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
			B.sfx("ui_back")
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

func _build_rain() -> void:
	rain = Node3D.new()
	add_child(rain)
	for i in 6:
		var a := i * TAU / 6.0
		var b := _mi(rain, _sphere(0.9 - (i % 3) * 0.15), "cloud", Vector3(cos(a) * 0.9, (i % 2) * 0.35, sin(a) * 0.7))
		cloud_balls.append(b)
	cloud_balls.append(_mi(rain, _sphere(1.0), "cloud", Vector3(0, 0.45, 0)))
	_drop_n = int(36 * _density())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.38, 0.02)
	mm.mesh = bm
	mm.instance_count = _drop_n
	drops = MultiMeshInstance3D.new()
	drops.multimesh = mm
	drops.material_override = mat("rain")
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.add_child(drops)
	rain.visible = false
	# a darker veil over each sheet: how wet it is
	if PR.line_set:
		for i in 3:
			var q: MeshInstance3D = PR.quad(PR.line_set, Vector2(1.22, 1.02), "cloth", Vector3(-2.0 + i * 1.6, 1.5, 0.016))
			q.material_override = mat("wet").duplicate()
			wet_quads.append(q)


func _set_wet(k: float) -> void:
	for q in wet_quads:
		var m: StandardMaterial3D = (q as MeshInstance3D).material_override
		m.albedo_color.a = clampf(k, 0.0, 1.0) * 0.55


func _line_center() -> Vector3:
	return _at("c_e1_line", 1.5)


## Three clouds from three sides; each must be pushed back out (16 m off the line) or rained out as hail before the sheets are soaked.
func rain_task(ok: Callable) -> bool:
	var line := _line_center()
	var misses := 0
	var hinted := false
	var first := true
	var i := 0
	B.task_card("story.ep1.task.rain", 0, 3)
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
		rain.visible = true
		rain.scale = Vector3.ONE
		rain.position = home
		_rain.on = true
		var C = _C()
		if C:
			C.gesture("fran", "cast_water")
		while _rain.on:
			await get_tree().process_frame
			if not ok.call():
				_rain.on = false
				rain.visible = false
				return false
		rain.visible = false
		if _rain.gone:
			if first:
				first = false
				B.lset("ep1_sheets", "hail" if _rain.how == "hail" else "pushed")
				await B.say("c_e1_rainHail" if _rain.how == "hail" else "c_e1_rainWind")
			i += 1
			B.task_card("story.ep1.task.rain", i, 3)
			continue
		# soaked: Fran laughs, dries them, the same cloud again
		misses += 1
		await B.say("c_e1_rainSoaked")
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
	rain.position = pos
	var flat := Vector2(pos.x - line.x, pos.z - line.z).length()
	if flat > CLOUD_GONE:
		_rain.gone = true
		_rain.how = "wind"
		_rain.on = false
		B.burst(pos, Color("dfe6ee"), 0.5)
		return
	if _rain.hail > 0.0:
		_rain.hail -= dt
		var k: float = clampf(float(_rain.hail) / CLOUD_HAIL, 0.0, 1.0)
		rain.scale = Vector3.ONE * (0.45 + 0.55 * k)
		if _rain.hail <= 0.0:
			_rain.gone = true
			_rain.how = "hail"
			_rain.on = false
			rain.scale = Vector3.ONE
			B.burst(pos, Color("eef6ff"), 0.4)
			return
	# over the sheets: wet them (hail bounces off)
	var over: bool = _over_line(pos)
	if over and _rain.hail <= 0.0:
		_rain.wet += CLOUD_WET * dt
		_set_wet(_rain.wet)
		if _rain.wet >= 1.0:
			_rain.on = false
	_drops_tick(over)


func _over_line(pos: Vector3) -> bool:
	if PR.line_set == null:
		return false
	var l: Vector3 = PR.line_set.to_local(Vector3(pos.x, PR.line_set.global_position.y, pos.z))
	return absf(l.x) < 3.4 and absf(l.z) < 1.6


func _drops_tick(_over: bool) -> void:
	if drops == null:
		return
	var mm := drops.multimesh
	var hail: bool = _rain.hail > 0.0
	drops.material_override = mat("hail" if hail else "rain")
	var fall := 3.6
	for i in _drop_n:
		var ph := fmod(_t * (2.4 if hail else 3.2) + i * 0.618, 1.0)
		var a := i * 2.399
		var r := 0.25 + fmod(i * 0.37, 1.0) * 1.3
		var y := -0.4 - ph * fall
		var x := cos(a) * r
		var z := sin(a) * r
		if hail and ph > 0.8:
			y = -0.4 - 0.8 * fall + sin((ph - 0.8) * 15.0) * 0.25
			x += (ph - 0.8) * 1.5
		var bs := Basis.IDENTITY.scaled(Vector3(2.5, 0.25, 2.5)) if hail else Basis.IDENTITY
		mm.set_instance_transform(i, Transform3D(bs, Vector3(x, y, z)))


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
			B.burst(c, Color("d8f5e4"), 0.3)
		"ice":
			if _rain.hail <= 0.0:
				_rain.hail = CLOUD_HAIL
				B.burst(c, Color("cfefff"), 0.4)
		"fire":
			_line_once("c_e1_rainFog")
		"water":
			rain.scale = Vector3.ONE * 1.25
			_line_once("c_e1_rainMore")


var _line_t := -99.0

func _line_once(id: String) -> void:
	if _t - _line_t < 6.0 or S.dialogue.active:
		return
	_line_t = _t
	B.say(id)


# ---- ep1-06 autumn: the leaf fire in its stone ring ---------------------------------------------------------------------------

func _build_ring() -> void:
	ring_set = Node3D.new()
	add_child(ring_set)
	var at := _at("c_e1_ring")
	ring_set.position = at
	# granite field stones big enough to stand out of the meadow grass (a campsite fire ring), on bare trodden soil
	for i in 12:
		var a := i * TAU / 12.0 + (0.12 if i % 2 else 0.0)
		_ball(ring_set, 0.25 + (i % 3) * 0.03, "stone", Vector3(cos(a) * RING_R, 0.16, sin(a) * RING_R), Vector3(1.3, 1.15, 1.0))
	_cyl(ring_set, RING_R - 0.05, RING_R + 0.1, 0.1, "dark", Vector3(0, 0.05, 0), 16)
	pile = Node3D.new()
	ring_set.add_child(pile)
	for i in 8:
		var a := i * 0.8
		_mi(pile, _sphere(0.4), "leaves" if i % 2 else "leaves2", Vector3(cos(a) * 0.34, 0.26 + (i % 3) * 0.1, sin(a) * 0.34),
			Vector3(1.2, 0.7, 1.0))
	# the leaf fire: ~1.1 m tongues off the heap, a heavier smoke (damp leaves), embers, its light
	pile_fire = Hearth.new({"size": 1.1, "light": 0.8, "range": 14.0, "ground": 0.6, "smoke": 1.6, "spread": 0.3})
	pile_fire.position = Vector3(0, 0.6, 0)
	pile_fire.visible = false
	ring_set.add_child(pile_fire)
	ring_set.visible = false
	for k in RAKE_FROM.size():
		var d := Node3D.new()
		add_child(d)
		for i in 5:
			var a := i * 1.3 + k
			_mi(d, _sphere(0.3), "leaves" if (i + k) % 2 else "leaves2", Vector3(cos(a) * 0.28, 0.16 + (i % 2) * 0.08,
				sin(a) * 0.28), Vector3(1.3, 0.75, 1.1))
		d.visible = false
		drifts.append({"node": d, "pos": Vector3.ZERO, "from": Vector3.ZERO, "to": Vector3.ZERO, "t": -1.0, "in": false})


func _pile_reset() -> void:
	if pile == null:
		return
	pile.visible = true
	pile.scale = Vector3.ONE
	_leaves.lit = false
	_leaves.burn = 0.0
	_leaves.sparks = 0
	_leaves.spark_t = 0.0
	_leaves.clear_t = 0.0
	if pile_fire:
		pile_fire.visible = false


func ring_pos() -> Vector3:
	return ring_set.global_position if ring_set else _at("c_e1_ring")


## Gust the three drifts of leaves into the ring (the heap grows with each). A gust from RAKE_A … RAKE_B m carries the
## drifts it reaches RAKE_PUSH m along the wind, and the ring's stones catch a drift blown across it; closer scatters it,
## farther barely stirs it (misses; hint after three, a wider band bent toward the ring after five). → true when done.
func rake_task(ok: Callable) -> bool:
	var c := ring_pos()
	for k in drifts.size():
		var d: Dictionary = drifts[k]
		var o: Vector2 = RAKE_FROM[k]
		var q := Vector3(c.x + o.x, 0.0, c.z + o.y)
		q.y = _ground(q.x, q.z)
		d.pos = q
		d.t = -1.0
		d["in"] = false
		(d.node as Node3D).global_position = q
		(d.node as Node3D).visible = true
	pile.visible = false
	_rake.on = true
	_rake.n = 0
	_rake.misses = 0
	var hinted := false
	B.task_card("story.ep1.task.rake", 0, drifts.size())
	while true:
		await get_tree().process_frame
		if not ok.call():
			_rake.on = false
			return false
		if int(_rake.n) >= drifts.size():
			break
		if int(_rake.misses) >= 3 and not hinted:
			hinted = true
			await B.say("c_e1_rakeHint")
			if ok.call():
				B.task_card("story.ep1.task.rake", int(_rake.n), drifts.size())
	_rake.on = false
	await get_tree().create_timer(0.6, false).timeout
	B.coach({})
	return ok.call()


func drift_pos(k: int):
	var d: Dictionary = drifts[k]
	return null if bool(d["in"]) or not (d.node as Node3D).visible else (d.node as Node3D).global_position


func _rake_cast(p: Dictionary) -> void:
	if not _rake.on or str(p.get("spell", "")) != "wind":
		return
	var from: Vector3 = p.get("pos", Vector3.ZERO)
	var dir: Vector3 = p.get("dir", Vector3.FORWARD)
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	var c := ring_pos()
	var wide: bool = int(_rake.misses) >= 5
	var a: float = float(RAKE_WIDE[0]) if wide else RAKE_A
	var b: float = float(RAKE_WIDE[1]) if wide else RAKE_B
	var hit := ""
	for d in drifts:
		if bool(d["in"]) or float(d.t) >= 0.0:
			continue
		var v: Vector3 = (d.pos as Vector3) - from
		v.y = 0.0
		var along := v.dot(dir)
		if along < 0.0 or along > 12.0 or (v - dir * along).length() > 1.0 + along * 0.15:
			continue
		var push := dir
		if along < a:
			# too close: the drift bursts and lands off to one side
			push = (dir + Vector3(-dir.z, 0, dir.x) * (1.0 if fmod(_t, 2.0) < 1.0 else -1.0)).normalized()
			hit = "strong" if hit != "ok" else hit
			_drift_go(d, (d.pos as Vector3) + push * 1.6, c)
			B.burst((d.pos as Vector3) + Vector3(0, 0.3, 0), Color("c9923a"), 0.25)
			continue
		if along > b:
			hit = "weak" if hit == "" else hit
			continue
		if wide:
			var to_ring := c - (d.pos as Vector3)
			to_ring.y = 0.0
			push = (dir + to_ring.normalized() * 0.8).normalized()
		hit = "ok"
		_drift_go(d, (d.pos as Vector3) + push * (3.4 if wide else RAKE_PUSH), c)
	match hit:
		"strong":
			_rake.misses = int(_rake.misses) + 1
			B.toast(G.t("story.ep1.scatter"))
		"weak":
			_rake.misses = int(_rake.misses) + 1
			B.toast(G.t("story.ep1.weak"))


## Send a drift along a gust: the ring's stones catch it if its path crosses the ring; never farther than RAKE_MAX out.
func _drift_go(d: Dictionary, to: Vector3, c: Vector3) -> void:
	var from: Vector3 = d.pos
	var seg := to - from
	seg.y = 0.0
	var L := seg.length()
	if L > 0.01:
		var k := clampf((c - from).dot(seg) / (L * L), 0.0, 1.0)
		var near := from + seg * k
		if Vector2(near.x - c.x, near.z - c.z).length() < RING_R - 0.3:
			to = near
	var off := Vector2(to.x - c.x, to.z - c.z)
	if off.length() > RAKE_MAX:
		off = off.normalized() * RAKE_MAX
		to = Vector3(c.x + off.x, 0.0, c.z + off.y)
	to.y = _ground(to.x, to.z)
	d.from = from
	d.to = to
	d.t = 0.0


func _rake_tick(dt: float) -> void:
	if not _rake.on:
		return
	var c := ring_pos()
	for d in drifts:
		if float(d.t) < 0.0:
			continue
		d.t = float(d.t) + dt / 0.6
		var k := minf(1.0, float(d.t))
		var q: Vector3 = (d.from as Vector3).lerp(d.to, k)
		q.y = _ground(q.x, q.z) + sin(k * PI) * 0.35
		(d.node as Node3D).global_position = q
		(d.node as Node3D).rotation.y += dt * 4.0
		if k < 1.0:
			continue
		d.t = -1.0
		d.pos = d.to
		if Vector2((d.pos as Vector3).x - c.x, (d.pos as Vector3).z - c.z).length() <= RING_R - 0.15:
			d["in"] = true
			(d.node as Node3D).visible = false
			_rake.n = int(_rake.n) + 1
			pile.visible = true
			pile.scale = Vector3.ONE * (0.45 + 0.55 * float(_rake.n) / float(drifts.size()))
			B.burst(c + Vector3(0, 0.4, 0), Color("c9923a"), 0.3)
			B.task_card("story.ep1.task.rake", int(_rake.n), drifts.size())


## Light the pile; it spits three sparks into the grass outside the ring (the world's grass fire); water or wind on them.
## Grass burning past 6 m: Fran sweeps it out (a miss) and piles new leaves. Done: the pile burned down, nothing burning.
func leaves_task(ok: Callable) -> bool:
	var E = G.sys("elements")
	var c := ring_pos()
	if E and E.fire:
		E.fire.wet(c.x, c.z, RING_R + 0.6, 900.0)   # bare ground in the ring and round its stones (a bolt at the pile splashes)
	var misses := 0
	var hinted := false
	_leaves.on = true
	_leaves.swept = false
	_leaves.wide = false
	_pile_reset()
	B.task_card("story.ep1.task.leaves")
	while true:
		await get_tree().process_frame
		if not ok.call():
			_leaves.on = false
			return false
		if _leaves.swept:
			_leaves.swept = false
			misses += 1
			_leaves.on = false
			await B.say("c_e1_leavesFran")
			if E and E.fire:
				E.fire.extinguish(c.x, c.z, FIRE_WATCH + 4.0)
			if misses >= 3 and not hinted:
				hinted = true
				await B.say("c_e1_leavesHint")
			if misses >= 5:
				_leaves.wide = true
			if not ok.call():
				return false
			_pile_reset()
			_leaves.on = true
			B.task_card("story.ep1.task.leaves")
			continue
		if _leaves.lit and float(_leaves.burn) >= PILE_BURN and float(_leaves.clear_t) >= 2.0:
			break
	_leaves.on = false
	B.coach({})
	return true


func _leaves_tick(dt: float) -> void:
	if not _leaves.on:
		return
	var E = G.sys("elements")
	var c := ring_pos()
	if _leaves.lit:
		_leaves.burn += dt
		var k: float = clampf(1.0 - float(_leaves.burn) / PILE_BURN, 0.0, 1.0)
		pile.scale = Vector3(1.0, 0.25 + 0.75 * k, 1.0)
		pile_fire.visible = k > 0.02
		pile_fire.heat = 0.25 + 0.85 * k
		pile_fire.position.y = 0.2 + 0.4 * pile.scale.y   # on the heap as it sinks (its firelight stays on the ground)
		pile_fire.ground = pile_fire.position.y
		if k <= 0.0:
			pile.visible = false
		# sparks: three (one after five misses), at 1.5 s, 4 s, 6.5 s
		var due := [1.5, 4.0, 6.5]
		var n_max := 1 if _leaves.wide else 3
		if int(_leaves.sparks) < n_max and float(_leaves.burn) >= float(due[int(_leaves.sparks)]) and E and E.fire:
			var a := 0.7 + int(_leaves.sparks) * 2.2
			var at := c + Vector3(cos(a), 0, sin(a)) * SPARK_R
			E.fire.ignite(at.x, at.z, 0.6, 0.55)
			B.burst(at + Vector3(0, 0.3, 0), Color("ffb060"), 0.25)
			if int(_leaves.sparks) == 0:
				_line_once("c_e1_leavesSpark")
			_leaves.sparks += 1
	_leaves.check_t -= dt
	if _leaves.check_t > 0.0 or E == null or E.fire == null:
		return
	_leaves.check_t = 0.4
	var far := 0.0
	var any := false
	for cell in E.fire.cells.values():
		var d := Vector2(float(cell.x) - c.x, float(cell.z) - c.z).length()
		if d < RING_R + 0.3 or d > FIRE_WATCH:
			continue
		any = true
		far = maxf(far, d)
	if far > FIRE_LIMIT:
		_leaves.swept = true
		return
	_leaves.clear_t = 0.0 if any else float(_leaves.clear_t) + 0.4


func _leaves_cast(p: Dictionary) -> void:
	if not _leaves.on or _leaves.lit or str(p.get("spell", "")) != "fire":
		return
	var c := ring_pos() + Vector3(0, 0.3, 0)
	var from: Vector3 = p.get("pos", Vector3.ZERO)
	var dir: Vector3 = (p.get("dir", Vector3.FORWARD) as Vector3).normalized()
	var along := (c - from).dot(dir)
	if along >= 0.0 and along <= 30.0 and ((c - from) - dir * along).length() <= RING_R:
		_light_pile()


func _leaves_applied(p: Dictionary) -> void:
	if not _leaves.on or _leaves.lit or str(p.get("element", "")) != "fire":
		return
	var at = p.get("pos")
	if at is Vector3 and Vector2(at.x - ring_pos().x, at.z - ring_pos().z).length() <= RING_R + float(p.get("radius", 0.0)):
		_light_pile()


func _light_pile() -> void:
	_leaves.lit = true
	_leaves.burn = 0.0
	B.burst(ring_pos() + Vector3(0, 0.4, 0), Color("ff9a3c"), 0.4)


# ---- ep1-06 winter: snow on the porch, the teacup, the ember, the smoke ---------------------------------------------------------

func _build_winter() -> void:
	winter_set = Node3D.new()
	add_child(winter_set)
	var porch := _at("c_e1_porch")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1201
	var n := int(10 * _density())
	for i in n:
		var a := rng.randf() * TAU
		var r := 1.6 + rng.randf() * 4.0
		var x := porch.x + cos(a) * r
		var z := porch.z + sin(a) * r
		var s := 0.5 + rng.randf() * 0.9
		_cyl(winter_set, s, s * 1.1, 0.03, "snow", Vector3(x, _ground(x, z) + 0.012, z), 10)
	_box(winter_set, Vector3(1.6, 0.03, 0.06), "snow", porch + Vector3(0, 0.96, -0.2))
	# a stool by the bench end with Fran's cup
	var cup := _at("c_e1_markCup")
	_cyl(winter_set, 0.17, 0.17, 0.04, "wood", Vector3(cup.x, cup.y + 0.43, cup.z), 10)
	for i in 3:
		var a := i * TAU / 3.0
		_box(winter_set, Vector3(0.04, 0.43, 0.04), "dark", Vector3(cup.x + cos(a) * 0.11, cup.y + 0.21, cup.z + sin(a) * 0.11))
	var cy: float = B.place("c_e1_markCup").y
	_cyl(winter_set, 0.045, 0.04, 0.08, "white", Vector3(cup.x, cy - 0.04, cup.z), 10)
	for i in 3:
		var s := _mi(winter_set, _sphere(0.05), "steam", Vector3(cup.x, cy, cup.z))
		cup_steam.append({"node": s, "ph": i / 3.0, "base": Vector3(cup.x, cy, cup.z)})
	var e: Vector3 = B.place("c_e1_markEmber")
	ember = Node3D.new()
	ember.position = e
	winter_set.add_child(ember)
	_mi(ember, _sphere(0.05), "flame", Vector3.ZERO)
	_mi(ember, _sphere(0.03), "flame2", Vector3(0.06, 0, 0.02))
	var sm: Vector3 = B.place("c_e1_markSmoke")
	for i in 5:
		var s := _mi(winter_set, _sphere(0.28), "smoke", sm)
		smoke.append({"node": s, "ph": i / 5.0})
	# icicles along the door lintel; the long one over the step is the fifth question
	var ic: Vector3 = B.place("c_e1_markIcicle")
	for k in [[-2.2, 0.26], [-1.6, 0.42], [-1.05, 0.2], [-0.5, 0.34], [0.55, 0.3], [0.9, 0.18]]:
		var ln: float = k[1]
		_cyl(winter_set, 0.032, 0.0, ln, "ice", Vector3(ic.x + float(k[0]), ic.y - ln * 0.5, ic.z))
	icicle = Node3D.new()
	icicle.position = ic
	winter_set.add_child(icicle)
	_cyl(icicle, 0.075, 0.0, ICICLE_LEN, "ice", Vector3(0, -ICICLE_LEN * 0.5, 0))
	_icicle.y0 = ic.y
	_icicle.floor = _ground(ic.x, ic.z) + 0.1
	# the drift on the doorstep that catches it
	_cyl(winter_set, 0.5, 0.62, 0.14, "snow", Vector3(ic.x, _ground(ic.x, ic.z) + 0.06, ic.z + 0.25))
	# snow on the free end of the bench (Fran sits at the other end): the last question
	seat_snow = Node3D.new()
	seat_snow.position = B.place("c_e1_markSeat") + Vector3(0, -0.04, 0)
	winter_set.add_child(seat_snow)
	_box(seat_snow, Vector3(0.6, 0.06, 0.38), "snow", Vector3.ZERO)
	_ball(seat_snow, 0.14, "snow", Vector3(0.06, 0.03, 0.02), Vector3(1.7, 0.45, 1.2))
	_build_lean_to()
	winter_set.visible = false


func _winter_tick(dt: float) -> void:
	if winter_set == null or not winter_set.visible:
		return
	for st in cup_steam:
		var n: Node3D = st.node
		if not n.visible:
			continue
		var ph := fmod(_t * 0.5 + float(st.ph), 1.0)
		n.position = (st.base as Vector3) + Vector3(sin(ph * 6.0) * 0.03, 0.05 + ph * 0.35, 0)
		n.scale = Vector3.ONE * (0.6 + ph)
	var bowl_at: Vector3 = B.place("c_e1_markBowl")
	var bench: Vector3 = _at("c_e1_porch", 1.0)
	for st in smoke:
		var n: Node3D = st.node
		if not n.visible:
			continue
		var ph := fmod(_t * 0.3 + float(st.ph), 1.0)
		var to: Vector3 = (bowl_at + Vector3(0, 3.2, 0)) if _smoke_up else bench
		n.position = (bowl_at + Vector3(0, 0.5, 0)).lerp(to, ph)
		n.scale = Vector3.ONE * (0.6 + ph * 1.2)
	if ember and ember.visible:
		ember.scale = Vector3.ONE * (0.9 + 0.2 * sin(_t * 7.0))
	if _icicle.fall:
		_icicle.v = float(_icicle.v) + 9.8 * dt
		icicle.position.y -= float(_icicle.v) * dt
		var rest: float = float(_icicle.floor) + ICICLE_LEN - 0.3
		if icicle.position.y <= rest:
			icicle.position.y = rest
			icicle.rotation = Vector3(0, 0, 0.18)
			_icicle.fall = false
			B.burst(icicle.global_position - Vector3(0, ICICLE_LEN - 0.2, 0), Color("ffffff"), 0.3)


# ---- ep1-06 winter: the snow on the woodpile lean-to, the icicles under it (c_e1_eave) ------------------------------------

## An Alpine woodpile under a lean-to roof on the east wall: posts, an edge beam, a board roof falling east, the logs'
## ends stacked against the wall; three runs of snow on the roof and an icicle under each.
func _build_lean_to() -> void:
	var c := _at("c_e1_leanTo")
	lean_set = Node3D.new()
	lean_set.position = c
	winter_set.add_child(lean_set)
	var wall_x := -EAVE_OUT * 0.5
	var edge_x := EAVE_OUT * 0.5
	var slope := atan2(EAVE_WALL - EAVE_EDGE, EAVE_OUT)
	var run := EAVE_OUT / cos(slope) + 0.2
	_box(lean_set, Vector3(run, 0.06, 6.8), "wood", Vector3(0.1, (EAVE_WALL + EAVE_EDGE) * 0.5, 0), Vector3(0, 0, -slope))
	_box(lean_set, Vector3(0.12, 0.12, 6.7), "dark", Vector3(edge_x, EAVE_EDGE - 0.06, 0))
	for z in [-3.25, -1.1, 1.1, 3.25]:
		_box(lean_set, Vector3(0.1, EAVE_EDGE - 0.1, 0.1), "dark", Vector3(edge_x - 0.05, (EAVE_EDGE - 0.1) * 0.5, z))
	# the woodpile: a block of split logs against the wall, their ends to the east
	_box(lean_set, Vector3(0.9, 1.5, 6.0), "trunkbox", Vector3(wall_x + 0.5, 0.75, 0))
	var cols := int(clampf(12.0 * _density(), 6.0, 18.0))
	for r in 4:
		for k in cols:
			var z := -2.85 + (k + 0.5 * (r % 2)) * 5.7 / float(cols)
			var o: MeshInstance3D = PR.cyl(lean_set, 0.085, 0.085, 0.06, "wood", Vector3(wall_x + 0.96, 0.2 + r * 0.36, z),
				Vector3(0, 0, PI / 2.0), 7)
			o.material_override = mat("wood")
	# old snow lying in the yard by the shed, so what slides off lands among its own kind
	var rng := RandomNumberGenerator.new()
	rng.seed = 1207
	for i in int(6 * _density()):
		var x := edge_x + 0.9 + rng.randf() * 3.2
		var z := rng.randf_range(-3.6, 3.6)
		var s := 0.45 + rng.randf() * 0.8
		_cyl(lean_set, s, s * 1.1, 0.03, "snow", Vector3(x, _ground(c.x + x, c.z + z) - c.y + 0.012, z), 10)
	for i in 3:
		var sn := Node3D.new()
		lean_set.add_child(sn)
		var t: float = EAVE_SNOW[i]
		var y := lerpf(EAVE_WALL, EAVE_EDGE, 0.5) + 0.03 + t * 0.5
		sn.position = Vector3(0.0, y, float(EAVE_Z[i]))
		sn.rotation = Vector3(0, 0, -slope)
		_box(sn, Vector3(EAVE_OUT / cos(slope) - 0.1, t, 1.95), "snow", Vector3.ZERO)
		_ball(sn, 1.0, "snow", Vector3(-0.05, t * 0.45, 0), Vector3(0.78, t * 0.9, 0.9))   # a pillowed top
		var lip := t * 0.9 + 0.04
		_ball(sn, lip, "snow", Vector3(EAVE_OUT * 0.5 / cos(slope) - 0.02, -t * 0.1, 0), Vector3(1.0, 1.0, 0.95 / lip))
		var landed := Node3D.new()
		lean_set.add_child(landed)
		landed.position = Vector3(edge_x + 0.35, 0.0, float(EAVE_Z[i]))
		_ball(landed, 0.3 + t, "snow", Vector3(0, 0.05, 0), Vector3(1.4, 0.6, 2.4))
		landed.visible = false
		eave_runs.append({"node": sn, "on": true, "t": 0.0, "p0": sn.position, "v": 0.0, "landed": landed})
		var ic := Node3D.new()
		lean_set.add_child(ic)
		ic.position = Vector3(edge_x, EAVE_EDGE - 0.12, float(EAVE_Z[i]))
		var ln: float = EAVE_ICE_LEN[i]
		_cyl(ic, float(EAVE_ICE_R[i]), 0.0, ln, "ice", Vector3(0, -ln * 0.5, 0))
		eave_ice.append({"node": ic, "state": "hang", "t": 0.0, "v": 0.0, "y0": ic.position.y})


func _eave_reset() -> void:
	_eave.on = false
	_eave.hat = false
	_eave.hat_said = false
	_eave.drops = 0
	for r in eave_runs:
		var n: Node3D = r.node
		n.position = r.p0
		n.rotation = Vector3(0, 0, -atan2(EAVE_WALL - EAVE_EDGE, EAVE_OUT))
		n.scale = Vector3.ONE
		n.visible = true
		r.on = true
		r.t = 0.0
		r.v = 0.0
		(r.landed as Node3D).visible = false
	for e in eave_ice:
		var n: Node3D = e.node
		n.position.y = float(e.y0)
		n.scale = Vector3.ONE
		n.visible = true
		e.state = "hang"


func _eave_left() -> int:
	var n := 0
	for r in eave_runs:
		n += int(bool(r.on))
	return n


func _eave_mark(KP) -> void:
	for id in EAVE + EAVE_ICE:
		var rows: Array = KP.gusts(id)
		_eave.t[id] = float(rows[-1].t) if rows.size() else -1.0


## After a wind cast (deferred: the kit has weighed it at all six by then): which runs it cleared, which icicles it
## dropped, or that it reached the roof and did nothing.
func _eave_check() -> void:
	var KP = B.kit_props()
	if not _eave.on or KP == null:
		return
	var r := {"cleared": [], "dropped": [], "weak": false}
	var touched := false
	for i in 3:
		var rows: Array = KP.gusts(EAVE[i])
		if rows.size() and float(rows[-1].t) > float(_eave.t.get(EAVE[i], -1.0)):
			touched = true
			if bool(eave_runs[i].on) and str(rows[-1].verdict) != "soft":
				r.cleared.append(i)
		var ri: Array = KP.gusts(EAVE_ICE[i])
		if ri.size() and float(ri[-1].t) > float(_eave.t.get(EAVE_ICE[i], -1.0)):
			touched = true
			if str(eave_ice[i].state) == "hang" and str(ri[-1].verdict) == "hard":
				r.dropped.append(i)
	_eave_mark(KP)
	if not touched:
		return
	var P = _P()
	for i in r.cleared:
		var e: Dictionary = eave_runs[i]
		e.on = false
		e.t = 0.0
		e.v = 0.0
		var drip: Vector3 = lean_set.to_global(Vector3(EAVE_OUT * 0.5 + 0.35, 0, float(EAVE_Z[i])))
		if P and Vector2(P.pos.x - drip.x, P.pos.z - drip.z).length() < 1.3:
			_eave.hat = true
	for i in r.dropped:
		var e: Dictionary = eave_ice[i]
		e.state = "fall"
		e.v = 0.0
		e.t = 0.0
		_eave.drops = int(_eave.drops) + 1
	r.weak = r.cleared.is_empty() and r.dropped.is_empty()
	eave_gust.emit(r)


## The lesson: clear the three runs; an icicle that drops is a miss (Fran freezes it back), a gust that moves nothing too.
## Hint after three misses, the kit's widened bands after five.
func eave_task(ok: Callable) -> bool:
	var KP = B.kit_props()
	if KP == null or KP.precise(EAVE[0]) == null:
		push_warning("[ep1] the lean-to's props are not up")
		return ok.call()
	B.task = "wind"
	B.ready_wind()
	_eave_mark(KP)
	_eave.on = true
	B.task_card("story.ep1.task.eave")
	var misses := 0
	var hinted := false
	var wide := false
	var weak := 0
	var dropped := 0
	while _eave_left() > 0:
		var r: Dictionary = await eave_gust
		if not ok.call():
			break
		if r.dropped.size():
			misses += 1
			dropped += 1
			B.sfx("ui_back")
			if dropped == 1:
				await B.say("c_e1_eaveDrop")
			else:
				B.toast(G.t("story.ep1.eaveDrop"))
		elif bool(r.weak):
			misses += 1
			weak += 1
			if weak == 1:
				await B.say("c_e1_eaveWeak")
			else:
				B.toast(G.t("story.ep1.eaveWeak"))
		if bool(_eave.hat) and not bool(_eave.hat_said) and ok.call():
			_eave.hat_said = true
			await B.say("c_e1_eaveHat")
		if not ok.call():
			break
		if misses >= 3 and not hinted:
			hinted = true
			await B.say("c_e1_eaveHint")
		if misses >= 5 and not wide:
			wide = true
			for id in EAVE + EAVE_ICE:
				KP.widen(id, true)
		if ok.call() and _eave_left() > 0:
			B.task_card("story.ep1.task.eave")
	_eave.on = false
	for id in EAVE + EAVE_ICE:
		KP.widen(id, false)
	B.task = ""
	B.coach({})
	if not ok.call():
		return false
	B.lset("ep1_eave", dropped)
	await B.wait(0.6)
	return true


func _eave_tick(dt: float) -> void:
	if lean_set == null or not lean_set.is_visible_in_tree():
		return
	var slope := atan2(EAVE_WALL - EAVE_EDGE, EAVE_OUT)
	var down := Vector3(cos(slope), -sin(slope), 0)
	for e in eave_runs:
		if bool(e.on) or not (e.node as Node3D).visible:
			continue
		var n: Node3D = e.node
		e.t = float(e.t) + dt
		var t: float = e.t
		if t < 0.55:
			n.position = (e.p0 as Vector3) + down * (3.2 * t * t)
		else:
			e.v = float(e.v) + 9.8 * dt
			n.position += Vector3(1.4 * dt, -float(e.v) * dt, 0)
			n.rotation.z -= 0.5 * dt
			n.scale = n.scale.lerp(Vector3(0.6, 1.4, 0.75), minf(1.0, dt * 4.0))   # it slumps as it drops
			if n.position.y < 0.25:
				n.visible = false
				(e.landed as Node3D).visible = true
				var at := n.global_position
				B.burst(at, Color("ffffff"), 0.35)
				if bool(_eave.hat):
					var P = _P()
					if P:
						B.burst(P.pos + Vector3(0, 1.7, 0), Color("ffffff"), 0.25)
	for i in eave_ice.size():
		var e: Dictionary = eave_ice[i]
		var n: Node3D = e.node
		match str(e.state):
			"fall":
				e.v = float(e.v) + 9.8 * dt
				n.position.y -= float(e.v) * dt
				if n.position.y < float(EAVE_ICE_LEN[i]) * 0.9:
					n.visible = false
					e.state = "gone"
					e.t = 0.0
					B.burst(n.global_position - Vector3(0, 0.5, 0), Color("dff3ff"), 0.3)
			"gone":
				e.t = float(e.t) + dt
				if float(e.t) >= EAVE_REGROW:
					n.position.y = float(e.y0)
					n.scale = Vector3(1, 0.05, 1)
					n.visible = true
					e.state = "grow"
					e.t = 0.0
					B.burst(n.global_position, Color("cfefff"), 0.2)
			"grow":
				e.t = float(e.t) + dt
				var k := minf(1.0, float(e.t) / 0.7)
				n.scale = Vector3(1, maxf(0.05, k), 1)
				if k >= 1.0:
					e.state = "hang"


## A theory answer landed: its mark shows it (the kit judges the cast; this is only the look).
func theory_done(step_id: String) -> void:
	match step_id:
		"c_e1_kettle":
			B.burst(B.place("c_e1_markKettle") + Vector3(0, 0.2, 0), Color("d8ecff"), 0.3)
		"c_e1_stove":
			_bowl_lit = 1.0
			for st in kettle_steam:
				(st.node as Node3D).visible = true
			B.burst(B.place("c_e1_markBowl") + Vector3(0, 0.4, 0), Color("ff9a3c"), 0.35)
		"c_e1_theory1":
			_bowl_lit = 1.0
			B.burst(B.place("c_e1_markBowl") + Vector3(0, 0.4, 0), Color("ff9a3c"), 0.4)
		"c_e1_theory2":
			B.burst(B.place("c_e1_markCup"), Color("cfefff"), 0.3)
		"c_e1_theory3":
			ember.visible = false
			B.burst(B.place("c_e1_markEmber") + Vector3(0, 0.2, 0), Color("e8f2ff"), 0.35)
		"c_e1_theory4":
			_smoke_up = true
		"c_e1_theory5":
			_icicle.fall = true
			_icicle.v = 0.0
			B.burst(icicle.global_position, Color("ffcf8a"), 0.18)
		"c_e1_theory6":
			seat_snow.visible = false
			B.burst(seat_snow.global_position + Vector3(0.3, 0.15, 0), Color("ffffff"), 0.4)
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


# ---- ep1-07: the trunk on Fran's broom, the turn, the butterflies, her flight away -----------------------------------------

func _build_ride() -> void:
	trunk_ride = Node3D.new()
	_box(trunk_ride, Vector3(0.62, 0.38, 0.4), "trunkbox", Vector3.ZERO)
	_box(trunk_ride, Vector3(0.64, 0.05, 0.42), "iron", Vector3(0, 0.12, 0))
	_box(trunk_ride, Vector3(0.64, 0.05, 0.42), "iron", Vector3(0, -0.12, 0))
	for x in [-0.18, 0.18]:
		_box(trunk_ride, Vector3(0.02, 0.42, 0.44), "thread", Vector3(x, 0, 0))


## The trunk rides on Fran's broom (fixed after the knot test: nothing can fall in flight).
func _ride(on: bool) -> void:
	if trunk_ride == null:
		return
	var C = _C()
	var n = C.get_npc("fran") if C else null
	var holder: Node3D = n.holder if n and n.get("holder") is Node3D else null
	if not on or holder == null:
		if trunk_ride.get_parent():
			trunk_ride.get_parent().remove_child(trunk_ride)
		return
	if trunk_ride.get_parent() != holder:
		if trunk_ride.get_parent():
			trunk_ride.get_parent().remove_child(trunk_ride)
		holder.add_child(trunk_ride)
	# on the twig bundle, clear of her: 0.72 m back it sat against her back, her hair and robe streaming in the wind
	# (the bundle's top there is ~0.15 m over the shaft at Broom.SEAT.y; the box is 0.4 m along the broom)
	trunk_ride.position = Vector3(0, 0.74, -0.95)
	trunk_ride.visible = true


## Fran mounts and swings one tight circle over the yard (sec), then lands where she stood.
func fran_turn(sec := 4.5) -> void:
	var C = _C()
	var home = C.pos_of("fran") if C else null
	if not (home is Vector3):
		return
	_ride(true)
	var c: Vector3 = home
	var t := 0.0
	while t < sec and is_inside_tree():
		t += get_process_delta_time()
		var k := t / sec
		var a := k * TAU
		var h := sin(k * PI) * 3.0
		var pos := c + Vector3(sin(a) * 3.2, h + 0.3, (1.0 - cos(a)) * 3.2)
		C.air_pose("fran", pos, a + PI / 2.0, true)
		await get_tree().process_frame
	C.air_pose("fran", c, 0.0, false)


## Fran gets on her broom and hovers, ready to lead (the chase).
func fran_mount() -> void:
	var C = _C()
	var home = C.pos_of("fran") if C else null
	if not (home is Vector3):
		return
	var p = _P()
	var yaw := atan2(p.pos.x - home.x, p.pos.z - home.z) if p else 0.0
	var t := 0.0
	while t < 0.8 and is_inside_tree():
		t += get_process_delta_time()
		C.air_pose("fran", (home as Vector3) + Vector3(0, 1.2 * t / 0.8, 0), yaw, true)
		await get_tree().process_frame


## Fran rises over the glade and hovers (the butterflies go up round her next).
func fran_rise(h := 2.6, sec := 2.0) -> void:
	var C = _C()
	var home = C.pos_of("fran") if C else null
	if not (home is Vector3):
		return
	_ride(true)
	var t := 0.0
	var p = _P()
	while t < sec and is_inside_tree():
		t += get_process_delta_time()
		var yaw := atan2(p.pos.x - home.x, p.pos.z - home.z) if p else 0.0
		C.air_pose("fran", (home as Vector3) + Vector3(0, h * t / sec, 0), yaw, true)
		await get_tree().process_frame
	_fly.from = (home as Vector3) + Vector3(0, h, 0)


func fran_head() -> Vector3:
	return (_fly.from as Vector3) + Vector3(0, 1.5, 0)


## Lift: a gentle gust into the butterflies on the clover sends them up round her; a hard one scatters them (they
## gather again). The clover is a K2 window prop: the kit judges the gust.
func lift_task(ok: Callable) -> bool:
	var cloud_at: Vector3 = PR._cloud.pos
	var on := func(kind: String, _m: int) -> bool:
		if kind == "strong":
			PR.scatter_fx(cloud_at)
			if B.lget("ep1_lift") != "scattered" and int(_m) == 0:
				B.lset("ep1_lift", "scattered")
			await B.say("c_e1_liftScatter")
			await B.wait(1.0)
			return false
		if kind == "weak":
			return false
		PR.set_cloud(fran_head(), true)
		await B.wait(1.6)
		PR.set_cloud(fran_head(), false)
		return true
	return await B.precise_task(ok, {"prop": LIFT, "task": "story.ep1.task.lift", "hint": "c_e1_liftHint", "on": on})


## She waves (each {interact}) while Fran flies off west over the trees; done when Fran is gone (about 9 s).
func wave_task(ok: Callable) -> void:
	var C = _C()
	var p = _P()
	var from: Vector3 = _fly.from
	var dir := Vector3(-1, 0, -0.35).normalized()
	var waved := {"n": 0}
	var fire := func():
		waved.n += 1
		if _P():
			_P().play_action("wave")
	var h = B.hot(func(): return _P().pos if _P() else null, "story.prompt.c_e1_wave", fire, 3.0)
	B.task_card("story.ep1.task.wave")
	var cam = G.sys("camera")
	var t := 0.0
	var answered := false
	var called := false
	while t < 9.5 and is_inside_tree():
		t += get_process_delta_time()
		if not ok.call():
			break
		var k := t / 9.5
		var pos := from + dir * (k * k * 120.0) + Vector3(0, k * 18.0, 0)
		C.air_pose("fran", pos, atan2(dir.x, dir.z), true)
		PR.set_cloud(pos + Vector3(0, 1.4, 0), true)
		if cam and cam.has_method("cinematic") and p and t < 9.0:
			cam.cinematic(p.pos + Vector3(0, 1.9, 0) - dir * 2.4, pos, 0.4)
		if waved.n > 0 and not answered:
			answered = true
			C.gesture("fran", "wave")
		if t > 1.2 and not called:
			called = true
			B.say("c_e1_waveFran", {"cam": false})
		await get_tree().process_frame
	if h and h.has_method("remove"):
		h.remove()
	B._hot.erase(h)
	if cam and cam.has_method("release"):
		cam.release()
	PR.cloud.visible = false
	B.coach({})


# ---- ep1-08: the newspaper, the mirror, the purse, the spare hat ---------------------------------------------------------------

func _build_home() -> void:
	paper = Node3D.new()
	_box(paper, Vector3(0.46, 0.32, 0.01), "paper", Vector3.ZERO)
	for i in 4:
		_box(paper, Vector3(0.18, 0.01, 0.012), "char", Vector3(-0.1, 0.1 - i * 0.05, 0.0))
	spare_hat = Node3D.new()
	_mi(spare_hat, _cone(0.15, 0.42), "hat", Vector3(0, 0.22, 0))
	_cyl(spare_hat, 0.33, 0.33, 0.012, "hat", Vector3(0, 0.01, 0), 16)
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


## Hold a small prop on a cast member (in front of the father's face, in the mother's hands).
func _attach(n: Node3D, who: String, at: Vector3, on: bool) -> void:
	var C = _C()
	var npc = C.get_npc(who) if C else null
	var holder: Node3D = npc.holder if npc and npc.get("holder") is Node3D else null
	if not on or holder == null:
		if n.get_parent():
			n.get_parent().remove_child(n)
		return
	if n.get_parent() != holder:
		if n.get_parent():
			n.get_parent().remove_child(n)
		holder.add_child(n)
	n.position = at
	n.visible = true


func show_spare_hat(on: bool) -> void:
	if spare_hat:
		_attach(spare_hat, "mother", Vector3(0.0, 0.98, 0.32), on)


## Turn all the way round in front of the mirror (her own yaw summed while within 2 m of it).
func mirror_task(ok: Callable) -> bool:
	_turn.sum = 0.0
	_turn.last = _yaw()
	_turn.on = true
	B.task_card("story.ep1.task.mirror")
	while _turn.on:
		await get_tree().process_frame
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
	_ice_tick(dt)
	_bowl_tick()
	_rain_tick(dt)
	_leaves_tick(dt)
	_rake_tick(dt)
	_winter_tick(dt)
	_eave_tick(dt)
	_cap_tick(dt)
	_turn_tick()
	_cook_tick()
	_road_tick(dt)
	if (key.begins_with("c_e1_theory") or key in ["c_e1_kettle", "c_e1_stove", "c_e1_roadCool", "c_e1_roadWater"]) \
			and not _theory_shown:
		var v = S.vars()
		if v is Dictionary and int(v.get("hits", 0)) > 0:
			_theory_shown = true
			theory_done(key)


func on_cast(p: Dictionary) -> void:
	if _built.is_empty():
		return
	if str(p.get("spell", "")) == "wind":
		var P = _P()
		_cast_state.fly = P != null and bool(P.on_broom)
		_cast_state.v = Vector2(P.vel.x, P.vel.z).length() if P else 0.0
		if _eave.on:
			_eave_check.call_deferred()
	_rain_cast(p)
	_rake_cast(p)
	_leaves_cast(p)


func on_applied(p: Dictionary) -> void:
	if _built.is_empty():
		return
	_leaves_applied(p)
