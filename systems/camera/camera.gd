extends Node
## G.sys("camera") — the third-person orbit camera (web src/player/camera.js): collision with the world, distance by
## state, the shoulder offset while aiming, the broom chase (wider and faster, swings out with the bank, roll), lock-on
## framing, cinematics, FOV kicks. `-- --fly` gives a free camera for captures (WASD + mouse, Space / C up / down,
## Shift fast) and leaves the heroine where she is.
##
##   cam.yaw / cam.pitch / cam.dist      (yaw: pivot -> camera is (sin yaw·cos p, -sin p, cos yaw·cos p))
##   cam.fov_kick(k)  cam.snap()  cam.set_behind(player_yaw)
##   await cam.cinematic(pos, look, dur, ease)   cam.release()
##   cam.forward      unit view direction (read-only mirror)
## Lock-on: reads G.sys("combat").lock_target ({pos: Vector3, height, dead}) when a combat system offers one.

const SENS := 0.0024
## The lens: a sphere round the camera, wider than the near plane's corners (0.08 m near, half-diagonal ~0.1 m at the
## broom's widest FOV), swept from her head to the wanted distance, so the near plane never cuts a wall or a roof.
const LENS_R := 0.24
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

var cam: Camera3D
var yaw := 0.0
var pitch := -0.18
var dist := 5.2
var target_dist := 5.2
var shoulder := 0.0
var forward := Vector3(0, 0, -1)
var free_fly := false
var shake := Vector3.ZERO      # added each frame (an fx system may set it)
var track = null               # captures: Vector3 offset from her (a fixed side view that follows her), or null
var rig = null                 # trailer takes (tools/trailer/rig.gd): Callable(cam, rdt) -> bool, true = it posed the camera

var _pivot := Vector3.ZERO
var _look := Vector3.ZERO
var _snap := true
var _fov_kick := 0.0
var _fov := 60.0
var _idle_look := 0.0
var _chase_yaw := 0.0
var _chase_roll := 0.0
var _lock_w := 0.0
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
		_settings({"sens": inp.setting("sens", 1.0), "invertY": inp.setting("invertY", false)})
	G.on("settings:changed", _settings)
	if G.params.has("cam-yaw"):
		yaw = float(G.params["cam-yaw"])
	if G.params.has("cam-pitch"):
		pitch = float(G.params["cam-pitch"])


func _settings(all) -> void:
	if all is Dictionary:
		_sens = float(all.get("sens", _sens))
		_invert_y = bool(all.get("invertY", _invert_y))


func fov_kick(k: float = 1.0) -> void:
	_fov_kick = maxf(_fov_kick, k * 10.0)


func snap() -> void:
	_snap = true


func set_behind(player_yaw: float) -> void:
	yaw = player_yaw + PI
	pitch = -0.18


var cinematic_active: bool:
	get: return _cine != null or _release_t > 0.0


## Fly to a fixed shot and hold it until release(). Returns when the camera arrives.
func cinematic(pos: Vector3, look: Vector3, dur: float = 1.2, ease_kind: String = "inOut") -> void:
	var from_pos := cam.global_position
	var from_look := _look
	if _cine != null:
		from_pos = _cine.cur_pos
		from_look = _cine.cur_look
	_cine = {"from_pos": from_pos, "from_look": from_look, "to_pos": pos, "to_look": look, "t": 0.0 if dur > 0.0 else 1.0,
		"dur": maxf(0.0, dur), "ease": ease_kind, "cur_pos": from_pos, "cur_look": from_look, "done": false}
	_release_t = 0.0
	await arrived


func release() -> void:
	if _cine == null:
		return
	_rel_pos = _cine.cur_pos
	_rel_look = _cine.cur_look
	_cine = null
	_release_t = 0.7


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
## cinematic and track shots; 0 off for the free camera.
func _near(mode: int) -> void:
	if mode == _near_on:
		return
	_near_on = mode
	var v := Vector4(0.0, NEAR_FLORA, NEAR_SOLID, NEAR_CAST)
	if mode == 1:
		v.x = 1.0
	elif mode == 2:
		v = Vector4(1.0, LENS_FLORA, LENS_SOLID, LENS_CAST)
	RenderingServer.global_shader_parameter_set("mv_near", v)


