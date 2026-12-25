extends Node
## onboarding — the journal's notes (旅途手记; web src/gameplay/onboarding.js): the rest of the onboarding, taught the way
## the open country teaches everything, in context, the first time it is needed, by doing. One beat at a time on the
## coach card: a short line in the voice of her travel journal and a task with {action} placeholders. Each beat
##   · shows only when its moment comes (ctx), never during dialogue, menus, story beats or another lesson set, and at
##     least GAP seconds after the last one;
##   · is ticked off by doing it (check / ev), before it is asked too (then it never shows), or times out (max);
##   · can be dismissed with {interact}; the setting hints = false turns them all off.
## Done beats live in flags.tip_<id> (no new save field). Events "onboarding:tip" {id, how: done | timeout | skip | known}.
##
##   G.sys("onboarding").add({id, ctx: Callable(s) -> bool, check?: Callable(s) -> bool, ev?: "name" | ["name", filter],
##       max, after?: [ids], shown_only?, calm?, key? (locale prefix, default "gameplay.tips.<id>"), flag?})
##   .state → {cur, t, gap, done}
## s = {play_t, walk_t, broom_t, broom_total, road_t, respawned, look_acc, cur, at}. Beats whose systems are absent
## (elements, combat, wilds) simply never come up. A card that a scene has cut short comes back for the rest of its time.
##
## A journal from before the land grew gets a page about it, once (addenda.gd).

const GAP := 20.0   # seconds between two cards (tests: --tipGap=n)
const AGAIN := 4.0  # a card that comes back stays at least this long
const Addenda := preload("res://systems/onboarding/addenda.gd")

const FLIGHT_LESSONS := ["broom_call", "broom_climb", "boost", "empty", "dive", "land", "rings"]

## Lessons tied to a live threat can still offer one line of help.
## Travel instructions wait until both hands are free.
const DEFENSE := ["heal", "earthwall", "conduct", "empty"]
var _danger_t := 0.0
var _compact := false
var beats: Array = []
const START := {"has_flown": false, "play_t": 0.0, "walk_t": 0.0, "broom_t": 0.0, "broom_total": 0.0, "road_t": 0.0, "respawned": false,
	"look_acc": 0.0, "gap_t": 8.0, "cur": null, "cur_t": 0.0, "skip": null, "scan_t": 0.0, "at": 0.0}
var s := START.duplicate()
var evs: Dictionary = {}
var seen: Dictionary = {}     # id → s a card has been up already
var addenda: Addenda


func setup() -> void:
	for b in _defaults():
		add(b)
	G.on("player:mount", func(_e):
		if not _flags().get("wind_first_landing", false):
			s.gap_t = 3.0
		s.has_flown = true
	)
	G.on("game:start", _start)
	G.on("player:respawn", func(_e): s.respawned = true)


## Completion lives in the save. Live key presses, the active coach and
## unfinished actions belong only to the journey that observed them.
func _start(event) -> void:
	addenda = Addenda.new()
	if not (event is Dictionary and event.get("loaded", false)):
		Addenda.begun()
	var ui = G.sys("ui")
	if ui:
		ui.coach({}, &"onboarding")
	var handle = s.skip
	s = START.duplicate()
	s.skip = handle
	_danger_t = 0.0
	_compact = false
	evs.clear()
	seen.clear()


## Count drags before the camera consumes them, in the same units as the
## existing 180-pixel touch_look lesson. UI gestures never enter this path.
func touch_look(delta: Vector2) -> void:
	if G.mode == "play" and s.look_acc <= 180.0:
		s.look_acc += absf(delta.x) + absf(delta.y)


# ---- helpers ------------------------------------------------------------------------------------------------------------

static func P():
	return G.sys("player")


static func _state() -> Dictionary:
	var sv = G.sys("save")
	return sv.state if sv else {}


static func _flags() -> Dictionary:
	var sv = G.sys("save")
	return sv.flags() if sv else {}


static func knows(el: String) -> bool:
	return int(_state().get("spells", {}).get(el, 0)) > 0


