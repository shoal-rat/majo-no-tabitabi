extends Node
## G.sys("combat") — foes, damage, kill, lock-on, timers, hit-stop and the fight modules (web src/combat/combat.js).
## API and numbers: docs/systems/combat.md. Foes are Foe objects (foe.gd) with a body (foe_body.gd) and a brain
## (def.think, in beasts.gd / rogues.gd / guild.gd); the fight feel is wards.gd + pacing.gd + attacks.gd; foe
## projectiles shots.gd; beams and the 对波 struggle beams.gd; combo.gd; camps and ambushes encounters.gd; waves
## spawner.gd; the clearing trial trials.gd; Fran's spar spar.gd; page guardians guardians.gd; labels ctext.gd.

const DMG_GOLD := Color("#ffc24e")
const DMG_CRIT := Color("#ffae3a")
const EL_TEXT := {
	"fire": Color("#ffa055"), "water": Color("#7fd4ff"), "ice": Color("#cff6ff"), "wind": Color("#b6f5d0"),
	"thunder": Color("#d2a8ff"), "earth": Color("#e0b878"), "sun": Color("#ffe08a"), "moon": Color("#c8b8ff"),
}
const SLEEP_R := 62.0
const MAX_ACTIVE := 24

var enemies: Array = []
var dying: Array = []
var TYPES: Dictionary = {}
## A brief loss of sight (a pillar or a dodge) should neither change the
## victim nor hold the camera facing a dead end for the rest of the fight.
const COVER_GRACE := 0.72
var _lock_history: Array = []
var _cover_t := 0.0
var lock_obscured := false
var lock_target = null:
	set(value):
		if is_same(lock_target, value):
			return
		lock_target = value
		lock_obscured = false
		_cover_t = 0.0
		if value == null:
			_lock_history.clear()
		elif not _lock_history.has(value):
			_lock_history.append(value)
var finger_pick := preload("res://systems/input/finger_pick.gd").new()
var lock_extras: Array = []
var in_combat := false
var calm := false
var story_calm := false
var skim := false
const Immersion := preload("res://systems/physics/immersion.gd")
var camps_enabled := true
var wildlife_enabled := true    # web wildlifeEnabled: the world's animals (wildlife.gd)
var hush := false               # her steps make no sound (campfire brew "soft")
var fed_beasts := false         # wild beasts let her be (campfire brew "feed")
var veiled := false             # nobody sees her while she stands still (knot "heron")
var force_armed := false
var time := 0.0
var frame := 0
var player: Node = null
var world: Node3D             # foe bodies
var fx: CombatFx
var ctext: CombatText          # floating combat text (ctext.gd); text() below is the call others use
var combo: CombatCombo
var shots: Array:
	get: return _shots.list if _shots else []
var struggle:
	get: return beams.struggle if beams else null
var encounters: CombatEncounters
var goals: Goals
var spawner: CombatSpawner
var trials: CombatTrials
var trial:
	get: return trials if trials and trials.active else null
var spar: CombatSpar
var guardians: CombatGuardians
var falls: CombatFalls            # defeated foes going down physically (falls.gd)
var wildlife                    # wildlife.gd (foxes, deer, village animals): never targets, kept by clear()
var beams: CombatBeams
var _shots: CombatShots
var defeated: Dictionary = {}
var stats_kills := 0

var _combat_t := -99.0
var _timers: Array = []
var _stop_until := 0.0
var _stopped := false
## The frame clock (s): each frame's delta with Engine.time_scale taken out (the scale the frame was stepped with, read
## at the end of the frame before). Hit-stop and the guardians' slow beat run on it, so they last the same number of
## frames whatever a frame costs: a hitch does not eat them, and a fixed-step take (tools/trailer) shows them whole.
var rt := 0.0
var rdt := 0.0
var _scale_seen := 1.0
var _guard_on := false
var _guard_t := -9.0
const Feedback := preload("res://systems/combat/feedback.gd")
const Goals := preload("res://systems/combat/goals.gd")
var feedback: Feedback
var contacts := preload("res://systems/combat/contacts.gd").new()
var _rq := PhysicsRayQueryParameters3D.new()


func setup() -> void:
	player = G.sys("player")
	_rq.collide_with_areas = false
	_rq.collision_mask = PlayerSystem.WORLD_MASK
	if player and player.get("body") is CollisionObject3D:
		_rq.exclude = [player.body.get_rid()]
	world = Node3D.new()
	world.name = "combat"
	G.world_root.add_child(world)
	contacts.setup(world, _rq.exclude)
	feedback = Feedback.new()
	add_child(feedback)
	feedback.setup(self)
	fx = CombatFx.new()
	world.add_child(fx)
	ctext = CombatText.new()
	ctext.process_mode = Node.PROCESS_MODE_PAUSABLE   # the interface layer runs on in a pause; the fight's words don't
	G.ui_root.add_child(ctext)
	G.ui_root.move_child(ctext, 0)    # under the ui's own root: plates and the HUD draw over the labels
	CombatTypes.install(self)
	_shots = CombatShots.new(self)
	beams = CombatBeams.new(self)
	combo = CombatCombo.new(self)
	spawner = CombatSpawner.new(self)
	encounters = CombatEncounters.new(self)
	goals = Goals.new(self, encounters)
	trials = CombatTrials.new(self)
	spar = CombatSpar.new(self)
	guardians = CombatGuardians.new(self)
	falls = CombatFalls.new(self)
	if ResourceLoader.exists("res://systems/combat/wildlife.gd"):
		wildlife = load("res://systems/combat/wildlife.gd").new(self)
	G.on("player:dodge", func(_e):
		if player:
			_shots.evade_from(player.pos))
	G.on("player:damaged", func(ev):
		_shots.end_evade()
		CombatPacing.her_hit(self, ev))
	G.on("player:respawn", func(_e):
		_shots.end_evade()
		CombatTricks.clear()
		for e in enemies:
			if not e.persistent:
				e.aggro = false)
	G.on("wheel:open", func(_e): _stopped = false)      # its slow motion takes over; the end of a hit-stop must not end that
	G.on("element:applied", _on_element_applied)
	G.on("spell:rustle", CombatTypes.hear)
	G.on("save:collect", _on_save_collect)
	process_physics_priority = 10    # after the player moved this tick
	if G.has_signal("mode_changed"):
		G.mode_changed.connect(func(m):
			if m != "play":
				_shots.end_evade()
			if m == "title":
				clear()
				if wildlife:
					wildlife.clear())
	RenderingServer.frame_pre_draw.connect(func(): _scale_seen = Engine.time_scale)
	if G.params.has("combat-stage"):     # staged off-screen captures (stage.gd), never in play
		var st: Node = load("res://systems/combat/stage.gd").new()
		add_child(st)
		st.run(self)


