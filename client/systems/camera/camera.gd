extends Node
## G.sys("camera") — the third-person orbit camera (web src/player/camera.js): collision with the world, distance by
## state, the shoulder offset while aiming, the broom chase (wider and faster, swings out with the bank, roll), lock-on
## framing, cinematics, FOV kicks. `-- --fly` gives a free camera for captures (WASD + mouse, Space / C up / down,
## Shift fast) and leaves the heroine where she is.
##
##   cam.yaw / cam.pitch / cam.dist      (yaw: pivot -> camera is (sin yaw·cos p, -sin p, cos yaw·cos p))
##   cam.fov_kick(k)  cam.snap()  cam.set_behind(player_yaw)
##   await cam.cinematic(pos, look, dur, ease)   cam.release()   a story shot; it keeps out of walls, grass and water
##   cam.kick(dir, k)   a jolt along a blow (a spring offset, k ~ 0.1-0.3 m)   cam.punch(k)   a short FOV push-in (k 0-1)
##   cam.angle(at, {dur, hold})   a low three-quarter shot of her and `at` (a guardian rising), then back to play
##   cam.rig_fx       trailer takes: true = the shake, kicks and punches also move a rig-posed camera
##   cam.forward      unit view direction (read-only mirror)
## Lock-on: reads G.sys("combat").lock_target ({pos: Vector3, height, dead}) when a combat system offers one.

const SENS := 0.0024
## The lens: a sphere round the camera, wider than the near plane's corners (0.08 m near, half-diagonal ~0.1 m at the
## broom's widest FOV), swept from her head to the wanted distance, so the near plane never cuts a wall or a roof.
const LENS_R := 0.24
## Leave room between the shoulder sweep and the handholds even at the
## widest side view. Mouse, stick and touch then reverse without a dead arc.
const CLIMB_ARC := 1.275
## m she may get ahead of the camera when she falls fast: she stays in the picture down to the landing.
const FALL_SLACK := 1.4
## The camera may lag a pull-in by this much (inside the lens margin): smooth, yet the lens never crosses a surface.
const LENS_LAG := 0.12
## What the lens stops at: layer 1 = the world's static colliders (buildings, roofs, rocks, props: world.gd bodies,
## default layer) and the terrain heightfield. Not her own layer (2), loose craft parts (16) or debris.
const SOLID_MASK := 1
## The near fade (render/look.gdshaderinc mv_near_cut): world fragments closer than this to the follow camera thin out
## by dither and are gone under 35 % of it, for what has no collider (tree crowns, foliage cards, small props).
const NEAR_FLORA := 1.5
const NEAR_SOLID := 0.6
const NEAR_CAST := 0.45   # her and the cast (cel): the hat brim or a passer-by right at the lens
## Composed shots (trailer rig, story cinematics, tracks) keep their foreground, but what is right at the lens still
## goes: a tree crown or a door jamb the camera passes through, the inside of her hat brim.
const LENS_FLORA := 0.55
const LENS_SOLID := 0.35
const LENS_CAST := 0.3
## A story shot (cinematic) keeps this far over the land, where the grass stands, and over the water.
const OVER_LAND := 1.2
const OVER_WATER := 0.35
## So far toward what it films the lens must see (m), and from so far round her a better place is looked for.
const SHOT_REACH := 14.0
## What the lens may not look through is at least this wide; a trunk or a post belongs in the picture (m).
const WALL_W := 0.7
## a conversation's shot goes along with somebody who has moved this far from her mark, and no further than that (m)
const GO_FROM := 0.12
const GO_FAR := 5.0
const GO_BEHIND := 0.3
const PEEK := 1.16
const PEEK_DEPTH := 2.24
## Lock-on never tilts the look more than this above level (rad): a rider high overhead is framed by craning up and
## back, not by aiming at the sky.
const LOCK_TILT := 0.3

var cam: Camera3D
var yaw := 0.0
var pitch := -0.18
var dist := 5.2
var target_dist := 5.2
var _gesture_distance := 1.0
var shoulder := 0.0
var air := 0.0                  # 0…1 she is carried up (systems/winds): further back, looking up
var air_open := 0.0             # 0…1 at the top of it: wide, looking down over the land
var forward := Vector3(0, 0, -1)
var free_fly := false
var shake := Vector3.ZERO      # added each frame (an fx system may set it)
var track = null               # captures: Vector3 offset from her (a fixed side view that follows her), or null
var rig = null                 # trailer takes (tools/trailer/rig.gd): Callable(cam, rdt) -> bool, true = it posed the camera

var _pivot := Vector3.ZERO
var _look := Vector3.ZERO
var _under_lip := 0.0
var _corner := 0.0
var _corner_want := 0.0
var _corner_check := 0.0
var _snap := true
var _fov_kick := 0.0
var _fov := 60.0
var rig_fx := false
## Added to the lens only. The next shot uses the undisturbed ray.
var lens_offset := Vector3.ZERO
var _motion := 1.0
var _kick := Vector3.ZERO
var _kick_v := Vector3.ZERO
var _punch := 0.0               # FOV push-in (degrees, < 0 is in)
var _punch_t := 9.0
var _punch_k := 0.0
var _angle_hold := -1.0         # an angle() shot holding (s left), -1 = none
var _idle_look := 0.0
var _chase_yaw := 0.0
var _water_frame := 0.0
var _high_frame := 0.0
var _chase_roll := 0.0
var _lock_w := 0.0
var _lock_lv := Vector3.ZERO   # the lock-on look direction, eased
var _cut_rider := false
var _cine = null               # {from_pos, from_look, to_pos, to_look, t, dur, ease, cur_pos, cur_look}
var _release_t := 0.0
var _rel_pos := Vector3.ZERO
var _rel_look := Vector3.ZERO
var _rq := PhysicsRayQueryParameters3D.new()
var _sq := PhysicsShapeQueryParameters3D.new()
var _lens := SphereShape3D.new()
var _ex: Array[RID] = []
var _near_on := -1              # the mv_near global as last written (-1 = never)
var _sens := 1.0                # settings sens / invertY (read at setup and on "settings:changed")
var _invert_y := false
var _fly_speed := 12.0

signal arrived


func setup() -> void:
	cam = Camera3D.new()
	cam.name = "camera"
	cam.fov = 60.0
	cam.near = 0.08
	cam.far = 4000.0
	G.world_root.add_child(cam)
	cam.make_current()
	G.camera = cam
	free_fly = G.params.has("fly")
	_rq.collision_mask = SOLID_MASK
	_lens.radius = LENS_R
	_sq.shape = _lens
	_sq.collision_mask = SOLID_MASK
	_sq.margin = 0.01
	_near(0)
	var inp = G.sys("input")
	if inp and inp.has_method("setting"):
		_settings({"sens": inp.setting("sens", 1.0), "invertY": inp.setting("invertY", false), "shake": inp.setting("shake", true)})
	G.on("settings:changed", _settings)
	if G.params.has("cam-yaw"):
		yaw = float(G.params["cam-yaw"])
	if G.params.has("cam-pitch"):
		pitch = float(G.params["cam-pitch"])
	snap()   # she has her place already: the world looks round from there first, not from the middle of the island


