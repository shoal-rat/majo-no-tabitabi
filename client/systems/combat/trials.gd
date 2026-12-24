class_name CombatTrials
extends RefCounted
## 星尘试炼 (web src/combat/trials.js): after the journey (quest "mages" done), a chalk ring in Fran's clearing: five
## rounds of phantoms Fran conjures out of stardust, each asking for a different answer (pages and mud, a flanking pack,
## two duelling mages, a warded stag under bats, and a finale of rider, ember serpent and stone guard). Timed; the best
## time and the number of clears live in the saved combat state (encounters.trial_record()). She is never killed here:
## at 1 hp the trial ends and Fran calls it. Between waves she gets a fifth of her hp and a third of her mana back.
## Rounds spawn through spawner.spawn_wave (r 10, stagger 0.25, hp ×0.9 + 0.05 a round, no drops).
## Events trial:start, trial:end {result: clear|fail|left, time, best}.

signal _woke

const ROUNDS := [
	[["paper", 4], ["blob", 1]],
	[["wolf", 3]],
	[["caster", 2]],
	[["froststag", 1], ["moth", 3]],
	[["raider", 1], ["embersnake", 1], ["golem", 1]],
]
const RING_R := 26.0
const CHALK := Color("#ffe9b0")

var C
var active := false
var round_n := 0               # web T.round: the round running (1..5), 0 before the first
var t := 0.0                   # time since the start
var members: Array = []        # this run's phantoms
var last: Dictionary = {}      # result of the last run (what start returns)
var _run := 0
var _hud_t := 0.0
var _center := Vector3.INF
var _ring: MeshInstance3D
var _floor = null              # {prev} while a run holds her damage floor at 1
var _floor_hit := false
var _installed := false


func _init(c) -> void:
	C = c
	if G.has_signal("booted"):
		G.booted.connect(install, CONNECT_ONE_SHOT)


## Where the ring is (web spot()): 7 m west and 6 m south of the franTrial anchor; Vector3.INF without a world.
func spot() -> Vector3:
	if active and is_finite(_center.x):
		return _center
	var w = G.sys("world")
	if w == null or not w.has_method("anchor"):
		return Vector3.INF
	var a: Vector3 = w.anchor("franTrial")
	if not a.is_finite():
		return Vector3.INF
	return Vector3(a.x - 7.0, 0.0, a.z + 6.0)


func record() -> Dictionary:
	return C.encounters.trial_record()


## Start the trial and return when it ends: {result: "clear", time, best, clears, record, reward} or
## {result: "fail" | "left", time}; {} when it could not start (one is running, no player, no ring spot).
## o: {pos: Vector3} puts the ring there instead of Fran's clearing.
func start(o: Dictionary = {}) -> Dictionary:
	var P = C.player
	if active or P == null:
		return {}
	var at = o.get("pos")
	_center = Vector3.INF
	_center = at if at is Vector3 and is_finite(at.x) and is_finite(at.z) else spot()
	if not is_finite(_center.x):
		return {}
	_center.y = 0.0
	_run += 1
	var my := _run
	active = true
	round_n = 0
	t = 0.0
	_hud_t = 0.0
	members.clear()
	last = {}
	_floor = {"prev": P.damage_floor}
	_floor_hit = false
	P.damage_floor = 1.0
	P.hp = P.max_hp
	P.mana = P.max_mana
	_show_ring(true)
	_ui_banner(G.t("combat.trial.name"), G.t("combat.trial.start"), {"foe": true})
	C.sfx("taiko", {"vol": 0.9})
	G.emit("trial:start", {})
	for i in ROUNDS.size():
		await _wait(2.2 if i > 0 else 3.0, my)
		if not active or _run != my:
			return last
		round_n = i + 1
		C.toast(G.t("combat.trial.wave", {"n": i + 1}), {"dur": 1.8})
		var c := spot()
		await C.spawn_wave(ROUNDS[i], Vector3(c.x, NAN, c.z), {"r": 10.0, "stagger": 0.25, "hp_mul": 0.9 + i * 0.05,
			"color": CHALK, "on_spawn": func(e): _on_member(e, my)})
		if not active or _run != my:
			return last
		# a breather between waves: since the "longer fights" round the phantoms land their moves, and five waves on one
		# bar of hp with no drops became a wall; a fifth of her hp and a third of her mana come back
		if i < ROUNDS.size() - 1 and not P.dead:
			P.heal(P.max_hp * 0.2)
			P.add_mana(P.max_mana * 0.3)
	_end("clear")
	return last


func abort() -> void:
	if active:
		_end("left", true)


func _on_member(e: Foe, my: int) -> void:
	e.no_drop = true
	e.phantom = true
	e.camp = null
	if not active or _run != my:
		C.despawn(e)    # a staggered phantom due after the ring closed
		return
	members.append(e)


func _wait(sec: float, my: int) -> void:
	var box := {"done": false}
	C.after(sec, func():
		box.done = true
		_woke.emit())
	while not box.done and active and _run == my:
		await _woke


