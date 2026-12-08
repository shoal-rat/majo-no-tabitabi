extends "res://tools/trailer/shot.gd"
## c24 · bar 24 (0:46) · the girl among the flowers (quest `flowers`, step c_e3_meet): she glides in low over the sea
## to the girl sitting at its middle, steps off the broom in front of her and speaks to her (the step's talk, the lines
## read through with the box hidden): the girl waves, laughs, and Elaina holds out the crown of three flowers, which
## the girl puts on (the line's hook dresses her). The camera arcs round from beside Elaina to frame the two, within 3 m
## of the girl: further off the flower carpet's distant heads hide her where she sits (scout: gone from 4.5 m).

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const ADV := [0.55, 1.25, 1.85, 2.45, 3.15]   # after the talk starts: 2 the wave · 3 · 4 the laugh · 5 the crown held out · 6 on her head
var gp := Vector3.ZERO
var f := Vector3.ZERO          # the way the girl faces (Elaina comes from there)
var pts: Array = []
var landed := false
var talked := false
var adv_want := 0
var _last_press := -99
var _k := 0
var _t_talk := INF


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await R.story("flowers", "c_e3_meet")
	var S = R.story_sys
	await lib.read(R, func(): return not S.busy and not lib.talking(R), 60)
	var x = lib.X(R)
	x.vars()["e3_picks"] = {"0": true, "1": true, "2": true}
	lib.quiet(R, ["sea_wind", "sea_water", "sea_fire", "sea_ice", "sea_ice2", "seaTurn", "waist"])
	var g = lib.npc("flowerGirl")
	gp = g if g is Vector3 else lib.anchor(R, "flowerGirl")
	var fa: float = S.flowers._face("flowerGirl")
	f = Vector3(sin(fa), 0, cos(fa))
	for k in [[8.0, 1.6], [2.8, 1.3]]:
		var q: Vector3 = gp + f * float(k[0])
		pts.append(Vector3(q.x, R.ground(q.x, q.z) + float(k[1]), q.z))
	var st: Vector3 = gp + f * 14.0
	await R.place(Vector3(st.x, 0.0, st.z), atan2(-f.x, -f.z))
	await R.mount(5.0)
	R.P.teleport(Vector3(st.x, R.ground(st.x, st.z) + 1.8, st.z), false)
	R.note("girl %s face %.2f she %s step %s crownGiven %s" % [gp, fa, R.P.pos, S.current_id(), x.led("crownGiven", false)])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	_k += 1
	var P = R.P
	var x = lib.X(R)
	var dg := Vector2(gp.x - P.pos.x, gp.z - P.pos.z).length()
	if not landed:
		if P.on_broom and dg > 3.4:
			lib.pilot(R, pts, 5.0, 1.0)
		else:
			# off the broom in front of her (or the broom set down on its own in the flowers)
			R.move(0.0, 0.0)
			R.hold("jump", false)
			R.hold("descend", false)
			if P.on_broom:
				R.tap("broom")
			landed = true
			R.note("t=%.2f off the broom %.2f m from her (on broom %s)" % [t, dg, P.on_broom])
	elif not talked:
		# the last steps on foot to her, then the talk (the scripted press of the offered hotspot)
		if dg > 2.2:
			R.steer(atan2(gp.x - P.pos.x, gp.z - P.pos.z))
			R.move(0.0, 0.55)
		else:
			R.move(0.0, 0.0)
			var I = G.sys("interact")
			if I.current != null and not P.on_broom:
				I.trigger()
				talked = true
				_t_talk = t
				R.note("t=%.2f talk at %.2f m (%s)" % [t, dg, str(I.current.get("prompt", "")) if I.current else "-"])
	for a in ADV:
		if absf(t - _t_talk - a) < 0.5 / 60.0:
			adv_want += 1
	if adv_want > 0 and _k - _last_press >= 3:
		var D = R.ui.screens.get("dialogue")
		var cur = D.get("cur") if D else null
		if cur is Dictionary:
			R.ui.input.press("Space")
			_last_press = _k
			if cur.done:
				adv_want -= 1
				R.note("t=%.2f next line; crownGiven %s" % [t, x.led("crownGiven", false)])
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		var A = G.sys("cast").actor("flowerGirl")
		R.note("t=%.2f she %s d %.1f broom %s mode %s crownGiven %s | girl actor %s vis %s" % [t, P.pos, dg, P.on_broom, G.mode, x.led("crownGiven", false),
			(A as Node3D).global_position if A is Node3D else "-", (A as Node3D).is_visible_in_tree() if A is Node3D else "-"])


func camera(R, t: float):
	# within 3 m of the girl (further off, the flower carpet's distant heads cover her where she sits): from beside and
	# a little behind where Elaina lands (she flies in past the lens) round to the side of the two as they talk
	var A = G.sys("cast").actor("flowerGirl")
	var g: Vector3 = (A as Node3D).global_position if A is Node3D else gp
	var c := g + f * 1.0
	var a0 := atan2(f.x, f.z)
	var u := along(t, -handles, seconds + handles, "inOut")
	var p := ring(g, lerpf(2.9, 2.7, u), a0 + lerpf(0.45, 1.45, u))
	var gy: float = R.ground(g.x, g.z)
	return view(Vector3(p.x, gy + lerpf(1.5, 1.2, u), p.z), Vector3(c.x, gy + 0.75, c.z), 52.0)
