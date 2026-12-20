extends "res://systems/story/client/cottage_joinery.gd"
## Permanent east lean-to. Winter adds its own drifts and icicles. The
## rafters, the top surface for feet and the snow all use the same pitch.
const HIGH := 3.05
const LOW := 2.35
const RUN := 1.8
const MID := (HIGH + LOW) * 0.5
const CENTRE := Vector3(0, MID, 0)
const POST_X := 0.885
const TILES := 28
static var pitch := -atan2(HIGH - LOW, RUN)
const BARK := Color("75473f")
const HEART := Color("dc9959")
const PLANK := Color("a56745")
const CAP := Color("41516a")


static func recover(room: Node3D, player) -> void:
	if not room or not player.body:
		return
	var p := room.to_local(player.pos)
	if p.x < -1.16 or p.x > 1.5 or absf(p.z) > 3.82 or p.y < -0.5 or p.y > HIGH + 0.18:
		return
	var body: CharacterBody3D = player.body
	var here := body.global_transform
	# Lift off a supporting plane; do not eject a walker on the pitched roof.
	here.origin.y += float(player.radius) * (1.0 / cos(pitch) - 1.0) + 0.015
	if not body.test_move(here, Vector3.ZERO, null, 0.001, true):
		return
	for dz: float in [0.0, -0.7, 0.7, -1.5, 1.5]:
		here.origin = room.to_global(Vector3(1.75, 0.0, p.z + dz))
		if player.on_broom:
			here.origin.y += maxf(0.45, p.y)
		else:
			here.origin.y = player.ground_y_at(here.origin.x, here.origin.z, here.origin.y + 0.52) + 0.026
		if not body.test_move(here, Vector3.ZERO, null, 0.006, true):
			player.teleport(here.origin, false)
			return


func furnish(room: Node3D) -> void:
	var walls := timber(room, "Woodshed")
	var rng := RandomNumberGenerator.new()
	rng.seed = 987203
	var rake := Basis(F, pitch)
	var across := Basis(U, PI * 0.5)
	var size := Vector3(1.94, 0.092, 6.8)
	var top := CENTRE + rake * Vector3(0.105, -0.046, 0.0)
	shape(walls, top, size, F * pitch)
	for i in TILES:
		var tint := PLANK.lerp(Color("cf8e5c"), rng.randf_range(0.0, 0.67))
		var z := (i + 0.5) * size.z / TILES - size.z * 0.5
		slat(top + F * z, Vector3(size.x + rng.randf_range(-0.02, 0.02), size.y, size.z / TILES - 0.002), tint, rake)
	for x: float in [-0.49, POST_X]:
		var y := MID + x * tan(pitch) - 0.161
		var p := Vector3(x, y, 0)
		slat(p, Vector3(6.78, 0.14, 0.13), OAK, across)
		shape(walls, p, Vector3(0.13, 0.14, 6.78))
	for z: float in [-3.23, -1.1, 1.1, 3.23]:
		var post := Vector3(POST_X, 1.085, z)
		var bar := Vector3(0.126, 2.17, 0.126)
		slat(post, Vector3(bar.y, bar.x, bar.z), OAK, Basis(F, PI * 0.5))
		shape(walls, post, bar)
		block(Vector3(POST_X, 0.095, z), Vector3(0.192, 0.19, 0.192), Color("79747a"))
		for y: float in [0.22, 1.9, 2.12]:
			var p := Vector3(POST_X, y, z)
			block(p, Vector3(0.14, 0.05, 0.14), CAP)
			bead(p + R * 0.069, 0.012, 0.011, ROPE, BRASS)
		for s: float in [-1, 1]:
			if absf(z + s) < 3.25:
				beam(Vector3(POST_X, 1.84, z), Vector3(POST_X, 2.2, z + s * 0.38), 0.082, PLANK)
		slat(top + F * z - rake.y * 0.098, Vector3(1.85, 0.12, 0.105), OAK, rake)
	# Dry sleepers lift the bottom course above the slush.
	for x: float in [-0.37, 0.27]:
		slat(Vector3(x, 0.061, 0), Vector3(6.34, 0.126, 0.12), OAK, across)
	var cuts: Array[int] = [7, 6, 8]
	for bay in 3:
		var z := (bay - 1) * 2.135
		var height: float = 0.16 + 0.193 * cuts[bay]
		shape(walls, Vector3(-0.045, height * 0.5, z), Vector3(1.097, height, 2.115))
		block(Vector3(-0.24, height * 0.5, z), Vector3(0.42, height - 0.17, 2.057), DARK.darkened(0.35))
		for row: int in cuts[bay]:
			var cols := 9 - row % 2
			for i in cols:
				var p := Vector3(rng.randf_range(0.38, 0.515), 0.235 + row * 0.193,
					z + (i - 0.5 * (cols - 1)) * 0.227)
				_round(p, rng, row > 0 and rng.randf() < 0.26)
	Look.grass_hold(room, Vector3(1.05, 0.02, 3.44))
	put(room, "StackedCordwood")


## Face grain on a staggered stack. Keep the rings on a single plane
## so there are no floating discs or coplanar faces at grazing angles.
func _round(p: Vector3, rng: RandomNumberGenerator, split: bool) -> void:
	var n := 9
	var a := rng.randf() * TAU
	var cut := U * cos(a) + F * sin(a)
	var bark := BARK.lerp(Color("42303a"), rng.randf_range(0, 0.57))
	var sap := HEART.lerp(LIGHT, rng.randf_range(0, 0.8))
	var start := Vector3(-0.579 - p.x, 0, 0)
	var slope := rng.randf_range(-0.18, 0.18)
	var spurs := PackedVector3Array()
	var r := rng.randf_range(0.106, 0.116)
	for k in n:
		var b := a + (k + 0.5) * TAU / n
		var d := (U * cos(b) + F * sin(b)) * r * rng.randf_range(0.97, 1.036)
		if split:
			d -= cut * maxf(0.0, d.dot(cut) - r * 0.52)
		d.x = d.y * slope
		spurs.append(d)
	var center := p - cut * r * rng.randf_range(0, 0.15)
	var normal := Vector3(1, -slope, 0).normalized()
	for k in n:
		var v := p + spurs[k]
		var w := p + spurs[(k + 1) % n]
		var sap0 := center.lerp(v, 0.895)
		var sap1 := center.lerp(w, 0.895)
		var inner0 := center.lerp(v, 0.53)
		var inner1 := center.lerp(w, 0.53)
		var side := PINE if split and k == n - 1 else bark.lightened(0.064 * (k % 3))
		face(v, v + start, w + start, w, side)
		face(sap0, v, w, sap1, bark)
		face(inner0, sap0, sap1, inner1, sap)
		var idx := _p.size()
		var tone := sap.darkened(0.36 if k == 1 and split else 0.092)
		point(inner0, normal, tone, BASE, 0)
		point(inner1, normal, tone, BASE, 0)
		point(center, normal, tone, BASE, 0)
		_tri.append_array(PackedInt32Array([idx, idx + 2, idx + 1]))
