extends "res://tools/trailer/shot.gd"
## b11b · bar 11 beat 3 · the race's end at the bell keep (quest `mages`, step `c_e2_raceEnd`, the children waiting at
## c_e2_belfry): she rounds the bell tower on the broom, close round its top, banking hard; the camera orbits the tower
## with her on her own line (a fixed 26 m orbit put the lens inside a dome and kept her tiny), the roofs wheeling below.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const R_HER := 15.0          # m round the tower's axis
const SPEED := 13.0
var c := Vector3.ZERO        # the tower's axis at her height
var a0 := 0.0


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "16.3", "god": "1"}


func setup(R) -> void:
	await R.story("mages", "c_e2_raceEnd")
	R.weather({"cover": 0.3, "rain": 0.0})
	var top: Vector3 = lib.anchor(R, "c_e2_keepTop")
	var bel: Vector3 = lib.anchor(R, "c_e2_belfry")
	c = Vector3(top.x, bel.y + 6.0, top.z + 1.5)
	# on the ring, heading round it counter-clockwise (seen from above), at speed
	a0 = -2.2
	var p := ring(c, R_HER, a0)
	var tang := Vector3(cos(a0), 0, -sin(a0))    # d/da of (sin a, cos a)
	await R.place(p, atan2(tang.x, tang.z))
	await R.mount(SPEED)
	R.P.teleport(p, false)
	R.note("keep top %s, belfry %s, she %s, kids %s" % [top, bel, R.P.pos, str(lib.npc("e2KidA"))])


func drive(R, t: float) -> void:
	var P = R.P
	var v := Vector3(P.pos.x - c.x, 0, P.pos.z - c.z)
	var a := atan2(v.x, v.z)
	# aim a little ahead on the ring (pure pursuit), corrected for the radius
	var ahead := ring(c, R_HER, a + 0.55)
	var head := atan2(ahead.x - P.pos.x, ahead.z - P.pos.z)
	var vy := clampf((c.y - P.pos.y) * 1.5, -5.0, 5.0)
	R.steer(head, asin(clampf(vy / (maxf(6.0, float(P.broom.speed)) * 0.6), -0.8, 0.7)) - 0.2)
	R.move(0.0, 1.0 if float(P.broom.speed) < SPEED else 0.0)
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("she %s r %.1f v %.1f" % [P.pos, v.length(), float(P.broom.speed)])


func camera(R, _t: float):
	# riding her own line ~0.4 s back (that air is clear: she just flew it), 1.2 m up and a metre in toward the axis;
	# the look between her and the tower top, so the tower turns in the frame as she rounds it
	var her: Vector3 = R.P.visual_pos
	if _k != R.t:
		_k = R.t
		_hist.append(her)
		if _hist.size() > 120:
			_hist.pop_front()
	var back: Vector3 = _hist[maxi(0, _hist.size() - 24)] if not _hist.is_empty() else her
	var inward := Vector3(c.x - back.x, 0.0, c.z - back.z).normalized()
	var pos: Vector3 = back + inward * 1.0 + Vector3(0, 1.2, 0)
	var look: Vector3 = her.lerp(Vector3(c.x, c.y + 5.0, c.z), 0.4) + Vector3(0, 0.6, 0)
	return view(pos, look, 58.0, 0.0)


var _hist: Array = []
var _k := -999.0
