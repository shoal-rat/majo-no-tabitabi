class_name Broom
extends RefCounted
## 唤帚 — the star broom's flight model (web src/player/broom.js + broom-motion.js): banking turns, climb / dive,
## boost on mana, the dive speed-up, a graceful descent when the mana runs out, ceilings and the height limit,
## auto-dismount on ground / water at low speed. The player owns the state machine and calls fly() each tick.
##
## Wake hook (for the look session's water and flora): while flying within 6 m of a surface, the player emits
## "broom:wake" every physics tick with ONE reused dictionary { pos: Vector3, speed, height, surface: "water"|"ground",
## skim (0..1), drive (0..1), boosting } — copy what you keep. Bursts: "player:boost" { on } when a boost begins / ends,
## "player:mount", "player:dismount" { reason }.

const CRUISE := 15.0
const BOOST := 26.0
const CLIMB := 9.0
const BOOST_MANA := 12.0
const MAX_Y := 1250.0  # 162 m clear of the highest crown
const SEAT := Vector3(0.022, 0.380, 0.020)   # the shaft axis below her two seated contact points (broom-contact.js), less the 12 mm of skirt she sits on
const CLEAR := 0.42                         # lowest origin height above ground / water while riding
const RADIUS := 0.5
const HEIGHT := 1.4

var active := false
var heading := 0.0
var course := 0.0
var speed := 0.0
var strafe := 0.0
var vy := 0.0
var bank := 0.0
var pitch := 0.0
var yaw_rate := 0.0
var gust := 0.0
var rise_rate := 0.0
var acceleration := 0.0
var skim := 0.0
var boosting := false
var thrift := 1.0               # share of the boost's mana that is due (knot "skimmer")
var indoors := false
var _low_tip := false
var exhausted := false
var appear := 0.0
var vanishing := false
var glow := 0.0
# The controls, lift and arrival clocks run on physics time, independently
# of the render rate and of the mount and dismount clips.
const SETTLE := 0.24
const APPROACH := 2.8
var launch := false
var flight_t := 0.0
var _turn_until := 0.0
var look := 0.0
var braking := false
var settle := 0.0
var _explicit := false
var _descent := 0.0
# A short, swept move away from a wall can clear the lip of an eave.
# Never give the broom a horizontal shove under an uninterrupted ceiling.
var _out := Vector3.ZERO
var _lip := 0.0
var _probe := 0.0
var dive_t := 0.0
var hover_t := 0.0
var _was_boost := false
var _told_empty := false
var P   # the player system
var air := Vector3.ZERO    # what the wind does with her: x, z aside, y lift (systems/winds)
var carried := 0.0         # 0…1: a warm column takes her round
var _round := 0.0          # rad/s it would give her
var _pace := 0.0           # m/s: so fast does she go round
var _above := 0.0          # m over the ground or the water, last tick
var reins := Callable()   # what moves her instead of the flight below, until she gets off: (dt, inp) -> what fly() returns (systems/regions/sand_sail.gd)

var wake := {"pos": Vector3.ZERO, "speed": 0.0, "height": 0.0, "surface": "ground", "skim": 0.0, "drive": 0.0, "boosting": false}


func _init(player) -> void:
	P = player


static func damp(a: float, b: float, l: float, dt: float) -> float:
	return lerpf(a, b, 1.0 - exp(-l * dt))


static func damp_angle(a: float, b: float, l: float, dt: float) -> float:
	return a + angle_difference(a, b) * (1.0 - exp(-l * dt))


## Flight drive 0..1 from speed (web world/broom-wake.js wakeDrive): how hard the broom is pushing the air.
static func wake_drive(sp: float) -> float:
	return 0.38 * smoothstep(2.0, 15.0, sp) + 0.62 * smoothstep(15.0, 26.0, sp)


## A marked street bend offers a short brake on stick release. Forward thrust,
## banking and the rider's heading stay under player control.
func offer_tight_turn() -> void:
	_turn_until = flight_t + 1.25


func clear_approach() -> void:
	braking = false
	_explicit = false
	_descent = 0.0
	settle = 0.0


