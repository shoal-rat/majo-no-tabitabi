extends Node3D
## Fran's spar (web src/story/fran-spar.js): the evaluation of episode one (step "duel", with the lessons of
## spar_lessons.gd) and the recollection from the trial ground once the journey is done. The outcome is the story's:
## "break" (her hp to 0), "yield" (the heroine worn down to her damage floor), "hold" (Fran weathered the whole
## performance). The evaluation writes it to the step's vars.franResult; the recollection counts state.story.practiceBouts.
##
## The fight itself is combat's (`G.sys("combat").start_spar(opts)`, docs/systems/combat.md on r2-combat). Until combat
## is registered this file runs the web's movement engine on its own, with stand-in bolts and ground marks from
## stubs.gd (TODO(combat): no counter-casts, shields, beams, 对波 or fusions; the second movement's wolf lessons are
## skipped). Story-side API:
##   start(story: bool) · tick(dt) · reset() · active · memory · stats → {hits, fired, blocked, reflected, dodged, taken,
##   attempts, phase, remaining, stage, pattern} | null · last → {result, campaign, phase, remaining, …log} | null · lessons

const Lessons = preload("res://systems/story/spar_lessons.gd")

const MODES := {
	"story": {"max": 105, "phaseAt": [INF, 70, 30], "castAt": [INF, 6, 12], "hold": 20, "budget": [13, 14, 16], "bonus": 5,
		"dmg": 0.6, "rest": 6, "open": 1.0, "windup": 1.0, "last": 2},
	"recall": {"max": 480, "phaseAt": [INF, 380, 240, 110], "castAt": [INF, 5, 16, 30], "hold": 90, "budget": [10, 11, 12, 10],
		"bonus": 3, "dmg": 0.8, "rest": 3, "open": 0.75, "windup": 0.85, "last": 3},
}
const CYCLE := [["bolt"], ["fan", "rain", "bubbles", "frost"], ["dive", "volley", "dive", "rain"],
	[["fan", "dive"], ["rain", "volley", "frost"], ["bubbles", "dive", "fan"], ["volley", "rain"]]]
const ANSWERS := {"fan": ["wind"], "rain": ["wind", "earth"], "bubbles": ["fire", "thunder"], "frost": ["fire"], "dive": ["wind"], "volley": ["wind", "ice"]}
const WINDUP := {"bolt": [1.24, 0.83], "fan": 0.95, "rain": 1.0, "bubbles": 0.9, "frost": 0.8, "dive": 0.75, "volley": 0.8}
const OPEN := {"bolt": [1.55, 1.8], "fan": 1.8, "rain": 1.7, "bubbles": 2.0, "frost": 1.9, "dive": 2.2, "volley": 1.5}
const COLORS := [Color("e2b974"), Color("b89de3"), Color("9ed0dd")]

var S
var lessons: Lessons
var duel = null          # the running bout (Dictionary) or null
var last = null
var serial := 0
var base := Vector3.ZERO
var _combat_bout := false   # combat runs it (start_spar)
var _circle: MeshInstance3D


func _init(story) -> void:
	S = story
	name = "spar"
	lessons = Lessons.new(story)


func _ready() -> void:
	add_child(lessons)
	G.on("spell:cast", _on_cast)
	G.on("player:dodge", _on_dodge)
	G.on("spell:clash", _on_clash)


func _on_cast(e) -> void:
	if duel and e is Dictionary and str(e.get("caster", "")) == "player" and str(e.get("spell", "")) != "guard":
		duel.log.attempts = int(duel.log.attempts) + 1


func _on_dodge(_e) -> void:
	if duel and duel.stage != "rest":
		duel.log.dodged = int(duel.log.dodged) + 1


var active: bool:
	get: return duel != null
var memory: bool:
	get: return duel != null and not duel.story
var stats:
	get:
		if duel == null:
			return null
		var s: Dictionary = duel.log.duplicate()
		s.merge({"phase": duel.phase, "remaining": duel.hp, "stage": duel.stage, "pattern": duel.pattern})
		return s


