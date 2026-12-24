extends Node
## G.sys("spells"): her 灵诀 (web src/spells/spells.js) — the book, the player's cast input (tap / charge .9 s / channel /
## hold), the aim, cooldowns, mana, the 金冠 gauge, learning, and the raw cast() for anyone. The effects live in
## forms / projectiles / entities / fusions / arts (preloaded helpers). See docs/systems/magic.md.
##
## Input (web playerInput): attack = the charm stream (3 / s); cast = the selected element (tap = small; level 2: hold .9 s
## and release = big; 天照 big fires at full charge and runs while held); el1..el8 / mouse wheel select; guard (hold),
## summon (式神), ultimate (金冠, needs a full gauge). Casts start the element's clip and leave the hand on its release
## mark (castPlan). Gauge: her reactions +.028 + .01 × min(4, count); her combos +.06 big / +.03; clashes +.05;
## deflects +.03; perfect reflects +.08.

const Book := preload("res://systems/spells/book.gd")
const Projectiles := preload("res://systems/spells/projectiles.gd")
const Forms := preload("res://systems/spells/forms.gd")
const Entities := preload("res://systems/spells/entities.gd")
const Fusions := preload("res://systems/spells/fusions.gd")
const Arts := preload("res://systems/spells/arts.gd")
const Split := preload("res://systems/input/split.gd")

const CHARGE_TIME := 0.9
const CHARM_RATE := 1.0 / 3.0
const BUFFER := 0.12
const POWER_WINDUP := 0.185
const BEAM_LEN := 42.0
const BEAM_TICK := 0.12
## One key, two arts: [the craft art on a tap, the key's action, the spell art when held].
const KEY_ARTS := [["thread", "summon", "shikigami"], ["rewind", "ultimate", "kinkan"]]
const LIST_IDS := ["charm", "fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon", "guard", "shikigami", "kinkan"]

var proj
var forms
var entities
var fusions
var arts
var sources                          # sources.gd: where the five extra arts come from
var time := 0.0
## what the knots on her broom have changed (systems/knots): the next gust costs nothing; the element of a bolt she sent
## back lies on her next lent_n charms; the charms' pause times charm_k
var free_gust := false
var lent := ""
var lent_n := 0
var charm_k := 1.0
var time_bubbles: Array = []
var timers: Array = []
## where she aims: {point, dir, target (a foe / reactor under the crosshair or locked), body} — mirrored to player.aim
## Optional precision prop for a live wind exercise. One query on release.
var wind_focus := Callable()
## An active stage can handle an aimed release at a specific prop.
var prop_cast := Callable()
var aim := {"point": Vector3.ZERO, "dir": Vector3(0, 0, 1), "target": null, "body": null}
## the spell rows the ui reads: {id, element, art, name, desc, small, big, small_desc, big_desc, level, cost {small, big,
## per_sec}, cd {small, big}, damage {small, big}, color, icon}
var list: Array = []

var charging := false
var _charge := 0.0
var _charge_done := false
var _charge_em = null
var _charge_id := ""
var _charm_t := 0.0
var _queued := ""
var _queued_form := ""
var _tap := false
var _charm_n := 0
var _beam = null
var _guard_h = null
var _guard_wait := false
var _cd := {}
var _away := {}                 # element -> time it is hers again (stolen: hold_back)
var _pending: Array = []
var _toast_t := {}
var _gauge_full_shown := false
var _wheel := 0
var _local_state := {"spells": {}, "abilities": {}, "selectedSpell": null, "gauge": 0.0, "upgrades": {}}
var _clips := {}
var _cast_of := {}
var _rows_t := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _excl: Array[RID] = []


func setup() -> void:
	proj = Projectiles.new(self)
	forms = Forms.new(self)
	entities = Entities.new(self)
	fusions = Fusions.new(self)
	arts = Arts.new(self)
	sources = preload("res://systems/spells/sources.gd").new(self)
	var cl = G.data("actors.clips", {})
	if cl is Dictionary:
		_clips = cl.get("CLIPS", {})
		_cast_of = cl.get("CAST_OF", {})
	_ray.collision_mask = 1
	for id in LIST_IDS:
		list.append(_entry(id))
	G.on("spell:cast", _smear_start)
	G.on("element:reaction", _on_reaction)
	G.on("element:combo", _on_combo)
	G.on("player:died", _on_died)
	G.on("player:dodge", _break_gesture)
	G.on("player:damaged", _break_gesture)
	G.mode_changed.connect(_on_mode)
	var inp = G.sys("input")
	if inp:
		inp.split.arts = key_arts
	if G.params.has("allspells"):
		learn_all()
	var sel = selected
	if sel == null or not knows(str(sel)):
		_state_set("selectedSpell", _first_known())
	_gauge_full_shown = gauge >= 1.0
	_refresh_rows()


## A game begins or is loaded.
func start(loaded := false) -> void:
	sources.start(loaded)
	_refresh_rows()


# ---------------------------------------------------------------------------------------------------------------------
# state (the save's G.state; a local one when there is no save system)
# ---------------------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s = G.sys("save")
	if s and s.get("state") is Dictionary:
		var st: Dictionary = s.state
		for k in ["spells", "abilities", "upgrades"]:
			if not (st.get(k) is Dictionary):
				st[k] = {}
		return st
	return _local_state


func _state_set(k: String, v) -> void:
	state()[k] = v


func is_element(id: String) -> bool:
	return Book.ELEMENT_ORDER.has(id)


func level(id: String) -> int:
	var st := state()
	if is_element(id):
		return int(st.spells.get(id, 0))
	if id == "charm":
		return 1
	return 1 if st.abilities.get(id, false) else 0


func knows(id: String) -> bool:
	return level(id) > 0


func _first_known():
	for id in Book.ELEMENT_ORDER:
		if knows(id):
			return id
	return null


var selected:
	get:
		var s = state().get("selectedSpell")
		return s if s is String and s != "" else null


var gauge: float:
	get:
		return clampf(float(state().get("gauge", 0.0)), 0.0, 1.0)
	set(v):
		state()["gauge"] = clampf(v, 0.0, 1.0)


var charge: float:
	get:
		return _charge if charging and level(_charge_id) >= 2 else 0.0


var projectiles: Array:
	get:
		return proj.list if proj else []


var holding:
	get:
		return arts.holding if arts else null


## seconds since her guard went up (INF while it is down): the perfect-guard reflect window (.25 s) for others
var guard_age: float:
	get: return float(arts.guard.t) if arts and arts.guard != null and arts.guard.alive else INF

var guarding: bool:
	get:
		return _guard_h != null


var beaming: bool:
	get:
		return _beam != null


func _entry(id: String) -> Dictionary:
	var d: Dictionary = Book.BOOK[id]
	var has_big: bool = d.has("big")
	var k := "spells.book." + id + "."
	return {
		"id": id, "element": d.element, "art": not is_element(id),
		"name": G.t(k + "name"), "desc": G.t(k + "desc"), "small": G.t(k + "small"), "big": G.t(k + "big") if has_big else "",
		"small_desc": G.t(k + "smallDesc"), "big_desc": G.t(k + "bigDesc") if has_big else "",
		"level": level(id),
		"cost": {"small": d.small.cost, "big": d.big.cost if has_big else 0, "per_sec": d.big.get("per_sec", 0) if has_big and d.big.has("per_sec") else d.small.get("per_sec", 0)},
		"cd": {"small": d.small.cd, "big": d.big.cd if has_big else 0},
		"damage": {"small": Book.damage_of(id, "small"), "big": Book.damage_of(id, "big") if has_big else 0},
		"color": Book.color(id), "icon": id if not is_element(id) else "el_" + id,
	}


