extends "res://systems/regions/shore.gd"
## Amber Cove on the south-west coast: grey groynes walk out into the water, brushwood fences hold the dune, and under the
## sand lie four pieces of amber that only flash when the sun is low. A wind from her wand lays them bare.
## Learnt from the Curonian Spit and the beach at Jantarny.

const F := Forms
const U_ := Vector3.UP
const PIECES := [[-0.30, 9.5, "ant"], [-0.02, 16.0, "fern"], [0.24, 7.0, "air"], [0.44, 13.5, "light"]]
const FALSE := [[-0.42, 6.0], [-0.16, 5.0], [0.10, 11.0], [0.35, 4.5], [0.52, 8.0], [-0.22, 18.0]]
const AMBER := Color("f09a2c")
const BLOW := 6.5               # m a wind reaches

var _t := 0.0
var _away: Callable
var _rise := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _hint := 0.0


func far() -> void:
	measure()
	var k = part("groynes", {"to": 900.0})
	for g in 4:
		var u := -0.62 + 0.36 * g
		for i in 30:
			var v := 7.0 - i * 1.25
			var q := flat(u + 0.0012 * sin(i * 1.7), v)
			var y: float = W.height_at(q.x, q.y)
			var top := 0.95 - 0.018 * i + 0.16 * sin(i * 2.7 + g)
			if y > top - 0.15:
				continue
			for s in 2:
				var p: Vector3 = Vector3(q.x, 0, q.y) + Vector3(along.x, 0, along.y) * (0.34 * s - 0.17 + k.jitter(-0.05, 0.05))
				var h: float = top + k.jitter(-0.16, 0.12)
				k.lathe(Vector3(p.x, maxf(y, -2.6) - 0.3, p.z), PackedVector2Array([Vector2(0.15, 0.0), Vector2(0.15, h - maxf(y, -2.6) + 0.25), Vector2(0.11, h - maxf(y, -2.6) + 0.33), Vector2(0.004, h - maxf(y, -2.6) + 0.34)]), Color("8f887d").lightened(k.jitter(-0.04, 0.10)), 7, F.WOOD)


