extends RefCounted
## herds — ground animals of the countryside (port of web src/world/life/herds.js, map round 2026-11-22): roe deer with
## a stag, foxes, wild rabbits and sheep flocks. Purely visual (no colliders, no gameplay, no save). Each species is ONE
## instanced skinned draw (systems/life/vat.gd Pool; rabbit and sheep are hand-built: herds_rabbit.gd, herds_sheep.gd). Herds live
## on fixed sites (data/life_herds.json, exported from the web by tools/life/export-herds.mjs: copse and wood edges,
## meadows, the moor and the heath, hay fields), streamed in 55–260 m round her and recycled past 330 m, fading in and
## out by scale. They graze, look up, wander a few metres, and bolt: from her on foot (sooner when she runs), from a low
## broom pass, from her landing and from every life threat near them. The whole herd takes the alarm; rabbits
## zig-zag; sheep bunch and trot. Shadows only while one of a species is within 75 m.
##
## A flock somebody leads (the byways' fold): lead(kind, pts) -> group: these animals take no alarm and wander nowhere
## by themselves; the leader sets each one's aim and pace every frame. let_go(group) fades them out.
##
## API (G.sys("life").modules.herds): spawn_at(kind, x, z) -> group (deer | fox | rabbit | sheep), clear(), stats(),
## kinds {name: Kind}, groups [Group], sites {kind: [Site]}, cap_for(kind, tier), want_for(kind, tier).

const Vat := preload("res://systems/life/vat.gd")
const HerdsRabbit := preload("res://systems/life/herds_rabbit.gd")
const HerdsSheep := preload("res://systems/life/herds_sheep.gd")

const MODEL_DIR := "res://assets/web/models/refined/"
const SPAWN_MIN := 55.0          # sites closer than this are not started (no pop-in at her feet)
const SPAWN_MAX := 260.0
const RECYCLE := 330.0           # herds past this fade out and free their site
const DRAW_MAX := 340.0
const SHADOW_R := 75.0
const MANAGE_EVERY := 0.5        # s between spawn / recycle passes
const FADE := 1.2                # scale per s
const WILDLIFE_PAD := 30.0       # sites this close to a combat wildlife spot (r + pad) are not used
const SITE_KINDS := ["deer", "fox", "rabbit", "sheep"]
const BODY_KINDS := ["deer", "stag", "fox", "rabbit", "sheep"]

## web SPECIES (numbers as in herds.js): clips {state: [anim, fps]}, walk / run speeds (m/s), clip speeds (m/s at
## rate 1), shy (m, her on foot running; ×0.62 walking), broom (m, a low pass), group size, groups at tier 1 (max), cap
## at tier 1, scale range, tints (linear multipliers).
const SPECIES := {
	"deer": {"asset": "ani_deer", "clips": {"idle": ["Idle", 12], "walk": ["Walk", 24], "run": ["Gallop", 30], "eat": ["Eating", 10]},
		"walk": 1.15, "walk_clip": 1.2, "run": 8.5, "run_clip": 8.0, "shy": 26.0, "broom": 36.0, "group": [3, 5], "max": 4, "cap": 22,
		"scale": [0.9, 1.05], "tints": [[1.0, 1.0, 1.0], [1.05, 0.98, 0.92], [0.94, 0.92, 0.9]]},
	"stag": {"asset": "ani_stag", "clips": {"idle": ["Idle", 12], "walk": ["Walk", 24], "run": ["Gallop", 30], "eat": ["Eating", 8]},
		"walk": 1.15, "walk_clip": 1.2, "run": 8.5, "run_clip": 8.0, "shy": 30.0, "broom": 40.0, "group": [1, 1], "max": 0, "cap": 6,
		"scale": [0.95, 1.05], "tints": [[1.0, 1.0, 1.0]]},
	"fox": {"asset": "ani_fox", "clips": {"idle": ["Idle", 12], "walk": ["Walk", 24], "run": ["Gallop", 30], "eat": ["Eating", 10]},
		"walk": 1.3, "walk_clip": 1.3, "run": 7.5, "run_clip": 7.0, "shy": 17.0, "broom": 26.0, "group": [1, 2], "max": 3, "cap": 8,
		"scale": [1.1, 1.25], "tints": [[1.0, 1.0, 1.0], [1.08, 0.96, 0.9]]},
	"rabbit": {"proc": true, "walk": 0.9, "walk_clip": 1.3, "run": 6.2, "run_clip": 4.5, "shy": 11.0, "broom": 18.0, "group": [3, 7],
		"max": 6, "cap": 40, "scale": [0.9, 1.15], "tints": [[1.0, 1.0, 1.0], [0.9, 0.88, 0.85], [1.08, 1.04, 0.98]]},
	"sheep": {"proc": true, "walk": 0.7, "walk_clip": 0.62, "run": 3.8, "run_clip": 3.4, "shy": 8.0, "broom": 14.0, "group": [6, 11], "max": 3, "cap": 34,
		"scale": [0.9, 1.05], "tints": [[1.0, 1.0, 1.0], [0.96, 0.95, 0.92], [1.02, 1.0, 0.97]]},
}