## A deliberate low dismount uses the same approach as holding descend.
## The usual high-altitude jump off, dives and forced exits stay immediate.
func request_landing() -> bool:
	if not active or flight_t < 0.38:
		return false
	var at: Vector3 = P.pos
	var hit: Dictionary = P.ray(at + Vector3.UP * 0.12, at - Vector3.UP * APPROACH)
	if hit.is_empty() or hit.normal.y < cos(P.body.floor_max_angle):
		return false
	if P.world_is_water(at.x, at.z) and hit.position.y < P.water_surface_at(at.x, at.z):
		return false
	_explicit = true
	braking = true
	return true


func mount(on_land := false, returning := false) -> bool:
	if active:
		return false
	active = true
	_lip = 0.0
	_probe = 0.0
	clear_approach()
	look = 0.0
	launch = on_land
	flight_t = 0.0
	_turn_until = 0.0
	dive_t = 0.0
	vanishing = false
	appear = 0.0
	course = P.yaw
	heading = P.yaw
	gust = 0.0; rise_rate = 0.0; acceleration = 0.0; skim = 0.0; yaw_rate = 0.0
	_was_boost = false
	speed = Vector2(P.vel.x, P.vel.z).length() * 0.8
	vy = 0.0 if launch else maxf(P.vel.y, 0.0) + 1.5
	strafe = 0.0; bank = 0.0; pitch = 0.0
	carried = 0.0; _round = 0.0; air = Vector3.ZERO
	glow = 0.0
	if returning:
		flight_t = 0.7
		appear = 1.0
		vy = 0.0
	else:
		P.fx("broom_call", P.pos + Vector3(0, 0.32, 0), {"color": Color("ffd27a"), "scale": 0.9})
		P.sfx("broom_summon")
		var cam = G.sys("camera")
		if cam:
			cam.fov_kick(0.3)
	G.emit("player:mount", {})
	return true


func dismount(reason: String = "manual") -> bool:
	if not active:
		return false
	active = false
	reins = Callable()
	indoors = false
	_low_tip = false
	clear_approach()
	launch = false
	vanishing = true
	P.fx("broom_call", P.pos + Vector3(0, 0.36, 0), {"color": Color("ffe2a8"), "scale": 0.55})
	P.sfx("broom_dismiss")
	# A grounded exit hands horizontal momentum straight to the next stride.
	if reason == "ground":
		P.vel.y = 0.0
	else:
		P.vel = Vector3(P.vel.x * 0.55, maxf(vy, 2.5) if reason == "manual" else 0.0, P.vel.z * 0.55)
	speed = 0.0
	if boosting:
		G.emit("player:boost", {"on": false})
	boosting = false
	G.emit("player:dismount", {"reason": reason})
	return true


## The web's advanceBroomMotion: the nose follows the steering, momentum follows the nose more slowly at speed; bank
## before the flight path comes around.
func _advance(inp: Dictionary, cam_yaw: float, cruise: float, boost_v: float, dt: float) -> void:
	gust = damp(gust, 1.0 if boosting else 0.0, 4.2 if boosting else 2.4, dt)
	var prev := speed
	var my: float = inp.my
	if braking:
		# Ease toward a running step with forward held, or a full stop.
		speed = move_toward(speed, 3.35 * my, (43.0 if absf(speed) > 8.0 else 27.0) * dt)
	elif my > 0.0:
		var target := lerpf(cruise, _pace, carried) + (boost_v - cruise) * gust
		# a dive feeds kinetic energy into the glide (actual altitude change, so descend against a lake gains nothing);
		# height the wind gives does not brake her, and falling through rising air is not faster
		var exchange := -7.5 * (rise_rate - clampf(air.y, 0.0, maxf(rise_rate, 0.0))) / maxf(8.0, absf(speed))
		var drag := 0.84 + 0.9 * carried if speed > target else 1.25 + 0.92 * gust
		speed = clampf(damp(speed, target, drag, dt) + exchange * dt, -3.5, boost_v * 1.18)
	else:
		var target := -3.5 if my < 0.0 else _pace * carried
		var decel := 20.0 if my < 0.0 or flight_t < _turn_until else 5.5
		speed += clampf(target - speed, -decel * dt, decel * dt)
	acceleration = damp(acceleration, (speed - prev) / maxf(dt, 0.001), 5.0, dt)
	var moving := smoothstep(2.0, cruise, absf(speed))
	var fast := smoothstep(cruise, boost_v, absf(speed))
	var steering := clampf(angle_difference(heading, cam_yaw) * 3.8, -2.25, 2.25)
	var mx: float = inp.mx
	var want_bank := moving * clampf(-steering * (0.44 + 0.23 * fast) + 0.32 * mx, -0.93, 0.93)
	# in rising air a lean to one side becomes a circle inside the column; the lens comes round with her
	carried = damp(carried, smoothstep(0.25, 0.6, absf(mx)) if _round > 0.0 and my >= 0.0 else 0.0, 4.0, dt)
	if carried > 0.001:
		moving = lerpf(moving, 1.0, carried)          # slow as the circle is, she leans all the way into it
		want_bank = lerpf(want_bank, signf(mx) * atan(_round * maxf(cruise * 0.78, absf(speed)) / 21.0), carried)
		steering *= 1.0 - carried
	look = damp(look, -want_bank, 22.0, dt)
	bank = damp(bank, want_bank, 5.6, dt)
	var turn_rate := -tan(bank) * 21.0 / maxf(cruise * 0.78, absf(speed))
	# at low speed the broom can pivot; at speed its curvature comes from the bank
	var y := (1.0 - moving) * steering + moving * turn_rate
	yaw_rate = damp(yaw_rate, y if absf(speed) > 1.5 or my != 0.0 else 0.0, 8.0, dt)
	heading += yaw_rate * dt
	course = damp_angle(course, heading, 10.0 - 6.5 * fast, dt)
	if braking:
		strafe = move_toward(strafe, mx * 2.25, 23.0 * dt)
	else:
		strafe = damp(strafe, mx * (6.5 - 4.2 * fast) * (1.0 - 0.7 * carried), 5.0, dt)


