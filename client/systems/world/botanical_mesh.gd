extends RefCounted
## One immutable indexed mesh per botanical prototype. The imported positions,
## not its atlas, tell us where twigs end. UV.x selects a pigment, UV.y/UV2
## hold linear RGB (COLOR is reserved for the live MultiMesh tint). CUSTOM0
## is the local branch pivot and a deterministic bud phase for LOD / seasons.
const UP := Vector3.UP
const LEAF := 0
const BARK := 1
const PETAL := 2
const GREEN := 3
const POLLEN := 4
const GOLD := 2.39996323
var _p := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _rg := PackedVector2Array()
var _bud := PackedFloat32Array()
var _vein := PackedFloat32Array()
var _ix := PackedInt32Array()
var _pivot := Vector3.ZERO
var _phase := 0.0
var _rng := RandomNumberGenerator.new()
var _name: String
var detail := 3
var trunk := 0.0
var bark := PackedColorArray()
var _skeleton := PackedVector3Array()


# Worker: only immutable source arrays and this specimen's private buffers.
func grow(species: String, src: Array, crown: Dictionary, fruit: bool, branches: PackedVector3Array) -> void:
	_name = species
	_skeleton = branches
	_rng.seed = species.hash() + 847
	var c := Vector3(crown.cx, crown.cy, crown.cz)
	var r := Vector3(crown.rx, crown.ry, crown.rz)
	# Keep the original trunk, including its collision and felling pivot.
	if trunk > 0.0 and not fruit:
		_roots(trunk)
		bark.clear()
	if species in ["stump", "fallen1", "log1", "logMoss"]:
		_deadwood(src, false)
	elif species.begins_with("dead"):
		_deadwood(src, true)
	elif species in ["wheat", "lavender"]:
		_spikes(r.y * 2.0, species == "wheat")
	elif species.begins_with("lily"):
		_pond(src, species == "lily2")
	elif species == "mushSmall1":
		_caps()
	elif species.begins_with("flower"):
		_bouquet(r.y * 2.0)
	elif species.begins_with("fern"):
		_bracken(maxf(r.x, r.z))
	elif species.begins_with("reed"):
		_reeds(r.y * 2.0)
	elif species.begins_with("pine"):
		_conifer(c, r)
	else:
		_sprays(src, c, r, fruit, branches)


# Main thread: publish the new surface to every instance sharing this mesh.
func publish(mesh: ArrayMesh) -> void:
	if _ix.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _p
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_TEX_UV] = _uv
	arr[Mesh.ARRAY_TEX_UV2] = _rg
	arr[Mesh.ARRAY_CUSTOM0] = _bud
	arr[Mesh.ARRAY_CUSTOM1] = _vein
	arr[Mesh.ARRAY_INDEX] = _ix
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))


func _v(p: Vector3, n: Vector3, k: int, col: Vector3, along := 0.0, across := 0.0) -> int:
	_vein.append(along)
	_vein.append(across)
	_p.append(p)
	_n.append(n.normalized())
	_uv.append(Vector2(k, col.z))
	_rg.append(Vector2(col.x, col.y))
	_bud.append(_pivot.x)
	_bud.append(_pivot.y)
	_bud.append(_pivot.z)
	_bud.append(_phase)
	return _p.size() - 1


func _tri(a: int, b: int, c: int) -> void:
	_ix.append(a)
	_ix.append(b)
	_ix.append(c)


func _strip(a: int, b: int, c: int, d: int) -> void:
	_tri(a, b, c)
	_tri(b, d, c)


func _rnd(lo: float, hi: float) -> float:
	return _rng.randf_range(lo, hi)


func _axis(t: float) -> Vector3:
	return Vector3(cos(t), 0.0, sin(t))


# Tapered triangular tubes. A pointed distant twig still has a side when
# viewed along its axis. Stems are rooted below grade, including on a slope.
func _stem(a: Vector3, b: Vector3, rad: float, k: int, col: Vector3, taper := 0.48) -> void:
	if a.distance_squared_to(b) < 1.0e-10:
		return
	var d := (b - a).normalized()
	var x := d.cross(UP if absf(d.y) < 0.94 else Vector3.RIGHT).normalized()
	var y := d.cross(x)
	var s := _p.size()
	for j in 3:
		var u := j * TAU / 3.0
		var n := x * cos(u) + y * sin(u)
		_v(a + n * rad, n + UP * 0.34, k, col * 0.76)
		_v(b + n * rad * taper, n + UP * 0.34, k, col)
	for j in 3:
		var t := s + j * 2
		var e := s + ((j + 1) % 3) * 2
		_strip(t, e, t + 1, e + 1)


