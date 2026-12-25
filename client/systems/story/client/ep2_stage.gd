extends Node
## ep2_stage — chapter two's stage, a child of the story layer (layer.gd instances <dir>_stage.gd per chapter folder):
## the places that stay built once she has been there, built when she comes near and let go when she is far, and the
## live staging between scenes. Scenes (ep2_*.gd) reach it through ep2_lib.stage().
##
##   places   the camp on the east grassland (fire ring, bedroll), the gorge of rock pillars on the western pass (the
##            waymark, the still pool, the lookout spur), the gate's flagpole, and the city's small things (the price
##            board, the jeweller's scale, the grand inn's roof hatch, the desk bell, the canteen's tables and notice)
##   staging  the gorge's crosswind at c_e2_pool (stronger the higher she flies), the camp fire, the applicant's
##            wobble, the roof children idling, the dinner guests in their seats
##
## Real references for the landforms: docs/story/scripts/ep2-01.md, ep2-02.md. Nothing walks the scene per frame:
## areas are checked twice a second by distance; per-frame work is a few floats.

const X = preload("res://systems/story/client/ep2_lib.gd")
const Lesson = preload("res://systems/story/client/ep2_lesson.gd")
const Search = preload("res://systems/story/client/ep2_search.gd")
const Hearth = preload("res://systems/fx/hearth.gd")

## the gorge's road: A (east mouth) → B (west end); u along it, n across it (+n = north-west side)
const GA := Vector2(-1060.0, -225.0)
const GU := Vector2(-0.9389, -0.3443)
const GN := Vector2(0.3443, -0.9389)
const GLEN := 290.0
## the inn's front room (the web's sayaInn: centre, floor y)
const INN := Vector3(-2119.0, 30.0, -515.0)
## from the hatch's place to the inn's west wall, and from the copyist's seat back to hers
const HATCH := 1.6
const WALL := 2.04

const AREAS := {
	"camp": {"x": 1341.7, "z": -87.5, "r": 170.0},
	"gorge": {"x": -1200.0, "z": -276.6, "r": 300.0},
	"gate": {"x": -2165.0, "z": -490.0, "r": 190.0},
	"inn": {"x": -2119.0, "z": -515.0, "r": 150.0},
	"town": {"x": -2172.0, "z": -505.0, "r": 210.0},
}
const CAMP_STEPS := ["c_e2_campFire", "c_e2_campSupper", "c_e2_campNote"]
const DINERS := {"e2OldMage": "c_e2_seatOld", "e2RivalA": "c_e2_seatRivalA", "e2RivalB": "c_e2_seatRivalB",
	"e2Parent": "c_e2_seatParent", "e2Child": "c_e2_seatChild"}
const KIDS := ["e2KidA", "e2KidB", "e2KidC"]
## A new day that starts somewhere else: the step begins with a cut there ([where, facing towards]), after the talk.
const CUTS := {"c_e2_dawnRoof": ["innRoom", "c_e2_innLadder"], "c_e2_bill": ["innDesk", "c_e2_kitchen"],
	"c_e2_think": ["innRoom", "c_e2_desk"]}
## The lines a kit step opens with, after its cut and the scene before it: [dialogue, npc]. Then the kit runs it (a
## board's page from its spot at the anchor; the children's chase with K4 leaders).
const OPENS := {"c_e2_think": ["c_e2_think_a", ""], "c_e2_lastSlot": ["c_e2_brooch_a", "oldWitch"],
	"c_e2_kidsChase": ["c_e2_kidsChase_a", "e2KidA"]}

var scale_parts := {}          # the jeweller's scale: {beam, pans, stone, weights} (ep2_hands.gd)
var pane_dust: Node3D = null   # the dust on the grand inn's skylight
var S
var step := ""
## ids the running scene moves itself (the stage leaves them alone)
var hold: Dictionary = {}
## the fire at the camp burns (the scene lights it; the steps after keep it)
var fire_lit := false
## gorge crosswind: on while the gorge step runs; pushes = strong shoves felt (the scene's hint counts them)
var wind_on := false
var pushes := 0
var wind_side := 1.0

var _built: Dictionary = {}     # area -> Node3D
var _poll := 0.0
var _t := 0.0
var _flame: Node3D
var _bedroll: Node3D
var _pennant: Node3D
var _gust := 0.0                # the shove now (m/s across the gorge)
var _gust_next := 1.5
var _pushed := false
var _lamp: OmniLight3D
var _pool_water: MeshInstance3D
var _shots: Node                # the look aid's stills (ep2_shots.gd), only with --ep2-shots
var _awnings: Array = []        # [{node, at, give}] the street awnings of the lesson's bends (ep2-10)
var _tgt: Array = [Vector3.ZERO]   # map target set by a delivery or flight lesson; one array, reused
var _tgt_on := false
var _resume_lesson := false
var _lesson_line := ""
var _top_said := false          # the children's chase: the bark at the keep's top (ep2-14), once a step
var _low := 0.0                 # the merchant on the borrowed broom has come down to talk (0 … 1)
var _line := 0.0                # the roof children hang side by side for a talk (0 … 1)
var _race_said := 0             # the race's shouted tips given so far (c_e2_race_r1..r3)
var _home_said := false         # ep2-08's flight home: her lines once (c_e2_home_a)
var opened := ""                # the step whose opening lines (OPENS) have played (tests wait on it)
## the race's tips, shouted as she passes these of its points: the west turn, into the canyon, up the keep
const RACE_TIPS := [2, 5, 7]
## ep2-04's roof window on the flat roof behind the children's perch: as she flies up to them it rattles, bangs open and
## a neighbour shoots out across her way (aimed where she is going: keep straight and he clips her broom)
## ep2-13's three laundry lines, wall to wall over the west quarter's narrow street: from the seat back to its house, and
## out to the house across (m)
const LAUNDRY_LINES := [[0.45, 7.24], [0.55, 7.14], [0.65, 6.62]]
const HATCH_MAN := "e2Hatchman"
const HATCH_NEAR := 22.0     # m from the window: it goes off
const HATCH_SPEED := 14.0    # m/s, his dash
const HATCH_BUMP := 1.5      # m between them at his pass: a bump
var hatch_result := ""       # "bump" | "dodge" once he has passed her (tests read it)
var _hatch := {}             # phase "" (shut) | rattle | rise | cross | gone, t, from, dir, spd, aim
var _hatch_lid: Node3D
var _hatch_top := Vector3.ZERO


func _init(story) -> void:
	S = story
	name = "ep2_stage"


## The journey moved to step_id (restore: the game was just loaded there).
func reset(step_id: String, restore: bool) -> void:
	step = step_id
	_tgt_on = false
	_lesson_line = ""
	_resume_lesson = restore and step_id == "c_e2_lesson" and not Lesson.checkpoint(S.vars()).is_empty()
	hold.clear()
	wind_on = step_id == "c_e2_pool"
	pushes = 0
	_gust = 0.0
	fire_lit = (step_id in ["c_e2_campSupper", "c_e2_campNote"]) or (step_id == "c_e2_campFire" and bool(X.lget("fire", false)))
	_poll = 0.0
	_top_said = false
	_race_said = 0
	_home_said = restore
	_hatch = {"phase": "" if step_id == "c_e2_race" else "gone", "t": 0.0}
	hatch_result = ""
	if is_instance_valid(_hatch_lid):
		_hatch_lid.rotation.x = 0.0
	if CUTS.has(step_id) or OPENS.has(step_id):
		_opening(step_id, restore)
	if step_id == "c_e2_raceRun" and not restore:
		_countdown(step_id)
	elif step_id == "c_e2_raceRun":
		# a load mid-race: the tips for the stretch already flown stay said
		var v = S.vars()
		var nx := int(v.get("next", 0)) if v is Dictionary else 0
		while _race_said < RACE_TIPS.size() and nx >= int(RACE_TIPS[_race_said]):
			_race_said += 1
	if step_id == "c_e2_raceEnd" and not restore:
		X.coach("race.won" if str(X.lget("race", "lost")) == "won" else "race.lost", {}, 3.5)