enum { IDLE, WALK, EAT, FLEE }                         # agent modes
enum { C_IDLE, C_WALK, C_RUN, C_EAT, C_HOP, C_ALERT }   # clip slots
const CLIP_NAMES := ["idle", "walk", "run", "eat", "hop", "alert"]
const MODE_NAMES := ["idle", "walk", "eat", "flee"]


## One species body: the baked mesh, its pool (one draw) and its numbers.
class Kind:
	var name := ""
	var baked: Dictionary
	var pool                       # Vat.Pool
	var cap := 0
	var want := 0                  # groups kept round her (site kinds)
	var clips: Array = []          # clip slot -> baked clip dictionary (missing slots fall back to idle)
	var walk := 1.0
	var walk_clip := 1.0
	var run := 5.0
	var run_clip := 5.0
	var shy := 10.0
	var broom := 15.0
	var spread := 5.0              # spawn radius round the site (m)
	var wander := 7.0              # wander radius round the herd centre (m)
	var rabbit := false
	var reach := 0.0               # her alarm radius this frame (m)
	var near2 := 0.0               # closest drawn one this frame (m²)
	var shadow := false
	var last := 0                  # instances drawn last frame


class Site:
	var x := 0.0
	var z := 0.0
	var k := ""
	var active := false
	var fit := -1                  # 1: dry, gentle ground; 0: under water or on a cliff; -1: not looked at yet


class Agent:
	var kind: Kind
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var yaw := 0.0
	var pitch := 0.0
	var pitch_to := 0.0
	var speed := 0.0
	var mode := 0
	var t := 0.0
	var clip := 0
	var clip_t := 0.0
	var prev := -1
	var prev_t := 0.0
	var fade := 1.0
	var s := 0.0
	var scale := 1.0
	var tint := 0.0
	var gx := 0.0
	var gz := 0.0
	var detour := 0.0
	var zig := 0.0
	var zo := 0.0
	var gt := 0.0                  # s until the ground under a resting animal is sampled again
	var want := 0.0                # led: the pace its leader asks for (m/s, 0 = it grazes)
	var away := false              # led: not here at the moment (it fades out, and in again)
	var lift := 0.0                # led: m off the ground (over a hurdle)


class Group:
	var k := ""
	var site: Site
	var x := 0.0
	var z := 0.0
	var agents: Array = []
	var leaving := false
	var led := false               # led by somebody: no alarm, no wandering, no recycling
	var alarm := 0.0
	var sx := 0.0
	var sz := 0.0
	var by_water := false          # a pool lies within its run


var L                              # the life system
var W                              # the world system
var tier := 1.0
var kinds: Dictionary = {}         # name -> Kind
var groups: Array = []
var sites: Dictionary = {}         # site kind -> [Site]
var rng := RandomNumberGenerator.new()
var alarms := 0
var bake_ms := 0.0
var ms := 0.0                      # update cost (running average)
var _kind_list: Array = []
var _spawn_t := 0.0
var _free_agents: Array = []
var _free_groups: Array = []