func near() -> void:
	measure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	wrack(rng, 700, 16.0)
	var k = part("dune", {"to": 260.0})
	for f in 5:                                              # brushwood fences across the foot of the dune
		var u0 := -0.62 + 0.25 * f
		var last := Vector3.ZERO
		for i in 15:
			var p := beach(u0 + 0.0125 * i, 26.0 + 2.6 * sin(f * 2.0) + 0.9 * sin(i * 0.6 + f))
			if i % 2 == 0:
				k.beam(p - U_ * 0.3, p + U_ * (1.02 + 0.08 * sin(i * 1.0)), 0.065, F.DRIFT.darkened(0.16), F.WOOD)
			if i:
				for j in 16:
					var c := last.lerp(p, (j + 0.5) / 16.0)
					c.y = ground(c.x, c.z)
					k.beam(c - U_ * 0.05, c + Vector3(k.jitter(-0.12, 0.12), k.jitter(0.62, 0.98), k.jitter(-0.12, 0.12)), 0.022, Color("8a7458").lightened(k.jitter(-0.1, 0.12)), F.STRAW)
				k.beam(last + U_ * 0.42, p + U_ * 0.42, 0.034, F.ROPE_PALE.darkened(0.25), F.STRAW)
			last = p
	var rack := beach(0.13, 19.0)                            # the amber fishers' long nets, leaning on their rack
	var b := F.basis(seaward() + 0.2)
	for x in [-1.3, 1.3]:
		k.limb(rack + b * Vector3(x, -0.3, 0.3), rack + b * Vector3(x, 0.9, 0.0), rack + b * Vector3(x, 1.75, -0.08), 0.07, 0.055, 7, F.DRIFT)
	k.limb(rack + b * Vector3(-1.6, 1.62, -0.06), rack + b * Vector3(0, 1.66, -0.06), rack + b * Vector3(1.6, 1.60, -0.06), 0.05, 0.045, 7, F.DRIFT.lightened(0.05))
	for i in 3:
		var x := -0.85 + 0.85 * i
		var foot := rack + b * Vector3(x, 0.0, 1.1)
		foot.y = ground(foot.x, foot.z)
		var head := rack + b * Vector3(x + 0.1, 2.9 + 0.15 * (i % 2), -0.75)
		k.beam(foot, head, 0.045, F.PALE_WOOD, F.WOOD)
		k.hoop(head + b * Vector3(0, 0.34, -0.10), 0.36, 0.022, F.IRON, b * Basis(Vector3.RIGHT, PI * 0.5 - 0.28), 16)
		for q in 9:
			var a := TAU * q / 9.0
			var rim := head + b * (Vector3(cos(a) * 0.35, 0.34 + sin(a) * 0.34, -0.10))
			k.beam(rim, head + b * Vector3(0.0, 0.05, -0.85), 0.010, F.ROPE_PALE, F.STRAW)
	var basket := rack + b * Vector3(2.2, 0.0, 0.4)
	basket.y = ground(basket.x, basket.z)
	k.lathe(basket, PackedVector2Array([Vector2(0.30, -0.02), Vector2(0.40, 0.36), Vector2(0.42, 0.40), Vector2(0.36, 0.38), Vector2(0.28, 0.12), Vector2(0.004, 0.10)]), Color("b98f56"), 16, F.STRAW)
	F.bench(k, beach(-0.03, 23.5), seaward() - 0.1, 1.9)
	var g = part("glints", {"to": 130.0, "shadow": false})   # what the low sun finds: gold is amber, white is only wet stone
	for i in FALSE.size():
		g.bead(beach(FALSE[i][0], FALSE[i][1], 0.05), 0.030, 0.040, Color("f4fbff"), 6, i * 1.9)
	for i in PIECES.size():
		g = part("gold%d" % i, {"to": 150.0, "shadow": false})
		g.bead(Vector3.ZERO, 0.050, 0.070, Color("ffa62e"), 6, i * 1.3 + 0.6)
		g = part("amber%d" % i, {"to": 90.0})
		var faces: PackedVector3Array = F.crag(g, Vector3.ZERO, Vector3(0.24, 0.15, 0.19), 0.0, AMBER, 300 + i, -1000.0, 2)
		for j in g._uvs.size():
			g._uvs[j] = Vector2(F.PAINTED, 0.0)
		_inside(g, str(PIECES[i][2]), faces.size())


## What each piece holds, standing in a small polished window on its top.
func _inside(k, what: String, _n: int) -> void:
	var top := Vector3(0.0, 0.128, 0.03)
	var dark := Color("3b1f12")
	match what:
		"ant":
			for j in 3:
				k.bead(top + Vector3(0.0, 0.006, -0.030 + 0.028 * j), 0.013, 0.012, dark)
			for x in [-1.0, 1.0]:
				for j in 3:
					k.beam(top + Vector3(0, 0.006, -0.012 + 0.012 * j), top + Vector3(x * 0.038, 0.0, -0.030 + 0.026 * j), 0.004, dark)
		"fern":
			k.beam(top + Vector3(-0.055, 0.004, -0.02), top + Vector3(0.055, 0.004, 0.02), 0.005, dark)
			for j in 8:
				for x in [-1.0, 1.0]:
					var p := top + Vector3(-0.045 + 0.012 * j, 0.004, -0.016 + 0.0045 * j)
					k.beam(p, p + Vector3(0.010, 0.0, x * (0.026 - 0.0024 * j)), 0.006, Color("4c3a17"))
		"air":
			k.bead(top + Vector3(0.01, 0.004, 0.0), 0.026, 0.020, Color("fff1c4"), F.PAINTED)
			k.bead(top + Vector3(-0.034, 0.002, 0.018), 0.010, 0.008, Color("fff1c4"), F.PAINTED)
		_:
			k.bead(top + Vector3(0.0, -0.010, 0.0), 0.06, 0.02, Color("ffd36a"), 2)