func _fran():
	var C = G.sys("cast")
	return C.get_npc("fran") if C else null


func fran_center():
	var n = _fran()
	return n.pos + Vector3(0, 1.15, 0) if duel and n else null


func dmg_k() -> float:
	return float(duel.M.dmg) if duel else 1.0


func _ground(x: float, z: float) -> float:
	return S.ground(x, z, S.ground(x, z) + 1.2)


# ---- start / stop -------------------------------------------------------------------------------------------------------------

func start(story: bool) -> void:
	if duel or (story and not S.near(S.anchor("franTrial"), 19.0)) or G.mode != "play":
		return
	var P = G.sys("player")
	var n = _fran()
	if P == null or n == null:
		return
	base = S.anchor("franTrial")
	var v = S.vars() if story else {}
	if not (v is Dictionary):
		v = {}
	if not (v.get("franDuel") is Dictionary):
		v["franDuel"] = {"hits": 0, "fired": 0, "blocked": 0, "reflected": 0, "dodged": 0, "taken": 0, "attempts": 0}
	var log: Dictionary = v.franDuel
	var M: Dictionary = MODES.story if story else MODES.recall
	serial += 1
	duel = {"story": story, "M": M, "log": log, "hp": maxf(0.0, M.max - float(log.get("hits", 0))), "max": float(M.max),
		"t": 0.0, "stage": "rest", "wait": 1.1, "phase": 0, "step": 0, "pattern": null, "chain": [], "id": serial,
		"cur": n.pos, "yaw": 0.0, "orbit": 0.0, "budget": 6.0, "hit_lock": 0.0, "reflect_t": -9.0, "reflect_paid": false,
		"tumble": false, "dive": null, "landed": null, "exhausted": false, "hud": 0.0,
		"hp_before": P.hp, "mana_before": P.mana, "floor": P.damage_floor}
	var d: Dictionary = duel
	# a resumed save starts in the movement it had reached
	while d.phase < M.last and (d.hp <= M.phaseAt[d.phase + 1] or float(log.fired) >= M.castAt[d.phase + 1]):
		d.phase += 1
	if lessons.wanted(story) and log.has("lesson_phase"):
		d.phase = clampi(int(log.lesson_phase), 0, int(d.phase))
	var cast = G.sys("cast")
	if cast and not story:
		cast.stage(true)   # move her from the cottage before asking for the actor
	d["waiting"] = true
	_ready_teacher(d)


func _ready_teacher(d: Dictionary) -> void:
	var cast = G.sys("cast")
	var n = _fran()
	if not n or (cast and cast.preparing("fran")):
		return
	d.waiting = false
	d.cur = n.pos
	var P = G.sys("player")
	P.damage_floor = maxf(1.0, minf(10.0, P.hp))
	if not d.story:
		var ui = G.sys("ui")
		if ui:
			ui.banner(G.t("story.spar.memory"), G.t("story.spar.memorySub"), {"foe": true})
	if lessons.wanted(d.story):
		lessons.begin(d)
	var C = G.sys("combat")
	if C and C.has_method("start_spar"):
		_run_combat(C, d, n)


## combat's bout: it owns the fight, the story keeps the outcome (TODO(combat): agree on these opts in combat.md).
func _run_combat(C, d: Dictionary, n) -> void:
	_combat_bout = true
	var result = await C.start_spar({"mode": "story" if d.story else "recall", "fran": n.actor, "pos": base, "log": d.log,
		"lessons": lessons if lessons.active else null, "hold": func(): return lessons.holds})
	if is_same(duel, d):
		_combat_bout = false
		stop(str(result))