static func alt() -> float:
	var p = P()
	if p == null:
		return 0.0
	return p.pos.y - p.ground_y_at(p.pos.x, p.pos.z, p.pos.y + 1.0)


static func left() -> bool:
	var Q = G.sys("quests")
	return (Q != null and Q.is_done("apprentice")) or _flags().get("majo_named", false) == true


## a roof over her head (a house at home): no broom lesson indoors
static func roofed() -> bool:
	var p = P()
	if p == null or not p.has_method("ray"):
		return false
	var from: Vector3 = p.pos + Vector3(0, 1.7, 0)
	return not (p.ray(from, from + Vector3(0, 9, 0)) as Dictionary).is_empty()


## how many of the food the eat key would take now
static func _food() -> int:
	var c = G.sys("collect")
	return int(c.food.n) if c else 0


static func water_near(r: float) -> bool:
	var p = P()
	if p == null:
		return false
	for a in 8:
		if p.world_is_water(p.pos.x + cos(a * 0.785) * r, p.pos.z + sin(a * 0.785) * r):
			return true
	return false


static func burning_near(r: float) -> bool:
	var p = P()
	var E = G.sys("elements")
	if p == null or E == null or not E.has_method("is_burning_at"):
		return false
	for a in 8:
		if E.is_burning_at(p.pos.x + cos(a * 0.785) * r, p.pos.z + sin(a * 0.785) * r):
			return true
	return E.is_burning_at(p.pos.x, p.pos.z)


static func wet_foe() -> bool:
	var C = G.sys("combat")
	var p = P()
	if C == null or p == null:
		return false
	for e in C.get("enemies") if C.get("enemies") is Array else []:
		if not e.dead and float(e.status.get("wet", 0.0)) > 0.0 and e.pos.distance_to(p.pos) < 22.0:
			return true
	return false


static func in_combat() -> bool:
	var C = G.sys("combat")
	return C != null and C.get("in_combat") == true


## Opening a page of the grimoire. The world stands still under it, so the page itself has to tell (ui:page).
static func page(id: String) -> Array:
	return ["ui:page", func(e): return str(e.get("id", "")) == id]


static func _inv(id: String) -> int:
	var inv = _state().get("inventory", {})
	return int(inv.get(id, 0)) if inv is Dictionary else 0


static func _pages() -> int:
	var w = _state().get("wilds", {})
	var p = w.get("pages", {}) if w is Dictionary else {}
	return p.size() if p is Dictionary else 0


# ---- the beats (web BEATS) -----------------------------------------------------------------------------------------

