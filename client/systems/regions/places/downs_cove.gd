extends "res://systems/regions/shore.gd"
## Coloured Sands, below the painted downs: rain carries five colours down from the hills and leaves them in five fans on
## the beach. There is a plank on two casks with bottles on it, and an empty one: what she pours in stays as she poured it.
## Learnt from Alum Bay on the Isle of Wight, whose sands have been filled into bottles since the 1860s.

const F := Forms
const U_ := Vector3.UP
const SANDS := [["red", Color("b9553a"), -0.36, 15.0], ["gold", Color("e2a93f"), -0.23, 19.5], ["white", Color("f1e6d2"), -0.10, 21.0], ["green", Color("8ba084"), 0.17, 20.5], ["violet", Color("8f6da3"), 0.30, 16.5]]
const TABLE := Vector2(0.035, 14.0)
const FULL := 7

var _t := 0.0
var _tab := Transform3D()
var _pour := -1.0
var _sand: ShaderMaterial


func _layers() -> Array:
	var st := state()
	if not (st.get("layers") is Array):
		st["layers"] = []
	return st["layers"]


func _shelf() -> Array:
	var st := state()
	if not (st.get("shelf") is Array):
		st["shelf"] = []
	return st["shelf"]


func _seat() -> void:
	measure()
	var p := beach(TABLE.x, TABLE.y)
	_tab = Transform3D(F.basis(landward()), p)


func make_materials() -> void:
	_sand = ShaderMaterial.new()
	_sand.shader = preload("res://render/soft_sand.gdshader")


## Five heaps where the coloured sands come down, low as loose sand lies, each running out towards the sea.
func far() -> void:
	measure()
	var k = part("fans", {"to": 1000.0, "finish": _sand, "shadow": false})
	for i in SANDS.size():
		var at := beach(SANDS[i][2], SANDS[i][3])
		var col: Color = SANDS[i][1]
		var n := 60
		var rs := [0.0, 0.35, 0.75, 1.2, 1.75, 2.4, 3.1, 4.0, 5.2]
		var hs := [0.80, 0.74, 0.60, 0.42, 0.25, 0.13, 0.06, 0.022, 0.012]
		var pts := []
		for j in rs.size():
			var ring := PackedVector3Array()
			for q in n:
				var a := TAU * q / n
				var sea := maxf(0.0, cos(a - seaward()))
				var r: float = rs[j]
				var far_ := smoothstep(1.0, 8.0, float(j))
				r *= 1.0 + far_ * (0.16 * sin(a * 3.0 + i * 1.7) + 0.10 * sin(a * 5.0 + i * 2.9) + 0.06 * sin(a * 8.0 + i))
				r *= 1.0 + sea * sea * far_ * (0.85 + 0.28 * sin(a * 9.0 + i * 1.3))   # it runs out to sea
				var x := at.x + sin(a) * r
				var z := at.z + cos(a) * r
				var up: float = float(hs[j]) * (1.0 + 0.10 * sin(a * 4.0 + j * 0.7 + i)) + 0.012
				ring.append(Vector3(x, ground(x, z) + up, z))
			pts.append(ring)
		var first: int = k._p.size()
		for j in rs.size():
			for q in n:
				var next: Vector3 = pts[mini(j + 1, rs.size() - 1)][q]
				var last: Vector3 = pts[maxi(j - 1, 0)][q]
				var nn := (pts[j][(q + 1) % n] - pts[j][(q + n - 1) % n] as Vector3).cross(next - last)
				nn = U_ if nn.length_squared() < 1e-9 else nn.normalized()
				if nn.y < 0.0:
					nn = -nn
				var tone := 0.98 + 0.04 * sin(q * 0.42 + j * 0.8 + i)
				k.point(pts[j][q], nn, Color(col.r * tone, col.g * tone, col.b * tone, 1.0 - smoothstep(2.6, 8.0, float(j))), 0, 0.0)
				if j:
					var w := (q + 1) % n
					var a0 := first + (j - 1) * n + q
					var b0 := first + (j - 1) * n + w
					var c0 := first + j * n + w
					var d0 := first + j * n + q
					k._tri.append_array(PackedInt32Array([a0, b0, c0, a0, c0, d0]))