func _refresh_rows() -> void:
	for row in list:
		row.level = level(row.id)


# ---------------------------------------------------------------------------------------------------------------------
# helpers the effects use (fx / audio / camera through G.sys, all optional)
# ---------------------------------------------------------------------------------------------------------------------
func _fx():
	return G.sys("fx")


func flourish(kind: String, p: Vector3, axis: Vector3, radius: float, life: float) -> void:
	var fx = _fx()
	if fx and fx.has_method("flourish"):
		fx.flourish(kind, p, axis, radius, life)


func burst(name: String, pos: Vector3, o: Dictionary = {}) -> void:
	var fx = _fx()
	if fx and fx.has_method("burst"):
		fx.burst(name, pos, o)


func ring(pos: Vector3, o: Dictionary = {}) -> void:
	var fx = _fx()
	if fx and fx.has_method("ring"):
		fx.ring(pos, o)


func sigil(pos: Vector3, o: Dictionary = {}):
	var fx = _fx()
	if fx and fx.has_method("sigil"):
		return fx.sigil(pos, o)
	return null


func bolt(from: Vector3, to: Vector3, o: Dictionary = {}) -> void:
	var fx = _fx()
	if fx and fx.has_method("bolt"):
		fx.bolt(from, to, o)


## a short flash of light; `web` is the web's point-light intensity (candela): fx budgets it as the web's flash lights
## do (fx/lights.gd flash_cd: 220 cd -> 80, reach 35 m, decay 2)
func flash(pos: Vector3, color: Color, web: float, dur: float, rng: float) -> void:
	var fx = _fx()
	if fx and fx.has_method("flash_cd"):
		fx.flash_cd(pos, color, web, dur, rng)


func sky_flash(color: Color, k: float) -> void:
	var fx = _fx()
	if fx and fx.has_method("sky_flash"):
		fx.sky_flash(color, k)


func text(pos: Vector3, s: String, o: Dictionary = {}) -> void:
	var cb = G.sys("combat")
	if cb and cb.has_method("text"):
		cb.text(pos, s, o)


func sfx(name: String, pos = null, vol := 1.0, pitch := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		var o := {"vol": vol, "pitch": pitch}
		if pos is Vector3:
			o.pos = pos
		a.sfx(name, o)


## camera shake, fading with the distance from the camera (gone beyond ~55 m)
func shake(amount: float, pos = null) -> void:
	var fx = _fx()
	if fx == null or not fx.has_method("shake") or not (amount > 0.0):
		return
	var f: Vector3 = G.camera.global_position if G.camera else Vector3.ZERO
	var d: float = (pos as Vector3).distance_to(f) if pos is Vector3 else 0.0
	var k := clampf(1.15 - d / 55.0, 0.0, 1.0)
	if k > 0.02:
		fx.shake(amount * k, 0.3)


func hitstop(sec: float) -> void:
	var cb = G.sys("combat")
	if cb and cb.has_method("hitstop"):
		cb.hitstop(sec)


func quality() -> float:
	return clampf(float(G.quality.get("particles", 1.0)), 0.3, 1.0)


func after(sec: float, fn: Callable) -> void:
	timers.append({"t": sec, "fn": fn})


func toast(key: String, params: Dictionary = {}) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_toast_t.get(key, -9.0)) < 1.4:
		return
	_toast_t[key] = now
	var ui = G.sys("ui")
	if ui and ui.has_method("toast"):
		ui.toast(G.t("spells.msg." + key, params), {"dur": 1.6, "urgent": key != "gaugeFull"})
	if key == "noMana" or key == "cooldown":
		sfx("ui_error", null, 0.5)


## time scale at pos for something on `team` (the moon's time bubbles of the other team slow it to .25)
func bubble_scale(pos: Vector3, team: String) -> float:
	var s := 1.0
	for b in time_bubbles:
		if team != "" and b.team == team:
			continue
		if pos.distance_squared_to(b.pos) < b.radius * b.radius:
			s = minf(s, float(b.get("scale", 0.25)))
	return s


## The smear of her hand through a cast's follow-through: a short ribbon in the spell's colour that trails her wand hand
## for 0.2 s from the release (fx trail). One at a time; a new cast cuts the last one off.
var _smear = null
var _smear_t := 0.0
const SMEAR_SKIP := ["guard", "moon", "sun"]

func _smear_start(ev) -> void:
	if not (ev is Dictionary) or ev.get("team", "") != "player":
		return
	var c = ev.get("caster")
	if not (c is String and c == "player") and not is_same(c,G.sys("player")):
		return
	var id := str(ev.get("spell", ""))
	if id in SMEAR_SKIP and str(ev.get("form", "")) != "big":
		return
	var fx = _fx()
	if fx == null or not fx.has_method("trail"):
		return
	if _smear != null:
		_smear.stop()
	var big := str(ev.get("form", "")) == "big"
	_smear = fx.trail({"pos": _focus_pos(), "width": 0.3 if big else 0.2, "life": 0.18 if big else 0.13, "intensity": 2.4 if big else 1.9,
		"color": Book.color(id)})
	_smear_t = 0.24 if big else 0.18


func _smear_step(dt: float) -> void:
	if _smear == null:
		return
	_smear_t -= dt
	_smear.push(_focus_pos())
	if _smear_t <= 0.0:
		_smear.stop()
		_smear = null


## Use the visible tip for charge light and the release ribbon. The
## simulation still launches from the original hand point and aim ray.
func _focus_pos() -> Vector3:
	var p = G.sys("player")
	if p and p.actor is Actor:
		var pose: ActorPose = p.actor.pose
		if pose and pose.motion and pose._holding(0):
			var tip := pose._held[0].to_global(Vector3(0, 0.265, 0))
			if tip.distance_squared_to(p.pos) < 9.0:
				return tip
	return hand_pos()


## her right hand (where her spells leave): the hand bone when the actor has one, else in front of her chest
func hand_pos() -> Vector3:
	var P = G.sys("player")
	if P == null:
		return Vector3.ZERO
	var actor = P.get("actor")
	if actor and actor.has_method("bone_pos"):
		var hp = actor.bone_pos("handR")
		if hp is Vector3 and hp.distance_squared_to(P.pos) < 9.0:
			return hp
	var yaw: float = P.yaw
	return P.pos + Vector3(sin(yaw) * 0.45, 1.3 if P.on_broom else 1.25, cos(yaw) * 0.45)


func add_gauge(k: float, team := "player") -> void:
	if team != "player" or not (k > 0.0):
		return
	var before := gauge
	gauge = before + k
	if gauge >= 1.0 and before < 1.0 and not _gauge_full_shown:
		_gauge_full_shown = true
		if knows("kinkan"):
			toast("gaugeFull")
			sfx("bell_small", null, 0.6)
	if gauge < 1.0:
		_gauge_full_shown = false


func _on_reaction(e) -> void:
	if e is Dictionary and str(e.get("team", "")) == "player" and not e.get("fusion", false):
		add_gauge(0.028 + 0.01 * mini(4, int(e.get("count", 1))))


func _on_combo(e) -> void:
	if e is Dictionary and str(e.get("team", "")) == "player" and not e.get("quiet", false):
		add_gauge(0.06 if e.get("big", false) else 0.03)


