extends Node
## companions — K4 broom companion (EXPANSION §3 K4; docs/systems/story.md §kit K4), a child of the kit: a cast member
## who leads her along points (a `follow_trail` step with `npc`) or follows her (a `lead` step with `npc`), on foot or on
## the broom. The npc must be staged for the step (cast homes); the kit moves it through cast.air_pose / walk_pose.
##   leader  goes the points ahead (cruise 14 m/s on the broom, 4.2 on foot, or the point's speed), stops `stop` s where a
##           point says so, waits (hovers, turns to her) while she is more than `wait` m behind, goes on within
##           0.6 × wait; `race`: never waits (13 m/s unless the point says).
##   follower on foot walks `gap` m behind her along her own path (runs to her from farther than gap + 8 m); on the broom flies her path `delay` s later, 1.4 m to
##           the side, catching up at up to 1.4 × her pace after a stop. Where her line passed within `bump_r` of a
##           `bumps` point the follower bumps: a 0.9 s stop with a wobble, kit:bump {npc, at}.
##   CO.leader(npc, points, {broom, wait, speed, race, stops}) · CO.follower(npc, {broom, delay, gap, bumps, bump_r})
##   CO.stop(npc) · CO.state(npc) → {mode, waiting, done, bumps, at} · CO.active() → [npc]
## Her path is a fixed ring of samples (PATH_N × PATH_DT s); nothing is allocated per frame. Idle (no companion) the
## tick returns at once.

const BROOM_SPEED := 14.0
const FOOT_SPEED := 4.2
const RUN_SPEED := 6.5        # a follower on foot more than gap + HURRY m behind runs to her
const HURRY := 8.0
const RACE_SPEED := 13.0
const FLY_H := 2.2            # a broom leader flies this high over a point on the ground
const ARRIVE_AIR := 1.5
const ARRIVE_FOOT := 0.6
const PATH_DT := 0.05         # her path: one sample per 0.05 s …
const PATH_N := 320           # … 16 s of it
const SIDE := 1.4
const CATCH := 1.4
const BUMP_T := 0.9
const TURN := 6.0
const APPEAR := 60.0          # an npc staged farther than this from her joins beside her instead

var S
var kit
var _c: Dictionary = {}       # npc -> state (see _new)
var _path := PackedVector3Array()
var _path_t := PackedFloat64Array()
var _head := -1               # last written sample
var _count := 0
var _sample_t := 0.0
var _clock := 0.0


func _init(story, k) -> void:
	S = story
	kit = k
	name = "companions"
	_path.resize(PATH_N)
	_path_t.resize(PATH_N)


func start(_loaded: bool) -> void:
	for id in _c.keys():
		stop(str(id))
	_c.clear()
	_count = 0
	_head = -1


func active() -> Array:
	return _c.keys()


func state(npc: String) -> Dictionary:
	var c = _c.get(npc)
	if not (c is Dictionary):
		return {"mode": "", "waiting": false, "done": false, "bumps": 0, "at": 0}
	return {"mode": c.mode, "waiting": c.waiting, "done": c.done, "bumps": c.bumps, "at": c.i}


func _new(npc: String, mode: String, broom: bool) -> Dictionary:
	var C = G.sys("cast")
	var p = C.pos_of(npc) if C else null
	var P = G.sys("player")
	var at: Vector3 = p if p is Vector3 else (P.pos if P else Vector3.ZERO)
	return {"npc": npc, "mode": mode, "broom": broom, "pos": at, "yaw": 0.0, "pts": PackedVector3Array(), "stops": [],
		"speeds": [], "i": 0, "stop_t": 0.0, "wait": 22.0, "speed": 0.0, "race": false, "waiting": false, "done": false,
		"done_t": -1.0, "delay": 2.5, "gap": 2.5, "lag": 2.5, "bumps_at": PackedVector3Array(), "bump_ids": [],
		"bump_r": 1.6, "armed": [], "bump_t": 0.0, "bumps": 0, "moving": false, "running": false, "st": null, "v": null}


