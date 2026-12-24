extends Node
## mages_beats — episode two as the web plays it (web src/story/mages-beats.js @079f11a, S.beats): the beats between the
## gate and the parting. Props (the two signs inside the gate, shop plaques on the roofs, roof hatches, the cheap inn's
## roof hatch and ladder, the field shed with its bottle, the night's glints, Saya's lantern, the old witch's coin; the
## web's moon billboard is the sky's own Moon here, systems/sky), the playable lessons (stop dead / kick off, let go of
## the broom and call it back, wind at the bottle), the roof sign tour with the neighbour flying out of a roof window,
## the moonlit search, asking round the market, the coin, the heal and ladder scenes, and the story clock (`hour` on
## any quest step: dusk, night, morning, afternoon, dawn).
## Nothing here owns quest state: progress goes into the step's vars (S.vars(), saved) and the quest engine advances on
## its checks (questdefs.gd mages.*). docs/systems/story.md "Episode two".
##
##   S.beats.reset(step_id, restore) · tick(dt) · targets(c) → [Vector3] | null · count(map) · await heal() · await ladder()
##   hour(name, fade) → bool (false: already that hour) · stop_ring() → Node3D | null · bottle() → Node3D | null
##   built · plaques [{id, pos}] · glints [{id, pos}] · lesson {phase, t, armed, airT, wasOn, told}
## Counters (all JSON numbers, like the web's): vars.signs{id: 1} · spots{id: 1} · stops · drops · rattled · asked{id: 1}.
## Dialogue hooks: coin (the old witch's fee), glow:who (a little light; saya also gets the spare hat), pose:who=clip.
## Numbers are the web's: data/gen/story.mages-beats.json (ROOF_SIGNS, SEARCH_SPOTS, RESIDENTS, STOP_RING, LETGO_MIN, HOURS).

signal _ladder_done

const TAU := PI * 2.0
const CITY := Vector3(-2160, 30, -520)          # web journey-map CITY (builds the props within 700 m)
const BUILD_R := 700.0
## the cheap inn: a hatch on the roof, a ladder inside down to the front room (web journey-rooms.js sayaInn)
const LADDER_X := -2121.0
const LADDER_Z := -507.5
const LADDER_FLOOR := 30.0
const LADDER_CEIL := 35.7
## the roof window over the gate street a neighbour flies out of during the sign tour
const FLYER_HATCH := Vector2(-2152.2, -496.2)
## web constants, used when data/gen is absent
const FALLBACK := {
	"ROOF_SIGNS": [{"id": "inn", "x": -2192.3, "z": -479.6, "side": 1}, {"id": "greens", "x": -2151.4, "z": -493, "side": -1},
		{"id": "butcher", "x": -2195.4, "z": -491.7, "side": 1}, {"id": "jewels", "x": -2127.3, "z": -493, "side": -1}],
	"SEARCH_SPOTS": [{"id": "ridge", "x": -2172.4, "y": 9.2, "z": -481.6}, {"id": "eaves", "x": -2177.9, "y": 7.6, "z": -486.0},
		{"id": "balcony", "x": -2174.0, "y": 4.3, "z": -477.2}, {"id": "alley", "x": -2181.0, "y": 0.05, "z": -489.0}],
	"RESIDENTS": ["resident1", "resident2", "resident3"],
	"STOP_RING": [15, 4.2, -17],
	"LETGO_MIN": 6.5,
	"HOURS": {"morning": {"at": 0.5, "lo": 0.25, "hi": 1.05}, "afternoon": {"at": 2.25, "lo": 1.85, "hi": 2.6},
		"dusk": {"at": 2.9, "lo": 2.72, "hi": 3.12}, "night": {"at": 4.2, "lo": 3.65, "hi": 5.75},
		"dawn": {"at": 6.1, "lo": 5.95, "hi": 6.35}},
}

## The story's dusk on this sky (sky.gd: the sun at (cos a, .5 sin a, .42)). The web's dusk (at 2.9, band 2.72-3.12)
## stands the sun 6.5 degrees up at 17.1 h: the land in afternoon light, the sky day-blue (web 2.1 draws no dusk veil
## either). Here dusk starts as the sun sinks onto the hills (17.65 h, 2.4 degrees up: warm low light, pink clouds,
## night .28; sunset at 18 h) and the band that already counts as dusk runs from 4 degrees up into the blue hour after
## sunset (17.4 h - 18.5 h). The step keeps the web's .22 (50 s of play) between `at` and `hi`.
const DUSK := {"at": 3.05, "lo": 2.98, "hi": 3.27}

var S   # the story system
var built := false
var plaques: Array = []    # [{id, x, z, side, pos, node}]
var glints: Array = []     # [{id, x, y, z, pos, node, mat}]
var hatches: Array = []    # [{node, hinge, open, want}]
var lesson := {"phase": "idle", "t": 0.0, "armed": false, "dropY": 0.0, "airT": 0.0, "wasOn": false, "told": {}}
var key = null             # the step the beats were last reset for (null before the first reset, as the web)
var clock := 0.0
var wobble := 0.0
var flyer_t := -1.0
var near_spot = null
var ladder_scene = null    # {t, phase, v, y, end} while the ladder cutscene runs

var roof_signs: Array = []
var search_spots: Array = []
var residents: Array = []
var stop_off := Vector3(15, 4.2, -17)
var letgo_min := 6.5
var hours: Dictionary = {}
var _hour_seq := 0         # bumped by every hour() call; a fade lands its hour only if no newer call came

var _root: Node3D
var _ring: Node3D
var _shed: Node3D
var _bottle: Node3D
var _lantern: MeshInstance3D
var _coin: MeshInstance3D
var _flyer_hatch = null
var _ladder_top := {"x": LADDER_X, "z": LADDER_Z + 0.32, "top": LADDER_CEIL - 1.2, "floor": LADDER_FLOOR}
var _wired := false
var _meshes: Dictionary = {}     # box size key -> BoxMesh (shared)
var _mats: Dictionary = {}
var _paint: Array = []           # [{vp, mat}] pictogram viewports waiting to be baked into textures
var _glint_tex: Texture2D


## A canvas the pictograms are drawn on (the web draws them on a 2D canvas): fn(ci) runs in _draw.
class Painter:
	extends Node2D
	var fn: Callable

	func _draw() -> void:
		fn.call(self)


