extends RefCounted
## One stride clock for both the moving capsule and the displayed feet.
## A cycle starts at right touchdown. Left touchdown is half a cycle later.
## Read at the same interpolation fraction as the player root, never on a
## particular render callback (the wardrobe and the mirror may sample twice).

const STILL := 0.18
const WALK := 1.4
const JOG := 2.45
const RUN := 3.9
const FAST := 5.5
const DASH := 8.5
var phase := 0.32
var velocity := 0.0
var rate := 0.0
var planted := 0.6
var reach := 0.0
var weight := 0.0
var jog := 0.0
var race := 0.0
var side := 0.0
var counter := 0.0
var boot := 0.115
var front := 0.152
var lead := 0.42
var left := Vector3.ZERO      # ankle Z, height above the ground, pitch
var right := Vector3.ZERO
var _beat := 0.32
var _delta := 0.0
var _last := 0.0
var _speed := 0.0
var _blend := 0.0
var _before := 0.0


func reset() -> void:
	phase = 0.32
	_beat = phase
	_delta = 0.0
	_last = 0.0
	_speed = 0.0
	_blend = 0.0
	_before = 0.0
	weight = 0.0
	velocity = 0.0


## Steps per second. The walk lengthens before breaking into a jog.
## Above a jog most of the extra distance is made during flight.
static func cadence(v: float) -> float:
	if v <= WALK:
		return 2.04 * sqrt(clampf(v / WALK, 0.0, 1.0))
	if v <= JOG:
		return lerpf(2.04, 2.68, (v - WALK) / (JOG - WALK))
	if v <= RUN:
		return lerpf(2.68, 2.98, (v - JOG) / (RUN - JOG))
	if v <= FAST:
		return lerpf(2.98, 3.37, (v - RUN) / (FAST - RUN))
	return minf(4.5, lerpf(3.37, 4.12, (v - FAST) / (DASH - FAST)))


## Fraction of a full cycle during which each foot supports her weight.
static func duty(v: float) -> float:
	var walk := lerpf(0.65, 0.596, smoothstep(0.35, WALK, v))
	var run := lerpf(0.358, 0.304, smoothstep(JOG, RUN, v))
	run -= 0.055 * smoothstep(RUN, FAST, v) + 0.046 * smoothstep(FAST, DASH, v)
	return lerpf(walk, run, smoothstep(1.43, JOG, v))


## Return the striking foot once, even as the tick crosses a boundary.
## Distance is actually covered ground. No running sounds against a wall.
func advance(distance: float, dt: float, walking: bool, backwards := false) -> int:
	_delta = 0.0
	_before = _blend
	_last = _speed
	if not walking or dt <= 0.0 or distance > 12.0 * dt:
		reset()
		return -1
	var v := distance / dt
	var aimed := smoothstep(STILL, 0.72, v)
	_blend = move_toward(_blend, aimed, dt * (10.4 if aimed > _blend else 7.7))
	if v < STILL:
		if _blend <= 0.0:
			_speed = 0.0
		return -1
	_speed = lerpf(_speed, v, 1.0 - exp(-27.0 * dt))
	# Keep phase continuous when the movement direction reverses under
	# an aimed torso. On the way back the toe receives weight first.
	var d := minf(0.49, cadence(v) * 0.5 * dt)
	var start := _beat
	if backwards:
		var end := _support(_speed, 2.0 * _speed / maxf(0.01, cadence(_speed)))
		start = fposmod(end - _beat, 1.0)
	_delta = -d if backwards else d
	var to := start + d
	var strike := 0 if to >= 1.0 else (1 if start < 0.5 and to >= 0.5 else -1)
	_beat = fposmod(_beat + _delta, 1.0)
	return strike if _blend > 0.49 and v > 0.8 else -1


static func _support(v: float, span: float) -> float:
	return minf(duty(v), 0.782 / maxf(0.01, span))


