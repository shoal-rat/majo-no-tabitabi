extends Node
## G.sys("trials") — the trials of the open country (docs/systems/trials.md):
##   ring courses  rc_coast 「海岬风环」 · rc_heart 「古树环线」 · rc_vale 「南谷环线」 (web wilds-rings.js; rings.gd)
##   page trials   pg_wind / thunder / fire / earth / water / ice 「残页试炼」: marker stone, mechanism seal, guardian (the
##                 combat system's guardians.gd), the page → spells.learn(el, 2) (web wilds-pages.js; pages.gd)
##   page lessons  「残页之课」 clash / parry at the first guardian, charge / fusion after the page (web page-lessons.js;
##                 page_lessons.gd)
## The web keeps these inside G.wilds; here they are a system of their own and the wilds system (stars, landmarks,
## puzzles) is asked through G.sys("wilds") for resolve_at / grant / is_found, with local fallbacks.
##
##   var T = G.sys("trials")
##   T.race_running -> String ("" when no course runs; web G.gameplay.raceRunning) · T.rings_running · T.ring_near(m)
##   T.rings (TrialRings: courses, ring(id, i), course(id), cancel()) · T.rings_journal()
##   T.pages (TrialPages: sites, get(id), state(id), phase(id), sight(id, o), answer(id), read(id, o), guardian(id))
##   T.page_notes() · T.page_places(region) · T.page_counts() · T.markers() · T.lessons.state()
## Events out: race:start {id} · race:finish {id, time, best, medal | aborted} · wilds:pageWon {id, el} ·
## wilds:page {id, el, knew} · page:lesson {id, how}. In: wilds:guardian · guardian:won · guardian:recede (combat).
## State: save.state.wilds.rings {id: {best, medal}} · save.state.wilds.pages {id: seen|open|won|read} ·
## flags.tier2_lessons.

var rings: TrialRings
var pages: TrialPages
var lessons: TrialLessons
var root: Node3D
var markers_dirty := true
var ready_ok := false
var _wd: Dictionary = {}

var race_running: String:
	get: return rings.running() if rings else ""
var rings_running: bool:
	get: return rings != null and rings.run != null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and pages:
		# Both a site and each individual candle own callbacks that capture
		# their runtime dictionary. Release those references with the owner.
		for site in pages.sites:
			for candle in site.get("candles", []):
				candle.erase("reactor")
			site.clear()
		if rings:
			rings.company = null    # it points back at the rings


func setup() -> void:
	_wd = G.data("wilds", {})
	if not (_wd is Dictionary):
		_wd = {}
	root = Node3D.new()
	root.name = "trials"
	(G.world_root if G.world_root else self).add_child(root)
	rings = TrialRings.new(self)
	pages = TrialPages.new(self)
	lessons = TrialLessons.new(self)
	if G.sys("world") == null:
		push_warning("[trials] no world: courses and sites are not built")
	else:
		rings.build(root)
		pages.build(root)
	ready_ok = true
	if G.params.has("trials-shots"):
		add_child(load("res://systems/trials/shots.gd").new())


func start(_loaded := false) -> void:
	_hook_wilds()
	if rings:
		rings.start()
	if pages:
		pages.start()
	if lessons:
		lessons.end()
	markers_dirty = true


func _process(dt: float) -> void:
	if not ready_ok:
		return
	var playing := _playing()
	rings.update(dt, playing)
	pages.update(dt, playing)
	lessons.update(dt)


func _playing() -> bool:
	var sv = G.sys("save")
	var P = G.sys("player")
	return G.mode == "play" and P != null and not P.dead and (sv == null or sv.started or G.params.has("trials"))


# ---- shared helpers (rings, pages, lessons) ---------------------------------------------------------------------------

func wd() -> Dictionary:
	return _wd


## save.state.wilds with the fields this system uses (web wstate()).
func wstate():
	var sv = G.sys("save")
	if sv == null or not (sv.state is Dictionary):
		return null
	var st: Dictionary = sv.state
	if not (st.get("wilds") is Dictionary):
		st["wilds"] = {}
	var w: Dictionary = st.wilds
	for k in ["rings", "pages"]:
		if not (w.get(k) is Dictionary):
			w[k] = {}
	return w