## A dodge or an unguarded hit takes the upper layer immediately. Only
## reservations still waiting for the release tick are reversible. Never
## remove a projectile already in flight or restart an unrelated gesture.
func _break_gesture(event) -> void:
	if event is Dictionary and (event.get("dot", false) or event.get("guarded", false)):
		return
	var p = G.sys("player")
	if p == null:
		return
	_clear_input()
	var interrupted := charging or _beam != null or not _pending.is_empty() or _guard_h != null
	if _guard_h != null:
		arts.stop_guard()
		_guard_h = null
	for q in _pending:
		_refund(q)
	_pending.clear()
	_stop_beam()
	_stop_charge()
	if p.get("actor") is Actor:
		var actor: Actor = p.actor
		var top := actor.upper_state
		if top.begins_with("cast_") or top.begins_with("charm_") or top.begins_with("kinkan_"):
			actor.stop("upper", 0.074)
			interrupted = true
		if actor.pose and actor.pose.motion and (interrupted or actor.pose.motion.focus.amount > 0.0):
			actor.pose.motion.interrupt()
		if interrupted:
			p.face_aim_t = 0.0
			p.face_yaw = null


## A gesture that was cut before anything left her hand costs nothing.
func _refund(q: Dictionary) -> void:
	var p = G.sys("player")
	if p and q.cost > 0.0:
		p.add_mana(q.cost)
	elif q.id == "wind":             # it was the free one (systems/knots)
		free_gust = true
	_cd.erase(q.id + ":" + q.form)
	if q.id == "kinkan":
		gauge = 1.0


func _on_died(_e) -> void:
	_clear_input()
	_pending.clear()
	_stop_beam()
	_stop_charge()
	if _guard_h != null:
		arts.stop_guard()
		_guard_h = null


func _on_mode(m: String) -> void:
	if m != "play":
		_clear_input()
		_stop_charge()
	if m == "title":
		clear()


# ---------------------------------------------------------------------------------------------------------------------
# clashes
# ---------------------------------------------------------------------------------------------------------------------
## a hostile spell projectile against her raised guard (arts)
func guard_check(p, a: Vector3, b: Vector3) -> bool:
	return arts.guard_check(p, a, b)


static func _weight(p) -> float:
	return p.power * (2.2 if p.form == "big" else (0.45 if p.shape == "charm" else 1.0))


## two opposed spell projectiles meet (web S.clash): fire × water = steam, fire × ice / sun × moon cancel, thunder ×
## water conducts (+.3 power), else the heavier one goes on with power × (wa − wb) / wa (cancel when within 18 %)
func clash(a, b) -> void:
	var A: String = a.el
	var B: String = b.el
	var pos: Vector3 = (a.pos + b.pos) * 0.5
	var wa := _weight(a)
	var wb := _weight(b)
	var result := ""
	var E = G.sys("elements")
	if (A == "fire" and B == "water") or (A == "water" and B == "fire"):
		result = "steam"
		burst("steam", pos, {"scale": 2.2, "power": 1.5})
		burst("clash", pos, {"color": Book.color("fire"), "color2": Book.color("water")})
		sfx("steam_sizzle", pos, 1.1)
		if E:
			E.apply("water", pos, 2.5, 0.5, {"team": "neutral", "no_ground": true})
		proj.release(a, "clash")
		proj.release(b, "clash")
	elif (A == "fire" and B == "ice") or (A == "ice" and B == "fire"):
		result = "cancel"
		burst("steam", pos, {"scale": 1.2})
		burst("splash", pos, {"scale": 0.8})
		sfx("steam_sizzle", pos, 0.7)
		proj.release(a, "clash")
		proj.release(b, "clash")
	elif (A == "thunder" and B == "water") or (A == "water" and B == "thunder"):
		result = "conduct"
		var th = a if A == "thunder" else b
		var wt = a if A == "water" else b
		bolt(wt.pos, th.pos, {"color": Book.color("thunder"), "branches": 4, "dur": 0.3})
		if E:
			E.apply("thunder", pos, 4.0, 1.0, {"source": th.owner, "team": th.team, "damage": roundf(th.damage * 0.6)})
		th.power += 0.3
		proj.release(wt, "clash")
	elif (A == "sun" and B == "moon") or (A == "moon" and B == "sun"):
		result = "cancel"
		burst("clash_big", pos, {"color": Book.color("sun"), "color2": Book.color("moon"), "scale": 0.7})
		proj.release(a, "clash")
		proj.release(b, "clash")
	elif absf(wa - wb) < 0.18 * maxf(wa, wb):
		result = "cancel"
		burst("clash", pos, {"color": a.color, "color2": b.color, "scale": 1.0 + 0.3 * maxf(wa, wb)})
		proj.release(a, "clash")
		proj.release(b, "clash")
	else:
		var win = a if wa > wb else b
		var lose = b if win == a else a
		result = "a" if win == a else "b"
		var ww := _weight(win)
		var wl := _weight(lose)
		win.power = maxf(0.2, win.power * (ww - wl) / ww)
		burst("clash", pos, {"color": win.color, "color2": lose.color, "scale": 0.9})
		proj.release(lose, "clash")
	sfx("hit_heavy", pos, 0.7)
	shake(0.15, pos)
	if a.team == "player" or b.team == "player":
		add_gauge(0.05)
	G.emit("spell:clash", {"pos": pos, "a": A, "b": B, "result": result})


## her spell projectile meets a foe bolt (combat owns those): combat releases the bolt and draws the clash; the same
## weight rule decides whether her shot goes on
func clash_shot(p, shot) -> void:
	var cb = G.sys("combat")
	var sel: String = str(shot.get("el", "")) if shot is Dictionary else str(shot.get("el"))
	var spw: float = float(shot.get("power", 1.0)) if shot is Dictionary else float(shot.get("power"))
	var wa := _weight(p)
	var wb := spw
	var pos: Vector3 = p.pos
	if cb and cb.has_method("clash_shot"):
		cb.clash_shot(shot, p.el, pos)
	else:
		if shot is Dictionary:
			shot.alive = false
		burst("clash", pos, {"color": p.color, "scale": 1.0})
		G.emit("spell:clash", {"pos": pos, "a": p.el, "b": sel, "result": "clash"})
	if (p.el == "fire" and sel == "water") or (p.el == "water" and sel == "fire") or absf(wa - wb) < 0.18 * maxf(wa, wb) or wb > wa:
		proj.release(p, "clash")
	else:
		p.power = maxf(0.2, p.power * (wa - wb) / wa)
	add_gauge(0.05)


# ---------------------------------------------------------------------------------------------------------------------
# casting
# ---------------------------------------------------------------------------------------------------------------------
func _caster_pos(caster) -> Vector3:
	if caster is String and caster == "player":
		var P = G.sys("player")
		return P.pos if P else Vector3.ZERO
	if caster is Object and is_instance_valid(caster):
		var p = caster.get("pos")
		if p is Vector3:
			return p
		if caster is Node3D:
			return caster.global_position
	return Vector3.ZERO


