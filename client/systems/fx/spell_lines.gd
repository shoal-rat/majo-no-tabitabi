extends RefCounted
## Swept, ridged strokes and solid cut stones. Local +Y is the cast / surface normal.
## Bake once per silhouette. No texture atlas, camera-facing planes or combat RNG.
const Y := Vector3.UP
var points := PackedVector3Array()
var tints := PackedColorArray()
var uv := PackedVector2Array()
var index := PackedInt32Array()


func _v(p: Vector3, along: float, side: float, dye: float, a := 1.0) -> void:
	points.push_back(p)
	uv.push_back(Vector2(along, side))
	tints.push_back(Color(dye, 0.0, 0.0, a))


func _rad(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


# The raised spine and two sloped faces catch light even when seen edge on.
func _stroke(path: PackedVector3Array, w: float, dye: float, plane := Y, a := 1.0, closed := false) -> void:
	var last := path.size() - 1
	var cross := Vector3.ZERO
	for i in path.size():
		var s := float(i) / last
		var d := (path[mini(i + 1, last)] - path[maxi(0, i - 1)]).normalized()
		var side := plane.cross(d)
		if side.length_squared() < 0.0001:
			side = d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Y)
		side = side.normalized()
		if side.dot(cross) < 0.0:
			side = -side
		cross = side
		var half_w: float = w if closed else (w * pow(maxf(0.0001, sin(s * PI)), 0.73))
		var p := path[i]
		var j := points.size()
		_v(p - side * half_w, s, -1, dye, a)
		_v(p + d.cross(side) * half_w * 0.5, s, 0, dye, a)
		_v(p + side * half_w, s, 1, dye, a)
		if i > 0:
			index.append_array(PackedInt32Array([j-3,j,j-2, j-2,j,j+1, j-2,j+1,j-1, j-1,j+1,j+2]))


func _arc(r: float, h: float, start: float, span: float, w: float, dye: float, rise := 0.0, drift := 0.0, tilt := 0.0, a := 1.0) -> void:
	var path := PackedVector3Array()
	var n := maxi(9, ceili(7.5 * absf(span)))
	for i in n + 1:
		var s := float(i) / n
		var theta := start + span * s
		path.push_back(_rad(theta) * (r + s * drift) + Y * (h + rise * s + sin(theta) * tilt))
	_stroke(path, w, dye, Y, a, is_equal_approx(absf(span), TAU) and rise == 0 and drift == 0)


func _gem(base: Vector3, tip: Vector3, w: float, dye: float, a := 1.0) -> void:
	var axis := (tip - base).normalized()
	var right := axis.cross(Y if absf(axis.y) < 0.98 else Vector3.RIGHT).normalized() * w
	var mid := base.lerp(tip, 0.36)
	for i in 5:
		var j := points.size()
		_v(base, 0, 0.8, dye, a)
		_v(mid + right.rotated(axis, TAU * i / 5), 0.35, -1, dye, a)
		_v(mid + right.rotated(axis, TAU * (i + 1) / 5), 0.35, 0.18, dye, a)
		_v(tip, 1, 0, dye, a)
		index.append_array(PackedInt32Array([j,j+1,j+2,j+2,j+1,j+3]))


func _star(n: int, r: float, w: float, h := 0.0, phase := 0.0) -> void:
	for i in n:
		var d := _rad(TAU * i / n + phase)
		var c := h * Y
		_gem(c - d * 0.03, c + d * r * (1.0 if i % 2 == 0 else 0.5), w * (1.0 if i % 2 == 0 else 0.53), i % 2)


# Airborne paper swallow. The facets use actual pigment here, with a separate
# material from the animated strokes. The long vanes trail the direction of travel.
func swallow() -> ArrayMesh:
	var tip := Y * 0.4
	var keel := Vector3(0, -0.21, -0.084)
	var ridge := Vector3(0, 0.02, 0.077)
	for side in [-1.0, 1.0]:
		var wing := Vector3(0.37 * side, -0.34, 0.09)
		var fold := Vector3(0.155 * side, -0.17, 0.0)
		var tail := Vector3(0.122 * side, -0.54, -0.036)
		_facet(tip, ridge, fold, Color("fff7ce"))
		_facet(tip, fold, wing, Color("f49331") if side < 0 else Color("44c5cf"))
		_facet(tip, keel, fold, Color("fff1af"))
		_facet(keel, fold, tail, Color("ef7731"))
		_facet(fold, ridge, tail, Color("fffde4"))
		_facet(tip, wing, wing + Vector3(-0.045 * side, -0.055, 0.009), Color("fffde7"))
	return _finish()


