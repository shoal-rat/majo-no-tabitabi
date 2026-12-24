class_name Foe
extends RefCounted
## One enemy (web src/combat/enemy.js Enemy): numbers, statuses, movement / knockback / gravity, the telegraphed attack
## it is running, and its body (foe_body.gd). The per-type brain is def.think (beasts.gd, rogues.gd, guild.gd …),
## called by combat.gd after step(). Fields keep the web names in snake_case; the ui reads either spelling.

const GRAV := 22.0
const RUSHES: Array[String] = ["charge", "dive", "swoop"]   # data keys: seconds left of a committed run
static var _next_id := 1

var id := 0
var type := ""
var def: Dictionary = {}
var team := "enemy"
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var move := Vector3.ZERO
var home := Vector3.ZERO
var yaw := 0.0
var hp := 50.0
var max_hp := 50.0
var radius := 0.5
var height := 1.2
var reach_hold := 0.0       # stretched forequarters persist through the landing even on a parry
var material := "shade"
var fly := false
var hover := 0.0
var boss := false
var dead := false
var held := false
var stun_t := 0.0
var iframes := 0.0
var attack_id := 0
var atk = null                 # Dictionary {name, t, windup, recover, fire, fired, cancel, during, lock} or null
var cd := 1.0
var aggro := false
var roadside := false
var notice := 0.0
var lost_t := 0.0
var sight_after := -1.0
var screened := false
var rustle := Vector3.ZERO
var listen_t := 0.0
var listen_after := -1.0
var camp = null                # Dictionary {id, x, z, r, …} or null
var wave = null
var encounter = null
var persistent := false
var grounded := true
var inverse_mass := 0.0
var shoved := 0.0              # m/s: how fast the others push it along (contacts.gd); it steps aside instead of gliding
var skirt_t := 0.0
var skirt := 1.0
var atk_mul := 1.0
var slow := 1.0
var light := 0.0
var veil := 0.0
var flee_t := 0.0
var fear_t := 0.0
var last_hit_t := -99.0
var hit_by = null
var dormant := false
var k := 1.0                   # time-bubble factor
var data: Dictionary = {}
var opts: Dictionary = {}
var speed_mul := 1.0
var dmg_mul := 1.0
var haste := 1.0
var ward = null                # Dictionary {el, hp, max, regen, down_t, hit, fill, tip_t} or null
var elite := false
var affixes: Array = []
var named = null               # id of a named elite / page guardian, else null
var rallied := false
var phase2 := false
var poise := 0.0
var poise_max := 0.0
var poise_base := -1.0
var staggers := 0
var exposed_t := 0.0
var armor := 0.0
var lock_range := 0.0
var ignore_calm := false
var phantom := false
var hidden := false            # out of sight (under the ground, lying in the grass): no lock, no plate
var sink := 0.0                # look only: how deep the body is in the ground (m)
var mercy_floor = null
var no_drop := false
var status: Dictionary = {}    # burning wet frozen shocked muddy chilled unbalanced -> seconds left
var on_zero := Callable()      # rivals / the thief: called at 0 hp instead of kill
var on_aggro := Callable()

# pacing bookkeeping (pacing.gd / wards.gd)
var _flinch_t := -9.0
var _glint_t := -9.0
var _burst_t := -9.0
var _read_t := -9.0
var _poise_t := 0.0
var _poise_lock_t := 0.0
var _el_last := ""
var _el_t := -9.0
var _brave_t := -1.0
var _fear_txt := -9.0
var _blink_t := -9.0
var _hit_player_t := -9.0
var _prop_hit_t := -9.0
var _shatter_t := -9.0
var _burn_acc := 0.0
var _die_t := 0.0
var _fling = null
var _anim := ""