func _defaults() -> Array:
	return [
		# on foot, around home
		{"id": "sprint", "ctx": func(st): return st.walk_t > 4.0 and P().state == "ground", "check": func(_st): return P().sprinting, "max": 14.0},
		# the broom (granted with the book)
		{"id": "broom_call", "ctx": func(st): return bool(_state().get("abilities", {}).get("broom", false)) and st.walk_t > 12.0 and not P().on_broom and not roofed(),
			"check": func(_st): return P().on_broom, "max": 16.0},
		# around home the broom only rises a few metres: count a climb from where the card appeared
		{"id": "broom_climb", "ctx": func(st): return P().on_broom and st.broom_t > 2.0,
			"check": func(st): return P().on_broom and st.cur != null and st.cur.id == "broom_climb" and alt() > st.at + 2.5, "max": 14.0, "after": ["broom_call"]},
		{"id": "boost", "ctx": func(st): return P().on_broom and st.broom_t > 8.0 and P().mana > P().max_mana * 0.4,
			"check": func(_st): return P().on_broom and P().broom.boosting, "max": 14.0, "after": ["broom_climb"]},
		{"id": "empty", "ctx": func(_st): return P().on_broom and P().mana < P().max_mana * 0.12, "max": 10.0},
		{"id": "dive", "ctx": func(_st): return P().on_broom and alt() > 24.0,
			"check": func(_st): return P().on_broom and P().vel.y < -6.0 and P().speed > 14.0, "max": 16.0, "after": ["boost"]},
		{"id": "land", "ctx": func(st): return P().on_broom and st.broom_t > 3.0, "check": func(_st): return not P().on_broom,
			"shown_only": true, "max": 14.0, "after": ["broom_call"]},
		# survival
		{"id": "heal", "ctx": func(_st): return not P().on_broom and P().hp < P().max_hp * 0.55 and _food() > 0, "ev": "player:healed", "max": 14.0},
		{"id": "respawn", "ctx": func(st): return st.respawned, "max": 10.0},
		# the spell kit outside fights
		{"id": "wheel", "ctx": func(_st): return ["wind", "water", "fire", "ice", "earth", "thunder"].filter(knows).size() >= 3, "ev": "spell:select", "max": 16.0},
		# element chemistry in the world
		{"id": "grassfire", "ctx": func(_st): return left() and burning_near(6.0), "max": 10.0},
		{"id": "fanfire", "ctx": func(_st): return knows("wind") and burning_near(14.0),
			"ev": ["element:combo", func(e): return str(e.get("id", "")) in ["fan", "fanfire"]], "max": 16.0, "after": ["grassfire"]},
		{"id": "freeze", "ctx": func(_st): return knows("ice") and left() and not P().on_broom and water_near(7.0),
			"ev": ["element:combo", func(e): return str(e.get("id", "")) in ["freeze", "icesheet"]], "max": 16.0},
		{"id": "conduct", "ctx": func(_st): return knows("thunder") and wet_foe(),
			"ev": ["element:combo", func(e): return str(e.get("id", "")) in ["conduct", "charged", "chargedfog"]], "max": 16.0},
		{"id": "earthwall", "ctx": func(_st): return knows("earth") and in_combat(),
			"ev": ["spell:cast", func(e): return str(e.get("caster", "")) == "player" and str(e.get("spell", "")) == "earth"], "max": 14.0},
		# the exploration loop
		{"id": "map", "ctx": func(st): return left() and st.road_t > 25.0, "ev": page("map"), "max": 14.0},
		{"id": "journal", "ctx": func(st): return left() and st.road_t > 120.0, "ev": page("journal"), "max": 14.0, "after": ["map"]},
		{"id": "pages", "ctx": func(st): return _flags().get("majo_named", false) == true and st.road_t > 200.0 and _pages() == 0,
			"check": func(_st): return _pages() > 0, "max": 11.0, "after": ["journal"]},
		{"id": "rings", "ctx": func(_st): return P().on_broom and _ring_near(), "check": func(_st): return _rings_running(), "max": 12.0},
		{"id": "shop", "ctx": func(_st): return _flags().get("majo_repaired", false) == true and _inv("stardust") >= 120, "max": 11.0},
		{"id": "wardrobe", "ctx": func(st): return _flags().get("majo_named", false) == true and st.road_t > 420.0,
			"ev": page("wardrobe"), "max": 14.0, "after": ["journal"]},
		# phones
		{"id": "touch_look", "ctx": func(st): return G.sys("input") != null and G.sys("input").get("touch") == true and st.play_t > 3.0, "check": func(st): return st.look_acc > 180.0, "max": 14.0},
	]


static func _ring_near() -> bool:
	var w = G.sys("trials")
	if w == null:
		w = G.sys("wilds")
	return w != null and w.has_method("ring_near") and w.ring_near(70.0)


static func _rings_running() -> bool:
	var w = G.sys("trials")
	if w == null:
		w = G.sys("wilds")
	return w != null and w.get("rings_running") == true


# ---- API ----------------------------------------------------------------------------------------------------------------

## Queue another system's first-use beat; false for a duplicate id.
func add(b: Dictionary) -> bool:
	if not b.has("id") or not (b.get("ctx") is Callable):
		return false
	for x in beats:
		if x.id == b.id:
			return false
	beats.append(b)
	_listen(b)
	return true


var state: Dictionary:
	get:
		var done: Array = []
		for b in beats:
			if _done(b):
				done.append(b.id)
		return {"cur": s.cur.id if s.cur else null, "t": snappedf(s.cur_t, 0.1), "gap": snappedf(s.gap_t, 0.1), "done": done}