static func cap_for(k: String, t: float) -> int:
	return maxi(4, int(round(float(SPECIES[k].cap) * maxf(0.45, t))))


static func want_for(k: String, t: float) -> int:
	return maxi(1, int(round(float(SPECIES[k].max) * t)))


func setup(life) -> void:
	L = life
	W = G.sys("world")
	tier = float(L.tier)
	rng.randomize()
	var t0 := Time.get_ticks_usec()
	_load_sites()
	for k in BODY_KINDS:
		var def: Dictionary = SPECIES[k]
		var baked: Dictionary = (HerdsRabbit if k == "rabbit" else HerdsSheep).bake() if def.has("proc") else _bake_glb(MODEL_DIR + str(def.asset) + ".glb", def.clips)
		if baked.is_empty() or not baked.has("clips"):
			push_warning("[life] herds: no body for " + k)
			continue
		var K := Kind.new()
		K.name = k
		K.baked = baked
		K.cap = cap_for(k, tier)
		K.want = want_for(k, tier) if int(def.max) > 0 else 0
		K.walk = float(def.walk)
		K.walk_clip = float(def.walk_clip)
		K.run = float(def.run)
		K.run_clip = float(def.run_clip)
		K.shy = float(def.shy)
		K.broom = float(def.broom)
		K.spread = 7.0 if k == "sheep" else 5.0
		K.wander = 9.0 if k == "sheep" else 7.0
		K.rabbit = k == "rabbit"
		var C: Dictionary = baked.clips
		var idle: Dictionary = C.get("idle", C.values()[0])
		for name in CLIP_NAMES:
			K.clips.append(C.get(name, idle))
		K.pool = Vat.Pool.new(baked, K.cap, "herd_" + k, null, false)
		K.pool.node.visible = false
		L.root.add_child(K.pool.node)
		kinds[k] = K
		_kind_list.append(K)
	Vat.clear_cache()
	bake_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _bake_glb(path: String, clips: Dictionary) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var ps := load(path) as PackedScene
	if ps == null:
		return {}
	var m: Node3D = ps.instantiate()
	L.root.add_child(m)
	var b := Vat.bake(m, null, clips)
	L.root.remove_child(m)
	m.free()
	return b


## data/life_herds.json (web sites), minus those on a combat wildlife spot (systems/combat/wildlife.gd owns those).
func _load_sites() -> void:
	var src = G.data("life_herds", {})
	var raw: Dictionary = src.get("sites", {}) if src is Dictionary else {}
	var camps = G.data("camps", {})
	var spots: Array = camps.get("WILDLIFE", []) if camps is Dictionary else []
	for k in SITE_KINDS:
		var list: Array = []
		for p in raw.get(k, []):
			var x := float(p[0])
			var z := float(p[1])
			var taken := false
			for s in spots:
				var r := float(s.get("r", 6.0)) + WILDLIFE_PAD
				if Vector2(x - float(s.get("x", 0.0)), z - float(s.get("z", 0.0))).length_squared() < r * r:
					taken = true
					break
			if taken:
				continue
			var site := Site.new()
			site.x = x
			site.z = z
			site.k = k
			list.append(site)
		sites[k] = list


# ---------------------------------------------------------------------------------------------------------------------
# per frame
# ---------------------------------------------------------------------------------------------------------------------