func sample(f: float, outfit: String) -> void:
	# Sole heights from the two pairs of boots and two summer rigs,
	# including a small allowance for the toe seam at full extension.
	boot = 0.13 if outfit.begins_with("char_elaina_swim") or outfit == "char_elaina_voile" else 0.115
	front = 0.17 if outfit in ["char_elaina_swim_a", "char_elaina_voile"] else 0.153
	weight = lerpf(_before, _blend, f)
	if weight <= 0.0:
		return
	phase = fposmod(_beat - _delta * (1.0 - f), 1.0)
	velocity = lerpf(_last, _speed, f)
	rate = cadence(velocity)
	var span := 2.0 * velocity / maxf(rate, 0.01)
	planted = _support(velocity, span)
	reach = span * planted
	jog = smoothstep(1.43, 2.75, velocity)
	race = smoothstep(3.8, 8.5, velocity)
	lead = lerpf(0.385, 0.344, jog) - 0.007 * race
	# Weight is over the supporting foot as the other knee passes.
	side = -cos(TAU * (phase - lead * planted))
	counter = sin(TAU * (phase - lead * planted))
	right = _ankle(phase, span)
	left = _ankle(fposmod(phase + 0.5, 1.0), span)


## Roll from a planted heel to the ball of the foot without making either
## contact slide. During recovery a Hermite curve matches stance velocity
## at both ends. Flex early to clear the ground and unfold before contact.
func _ankle(t: float, span: float) -> Vector3:
	var z: float
	var pitch: float
	var lift := 0.0
	var land := lerpf(-0.219, -0.084, jog) + 0.122 * race
	var toe := 0.724 + 0.225 * jog + 0.059 * race
	if t <= planted:
		var u := t / planted
		z = (lead - u) * reach
		pitch = land * (1.0 - smoothstep(0.0, 0.23, u)) + toe * smoothstep(0.48, 1.05, u)
	else:
		var u := (t - planted) / (1.0 - planted)
		z = reach * (lead - 1.0 + u * u * (3.0 - 2.0 * u))
		z -= minf(2.26, span - reach) * u * (1.0 - u) * (1.0 - 2.0 * u)
		var arc := sin(u * PI)
		var early := sin(PI * minf(1.0, u / 0.55))
		lift = arc * (0.024 + 0.074 * jog + 0.042 * race)
		lift += early * early * (0.024 + 0.102 * jog + 0.072 * race)
		pitch = lerpf(toe * 0.978, land, smoothstep(0.17, 0.86, u))
		pitch += early * early * (0.066 + 0.28 * jog)
	var contact := front if pitch >= 0.0 else -0.046
	z += contact * (1.0 - cos(pitch)) + boot * sin(pitch)
	var y := boot * cos(pitch) + contact * sin(pitch) + lift
	# Round off an overextended swing instead of pulling the pelvis
	# down to follow it. Keep the heel and toe roll through that arc.
	var drop := maxf(_height(t) - 0.035 - y, 0.0)
	var length := sqrt(drop * drop + z * z)
	var over := length - 0.7125
	var ease := maxf(0.0, 0.042 - absf(over))
	var fold := (maxf(0.0, over) + ease * ease / (4.0 * 0.042)) / maxf(length, 0.1)
	var free := smoothstep(planted, planted + 0.032, t) * (1.0 - smoothstep(0.968, 1.0, t))
	return Vector3(z * (1.0 - fold), y + drop * fold * free, pitch)


func _height(t: float) -> float:
	var wave := 0.5 + 0.5 * cos(2.0 * TAU * (t - planted * lead))
	return lerpf(0.826 + 0.038 * wave, 0.858 - 0.050 * wave, jog)


## Ankle targets are relative to the projected travel axis, not the
## animation's uncorrected leg spread. Leave some room for a sidestep.
func shoe(foot: Vector3, s: float, path: Basis, sk: Skeleton3D) -> Vector3:
	var pos := path * Vector3(s * lerpf(0.070, 0.079, jog), 0.0, foot.x)
	var axis := sk.global_basis
	pos.y = (foot.y - pos.x * axis.x.y - pos.z * axis.z.y) / maxf(axis.y.y, 0.7)
	return pos


## The pelvis rises across the support leg in a walk but sinks on load
## during a run. Respect both leg lengths, also in double support. She
## walks tall: the knee under her keeps some 20 degrees, in a run 48.
func pelvis(sk: Skeleton3D, path: Basis) -> Vector3:
	var rise := _height(phase)
	var sway := side * lerpf(0.024, 0.008, jog)
	var l := shoe(left, 1.0, path, sk)
	var r := shoe(right, -1.0, path, sk)
	var allowed := minf(_ceiling(l, sway + 0.072), _ceiling(r, sway - 0.072))
	return Vector3(sway, minf(rise, allowed), 0.002 + 0.013 * counter * counter)


static func _ceiling(at: Vector3, x: float) -> float:
	var d2 := (at.x - x) * (at.x - x) + at.z * at.z
	return at.y + 0.035 + sqrt(maxf(0.02, 0.7185 * 0.7185 - d2))
