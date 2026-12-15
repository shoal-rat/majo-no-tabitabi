extends Node
## ep1_stage — chapter one's client scenes (docs/story/scripts/ep1-0N.md; EXPANSION.md §4): the props they stand on,
## the playable tasks (a wind band at a light thing, the weathervane, listening at the fountain, the butterfly trail,
## five geckos, greens by the sketchbook, the back-pounding rhythm, the drill), the corsage on her chest and the
## chapter's story vars. The scenes (ep1_01.gd … ep1_04.gd, `static func play(S, step, ok)`) drive it; nothing here owns
## quest state. Text only through locale keys (data/locales_client/story_ep1.json).
##
##   var B = load("res://systems/story/client/ep1_stage.gd").of(S)   # the one stage (a child of the story layer)
##   B.reset(step_id, restore) · B.tick(dt) · B.targets(c) → [Vector3] | null · B.handles(id) · await B.play(step, ok)
##   B.lget(var) · B.lset(var, v) · B.ladd(var, n)   (K6 vars ep1_*, defaults data/story/ep1/ledger.json, saved in
##   state.story.ledger: the kit's own ledger once it lands)
##   B.prop(name) → Node3D (built once) · B.place(id) → Vector3 · await B.say(id, opts) · B.coach(o) · B.day(n)
##   await B.wind_task(ok, o) · await B.precise_task(ok, o) (K2) · await B.vane_task(ok) · await B.listen_task(ok) · await B.trail_task(ok)
##   await B.gecko_task(ok) · await B.greens_task(ok) · await B.rhythm_task(ok) · await B.drill_task(ok)
##   await B.logs_task(ok)
## Fail forward (EXPANSION §1.3): every precise task hints after 3 misses and widens after 5.

const Props := preload("res://systems/story/client/ep1_props.gd")
const Year := preload("res://systems/story/client/ep1_year.gd")
const Night := preload("res://systems/story/client/ep1_night.gd")

const NAME := "ep1_stage"
const LEDGER_DEFAULT := {"ep1_boast": "time", "ep1_scorch": false, "ep1_refused": "never", "ep1_jars": 0,
	"ep1_goHome": 0, "ep1_endured": 0, "ep1_protests": 0, "ep1_back": "odd", "ep1_corsage": false}
## the client steps this chapter plays (scene per card)
const SCENES := {"ep1_01": ["c_e1_results", "c_e1_pinwheel", "c_e1_dinner", "c_e1_room", "c_e1_tea"],
	"ep1_02": ["c_e1_herbs", "c_e1_vane", "c_e1_gossip"],
	"ep1_03": ["c_e1_butterflies", "request", "chores"],
	"ep1_04": ["c_e1_day1", "c_e1_logs", "c_e1_day4", "c_e1_geckos", "c_e1_day9", "c_e1_spider", "c_e1_day15",
		"c_e1_greens", "c_e1_day22", "c_e1_day29"],
	"ep1_05": ["c_e1_clap", "c_e1_breakdown", "c_e1_hearth", "c_e1_cook"],
	"ep1_06": ["c_e1_spring", "c_e1_summer", "c_e1_autumn", "c_e1_winter", "c_e1_chase"],
	"ep1_07": ["c_e1_turn", "c_e1_glade"],
	"ep1_08": ["c_e1_home", "c_e1_mirror", "c_e1_door", "c_e1_roadPin"],
	"ep1_09": ["c_e1_night", "c_e1_nightSky"]}
const HOT_R := 3.0
## who sits (or kneels) where at a step: [[id, pose]]; applied once their actor is up
const POSES := {"c_e1_dinner": [["mother", "sit"], ["father", "sit"]], "c_e1_tea": [["mother", "sit"]],
	"c_e1_butterflies": [["fran", "sit_ground"]], "request": [["fran", "sit_ground"]],
	"chores": [["fran", "sit"]],
	"c_e1_logs": [["fran", "sit"]], "c_e1_geckos": [["fran", "sit"]],
	"c_e1_day1": [["fran", "sit"]], "c_e1_day4": [["fran", "sit"]], "c_e1_day9": [["fran", "sit"]],
	"c_e1_day15": [["fran", "sit"]], "c_e1_day22": [["fran", "sit"]],
	"c_e1_hearth": [["fran", "sit"]], "c_e1_weeds": [["fran", "sit"]],
	"c_e1_cook": [["fran", "sit"]], "c_e1_kettle": [["fran", "sit"]], "c_e1_stove": [["fran", "sit"]], "c_e1_winter": [["fran", "sit"]],
	"c_e1_theory1": [["fran", "sit"]], "c_e1_theory2": [["fran", "sit"]], "c_e1_theory3": [["fran", "sit"]],
	"c_e1_theory4": [["fran", "sit"]], "c_e1_theory5": [["fran", "sit"]], "c_e1_theory6": [["fran", "sit"]],
	"c_e1_eave": [["fran", "sit"]], "c_e1_night": [["fran", "sit"]], "c_e1_nightSky": [["fran", "sit_ground"]],
	"c_e1_home": [["mother", "sit"], ["father", "sit"]],
	"c_e1_pack": [["mother", "sit"], ["father", "sit"]]}
## the child is a child: her model (a recolour) at this size
const CHILD_SCALE := 0.8

signal gusted(kind: String)       # "ok" | "strong" | "weak" | "abort"
signal tapped                     # the rhythm's {interact}
signal stepped(dt: float)         # a prop update, or -1 on cancellation

var driven := false   # the layer drives this module (hook A): no self-ticking
var S
var props: Props
var year: Year                    # ep1-05 … ep1-08 (ep1_year.gd)
var night: Night                  # ep1-09 (ep1_night.gd)
var key := ""                     # the step the beats are set for
var session := -1
const Jar := preload("res://systems/story/client/gecko_hunt.gd")
var hunt: Jar
var _leaf_hint := ""
var task := ""                    # the running task ("" = none)
var tasks_done := 0