func update(dt: float) -> void:
	var P: Dictionary = L.player_info
	if not P.valid or dt <= 0.0 or W == null:
		return
	var t0 := Time.get_ticks_usec()
	var px: float = P.x
	var py: float = P.y
	var pz: float = P.z
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = MANAGE_EVERY
		_manage(px, pz)
	# her alarm radius per species: a low broom pass (fading out by 42 m up), on foot (sooner when she runs)
	var broom: bool = P.broom
	var fast: bool = P.fast
	var alt := 1e9
	if broom:
		alt = py - W.height_at(px, pz)
	for K: Kind in _kind_list:
		if broom:
			K.reach = K.broom * (1.0 - maxf(0.0, alt - 6.0) / 42.0) if alt < 42.0 else 0.0
		else:
			K.reach = K.shy if fast else K.shy * 0.62
	var threats: Array = L.threats
	for gi in range(groups.size() - 1, -1, -1):
		var g: Group = groups[gi]
		if not g.led:
			_alarm(g, px, pz, threats, dt)
		var cx := 0.0
		var cz := 0.0
		var alive := 0
		for a: Agent in g.agents:
			_think(a, g, dt)
			var target := 0.0 if g.leaving or a.away else 1.0   # fade in / out by scale
			a.s += signf(target - a.s) * minf(absf(target - a.s), dt * FADE)
			if a.s > 0.001:
				alive += 1
			cx += a.x
			cz += a.z
		if g.alarm > 0.0 and g.agents.size() > 0:
			g.x = cx / g.agents.size()
			g.z = cz / g.agents.size()
		if g.leaving and alive == 0:
			g.site.active = false
			groups.remove_at(gi)
			_release(g)
	_write(px, pz)
	ms = lerpf(ms, float(Time.get_ticks_usec() - t0) / 1000.0, 0.05)


## Any member that sees a threat panics the herd (the source is remembered; the alarm lasts 4.5–6.5 s).
func _alarm(g: Group, px: float, pz: float, threats: Array, dt: float) -> void:
	var hit := false
	for a: Agent in g.agents:
		var R := a.kind.reach
		var dx := a.x - px
		var dz := a.z - pz
		if dx * dx + dz * dz < R * R:
			g.sx = px
			g.sz = pz
			hit = true
			break
		for th in threats:
			var tx: float = th.x
			var tz: float = th.z
			var rr: float = float(th.r) * 1.8 + 6.0
			if (a.x - tx) * (a.x - tx) + (a.z - tz) * (a.z - tz) < rr * rr:
				g.sx = tx
				g.sz = tz
				hit = true
				break
		if hit:
			break
	if hit:
		if g.alarm <= 0.0:
			alarms += 1
		g.alarm = 4.5 + rng.randf() * 2.0
	g.alarm -= dt


## The least height of ground that is dry at a place: over the sea, and over whatever still water stands there.
func _dry(x: float, z: float) -> float:
	var ws = G.sys("water")
	return maxf(0.6, ws.level_at(x, z) + 0.05) if ws else 0.6


## Whether a herd can stand at a site: the list is older than the lakes and the cliffs of today's ground.
func fits(s: Site) -> bool:
	if s.fit < 0:
		var steep := maxf(absf(W.height_at(s.x + 4.0, s.z) - W.height_at(s.x - 4.0, s.z)), absf(W.height_at(s.x, s.z + 4.0) - W.height_at(s.x, s.z - 4.0))) / 8.0
		s.fit = 1 if steep < 0.6 and W.height_at(s.x, s.z) >= _dry(s.x, s.z) else 0
	return s.fit == 1


func _pool_near(x: float, z: float) -> bool:
	var ws = G.sys("water")
	if ws:
		for b: Dictionary in ws.bodies:
			if absf(x - float(b.x)) < float(b.w) * 0.5 + 90.0 and absf(z - float(b.z)) < float(b.d) * 0.5 + 90.0:
				return true
	return false


## On a bank the escape heading can point straight up the slope. Search
## both sides for the nearest dry contour, then hold it briefly so the
## next steering update does not point the animal back into the obstacle.
func _veer(a: Agent, g: Group, step: float) -> bool:
	var away := atan2(a.x - g.sx, a.z - g.sz)
	var side := 1.0 if angle_difference(away, a.yaw) > 0.0 else -1.0
	var h: float = W.height_at(a.x, a.z)
	for i in range(1, 6):
		for j in 2:
			var yaw := away + float(i) * PI / 8.0 * (side if j == 0 else -side)
			var sx := sin(yaw)
			var sz := cos(yaw)
			var x := a.x + sx * step
			var z := a.z + sz * step
			var ground: float = W.height_at(x, z)
			var ahead: float = W.height_at(x + sx * 1.5, z + sz * 1.5)
			if absf(x) > 2400.0 or minf(ground, ahead) < (_dry(x, z) if g.by_water else 0.6) or absf(h - ground) > 1.1 or absf(ground - ahead) > 1.1:
				continue
			a.yaw = yaw
			a.detour = 0.32
			a.x = x
			a.z = z
			return true
	return false


