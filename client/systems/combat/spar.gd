class_name CombatSpar
extends RefCounted
## Fran's spar bouts (web src/story/fran-spar.js): the story's evaluation of episode one (mode "story", gentle, the
## lessons of the story's spar_lessons.gd run inside it) and the recollection from the trial ground (mode "recall": a
## fourth movement, tighter openings, more answers, her bolts ×0.8, beams and fusions). The story keeps the outcome
## (franResult / practiceBouts / toast / banner / spar:end / hp+mana given back); combat runs the fight:
##   await C.start_spar({mode: "story" | "recall", fran: Actor | Node3D | null (her story actor; null → combat builds
##     her), pos: arena centre (anchor franTrial), log: {hits fired blocked reflected dodged taken attempts} (updated in
##     place), lessons: object | null, hold: Callable -> bool, duel: Dictionary | null (the story's bout: phase hp stage
##     pattern mirrored into it), test_win: true | "break" | "yield" | "hold"})
##   → "break" (her hp to 0) | "yield" (the heroine worn down to her damage floor) | "hold" (Fran weathered the whole
##     performance) | "" (stopped: C.stop_spar(), C.clear(), a second start while one runs)
## Movements, each a cycle rest → windup (a chalk circle at her wand: read it) → the spell → opening:
##   0 读杖尖    single stardust bolts; a fresh guard sends them back at her
##   1 星尘乱舞  (hp ≤ 70 | 380 or 6 | 5 casts) on her broom: fan, star-fall, bubbles, frost seal; the answer to the
##               spell she gathers scatters it (a long opening); she meets spells mid-air and shields against barrages
##   2 流星掠空  (hp ≤ 30 | 240 or 12 | 16 casts) circling the clearing: dives that rake the ground, volleys; wind throws
##               her off the broom; her landing after a dive is an opening
##   3 星河终章  (recall only, hp ≤ 110 or 30 casts) two or three spells chained, shorter wind-ups
## Recall: from movement 2 every 4th spell is a beam (catch it with the guard, win the 对波: a long opening); a fusion
## (info.fusion) throws her off her rhythm. Outside an opening she bats spells aside (a graze); an opening is worth its
## budget and no more. Fran is a Foe (type "fran_spar", FRAN_DEF): C.hit reaches her, her hits are taken in
## def.on_damage_filter and it returns 0 — no numbers, combo, poise or knockback (in the web she was an elements
## reactor, not a combat foe). Events: spar:phase {phase}, spar:broken {pattern}, spar:tumble.

const MODES := {
	"story": {"max": 105.0, "phaseAt": [INF, 70.0, 30.0], "castAt": [INF, 6.0, 12.0], "hold": 20.0, "budget": [13.0, 14.0, 16.0],
		"bonus": 5.0, "dmg": 0.6, "counter": 0.45, "ccd": 3.2, "gcd": 4.0, "rest": 6.0, "open": 1.0, "windup": 1.0, "last": 2,
		"beam": false, "fusion": false},
	"recall": {"max": 480.0, "phaseAt": [INF, 380.0, 240.0, 110.0], "castAt": [INF, 5.0, 16.0, 30.0], "hold": 90.0,
		"budget": [10.0, 11.0, 12.0, 10.0], "bonus": 3.0, "dmg": 0.8, "counter": 0.65, "ccd": 2.2, "gcd": 2.6, "rest": 3.0,
		"open": 0.75, "windup": 0.85, "last": 3, "beam": true, "fusion": true},
}
const CYCLE := [["bolt"], ["fan", "rain", "bubbles", "frost"], ["dive", "volley", "dive", "rain"],
	[["fan", "dive"], ["rain", "volley", "frost"], ["bubbles", "dive", "fan"], ["volley", "rain"]]]
const ANSWERS := {"fan": ["wind"], "rain": ["wind", "earth"], "bubbles": ["fire", "thunder"], "frost": ["fire"], "dive": ["wind"],
	"volley": ["wind", "ice"]}
## wind-up / opening seconds per pattern ([movement 0, later] for the bolt)
const WINDUP := {"bolt": [1.24, 0.83], "fan": 0.95, "rain": 1.0, "bubbles": 0.9, "frost": 0.8, "dive": 0.75, "beam": 1.3, "volley": 0.8}
const OPEN := {"bolt": [1.55, 1.8], "fan": 1.8, "rain": 1.7, "bubbles": 2.0, "frost": 1.9, "dive": 2.2, "beam": 3.0, "volley": 1.5}
const COLORS := [Color("e2b974"), Color("b89de3"), Color("9ed0dd")]
const BOLT_EL := ["wind", "ice", "water"]
const SAY_CALL := {"reflected": true, "clashed": true}   # her own moments: callouts; the rest are words over Fran
const LOG_KEYS := ["hits", "fired", "blocked", "reflected", "dodged", "taken", "attempts"]
const FRAN_ASSET := "char_fran"
const FRAN_PATH := "res://assets/web/models/journey/fran.glb"
const HEIGHT := 1.85
const RADIUS := 0.63

var C
var active := false
var d = null                 # the running bout (Dictionary) or null
var last = null              # {result, campaign, phase, remaining, …log} of the last bout that ended with a result
var fran: Foe = null
var base := Vector3.ZERO
var serial := 0

var _results: Dictionary = {}   # bout id -> result (start() awaits its own)
var _hooked := false
var _lessons = null
var _hold := Callable()
var _mirror = null            # the story's bout dictionary (phase hp stage pattern written into it)
var _proxy = null             # the lessons' lock proxy (a C.lock_extras entry with fran: true)
var _cast = null              # the story cast when it carries Fran (it places her and her broom: air_pose)
var _actor = null             # her Actor (gestures, broom pose)
var _wand = null
var _broom: Node3D            # our broom (only when no cast carries her)
var _air := false
var _floor_set := false
var _floor_before = null
var _floor_cb = null
var _reactor = null
var _guard = null             # her shield (fx shell handle) or null
var _test_win = null
var _aim := Vector3.ZERO
const Astrolabe = preload("res://systems/combat/astrolabe.gd")
var _circle: Astrolabe


func _init(c) -> void:
	C = c


## tests / the story: {hits, fired, …log, phase, remaining, stage, pattern} | null
var stats:
	get:
		if d == null:
			return null
		var s: Dictionary = d.log.duplicate()
		s.merge({"phase": d.phase, "remaining": d.hp, "stage": d.stage, "pattern": d.pattern}, true)
		return s


# ---- start / stop -------------------------------------------------------------------------------------------------------