# A folded blade with an elevated midrib and independently lit margins.
# The palmate and fan outlines keep their characteristic clefts in silhouette.
func _blade(a: Vector3, d: Vector3, side: Vector3, n: Vector3, k: int, col: Vector3, form := 0) -> void:
	var w := side.normalized()
	var bend := UP * side.length()
	var start := _v(a, n, k, col * 0.63, 0.001)
	var ridge := _v(a + d * 0.46 + bend * 0.44, n + UP * 0.14, k, col * 1.06, 0.46)
	var tip := _v(a + d, n + d.normalized() * 0.22, k, col * Vector3(1.22, 1.13, 0.94), 1.0)
	for j in 2:
		var f := -1.0 if j == 0 else 1.0
		var edge := side * f
		var en := n + w * (0.36 * f)
		var tint := col * (1.03 if j == 0 else 0.86)
		var b := _v(a + d * 0.415 + edge + bend * 0.22, en, k, tint, 0.415, f)
		_tri(start, b, ridge)
		if form == 4:
			var scallop := _v(a + d * 0.16 + edge * 0.71 + bend * 0.1, en, k, tint * 0.86, 0.16, f * 0.86)
			var shoulder := _v(a + d * 0.66 + edge * 0.87 + bend * 0.18, en, k, tint * 1.06, 0.66, f)
			var point := _v(a + d * 0.85 + edge * 0.42 + bend * 0.12, n, k, tint * 1.14, 0.85, f * 0.86)
			_tri(start, scallop, b)
			_tri(ridge, b, shoulder)
			_tri(ridge, shoulder, point)
			_tri(ridge, point, tip)
		elif form == 5 or form == 6: # crenate oak / double-toothed birch
			var prev := b
			for j2 in 4:
				var t := 0.49 + j2 * 0.125
				var width := (1.29 - t * 0.72) * (0.68 if j2 % 2 == 0 else 1.11) if form == 5 else (1.61 - t * 1.44) * (0.82 if j2 % 2 == 0 else 1.12)
				var pt := _v(a + d * t + edge * width + bend * (0.32 - t * 0.24), en, k, tint * (0.86 + t * 0.31), t, f * width)
				_tri(ridge, prev, pt)
				prev = pt
			_tri(ridge, prev, tip)
		elif form == 0:
			_tri(ridge, b, tip)
		elif form == 1: # maple
			var lobe := _v(a + d * 0.77 + edge * 0.92, en, k, tint * 1.18, 0.77, f)
			var notch := _v(a + d * 0.57 + edge * 0.33 + bend * 0.24, n, k, tint, 0.57, f * 0.42)
			_tri(ridge, b, lobe)
			_tri(ridge, lobe, notch)
			_tri(ridge, notch, tip)
		elif form == 2: # ginkgo
			var rim := _v(a + d * 0.83 + edge * 1.33, en, k, tint * 1.21, 0.83, f)
			var peak := _v(a + d * 1.09 + edge * 0.57, en, k, tint * 1.32, 0.95, f * 0.49)
			_tri(ridge, b, rim)
			_tri(ridge, rim, peak)
			_tri(ridge, peak, tip)
		else: # wide basal leaf
			var shoulder := _v(a + d * 0.71 + edge * 0.72 + bend * 0.23, en, k, tint * 1.12, 0.71, f * 0.88)
			_tri(ridge, b, shoulder)
			_tri(ridge, shoulder, tip)


