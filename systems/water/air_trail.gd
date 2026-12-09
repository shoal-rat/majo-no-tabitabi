extends RefCounted
## The air the broom's brush displaces (web src/world/broom-air-trail.js): short world-fixed cross sections laid along
## her track while she flies within 5 m of the ground or water, each opening and sinking as it ages (2.5 s), carrying
## two softened vortex cores that spin opposite ways: downwash between them, lift outside, an outward sweep under them
## (an image vortex under the surface cancels the flow through it), and a forward pull while young. The water's drops
## (entrainment) and the skimming plume (systems/water/plume.gd) read it at their own positions.
##
## API: record(pos, vel, surface, turn, time) each frame on the broom · clear() · sample(pos, time, hint) -> Vector3 (m/s;
## hint = the section found for this point last time, `hit` after the call, -1 none: only the newest two and the
## five round the hint are searched)

const N := 48
const LIFE := 2.5

var count := 0
var hit := -1
var _next := 0
var _last := Vector2(NAN, NAN)
# the sections, one slot each in parallel arrays (no per-section object)
var _x := PackedFloat32Array()
var _z := PackedFloat32Array()
var _dx := PackedFloat32Array()
var _dz := PackedFloat32Array()
var _t := PackedFloat32Array()
var _drive := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _gust := PackedFloat32Array()
var _surf := PackedFloat32Array()
var _clear := PackedFloat32Array()
var _y := PackedFloat32Array()
var _turn := PackedFloat32Array()
var _half := PackedFloat32Array()


func _init() -> void:
	for a in [_x, _z, _dx, _dz, _t, _drive, _speed, _gust, _surf, _clear, _y, _turn, _half]:
		a.resize(N)


func clear() -> void:
	_next = 0
	count = 0
	_last = Vector2(NAN, NAN)


## web wakeDrive: cruise barely parts the air, full downwash past 26 m/s
static func drive_of(speed: float) -> float:
	return 0.38 * smoothstep(2.0, 15.0, speed) + 0.62 * smoothstep(15.0, 26.0, speed)


## One frame of flight: pos = her origin, vel her velocity, surface = the water or ground under her, turn = web wakeTurn
## (-1..1, > 0 loads the outside (-dz, dx)).
func record(pos: Vector3, vel: Vector3, surface: float, turn: float, time: float) -> void:
	var li := (_next + N - 1) % N
	var speed := Vector2(vel.x, vel.z).length()
	if count > 0 and (time < _t[li] or Vector2(pos.x - _last.x, pos.z - _last.y).length() > 14.0):
		clear()
	_last = Vector2(pos.x, pos.z)
	var drive := drive_of(speed)
	var clearance := pos.y - surface
	if drive < 0.025 or clearance > 5.0:
		return
	var dx := vel.x / speed
	var dz := vel.z / speed
	var x := pos.x - 0.8 * dx
	var z := pos.z - 0.8 * dz
	var spacing := 1.2 + 1.1 * drive
	if count > 0 and time - _t[li] < 0.16 and Vector2(x - _x[li], z - _z[li]).length() < spacing:
		return
	var i := _next
	_x[i] = x
	_z[i] = z
	_dx[i] = dx
	_dz[i] = dz
	_t[i] = time
	_drive[i] = drive
	_speed[i] = speed
	# unsteady shedding: the strength gusts along the trail
	_gust[i] = 1.0 + 0.09 * sin(time * 7.3 + 1.7 * sin(time * 2.9)) + 0.05 * sin(time * 17.1)
	_surf[i] = surface
	_clear[i] = clearance
	_y[i] = pos.y + 0.48
	_turn[i] = turn
	_half[i] = spacing * 0.65
	_next = (_next + 1) % N
	count = mini(count + 1, N)


## The air's velocity at pos (m/s): the nearest live section's vortex pair. Sets `hit`.
func sample(pos: Vector3, time: float, hint := -1) -> Vector3:
	hit = -1
	if count == 0:
		return Vector3.ZERO
	var best := 36.0
	var lateral := 0.0
	var s := -1
	# (the web searches the newest four and eleven round the hint; here the newest two and five round it: a point
	# moves under a section's length between two looks)
	var near := hint >= 0 and count > 8
	var span := 7 if near else count
	for n in span:
		var slot: int
		if near:
			slot = (_next - 1 - n + N) % N if n < 2 else (hint - 2 + (n - 2) + N) % N
		else:
			slot = (_next - 1 - n + N) % N
		if (_next - 1 - slot + N) % N >= count:
			continue
		var age := time - _t[slot]
		if age >= LIFE:
			if not near:
				break
			continue
		if age < 0.0 or absf(pos.y - _y[slot]) > 5.0:
			continue
		var x := pos.x - _x[slot]
		var z := pos.z - _z[slot]
		var side := z * _dx[slot] - x * _dz[slot]
		var end := maxf(0.0, absf(x * _dx[slot] + z * _dz[slot]) - _half[slot])
		var dist := side * side + end * end
		if dist < best:
			best = dist
			s = slot
			lateral = side
	if s < 0:
		return Vector3.ZERO
	hit = s
	var age := time - _t[s]
	var open := 1.0 - exp(-3.2 * age)
	var deck := 1.0 - smoothstep(0.7, 4.0, _clear[s])
	var width := 0.48 + open * (0.6 + 1.15 * _drive[s]) + deck * age * 0.5
	var axis_y := maxf(_surf[s] + 0.58, _y[s] - 0.63 * open)
	var dy := pos.y - axis_y
	var image_y := pos.y + axis_y - 2.0 * _surf[s]
	var core := 0.30 + 0.30 * open + 0.14 * age
	var fade := (1.0 - smoothstep(0.6, LIFE, age)) * (1.0 - smoothstep(8.0, 36.0, best))
	var circ := (0.85 + 5.8 * _drive[s]) * fade * _gust[s]
	var across := 0.0
	var up := 0.0
	for k in 2:
		var sd := -1.0 if k == 0 else 1.0
		var gain := 1.0 + 0.36 * _turn[s] * sd
		var off := lateral - sd * width * gain
		var c2 := off * off + core * core
		var spin := sd * gain * circ / (c2 + dy * dy)
		# the image vortex below the surface cancels the flow through it and sweeps outward along it
		var ispin := sd * gain * circ / (c2 + image_y * image_y)
		across += ispin * image_y - spin * dy
		up += (spin - ispin) * off
	# young cores carry what they hold forward with the broom
	var cd := absf(lateral) - width
	var carry := _speed[s] * (0.30 + 0.66 * _drive[s]) * fade * exp(-2.4 * age * age - 0.35 * (cd * cd + dy * dy))
	return Vector3(_dx[s] * carry - _dz[s] * across, up, _dz[s] * carry + _dx[s] * across)
