extends RefCounted
## The witch counts *completed* seconds. The wind has to reach the
## spinner each time. The cross and the north star never rotate with it.
const NORTH := PI
const WEST := -PI / 2.0
const SPAN := 1.1
const NOTES := [-5.0, -3.0, 0.0, 2.0, 7.0]
var on := false
var a := WEST
var hold := 0.0
var count := 0.0
var resets := 0
var need := 5
var tol := 0.42
var north := false
var visual := WEST
var last_tip := ""
var last_number := -1
var last_goal := -1


func begin(b) -> void:
	on = true
	a = WEST
	visual = WEST
	hold = 0.0
	count = 0
	resets = 0
	need = 5
	tol = 0.42
	north = false
	last_tip = ""
	last_number = -1
	last_goal = -1
	b.props.set_vane(a)
	b.props.strike(0)
	var bar: Vector3 = b.props.at("vane")
	var cam = G.sys("camera")
	var player = b.P()
	if player and cam and cam.cam:
		# The lamp and deep canopy completely hide the rooftop from
		# the door. Show the compass in the street before looking up.
		if needs_lane(player, bar):
			b.frame_exit(b.props.meridian.global_position, -0.152)
			_hint(b)
			return
		# A player already looking at the bar keeps that aim. Otherwise
		# the reverse cut at the door should include the ridge.
		var gap: Vector3 = bar - player.pos
		var elev := atan2(gap.y - 1.4, maxf(0.1, Vector2(gap.x, gap.z).length()))
		var turn: float = b.face_to(player.pos, bar) + PI
		if absf(angle_difference(cam.yaw, turn)) > 0.23 or absf(elev - cam.pitch) > 0.27:
			b.frame_exit(bar, clampf(elev - 0.107, -0.5, 0.866))
	_hint(b)


## A suggestion, never a trigger volume. A valid gust from anywhere
## still counts. Keep the actual bird marked once the hand finds north.
func needs_lane(player, bar: Vector3) -> bool:
	if not player or player.on_broom or north or count >= need:
		return false
	var d: Vector3 = bar - player.pos
	return d.z < 5.3 or absf(d.x) > maxf(0.77, d.z * tan(tol))


func target(b) -> Vector3:
	var bar: Vector3 = b.props.at("vane")
	return b.props.meridian.global_position if needs_lane(b.P(), bar) else bar


static func reaches(delta: Vector3, dir: Vector3) -> bool:
	var along := delta.dot(dir)
	return along >= 0.0 and along <= 30.0 and (delta - dir * along).length_squared() <= 9.0


func gust(b, at: Vector3, dir: Vector3) -> void:
	var pivot = b.props.at("vane")
	if not on or not (pivot is Vector3) or not reaches(pivot - at, dir):
		return
	# Point into the wind. A straight vertical gust cannot pick a bearing.
	if dir.x * dir.x + dir.z * dir.z < 0.001:
		return
	a = atan2(-dir.x, -dir.z)
	hold = SPAN


func _advice(b) -> String:
	var p = b.P()
	var sp = G.sys("spells")
	if not p or not sp:
		return "vane"
	if sp.selected != "wind":
		return "vaneWind"
	if north:
		return "vaneAgain" if hold < 0.4 else "vaneHold"
	var bar: Vector3 = b.props.at("vane")
	var path: Vector3 = bar - p.pos
	if needs_lane(p, bar):
		return "vaneBack" if path.z >= 1.1 and path.z < 5.3 else "vaneSide"
	if path.z < 1.1 or absf(path.x) > maxf(0.77, path.z * tan(tol)):
		return "vaneSide"
	if path.length_squared() > 900.0:
		return "vaneNear"
	var direction: Vector3 = sp.aim.dir
	if direction.z < -0.02 and not p.on_broom:
		return "vaneTurn"
	if not reaches(bar - sp.hand_pos(), direction) or direction.z < 0.02 or absf(atan2(direction.x, direction.z)) >= tol:
		return "vaneAim"
	return "vaneLost" if resets > 0 else "vaneReady"


func _hint(b) -> void:
	var next := _advice(b)
	var beat := mini(need, int(count))
	if last_tip == next and last_number == beat and last_goal == need:
		return
	last_tip = next
	last_number = beat
	last_goal = need
	b.task_card("story.ep1.task." + next, beat, need)


func _chime(b, n: int) -> void:
	# Spread the lit glass across the full rose in the assisted version.
	b.props.strike(5 if n == need else n)
	var audio = G.sys("audio")
	if audio:
		var step: float = NOTES[4 if n == need else n - 1]
		audio.sfx("crystal_pair", {"pitch": pow(2.0, step / 12.0), "vol": 0.77})


func tick(b, dt: float) -> void:
	if not on or G.mode != "play":
		return
	hold -= dt
	if hold < 0.0:
		a = lerp_angle(a, WEST, 1.0 - exp(-2.2 * minf(dt, -hold)))
		hold = 0.0
	# The soldered tail has inertia. Only the displayed angle is eased.
	visual = lerp_angle(visual, a, 1.0 - exp(-dt * (18.0 if hold > 0 else 10.0)))
	b.props.set_vane(visual)
	# At the fifth reset the wider mark can include the departing
	# beak again. It must not start a sixth attempt without another cast.
	var inside := (north or hold > 0.0) and absf(angle_difference(a, NORTH)) < tol
	if inside:
		var before := int(count)
		count = minf(need, count + dt)
		if absf(count - roundf(count)) < 0.000001:
			count = roundf(count)
		if int(count) != before:
			_chime(b, int(count))
	elif north:
		count = 0.0
		resets += 1
		b.props.strike(0)
		if resets >= 5:
			need = 3
			tol = 0.75
	north = inside
	_hint(b)