func _sprays(arr: Array, c: Vector3, r: Vector3, fruit: bool, branches: PackedVector3Array) -> void:
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if arr[Mesh.ARRAY_TEX_UV2] == null:
		return
	var corners: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var used := {}
	var willow := _name.begins_with("willow")
	var form := 3
	if _name.begins_with("maple"):
		form = 1
	elif _name.begins_with("ginkgo"):
		form = 2
	elif _name == "oak":
		form = 5
	elif _name == "birch":
		form = 6
	elif _name in ["beech", "apple", "bushBerry", "hedge", "broad1", "broad4"]:
		form = 4
	elif willow or _name in ["gorse", "heather"]:
		form = 0
	var shrub := trunk == 0.0
	# Mixed crowns contain both billboards and static triangle fans. UV2
	# gives a radius only for the former. Sample fixed patches in 3D.
	var spacing := clampf(r.length() * 0.107, 0.23, 1.16)
	var fixed := {}
	for i in pts.size():
		var o := corners[i]
		var at := pts[i] - Vector3(o.x, o.y, 0.0)
		var key := Vector3i((at * 80.0).round())
		if used.has(key):
			continue
		used[key] = true
		var size := o.length() * 0.69
		if size < 0.001:
			var cell := Vector3i((at / spacing).round())
			if fixed.has(cell):
				continue
			fixed[cell] = true
			size = spacing * _rnd(0.94, 1.28)
		_pivot = at
		_phase = _rng.randf()
		var rel := (at - c) / r
		var outer := rel.normalized()
		var n := (outer * 0.81 + UP * 0.56).normalized()
		var light := clampf(rel.y * 0.48 + rel.length() * 0.24 + 0.39, 0.03, 1.0)
		var tone := Vector3(0.42, 0.58, 0.72).lerp(Vector3(1.26, 1.1, 0.95), light) * _rnd(0.85, 1.11)
		if fruit:
			_fruit(at, size)
			continue
		var spin := atan2(outer.z, outer.x) + _rnd(-0.7, 0.7)
		var axis := _axis(spin)
		var base := at - (axis + UP * 0.44) * size * 0.57
		if shrub:
			base = Vector3(at.x * 0.4, -0.08, at.z * 0.4)
		# Seat the lowest joint on a real branch of the imported trunk.
		# Its small collar overlaps the old wood through wind movement.
		var wood := Vector3(0.26, 0.22, 0.19) if _name == "birch" else Vector3(0.17, 0.09, 0.035)
		if not branches.is_empty():
			var joint := branches[0]
			var best := joint.distance_squared_to(base)
			for v in branches:
				var d2 := v.distance_squared_to(base)
				if d2 < best:
					best = d2
					joint = v
			base = joint.lerp(at, 0.47).lerp(base, 0.24)
			joint += (joint - base).normalized() * 0.038
			_stem(joint, base, size * 0.023, BARK, wood, 0.61)
		_stem(base, at, size * 0.014, BARK, wood)
		# Inner leaves weave together in three dimensions. Smaller, separated
		# pairs break the outer contour and leave skylights between sprays.
		if shrub:
			for j in 4:
				var s := _axis(spin + j * GOLD)
				var b := base.lerp(at, 0.22 + j * 0.15)
				var v := s * size * _rnd(0.61, 1.11) + UP * size * _rnd(0.35, 0.84)
				_blade(b, v, s.cross(UP) * size * 0.21, UP + s, LEAF, tone * 0.82, 4)
		# Short interior runs turn the long, bare elbows of columnar
		# and umbrella crowns into shaded side branches. Place these
		# leaves without consuming draws from the outer bud sequence.
		if _name in ["broad3", "broad5", "hawthorn", "birch"] or form == 1 or form == 2:
			var count := 2 if _name == "birch" or detail == 1 else 6 if form == 2 else 4
			for j in count:
				var u := _axis(spin + j * GOLD)
				var t := (j + 0.5) / count
				var b := base.lerp(at, t * 0.82)
				var off := (u * 0.52 + UP * (0.38 + 0.12 * sin(j * GOLD))) * size
				_blade(b, off, u.cross(UP) * size * 0.14, n + u * 0.59, LEAF, tone * (0.71 + t * 0.22), form)
		if _name == "heather" or _name == "gorse":
			# Buds follow a short spike rather than one oversized blossom.
			var top := at + (UP * 0.67 + axis * 0.29) * size
			_stem(at, top, 0.005, GREEN, Vector3(0.11, 0.21, 0.051))
			for j in 5:
				var u := _axis(j * GOLD + spin)
				var pos := at.lerp(top, 0.37 + 0.15 * j) + u * size * 0.048
				if _name == "heather":
					_oval(pos, (UP + u).normalized(), size * 0.071, size * 0.097, Vector3(0.82, 0.33, 0.59), POLLEN, 5)
				else:
					_blade(pos, (u + UP) * size * 0.17, u.cross(UP) * size * 0.093, UP + u, POLLEN, Vector3(1.25, 0.73, 0.056), 4)
		var compact := detail == 1 or (_name == "ancient" and detail == 2)
		var short_shoot := o.length_squared() < 0.000001 or _name == "oak"
		for j in (6 if compact else 8 if _name == "ancient" else 9):
			var a := spin + j * GOLD
			var u := _axis(a)
			var v := _axis(a + PI * 0.5) + UP * _rnd(-0.58, 0.58)
			var d := u * _rnd(0.31, 0.51) + UP * _rnd(-0.33, 0.41)
			var hue := tone * _rnd(0.62, 0.91)
			if willow:
				d.y -= 0.32
			var seat := base.lerp(at, 0.59 + 0.047 * j)
			_blade(seat, d * size, v * ((0.067 if willow else 0.154) * size), n + u * 0.43, LEAF, hue, 3 if compact else form)
		for j in (3 if compact or short_shoot else 4):
			var angle := spin + (j - 1) * GOLD + _rnd(-0.58, 0.58)
			var u := _axis(angle)
			var v := _axis(angle + PI * 0.5)
			var branch := u * _rnd(0.55, 0.79) + UP * _rnd(-0.38, 0.49)
			if willow:
				branch = u * 0.26 + Vector3.DOWN * _rnd(0.81, 1.63)
			branch *= size
			var bend := (u if willow else UP) * _rnd(0.081, 0.19) * size
			var elbow := at + branch * 0.5 + bend
			_stem(at, elbow, size * 0.0091, BARK, wood, 0.64)
			_stem(elbow, at + branch, size * 0.0058, BARK, wood, 0.16)
			var pairs := 4 if compact else 9 if willow else 6
			for t in pairs:
				var f := (t + 1.0) / pairs
				var b := at + branch * f + bend * (1.0 - absf(2.0 * f - 1.0))
				var side := v * (1.0 if t % 2 == 0 else -1.0)
				var dir := (branch.normalized() * 0.58 + side * (1.0 - 0.71 * f) + UP * _rnd(-0.53, 0.4)).normalized()
				var crosswise := dir.cross(UP).normalized() + UP * _rnd(-0.63, 0.63)
				var len := size * _rnd(0.172, 0.349) * (0.83 if _name == "apple" else 1.0)
				if willow:
					dir = (Vector3.DOWN + side * 0.41 + u * _rnd(0.12, 0.66)).normalized()
				var width := 0.117 if willow or _name in ["heather", "gorse"] else 0.42 if form == 1 else 0.294
				if willow:
					crosswise = (side + u * _rnd(-0.49, 0.49)).normalized()
					len *= 1.24
				_blade(b, dir * len, crosswise * len * width, n + dir * 0.48 + UP * 0.32, LEAF, tone * _rnd(0.81, 1.28), 0 if compact and t % 2 == 0 else form)


# Resolve the butt of each actual trunk. In the bake a beech has silvery
# cambium and a very different flare to a pine of the same collision radius.
func _root_sample(r: float) -> Vector4:
	var tint := Vector3.ZERO
	var outer := 0.0
	var count := 0
	for i in mini(_skeleton.size(), 80):
		var p := _skeleton[i]
		var rr := Vector2(p.x, p.z).length() / r
		if absf(p.y) > r * 0.92 or rr < 0.73 or rr > 1.67:
			continue
		outer = maxf(outer, rr)
		if i < bark.size():
			var c := bark[i]
			tint += Vector3(c.r, c.g, c.b)
			count += 1
	if count > 0:
		tint /= float(count)
	else:
		tint = Vector3(0.125, 0.073, 0.043)
	return Vector4(tint.x, tint.y, tint.z, clampf(outer, 1.1, 1.56))