## her auto-aim: what the crosshair rests on, else the best hostile in a narrow cone (range 38 m, cos .9)
func auto_target(origin: Vector3, dir: Vector3, team: String, rng := 38.0, cone := 0.9, spare_patrol := false):
	var cb = G.sys("combat")
	if team == "player" and cb and cb.lock_obscured:
		# Keep the shot manual through a short loss of sight. Seeking a
		# different creature here would turn a miss into an accidental pull.
		return null
	var t = aim.target
	if t != null and (not (t is Object) or is_instance_valid(t)) and t.get("dead") != true:
		var goal = proj.target_point(t)
		return t if goal is Vector3 and (not cb or cb.clear_segment(origin, goal)) else null
	var best = null
	var bs := -1.0
	if cb and cb.get("enemies") is Array:
		for e in cb.enemies:
			if e == null or not is_instance_valid(e) or e.dead or str(e.get("team")) == team:
				continue
			# Reticle hits and explicit locks still win. Keep an aimed splash on the ground.
			if e is Foe and (e.dormant or (spare_patrol and e.can_stray() and not e.aggro)):
				continue
			var df = e.get("def")
			if df is Dictionary and df.get("disguise", false) and not e.get("aggro"):
				continue
			var tp = proj.target_point(e)
			if tp == null:
				continue
			var w: Vector3 = tp - origin
			var d := w.length()
			if d < 1.0 or d > rng:
				continue
			var c := w.dot(dir) / d
			if c < cone:
				continue
			var s := c - d / (rng * 4.0)
			if s > bs and cb.clear_segment(origin, tp):
				bs = s
				best = e
	var E = G.sys("elements")
	if E:
		for r in E.query_all(origin + dir * rng * 0.5, rng * 0.55):
			if r.foe != null or not proj.hostile(r, team) or not (r.living or r.kind == "creature"):
				continue
			var w: Vector3 = Vector3(r.pos.x, r.cy(), r.pos.z) - origin
			var d := w.length()
			if d < 1.0 or d > rng:
				continue
			var c := w.dot(dir) / d
			if c < cone:
				continue
			var s := c - d / (rng * 4.0)
			if s > bs and (not cb or cb.clear_segment(origin, origin + w)):
				bs = s
				best = r
	return best


## ★ cast(id, form, {caster ("player" | a foe), origin, dir, target, point, team, power, duration, strength}) -> handle.
## The raw effect: no mana, cooldown or knowledge checks (try_cast does those). The same path for foes.
func cast(id: String, form := "small", o: Dictionary = {}) -> Dictionary:
	var def: Dictionary = Book.BOOK.get(id, {})
	if def.is_empty():
		return {}
	if form != "big" or not def.has("big"):
		form = "small"
	var caster = o.get("caster", "player")
	var is_p: bool = caster is String and caster == "player"
	var team: String = str(o.get("team", "player" if is_p else (caster.get("team") if caster is Object and caster.get("team") != null else "enemy")))
	var dir := Vector3.ZERO
	if o.get("dir") is Vector3:
		dir = o.dir
	elif is_p:
		dir = aim.dir
	elif caster is Object and caster.get("dir") is Vector3:
		dir = caster.dir
	elif caster is Object and caster.get("yaw") != null:
		dir = Vector3(sin(float(caster.yaw)), 0, cos(float(caster.yaw)))
	# Unavailable aim points can be represented by an infinite vector.
	# Reject those before normalization or dispatch to combat, FX and story.
	if not dir.is_finite() or (o.get("origin") is Vector3 and not o.origin.is_finite()) or (
			o.get("point") is Vector3 and not o.point.is_finite()):
		return {"failed":true, "spell":id, "form":form, "caster":caster, "team":team, "stop":func(): pass}
	if dir.length_squared() < 1e-6:
		dir = Vector3(0, 0, 1)
	dir = dir.normalized()
	var cp := _caster_pos(caster)
	var origin: Vector3
	if o.get("origin") is Vector3:
		origin = o.origin
	elif is_p:
		origin = hand_pos()
	else:
		var h = caster.get("height") if caster is Object else null
		origin = cp + Vector3(0, (float(h) if h != null else 1.6) * 0.75, 0) + dir * 0.6
	var point = o.get("point") if o.get("point") is Vector3 else (aim.point if is_p else null)
	# A directed water shot without a destination must not lob toward a stale camera point.
	if id == "water" and form == "small" and o.has("dir") and not (o.get("point") is Vector3):
		point = null
	var target = o.get("target") if o.has("target") else null
	if not o.has("target") and is_p and (id == "charm" or def.element == "fire" or id == "water" or id == "ice" or id == "thunder"):
		target = auto_target(origin, dir, team, 38.0, 0.9, id == "water" and form == "small")
		# A bracketed projectile target has a real centre. The camera ray
		# may end in the terrain far behind it, especially at close range.
		if o.get("gesture", false) and target != null and is_same(target, aim.target) and (
				id == "charm" or id == "fire" or (form == "small" and (id == "water" or id == "ice"))):
			var center = proj.target_point(target)
			if center is Vector3 and origin.distance_squared_to(center) > 0.25:
				point = center
	if is_p and point is Vector3 and not o.has("dir"):
		var d: Vector3 = point - origin
		if d.length_squared() > 1.0:
			dir = d.normalized()
	if target != null and (id == "charm" or id == "fire" or id == "thunder") and point == null:
		point = proj.target_point(target)
	var excl = null
	if is_p:
		var P = G.sys("player")
		excl = P.get("body") if P else null
	var c := {"S": self, "id": id, "form": form, "caster": caster, "team": team, "origin": origin, "dir": dir, "point": point,
		"target": target, "power": float(o.get("power", 1.0)), "caster_pos": cp, "duration": o.get("duration"), "strength": o.get("strength"),
		"exclude_body": excl}
	var res: Dictionary = {}
	if is_p and team == "player" and target == null and prop_cast.is_valid():
		c["reticle"] = o.get("gesture",false) and not o.has("dir") and not o.has("origin")
		res = prop_cast.call(c)
	if res.is_empty():
		res = forms.cast(c)
	var pj = res.get("projectile") if is_p else null
	var P2 = G.sys("player")
	if pj != null and pj.alive and P2 and P2.on_broom and (pj.gravity == 0.0 or pj.target != null):
		var v: Vector3 = P2.vel
		pj.vel += Vector3(v.x * 0.8, v.y * 0.5, v.z * 0.8)
		pj.speed = pj.vel.length()
	res.spell = id
	res.form = form
	res.team = team
	res.caster = caster
	if not res.has("stop"):
		res.stop = func(): pass
	if is_p and o.get("gesture", false) and not res.get("failed", false):
		_cue("release", id, form, dir)
	var event := {"caster": caster, "spell": id, "form": form, "pos": origin, "dir": dir, "team": team, "failed": res.get("failed", false)}
	if res.has("prop_shot"):
		event.prop_shot = res.prop_shot
	elif res.get("prop_miss",false):
		event.prop_miss = true
	elif target != null:
		event.tracking = true
	G.emit("spell:cast", event)
	return res


## the gesture and when the spell leaves her hand (web castPlan): {anim, from, delay}
func _plan(id: String, form: String, def: Dictionary, f: Dictionary) -> Dictionary:
	if id == "charm":
		var a: String = ["charm_a", "charm_b", "charm_c"][_charm_n % 3]
		_charm_n += 1
		return {"anim": a, "delay": 0.0}
	if id == "kinkan":
		var d: Dictionary = _clips.get("kinkan_release", {})
		return {"anim": "kinkan_release", "from": 0.24, "delay": (float(d.get("release", 0.62)) - 0.24) / _spd(d)}
	if id == "shikigami":
		var d: Dictionary = _clips.get("cast_summon", {})
		return {"anim": "cast_summon", "delay": float(d.get("release", 0.56)) / _spd(d)}
	if f.anim == "cast_channel" or f.anim == "guard" or def.get("art", false):
		return {"anim": f.anim, "delay": 0.0}
	var st := str(_cast_of.get(def.element, ""))
	if st == "" or not _clips.has(st):
		return {"anim": f.anim, "delay": 0.0}
	if form == "big":
		var d: Dictionary = _clips[st]
		var rel := float(d.get("release", 0.0))
		var from := maxf(0.0, rel - POWER_WINDUP * _spd(d))
		return {"anim": st, "from": from, "delay": (rel - from) / _spd(d)}
	var q: Dictionary = _clips.get(st + "_q", {})
	if q.is_empty():
		return {"anim": f.anim, "delay": 0.0}
	return {"anim": st + "_q", "delay": (float(q.get("release", 0.0)) - float(q.get("from", 0.0))) / _spd(q)}