# ---- world queries -------------------------------------------------------------------------------------------------

## First solid along a projectile or sight segment, in units of the
## proposed step. 2.0 means no contact, consistent with shots._step.
func solid_fraction(from: Vector3, step: Vector3) -> float:
	if world == null or not world.is_inside_tree() or step.length_squared() < 1e-10:
		return 2.0
	_rq.from = from
	_rq.to = from + step
	var hit := world.get_world_3d().direct_space_state.intersect_ray(_rq)
	if hit.is_empty():
		return 2.0
	return clampf(((hit.position as Vector3) - from).dot(step) / step.length_squared(), 0.0, 1.0)


## The first surface below (x, y_top, z): a physics ray of combat's own (her body excluded), else the land height.
func ground_at(x: float, z: float, y_top: float) -> float:
	if world and world.is_inside_tree():
		_rq.from = Vector3(x, y_top, z)
		_rq.to = Vector3(x, y_top - 400.0, z)
		var hit := world.get_world_3d().direct_space_state.intersect_ray(_rq)
		if not hit.is_empty():
			return (hit.position as Vector3).y
	return land_at(x, z)


## A knocked or leaping foe's slide meets the world (a wall, a trunk, a boulder): the ray from its waist along this
## tick's motion. Returns the wall's horizontal normal, or ZERO (nothing, or only the floor or a walkable slope).
func wall_hit(from: Vector3, step: Vector3) -> Vector3:
	if world == null or not world.is_inside_tree():
		return Vector3.ZERO
	_rq.from = from
	_rq.to = from + step
	var hit := world.get_world_3d().direct_space_state.intersect_ray(_rq)
	if hit.is_empty():
		return Vector3.ZERO
	var nrm: Vector3 = hit.normal
	if absf(nrm.y) > 0.5:
		return Vector3.ZERO
	nrm.y = 0.0
	return nrm.normalized()


func land_at(x: float, z: float) -> float:
	var w = G.sys("world")
	return float(w.height_at(x, z)) if w and w.has_method("height_at") else 0.0


## The water surface at (x, z) (sea or a pool), or -INF on dry land.
func water_level(x: float, z: float) -> float:
	var w = G.sys("world")
	return float(w.water_level_at(x, z)) if w and w.has_method("water_level_at") else -INF


func is_water(x: float, z: float) -> bool:
	return water_level(x, z) > land_at(x, z)


func sea_level() -> float:
	var w = G.sys("world")
	return float(w.get("SEA")) if w and w.get("SEA") != null else 0.0


func player_alive() -> bool:
	return player != null and not player.dead and G.mode != "title"


func player_pos() -> Vector3:
	return player.pos if player else Vector3.ZERO


## Her own hit: spells, charms and beams carry her as source / caster / owner.
func _is_player(source) -> bool:
	if source is String or source is StringName:
		return source == "player"
	return source is Object and is_same(source, player)


func mine(src) -> bool:
	if src == null or player == null:
		return false
	if _is_player(src):
		return true
	if src is Dictionary or (src is Object and not (src is Foe)):
		return _is_player(src.get("caster")) or _is_player(src.get("owner"))
	return false


# ---- spawn / damage / kill -----------------------------------------------------------------------------------------

## spawn(type, pos, opts) -> Foe | null. opts: {aggro, persistent, camp, wave, hp, hp_mul, dmg_mul, speed_mul, yaw,
## element, ward_el, def, snap = true, no_appear}
func spawn(type: String, pos: Vector3, opts: Dictionary = {}) -> Foe:
	var def: Dictionary = opts.get("def", TYPES.get(type, {}))
	if def.is_empty():
		push_error("[combat] unknown enemy type " + type)
		return null
	var p := pos
	if opts.get("snap", true) or is_nan(pos.y):
		var gy := ground_at(p.x, p.z, (pos.y + 1.0) if not is_nan(pos.y) else land_at(p.x, p.z) + 40.0)
		p.y = gy + float(def.get("hover", 1.0)) if def.get("fly", false) else gy
	var e := Foe.new(type, def, p, opts)
	contacts.prepare(e)
	FoeBody.build(e, world)
	var os = def.get("on_spawn")
	if os is Callable and os.is_valid():
		os.call(e)
	enemies.append(e)
	G.emit("enemy:spawned", {"enemy": e})
	return e