# A continuous fluted collar with tapering ridges. Each ridge curls out of
# the same ring, then sinks into the soil. No exposed triangle-tube ends.
func _roots(radius: float) -> void:
	var basis := _root_sample(radius)
	var wood := Vector3(basis.x, basis.y, basis.z)
	var spokes := 6 if detail == 1 else 9
	var stride := 3 if detail == 1 else 4
	var ring := spokes * stride
	var start := _p.size()
	var phase := float(absi(_name.hash()) % 217) * 0.11
	# height, core, maximum buttress projection, brightness
	var shape := [Vector4(-0.72, 0.99, 0.68, 0.48), Vector4(-0.02, 1.0, 0.62, 0.81),
		Vector4(0.34, 0.946, 0.41, 0.94), Vector4(0.93, 0.849, 0.23, 0.99),
		Vector4(1.51, 0.75, 0.108, 1.03), Vector4(2.21, 0.56, 0.025, 1.02)]
	for j in shape.size():
		var profile: Vector4 = shape[j]
		for i in ring:
			var a := TAU * float(i) / ring + phase
			var w := sin(a * 3.0 - 0.31 * profile.x)
			var dir := _axis(a + 0.042 * w)
			var peak := cos(i * TAU / stride)
			var ridge := pow((peak + 1.0) * 0.5, 1.44)
			var dist := profile.y * basis.w + profile.z * ridge * (0.77 + 0.23 * w)
			var at := dir * dist + UP * profile.x * (0.92 + 0.12 * sin(a * 5.0))
			var lateral := dir.cross(UP)
			var normal := dir + lateral * (0.57 * sin(i * TAU / stride) * profile.z)
			normal.y += 0.14 + 0.45 * ridge * profile.z
			var tint := wood * profile.w * (0.93 + 0.14 * ridge + 0.052 * w)
			_v(at * radius, normal, BARK, tint, -1.0, radius)
			if j > 0:
				var p := start + (j - 1) * ring
				var next := (i + 1) % ring
				_strip(p + i, p + next, p + ring + i, p + ring + next)
	for i in spokes:
		var a := i * TAU / spokes + phase
		var d := _axis(a + 0.042 * sin(a * 3.0))
		var side := d.cross(UP)
		var width := _rnd(0.172, 0.29) * radius
		var knuckle := _rnd(0.055, 0.15)
		var bend := _rnd(-0.16, 0.16)
		var distal := _rnd(2.1, 2.85)
		var turn := _rnd(-0.68, 0.68)
		_phase = _rng.randf()
		var tint := wood * _rnd(0.78, 1.06)
		var heel := (d * (basis.w - 0.31) + UP * 0.64) * radius
		var knee := (d * (basis.w + 0.25) + side * bend + UP * knuckle) * radius
		var toe := (d * distal + side * turn - UP * 0.74) * radius
		_root_sweep(heel, knee, toe, side, tint, width)
		if detail > 1 and i % 2 == 0:
			var fork := (knee + toe) * 0.5 + (side * 0.73 - UP * 0.68) * radius
			_root_sweep(knee, knee.lerp(fork, 0.41) + d * 0.19 * radius, fork,
				(d - side * 0.58).normalized(), tint * 0.91, width * 0.62, true)


# Blend the narrow crown of a root into broad, occluded sides. Connected
# sections share normals. Both open ends are hidden inside wood or soil.
func _root_sweep(a: Vector3, b: Vector3, c: Vector3, s: Vector3, pigment: Vector3, r: float, fork := false) -> void:
	var sides := 5 if detail > 1 and not fork else 4
	var last := 2 if fork else 3
	var start := _p.size()
	var mid := 2.0 * b - (a + c) * 0.5
	for j in last + 1:
		var t := float(j) / last
		var x := a.lerp(mid, t)
		var y := mid.lerp(c, t)
		var tangent := (y - x).normalized()
		var up := tangent.cross(s).normalized()
		if up.y < 0.0:
			up = -up
		var across := tangent.cross(up).normalized()
		var centre := x.lerp(y, t)
		for i in sides:
			var phi := i * TAU / sides
			var n := up * cos(phi) + across * sin(phi)
			var vertex := centre + n * r * (1.1 - smoothstep(0.17, 1.0, t) * 0.95)
			_v(vertex, n + UP * 0.12, BARK, pigment * (0.84 + 0.19 * n.y), -1.0, trunk)
			if j > 0:
				var p := start + (j - 1) * sides
				var next := (i + 1) % sides
				_strip(p + i, p + next, p + sides + i, p + sides + next)


# Dead crowns use sparse forked branch tips. Fallen wood keeps its cut
# faces and gets small shelves of bracket fungus on the upper bark.
func _deadwood(src: Array, standing: bool) -> void:
	var points: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var used := {}
	var wood := Vector3(0.19, 0.114, 0.067)
	if _name == "stump":
		_roots(0.24)
	for p in points:
		if p.y < (0.68 if standing else 0.24):
			continue
		var cell := Vector3i((p * (3.2 if standing else 2.5)).round())
		if used.has(cell):
			continue
		used[cell] = true
		_phase = _rng.randf()
		var d := _axis(atan2(p.z, p.x))
		if standing:
			# Attach to the nearest point on the solid skeleton.
			var a := p
			var best := INF
			for b in _skeleton:
				var dd := p.distance_squared_to(b)
				if dd < best:
					a = b
					best = dd
			_pivot = a
			var elbow := a.lerp(p, 0.64) + (UP + d) * 0.072
			var dir := (d + UP * _rnd(-0.55, 1.27)).normalized()
			_stem(a - dir * 0.02, elbow, 0.022, BARK, wood)
			for k in 3:
				var end := elbow + (dir + _axis(k * GOLD) * 0.74) * _rnd(0.096, 0.32)
				_stem(elbow, end, 0.009, BARK, wood, 0.11)
		else:
			if _phase > 0.48:
				continue
			_pivot = p
			for k in 3:
				var pos := p + d * (0.032 + k * 0.014) + UP * k * 0.042
				var r := _rnd(0.055, 0.105)
				_oval(pos, UP, r, 0.016, Vector3(0.53, 0.29, 0.088), GREEN, 8)
				_oval(pos + UP * 0.006, UP, r * 0.85, 0.014, wood, GREEN, 8)