var _prec := {"on": false, "id": "", "t": 0.0}   # a K2 precision prop task (precise_task)
var _wind := {"on": false, "pos": Vector3.ZERO, "get": Callable(), "a": 3.0, "b": 8.0, "r": 1.4, "dir_to": null, "dot": 0.0}
var _hot: Array = []              # interact handles of the current step
var _bark_t := 0.0
var _barked := {}
var _vane := {"on": false, "a": 0.0, "w": 0.0, "hold": 0.0, "count": 0.0, "resets": 0, "in": false, "need": 5.0, "tol": 0.42}
var _listen := {"on": false, "i": 0, "t": 0.0, "stop": 0.0, "stops": 0, "cast_t": -9.0, "lines": []}
var _rests: Array = []
var _trail := {"on": false, "i": 0, "t": 0.0, "scatter": 0, "regather": 0.0, "from": Vector3.ZERO, "to": Vector3.ZERO, "cast_t": -9.0}
var _rhythm := {"on": false, "t": 0.0, "n": 0, "good": 0, "period": 0.72}
var _clock := 0.0
var _want_poses: Array = []
var _pose_t := 0.0


## The one stage: the layer's own (once it loads chapter stage scripts), else made here as the layer's child.
static func of(story) -> Node:
	var parent: Node = story.layer if story and story.get("layer") else story
	if parent and parent.has_method("module"):
		var m = parent.module("ep1")
		if m is Node:
			return m
	var st = parent.get("stages") if parent else null
	if st is Array:
		for n in st:
			if n is Node and n.name == NAME:
				return n
	var b = parent.get_node_or_null(NAME) if parent else null
	if b == null:
		b = load("res://systems/story/client/ep1_stage.gd").new(story)
		parent.add_child(b)
	return b


func _init(story) -> void:
	S = story
	name = NAME
	props = Props.new(self)
	year = Year.new(self)
	night = Night.new(self)


func _ready() -> void:
	add_child(props)
	add_child(year)
	add_child(night)
	G.on("spell:cast", _on_spell)
	G.on("element:applied", _on_applied)
	G.on("kit:miss", _on_kit_miss)
	G.on("prop:rattled", _on_prop.bind("ok"))
	G.on("prop:toppled", _on_prop.bind("strong"))
	reset(S.current_id() if S else "", true)


# ---- the story vars (K6 stand-in: state.story.ep1, defaults filled in) -------------------------------------------------

func _kit_ledger():
	var kit = S.layer.get("kit") if S and S.layer else null
	return kit.get("ledger") if kit is Object else null


func lget(v: String):
	var kl = _kit_ledger()
	if kl and kl.has_method("get_var"):
		return kl.get_var(v)
	var ss: Dictionary = S.story_state() if S else {}
	var d = ss.get("ledger")
	if d is Dictionary and d.has(v):
		return d[v]
	return LEDGER_DEFAULT.get(v)


func lset(v: String, value) -> void:
	var kl = _kit_ledger()
	if kl and kl.has_method("set_var"):
		kl.set_var(v, value)
		return
	var ss: Dictionary = S.story_state()
	if not (ss.get("ledger") is Dictionary):
		ss["ledger"] = {}
	ss.ledger[v] = value
	G.emit("ledger:set", {"var": v, "value": value})


func ladd(v: String, n := 1) -> void:
	lset(v, int(lget(v)) + n)


## Every var with its value (dialogue {vars: …}).
func lall() -> Dictionary:
	var kl = _kit_ledger()
	if kl and kl.has_method("all"):
		return kl.all()
	var out := LEDGER_DEFAULT.duplicate()
	for k in LEDGER_DEFAULT:
		out[k] = lget(k)
	return out


# ---- hook-A shape (the layer forwards these once it has a chapter hook; until then the scenes call reset) --------------

func handles(id: String) -> bool:
	for k in SCENES:
		if SCENES[k].has(id):
			return true
	return false


func play(step: Dictionary, ok: Callable) -> void:
	var id := str(step.get("id", ""))
	for k in SCENES:
		if SCENES[k].has(id):
			await load("res://systems/story/client/%s.gd" % k).play(S, step, ok)
			return


## Set the props for a step (on every step change, and on start / load with restore = true).
func reset(id: String, restore := false) -> void:
	if S and session != S.session:
		session = S.session
		abort()
	var began := id != key and not restore
	key = id
	_leaf_hint = ""
	if key == "c_e1_pinwheel":
		coach({})
	props.show_for(id)
	year.reset(id, restore)
	night.reset(id, restore)
	_hotspots(id)
	if began:
		_card(id)
	_want_poses = POSES.get(id, [])
	_pose_t = 0.0
	_barked.clear()


func abort() -> void:
	var cam = G.sys("camera")
	if is_instance_valid(cam):
		cam.end_glance()
	task = ""
	if hunt:
		props.garden.stop()
		hunt = null
	_wind.on = false
	_prec.on = false
	_vane.on = false
	_listen.on = false
	_trail.on = false
	_rhythm.on = false
	stepped.emit(-1.0)
	gusted.emit("abort")
	tapped.emit()
	coach({})


func live_objective(id: String) -> String:
	if key == id and id == "c_e1_herbs" and task == "wind":
		return G.t("story.ep1.task.jar")
	if key == id and id == "c_e1_room":
		return G.t("story.ep1.task.page" if task == "wind" else "story.ep1.task.window")
	if key == id and id in ["c_e1_pinwheel", "c_e1_roadPin"]:
		if props._pin.loose:
			return G.t("story.ep1.task.pinRecall" if props._pin.floor_time >= props._pin.RECALL else "story.ep1.task.pinLost")
		if _wind.on:
			return G.t("story.ep1.task.pinRange")
	return ""


func targets(c):
	# A shopkeeper's pin through the jar or the dial covers the lesson.
	# Keep the location on the compass but track the actual prop.
	if c.step.id == key and key == "c_e1_herbs" and task == "wind" and props.jar:
		return [props.at("jar")]
	if hunt and not hunt.book.is_empty() and key == Jar.STEP and c.step.id == key:
		return hunt.targets()
	# A return trip to the first clearing is especially misleading once
	# the cloud has long since left it. Track the insects, never the finish.
	if _trail.on and c.step.id == "c_e1_butterflies" and key == c.step.id:
		return [props._cloud.pos]
	if c.step.id == "c_e1_room" and c.step.id == key and props.page_floating():
		return [props.page.global_position]
	if props._pin.loose and c.step.id == key:
		return [props._pin.landing]
	return null