static func _spd(d: Dictionary) -> float:
	var s = d.get("speed")
	return float(s) if s != null and float(s) > 0.0 else 1.0


func cooldown(id: String, form := "small") -> float:
	return maxf(0.0, maxf(float(_cd.get(id + ":" + form, 0.0)), float(_away.get(id, 0.0))) - time)


## The spell can be cast again at once, if the element is in her hands.
func ready_again(id: String, form := "small") -> void:
	_cd.erase(id + ":" + form)


## An element that is out of her hands for a while (somebody took it); give_back ends it early.
func hold_back(id: String, sec: float) -> void:
	_away[id] = maxf(float(_away.get(id, 0.0)), time + sec)
	if _queued == id:
		_clear_input()
	if _charge_id == id:
		cancel_charge()


func give_back(id: String) -> void:
	_away.erase(id)
	ready_again(id, "small")
	ready_again(id, "big")


func _can_act() -> bool:
	var P = G.sys("player")
	return P != null and not P.dead and G.mode == "play" and P.control and P.state != "climb"


## One element release and one charm tap can wait through the last 120 ms
## of recovery. Do not spend, start a clip or capture aim until accepted.
func _clear_input() -> void:
	_guard_wait = false
	_queued = ""
	_tap = false


func _cue(phase: String, id: String, form := "small", dir := Vector3.ZERO) -> void:
	G.emit("spell:gesture", {"phase": phase, "id": id, "form": form, "color": Book.color(id),
		"dir": dir, "beat": _charm_n % 3})


func _request(id: String, form := "small", buffer := false):
	if buffer:
		var left := cooldown(id, form)
		if left > 0.0 and left <= BUFFER:
			_queued = id
			_queued_form = form
			_cue("queued", id, form)
			return null
	var h = try_cast(id, form, id == "guard" or id == "charm")
	if h == null:
		_cue("denied", id, form)
	return h


## her cast with all the rules: knowledge, cooldown, mana, gauge, the gesture
func try_cast(id: String, form := "small", silent := false):
	var P = G.sys("player")
	if P == null:
		return null
	var def: Dictionary = Book.BOOK.get(id, {})
	if def.is_empty():
		return null
	if not knows(id) or (form == "big" and level(id) < 2 and is_element(id)):
		if not silent:
			toast("unknown")
		return null
	var f: Dictionary = def.get(form, def.small)
	if cooldown(id, form) > 0.0:
		if not silent and float(f.cd) > 1.0:
			toast("cooldown", {"name": G.t("spells.book." + id + "." + ("big" if form == "big" else "small"))})
		return null
	if id == "kinkan" and gauge < 1.0:
		if not silent:
			toast("gaugeEmpty")
		return null
	if id == "shikigami" and arts.cranes != null:
		if not silent:
			toast("cranesOut")
		return null
	var cost := 0.0 if id == "wind" and free_gust else float(f.cost)
	if cost > 0.0 and not P.spend_mana(cost):
		if not silent:
			toast("noMana")
		return null
	if id == "wind":
		free_gust = false
	if id == "kinkan":
		gauge = 0.0
	_cd[id + ":" + form] = time + float(f.cd) * (charm_k if id == "charm" else 1.0)
	var plan := _plan(id, form, def, f) if f.has("anim") else {"delay": 0.0}
	if plan.get("anim", "") != "":
		var ao := {"face_aim": true}
		if plan.has("from"):
			ao.from = plan.from
		P.play_action(plan.anim, ao)
	if float(plan.delay) > 0.02:
		_cue("windup", id, form)
		_pending.append({"t": float(plan.delay), "id": id, "form": form, "cost": cost})
		return {"pending": true, "spell": id, "form": form, "alive": true}
	return _fire(id, form, cost)


func _fire(id: String, form: String, cost: float) -> Dictionary:
	var opts := {"caster": "player", "team": "player", "gesture": true}
	if id == "wind" and form == "small" and wind_focus.is_valid() and aim.target == null:
		var hand := hand_pos()
		var dir: Vector3 = wind_focus.call(hand, aim.dir)
		if dir.length_squared() > 0.99:
			opts.origin = hand
			opts.dir = dir
	if id == "moon" and form == "small" and not arts.holds_for("player"):
		opts.target = arts.moon_target()
	var h := cast(id, form, opts)
	if h.get("failed", false):
		_cue("denied", id, form)
		var P = G.sys("player")
		if cost > 0.0 and P:
			P.add_mana(cost)
		if id == "moon":
			toast("nothingToGrab")
	return h


func _end_channel_pose() -> void:
	# A cancelled charge or a rejected release must not leave the loop
	# running indefinitely. Leave a newer gesture on this layer alone.
	var p = G.sys("player")
	if p and p.actor is Actor:
		p.actor.stop("upper", 0.16, "cast_channel")


## Losing a finger or the app's focus must not count as releasing a charged spell.
func cancel_charge() -> void:
	if charging:
		_stop_charge()


## Gesture cancellation also ends a sustained sun beam, without treating tracking loss as a release.
func cancel_hand_cast() -> void:
	cancel_charge()
	_stop_beam()


func _stop_charge() -> void:
	if charging:
		_end_channel_pose()
	charging = false
	_charge = 0.0
	_charge_done = false
	if _charge_em != null:
		if _charge_em.has_method("remove"):
			_charge_em.remove()
		_charge_em = null


func select(id: String) -> bool:
	if not is_element(id) or not knows(id):
		return false
	if selected == id:
		return true
	_clear_input()
	_state_set("selectedSpell", id)
	if charging:
		_stop_charge()
	G.emit("spell:select", {"id": id})
	sfx("ui_move", null, 0.4)
	return true


func cycle(step: int) -> void:
	var known: Array = []
	for id in Book.ELEMENT_ORDER:
		if knows(id):
			known.append(id)
	if known.is_empty():
		return
	var i := known.find(selected)
	select(known[(i + step + known.size()) % known.size()])


## learn a spell (element: level 1 = small, 2 = big) or an art; persists, emits spell:learned, shows the ceremony
func learn(id: String, lvl := 1, silent := false) -> bool:
	if not Book.BOOK.has(id):
		return false
	var st := state()
	var before := level(id)
	if is_element(id):
		st.spells[id] = maxi(int(st.spells.get(id, 0)), clampi(lvl, 1, 2))
	elif id != "charm":
		st.abilities[id] = true
	var after := level(id)
	if after == before:
		return false
	_refresh_rows()
	G.emit("spell:learned", {"id": id, "level": after})
	if is_element(id) and selected == null:
		select(id)
	if not silent:
		var big := after >= 2 and before >= 1
		var ui = G.sys("ui")
		if ui and ui.has_method("learn_spell"):
			var k := "spells.book." + id + "."
			var o := {"id": id, "element": Book.BOOK[id].element, "name": G.t(k + ("big" if big else "name")), "desc": G.t(k + ("bigDesc" if big else "desc"))}
			if not is_element(id):
				o.icon = id
			ui.learn_spell(o)
	return true