func _facet(p: Vector3, q: Vector3, r: Vector3, c: Color) -> void:
	var j := points.size()
	points.append_array(PackedVector3Array([p,q,r]))
	tints.append_array(PackedColorArray([c,c,c]))
	index.append_array(PackedInt32Array([j,j+1,j+2]))


func _finish() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tints
	if uv.size() > 0:
		arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# A scalloped film rises between faster jets. Each break has its own
# silhouette, rather than a radial row of equally spaced spokes. Green
# marks the membrane and blue its breakup time. Foam follows the exact
# crest, so the white line never slips off the lip in a low-angle view.
func _crest(angle: float, t: float) -> Vector3:
	var curve := 0.48 + 0.19 * sin(7.0 * angle) + 0.11 * sin(11.0 * angle + 1.4) + 0.17 * cos(4.0 * angle + 0.8)
	var jet := pow(maxf(0.0, sin(13.0 * angle + 2.8 * cos(5.0 * angle))), 4.0)
	var h := 0.12 + 0.37 * curve + 0.16 * jet
	var r := 0.46 + 0.067 * sin(5.0 * angle) - 0.042 * cos(8.0 * angle + 1.2)
	var bend := 0.086 * sin(3.0 * angle) + 0.032 * cos(7.0 * angle)
	var lean := -0.10 * sin(PI * t) + t * t * (0.18 + 0.22 * curve)
	return _rad(angle + bend * t) * (r + lean) + Y * (0.02 + h * t)


func _water() -> void:
	const N := 168
	const ROWS := 6
	for i in N + 1:
		var theta := TAU * i / N
		var strength := 0.54 + 0.25 * sin(5.0 * theta) - 0.2 * cos(9.0 * theta)
		for j in ROWS:
			var t := float(j) / (ROWS - 1)
			var k := points.size()
			points.push_back(_crest(theta, t))
			uv.push_back(Vector2(float(i) / N, t))
			tints.push_back(Color(0.09 + t * 0.76, 1.0, strength, 0.19 + t * 0.48))
			if i > 0 and j > 0:
				index.append_array(PackedInt32Array([k-ROWS-1,k-ROWS,k,k-ROWS-1,k,k-1]))
	for i in 12:
		var theta := i * TAU / 12.0 + 0.038 * sin(17.0 * i)
		var arc := 0.39 + 0.084 * cos(4.61 * i)
		var foam := PackedVector3Array()
		for j in 17:
			foam.push_back(_crest(theta + arc * (j / 16.0), 1.0))
		_stroke(foam, 0.014 + 0.006 * cos(3.6 * i), 1.0, _rad(theta), 0.92)
		if i % 2 == 0:
			_arc(0.68, 0.028, theta, 0.66, 0.021, 0.61, 0.012, 0.29, 0.01, 0.62)
	for i in 15:
		var a := i * 2.39996
		var d := _rad(a)
		var high := 0.095 + 0.11 * (1.0 + cos(7.0 * i))
		var p := _crest(a, 0.92)
		var jet := PackedVector3Array()
		for j in 9:
			var t := j / 8.0
			jet.push_back(p + d * (0.14 * t + 0.036 * t * t) + Y * high * t * (1.64 - 0.73 * t))
		_stroke(jet, 0.011 + 0.006 * cos(a), 0.68, _rad(a + 1.2), 0.86)