func near() -> void:
	_seat()
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	wrack(rng, 520, 14.0)
	var k = part("stall", {"to": 240.0})
	for x in [-1.05, 1.05]:                                  # a plank on two casks, a slate roof of driftwood over it
		k.lathe(_tab * Vector3(x, 0, 0), PackedVector2Array([Vector2(0.29, -0.15), Vector2(0.36, 0.36), Vector2(0.31, 0.82), Vector2(0.004, 0.83)]), F.OAK.lightened(0.08), 14, F.WOOD)
		for y in [0.14, 0.62]:
			k.hoop(_tab * Vector3(x, y, 0), 0.345, 0.018, F.IRON, Basis(), 14)
	k.block(_tab * Vector3(0, 0.87, 0), Vector3(3.0, 0.07, 0.62), F.PALE_WOOD, _tab.basis, F.WOOD)
	for x in [-1.62, 1.62]:
		for z in [-0.75, 0.75]:
			k.limb(_tab * Vector3(x, -0.5, z), _tab * Vector3(x * 1.01, 1.2, z), _tab * Vector3(x * 0.99, 2.45 if z > 0 else 2.15, z), 0.06, 0.05, 7, F.DRIFT)
	for i in 13:
		var x := lerpf(-1.95, 1.95, i / 12.0)
		k.beam(_tab * Vector3(x, 2.56, 1.0), _tab * Vector3(x + 0.03 * (i % 3 - 1), 2.14, -1.05), 0.045, F.DRIFT.darkened(0.05 * (i % 3)), F.WOOD, 0.30)
	for i in 5:                                              # little flags in the five colours along its edge
		var p := _tab * Vector3(-1.3 + 0.65 * i, 2.44, 1.02)
		k.face(p, p + _tab.basis.x * 0.36, p + _tab.basis.x * 0.18 - U_ * 0.42, p + _tab.basis.x * 0.18 - U_ * 0.42, SANDS[i][1].lightened(0.06), 1, 0.0, 0.25)
	var old := [[0, 0, 2, 1, 4, 4, 3], [2, 1, 2, 1, 2, 1, 2], [4, 3, 3, 0, 1, 1, 2]]
	for i in 3:                                              # what others have made
		_bottle(k, _tab * Transform3D(Basis(U_, i * 1.2), Vector3(-1.32 + 0.27 * i, 0.905, -0.12 + 0.08 * (i % 2))), old[i], 0.86 + 0.12 * (i % 2), true)
	for i in 4:                                              # scoops and a funnel
		k.lathe(_tab * Vector3(0.80 + 0.15 * i, 0.915, 0.14 - 0.06 * (i % 2)), PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.062, 0.035), Vector2(0.05, 0.032), Vector2(0.004, 0.012)]), SHELLS[i], 9, F.WORN)
	F.bench(k, beach(-0.03, 11.0), landward() + 0.3, 1.7)


## A square-shouldered bottle with its layers of sand, each a little uneven.
func _bottle(k, xf: Transform3D, layers: Array, s: float, corked: bool) -> void:
	var y := 0.012
	for i in layers.size():
		var h := 0.034 + 0.010 * sin(i * 2.7 + layers[i])
		var col: Color = SANDS[clampi(int(layers[i]), 0, SANDS.size() - 1)][1]
		k.lathe(xf * (Vector3(0, y, 0) * s), F._scaled([Vector2(0.066, 0.0), Vector2(0.066, h), Vector2(0.004, h + 0.006)], s), col, 14, F.WORN, xf.basis * Basis(Vector3.BACK, 0.07 * sin(i * 1.9)))
		y += h
	k.lathe(xf * Vector3.ZERO, F._scaled([Vector2(0.055, 0.0), Vector2(0.071, 0.012)], s), Color("9fc7bf"), 14, 4, xf.basis)
	k.lathe(xf * (Vector3(0, 0.275, 0) * s), F._scaled([Vector2(0.071, 0.0), Vector2(0.066, 0.022), Vector2(0.028, 0.046), Vector2(0.025, 0.095), Vector2(0.032, 0.100), Vector2(0.030, 0.112)], s), Color("9fc7bf"), 14, 4, xf.basis)
	for i in 4:                                              # the light standing in the glass
		var a := i * PI * 0.5 + 0.4
		k.beam(xf * (Vector3(sin(a) * 0.070, 0.012, cos(a) * 0.070) * s), xf * (Vector3(sin(a) * 0.070, 0.278, cos(a) * 0.070) * s), 0.005 * s, Color("e6fbf6"), 4)
	if corked:
		k.lathe(xf * (Vector3(0, 0.378, 0) * s), F._scaled([Vector2(0.024, 0.0), Vector2(0.027, 0.035), Vector2(0.004, 0.037)], s), Color("b98d5a"), 9, F.STRAW, xf.basis)