func _found() -> Array:
	var st := state()
	if not (st.get("found") is Array):
		st["found"] = []
	return st["found"]


func wake() -> void:
	measure()
	for g in 4:                                              # the groynes: one long wall each, stepping down with their piles
		var u := -0.62 + 0.36 * g
		for i in range(0, 28, 7):
			var q := flat(u, 7.0 - (i + 3.0) * 1.25)
			var top := 0.86 - 0.018 * (i + 3)
			solid_box(Transform3D(F.basis(seaward()), Vector3(q.x, top - 1.5, q.y)), Vector3(0.62, 3.0, 8.9))
	var rack := beach(0.13, 19.0)
	solid_box(Transform3D(F.basis(seaward() + 0.2), rack + U_ * 0.8), Vector3(3.0, 1.7, 0.2))
	for i in PIECES.size():
		var p := beach(PIECES[i][0], PIECES[i][1])
		_rise[i] = 1.0 if _found().has(i) else 0.0
		hotspot(p + U_ * 0.2, 1.7, "regions.amber_cove.look", _look.bind(i), func(): return _rise[i] > 0.9)
	hotspot(beach(0.13, 19.0, 0.8), 2.2, "regions.amber_cove.ask", func(): say("hint"))
	_away = _cast
	G.on("spell:cast", _away)
	guests("gulls", PackedVector2Array([flat(-0.26, -6.0), flat(0.46, -4.0)]), 5.5, 19.0)


func sleep() -> void:
	if _away.is_valid():
		G.off("spell:cast", _away)


func begin() -> void:
	for i in PIECES.size():
		_rise[i] = 1.0 if _found().has(i) else 0.0


## How low the sun is: 1 in the last and the first light, 0 high in the day or at night.
func _low() -> float:
	var sky = G.sys("sky")
	if sky == null:
		return 0.0
	var y: float = sky.sun_dir.y
	return smoothstep(-0.10, 0.02, y) * (1.0 - smoothstep(0.30, 0.46, y)) * clampf(float(sky.weather.sunlight) * 1.4, 0.25, 1.0)


func _cast(e) -> void:
	var wind := cast_of(e, "wind")
	if wind.is_empty():
		return
	for i in PIECES.size():
		if _rise[i] > 0.0:
			continue
		var p := beach(PIECES[i][0], PIECES[i][1])
		var gap := Vector2(p.x - wind.from.x, p.z - wind.from.z)
		if gap.length() > BLOW * (1.5 if wind.big else 1.0) or (gap.length() > 1.6 and gap.normalized().dot(wind.to) < 0.55):
			continue
		_rise[i] = 0.01
		sound("crystal_chime", p, 0.5, 0.8 + 0.1 * i, 0.5)
		return


func _look(i: int) -> void:
	var f := _found()
	say(str(PIECES[i][2]))
	var P = G.sys("player")
	if P:
		P.act("kneel")
	if f.has(i):
		return
	f.append(i)
	if f.size() == PIECES.size():
		say("done", {}, 6.5)
		done()


func tick(dt: float, her: Vector3) -> void:
	_t += dt
	if her.distance_squared_to(beach(0.08, 10.0)) > 190.0 * 190.0:
		return
	var seen := _low()
	var white: Node3D = near_root.get_node_or_null("glints")
	if white:
		white.visible = seen > 0.05
	for i in PIECES.size():
		if _rise[i] > 0.0 and _rise[i] < 1.0:
			_rise[i] = minf(1.0, _rise[i] + dt * 0.7)
		var p := beach(PIECES[i][0], PIECES[i][1])
		var gold: Node3D = near_root.get_node_or_null("gold%d" % i)
		if gold:
			gold.visible = seen > 0.05 and _rise[i] < 0.5
			gold.position = p + U_ * 0.06
		var piece: Node3D = near_root.get_node_or_null("amber%d" % i)
		if piece:
			piece.visible = _rise[i] > 0.0
			piece.transform = Transform3D(lie(p, i * 1.7 + 0.5), p + U_ * lerpf(-0.18, 0.09, smoothstep(0.0, 1.0, _rise[i])))
