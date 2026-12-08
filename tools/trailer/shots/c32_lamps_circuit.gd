extends "res://tools/trailer/shot.gd"
## c32 · bars 32–33 · the wall lamps (quest `flowers`, step `c_e3_lamps`, dusk going to night): she flies the circuit on
## the inside of the wall, just over the roofs and the wall walk, fast enough that the lamps along the wall's inner foot
## come one a second, and throws fire down at each as she reaches it; each lamp catches (the game's own lamp: the glass lights, the flare, the lamp's light
## on the wall). Lamps 1…7 are due at t = 0, 1, 2 … 6 (bar 32's two hits fall at t 0 and 1; bar 33's four, half a beat
## apart, are cut one lamp each); lamp 5, roofed over inside the south gatehouse, is passed without a throw. The take's
## log gives the frame of each catch. The camera rides above and outside her line, looking ahead along the curve: the wall
## and its towers on one side, the roofs on the other, the next dark lamp ahead.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const C := Vector3(-1250.0, 50.0, 455.0)
const R_HER := 33.5           # m from the town centre (she settles ~1.8 m wider); the wall walk is at r 40–41.5, y 57.5,
                              # towers to y 63. From over the wall (r 38, v3) the steep throws struck the wall top; from
                              # 35 m back (v2) the long ones hit roofs: ~20 m throws, ~40° down
const SKIP := [5]             # lamp 5 stands inside the south gatehouse, roofed over from above: she passes it
const Y_HER := 64.5
const FIRST := 1              # the first lamp of the circuit
const N := 7                  # lamps lit in the take, one a second from t = 0
const SPACING := 1.0
const LATE := 0.08            # the fire meets the lamp's case a little before its centre: throw this much later
var speed := 21.0
var lamps: Array = []         # [{pos, t (catch wanted), cast (s), done}]
var _caught := {}
var _hist: Array = []
var _hk := -999.0


func _init() -> void:
	seconds = 6.5
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "god": "1", "hour": "19.4"}


## angle round the centre of a point (0 = +z, PI/2 = +x), as ring() takes it
static func ang(p: Vector3) -> float:
	return atan2(p.x - C.x, p.z - C.z)


func setup(R) -> void:
	await lib.jump(R, "c_e3_lamps")
	var T = lib.X().town
	# the lamps' angles go up with their index (lamp 0 over the north gate): she flies the same way round
	var a_first: float = ang(T.lamps[FIRST].pos)
	speed = R_HER * TAU / 10.0 / SPACING
	var E = G.sys("elements")
	for k in N:
		if SKIP.has(FIRST + k):
			continue
		var lp: Vector3 = T.lamps[FIRST + k].pos
		if E:
			E.wet_ground(lp, 4.0, 600.0)     # the grass at the wall's foot: the fire stays in the lamp
		lamps.append({"i": FIRST + k, "pos": lp, "t": k * SPACING, "cast": -99.0, "done": false})
	# at a lamp's catch she is ~0.1 s short of its angle, so she throws ~0.6 s (~13 m) before reaching it;
	# the take starts handles + preroll before that
	var lead := 0.1 * speed / R_HER
	var a0 := a_first - lead - (handles + preroll) * speed / R_HER
	var p := ring(C, R_HER, a0, Y_HER - C.y)
	var tang := Vector3(cos(a0), 0, -sin(a0))
	await R.place(p, atan2(tang.x, tang.z))
	await R.mount(speed)
	R.P.teleport(p, false)
	R.settle(C)
	R.note("lamps %d, first %s at a %.2f, she starts %s a %.2f, speed %.1f, hour %.2f" % [T.lamps.size(), T.lamps[FIRST].pos, a_first, p, a0, speed, R.sky.hour()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	var P = R.P
	var v := Vector3(P.pos.x - C.x, 0, P.pos.z - C.z)
	var a := atan2(v.x, v.z)
	var ahead := ring(C, R_HER, a + 0.42)
	var head := atan2(ahead.x - P.pos.x, ahead.z - P.pos.z)
	var vy := clampf((Y_HER - P.pos.y) * 1.5, -5.0, 5.0)
	R.steer(head, asin(clampf(vy / (maxf(6.0, float(P.broom.speed)) * 0.6), -0.8, 0.7)) - 0.2)
	var fast := float(P.broom.speed) < speed
	R.move(0.0, 1.0 if fast else 0.0)
	R.hold("sprint", fast)
	# each lamp: the throw leaves so that the fire lands on its second
	var dl: float = lib.delay_of("fire")
	for lp in lamps:
		if float(lp.cast) > -50.0:
			continue
		var hand: Vector3 = P.pos + P.vel * dl + Vector3(0, 1.2, 0)
		var fly: float = hand.distance_to(lp.pos) / 38.0
		if t >= float(lp.t) - dl - fly + LATE - 0.5 / 60.0:
			lp.cast = t
			lib.cast(R, "fire", lp.pos + Vector3(0, 0.05, 0))
			R.note("cast at lamp %d t=%.3f (fly %.2f, she %s)" % [lp.i, t, fly, P.pos])
	if absf(fmod(t + 10.0, 1.0)) < 0.5 / 60.0:
		R.note("t %.1f she %s r %.1f v %.1f" % [t, P.pos, v.length(), float(P.broom.speed)])


func frame(R, t: float) -> void:
	var T = lib.X().town
	for lp in lamps:
		if not lp.done and T._lamp_state(int(lp.i)) > 0:
			lp.done = true
			R.note("lamp %d caught at t=%.3f (frame %d), wanted %.2f" % [lp.i, t, roundi((t + handles) * 60.0), float(lp.t)])


func camera(R, _t: float):
	# above the wall walk, outside her line and a little back; the look runs ahead along the curve, down to the wall's foot
	var her: Vector3 = R.P.visual_pos
	if _hk != R.t:
		_hk = R.t
		_hist.append(her)
		if _hist.size() > 90:
			_hist.pop_front()
	var a := ang(her)
	var pos := ring(C, 37.5, a - 0.24, Y_HER - C.y + 7.0)
	var look := ring(C, 37.0, a + 0.48, 4.0)
	return view(pos, look, 58.0, 0.0)