## Fran's spar (see the header). Awaitable; returns break | yield | hold, or "" when stopped.
func start(o: Dictionary = {}) -> String:
	var P = C.player
	if d != null or P == null:
		return ""
	_hook()
	var story: bool = str(o.get("mode", "story")) != "recall"
	var M: Dictionary = MODES.story if story else MODES.recall
	base = o.pos if o.get("pos") is Vector3 else P.pos
	var log: Dictionary = o.log if o.get("log") is Dictionary else {}
	for k in LOG_KEYS:
		if not log.has(k):
			log[k] = 0
	serial += 1
	var my := serial
	d = {"id": my, "story": story, "M": M, "log": log, "hp": maxf(0.0, float(M.max) - float(log.hits)), "max": float(M.max),
		"t": 0.0, "stage": "rest", "wait": 1.1, "phase": 0, "step": 0, "pattern": null, "chain": [], "cur": base, "yaw": 0.0,
		"orbit": 0.0, "ccd": 2.0, "gcd": 0.0, "reflect_t": -9.0, "reflect_paid": false, "budget": 6.0, "hit_lock": 0.0,
		"tumble": false, "dive": null, "next": null, "landed": null, "exhausted": false, "hud": 0.0, "scan_t": 0.0,
		"guard_t": 0.0, "beam_n": 0, "handle": null, "shots": [], "ctx": null}
	# a resumed save starts in the movement it had reached
	while d.phase < int(M.last) and (d.hp <= float(M.phaseAt[d.phase + 1]) or float(log.fired) >= float(M.castAt[d.phase + 1])):
		d.phase += 1
	_lessons = o.get("lessons")
	if _lessons != null and log.has("lesson_phase"):
		d.phase = clampi(int(log.lesson_phase), 0, int(d.phase))
	_hold = o.hold if o.get("hold") is Callable else Callable()
	_mirror = o.duel if o.get("duel") is Dictionary else null
	if _mirror == null:   # the story's running bout (systems/story/spar.gd duel) when it called start_spar itself
		var st = G.sys("story")
		var sp = st.get("spar") if st else null
		if sp is Object and sp.get("duel") is Dictionary and sp.get("_combat_bout") == true:
			_mirror = sp.duel
	if _mirror == null and _lessons is Object and _lessons.get("L") is Dictionary and _lessons.L.get("d") is Dictionary:
		_mirror = _lessons.L.d   # the lessons gate on the story's bout phase
	_test_win = o.get("test_win")
	_spawn_fran(o.get("fran"))
	if _cast:
		d["motion"] = {"pitch": 0.0, "bank": 0.0, "dip": 0.0, "stop": 0.0, "gaze": 0.0,
			"air": Vector3.ZERO, "footing": "move", "pace": 0.0, "back": false, "cross": 0.0}
		if story:
			_face_off()
	_proxy = null
	for x in C.lock_extras:
		if x is Dictionary and x.get("fran", false):
			_proxy = x
			fran.lock_range = 0.001   # while the lock lesson's proxy stands in for her, lock that, not her
	# the heroine's damage floor: hp stays ≥ it, the hit that reaches it ends the bout (yield)
	_floor_before = P.get("damage_floor")
	P.damage_floor = maxf(1.0, minf(10.0, float(P.hp)))
	_floor_set = true
	if "on_damage_floor" in P:
		_floor_cb = P.get("on_damage_floor")
		P.set("on_damage_floor", func(_a, _o): _exhaust(my))
	var el = G.sys("elements")
	if el and el.has_method("register"):
		_reactor = el.register({"owner": fran, "kind": "creature", "team": "enemy", "material": "cloth", "radius": RADIUS,
			"height": HEIGHT, "living": true, "get_pos": func(): return fran.pos if fran else base,
			"on": {"hit": func(_r, e2, power, h): _reactor_hit(my, e2, power, h)}})
	active = true
	_mirror_out()
	while not _results.has(my):
		await C.get_tree().physics_frame
	var r: String = _results[my]
	_results.erase(my)
	return r


## Stop without a result (the story left, C.clear()).
func abort() -> void:
	_end("", false)


func clear() -> void:
	abort()


## Quitting the application can bypass _end. By predelete the UI,
## player and spell systems may be gone. Break only the strong cycles
## through the foe filter, reactor callbacks and active shot context.
func shutdown() -> void:
	d = null
	fran = null
	_reactor = null
	_guard = null
	_floor_cb = null
	_mirror = null
	_hold = Callable()
	_lessons = null
	_proxy = null
	active = false


func _spawn_fran(node) -> void:
	var ext: Node3D = node if is_instance_valid(node) and node is Node3D else null
	_cast = null
	var cast = G.sys("cast")
	if ext and cast and cast.has_method("air_pose") and cast.has_method("get_npc"):
		var n = cast.get_npc("fran")
		if n is Object and n.get("actor") == ext:
			_cast = cast
	if ext and ext.is_inside_tree():
		d.cur = ext.global_position
	elif _cast:
		d.cur = _cast.get_npc("fran").pos
	else:
		d.cur = _place()
	var def := {"hp": d.max, "radius": RADIUS, "height": HEIGHT, "material": "cloth", "anchored": true, "collide": false,
		"awake": true, "brave": true, "no_flee": true, "rally": false, "drops": {}, "lock_range": 45.0, "no_knock": true,
		"immune": ["fire", "burning", "wet", "frozen", "shocked", "muddy", "chilled", "unbalanced"],
		"on_damage_filter": func(e, n, info): return _on_hit(e, n, info)}
	var so := {"def": def, "persistent": true, "no_appear": true, "snap": false, "hp": d.max, "yaw": 0.0}
	if ext:
		so["node"] = ext
	else:
		def.merge({"humanoid": true, "asset": FRAN_ASSET, "actor_path": FRAN_PATH})
	fran = C.spawn("fran_spar", d.cur, so)
	fran.hp = d.hp
	var my: int = d.id
	fran.on_zero = func(_info):
		if d != null and d.id == my:
			d.hp = 0.0
	# FoeBody.update would call actor.move() every frame (it drops the broom pose): we drive her actor ourselves
	_actor = fran.actor if fran.actor is Actor else (ext if ext is Actor else null)
	fran.actor = null
	fran.body = null
	if _cast:
		fran.node = null   # the cast places her (air_pose) and owns the body and the broom
	if _actor:
		_wand = _actor.find_child("wand", true, false)
		if _wand == null and not ext:
			_wand = _actor.stage_prop()
			if _wand.get_parent() == null:   # no skeleton: no wand
				_wand.free()
				_wand = null
		if _actor.pose and _actor.pose.stage_wand:
			_actor.pose.stage_wand.duelling = true
	else:
		_wand = null
	_air = false
	if not _cast and (_broom == null or not is_instance_valid(_broom)):
		_broom = PlayerProps.broom()
		_broom.visible = false
		C.world.add_child(_broom)