## Until the layer drives its chapter stages (reset / tick), the stage ticks itself; never both.
func _process(dt: float) -> void:
	if driven:
		return
	var st = S.layer.get("stages") if S and S.layer else null
	if st is Array and st.has(self):
		return
	tick(dt)


func tick(dt: float) -> void:
	if S == null:
		return
	_clock += dt
	if session != S.session:
		reset(S.current_id(), true)
	elif not S.busy and S.current_id() != key:
		reset(S.current_id(), false)
	props.tick(dt)
	if key == Jar.STEP and not S.busy and G.mode == "play" and S.current_id() == key:
		var record = S.vars()
		if record is Dictionary and record.get(Jar.JAR) is Dictionary:
			S.interact() # load back into the hunt, even far away from the table
	if key == "c_e1_room" and _wind.on and props.page_floating():
		_leaf_prompt()
	if key == "c_e1_herbs" and _wind.on and G.mode == "play" and not props.jar_busy():
		_jar_prompt()
	stepped.emit(dt)
	year.tick(dt)
	night.tick(dt)
	_pose_t -= dt
	if _pose_t <= 0.0:
		_pose_t = 0.5
		_poses()
	if key == "c_e1_walkHome":
		_barks(dt)
	if _vane.on:
		_vane_tick(dt)
	if _listen.on:
		_listen_tick(dt)
	if _trail.on:
		_trail_tick(dt)


func _poses() -> void:
	var C = G.sys("cast")
	if C == null:
		return
	for row in _want_poses:
		var n = C.get_npc(row[0])
		if n and str(n.pose) != str(row[1]):
			n.pose = row[1]        # the cast plays a member's pose loop itself
	var c = C.get_npc("c_e1_child")
	if c and c.get("actor") is Node3D and absf((c.actor as Node3D).scale.x - CHILD_SCALE) > 0.01:
		(c.actor as Node3D).scale = Vector3.ONE * CHILD_SCALE


# ---- small helpers -----------------------------------------------------------------------------------------------------

func place(id: String) -> Vector3:
	return S.anchor(id) if S else Vector3.ZERO


func P():
	return G.sys("player")


func say(id: String, opts := {}) -> Dictionary:
	var o: Dictionary = opts.duplicate()
	if not o.has("vars"):
		o["vars"] = lall()   # {ep1_*} placeholders and the ledger conditions
	return await S.dialogue.play(id, o)


func coach(o: Dictionary) -> void:
	var ui = G.sys("ui")
	if ui and ui.has_method("coach"):
		ui.coach(o)


func task_card(task_key: String, n := -1, of := -1, line := "") -> void:
	var o := {"task": G.t(task_key)}
	if n >= 0:
		o["n"] = n
		o["of"] = of
	if line != "":
		o["line"] = line
	coach(o)


func toast(text: String, dur := 2.4) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(text, {"dur": dur})


func burst(p: Vector3, c: Color, k := 0.5) -> void:
	if S and S.scenes:
		S.scenes.burst(p, c, k)


func sfx(id: String) -> void:
	var A = G.sys("audio")
	if A and A.has_method("sfx") and (not A.has_method("has") or A.has(id)):
		A.sfx(id, {})


## Wait for an animation without trapping a static scene in a timer or
## SceneTree await when a player leaves halfway through the lesson.
func hold(sec: float, ok: Callable) -> bool:
	while sec > 0.0 and ok.call():
		var dt: float = await stepped
		if dt < 0.0:
			return false
		sec -= dt
	return ok.call()


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


## A step's calendar card (its `card` row) when it begins, until K7's kit.time shows it itself.
func _card(id: String) -> void:
	var kit = S.layer.get("kit") if S and S.layer else null
	if kit is Object and kit.get("time") != null:
		return
	var st = S.current() if S else null
	if not (st is Dictionary) or str(st.get("id", "")) != id or not (st.get("card") is Dictionary):
		return
	var c: Dictionary = st.card
	var ui = G.sys("ui")
	if ui == null:
		return
	var title := G.t(str(c.text)) if c.has("text") else G.t("story.ep1.day.%d" % int(c.get("day", 0)))
	ui.banner(title, G.t("story.ep1.calendar"))


func _on_applied(p) -> void:
	if p is Dictionary and G.mode == "play":
		year.on_applied(p)


## The theory answers (kit cast_at steps): a wrong element counts in ep1_theory.
func _on_kit_miss(e) -> void:
	if e is Dictionary and str(e.get("step", "")).begins_with("c_e1_theory"):
		ladd("ep1_theory")


## Fran's calendar (K7 stand-in until kit.time.card): the day's card over a short black cut (the hour is the step's).
func day(n: int) -> void:
	var kit = S.layer.get("kit") if S and S.layer else null
	var kt = kit.get("time") if kit is Object else null
	if kt and kt.has_method("card"):
		await kt.card({"day": n, "of": 30, "text": "story.ep1.calendar"})
		return
	var ui = G.sys("ui")
	if ui and ui.has_method("fade"):
		ui.fade(1.0, 0.4, Color.BLACK)
	await wait(0.45)
	if ui:
		ui.banner(G.t("story.ep1.day.%d" % n), G.t("story.ep1.calendar"))
	await wait(1.2)
	if ui and ui.has_method("fade"):
		ui.fade(0.0, 0.8, Color.BLACK)
	await wait(0.6)


## A short black cut (dishes cleared, the night passes); with an hour, the sky changes under it.
func fade_cut(dur := 0.6, hour_name := "") -> void:
	var ui = G.sys("ui")
	if ui and ui.has_method("fade"):
		ui.fade(1.0, 0.45, Color.BLACK)
	await wait(0.5)
	if hour_name != "" and S.beats and S.beats.has_method("hour"):
		S.beats.hour(hour_name, false)
	await wait(dur)
	if ui and ui.has_method("fade"):
		ui.fade(0.0, 0.8, Color.BLACK)
	await wait(0.5)