func stop(result: String, report := true) -> void:
	var d = duel
	if d == null:
		return
	duel = null
	lessons.close(report)
	if _circle:
		_circle.visible = false
	S.stubs.clear(func(x): return x.get("data", {}).get("fran_spar", -1) == d.id)
	var C = G.sys("combat")
	if _combat_bout and C and C.has_method("stop_spar"):
		C.stop_spar()
	_combat_bout = false
	var P = G.sys("player")
	if P:
		P.damage_floor = d.floor
	var Cast = G.sys("cast")
	# The next shot starts on the actual teacher. Return to the trial
	# mark only while the camera is away over the lake.
	if Cast and not (d.story and report and result != "" and not S.flags().get("majo_trial_lake", false)):
		Cast.air_pose("fran", Cast.stand_point("fran", "franTrial"), 0.0, false)
	var ui = G.sys("ui")
	if ui:
		ui.boss_bar({})
	if not report:
		return
	last = d.log.duplicate()
	last.merge({"result": result, "campaign": d.story, "phase": d.phase, "remaining": d.hp}, true)
	if P:
		P.hp = minf(P.max_hp, maxf(P.hp, d.hp_before))
		P.mana = minf(P.max_mana, maxf(P.mana, d.mana_before))
	G.emit("spar:end", {"result": result, "story": d.story, "phase": d.phase})
	if d.story:
		var v = S.vars()
		if v is Dictionary:
			v["franResult"] = result
			S.save()
	else:
		var ss: Dictionary = S.story_state()
		ss["practiceBouts"] = int(ss.get("practiceBouts", 0)) + 1
		S.save()
		if ui:
			ui.toast(G.t("story.spar." + result), {"icon": "wind", "dur": 3})
		if Cast:
			Cast.stage(true)


func reset() -> void:
	stop("", false)
	last = null


# ---- her hits on Fran (the stand-in bolts of stubs.gd) -------------------------------------------------------------------------

## A player shot touching Fran: true when it hit her (the shot is spent).
func try_hit_fran(s: Dictionary) -> bool:
	if duel == null or _combat_bout:
		return false
	var n = _fran()
	if n == null:
		return false
	var p: Vector3 = s.pos
	var c: Vector3 = n.pos
	if Vector2(p.x - c.x, p.z - c.z).length() > 0.63 + s.radius or p.y < c.y - 0.2 or p.y > c.y + 1.85 + s.radius:
		return false
	if duel.hit_lock > 0.0 and not (duel.phase >= 2 and s.el == "wind" and not duel.tumble):
		return true
	_hit(duel, s.el, s.power, s.damage, bool(s.get("data", {}).get("reflected", false)))
	return true


func _hit(d: Dictionary, el: String, power: float, damage: float, reflected_shot := false) -> void:
	var reflected: bool = reflected_shot or d.t - float(d.reflect_t) < 1.6
	var open: bool = d.stage == "opening" or reflected
	lessons.on_hit(open)
	# the answer to the spell she is gathering scatters it: a long opening
	if d.stage == "windup" and d.pattern != null and (ANSWERS.get(d.pattern, []).has(el) or reflected):
		_break_cast(d, "reflected" if reflected else "broken")
	if d.phase >= 2 and el == "wind" and not d.tumble:
		_tumble(d)
		if d.hit_lock > 0.0:
			return
	var raw := clampf(damage if damage > 0.0 else power * 7.0, 1.0, 22.0)
	# outside an opening she bats spells aside: a graze; an opening is worth so much and no more
	var graze := 0.1 if el == "sun" or el == "" else 0.2
	var amount := roundf(raw * (1.0 if d.stage == "opening" or open else graze))
	if open or d.stage == "opening":
		if reflected and not d.reflect_paid:
			d.reflect_paid = true
			d.budget += 6.0
		if d.budget <= 0.0:
			amount = roundf(raw * graze)
		else:
			amount = minf(amount, d.budget)
			d.budget -= amount
	amount = minf(d.hp, maxf(1.0, amount))
	var before: float = d.hp
	var floor_hp := lessons.min_hp(d)   # a lesson still open in this movement: she does not fall past it yet
	d.hp = maxf(minf(d.hp, floor_hp), d.hp - amount) if floor_hp > 0.0 else maxf(0.0, d.hp - amount)
	d.log.hits = float(d.log.hits) + (before - float(d.hp))
	d.hit_lock = 0.22
	var n = _fran()
	if n:
		S.scenes.burst(n.pos + Vector3(0, 1.15, 0), Color("ebd2ab"), 0.6)
	var Cast = G.sys("cast")
	if Cast:
		Cast.gesture("fran", "hit" if open else "guard")
	_safe_save(d)