## The race's start: three, two, one while the children wait on their roof (the kit's first stop), then go.
func _countdown(id: String) -> void:
	for n in [3, 2, 1]:
		X.coach("race.count", {"n": n}, 0.9)
		await get_tree().create_timer(0.9, false).timeout
		if not is_inside_tree() or step != id:
			return
	X.coach("race.go", {}, 3.0)
	await get_tree().create_timer(3.0, false).timeout
	if is_inside_tree() and step == id:
		X.coach("race.hint", {}, 6.0)


## A step's cut (CUTS), then its opening lines (OPENS; on a load too: the board step has not been played yet).
func _opening(id: String, restore: bool) -> void:
	var ses = S.session
	if CUTS.has(id):
		await _day_cut(id, restore)
	if not OPENS.has(id) or not await _settled(id, ses):
		return
	# never over a board page she has already opened herself: she is past the opening then
	var ui = G.sys("ui")
	var pg = ui.screens.get("board") if ui and ui.get("screens") is Dictionary else null
	if not (pg != null and pg.get("is_open")):
		var o: Array = OPENS[id]
		await X.say(o[0], {"npc": o[1]} if o[1] != "" else {})
	if ses == S.session and step == id:
		opened = id


## Wait (at most 25 s) for the scene before, its lines and the step's calendar card (K7, asked for as the step begins);
## false when the journey moved on.
func _settled(id: String, ses) -> bool:
	await G.frame
	var kit = S.layer.kit if S.layer else null
	var T = kit.get("time") if kit else null
	var w := 25.0
	while w > 0.0 and (S.busy or G.mode != "play" or S.dialogue.active or (T and T.showing)) and is_inside_tree():
		await G.frame
		w -= get_process_delta_time()
	return is_inside_tree() and ses == S.session and step == id


## The cut to a scene elsewhere (CUTS; dawnRoof opens day 3 with its calendar card; think: her room at night): after the
## scene before it and the card, only when she is not there already (a load puts her back where the save was: then only
## from far off).
func _day_cut(id: String, restore: bool) -> void:
	var c: Array = CUTS[id]
	var at: Vector3 = S.anchor(c[0])
	var P = X.player()
	if P == null or at == Vector3.ZERO or X.flat(P.pos, at) < (60.0 if restore else 6.0):
		return
	if not await _settled(id, S.session):
		return
	var to: Vector3 = S.anchor(c[1])
	await X.cut(at, atan2(to.x - at.x, to.z - at.z))


func tick(dt: float) -> void:
	if _resume_lesson and G.mode == "play" and not S.busy:
		_resume_lesson = false
		S.interact()
	if _shots == null and G.params.has("ep2-shots"):
		_shots = load("res://systems/story/client/ep2_shots.gd").new(S)
		add_child(_shots)
	_t += dt
	_poll -= dt
	if _poll <= 0.0:
		_poll = 0.5
		_areas()
		_people()
		if step == "c_e2_kidsChase" and not _top_said:
			var P = X.player()
			if P and P.pos.distance_to(S.anchor("c_e2_keepTop")) < 14.0:
				_top_said = true
				X.bark(func(): return step == "c_e2_kidsChase", "c_e2_kidsChase_top")
		if step == "c_e2_dinner" and not _home_said:
			var P = X.player()
			if P and P.on_broom and not S.busy and not S.dialogue.active:
				_home_said = true
				X.bark(func(): return step == "c_e2_dinner", "c_e2_home_a")
		if step == "c_e2_raceRun" and _race_said < RACE_TIPS.size():
			var v = S.vars()
			if v is Dictionary and int(v.get("next", 0)) >= int(RACE_TIPS[_race_said]):
				_race_said += 1
				X.bark(func(): return step == "c_e2_raceRun", "c_e2_race_r%d" % _race_said)
	if wind_on:
		_wind(dt)
	if step == "c_e2_dinner" and _home_said:
		# the flight home after the search: the broom drifts a little side to side, heavy (never off her course)
		var P = X.player()
		if P and P.on_broom and P.broom:
			P.broom.strafe += 5.0 * 0.4 * sin(_t * 0.8) * dt
	for a in _awnings:
		if float(a.give) > 0.0:
			a.give = maxf(0.0, float(a.give) - dt * 1.4)
			(a.node as Node3D).rotation.x = -0.5 * sin(float(a.give) * PI) * float(a.give)
	if _pennant and _pennant.is_inside_tree():
		_pennant.rotation.y = 0.35 * sin(_t * 1.7) + 0.12 * sin(_t * 4.1)
	if not hold.has("e2Applicant") and step == "c_e2_applicant":
		_wobble("e2Applicant", "c_e2_applicantSpot", 1.0)
	if step == "c_e2_race":
		_hatch_tick(dt)
	if step == "c_e2_race" or step == "c_e2_raceEnd":
		for i in KIDS.size():
			if not hold.has(KIDS[i]):
				_hover(KIDS[i], i, "c_e2_kids" if step == "c_e2_race" else "c_e2_belfry")


# ---- areas: built near, let go far ---------------------------------------------------------------------------------------

func _areas() -> void:
	var P = X.player()
	if P == null or X.root() == null:
		return
	var p: Vector3 = P.pos
	for k in AREAS:
		var a: Dictionary = AREAS[k]
		var d := Vector2(p.x - float(a.x), p.z - float(a.z)).length()
		if d < float(a.r) and not _built.has(k):
			_build(k)
		elif d > float(a.r) + 60.0 and _built.has(k):
			_drop(k)
	if _bedroll:
		_bedroll.visible = step in CAMP_STEPS
	if _flame:
		_flame.visible = fire_lit and step in CAMP_STEPS
	if _lamp:
		_lamp.visible = step in ["c_e2_dinner", "c_e2_notice"]


func _build(k: String) -> void:
	var n := Node3D.new()
	n.name = "ep2_" + k
	X.root().add_child(n)
	_built[k] = n
	match k:
		"camp": _build_camp(n)
		"gorge": _build_gorge(n)
		"gate": _build_gate(n)
		"inn": _build_inn(n)
		"town": _build_town(n)


func _drop(k: String) -> void:
	var n: Node3D = _built[k]
	_built.erase(k)
	if k == "camp":
		_flame = null
		_bedroll = null
	if k == "gate":
		_pennant = null
		scale_parts = {}
		pane_dust = null
	if k == "inn":
		_lamp = null
	if k == "gorge":
		_pool_water = null
	if k == "town":
		_awnings.clear()
	n.queue_free()


## The built area node (scenes hang their own props there), or null.
func area(k: String) -> Node3D:
	return _built.get(k)


func ensure(k: String) -> Node3D:
	if not _built.has(k) and X.root() != null:
		_build(k)
	return _built.get(k)


func place(id: String) -> Vector3:
	return S.anchor(id) if S else Vector3.ZERO


static func terrain(x: float, z: float) -> float:
	var w = G.sys("world")
	return w.height_at(x, z) if w and w.has_method("height_at") else 0.0


# ---- the camp (ep2-01) -----------------------------------------------------------------------------------------------------