func _end(result: String, report := true) -> void:
	if d == null:
		return
	var dd: Dictionary = d
	_mirror_out()
	d = null
	active = false
	_circle_off()
	_cancel(dd)
	_guard_off()
	var el = G.sys("elements")
	if _reactor != null and el and el.has_method("unregister"):
		el.unregister(_reactor)
	_reactor = null
	_retire_shots(dd)
	var P = C.player
	if P and _floor_set:
		P.damage_floor = _floor_before
		if "on_damage_floor" in P:
			P.set("on_damage_floor", _floor_cb)
	_floor_set = false
	_floor_cb = null
	if _broom and is_instance_valid(_broom):
		_broom.visible = false
	if is_instance_valid(_actor):
		if _actor.pose and _actor.pose.stage_wand:
			_actor.pose.stage_wand.duelling = false
		if _air:
			_actor.play("idle")
	_air = false
	if fran:
		C.despawn(fran)
	fran = null
	_actor = null
	_wand = null
	_cast = null
	_proxy = null
	_mirror = null
	_lessons = null
	_hold = Callable()
	var ui = G.sys("ui")
	if ui and ui.has_method("boss_bar"):
		ui.boss_bar({})
	if report and result != "":
		last = dd.log.duplicate()
		last.merge({"result": result, "campaign": dd.story, "phase": dd.phase, "remaining": dd.hp}, true)
	_results[dd.id] = result


func _retire_shots(dd: Dictionary) -> void:
	for p in dd.shots:
		if p.alive and p.data.get("fran_spar", -1) == dd.id:
			p.damage = 0.0
			p.life = p.age
	dd.shots.clear()


func _exhaust(my: int) -> void:
	if d != null and d.id == my:
		d.exhausted = true


# ---- events -----------------------------------------------------------------------------------------------------------

func _hook() -> void:
	if _hooked:
		return
	_hooked = true
	G.on("spell:cast", _on_cast)
	G.on("player:dodge", _on_dodge)
	G.on("player:damaged", _on_damaged)
	G.on("spell:clash", _on_clash)
	G.on("beam:struggle", _on_struggle)


## The story's own spar (systems/story/spar.gd) counts attempts, dodges, blocks and reflects into the same log while it
## runs a bout through start_spar: then combat leaves those four to it (else they count twice).
func _story_counts() -> bool:
	var st = G.sys("story")
	var sp = st.get("spar") if st else null
	return sp is Object and sp.get("duel") != null and sp.get("_combat_bout") == true


func _on_cast(e) -> void:
	if d == null or not (e is Dictionary) or str(e.get("spell", "")) == "guard" or _story_counts():
		return
	var c = e.get("caster")
	if (c is String and c == "player") or (c is Object and c == C.player):
		d.log.attempts = int(d.log.attempts) + 1


func _on_dodge(_e) -> void:
	if d != null and d.stage != "rest" and not _story_counts():
		d.log.dodged = int(d.log.dodged) + 1


func _on_damaged(e) -> void:
	if d == null or not (e is Dictionary) or fran == null:
		return
	var f = e.get("from")   # her bolts and seals: her pos; her beam: its origin at her wand
	if (f is Vector3 and (f as Vector3).distance_squared_to(fran.pos) < 6.25) or (f is Object and f == fran):
		d.log.taken = float(d.log.taken) + float(e.get("amount", 0.0))
	# player.gd has no on_damage_floor callback: the hit that brings her down to the floor ends it
	var P = C.player
	if P and P.get("damage_floor") != null and float(P.hp) <= float(P.damage_floor) + 0.01:
		d.exhausted = true


func _on_clash(e) -> void:
	if d == null or not (e is Dictionary) or not (str(e.get("result", "")) in ["block", "reflect"]):
		return
	var P = C.player
	if P == null:
		return
	var at = e.get("pos")
	if at is Vector3 and (at as Vector3).distance_to(P.pos) > 4.0:
		return
	var df = e.get("defender")
	if df != null and not (df is Object and df == P):
		return
	if at is Vector3 and fran and (at as Vector3).distance_to(fran.pos) < (at as Vector3).distance_to(P.pos):
		return   # her own shield took it
	var count := not _story_counts()
	if count:
		d.log.blocked = int(d.log.blocked) + 1
	if e.result == "reflect":
		if count:
			d.log.reflected = int(d.log.reflected) + 1
		d.reflect_t = C.time


func _on_struggle(e) -> void:
	if d != null and e is Dictionary and e.get("state") == "end" and e.get("winner") == "player" and d.pattern == "beam":
		_clashed()


# ---- her hits on Fran -------------------------------------------------------------------------------------------------

## FRAN_DEF.on_damage_filter: every hit that reaches her (C.hit / C.damage). Always 0 for combat's own pipeline.
func _on_hit(e, n: float, info: Dictionary) -> float:
	if d == null or e != fran or not C.mine(info.get("source")):
		return 0.0
	if _guard != null and _blocks(info):
		return 0.0
	var el = info.get("element")
	_hit(str(el) if el != null else "", n, info)
	return 0.0


func _reactor_hit(my: int, el, power, h) -> void:
	if d == null or d.id != my or not (h is Dictionary) or h.get("team") != "player" or h.get("source") == null:
		return
	if _guard != null and _blocks(h):
		return
	var dmg = h.get("damage")
	_hit(str(el) if el != null else "", float(dmg) if dmg != null else float(power) * 7.0, h)


func _hit(el: String, raw: float, info: Dictionary) -> void:
	if d.hp <= 0.0:
		return
	# A quick bolt and the follow-up gust can arrive in the same frame.
	# Let the rider react once, but never pay the damage budget twice.
	var gust: bool = d.phase >= 2 and el == "wind" and not d.tumble
	var locked: bool = d.hit_lock > 0.0
	if locked and not gust:
		return
	var M: Dictionary = d.M
	var reflected: bool = C.time - float(d.reflect_t) < 1.6
	if info.get("fusion", false) and M.fusion and d.stage != "opening" and not d.tumble:
		_fused()
	var open: bool = d.stage == "opening" or reflected
	if _lessons is Object and _lessons.has_method("on_hit"):
		_lessons.on_hit(open)
	var answer: bool = d.stage == "windup" and d.pattern != null and (ANSWERS.get(d.pattern, []).has(el) or reflected)
	if gust:
		# A dive is already an opening while it is in flight. One gust
		# can both interrupt a windup and knock her down, with one cue.
		if answer:
			d.log.fired = int(d.log.fired) + 1
			G.emit("spar:broken", {"pattern": d.pattern})
		_tumble()
		if locked:
			return
	elif answer:
		_break_cast("reflected" if reflected else "broken")
	raw = clampf(raw, 1.0, 22.0)
	# an opening is worth so much and no more; outside one she bats spells aside: a graze (more for real elements)
	var graze := 0.1 if el == "sun" or el == "" else 0.2
	var opened: bool = open or d.stage == "opening"
	var amount := roundf(raw * (1.0 if opened else graze))
	if opened:
		if reflected and not d.reflect_paid:
			d.reflect_paid = true
			d.budget += 6.0
		if d.budget <= 0.0:
			amount = roundf(raw * graze)
		else:
			amount = minf(amount, d.budget)
			d.budget -= amount
	amount = minf(d.hp, maxf(1.0, amount))
	var floor_hp := 0.0   # a lesson still open in this movement: she does not fall past it yet
	if _lessons is Object and _lessons.has_method("min_hp"):
		floor_hp = float(_lessons.min_hp(d))
	var before: float = d.hp
	d.hp = maxf(minf(d.hp, floor_hp), d.hp - amount) if floor_hp > 0.0 else maxf(0.0, d.hp - amount)
	# The saved fight must reconstruct the actual shield, even after
	# repeated attacks against a protected tutorial phase.
	d.log.hits = float(d.log.hits) + (before - float(d.hp))
	d.hit_lock = 0.22
	fran.hp = d.hp
	if d.hp <= 0.0:
		_retire_shots(d)
	# Sparring owns its health budget. Confirm only the amount actually
	# taken after the lesson floor, without awarding a combo or a kill.
	if d.hp < before:
		C.feedback.contact(fran, before - float(d.hp), info, opened, answer and not gust)
	elif answer and not gust:
		# The lesson protected her last point. The cast still broke,
		# but the hit filter must not claim damage or a shield block.
		C.sfx("glass_break", {"pos": fran.pos})
		return
	if not gust:
		_contact(el, opened, d.hp < before)