# body (foe_body.gd)
var node: Node3D               # root of the visual, under the combat world node
var body: Node3D               # the model (scaled) inside node
var actor: Actor               # humanoid foes
var anim_player: AnimationPlayer
var clips: Dictionary = {}     # logical state -> animation name
var busy := false              # a one-shot clip is playing
var _one_t := 0.0
var _next_state := ""
var tell := 0.0                # look only: how far the wind-up is (0..1)
var flash_t := 0.0
var dissolve_t := -1.0
var dissolve_dur := 0.9
var extras: Array = []         # cleanup Callables
var parts: Dictionary = {}     # named sub-nodes (shards, crown, crust, broom …)


func _init(type_: String, def_: Dictionary, p: Vector3, o: Dictionary) -> void:
	id = _next_id
	_next_id += 1
	type = type_
	def = def_
	opts = o
	pos = p
	home = p
	yaw = float(o.get("yaw", randf() * TAU))
	max_hp = roundf(float(o.get("hp", def.get("hp", 50.0))) * float(o.get("hp_mul", 1.0)))
	hp = max_hp
	radius = float(def.get("radius", 0.5))
	height = float(def.get("height", 1.2))
	material = str(def.get("material", "shade"))
	fly = bool(def.get("fly", false))
	hover = float(def.get("hover", 0.0))
	boss = bool(def.get("boss", false))
	cd = 1.0 + randf()
	aggro = bool(o.get("aggro", false))
	roadside = bool(o.get("roadside", false))
	camp = o.get("camp")
	wave = o.get("wave")
	persistent = bool(o.get("persistent", false))
	speed_mul = float(o.get("speed_mul", 1.0))
	dmg_mul = float(o.get("dmg_mul", 1.0))
	lock_range = float(def.get("lock_range", 0.0))
	# poise (wards.js initPoise)
	poise_max = float(def.get("poise", roundf(max_hp * (0.7 if def.get("heavy", false) else 0.4))))
	poise = poise_max


# ---- read ------------------------------------------------------------------------------------------------------------

## A constellation sent by the instructor. Arena echoes and wild wolves
## share the rig, but never this insignia or its training behaviour.
var stardust_wolf: bool:
	get: return type == "wolf" and camp is Dictionary and camp.get("id") == "spar_lesson"
var frozen: bool:
	get: return float(status.get("frozen", 0.0)) > 0.0
var burning: bool:
	get: return float(status.get("burning", 0.0)) > 0.0
var position: Vector3:
	get: return pos


func can_stray() -> bool:
	return roadside and not (persistent or boss or elite or named != null or wave != null or ignore_calm \
		or def.get("disguise", false) or def.get("anchored", false))


## The committed run it is in (a stag's charge, a bat's dive, a raider's swoop), or "".
func rush() -> String:
	for r in RUSHES:
		if float(data.get(r, 0.0)) > 0.0:
			return r
	return ""


func center() -> Vector3:
	return Vector3(pos.x, pos.y + height * 0.55, pos.z)


func head_pos(up := 0.8) -> Vector3:
	return Vector3(pos.x + sin(yaw) * radius * 0.8, pos.y + height * up, pos.z + cos(yaw) * radius * 0.8)


func get_value(key: String, fallback = null):
	return get(key) if key in self else fallback


# ---- actions ---------------------------------------------------------------------------------------------------------

func stun(sec: float) -> void:
	stun_t = maxf(stun_t, sec)
	if sec > 0.25:
		stop_attack()


func stop_attack() -> void:
	# Committed movement windows outlive windup, but never interruption.
	if float(data.get("charge", 0.0)) > 0.0:
		data.charge = 0.0
		move = Vector3.ZERO
	if data.has("bite"):
		data["bite"] = 0.0
	if data.has("dive"):
		data["dive"] = 0.0
		data["dy"] = 0.0
		move = Vector3.ZERO
	if float(data.get("swoop", 0.0)) > 0.0:
		data.swoop = 0.0
		move = Vector3.ZERO
	if atk != null:
		var c = atk.get("cancel")
		atk = null
		if c is Callable and c.is_valid():
			c.call(self)