func _settings(all) -> void:
	if all is Dictionary:
		_sens = float(all.get("sens", _sens))
		_invert_y = bool(all.get("invertY", _invert_y))
		_motion = clampf(float(all.get("shake", _motion)), 0.0, 1.0)
		if _motion == 0.0:
			_kick = Vector3.ZERO
			_kick_v = Vector3.ZERO
			_punch = 0.0
			_punch_t = 9.0


func fov_kick(k: float = 1.0) -> void:
	_fov_kick = maxf(_fov_kick, k * 10.0)


## A jolt along a blow (dir: the push, any length): the lens is knocked that way and springs back in ~0.2 s.
func kick(dir: Vector3, k: float = 0.15) -> void:
	if dir.length_squared() < 1e-6 or not (k > 0.0):
		return
	_kick_v = (_kick_v + dir.normalized() * minf(k, 0.4) * 22.0 * _motion).limit_length(5.5 * _motion)


## A short push-in of the lens (finishers, kills, parries, a big spell going off): narrows the FOV by up to 5° for an
## instant, then eases back over 0.35 s.
func punch(k: float = 0.6) -> void:
	k = clampf(k, 0.0, 1.0) * _motion
	if k <= 0.0:
		return
	if _punch_t < 0.4 and k <= _punch_k:
		return
	_punch_k = k
	_punch_t = 0.0


## The camera's own clock: the frame's delta with the time scale taken out (combat's frame clock when it runs), so a
## jolt still plays through a hit-stop.
func _real_dt(rdt: float) -> float:
	var cb = G.sys("combat")
	var r = cb.get("rdt") if cb else null
	return float(r) if r is float and r > 0.0 else rdt


func _fx_step(dt: float) -> void:
	# Analytic damped spring. A long frame must never turn a small impulse
	# into a camera jump. Same stiffness (320) and damping (26) at any FPS.
	if _kick_v != Vector3.ZERO or _kick != Vector3.ZERO:
		var w := sqrt(151.0)
		var sn := sin(w * dt) / w
		var cs := cos(w * dt)
		var decay := exp(-13.0 * dt)
		var old := _kick
		_kick = ((cs + 13.0 * sn) * old + sn * _kick_v) * decay
		_kick_v = ((cs - 13.0 * sn) * _kick_v - 320.0 * sn * old) * decay
	if _kick.length_squared() < 1e-8 and _kick_v.length_squared() < 1e-6:
		_kick = Vector3.ZERO
		_kick_v = Vector3.ZERO
	_punch_t += dt
	var t := _punch_t
	_punch = 0.0 if t > 0.41 else -5.0 * _punch_k * (t / 0.06 if t < 0.06 else 1.0 - _ease("inOut", (t - 0.06) / 0.35))


## A low three-quarter shot of her and `at` (a guardian rising: it fills the frame behind her), held o.hold s, then
## eased back to the play camera. o: dur (s to fly in, default 0.7 × hold), hold (default 1.1). Skipped while another
## cinematic holds the camera or a trailer rig poses it.
func angle(at: Vector3, o := {}) -> void:
	if cam == null or _cine != null or (rig is Callable and rig.is_valid()) or free_fly:
		return
	var P = G.sys("player")
	if not (P is PlayerSystem) or P.body == null:
		return
	var her: Vector3 = P.visual_pos
	var d := Vector3(at.x - her.x, 0.0, at.z - her.z)
	if d.length_squared() < 0.01:
		d = Vector3(-sin(yaw), 0.0, -cos(yaw))
	d = d.normalized()
	var side := Vector3(-d.z, 0.0, d.x)
	if side.dot(cam.global_position - her) < 0.0:
		side = -side
	var pos := her - d * 3.4 + side * 1.9 + Vector3(0, 0.75, 0)
	var gy: float = _floor_at(P, pos.x, pos.z, pos.y + 1.0)
	pos.y = maxf(pos.y, gy + 0.6)
	var look := her.lerp(at, 0.62) + Vector3(0, 1.2 + maxf(0.0, at.y - her.y) * 0.35, 0)
	var hold := float(o.get("hold", o.get("dur", 1.1)))
	_cine = {"from_pos": cam.global_position, "from_look": _look, "to_pos": pos, "to_look": look, "t": 0.0,
		"dur": float(o.get("fly", 0.35)), "ease": "out", "cur_pos": cam.global_position, "cur_look": _look, "done": false}
	_release_t = 0.0
	_angle_hold = hold


# A brief suggestion for the very first lock. Stay in the normal
# collision-aware chase rig, including when a player takes over.
var _face_at := Vector3.INF
var _face_left := 0.0


func face_opponent(at: Vector3) -> void:
	if not free_fly and rig == null and track == null and not cinematic_active and G.mode == "play":
		_face_at = at
		_face_left = 0.68


## A journey switch invalidates the old shot's owner. Blending from
## its last position can expose the whole map during a distant reload.
## The story session has advanced before this is called, so waiters on
## a pan can safely notice cancellation without waiting for another pan.
func reset_journey() -> void:
	var pending: bool = _cine != null and not _cine.done
	if pending:
		_cine.done = true   # its waiter goes on below, when all of this is set
	release()
	_release_t = 0.0
	_punch = 0.0
	_punch_t = 9.0
	_kick = Vector3.ZERO
	_kick_v = Vector3.ZERO
	_fov = 60.0
	_fov_kick = 0.0
	_chase_roll = 0.0
	_face_left = 0.0
	_water_frame = 0.0
	_high_frame = 0.0
	_lock_w = 0.0
	snap()
	if pending:
		arrived.emit()


func snap() -> void:
	_under_lip = 0.0
	_corner = 0.0
	_corner_want = 0.0
	_corner_check = 0.0
	_snap = true
	# She has been set down far away: the lens goes along at once. The world streams in round it, and its next look round
	# from the old place would drop the houses that have just been loaded at the new one.
	var P = G.sys("player")
	if cam and P is PlayerSystem and P.body and _cine == null and rig == null and track == null and not free_fly \
			and cam.global_position.distance_squared_to(P.pos) > 1e4:
		cam.global_position = P.pos + Vector3.UP * 3.0


func set_behind(player_yaw: float) -> void:
	yaw = player_yaw + PI
	pitch = -0.18