func _build_camp(n: Node3D) -> void:
	var c := place("c_e2_fireRing")
	var ring := Node3D.new()
	ring.position = c
	n.add_child(ring)
	X.cyl(0.62, 0.68, 0.05, 12, "ash", Vector3(0, 0.02, 0), ring)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2201
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.12, 0.12)
		var s := X.sphere(0.17, "stone", Vector3(cos(a) * 0.82, 0.07, sin(a) * 0.82), ring)
		s.scale = Vector3(rng.randf_range(1.0, 1.4), rng.randf_range(0.6, 0.9), rng.randf_range(0.9, 1.2))
		s.rotation.y = a
	# the lit fire: three crossed sticks on a bed of embers, burning (systems/fx/hearth.gd: flame tongues, smoke, embers,
	# the firelight on the ground and a warm flickering light)
	_flame = Node3D.new()
	_flame.position = c
	n.add_child(_flame)
	for i in 3:
		var st := X.cyl(0.035, 0.045, 0.75, 5, "bark", Vector3(0, 0.16, 0), _flame)
		st.rotation = Vector3(1.15, TAU * i / 3.0, 0)
	X.sphere(0.2, "coals", Vector3(0, 0.07, 0), _flame).scale = Vector3(1.25, 0.4, 1.25)
	var fl := Hearth.new({"size": 0.72, "light": 0.5, "range": 10.0, "ground": 0.1})
	fl.position = Vector3(0, 0.1, 0)
	_flame.add_child(fl)
	_flame.visible = false
	# the bedroll with her spare hat on it, the travel bag beside
	var b := place("c_e2_bedroll")
	_bedroll = Node3D.new()
	_bedroll.position = b
	_bedroll.rotation.y = 0.55
	n.add_child(_bedroll)
	X.box(Vector3(0.82, 0.09, 1.85), "cloth", Vector3(0, 0.045, 0), _bedroll)
	X.cyl(0.17, 0.17, 0.82, 8, "cloth_b", Vector3(0, 0.17, -0.82), _bedroll).rotation.z = PI / 2
	var hat := Node3D.new()
	hat.position = Vector3(0.05, 0.1, 0.45)
	_bedroll.add_child(hat)
	X.cyl(0.36, 0.36, 0.02, 14, "soot", Vector3(0, 0.01, 0), hat)
	X.cyl(0.0, 0.17, 0.42, 10, "soot", Vector3(0, 0.22, 0), hat).rotation.x = -0.25
	X.box(Vector3(0.42, 0.34, 0.26), "darkwood", Vector3(-0.75, 0.17, -0.5), _bedroll)
	_bedroll.visible = false


## The scene lit (true) or put out (false) the fire.
func fire(on: bool) -> void:
	fire_lit = on
	X.lset("fire", on)
	if _flame:
		_flame.visible = on


# ---- the gorge on the western pass (ep2-02): hoodoo pillars, the waymark, the pool, the lookout ------------------------

## A point of the gorge: s metres along the road from the east mouth, lat metres across (+ = north-west).
static func gpt(s: float, lat: float) -> Vector2:
	return GA + GU * s + GN * lat


## (s, lat) of a world point.
static func gcoord(x: float, z: float) -> Vector2:
	var d := Vector2(x, z) - GA
	return Vector2(d.dot(GU), d.dot(GN))


func _build_gorge(n: Node3D) -> void:
	var q: String = str(G.quality.get("name", "med"))
	var sides := 7 if q == "low" else (9 if q == "med" else 11)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2202
	var sts: Array = []
	for i in 4:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts.append(st)
	var bodies := Node3D.new()
	bodies.name = "solid"
	n.add_child(bodies)
	# two broken walls of stacks along the road, a few in the middle to weave through
	var spots: Array = []
	for side in [-1.0, 1.0]:
		var s := 46.0 + rng.randf_range(0.0, 6.0)
		while s < 218.0:
			spots.append(Vector3(s, side * rng.randf_range(13.0, 18.0), rng.randf_range(26.0, 46.0)))
			s += rng.randf_range(9.5, 14.0)
	for m in [[92.0, 7.5], [141.0, -7.5], [186.0, 8.0]]:
		spots.append(Vector3(m[0], m[1], rng.randf_range(22.0, 30.0)))
	for sp in spots:
		var p := gpt(sp.x, sp.y)
		var base := terrain(p.x, p.y) - 2.0
		var h: float = sp.z + 2.0
		var r0 := rng.randf_range(2.3, 3.6) if absf(sp.y) > 10.0 else rng.randf_range(1.5, 2.0)
		var segs := rng.randi_range(4, 6)
		var y := base
		var rb := r0 * 1.12
		var rad_sum := 0.0
		var joint := PackedVector3Array()
		for k in segs:
			var sh := h / segs * rng.randf_range(0.8, 1.2)
			if k == segs - 1:
				sh = base + h - y
			# hoodoo profile: a pinched waist under a wider cap band
			var rt := r0 * (rng.randf_range(0.72, 0.9) if k % 2 == 0 else rng.randf_range(1.0, 1.15))
			if k == segs - 1:
				rt = r0 * rng.randf_range(0.8, 1.0)
			var mi := 3 if k == segs - 1 else (k + int(absf(sp.x))) % 3   # a darker, harder rim on top
			joint = _frustum(sts[mi], Vector3(p.x, y, p.y), sh, rb, rt, sides, rng.randf() * TAU, k == segs - 1, rng, joint)
			rad_sum += (rb + rt) * 0.5
			y += sh
			rb = rt
		X.solid_cyl(rad_sum / segs * 0.9, h + 0.5, Vector3(p.x, base + h * 0.5, p.y), bodies)
		# fallen blocks at the foot
		for j in (1 if q == "low" else 3):
			var a := rng.randf() * TAU
			var rr := r0 + rng.randf_range(0.6, 2.2)
			var bp := Vector2(p.x + cos(a) * rr, p.y + sin(a) * rr)
			_rock(sts[rng.randi() % 4], Vector3(bp.x, terrain(bp.x, bp.y) + 0.2, bp.y), rng.randf_range(0.5, 1.3), rng)
	# the pool on the pass: a basin of big rocks around still water (wind-sheltered), open towards the road
	var pc := place("c_e2_pool")
	var wy := -1e9
	for a in 12:
		var ang := TAU * a / 12.0
		wy = maxf(wy, terrain(pc.x + cos(ang) * 4.2, pc.z + sin(ang) * 4.2))
	wy = maxf(wy, terrain(pc.x, pc.z)) + 0.1
	_pool_water = X.cyl(4.6, 4.6, 0.06, 28, "water", Vector3(pc.x, wy, pc.z), n)
	var water = G.sys("water") if G.has_sys("water") else null
	if water:
		water.dress(_pool_water, wy + 0.03)
	var to_road := gcoord(pc.x, pc.z)
	var open_ang := atan2(GN.y * -signf(to_road.y), GN.x * -signf(to_road.y))
	for a in 11:
		var ang := TAU * a / 11.0
		if absf(angle_difference(ang, open_ang)) < 0.45:
			continue
		var rp := Vector2(pc.x + cos(ang) * 5.6, pc.z + sin(ang) * 5.6)
		var big := a % 3 == 0
		_rock(sts[a % 4], Vector3(rp.x, terrain(rp.x, rp.y) + (1.2 if big else 0.5), rp.y), 2.4 if big else 1.4, rng)
		X.solid_cyl(1.8 if big else 1.1, 3.6 if big else 2.0, Vector3(rp.x, terrain(rp.x, rp.y) + 1.0, rp.y), bodies)
	# the lookout: a flat-topped spur past the pool, 8 m over the road
	var lo := place("c_e2_lookout")
	var lb := terrain(lo.x, lo.z) - 2.0
	_frustum(sts[1], Vector3(lo.x, lb, lo.z), lo.y - lb, 6.2, 4.3, sides + 2, 0.4, true, rng)
	var cv := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for i in 16:
		var ang := TAU * i / 16.0
		pts.append(Vector3(cos(ang) * 6.2, 0.0, sin(ang) * 6.2))
		pts.append(Vector3(cos(ang) * 4.3, lo.y - lb, sin(ang) * 4.3))
	cv.points = pts
	var lbody := StaticBody3D.new()
	var lcs := CollisionShape3D.new()
	lcs.shape = cv
	lbody.add_child(lcs)
	lbody.position = Vector3(lo.x, lb, lo.z)
	bodies.add_child(lbody)
	# steps cut up the spur's road side: ledges that stick out of its flank, left and right in turn
	var out := Vector3(-GU.x, 0, -GU.y)
	for i in 4:
		var up := minf(7.95 - 1.7 * i, lo.y - lb - 0.2)
		var at := Vector3(lo.x, lb + up, lo.z) + out * (lerpf(6.2, 4.3, up / (lo.y - lb)) - 0.4) + out.cross(Vector3.UP) * (0.45 if i % 2 else -0.45)
		X.box(Vector3(1.6, 0.5, 2.0), "rock_c", at, n).rotation.y = atan2(out.x, out.z)
		X.solid_box(Vector3(1.6, 0.5, 2.0), at, bodies, atan2(out.x, out.z))
	for k in 4:
		var mi := MeshInstance3D.new()
		mi.mesh = (sts[k] as SurfaceTool).commit()
		var stone := X.mat(["rock_a", "rock_b", "rock_c", "rock_d"][k]).duplicate() as ShaderMaterial
		stone.set_shader_parameter("hoodoo", true)
		mi.material_override = stone
		n.add_child(mi)
	# the waymark: a cut stone post covered in scratched lines, beside the road at the mouth
	var wm := place("c_e2_waymark")
	var post := Node3D.new()
	post.position = wm
	post.rotation.y = atan2(-GN.x, -GN.y)
	n.add_child(post)
	X.box(Vector3(0.5, 1.7, 0.36), "stone", Vector3(0, 0.85, 0), post)
	X.box(Vector3(0.6, 0.12, 0.46), "stone", Vector3(0, 1.74, 0), post)
	for i in 7:
		var ln := X.box(Vector3(0.3 - 0.03 * (i % 3), 0.025, 0.02), "soot", Vector3(-0.02 + 0.03 * (i % 2), 0.55 + i * 0.14, 0.185), post)
		ln.rotation.z = 0.08 * ((i * 7) % 3 - 1)
	X.solid_box(Vector3(0.5, 1.8, 0.36), wm + Vector3(0, 0.9, 0), bodies, post.rotation.y)