## A leader: npc goes along points (Vector3 | anchor name | {at, y?, stop?, speed?}).
func leader(npc: String, points: Array, o: Dictionary = {}) -> void:
	var c := _new(npc, "leader", bool(o.get("broom", false)))
	var pts := PackedVector3Array()   # built here, then stored (a packed array read out of a Dictionary is a copy)
	for p in points:
		var q: Vector3 = _resolve(p)
		if q == Vector3.INF:
			continue
		if c.broom and not (p is Dictionary and p.has("y")):
			q.y += FLY_H
		pts.append(q)
		c.stops.append(float(p.get("stop", 0.0)) if p is Dictionary else 0.0)
		c.speeds.append(float(p.get("speed", 0.0)) if p is Dictionary else 0.0)
	c.pts = pts
	if o.get("stops") is Array:
		for j in mini(o.stops.size(), c.stops.size()):
			c.stops[j] = float(o.stops[j])
	_join(c, c.pts[0] if c.pts.size() else Vector3.INF, 6.0)
	c.wait = float(o.get("wait", 22.0))
	c.speed = float(o.get("speed", 0.0))
	c.race = bool(o.get("race", false))
	c.st = o.get("st")
	c.v = o.get("v")
	_c[npc] = c


## A follower: npc trails her (on foot gap m behind; on the broom her path delay s later, to the side).
func follower(npc: String, o: Dictionary = {}) -> void:
	var c := _new(npc, "follower", bool(o.get("broom", false)))
	c.delay = float(o.get("delay", 2.5))
	c.lag = c.delay
	c.flank = Vector3.RIGHT * SIDE
	c.gap = float(o.get("gap", 2.5))
	c.bump_r = float(o.get("bump_r", 1.6))
	var at := PackedVector3Array()
	for b in o.get("bumps", []):
		var q: Vector3 = _resolve(b)
		if q != Vector3.INF:
			at.append(q)
			c.bump_ids.append(str(b) if b is String else "")
			c.armed.append(true)
	c.bumps_at = at
	_join(c, Vector3.INF, -3.0)
	c.st = o.get("st")
	c.v = o.get("v")
	_c[npc] = c


## An npc staged far away (or not placed yet) joins her: `ahead` m from her toward `toward` (or behind her when < 0).
func _join(c: Dictionary, toward: Vector3, ahead: float) -> void:
	var P = G.sys("player")
	if P == null:
		return
	var her: Vector3 = P.pos
	if Vector2(c.pos.x - her.x, c.pos.z - her.z).length() <= APPEAR:
		return
	var d := Vector3(toward.x - her.x, 0, toward.z - her.z) if toward != Vector3.INF else Vector3.ZERO
	if d.length() < 0.1:
		d = Vector3(sin(P.get("face_yaw") if P.get("face_yaw") != null else 0.0), 0, cos(P.get("face_yaw") if P.get("face_yaw") != null else 0.0))
	var at: Vector3 = her + d.normalized() * ahead
	at.y = her.y + (FLY_H if c.broom else 0.0)
	c.pos = at


## Let npc go: the cast puts it back where the step stands it.
func stop(npc: String) -> void:
	if not _c.has(npc):
		return
	_c.erase(npc)
	var C = G.sys("cast")
	if C:
		C.stage(true)


# ---- the kit's steps ------------------------------------------------------------------------------------------------

static func npcs(st) -> Array:
	var n = st.get("npc") if st is Dictionary else null
	if n is Array:
		return n.map(func(x): return str(x))
	return [str(n)] if n is String and n != "" else []


func begin_leader(st: Dictionary, v: Dictionary, _pts: PackedVector3Array) -> void:
	var ids := npcs(st)
	var raw: Array = st.get("points", [])
	for k in ids.size():
		# several leaders go the same points; a side offset keeps them apart
		leader(ids[k], raw, {"broom": st.get("broom", false), "wait": st.get("wait", 22.0), "race": st.get("race", false),
			"speed": float(st.get("speed", RACE_SPEED if st.get("race", false) else 0.0)), "st": st, "v": v})
		_c[ids[k]]["side"] = (float(k) - (ids.size() - 1) * 0.5) * SIDE
	_resume(st, v)


func begin_follower(st: Dictionary, v: Dictionary) -> void:
	for id in npcs(st):
		follower(id, {"broom": st.get("broom", false), "delay": st.get("delay", 2.5), "gap": st.get("gap", 2.5),
			"bumps": st.get("bumps", []), "bump_r": st.get("bump_r", 1.6), "st": st, "v": v})


## A load mid-step: a leader starts from the point she has reached, not from the first.
func _resume(_st: Dictionary, v: Dictionary) -> void:
	var at := int(v.get("next", 0))
	if at <= 0:
		return
	for id in _c:
		var c: Dictionary = _c[id]
		if c.mode == "leader" and c.pts.size():
			c.i = mini(at, c.pts.size() - 1)
			c.pos = c.pts[maxi(0, c.i - 1)]


func end_step() -> void:
	var had := _c.size() > 0
	_c.clear()
	if had:
		var C = G.sys("cast")
		if C:
			C.stage(true)