## A held shot toward a point (the camera eases there from behind her, holds, and lets go).
func look_at(target: Vector3, sec := 2.5) -> void:
	var cam = G.sys("camera")
	var p = P()
	if cam == null or p == null or not cam.has_method("cinematic"):
		await wait(sec)
		return
	var from: Vector3 = p.pos + Vector3(0, 1.6, 0)
	var d := target - from
	d.y = 0.0
	var back := -d.normalized() * 2.6 if d.length() > 0.1 else Vector3(0, 0, 2.6)
	cam.cinematic(from + back + Vector3(0, 0.5, 0), target, 1.2)
	await wait(sec)
	if cam.has_method("release"):
		cam.release()


func hour(hour_name: String, fade := true) -> void:
	if S.beats and S.beats.has_method("hour"):
		if S.beats.hour(hour_name, fade) and fade:
			await wait(1.4)


## The yaw that faces from a point toward another (the cast's convention: +z at 0).
func face_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


## Cut from conversation to the next subject. Do not pan or bind input
## after control returns, and leave moving players' bearings untouched.
func frame_exit(point: Vector3, angle: float) -> void:
	var p = P()
	var cam = G.sys("camera")
	var inp = G.sys("input")
	if p == null or cam == null or p.on_broom or cam.free_fly or cam.track != null or cam.rig != null:
		return
	if inp and (inp.held("forward") or inp.held("back") or inp.held("left") or inp.held("right")):
		return
	cam.set_behind(face_to(p.pos, point))
	cam.pitch = angle
	cam.snap()


## A wind task: the small wind in her hand (she knows it from the book on; nothing selected yet → wind).
func ready_wind() -> void:
	var sp = G.sys("spells")
	if sp and sp.selected == null and sp.knows("wind"):
		sp.select("wind")


## Is she hurrying (sprinting, on the broom, in the air)? Sneaking is plain walking.
func hurrying() -> bool:
	var p = P()
	if p == null:
		return false
	return p.on_broom or p.sprinting or p.state == "glide" or (not p.grounded and p.state == "air")


# ---- hotspots per step (optional looks at her window; the pinwheel head; the gecko catches; plants) ---------------------

func _hotspots(id: String) -> void:
	for h in _hot:
		if h and h.has_method("remove"):
			h.remove()
	_hot.clear()
	if id == "c_e1_room":
		hot(func(): return props.at("scorch"), "story.prompt.c_e1_scorch",
			func(): _look("c_e1_scorch", "ep1_scorch", "scorch"), HOT_R, _shutter.bind(1.0))
		hot(func(): return props.at("notice"), "story.prompt.c_e1_notice",
			func(): _look("c_e1_notice", "", "notice"), HOT_R, _shutter.bind(-1.0))


## Depth is not intent. The projecting shutters used to win even directly
## in front of the shelf, and the optional lines remained live mid-cast.
func _shutter(side: float) -> bool:
	return not S.busy and props.window.to_local(P().pos).x * side > 0.608


## Leave a good player's aim alone. If the conversation ends facing
## the ground or the wrong shop, reveal the high shelf above the reticle.
func present_shelf() -> void:
	var camera = G.sys("camera")
	if camera == null or camera.cam == null or P() == null:
		return
	var point: Vector3 = props.at("jar")
	var v: Vector3 = point - P().pos
	var yaw := face_to(P().pos, point) + PI
	var tilt := atan2(v.y - 1.42, maxf(0.1, Vector2(v.x, v.z).length()))
	if absf(angle_difference(camera.yaw, yaw)) < 0.21 and absf(tilt - camera.pitch) < 0.27:
		return
	frame_exit(point, clampf(tilt - 0.19, 0.055, 0.39))


# Use the same reach in the preview and the cast. Her hand can travel
# half a metre between an idle pose and raising the wand. Keep the real
# spell ray for accuracy, without punishing a pose change with a broken jar.
func _jar_reach(point: Vector3) -> float:
	return point.distance_to(P().pos + Vector3.UP * 1.2)


func _jar_prompt() -> void:
	var sp = G.sys("spells")
	var p = P()
	if not sp or not p or not props.jar:
		return
	var point: Vector3 = props.at("jar")
	var d: Vector3 = point - sp.hand_pos()
	var dir: Vector3 = sp.aim.dir
	var along := d.dot(dir)
	var reach := _jar_reach(point)
	var tip := "jarReady"
	if sp.selected != "wind":
		tip = "jarWind"
	elif props.stall.to_local(p.pos).x < 0.36:
		tip = "jarFront"
	elif reach < float(_wind.a):
		tip = "jarBack"
	elif reach > float(_wind.b):
		tip = "jarNear"
	elif along < 0.0 or (d - dir * along).length_squared() > _wind.r * _wind.r:
		tip = "jarAim"
	if _leaf_hint != tip:
		_leaf_hint = tip
		task_card("story.ep1.task." + tip)


func _leaf_prompt() -> void:
	var v: Vector3 = P().pos - props.page.global_position
	v.y = 0.0
	var out: Vector3 = props.window.global_basis.z
	var key_hint := "pageNear"
	if v.dot(out) < 1.8:
		key_hint = "pageBehind"
	elif v.length_squared() > 49.0:
		key_hint = "pageFar"
	else:
		var camera = G.sys("camera")
		if camera and camera.cam and (camera.cam.global_basis.z.dot(out) < 0.87
				or not camera.cam.is_position_in_frustum(props.page.global_position)):
			key_hint = "pageTurn"
	if _leaf_hint != key_hint:
		_leaf_hint = key_hint
		task_card("story.ep1.task." + key_hint)


## An interact hotspot (play mode only): pos_fn() → Vector3 | null, prompt key, fire().
func hot(pos_fn: Callable, prompt_key: String, fire: Callable, r := HOT_R, enabled := Callable()) -> Variant:
	var I = G.sys("interact")
	if I == null:
		return null
	var h = I.add({"get_pos": func(_o): return pos_fn.call(), "radius": r, "priority": 8,
		"enabled": func(): return (not enabled.is_valid() or enabled.call()) and pos_fn.call() != null,
		"prompt": func(): return G.t(prompt_key), "on_interact": fire})
	_hot.append(h)
	return h