## One of a led flock: towards its aim at the pace asked for, else head down in the grass.
func _heed(a: Agent, dt: float) -> void:
	if a.want > 0.05:
		a.mode = FLEE if a.want > 1.7 else WALK
		if a.detour <= 0.0:
			a.yaw += angle_difference(a.yaw, atan2(a.gx - a.x, a.gz - a.z)) * minf(1.0, dt * 5.0)
	elif a.mode == FLEE or a.mode == WALK or a.t <= 0.0:
		a.mode = EAT if rng.randf() < 0.65 else IDLE
		a.t = rng.randf_range(3.0, 9.0)
	a.detour -= dt
	a.speed += (a.want - a.speed) * minf(1.0, dt * 3.5)


func _think(a: Agent, g: Group, dt: float) -> void:
	var K := a.kind
	a.t -= dt
	if g.led:
		_heed(a, dt)
	elif g.alarm > 0.0:
		if a.mode != FLEE:
			a.mode = FLEE
			a.zig = 0.0
			a.detour = 0.0
		var want := atan2(a.x - g.sx, a.z - g.sz)
		if K.rabbit:
			a.zig -= dt
			if a.zig <= 0.0:
				a.zig = rng.randf_range(0.35, 0.8)
				a.zo = rng.randf_range(-0.9, 0.9)
			want += a.zo
		a.detour -= dt
		if a.detour <= 0.0:
			a.yaw += angle_difference(a.yaw, want) * minf(1.0, dt * 5.0)
		a.speed += (K.run - a.speed) * minf(1.0, dt * 3.0)
	else:
		if a.mode == FLEE:
			a.mode = IDLE
			a.t = rng.randf_range(1.5, 3.0)
			a.gx = a.x
			a.gz = a.z
			g.x = a.x
			g.z = a.z
		if a.t <= 0.0:
			var r := rng.randf()
			if r < 0.45:
				a.mode = EAT
				a.t = rng.randf_range(5.0, 12.0)
			elif r < 0.7:
				a.mode = IDLE
				a.t = rng.randf_range(2.0, 5.0)
			else:
				a.mode = WALK
				a.t = rng.randf_range(3.0, 7.0)
				var ang := rng.randf() * TAU
				var rr := rng.randf_range(2.0, K.wander)
				a.gx = g.x + sin(ang) * rr
				a.gz = g.z + cos(ang) * rr
		if a.mode == WALK:
			var dx := a.gx - a.x
			var dz := a.gz - a.z
			var d := sqrt(dx * dx + dz * dz)
			if d < 0.6:
				a.mode = IDLE
				a.t = rng.randf_range(2.0, 4.0)
			else:
				a.yaw += angle_difference(a.yaw, atan2(dx, dz)) * minf(1.0, dt * 2.2)
			a.speed += ((0.0 if d < 0.6 else K.walk) - a.speed) * minf(1.0, dt * 2.0)
		else:
			a.speed += (0.0 - a.speed) * minf(1.0, dt * 3.0)
	# move, keeping to dry, gentle ground (turn away from water and steep steps)
	a.gt -= dt
	if a.speed > 0.02:
		var sx := sin(a.yaw)
		var sz := cos(a.yaw)
		var nx := a.x + sx * a.speed * dt
		var nz := a.z + sz * a.speed * dt
		var hn: float = W.height_at(nx + sx * 1.5, nz + sz * 1.5)
		var hc: float = W.height_at(nx, nz)
		if hn < (_dry(nx + sx * 1.5, nz + sz * 1.5) if g.by_water else 0.6) or absf(hn - hc) > 1.1 or absf(nx) > 2400.0:
			if a.mode != FLEE or not _veer(a, g, a.speed * dt):
				a.yaw += dt * 3.0
		else:
			a.x = nx
			a.z = nz
		a.gt = 0.0
	if a.gt <= 0.0:   # moving: every frame; resting: once a second (dug ground)
		a.gt = 1.0
		a.y = W.height_at(a.x, a.z)
		var fx := sin(a.yaw) * 0.7
		var fz := cos(a.yaw) * 0.7
		a.pitch_to = -atan2(W.height_at(a.x + fx, a.z + fz) - W.height_at(a.x - fx, a.z - fz), 1.4)
	a.pitch += (a.pitch_to - a.pitch) * minf(1.0, dt * 6.0)
	# animation
	var c := C_RUN if a.mode == FLEE else C_WALK if a.mode == WALK else C_EAT if a.mode == EAT else C_IDLE
	if K.rabbit:
		if c == C_RUN or c == C_WALK:
			c = C_HOP
		elif c == C_IDLE and g.alarm > -2.0 and g.alarm < 0.0:
			c = C_ALERT
	if a.clip != c:
		a.prev = a.clip
		a.prev_t = a.clip_t
		a.clip = c
		a.clip_t = 0.0
		a.fade = 0.0
	var rate := 1.0
	if c == C_RUN:
		rate = a.speed / K.run_clip
	elif c == C_WALK:
		rate = a.speed / K.walk_clip
	elif c == C_HOP:
		rate = maxf(0.6, a.speed / (K.run_clip if a.mode == FLEE else K.walk_clip))
	a.clip_t += dt * rate
	a.prev_t += dt
	if a.fade < 1.0:
		a.fade = minf(1.0, a.fade + dt * 4.0)


