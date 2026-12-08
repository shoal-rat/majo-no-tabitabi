extends "res://tools/trailer/shot.gd"
## c30 · bar 30 beats 1–2 · up the belfry (quest `flowers`, step `c_e3_belfry`, afternoon): on the broom she climbs
## straight up the belfry's west face from the plaza and stops beside its top; the camera rises with her from the side,
## then swings fast round behind her shoulder and zooms out over the roofs, the wall and the trees to the red speck far
## off over the canopy (the step's own haze of red petals over the flower sea, shown only in this step).

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const RISE0 := -0.9          # she starts climbing (hovering low beside the belfry before)
const RISE_END := 1.0        # she stops climbing
const SWING0 := 0.95
const SWING1 := 1.3
var top := Vector3.ZERO      # the belfry's top spot (anchor)
var speck := Vector3.ZERO
var dsp := Vector3.ZERO      # flat direction from the belfry to the speck
var perp := Vector3.ZERO
var start := Vector3.ZERO
var y_top := 0.0


func _init() -> void:
	seconds = 2.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func setup(R) -> void:
	await lib.jump(R, "c_e3_belfry")
	var X = lib.X()
	top = R.story_sys.anchor("c_e3_belfry")
	speck = X.plaza._speck()
	dsp = Vector3(speck.x - top.x, 0, speck.z - top.z).normalized()
	perp = Vector3(dsp.z, 0, -dsp.x)
	y_top = top.y + 0.6
	# she climbs ~15 m from RISE0 to the top (CLIMB 9 m/s once up to speed)
	start = Vector3(top.x - 5.0, y_top - 15.5, top.z)
	await R.place(start, atan2(dsp.x, dsp.z))
	await R.mount(0.0)
	R.P.teleport(start, false)
	R.settle(top)
	R.note("belfry %s, speck %s (%.0f m), she %s, haze %s, hour %.2f" % [top, speck, top.distance_to(speck), R.P.pos, X.plaza._haze != null and X.plaza._haze.visible, R.sky.hour()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	var P = R.P
	R.steer(atan2(dsp.x, dsp.z), -0.2)
	R.move(0.0, 0.0)
	R.hold("jump", t >= RISE0 and t < RISE_END and P.pos.y < y_top - 1.4)
	if absf(fmod(t + 10.0, 0.25)) < 0.5 / 60.0:
		R.note("t %.2f she %s vy %.1f" % [t, P.pos, float(P.broom.vy) if P.broom else 0.0])


func camera(R, t: float):
	var her: Vector3 = R.P.visual_pos
	# rising beside her (the tower's face on the right of frame), then round behind her shoulder onto the speck
	var a_pos: Vector3 = her + perp * 5.2 - dsp * 1.5 + Vector3(0, 0.2, 0)
	var a_look: Vector3 = her + Vector3(0, 1.3, 0) + dsp * 0.5
	var b_pos: Vector3 = her - dsp * 2.6 + perp * 0.8 + Vector3(0, 1.75, 0)
	var w := along(t, SWING0, SWING1, "inOut")
	var pos := a_pos.lerp(b_pos, w)
	var da := (a_look - pos).normalized()
	var db := (speck - pos).normalized()
	var look := pos + da.slerp(db, w) * 12.0
	return view(pos, look, lerpf(52.0, 20.0, along(t, SWING0, SWING1 + 0.25, "inOut")), sin(w * PI) * deg_to_rad(7.0))
