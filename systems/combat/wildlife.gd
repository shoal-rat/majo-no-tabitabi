extends RefCounted
## The living creatures of the world (web src/combat/wildlife.js): foxes, deer, stags, chickens, cows, dogs, sheep, koi,
## frogs, raccoons, cats, hedgehogs round the camps.json WILDLIFE spots. Never targets: they are not Foes and not in
## C.enemies, so hit / lock / nearest / ray_foe never see them. C.clear() keeps them (web); the title and a new journey
## (game:start, web C.start → wildlife.start) clear them.
##   streaming   every 0.7 s: a spot whose edge is within 85 m of her spawns its n animals (at most 22 alive in all),
##               past 115 m it goes; animals over 70 m away stand still (no brain, no clip)
##   brain       wander inside the spot (walk / graze / rest), stay within spot r + 18 m, land animals keep off water,
##               koi only where the land is under -1.4 m (y -0.55 with a slow bob)
##   threats     her within shy m (×1.8 when she runs over 6 m/s or rides the broom; dogs never), fresh scares (cows never):
##               her casts r 12 (big form 22) for 3.5 s, fire / thunder / earth landing r + 10 for 4 s, a meteor r 35 for
##               6 s, a kill r 10; burning ground 2 m ahead (checked every 0.6 s). A startled freeze of 0.22-0.42 s, then
##               a 2.2 s zig-zag bolt at run speed; hedgehogs curl up (stay put 3 s) instead
##   friendly    a dog within 20 m of her trots up to her (40 % of its choices, at run × 0.6)
## Bodies: the manifest's model (models/refined/ani_*.glb, the web's), else models/creatures/; the chicken wears the sculpt
## kit hen (web KIT_BODY 'hen', on by default). Look.apply creature cel + ink. Pooled per kind: a released body stays in
## the tree, hidden, its processing off.
## Not ported (look only / no client equivalent): the head turning toward her (cr.lookAt), the web's procedural reshaping
## of pack animals (applySculpt), G.world.resolveCollisions (animals can walk into a wall or a trunk).