func _conifer(c: Vector3, r: Vector3) -> void:
	# Swept whorls around the trunk, then upswept tips and alternating
	# fans. The inner fan supplies body even when seen from underneath.
	var levels := 9 if _name == "pine1" else 11 if _name == "pine2" else 10
	var count := 7 if detail == 1 else 9
	var wood := Vector3(0.14, 0.085, 0.049)
	var apex := Vector3.ZERO
	for p in _skeleton:
		if p.y > apex.y:
			apex = p
	if apex.y <= 0.0:
		apex = c + UP * r.y
	var last := Vector3.ZERO
	for i in levels:
		var h := float(i) / levels
		# The centre of the envelope can be metres away from the trunk.
		# Trace the leader from root to highest trunk vertex instead.
		var at := apex * lerpf(maxf(0.17, (c.y - r.y * 0.91) / apex.y), 0.998, h)
		var nearest := apex
		var best := INF
		for p in _skeleton:
			var delta := p - at
			delta.y *= 0.38
			if delta.length_squared() < best:
				best = delta.length_squared()
				nearest = p
		at.x = lerpf(at.x, nearest.x, 0.65)
		at.z = lerpf(at.z, nearest.z, 0.65)
		_pivot = nearest
		var thick := trunk * (0.37 - 0.32 * h)
		_stem(nearest, at, thick, BARK, wood, 0.82)
		_stem(last, at, thick * 1.24, BARK, wood, 0.81)
		last = at
		for j in count:
			_phase = _rng.randf()
			var d := _axis(TAU * j / count + i * GOLD + _rnd(-0.19, 0.19))
			var s := d.cross(UP)
			var len := lerpf(r.x, r.z, absf(d.z)) * (1.0 - 0.86 * h) * _rnd(0.82, 1.16)
			var shoulder := at + (d * 0.56 - UP * _rnd(0.12, 0.32)) * len
			var tip := shoulder + (d * 0.47 + UP * _rnd(-0.14, 0.23)) * len
			var tone := Vector3(0.78, 0.97, 1.04) * (0.65 + h * 0.47) * _rnd(0.85, 1.19)
			_stem(at, shoulder, 0.022 * len, BARK, wood, 0.6)
			_stem(shoulder, tip, 0.014 * len, BARK, wood, 0.11)
			var fans := 6 if detail == 1 else 9
			for k in fans:
				var t := (k + 0.7) / fans
				var b := at.lerp(shoulder, t * 2.0) if t <= 0.5 else shoulder.lerp(tip, t * 2.0 - 1.0)
				var v := s if k % 2 == 0 else -s
				var fan := (d * 0.23 + v * (0.37 - 0.31 * t) + UP * _rnd(-0.18, 0.081)) * len
				var crosswise := fan.cross(UP).normalized()
				var n := UP + v * 0.42 + d * 0.31
				# Narrow folded axis with two ranks of staggered needles.
				# Give each needle a dark heel and a glint on just one side.
				_blade(b, fan, crosswise * len * (0.031 - 0.014 * t), n, LEAF, tone * 0.76, 3)
				var needles := 7 if detail == 1 else 14
				var width := minf(0.044, len * (0.027 if detail == 1 else 0.016))
				for q in needles:
					var f := (q + 0.6) / needles
					var u := crosswise if q % 2 == 0 else -crosswise
					var a := b + fan * f
					var needle := fan * _rnd(0.24, 0.49) + (u * (0.163 - 0.11 * f) + UP * _rnd(-0.091, 0.147)) * len
					var side := (needle.cross(UP).normalized() + UP * _rnd(-0.95, 0.95)) * width
					var lit := tone * _rnd(0.83, 1.42)
					var normal := n + u * 0.41
					var mid := a + needle * 0.36 + UP * width * 0.67
					var start := _v(a, normal, LEAF, lit * 0.52, 0.001)
					var x := _v(mid + side, normal + u * 0.28, LEAF, lit, 0.36, 1.0)
					var y := _v(mid - side, normal - u * 0.22, LEAF, lit * 0.77, 0.36, -1.0)
					var end := _v(a + needle, normal, LEAF, lit * Vector3(1.35, 1.23, 0.91), 1.0)
					_strip(start, x, y, end)

	# Close the leader above the final whorl with a tapered tuft of
	# ascending shoots. Even a very tilted tip remains tied to the trunk.
	_pivot = last
	_stem(last, apex, trunk * 0.072, BARK, wood, 0.34)
	for j in 17:
		var f := float(j) / 17.0
		var b := last.lerp(apex, f)
		var u := _axis(j * GOLD)
		var side := u.cross(UP)
		var len := trunk * (1.58 - 1.15 * f)
		var tuft := (u + UP * (0.22 + f)) * len
		var tone := Vector3(0.96, 1.16, 1.02) * _rnd(0.82, 1.21)
		_blade(b, tuft, side * len * 0.34, UP + u, LEAF, tone, 3)
		for k in 6:
			var v := side if k % 2 else -side
			_blade(b + tuft * (k * 0.13), (u + v * 0.62 + UP * 0.66) * len * 0.49, side * len * 0.09, UP + v, LEAF, tone)