## The web damage(e, amount, info). Returns the HP damage dealt.
func damage(e, amount: float, info: Dictionary = {}) -> float:
	if e == null or not (e is Foe):
		if e is Object and e.has_method("on_hit"):
			info["amount"] = amount
			return float(e.on_hit(info))
		return 0.0
	if e.dead or not (amount > 0.0):
		return 0.0
	var dot: bool = info.get("dot", false)
	if e.iframes > 0.0 and not dot:
		return 0.0
	var n := amount
	var countered := false
	var exposed := false
	var broke_ward := false
	if not info.get("force", false):
		var ds = e.def.get("damage_scale")
		if ds is Callable and ds.is_valid():
			n *= float(ds.call(e, info))
		n *= CombatTricks.soften(e, n, info)
		if e.material == "shade":
			n *= 1.0 + 0.3 * clampf(e.light, 0.0, 1.0)
		if e.exposed_t > 0.0 and not dot:
			n *= 1.5
			exposed = true
			info["mult"] = float(info.get("mult", 1.0)) * 1.5
		if e.ward != null and e.ward.hp > 0.0:
			var c: Array = CombatWards.COUNTER.get(e.ward.el, [])
			countered = info.get("element", "") != "" and c.has(info.get("element", ""))
			n = maxf(1.0 if n > 0.0 else 0.0, CombatWards.ward_hit(self, e, n, info))
			if e.ward == null or e.ward.hp <= 0.0:
				countered = true
				broke_ward = true
	var od = e.def.get("on_damage_filter")
	if od is Callable and od.is_valid():
		n = float(od.call(e, n, info))
	if not (n > 0.0):
		return 0.0
	n = maxf(1.0, roundf(n))
	e.hp -= n
	e.last_hit_t = time
	var src = info.get("source")
	if src != null and not is_same(src, e):
		e.hit_by = src
	e.aggro = true
	_combat_t = time
	var at := Vector3(e.pos.x, e.pos.y + e.height + 0.25, e.pos.z)
	var big: bool = n >= 30.0 or info.get("shatter", false)
	if not info.get("silent_text", false):
		var crit: bool = exposed or float(info.get("mult", 1.0)) > 1.01
		var pop: bool = not dot and (big or broke_ward or ((crit or str(info.get("reaction", "")) != "") and n >= 18.0))
		var el: String = str(info.get("element", ""))
		if el == "sun":
			el = ""
		var col: Color = EL_TEXT.get(el, DMG_CRIT if crit else DMG_GOLD)
		ctext.text(at, str(int(n)), {"kind": "dmg", "target": e, "n": n, "el": el, "big": pop, "color": col})
	if not dot:
		FoeBody.flash(e)
		var held := CombatPacing.committed(e)
		if not e.def.get("heavy", false) and not e.boss and not e.def.get("no_knock", false):
			var f := Vector3.ZERO
			var d = info.get("dir")
			if d is Vector3 and d.length_squared() > 0.01:
				f = Vector3(d.x, 0, d.z)
			else:
				var sp = _pos_of(src)
				if sp == null and player:
					sp = player.pos
				if sp != null:
					f = Vector3(e.pos.x - sp.x, 0, e.pos.z - sp.z)
			if f.length_squared() > 1e-4:
				f = f.normalized()
				var kb := clampf(1.5 + n * 0.12, 1.5, 9.0) * (1.5 if info.get("heavy", false) else 1.0) * (0.3 if held else 1.0) * (1.0 if e.grounded or e.fly else 0.4)
				# the blow is an impulse: the speed it gives goes with the foe's mass (systems/physics knock_dv)
				var ph = G.sys("physics")
				if ph and ph.has_method("knock_dv"):
					kb = ph.knock_dv(kb, e.radius, e.height)
				e.vel.x += f.x * kb
				e.vel.z += f.z * kb
				if n >= 26.0 and not e.fly and not held and e.grounded:
					e.vel.y = maxf(e.vel.y, 2.5)
			# a flinch needs a real blow and comes at most every 1.2 s
			if n >= 18.0 and not held and time - e._flinch_t > 1.2:
				e._flinch_t = time
				e.stun(minf(0.45, 0.1 + n * 0.006))
		if not info.get("silent_hit", false):
			sfx("hit_heavy" if big or exposed else "enemy_hit", {"pos": e.pos, "vol": 0.9 if big else (0.7 if exposed else 0.6),
				"pitch": 1.25 if exposed and not big else 0.92 + randf() * 0.16})
		feedback.contact(e, n, info, exposed, broke_ward)
		CombatPacing.hit_feedback(self, e, n, info, exposed)
		var push := _push_dir(e, info, src)
		FoeBody.recoil(e, push, n * (0.3 if held else 1.0))
		e.data["_blow"] = [push, n]
		var hs := FoeBody.hit_state(e, push)
		if not e.actor and e.atk == null and not e.busy and e.clips.has(hs):
			e.play(hs, {"once": true, "speed": 1.4})
		elif e.actor and e.atk == null and not e.actor.busy:
			e.actor.play("hit", {"layer": "upper"})
	var st = info.get("status")
	if st is Dictionary:
		for k in st:
			add_status(e, k, float(st[k]), float(info.get("power", 1.0)))
	G.emit("enemy:hit", {"enemy": e, "amount": n, "element": info.get("element"), "pos": e.pos, "by": src,
		"dot": dot, "countered": countered, "exposed": exposed, "reaction": info.get("reaction")})
	var odm = e.def.get("on_damaged")
	if odm is Callable and odm.is_valid():
		odm.call(e, n, info)
	CombatTricks.on_hurt(e, n, info)
	# the killing blow does not stagger, rally or trigger an affix
	if not e.dead and e.hp > 0.0:
		CombatWards.poise_hit(self, e, n, info, countered)
		CombatWards.affix_event(self, e, "on_damaged", [n, info])
		CombatPacing.check_rally(self, e)
	if e.hp <= 0.0 and not e.dead:
		if e.on_zero.is_valid():
			e.hp = 0.0
			e.on_zero.call(info)
		else:
			kill(e, str(info.get("by", info.get("element", "hit"))) if info.get("by", info.get("element", "")) != null else "hit")
	return n