## Every visible animal into its species' pool: one draw per species; shadows while one is within 75 m.
func _write(px: float, pz: float) -> void:
	for K: Kind in _kind_list:
		K.pool.begin()
		K.near2 = 1e12
	for g: Group in groups:
		for a: Agent in g.agents:
			var K := a.kind
			if a.s <= 0.001 or K.pool.n >= K.cap:
				continue
			var dx := a.x - px
			var dz := a.z - pz
			var d2 := dx * dx + dz * dz
			if d2 > DRAW_MAX * DRAW_MAX:
				continue
			if d2 < K.near2:
				K.near2 = d2
			var sc := a.scale * a.s
			var b := (Basis(Vector3.UP, a.yaw) * Basis(Vector3.RIGHT, a.pitch)).scaled(Vector3(sc, sc, sc))
			var cur: Dictionary = K.clips[a.clip]
			var anim: Vector3
			if a.fade < 1.0 and a.prev >= 0:
				var p := Vat.frame(K.clips[a.prev], a.prev_t)
				var q := Vat.frame(cur, a.clip_t)
				anim = Vector3(p.x, q.x, a.fade)
			else:
				anim = Vat.frame(cur, a.clip_t)
			K.pool.put(Transform3D(b, Vector3(a.x, a.y - 0.02 + a.lift, a.z)), anim, a.tint)
	for K: Kind in _kind_list:
		var n: int = K.pool.n
		if n > 0 or K.last > 0:
			K.pool.commit()
		K.last = n
		K.pool.node.visible = n > 0
		var sh := n > 0 and K.near2 < SHADOW_R * SHADOW_R
		if sh != K.shadow:
			K.shadow = sh
			K.pool.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------------------------------------------------------------
# streaming
# ---------------------------------------------------------------------------------------------------------------------