func _say(key: String) -> void:
	var ui = G.sys("ui")
	if ui and G.has_text("combat.spar." + key):
		ui.toast(G.t("combat.spar." + key), {"dur": 1.4})


func _break_cast(d: Dictionary, key: String) -> void:
	_circle_off()
	S.stubs.clear(func(x): return x.get("data", {}).get("fran_spar", -1) == d.id and x.has("r"))
	d.stage = "opening"
	d.wait = 2.6
	d.budget = float(d.M.budget[d.phase] + d.M.bonus)
	d.chain = []
	d.log.fired = int(d.log.fired) + 1
	_say(key)
	G.emit("spar:broken", {"pattern": d.pattern})
	d.pattern = null


func _tumble(d: Dictionary) -> void:
	d.tumble = true
	d.dive = null
	_circle_off()
	d.stage = "opening"
	d.wait = 2.8
	d.budget = float(d.M.budget[d.phase] + d.M.bonus)
	d.chain = []
	_say("tumble")
	G.emit("spar:tumble", {})


## stubs.gd: one of her bolts / marks reached the heroine (dealt = the hp she lost).
func on_player_hit(dealt: float, data) -> void:
	var d = duel
	if d == null or not (data is Dictionary) or data.get("fran_spar", -1) != d.id:
		return
	d.log.taken = float(d.log.taken) + dealt
	var P = G.sys("player")
	if P and P.damage_floor != null and P.hp <= float(P.damage_floor) + 0.01:
		d.exhausted = true


func _on_clash(e) -> void:
	var d = duel
	if d == null or not (e is Dictionary) or not (str(e.get("result", "")) in ["block", "reflect"]):
		return
	var P = G.sys("player")
	if e.get("defender") != null and e.get("defender") != P:
		return
	d.log.blocked = int(d.log.blocked) + 1
	if e.result == "reflect":
		d.log.reflected = int(d.log.reflected) + 1
		d.reflect_t = d.t
	_safe_save(d)


func _safe_save(d: Dictionary) -> void:
	if d.story:
		S.save()


# ---- her movements (the stand-in engine) -----------------------------------------------------------------------------------------

func _place(d: Dictionary) -> Vector3:
	var t: float = d.t
	var out: Vector3
	if d.phase < 2 or d.tumble:
		if d.tumble:
			return Vector3(d.cur.x, _ground(d.cur.x, d.cur.z), d.cur.z)
		out = base + Vector3(sin(t * 0.44) * 4.7, 0, -4.4 - cos(t * 0.37) * 2.2)
		out.y = _ground(out.x, out.z) + (2.1 + 0.36 * sin(t * 1.7) if d.phase == 1 else 0.0)
		return out
	if d.dive != null:
		var k := minf(1.0, d.dive.t / d.dive.dur)
		out = (d.dive.from as Vector3).lerp(d.dive.to, k)
		out.y = _ground(out.x, out.z) + 3.2 - sin(k * PI) * 1.4 + (1.0 - k) * 2.5 * (1.0 - k)
		return out
	if d.stage == "opening" and d.landed != null:
		out = d.landed
		out.y = _ground(out.x, out.z) + 1.3 + 0.2 * sin(t * 2.0)
		return out
	# circling the clearing on her broom; she sinks lower while she is open
	out = Vector3(base.x + cos(d.orbit) * 10.0, 0, base.z + sin(d.orbit) * 10.0)
	out.y = _ground(out.x, out.z) + (3.0 if d.stage == "opening" else 6.2) + 1.2 * sin(t * 1.3)
	return out