## tests / --allspells: every element at level 2 and every art, silently
func learn_all() -> void:
	var st := state()
	for id in Book.ELEMENT_ORDER:
		st.spells[id] = 2
	for a in ["guard", "shikigami", "kinkan", "broom", "wings"]:
		st.abilities[a] = true
	if selected == null:
		st["selectedSpell"] = "fire"
	_refresh_rows()


## a custom projectile for anyone (no sound, mana, gesture): it flies, homes, clashes, is guarded / reflected like any
## spell. o: {el = moon, origin | pos, dir | vel | target | point, speed = 13, size = .45, radius, color, team = enemy,
## owner | caster, damage = 10, power = 1, life = 4, turn (homing on target), gravity, pierce, shape, impact (Callable),
## expire, splash = 1.2, burst, ground, trail, emitter, spell = shot, form, data}. Returns the projectile or null.
func shoot(o: Dictionary = {}):
	var origin = o.get("origin", o.get("pos"))
	if not (origin is Vector3):
		return null
	var speed := float(o.get("speed", 13.0))
	var tgt = o.get("target")
	var tpos = tgt if tgt is Vector3 else (tgt.get("pos") if tgt is Object and is_instance_valid(tgt) else null)
	var vel := Vector3.ZERO
	if o.get("vel") is Vector3:
		vel = o.vel
	else:
		if o.get("dir") is Vector3:
			vel = o.dir
		elif o.get("point") is Vector3 or tpos is Vector3:
			vel = (o.point if o.get("point") is Vector3 else tpos) - origin
			if not (o.get("point") is Vector3) and tgt is Object:
				var h = tgt.get("height")
				vel.y += (float(h) if h != null else 1.6) * 0.55
		else:
			vel = Vector3(0, 0, 1)
		vel = vel.normalized() * speed
	var el := str(o.get("el", "moon"))
	var size := float(o.get("size", 0.45))
	var data: Dictionary = {"el": el, "splash": o.get("splash", 1.2), "burst": o.get("burst", ""), "ground": o.get("ground", false)}
	if o.get("data") is Dictionary:
		data.merge(o.data, true)
	return proj.spawn({"el": el, "shape": o.get("shape", "orb"), "pos": origin, "vel": vel, "color": o.get("color", Book.color(el)), "size": size,
		"radius": o.get("radius", maxf(0.3, size * 0.8)), "power": o.get("power", 1.0), "team": o.get("team", "enemy"),
		"owner": o.get("owner", o.get("caster")), "life": o.get("life", 4.0), "gravity": o.get("gravity", 0.0),
		"target": tgt if o.get("turn", 0.0) > 0.0 else null, "turn": o.get("turn", 0.0), "pierce": o.get("pierce", 0),
		"impact": o.get("impact", _shot_impact), "expire": o.get("expire", _shot_expire), "damage": o.get("damage", 10.0),
		"spell": o.get("spell", "shot"), "form": o.get("form", "small"), "trail": o.get("trail"), "emitter": o.get("emitter"),
		"data": data})


func _shot_impact(p, h: Dictionary) -> String:
	var at: Vector3 = h.point
	var el := str(p.data.get("el", p.el))
	if h.water and el == "fire":
		burst("steam", at, {"scale": 0.8})
		return ""
	var E = G.sys("elements")
	if E:
		E.apply(el, at, float(p.data.get("splash", 1.2)), p.power, {"source": p.owner, "team": p.team, "damage": roundf(p.damage * p.power),
			"dir": p.vel, "no_ground": not p.data.get("ground", false) if p.team == "enemy" else false})
	var b := str(p.data.get("burst", ""))
	burst(b if b != "" else "hit_" + el, at, {"dir": p.vel, "scale": 0.8})
	return ""


func _shot_expire(p) -> void:
	var b := str(p.data.get("burst", ""))
	burst(b if b != "" else "hit_" + str(p.data.get("el", p.el)), p.pos, {"scale": 0.4})


# ---------------------------------------------------------------------------------------------------------------------
# 天照 the beam: combat's beams (both sides, the 对波 struggle) when combat has them, else a plain local beam
# ---------------------------------------------------------------------------------------------------------------------
# Held by the spell system for exactly one channel, including scripted
# channels. Callers may drop the handle or keep its stop callback forever.
var _cast_beams: Array[Dictionary] = []
var _beam_serial := 0


static func _beam_ended() -> void:
	pass


func beam_start(c: Dictionary) -> Dictionary:
	var cb = G.sys("combat")
	var is_p: bool = c.caster is String and c.caster == "player"
	if cb and cb.has_method("beam_start"):
		var P = G.sys("player")
		var h = cb.beam_start({"caster": P if is_p and P else c.caster, "team": c.team, "power": c.power, "origin": c.origin, "dir": c.dir,
			"target": c.get("target"), "track": 14.0, "duration": INF if is_p else float(c.get("duration") if c.get("duration") != null else 4.0),
			"strength": float(c.get("strength") if c.get("strength") != null else 1.0), "color": Book.color("sun"), "el": "sun", "free": false,
			"len": BEAM_LEN, "mana": false})
		var hd: Dictionary = h if h is Dictionary else {}
		return _track_beam({"combat": hd, "alive": true, "local": false})
	var fx = _fx()
	var b := {"alive": true, "local": true, "t": 0.0, "tick": 0.0, "team": c.team, "caster": c.caster, "power": c.power, "dir": c.dir,
		"origin": c.origin, "to": c.origin + c.dir * BEAM_LEN, "is_p": is_p,
		"duration": INF if is_p else float(c.get("duration") if c.get("duration") != null else 4.0), "fx": null}
	if fx and fx.has_method("beam"):
		b.fx = fx.beam({"from": b.origin, "to": b.to, "color": Book.color("sun"), "el": "sun", "width": 0.8 * sqrt(c.power), "intensity": 1.0})
	sfx("cast_sun", c.origin)
	return _track_beam(b)


func _track_beam(b: Dictionary) -> Dictionary:
	_beam_serial += 1
	b["serial"] = _beam_serial
	b["stop"] = _retire_beam.bind(_beam_serial)
	_cast_beams.append(b)
	return b


func _retire_beam(serial: int) -> void:
	for i in _cast_beams.size():
		var b := _cast_beams[i]
		if b.serial != serial:
			continue
		_cast_beams.remove_at(i)
		b.stop = _beam_ended
		b.alive = false
		if b.local:
			if b.fx != null and b.fx.has_method("remove"):
				b.fx.remove()
		elif b.combat.get("alive", false):
			var cb = G.sys("combat")
			if cb and cb.has_method("beam_stop"):
				cb.beam_stop(b.combat)
		return


func _update_beams(dt: float) -> void:
	for i in range(_cast_beams.size() - 1, -1, -1):
		if i >= _cast_beams.size():
			continue
		var b := _cast_beams[i]
		if not b.alive or (not b.local and not b.combat.get("alive", false)):
			_retire_beam(b.serial)
			continue
		if not b.local:
			continue
		b.t += dt
		if b.t > b.duration:
			b.stop.call()
			continue
		if b.is_p:
			b.origin = hand_pos()
			var want: Vector3 = (aim.point - b.origin) if aim.point is Vector3 else aim.dir
			if want.length_squared() > 4.0:
				b.dir = (b.dir as Vector3).lerp(want.normalized(), clampf(dt * 14.0, 0.0, 1.0)).normalized()
		var length := BEAM_LEN
		var space := _space()
		if space:
			_ray.from = b.origin
			_ray.to = b.origin + b.dir * BEAM_LEN
			_ray.exclude = _player_excl()
			var rc := space.intersect_ray(_ray)
			if not rc.is_empty():
				length = (b.origin as Vector3).distance_to(rc.position)
		b.to = b.origin + b.dir * length
		if b.fx != null and b.fx.has_method("set_ends"):
			b.fx.set_ends(b.origin, b.to)
		b.tick -= dt
		if b.tick <= 0.0:
			b.tick = BEAM_TICK
			var dmg := roundf(float(Book.BOOK.sun.big.per_sec) * 2.2 * BEAM_TICK * b.power * 10.0) / 10.0
			var E = G.sys("elements")
			if E:
				E.apply("sun", b.to, 2.2, 0.7 * b.power, {"source": b.caster, "team": b.team, "damage": maxf(2.0, dmg), "dir": b.dir,
					"spell": "sun", "kind": "beam"})