# A long, curved downstroke with a shorter return, leaving an open
# centre for the target. The pressure ridge narrows into detached nibs.
func _flick(rev: float, finish: bool) -> void:
	var turn := 0.41 if rev > 0.0 else -0.32
	for i in 3 if finish else 2:
		var path := PackedVector3Array()
		var second := i > 0
		var start := turn + (TAU * i / 3.0 if finish else 2.76 * i)
		var span := 2.15 if finish else (1.87 if second else 3.22)
		for j in 25:
			var t := j / 24.0
			var r := (0.24 + 0.63 * t + 0.12 * sin(PI * t)) * (0.83 if second and not finish else 1.0)
			path.push_back(_rad(start + rev * span * t) * r + Y * (t * 0.68 - 0.16 + 0.14 * sin(4.82 * t + i)))
		_stroke(path, 0.045 if second else 0.076, 0.87 if second else 0.0)
		var tip := path[24]
		var tangent := (tip - path[22]).normalized()
		_gem(tip - tangent * 0.018, tip + tangent * 0.24, 0.035, 1 if second else 0)
		if not second or finish:
			_arc(0.41, 0.08, start + rev * 0.32, rev * (span - 0.28), 0.018, 0.06, 0.29, 0.62, 0.11, 0.75)
	if finish:
		_star(4, 0.35, 0.037, 0.1, 0.52)


func _quill() -> void:
	# Two bevels crossing only at contact. Accents travel in the
	# incident plane while debris is cast back towards the wand.
	for i in 4:
		var a := 0.64 + i * PI * 0.5
		var d := _rad(a)
		var l := (1.12 if i % 2 == 0 else 0.59) + 0.08 * sin(i * 5.7)
		var along := PackedVector3Array()
		for j in 10:
			var t := j / 9.0
			along.push_back(_rad(a + t * 0.076) * (0.06 + l * t) + Y * (0.09 + 0.14 * t - 0.11 * sin(PI * t)))
		_stroke(along, 0.053 if i % 2 == 0 else 0.037, i % 2)
		if i % 2 == 0:
			_arc(l * 0.54, 0.09, a + 0.14, 1.32, 0.027, 1, 0.19, 0.39, 0.07, 0.86)
		_gem(d * (l + 0.085), d * (l + 0.25) + Y * (0.18 + 0.16 * (i % 3)), 0.023, i % 2)
	for i in 7:
		var d := _rad(2.4 * i + 0.28)
		var p := d * (0.22 + 0.46 * absf(cos(4.4 * i))) + Y * (0.04 * i)
		_gem(p, p + 0.24 * d + Y * 0.39, 0.024, float(i % 3) * 0.44, 0.67)


# A lick thrown out from the impact, cupped by the hot air. Each section
# bends twice. The raised faces catch light even from above. Green = .25
# reserves the combustion shader, blue carries its individual phase.
func _lick(a: float, length: float, h: float, width: float, seed: float, fork: bool) -> void:
	var rows := 10 if fork else 16
	var turn := 0.37 + 0.33 * seed
	for row in rows + 1:
		var s := float(row) / rows
		var u := 0.36 + 0.64 * s if fork else s
		var angle := a + u * turn - 0.12 * sin(u * TAU + seed * 5.3) + (0.25 * s if fork else 0.0)
		var d := _rad(angle)
		var cross := Vector3(-d.z,0,d.x)
		var r := 0.11 + length * (1.0 - pow(1.0 - u, 2.4)) + (0.13 * s * s if fork else 0.0)
		var lift := (0.034 + h * pow(u,1.52)) * (1.0 - 0.39 * s if fork else 1.0)
		var p := d * r + Y * lift
		var scale := (0.39 if fork else 1.0) * (1.0 - s * 0.73) * (1.0 + 0.21 * sin(seed * 19.0 + s * 15.0))
		var w := maxf(0.0007,width * scale * pow(maxf(0.0, sin(s * PI)),0.61))
		var normal := (Y * (1.1 - u) - d * u).normalized()
		var base := points.size()
		for col in 5:
			var side := (col - 2) * 0.5
			points.append(p + cross * w * side + normal * w * (0.54 * side * side + side * (0.41 - seed)))
			uv.append(Vector2(s, side))
			tints.append(Color(0.27 if fork else 0.0, 0.25, seed, 0.91 if fork else 1.0))
			if row and col:
				var k := base + col
				index.append_array(PackedInt32Array([k-6,k-5,k, k-6,k,k-1]))