## A faceted frustum (rock band) into st: bottom centre c, height h, radii rb → rt; top cap when cap.
func _frustum(st: SurfaceTool, c: Vector3, h: float, rb: float, rt: float, sides: int, rot: float, cap: bool,
		rng: RandomNumberGenerator, joint := PackedVector3Array()) -> PackedVector3Array:
	# a weathered band: a few rings up its height, swelling a little between its ends, each side with its own lumps, the
	# whole band leaning a touch (Bryce's hoodoos: soft layers worn back under a harder rim)
	var rings := 2 if sides <= 7 else 3
	var side_j: Array = []
	for i in sides:
		side_j.append(rng.randf_range(0.86, 1.1))
	var lean := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12)) * rb
	var swell := rng.randf_range(-0.06, 0.1)
	var prev := PackedVector3Array()
	var ctr := c
	for r in rings + 1:
		var u := float(r) / rings
		var rad := lerpf(rb, rt, u) * (1.0 + swell * sin(u * PI))
		ctr = c + Vector3(0, h * u, 0) + lean * u
		var ring := PackedVector3Array()
		for i in sides:
			var a := rot + TAU * i / sides + rng.randf_range(-0.05, 0.05)
			var k: float = float(side_j[i]) * rng.randf_range(0.95, 1.05)
			ring.append(ctr + Vector3(cos(a) * rad * k, rng.randf_range(-0.04, 0.04) * h if r > 0 and r < rings else 0.0, sin(a) * rad * k))
		# Keep the original generator draws, including the first ring. A
		# neighbouring band reuses the exact rim, cyclically aligned to
		# the next layer. This also preserves the story's spot RNG.
		if r == 0 and joint.size() == sides:
			var nearest := 0
			for k in range(1, sides):
				if ring[0].distance_squared_to(joint[k]) < ring[0].distance_squared_to(joint[nearest]):
					nearest = k
			for i in sides:
				ring[i] = joint[(i + nearest) % sides]
		if r > 0:
			var mid_c := (ctr + c + Vector3(0, h * float(r - 1) / rings, 0)) * 0.5
			if sides > 7:
				# Recess the softer seam below a projecting hard bed.
				var inset := PackedVector3Array()
				var lip := PackedVector3Array()
				for i in sides:
					var p: Vector3 = prev[i].lerp(ring[i], 0.68 + 0.039 * sin(i + r * 2.63))
					var d := Vector3(p.x - mid_c.x, 0, p.z - mid_c.z).normalized()
					var nick := 0.063 * sin(i * 2.4 + c.y + r)
					inset.append(p - d * (0.086 - nick))
					lip.append(p + Vector3.UP * minf(0.105, h * 0.037) + d * (0.061 + nick))
				_join_rings(st, prev, inset, mid_c)
				_join_rings(st, inset, lip, mid_c)
				_join_rings(st, lip, ring, mid_c)
			else:
				_join_rings(st, prev, ring, mid_c)
		prev = ring
	if cap:
		var top := ctr + Vector3(rng.randf_range(-0.1, 0.1) * rt, 0.18 * rt, rng.randf_range(-0.1, 0.1) * rt)
		for i in sides:
			_tri(st, prev[i], top, prev[(i + 1) % sides], Vector3.UP)
	return prev


static func _join_rings(st: SurfaceTool, lower: PackedVector3Array, upper: PackedVector3Array, centre: Vector3) -> void:
	for i in lower.size():
		var j := (i + 1) % lower.size()
		var mid := (lower[i] + lower[j] + upper[i] + upper[j]) * 0.25
		var out := Vector3(mid.x - centre.x, 0.0, mid.z - centre.z).normalized()
		_tri(st, lower[i], upper[i], upper[j], out)
		_tri(st, lower[i], upper[j], lower[j], out)