## A brief object close-up owns only the image. Controls and touch
## input remain active, and a movement cancels the glance immediately.
var showing_detail: bool:
	get: return _cine != null and _cine.has("glance") and _cine.get("object_only", false)


var showing_pair: bool:
	get: return _cine != null and _cine.has("glance") and _cine.get("pair", false)


var in_conversation: bool:
	get: return _cine != null and _cine.has("dialogue_fov") and not _cine.has("glance")


var cinematic_active: bool:
	get: return _cine != null or _release_t > 0.0


## Fly to a fixed shot and hold it until release(). Returns when the camera arrives, or when the shot is dropped on its way.
## The lens stands where it can see (shot_place) and cuts there when a house is in its path. `exact`: the place is meant as
## it is, low or tight, and somebody has looked at it.
func cinematic(pos: Vector3, look: Vector3, dur: float = 1.2, ease_kind: String = "inOut", exact := false) -> void:
	var from_pos := cam.global_position
	var from_look := _look
	if _cine != null:
		from_pos = _cine.cur_pos
		from_look = _cine.cur_look
	if not exact:
		pos = shot_place(pos, look)
		if _wall_between(from_pos, pos) < from_pos.distance_to(pos):
			from_pos = pos
			from_look = look
	_drop_shot()
	_angle_hold = -1.0
	_cine = {"from_pos": from_pos, "from_look": from_look, "to_pos": pos, "to_look": look, "t": 0.0 if dur > 0.0 else 1.0,
		"dur": maxf(0.0, dur), "ease": ease_kind, "cur_pos": from_pos, "cur_look": from_look, "done": false}
	_release_t = 0.0
	await arrived


## Whoever waits for a shot goes on when it is dropped before it arrives.
func _drop_shot() -> void:
	var waited: bool = _cine != null and not _cine.done
	_cine = null
	if waited:
		arrived.emit()


## Where a shot asked for at `at` can stand: off the grass and out of the water, in the open, with nothing wide before what it
## films. A place inside a house or behind its corner is drawn in toward her, or goes round her to the side that sees most.
func shot_place(at: Vector3, look: Vector3) -> Vector3:
	var P = G.sys("player")
	if not (P is PlayerSystem) or P.body == null:
		return at
	_ex = [P.body.get_rid()]
	at.y = maxf(at.y, _shot_low(P, at))
	if _shot_clear(at, look):
		return at
	var from: Vector3 = P.visual_pos + Vector3.UP * 1.36
	var want := from.distance_to(at)
	if want > SHOT_REACH:
		# she is not in this one: only out of the roof it would stand in
		for i in 16:
			if not _in_solid(at):
				break
			at.y += 1.0
		return at
	var best := at
	var most := -1.0
	for turn: float in [0.0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4]:
		for lift: float in [0.0, 0.8]:
			var q := from + (at - from).rotated(Vector3.UP, turn) + Vector3.UP * lift
			q.y = maxf(q.y, _shot_low(P, q))
			q = dialogue_eye(from, q)
			var room := minf(q.distance_to(from), want)
			var clear := _shot_clear(q, look)
			if clear and room > minf(want * 0.6, 2.4):
				return q
			if clear:
				room += want
			if room > most:
				best = q
				most = room
	return best


## The lens stands in the open there and sees what it films, or at least SHOT_REACH toward it. When that is a thing with walls
## of its own, these may end the view.
func _shot_clear(at: Vector3, look: Vector3) -> bool:
	if _in_solid(at):
		return false
	var far := minf(at.distance_to(look) - (2.0 if _in_solid(look) else 0.3), SHOT_REACH)
	return far <= 0.0 or _wall_between(at, at + at.direction_to(look) * far) >= far - 0.02


func _shot_low(P, at: Vector3) -> float:
	var low: float = P.height_at(at.x, at.z) + OVER_LAND
	return maxf(low, P.water_surface_at(at.x, at.z) + OVER_WATER) if P.world_is_water(at.x, at.z) else low


func _in_solid(at: Vector3) -> bool:
	_sq.transform = Transform3D(Basis.IDENTITY, at)
	_sq.motion = Vector3.ZERO
	_sq.exclude = _ex
	return not cam.get_world_3d().direct_space_state.intersect_shape(_sq, 1).is_empty()


## How far one sees from `a` toward `b` before a wall, a roof or a hill: their distance when nothing wide stands between.
func _wall_between(a: Vector3, b: Vector3) -> float:
	var length := a.distance_to(b)
	if length < 0.01:
		return length
	var dir := (b - a) / length
	var side := dir.cross(Vector3.UP)
	side = (side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT) * WALL_W
	var gone := 0.0
	for i in 6:
		var free := _ray(a + dir * gone, dir, length - gone, _ex)
		if gone + free >= length - 0.01:
			return length
		var hit := gone + free
		var near := a + dir * maxf(0.0, hit - WALL_W)
		if _ray(near + side, dir, WALL_W * 3.0, _ex) < WALL_W * 3.0 or _ray(near - side, dir, WALL_W * 3.0, _ex) < WALL_W * 3.0:
			return hit
		gone = minf(length, hit + WALL_W)
	return length


## A dialogue is cut on the line. Never interpolate through a face or a
## solid door between two safe camera positions. The gradual lens change
## does not move the camera outside the verified space.
func conversation(shot: Dictionary) -> void:
	if shot.is_empty():
		release()
		return
	var eye: Vector3 = shot.eye
	var aim: Vector3 = shot.aim
	_drop_shot()
	_cine = {"from_pos": eye, "from_look": aim, "to_pos": eye, "to_look": aim, "t": 0.0,
		"dur": 2.8, "ease": "out", "cur_pos": eye, "cur_look": aim, "done": true, "dialogue_fov": shot.fov,
		"wide": bool(shot.get("wide", false)), "object_only": bool(shot.get("object_only", false))}
	# Whoever is filmed may still be coming down from her broom, or ride at anchor on it: the lens goes with her.
	var mark = shot.with.call() if shot.get("with") is Callable else null
	if mark is Vector3:
		_cine["with"] = shot.with
		_cine["mark"] = mark
		_cine["drift"] = Vector3.ZERO
		_cine["going"] = false
	# Follow a falling object from its contact down to its landing.
	# Hold the camera itself fixed, with both sight lines unobstructed.
	var end = shot.get("pan")
	if end is Vector3 and end.distance_squared_to(eye) > 0.25 and not dialogue_blocked(end,eye) \
			and not dialogue_blocked(aim.lerp(end,0.5),eye):
		_cine.to_look = end
		_cine.dur = maxf(0.1,float(shot.get("pan_time",1.0)))
		_cine.ease = "in"
	_release_t = 0.0
	_angle_hold = -1.0