## Keep the opponent, the tell and the target brackets visible between
## impacts. A low spark deflects off the facing side of her barrier.
func _contact(el: String, opened: bool, paid: bool) -> void:
	var front: Vector3 = (C.player_pos() - fran.pos).normalized()
	var at: Vector3 = fran.pos + Vector3.UP * 1.04 + front * 0.38
	if not paid:
		C.fx.accents.shield(at, front, Color("a3c6ff"))
		C.sfx("ward_tick", {"pos": at, "vol": 0.29, "pitch": 0.74})
		return
	if opened:
		var tint: Color = CombatShots.EL_COL.get(el, Color("fff4bf"))
		C.fx.accents.hit(at, -front, 1.28, tint.lightened(0.18), 0.33)
		_gesture("hit")
	else:
		C.fx.accents.shield(at, front, Color("ffdb88"))
		if d.stage != "windup" and _actor and _actor.has("guard_hit"):
			_actor.play("guard_hit", {"restart": true, "next": ""})


## Her raised shield: hits from the front are turned aside.
func _blocks(info: Dictionary) -> bool:
	var k := str(info.get("kind", "spell"))
	if k == "beam" or info.get("dot", false):
		return false
	var sp = C._pos_of(info.get("source"))
	var fwd := Vector3(sin(fran.yaw), 0, cos(fran.yaw))
	var w := Vector3.ZERO
	if sp is Vector3:
		w = Vector3(sp.x - fran.pos.x, 0, sp.z - fran.pos.z)
	elif info.get("dir") is Vector3:
		w = -Vector3(info.dir.x, 0, info.dir.z)
	if w.length_squared() > 1e-4 and w.normalized().dot(fwd) < -0.1:
		return false
	var at: Vector3 = fran.pos + Vector3(0, 1.2, 0) + fwd * 0.7
	C.fx.accents.shield(at, fwd, Color("ffe9b0"))
	C.sfx("hit_heavy", {"pos": at, "vol": 0.5})
	G.emit("spell:clash", {"pos": at, "a": "guard", "b": info.get("element", ""), "result": "block", "defender": fran})
	return true


func _say(key: String, color := Color("ffe7a4")) -> void:
	if fran == null:
		return
	var at: Vector3 = fran.pos + Vector3(0, 2.4, 0)
	if SAY_CALL.has(key):
		C.ctext.text(at, G.t("combat.spar." + key), {"kind": "call", "color": color, "dur": 1.2})
	else:
		C.ctext.text(at, G.t("combat.spar." + key), {"kind": "word", "target": fran, "color": color, "size": 1.0, "dur": 1.4})


func _break_cast(key: String) -> void:
	_circle_off()
	_cancel(d)
	d.handle = null
	d.stage = "opening"
	d.wait = 2.6
	d.budget = float(d.M.budget[d.phase]) + float(d.M.bonus)
	d.chain = []   # a scattered spell or a fall ends the combo too
	d.log.fired = int(d.log.fired) + 1   # a scattered spell still counts as one she cast
	_say(key)
	var at: Vector3 = fran.pos + Vector3(0, 1.3, 0)
	C.fx.burst("clash_big", at, {"color": Color("ffe7a4"), "scale": 0.7})
	C.hitstop(0.08)
	G.emit("spar:broken", {"pattern": d.pattern})
	d.pattern = null


## she won the 对波 against Fran's beam: a long opening
func _clashed() -> void:
	d.stage = "opening"
	d.wait = 3.2
	d.budget = float(d.M.budget[d.phase]) + float(d.M.bonus) + 4.0
	d.chain = []
	_say("clashed")


## a fusion of hers caught Fran: off her rhythm for a moment (the recollection)
func _fused() -> void:
	_cancel(d)
	d.handle = null
	_circle_off()
	d.stage = "opening"
	d.wait = 2.2
	d.budget = float(d.M.budget[d.phase]) + float(d.M.bonus)
	d.chain = []
	_say("fused")


func _tumble() -> void:
	d.tumble = true
	d.dive = null
	d.landed = null
	d.next = null
	d.pattern = null
	d["fall_speed"] = -0.75
	d["settled"] = false
	d["recover"] = 0.0
	_cancel(d)
	d.handle = null
	_guard_off()
	_gesture("hit")
	_circle_off()
	d.stage = "opening"
	d.wait = 2.8
	d.budget = float(d.M.budget[d.phase]) + float(d.M.bonus)
	d.chain = []
	_say("tumble")
	var at: Vector3 = fran.pos + Vector3(0, 1.2, 0)
	C.fx.burst("hit_wind", at, {"scale": 1.3})
	C.fx.starburst(at, {"color": Color("e6fff2"), "radius": 2.0})
	C.sfx("broom_dismiss", {"pos": fran.pos})
	G.emit("spar:tumble", {})


func _cancel(dd: Dictionary) -> void:
	var h = dd.handle
	if h is Dictionary:
		if h.get("beam") is Dictionary:
			C.beams.stop(h.beam)
		else:
			CombatShots.cancel(h)


# ---- per frame --------------------------------------------------------------------------------------------------------