func _eruption(big: bool) -> void:
	var n := 9 if big else 5
	for i in n:
		var seed := 0.5 + 0.48 * sin(i * 19.3 + i * i * 0.11)
		var a := i * TAU / n + 0.07 * sin(7.7 * i)
		var reach := 0.47 + 0.23 * seed + 0.073 * cos(4.53*i)
		var high := 0.23 + 0.65 * (1.0 - seed) + 0.13 * sin(8.51 * i)
		var width := 0.138 + 0.047 * cos(2.84 * i)
		_lick(a,reach,high,width,seed,false)
		if i % 3 != 1:
			_lick(a,reach,high,width,seed,true)
		var d := _rad(a + 0.24)
		_gem(d * (reach+0.12) + Y * 0.073, d * (reach+0.26) + Y * high * 0.52,0.013 + 0.009*seed,1,0.94)
		# A broken, short shock front. The full damaging area retains
		# its own ground ring, independent of this curling envelope.
		if i % 2 == 0:
			_arc(reach,0.036,a,0.51+seed*0.49,0.016,1,0.14,0.19,0.042,0.87)


func bake(kind: String) -> ArrayMesh:
	match kind:
		"flick", "return", "seal":
			_flick(-1.0 if kind == "return" else 1.0, kind == "seal")
		"quill":
			_quill()
		"fire", "inferno":
			_eruption(kind == "inferno")
		"water":
			_water()
		"rain":
			for i in 47:
				var d := _rad(i * 2.4) * sqrt((i + 1) / 48.0)
				var p := d + Y * (0.28 + 0.26 * cos(i * 23.45))
				_gem(p + Y * 0.21, p, 0.006, i % 2)
			for i in 3:
				_arc(0.66, 0.5, i * TAU / 3, 1.88, 0.014, 1, 0.12, 0.22)
		"ice", "winter":
			for i in 6:
				var a := TAU * i / 6.0
				var d := _rad(a)
				var h := 0.64 + 0.26 * (i % 2)
				_gem(d * 0.09, d * 0.81 + Y * h, 0.111, i % 2)
				for s in [-1,1]:
					_gem(d * 0.39 + Y * 0.36, d * 0.52 + _rad(a + s * 1.57) * 0.21 + Y * 0.68, 0.039, 1)
				if kind == "winter":
					_gem(d * 0.41, d * 1.12 + Y * 0.3, 0.055, 0)
					_stroke(PackedVector3Array([d * 0.91 + Y * 0.12, _rad(a+PI/6) * 0.57 + Y * 0.22, _rad(a+PI/3) * 0.91 + Y * 0.12]), 0.027, 1)
		"wind":
			for i in 3:
				var a := i * 2.11
				_arc(0.38, 0, a, 3.15, 0.084, i % 2, 0.87, 0.64, 0.14)
				_arc(0.41, 0.08, a+0.18, 3.27, 0.017, 1, 0.68, 0.77, 0.15)
		"vortex":
			for i in 4:
				_arc(0.24, 0, i*PI/2, 8.3, 0.06, i % 2, 1.81, 0.76, 0.12)
				_arc(0.46, 0.12, i*PI/2, 6.67, 0.017, 1, 1.09, 0.54, 0.07)
		"bolt":
			for i in 7:
				var a := TAU * i / 7.0
				var path := PackedVector3Array()
				for j in 10:
					var s := j / 9.0
					var k := sin(75.3 * i + 1.97 * j)
					path.push_back(_rad(a + 0.27 * k) * s + Y * (0.16 + 0.1*k + 0.6 * pow(1.0-s, 5.0)))
				_stroke(path, 0.049, i % 2)
				_stroke(PackedVector3Array([path[4], path[4] + Y * 0.17, _rad(a - 0.3) * 0.71 + Y * 0.59]), 0.025, 1, _rad(a))
		"basalt", "fall":
			var meteor := kind == "fall"
			for i in 8:
				var a := i * PI / 4
				var d := _rad(a)
				var h := 0.21 + 0.24 * (i % 2)
				_gem(d * 0.23, d * (1.04 if meteor else 0.72) + Y * h, 0.083, 0)
				var p := _rad(a + PI/8)
				var q := _rad(a + PI/4)
				_stroke(PackedVector3Array([d * 0.6, p * 0.8 + Y * h, q * 0.6]), 0.04, 1, p)
				if meteor:
					_gem(p * 0.48 + Y * 0.24, p * 0.84 + Y * (0.74 + 0.18 * cos(i * 14.0)), 0.036, 1)
		"sun", "eclipse":
			var eclipse := kind == "eclipse"
			for i in 12:
				var a := i * PI / 6
				var d := _rad(a)
				var p := PackedVector3Array()
				for j in 25:
					var s := j / 24.0
					var r := 0.23 + 0.74 * sin(s * PI)
					p.push_back(_rad(a + 0.19 * sin(s * TAU)) * r + Y * (0.06 + (r*r) * (0.17 + 0.21 * (i % 2))))
				_stroke(p, 0.025 if eclipse else 0.04, i % 2)
				_gem(d * 0.74 + Y * 0.15, d + Y * (0.63 if eclipse else 0.4), 0.031, 1)
			_arc(0.57, 0.15, 0, TAU, 0.02, 1)
			if eclipse:
				for k in 3:
					_arc(0.9, 0.76, k*TAU/3, TAU*0.91, 0.021, k%2, 0, 0, (k-1) * 0.55)
		"lantern":
			_arc(2.08,0,0,TAU,0.065,1,0,0,0.66)
			_arc(1.69,0,0,TAU,0.047,0,0,0,-1.18)
			for i in 8:
				var a := TAU*i/8
				var p := _rad(a)*2.08 + Y*sin(a)*0.66
				_gem(p - Y*0.43, p + Y*0.44, 0.16, i%2)
			for s in [1.0,-1.0]:
				_gem(Y*s*1.18, Y*s*3.04, 0.44, 0)
		"moon", "orrery", "rewind":
			var large := kind != "moon"
			_arc(0.91, 0.13, 0.42, 5.19, 0.092 if not large else 0.026, 0, 0.02, 0, 0.18)
			_arc(0.66, 0.16, 2.84, 5.56, 0.051 if not large else 0.014, 1, 0.09, 0, -0.26)
			if large:
				for i in 24:
					var d := _rad(TAU * i / 24)
					_gem(d * 0.77 + Y * 0.12, d + Y * (0.35 if i % 3 == 0 else 0.16), 0.025 if i%3 == 0 else 0.014, i%2)
				_arc(0.8, 0.36, 0.0, TAU, 0.018, 1, 0, 0, 0.44)
			else:
				_star(4, 0.31, 0.048, 0.19)
		"guard":
			_arc(0.95, 0, 0, TAU, 0.016, 0)
			for i in 6:
				var a := TAU * i / 6
				var p := _rad(a)
				var q := _rad(a + PI/3)
				var d := _rad(a + PI/6)
				_stroke(PackedVector3Array([p, d * 0.72 + Y * 0.17, q]), 0.035, 1)
				_stroke(PackedVector3Array([p, d * 0.36 + Y * 0.23, q]), 0.019, 0, Y, 0.8)
				_gem(p * 0.78, p * 1.08, 0.049, 1)
			_star(8, 0.32, 0.031, 0.25)
		"cranes":
			for i in 2:
				var a := PI * i
				_arc(0.16, 0, a, 2.12, 0.044, 0, 1.23, 0.77)
				var d := _rad(a + 2.12)
				for side in [-1, 1]:
					var p := d * 0.9 + Y * 1.22
					var wing: Vector3 = _rad(a + 2.12 + 0.39 * side) * 0.96 + Y * 1.49
					_stroke(PackedVector3Array([p, p.lerp(wing,0.52) - d * 0.17, wing]), 0.075, 1)
		"wings":
			for sign_x in [-1.0,1.0]:
				for i in 4:
					var path := PackedVector3Array()
					for j in 19:
						var t := j / 18.0
						var x := (0.42 + 0.73*t) * (1.0 - i*0.10)      # it begins beside her coat's hem, not in it
						var z := (0.09 + i*0.09 - 0.46*t*t)
						path.push_back(Vector3(x * sign_x,-0.77*t,z))
					_stroke(path,0.048 - i*0.007,i%2,Vector3.FORWARD)
		"knot":
			for side in [-1.0,1.0]:
				var path := PackedVector3Array()
				for j in 53:
					var t := j/52.0 * TAU
					path.push_back(Vector3(cos(t), 0.49*sin(t)+t*0.033, sin(2.0*t)*0.51*side))
				_stroke(path,0.04,1 if side>0 else 0)
			_star(4,0.46,0.056,0.15)
		"cross":
			for i in 4:
				var a := TAU * i / 4
				_arc(0.19, 0, a, 3.78, 0.066, i % 2, 0.69, 0.76, 0.26)
				_gem(_rad(a)*0.21, _rad(a)*1.08 + Y*0.19, 0.052, i % 2)
		_:
			return null
	return _finish()