func _stop_beam() -> void:
	if _beam != null:
		_end_channel_pose()
		if _beam.get("alive", false):
			_beam.stop.call()
		_beam = null


# ---------------------------------------------------------------------------------------------------------------------
# aim: the camera's centre ray (world, terrain), the foe under the crosshair or the locked one
# ---------------------------------------------------------------------------------------------------------------------
func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree():
		return null
	var w := get_viewport().get_world_3d() if get_viewport() else null
	if G.world_root and G.world_root.is_inside_tree():
		w = G.world_root.get_world_3d()
	return w.direct_space_state if w else null


func _player_excl() -> Array[RID]:
	_excl.clear()
	var P = G.sys("player")
	if P and P.get("body") is CollisionObject3D:
		_excl.append(P.body.get_rid())
	return _excl


func _update_aim() -> void:
	var cam: Camera3D = G.camera
	var P = G.sys("player")
	if cam == null or P == null:
		return
	var from := cam.global_position
	var rig = G.sys("camera")
	if rig and rig.get("lens_offset") is Vector3:
		from -= rig.lens_offset
	var dir := -cam.global_transform.basis.z
	var reach := 120.0
	var point := from + dir * reach
	var body = null
	var space := _space()
	if space:
		_ray.from = from
		_ray.to = point
		_ray.exclude = _player_excl()
		_ray.collision_mask = 0xFFFFFFFF & ~4
		var rc := space.intersect_ray(_ray)
		_ray.collision_mask = 1
		if not rc.is_empty():
			point = rc.position
			if rc.collider is RigidBody3D:
				body = rc.collider
	var W = G.sys("world")
	if W:
		var d := 2.0
		while d < from.distance_to(point):
			var q := from + dir * d
			if q.y < W.height_at(q.x, q.z):
				point = q
				body = null
				break
			d += 2.0
	var hand := hand_pos()
	var target = null
	var cb = G.sys("combat")
	if cb:
		var lt = cb.get("lock_target")
		if lt != null and is_instance_valid(lt) and lt.get("dead") != true:
			if not cb.lock_obscured:
				target = lt
		elif cb.get("enemies") is Array:
			var bd := INF
			var lim := from.distance_to(point) + 2.0
			for e in cb.enemies:
				if e == null or not is_instance_valid(e) or e.dead:
					continue
				if e is Foe and (e.dormant or (e.def.get("disguise", false) and not e.aggro)):
					continue
				var tp = proj.target_point(e)
				if tp == null:
					continue
				var w: Vector3 = tp - from
				var along := w.dot(dir)
				if along < 1.0 or along > minf(70.0, lim):
					continue
				var perp := (w - dir * along).length()
				var rr := (float(e.get("radius")) if e.get("radius") != null else 0.6) + 0.6
				if perp < rr and along < bd and cb.clear_segment(from, tp) and cb.clear_segment(hand, tp):
					bd = along
					target = e
	if target == null and spar_on and from.distance_to(spar_fran) < 30.0:
		# a soft aim at Fran in the story's stand-in spar (she is no combat foe yet)
		var tf := (spar_fran - from).normalized()
		if Vector2(tf.x, tf.z).normalized().dot(Vector2(dir.x, dir.z).normalized()) > cos(deg_to_rad(40.0)):
			point = spar_fran
			body = null
	var adir := point - hand
	aim.point = point
	aim.dir = adir.normalized() if adir.length_squared() > 1.0 else dir
	aim.target = target
	aim.body = body
	if "aim" in P:
		P.aim = aim


# ---------------------------------------------------------------------------------------------------------------------
# the story's stand-in spar (systems/story/spar.gd) while combat does not run Fran's bout: her bolts (projectiles) and
# her spell discs (elements.apply) meet Fran through story.spar.try_hit_fran; spar's hit lock (.22 s) keeps a bolt and
# its splash from counting twice
# ---------------------------------------------------------------------------------------------------------------------
var spar_on := false
var spar_fran := Vector3.ZERO
var _spar = null
var _fran_q := {"pos": Vector3.ZERO, "radius": 0.3, "el": "", "power": 1.0, "damage": 0.0, "data": {"reflected": false}}


func _update_spar() -> void:
	var st = G.sys("story")
	var sp = st.get("spar") if st else null
	spar_on = false
	if sp != null and sp.get("duel") != null and sp.get("_combat_bout") != true and sp.has_method("try_hit_fran"):
		var c = sp.fran_center()
		if c is Vector3:
			spar_on = true
			spar_fran = c
	_spar = sp if spar_on else null


func spar_hit(pos: Vector3, radius: float, el: String, power: float, damage: float, reflected := false) -> bool:
	if not spar_on or _spar == null:
		return false
	_fran_q.pos = pos
	_fran_q.radius = radius
	_fran_q.el = "sun" if el == "charm" or el == "moon" else el
	_fran_q.power = power
	_fran_q.damage = damage
	_fran_q.data.reflected = reflected
	return bool(_spar.try_hit_fran(_fran_q))


func scroll_element(direction: int) -> void:
	if _can_act() and not charging:
		_wheel += direction