## Under a roof she pivots over the saddle before accelerating. Countersteer
## brakes the old line while the rider looks into the new one. No banked
## outdoor turn radius, wind-up or mana cost in a furnished room.
func _turn_in_place(inp: Dictionary, cam_yaw: float, dt: float) -> void:
	var my: float = inp.my
	var mx: float = inp.mx
	var delta := angle_difference(heading, cam_yaw)
	var moving := absf(my) + absf(mx) > 0.01
	var desired := clampf(delta * 12.0, -6.9, 6.9) if moving else 0.0
	yaw_rate = damp(yaw_rate, desired, 19.0, dt)
	heading += yaw_rate * dt
	course = damp_angle(course, heading, 23.0, dt)
	look = damp(look, desired * 0.068, 14.0, dt)
	bank = damp(bank, -look * 0.31 + 0.13 * mx, 8.0, dt)
	gust = damp(gust, 0.0, 9.0, dt)
	var along := 6.8 if my > 0.0 and not braking else 3.2
	var facing := smoothstep(-0.15, 0.90, cos(angle_difference(course, cam_yaw)))
	var prev := speed
	speed = move_toward(speed, my * along * facing, dt * (32.0 if absf(speed) > 6.8 or not moving else 18.0))
	strafe = move_toward(strafe, mx * 3.4 * facing, dt * 17.0)
	acceleration = damp(acceleration, (speed - prev) / maxf(dt, 0.001), 5.0, dt)


## Keep only tangential horizontal momentum at a wall. Project in world space before returning
## to course and strafe, so a grazing collision slides instead of stopping both axes.
static func slide_velocity(v: Vector3, n: Vector3) -> Vector3:
	var wall := Vector3(n.x, 0.0, n.z)
	if absf(n.y) > 0.5 or wall.length_squared() < 0.0001:
		return v
	wall = wall.normalized()
	return v - wall * minf(0.0, v.dot(wall))


## A steep rock face can still be the first hit of the downward ray. Only land on a
## walkable normal or a water surface, with both forward and sideways motion settled.
static func can_land(height: float, along: float, across: float, surface_y: float, floor_limit: float) -> bool:
	return height >= -0.10 and height < 0.12 and along * along + across * across < 25.0 and surface_y >= floor_limit


## Only after a real ceiling contact, look for a wall and a short path
## around the lip. Require both the exit and the headroom outside to be
## open. Movement itself still sweeps the rider and the long shaft.
func _find_edge() -> void:
	var chest: Vector3 = P.pos + Vector3.UP * 0.92
	for angle in [0.0, 1.18, -1.18, PI]:
		var aim := heading + float(angle)
		var hit: Dictionary = P.ray(chest, chest + Vector3(sin(aim), 0, cos(aim)) * 1.62)
		if hit.is_empty() or absf(hit.normal.y) > 0.28:
			continue
		var outward := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		var outside := chest + 1.35 * outward
		if not P.ray(chest, outside, true).is_empty():
			continue
		if not P.ray(outside, outside + Vector3.UP * 3.1, true).is_empty():
			continue
		# A deeper cornice may clear her head but still catch the nose
		# or bristles about a metre below. Leave space for both.
		var near := chest + 0.50 * outward
		var deep: bool = not P.ray(near, near + Vector3.UP * 1.70, true).is_empty()
		if deep and not P.ray(outside, outside + 0.94 * outward, true).is_empty():
			continue
		_out = outward
		_lip = 0.58 if deep else 0.34
		return