func _pose(d: Dictionary, dt: float) -> void:
	var P = G.sys("player")
	var want := _place(d)
	var k := 40.0 if d.dive != null else (3.2 if d.phase >= 2 else 6.0)
	d.cur = (d.cur as Vector3).lerp(want, minf(1.0, dt * k))
	var flying: bool = d.phase >= 2 and not d.tumble
	var yaw: float = d.yaw
	if flying and (d.dive != null or d.stage == "rest"):
		var dv: Vector3 = want - d.cur
		if dv.length_squared() > 1e-4:
			yaw = atan2(dv.x, dv.z)
		if d.dive != null:
			yaw = atan2(d.dive.to.x - d.dive.from.x, d.dive.to.z - d.dive.from.z)
	elif P:
		yaw = atan2(P.pos.x - d.cur.x, P.pos.z - d.cur.z)
	d.yaw = yaw
	var Cast = G.sys("cast")
	if Cast:
		Cast.air_pose("fran", d.cur, yaw, d.phase >= 1 and not d.tumble)


func _wand(d: Dictionary) -> Vector3:
	var c: Vector3 = d.cur
	return c + Vector3(sin(d.yaw) * 0.6, 1.35, cos(d.yaw) * 0.6)


func _circle_on(d: Dictionary, color: Color) -> void:
	if _circle == null:
		_circle = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.8
		tm.outer_radius = 0.87
		_circle.mesh = tm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_circle.material_override = m
		(G.world_root if G.world_root else self).add_child(_circle)
	(_circle.material_override as StandardMaterial3D).albedo_color = color
	_circle.visible = true
	_circle_follow(d)


func _circle_follow(d: Dictionary) -> void:
	if _circle == null or not _circle.visible:
		return
	_circle.global_position = _wand(d)
	var P = G.sys("player")
	if P:
		var to: Vector3 = P.pos + Vector3(0, 0.95, 0)
		if to.distance_to(_circle.global_position) > 0.05:
			_circle.look_at(to, Vector3.UP)
			_circle.rotate_object_local(Vector3.RIGHT, PI / 2)
	_circle.scale = Vector3.ONE * (1.0 + maxf(0.0, d.wait) * 0.45)


func _circle_off() -> void:
	if _circle:
		_circle.visible = false


func _bolt(d: Dictionary, from: Vector3, dir: Vector3, o: Dictionary) -> void:
	var opts := {"pos": from, "dir": dir, "team": "enemy", "data": {"fran_spar": d.id}}
	opts.merge(o, true)
	S.stubs.shoot(opts)


func _aim_dir(d: Dictionary, from: Vector3) -> Vector3:
	var P = G.sys("player")
	return ((P.pos + Vector3(0, 0.95, 0)) - from).normalized() if P else Vector3.FORWARD


func _tell(d: Dictionary, pat: String) -> void:
	var Cast = G.sys("cast")
	var c: Color = COLORS[int(d.log.fired) % 3]
	match pat:
		"fan": c = Color("e2b974")
		"rain": c = Color("ffe9b0")
		"bubbles": c = Color("9ed0dd")
		"frost": c = Color("bfefff")
		"volley": c = Color("b89de3")
	if pat == "dive":
		var P = G.sys("player")
		var from: Vector3 = d.cur
		var dir := Vector3(P.pos.x - from.x, 0, P.pos.z - from.z)
		var l := maxf(4.0, dir.length())
		dir /= l
		var to := Vector3(P.pos.x + dir.x * 9.0, 0, P.pos.z + dir.z * 9.0)
		if to.distance_to(base) > 20.0:
			to = base + (to - base).normalized() * 20.0
		d["next"] = {"from": from, "to": to, "dur": (l + 9.0) / 17.0, "t": 0.0, "drop": 0.0}
	else:
		_circle_on(d, c)
	if Cast:
		Cast.gesture("fran", "cast_raise" if d.phase else "cast_throw")