## A rough boulder: a lumpy, flattened ball of a few facets, its foot sunk in the ground.
func _rock(st: SurfaceTool, c: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var lon := 7
	var lat := 4
	var squash := rng.randf_range(0.55, 0.75)
	var rot := rng.randf() * TAU
	var pts: Array = []   # rows bottom → top
	for y in range(1, lat):
		var phi := PI * float(y) / lat - PI * 0.5
		var row: Array = []
		for x in lon:
			var th := rot + TAU * x / lon + (0.3 if y % 2 == 0 else 0.0)
			var k := rng.randf_range(0.78, 1.14)
			row.append(c + Vector3(cos(phi) * cos(th) * r * k, sin(phi) * r * squash * k, cos(phi) * sin(th) * r * k))
		pts.append(row)
	var bot := c + Vector3(0, -r * squash, 0)
	var top := c + Vector3(rng.randf_range(-0.15, 0.15) * r, r * squash * rng.randf_range(0.85, 1.05), rng.randf_range(-0.15, 0.15) * r)
	for x in lon:
		var j := (x + 1) % lon
		_tri(st, bot, pts[0][j], pts[0][x], ((pts[0][x] + pts[0][j] + bot) / 3.0 - c).normalized())
		var n := pts.size() - 1
		_tri(st, pts[n][x], pts[n][j], top, ((pts[n][x] + pts[n][j] + top) / 3.0 - c).normalized())
		for y in n:
			var a: Vector3 = pts[y][x]
			var b: Vector3 = pts[y][j]
			var cc: Vector3 = pts[y + 1][x]
			var d: Vector3 = pts[y + 1][j]
			_tri(st, a, cc, d, ((a + d) * 0.5 - c).normalized())
			_tri(st, a, d, b, ((a + d) * 0.5 - c).normalized())


## One flat-shaded triangle, wound to face `out` (Godot's front faces are clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.dot(out) > 0.0:
		var t := b
		b = c
		c = t
		nrm = -nrm
	var face := -nrm.normalized()
	st.set_normal(face)
	st.add_vertex(a)
	st.set_normal(face)
	st.add_vertex(b)
	st.set_normal(face)
	st.add_vertex(c)


## The crosswind in the gorge while the gorge step runs: on her broom, between the walls, it shoves her across the road,
## harder the higher she flies (none in the lee near the ground). pushes counts the strong shoves (the hint's misses).
func _wind(dt: float) -> void:
	var P = X.player()
	if P == null or not P.on_broom or P.broom == null:
		_gust = 0.0
		return
	var p: Vector3 = P.pos
	var g := gcoord(p.x, p.z)
	if g.x < 40.0 or g.x > 232.0 or absf(g.y) > 26.0:
		_gust = 0.0
		return
	_gust_next -= dt
	if _gust_next <= 0.0:
		_gust_next = randf_range(2.2, 4.0)
		wind_side = -wind_side if randf() < 0.35 else wind_side
		_pushed = false
	var agl := p.y - terrain(p.x, p.z)
	# 0 below 6 m, full by 22 m; in the gaps between stacks a little always gets through
	var k := clampf((agl - 6.0) / 16.0, 0.0, 1.0)
	var pulse := 0.55 + 0.45 * sin(_t * 1.9) * sin(_t * 0.73 + 1.0)
	# fail forward: the lee hint after 3 strong shoves, a gentler wind after 5
	var want := wind_side * (1.5 + 8.5 * k) * pulse * (0.6 if pushes >= 5 else 1.0)
	_gust = lerpf(_gust, want, minf(1.0, dt * 2.5))
	var w := Vector3(GN.x, 0, GN.y) * _gust
	var course: float = P.broom.course
	var right := Vector3(-cos(course), 0, sin(course))
	# strafe relaxes towards the stick at rate 5: adding 5·w·dt holds it ~w m/s off course
	P.broom.strafe += right.dot(w) * 5.0 * dt
	if absf(_gust) > 6.0 and not _pushed:
		_pushed = true
		pushes += 1
		if pushes == 3:
			X.coach("coach.gorgeHint")
		var cam = G.sys("camera")
		if cam and cam.has_method("shake"):
			cam.shake(0.18)


# ---- the gate and the street (ep2-03, ep2-05, ep2-06, ep2-08) ----------------------------------------------------------

func _build_gate(n: Node3D) -> void:
	# the guard's test mark: a flagpole on the square, its pennant shows the wind
	var f := place("c_e2_flag")
	X.cyl(0.07, 0.09, 7.0, 8, "iron", f + Vector3(0, 3.5, 0), n)
	X.solid_cyl(0.12, 7.0, f + Vector3(0, 3.5, 0), n)
	_pennant = Node3D.new()
	_pennant.position = f + Vector3(0, 6.6, 0)
	n.add_child(_pennant)
	var pen := X.box(Vector3(0.03, 0.55, 1.4), "red", Vector3(0, 0, 0.72), _pennant)
	pen.scale = Vector3(1, 1, 1)
	# ep2-04: the roof window on the flat roof behind the children's perch (hinged on its north side). At the place's own
	# height: the roof's colliders may not have streamed in yet when the area builds
	var hw := place("c_e2_hatch")
	var g := Node3D.new()
	g.position = hw
	n.add_child(g)
	X.box(Vector3(1.0, 0.36, 1.1), "wood", Vector3(0, 0.18, 0), g)
	X.box(Vector3(0.84, 0.05, 0.94), "soot", Vector3(0, 0.37, 0), g)
	_hatch_lid = Node3D.new()
	_hatch_lid.position = Vector3(0, 0.38, -0.5)
	g.add_child(_hatch_lid)
	X.box(Vector3(0.94, 0.07, 1.04), "tile", Vector3(0, 0.02, 0.5), _hatch_lid)
	X.box(Vector3(0.08, 0.05, 0.16), "iron", Vector3(0, 0.07, 0.95), _hatch_lid)
	_hatch_top = g.position + Vector3(0, 0.38, 0)
	if step != "c_e2_race" or str(_hatch.get("phase", "")) == "":
		_hatch_lid.rotation.x = 0.0
	# the canteen's price board in the street (ep2-06)
	var b := place("c_e2_board")
	var bd := Node3D.new()
	bd.position = b
	bd.rotation.y = 1.57
	n.add_child(bd)
	for sx in [-0.5, 0.5]:
		X.box(Vector3(0.08, 1.5, 0.08), "darkwood", Vector3(sx, 0.75, 0), bd)
	X.box(Vector3(1.2, 0.9, 0.05), "soot", Vector3(0, 1.15, 0.03), bd)
	for i in 6:
		X.box(Vector3(0.5 + 0.08 * (i % 3), 0.035, 0.01), "paper", Vector3(-0.22 + 0.05 * (i % 2), 0.88 + i * 0.1, 0.065), bd)
		X.box(Vector3(0.14, 0.035, 0.01), "paper", Vector3(0.4, 0.88 + i * 0.1, 0.065), bd)
	X.solid_box(Vector3(1.2, 1.6, 0.2), b + Vector3(0, 0.8, 0), n, 1.57)
	# the jeweller's counter scale (ep2-06)
	var sc := place("c_e2_scale")
	var sn := Node3D.new()
	sn.position = sc
	n.add_child(sn)
	X.box(Vector3(0.9, 0.95, 0.6), "darkwood", Vector3(0, 0.475, 0), sn)
	X.cyl(0.09, 0.12, 0.05, 10, "brass", Vector3(0, 0.98, 0), sn)
	X.cyl(0.018, 0.018, 0.5, 6, "brass", Vector3(0, 1.25, 0), sn)
	var beam := Node3D.new()      # ep2_hands.gd swings it
	beam.position = Vector3(0, 1.5, 0)
	sn.add_child(beam)
	X.box(Vector3(0.62, 0.025, 0.025), "brass", Vector3.ZERO, beam)
	X.box(Vector3(0.012, 0.16, 0.012), "brass", Vector3(0, -0.09, 0.016), beam)      # the pointer
	scale_parts = {"beam": beam, "pans": [], "weights": [], "stone": null}
	for sx in [-0.3, 0.3]:
		var pan := Node3D.new()
		pan.position = Vector3(sx, 0, 0)
		beam.add_child(pan)
		scale_parts.pans.append(pan)
		X.cyl(0.002, 0.002, 0.3, 3, "brass", Vector3(0, -0.15, 0), pan)
		X.cyl(0.13, 0.11, 0.025, 12, "brass", Vector3(0, -0.3, 0), pan)
	scale_parts.stone = X.sphere(0.045, "glow", Vector3(0, -0.25, 0), scale_parts.pans[0])
	scale_parts.stone.visible = false
	for k in 3:
		var w := X.cyl(0.026 - 0.004 * k, 0.03 - 0.004 * k, 0.06 - 0.012 * k, 10, "iron", Vector3(-0.055 + 0.055 * k, -0.257 - 0.006 * k, 0.02 * (k % 2)), scale_parts.pans[1])
		w.visible = false
		scale_parts.weights.append(w)
	X.solid_box(Vector3(0.9, 1.0, 0.6), sc + Vector3(0, 0.5, 0), n)
	# the grand inn's roof hatch (ep2-06)
	var h := place("c_e2_grandHatch")
	X.box(Vector3(1.5, 0.22, 1.2), "darkwood", h + Vector3(0, 0.11, 0), n)
	X.box(Vector3(1.3, 0.06, 1.0), "wood", h + Vector3(0, 0.25, 0), n)
	X.box(Vector3(0.28, 0.05, 0.06), "brass", h + Vector3(0.45, 0.3, 0), n)
	X.box(Vector3(0.66, 0.012, 0.74), "water", h + Vector3(-0.12, 0.285, 0), n)
	pane_dust = X.box(Vector3(0.67, 0.012, 0.75), "ash", h + Vector3(-0.12, 0.29, 0), n)      # until she blows it off
	X.solid_box(Vector3(1.5, 0.3, 1.2), h + Vector3(0, 0.15, 0), n)
	# the yard's apple crates (ep2-08 moves them with the thread; the scene spawns the movable ones); the drainpipe from
	# the crash roof's eave down the wall into the yard's corner, a puddle and wet leaves at its mouth
	var tall: float = Search.CAT_TOP.y - Search.PIPE.y - 0.2
	X.cyl(0.07, 0.07, tall, 8, "iron", Search.PIPE + Vector3(0, tall * 0.5, 0), n)
	X.cyl(0.09, 0.07, 0.25, 8, "iron", Search.PIPE + Vector3(-0.08, 0.2, 0), n).rotation.z = 0.5
	X.cyl(0.42, 0.42, 0.012, 14, "water", Search.PIPE + Vector3(-0.45, 0.01, -0.1), n)
	for k in 5:
		var lf := X.box(Vector3(0.07, 0.006, 0.04), "bark", Search.PIPE + Vector3(-0.3 - 0.11 * k, 0.02, -0.25 + 0.13 * (k % 3)), n)
		lf.rotation.y = k * 1.3


# ---- the inn's front room: desk bell, canteen tables, notice (ep2-07, ep2-09) -------------------------------------------

func _build_inn(n: Node3D) -> void:
	var bell := place("c_e2_bell")
	X.cyl(0.07, 0.08, 0.02, 12, "darkwood", bell + Vector3(0, 0.01, 0), n)
	var dome := X.sphere(0.06, "brass", bell + Vector3(0, 0.05, 0), n)
	dome.scale = Vector3(1, 0.85, 1)
	X.cyl(0.006, 0.006, 0.04, 4, "brass", bell + Vector3(0, 0.12, 0), n)
	X.box(Vector3(0.012, 0.012, 0.09), "red", bell + Vector3(0.03, 0.03, 0.06), n)
	var cdl := bell + Vector3(0.45, 0, -0.1)
	X.cyl(0.045, 0.05, 0.03, 8, "brass", cdl + Vector3(0, 0.015, 0), n)
	X.cyl(0.022, 0.022, 0.18, 8, "paper", cdl + Vector3(0, 0.12, 0), n)
	var flame := Hearth.new({"kind": "candle", "size": 0.065})
	flame.position = cdl + Vector3(0, 0.21, 0)
	n.add_child(flame)
	# the canteen: the rivals' table, the mother's table, her small table by the window (the old mage keeps the web's)
	_table(n, place("c_e2_tableRivals"), Vector2(1.6, 1.0), 0.0)
	_table(n, place("c_e2_tableParent"), Vector2(1.0, 1.4), 0.0)
	_table(n, place("c_e2_myTable"), Vector2(0.9, 0.9), 0.0)
	for id in DINERS.values():
		_stool(n, place(id))
	_stool(n, place("c_e2_table"))
	_stool(n, place("c_e2_sayaSeat"))
	# bowls and cups
	for t in [["c_e2_tableRivals", 0.45], ["c_e2_tableRivals", -0.45], ["c_e2_tableParent", 0.0], ["c_e2_tableOld", 0.0]]:
		var c := place(t[0])
		var top := 0.86 if t[0] == "c_e2_tableOld" else 0.78
		X.cyl(0.11, 0.07, 0.07, 10, "plaster", c + Vector3(t[1], top + 0.1, 0.18), n)
		X.cyl(0.04, 0.04, 0.1, 8, "wood", c + Vector3(t[1] + 0.2, top + 0.12, -0.15), n)
	# the notice on the west wall: a board and a pinned sheet
	var nb := place("c_e2_noticeBoard")
	var bn := Node3D.new()
	bn.position = Vector3(INN.x - 7.88, INN.y, nb.z)
	bn.rotation.y = PI / 2
	n.add_child(bn)
	X.box(Vector3(1.4, 1.0, 0.04), "darkwood", Vector3(0, 1.6, 0), bn)
	X.box(Vector3(0.62, 0.82, 0.01), "paper", Vector3(0.18, 1.6, 0.03), bn)
	X.box(Vector3(0.4, 0.3, 0.01), "cloth_b", Vector3(-0.42, 1.72, 0.03), bn)
	for c in [Vector2(-0.1, 1.98), Vector2(0.46, 1.98), Vector2(-0.1, 1.22), Vector2(0.46, 1.22)]:
		X.sphere(0.018, "red", Vector3(c.x, c.y, 0.045), bn)
	# the oil lamp over the tables (lit at dinner)
	X.cyl(0.005, 0.005, 1.2, 3, "iron", Vector3(INN.x - 4.5, INN.y + 4.6, INN.z + 5.0), n)
	X.sphere(0.12, "ember", Vector3(INN.x - 4.5, INN.y + 3.95, INN.z + 5.0), n)
	if float(G.quality.get("particles", 1.0)) >= 0.5:
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color(1.0, 0.74, 0.45)
		_lamp.omni_range = 11.0
		_lamp.light_energy = 1.1
		_lamp.position = Vector3(INN.x - 2.0, INN.y + 3.6, INN.z + 5.0)
		_lamp.visible = false
		n.add_child(_lamp)


func _table(n: Node3D, c: Vector3, sz: Vector2, yaw: float) -> void:
	var t := Node3D.new()
	t.position = c
	t.rotation.y = yaw
	n.add_child(t)
	X.box(Vector3(sz.x, 0.08, sz.y), "wood", Vector3(0, 0.74, 0), t)
	for sx in [-1, 1]:
		for sz2 in [-1, 1]:
			X.box(Vector3(0.08, 0.72, 0.08), "darkwood", Vector3(sx * (sz.x / 2 - 0.1), 0.36, sz2 * (sz.y / 2 - 0.1)), t)
	X.solid_box(Vector3(sz.x, 0.8, sz.y), c + Vector3(0, 0.4, 0), n, yaw)


func _stool(n: Node3D, c: Vector3) -> void:
	X.cyl(0.21, 0.19, 0.06, 10, "wood", c + Vector3(0, 0.44, 0), n)
	X.cyl(0.05, 0.07, 0.42, 6, "darkwood", c + Vector3(0, 0.21, 0), n)


# ---- people between scenes -----------------------------------------------------------------------------------------------

func _people() -> void:
	var C = G.sys("cast")
	if C == null:
		return
	if step in ["c_e2_dinner", "c_e2_notice"]:
		for id in DINERS:
			if hold.has(id):
				continue
			var npc = C.get_npc(id)
			if npc == null or npc.anchor == null:
				continue
			_sit_down(C, npc, DINERS[id])
	if step == "c_e2_breakfast" and not hold.has("saya"):
		var saya = C.get_npc("saya")
		if saya and saya.anchor != null:
			_sit_down(C, saya, "c_e2_sayaSeat")


func _sit_down(C, npc, seat: String) -> void:
	npc.pose = "sit"
	C.walk_pose(npc.id, place(seat) + Vector3(0, 0.06, 0), S.layer.face(seat))


func _wobble(id: String, anchor_id: String, amount: float) -> void:
	var C = G.sys("cast")
	if C == null:
		return
	# He practises over the stone; with somebody before him he comes down until they can look at each other.
	var P = X.player()
	var a := place(anchor_id)
	var met: bool = P != null and Vector2(P.pos.x - a.x, P.pos.z - a.z).length() < 7.0
	_low = move_toward(_low, 1.0 if met or S.dialogue.active else 0.0, get_process_delta_time() / 1.4)
	var low := smoothstep(0.0, 1.0, _low)
	var k := amount * lerpf(1.0, 0.24, low)
	var p := a + Vector3(sin(_t * 1.3) * 0.6 * k, lerpf(1.6, 0.42, low) + 0.35 * sin(_t * 2.7) * k, cos(_t * 0.9) * 0.4 * k)
	var yaw: float = S.layer.face(anchor_id)
	if P and met:
		yaw = lerp_angle(yaw, atan2(P.pos.x - p.x, P.pos.z - p.z), low)
	C.air_pose(id, p, yaw + 0.5 * sin(_t * 1.9) * k, true)


## ep2-04's hatch launch, every frame of c_e2_race (see HATCH_MAN). He waits inside, out of sight; when she comes near
## on her broom the lid rattles, bangs open and he pops up, then dashes on a line through the point where she will be
## (her course held). Closer than HATCH_BUMP at his pass knocks her broom aside; either way he calls back and flies on.
func _hatch_tick(dt: float) -> void:
	var C = G.sys("cast")
	var P = X.player()
	var ph := str(_hatch.get("phase", "gone"))
	if C == null or P == null or _hatch_top == Vector3.ZERO:
		return
	var npc = C.get_npc(HATCH_MAN)
	if ph == "gone":
		_hatch_hide(npc, true)     # also when his model has been built again (she had been far away meanwhile)
		return
	var lid := _hatch_lid if is_instance_valid(_hatch_lid) else null
	if ph == "":
		C.air_pose(HATCH_MAN, _hatch_top + Vector3(0, -2.4, 0), 0.0, false)
		_hatch_hide(npc, true)
		if P.on_broom and P.pos.distance_to(_hatch_top) < HATCH_NEAR and not S.dialogue.active and not S.busy:
			_hatch.phase = "rattle"
			_hatch.t = 0.0
			X.sfx("door_creak", _hatch_top, 0.8, 1.15)
		return
	_hatch.t = float(_hatch.t) + dt
	var t: float = _hatch.t
	match ph:
		"rattle":
			if lid:
				lid.rotation.x = -0.1 * absf(sin(t * 28.0))
			if t >= 0.45:
				_hatch.phase = "rise"
				_hatch.t = 0.0
				X.sfx("door_open", _hatch_top, 1.0, 1.25)
				X.sfx("whoosh", _hatch_top, 0.8, 0.9)
				X.coach("hatch.warn", {}, 1.4)
				_hatch_hide(npc, false)
		"rise":
			if lid:
				lid.rotation.x = -1.6 * minf(1.0, t / 0.1)
			var k := minf(1.0, t / 0.3)
			var p := _hatch_top + Vector3(0, -1.2 + 3.0 * (1.0 - (1.0 - k) * (1.0 - k)), 0)
			var toward: Vector3 = P.pos - _hatch_top
			C.air_pose(HATCH_MAN, p, atan2(toward.x, toward.z), true)
			if k >= 1.0:
				_hatch_aim(p, P)
		"cross":
			if lid and t > 0.8:
				lid.rotation.x = -1.6 * maxf(0.0, 1.0 - (t - 0.8) / 0.5)
			var dir: Vector3 = _hatch.dir
			var p: Vector3 = _hatch.from + dir * float(_hatch.spd) * t
			C.air_pose(HATCH_MAN, p, atan2(dir.x, dir.z), true)
			if hatch_result == "":
				if p.distance_to(P.pos) < HATCH_BUMP:
					_hatch_bump(P, dir)
				elif float(_hatch.spd) * t > float(_hatch.reach) + 2.5:
					hatch_result = "dodge"
					_hatch_say("dodge")
			if t > 3.0:
				_hatch.phase = "gone"
				_hatch_hide(npc, true)
				if lid:
					lid.rotation.x = 0.0


## His line: through her body where it will be when he gets there (her velocity held), not sooner than 0.9 s from now
## (her time to see it and swerve).
func _hatch_aim(from: Vector3, P) -> void:
	var her: Vector3 = P.pos + Vector3(0, 0.3, 0)
	var v: Vector3 = P.vel
	var r := her - from
	var a := v.dot(v) - HATCH_SPEED * HATCH_SPEED
	var b := 2.0 * r.dot(v)
	var c := r.dot(r)
	var t := 1.2
	var disc := b * b - 4.0 * a * c
	if absf(a) > 0.01 and disc >= 0.0:
		var t1 := (-b - sqrt(disc)) / (2.0 * a)
		var t2 := (-b + sqrt(disc)) / (2.0 * a)
		t = t1 if t1 > 0.0 and (t2 <= 0.0 or t1 < t2) else t2
		if t <= 0.0:
			t = 1.2
	t = clampf(t, 0.9, 2.0)
	var aim := her + v * t
	var reach := from.distance_to(aim)
	_hatch.from = from
	_hatch.dir = (aim - from).normalized() if reach > 0.1 else Vector3.FORWARD
	_hatch.spd = clampf(reach / t, 6.0, 22.0)
	_hatch.reach = reach
	_hatch.phase = "cross"
	_hatch.t = 0.0


## Clipped: her broom is shoved along his way and loses speed, a knock and a lift; she stays on.
func _hatch_bump(P, dir: Vector3) -> void:
	hatch_result = "bump"
	if P.on_broom and P.broom:
		var B = P.broom
		var right := Vector3(-cos(float(B.course)), 0.0, sin(float(B.course)))
		var side := 1.0 if dir.dot(right) >= 0.0 else -1.0
		B.strafe = float(B.strafe) + 7.0 * side
		B.speed = float(B.speed) * 0.45
		B.vy = float(B.vy) + 2.5
		B.bank = float(B.bank) + 0.5 * side
	var fx = G.sys("fx")
	if fx and fx.has_method("shake"):
		fx.shake(0.22, 0.3)
	X.sfx("hit_wood", P.pos, 0.8, 0.85)
	X.sfx("swish", P.pos, 0.7, 1.2)
	_hatch_say("bump")


func _hatch_say(kind: String) -> void:
	var ok := func(): return is_inside_tree() and step == "c_e2_race" and not S.dialogue.active
	X.coach("hatch." + kind, {}, 1.8)
	if await X.wait(ok, 1.7):
		X.bark(ok, "c_e2_hatch_" + kind)


func _hatch_hide(npc, hidden: bool) -> void:
	if npc != null and npc.holder != null and is_instance_valid(npc.holder):
		npc.holder.visible = not hidden


func _hover(id: String, i: int, at: String) -> void:
	var C = G.sys("cast")
	if C == null:
		return
	var P = X.player()
	var a := place(at)
	var to: Vector3 = (P.pos - a).slide(Vector3.UP) if P else Vector3.ZERO
	var near := to.length() < 16.0 and to.length() > 0.1
	if i == 0:
		# (as she comes up to them already: the first picture of the talk must not have one of them flying through its lens)
		var comes: bool = near and to.length() < 14.0 and absf(P.pos.y - a.y) < 5.0
		_line = move_toward(_line, 1.0 if comes or near and S.dialogue.active else 0.0, get_process_delta_time() / 0.9)
	var w := smoothstep(0.0, 1.0, _line)
	if w > 0.0:
		# they come up or down to her level to talk: nobody talks to the soles of somebody's boots
		var level := clampf(a.y, P.pos.y - 0.4, P.pos.y + 0.3)
		a.y = lerpf(a.y, maxf(level, S.ground(a.x, a.z, a.y + 1.0) + 0.5), w)
	var yaw: float = atan2(to.x, to.z) if near else S.layer.face(at)
	# the leader waits in place (she talks to him from her broom); the other two circle him
	if i == 0:
		C.air_pose(id, a + Vector3(0, lerpf(0.3, 0.05, w) * sin(_t * 1.6), 0), yaw, true)
		return
	var ph := _t * 0.8 + i * PI
	var p := a + Vector3(cos(ph) * 3.6, 0.8 + 0.4 * sin(_t * 1.6 + i), sin(ph) * 3.6)
	var turn := ph + PI
	if w > 0.0:
		# while they talk the two hang beside him, a little behind, and look at her: whoever speaks is there to be seen
		var side := to.normalized().cross(Vector3.UP) * (1.75 if i == 1 else -1.75)
		var post := a + side - to.normalized() * 0.55 + Vector3(0, (0.18 if i == 1 else -0.12) + 0.05 * sin(_t * 1.6 + i), 0)
		p = p.lerp(post, w)
		turn = lerp_angle(turn, atan2(P.pos.x - post.x, P.pos.z - post.z), w)
	C.air_pose(id, p, turn, true)

# ---- the town's days (ep2-10 … ep2-18) -----------------------------------------------------------------------------------

## The lesson's awnings on their street poles, the inn's kitchen hatch, the copyist's window balcony, a laundry balcony
## with lines across the street, the grand inn's roof terrace.
func _build_town(n: Node3D) -> void:
	_awnings.clear()
	for id in ["c_e2_awning1", "c_e2_awning2"]:
		var a := place(id)
		var foot := Vector3(a.x, 30.0, a.z)
		var pole: float = a.y - 30.0 + 0.2
		X.cyl(0.08, 0.1, pole, 6, "darkwood", foot + Vector3(0, pole * 0.5, 0), n)
		X.solid_cyl(0.1, pole, foot + Vector3(0, pole * 0.5, 0), n)
		var hinge := Node3D.new()
		hinge.position = Vector3(a.x, a.y + 0.2, a.z)
		n.add_child(hinge)
		for k in 5:
			var stripe := X.box(Vector3(0.52, 0.05, 1.8), "red" if k % 2 == 0 else "paper", Vector3(-1.04 + k * 0.52, 0, 0.6), hinge)
			stripe.rotation.x = 0.28
		_awnings.append({"node": hinge, "at": a, "give": 0.0})
	# the kitchen hatch in the inn's west wall, in the bay between two of its posts: the dark opening in its frame, a sill
	# with cups on it
	var kh := place("c_e2_kitchen") + Vector3(HATCH, 0, 0)
	X.box(Vector3(0.05, 1.0, 1.2), "darkwood", kh + Vector3(-0.025, 1.59, 0), n)
	for s in [-0.65, 0.65]:
		X.box(Vector3(0.12, 1.0, 0.1), "wood", kh + Vector3(-0.06, 1.59, s), n)
	X.box(Vector3(0.16, 0.1, 1.44), "wood", kh + Vector3(-0.08, 2.14, 0), n)
	X.box(Vector3(0.5, 0.08, 1.4), "wood", kh + Vector3(-0.25, 1.05, 0), n)
	X.solid_box(Vector3(0.5, 0.08, 1.4), kh + Vector3(-0.25, 1.05, 0), n)
	for k in 3:
		X.cyl(0.04, 0.035, 0.08, 8, "plaster", kh + Vector3(-0.26, 1.13, -0.4 + k * 0.4), n)
	# the copyist's balcony on a street wall: a slab on two struts, a railing, a desk with paper against the wall (built
	# facing +x, turned to the place's face; the wall is WALL behind the seat)
	var sb := place("c_e2_scribeSeat")
	var sg := _turned(n, sb, float(S.layer.face("c_e2_scribe")) - PI / 2.0)
	var deep := WALL + 0.85
	X.solid_box(Vector3(deep, 0.16, 2.4), sg.to_global(Vector3(0.85 - deep * 0.5, -0.08, 0)), n, sg.rotation.y)
	X.box(Vector3(deep, 0.16, 2.4), "stone", Vector3(0.85 - deep * 0.5, -0.08, 0), sg)
	for s in [-0.9, 0.9]:
		X.box(Vector3(1.75, 0.1, 0.12), "darkwood", Vector3(0.62 - WALL, -0.7, s), sg).rotation.z = 0.66
		X.box(Vector3(0.5, 0.72, 0.06), "wood", Vector3(0.34 - WALL, 0.36, s * 0.45), sg)
	_railing(2.4, 0.9, Vector3(0.8, 0, 0), PI / 2.0, sg)
	X.box(Vector3(0.6, 0.06, 1.0), "wood", Vector3(0.34 - WALL, 0.75, 0), sg)
	X.solid_box(Vector3(0.6, 0.78, 1.0), sg.to_global(Vector3(0.34 - WALL, 0.39, 0)), n, sg.rotation.y)
	X.box(Vector3(0.36, 0.01, 0.5), "paper", Vector3(0.34 - WALL, 0.785, 0.1), sg)
	# the laundry balcony and its lines across the street (shirts and a sheet on each; built facing -z, turned to the
	# place's face)
	var lb := place("c_e2_laundrySeat")
	var lg := _turned(n, lb, float(S.layer.face("c_e2_laundry")) - PI)
	X.solid_box(Vector3(2.6, 0.16, 1.6), lg.to_global(Vector3(0, -0.08, 0.1)), n, lg.rotation.y)
	X.box(Vector3(2.6, 0.16, 1.6), "stone", Vector3(0, -0.08, 0.1), lg)
	_railing(2.6, 0.8, Vector3(0, 0, -0.66), 0.0, lg)
	for k in 3:
		var y0 := 1.75 + 0.3 * k                       # (over the head of her who stands there)
		var a0 := Vector3(-3.0 + k * 3.0, y0, LAUNDRY_LINES[k][0])
		var b0 := Vector3(a0.x, y0 + 0.4, -LAUNDRY_LINES[k][1])
		var line := X.box(Vector3(0.02, 0.02, a0.distance_to(b0)), "paper", (a0 + b0) * 0.5, lg)
		line.look_at_from_position(lg.to_global((a0 + b0) * 0.5), lg.to_global(b0), Vector3.UP)
		for j in 4:                                    # the wash hangs along its line
			var c := a0.lerp(b0, 0.27 + j * 0.18) + Vector3(0, -0.45, 0)
			X.box(Vector3(0.04, 0.8 if j % 2 else 1.0, 0.7 if j % 2 else 1.1), ["cloth_b", "red", "plaster", "cloth"][(j + k) % 4], c, lg)
	# the grand inn's terrace: a table under a white cloth, two chairs
	var gt := place("c_e2_terrace")
	X.box(Vector3(1.2, 0.06, 1.2), "paper", Vector3(gt.x, gt.y + 0.76, gt.z), n)
	X.solid_box(Vector3(1.2, 0.79, 1.2), gt + Vector3(0, 0.395, 0), n)
	X.cyl(0.06, 0.08, 0.74, 6, "darkwood", Vector3(gt.x, gt.y + 0.37, gt.z), n)
	for c in [Vector3(-0.9, 0, 0.3), Vector3(0.9, 0, -0.3)]:
		X.box(Vector3(0.45, 0.06, 0.45), "wood", gt + c + Vector3(0, 0.46, 0), n)
		X.box(Vector3(0.45, 0.5, 0.05), "wood", gt + c + Vector3(0, 0.75, 0.22 * signf(c.x)), n)
		X.solid_box(Vector3(0.45, 1.0, 0.49), gt + c + Vector3(0, 0.5, 0), n)


## An iron railing `w` long and `h` high along x: its bars a hand apart, a rail at the foot and one on top (one draw).
func _railing(w: float, h: float, at: Vector3, yaw: float, parent: Node3D) -> void:
	var gaps := int(round(w / 0.15))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = gaps + 3
	for k in gaps + 1:
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(0.025, h, 0.025)), Vector3((float(k) / gaps - 0.5) * w, h * 0.5, 0)))
	for k in 2:
		mm.set_instance_transform(gaps + 1 + k, Transform3D(Basis.from_scale(Vector3(w + 0.05, 0.05, 0.05)), Vector3(0, h if k else 0.1, 0)))
	var o := MultiMeshInstance3D.new()
	o.multimesh = mm
	o.material_override = X.mat("iron")
	o.position = at
	o.rotation.y = yaw
	parent.add_child(o)