static func _flag_of(b: Dictionary) -> String:
	return str(b.get("flag", "tip_" + str(b.id)))


static func _done(b: Dictionary) -> bool:
	return _flags().get(_flag_of(b), false) == true


func _listen(b: Dictionary) -> void:
	var ev = b.get("ev")
	if ev == null:
		return
	var nm: String = str(ev[0]) if ev is Array else str(ev)
	var filter = ev[1] if ev is Array and ev.size() > 1 else null
	var id: String = b.id
	G.on(nm, func(e):
		if filter == null or filter.call(e if e is Dictionary else {}):
			evs[id] = true
	)


func _mark(b: Dictionary, how: String) -> void:
	var sv = G.sys("save")
	if sv:
		sv.set_flag(_flag_of(b), true)
	G.emit("onboarding:tip", {"id": b.id, "how": how})


func _close(how: String) -> void:
	var b = s.cur
	if b == null:
		return
	_mark(b, how)
	var ui = G.sys("ui")
	if how == "done":
		if ui:
			ui.coach({"done": true, "hold": 1.6}, &"onboarding")
		var A = G.sys("audio")
		if A:
			A.sfx("ui_confirm", {"vol": 0.45})
	elif ui:
		ui.coach({}, &"onboarding")
	s.cur = null
	s.gap_t = 2.0 if b.id == "broom_call" else float(G.params.get("tipGap", GAP))


func _want() -> bool:
	var sv = G.sys("save")
	var hints = sv.setting("hints", true) if sv and sv.has_method("setting") else true
	return hints != false and str(G.params.get("lessons", "")) != "0"


# Keep interrupted lessons available when the player next has control of the broom.
static func _flight_paused(id: String) -> bool:
	if id not in ["broom_call", "land"] and P() and P().on_broom:
		var q = G.sys("quests")
		if (q and q.at("mages", "lake")) or (not _flags().get("wind_first_landing", false) and not _flags().get("tip_land", false)):
			return true
	if id not in FLIGHT_LESSONS:
		return false
	# how to put the broom away is no advice for one who flies after somebody
	var S = G.sys("story")
	var step = S.current() if S and id == "land" else null
	if step is Dictionary and step.get("kind") == "follow_trail" and step.get("broom", false):
		return true
	var p = P()
	# a word about steering the broom goes when she gets off it
	if p != null and not p.on_broom and id in ["broom_climb", "boost", "empty", "dive"]:
		return true
	var bells = G.sys("windbells")
	return p != null and (p.wind_landing or (bells != null and bells.locked_at(p.pos) >= 0))


func _busy() -> bool:
	if G.mode != "play":
		return true
	var S = G.sys("story")
	if S and (S.busy or S.dialogue.active or (S.spar and S.spar.lessons and S.spar.lessons.active)):
		return true
	if S:
		var step = S.current()
		if step is Dictionary and step.get("walk_together", false):
			return true
	var ui = G.sys("ui")
	if ui and (ui.talking or ui.is_open):
		return true
	var C = G.sys("combat")
	if C and (C.get("duel") or C.get("boss")):
		return true
	# a knot that has just come to her is shown in the same place
	var K = G.sys("knots")
	if K and K.showing():
		return true
	# a page of the old stones being taught (trials/page_lessons.gd) uses the same card
	var T = G.sys("trials")
	return T != null and T.lessons != null and T.lessons.L != null


## Somebody else has the card: a call in a chase, a task, a word on the road. A note, and the key that puts it away, give
## way and come back when it is quiet.
static func _called() -> bool:
	var ui = G.sys("ui")
	var card = ui.screens.get("coach") if ui else null
	return card != null and card.speaks()


func _pressure(dt: float) -> void:
	var combat = G.sys("combat")
	var input = G.sys("input")
	if (combat and (combat.in_combat or combat.lock_target != null)) or (input and
			(input.held("attack") or input.held("cast") or input.held("guard"))):
		_danger_t = 1.35
	else:
		_danger_t = maxf(0.0, _danger_t - dt)