func _clear_lip(dt: float, velocity: Vector3) -> Vector3:
	_lip = maxf(0.0, _lip - dt)
	var along := velocity.dot(_out)
	var away := 4.35 * smoothstep(0.0, 0.095, _lip)
	return velocity + _out * maxf(0.0, away - along)


## One flight tick. inp = { mx, my, up, down, boost }. Returns "fly", "landed" or "dive".
func fly(dt: float, inp: Dictionary) -> String:
	if reins.is_valid():
		return reins.call(dt, inp)
	var k: float = 1.0 + 0.08 * P.upgrade("broom")
	var cruise: float = CRUISE * k
	var boost_v: float = BOOST * k
	# exhausted once the mana runs dry, until it has recovered a little (graceful descent meanwhile)
	if P.mana <= 0.5:
		exhausted = true
	elif P.mana > 15.0:
		exhausted = false
	flight_t += dt
	var door: Vector3 = P._world.room_exit(P.pos) if P._world and P._world.has_method("room_exit") else Vector3.INF
	indoors = door.is_finite()
	if not indoors:
		_low_tip = false
	elif (inp.up or inp.boost) and not _low_tip and flight_t > 0.36:
		_low_tip = true
		P.toast("player.lowRoof")
	# Descend while driving the broom into a low pass. Only release the
	# boost to brake, or explicitly ask to land. A deep dive stays a dive.
	var pass_low: bool = not indoors and inp.boost and inp.my > 0.0 and not exhausted and not _explicit
	if inp.up or pass_low:
		clear_approach()
	# Once the feet are committed a brief key release is fine. Up always aborts.
	elif not inp.down and not _explicit and settle == 0.0:
		clear_approach()
	boosting = not indoors and inp.boost and inp.my > 0.0 and not exhausted and not braking
	if boosting:
		P.mana = maxf(0.0, P.mana - BOOST_MANA * thrift * dt)
		if not _was_boost:
			var cam = G.sys("camera")
			if cam:
				cam.fov_kick(0.6)
			P.fx("dash", P.pos + Vector3(0, 0.5, -1.0), {"color": Color("ffd27a"), "scale": 0.7})
			P.sfx("player_broom_boost")
			G.emit("player:boost", {"on": true})
	elif _was_boost:
		G.emit("player:boost", {"on": false})
	_was_boost = boosting
	if not indoors and inp.boost and inp.my > 0.0 and exhausted and not _told_empty:
		_told_empty = true
		P.toast("player.noMana")
	if not exhausted:
		_told_empty = false

	var winds = G.sys("winds")
	air = winds.broom_air(P.pos, course, speed, _above, inp.down, carried) if winds and not indoors and not braking else Vector3.ZERO
	_round = winds.round_turn(P.pos, course, speed, signf(inp.mx)) if winds and not indoors and inp.mx != 0.0 else 0.0
	if _round > 0.0:
		_pace = winds.round_speed()
	var cam = G.sys("camera")
	var cam_yaw: float = cam.yaw + PI if cam else heading
	if indoors:
		_turn_in_place(inp, cam_yaw, dt)
	else:
		_advance(inp, cam_yaw, cruise, boost_v, dt)

	# vertical: keys, plus diving / climbing by looking down / up while moving forward
	var vy_t: float = CLIMB * k * ((1.0 if inp.up else 0.0) - (1.0 if inp.down else 0.0))
	if inp.my > 0.0 and cam:
		vy_t += sin(clampf(cam.pitch + 0.2, -1.0, 0.8)) * speed * 0.6
	var pos: Vector3 = P.pos
	# round out a fast dive using the ground the broom is about to cross; a shallow sink at deck height lets it skim
	if vy_t < 0.0 and speed > 8.0:
		var lead: float = 0.22
		var ax: float = pos.x + sin(course) * speed * lead
		var az: float = pos.z + cos(course) * speed * lead
		var ahead: float = P.ground_y_at(ax, az, pos.y + 1.0)
		if P.world_is_water(ax, az):
			ahead = maxf(ahead, P.water_surface_at(ax, az))
		var gap: float = pos.y - (ahead + CLEAR)
		vy_t = maxf(vy_t, clampf(-gap / lead - 1.0, -22.0, 7.0))
	if exhausted:
		vy_t = minf(vy_t, -2.2)
	vy_t += air.y
	if pos.y > MAX_Y - 4.0:
		vy_t = minf(vy_t, (MAX_Y - pos.y) * 1.5)
	if braking and not inp.up:
		vy_t = minf(vy_t, -3.2)
	# Plant, load the shaft, then push. Steering and a climb request
	# remain live during the transfer. No teleport above low ceilings.
	if launch and flight_t <= 0.45:
		var push := smoothstep(0.10, 0.22, flight_t) * (1.0 - smoothstep(0.24, 0.45, flight_t))
		vy_t = maxf(0.0, vy_t) * smoothstep(0.06, 0.22, flight_t) + push * 4.45
	if indoors:
		var headroom := door.y + 1.53 - pos.y
		vy_t = minf(maxf(vy_t, -3.2), clampf(headroom * 4.5, -5.8, 3.35))
		vy = damp(vy, vy_t, 10.0, dt)
	else:
		vy = damp(vy, vy_t, 4.5, dt)
	if absf(speed) < 1.0 and not inp.up and not inp.down:
		hover_t += dt
		vy += sin(hover_t * 2.2) * 0.25 * dt   # hover bob

	# integrate (the body collides through move_and_slide)
	var fx := sin(course)
	var fz := cos(course)
	var rx := -fz
	var rz := fx
	P.vel = Vector3(fx * speed + rx * strafe + air.x, vy, fz * speed + rz * strafe + air.z)
	_probe = maxf(0.0, _probe - dt)
	var climbing: bool = inp.up and not inp.down and not exhausted and vy_t > 0.0
	if not climbing:
		_lip = 0.0
	elif _lip > 0.0:
		P.vel = _clear_lip(dt, P.vel)
	var before: Vector3 = pos
	var hit_ceiling: bool = P.move_body(P.vel, 0.0)
	if P.body.is_on_wall():
		var resolved: Vector3 = P.vel
		for i in P.body.get_slide_collision_count():
			resolved = slide_velocity(resolved, P.body.get_slide_collision(i).get_normal())
		P.vel = resolved
		speed = (resolved.x - air.x) * fx + (resolved.z - air.z) * fz
		strafe = (resolved.x - air.x) * rx + (resolved.z - air.z) * rz
	pos = P.pos
	if hit_ceiling and climbing and _lip <= 0.0 and _probe <= 0.0:
		_probe = 0.21
		_find_edge()
	if hit_ceiling or pos.y > MAX_Y:
		if pos.y > MAX_Y:
			P.set_pos(Vector3(pos.x, MAX_Y, pos.z))
		vy = minf(vy, 0.0)
	pos = P.pos
	# floor: ground or water surface
	var gy: float = P.ground_y_at(pos.x, pos.z, pos.y + 0.6)
	var level: float = P.water_surface_at(pos.x, pos.z)
	var over_water: bool = gy < level and P.world_is_water(pos.x, pos.z)
	var floor_y: float = (level if over_water else gy) + CLEAR
	var gap := pos.y - gy
	var limit := cos(P.body.floor_max_angle)
	var landable: bool = not over_water and P.ground_normal.y >= limit and gap < APPROACH and gap >= -0.07
	# Pause over a desk without automatically stepping off on it. Descend,
	# a dismount request and exhaustion still commit the feet to landing.
	if not landable or inp.up or pass_low or (indoors and not exhausted and not inp.down and not braking):
		clear_approach()
	elif flight_t > 0.38:
		_descent = _descent + dt if inp.down else 0.0
		if _descent >= 0.083:
			braking = true
		var slow := speed * speed + strafe * strafe < 25.0
		if settle > 0.0 and (not slow or gap > 0.84):
			clear_approach()
		elif slow and gap < CLEAR + 0.12 and (braking or vy < 0.5) and (flight_t >= 0.66 or not launch):
			if settle == 0.0:
				P.act("broom_dismount", {"fade": 0.07, "restart": true, "next": "move"})
			settle = minf(1.0, settle + dt / SETTLE)
			braking = true
	# Only reduce hover clearance after braking. A missing tread, a
	# wall or the water immediately restores the normal flight envelope.
	var clearance := CLEAR * (1.0 - smoothstep(0.0, 0.91, settle))
	if launch:
		clearance *= smoothstep(0.125, 0.40, flight_t)
	var hover: float = floor_y - CLEAR + clearance
	if pos.y < hover:
		# rising land lifts the broom smoothly instead of a hard snap
		var ny: float = minf(hover, before.y + maxf(0.0, hover - before.y) * minf(1.0, dt * 14.0) + 0.02)
		ny = maxf(ny, hover - 0.6)
		# Sweep the hover correction as well, especially below low shop roofs.
		P.body.move_and_collide(Vector3.UP * (ny - pos.y))
		vy = maxf(vy, 0.0)
		pos = P.pos
	var hgt: float = pos.y - floor_y
	_above = hgt
	rise_rate = damp(rise_rate, clampf((pos.y - before.y) / maxf(dt, 0.001), -16.0, 16.0), 5.0, dt)
	skim = damp(skim, (1.0 - smoothstep(0.55, 4.5, hgt)) * smoothstep(6.0, 16.0, absf(speed)), 6.0, dt)
	# dive: skimming deep water at speed with {descend} held for a moment takes her into the water
	if over_water and level - gy > P.SWIM_DEPTH and inp.down and hgt < 0.5 and absf(speed) >= 6.0 and appear >= 1.0:
		dive_t += dt
		if dive_t > 0.3:
			dive_t = 0.0
			dismount("dive")
			return "dive"
	else:
		dive_t = 0.0
	# auto dismount: settled onto ground / water at low speed
	var descending: bool = inp.down or (not inp.up and vy < 0.5)
	if over_water and descending and flight_t >= 0.38 and can_land(hgt, speed, strafe, 1.0, limit):
		dismount("water")
		return "landed"
	if settle >= 1.0:
		# Slow and over land (checked above). The centre ray can read a
		# lower tread even with the boot planted against the next lip.
		# Use the actual swept contact, never a fallback terrain height.
		if P.touch_broom_floor():
			P.yaw = heading
			dismount("ground")
			return "landed"
		if pos.y - gy < 0.12:
			clear_approach()
	var drive := wake_drive(absf(speed))
	pitch = damp(pitch, clampf(-rise_rate * 0.035 + 0.1 * drive + acceleration * 0.009, -0.42, 0.45), 5.0, dt)
	P.yaw = heading
	P.speed = Vector2(P.vel.x, P.vel.z).length()
	glow = clampf(glow + (dt / 0.15 if boosting else -dt / 0.4), 0.0, 1.0)
	# the wake hook: water spray / flora bending under a low pass
	if hgt < 6.0 and absf(speed) > 2.0:
		wake.pos = Vector3(pos.x, floor_y - CLEAR, pos.z)
		wake.speed = absf(speed)
		wake.height = hgt
		wake.surface = "water" if over_water else "ground"
		wake.skim = skim
		wake.drive = drive
		wake.boosting = boosting
		G.emit("broom:wake", wake)
		if wake.surface == "water":
			var water = G.sys("water")
			if water and water.has_method("wake"):
				water.wake(wake.pos, clampf(0.35 + 0.65 * drive, 0.0, 1.0) * (1.0 - clampf(hgt / 6.0, 0.0, 1.0)))
	return "fly"


## Visual-only work each frame: the appear / vanish scale of the broom holder.
func visuals(dt: float, holder: Node3D) -> void:
	if active:
		appear = minf(1.0, appear + dt / 0.38)
		holder.visible = true
		# Give the wand the opening beat. Flight itself still responds
		# immediately and the broom reaches full size on the same tick.
		var unfurl := maxf(0.0, inverse_lerp(0.24, 1.0, appear))
		holder.scale = Vector3.ONE * maxf(0.01, _ease_out_back(unfurl))
	elif vanishing:
		var s := holder.scale.x - dt / 0.22
		if s <= 0.02:
			holder.visible = false
			vanishing = false
			holder.scale = Vector3.ONE * 0.01
		else:
			holder.scale = Vector3.ONE * s
	else:
		holder.visible = false


static func _ease_out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