func _init(story) -> void:
	S = story
	name = "mages_beats"
	var d = G.data("story.mages-beats", {})
	if not (d is Dictionary) or d.is_empty():
		d = FALLBACK
	roof_signs = d.get("ROOF_SIGNS", FALLBACK.ROOF_SIGNS)
	search_spots = d.get("SEARCH_SPOTS", FALLBACK.SEARCH_SPOTS)
	residents = d.get("RESIDENTS", FALLBACK.RESIDENTS)
	var o: Array = d.get("STOP_RING", FALLBACK.STOP_RING)
	stop_off = Vector3(float(o[0]), float(o[1]), float(o[2]))
	letgo_min = float(d.get("LETGO_MIN", FALLBACK.LETGO_MIN))
	hours = (d.get("HOURS", FALLBACK.HOURS) as Dictionary).duplicate()
	hours["dusk"] = DUSK


func _ready() -> void:
	_wire()


## The hotspots, dialogue hooks and the spell listener (once the interact system and the dialogue exist).
func _wire() -> void:
	if _wired:
		return
	var I = G.sys("interact")
	if I == null or S.dialogue == null:
		return
	_wired = true
	# the search spots: the nearest glint not yet looked at (also from the broom)
	I.add({"get_pos": _spot_pos, "radius": 2.8, "priority": 9, "broom": true, "enabled": _spot_enabled,
		"prompt": func(): return G.t("story.prompt.search"), "on_interact": _spot_interact})
	# the residents at the market
	for id in residents:
		var rid := str(id)
		I.add({"get_pos": _resident_pos.bind(rid), "radius": 3.0, "priority": 9, "enabled": _ask_enabled.bind(rid),
			"prompt": _ask_prompt.bind(rid), "on_interact": _ask.bind(rid)})
	S.dialogue.hook("coin", _hook_coin)
	S.dialogue.hook("glow", _hook_glow)
	S.dialogue.hook("pose", _hook_pose)
	G.on("spell:cast", _on_spell)


# ---- small helpers -------------------------------------------------------------------------------------------------------

func _P():
	return G.sys("player")


func _C():
	return G.sys("cast")


func _vars() -> Dictionary:
	var v = S.vars()
	return v if v is Dictionary else {}


func count(m) -> int:
	return m.size() if m is Dictionary else 0


func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _burst(p: Vector3, c: Color, k := 0.7) -> void:
	if S.scenes:
		S.scenes.burst(p, c, k)


func _sfx(id: String, opts := {}) -> void:
	var A = G.sys("audio")
	if A and A.has_method("sfx") and (not A.has_method("has") or A.has(id)):
		A.sfx(id, opts)


func _toast(text: String, opts := {}) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(text, opts)


## Run fn after `sec` game seconds unless the journey restarted meanwhile (web setTimeout).
func _after(sec: float, fn: Callable) -> void:
	var ses: int = S.session
	await get_tree().create_timer(sec, false).timeout
	if ses == S.session:
		fn.call()


## A counter map entry (signs, spots, asked): once per id, saved at once.
func _mark(map_name: String, id: String) -> bool:
	var v = S.vars()
	if not (v is Dictionary):
		return false
	if not (v.get(map_name) is Dictionary):
		v[map_name] = {}
	if v[map_name].has(id):
		return false
	v[map_name][id] = 1.0
	_refresh()
	S.save()
	return true


func _bump(counter: String) -> void:
	var v = S.vars()
	if not (v is Dictionary):
		return
	v[counter] = float(v.get(counter, 0.0)) + 1.0
	_refresh()
	S.save()


func _refresh() -> void:
	var Q = G.sys("quests")
	if Q:
		Q.refresh()


# ---- props ------------------------------------------------------------------------------------------------------------------