## A knocked foe slammed into a wall at `speed` m/s (foe.step): the slam reads (look only, no damage of its own).
func wall_slam(e: Foe, wn: Vector3, speed: float) -> void:
	CombatPacing.wall_slam(self, e, wn, speed)


## The blow's push on e, flat and unit (info.dir, else away from its source, else from her); zero when unknown.
func _push_dir(e: Foe, info: Dictionary, src) -> Vector3:
	var d = info.get("dir")
	if d is Vector3 and d.length_squared() > 0.01:
		return Vector3(d.x, 0, d.z).normalized() if Vector2(d.x, d.z).length_squared() > 1e-4 else Vector3.ZERO
	var sp = _pos_of(src)
	if sp == null and player:
		sp = player.pos
	if sp == null:
		return Vector3.ZERO
	var f := Vector3(e.pos.x - sp.x, 0, e.pos.z - sp.z)
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.ZERO


## hit(target, info): damage with the amount inside info (the spells' entry point). The foe's own element
## multipliers (def.mult: paper fire ×3, wisp water ×4 …) are applied here, as the web reactor did; DoTs skip them.
func hit(target, info: Dictionary) -> float:
	var a := float(info.get("amount", 0.0))
	if target is Foe and not info.get("dot", false):
		var m: Dictionary = target.def.get("mult", {})
		var el = info.get("element")
		if el != null and m.has(el):
			a *= float(m[el])
			info["mult"] = float(info.get("mult", 1.0)) * float(m[el])
		if info.get("shatter", false):
			target._shatter_t = time
	return damage(target, a, info)


## Her 天照 beam and any other beam: cfg {caster, team, power, origin, dir, target, track, duration, strength, color,
## el, free, len}. Returns the handle (stop it with beam_stop).
func beam_start(cfg: Dictionary) -> Dictionary:
	return beams.start(cfg)


func beam_stop(h) -> void:
	beams.stop(h)


func beam_mash() -> void:
	beams.mash_once()


## One of her spells meets a foe bolt mid-air: the web clash rules (steam, cancel, conduct, the heavier wins).
func clash_shot(shot: Dictionary, el: String, pos: Vector3 = Vector3.INF, weight := 1.0) -> String:
	return _shots.clash_shot(shot, el, pos, weight)


func add_status(e: Foe, id: String, sec: float, power := 1.0) -> void:
	if e == null or e.dead:
		return
	var imm: Array = e.def.get("immune", [])
	if imm.has(id) or (id == "burning" and imm.has("fire")):
		return
	if id == "burning" and float(e.def.get("flammable", 1.0)) <= 0.0:
		return
	e.status[id] = maxf(float(e.status.get(id, 0.0)), sec)
	match id:
		"shocked":
			e.stun(0.5 + 0.4 * minf(2.0, power))
		"frozen":
			e.stop_attack()


func statuses_of(e) -> Array:
	var out := []
	if e is Foe:
		for k in e.status:
			out.append({"id": k, "t": e.status[k]})
	return out


func kill(e: Foe, by := "hit", o: Dictionary = {}) -> void:
	if e == null or e.dead:
		return
	e.dead = true
	e.hp = 0.0
	enemies.erase(e)
	var back = _return_to_teacher(e) if not o.get("silent", false) else null
	_forget_target(e)
	if back != null:
		lock_target = back
	var pos := e.center()
	e.stop_attack()
	cancel_timers(e)
	FoeBody.aura_off(e)
	var od = e.def.get("on_death")
	if od is Callable and od.is_valid():
		od.call(e, by)
	var silent: bool = o.get("silent", false)
	if not silent:
		CombatWards.affix_event(self, e, "on_death", [pos])
		fx.burst("hit_fire" if e.material == "paper" else "purify", pos, {"scale": clampf(0.8 + e.radius * 0.8, 0.8, 3.0),
			"color": e.def.get("dissolve", "purify")})
		if by == "sun" or by == "purify":
			fx.burst("hit_sun", pos, {"scale": 1.2})
		G.emit("enemy:killed", {"enemy": e, "type": e.type, "pos": pos, "by": by})
		stats_kills += 1
		if not o.get("no_drop", false):
			_drop(e, pos)
		_combat_t = time
		if by != "self" and by != "split" and by != "caught":
			CombatPacing.fling(self, e)
			if mine(e.hit_by) or e.hit_by == null:
				hitstop(0.05)
				CombatPacing.cam_beat(Vector3.ZERO, 0.0, 1.0 if e.boss else (0.75 if e.elite else 0.5))
	spawner.on_killed(e)
	encounters.on_killed(e)
	if e.actor:
		e.actor.play("death", {"once": true})
		e._die_t = 1.6
		e.data["_slide"] = e.data.get("_blow", null)
	else:
		if e.clips.has("death") and not silent:
			e.play("death", {"once": true})
		# a body that goes down physically (falls.gd) is handed over: not in `dying`, back in the pool within 3 s
		if not silent and falls.take(e, by):
			return
		FoeBody.dissolve(e, 0.15 if silent else 0.9)
	dying.append(e)