func flag(k: String) -> bool:
	var sv = G.sys("save")
	return sv != null and sv.has_method("flag") and sv.flag(k)


func set_flag(k: String, v = true) -> void:
	var sv = G.sys("save")
	if sv and sv.has_method("set_flag"):
		sv.set_flag(k, v)


func tt(k: String, args: Dictionary = {}) -> String:
	return G.t("gameplay.wilds." + k, args)


func toast(text: String, o: Dictionary = {}) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(text, o)


func toast_later(sec: float, text_fn: Callable, o: Dictionary = {}) -> void:
	get_tree().create_timer(sec, false).timeout.connect(func():
		var s = text_fn.call()
		if s is String and s != "":
			toast(s, o))


func sfx(name: String, o: Dictionary = {}) -> void:
	var a = G.sys("audio")
	if a:
		a.sfx(name, o)


func burst(name: String, at: Vector3, o: Dictionary = {}) -> void:
	var fx = G.sys("fx")
	if fx:
		fx.burst(name, at, o)


func player_pos() -> Vector3:
	var P = G.sys("player")
	return P.pos if P else Vector3.ZERO


func save_quiet() -> void:
	var sv = G.sys("save")
	if sv and sv.started and not sv.disabled:
		sv.write(true)


## Pay loot {dust, items: {id: n}} at pos: the wilds' grant when it exists (pickups), else straight into the inventory.
func pay(loot: Dictionary, pos: Vector3) -> void:
	var w = G.sys("wilds")
	if w and w.has_method("grant"):
		w.grant(loot, pos)
		return
	var sv = G.sys("save")
	if sv == null:
		return
	if int(loot.get("dust", 0)) > 0:
		sv.add_item("stardust", int(loot.dust))
	var items = loot.get("items", {})
	if items is Dictionary:
		for k in items:
			sv.add_item(str(k), int(items[k]))


## A landmark found (the wilds' discovery); without the wilds system every landmark counts as found.
func is_found(lm: String) -> bool:
	var w = G.sys("wilds")
	if w and w.has_method("is_found"):
		return bool(w.is_found(lm))
	return true


func lm_name(lm: String) -> String:
	var k := "gameplay.wilds.lm." + lm
	return G.t(k) if G.has_text(k) else lm


# ---- providers -------------------------------------------------------------------------------------------------------

var _via_wilds := false


## With the wilds system (r3-wilds) the map pins, the journal's ring records and its region places go through it
## (wilds.add_marker_source / ring_journal / page_places); without it the story asks this system's markers() itself.
func _hook_wilds() -> void:
	var w = G.sys("wilds")
	if w == null or _via_wilds:
		return
	if w.has_method("add_marker_source"):
		w.add_marker_source(_markers_into)
		_via_wilds = true
	if "ring_journal" in w:
		w.ring_journal = rings_journal
	if "page_places" in w:
		w.page_places = page_places


func _markers_into(out: Array) -> void:
	if rings:
		rings.markers(out)
	if pages:
		pages.markers(out)
	markers_dirty = false


## Map markers (story's map provider): ring starts of found landmarks, sighted page sites (none here once the wilds
## system takes them).
func markers() -> Array:
	var out: Array = []
	if not _via_wilds:
		_markers_into(out)
	return out


## Every pin of this system, whoever draws them (tests).
func all_markers() -> Array:
	var out: Array = []
	_markers_into(out)
	return out


func rings_journal() -> Array:
	return rings.journal() if rings else []


func ring_near(m: float) -> bool:
	return rings != null and rings.near(m)


func page_notes() -> Array:
	return pages.notes() if pages else []


func page_places(region: String) -> Array:
	return pages.places(region) if pages else []


func page_counts() -> Dictionary:
	return pages.counts() if pages else {"read": 0, "of": 0}


func stats() -> Dictionary:
	return {"courses": rings.courses.size() if rings else 0, "sites": pages.sites.size() if pages else 0,
		"running": race_running, "lesson": lessons.state() if lessons else null}