## A one-off interact (pick something up, sit down): → true once pressed, false when the journey moved on.
func wait_interact(pos_fn: Callable, prompt_key: String, ok: Callable, r := 2.0) -> bool:
	var hit := {"on": false}
	var h = hot(pos_fn, prompt_key, func(): hit.on = true, r)
	while not hit.on:
		await get_tree().process_frame
		if not ok.call():
			break
	if h and h.has_method("remove"):
		h.remove()
	_hot.erase(h)
	return hit.on


## A missed lesson must always be recoverable from the child, even if a
## moving platform, a changed collision tile or a save interrupts a throw.
func recover_pin(ok: Callable) -> bool:
	var q = G.sys("quests")
	var pin = props._pin
	props.pin_snap(last_dir())
	task_card("story.ep1.task.pinLost")
	q.refresh()
	while pin.fly >= 0.0 and ok.call():
		var dt: float = await stepped
		if dt < 0.0:
			return false
	if not ok.call():
		return false
	var fx = G.sys("fx")
	if fx:
		fx.ring(pin.landing, {"color": Color("ffd87d"), "radius": 0.68, "width": 0.038, "dur": 0.63})
		fx.burst("pickup", pin.landing, {"scale": 0.63})
	sfx("pickup")
	var state := {"got": false}
	var take := func(): state.got = true
	var landed := func(): return pin.landing if pin.loose and pin.fly < 0.0 else null
	var near = hot(landed, "story.prompt.c_e1_pickHead", take, 2.2)
	var recall = null
	while ok.call() and not state.got:
		if recall == null and pin.floor_time >= pin.RECALL:
			recall = hot(func(): return pin.stick.global_position, "story.prompt.c_e1_recall", take, 2.35)
			task_card("story.ep1.task.pinRecall")
			q.refresh()
		var dt: float = await stepped
		if dt < 0.0:
			break
	for h in [near, recall]:
		if h:
			h.remove()
			_hot.erase(h)
	if not ok.call():
		return false
	props.pin_fix()
	task_card("story.ep1.task.pinReady")
	q.refresh()
	if not await hold(pin.RETURN, ok):
		return false
	sfx("ui_confirm")
	if fx:
		fx.burst("pickup", pin.head.global_position, {"scale": 0.34})
	return true


## The direction of her last spell (flat), for the props a gust throws.
func last_dir() -> Vector3:
	return props._last_cast.dir


func _look(dlg: String, ledger_key: String, subject: String) -> void:
	if S.dialogue.active or G.mode != "play":
		return
	if ledger_key != "":
		lset(ledger_key, true)
	await say(dlg, {"insert": props.close_up(subject)})


# ---- ep1-01: the barks on the way home -----------------------------------------------------------------------------

func _barks(dt: float) -> void:
	_bark_t -= dt
	if _bark_t > 0.0:
		return
	_bark_t = 0.25
	var C = G.sys("cast")
	var p = P()
	if C == null or p == null or S.dialogue.active:
		return
	for who in ["c_e1_baker", "c_e1_gardener"]:
		if _barked.has(who):
			continue
		var at = C.pos_of(who)
		if at is Vector3 and Vector2(at.x - p.pos.x, at.z - p.pos.z).length() < 6.0:
			_barked[who] = true
			_bark_lines("story.dlg.client.c_e1_bark" + ("Baker" if who == "c_e1_baker" else "Gardener"))
			return


## Barks are captions on the coach card: they never stop her.
func _bark_lines(k: String) -> void:
	var lines = G.raw(k)
	if not (lines is Array):
		return
	var ses: int = S.session
	for ln in lines:
		if ses != S.session or key != "c_e1_walkHome":
			return
		coach({"who": str(ln.who), "line": str(ln.text)})
		await wait(1.6 + str(ln.text).length() * 0.09)
	if ses == S.session and key == "c_e1_walkHome":
		coach({})


# ---- the wind band: a light thing that a gust from the right distance moves, a close gust overdoes, a far one barely
# touches. Strength is distance: the small wind spends itself as it travels. ------------------------------------------------

## o: {get: Callable → Vector3, a, b (band, m), r (aim radius, m), wide: [a, b] after 5 misses, task: locale key,
##     hint: dialogue id (after 3 misses), dir_to: Vector3 | null (the gust must also head toward it: dot ≥ dot),
##     on: Callable(kind, misses) → bool (true = done; may await)}
## → true when done, false when the journey moved on.
func wind_task(ok: Callable, o: Dictionary) -> bool:
	task = "wind"
	ready_wind()
	var misses := 0
	var hinted := false
	var wide := false
	_wind.get = o.get("get")
	_wind.a = float(o.get("a", 3.0))
	_wind.b = float(o.get("b", 8.0))
	_wind.r = float(o.get("r", 1.4))
	_wind.dir_to = o.get("dir_to")
	_wind.dot = float(o.get("dot", 0.4))
	_wind.on = true
	task_card(str(o.get("task", "story.ep1.task.wind")))
	while true:
		var kind: String = await gusted
		if kind == "abort" or not ok.call():
			_wind.on = false
			return false
		_wind.on = false
		var done: bool = await o.on.call(kind, misses)
		if not ok.call():
			return false
		if done:
			break
		if kind != "ok":
			misses += 1
		if misses >= 3 and not hinted and str(o.get("hint", "")) != "":
			hinted = true
			await say("c_e1_jarFar" if key == "c_e1_herbs" and kind == "weak" else str(o.hint))
			if not ok.call():
				return false
		if misses >= 5 and not wide and o.get("wide") is Array:
			wide = true
			_wind.a = float(o.wide[0])
			_wind.b = float(o.wide[1])
			_wind.r *= 1.4
		_wind.on = true
		_leaf_hint = ""
		task_card(str(o.get("task", "story.ep1.task.wind")))
	_wind.on = false
	task = ""
	coach({})
	return true


## The kit's props (K2 precision props among them), or null before the kit is up.
func kit_props():
	var kit = S.layer.get("kit") if S and S.layer else null
	return kit.get("props") if kit is Object else null