## Herds past 330 m leave; each site kind short of its groups starts the best free site 55–260 m away (one per pass).
func _manage(px: float, pz: float) -> void:
	for g: Group in groups:
		var dx := g.x - px
		var dz := g.z - pz
		if not g.led and dx * dx + dz * dz > RECYCLE * RECYCLE:
			g.leaving = true
	for k in SITE_KINDS:
		var K: Kind = kinds.get(k)
		if K == null:
			continue
		var have := 0
		for g: Group in groups:
			if g.k == k and not g.leaving:
				have += 1
		if have >= K.want:
			continue
		var best: Site = null
		var bd := 1e9
		for s: Site in sites[k]:
			if s.active:
				continue
			var d := Vector2(s.x - px, s.z - pz).length()
			if d < SPAWN_MIN or d > SPAWN_MAX or not fits(s):
				continue
			var score := d + rng.randf() * 80.0
			if score < bd:
				bd = score
				best = s
		if best:
			_spawn(k, best)


func _spawn(k: String, site: Site) -> Group:
	var K: Kind = kinds.get(k)
	if K == null:
		return null
	var def: Dictionary = SPECIES[k]
	var n := maxi(1, int(round(rng.randf_range(float(def.group[0]), float(def.group[1]) + 0.99) * (0.7 if tier < 0.5 else 1.0))))
	var g: Group = _free_groups.pop_back() if _free_groups.size() > 0 else Group.new()
	g.k = k
	g.site = site
	g.x = site.x
	g.z = site.z
	g.leaving = false
	g.led = false
	g.alarm = 0.0
	g.by_water = _pool_near(g.x, g.z)
	for i in n:
		_add(g, K)
	if k == "deer" and kinds.has("stag") and rng.randf() < 0.7:
		_add(g, kinds.stag)
	site.active = true
	groups.append(g)
	return g


func _add(g: Group, K: Kind) -> void:
	var def: Dictionary = SPECIES[K.name]
	var a: Agent = _free_agents.pop_back() if _free_agents.size() > 0 else Agent.new()
	var ang := rng.randf() * TAU
	var r := sqrt(rng.randf()) * K.spread
	a.kind = K
	a.x = g.site.x + sin(ang) * r
	a.z = g.site.z + cos(ang) * r
	a.y = W.height_at(a.x, a.z) if W else 0.0
	a.yaw = rng.randf() * TAU
	a.pitch = 0.0
	a.pitch_to = 0.0
	a.speed = 0.0
	a.mode = EAT if rng.randf() < 0.6 else IDLE
	a.t = rng.randf_range(0.0, 6.0)
	a.clip = C_EAT
	a.clip_t = rng.randf_range(0.0, 5.0)
	a.prev = -1
	a.prev_t = 0.0
	a.fade = 1.0
	a.s = 0.0
	a.scale = rng.randf_range(float(def.scale[0]), float(def.scale[1]))
	var tints: Array = def.tints
	var tc: Array = tints[rng.randi() % tints.size()]
	a.tint = Vat.pack_tint(Color(tc[0], tc[1], tc[2]))
	a.gx = a.x
	a.gz = a.z
	a.zig = 0.0
	a.zo = 0.0
	a.gt = 0.0
	a.want = 0.0
	a.away = false
	g.agents.append(a)


func _release(g: Group) -> void:
	for a in g.agents:
		a.kind = null
		_free_agents.append(a)
	g.agents.clear()
	g.site = null
	_free_groups.append(g)


# ---------------------------------------------------------------------------------------------------------------------
# API
# ---------------------------------------------------------------------------------------------------------------------

## A herd of `k` (deer | fox | rabbit | sheep) at (x, z) now (tests, shots). Null for an unknown kind.
func spawn_at(k: String, x: float, z: float) -> Group:
	if not SITE_KINDS.has(k):
		return null
	var s := Site.new()
	s.x = x
	s.z = z
	s.k = k
	return _spawn(k, s)


## A flock to be led, one animal at each point, drawn before the wild ones. Null for an unknown kind.
func lead(k: String, pts: PackedVector2Array) -> Group:
	var K: Kind = kinds.get(k)
	if K == null or pts.is_empty():
		return null
	var g: Group = _free_groups.pop_back() if _free_groups.size() > 0 else Group.new()
	g.k = k
	g.site = Site.new()
	g.site.x = pts[0].x
	g.site.z = pts[0].y
	g.x = pts[0].x
	g.z = pts[0].y
	g.leaving = false
	g.led = true
	g.alarm = 0.0
	for p in pts:
		_add(g, K)
		var a: Agent = g.agents.back()
		a.x = p.x
		a.z = p.y
		a.gx = p.x
		a.gz = p.y
		a.y = W.height_at(p.x, p.y) if W else 0.0
	groups.push_front(g)
	return g


