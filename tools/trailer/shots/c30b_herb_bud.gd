extends "res://tools/trailer/shot.gd"
## c30b · bar 30 beat 3 · the herb box under the child's window (quest `flowers`, step `c_e3_stall`, afternoon): the stall
## talk is played through first (the herbs answer water only after it), then in the take her water lands at the foot of
## the wall just left of and below the box (inside the game's reach for the box, so the splash stays out of the macro
## frame instead of whiting it out): the herbs lift and a pale bud pushes up among them. Macro push on the box.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const HIT_T := 0.1           # when the water should land
var sill := Vector3.ZERO     # the herb box (the bud's spot)
var her := Vector3(-1252.0, 0.0, 450.6)
var cast_t := 0.1
var _seen := false


func _init() -> void:
	seconds = 2.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func setup(R) -> void:
	await lib.jump(R, "c_e3_stall")
	var X = lib.X()
	var st: Vector3 = R.story_sys.anchor("c_e3_stall")
	# walk up to the stall like a player: the child calls, then the talk
	await R.place(Vector3(st.x + 1.2, 0.0, st.z + 1.6), atan2(-1.2, -1.6))
	for k in 12:
		await R.frames(10)
		await lib.read(R, func(): return not lib.talking(R), 80)
		if bool(X.vars().get("e3_stallTalked", false)):
			break
	R.note("stall talked %s, state %s, step %s" % [X.vars().get("e3_stallTalked", false), X.town.s_state, R.story_sys.current_id()])
	var s: Vector3 = R.story_sys.anchor("c_e3_sill")
	sill = Vector3(s.x + 0.06, R.ground(s.x, s.z) + 1.3, s.z + 0.2)
	await R.place(her, atan2(sill.x - her.x, sill.z - her.z))
	await R.frames(20)
	cast_t = HIT_T - lib.delay_of("water") - Vector3(her.x, sill.y - 0.3, her.z).distance_to(sill) / 34.0
	R.note("she %s, box %s, cast at t=%.3f (delay %.3f)" % [R.P.pos, sill, cast_t, lib.delay_of("water")])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - cast_t) < 0.5 / 60.0:
		lib.cast(R, "water", Vector3(sill.x - 1.15, sill.y - 0.95, sill.z + 0.1))


func frame(R, t: float) -> void:
	var X = lib.X()
	if not _seen and X and X.plaza._herbs and X.plaza._herbs.visible:
		_seen = true
		R.note("herbs lift at t=%.3f (frame %d)" % [t, roundi((t + handles) * 60.0)])


func camera(_R, t: float):
	var u := along(t, -0.5, seconds + handles, "smoother")
	var a := sill + Vector3(0.4, 0.3, 1.75)
	var b := sill + Vector3(0.08, 0.1, 0.45)
	var look := sill + Vector3(0, lerpf(-0.08, 0.0, u), 0)
	return view(a.lerp(b, u), look, lerpf(42.0, 36.0, u))