## A holder at `at` turned by `yaw` (props built in its frame).
func _turned(n: Node3D, at: Vector3, yaw: float) -> Node3D:
	var g := Node3D.new()
	n.add_child(g)
	g.position = at
	g.rotation.y = yaw
	return g


## The lesson's awning at `at` gives (a dip and back) when Saya bumps it.
func awning_give(at: Vector3) -> void:
	var best = null
	var bd := 1.0e9
	for a in _awnings:
		var d: float = (a.at as Vector3).distance_to(at)
		if d < bd:
			bd = d
			best = a
	if best != null and bd < 6.0:
		best.give = 1.0


## A scene's map target for the running step (the tray's delivery point); null hands it back to the step.
func tray_target(v) -> void:
	_target(v)


func _target(v) -> void:
	_tgt_on = v is Vector3
	if _tgt_on:
		_tgt[0] = v


## While flying, Saya is behind the player. Use the course, not the talk NPC, for every map and HUD.
func lesson_target(v, line := "") -> void:
	_lesson_line = line
	_target(v)
	var q = G.sys("quests")
	if q:
		q.refresh()


func live_objective(id: String) -> String:
	return _lesson_line if id == "c_e2_lesson" and id == step else ""


## Layer hook (chapter modules): the places the tracker points at for the step, or null for the step's own.
func targets(c):
	if c.step.id != step:
		return null
	if _tgt_on:
		return _tgt
	# Leave no marker while Saya catches up after the third landing.
	return [] if not _lesson_line.is_empty() else null

