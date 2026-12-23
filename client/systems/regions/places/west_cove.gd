extends "res://systems/regions/shore.gd"
## Glass Cove, on the west coast: the bottle works on its headland closed a hundred years ago and threw its broken ware into
## the sea, which has given it back a grain at a time ever since. Someone set a window frame of driftwood on the sand and
## never found the panes. With the six in place the evening sun lays them out in colours at the foot of it.
## Learnt from Seaham in County Durham (sea glass from the old bottle works) and the glass cone at Catcliffe.

const F := Forms
const WINDOW := Vector2(0.06, 10.5)
const PANES := [["aqua", Color("4fc4bd"), -0.52, 3.4], ["amber", Color("e58a24"), 0.52, 4.6], ["blue", Color("2f5fd0"), -0.24, 14.2],
	["rose", Color("e0597f"), 0.30, 3.0], ["green", Color("3f9d4a"), -0.40, 11.4], ["violet", Color("8458c6"), 0.44, 15.6]]
const CONE := Vector2(0.60, 58.0)
const BRICK := Color("a98573")
const WIDE := 0.56
const HIGH := 0.60

var frame := Transform3D()
var _t := 0.0
var _wait := 0.0
var _patch: ArrayMesh
var _glass: ShaderMaterial
var _light: ShaderMaterial


func make_materials() -> void:
	_glass = ShaderMaterial.new()
	_glass.shader = preload("res://render/sea_glass.gdshader")
	_light = ShaderMaterial.new()
	_light.shader = preload("res://render/light_patch.gdshader")


func far() -> void:
	measure()
	var k = part("cone", {"to": 2400.0})
	var at := beach(CONE.x, CONE.y)
	var n := 40
	var prof := [Vector2(5.6, -2.5), Vector2(5.5, 0.0), Vector2(5.35, 1.4), Vector2(4.95, 3.4), Vector2(4.35, 6.0), Vector2(3.55, 9.0), Vector2(2.75, 11.8), Vector2(2.15, 14.2), Vector2(1.95, 15.8), Vector2(2.12, 16.0), Vector2(2.12, 16.5)]
	for side in 2:                                           # its outer and its inner face
		var last := PackedVector3Array()
		for j in prof.size():
			var ring := PackedVector3Array()
			for i in n:
				var a := TAU * i / n
				# the seaward shoulder has come down
				var gone := smoothstep(0.15, 0.95, cos(a - seaward() - 0.5)) * 9.2 + 0.35 * sin(a * 5.0) + 0.25 * sin(a * 11.0)
				var top := 16.5 - maxf(gone, 0.0)
				var y := minf(prof[j].y, top)
				var r: float = _radius(prof, y) - (0.55 if side else 0.0)
				ring.append(at + Vector3(sin(a) * r, y, cos(a) * r))
			if j:
				for i in n:
					var q := (i + 1) % n
					if ring[i].is_equal_approx(last[i]) and ring[q].is_equal_approx(last[q]):
						continue
					var col := BRICK.lerp(Color("b79a80"), 0.5 + 0.5 * sin(j * 1.9 + i * 0.7)).lightened(0.05 * sin(i * 1.3))
					col = col.lerp(Color("5d4c4b"), 0.55 * smoothstep(7.0, 15.0, prof[j].y))   # a century of smoke
					if side:
						k.face(ring[q], ring[i], last[i], last[q], col.darkened(0.25), F.COURSES)
					else:
						k.face(last[q], last[i], ring[i], ring[q], col, F.COURSES)
			last = ring
	for i in 7:                                              # low arches round its foot, one of them the way in
		var a := seaward() + 2.6 + i * 0.62
		var b := F.basis(a)
		var p := at + b * Vector3(0, 0, 5.32)
		var tall := 2.5 if i == 3 else 1.5
		k.block(p + U_ * (tall * 0.5 - 0.1), Vector3(1.25, tall, 0.34), Color("241a22"), b)
		for s in 9:
			var t := PI * s / 8.0
			k.block(p + b * Vector3(cos(t) * 0.76, tall - 0.12 + sin(t) * 0.52, 0.08), Vector3(0.26, 0.34, 0.42), F.SLATE_STONE.lightened(0.05 * (s % 2)), b * Basis(Vector3.BACK, t - PI * 0.5), F.WORN)
	for y in [3.4, 9.0]:
		k.hoop(at + U_ * y, _radius(prof, y) + 0.05, 0.10, F.IRON, Basis(), 40)
	for i in 34:                                             # what fell lies where it fell
		var a: float = seaward() + 0.5 + k.jitter(-0.75, 0.75)
		var d: float = k.jitter(5.4, 11.0)
		var x := at.x + sin(a) * d
		var z := at.z + cos(a) * d
		k.block(Vector3(x, ground(x, z) + 0.08, z), Vector3(k.jitter(0.4, 1.3), k.jitter(0.25, 0.55), k.jitter(0.35, 0.7)), BRICK.darkened(k.jitter(-0.05, 0.16)), Basis(U_, k.jitter(0.0, TAU)) * Basis(Vector3.RIGHT, k.jitter(-0.4, 0.4)), F.COURSES)
	for i in 6:
		var a := seaward() + 2.2 + i * 0.75
		k.ivy(at + Vector3(sin(a) * 4.9, 4.4 + 1.1 * (i % 3), cos(a) * 4.9), 3.4 + 0.7 * (i % 2), i + 5, Vector3(sin(a), 0, cos(a)))