func _mat(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m: Material
	match id:
		"wood": m = Look.toon(Color("6e5138"), {"surface": "wood"})
		"dark": m = Look.toon(Color("4a3828"), {"surface": "wood"})
		"iron": m = Look.toon(Color("3f3b38"), {"surface": "metal"})
		"tile": m = Look.toon(Color("9c5a4a"), {"surface": "tile"})
		"stone": m = Look.toon(Color("a59c90"), {"surface": "stone"})
		"plaster": m = Look.toon(Color("e8d6b4"), {"surface": "plaster"})
		"gold": m = Look.toon(Color("e2b54a"), {"surface": "metal"})
		"glass":
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(Color("6fae9a"), 0.82)
			g.roughness = 0.15
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m = g
		"ring":
			# the stop ring glows coral like the course's rings (web glow(0xf2a48a, 1.4))
			var r := StandardMaterial3D.new()
			r.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			r.albedo_color = Color("f2a48a") * 1.4
			m = r
	_mats[id] = m
	return m


func _box(sz: Vector3, mat_id: String, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var k := "%.3f_%.3f_%.3f" % [sz.x, sz.y, sz.z]
	if not _meshes.has(k):
		var bm := BoxMesh.new()
		bm.size = sz
		_meshes[k] = bm
	var o := MeshInstance3D.new()
	o.mesh = _meshes[k]
	o.material_override = _mat(mat_id)
	o.position = at
	parent.add_child(o)
	return o


## The same as a solid: what somebody can walk up to (no wall to climb).
func _solid(sz: Vector3, at: Vector3, parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.set_meta("climb", false)
	var form := BoxShape3D.new()
	form.size = sz
	var cs := CollisionShape3D.new()
	cs.shape = form
	body.add_child(cs)
	body.position = at
	parent.add_child(body)


func _billboard(tex: Texture2D, size: float, tint := Color.WHITE) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = tint
	m.disable_fog = true
	m.disable_receive_shadows = true
	var o := MeshInstance3D.new()
	o.mesh = q
	o.material_override = m
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o


## A post with a board on it (sign or plaque): two legs, a frame, the drawn face toward +z.
func _post(at: Vector3, yaw: float, face: Callable, w := 1.25, h := 1.25, height := 2.3) -> Node3D:
	var g := Node3D.new()
	_root.add_child(g)
	g.position = at
	g.rotation.y = yaw
	for s in [-1.0, 1.0]:
		_box(Vector3(0.09, height, 0.09), "dark", Vector3(s * (w / 2.0 - 0.08), height / 2.0, -0.05), g)
	_box(Vector3(w + 0.1, h + 0.1, 0.06), "wood", Vector3(0, height - h / 2.0, -0.03), g)
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var board := MeshInstance3D.new()
	board.mesh = q
	var mat := Look.toon(Color.WHITE, {"surface": "paint"})
	board.material_override = mat
	board.position = Vector3(0, height - h / 2.0, 0.005)
	g.add_child(board)
	_painted(mat, face)
	return g


## A roof hatch: a frame, a dark hole and a tiled lid on a hinge (open 0..1 swings it up).
func _hatch(at: Vector3, yaw: float, open := false) -> Dictionary:
	var g := Node3D.new()
	_root.add_child(g)
	g.position = at
	g.rotation.y = yaw
	_box(Vector3(1.0, 0.36, 1.1), "wood", Vector3(0, 0.18, 0), g)
	_box(Vector3(0.84, 0.05, 0.94), "dark", Vector3(0, 0.37, 0), g)
	var hinge := Node3D.new()
	hinge.position = Vector3(0, 0.38, -0.5)
	g.add_child(hinge)
	_box(Vector3(0.94, 0.07, 1.04), "tile", Vector3(0, 0.02, 0.5), hinge)
	hinge.rotation.x = -1.2 if open else 0.0
	var h := {"node": g, "hinge": hinge, "open": 1.0 if open else 0.0, "want": 1.0 if open else 0.0}
	hatches.append(h)
	return h


## Build the city dressing once (web build(), when she comes within 700 m of the city).
func build() -> void:
	if built:
		return
	built = true
	_root = Node3D.new()
	_root.name = "mages_beats"
	if G.world_root:
		G.world_root.add_child(_root)
	else:
		add_child(_root)
	var roof_top := func(x: float, z: float) -> float: return S.ground(x, z, CITY.y + 90.0)
	var pads := _roof_pads()
	# the two signs side by side inside the gate: fly freely / mind the roofs
	var a: Vector3 = S.anchor("signs")
	for row: Array in [[-0.8, "circle"], [0.8, "triangle"]]:
		_solid(Vector3(1.35, 2.3, 0.12), Vector3(0, 1.15, -0.03), _post(Vector3(a.x + row[0], a.y, a.z), 0.15, _paint_sign.bind(row[1])))
	# shop plaques on the roofs, each beside a roof window (the roof pads the city's flyers perch on)
	for s in roof_signs:
		var x := float(s.x)
		var z := float(s.z)
		var side := float(s.side)
		var y: float = roof_top.call(x, z)
		for pad in pads:
			if Vector2(pad.x - x, pad.y - z).length() < 1.0:
				y = pad.z
				break
		var px := x + side * 1.9
		var node := _post(Vector3(px, y, z), side * PI / 2.0, _paint_plaque.bind(str(s.id)), 1.5, 1.5, 2.6)
		plaques.append({"id": str(s.id), "x": x, "z": z, "side": side, "pos": Vector3(px, y + 1.9, z), "node": node})
		_hatch(Vector3(x - side * 1.4, y, z + 1.6), side * PI / 2.0)
	# one roof window over the gate street opens as she passes and a neighbour flies out of it (_roofs sets it on its roof:
	# the city is built from afar, when the houses are not solid yet)
	_flyer_hatch = _hatch(Vector3(FLYER_HATCH.x, CITY.y, FLYER_HATCH.y), PI)
	_flyer_hatch.firm = false
	# the cheap inn: a hatch on its roof, a ladder inside down to the front room, a trapdoor board at the ceiling
	var r: Vector3 = S.anchor("innRoof")
	_hatch(Vector3(r.x, r.y - 0.25, r.z), -PI / 2.0)
	var ladder := Node3D.new()
	_root.add_child(ladder)
	ladder.position = Vector3(LADDER_X, LADDER_FLOOR, LADDER_Z)
	ladder.rotation.x = -0.12
	var tall := LADDER_CEIL - LADDER_FLOOR
	for s in [-1.0, 1.0]:
		_box(Vector3(0.07, tall + 0.4, 0.07), "wood", Vector3(s * 0.24, tall / 2.0, 0), ladder)
	var ry := 0.35
	while ry < tall:
		_box(Vector3(0.48, 0.05, 0.05), "dark", Vector3(0, ry, 0), ladder)
		ry += 0.36
	_box(Vector3(1.1, 0.1, 1.1), "dark", Vector3(LADDER_X, LADDER_CEIL, LADDER_Z - 0.6), _root)
	_build_shed()
	# the stop ring of the second lesson (a hoop like the course's, coral), standing upright
	_ring = Node3D.new()
	_root.add_child(_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = 3.2 - 0.08
	torus.outer_radius = 3.2 + 0.08
	torus.rings = 44
	torus.ring_segments = 7
	var tm := MeshInstance3D.new()
	tm.mesh = torus
	tm.material_override = _mat("ring")
	tm.rotation.x = PI / 2.0
	tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.add_child(tm)
	_ring.visible = false
	# the night's glints and Saya's lantern
	_glint_tex = _glint_texture()
	for s in search_spots:
		var sp := _billboard(_glint_tex, 0.9)
		_root.add_child(sp)
		var p := Vector3(float(s.x), CITY.y + float(s.y) + 0.35, float(s.z))
		sp.position = p
		sp.visible = false
		glints.append({"id": str(s.id), "x": float(s.x), "y": float(s.y), "z": float(s.z), "pos": p, "node": sp,
			"mat": sp.material_override})
	_lantern = _billboard(_glint_tex, 1.6, Color("ffd9a0"))
	# seen across the roofs; near the lens (her lines) it would be a wall of light before her face
	var lm := _lantern.material_override as BaseMaterial3D
	lm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	lm.distance_fade_min_distance = 3.0
	lm.distance_fade_max_distance = 9.0
	_root.add_child(_lantern)
	_lantern.visible = false
	# the old witch's fee
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05
	cy.bottom_radius = 0.05
	cy.height = 0.012
	cy.radial_segments = 16
	_coin = MeshInstance3D.new()
	_coin.mesh = cy
	_coin.material_override = _mat("gold")
	_coin.visible = false
	_root.add_child(_coin)
	_show(str(key) if key is String else "")
	_bake_paint()


## The roof pads the city's flyers perch on (data/life_city.json plan perches of kind roof): Vector3(x, z, y).
static func _roof_pads() -> Array:
	var out: Array = []
	var lc = G.data("life_city", {})
	var plan = lc.get("plan") if lc is Dictionary else null
	if not (plan is Dictionary):
		return out
	for q in plan.get("perches", []):
		if q is Dictionary and str(q.get("kind", "")) == "roof":
			out.append(Vector3(float(q.x), float(q.z), float(q.y)))
	return out


## The field shed with the bottle on its ridge (the wind lesson): a half-timbered tool shed on a stone footing, plaster
## walls, corner posts, a plank door and a shuttered window, filled gables under a tiled roof, logs against the side.
func _build_shed() -> void:
	var b: Vector3 = S.anchor("bottle")
	var w = G.sys("world")
	var gy: float = w.height_at(b.x, b.z) if w and w.has_method("height_at") else b.y
	_shed = Node3D.new()
	_root.add_child(_shed)
	_shed.position = Vector3(b.x, gy, b.z)
	_shed.rotation.y = 0.35
	_box(Vector3(3.4, 0.3, 2.6), "stone", Vector3(0, 0.15, 0), _shed)
	_box(Vector3(3.2, 1.95, 2.4), "plaster", Vector3(0, 1.27, 0), _shed)
	for x in [-1.56, 1.56]:
		for z in [-1.16, 1.16]:
			_box(Vector3(0.16, 1.95, 0.16), "dark", Vector3(x, 1.27, z), _shed)
	for z in [-1.2, 1.2]:
		_box(Vector3(3.3, 0.14, 0.1), "dark", Vector3(0, 2.2, z), _shed)
	_box(Vector3(0.95, 1.65, 0.08), "wood", Vector3(0.7, 1.12, 1.22), _shed)
	for y in [0.6, 1.6]:
		_box(Vector3(0.98, 0.07, 0.1), "dark", Vector3(0.7, y, 1.25), _shed)
	_box(Vector3(0.62, 0.5, 0.06), "iron", Vector3(-0.75, 1.45, 1.22), _shed)
	for x in [-1.15, -0.35]:
		_box(Vector3(0.3, 0.56, 0.06), "wood", Vector3(x, 1.45, 1.25), _shed)
	# the gables: a prism filling the roof space under the two tiled planes
	var pm := PrismMesh.new()
	pm.size = Vector3(2.4, 0.86, 3.2)
	var gable := MeshInstance3D.new()
	gable.mesh = pm
	gable.material_override = _mat("plaster")
	gable.position = Vector3(0, 2.22 + 0.43, 0)
	gable.rotation.y = PI / 2.0
	_shed.add_child(gable)
	for s in [-1.0, 1.0]:
		var plane := _box(Vector3(3.7, 0.1, 1.66), "tile", Vector3(0, 2.66, s * 0.66), _shed)
		plane.rotation.x = s * 0.62
	_box(Vector3(3.8, 0.12, 0.16), "dark", Vector3(0, 3.1, 0), _shed)
	var log := CylinderMesh.new()
	log.top_radius = 0.13
	log.bottom_radius = 0.13
	log.height = 1.1
	log.radial_segments = 8
	for xy in [[-1.88, 0.13], [-2.14, 0.13], [-2.4, 0.13], [-2.01, 0.36], [-2.27, 0.36], [-2.14, 0.59]]:
		var m := MeshInstance3D.new()
		m.mesh = log
		m.material_override = _mat("wood")
		m.rotation.x = PI / 2.0
		m.position = Vector3(xy[0], xy[1], -0.3)
		_shed.add_child(m)
	_bottle = Node3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.09
	body.bottom_radius = 0.1
	body.height = 0.26
	body.radial_segments = 12
	var neck := CylinderMesh.new()
	neck.top_radius = 0.035
	neck.bottom_radius = 0.06
	neck.height = 0.12
	neck.radial_segments = 10
	for pair in [[body, 0.13], [neck, 0.32]]:
		var m := MeshInstance3D.new()
		m.mesh = pair[0]
		m.material_override = _mat("glass")
		m.position.y = pair[1]
		_bottle.add_child(m)
	_bottle.position = Vector3(0.4, 3.16, 0)
	_shed.add_child(_bottle)


# ---- pictograms (drawn, never written: the city's signs speak to anyone who can fly) ------------------------------------

## A drawn face: rendered once in a small viewport, then baked into a mipmapped texture (headless: a plain board).
func _painted(mat: ShaderMaterial, fn: Callable) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var p := Painter.new()
	p.fn = fn
	vp.add_child(p)
	add_child(vp)
	mat.set_shader_parameter("albedo_tex", vp.get_texture())
	_paint.append({"vp": vp, "mat": mat})


func _bake_paint() -> void:
	if _paint.is_empty():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for row in _paint:
		var vp: SubViewport = row.vp
		var img := vp.get_texture().get_image()
		if img and not img.is_empty():
			img.generate_mipmaps()
			(row.mat as ShaderMaterial).set_shader_parameter("albedo_tex", ImageTexture.create_from_image(img))
		vp.queue_free()
	_paint.clear()


static func _stroke(ci: CanvasItem, pts: PackedVector2Array, c: Color, w: float) -> void:
	ci.draw_polyline(pts, c, w, true)
	for p in pts:
		ci.draw_circle(p, w * 0.5, c, true, -1.0, true)


static func _poly(ci: CanvasItem, pts: PackedVector2Array, c: Color) -> void:
	ci.draw_colored_polygon(pts, c)


static func _ellipse(ci: CanvasItem, ctr: Vector2, rx: float, ry: float, rot: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 48:
		var t := TAU * i / 48.0
		pts.append(ctr + Vector2(rx * cos(t), ry * sin(t)).rotated(rot))
	ci.draw_colored_polygon(pts, c)


static func _figure_on_broom(ci: CanvasItem, cx: float, cy: float, s: float, c: Color) -> void:
	var P := func(x: float, y: float) -> Vector2: return Vector2(cx + x * s, cy + y * s)
	var w := 9.0 * s
	_stroke(ci, PackedVector2Array([P.call(-60, 30), P.call(64, 12)]), c, w)                         # broom handle
	_poly(ci, PackedVector2Array([P.call(-60, 30), P.call(-84, 20), P.call(-80, 44)]), c)             # bristles
	ci.draw_circle(P.call(4, -34), 12.0 * s, c, true, -1.0, true)                                       # head
	_poly(ci, PackedVector2Array([P.call(-14, -46), P.call(20, -48), P.call(2, -84)]), c)              # hat
	_stroke(ci, PackedVector2Array([P.call(2, -22), P.call(-6, 20), P.call(22, 44)]), c, w)           # body, leg
	_stroke(ci, PackedVector2Array([P.call(0, -10), P.call(26, 12)]), c, w)                           # arm on the handle


static func _walker(ci: CanvasItem, cx: float, cy: float, s: float, c: Color) -> void:
	var P := func(x: float, y: float) -> Vector2: return Vector2(cx + x * s, cy + y * s)
	var w := 9.0 * s
	ci.draw_circle(P.call(0, -46), 12.0 * s, c, true, -1.0, true)
	ci.draw_rect(Rect2(P.call(-14, -66), Vector2(28, 8) * s), c)                                     # cap
	_stroke(ci, PackedVector2Array([P.call(0, -32), P.call(0, 8)]), c, w)
	_stroke(ci, PackedVector2Array([P.call(-18, 46), P.call(0, 8), P.call(20, 44)]), c, w)
	_stroke(ci, PackedVector2Array([P.call(-20, -2), P.call(0, -22), P.call(22, -6)]), c, w)
	_stroke(ci, PackedVector2Array([P.call(30, -70), P.call(30, 44)]), c, 5.0 * s)                   # spear


## The two gate signs: a blue circle round a witch on a broom (fly freely), a red triangle round a walker (mind the roofs).
func _paint_sign(ci: CanvasItem, kind: String) -> void:
	ci.draw_rect(Rect2(0, 0, 256, 256), Color("f3ead6"))
	ci.draw_rect(Rect2(6, 6, 244, 244), Color("3c2f26"), false, 6.0)
	var ink := Color("2b2a33")
	if kind == "circle":
		ci.draw_arc(Vector2(128, 132), 98, 0, TAU, 72, Color("2f5aa0"), 18.0, true)
		_figure_on_broom(ci, 132, 146, 0.95, ink)
	else:
		var tri := PackedVector2Array([Vector2(128, 30), Vector2(232, 222), Vector2(24, 222)])
		for o in Geometry2D.offset_polygon(tri, 8.0, Geometry2D.JOIN_MITER):
			ci.draw_colored_polygon(o, Color("b63a2e"))
		for o in Geometry2D.offset_polygon(tri, -8.0, Geometry2D.JOIN_MITER):
			ci.draw_colored_polygon(o, Color("f3ead6"))
		_walker(ci, 124, 166, 0.82, ink)


## The shop plaques: a bed under a crescent (inn), a cabbage and two carrots (greens), a ham on the bone (butcher), a cut
## gem (jewels).
func _paint_plaque(ci: CanvasItem, id: String) -> void:
	var bg := Color("e9d9b4")
	ci.draw_rect(Rect2(0, 0, 256, 256), bg)
	ci.draw_rect(Rect2(10, 10, 236, 236), Color("5a3e25"), false, 10.0)
	match id:
		"inn":
			var wd := Color("6a4a30")
			ci.draw_rect(Rect2(44, 150, 168, 22), wd)
			ci.draw_rect(Rect2(44, 108, 18, 92), wd)
			ci.draw_rect(Rect2(194, 132, 18, 68), wd)
			ci.draw_rect(Rect2(64, 124, 128, 28), Color("d6e2ef"))
			ci.draw_rect(Rect2(66, 112, 40, 18), Color("f7f3ea"))
			ci.draw_circle(Vector2(150, 64), 30, Color("d9a23d"), true, -1.0, true)
			ci.draw_circle(Vector2(164, 54), 28, bg, true, -1.0, true)
		"greens":
			for xr in [[78.0, -0.5], [176.0, 0.45]]:
				var o := Vector2(xr[0], 150)
				var rot: float = xr[1]
				var tr := func(x: float, y: float) -> Vector2: return o + Vector2(x, y).rotated(rot)
				_poly(ci, PackedVector2Array([tr.call(-14, -40), tr.call(14, -40), tr.call(0, 52)]), Color("e07a2a"))
				for leaf in [[-10.0, -64.0, 24.0], [4.0, -62.0, 22.0]]:
					_poly(ci, PackedVector2Array([tr.call(leaf[0], leaf[1]), tr.call(leaf[0] + 6, leaf[1]),
						tr.call(leaf[0] + 6, leaf[1] + leaf[2]), tr.call(leaf[0], leaf[1] + leaf[2])]), Color("4f8a3a"))
			ci.draw_circle(Vector2(128, 132), 52, Color("7fb24f"), true, -1.0, true)
			for a in [-0.9, 0.0, 0.9]:
				var p0 := Vector2(128, 182)
				var p1 := Vector2(128 + 60 * sin(a), 130)
				var p2 := Vector2(128 + 30 * sin(a), 86)
				var pts := PackedVector2Array()
				for i in 13:
					var t := i / 12.0
					pts.append(p0 * (1 - t) * (1 - t) + p1 * 2 * (1 - t) * t + p2 * t * t)
				_stroke(ci, pts, Color("4f7f34"), 6.0)
		"butcher":
			_ellipse(ci, Vector2(112, 136), 66, 52, -0.5, Color("b5473a"))
			_ellipse(ci, Vector2(100, 146), 34, 24, -0.5, Color("e8b9a2"))
			var bone := Color("f4ecdc")
			ci.draw_rect(Rect2(150, 84, 52, 18), bone)
			ci.draw_circle(Vector2(206, 84), 12, bone, true, -1.0, true)
			ci.draw_circle(Vector2(206, 104), 12, bone, true, -1.0, true)
		_:
			_poly(ci, PackedVector2Array([Vector2(80, 92), Vector2(176, 92), Vector2(206, 124), Vector2(128, 214), Vector2(50, 124)]), Color("5bb3c9"))
			var facet := Color("2d6a7c")
			_stroke(ci, PackedVector2Array([Vector2(50, 124), Vector2(206, 124)]), facet, 5.0)
			_stroke(ci, PackedVector2Array([Vector2(80, 92), Vector2(104, 124), Vector2(128, 214), Vector2(152, 124), Vector2(176, 92)]), facet, 5.0)
			ci.draw_circle(Vector2(98, 108), 6, Color.WHITE, true, -1.0, true)


## A soft warm point of light (web glintFace: radial gradient).
static func _glint_texture() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color8(255, 250, 220, 255), Color8(255, 230, 160, 153), Color8(255, 220, 150, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


# ---- story clock ------------------------------------------------------------------------------------------------------------

func _angle_now() -> float:
	var sv = G.sys("save")
	if sv == null:
		return 0.85
	return 0.85 + (float(sv.state.get("playTime", 0.0)) + float(sv.flags().get("journey_sun_offset", 0.0))) * TAU / 1440.0


## Set the sky to a story hour unless it already is that hour (web hour()). fade: a short black cut over the change.
## The newest request wins: a fade still running from an older call does not land its hour after this one.
func hour(hour_name: String, fade := false) -> bool:
	_hour_seq += 1
	var h = hours.get(hour_name)
	var sv = G.sys("save")
	if not (h is Dictionary) or sv == null:
		return false
	var a := fposmod(_angle_now(), TAU)
	if a >= float(h.lo) and a <= float(h.hi):
		return false
	var ui = G.sys("ui")
	if not fade or ui == null or not ui.has_method("fade"):
		_apply_hour(h)
		return true
	_fade_hour(h)
	return true


## What still passes for the hour a scene speaks of (rad, first .. last; dawn and morning reach over the end of the circle).
const FITS := {"dawn": [5.3, 0.9], "morning": [5.95, 3.12], "afternoon": [0.0, 3.3], "dusk": [2.85, 4.6], "night": [3.12, 6.05]}

## A scene begins (awaitable). Its step set the hour long ago; if she has slept by a fire or been about since, moonlight would be
## spoken of in the sun: then the sky goes back to the story's hour under a short black cut, as after a load.
func relight() -> void:
	var step = S.current()
	var w: Array = FITS.get(str(step.get("hour", "")), []) if step is Dictionary else []
	if w.is_empty():
		return
	var a := fposmod(_angle_now(), TAU)
	var fits: bool = a >= w[0] and a <= w[1] if w[0] < w[1] else a >= w[0] or a <= w[1]
	if not fits and hour(str(step.hour), true):
		await get_tree().create_timer(0.8, false).timeout


func _fade_hour(h: Dictionary) -> void:
	var ui = G.sys("ui")
	var ses: int = S.session
	var seq := _hour_seq
	ui.fade(1.0, 0.45, Color.BLACK)
	await get_tree().create_timer(0.47, false).timeout
	# Quitting immediately after the last hoop can replace the stage during either timer.
	if not is_inside_tree() or not is_instance_valid(ui) or ui != G.sys("ui"):
		return
	if ses == S.session and seq == _hour_seq:
		_apply_hour(h)
	await get_tree().create_timer(0.26, false).timeout
	if is_inside_tree() and is_instance_valid(ui) and ui == G.sys("ui"):
		ui.fade(0.0, 0.9, Color.BLACK)


func _apply_hour(h: Dictionary) -> void:
	var sv = G.sys("save")
	var now := 0.85 + float(sv.state.get("playTime", 0.0)) * TAU / 1440.0
	var want := fposmod(float(h.at) - now, TAU)
	var off := want * 1440.0 / TAU
	sv.flags()["journey_sun_offset"] = off
	# web G.journeyWeather.snapSky(): the sun and the light jump there now (the weather keeps following the offset)
	var sky = G.sys("sky")
	if sky:
		sky.clock_offset = off
		if sky.has_method("set_time"):
			sky.set_time(float(sky.time))


# ---- step bookkeeping -----------------------------------------------------------------------------------------------------

func reset(id: String, restore := false) -> void:
	var prev = key
	key = id
	clock = 0.0
	var P = _P()
	lesson.phase = "idle"
	lesson.t = 0.0
	lesson.armed = false
	lesson.airT = 0.0
	lesson.wasOn = P != null and P.on_broom
	lesson.told = {}
	var step = S.current()
	if step is Dictionary and str(step.get("hour", "")) != "" and (restore or prev != null):
		hour(str(step.hour), not restore and prev != null and G.mode == "play")
	_show(id)


## What shows at a step: the glints not yet looked at and the lantern at night's search, the stop ring at its lesson.
func _show(id: String) -> void:
	if not built:
		return
	var v := _vars()
	var found = v.get("spots")
	for gl in glints:
		gl.node.visible = id == "search" and not (found is Dictionary and found.has(gl.id))
	_ring.visible = id == "stopStart"
	if _ring.visible:
		var p: Vector3 = S.anchor("practice")
		var x := p.x + stop_off.x
		var z := p.z + stop_off.z
		var w = G.sys("world")
		var gy: float = w.height_at(x, z) if w and w.has_method("height_at") else p.y
		_ring.global_position = Vector3(x, gy + stop_off.y, z)
		_ring.rotation.y = 0.9
	_lantern.visible = id == "search"


# ---- targets of the steps with several places to go ------------------------------------------------------------------------

func targets(c):
	if not (c is Dictionary) or str(c.get("id", "")) != "mages" or not (c.get("step") is Dictionary):
		return null
	var id := str(c.step.get("id", ""))
	var v: Dictionary = c.get("vars") if c.get("vars") is Dictionary else {}
	var left: Array = []
	if id == "roofs" and built:
		for p in plaques:
			if not (v.get("signs") is Dictionary and v.signs.has(p.id)):
				left.append(p.pos)
	elif id == "search" and built:
		for g in glints:
			if not (v.get("spots") is Dictionary and v.spots.has(g.id)):
				left.append(g.pos)
	elif id == "residents":
		var C = _C()
		for r in residents:
			var rid := str(r)
			if v.get("asked") is Dictionary and v.asked.has(rid):
				continue
			var n = C.get_npc(rid) if C else null
			left.append(n.pos if n and n.anchor != null else S.anchor(rid))
	elif id == "stopStart" and _ring and _ring.visible:
		left.append(_ring.global_position)
	return left if not left.is_empty() else null


# ---- interactables: the search spots and the residents -----------------------------------------------------------------------

func _spot_pos(_o):
	near_spot = null
	if key != "search" or not built:
		return null
	var P = _P()
	if P == null:
		return null
	var v := _vars()
	var found = v.get("spots")
	var best := 1e9
	for gl in glints:
		if found is Dictionary and found.has(gl.id):
			continue
		var d: float = (gl.pos as Vector3).distance_squared_to(P.pos)
		if d < best:
			best = d
			near_spot = gl
	return near_spot.pos - Vector3(0, 0.35, 0) if near_spot != null else null


func _spot_enabled() -> bool:
	return key == "search" and not S.busy and not S.dialogue.active and near_spot != null


func _spot_interact() -> void:
	var spot = near_spot
	if spot == null or S.busy:
		return
	S.busy = true
	var ses: int = S.session
	await relight()
	if ses != S.session:
		return
	var P = _P()
	if P:
		P.play_action("interact", {"face": spot.pos})
	await S.dialogue.play("spot_" + str(spot.id), {"npc": "saya"})
	if ses == S.session and key == "search":
		spot.node.visible = false
		_mark("spots", str(spot.id))
	if ses == S.session:
		S.busy = false


func _resident_pos(_o, id: String):
	var C = _C()
	return C.pos_of(id) if C else null


func _ask_enabled(id: String) -> bool:
	var C = _C()
	var asked = _vars().get("asked")
	return key == "residents" and not S.busy and not S.dialogue.active and C != null and C.is_present(id) \
		and not (asked is Dictionary and asked.has(id))


func _ask_prompt(id: String) -> String:
	return G.t("story.prompt.ask", {"name": G.t("story.name." + id)})


func _ask(id: String) -> void:
	if S.busy:
		return
	S.busy = true
	var ses: int = S.session
	await relight()
	if ses != S.session:
		return
	await S.dialogue.play("ask_" + id, {"npc": id})
	if ses == S.session and key == "residents":
		_mark("asked", id)
	if ses == S.session:
		S.busy = false


# ---- dialogue hooks -------------------------------------------------------------------------------------------------------

## coin: she lays a gold coin in the old witch's palm.
func _hook_coin(_arg, _ctx) -> void:
	var C = _C()
	var w = C.get_npc("oldWitch") if C else null
	var P = _P()
	if P:
		P.play_action("offer", {"face": w.pos} if w else {})
	if _coin == null or w == null:
		return
	_coin.global_position = w.pos + Vector3(0, 1.05, 0)
	_coin.visible = true
	_after(2.6, func(): if _coin: _coin.visible = false)
	_sfx("coin")
	_toast(G.t("story.ui.coin"), {"icon": "item", "dur": 3.0})


## glow:who — a little light round her or someone (the hat scene); Saya gets the spare hat with hers.
func _hook_glow(who, _ctx) -> void:
	var w := str(who)
	var p = null
	var P = _P()
	var C = _C()
	if w == "elaina":
		p = P.pos if P else null
	else:
		var n = C.get_npc(w) if C else null
		p = n.pos if n else null
	if p is Vector3:
		_burst(Vector3(p.x, p.y + 1.1, p.z), Color("b4e6ec"), 0.65)
	if w == "saya" and C:
		C.saya_hat()


## pose:who=clip — a full-body loop for the rest of the scene ("pose:saya=" back to the step's).
func _hook_pose(arg, _ctx) -> void:
	var parts := str(arg).split("=")
	var C = _C()
	if C:
		C.set_pose(parts[0], parts[1] if parts.size() > 1 and parts[1] != "" else null)


# ---- scenes ---------------------------------------------------------------------------------------------------------------------

## Heal Saya (time turned back on her scrapes and her torn cape).
func heal() -> void:
	var C = _C()
	var n = C.get_npc("saya") if C else null
	var P = _P()
	if P:
		P.play_action("cast_raise", {"face": n.pos} if n else {})
	await get_tree().create_timer(0.3, false).timeout
	if n:
		_burst(n.pos + Vector3(0, 1.0, 0), Color("b4e6ec"), 0.7)
		_burst(n.pos + Vector3(0, 0.4, 0), Color("d6f2ff"), 0.5)
	_sfx("heal")


## In through the cheap inn's roof window: down the ladder, bored halfway, a jump, a thud at the counter.
func ladder() -> void:
	var P = _P()
	if P == null:
		return
	if not built:
		build()
	for h in hatches:
		if _flat_d(h.node.position, P.pos) < 4.0:
			h.want = 1.0
	G.mode = "cutscene"
	P.set_control(false)
	ladder_scene = {"t": 0.0, "phase": 0, "v": 0.0, "y": 0.0, "end": 0.0}
	await _ladder_done


func _ladder_tick(dt: float) -> void:
	var L: Dictionary = ladder_scene
	var P = _P()
	if P == null:
		return
	var lt := _ladder_top
	L.t += dt
	var ui = G.sys("ui")
	var cam = G.sys("camera")
	if L.phase == 0 and L.t > 0.5:
		L.phase = 1
		if ui:
			ui.fade(1.0, 0.4, Color.BLACK)
	if L.phase == 1 and L.t > 1.0:
		L.phase = 2
		if P.on_broom:
			P.dismount_broom()
		P.teleport(Vector3(lt.x, lt.top, lt.z), false)
		P.yaw = PI
		# her hands on the rungs (the legs hang: the body keeps its air pose)
		P.play_action("climb_hold", {"layer": "upper", "face_aim": false})
		if cam:
			cam.cinematic(Vector3(lt.x + 3.2, lt.floor + 2.4, lt.z - 2.6), Vector3(lt.x, lt.floor + 2.6, lt.z), 0.01)
		if ui:
			ui.fade(0.0, 0.5, Color.BLACK)
	if L.phase == 2:
		# down a few rungs, slower and slower …
		var k := minf(1.0, (L.t - 1.0) / 2.2)
		var y: float = lt.top - 1.4 * (1.0 - (1.0 - k) * (1.0 - k))
		P.set_pos(Vector3(lt.x, y, lt.z))
		P.vel = Vector3.ZERO
		if L.t > 3.6:
			L.phase = 3
			L.v = 0.0
			L.y = y
			P.play_action("stop")
	if L.phase == 3:
		# … then she lets go
		L.v += 9.8 * dt
		L.y -= L.v * dt
		P.set_pos(Vector3(lt.x, maxf(lt.floor, L.y), lt.z))
		P.vel = Vector3.ZERO
		if L.y <= lt.floor:
			L.phase = 4
			L.end = L.t
			P.teleport(Vector3(lt.x, lt.floor, lt.z), true)
			P.play_action("land_hard")
			if S.scenes:
				S.scenes.shake(0.3, 0.3)
			_sfx("hit_heavy", {"pos": P.pos})
			_toast(G.t("story.ui.thud"), {"dur": 2.2})
	if L.phase == 4 and L.t > L.end + 1.3:
		ladder_scene = null
		if cam:
			cam.release()
		G.mode = "play"
		P.set_control(true)
		_ladder_done.emit()


# ---- the lessons -------------------------------------------------------------------------------------------------------------

func _told(id: String, text: String, dur := 2.6) -> void:
	if lesson.told.has(id):
		return
	lesson.told[id] = true
	_toast(text, {"dur": dur})


## Stop dead inside the coral ring at speed, then kick off again within 2.4 s (twice).
func _stop_start(dt: float) -> void:
	var P = _P()
	if not P.on_broom or _ring == null:
		lesson.phase = "idle"
		lesson.armed = false
		return
	var r: Vector3 = _ring.global_position
	var pp: Vector3 = P.pos
	var inside := _flat_d(pp, r) < 4.6 and absf(pp.y - r.y) < 4.2
	var sp: float = absf(P.broom.speed) if P.broom else absf(P.speed)
	if lesson.phase == "idle":
		if inside and sp > 9.5:
			lesson.armed = true
		if lesson.armed and inside and sp < 1.5:
			lesson.phase = "held"
			lesson.t = 0.0
			_told("stop%d" % int(_vars().get("stops", 0)), G.t("story.ui.stopped"))
		if lesson.armed and not inside and sp > 3.0:
			lesson.armed = false
	elif lesson.phase == "held":
		lesson.t += dt
		if sp > 10.0:
			_burst(pp + Vector3(0, 0.6, 0), Color("f2c3a8"), 0.6)
			_sfx("ui_chime")
			lesson.phase = "idle"
			lesson.armed = false
			_bump("stops")
			lesson.told = {}
		elif lesson.t > 2.4:
			_toast(G.t("story.ui.tooSlow"), {"dur": 2.6})
			lesson.phase = "idle"
			lesson.armed = false
			lesson.told = {}


## Let go of the broom high over the field (at least LETGO_MIN m) and call it back before the ground (twice).
func _let_go(dt: float) -> void:
	var P = _P()
	if not S.near(S.anchor("practice"), 70.0):
		return
	var pp: Vector3 = P.pos
	var ground: float = S.ground(pp.x, pp.z, pp.y + 0.2)
	if lesson.wasOn and not P.on_broom and not P.grounded and pp.y - ground > letgo_min:
		lesson.phase = "falling"
		lesson.airT = 0.0
		_told("fall", G.t("story.ui.falling"), 1.8)
	if lesson.phase == "falling":
		lesson.airT += dt
		if P.on_broom:
			if lesson.airT > 0.35:
				_burst(pp + Vector3(0, 0.6, 0), Color("bfe3f2"), 0.6)
				_sfx("ui_chime")
				_bump("drops")
			lesson.phase = "idle"
			lesson.told = {}
		elif P.grounded or P.state == "swim":
			_toast(S.fill(G.t("story.ui.landed")), {"dur": 2.8})
			lesson.phase = "idle"
			lesson.told = {}
	lesson.wasOn = P.on_broom


## spell:cast {caster, spell, pos, dir}: her wind along a line passing within 1.9 m of the bottle rattles it.
func _on_spell(p) -> void:
	if key != "bottle" or G.mode != "play" or not (p is Dictionary) or _bottle == null:
		return
	var who = p.get("caster")
	if not ((who is String and who == "player") or who == G.sys("player")) or str(p.get("spell", "")) != "wind":
		return
	var v = S.vars()
	if not (v is Dictionary) or v.get("rattled"):
		return
	var b := _bottle.global_position + Vector3(0, 0.18, 0)
	var dir: Vector3 = (p.get("dir", Vector3.FORWARD) as Vector3).normalized()
	var c: Vector3 = b - (p.get("pos", Vector3.ZERO) as Vector3)
	var along := c.dot(dir)
	if along < 0.0 or along > 40.0 or (c - dir * along).length() > 1.9:
		return
	wobble = 1.6
	_burst(b, Color("d6f2e6"), 0.45)
	_sfx("ui_chime")
	v["rattled"] = 1.0
	_refresh()
	S.save()


# ---- the sign tour and the neighbour at the roof window ----------------------------------------------------------------------

func _roofs(dt: float) -> void:
	var P = _P()
	var pp: Vector3 = P.pos
	var signs = _vars().get("signs")
	for p in plaques:
		if signs is Dictionary and signs.has(p.id):
			continue
		var at: Vector3 = p.pos
		if _flat_d(pp, at) < 10.0 and absf(pp.y - at.y) < 9.0 and _mark("signs", p.id):
			_burst(at, Color("ffe3a8"), 0.45)
			_toast(G.t("story.ui.sign." + str(p.id)), {"icon": "map", "dur": 3.0})
			signs = _vars().get("signs")
	if _flyer_hatch == null:
		return
	var hp: Vector3 = _flyer_hatch.node.position
	if not _flyer_hatch.firm:
		var w = G.sys("world")
		if w and not w.ground_ready(hp.x, hp.z):
			return
		_flyer_hatch.firm = true
		hp.y = S.ground(hp.x, hp.z, CITY.y + 90.0)
		_flyer_hatch.node.position = hp
	if flyer_t < 0.0 and _flat_d(pp, hp) < 34.0:
		flyer_t = 0.0
		_flyer_hatch.want = 1.0
	if flyer_t >= 0.0:
		flyer_t += dt
		var k := maxf(0.0, flyer_t - 0.6)
		var up := minf(1.0, k / 1.2)
		var out := maxf(0.0, k - 1.0)
		var C = _C()
		if C:
			C.air_pose("roofFlyer", Vector3(hp.x - out * 9.0, hp.y + 0.2 + up * 3.2 + out * 1.4, hp.z - out * 4.0), atan2(-9.0, -4.0), true)
		if flyer_t > 2.5:
			_flyer_hatch.want = 0.0


# ---- update ---------------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	_wire()
	var id: String = S.current_id()
	var P = _P()
	if P == null:
		return
	if not built and _flat_d(P.pos, CITY) < BUILD_R:
		build()
	if not (key is String) or key != id:
		reset(id)
	clock += dt
	if not built:
		return
	for h in hatches:
		if h.open == h.want:
			continue
		h.open = minf(h.want, h.open + dt * 2.2) if h.want > h.open else maxf(h.want, h.open - dt * 1.6)
		h.hinge.rotation.x = -1.2 * h.open
	if wobble > 0.0:
		wobble = maxf(0.0, wobble - dt)
		_bottle.rotation.z = sin(clock * 26.0) * 0.12 * wobble
	if ladder_scene != null:
		_ladder_tick(dt)
	if G.mode != "play":
		return
	match id:
		"roofs":
			_roofs(dt)
		"stopStart":
			_stop_start(dt)
		"letGo":
			_let_go(dt)
		"search":
			# Saya keeps watch over the roofs with a lamp while she looks
			var r: Vector3 = S.anchor("roof")
			var at := Vector3(r.x + sin(clock * 0.35) * 5.0, r.y + 5.5 + sin(clock * 1.3) * 0.3, r.z + cos(clock * 0.35) * 5.0)
			var C = _C()
			if C:
				C.air_pose("saya", at, clock * 0.35 + PI / 2.0, true)
			_lantern.position = at + Vector3(0.3, 1.0, 0)
			for gl in glints:
				if gl.node.visible:
					gl.mat.albedo_color.a = 0.55 + 0.45 * sin(clock * 3.0 + float(gl.x))


func stop_ring():
	return _ring


func bottle():
	return _bottle