func _process(dt: float) -> void:
	var sv = G.sys("save")
	var p = P()
	if sv == null or not sv.started or p == null or not (dt > 0.0):
		return
	if G.mode == "play":
		_pressure(dt)
		s.play_t += dt
		s.walk_t = s.walk_t + dt if p.state == "ground" and p.speed > 1.2 else maxf(0.0, s.walk_t - dt * 0.2)
		s.broom_t = s.broom_t + dt if p.on_broom else 0.0
		if p.on_broom:
			s.broom_total += dt
		elif s.has_flown and p.grounded and not _flags().get("wind_first_landing", false):
			sv.set_flag("wind_first_landing", true)
		if left():
			s.road_t += dt
	# things she already did tick themselves off, shown or not (twice a second)
	s.scan_t -= dt
	if s.scan_t <= 0.0:
		s.scan_t = 0.5
		for b in beats:
			if _done(b) or is_same(b, s.cur):
				continue
			if evs.has(b.id) or (b.get("check") is Callable and not b.get("shown_only", false) and G.mode == "play" and _safe(b.check)):
				_mark(b, "known")
	if addenda:
		addenda.tick(dt, s.cur == null and _danger_t <= 0.0 and not P().dead and not _busy() and not _rings_running())
	var cur = s.cur
	if cur:
		if _busy() or _called() or _flight_paused(cur.id) or (_danger_t > 0.0 and not _compact):
			var ui = G.sys("ui")
			if ui:
				ui.coach({}, &"onboarding")
			seen[cur.id] = s.cur_t
			s.cur = null
			s.gap_t = 0.6 if _danger_t > 0.0 else 4.0   # ask again after the interruption
			return
		s.cur_t += dt
		if evs.has(cur.id) or (cur.get("check") is Callable and _safe(cur.check)):
			_close("done")
			return
		if s.cur_t >= (minf(float(cur.max), 6.0) if _compact else float(cur.max)):
			_close("timeout" if cur.get("check") is Callable or cur.has("ev") else "done")
		return
	if not _want() or _busy() or (_danger_t <= 0.0 and _called()) or (addenda and Addenda.due()):
		return
	s.gap_t -= dt
	if s.gap_t > 0.0:
		return
	s.gap_t = 1.0   # look again in a second
	for n in beats:
		if _done(n) or not _after_done(n):
			continue
		if _danger_t > 0.0 and (n.get("calm", false) or n.id not in DEFENSE):
			continue
		if not _safe(n.ctx) or _flight_paused(n.id):
			continue
		_compact = _danger_t > 0.0
		s.cur = n
		# interrupted, it asks for the rest of its time only: scene after scene must not bring the same card for ever
		s.cur_t = maxf(0.0, minf(float(seen.get(n.id, 0.0)), float(n.max) - AGAIN))
		s.at = alt()
		var k: String = str(n.get("key", "gameplay.tips." + str(n.id)))
		var ui = G.sys("ui")
		var story = G.sys("story")
		if ui:
			var task := G.t(k + ".task")
			var words = story.fill(task) if story else task
			if _compact:
				ui.coach({"task": words, "compact": true}, &"onboarding")
			else:
				ui.coach({"who": G.t("gameplay.tips.who"), "line": G.t(k + ".line"), "task": words}, &"onboarding")
		if s.skip == null:
			var I = G.sys("interact")
			if I:
				# the lowest priority: any real interactable in reach wins the key
				s.skip = I.add({"get_pos": func(_o): return P().pos + Vector3(0, 1, 0), "radius": 3.0, "priority": -10, "broom": true,
					"enabled": func(): return s.cur != null and not _compact and _danger_t <= 0.0, "prompt": func(): return G.t("gameplay.tips.skip"),
					"on_interact": func(): _close("skip")})
		return


func _after_done(n: Dictionary) -> bool:
	for a in n.get("after", []):
		for d in beats:
			if d.id == a and not _done(d):
				return false
	return true


func _safe(f: Callable) -> bool:
	if not f.is_valid():
		return false
	# a condition may return null (a system not up yet) or an object: bool(null) is not a constructor in Godot 4
	var r = f.call(s)
	if r is bool:
		return r
	if r is int or r is float:
		return r != 0
	return r != null