func _fruit(at: Vector3, size: float) -> void:
	if _name == "gorse":
		_stem(Vector3(at.x * 0.37, -0.02, at.z * 0.37), at, 0.009, GREEN, Vector3(0.21, 0.29, 0.052))
		_bloom(at, (_axis(_phase * TAU) + UP).normalized(), size * 0.55, 5, 0.58, POLLEN)
		return
	var apple := _name == "apple"
	if not apple:
		_stem(Vector3(at.x * 0.41, -0.02, at.z * 0.41), at + UP * size * 1.37, 0.008, BARK, Vector3(0.12, 0.083, 0.023))
	var r := clampf(size * 0.51, 0.061, 0.13) if apple else size * 0.32
	for j in (1 if apple else 4):
		var p := at + (_axis(j * GOLD) - UP * (j * 0.41)) * r * 0.84
		_oval(p, UP, r, r * 1.07, Vector3(0.84, 0.065, 0.018) if apple else Vector3(0.69, 0.027, 0.071), POLLEN, 14 if apple else 7)
		if apple:
			_oval(p + UP * r * 0.36, UP, r * 0.97, r * 0.68, Vector3(0.88, 0.091, 0.022), POLLEN, 12)
		for k in (5 if apple else 3):
			var u := _axis(k * GOLD)
			_blade(p - UP * r, (u * 0.31 + UP * 0.14) * r, u.cross(UP) * r * 0.11, -UP, GREEN, Vector3(0.21, 0.13, 0.049))
		var top := p + UP * r * 0.88
		var twig := at + UP * size * 1.37
		var wood := Vector3(0.155, 0.083, 0.031)
		_stem(top, twig, r * 0.086, BARK, wood, 0.82)
		if apple and not _skeleton.is_empty():
			var joint := _skeleton[0]
			for v in _skeleton:
				if v.distance_squared_to(twig) < joint.distance_squared_to(twig):
					joint = v
			var arch := joint.lerp(twig, 0.67) + UP * 0.079
			_stem(joint, arch, r * 0.22, BARK, wood, 0.57)
			_stem(arch, twig, r * 0.13, BARK, wood)
			for i in 2:
				var u := _axis(_phase * TAU + i * 2.67)
				_blade(twig, (u * 1.9 + UP * 0.66) * r, u.cross(UP) * r * 0.71, UP + u, GREEN, Vector3(0.16, 0.39, 0.055), 4)


func _oval(p: Vector3, n: Vector3, r: float, h: float, col: Vector3, k: int, sides: int) -> void:
	var x := n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else UP).normalized()
	var y := n.cross(x)
	var bot := _v(p - n * h, -n, k, col * 0.51)
	var cap := _v(p + n * h, n, k, col * 1.31)
	var s := _p.size()
	for j in sides:
		var t := TAU * j / sides
		var v := x * cos(t) + y * sin(t)
		_v(p + v * r * 0.87 - n * h * 0.47, v - n * 0.36, k, col * 0.71)
		_v(p + v * r + n * h * 0.34, v + n * 0.32, k, col)
		var a := s + j * 2
		var b := s + ((j + 1) % sides) * 2
		_strip(a, b, a + 1, b + 1)
		_tri(bot, a, b)
		_tri(a + 1, b + 1, cap)


# Curved culms with alternating spikelets and awns. Lavender has shorter
# opposite leaves and spaced whorls of small tubular flowers.
func _spikes(h: float, grain: bool) -> void:
	var stems := 10 if grain else 8
	var green := Vector3(0.39, 0.36, 0.068) if grain else Vector3(0.075, 0.245, 0.134)
	for i in stems:
		_phase = _rng.randf()
		var u := _axis(i * GOLD)
		var side := u.cross(UP)
		var extent := sqrt(float(i) / stems)
		var root := u * extent * 0.29 - UP * 0.07
		_pivot = root
		var mid := root + UP * h * 0.48 + u * extent * 0.04
		var neck := mid + UP * h * _rnd(0.23, 0.43) + u * extent * 0.113
		var tip := neck + (UP * 0.18 + u * extent * _rnd(0.039, 0.147)) * h
		var hue := green * _rnd(0.68, 1.21)
		_stem(root, mid, 0.0064, GREEN, hue, 0.87)
		_stem(mid, neck, 0.0056, GREEN, hue)
		_stem(neck, tip, 0.0035, GREEN, hue)
		for j in 4:
			var a := root.lerp(mid, 0.37 + j * 0.26) if j < 3 else mid.lerp(neck, 0.36)
			var axis := (side if j % 2 else -side) + u * 0.58
			var vec := (axis + UP * _rnd(0.47, 1.35)) * h * (0.22 - 0.021 * j)
			_blade(a, vec, axis.cross(UP) * 0.016, UP + axis, GREEN, hue * 1.23, 3)
		var buds := 7 if detail == 1 else 12
		for k in buds:
			var t := (k + 0.3) / buds
			var a := neck.lerp(tip, t)
			var d := _axis(k * (PI + 0.24 if grain else GOLD) + i)
			var r := (1.0 - 0.39 * t) * (0.013 if grain else 0.018)
			var vec := (d * 0.68 + UP * (1.24 if grain else 0.71)).normalized()
			var b := a + vec * r * 1.05
			var color := Vector3(0.98, 0.57, 0.116).lerp(Vector3(1.3, 0.92, 0.37), t) if grain else Vector3(0.23, 0.065, 0.48).lerp(Vector3(0.73, 0.41, 1.03), t)
			_oval(b, vec, r * 0.9, r * 1.65, color * _rnd(0.78, 1.22), POLLEN, 4)
			if grain:
				_stem(b, b + vec * 0.077, 0.0016, POLLEN, color * 1.17, 0.11)
			else:
				for j in 3:
					var v := _axis(j * TAU / 3.0 + k)
					_blade(b, (vec + v * 0.61) * r * 1.83, v.cross(UP) * r * 0.63, vec, POLLEN, color * 1.33)