func update(dt: float) -> void:
	if d == null:
		return
	if _test_win != null:
		_end(str(_test_win) if _test_win is String else "break")
		return
	if G.mode != "play" or C.player == null or fran == null:
		return
	var M: Dictionary = d.M
	d.t += dt
	d.wait -= dt
	_duel_pose(dt)
	d.hit_lock = maxf(0.0, d.hit_lock - dt)
	# a new movement begins at a rest, never in the middle of an opening or a chain (nor before its lessons are done)
	if d.stage == "rest" and d.chain.is_empty() and d.phase < int(M.last) and (d.hp <= float(M.phaseAt[d.phase + 1])
			or float(d.log.fired) >= float(M.castAt[d.phase + 1])) and _allows(d.phase + 1):
		d.phase += 1
		d.step = 0
		d.tumble = false
		if d.phase == 2:
			d.orbit = atan2((d.cur as Vector3).z - base.z, (d.cur as Vector3).x - base.x)
		C.toast(G.t("story.spar.phase" if d.phase == 1 else ("combat.spar.air" if d.phase == 2 else "combat.spar.finale")), {"icon": "wind", "dur": 3})
		C.sfx("broom_summon" if d.phase == 2 else "charge", {"pos": fran.pos, "vol": 0.8})
		if d.phase == 3:
			C.fx.burst("clash_big", fran.pos + Vector3(0, 1.3, 0), {"color": Color("ffe7a4"), "scale": 1.0})
		G.emit("spar:phase", {"phase": d.phase})
	if d.phase >= 2 and d.dive == null and not d.tumble and d.stage != "opening":
		d.orbit += dt * (0.95 if d.phase == 3 else 0.75)
	# the dive: rake the ground under her with stardust, then land at the far end (an opening)
	if d.dive != null:
		var v: Dictionary = d.dive
		v.t += dt
		v.drop -= dt
		if v.drop <= 0.0 and v.t > v.dur * 0.15 and v.t < v.dur * 0.9:
			v.drop = 0.13
			var down := Vector3((v.to.x - v.from.x) * 0.02, -1.0, (v.to.z - v.from.z) * 0.02).normalized()
			C._shots.bolt(_caster(), fran.pos + Vector3(0, 0.9, 0), down, {"el": "sun", "color": COLORS[int(v.t * 10.0) % 3],
				"speed": 18.0, "size": 0.3, "damage": 8.0, "power": 0.7, "turn": 0.0, "life": 1.2, "splash": 1.3})
		if v.t >= v.dur:
			d.landed = v.to
			d.dive = null
			d.wait = float(OPEN.dive)
	_pose(dt)
	_answers(dt)
	if d.hp <= 0.0:
		# Let the final gust read through the landing before the story
		# takes the camera. No more attacks or damage during this beat.
		if not d.tumble or (d.settled and d.recover <= 0.12):
			_end("break")
			return
	elif d.exhausted or (float(d.log.fired) >= float(M.hold) and int(d.log.attempts) + int(d.log.dodged) + int(d.log.blocked) > 0):
		_end("yield" if d.exhausted else "hold")
		return
	if d.stage == "windup":
		_circle_follow()
	if d.stage == "rest" and _holds():
		d.wait = maxf(d.wait, 0.2)   # a lesson has the stage: she waits
	if d.wait <= 0.0 and d.dive == null:
		if d.stage == "rest":
			d.pattern = _next_pattern()
			d.stage = "windup"
			d.wait = _timing(WINDUP, d.pattern) * float(M.windup) * (0.8 if d.phase == 3 else 1.0)
			# Only the first live counter lesson needs time to read, switch
			# and send a spell across the clearing. Recall keeps its tempo.
			if d.phase == 1 and d.story and _lessons is Object and _lessons.has_method("teaching_answer") and _lessons.teaching_answer():
				d.wait += 0.79
			d["draw_time"] = d.wait
			d.tumble = false
			_tell(d.pattern)
			if d.pattern != "bolt":
				_say(d.pattern, Color("fff0c8"))
		elif d.stage == "windup":
			_circle_off()
			_fire(d.pattern)
			if d.pattern != "dive":
				_duel_pose(0.0, true)
			d.log.fired = int(d.log.fired) + 1
			_gesture("cast_throw")
			if d.pattern == "beam":
				# the beam runs ~3 s: no opening while it does (winning the struggle gives one)
				d.stage = "rest"
				d.budget = float(M.rest)
				d.wait = 3.4
			elif not d.chain.is_empty():
				# a combo: straight on to the next spell, no opening in between
				d.stage = "rest"
				d.budget = float(M.rest)
				d.wait = 0.35
			else:
				d.stage = "opening"
				d.budget = float(M.budget[d.phase])
				d.wait = _timing(OPEN, d.pattern) * float(M.open)
		else:
			d.stage = "rest"
			d.reflect_paid = false
			d.budget = float(M.rest)   # a stray hit in a rest (a reflected bolt) still lands a little
			d.landed = null
			d.tumble = false
			d.wait = 0.7 if d.phase else 1.0
	d.hud -= dt
	if d.hud <= 0.0:
		d.hud = 0.14
		var ui = G.sys("ui")
		if ui and ui.has_method("boss_bar"):
			ui.boss_bar({"name": G.t("story.spar.name"), "hp": d.hp, "max": d.max, "kind": "duel", "element": "wind",
				"sub": G.t("story.spar." + ("open" if d.stage == "opening" else ("read" if d.stage == "windup" else "ready")))})
	_mirror_out()


func _allows(phase: int) -> bool:
	return not (_lessons is Object and _lessons.has_method("allows")) or bool(_lessons.allows(phase))


func _holds() -> bool:
	if _hold.is_valid():
		return bool(_hold.call())
	return _lessons is Object and bool(_lessons.get("holds"))


func _mirror_out() -> void:
	if fran:
		fran.hp = d.hp
		if _proxy != null:
			_proxy.pos = fran.pos
			if _proxy.get("dead", false):
				_proxy = null
				fran.lock_range = 45.0
	if _mirror is Dictionary:
		_mirror["phase"] = d.phase
		_mirror["hp"] = d.hp
		_mirror["stage"] = d.stage
		_mirror["pattern"] = d.pattern
		if d.story and d.phase == 1:
			var row: Array = CYCLE[1]
			_mirror["lesson_spell"] = d.pattern if d.stage == "windup" else row[d.step % row.size()]


func _timing(tab: Dictionary, pat: String) -> float:
	var w = tab.get(pat, 1.0)
	return float(w[1 if d.phase else 0]) if w is Array else float(w)


func _next_pattern() -> String:
	if not d.chain.is_empty():
		return str(d.chain.pop_front())
	if d.M.beam and d.phase >= 2:
		d.beam_n += 1
		if d.beam_n % 4 == 0:
			return "beam"
	var list: Array = CYCLE[d.phase]
	var id = list[d.step % list.size()]
	d.step += 1
	# the last movement chains two or three spells back to back
	if id is Array:
		d.chain = id.slice(1)
		return str(id[0])
	return str(id)


# ---- where she is ------------------------------------------------------------------------------------------------------

func _standing(x: float, z: float) -> float:
	return C.ground_at(x, z, C.land_at(x, z) + 1.2)


## Pick the far side of the teaching circle from the pupil's actual entry,
## including a Continue from behind it. The original north-south approach
## put the teacher between the player and lens after the third star.
func _face_off() -> void:
	var p: Vector3 = C.player_pos()
	var out := base - p
	out.y = 0.0
	var radius := out.length()
	if radius < 0.5:
		out = Vector3(sin(C.player.yaw), 0.0, cos(C.player.yaw))
	else:
		out /= radius
	var at := base + out * clampf(8.7 - radius, -5.0, 5.2)
	d["stance"] = at
	d["across"] = out.cross(Vector3.UP)
	# If standing on the original entrance, start a little farther out
	# along the line of sight. Do not cut through either character.
	var start: Vector3 = d.cur
	var span := Vector2(start.x - p.x, start.z - p.z)
	if span.length() < 1.8 or span.dot(Vector2(out.x, out.z)) < -0.4:
		start = p.lerp(at, 0.73)
		start.y = _standing(start.x, start.z)
		d.cur = start
		fran.pos = start
	var lens = G.sys("camera")
	if lens and _lessons and d.phase == 0:
		lens.face_opponent(at)