## How far the shot on now has gone along with the one it films.
func shot_drift() -> Vector3:
	return _cine.drift if _cine != null and _cine.has("with") else Vector3.ZERO


## The lens leaves its place once she is further from her mark than a shift of weight, and goes along until it has caught up.
## It stays out of the walls, and does not run after somebody who flies off. Beside a rider with way on her it keeps step:
## trailing behind her it would end in her hat.
func _go_along(c: Dictionary, dt: float) -> void:
	var at = c.with.call() if c.with.is_valid() else null
	if not at is Vector3:
		return
	var gone: Vector3 = at - c.mark
	var rest: Vector3 = gone - c.drift
	if rest.length() < (0.015 if c.going else GO_FROM) or gone.length() > GO_FAR:
		c.going = false
		return
	c.going = true
	var to: Vector3 = gone - (rest * exp(-7.0 * dt)).limit_length(GO_BEHIND)
	if not dialogue_blocked(c.to_look + to, c.to_pos + to):
		c.drift = to


## A brief look at a moving prop. It never owns controls and has no
## coroutine to leave behind if the player takes over or the step ends.
func glance(shot: Dictionary, end: Vector3, span: float) -> void:
	var p = G.sys("player")
	if p == null or cam == null or free_fly or rig != null or track != null or cinematic_active \
			or G.mode != "play" or not p.grounded or p.on_broom or p.speed > 0.44:
		return
	var eye: Vector3 = shot.eye
	var head: Vector3 = p.pos + Vector3.UP * 1.36
	# In a two-shot the pupil is one of the subjects. Check her sight
	# line as well as the centre instead of excluding her from the frame.
	var pair := bool(shot.get("pair", false))
	if pair and dialogue_blocked(head, eye):
		return
	for at: Vector3 in [shot.aim, end, (shot.aim as Vector3).lerp(end, 0.5)]:
		if (not pair and head.distance_squared_to(Geometry3D.get_closest_point_to_segment(head, eye, at)) < 0.64) \
				or dialogue_blocked(at, eye):
			return
	conversation(shot)
	_cine.to_look = end
	_cine.dur = maxf(span, 0.016)
	_cine.ease = "inOut"
	_cine["glance"] = span + 0.68
	_cine["pair"] = pair


## Follow a short action from a vetted, stationary two-shot. Returning
## false retires the pan permanently when the player takes the camera.
func pan_glance(aim: Vector3) -> bool:
	if not showing_pair:
		return false
	_cine.from_look = aim
	_cine.to_look = aim
	return true


func end_glance() -> void:
	if _cine != null and _cine.has("glance"):
		release()


func dialogue_eye(face: Vector3, eye: Vector3) -> Vector3:
	var safe := _safe_follow(face, eye)
	var space := safe.distance_to(face)
	if space < 0.01:
		return face
	# Leave an extra handspan for trim protruding from the collision box.
	var dir := (safe - face) / space
	var wall := _ray(face, dir, space + 0.43, _ex)
	var at := face + dir * clampf(wall - 0.43, 0.0, space)
	# With her head against a wall the way was only felt with a thin ray: the lens must have room at its end too.
	return face if _in_solid(at) else at


func dialogue_blocked(face: Vector3, eye: Vector3) -> bool:
	return dialogue_eye(face, eye).distance_squared_to(eye) > 0.0009


## A cut to a letter, carved plate or small instrument can be closer
## than the reader. Exclude only the rider layer from this lens. Keep
## the actor, cloth, accessories and all physics running on the spot.
func _object_only(on: bool) -> void:
	if on and not _cut_rider and (cam.cull_mask & PlayerSystem.RIDER_LAYER):
		cam.cull_mask &= ~PlayerSystem.RIDER_LAYER
		_cut_rider = true
	elif not on and _cut_rider:
		cam.cull_mask |= PlayerSystem.RIDER_LAYER
		_cut_rider = false


func release(cut := false) -> void:
	_object_only(false)
	_angle_hold = -1.0
	if _cine == null:
		return
	if cut or _cine.has("dialogue_fov"):
		_release_t = 0.0
		_snap = true
	else:
		_rel_pos = _cine.cur_pos
		_rel_look = _cine.cur_look
		_release_t = 0.7
	_drop_shot()