const U_ := Vector3.UP


func _radius(prof: Array, y: float) -> float:
	for j in range(1, prof.size()):
		if y <= prof[j].y:
			return lerpf(prof[j - 1].x, prof[j].x, clampf((y - prof[j - 1].y) / maxf(prof[j].y - prof[j - 1].y, 0.001), 0.0, 1.0))
	return prof[-1].x


func _seat() -> void:
	measure()
	var p := beach(WINDOW.x, WINDOW.y)
	frame = Transform3D(F.basis(seaward()), p)


## The middle of pane i in the frame's own space.
func _pane(i: int) -> Vector3:
	return Vector3((0.5 if i % 2 else -0.5) * (WIDE + 0.09), 0.86 + (i / 2) * (HIGH + 0.09), 0.0)


func near() -> void:
	_seat()
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	wrack(rng, 480, 15.0)
	var grains := {}
	var rows := []
	for i in 6:
		rows.append(PackedFloat32Array())
	for i in (420 if not low else 160):                      # the beach glitters with what is still too small to use
		var u := rng.randf_range(-0.72, 0.72)
		var v := (15.0 if rng.randf() < 0.35 else 3.2) + rng.randfn(0.0, 1.3) + sin(u * 11.0) * 0.8
		var p := beach(u, v, 0.012)
		if p.y > 0.05:
			rows[rng.randi() % 6].append_array(row_of(Transform3D(lie(p, rng.randf() * TAU, 0.9).scaled_local(Vector3.ONE * rng.randf_range(0.6, 1.7)), p)))
	for i in 6:
		sow("grain%d" % i, _grain(PANES[i][1], i), rows[i], {"to": 46.0, "cell": 60.0, "shadow": false})
	var k = part("frame", {"to": 260.0})
	var tall := 0.86 + 2.5 * (HIGH + 0.09)
	for x in [-1.0, 1.0]:                                    # two posts, three rails, a mullion: driftwood, lashed
		k.limb(frame * Vector3(x * (WIDE + 0.12), -0.7, 0.0), frame * Vector3(x * (WIDE + 0.17), 1.2, 0.03), frame * Vector3(x * (WIDE + 0.13), tall + 0.24, 0.0), 0.105, 0.075, 9, F.DRIFT)
	for j in 4:
		var y := 0.86 - 0.5 * (HIGH + 0.09) + j * (HIGH + 0.09)
		k.limb(frame * Vector3(-WIDE - 0.36, y - 0.02, 0.02), frame * Vector3(0.0, y + 0.02, 0.0), frame * Vector3(WIDE + 0.38, y + 0.01, 0.02), 0.045, 0.040, 7, F.DRIFT.darkened(0.06 * (j % 2)))
		for x in [-1.0, 0.0, 1.0]:
			k.bead(frame * Vector3(x * (WIDE + 0.12), y, 0.0), 0.082, 0.075, F.ROPE_PALE.darkened(0.08), F.STRAW)
	var arch := PackedVector3Array()
	for i in 13:
		var a := PI * i / 12.0
		arch.append(frame * Vector3(-cos(a) * (WIDE + 0.13), tall + 0.20 + sin(a) * 0.46 + 0.03 * sin(i * 1.7), 0.02 * sin(i * 2.3)))
	k.cord(arch, 0.062, F.DRIFT.lightened(0.04), F.WOOD, 8)
	for i in 7:                                              # shells hung in it
		var x := lerpf(-0.42, 0.42, i / 6.0)
		var top := frame * Vector3(x, tall + 0.18 + sqrt(maxf(0.0, 1.0 - pow(x / (WIDE + 0.13), 2.0))) * 0.44, 0.0)
		var long := 0.22 + 0.10 * (i % 3)
		k.beam(top, top - U_ * long, 0.008, F.ROPE_PALE)
		k.lathe(top - U_ * (long + 0.07), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.045, 0.03), Vector2(0.030, 0.075), Vector2(0.004, 0.09)]), SHELLS[i % 5], 8, F.WORN)
	k.limb(frame * Vector3(0.0, 0.5, 0.0), frame * Vector3(0.015, 1.4, 0.0), frame * Vector3(-0.01, tall + 0.1, 0.0), 0.040, 0.034, 7, F.DRIFT.lightened(0.05))
	for i in 11:                                             # stones that keep it upright
		var x := (-1.0 if i % 2 else 1.0) * (WIDE + 0.12) + rng.randf_range(-0.34, 0.34)
		var p := frame * Vector3(x, 0.0, rng.randf_range(-0.36, 0.36))
		p.y = ground(p.x, p.z) + 0.06
		F.crag(k, p, Vector3(rng.randf_range(0.16, 0.30), 0.14, rng.randf_range(0.14, 0.24)), rng.randf() * TAU, STONES[i % 5], i, -1000.0, 1)
	F.bench(k, beach(WINDOW.x + 0.075, WINDOW.y + 8.0), seaward() + 0.18, 1.9)
	F.drift(k, beach(-0.13, 13.0, 0.24), beach(-0.075, 15.5, 0.30), 0.30, 12)
	for i in 6:                                              # the six panes, on the sand and in the frame
		k = part("found%d" % i, {"to": 70.0, "finish": _glass, "shadow": false})
		_slab(k, Transform3D(), PANES[i][1], 0.46, 0.50, i)
		k = part("pane%d" % i, {"to": 200.0, "finish": _glass, "shadow": false})
		_slab(k, frame * Transform3D(Basis(), _pane(i)), PANES[i][1], WIDE, HIGH, i)
	k = part("glint", {"to": 160.0, "shadow": false})
	k.bead(Vector3.ZERO, 0.05, 0.09, Color("fff6d8"), 6)


