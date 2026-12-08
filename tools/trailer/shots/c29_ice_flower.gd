extends "res://tools/trailer/shot.gd"
## c29 · bar 29 · the paper-flower child's window (quest `flowers`, step `c_e3_stall`, afternoon): the stall talk is played
## through first (as a player: walk up, the child calls, the lines read with the box hidden), then in the take she sends
## an ice cast onto the sill and an ice flower grows there, frost spraying off the shutters. The camera pushes in on the
## sill from beside the stall, the flower filling the frame's centre at the end.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const HIT_T := 0.25          # when the ice should land
var sill := Vector3.ZERO     # the flower's spot on the sill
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
	sill = Vector3(s.x + 0.25, R.ground(s.x, s.z) + 1.26, s.z + 0.15)
	await R.place(her, atan2(sill.x - her.x, sill.z - her.z))
	await R.frames(20)
	cast_t = HIT_T - lib.delay_of("ice") - Vector3(her.x, sill.y - 0.3, her.z).distance_to(sill) / 62.0
	R.note("she %s, sill %s, cast at t=%.3f (delay %.3f)" % [R.P.pos, sill, cast_t, lib.delay_of("ice")])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - cast_t) < 0.5 / 60.0:
		lib.cast(R, "ice", sill)


func frame(R, t: float) -> void:
	var X = lib.X()
	if not _seen and X and X.town.ice_flower and X.town.ice_flower.visible:
		_seen = true
		R.note("ice flower shows at t=%.3f (frame %d)" % [t, roundi((t + handles) * 60.0)])


func camera(_R, t: float):
	var u := along(t, -0.5, seconds + handles, "smoother")
	var a := sill + Vector3(0.75, 0.55, 4.15)
	var b := sill + Vector3(0.16, 0.16, 0.72)
	var look := sill + Vector3(0, lerpf(-0.05, 0.02, u), 0)
	return view(a.lerp(b, u), look, lerpf(48.0, 40.0, u))