## Where she wants to be this frame (eased toward in _pose).
func _place() -> Vector3:
	var t: float = d.t
	var out: Vector3
	if d.phase < 2 or d.tumble:
		if d.tumble:
			var c: Vector3 = d.cur
			return Vector3(c.x, _standing(c.x, c.z), c.z)
		if d.has("stance"):
			var step := sin(t * 0.44) * 4.25 * smoothstep(0.35, 2.1, t)
			var side: Vector3 = d.across
			out = d.stance + side * step + Vector3.UP.cross(side) * sin(t * 0.51) * 1.2
		else:
			out = base + Vector3(sin(t * 0.44) * 4.7, 0, -4.4 - cos(t * 0.37) * 2.2)
		out.y = _standing(out.x, out.z) + (2.1 + 0.36 * sin(t * 1.7) if d.phase == 1 else 0.0)
		return out
	if d.dive != null:
		var dv: Dictionary = d.dive
		var k := minf(1.0, float(dv.t) / float(dv.dur))
		out = (dv.from as Vector3).lerp(dv.to, k)
		out.y = _standing(out.x, out.z) + 3.2 + sin(k * PI) * -1.4 + (1.0 - k) * 2.5 * (1.0 - k)
		return out
	if d.stage == "opening" and d.landed != null:
		var l: Vector3 = d.landed
		return Vector3(l.x, _standing(l.x, l.z) + 1.3 + 0.2 * sin(t * 2.0), l.z)
	# circling the clearing on her broom; she sinks lower while she is open
	out = Vector3(base.x + cos(d.orbit) * 10.0, 0, base.z + sin(d.orbit) * 10.0)
	out.y = _standing(out.x, out.z) + (3.0 if d.stage == "opening" else 6.2) + 1.2 * sin(t * 1.3)
	return out


## Both the lock and the cuffs follow the same sidestep. Predict where
## the pupil's path cuts the coat, before their centres actually meet.
## This does not move the player or turn a dash into a collision stop.
func _give_way(prev: Vector3, cur: Vector3, dt: float) -> Vector3:
	var pp: Vector3 = C.player_pos()
	var delta := cur - pp
	if dt <= 0.0 or delta.y < -HEIGHT or (delta.y > PlayerSystem.HEIGHT + 0.21 and not d.tumble):
		return cur
	delta.y = 0.0
	if delta.length_squared() > 16.0:
		return cur
	var v: Vector3 = C.player.vel
	v.y = 0.0
	var axis := delta.normalized()
	if axis == Vector3.ZERO:
		axis = -Vector3(sin(d.yaw), 0.0, cos(d.yaw))
	var away := axis
	var pace := v.length()
	var limit := RADIUS + PlayerSystem.RADIUS + 0.065
	var separation := delta.length()
	var near := separation
	var moving := smoothstep(0.55, 6.0, pace)
	var room := limit + (0.32 if d.tumble else 0.17) + moving * 0.46
	if pace > 0.4 and delta.dot(v) > 0.0:
		var along := v / pace
		var forward := delta.dot(along)
		var side := along.cross(Vector3.UP)
		var slip := side.dot(delta)
		var margin := minf(0.275 * pace, 2.8)
		near = (delta - along * minf(forward, margin)).length()
		if near < room:
			if absf(slip) < 0.03:
				slip = (base - cur).dot(side)
			if slip < 0.0:
				side = -side
			away = (side + axis * 0.38).normalized()
			room += 0.24
	# Retreat before a loose sleeve has to be pulled clear at a sprint.
	var strain := 1.0 if d.tumble else 1.0 - smoothstep(1.0, 1.81, cur.y - pp.y)
	var stride := strain * minf(maxf(0.0, room - near), dt * lerpf(3.2, 6.3, moving))
	var move := away * stride
	# Don't pull the sidestep back toward the scripted patrol mid-stride.
	var resisted := (cur - prev).dot(away)
	if resisted < 0.0 and stride > 0.0:
		move += away * minf(stride, -resisted)
	var clearance := delta + move
	var height := 1.0 - smoothstep(0.82, 1.84, cur.y - pp.y)
	if clearance.length() < limit * height:
		var normal := clearance.normalized() if clearance.length() > 0.01 else axis
		move = normal * limit * height - delta
	if move.length_squared() <= 1e-8:
		return cur
	# Sweep at the waist of the landing, even when the previous sample
	# was still several metres overhead. Try a tangent at a blocked edge.
	var floor_y := _standing(prev.x, prev.z)
	var origin := Vector3(prev.x, floor_y, prev.z)
	var desired := Vector3(cur.x - prev.x, 0, cur.z - prev.z) + move
	var step: Vector3 = desired * C.contacts.sweep(fran, origin, desired)
	if step.length_squared() < desired.length_squared() * 0.5:
		var alt := axis.cross(Vector3.UP) * desired.length()
		if alt.dot(away) < 0.0:
			alt = -alt
		alt *= C.contacts.sweep(fran, origin, alt)
		if alt.length_squared() > step.length_squared():
			step = alt
	var shifted := origin + step
	var ground := _standing(shifted.x, shifted.z)
	if absf(ground - floor_y) > 0.38 or C.is_water(shifted.x, shifted.z):
		return Vector3(prev.x, cur.y, prev.z)
	shifted.y = cur.y + ground - _standing(cur.x, cur.z)
	return shifted