func _grain(col: Color, seed: int) -> ArrayMesh:
	var k = Kit.new()
	F.crag(k, Vector3.ZERO, Vector3(0.032, 0.014, 0.024), 0.0, col, seed, -1000.0, 1)
	for i in k._uvs.size():
		k._uvs[i].x = F.PAINTED
	return k.build()


func _slab(k, xf: Transform3D, col: Color, wide: float, high: float, seed: int) -> void:
	var out := 9
	var mid := xf * Vector3(0, 0, 0.012)
	var n := xf.basis.z
	var c := Color(col.r, col.g, col.b, 0.72)
	for i in out:                                            # a worn piece: a polygon near the opening's shape
		var a := TAU * i / out
		var b := TAU * (i + 1) / out
		var f: int = k._p.size()
		for q in [[0.0, 0.0], [a, 1.0], [b, 1.0]]:
			var e: float = q[1]
			var w := 1.0 / maxf(absf(cos(q[0])), absf(sin(q[0])))
			var r := e * minf(w, 1.24) * (0.97 + 0.03 * sin(q[0] * 3.0 + seed))
			var p := Vector3(cos(q[0]) * wide * 0.5 * r, sin(q[0]) * high * 0.5 * r, 0.0)
			k.point(xf * p, n, c, 0, 0.0)
			k._uvs[-1] = Vector2(p.x / wide + 0.5, p.y / high + 0.5)
			k._colors[-1].a = c.a
		k._tri.append_array(PackedInt32Array([f, f + 2, f + 1]))


func _fitted() -> Array:
	var st := state()
	if not (st.get("set") is Array):
		st["set"] = []
		st["got"] = []
	return st["set"]