func _end(kind: String, quiet := false) -> void:
	if not active:
		return
	active = false
	_run += 1
	var P = C.player
	if kind == "clear":
		var r := record()
		var time := t
		var first := not (int(r.get("clears", 0)) > 0)
		var best := not (float(r.get("best", 0.0)) > 0.0) or time < float(r.best)
		r["clears"] = int(r.get("clears", 0)) + 1
		if best:
			r["best"] = roundf(time * 10.0) / 10.0
		var n := 80 if first else (40 if best else 20)
		_ui_banner(G.t("combat.trial.name"), G.t("combat.trial.clear", {"time": fmt_time(time)})
			+ ((" · " + G.t("combat.trial.best")) if best else ""), {})
		C.after(1.2, func():
			var pp: Vector3 = C.player_pos()
			C.spawn_pickup("stardust", pp, n)
			C.toast(G.t("combat.trial.reward", {"n": n}), {"dur": 3, "icon": "stardust"})
			if first:
				C.spawn_pickup("dango", pp, 1)
				C.toast(G.t("combat.trial.gift"), {"dur": 3}))
		last = {"result": "clear", "time": time, "best": best, "clears": r.clears, "record": float(r.best), "reward": n}
		G.emit("trial:end", {"result": "clear", "time": time, "best": best})
	else:
		last = {"result": kind, "time": t}
		if not quiet:
			C.toast(G.t("combat.trial.left" if kind == "left" else "combat.trial.fail"), {"dur": 3})
			G.emit("trial:end", {"result": kind, "time": t})
	if P != null and not P.dead:
		P.hp = maxf(P.hp, P.max_hp * 0.6)
		P.mana = maxf(P.mana, P.max_mana * 0.6)
	_cleanup()
	if not quiet:
		var sv = G.sys("save")
		if sv != null and sv.has_method("write") and sv.get("disabled") != true:
			sv.write(true)
	_woke.emit()


func _cleanup() -> void:
	var list := members.duplicate()
	members.clear()
	for e in list:
		if not e.dead:
			C.despawn(e)
	var P = C.player
	if P != null and _floor != null:
		P.damage_floor = _floor.prev
	_floor = null
	var u = G.sys("ui")
	if u != null and u.has_method("boss_bar"):
		u.boss_bar({})
	_show_ring(false)


func update(dt: float) -> void:
	if not active:
		return
	t += dt
	var P = C.player
	var c := _center
	if P == null or not is_finite(c.x) or P.dead:
		_end("fail")
		return
	var pp: Vector3 = P.pos
	if Vector2(pp.x - c.x, pp.z - c.z).length() > RING_R + 8.0:
		_end("left")
		return
	# a hit reached her floor (web P.onDamageFloor; the client player has no callback): Fran calls it 0.4 s later
	if _floor != null and not _floor_hit and float(P.hp) <= 1.0:
		_floor_hit = true
		var my := _run
		C.after(0.4, func():
			if active and _run == my:
				_end("fail"))
	if G.mode != "play":
		return
	_hud_t -= dt
	if _hud_t > 0.0:
		return
	_hud_t = 0.2
	var u = G.sys("ui")
	if u == null or not u.has_method("boss_bar"):
		return
	var alive := 0
	for e in members:
		if not e.dead:
			alive += 1
	var total := 0
	for k in ROUNDS[maxi(0, round_n - 1)]:
		total += int(k[1])
	var best := float(record().get("best", 0.0))
	u.boss_bar({"name": G.t("combat.trial.name"), "hp": mini(alive, total) if round_n > 0 else total, "max": total, "kind": "duel",      # a split blob counts twice
		"element": "sun", "sub": G.t("combat.trial.sub", {"n": maxi(1, round_n)}) + " · " + fmt_time(t, false)
		+ ((" · " + G.t("combat.trial.record", {"time": fmt_time(best)})) if best > 0.0 else "")})


func clear() -> void:
	abort()


## A stopwatch time, "1:03.4". The running clock on the bar drops the tenths (it repaints five times a second).
static func fmt_time(sec: float, tenths := true) -> String:
	var ds := maxi(0, roundi(sec * 10.0) if tenths else floori(sec) * 10)
	var clock := "%d:%02d" % [ds / 600, ds / 10 % 60]
	return clock + ".%d" % (ds % 10) if tenths else clock


func _ui_banner(title: String, sub: String, o: Dictionary) -> void:
	var u = G.sys("ui")
	if u != null and u.has_method("banner"):
		u.banner(title, sub, o)


func _show_ring(on: bool) -> void:
	if on and _ring == null and C.world != null:
		var m := TorusMesh.new()
		m.inner_radius = RING_R - 0.25
		m.outer_radius = RING_R
		m.rings = 96
		m.ring_segments = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(CHALK, 0.55)
		_ring = MeshInstance3D.new()
		_ring.name = "trial_ring"
		_ring.mesh = m
		_ring.material_override = mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.scale = Vector3(1.0, 0.2, 1.0)
		C.world.add_child(_ring)
	if _ring != null:
		_ring.visible = on
		if on:
			var c := _center
			_ring.position = Vector3(c.x, C.ground_at(c.x, c.z, C.land_at(c.x, c.z) + 40.0) + 0.08, c.z)


## The chalk ring's prompt in Fran's clearing (web T.install), once an interact system exists.
func install() -> void:
	if _installed:
		return
	var it = G.sys("interact")
	if it == null or not it.has_method("add"):
		return
	_installed = true
	it.add({"get_pos": _prompt_pos, "radius": 3.2, "priority": 4, "enabled": _prompt_on,
		"prompt": func(): return G.t("combat.trial.prompt"), "on_interact": func(): start()})


func _prompt_pos(_out = null):   # interact passes an out vector (interact.gd get_pos)
	var c := spot()
	if not is_finite(c.x):
		return null
	return Vector3(c.x, C.ground_at(c.x, c.z, C.land_at(c.x, c.z) + 40.0) + 1.0, c.z)


func _prompt_on() -> bool:
	return _mages_done() and not active and not (C.spar != null and C.spar.active) and not _dialogue()


func _mages_done() -> bool:
	for s in ["quests", "story"]:
		var q = G.sys(s)
		if q != null and q.has_method("is_done"):
			return bool(q.is_done("mages"))
	return false


func _dialogue() -> bool:
	var S = G.sys("story")
	var dl = S.get("dialogue") if S else null
	return dl != null and dl.get("active") == true