func _pose(dt: float) -> void:
	var want := _place()
	var k := 40.0 if d.dive != null else (3.2 if d.phase >= 2 else 6.0)
	var prev: Vector3 = d.cur
	var cur := prev.lerp(want, minf(1.0, dt * k))
	if d.has("stance") and d.phase == 0:
		cur = prev.move_toward(cur, dt * 4.8)
	cur = _give_way(prev, cur, dt)
	if d.tumble:
		want.y = _standing(cur.x, cur.z)
		# Feet land once at the measured ground, without the long tail
		# of an exponential descent or an idle clip hanging in midair.
		d.fall_speed = minf(13.0, d.fall_speed + dt * 25.0)
		cur.y = maxf(want.y, prev.y - d.fall_speed * dt)
		if cur.y <= want.y + 0.001:
			if not d.settled:
				d.settled = true
				d.recover = 0.32
				if not _cast and _actor and _actor.has("land"):
					_actor.play("land")
				C.fx.accents.hit(cur + Vector3.UP * 0.12, Vector3.UP, 0.78, Color("ffe2aa"), 0.29)
				C.sfx("land", {"pos": cur, "vol": 0.57})
			d.recover = maxf(0.0, d.recover - dt)
	d.cur = cur
	var pp: Vector3 = C.player_pos()
	var yaw: float
	if d.phase >= 2 and not d.tumble and (d.dive != null or d.stage == "rest"):
		var w := want - cur
		yaw = atan2(w.x, w.z) if w.length_squared() > 1e-4 else float(d.yaw)
		if d.dive != null:
			yaw = atan2(d.dive.to.x - d.dive.from.x, d.dive.to.z - d.dive.from.z)
	else:
		yaw = atan2(pp.x - cur.x, pp.z - cur.z)
	d.yaw = yaw
	fran.pos = cur
	fran.yaw = yaw
	var air: bool = d.phase >= 1 and not d.tumble
	if _cast:
		d.motion["footing"] = ("fall" if not d.settled else ("land" if d.recover > 0.0 else "move")) if d.tumble else "move"
		_stride(d.motion, (cur - prev) / maxf(dt, 0.001), yaw, air, dt)
		_cast.air_pose("fran", cur, yaw, air, d.motion)
		return
	if fran.node and fran.node.is_inside_tree():
		fran.node.global_position = cur
		fran.node.rotation.y = yaw
	if air != _air:
		_air = air
		if _broom and is_instance_valid(_broom):
			_broom.visible = air
		if _actor:
			_actor.play("sit_broom" if air else ("fall" if d.tumble and not d.settled and _actor.has("fall") else "idle"))
	if _air and _broom and is_instance_valid(_broom):
		var b := Basis(Vector3.UP, yaw)
		_broom.global_transform = Transform3D(b, cur + b * Broom.SEAT)


## Feet follow the path while the shield, eyes and spell stay on the
## pupil. Flight uses the cast's existing saddle, lean and hair response.
func _stride(m: Dictionary, velocity: Vector3, yaw: float, air: bool, dt: float) -> void:
	var pace := Vector2(velocity.x, velocity.z).length()
	var axis := Basis(Vector3.UP, -yaw) * velocity
	var walk: bool = not air and not d.tumble and pace > 0.14
	if walk:
		# Hysteresis stops a sideways shuffle alternating between cycles.
		if absf(axis.z) > pace * 0.24:
			m.back = axis.z < 0.0
		var cross := atan2(axis.x, axis.z)
		if m.back:
			cross = angle_difference(PI, cross)
		m.cross = move_toward(m.cross, clampf(cross, -1.12, 1.12), dt * 6.4)
	else:
		m.cross = move_toward(m.cross, 0.0, dt * 6.4)
	m.pace = lerpf(m.pace, minf(4.8, pace) if walk else 0.0, 1.0 - exp(-dt * 19.0))
	var s := 1.0 - exp(-dt * 7.8)
	var speed := smoothstep(0.6, 8.0, pace) if air else 0.0
	var lift := clampf(-velocity.y * 0.040, -0.33, 0.35) if air else 0.0
	var arc := 0.35 if d.phase >= 2 and d.stage == "rest" and not d.tumble else 0.0
	m.bank = lerpf(m.bank, clampf(arc - axis.x * 0.042, -0.43, 0.43) * speed, s)
	m.pitch = lerpf(m.pitch, lift, s)
	m.gaze = lerpf(m.gaze, -arc * 1.3, s)
	m.dip = lerpf(m.dip, speed * 0.85 if d.dive != null else speed * 0.28, s)
	m.stop = lerpf(m.stop, 0.46 if air and d.stage == "windup" else 0.0, s)
	m.air = velocity.limit_length(26.0) if air else Vector3.ZERO


func _wand_tip() -> Vector3:
	if fran == null:
		return base
	if _wand is Node3D and is_instance_valid(_wand) and _wand.is_inside_tree():
		var p: Vector3 = _wand.to_global(Vector3(0.009, 0.275, -0.003))
		if p.distance_squared_to(fran.pos) < 9.0:
			return p
	var y: float = fran.yaw
	return fran.pos + Vector3(sin(y) * 0.6, 1.35, cos(y) * 0.6)


func _duel_pose(dt: float, shot := false) -> void:
	if not _actor or not is_instance_valid(_actor) or not _actor.pose or not _actor.pose.stage_wand:
		return
	var t := -1.0
	if not shot and d.stage == "windup" and d.pattern != "dive":
		t = 1.0 - float(d.wait) / maxf(0.001, float(d.get("draw_time", 1.0)))
	_actor.pose.stage_wand.duel_frame(t, shot, d.pattern == "rain", dt)


func _gesture(state: String) -> void:
	if _actor and is_instance_valid(_actor) and _actor.has(state):
		if state.begins_with("cast_") and _actor.pose and _actor.pose.stage_wand:
			return
		_actor.play(state, {"restart": true})


func _caster() -> Dictionary:
	if d.ctx == null:
		var my: int = d.id
		d.ctx = {"owner": fran, "team": "enemy", "alive": func(): return d != null and d.id == my and d.hp > 0.0, "hand": func(): return _wand_tip(),
			"data": {"fran_spar": my}, "power": 0.7, "dmg_k": float(d.M.dmg), "on_shot": func(p): _track(my, p)}
	return d.ctx


func _track(my: int, p: Dictionary) -> void:
	if d == null or d.id != my:
		return
	var s: Array = d.shots
	if s.size() >= 48:
		d.shots = s.filter(func(x): return x.alive)
	d.shots.append(p)


# ---- answers and the shield (movement 1 on, never while open) ---------------------------------------------------------

func _answers(dt: float) -> void:
	if d.phase < 1 or d.stage == "opening" or d.tumble:
		_guard_off()
		return
	d.ccd -= dt
	d.gcd -= dt
	if _guard != null:
		d.guard_t -= dt
		if d.guard_t <= 0.0:
			_guard_off()
		else:
			C.fx.set_shell(_guard, fran.pos + Vector3(0, HEIGHT * 0.52, 0), 0.9, HEIGHT, 1.0, 0.0, 0.0, true)
	d.scan_t -= dt
	if d.scan_t > 0.0:
		return
	d.scan_t = 0.15
	var c: Vector3 = fran.pos + Vector3(0, 1.2, 0)
	var scan := {"inc": null, "bd": 12.0, "n": 0}
	var mg = G.sys("magic")
	var ml = mg.get("projectiles") if mg != null else null
	if ml is Array:
		_scan(ml, c, scan)
	_scan(C.shots, c, scan)   # her reflected bolts fly as her spells
	var inc = scan.inc
	if scan.n >= 3 and d.gcd <= 0.0 and _guard == null:
		d.gcd = float(d.M.gcd)
		d.guard_t = 1.2
		_guard = C.fx.shell(Color("ffe9b0"))
		C.fx.set_shell(_guard, fran.pos + Vector3(0, HEIGHT * 0.52, 0), 0.9, HEIGHT, 1.0, 0.0, 0.0, true)
		_gesture("guard")
	elif inc != null and d.ccd <= 0.0 and CombatShots.ANSWER.has(str(CombatShots.pget(inc, "el", ""))) and randf() < float(d.M.counter):
		d.ccd = float(d.M.ccd)
		C._shots.counter_cast(_caster(), inc, {"el": CombatShots.ANSWER[str(inc.el)], "power": 1.1, "damage": 7.0})
		_gesture("cast_throw")