func wake() -> void:
	_seat()
	for x in [-1.05, 1.05]:
		solid_cylinder(_tab * Vector3(x, 0, 0), 0.36, 0.9)
	solid_box(_tab * Transform3D(Basis(), Vector3(0, 0.80, 0)), Vector3(3.0, 0.2, 0.62))
	for i in SANDS.size():
		hotspot(beach(SANDS[i][2], SANDS[i][3] - 1.6, 0.6), 2.4, "regions.downs_cove.pour_" + str(SANDS[i][0]), _add.bind(i), func(): return _layers().size() < FULL)
	hotspot(_tab * Vector3(0.18, 1.1, 0.2), 2.0, "regions.downs_cove.cork", _cork, func(): return _layers().size() >= FULL)
	hotspot(_tab * Vector3(0.18, 1.1, 0.2), 2.0, "regions.downs_cove.look", _look, func(): return _layers().size() < FULL)
	for name_ in ["hers", "kept"]:
		var mi := MeshInstance3D.new()
		mi.name = name_
		mi.material_override = _finish("paint")
		mi.visibility_range_end = 70.0
		near_root.add_child(mi)
	guests("gulls", PackedVector2Array([flat(0.4, 5.0), flat(-0.5, 4.0)]), 5.5, 19.0)


func begin() -> void:
	if near_root:
		_show()


func _show() -> void:
	var hers: MeshInstance3D = near_root.get_node_or_null("hers")
	var kept: MeshInstance3D = near_root.get_node_or_null("kept")
	if hers == null or kept == null:
		return
	var k = Kit.new()
	_bottle(k, _tab * Transform3D(Basis(), Vector3(0.18, 0.905, 0.08)), _layers(), 1.0, false)
	hers.mesh = k.build()
	k = Kit.new()
	var shelf := _shelf()
	for i in shelf.size():
		_bottle(k, _tab * Transform3D(Basis(U_, i * 0.9), Vector3(-0.46 + 0.17 * i - (0.0 if i < 3 else -0.34), 0.905, -0.16)), shelf[i], 0.80, true)
	kept.mesh = k.build() if not shelf.is_empty() else null


func _add(i: int) -> void:
	var l := _layers()
	if l.size() >= FULL:
		return
	l.append(i)
	var P = G.sys("player")
	if P:
		P.act("pickup")
	sound("throw", beach(SANDS[i][2], SANDS[i][3]), 0.25, 0.6)
	say("full" if l.size() == FULL else "layer", {"n": l.size(), "all": FULL})
	_show()


func _look() -> void:
	say("bottle" if _layers().size() else "bare", {"n": _layers().size()})


func _cork() -> void:
	var l := _layers()
	var kinds := {}
	for i in l:
		kinds[int(i)] = true
	var turns := 0
	for i in range(1, l.size()):
		if l[i] != l[i - 1]:
			turns += 1
	_shelf().append(l.duplicate())
	if _shelf().size() > 5:
		_shelf().pop_front()
	state()["layers"] = []
	sound("ui_chime", _tab * Vector3(0.18, 1.0, 0.0), 0.5)
	say("one" if kinds.size() == 1 else ("all" if kinds.size() == 5 else ("still" if turns <= 2 else "done")))
	done()
	_show()


func tick(dt: float, _her: Vector3) -> void:
	_t += dt