## A lesson or a minigame can be locked via a dictionary proxy.
## Object == Dictionary raises and used to abort the entire disposal.
func _forget_target(e: Foe) -> void:
	if is_same(lock_target, e):
		lock_target = null
	else:
		_lock_history.erase(e)


## Remove without dying (streaming out, a guardian receding).
func despawn(e: Foe) -> void:
	if e == null:
		return
	enemies.erase(e)
	_forget_target(e)
	e.dead = true
	e.stop_attack()
	cancel_timers(e)
	spawner.on_killed(e)
	encounters.on_killed(e)
	e.dispose()


func _drop(e: Foe, pos: Vector3) -> void:
	var d: Dictionary = e.def.get("drops", {})
	if d.is_empty() or e.no_drop:
		return
	if d.has("stardust"):
		var r: Array = d.stardust
		var n := int(r[0]) + randi() % (int(r[1]) - int(r[0]) + 1)
		if n > 0:
			spawn_pickup("stardust", pos, n)
	# help when she is hurting: hp < 40 % raises the heart chance, < 25 % makes it certain; low mana at night: a mana orb
	var hpf := 1.0
	if player and float(player.max_hp) > 0.0:
		hpf = float(player.hp) / float(player.max_hp)
	var heart := 1.0 if hpf < 0.25 else (maxf(float(d.get("heart", 0.0)), 0.55) if hpf < 0.4 else float(d.get("heart", 0.0)))
	if heart > 0.0 and randf() < heart:
		spawn_pickup("heart", pos, 1)
	if player and float(player.max_mana) > 0.0 and float(player.mana) / float(player.max_mana) < 0.25 and _env_light() < 0.5 and randf() < 0.5:
		spawn_pickup("mana", pos, 1)


## Pickups belong to the gameplay system when it exists; until then the event carries the drop.
func spawn_pickup(kind: String, pos: Vector3, n: int) -> void:
	for s in ["pickups", "gameplay"]:
		var g = G.sys(s)
		if g and g.has_method("spawn_pickup"):
			g.spawn_pickup(kind, pos, n)
			return
	G.emit("combat:drop", {"kind": kind, "pos": pos, "n": n})


## How light it is out of doors: 1 by day, 0 at night, nearly 0 under the eclipse.
func _env_light() -> float:
	var sk = G.sys("sky")
	return float(sk.weather.get("sunlight", 1.0)) if sk else 1.0


# ---- story entry points (docs/systems/combat.md "Story") ---------------------------------------------------------------

func spawn_wave(id, pos: Vector3, opts: Dictionary = {}) -> bool:
	return await spawner.spawn_wave(id, pos, opts)


func start_trial(o: Dictionary = {}) -> Dictionary:
	return await trials.start(o)


func start_spar(o: Dictionary = {}) -> String:
	return await spar.start(o)


func stop_spar() -> void: spar.abort()
func wake_guardian(site, at: Vector3 = Vector3.INF, delay := 0.0) -> Foe:
	return guardians.wake(site, at, delay)


func guardian_recede(e: Foe, quiet := false) -> void:
	guardians.recede(e, quiet)


func save_state() -> Dictionary:
	var d := encounters.save_state()
	d["defeated"] = defeated.duplicate()
	d["kills"] = stats_kills
	return d


func load_state(d: Dictionary) -> void:
	encounters.load_state(d)
	defeated = d.get("defeated", {}).duplicate()
	stats_kills = int(d.get("kills", 0))


## The save flow starts a journey (save.md): a continued one restores the web's G.state.combat / defeated / stats.kills,
## a new one starts clean.
func start(loaded := false) -> void:
	clear()
	var st = _save_state_dict()
	if loaded and st != null:
		var d: Dictionary = (st.get("combat") as Dictionary).duplicate(true) if st.get("combat") is Dictionary else {}
		d["defeated"] = st.get("defeated", {}) if st.get("defeated") is Dictionary else {}
		var stt = st.get("stats")
		d["kills"] = int(stt.get("kills", 0)) if stt is Dictionary else 0
		load_state(d)
	else:
		load_state({})


## save:collect — write combat's part of the journey back into the save state before it is written.
func _on_save_collect(_e = null) -> void:
	var st = _save_state_dict()
	if st == null:
		return
	var d := save_state()
	st["defeated"] = d.defeated
	if not (st.get("stats") is Dictionary):
		st["stats"] = {}
	st.stats["kills"] = d.kills
	d.erase("defeated")
	d.erase("kills")
	st["combat"] = d


func _save_state_dict():
	var sv = G.sys("save")
	var st = sv.get("state") if sv else null
	return st if st is Dictionary else null


# ---- queries -------------------------------------------------------------------------------------------------------

func nearest(pos: Vector3, r := 20.0, filter = null) -> Foe:
	var best: Foe = null
	var bd := r * r
	for e in enemies:
		if e.dead:
			continue
		var d := Vector3(e.pos.x - pos.x, e.pos.y + e.height * 0.5 - pos.y, e.pos.z - pos.z).length_squared()
		if d < bd and (filter == null or filter.call(e)):
			bd = d
			best = e
	return best


func within(pos: Vector3, r: float) -> Array:
	var out := []
	for e in enemies:
		if not e.dead and Vector2(e.pos.x - pos.x, e.pos.z - pos.z).length() < r:
			out.append(e)
	return out