## A K2 precision prop as a scene task (data/story/ep1/props.json `precision`; the kit judges every gust of her wind):
## prop:rattled → on("ok"), prop:toppled → on("strong"), a soft gust → on("weak"); on(kind, misses) → done. Casts
## that miss the prop are not misses. Fran's hint after 3 misses, the kit's wider tolerance after 5 (props.widen).
func precise_task(ok: Callable, o: Dictionary) -> bool:
	var KP = kit_props()
	var id := str(o.get("prop", ""))
	if KP == null or KP.precise(id) == null:
		push_warning("[ep1] precision prop %s is not up" % id)
		return ok.call()
	task = "wind"
	ready_wind()
	var misses := 0
	var hinted := false
	var wide := false
	var rows: Array = KP.gusts(id)
	_prec.t = float(rows[-1].t) if rows.size() else -1.0
	_prec.id = id
	_prec.on = true
	task_card(str(o.get("task", "story.ep1.task.wind")))
	while true:
		var kind: String = await gusted
		if kind == "abort" or not ok.call():
			_prec.on = false
			KP.widen(id, false)
			return false
		_prec.on = false
		var done: bool = await o.on.call(kind, misses)
		if not ok.call():
			KP.widen(id, false)
			return false
		if done:
			break
		if kind != "ok":
			misses += 1
		if misses >= 3 and not hinted and str(o.get("hint", "")) != "":
			hinted = true
			await say(str(o.hint))
			if not ok.call():
				KP.widen(id, false)
				return false
		if misses >= 5 and not wide:
			wide = true
			KP.widen(id, true)
		_prec.on = true
		task_card(str(o.get("task", "story.ep1.task.wind")))
	_prec.on = false
	KP.widen(id, false)
	task = ""
	coach({})
	return true


func _on_prop(p, kind: String) -> void:
	if _prec.on and p is Dictionary and str(p.get("id", "")) == str(_prec.id):
		gusted.emit(kind)


## After her wind cast (deferred, so the kit has taken the gust): a soft gust on the task's prop is a miss.
func _prec_soft() -> void:
	var KP = kit_props()
	if not _prec.on or KP == null:
		return
	var rows: Array = KP.gusts(str(_prec.id))
	if rows.is_empty() or float(rows[-1].t) <= float(_prec.t):
		return
	_prec.t = float(rows[-1].t)
	if str(rows[-1].verdict) == "soft":
		gusted.emit("weak")


func _on_spell(p) -> void:
	if not (p is Dictionary) or G.mode != "play":
		return
	var who = p.get("caster")
	if p.get("failed", false) or not ((who is String and who == "player") or is_same(who, P())):
		return
	var at: Vector3 = p.get("pos", Vector3.ZERO)
	_listen.cast_t = _clock
	_trail.cast_t = _clock
	_trail["cast_at"] = at
	props.on_cast(p)
	year.on_cast(p)
	if str(p.get("spell", "")) != "wind":
		return
	if _prec.on:
		_prec_soft.call_deferred()
	var dir: Vector3 = (p.get("dir", Vector3.FORWARD) as Vector3).normalized()
	if props.linen:
		props.linen.wind(at, dir)
	if key == "request" and not S.busy and props.linen and props.linen.catches(at, dir, P()):
		_lift_linen.call_deferred(session)
	if _vane.on:
		_vane_gust(at, dir)
	if _wind.on and _wind.get is Callable and _wind.get.is_valid():
		var t = _wind.get.call()
		if not (t is Vector3):
			return
		var c: Vector3 = t - at
		var along := c.dot(dir)
		if along < 0.0 or along > 30.0 or (c - dir * along).length() > float(_wind.r):
			return
		if _wind.dir_to is Vector3:
			var want: Vector3 = (_wind.dir_to as Vector3) - t
			want.y = 0.0
			var d2 := Vector3(dir.x, 0.0, dir.z)
			if want.length() > 0.01 and d2.length() > 0.01 and d2.normalized().dot(want.normalized()) < float(_wind.dot):
				gusted.emit("weak")
				return
		var reach := _jar_reach(t) if key == "c_e1_herbs" and P() != null else along
		gusted.emit("strong" if reach < float(_wind.a) else ("weak" if reach > float(_wind.b) else "ok"))


func _lift_linen(ses: int) -> void:
	if ses == S.session and not S.busy and S.current_id() == "request" and G.mode == "play":
		S.interact()


# ---- ep1-02: the weathervane (it points into the wind; a gust is wind from where she stands; the west breeze swings it
# back once her gust has passed) ------------------------------------------------------------------------------------------

const VANE_NORTH := PI         # yaw of the beak toward -z (the hills north of town)
const VANE_WEST := -PI / 2.0   # the breeze's yaw (from the west: the beak points -x)

func vane_task(ok: Callable) -> bool:
	task = "vane"
	ready_wind()
	_vane.a = VANE_WEST
	_vane.w = 0.0
	_vane.hold = 0.0
	_vane.count = 0.0
	_vane.resets = 0
	_vane["in"] = false
	_vane.need = 5.0
	_vane.tol = 0.42
	_vane.on = true
	task_card("story.ep1.task.vane")
	var hinted := false
	while _vane.on:
		await get_tree().process_frame
		if not ok.call():
			_vane.on = false
			return false
		if int(_vane.resets) >= 3 and not hinted:
			hinted = true
			_vane.on = false
			await say("c_e1_vaneHint")
			if not ok.call():
				return false
			_vane.on = true
		if int(_vane.resets) >= 5 and float(_vane.need) > 3.0:
			_vane.need = 3.0
			_vane.tol = 0.75
		if float(_vane.count) >= float(_vane.need):
			_vane.on = false
	task = ""
	coach({})
	return true


func _vane_gust(at: Vector3, dir: Vector3) -> void:
	var piv = props.at("vane")
	if not (piv is Vector3):
		return
	var c: Vector3 = (piv as Vector3) - at
	var along := c.dot(dir)
	if along < 0.0 or along > 30.0 or (c - dir * along).length() > 3.0:
		return
	# the beak turns into the wind: toward where the gust came from
	_vane.a = atan2(-dir.x, -dir.z)
	_vane.hold = 1.1
	burst(piv, Color("d6f2e6"), 0.35)