func _fire(d: Dictionary, pat: String) -> void:
	var P = G.sys("player")
	var from := _wand(d)
	var dir := _aim_dir(d, from)
	match pat:
		"bolt":
			var k := int(d.log.fired) % 3
			var el: String = ["wind", "ice", "water"][k]
			var offs := [0.0] if d.phase == 0 else [0.0, -0.23, 0.23]
			for off in offs:
				_bolt(d, from + dir * 0.3, dir.rotated(Vector3.UP, off), {"el": el, "speed": 11.0 if d.phase else 9.0, "size": 0.36,
					"radius": 0.28, "damage": 9.0 if d.phase else 11.0, "life": 2.5, "color": COLORS[k]})
		"fan", "volley":
			var n := 5 if pat == "fan" else 6
			var spread := 0.62 if pat == "fan" else 0.85
			for i in n:
				var a := -spread / 2.0 + spread * float(i) / float(n - 1)
				_bolt(d, from, dir.rotated(Vector3.UP, a), {"el": "sun", "speed": 11.5 if pat == "fan" else 13.0, "size": 0.34,
					"damage": 9.0, "turn": 0.25, "life": 3.0, "color": COLORS[(int(d.step) + i) % 3]})
		"bubbles":
			for i in 3:
				_bolt(d, from, dir.rotated(Vector3.UP, -0.5 + 0.5 * i), {"el": "water", "speed": 7.0, "size": 0.55, "damage": 9.0,
					"turn": 1.3, "life": 5.0})
		"rain":
			for i in 7:
				var a := float(i) * 2.39996
				var r := 4.2 * sqrt(float(i) / 7.0)
				var p: Vector3 = P.pos + Vector3(cos(a) * r, 0, sin(a) * r)
				p.y = _ground(p.x, p.z)
				S.stubs.mark({"pos": p, "radius": 1.1, "delay": 1.0 + 0.12 * i, "damage": 10.0, "el": "sun", "data": {"fran_spar": d.id}})
		"frost":
			var p: Vector3 = P.pos
			p.y = _ground(p.x, p.z)
			S.stubs.mark({"pos": p, "radius": 1.9, "delay": 1.25, "damage": 11.0, "el": "ice", "data": {"fran_spar": d.id}})
			for i in 2:
				_bolt(d, from, dir.rotated(Vector3.UP, -0.25 + 0.5 * i), {"el": "ice", "speed": 16.0, "size": 0.42, "damage": 8.0, "turn": 0.1})
		"dive":
			d.dive = d.get("next")
			d["next"] = null


func _next_pattern(d: Dictionary) -> String:
	if d.chain.size():
		return str(d.chain.pop_front())
	var list: Array = CYCLE[d.phase]
	var id = list[int(d.step) % list.size()]
	d.step += 1
	if id is Array:
		d.chain = id.slice(1)
		return str(id[0])
	return str(id)


func _windup(d: Dictionary, pat: String) -> float:
	var w = WINDUP[pat]
	return float(w[1 if d.phase else 0]) if w is Array else float(w)


func _open(d: Dictionary, pat: String) -> float:
	var w = OPEN[pat]
	return float(w[1 if d.phase else 0]) if w is Array else float(w)