## Start a telegraphed attack: tell(e) now, fire(e, a) after windup, then recover seconds of nothing.
## o: {tell: Callable(e), during: Callable(e, a, dt), cancel: Callable(e), lock: bool = true}
## A wild foe may have to wait for its turn (tricks.gd): then nothing starts.
func attack(name: String, windup: float, recover: float, fire: Callable, o: Dictionary = {}) -> void:
	if not CombatTricks.may(self, name):
		return
	attack_id += 1
	if o.get("lock", true):
		move = Vector3.ZERO
	atk = {"name": name, "t": 0.0, "windup": windup, "recover": recover, "fire": fire, "fired": false,
		"cancel": o.get("cancel"), "during": o.get("during"), "lock": o.get("lock", true)}
	var tl = o.get("tell")
	if tl is Callable and tl.is_valid():
		tl.call(self)
	CombatTricks.heads_up(self)


func face(x: float, z: float, dt: float, rate := 8.0) -> void:
	var want := atan2(x - pos.x, z - pos.z)
	if dt > 0.0:
		yaw = lerp_angle(yaw, want, 1.0 - exp(-rate * dt))
	else:
		yaw = want


## Register a cleanup (emitters, meshes this foe owns).
func own(fn: Callable) -> void:
	extras.append(fn)


func dispose() -> void:
	# An owned closure capturing this foe creates a strong cycle and
	# holds its emitter across shutdown if the game quits mid-lunge.
	FoeBody.aura_off(self)
	for f in extras:
		if f is Callable and f.is_valid():
			f.call()
	extras.clear()
	FoeBody.release(self)


# ---- per-frame -------------------------------------------------------------------------------------------------------