func _vane_tick(dt: float) -> void:
	if float(_vane.hold) > 0.0:
		_vane.hold = float(_vane.hold) - dt
	else:
		# the breeze takes it back to the west in about a second and a half
		var d := wrapf(VANE_WEST - float(_vane.a), -PI, PI)
		_vane.a = float(_vane.a) + d * minf(1.0, dt * 2.2)
	props.set_vane(float(_vane.a))
	var inside := absf(wrapf(float(_vane.a) - VANE_NORTH, -PI, PI)) < float(_vane.tol)
	if inside:
		var before := int(_vane.count)
		_vane.count = float(_vane.count) + dt
		if int(_vane.count) != before or not _vane["in"]:
			task_card("story.ep1.task.vane", -1, -1, G.t("story.ep1.count", {"n": str(int(_vane.count) + 1)}))
	elif _vane["in"]:
		_vane.count = 0.0
		_vane.resets = int(_vane.resets) + 1
		task_card("story.ep1.task.vane")
	_vane["in"] = inside


# ---- ep1-02: listening at the fountain --------------------------------------------------------------------------------

func listen_task(ok: Callable) -> bool:
	task = "listen"
	var lines: Array = []
	var raw = G.raw("story.ep1.gossip")
	for ln in (raw if raw is Array else []):
		if ln is Dictionary and (str(ln.get("if", "")) == "" or (str(ln.if) == "c_e1_jarBroken" and int(lget("ep1_jars")) > 0)):
			lines.append(ln)
	_listen.lines = lines
	_listen.i = 0
	_listen.t = 0.0
	_listen.stop = 0.0
	_listen.stops = 0
	_listen.on = true
	task_card("story.ep1.task.listen")
	while _listen.on:
		await get_tree().process_frame
		if not ok.call():
			_listen.on = false
			return false
		if float(_listen.stop) > 0.0 and not _listen.get("said", false):
			_listen["said"] = true
			await say("c_e1_gossipStop%d" % (int(_listen.stops) % 2))
			if not ok.call():
				return false
	task = ""
	coach({})
	return true


func _listen_tick(dt: float) -> void:
	var p = P()
	var f = place("c_e1_fountain")
	if p == null:
		return
	var d := Vector2(p.pos.x - f.x, p.pos.z - f.z).length()
	if float(_listen.stop) > 0.0:
		# they stopped: they start again from the top once she has stood back a few seconds
		if d > 2.6 and not hurrying() and not S.dialogue.active:
			_listen.stop = float(_listen.stop) - dt
			if float(_listen.stop) <= 0.0:
				_listen.i = 0
				_listen.t = 0.0
				_listen["said"] = false
		return
	var rude := d < 3.0 or (d < 9.0 and hurrying()) or (_clock - float(_listen.cast_t) < 0.2 and d < 12.0)
	if rude and int(_listen.i) > 0:
		_listen.stop = 3.0
		_listen.stops = int(_listen.stops) + 1
		_listen["said"] = false
		coach({"task": G.t("story.ep1.task.listen")})
		return
	if d > 7.0:
		coach({"task": G.t("story.ep1.task.listen")})
		return
	var lines: Array = _listen.lines
	var i := int(_listen.i)
	if i >= lines.size():
		_listen.on = false
		return
	if float(_listen.t) <= 0.0:
		coach({"who": str(lines[i].who), "line": str(lines[i].text), "task": G.t("story.ep1.task.listen")})
	_listen.t = float(_listen.t) + dt
	if float(_listen.t) > 1.8 + str(lines[i].text).length() * 0.1:
		_listen.i = i + 1
		_listen.t = 0.0


# ---- ep1-03: the butterfly trail ---------------------------------------------------------------------------------------

func trail_task(ok: Callable) -> bool:
	task = "trail"
	_trail.i = 0
	_trail.t = 1.0
	_trail.scatter = 0
	_trail.regather = 0.0
	_rests = props.trail()
	if _rests.is_empty():
		task = ""
		return true
	_trail.from = _rests[0]
	_trail.to = _rests[0]
	_trail.on = true
	# The player may have approached from town, the hill or even behind
	# the tree. Leave the line looking down the first flight exactly once.
	if _rests.size() > 1:
		frame_exit(_rests[1], -0.15)
	task_card("story.ep1.task.follow")
	var said := 0
	while _trail.on:
		var dt: float = await stepped
		if dt < 0.0 or not ok.call():
			_trail.on = false
			return false
		var sc := int(_trail.scatter)
		if sc >= 1 and said < 1:
			said = 1
			await say("c_e1_scatter1")
		elif sc >= 3 and said < 3:
			said = 3
			await say("c_e1_scatterHint")
		if not ok.call():
			return false
	task = ""
	coach({})
	return true


func _trail_tick(dt: float) -> void:
	var rests := _rests
	var p = P()
	if p == null or rests.is_empty():
		return
	var i := int(_trail.i)
	_trail.t = minf(1.0, float(_trail.t) + dt / 2.4)
	var cur: Vector3 = (_trail.from as Vector3).lerp(_trail.to, smoothstep(0.0, 1.0, float(_trail.t)))
	props.set_cloud(cur, float(_trail.t) < 1.0 or float(_trail.regather) > 0.0)
	if float(_trail.regather) > 0.0:
		_trail.regather = float(_trail.regather) - dt
		return
	if float(_trail.t) < 1.0:
		return
	var d := Vector2(p.pos.x - cur.x, p.pos.z - cur.z).length()
	var cast_near: bool = _clock - float(_trail.cast_t) < 0.2 and _trail.has("cast_at") and (_trail.cast_at as Vector3).distance_to(cur) < 8.0
	if d < 8.0 and (hurrying() or cast_near) and int(_trail.scatter) < 5:
		# scattered: up and settle a few metres on, along the trail, within five seconds
		_trail.scatter = int(_trail.scatter) + 1
		var nxt: Vector3 = rests[mini(i + 1, rests.size() - 1)]
		var on := cur + (nxt - cur).normalized() * minf(5.0, cur.distance_to(nxt) * 0.5) if cur.distance_to(nxt) > 0.5 else cur
		_trail.from = cur + Vector3(0, 2.5, 0)
		_trail.to = on
		_trail.t = 0.0
		_trail.regather = 4.0
		props.scatter_fx(cur)
		return
	if d < 4.0:
		if i + 1 >= rests.size():
			_trail.on = false
			return
		_trail.i = i + 1
		_trail.from = cur
		_trail.to = rests[i + 1]
		_trail.t = 0.0