## her spells near Fran: the nearest one flying at c (within 12 m, ≥ 0.8 aligned) and how many are within 12 m
func _scan(list: Array, c: Vector3, s: Dictionary) -> void:
	for p in list:
		if not bool(CombatShots.pget(p, "alive", false)) or str(CombatShots.pget(p, "team", "player")) != "player":
			continue
		var w: Vector3 = c - (p.pos as Vector3)
		var dl := w.length()
		if dl < 12.0:
			s.n += 1
		if dl > s.bd or dl < 0.8:
			continue
		var v: Vector3 = CombatShots.pget(p, "vel", Vector3.ZERO)
		var vl := v.length()
		if vl < 1.0 or v.dot(w) / (dl * vl) < 0.8:
			continue
		s.inc = p
		s.bd = dl


func _guard_off() -> void:
	if _guard != null:
		C.fx.release(_guard)
		_guard = null
		if is_instance_valid(_actor):
			_actor.stop("upper", 0.12, "guard")


# ---- the patterns: _tell at the start of the wind-up, _fire when it completes ----------------------------------------

func _tell(pat: String) -> void:
	if pat != "dive":
		_aim_at_player(BOLT_EL[int(d.log.fired) % 3] if pat == "bolt" else pat)
	match pat:
		"dive":
			# the line she will rake, marked on the ground
			var pp: Vector3 = C.player_pos()
			var from: Vector3 = d.cur
			var dir := Vector3(pp.x - from.x, 0, pp.z - from.z)
			var ln := maxf(4.0, dir.length())
			dir /= ln   # (shorter than 1 when she is within 4 m: the web's quirk, kept)
			var to := Vector3(pp.x + dir.x * 9.0, 0, pp.z + dir.z * 9.0)
			var off := Vector2(to.x - base.x, to.z - base.z)
			if off.length() > 20.0:
				off = off.normalized() * 20.0
				to = Vector3(base.x + off.x, 0, base.z + off.y)
			d.next = {"from": from, "to": to, "dur": (ln + 9.0) / 17.0, "t": 0.0, "drop": 0.0}
			for k in 5:
				var q: Vector3 = from.lerp(to, 0.3 + k * 0.15)
				q.y = _standing(q.x, q.z)
				C.fx.ring(q, 1.5, 0.75 + k * 0.1, Color("ffe9b0"))
			_gesture("cast_raise")
			C.sfx("broom_boost", {"pos": fran.pos, "vol": 0.7})
		"beam":
			C.fx.burst("charge_done", _wand_tip(), {"color": Color("ffe9b0"), "scale": 1.5})
			C.sfx("charge", {"pos": fran.pos, "vol": 0.9})


func _fire(pat: String) -> void:
	var P = C.player
	var S: CombatShots = C._shots
	match pat:
		"bolt":
			_launch(0.0)
			if d.phase:
				_launch(-0.23)
				_launch(0.23)
		"fan":
			d.handle = S.volley(_caster(), P, {"n": 5, "fan": 0.62, "gap": 0.07, "el": "sun", "color": Astrolabe.TINT.fan, "speed": 11.5,
				"size": 0.34, "damage": 9.0, "power": 0.7, "turn": 0.25, "life": 3.0})
		"rain":
			d.handle = S.star_rain(_caster(), C.player_pos(), {"n": 7, "radius": 4.2, "delay": 1.0, "gap": 0.12, "damage": 10.0,
				"el": "sun", "color": Color("ffe9b0")})
		"bubbles":
			d.handle = S.volley(_caster(), P, {"n": 3, "fan": 1.0, "gap": 0.16, "el": "water", "speed": 7.0, "size": 0.55, "damage": 9.0,
				"power": 0.7, "turn": 1.3, "life": 5.0, "splash": 1.0})
		"frost":
			var c := _caster()
			d.handle = S.seal(c, C.player_pos(), {"el": "ice", "radius": 1.9, "delay": 1.25, "damage": 11.0, "answer": ["fire"]})
			S.volley(c, P, {"n": 2, "fan": 0.5, "gap": 0.2, "el": "ice", "speed": 16.0, "size": 0.42, "damage": 8.0, "power": 0.7,
				"turn": 0.1, "delay": 0.35})
		"dive":
			d.dive = d.next
			d.next = null
		"beam":
			var from := _wand_tip()
			var dir: Vector3 = (C.player_pos() + Vector3(0, 1, 0) - from).normalized()
			var b: Dictionary = C.beams.start({"caster": fran, "team": "enemy", "origin": from, "dir": dir, "target": P, "power": 0.35,
				"duration": 3.2, "strength": 1.1, "el": "sun", "color": Color("ffe9b0")})
			d.handle = {"beam": b}
		"volley":
			d.handle = S.volley(_caster(), P, {"n": 6, "fan": 0.85, "gap": 0.06, "el": "sun", "color": COLORS[1], "speed": 13.0,
				"size": 0.32, "damage": 9.0, "power": 0.7, "turn": 0.3})


## Movement 0: the single stardust bolt of the first lesson (and the fan of three after).
func _launch(offset: float) -> void:
	var from := _wand_tip()
	var dir := (_aim - from).normalized().rotated(Vector3.UP, offset)
	from += dir * 0.3
	var k: int = int(d.log.fired) % 3
	var el: String = BOLT_EL[k]
	C._shots.bolt(_caster(), from, dir, {"el": el, "speed": 11.0 if d.phase else 9.0, "size": 0.36, "radius": 0.28,
		"damage": 9.0 if d.phase else 11.0, "power": 0.7, "life": 2.5, "turn": 0.0, "splash": 0.55, "color": COLORS[k]})
	C.sfx("cast_" + el, {"pos": from, "vol": 0.45})


## The aim for the introductory bolt is fixed at the start of the cast.
func _aim_at_player(key: String) -> void:
	_aim = C.player_pos() + Vector3(0, 0.95, 0)
	if not is_instance_valid(_circle):
		_circle = Astrolabe.new()
		C.world.add_child(_circle)
	_circle.open(key)
	_circle_follow()
	_gesture("cast_raise" if d.phase else "cast_throw")


func _circle_follow() -> void:
	if is_instance_valid(_circle) and _circle.visible:
		var t := 1.0 - clampf(d.wait / maxf(0.001, float(d.get("draw_time", 1.0))), 0.0, 1.0)
		var head = _actor.bone_pos("head") if is_instance_valid(_actor) else null
		if not head is Vector3:
			head = fran.pos + Vector3.UP * 1.48
		var side := Vector3.LEFT.rotated(Vector3.UP, fran.yaw)
		_circle.follow(_wand_tip(), _aim, head, side, t)


func _circle_off() -> void:
	if is_instance_valid(_circle):
		_circle.visible = false