## The first foe a segment passes within (its radius + pad) of: {foe, point, dist} or {} (projectiles, beams).
func ray_foe(from: Vector3, to: Vector3, pad := 0.3) -> Dictionary:
	var d := to - from
	var L := d.length()
	if L < 1e-4:
		return {}
	var u := d / L
	var best := {}
	var bt := L
	for e in enemies:
		if e.dead or e.dormant:
			continue
		var c: Vector3 = e.center()
		var t := clampf((c - from).dot(u), 0.0, L)
		var q := from + u * t
		var rr: float = e.radius + pad
		var dy: float = absf(q.y - c.y)
		if Vector2(q.x - c.x, q.z - c.z).length() < rr and dy < e.height * 0.6 + pad and t < bt:
			bt = t
			best = {"foe": e, "point": q, "dist": t}
	return best


func counter_of(el: String) -> Array:
	return CombatWards.COUNTER.get(el, [])


func make_elite(e: Foe, list: Array) -> void:
	CombatWards.make_elite(self, e, list)


# ---- lock-on -------------------------------------------------------------------------------------------------------

## A two-part exercise: return only to a teacher the player had
## selected. Never acquire a new lock for a free-aiming traveller,
## turn the camera through a wall, or carry a target into another scene.
func _return_to_teacher(e: Foe):
	if not e.stardust_wolf or not is_same(lock_target, e) or not player or not G.camera:
		return null
	for target in _lock_history:
		if target is Dictionary and target.get("fran", false) and _lockable(target):
			var centre := _lock_point(target)
			var eye: Vector3 = G.camera.global_position
			if (centre - eye).dot(-G.camera.global_basis.z) > 0.0 and clear_segment(_hand(), centre) and clear_segment(eye, centre):
				return target
	return null


func _lockable(e) -> bool:
	if e == null or e.dead or (e is Foe and (e.dormant or e.hidden or (e.def.get("disguise", false) and not e.aggro))):
		return false
	var limit := float(e.lock_range) if float(e.get("lock_range")) > 0.0 else 35.0
	return (e.pos as Vector3).distance_squared_to(player.pos) <= limit * limit


## The hand and lens are metres apart in the shoulder camera. A shot
## through either ray's wall must not get a red lock. No shape casts or
## allocations while following a target. Keep the physics, not the HUD,
## authoritative about where a released shot actually stops.
func clear_segment(start: Vector3, end: Vector3) -> bool:
	return solid_fraction(start, end - start) >= 0.999


func _hand() -> Vector3:
	var spells = G.sys("spells")
	return spells.hand_pos() if spells else player.pos + Vector3.UP


func _lock_point(e) -> Vector3:
	return e.pos + Vector3.UP * maxf(0.1, float(e.height)) * 0.55


func _track_cover(dt: float) -> void:
	if lock_target == null or player == null or G.camera == null or G.mode != "play":
		return
	var point := _lock_point(lock_target)
	if clear_segment(G.camera.global_position, point) and clear_segment(_hand(), point):
		_cover_t = 0.0
		lock_obscured = false
		return
	_cover_t += dt
	lock_obscured = true
	if _cover_t >= COVER_GRACE:
		lock_target = null


## Score only visible bodies. Hidden neighbours cannot win or cast doubt on
## a clear choice. Never cycle to a different enemy on a miss.
func finger_target(uv: Vector2, previous = null, velocity := Vector2.ZERO):
	var cam: Camera3D = G.camera
	if player == null or not cam or not cam.is_inside_tree() or not uv.is_finite():
		return null
	var size := cam.get_viewport().get_visible_rect().size
	if size.x < 1 or size.y < 1:
		return null
	var at := uv * size
	var best = null
	finger_pick.begin(size, uv, velocity)
	var eye := cam.global_position
	var right := cam.global_basis.x
	var hand := _hand()
	for group in 2:
		var list := enemies if group == 0 else lock_extras
		for e in list:
			if not _lockable(e):
				continue
			var h := maxf(0.1, float(e.height))
			var centre: Vector3 = e.pos + Vector3.UP*h*0.55
			if cam.is_position_behind(centre):
				continue
			var anchor := cam.unproject_position(centre)
			if not Rect2(Vector2.ZERO, size).has_point(anchor):
				continue
			var upper := cam.unproject_position(centre + Vector3.UP*h*0.31)
			var lower := cam.unproject_position(centre - Vector3.UP*h*0.34)
			var point := Geometry2D.get_closest_point_to_segment(at, lower, upper)
			var r := float(e.radius) if e.get("radius") != null else 0.55
			var radius := anchor.distance_to(cam.unproject_position(centre + right*r))
			var gap := point.distance_to(at)
			var keep := is_same(previous, e)
			if not finger_pick.near(gap, radius, keep):
				continue
			if not clear_segment(eye, centre) or not clear_segment(hand, centre):
				continue
			if finger_pick.offer(anchor, gap, radius, keep, eye.distance_to(centre)):
				best = e
	return best


## Called only on the fresh sample that completed the dwell above.
func finger_lock(target) -> bool:
	if player == null or not _lockable(target):
		return false
	if not is_same(lock_target, target):
		var point := _lock_point(target)
		if not G.camera or not clear_segment(G.camera.global_position, point) or not clear_segment(_hand(), point):
			return false
		_lock_history.clear()
	lock_target = null if is_same(lock_target, target) else target
	sfx("focus_catch" if lock_target else "focus_release")
	return lock_target != null