# ---- ep1-04: geckos ---------------------------------------------------------------------------------------------------

func gecko_task(ok: Callable) -> bool:
	task = "geckos"
	hunt = Jar.new(self)
	var session_hunt := hunt
	var success := await session_hunt.play(ok)
	if hunt == session_hunt:
		hunt = null
		props.garden.stop()
		_hotspots("")
		task = ""
		coach({})
	return success


func field_note() -> Dictionary:
	return hunt.note() if hunt and task == "geckos" else {}


func request_clue() -> void:
	if hunt and task == "geckos":
		hunt.ask()


# ---- ep1-04: greens by the sketchbook ----------------------------------------------------------------------------------

func greens_task(ok: Callable) -> bool:
	task = "greens"
	var got := 0
	var pick := {"k": ""}
	props.greens_reset()
	for k in props.plant_ids():
		var id: String = k
		hot(func(): return props.plant_pos(id) if props.plant_there(id) else null, "story.prompt.c_e1_plant",
			func(): pick.k = id, 1.6)
	task_card("story.ep1.task.greens", 0, 3)
	while got < 3:
		await get_tree().process_frame
		if not ok.call():
			return false
		if str(pick.k) == "":
			continue
		var id: String = pick.k
		pick.k = ""
		var r: Dictionary = await say("c_e1_plant_" + id)
		if not ok.call():
			return false
		if int(r.get("choice", 1)) != 0:
			continue
		await say("c_e1_pick_" + id)
		if not ok.call():
			return false
		if props.plant_edible(id):
			props.plant_pick(id)
			got += 1
			task_card("story.ep1.task.greens", got, 3)
	_hotspots("")
	task = ""
	coach({})
	return true


# ---- ep1-04: the back-pounding rhythm (any rhythm is accepted) ------------------------------------------------------------

func rhythm_task(ok: Callable) -> bool:
	task = "rhythm"
	_rhythm.t = 0.0
	_rhythm.n = 0
	_rhythm.good = 0
	_rhythm.on = true
	hot(func(): return place("c_e1_porch"), "story.ep1.task.back", func(): _tap(), 3.2)
	task_card("story.ep1.task.back", 0, 8)
	while int(_rhythm.n) < 8:
		await tapped
		if not ok.call() or not _rhythm.on:
			_rhythm.on = false
			return false
	_rhythm.on = false
	_hotspots("")
	lset("ep1_back", "good" if int(_rhythm.good) >= 6 else "odd")
	task = ""
	coach({})
	return true


func _tap() -> void:
	if not _rhythm.on:
		return
	var per: float = _rhythm.period
	var phase := fposmod(_clock, per)
	if minf(phase, per - phase) < 0.16:
		_rhythm.good = int(_rhythm.good) + 1
	_rhythm.n = int(_rhythm.n) + 1
	props.thump()
	task_card("story.ep1.task.back", int(_rhythm.n), 8)
	tapped.emit()


## 0..1 pulse of Fran's humming (the coach card and the bench read it)
func hum_pulse() -> float:
	var per: float = _rhythm.period
	var phase := fposmod(_clock, per) / per
	return maxf(0.0, 1.0 - minf(phase, 1.0 - phase) * 5.0)


# ---- ep1-04: the drill (wind at four marked branches) ---------------------------------------------------------------------

func drill_task(ok: Callable, on_cut: Callable) -> bool:
	task = "drill"
	ready_wind()
	props.trunk_reset()
	var cut := 0
	var misses := 0
	var hinted := false
	task_card("story.ep1.task.drill", 0, 4)
	while cut < 4:
		_wind.get = func(): return props.branch_aimed()
		_wind.a = 2.5
		_wind.b = 10.0 if misses < 5 else 15.0
		_wind.r = 0.9 if misses < 5 else 1.3
		_wind.dir_to = null
		_wind.on = true
		var kind: String = await gusted
		_wind.on = false
		if kind == "abort" or not ok.call():
			return false
		var b: int = props.branch_hit()
		if b < 0 or kind == "weak":
			misses += 1
			if b >= 0:
				props.branch_shake(b)
		else:
			props.branch_cut(b, kind == "strong")
			if kind == "strong":
				misses += 1
			else:
				misses = 0
			cut += 1
			task_card("story.ep1.task.drill", cut, 4)
			await on_cut.call(cut)
			if not ok.call():
				return false
		if misses >= 3 and not hinted:
			hinted = true
			await say("c_e1_drillHint")
			if not ok.call():
				return false
	task = ""
	coach({})
	return true


# ---- ep1-04: the woodpile (the star thread: three pieces tied into one stack) --------------------------------------------

func logs_task(ok: Callable) -> bool:
	task = "logs"
	var C = G.sys("craft")
	var site := place("c_e1_woodpile")
	var last := ""
	var last_count := -1
	var check := 0.0
	var best := 0
	while C != null:
		if check <= 0.0:
			check = 0.2
			best = 0
			for part in C.parts_near(site, 16.0):
				var count := int(C.assembly_of(part).size())
				if count > 1:
					best = maxi(best, count)
			if best >= 3:
				break
		var label := "woodBegin"
		if C.mode == "aim":
			label = "woodLift" if C.aimed else "woodAim"
		elif C.mode == "hold":
			label = "woodTie" if C.ready_to_tie else "woodMove"
		if last != label or best != last_count:
			last = label
			last_count = best
			task_card("story.ep1.task.logs", best, 3, S.fill(G.t("story.ep1.task." + label)))
		var dt: float = await stepped
		if dt < 0.0 or not ok.call():
			return false
		check -= dt
	task = ""
	coach({})
	return true