func _process(rdt: float) -> void:
	if cam == null:
		return
	if rig is Callable and rig.is_valid() and rig.call(cam, rdt):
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
		_pivot.y = pt.y - signf(dy) * 3.0 if absf(dy) > 3.0 else _damp(_pivot.y, pt.y, 10.0 if on_broom or gliding else 7.0, rdt)

	# ---- auto-follow on the broom / gliding when the mouse is idle ----
	if (on_broom or gliding) and _idle_look > 0.8 and P.speed > 4.0 and _cine == null:
		yaw = yaw + angle_difference(yaw, P.yaw + PI) * (1.0 - exp(-(1.6 if on_broom else 1.1) * rdt))

	# ---- lock-on framing ----
	var cb = G.sys("combat")
	var lt = cb.get("lock_target") if cb else null
	var tpos = lt.get("pos") if lt and not lt.get("dead") else null
	_lock_w = _damp(_lock_w, 1.0 if tpos != null else 0.0, 5.0, rdt)
	if tpos is Vector3 and _cine == null:
		var d: Vector3 = tpos - P.pos
		d.y = 0.0
		if d.length_squared() > 0.25:
			var want := atan2(d.x, d.z) + PI
			yaw = yaw + angle_difference(yaw, want + 0.18) * (1.0 - exp(-6.0 * rdt))
			var hd := Vector2(d.x, d.z).length()
			var dyy: float = tpos.y + float(lt.get("height") if lt.get("height") else 1.4) * 0.6 - _pivot.y
			pitch = _damp(pitch, clampf(atan2(dyy, hd) * 0.6 - 0.2, -0.7, 0.4), 4.0, rdt)

	# ---- distance ----
	var aiming: bool = not on_broom and (P.aiming or (inp != null and (inp.held("cast") or inp.held("attack"))))
	shoulder = _damp(shoulder, 1.0 if aiming else 0.0, 8.0, rdt)
	var drive: float = Broom.wake_drive(P.speed) if on_broom else 0.0
	var skim: float = P.broom.skim if on_broom else 0.0
	var want := 5.2
	if on_broom:
		want = 4.55 + 2.8 * drive - 0.55 * skim
	elif gliding:
		want = 6.6
	elif swim or P.state == "air":
		want = 5.6
	want = lerpf(want, 3.4, shoulder * 0.8)
	want += _lock_w * 1.4
	if pitch > 0.1:
		want *= lerpf(1.0, 0.55, clampf((pitch - 0.1) / 0.8, 0.0, 1.0))
	target_dist = want

	# ---- desired position ----
	if not on_broom or _snap or _cine != null or tpos != null:
		_chase_yaw = yaw
	else:
		_chase_yaw = _chase_yaw + angle_difference(_chase_yaw, yaw) * (1.0 - exp(-(10.0 - 5.0 * drive) * rdt))
	var pp := pitch * (1.0 - 0.22 * skim)
	var dir := Vector3(sin(_chase_yaw) * cos(pp), -sin(pp), cos(_chase_yaw) * cos(pp))
	var sh := 0.28 + 0.42 * shoulder
	var base := Vector3(_pivot.x + cos(_chase_yaw) * sh, _pivot.y + 0.12 * shoulder, _pivot.z - sin(_chase_yaw) * sh)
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
	free = maxf(0.9, minf(free, want))
	if _snap:
		dist = free
	elif free < dist:
		dist = minf(_damp(dist, free, 30.0, rdt), free + LENS_LAG)
	else:
		dist = _damp(dist, free, 4.0 if on_broom else 2.6, rdt)
	var pos := base + dir * dist
	# never inside the ground (or under the water surface when swimming / flying over water)
	var gy: float = _floor_at(P, pos.x, pos.z, pos.y + 0.3)
	var floor_y := gy
	if swim or (on_broom and P.world_is_water(pos.x, pos.z)):
		floor_y = maxf(gy, P.sea_level())
	pos.y = maxf(pos.y, floor_y + 0.35)
	_look = base - dir * 6.0 + Vector3(0, 0.15, 0)
	if on_broom and _cine == null and tpos == null:
		var lead := 0.105 * drive
		_look += Vector3(P.vel.x * lead, -0.45 * skim, P.vel.z * lead)
	if tpos is Vector3:
		_look = _look.lerp(tpos + Vector3(0, 1, 0), 0.25 * _lock_w)

	# ---- FOV: wider with the broom's drive, the boost kick decays ----
	var fov_base := 60.0 + 13.0 * drive + (2.0 if not on_broom and P.sprinting else 0.0)
	_fov_kick = _damp(_fov_kick, 0.0, 4.0, rdt)
	_fov = _damp(_fov, fov_base + _fov_kick, 6.0, rdt)

	# ---- cinematic blend ----
	if _cine != null:
		var c: Dictionary = _cine
		c.t = minf(1.0, c.t + (rdt / c.dur if c.dur > 0.0 else 1.0))
		var e := _ease(c.ease, c.t)
		c.cur_pos = (c.from_pos as Vector3).lerp(c.to_pos, e)
		c.cur_look = (c.from_look as Vector3).lerp(c.to_look, e)
		pos = c.cur_pos
		_look = c.cur_look
		if c.t >= 1.0 and not c.done:
			c.done = true
			arrived.emit()
	elif _release_t > 0.0:
		_release_t = maxf(0.0, _release_t - rdt)
		var e := _ease("inOut", 1.0 - _release_t / 0.7)
		pos = _rel_pos.lerp(pos, e)
		_look = _rel_look.lerp(_look, e)

	cam.global_position = pos
	if pos.distance_squared_to(_look) > 1e-6:
		cam.look_at(_look, Vector3.UP)
	var free_flight: bool = on_broom and _cine == null and tpos == null and _release_t <= 0.0
	_chase_roll = _damp(_chase_roll, clampf(-P.broom.bank * 0.19, -0.12, 0.12) if free_flight else 0.0, 6.0, rdt)
	if free_flight:
		cam.rotate_object_local(Vector3(0, 0, 1), _chase_roll)
	cam.global_position += shake
	cam.fov = _fov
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
