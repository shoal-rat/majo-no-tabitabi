extends "res://tools/trailer/shot.gd"
## c25 · bar 25 (0:48) · the wreath (quest `flowers`, step c_e3_wreath): the girl ties off a wreath for "someone at
## home" and asks Elaina to hold its two ends (the step's own press-and-hold: hold until she says, then let go). Elaina
## holds them out to her (the game's offer pose) while the girl works; when the girl calls she lets go and the girl
## cheers. A wind thrown into the sea nearby just before sends a few petals drifting past. The camera orbits slowly
## round the two at sitting height.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const HOLD_T := 0.1
const WIND_T := -1.3
var gp := Vector3.ZERO
var f := Vector3.ZERO
var her := Vector3.ZERO
var held := false
var let_go := -99.0


func _init() -> void:
	seconds = 4.5
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await R.story("flowers", "c_e3_wreath")
	var S = R.story_sys
	var F = lib.X(R).field
	await lib.read(R, func(): return F.w_state == "wait" and not lib.talking(R), 120)
	var x = lib.X(R)
	lib.quiet(R, ["sea_wind", "sea_water", "sea_fire", "sea_ice", "sea_ice2", "seaTurn", "waist"])
	var g = lib.npc("flowerGirl")
	gp = g if g is Vector3 else lib.anchor(R, "flowerGirl")
	var fa: float = S.flowers._face("flowerGirl")
	f = Vector3(sin(fa), 0, cos(fa))
	# placed on the heightmap's y right by the girl she sank through the floor (and the game's fall rescue dropped her
	# back in mid-take): set her down from a little above, 2 m off, and check she stands
	her = gp + f * 2.0
	for k in 3:
		var hy: float = R.ground(her.x, her.z) + 0.35
		await R.place(Vector3(her.x, hy, her.z), atan2(-f.x, -f.z))
		await R.frames(40)
		R.note("placed %d: y %.2f (ground %.2f)" % [k, R.P.pos.y, R.ground(her.x, her.z)])
		if R.P.pos.y > R.ground(her.x, her.z) - 0.3:
			break
		her = gp + f.rotated(Vector3.UP, 0.25 * (k + 1)) * 2.0
	seed(7)     # the girl's "now" comes after a random 2.2–3.4 s: the same every run (spare runs splice frame-exact)
	R.note("w_state %s girl %s she %s step %s" % [F.w_state, gp, R.P.pos, S.current_id()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	var F = lib.X(R).field
	if absf(t - WIND_T) < 0.5 / 60.0:
		# upwind of them, a few metres off to her left: the whirl drifts across the two
		var side := Vector3(-f.z, 0, f.x)
		var q := gp + f * 3.5 + side * 5.0
		lib.cast(R, "wind", Vector3(q.x, R.ground(q.x, q.z) + 0.3, q.z))
	if absf(t - HOLD_T) < 0.5 / 60.0:
		R.hold("interact", true)
		held = true
	if held and F.w_state == "now" and let_go < -50.0:
		let_go = t + 0.3
		R.note("t=%.2f she says now" % t)
	if held and let_go > -50.0 and t >= let_go:
		R.hold("interact", false)
		held = false
		R.note("t=%.2f let go: w_state %s" % [t, F.w_state])
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("t=%.2f w_state %s she y %.2f" % [t, F.w_state, R.P.pos.y])


func camera(R, t: float):
	var c := gp.lerp(her, 0.5)
	var side := Vector3(-f.z, 0, f.x)
	var a0 := atan2(side.x, side.z)
	var u := along(t, -handles - preroll, seconds + handles, "linear")
	var p := ring(c, 3.3, a0 + lerpf(-0.55, 0.35, u))
	return view(Vector3(p.x, R.ground(p.x, p.z) + 1.15, p.z), Vector3(c.x, R.ground(c.x, c.z) + 0.75, c.z), 46.0)