func wake() -> void:
	_seat()
	solid_box(frame * Transform3D(Basis(), Vector3(0, 1.4, 0)), Vector3(1.5, 2.8, 0.16))
	var at := beach(CONE.x, CONE.y)
	solid_cylinder(at - U_, 5.3, 9.0)
	_fitted()
	for i in 6:
		var p := beach(PANES[i][2], PANES[i][3])
		hotspot(p + U_ * 0.2, 1.6, "regions.west_cove.take", _take.bind(i), func(): return not _fitted().has(i) and not state().got.has(i))
	hotspot(frame * Vector3(0, 1.1, 0), 2.6, "regions.west_cove.set", _fit, func(): return not state().got.is_empty())
	hotspot(frame * Vector3(0, 1.1, 0), 2.6, "regions.west_cove.look", _look, func(): return state().got.is_empty())
	var mi := MeshInstance3D.new()
	mi.name = "light"
	_patch = ArrayMesh.new()
	mi.mesh = _patch
	mi.material_override = _light
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(frame.origin - Vector3(40, 4, 40), Vector3(80, 12, 80))
	near_root.add_child(mi)
	guests("gulls", PackedVector2Array([flat(0.4, 8.0), flat(-0.6, 4.0)]), 5.5, 19.0)


func begin() -> void:
	if near_root == null:
		return
	_wait = 0.0
	_show()


func _show() -> void:
	var done_ := _fitted()
	for i in 6:
		var here: Node3D = near_root.get_node_or_null("found%d" % i)
		var there: Node3D = near_root.get_node_or_null("pane%d" % i)
		if there:
			there.visible = done_.has(i)
		if here:
			here.visible = not done_.has(i) and not state().got.has(i)
			var p := beach(PANES[i][2], PANES[i][3])
			var b := lie(p, i * 1.9)
			here.transform = Transform3D(b * Basis(Vector3.RIGHT, -1.15), p + b.y * 0.10)


func _take(i: int) -> void:
	state().got.append(i)
	var P = G.sys("player")
	if P:
		P.act("pickup")
	sound("crystal_chime", beach(PANES[i][2], PANES[i][3]), 0.45, 0.9 + 0.07 * i)
	say("took_" + str(PANES[i][0]))
	_show()


func _fit() -> void:
	var st := state()
	for i in st.got:
		_fitted().append(i)
	st.got = []
	var P = G.sys("player")
	if P:
		P.act("interact")
	sound("crystal_chime", frame * Vector3(0, 1.4, 0), 0.6, 1.25)
	_wait = 0.0
	_show()
	var n := _fitted().size()
	say("set" if n < 6 else "done", {"n": n})
	if n >= 6:
		done()


func _look() -> void:
	var n := _fitted().size()
	say("empty" if n == 0 else ("some" if n < 6 else ("evening" if _sun().y > 0.02 and _behind() > 0.2 else "whole")), {"n": 6 - n})


func _sun() -> Vector3:
	var sky = G.sys("sky")
	return sky.sun_dir if sky else Vector3(-0.8, 0.4, 0.3)


## How squarely the sun stands on the seaward side of the window.
func _behind() -> float:
	return _sun().dot(frame.basis.z)


func tick(dt: float, her: Vector3) -> void:
	_t += dt
	var glint: Node3D = near_root.get_node_or_null("glint")
	if glint:                                                # one at a time, the pieces not yet found catch the light
		var i := int(_t / 2.6) % 6
		glint.visible = not _fitted().has(i) and not state().got.has(i)
		glint.position = beach(PANES[i][2], PANES[i][3], 0.30)
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 0.5
	_patch.clear_surfaces()
	var sun := _sun()
	if _behind() < 0.12 or sun.y < 0.045 or sun.y > 0.75 or _fitted().is_empty() or her.distance_squared_to(frame.origin) > 90.0 * 90.0:
		return
	var p := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tri := PackedInt32Array()
	var steps := 5
	for i: int in _fitted():
		var first := p.size()
		var col: Color = PANES[i][1].srgb_to_linear()
		col.a = 0.85 * smoothstep(0.045, 0.12, sun.y) * smoothstep(0.12, 0.4, _behind())
		for a in steps + 1:
			for b in steps + 1:
				var u := float(a) / steps
				var v := float(b) / steps
				var from := frame * (_pane(i) + Vector3((u - 0.5) * WIDE, (v - 0.5) * HIGH, 0.0))
				var s := (from.y - frame.origin.y) / sun.y
				for turn in 3:
					var x := from.x - sun.x * s
					var z := from.z - sun.z * s
					s = maxf(0.0, (from.y - W.height_at(x, z) - 0.03) / sun.y)
				s = minf(s, 34.0)
				var q := from - sun * s
				p.append(q)
				c.append(col)
				uv.append(Vector2(u, v))
				uv2.append(Vector2(s, 0.0))
		for a in steps:
			for b in steps:
				var f := first + a * (steps + 1) + b
				tri.append_array(PackedInt32Array([f, f + 1, f + steps + 1, f + 1, f + steps + 2, f + steps + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = tri
	_patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
