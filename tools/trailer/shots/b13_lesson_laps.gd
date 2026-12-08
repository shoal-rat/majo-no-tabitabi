extends "res://tools/trailer/shot.gd"
## b13 · bar 13 · the first lesson (quest `mages`, step `c_e2_lesson`, from c_e2_lessonSaya on the practice field,
## morning): she leads Saya on the broom round the lap's street-canyon bends; Saya is the kit's K4 follower on her line
## 2.5 s later. Her line cuts the corner at c_e2_bend2 too fine past the first awning (c_e2_awning1), so Saya, behind,
## bumps it (the kit's bump: a stop and a wobble). She flies slower than cruise here (~8 m/s) so both fit the street.
## The lap runs untimed from the field to the canyon; the camera rides behind both through the canyon.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const X := preload("res://systems/story/client/ep2_lib.gd")
const SPEED := 7.0
var pts: Array = []
var aw := Vector3.ZERO
var bumped_t := -99.0


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "9.0", "god": "1"}


func setup(R) -> void:
	await R.story("mages", "c_e2_lesson")
	R.weather({"cover": 0.3, "rain": 0.0})
	var S = R.story_sys
	var CO = S.layer.kit.companions
	await lib.start(R, func(): return not lib.talking(R) and str(CO.state("saya").mode) == "follower")
	G.on("kit:bump", func(e):
		if bumped_t < -50.0:
			bumped_t = R.t
		R.note("bump %s" % [e]))
	aw = S.anchor("c_e2_awning1")
	var gate: Vector3 = S.anchor("c_e2_gateIn")
	var b1: Vector3 = S.anchor("c_e2_bend1")
	var b2: Vector3 = S.anchor("c_e2_bend2")
	var b3: Vector3 = S.anchor("c_e2_bend3")
	# the corner at bend 2 cut fine: 1.2 m off the awning's point (the kit's bump radius is 1.6 m)
	var cut := Vector3(aw.x - 0.9, aw.y + 0.6, aw.z + 0.8)
	pts = [gate + Vector3(0, 2.0, 0), b1 + Vector3(0, 1.0, 0), b1.lerp(b2, 0.6) + Vector3(0, 0.8, 0), cut,
		Vector3(b2.x, b2.y + 1.0, b2.z - 8.0), b3 + Vector3(0, 1.0, 0)]
	await R.mount(0.0)
	# untimed: from the field to the gate and into the canyon, until she is ~22 m short of bend 1's corner
	lib.pilot_reset()
	lib.fast(R, true)
	for i in 3000:
		lib.pilot(R, pts, SPEED if lib.pilot_i >= 1 else 13.0, 3.0)
		if lib.talking(R):
			R.ui.input.press("Space")
		await R.frames(1)
		# into the street west of bend 1 (Saya a few seconds behind, still in the gate street)
		if lib.pilot_i >= 2 and R.P.pos.x < b1.x - 5.0:
			break
	lib.fast(R, false)
	R.note("she %s v %.1f, saya %s, awning %s" % [R.P.pos, float(R.P.broom.speed), str(lib.npc("saya")), aw])


func drive(R, t: float) -> void:
	lib.pilot(R, pts, SPEED, 2.2)
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("she %s v %.1f i %d, saya %s" % [R.P.pos, float(R.P.broom.speed), lib.pilot_i, str(lib.npc("saya"))])


func frame(_R, _t: float) -> void:
	# the lap's guide ring (a glow torus at the next point) stays out of the picture
	var root = X.root()
	if root:
		for n in root.get_children():
			if n is MeshInstance3D and (n as MeshInstance3D).mesh is TorusMesh:
				(n as MeshInstance3D).visible = false


func camera(R, t: float):
	# behind Saya (she is the nearer), Elaina ahead in the street; Saya's own heading smooths the frame
	var s = lib.npc("saya")
	if not (s is Vector3):
		return R.chase({"back": 4.0, "up": 1.0, "fov": 58.0})
	# Saya's travel heading, smoothed once per frame (0.35 s)
	if _k != R.t:
		_k = R.t
		if _last != Vector3.INF and Vector2(s.x - _last.x, s.z - _last.z).length() > 0.02:
			var h := atan2(s.x - _last.x, s.z - _last.z)
			_head = h if _head > 50.0 else _head + angle_difference(_head, h) * (1.0 - exp(-(1.0 / 60.0) / 0.35))
		_last = s
	var h0: float = _head if _head < 50.0 else 0.0
	var fwd := Vector3(sin(h0), 0, cos(h0))
	var her: Vector3 = R.P.visual_pos
	var pos: Vector3 = (s as Vector3) - fwd * 5.0 + Vector3(0, 1.3, 0)
	var look: Vector3 = ((s as Vector3) + fwd * 12.0).lerp(her, 0.25) + Vector3(0, 0.3, 0)
	return view(pos, look, 58.0)


var _k := -999.0
var _last := Vector3.INF
var _head := 99.0