const KINDS := {
	"fox": {"asset": "ani_fox", "scale": 1.15, "walk": 1.2, "run": 7.0, "shy": 6.0,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Gallop", "eat": "Eating"}},
	"deer": {"asset": "ani_deer", "scale": 1.0, "walk": 1.1, "run": 8.0, "shy": 9.0,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Gallop", "eat": "Eating"}},
	"stag": {"asset": "ani_stag", "scale": 0.9, "walk": 1.1, "run": 8.0, "shy": 9.0,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Gallop", "eat": "Eating"}},
	"chicken": {"asset": "ani_chicken", "scale": 1.3, "walk": 0.8, "run": 3.4, "shy": 2.5, "move_speed": 1.4,
		"clips": {"idle": "Idle", "move": "Run", "run": "Run", "eat": "Idle_Peck"}},
	"cow": {"asset": "ani_cow", "scale": 1.0, "walk": 0.6, "run": 2.6, "shy": 2.0, "calm": true,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Gallop", "eat": "Eating"}},
	"dog": {"asset": "ani_dog", "scale": 1.1, "walk": 1.4, "run": 6.0, "shy": 0.0, "friendly": true,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Gallop", "eat": "Eating"}},
	"sheep": {"asset": "ani_sheep", "scale": 1.0, "walk": 0.7, "run": 4.0, "shy": 4.0,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Run", "eat": "Idle_Eating"}},
	"koi": {"asset": "ani_koi", "scale": 1.1, "walk": 1.0, "run": 4.0, "shy": 3.0, "swim": true,
		"clips": {"idle": "Swimming_Normal", "move": "Swimming_Normal", "run": "Swimming_Fast", "eat": "Swimming_Impulse"}},
	"frog": {"asset": "ani_frog", "scale": 1.4, "walk": 0.9, "run": 3.0, "shy": 3.0,
		"clips": {"idle": "Frog_Idle", "move": "Frog_Jump", "run": "Frog_Jump"}},
	"raccoon": {"asset": "ani_raccoon", "scale": 1.2, "walk": 1.0, "run": 5.0, "shy": 5.0,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Run", "eat": "Idle_Eating"}},
	"cat": {"asset": "ani_cat", "scale": 1.3, "walk": 0.9, "run": 5.0, "shy": 3.0,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Run", "eat": "Idle_Eating"}},
	"hedgehog": {"asset": "ani_hedgehog", "scale": 1.4, "walk": 0.4, "run": 1.2, "shy": 2.0, "curl": true,
		"clips": {"idle": "Idle", "move": "Idle", "run": "Idle"}},
}
const SPAWN_R := 85.0
const DESPAWN_R := 115.0
const CAP := 22
const THINK_R := 70.0
const WET := -1.4           # koi water: land under this
const SWIM_Y := -0.55
const ROOT := "res://assets/web/"
## web creature.js KIT_BODY: sculpt-kit bodies on the pack skeletons (same clips) -> [model, look id]
const KIT := {"ani_chicken": ["models/sculpt/chicken.glb", "sculpt_ani_chicken"]}

enum { IDLE, WALK, EAT, ALERT, FLEE }
const MODE_NAMES := ["idle", "walk", "eat", "alert", "flee"]


class Animal:
	var kind := ""
	var K: Dictionary
	var spot: Dictionary
	var node: Node3D
	var ap: AnimationPlayer
	var clips: Dictionary          # state -> AnimationPlayer clip name
	var pos := Vector3.ZERO
	var yaw := 0.0
	var mode := 0
	var t := 0.0
	var target := Vector3.ZERO
	var speed := 0.0
	var flee_t := 0.0
	var alert_t := 0.0
	var fdx := 0.0
	var fdz := 0.0
	var ph := 0.0
	var anim := ""
	var anim_speed := -1.0
	var far := false


var C
var spots: Array = []         # {kind, x, z, r, n, i, live: Array[Animal], on}
var list: Array = []          # live animals (web `animals`)
var scares: Array = []        # {x, z, r, t}
var _acc := 0.0
var _root: Node3D
var _pool: Dictionary = {}    # kind -> Array[Node3D], hidden in the tree
var _scenes: Dictionary = {}  # kind -> [PackedScene or null, look id]
var _clips: Dictionary = {}   # kind -> {state: clip name}
var _shows: Array = []        # showcase() bodies: [kind, node]


func _init(c) -> void:
	C = c
	_root = Node3D.new()
	_root.name = "wildlife"
	if C.world:
		C.world.add_child(_root)
	var src = G.data("camps", {})
	var rows = src.get("WILDLIFE", []) if src is Dictionary else []
	for i in rows.size():
		var s: Dictionary = rows[i]
		spots.append({"kind": str(s.get("kind", "")), "x": float(s.get("x", 0.0)), "z": float(s.get("z", 0.0)),
			"r": float(s.get("r", 6.0)), "n": int(s.get("n", 1)), "i": i, "live": [], "on": false})
	G.on("spell:cast", _on_cast)
	G.on("element:applied", _on_element)
	G.on("spell:meteor", _on_meteor)
	G.on("enemy:killed", _on_killed)
	G.on("game:start", func(_p): start())


func count() -> int:
	return list.size()


## A new journey: every spot goes, the scares fade (web wildlife.start).
func start() -> void:
	for s in spots:
		if s.on:
			_despawn_spot(s)
	scares.clear()
	_acc = 0.0


func clear() -> void:
	for s in spots:
		_despawn_spot(s)
	for sh in _shows:
		_release(sh[0], sh[1])
	_shows.clear()


func mode_name(an) -> String:
	return MODE_NAMES[an.mode]


# ---- scares ----------------------------------------------------------------------------------------------------------

func scare(x: float, z: float, r: float, t := 3.5) -> void:
	scares.append({"x": x, "z": z, "r": r, "t": t})
	if scares.size() > 12:
		scares.pop_front()


## Her casts only (web e.team === 'player'; the stand-in magic of story/stubs.gd names the caster and no team).
func _on_cast(e) -> void:
	if not (e is Dictionary) or not (e.get("pos") is Vector3):
		return
	var team = e.get("team")
	if team == "player" or (team == null and e.get("caster") is String and e.caster == "player"):
		scare(e.pos.x, e.pos.z, 22.0 if e.get("form") == "big" else 12.0)


func _on_element(e) -> void:
	if e is Dictionary and e.get("pos") is Vector3 and e.get("element") in ["fire", "thunder", "earth"]:
		var r = e.get("radius")
		scare(e.pos.x, e.pos.z, (float(r) if r != null and float(r) != 0.0 else 2.0) + 10.0, 4.0)


func _on_meteor(e) -> void:
	if e is Dictionary and e.get("pos") is Vector3:
		scare(e.pos.x, e.pos.z, 35.0, 6.0)


func _on_killed(e) -> void:
	if e is Dictionary and e.get("pos") is Vector3:
		scare(e.pos.x, e.pos.z, 10.0)


# ---- bodies ----------------------------------------------------------------------------------------------------------

## [PackedScene or null, look id] of a kind (web G.assets.has: a kind whose model is missing never spawns).
func _scene(kind: String) -> Array:
	if not _scenes.has(kind):
		var asset := str(KINDS[kind].asset)
		var paths: Array = []
		if KIT.has(asset):
			paths.append([ROOT + KIT[asset][0], KIT[asset][1]])
		var row = Look.manifest().get(asset)
		if row is Dictionary and row.get("file") is String:
			paths.append([ROOT + row.file, asset])
		paths.append([ROOT + "models/creatures/%s.glb" % asset, asset])
		var got: Array = [null, asset]
		for p in paths:
			if ResourceLoader.exists(p[0]):
				got = [load(p[0]), p[1]]
				break
		_scenes[kind] = got
	return _scenes[kind]


func _acquire(kind: String) -> Node3D:
	var p: Array = _pool.get(kind, [])
	var n: Node3D = null
	while p.size() > 0 and n == null:
		var c = p.pop_back()
		if is_instance_valid(c):
			n = c
	if n == null:
		n = _make(kind)
		if n == null:
			return null
		_root.add_child(n)
	n.visible = true
	n.process_mode = Node.PROCESS_MODE_INHERIT
	return n


func _make(kind: String) -> Node3D:
	var sc := _scene(kind)
	if sc[0] == null:
		return null
	var K: Dictionary = KINDS[kind]
	var root := Node3D.new()
	root.name = "ani_" + kind
	var body: Node3D = (sc[0] as PackedScene).instantiate()
	Look.apply(body, sc[1], {"creature": true})
	body.scale = Vector3.ONE * float(K.scale)
	root.add_child(body)
	var ap: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
	root.set_meta("anim", ap)
	if not _clips.has(kind):
		_clips[kind] = _clip_map(ap, K.clips)
	return root


## web creature.js findClip: the exact name, else a "|name" / "_name" suffix, else any name containing it.
static func _clip_map(ap: AnimationPlayer, want: Dictionary) -> Dictionary:
	var out := {}
	if ap == null:
		return out
	var names := ap.get_animation_list()
	for st in want:
		var c := str(want[st])
		var pick := ""
		for n in names:
			if n == c:
				pick = n
				break
		if pick == "":
			for n in names:
				if n.ends_with("|" + c) or n.ends_with("_" + c):
					pick = n
					break
		if pick == "":
			for n in names:
				if n.find(c) >= 0:
					pick = n
					break
		if pick != "":
			out[st] = pick
			ap.get_animation(pick).loop_mode = Animation.LOOP_LINEAR
	return out


func _release(kind: String, n: Node3D) -> void:
	if n == null or not is_instance_valid(n):
		return
	n.visible = false
	n.process_mode = Node.PROCESS_MODE_DISABLED
	var ap = n.get_meta("anim", null)
	if ap is AnimationPlayer:
		(ap as AnimationPlayer).stop()
	if not _pool.has(kind):
		_pool[kind] = []
	_pool[kind].append(n)


## web cr.play(state, {speed}): a new state crossfades in 0.2 s, the same state only takes the new speed; a missing run
## falls back to move, anything else to idle.
func _play(an: Animal, st: String, sp: float) -> void:
	if an.ap == null:
		return
	if not an.clips.has(st):
		st = "move" if st == "run" and an.clips.has("move") else "idle"
		if not an.clips.has(st):
			return
	if an.anim != st:
		an.anim = st
		an.ap.play(an.clips[st], 0.2)
	if an.anim_speed != sp:
		an.anim_speed = sp
		an.ap.speed_scale = sp


# ---- spots -------------------------------------------------------------------------------------------------------------

func _spawn_spot(s: Dictionary) -> void:
	var K = KINDS.get(s.kind)
	if K == null or _scene(s.kind)[0] == null:
		s.on = true
		return
	var rng = CombatEncounters.Rng.new(1000 + int(s.i) * 17)
	var swim: bool = K.get("swim", false)
	for k in int(s.n):
		if list.size() >= CAP:
			break
		var x: float = s.x
		var z: float = s.z
		var ok := false
		var tries := 0
		while tries < 10 and not ok:
			var a: float = rng.next() * TAU
			var d: float = sqrt(rng.next()) * float(s.r)
			x = s.x + cos(a) * d
			z = s.z + sin(a) * d
			ok = C.land_at(x, z) < WET if swim else not C.is_water(x, z)
			tries += 1
		if not ok:
			continue
		var n := _acquire(s.kind)
		if n == null:
			break
		var an := Animal.new()
		an.kind = s.kind
		an.K = K
		an.spot = s
		an.node = n
		an.ap = n.get_meta("anim", null)
		an.clips = _clips.get(s.kind, {})
		an.pos = Vector3(x, 0.0, z)
		an.yaw = rng.next() * TAU
		an.mode = IDLE
		an.t = rng.next() * 3.0
		an.target = Vector3(x, 0.0, z)
		an.ph = rng.next() * TAU
		an.pos.y = SWIM_Y if swim else C.ground_at(x, z, C.land_at(x, z) + 3.0)
		_play(an, "idle", 1.0)
		n.global_position = an.pos
		n.rotation.y = an.yaw
		list.append(an)
		s.live.append(an)
	s.on = true


func _despawn_spot(s: Dictionary) -> void:
	for an in s.live:
		_release(an.kind, an.node)
		an.node = null
		an.ap = null
		list.erase(an)
	s.live.clear()
	s.on = false


# ---- update ----------------------------------------------------------------------------------------------------------

func update(dt: float) -> void:
	if not C.wildlife_enabled or not (dt > 0.0):
		return
	var i := scares.size() - 1
	while i >= 0:
		scares[i].t -= dt
		if scares[i].t <= 0.0:
			scares.remove_at(i)
		i -= 1
	var P = C.player
	var f: Vector3 = P.pos if P else C.player_pos()     # web G.env.focus when she is absent
	_acc -= dt
	if _acc <= 0.0:
		_acc = 0.7
		for s in spots:
			var d: float = Vector2(f.x - s.x, f.z - s.z).length() - float(s.r)
			if not s.on and d < SPAWN_R and list.size() < CAP:
				_spawn_spot(s)
			elif s.on and d > DESPAWN_R:
				_despawn_spot(s)
	for an: Animal in list:
		var d := Vector2(an.pos.x - f.x, an.pos.z - f.z).length()
		if d > THINK_R:
			if not an.far:
				an.far = true
				an.node.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		if an.far:
			an.far = false
			an.node.process_mode = Node.PROCESS_MODE_INHERIT
		_think(an, dt, P)
		an.node.global_position = an.pos
		an.node.rotation.y = an.yaw


func _think(an: Animal, dt: float, P) -> void:
	var K := an.K
	var swim: bool = K.get("swim", false)
	var curl: bool = K.get("curl", false)
	var calm: bool = K.get("calm", false)
	var friendly: bool = K.get("friendly", false)
	var her: bool = P != null and not P.dead
	an.t -= dt
	# threats: a close or running heroine, fresh scares, ground fire ahead
	var fx := 0.0
	var fz := 0.0
	var threat := false
	if her and not friendly:
		var dx: float = an.pos.x - P.pos.x
		var dz: float = an.pos.z - P.pos.z
		var d := sqrt(dx * dx + dz * dz)
		var reach: float = float(K.shy) * (1.8 if float(P.speed) > 6.0 or P.on_broom else 1.0)
		if d < reach and d > 0.01:
			fx += dx / d
			fz += dz / d
			threat = true
	if not calm:
		for s in scares:
			var dx: float = an.pos.x - s.x
			var dz: float = an.pos.z - s.z
			var d := sqrt(dx * dx + dz * dz)
			if d < s.r and d > 0.01:
				fx += dx / d
				fz += dz / d
				threat = true
	an.ph += dt
	if an.ph > 0.6:
		an.ph = 0.0
		if not swim:
			var es = G.sys("elements")
			if es and es.has_method("is_burning_at") and es.is_burning_at(an.pos.x + sin(an.yaw) * 2.0, an.pos.z + cos(an.yaw) * 2.0):
				fx -= sin(an.yaw)
				fz -= cos(an.yaw)
				threat = true
	# a startled freeze with the head up before bolting, then a zig-zag flight
	if threat and not curl and an.mode != FLEE and an.mode != ALERT and not swim:
		an.mode = ALERT
		an.alert_t = 0.22 + randf() * 0.2
		an.fdx = fx
		an.fdz = fz
	if an.mode == ALERT:
		an.alert_t -= dt
		an.speed = 0.0
		if an.alert_t <= 0.0:
			an.mode = FLEE
			an.flee_t = 2.2
	elif threat and not curl:
		an.mode = FLEE
		an.flee_t = 2.2
		an.fdx = fx
		an.fdz = fz
	elif threat and curl:
		an.mode = IDLE
		an.t = 3.0
	if an.mode == FLEE:
		an.flee_t -= dt
		var l := sqrt(an.fdx * an.fdx + an.fdz * an.fdz)
		if l == 0.0:
			l = 1.0
		var zz := sin(C.time * 5.3 + an.ph * 7.0) * 2.2
		an.target = Vector3(an.pos.x + an.fdx / l * 6.0 - an.fdz / l * zz, 0.0, an.pos.z + an.fdz / l * 6.0 + an.fdx / l * zz)
		an.speed = float(K.run)
		if an.flee_t <= 0.0:
			# the web leaves the run speed on here, so the animal slid on in its idle clip until its next choice
			an.mode = IDLE
			an.t = 1.0 + randf() * 2.0
			an.speed = 0.0
	elif an.mode == EAT and her and an.t > 1.0 and randf() < dt * 0.35 \
			and Vector2(P.pos.x - an.pos.x, P.pos.z - an.pos.z).length() < 12.0:
		an.mode = IDLE
		an.speed = 0.0
		an.t = 1.2 + randf() * 1.5
	elif an.t <= 0.0:
		var r := randf()
		if friendly and her and Vector2(P.pos.x - an.pos.x, P.pos.z - an.pos.z).length() < 20.0 and r < 0.4:
			an.mode = WALK
			an.target = Vector3(P.pos.x + (randf() - 0.5) * 3.0, 0.0, P.pos.z + (randf() - 0.5) * 3.0)
			an.speed = float(K.run) * 0.6
			an.t = 3.0
		elif r < 0.45:
			var a := randf() * TAU
			var dd: float = sqrt(randf()) * float(an.spot.r)
			an.target = Vector3(an.spot.x + cos(a) * dd, 0.0, an.spot.z + sin(a) * dd)
			an.mode = WALK
			an.speed = float(K.get("move_speed", K.walk))
			an.t = 6.0 + randf() * 4.0
		elif r < 0.75 and an.clips.has("eat"):
			an.mode = EAT
			an.speed = 0.0
			an.t = 3.0 + randf() * 4.0
		else:
			an.mode = IDLE
			an.speed = 0.0
			an.t = 2.0 + randf() * 4.0
	# move
	var moved := false
	if an.speed > 0.0:
		var dx := an.target.x - an.pos.x
		var dz := an.target.z - an.pos.z
		var d := sqrt(dx * dx + dz * dz)
		if d < 0.4 and an.mode == WALK:
			an.mode = IDLE
			an.speed = 0.0
			an.t = 1.0 + randf() * 3.0
		elif d > 0.01:
			var want := atan2(dx, dz)
			an.yaw += angle_difference(an.yaw, want) * (1.0 - exp(-(10.0 if an.mode == FLEE else 4.0) * dt))
			var st := an.speed * dt
			var nx := an.pos.x + sin(an.yaw) * st
			var nz := an.pos.z + cos(an.yaw) * st
			var ok: bool = C.land_at(nx, nz) < WET if swim else not C.is_water(nx, nz)
			if ok and Vector2(nx - an.spot.x, nz - an.spot.z).length() < float(an.spot.r) + 18.0:
				an.pos.x = nx
				an.pos.z = nz
				moved = true
			else:
				an.yaw += PI * 0.6
				an.target = Vector3(an.spot.x, 0.0, an.spot.z)
	if swim:
		an.pos.y = SWIM_Y + sin(C.time * 1.3 + an.ph * 3.0) * 0.08
	elif moved:
		an.pos.y = C.ground_at(an.pos.x, an.pos.z, an.pos.y + 0.7)
	var state := "run" if an.mode == FLEE else "move" if an.mode == WALK else "eat" if an.mode == EAT else "idle"
	var sp := 1.0
	if an.mode == WALK:
		sp = clampf(an.speed / maxf(0.3, float(K.walk)), 0.6, 1.6)
	elif an.mode == FLEE:
		sp = 1.25
	_play(an, state, sp)


## Tests / look shots only: a standing animal of `kind` at (x, z) facing yaw, playing `state`. clear() takes it back.
func showcase(kind: String, x: float, z: float, yaw := 0.0, state := "idle") -> Node3D:
	if not KINDS.has(kind):
		return null
	var n := _acquire(kind)
	if n == null:
		return null
	var ap = n.get_meta("anim", null)
	var clips: Dictionary = _clips.get(kind, {})
	if ap is AnimationPlayer and clips.has(state):
		(ap as AnimationPlayer).play(clips[state], 0.0)
	n.global_position = Vector3(x, C.ground_at(x, z, C.land_at(x, z) + 3.0), z)
	n.rotation.y = yaw
	_shows.append([kind, n])
	return n