static func _ease(kind: String, t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	match kind:
		"linear": return t
		"out": return 1.0 - (1.0 - t) * (1.0 - t)
		"in": return t * t
	return 4.0 * t * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0


static func _damp(a: float, b: float, l: float, dt: float) -> float:
	return lerpf(a, b, 1.0 - exp(-l * dt))


func _ray(from: Vector3, dir: Vector3, maxd: float, exclude: Array) -> float:
	_rq.from = from
	_rq.to = from + dir * maxd
	_rq.exclude = exclude
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(_rq)
	return maxd if hit.is_empty() else from.distance_to(hit.position)


## How far the lens sphere travels from `from` along `dir` (unit) before it touches a solid, up to maxd; -1 when it
## already touches one at the start (the caller falls back to the thin ray).
func _sweep(from: Vector3, dir: Vector3, maxd: float) -> float:
	_sq.transform = Transform3D(Basis.IDENTITY, from)
	_sq.motion = dir * maxd
	_sq.exclude = _ex
	var r := cam.get_world_3d().direct_space_state.cast_motion(_sq)
	if r.size() < 2 or (r[0] <= 0.0 and r[1] <= 0.0):
		return -1.0
	return r[0] * maxd


## Shoulder offset, lag on a turn, the ground clamp and impact shake all move
## the final eye away from the original sweep. Start inside the rider's capsule,
## even when the damped pivot itself has already gone behind a thin wall.
func _safe_follow(origin: Vector3, eye: Vector3) -> Vector3:
	var d := eye - origin
	var length := d.length()
	if length < 0.0001:
		return origin
	var direction := d / length
	var bound := _sweep(origin, direction, length)
	if bound < 0.0:
		bound = _ray(origin, direction, length + LENS_R, _ex) - LENS_R
	return origin + direction * clampf(bound, 0.0, length)


## In a recessed doorway the normal arm may run straight into a post.
## Ease sideways along the clear side of the jamb. The lens still has to
## fit through both legs and see her face and chest at the final position.
func _visible_across(support: Vector3, eye: Vector3) -> bool:
	var d := eye - support
	var l := d.length()
	return l < 0.001 or _ray(support, d / l, l, _ex) >= l


func _clear_corner(origin: Vector3, eye: Vector3, lateral: Vector3) -> bool:
	var face := origin + Vector3.UP * 0.25
	return _visible_across(face, eye) and _visible_across(origin - Vector3.UP * 0.13, eye) \
			and _visible_across(face + lateral * 0.35, eye) and _visible_across(face - lateral * 0.35, eye)


func _corner_arm(origin: Vector3, normal: Vector3, dir: Vector3, free: float, want: float, dt: float) -> Vector3:
	var lateral := Vector3(cos(_chase_yaw), 0, -sin(_chase_yaw))
	_corner_check -= dt
	if free >= 2.04:
		_corner_want = 0.0
	elif _corner_check <= 0.0 and (free < 1.47 or _corner_want != 0.0):
		_corner_check = 0.085
		var choice := 0.0
		var score := maxf(1.37, free + 0.42)
		var high := origin + Vector3.UP * 0.26
		var reach := minf(want, PEEK_DEPTH)
		for i in 2:
			var side := PEEK if i == 0 else -PEEK
			var joint := _safe_follow(origin, high + lateral * side)
			var eye := _safe_follow(joint, joint + dir * reach)
			var span := (eye - joint).dot(dir)
			var value := span + (0.49 if _corner_want == side else 0.0)
			if span > 1.32 and value > score and _clear_corner(origin, eye, lateral):
				choice = side
				score = value
		_corner_want = choice
	_corner = _corner_want if _snap else move_toward(_corner, _corner_want, dt * 5.9)
	if _corner == 0.0:
		return normal
	var aim := origin + Vector3.UP * 0.26 + lateral * (PEEK if _corner > 0 else -PEEK)
	return _safe_follow(origin, normal.lerp(aim, absf(_corner) / PEEK))


## The ordinary sweep pulls in along the orbit arm. At an overhang it
## can collapse to the rider's eyes while a clear shot exists just under
## the rafters. Swing down only under an actual ceiling and blend back to
## the requested pitch. Neither steering nor the orbit controls are reset.
func _under_eave(origin: Vector3, raw: Vector3, pos: Vector3, dt: float) -> Vector3:
	var cramped := pos.distance_squared_to(origin) < 1.95 * 1.95
	var blocked := cramped and pitch < -0.07 and _ray(origin, Vector3.UP, 1.46, _ex) < 1.45
	# A sloping lip can skim the top of the sweep for only a few frames.
	# Hold the orbit if the hip still has a full, clear line to the lens.
	if blocked:
		var hip := origin - Vector3.UP * 0.53
		if _safe_follow(hip, raw).distance_squared_to(raw) < 0.0025:
			pos = raw
			blocked = false
	if not blocked:
		_under_lip = maxf(0.0, _under_lip - dt / 0.38)
		if _under_lip == 0.0:
			return pos
	var rear := Vector3(sin(_chase_yaw), 0.0, cos(_chase_yaw))
	var shoulder := Vector3(rear.z, 0.0, -rear.x) * 0.30
	var low := _safe_follow(origin, origin + rear * 3.86 + shoulder - Vector3.UP * 0.42)
	if blocked:
		if low.distance_squared_to(origin) <= maxf(2.25, pos.distance_squared_to(origin)):
			_under_lip = 0.0
			return pos
		_under_lip = 1.0
	var w := smoothstep(0.0, 1.0, _under_lip)
	var aim := origin + shoulder + Vector3.UP * 0.045
	_look = _look.lerp(aim + (aim - low).normalized() * 3.6, w)
	if w == 1.0:
		return low
	return _safe_follow(origin, pos.lerp(low, w))


## The lowest the lens may sit at (x, z): the topmost solid under it (roofs, the land), else the baked height field.
func _floor_at(P, x: float, z: float, top: float) -> float:
	_rq.from = Vector3(x, top, z)
	_rq.to = Vector3(x, top - 400.0, z)
	_rq.exclude = _ex
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(_rq)
	if not hit.is_empty():
		return (hit.position as Vector3).y
	var w = G.sys("world")
	return float(w.height_at(x, z)) if w and w.has_method("height_at") else P.ground_y_at(x, z, top)


## The world shaders' near fade (mv_near): mode 1 while this follow camera frames her; 2 (the lens only) for rig,
## cinematic and track shots; 3 protects the speaking pair; 0 off for the free camera.
func _near(mode: int) -> void:
	if mode == _near_on:
		return
	_near_on = mode
	if mode != 1:
		RenderingServer.global_shader_parameter_set("mv_follow_focus", Vector4.ZERO)
	var v := Vector4(0.0, NEAR_FLORA, NEAR_SOLID, NEAR_CAST)
	if mode == 1:
		v.x = 1.0
	elif mode >= 2:
		v = Vector4(1.0, LENS_FLORA, LENS_SOLID, LENS_CAST)
	RenderingServer.global_shader_parameter_set("mv_near", v)


func _process(rdt: float) -> void:
	if cam == null:
		return
	_object_only(track == null and rig == null and not free_fly and _cine != null and _cine.get("object_only", false))
	var fdt := _real_dt(rdt)
	_fx_step(fdt)
	lens_offset = Vector3.ZERO
	if rig is Callable and rig.is_valid() and rig.call(cam, rdt):
		if rig_fx:
			lens_offset = shake + _kick
			cam.global_position += lens_offset
			cam.fov += _punch
		forward = -cam.global_transform.basis.z
		_near(2)
		return
	var inp = G.sys("input")
	var look: Vector2 = inp.take_look() if inp else Vector2.ZERO
	var sens: float = SENS * _sens
	var ymul := -1.0 if _invert_y else 1.0
	if free_fly:
		_near(0)
		_free_fly(rdt, look, sens)
		return
	var P = G.sys("player")
	if not (P is PlayerSystem) or P.body == null:
		return
	# Clicks, sticks and taps in dialogue belong to the reader. A shared
	# frame survives those inputs and can be taken over again in play.
	if _cine != null and _cine.has("glance") and G.mode != "talk":
		_cine.glance -= rdt
		if _cine.glance <= 0.0 or look.length_squared() > 0.64 or P.speed > 0.44 or P.on_broom \
				or (inp and (inp.held("forward") or inp.held("back") or inp.held("left") or inp.held("right") \
				or inp.pressed("cast") or inp.pressed("attack") or inp.pressed("dodge"))):
			release()
	if track == null and _cine != null and _cine.has("dialogue_fov"):
		_near(3)
	else:
		_near(1 if track == null and _cine == null else 2)
	if track is Vector3:
		var at: Vector3 = P.visual_pos
		cam.global_position = at + track
		cam.look_at(at + Vector3(0, 0.95, 0), Vector3.UP)
		cam.fov = 60.0
		forward = -cam.global_transform.basis.z
		return
	if G.mode == "play" and _cine == null:
		yaw -= look.x * sens
		pitch = clampf(pitch - look.y * sens * ymul, -1.25, 1.05)
	_idle_look = 0.0 if absf(look.x) + absf(look.y) > 0.5 else _idle_look + rdt

	# ---- pivot ----
	var on_broom: bool = P.on_broom
	var gliding: bool = P.gliding
	var swim: bool = P.state == "swim"
	var pt: Vector3 = P.visual_pos + Vector3(0, 1.25 if on_broom else (0.55 if swim else 1.42), 0)
	if _snap:
		_pivot = pt
	else:
		var k := 18.0 if on_broom else 22.0
		_pivot.x = _damp(_pivot.x, pt.x, k, rdt)
		_pivot.z = _damp(_pivot.z, pt.z, k, rdt)
		var dy := pt.y - _pivot.y
		var slack := 3.0 if dy > 0.0 else FALL_SLACK
		_pivot.y = pt.y - signf(dy) * slack if absf(dy) > slack else _damp(_pivot.y, pt.y, 10.0 if on_broom or gliding else 7.0, rdt)

	# ---- auto-follow on the broom / gliding when the mouse is idle ----
	if ((on_broom and not P.broom.indoors) or gliding) and _idle_look > 0.8 and P.speed > 4.0 and _cine == null:
		yaw = yaw + angle_difference(yaw, P.yaw + PI) * (1.0 - exp(-lerpf(1.6 if on_broom else 1.1, 5.0 if on_broom else 3.2, P.broom.carried) * rdt))

	# ---- lock-on framing ----
	var cb = G.sys("combat")
	var lt = cb.get("lock_target") if cb else null
	var tpos = lt.get("pos") if lt and not lt.get("dead") else null
	if _face_left > 0.0:
		if look.length_squared() > 0.25 or P.speed > 0.55 or P.on_broom or G.mode != "play" or cinematic_active \
				or tpos != null or (inp and (inp.pressed("cast") or inp.pressed("attack") or inp.pressed("dodge"))):
			_face_left = 0.0
		else:
			var toward: Vector3 = _face_at - P.pos
			var weight := smoothstep(0.0, 0.21, 0.68 - _face_left) * smoothstep(0.0, 0.18, _face_left)
			var blend := 1.0 - exp(-10.0 * rdt * weight)
			var steer := angle_difference(yaw, atan2(toward.x, toward.z) + PI + 0.16)
			yaw += clampf(steer * blend, -4.2 * rdt, 4.2 * rdt)
			pitch = lerpf(pitch, -0.14, blend)
			_face_left -= rdt
	if inp and inp.hand.live and not inp.hand.training and G.mode == "play":
		var turn: float = inp.hand.take_turn()
		if tpos == null and _cine == null and inp.hand.stage in ["ready", "draw", "repeat"]:
			yaw -= turn
			_idle_look = 0.0
			P.face_aim_t = maxf(P.face_aim_t, 0.14)
	_lock_w = _damp(_lock_w, 1.0 if tpos != null else 0.0, 5.0, rdt)
	if tpos == null:
		_lock_lv = Vector3.ZERO
	var lock_up := 0.0     # how far above her the target is (m, >= 0)
	if tpos is Vector3 and _cine == null:
		var d: Vector3 = tpos - P.pos
		d.y = 0.0
		if d.length_squared() > 0.25:
			var want := atan2(d.x, d.z) + PI
			var hd := Vector2(d.x, d.z).length()
			# close in (under 3 m) the bearing swings fast as it circles her: a dead zone and a slower, capped turn
			var off := angle_difference(yaw, want + 0.18)
			var near_k := clampf((hd - 1.2) / 1.8, 0.0, 1.0)
			var dead := 0.3 * (1.0 - near_k)
			if absf(off) > dead:
				off -= signf(off) * dead
				var turn := off * (1.0 - exp(-lerpf(2.0, 6.0, near_k) * rdt))
				yaw += clampf(turn, -3.2 * rdt, 3.2 * rdt)
			var dyy: float = tpos.y + float(lt.get("height") if lt.get("height") else 1.4) * 0.6 - _pivot.y
			lock_up = maxf(0.0, dyy)
			# a target overhead (a broom rider climbing out of its swoop) is framed with the look (below), never by
			# dropping the lens into the grass: the camera cranes up and back with the height, so she sits low in the
			# frame, the rider high in it, and the ground under both
			var pw := atan2(dyy, hd) * 0.6 - 0.2
			if dyy > 1.0:
				pw = minf(pw, lerpf(0.05, -0.32, clampf((dyy - 1.0) / 6.0, 0.0, 1.0)))
			pitch = _damp(pitch, clampf(pw, -0.7, 0.4), 4.0, rdt)

	# ---- distance ----
	var aiming: bool = not on_broom and (P.aiming or (P.face_aim_t > 0.21 and P.face_yaw == null)
		or (inp != null and (inp.held("cast") or inp.held("attack"))))
	shoulder = _damp(shoulder, 1.0 if aiming else 0.0, 8.0, rdt)
	var drive: float = Broom.wake_drive(P.speed) if on_broom else 0.0
	var skim: float = P.broom.skim if on_broom else 0.0
	# Lower the free chase near water so the reflected hat clears the bottom
	# of the frame. Never write pitch here: it also steers the broom's climb.
	var frame_water := 0.0
	if on_broom and _cine == null and tpos == null and not P.aiming:
		var here: Vector3 = P.visual_pos
		var above: float = here.y - P.water_surface_at(here.x, here.z)
		if above < 4.5 and P.world_is_water(here.x, here.z):
			frame_water = (1.0 - smoothstep(1.55, 4.5, above)) * (1.0 - smoothstep(0.13, 0.44, absf(pitch + 0.18)))
	_water_frame = frame_water if _snap else _damp(_water_frame, frame_water, 5.0, rdt)
	var want := 5.2
	if on_broom:
		want = 4.55 + 2.8 * drive - 0.55 * skim + 0.95 * _water_frame
	elif gliding:
		want = 6.6
	if on_broom or gliding:
		want += 1.3 * air + 3.4 * air_open
	elif swim or P.state == "air":
		want = 5.6
	# Pinch only changes the free camera's desired arm. Keep obstacle sweeps,
	# lock framing and the normal aiming distance in charge.
	var distance := 1.0
	if inp and inp.trackpad.enabled and _cine == null and tpos == null:
		distance = inp.trackpad.zoom
	_gesture_distance = _damp(_gesture_distance, distance, 13.0, fdt)
	want *= lerpf(_gesture_distance, 1.0, shoulder)
	want = lerpf(want, 3.4, shoulder * 0.8)
	want += _lock_w * (1.4 + clampf(lock_up * 0.3, 0.0, 3.0))
	if pitch > 0.1:
		want *= lerpf(1.0, 0.55, clampf((pitch - 0.1) / 0.8, 0.0, 1.0))
	# A high reticle should look past her shoulder. On the old circular
	# boom the lens hit the street by 14 degrees and stayed at ankle
	# height while the spell, roof and most of her face disappeared.
	var foot_view := 1.0 if not on_broom and not gliding and not swim and tpos == null else 0.0
	_high_frame = foot_view if _snap else _damp(_high_frame, foot_view, 10.0, rdt)
	var high := _high_frame * smoothstep(0.10, 0.745, pitch)
	var high_arm := lerpf(1.43, 0.924, smoothstep(0.58, 1.04, pitch))
	want = lerpf(want, minf(want, high_arm), high)
	target_dist = want

	# Orbit about the actual surface normal, including curved towers. The
	# normal follows the hands around edges. Clamping the input accumulator
	# avoids a 180-degree discontinuity when circling the back of a wall.
	# A vault has no wall to orbit: it is over the edge in half a second.
	if P.state == "climb" and P.climb.kind != "mantle" and _cine == null and tpos == null:
		var wall := atan2(P.climb.nx, P.climb.nz)
		var arc := angle_difference(wall, yaw)
		yaw += clampf(arc, -CLIMB_ARC, CLIMB_ARC) - arc
	# ---- desired position ----
	if not on_broom or _snap or _cine != null or tpos != null:
		_chase_yaw = yaw
	else:
		_chase_yaw = _chase_yaw + angle_difference(_chase_yaw, yaw) * (1.0 - exp(-(10.0 - 5.0 * drive) * rdt))
	var pp := pitch * (1.0 - 0.22 * skim) + 0.10 * air - 0.16 * air_open   # up to where the air goes; at the top down over the land
	var dir := Vector3(sin(_chase_yaw) * cos(pp), -sin(pp), cos(_chase_yaw) * cos(pp))
	var sight := dir
	if pitch > 0.08 and _high_frame > 0.001:
		# Rotate the arm and the view independently. Constrain the boom
		# before sweeping, never lift a swept lens through a ceiling.
		var drop := lerpf(0.68, 0.587, smoothstep(0.12, 0.665, pitch)) + 0.118 * shoulder * high
		var low := maxf(-drop / maxf(0.1, want), dir.y)
		dir.y = lerpf(dir.y, low, _high_frame)
		var flat := sqrt(maxf(0.0, 1.0 - dir.y * dir.y))
		dir.x = sin(_chase_yaw) * flat
		dir.z = cos(_chase_yaw) * flat
	var sh := lerpf(0.28 + 0.42 * shoulder, 0.615 + 0.09 * shoulder, high)
	var base := Vector3(_pivot.x + cos(_chase_yaw) * sh, _pivot.y + 0.12 * shoulder - 1.05 * _water_frame, _pivot.z - sin(_chase_yaw) * sh)
	# collision: the lens sphere swept against the world's colliders and the land (her capsule excluded): from her head
	# out to the shoulder, then back to the wanted distance; in fast (never more than LENS_LAG behind), out slowly
	if _ex.is_empty() or _ex[0] != P.body.get_rid():
		_ex = [P.body.get_rid()]
	var sv := base - _pivot
	var svl := sv.length()
	if svl > 1e-4:
		var s := _sweep(_pivot, sv / svl, svl)
		if s >= 0.0 and s < svl:
			base = _pivot + sv * (s / svl)
	var free := _sweep(base, dir, want)
	if free < 0.0:
		free = _ray(base, dir, want + 0.4, _ex) - 0.35
	free = clampf(free, 0.0, want)
	var on_foot: bool = foot_view > 0 and P.grounded and _cine == null and _release_t <= 0.0 \
			and not aiming and shoulder < 0.15 and pitch < 0.25 and pitch > -0.64
	if on_foot and (free < 1.47 or _corner != 0.0 or _corner_want != 0.0):
		base = _corner_arm(P.pos + Vector3.UP * 1.16, base, dir, free, want, rdt)
		if _corner != 0.0:
			free = _safe_follow(base, base + dir * minf(PEEK_DEPTH, want)).distance_to(base)
	else:
		_corner = 0.0
		_corner_want = 0.0
		_corner_check = 0.0
	if _snap:
		dist = free
	elif free < dist:
		dist = minf(_damp(dist, free, 30.0, rdt), free + LENS_LAG)
	else:
		var gain := 4.0 if on_broom else 2.6
		if on_foot and dist < 2.24:
			gain = lerpf(9.4, gain, smoothstep(1.12, 2.24, dist))
		dist = _damp(dist, free, gain, rdt)
	var pos := base + dir * dist
	# never inside the ground or under the water
	var gy: float = _floor_at(P, pos.x, pos.z, pos.y + 0.3)
	var floor_y := gy
	if P.world_is_water(pos.x, pos.z):
		floor_y = maxf(gy, P.water_surface_at(pos.x, pos.z))
	pos.y = maxf(pos.y, floor_y + 0.35 + 0.9 * _lock_w * clampf(lock_up / 3.0, 0.0, 1.0))
	_look = base - dir * 6.0 + (dir - sight) * (dist + 6.0) + Vector3(0, 0.15, 0)
	if on_broom and _cine == null and tpos == null:
		var lead := 0.105 * drive
		_look += Vector3(P.vel.x * lead, -0.45 * skim - 0.39 * _water_frame, P.vel.z * lead)
	if tpos is Vector3:
		# both in the frame: look along the bisector of her and the target (as seen from the lens), and when they are
		# further apart than the frame holds, as far toward the target as keeps her whole figure in; the look never
		# climbs past LOCK_TILT above level, so the frame always holds ground (never a sky over a strip of grass)
		var tl: Vector3 = tpos + Vector3(0, float(lt.get("height") if lt.get("height") else 1.4) * 0.5, 0)
		var a := (_pivot - Vector3(0, 0.6, 0) - pos).normalized()
		var b := (tl - pos).normalized()
		var ang := a.angle_to(b)
		var half := deg_to_rad(_fov) * 0.3
		var w := 0.5 if ang < half * 2.0 else half / maxf(ang, 1e-3)
		var lv := a.slerp(b, clampf(w, 0.0, 1.0)) if ang > 1e-3 else b
		if lv.y > sin(LOCK_TILT):
			var hz := Vector2(lv.x, lv.z)
			hz = hz.normalized() if hz.length_squared() > 1e-6 else Vector2(-sin(yaw), -cos(yaw))
			lv = Vector3(hz.x * cos(LOCK_TILT), sin(LOCK_TILT), hz.y * cos(LOCK_TILT))
		# a new target (or one flung away by a blow) swings the look over, never cuts to it
		_lock_lv = lv if _lock_lv == Vector3.ZERO or _snap else _lock_lv.slerp(lv, 1.0 - exp(-7.0 * rdt)).normalized()
		var lk := pos + _lock_lv * 6.0
		var kk := 0.25 + 0.6 * clampf(lock_up / 2.5, 0.0, 1.0)
		_look = _look.lerp(lk, kk * _lock_w)

	# ---- FOV: wider with the broom's drive, the boost kick decays ----
	var fov_base := 60.0 + 13.0 * drive + (2.0 if not on_broom and P.sprinting else 0.0) + 7.0 * air_open
	_fov_kick = _damp(_fov_kick, 0.0, 4.0, rdt)
	_fov = _damp(_fov, fov_base + _fov_kick, 6.0, rdt)
	if _lock_w > 0.01 and lock_up > 2.0:
		_fov = maxf(_fov, 60.0 + 8.0 * _lock_w * clampf((lock_up - 2.0) / 4.0, 0.0, 1.0))

	# ---- cinematic blend ----
	var view_fov := _fov
	if _cine != null:
		var c: Dictionary = _cine
		var cdt := fdt if _angle_hold >= 0.0 else rdt    # an angle() shot flies in on the frame clock (slow beats)
		c.t = minf(1.0, c.t + (cdt / c.dur if c.dur > 0.0 else 1.0))
		var e := _ease(c.ease, c.t)
		if c.has("dialogue_fov"):
			view_fov = float(c.dialogue_fov) + 1.2 * (1.0 - e)
		c.cur_pos = (c.from_pos as Vector3).lerp(c.to_pos, e)
		c.cur_look = (c.from_look as Vector3).lerp(c.to_look, e)
		if c.has("with"):
			_go_along(c, rdt)
			c.cur_pos += c.drift
			c.cur_look += c.drift
		pos = c.cur_pos
		_look = c.cur_look
		if c.t >= 1.0 and not c.done:
			c.done = true
			arrived.emit()
		if _angle_hold >= 0.0 and c.done:
			_angle_hold -= fdt
			if _angle_hold < 0.0:
				release()
	elif _release_t > 0.0:
		_release_t = maxf(0.0, _release_t - rdt)
		var e := _ease("inOut", 1.0 - _release_t / 0.7)
		pos = _rel_pos.lerp(pos, e)
		_look = _rel_look.lerp(_look, e)

	# Aim rays subtract lens_offset. Keep their unshaken origin outside walls too.
	var impulse := shake + _kick
	var displaced := pos + impulse
	if _cine == null:
		var origin: Vector3 = P.pos + Vector3.UP * (0.55 if swim else 1.16)
		var orbit := pos
		pos = _safe_follow(origin, pos)
		# A low parapet can catch the final, lower sweep even though
		# the shoulder cleared it. Check the entire route via the eyes
		# before accepting that view. No shortening past solid masonry.
		if P.grounded and pitch < 0.07 and pos.distance_squared_to(origin) < 3.24 \
				and orbit.distance_squared_to(origin) > 5.29:
			var eyes := origin + Vector3.UP * 0.29
			if _safe_follow(origin, eyes).distance_squared_to(eyes) < 0.00001 \
					and _safe_follow(eyes, orbit).distance_squared_to(orbit) < 0.00001:
				origin = eyes
				pos = orbit
		if _corner != 0.0 and pos.distance_squared_to(orbit) > 0.001 \
				and _clear_corner(P.pos + Vector3.UP * 1.16, orbit, Vector3(cos(yaw), 0, -sin(yaw))) \
				and _safe_follow(base, orbit).distance_squared_to(orbit) < 0.00001:
			origin = base
			pos = orbit
		if on_broom and tpos == null and _release_t <= 0.0:
			pos = _under_eave(origin, orbit, pos, rdt)
		else:
			_under_lip = 0.0
		displaced = pos if impulse.is_zero_approx() else _safe_follow(origin, pos + impulse)
	cam.global_position = pos
	if pos.distance_squared_to(_look) > 1e-6:
		cam.look_at(_look, Vector3.UP)
	var free_flight: bool = on_broom and _cine == null and tpos == null and _release_t <= 0.0
	_chase_roll = _damp(_chase_roll, clampf(-P.broom.bank * 0.19, -0.12, 0.12) if free_flight else 0.0, 6.0, rdt)
	if free_flight:
		cam.rotate_object_local(Vector3(0, 0, 1), _chase_roll)
	lens_offset = displaced - pos
	cam.global_position = displaced
	cam.fov = view_fov + _punch
	if _near_on == 1:
		# View space after lens displacement, so the opening follows shoulder
		# aim and the bank of the horizon without polling any tree instances.
		var chest := cam.to_local(P.visual_pos + Vector3.UP * (0.53 if swim else 1.0))
		var width := 1.04 if on_broom or gliding else 0.62
		RenderingServer.global_shader_parameter_set("mv_follow_focus", Vector4(chest.x, chest.y, chest.z, width))
	elif _near_on == 3:
		# A negative radius marks the conversational framing, never an
		# actor to fade. It ends on the cut, including an interrupted line.
		var at := cam.to_local(_look)
		var width := clampf(-at.z * 0.66, 0.78, 3.2) if _cine.wide else 0.64
		RenderingServer.global_shader_parameter_set("mv_follow_focus", Vector4(at.x, at.y, at.z, -width))
	forward = -cam.global_transform.basis.z
	_snap = false


func _free_fly(rdt: float, look: Vector2, sens: float) -> void:
	yaw -= look.x * sens
	pitch = clampf(pitch - look.y * sens, -1.5, 1.5)
	if _snap:
		var P = G.sys("player")
		var at: Vector3 = P.pos if P is PlayerSystem else Vector3.ZERO
		cam.global_position = at + Vector3(sin(yaw), 0.4, cos(yaw)) * 6.0 + Vector3(0, 1.6, 0)
		if G.params.has("cam"):
			var a: PackedStringArray = str(G.params.cam).split(",")
			if a.size() == 3:
				cam.global_position = Vector3(float(a[0]), float(a[1]), float(a[2]))
		_snap = false
	var b := Basis.from_euler(Vector3(-pitch, yaw + PI, 0))
	cam.global_transform.basis = b
	var m := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): m.z -= 1
	if Input.is_physical_key_pressed(KEY_S): m.z += 1
	if Input.is_physical_key_pressed(KEY_A): m.x -= 1
	if Input.is_physical_key_pressed(KEY_D): m.x += 1
	if Input.is_physical_key_pressed(KEY_SPACE): m.y += 1
	if Input.is_physical_key_pressed(KEY_C): m.y -= 1
	var sp := _fly_speed * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	cam.global_position += (b * m) * sp * rdt
	forward = -cam.global_transform.basis.z