## Re-rank only unvisited visible targets. The lock camera recentres after
## each tap, so sorting a fresh list and taking the item after the current
## target can otherwise oscillate between two enemies indefinitely.
func cycle_lock():
	if player == null or G.camera == null:
		return null
	var cam: Camera3D = G.camera
	var fwd := -cam.global_basis.z
	var eye := cam.global_position
	var hand := _hand()
	var best = null
	var score := INF
	var covered := false
	for group in 2:
		var list := enemies if group == 0 else lock_extras
		for e in list:
			if not _lockable(e) or _lock_history.has(e):
				continue
			var centre := _lock_point(e)
			var dot := (centre - eye).normalized().dot(fwd)
			if dot < 0.2:
				continue
			var d: float = (e.pos as Vector3).distance_to(player.pos)
			var cost := (1.0 - dot) * 30.0 + d * 0.15
			if e is Foe and e.stardust_wolf and dot > 0.84:
				cost -= 6.0   # prefer the new partner when both are in frame
			if cost >= score:
				continue
			if not clear_segment(eye, centre) or not clear_segment(hand, centre):
				covered = true
				continue
			best = e
			score = cost
	if best == null and lock_target == null:
		if covered:
			feedback.cover()
		return null
	lock_target = best
	sfx("focus_catch" if lock_target else "focus_release")
	return lock_target


# ---- timers, hit-stop, small helpers -------------------------------------------------------------------------------

## A game-time timer (paused with the game, cleared with combat); owner: dropped when the owner dies.
func after(sec: float, fn: Callable, owner = null) -> Dictionary:
	var t := {"t": sec, "fn": fn, "owner": owner}
	_timers.append(t)
	return t


func cancel_timers(owner = null) -> void:
	for i in range(_timers.size() - 1, -1, -1):
		if owner == null or _timers[i].owner == owner:
			_timers.remove_at(i)


func timer_count() -> int:
	return _timers.size()


## Floating text at pos (web fx text: kind dmg | word | call; o.target ties it to a foe's lanes). Spells call this.
func text(pos: Vector3, s: String, o: Dictionary = {}) -> void:
	if ctext:
		ctext.text(pos, s, o)


## Freeze the game for sec seconds of the frame clock `rt` (web G.hitstop): never during the wheel's slow motion.
func hitstop(sec: float) -> void:
	if sec <= 0.0 or G.params.has("nohitstop"):
		return
	if not _stopped:
		if Engine.time_scale < 0.99:
			return
		_stopped = true
		Engine.time_scale = 0.03
	_stop_until = maxf(_stop_until, rt + sec)


func sfx(name: String, o: Dictionary = {}) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name, o)


func toast(s: String, o: Dictionary = {}) -> void:
	var u = G.sys("ui")
	if u and u.has_method("toast"):
		u.toast(s, o)


func _pos_of(o):
	if o == null:
		return null
	if o is Vector3:
		return o
	if o is Dictionary:
		return o.get("pos")
	if o is Object:
		var p = o.get("pos")
		return p if p is Vector3 else null
	return null


## A volatile elite's last word: a ring that bursts 1.3 s after it falls.
func volatile_blast(at: Vector3) -> void:
	CombatAttacks.warn_at(self, at, 4.6, 1.3, Color("#ffb347"))
	after(1.3, func():
		CombatAttacks.shockwave(self, null, at, 4.6, 16.0, {"color": Color("#ffb347"), "burst": "explosion", "jumpable": false, "knock": 8.0, "shake": 0.35})
		sfx("explosion", {"pos": at}))


func _on_element_applied(ev) -> void:
	_shots.dispel(ev)
	if ev is Dictionary:
		CombatTricks.on_element(ev)
	# bright sun magic scatters shades
	if not (ev is Dictionary) or ev.get("element") != "sun" or ev.get("team") != "player" or not (ev.get("pos") is Vector3) or float(ev.get("radius", 0.0)) < 3.0:
		return
	var p: Vector3 = ev.pos
	for e in enemies:
		if e.dead or e.material != "shade" or e.boss or e.def.get("brave", false) or e.def.get("no_flee", false):
			continue
		if Vector2(e.pos.x - p.x, e.pos.z - p.z).length() < float(ev.radius) + 7.0:
			e.flee_t = maxf(e.flee_t, 2.4)


# ---- clear / stats -------------------------------------------------------------------------------------------------

func clear() -> void:
	feedback.clear()
	CombatTricks.clear()
	spar.abort()
	trials.abort()
	guardians.clear()
	goals.clear()
	encounters.clear()
	_shots.clear()
	beams.clear()
	combo.reset()
	for e in enemies.duplicate():
		despawn(e)
	for e in dying:
		e.dispose()
	dying.clear()
	falls.clear()
	spawner.clear()
	cancel_timers()
	fx.clear()
	ctext.clear()
	lock_target = null
	lock_extras.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if spar:
			spar.shutdown()
		# A quit in the field can bypass despawn_group. Group records and
		# their members hold one another until the last roster is released.
		for foe in enemies:
			if foe.encounter is Dictionary and foe.encounter.has("alive"):
				foe.encounter.alive.clear()
			if foe.wave is Dictionary and foe.wave.has("members"):
				foe.wave.members.clear()


func _exit_tree() -> void:
	if falls:
		falls.free_all()
	if wildlife:
		wildlife.clear()  # each live animal also points back to its spot
	FoeBody.clear_pool()  # detached rigs have no parent to free them


func stats() -> Dictionary:
	var awake := 0
	for e in enemies:
		if not e.dormant:
			awake += 1
	return {"enemies": enemies.size(), "dying": dying.size(), "timers": _timers.size(), "awake": awake,
		"shots": shots.size(), "fx": fx.count(), "texts": ctext.live_count(), "in_combat": in_combat,
		"journey": encounters.stats(), "wildlife": wildlife.count() if wildlife else 0, "falls": falls.stats()}