# ---- per frame ------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	if _c.is_empty():
		return
	_clock += dt
	var P = G.sys("player")
	if P == null:
		return
	_record(P.pos, dt)
	for id in _c:
		var c: Dictionary = _c[id]
		if c.mode == "leader":
			_lead(c, P, dt)
		else:
			_follow(c, P, dt)
		_place(c)


func _record(p: Vector3, dt: float) -> void:
	_sample_t -= dt
	if _sample_t > 0.0 and _count > 0:
		return
	_sample_t = PATH_DT
	_head = (_head + 1) % PATH_N
	_path[_head] = p
	_path_t[_head] = _clock
	_count = mini(_count + 1, PATH_N)


## Her position at clock time t (clamped to the ring's span).
func _her_at(t: float) -> Vector3:
	if _count == 0:
		return Vector3.INF
	var j := _head
	for n in _count - 1:
		var pj := (j - 1 + PATH_N) % PATH_N
		if _path_t[pj] <= t:
			var t0: float = _path_t[pj]
			var t1: float = _path_t[j]
			var k := clampf((t - t0) / maxf(t1 - t0, 1e-4), 0.0, 1.0)
			return _path[pj].lerp(_path[j], k)
		j = pj
	return _path[j]


## The point of her path `d` m back from her (along the path).
func _her_back(d: float) -> Vector3:
	if _count == 0:
		return Vector3.INF
	var j := _head
	var left := d
	for n in _count - 1:
		var pj := (j - 1 + PATH_N) % PATH_N
		var seg: float = _path[j].distance_to(_path[pj])
		if seg >= left:
			return _path[j].lerp(_path[pj], left / maxf(seg, 1e-4))
		left -= seg
		j = pj
	return _path[j]


func _lead(c: Dictionary, P, dt: float) -> void:
	if c.done or c.pts.is_empty():
		_face(c, P.pos, dt)
		c.moving = false
		return
	var her: Vector3 = P.pos
	var d_her: float = Vector2(her.x - c.pos.x, her.z - c.pos.z).length()
	if not c.race:
		if d_her > float(c.wait):
			c.waiting = true
		elif d_her < float(c.wait) * 0.6:
			c.waiting = false
	if c.stop_t > 0.0:
		c.stop_t = float(c.stop_t) - dt
		c.moving = false
		_face(c, her, dt)
		return
	if c.waiting:
		c.moving = false
		_face(c, her, dt)
		return
	var tgt: Vector3 = c.pts[c.i] + _side(c, c.pts[c.i])
	var sp := float(c.speeds[c.i]) if float(c.speeds[c.i]) > 0.0 else (float(c.speed) if float(c.speed) > 0.0 else
		(BROOM_SPEED if c.broom else FOOT_SPEED))
	var to: Vector3 = tgt - c.pos
	if not c.broom:
		to.y = 0.0
	var dist := to.length()
	var arrive := ARRIVE_AIR if c.broom else ARRIVE_FOOT
	if dist <= maxf(arrive, sp * dt):
		c.pos = Vector3(tgt.x, tgt.y if c.broom else c.pos.y, tgt.z)
		c.stop_t = float(c.stops[c.i])
		c.i = int(c.i) + 1
		if c.i >= c.pts.size():
			c.i = c.pts.size() - 1
			c.done = true
			c.done_t = _clock
		return
	var step: Vector3 = to / dist * sp * dt
	c.pos = c.pos + step
	c.moving = true
	_aim(c, step, dt)


func _follow(c: Dictionary, P, dt: float) -> void:
	var her: Vector3 = P.pos
	if c.bump_t > 0.0:
		c.bump_t = float(c.bump_t) - dt
		c.moving = false
		c.yaw = float(c.yaw) + sin(_clock * 31.0) * dt * 3.0   # the wobble
		if c.broom:
			c.lag = float(c.lag) + dt
		return
	var tgt: Vector3
	var line: Vector3          # her own line (the bumps are judged on it)
	if c.broom:
		# catch up: the replay runs up to CATCH × her pace until the lag is back to `delay`
		if float(c.lag) > float(c.delay):
			c.lag = maxf(float(c.delay), float(c.lag) - (CATCH - 1.0) * dt)
		tgt = _her_at(_clock - float(c.lag))
		if tgt == Vector3.INF:
			return
		line = tgt
		var back := _her_at(_clock - float(c.lag) - 0.25)
		var dir := Vector3(tgt.x - back.x, 0, tgt.z - back.z)
		if dir.length() > 0.05:
			c.flank = dir.normalized().cross(Vector3.UP) * SIDE
		# Keep the last side while hovering to read the next ring. A zero
		# horizontal velocity used to put both riders on the same broom.
		tgt += c.flank
	else:
		if Vector2(her.x - c.pos.x, her.z - c.pos.z).length() <= float(c.gap):
			c.moving = false
			c.running = false
			_face(c, her, dt)
			return
		tgt = _her_back(float(c.gap))
		if tgt == Vector3.INF:
			return
		line = tgt
	var to: Vector3 = tgt - c.pos
	if not c.broom:
		to.y = 0.0
	var dist := to.length()
	c.running = not c.broom and Vector2(her.x - c.pos.x, her.z - c.pos.z).length() > float(c.gap) + HURRY
	var max_sp := RUN_SPEED if c.running else (BROOM_SPEED if c.broom else FOOT_SPEED) * CATCH
	var move := minf(dist, max_sp * dt) if not c.broom else minf(dist, maxf(max_sp * dt, dist * minf(1.0, dt * 6.0)))
	if dist > 0.02:
		var step: Vector3 = to / dist * move
		c.pos = c.pos + step
		c.moving = move > 0.01
		_aim(c, step, dt)
	else:
		c.moving = false
	_bumps(c, line)