func _pond(src: Array, flowering: bool) -> void:
	# Find pad centres by valence, independent of imported vertex order.
	var pts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	# A pad has several concentric rings. A centre's direct neighbours
	# only measure the first one. Visit its entire connected island once.
	var links: Array[PackedInt32Array] = []
	for i in pts.size():
		links.append(PackedInt32Array())
	for j in range(0, indices.size(), 3):
		for k in 3:
			links[indices[j + k]].append(indices[j + (k + 1) % 3])
	var seen := {}
	for i in pts.size():
		if links[i].size() < 10 or seen.has(i):
			continue
		var a := pts[i]
		var size := 0.0
		var pending: Array[int] = [i]
		seen[i] = true
		while not pending.is_empty():
			var v: int = pending.pop_back()
			size = maxf(size, a.distance_to(pts[v]))
			for j in links[v]:
				if not seen.has(j):
					pending.append(j)
					seen[j] = true
		_phase = _rng.randf()
		_pivot = a
		var green := Vector3(0.036, 0.197, 0.079) * _rnd(0.72, 1.3)
		var mid := _v(a, UP, GREEN, green * 0.54)
		var count := 32 if detail == 1 else 48
		var prev := -1
		for j in count + 1:
			var angle := _phase * TAU + float(j) / count * (TAU - 0.39)
			var d := _axis(angle)
			var outer := a + d * size * (0.98 + 0.033 * sin(angle * 7.0))
			outer.y += 0.009 + 0.005 * sin(5.0 * angle)
			var b := _v(a.lerp(outer, 0.72) + UP * 0.003, UP, GREEN, green)
			var e := _v(outer, UP - d * 0.24, GREEN, green * Vector3(1.72, 1.32, 0.79))
			# Each vein appends stem vertices between pairs of pad vertices.
			if prev >= 0:
				_tri(mid, prev, b)
				_strip(prev, prev + 1, b, e)
			prev = b
			if j % 3 == 0:
				_stem(a + UP * 0.001, outer.lerp(a, 0.12), 0.0021, GREEN, green * 1.68, 0.18)
	if flowering:
		var base := UP * 0.043
		_pivot = base
		for i in 22:
			var u := _axis(i * GOLD)
			var h := i / 22.0
			var d := (u * (1.0 - h * 0.74) + UP * (0.32 + 0.68 * h)) * 0.092
			_blade(base, d, u.cross(UP) * (0.03 - h * 0.015), UP - u * h, POLLEN, Vector3(0.86, 0.28 + h * 0.47, 0.54 + h * 0.25), 4)
		_oval(base + UP * 0.057, UP, 0.018, 0.016, Vector3(1.3, 0.74, 0.07), POLLEN, 9)


func _caps() -> void:
	var cream := Vector3(0.86, 0.73, 0.52)
	for j in 3:
		var r: float = [0.102, 0.057, 0.039][j]
		var a := _axis(j * GOLD) * (0.0 if j == 0 else 0.113) - UP * 0.028
		var b := a + UP * r * 2.64
		_pivot = a
		_stem(a, b, r * 0.29, GREEN, cream, 0.46)
		_oval(b, UP, r, r * 0.29, cream, GREEN, 16)
		_oval(b + UP * r * 0.29, UP, r * 1.06, r * 0.67, Vector3(0.68, 0.133, 0.049), POLLEN, 18)
		for k in 21:
			var d := _axis(k * TAU / 21.0)
			_stem(b - UP * r * 0.34, b + d * r * 0.95, r * 0.052, GREEN, cream * 0.73)
			var f := _rnd(0.11, 0.9)
			var pos := b + (d * f + UP * (0.96 - f * 0.43)) * r
			_oval(pos, (UP + d * f).normalized(), r * _rnd(0.041, 0.1), r * 0.038, cream, POLLEN, 5)


func _bouquet(h: float) -> void:
	var small := _name == "flower1"
	var bell := _name == "flower2"
	var count := 4 if detail == 1 else 6 if small else 5 if bell else 4
	var green := Vector3(0.12, 0.35, 0.038)
	for j in count:
		_phase = _rng.randf()
		var u := _axis(j * GOLD + _rnd(-0.27, 0.27))
		var v := u.cross(UP)
		var radius := h * (0.04 if j == 0 else _rnd(0.18, 0.31))
		var a := u * radius * 0.37 - UP * 0.075
		var m := u * radius * 0.48 + UP * (h * _rnd(0.33, 0.49)) + v * h * 0.043
		var tip := u * radius + UP * h * (1.02 if j == 0 else _rnd(0.68, 0.97))
		_stem(a, m, h * 0.009, GREEN, green * 0.8, 0.73)
		_stem(m, tip, h * 0.0067, GREEN, green, 0.64)
		for i in 5:
			var b := a.lerp(m, 0.37 + 0.15 * i) if i < 4 else m.lerp(tip, 0.32)
			var side := v * (1.0 if i % 2 == 0 else -1.0)
			var len := h * (0.28 - i * 0.032)
			var d := (side * 0.7 + u * _rnd(0.17, 0.83) + UP * _rnd(0.24, 0.92)) * len
			_blade(b, d, d.cross(UP).normalized() * len * 0.21, UP + side * 0.62, GREEN, green * _rnd(0.72, 1.2), 3)
		var n := (UP + u * _rnd(0.37, 1.03) + v * _rnd(-0.48, 0.48)).normalized()
		var r := h * (0.116 if small else 0.083 if bell else 0.123) * _rnd(0.84, 1.12)
		_bloom(tip, n, r, 9 if small else 6 if bell else 7, 0.21 if small else 0.93 if bell else 0.47)
		var b := m.lerp(tip, 0.51)
		var bud := b + (UP + v * 0.65) * h * _rnd(0.15, 0.26)
		_stem(b, bud, h * 0.0044, GREEN, green)
		if bell:
			_bloom(bud, (v + UP * 0.69).normalized(), r * 0.81, 5, 0.83)
		else:
			_oval(bud, UP, r * 0.2, r * 0.34, Vector3(1.0, 0.82, 0.85), PETAL, 5)
			_oval(bud - UP * r * 0.18, UP, r * 0.22, r * 0.21, green, GREEN, 5)