## Physics + status step (web Enemy.step). Returns the AI time factor (0 = cannot act this frame).
func step(dt: float, C) -> float:
	var P = C.player
	# light / veil every 0.25 s (the elements system decides light; daylight as a default)
	if material == "shade":
		atk_mul = (1.0 + 0.3 * veil) * (1.0 - 0.35 * light) * dmg_mul
		slow = 1.0 - 0.45 * clampf(light * (0.6 if boss else 1.0), 0.0, 1.0)
	else:
		atk_mul = dmg_mul * CombatTricks.weight(self)
		slow = 1.0
	if iframes > 0.0:
		iframes -= dt
	if flee_t > 0.0:
		flee_t -= dt
	_statuses(dt, C)
	var fr := frozen
	var kd := dt * k
	reach_hold = maxf(0.0, reach_hold - kd)
	if held:
		vel = Vector3.ZERO
		move = Vector3.ZERO
		grounded = false
		return 0.0
	if def.get("anchored", false):
		move = Vector3.ZERO
		vel = Vector3.ZERO
		grounded = true
		return 0.0 if fr else k
	# integrate: AI move (horizontal, slowed by statuses) + external velocity (knockback, leaps)
	var mv := 0.0 if fr else _stride()
	skirt_t = maxf(0.0, skirt_t - kd)
	shoved = maxf(0.0, shoved - kd * 9.0)
	var delta := Vector3(move.x * mv + vel.x, 0, move.z * mv + vel.z) * kd
	if delta.length_squared() > 1e-10:
		var run := rush()
		var roaming := run == "" and atk == null and vel.length_squared() < 4.0 and (grounded or fly)
		var drive := delta
		delta = C.contacts.travel(self, drive, roaming)
		var n: Vector3 = C.contacts.normal
		if n != Vector3.ZERO:
			var vn := vel.dot(n)
			if vn < 0.0:
				vel -= n * vn * 1.25
			if run != "" and drive.normalized().dot(n) < -0.32:
				# head on into a wall or a trunk: the run ends there, wide open
				move = Vector3.ZERO
				data[run] = 0.0
				cd = 1.6
				stun(0.82)
				exposed_t = maxf(exposed_t, 1.35)
				C.wall_slam(self, n, 12.0)
				var crash = def.get("on_crash")
				if crash is Callable and crash.is_valid():
					crash.call(self)
			elif vn < -3.0:
				if data.has("bite"):
					data["bite"] = 0.0
				C.wall_slam(self, n, -vn)
	var nx := pos.x + delta.x
	var nz := pos.z + delta.z
	if not fly and not def.get("swim", false) and C.is_water(nx, nz) and not C.is_water(pos.x, pos.z) and vel.length_squared() < 30.0:
		nx = pos.x
		nz = pos.z
		move = Vector3.ZERO
	pos.x = nx
	pos.z = nz
	var gy: float = C.ground_at(pos.x, pos.z, pos.y + 0.6)
	var ground := maxf(gy, -0.3) if def.get("swim", false) else gy
	if fly and not fr and stun_t <= 0.0 and not data.get("grounded", false):
		var want := maxf(ground + hover + float(data.get("dy", 0.0)), 0.6 + hover * 0.5)
		vel.y = lerpf(vel.y, 0.0, 1.0 - exp(-3.0 * kd))
		pos.y = lerpf(pos.y, want, 1.0 - exp(-3.0 * kd)) + vel.y * kd
		grounded = false
	else:
		vel.y -= GRAV * kd
		pos.y += vel.y * kd
		if pos.y <= ground:
			if vel.y < -14.0 and not boss:
				C.damage(self, roundf((-vel.y - 12.0) * 2.2), {"element": "earth", "heavy": true, "by": "fall"})
			pos.y = ground
			if vel.y < 0.0:
				vel.y = 0.0
			grounded = true
		else:
			grounded = pos.y - ground < 0.05
	# friction on the external velocity
	var f := exp(-(7.0 if grounded else 0.6) * kd)
	vel.x *= f
	vel.z *= f
	# deep water washes ground foes away
	if not fly and not def.get("swim", false) and not boss and pos.y < float(C.water_level(pos.x, pos.z)) - 1.0:
		C.kill(self, "water")
	if stun_t > 0.0:
		stun_t -= kd
		move = Vector3.ZERO
		return 0.0
	if fr:
		move = Vector3.ZERO
		return 0.0
	return k * slow


func _stride() -> float:
	if float(status.get("muddy", 0.0)) > 0.0:
		return 0.45
	if float(status.get("chilled", 0.0)) > 0.0:
		return 0.7
	return 1.0


func _statuses(dt: float, C) -> void:
	if status.is_empty():
		return
	for s in status.keys():
		var v: float = float(status[s]) - dt
		if v <= 0.0:
			status.erase(s)
		else:
			status[s] = v
	if burning:
		_burn_acc += float(def.get("burn_dps", 6.0)) * dt
		if _burn_acc >= 3.0:
			var d := _burn_acc
			_burn_acc = 0.0
			C.damage(self, d, {"element": "fire", "dot": true, "silent_hit": true})


## Run the current telegraphed attack. Returns true while it owns the foe.
func step_attack(dt: float) -> bool:
	if atk == null:
		return false
	var a: Dictionary = atk
	a.t += dt
	var du = a.get("during")
	if du is Callable and du.is_valid():
		du.call(self, a, dt)
	if atk != a:
		return atk != null
	if not a.fired and a.t >= a.windup:
		a.fired = true
		var fi = a.get("fire")
		if fi is Callable and fi.is_valid():
			fi.call(self, a)
	if a.fired and a.t >= a.windup + a.recover:
		if atk == a:
			atk = null
		return false
	if a.get("lock", true):
		move = Vector3.ZERO
	return true


## Play a logical clip state (idle move run attack hit death leap fly kick …) on the creature or the actor.
func play(state: String, o: Dictionary = {}) -> bool:
	return FoeBody.play(self, state, o)