## Her line (the follower's target) passing within bump_r of a bump point: the follower bumps there once per pass.
func _bumps(c: Dictionary, line: Vector3) -> void:
	if c.bumps_at.is_empty():
		return
	var r := float(c.bump_r)
	if c.st is Dictionary and c.v is Dictionary and kit:
		r /= kit.tol(c.st, c.v)
	for j in c.bumps_at.size():
		var b: Vector3 = c.bumps_at[j]
		var d := Vector2(line.x - b.x, line.z - b.z).length()
		if c.armed[j] and d <= r:
			c.armed[j] = false
			c.bump_t = BUMP_T
			c.bumps = int(c.bumps) + 1
			G.emit("kit:bump", {"npc": c.npc, "at": c.bump_ids[j] if c.bump_ids[j] != "" else b})
		elif not c.armed[j] and d > r * 1.5 + 0.5:
			c.armed[j] = true


func _side(c: Dictionary, q: Vector3) -> Vector3:
	var s := float(c.get("side", 0.0))
	if absf(s) < 0.01:
		return Vector3.ZERO
	# Use the leg's bearing. Steering perpendicular to the shrinking gap from the
	# rider makes the offset orbit a waypoint at coarse physics steps.
	var d := Vector3.ZERO
	if c.i > 0:
		d = q - c.pts[c.i - 1]
	elif c.pts.size() > 1:
		d = c.pts[1] - q
	d.y = 0.0
	return d.normalized().cross(Vector3.UP) * s if d.length_squared() > 0.01 else Vector3.RIGHT * s


func _aim(c: Dictionary, step: Vector3, dt: float) -> void:
	if Vector2(step.x, step.z).length() > 1e-4:
		var want := atan2(step.x, step.z)
		c.yaw = float(c.yaw) + wrapf(want - float(c.yaw), -PI, PI) * minf(1.0, dt * TURN)


func _face(c: Dictionary, p: Vector3, dt: float) -> void:
	var d := Vector2(p.x - c.pos.x, p.z - c.pos.z)
	if d.length() > 0.3:
		var want := atan2(d.x, d.y)
		c.yaw = float(c.yaw) + wrapf(want - float(c.yaw), -PI, PI) * minf(1.0, dt * TURN)


## Into the cast: in the air on the broom, else walking (its walk loop while it moves, standing still when not).
func _place(c: Dictionary) -> void:
	var C = G.sys("cast")
	if C == null:
		return
	if c.broom:
		C.air_pose(str(c.npc), c.pos, float(c.yaw), true)
		return
	var p: Vector3 = c.pos
	if S and S.has_method("ground"):
		p.y = S.ground(p.x, p.z, p.y + 2.0)
		c.pos = p
	C.walk_pose(str(c.npc), p, float(c.yaw))
	var want := ("run" if c.running else "walk") if c.moving else "idle"
	if c.get("posed") != want:
		c["posed"] = want
		var n = C.get_npc(str(c.npc))
		if n:
			n.pose = want   # its loop (flowers_beats walks a guard off the same way); the cast's stage() puts it back
		C.set_pose(str(c.npc), want)


func _resolve(p) -> Vector3:
	if p is Vector3:
		return p
	var a := str(p.get("at", "")) if p is Dictionary else str(p)
	var q: Vector3 = S.anchor(a) if S else Vector3.INF
	if q != Vector3.INF and p is Dictionary and p.has("y"):
		q.y += float(p.y)
	return q
