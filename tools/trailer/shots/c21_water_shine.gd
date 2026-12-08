extends "res://tools/trailer/shot.gd"
## c21 · bar 21 (0:40) · water on the flowers (quest `flowers`, step c_e3_crown, the sea `bloom`): standing in the sea
## she throws water onto a patch inside the blue band; the heads within ~6 m lift straight up, swell and shine (blue
## goes pale and bright; red and yellow barely change at noon), then settle back. The camera dollies sideways 9 m off
## her throw and 3.6 m up, looking down on the patch, so the lifted disc reads against the band round it.
## The patch is searched on full cells only (lib.band).

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const CAST_T := 0.3
const OFF := 9.0               # the camera off her line of throw
const THROW := 6.0             # she stands this far from the patch
var patch := Vector3.ZERO
var her := Vector3.ZERO
var n := Vector3.ZERO          # her line of throw (her → patch)
var side := Vector3.ZERO       # from the line to the camera


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	# a long preroll: 90 frames after setup the world's first rescan from the lens rebuilt the near flowers and grass for
	# ~2.7 s (v3/v2: near sea and grass gone f29-190, flat ground); it now happens before the recording
	preroll = 4.5
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await lib.sea_setup(R)
	var sea = lib.X(R).sea
	lib.density(R, sea)
	var girl = lib.npc("flowerGirl")
	var gp: Vector3 = girl if girl is Vector3 else lib.anchor(R, "flowerGirl")
	var sun: Vector3 = R.sky.sun_dir
	var sun_f := Vector3(sun.x, 0, sun.z).normalized()
	var best := {"score": -1e9}
	var c: Vector3 = sea.centre
	for xi in range(-12, 13):
		for zi in range(-12, 13):
			var p := c + Vector3(xi * 3.0, 0, zi * 3.0)
			if Vector2(p.x - c.x, p.z - c.z).length() > 42.0 or Vector2(p.x - gp.x, p.z - gp.z).length() < 13.0:
				continue
			# the patch inside the blue band (red and yellow are near white already at noon: ×1.45 albedo barely
			# shows on them; blue goes visibly pale and bright), the band all round it for the water's 5.5 m
			if lib.band(sea, p.x, p.z) != 1:
				continue
			var kb := _blue_k(sea, p, 5.0)
			if kb < 0.75:
				continue
			for a in 24:
				var d := Vector3(sin(a * TAU / 24.0), 0, cos(a * TAU / 24.0))
				# the camera's side: looking in over the sea (not out at the rim's trees), and away from the sun
				var sd := Vector3(-d.z, 0, d.x)
				var inward := Vector3(c.x - p.x, 0, c.z - p.z).normalized()
				if (-sd).dot(inward) + sd.dot(sun_f) * 0.5 < 0.0:
					sd = -sd
				var h := p - d * THROW
				var c0 := p + sd * OFF - d * 2.5
				var c1 := p + sd * OFF + d * 2.5
				var kp: float = lib.full_k(sea, p, 6.0)
				var kc: float = minf(lib.full_k(sea, c0, 3.0), lib.full_k(sea, c1, 3.0))
				var kh: float = lib.full_k(sea, h, 2.0)
				if kp < 0.9 or kc < 0.6 or kh < 0.6:
					continue
				var g: float = R.ground(p.x, p.z)
				var flat := maxf(absf(R.ground(c0.x, c0.z) - g), maxf(absf(R.ground(c1.x, c1.z) - g), absf(R.ground(h.x, h.z) - g)))
				if flat > 1.5:
					continue
				var score := kb * 5.0 + kp * 2.0 + kc + kh - flat + sd.dot(sun_f) * 0.5 + (-sd).dot(inward) \
					- maxf(0.0, Vector2(p.x - c.x, p.z - c.z).length() - 28.0) * 0.08
				if score > best.score:
					best = {"score": score, "p": p, "d": d, "sd": sd, "kb": kb, "k": [kp, kc, kh], "flat": flat}
	if not best.has("p"):
		R.note("no patch found")
		lib.fast(R, false)
		return
	patch = best.p
	patch.y = R.ground(patch.x, patch.z)
	n = best.d
	side = best.sd
	her = patch - n * THROW
	her.y = R.ground(her.x, her.z)
	await R.place(Vector3(her.x, 0.0, her.z), atan2(n.x, n.z))
	R.settle(patch + side * OFF)
	R.note("patch %s she %s girl %s sun %s" % [best, R.P.pos, gp, sun])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "water", patch + Vector3(0, 0.4, 0))
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("t %.1f water responses %s" % [t, lib.X(R).sea.responses])


func camera(R, t: float):
	# a side dolly 9 m off her throw and 3.6 m up, looking down on the patch: the water's 11 m disc of lifted, brightened
	# heads against the band round it, she at the left (throwing at f48)
	var u := along(t, -handles, seconds + handles, "smooth")
	var p := patch + side * OFF + n * lerpf(-2.5, 2.5, u)
	var look := patch + n * lerpf(-1.5, 0.5, u)
	return view(Vector3(p.x, R.ground(p.x, p.z) + 3.6, p.z), Vector3(look.x, R.ground(look.x, look.z) + 0.2, look.z), 50.0)


func _blue_k(sea, p: Vector3, r: float) -> float:
	var n_in := 0
	var n_all := 0
	var st := 1.5
	var m := int(r / st)
	for i in range(-m, m + 1):
		for j in range(-m, m + 1):
			if Vector2(i, j).length() * st > r:
				continue
			n_all += 1
			if lib.band(sea, p.x + i * st, p.z + j * st) == 1:
				n_in += 1
	return float(n_in) / maxf(1.0, n_all)