func _unhandled_input(event: InputEvent) -> void:
	if G.mode != "play":
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll_element(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll_element(1)


# ---------------------------------------------------------------------------------------------------------------------
# her input (one physics tick per "pressed")
# ---------------------------------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	time += dt
	var P = G.sys("player")
	var inp = G.sys("input")
	if P == null or inp == null:
		return
	for i in range(_pending.size() - 1, -1, -1):
		var q: Dictionary = _pending[i]
		q.t -= dt
		if q.t > 0.0:
			continue
		_pending.remove_at(i)
		if not P.dead and G.mode == "play":
			_fire(q.id, q.form, q.cost)
		else:                            # a talk or a scene has opened during the gesture
			_refund(q)
	if not _can_act():
		_clear_input()
		if charging:
			_stop_charge()
		_stop_beam()
		if _guard_h != null and (P.dead or not inp.held("guard")):
			arts.stop_guard()
			_guard_h = null
		if P.dead and arts.holds_for("player"):
			arts.drop()
		_wheel = 0
		return
	# Do not replay a held attack over the first frames of a roll or
	# stagger. A fresh tap can already queue the next follow-through.
	if (P.get("dodge_t") != null and P.dodge_t > BUFFER) or (P.get("stun_t") != null and P.stun_t > 0.0):
		if inp.pressed("attack"):
			# The repeat timer stops when the button is up. This is a new
			# press, so only the live spell cooldown limits the next shot.
			_charm_t = 0.0
			_tap = true
		return
	var cr = G.sys("craft")
	if cr and cr.get("busy") == true:
		_clear_input()
		if charging:
			_stop_charge()
		if _beam != null:
			_stop_beam()
			P.play_action("cast_end")
		if _guard_h != null:
			arts.stop_guard()
			_guard_h = null
		_wheel = 0
		return
	for i in 8:
		if inp.pressed("el%d" % (i + 1)):
			var id: String = Book.ELEMENT_ORDER[i]
			if knows(id):
				select(id)
			else:
				toast("unknown")
	var ui = G.sys("ui")
	if _wheel != 0 and not charging and not (ui and ui.get("wheel_open") == true):
		cycle(1 if _wheel > 0 else -1)
	_wheel = 0
	var cb = G.sys("combat")
	var struggling: bool = cb != null and cb.get("struggle") != null
	var sel = selected
	var attack: bool = inp.pressed("attack")
	var casting: bool = inp.pressed("cast") and sel != null
	var holding: bool = arts.holds_for("player")
	if struggling or holding or inp.pressed("guard") or casting or inp.pressed("summon") or inp.pressed("ultimate"):
		_clear_input()
	if _queued != "":
		if _queued != sel:
			_queued = ""
		elif cooldown(_queued, _queued_form) <= 0.0:
			_queued = ""
			_request(sel, _queued_form)
	if attack:
		if holding:
			arts.drop()
			_charm_t = 0.35
		elif not struggling:
			# A tap that begins and ends in this tick must still fire.
			_charm_t = cooldown("charm")
			_tap = _charm_t <= BUFFER
			if _charm_t > 0.0:
				_cue("queued" if _tap else "denied", "charm")
	if not struggling and (_tap or inp.held("attack")) and not arts.holds_for("player"):
		_charm_t -= dt
		if _charm_t <= 0.00001 and cooldown("charm") <= 0.0:
			_tap = false
			_charm_t = CHARM_RATE * charm_k
			_request("charm")
	if casting:
		if arts.holds_for("player"):
			cast("moon", "small", {"caster": "player", "team": "player", "gesture": true})
			P.play_action("cast_throw", {"face_aim": true})
		elif level(sel) >= 2:
			_stop_charge()
			charging = true
			_charge_id = sel
			_cue("draw", sel)
			var fx = _fx()
			if fx and fx.has_method("emitter"):
				_charge_em = fx.emitter("charge", {"pos": _focus_pos(), "color": Book.color(sel)})
			P.play_action("cast_channel", {"face_aim": true})
			sfx("charge", P.pos, 0.6)
		elif level(sel) == 1:
			_request(sel, "small", not struggling)
		else:
			toast("unknown")
	if charging or _beam != null:
		P.face_aim_t = maxf(P.face_aim_t, 0.22)
	if charging:
		if _charge_id != sel:
			_stop_charge()
		else:
			var before := _charge
			_charge = minf(1.0, _charge + dt / CHARGE_TIME)
			if before < 0.62 and _charge >= 0.62:
				_cue("rise", sel)
			if _charge_em != null:
				_charge_em.pos = _focus_pos()
			if _charge >= 1.0 and not _charge_done:
				_charge_done = true
				_cue("ready", sel, "big")
				burst("charge_done", _focus_pos(), {"color": Book.color(sel)})
				sfx("bell_small", P.pos, 0.5, 1.5)
				if sel == "sun":
					_stop_charge()
					var h = _request("sun", "big")
					_beam = h if h is Dictionary and h.get("alive", false) else null
			if charging and (inp.released("cast") or not inp.held("cast")):
				var big := _charge >= 1.0
				_stop_charge()
				_request(sel, "big" if big else "small", not struggling)
	if _beam != null:
		var alive: bool = _beam.get("alive", false)
		if alive and not _beam.get("local", true):
			var hd: Dictionary = _beam.get("combat", {})
			alive = hd.get("alive", true)
		if alive and not P.spend_mana(float(Book.BOOK.sun.big.per_sec) * dt):
			toast("noMana")
			alive = false
		if not inp.held("cast") or not alive:
			_stop_beam()
			P.play_action("cast_end")
	# A quick re-press can fall inside the shield's 150 ms cooldown.
	# Its perfect window starts on the actual raise, never on the press.
	if inp.pressed("guard") and knows("guard") and _guard_h == null:
		_guard_wait = inp.held("guard") and cooldown("guard") > 0.0
		if _guard_wait:
			_cue("queued", "guard")
		else:
			_guard_h = _request("guard")
	elif _guard_wait:
		if not inp.held("guard"):
			_guard_wait = false
		elif cooldown("guard") <= 0.0:
			_guard_wait = false
			_guard_h = _request("guard")
	if _guard_h != null and not inp.held("guard"):
		arts.stop_guard()
		_guard_h = null
	for row in KEY_ARTS:
		if inp.pressed(row[1]):
			if knows(row[2]):
				_request(row[2])
			elif not (cr and cr.knows(row[0])):
				toast("unknown")


## What the summon key and the ultimate key can mean right now (systems/input/split.gd asks each tick): the craft art on
## a tap, the spell art when held. The key answers at once whenever only one of them is possible: on the broom there is
## no thread to throw, with the birds already out there is nothing to call, and light that has not gathered cannot rise.
func key_arts(tap: String) -> int:
	var cr = G.sys("craft")
	var row: Array = KEY_ARTS[0] if tap == KEY_ARTS[0][0] else KEY_ARTS[1]
	var one: bool = cr != null and cr.knows(row[0])
	var two := knows(row[2])
	if not one or not two:
		return (Split.TAP if one else 0) | (Split.HOLD if two else 0)
	if cr.busy:
		return Split.TAP
	if not cr.hands_free:
		return Split.HOLD
	if arts.cranes != null if row[2] == "shikigami" else gauge < 1.0:
		return Split.TAP
	return Split.TAP | Split.HOLD


func _process(dt: float) -> void:
	_update_spar()
	_update_aim()
	_smear_step(dt)
	_rows_t -= dt
	if _rows_t <= 0.0:
		_rows_t = 0.5
		_refresh_rows()
	if dt <= 0.0:
		return
	for i in range(timers.size() - 1, -1, -1):
		if i >= timers.size():
			continue
		var tm: Dictionary = timers[i]
		tm.t -= dt
		if tm.t <= 0.0:
			timers.remove_at(i)
			if (tm.fn as Callable).is_valid():
				tm.fn.call()
	proj.update(dt)
	_update_beams(dt)
	sources.update(dt)
	arts.update(dt)
	entities.update(dt)
	fusions.update(dt)


# A quit during a live funnel can bypass clear(). The fusion and the
# entity reference each other, keeping the emitter pool and shader alive.
# Only detach the back reference here, sibling renderers may be gone.
func _exit_tree() -> void:
	if fusions:
		for tw in fusions.tornadoes:
			tw.ent.tw = null
	if sources:                 # its places and its scenes point back at it, too
		sources.spots.clear()
		sources.moments = null


## every live spell effect gone (projectiles, beams, pillars, bubbles, cranes, guards)
func clear() -> void:
	wind_focus = Callable()
	prop_cast = Callable()
	_clear_input()
	_charm_t = 0.0
	proj.clear()
	while not _cast_beams.is_empty():
		_retire_beam(_cast_beams.back().serial)
	arts.clear()
	sources.clear()
	fusions.clear()
	entities.clear()
	timers.clear()
	_pending.clear()
	_stop_charge()
	_stop_beam()
	_guard_h = null
	time_bubbles.clear()


func stats() -> Dictionary:
	return {"projectiles": proj.count, "beams": _cast_beams.size(), "ents": entities.ents.size(), "timers": timers.size(),
		"bubbles": time_bubbles.size(), "holding": arts.holding != null, "cranes": arts.cranes != null,
		"tornadoes": fusions.tornadoes.size(), "rains": fusions.rains.size()}