func tick(dt: float) -> void:
	var id: String = S.current_id()
	var v = S.vars()
	if duel == null and id == "duel" and v is Dictionary and str(v.get("franResult", "")) == "":
		start(true)
	var d = duel
	if d == null:
		return
	if d.story and id != "duel":
		stop("", false)
		return
	if G.mode != "play":
		return
	if not S.near(base, 36.0):
		stop("left", false)
		var Cast = G.sys("cast")
		if Cast:
			Cast.stage(true)
		return
	if d.waiting:
		_ready_teacher(d)
		return
	d.t += dt
	d.hit_lock = maxf(0.0, d.hit_lock - dt)
	if d.hp > 0.0:
		lessons.tick(dt)
	if _combat_bout:
		return   # combat runs the fight; the story only keeps the lessons and the outcome
	d.wait -= dt
	var M: Dictionary = d.M
	# a new movement begins at a rest, never in the middle of an opening or a chain (nor before its lessons are done)
	if d.stage == "rest" and d.chain.is_empty() and d.phase < M.last and (d.hp <= M.phaseAt[d.phase + 1] or float(d.log.fired) >= M.castAt[d.phase + 1]) and lessons.allows(d.phase + 1):
		d.phase += 1
		d.step = 0
		d.tumble = false
		if d.phase == 2:
			d.orbit = atan2(d.cur.z - base.z, d.cur.x - base.x)
		var ui = G.sys("ui")
		if ui:
			ui.toast(G.t("story.spar.phase" if d.phase == 1 else ("combat.spar.air" if d.phase == 2 else "combat.spar.finale")), {"icon": "wind", "dur": 3})
		G.emit("spar:phase", {"phase": d.phase})
	if d.phase >= 2 and d.dive == null and not d.tumble and d.stage != "opening":
		d.orbit += dt * (0.95 if d.phase == 3 else 0.75)
	# the dive: rake the ground under her with stardust, then land at the far end (an opening)
	if d.dive != null:
		var dv: Dictionary = d.dive
		dv.t += dt
		dv.drop -= dt
		if dv.drop <= 0.0 and dv.t > dv.dur * 0.15 and dv.t < dv.dur * 0.9:
			dv.drop = 0.13
			var down := Vector3((dv.to.x - dv.from.x) * 0.02, -1, (dv.to.z - dv.from.z) * 0.02).normalized()
			_bolt(d, (d.cur as Vector3) + Vector3(0, 0.9, 0), down, {"el": "sun", "speed": 18.0, "size": 0.3, "damage": 8.0, "life": 1.2})
		if dv.t >= dv.dur:
			d.landed = dv.to
			d.dive = null
			d.wait = _open(d, "dive")
	_pose(d, dt)
	if d.hp <= 0.0 or d.exhausted or (float(d.log.fired) >= M.hold and int(d.log.attempts) + int(d.log.dodged) + int(d.log.blocked) > 0):
		stop("break" if d.hp <= 0.0 else ("yield" if d.exhausted else "hold"))
		return
	if d.stage == "windup":
		_circle_follow(d)
	if lessons.holds and d.stage == "rest":
		d.wait = maxf(d.wait, 0.2)   # a lesson has the stage: she waits
	if d.wait <= 0.0 and d.dive == null:
		if d.stage == "rest":
			d.pattern = _next_pattern(d)
			d.stage = "windup"
			d.wait = _windup(d, d.pattern) * float(M.windup) * (0.8 if d.phase == 3 else 1.0)
			d.tumble = false
			_tell(d, d.pattern)
			if d.pattern != "bolt":
				_say(d.pattern)
		elif d.stage == "windup":
			_circle_off()
			_fire(d, d.pattern)
			d.log.fired = int(d.log.fired) + 1
			var Cast = G.sys("cast")
			if Cast:
				Cast.gesture("fran", "cast_throw")
			if d.chain.size():
				# a combo: straight on to the next spell, no opening in between
				d.stage = "rest"
				d.budget = float(M.rest)
				d.wait = 0.35
			else:
				d.stage = "opening"
				d.budget = float(M.budget[d.phase])
				d.wait = _open(d, d.pattern) * float(M.open)
			_safe_save(d)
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
		if ui:
			ui.boss_bar({"name": G.t("story.spar.name"), "hp": d.hp, "max": d.max, "kind": "duel", "element": "wind",
				"sub": G.t("story.spar." + ("open" if d.stage == "opening" else ("read" if d.stage == "windup" else "ready")))})
