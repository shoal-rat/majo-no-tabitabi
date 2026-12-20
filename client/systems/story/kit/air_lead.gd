extends RefCounted
## A lesson flies the authored path. The leader reads the next bend
## before reaching it. Lean and braking do not steer the player.
var bank := 0.0
var pitch := 0.0
var speed := 0.0
var gaze := 0.0
var dip := 0.0
var stop := 0.0
var air := Vector3.ZERO
var _turn := 0.0
var _launched := false
var _pair := false


func mount(c: Dictionary, start: Vector3, heading: float) -> void:
	c.pos = start
	c.yaw = heading
	_pair = true


static func bearing(v: Vector3, fallback: float) -> float:
	return atan2(v.x,v.z) if v.x*v.x+v.z*v.z > 0.00001 else fallback


func fly(c: Dictionary,p,dt: float,clock: float) -> void:
	var q: Vector3 = c.pts[c.i]
	var line: Vector3 = q-c.pos
	var remaining := line.length()
	var axis := line.normalized()
	var gap: float = p.pos.distance_to(c.pos)
	var docked: bool = not p.on_broom or p.broom.flight_t < 0.24
	# After an overtake (or a legitimate shortcut to a later marker)
	# do not wait behind the pupil for her to come back for us.
	var passed: bool = c.v is Dictionary and c.i < int(c.v.get("next",0))
	if docked or (gap >= c.wait and not passed):
		c.waiting = true
	elif passed or gap < c.wait*0.6:
		c.waiting = false
	# Hover above the launch until the pupil has mounted. A far save
	# can still approach a waiting instructor from the opposite side.
	if _pair and not _launched and not docked:
		_launched = true
	var next: Vector3 = c.pts[c.i+1]-q if c.i+1 < c.pts.size() else line
	var ahead := bearing(line,c.yaw)
	var turn := angle_difference(ahead,bearing(next,ahead))
	var brake: bool = c.stops[c.i] > 0.0 or c.i+1 == c.pts.size()
	var lead := 1.0-smoothstep(0.7,maxf(speed*0.74,5.6),remaining)
	var paused: bool = c.stop_t > 0.0 or c.waiting or c.done
	var cruise: float = c.speeds[c.i] if c.speeds[c.i] > 0.0 else c.speed
	if cruise <= 0.0:
		cruise = 14.0
	# Take a little speed off the sharper switchbacks and come to a
	# real stop at both rest points. No last-metre teleport into a turn.
	var target := cruise*(1.0-0.44*lead*smoothstep(0.3,1.8,absf(turn)))
	if brake:
		target = minf(target,sqrt(maxf(0.0,remaining)*36.0))
	if not passed and gap > c.wait-6.0:
		target = minf(target,sqrt(maxf(0.0,c.wait-gap)*40.0)+0.4)
	if paused:
		target = 0.0
	if c.stop_t > 0.0:
		c.stop_t = maxf(0.0,c.stop_t-dt)
	var tuck := 0.0
	var signal_stop := 0.0
	var intent := 0.0
	if not paused:
		tuck = clampf(-lerpf(axis.y,next.normalized().y,lead)*4.0,0.0,1.0)
		intent = clampf(turn*lead,-1.0,1.0) if not brake else 0.0
		var slowing := 1.0-smoothstep(0.4,6.6,remaining)
		signal_stop = maxf(slowing if brake else 0.0,0.0 if passed else smoothstep(c.wait-5.0,c.wait,gap))
		ahead += intent*0.42
	elif c.waiting or c.done or c.stop_t > 0.44:
		ahead = bearing(p.pos-c.pos,c.yaw)
		if _pair and not _launched:
			ahead = bearing(line,c.yaw)
	var yaw_diff := angle_difference(c.yaw,ahead)
	# Look, shoulders, broom. Restore level flight with damped time
	# constants, including when her pupil releases input mid-bend.
	var speed_k := smoothstep(0.0,9.0,speed)
	gaze = move_toward(gaze,clampf(yaw_diff*1.83 + intent*0.67,-1.0,1.0),dt*6.8)
	dip = lerpf(dip,tuck,1.0-exp(-dt*12.0))
	stop = lerpf(stop,signal_stop,1.0-exp(-dt*9.5))
	_turn = lerpf(_turn,clampf(yaw_diff*6.4,-5.7,5.7),1.0-exp(-dt*15.0))
	c.yaw = float(c.yaw) + _turn*dt
	bank = lerpf(bank,clampf(-_turn*0.166-intent*0.21,-0.75,0.75)*speed_k,1.0-exp(-dt*6.4))
	var incline := -axis.y*0.61 + 0.048 if not paused else 0.0
	pitch = lerpf(pitch,clampf(incline*speed_k+stop*0.295,-0.38,0.465),1.0-exp(-dt*8.6))
	speed = move_toward(speed,target,dt*(25.0 if paused else 18.0))
	c.moving = speed>0.1 and not paused
	air = axis*speed if c.moving else Vector3.ZERO
	if paused:
		return
	var travel := speed*dt
	if remaining > travel+0.002:
		c.pos += axis*travel
		return
	c.pos = q
	c.stop_t = float(c.stops[c.i])
	if c.i+1 < c.pts.size():
		c.i += 1
	else:
		c.done = true
		c.done_t = clock