func _bloom(p: Vector3, n: Vector3, r: float, count: int, cup: float, k := PETAL) -> void:
	var x := n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else UP).normalized()
	var y := n.cross(x)
	var base := Vector3(1.0, 0.65, 0.035) if k == POLLEN else Vector3(1.08, 1.03, 1.06)
	var width := 3.99 / count
	for j in count:
		var t := j * TAU / count + _phase
		var u := x * cos(t) + y * sin(t)
		var v := y * cos(t) - x * sin(t)
		var size := r * _rnd(0.86, 1.1)
		var out := u * size
		var rise := n * size
		var side := v * size * width
		var lift := cup + _rnd(-0.12, 0.13) + (0.13 if j % 2 == 0 else 0.0)
		var hue := base * _rnd(0.88, 1.13)
		var mid := p + out * 0.52 + rise * lift * 0.27
		var end := p + out * 0.93 + rise * lift
		var face := n - u * lift
		var a := _v(p + out * 0.048, face, k, hue * Vector3(0.91, 0.46, 0.31), 0.048)
		var b := _v(mid, face, k, hue * Vector3(1.06, 0.9, 0.88), 0.52)
		var e := _v(end + out * (0.013 if j % 3 == 0 else 0.066), face + u * 0.34, k, hue * 1.24, 0.97)
		for f in [-1.0, 1.0]:
			var axis := side * float(f)
			var norm := face - v * (float(f) * 0.52)
			var q := _v(mid + axis * 0.81 + rise * 0.12, norm, k, hue * 0.9, 0.52, float(f))
			var z := _v(end + axis * 0.87 - out * 0.13 + rise * 0.073, norm, k, hue * 1.13, 0.8, float(f))
			var w := _v(end + axis * 0.49 + out * 0.091 + rise * 0.036, face + u * 0.14, k, hue * 1.33, 1.0, float(f) * 0.57)
			_tri(a, b, q)
			_tri(b, q, z)
			var lip := _v(end + axis * 0.76 + out * 0.043 + rise * 0.089, norm, k, hue * 1.2, 0.94, float(f) * 0.88)
			_tri(b, z, lip)
			_tri(b, lip, w)
			_tri(b, w, e)
		if j % 2 == 0:
			_blade(p - rise * 0.11, out * 0.42 + rise * 0.09, side * 0.34, u, GREEN, Vector3(0.19, 0.41, 0.051))
	var core := p + n * r * 0.08
	_oval(core, n, r * 0.29, r * 0.184, Vector3(1.0, 0.46, 0.031), POLLEN, 9)
	for i in (4 if detail == 1 else 11):
		var d := x * cos(i * GOLD) + y * sin(i * GOLD)
		var b := core + d * r * sqrt(float(i) / 11.0) * 0.24
		var a := b + n * r * (0.179 + _rnd(-0.02, 0.07) + cup * 0.17)
		_stem(b, a, r * 0.019, POLLEN, Vector3(0.94, 0.38, 0.012))
		_oval(a, n, r * 0.042, r * 0.046, Vector3(1.48, 0.93, 0.17), POLLEN, 4)


# Bowed rachis with alternating, tapered pinnae and a tightly coiled
# unfurling crozier in the centre. Keep the root and original colony size.
func _bracken(r: float) -> void:
	for j in (7 if detail == 1 else 11 if _name == "fern1" else 8):
		_phase = _rng.randf()
		var d := _axis(GOLD * j)
		var side := d.cross(UP)
		var size := r * _rnd(0.68, 1.05)
		var old := -UP * 0.062
		var lift := _rnd(0.81, 1.23)
		for k in range(1, 11):
			var t := k * 0.1
			var p := (d * t + UP * lift * (t * 1.24 - t * t * 1.13)) * size
			var col := Vector3(0.42, 0.61, 0.73).lerp(Vector3(1.51, 1.2, 0.74), t)
			_stem(old, p, size * (0.011 - t * 0.007), LEAF, col, 0.8)
			for f in 2:
				var u := side if f else -side
				var at := old.lerp(p, 0.33 if f else 0.79)
				var w := (0.024 + 0.17 * sin(PI * t)) * size
				var end := u * w + d * 0.087 * size + UP * _rnd(-0.021, 0.066)
				_blade(at, end, end.cross(UP).normalized() * w * 0.24, UP + u * 0.41, LEAF, col, 4 if detail > 1 and k < 8 else 3)
			old = p
	for j in 2:
		var d := _axis(j * GOLD)
		var foot := d * r * 0.14
		var c := foot + UP * r * (0.57 + j * 0.12)
		var old := foot - UP * 0.055
		for k in 15:
			var a := k * 0.56
			var p := c + (UP * sin(a) - d * cos(a)) * r * (0.091 - k * 0.005)
			_stem(old, p, r * 0.014, LEAF, Vector3(1.52, 1.13, 0.56), 0.97)
			old = p


func _reeds(h: float) -> void:
	for j in (13 if detail == 1 else 20):
		_phase = _rng.randf()
		var u := _axis(j * GOLD)
		var side := u.cross(UP)
		var root := u * h * _rnd(0.017, 0.225) - UP * 0.12
		var top := root + (UP + u * _rnd(0.09, 0.43)) * h * _rnd(0.62, 1.13)
		var stalk := Vector3(0.8, 0.92, 0.54) * _rnd(0.83, 1.13)
		_stem(root, top, h * 0.0072, LEAF, stalk)
		for i in 3:
			var d := UP * _rnd(0.14, 0.34) + u * _rnd(0.07, 0.24) + side * (0.19 if i % 2 else -0.19)
			_blade(root.lerp(top, 0.17 + i * 0.22), d * h, d.cross(UP).normalized() * 0.022 * h, UP + u, LEAF, stalk, 3)
		if j % 3 == 0:
			var axis := (top - root).normalized()
			if _name == "reed1":
				_oval(top, axis, h * 0.014, h * 0.095, Vector3(0.44, 0.21, 0.067), POLLEN, 9)
				_stem(top, top + axis * h * 0.164, h * 0.0037, GREEN, stalk)
			else:
				for k in 11:
					var d := _axis(k * GOLD)
					var a := top - axis * h * (0.104 - k * 0.013)
					_blade(a, (d * 0.041 + UP * 0.079) * h, d.cross(UP) * h * 0.011, UP + d, POLLEN, Vector3(0.86, 0.72, 0.49), 3)