func let_go(g: Group) -> void:
	if g and groups.has(g):
		g.leaving = true


## Every herd fades out and frees its site.
func clear() -> void:
	for g: Group in groups:
		g.leaving = true


func stats() -> Dictionary:
	var by := {}
	var drawn := {}
	var tris := 0
	var draws := 0
	var shadows := 0
	for g: Group in groups:
		for a: Agent in g.agents:
			by[a.kind.name] = int(by.get(a.kind.name, 0)) + 1
	for K: Kind in _kind_list:
		drawn[K.name] = K.pool.n
		tris += K.pool.n * int(K.baked.get("tris", 0))
		if K.pool.node.visible:
			draws += 1
			if K.shadow:
				shadows += 1
	var site_n := {}
	for k in sites:
		site_n[k] = sites[k].size()
	return {"groups": groups.size(), "by": by, "drawn": drawn, "tris": tris, "alarms": alarms, "sites": site_n,
		"draws": draws, "shadows": shadows, "kinds": kinds.size(), "ms": snappedf(ms, 0.001), "bake_ms": snappedf(bake_ms, 0.1)}


func shots() -> Dictionary:
	return {"herds_meadow": _shot_meadow, "herds_bolt": _shot_bolt}


# ---------------------------------------------------------------------------------------------------------------------
# off-screen shots (systems/life/shots.gd): --life-shots=herds_meadow,herds_bolt
# ---------------------------------------------------------------------------------------------------------------------

const SHOT_AT := Vector2(-455.0, 150.0)   # a meadow by the hometown road (the vat probe's spot)


func _shot_stage(S) -> Vector3:
	_spawn_t = 1e9   # no streamed herds in the frame (shot runs only; the run quits afterwards)
	clear()
	for i in 120:   # let the old herds fade away
		update(1.0 / 60.0)
	groups.clear()
	for k in sites:
		for s: Site in sites[k]:
			s.active = false
	await S.place(SHOT_AT.x, SHOT_AT.y, 0.0, 15.5, 60)
	return Vector3(L.player_info.x, L.player_info.y, L.player_info.z)


## A deer herd (with the stag) and a sheep flock grazing close up, seen from just above the grass.
func _shot_meadow(S) -> void:
	var base: Vector3 = await _shot_stage(S)
	var d := spawn_at("deer", base.x - 4.0, base.z - 30.0)
	var sh := spawn_at("sheep", base.x + 4.0, base.z - 31.0)
	for g in [d, sh]:
		if g:
			for a: Agent in g.agents:
				a.s = 1.0
	await S.wait(30)
	var y: float = W.height_at(base.x, base.z - 30.0)
	await S.view(Vector3(base.x - 2.0, y + 1.7, base.z - 20.0), Vector3(base.x, y + 0.4, base.z - 31.0))


## A deer herd and rabbits a second after a blast beside them: mid-bolt, galloping away.
func _shot_bolt(S) -> void:
	var base: Vector3 = await _shot_stage(S)
	var d := spawn_at("deer", base.x - 4.0, base.z - 34.0)
	var r := spawn_at("rabbit", base.x - 2.0, base.z - 30.0)
	for g in [d, r]:
		if g:
			for a: Agent in g.agents:
				a.s = 1.0
	await S.wait(20)
	var y: float = W.height_at(base.x, base.z - 32.0)
	L.add_threat(Vector3(base.x + 6.0, y, base.z - 38.0), 8.0, 1.0)
	await S.view(Vector3(base.x - 18.0, y + 4.0, base.z - 18.0), Vector3(base.x - 6.0, y + 0.8, base.z - 40.0), 50)