# ---- update --------------------------------------------------------------------------------------------------------

func _process(_dt: float) -> void:
	rdt = minf(_dt / maxf(_scale_seen, 0.0001), 0.25)
	rt += rdt
	if _stopped and rt >= _stop_until:
		_stopped = false
		if Engine.time_scale < 0.05:
			Engine.time_scale = 1.0
	guardians.update_slow(rdt)
	_scale_seen = Engine.time_scale


func _physics_process(dt: float) -> void:
	if not (dt > 0.0) or G.mode == "boot" or G.mode == "menu":       # under a menu a fight stands still: no clock, no shot, no blow
		return
	time += dt
	frame += 1
	if player == null:
		player = G.sys("player")
	# her guard: the rising edge starts the perfect window
	var gnow: bool = player != null and player.guarding
	if gnow and not _guard_on:
		_guard_t = time
	_guard_on = gnow
	_update_timers(dt)
	var inp = G.sys("input")
	if G.mode == "play" and inp and inp.has_method("pressed") and inp.pressed("lock"):
		cycle_lock()
	var lt = lock_target
	if lt != null and (lt.dead or (lt is Foe and (lt.hidden or lt.def.get("disguise", false) and not lt.aggro)) or player == null
			or (lt.pos as Vector3).distance_to(player.pos) > (float(lt.lock_range) + 10.0 if float(lt.get("lock_range")) > 0.0 else 45.0)):
		lock_target = null
	calm = story_calm or (G.mode != "play")
	skim = skimming()
	encounters.update(dt)
	goals.update(dt)
	_update_enemies(dt)
	CombatTricks.update(dt)
	_track_cover(dt)
	_shots.update(dt)
	beams.update(dt)
	combo.update(dt)
	trials.update(dt)
	spar.update(dt)
	guardians.update(dt)
	if wildlife:
		wildlife.update(dt)
	fx.step(dt)
	var extra := false
	for x in lock_extras:
		if not x.dead:
			extra = true
	var hot := false
	if time - _combat_t < 4.0:
		for e in enemies:
			if e.aggro and not e.dormant:
				hot = true
				break
	in_combat = spar.active or trials.active or guardians.is_active() or extra or hot


func skimming() -> bool:
	if not player or not player.on_broom or player.boosting:
		return false
	var p: Vector3 = player.pos
	var level := Immersion.level(p.x, p.z)
	return p.y >= level - 0.35 and p.y <= level + 2.45


func guard_age() -> float:
	return time - _guard_t if _guard_on else 99.0


func _update_timers(dt: float) -> void:
	var i := _timers.size() - 1
	while i >= 0:
		if i >= _timers.size():
			i -= 1
			continue
		var t: Dictionary = _timers[i]
		if t.owner != null and t.owner is Foe and t.owner.dead:
			_timers.remove_at(i)
		else:
			t.t -= dt
			if t.t <= 0.0:
				_timers.remove_at(i)
				if t.fn.is_valid():
					t.fn.call()
		i -= 1


func _update_enemies(dt: float) -> void:
	var pp: Vector3 = player.pos if player else Vector3.ZERO
	for i in range(enemies.size() - 1, -1, -1):
		if i >= enemies.size():
			continue
		var e: Foe = enemies[i]
		if e.dead:
			continue
		var d := Vector2(e.pos.x - pp.x, e.pos.z - pp.z).length()
		e.dormant = d > SLEEP_R and not e.persistent and not e.boss and not e.def.get("awake", false)
		if e.dormant:
			e.move = Vector3.ZERO
			continue
		var kk := e.step(dt, self)
		if not e.dead and kk > 0.0 and not e.held:
			var th = e.def.get("think")
			if th is Callable and th.is_valid():
				th.call(e, dt * e.k)
		elif not e.dead:
			var pa = e.def.get("passive")
			if pa is Callable and pa.is_valid():
				pa.call(e, dt)
		if not e.dead:
			CombatWards.update_poise(e, dt)
		if e.aggro and d < 30.0:
			_combat_t = time
	# separation (≤ 24 actives: n² is fine) and keep clear of the heroine
	var n := enemies.size()
	for i in n:
		var a: Foe = enemies[i]
		if a.dormant or a.held or a.def.get("collide", true) == false:
			continue
		for j in range(i + 1, n):
			var b: Foe = enemies[j]
			if b.dormant or b.held or b.def.get("collide", true) == false:
				continue
			contacts.separate(a, b)
		if player and not player.dead:
			contacts.clear_player(a, pp)
	for e in enemies:
		if not e.dormant:
			e.tell = clampf(e.atk.t / e.atk.windup, 0.0, 1.0) if e.atk != null and not e.atk.fired and e.atk.windup > 0.0 else 0.0
			FoeBody.update(e, dt, time)
		if e.ward != null:
			CombatWards.update_ward(self, e, dt)
	for i in range(dying.size() - 1, -1, -1):
		var e: Foe = dying[i]
		var done := false
		if e.actor:
			CombatFalls.slide(self, e, dt)
			FoeBody.update(e, dt, time)
			e._die_t -= dt
			done = e._die_t <= 0.0
			CombatFalls.fade_actor(self, e)
		else:
			CombatPacing.update_fling(self, e, dt)
			FoeBody.update(e, dt, time)
			done = e.dissolve_t >= e.dissolve_dur
		if e.ward != null:
			CombatWards.update_ward(self, e, dt)
		if done:
			dying.remove_at(i)
			e.dispose()
	falls.step(dt)
