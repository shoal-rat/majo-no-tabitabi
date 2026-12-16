class_name BroomMesh
extends RefCounted
## Her birch broom as one vertex-coloured mesh, a port of the web's journey-props.js buildBroom(): the turned shaft
## along the seat contact curve (broom-contact.js shaftProfile), 57 slightly curled twigs in six bark tones with a side
## twig on every third, and six twine wraps. Along +Z (her facing); the twig bundle sits behind (-0.46 … -1.17).

const SHAFT := "966b4d"
const TWINE := "66513f"
const TONES := ["8c6146", "9e7352", "b3895f", "aa7857", "7f5d49", "c59b6e"]

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = _build()
	return _mesh


## The shaft axis (web shaftProfile: the sculpted shaft about the side-saddle pivot, scaled 1.18 along its length).
static func shaft_rows() -> Array:
	var rows := []
	for i in 26:
		var h := 0.36 + (1.447 - 0.36) * i / 25.0
		var u := (h - 0.36) / (1.447 - 0.36)
		var x := 0.007 * sin(TAU * u) + 0.003 * sin(TAU * 2.3 * (h - 0.36))
		var y := 0.005 * sin(PI * u)
		var r := 0.0226 - 0.0032 * _smooth(u) - 0.0012 * _smooth((h - 0.72) / 0.08) * _smooth((1.33 - h) / 0.08)
		# Narrow the branch only under the hands. Keep the seat and twine
		# full thickness. Each grip spans the rider's reach adjustment.
		var z := (h - 0.9) * 1.18
		var grip := smoothstep(0.065, 0.147, absf(z)) * (1.0 - smoothstep(0.318, 0.405, absf(z)))
		rows.append([x + 0.0032, y - 0.005, z, lerpf(r, 0.0164, grip)])
	rows.append_array([[0.006, -0.007, 0.679, 0.017], [0.008, -0.007, 0.72, 0.011], [0.008, -0.007, 0.734, 0.002]])
	return rows


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _build() -> ArrayMesh:
	var b := {"p": [], "c": [], "i": []}   # plain Arrays: appended in place
	sweep(b, shaft_rows(), SHAFT, 15)
	var rs := 1937   # the web's LCG, same draws
	for n in 57:
		var a := n * 2.399963
		var rr := sqrt((n + 0.5) / 57.0)
		var x := cos(a) * rr
		var y := sin(a) * rr
		rs = (rs * 1664525 + 1013904223) & 0xFFFFFFFF
		var k := 0.9 + rs / 4294967296.0 * 0.21
		rs = (rs * 1664525 + 1013904223) & 0xFFFFFFFF
		var z := -0.94 - 0.23 * rs / 4294967296.0
		sweep(b, [
			[x * 0.023, y * 0.022, -0.459, 0.005],
			[x * 0.041, y * 0.034, -0.56, 0.015 * k],
			[x * 0.075, y * 0.063 + 0.005, -0.697, 0.021 * k],
			[x * 0.13, y * 0.1 + 0.024, -0.85, 0.017 * k],
			[x * 0.148, y * 0.113 + 0.052, z + 0.1, 0.009 * k],
			[x * 0.16 + 0.009 * sin(a * 3.0), y * 0.117 + 0.086, z, 0.0012],
		], TONES[n % TONES.size()], 6)
		if n % 3 == 0:
			sweep(b, [
				[x * 0.104, y * 0.08 + 0.016, -0.79, 0.005],
				[x * 0.145 + 0.018, y * 0.11 + 0.047, -0.91, 0.003],
				[x * 0.173 + 0.015, y * 0.127 + 0.1, z - 0.03, 0.0007],
			], TONES[(n + 2) % TONES.size()], 5)
	for zr in [[-0.49, 0.031], [-0.501, 0.033], [-0.511, 0.035], [-0.523, 0.037], [-0.557, 0.044], [-0.567, 0.046]]:
		var pts := []
		for s in 23:
			var a := TAU * s / 22.0
			pts.append([zr[1] * cos(a), zr[1] * 0.86 * sin(a), zr[0] + 0.0015 * cos(3.0 * a), 0.0042])
		sweep(b, pts, TWINE, 6)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays(b))
	return m


static func arrays(b: Dictionary) -> Array:
	# smooth vertex normals from the web's counter-clockwise triangles (three computeVertexNormals), then the
	# triangles go out clockwise (Godot's front faces)
	var pos := PackedVector3Array(b.p)
	var idx := PackedInt32Array(b.i)
	var nrm := PackedVector3Array()
	nrm.resize(pos.size())
	for t in range(0, idx.size(), 3):
		var pa := pos[idx[t]]
		var pb := pos[idx[t + 1]]
		var pc := pos[idx[t + 2]]
		var fn := (pc - pb).cross(pa - pb)
		nrm[idx[t]] += fn
		nrm[idx[t + 1]] += fn
		nrm[idx[t + 2]] += fn
	for v in nrm.size():
		nrm[v] = nrm[v].normalized() if nrm[v].length_squared() > 0.0 else Vector3.UP
	var out := PackedInt32Array()
	out.resize(idx.size())
	for t in range(0, idx.size(), 3):
		out[t] = idx[t]
		out[t + 1] = idx[t + 2]
		out[t + 2] = idx[t + 1]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray(b.c)
	arrays[Mesh.ARRAY_INDEX] = out
	return arrays


## One rod: rings of `sides` vertices along the rows [x, y, z, radius], capped at both ends (web maker().rod).
## Vertex colours are linear like the web's (three converts the hex once; the cel shader reads COLOR raw).
static func sweep(b: Dictionary, rows: Array, col: String, sides: int) -> void:
	var path := []
	for r in rows:
		path.append(Vector3(r[0], r[1], r[2]))
	var base: int = b.p.size()
	var color := Color(col).srgb_to_linear()
	var n := rows.size()
	for k in n:
		var t: Vector3 = (path[mini(k + 1, n - 1)] - path[maxi(0, k - 1)]).normalized()
		var right := (Vector3(0, 0, 1) if absf(t.y) > 0.9 else Vector3(0, 1, 0)).cross(t).normalized()
		var normal := t.cross(right).normalized()
		for s in sides:
			var a := TAU * s / sides
			var r: float = rows[k][3]
			b.p.append(path[k] + right * (r * cos(a)) + normal * (r * sin(a)))
			var light := 0.96 + 0.04 * sin(a * 3.0 + k * 0.23)
			b.c.append(Color(color.r * light, color.g * light, color.b * light))
			if k < n - 1:
				var a0 := base + k * sides + s
				var b0 := base + k * sides + (s + 1) % sides
				b.i.append_array([a0, b0, a0 + sides, b0, b0 + sides, a0 + sides])
	for s in range(1, sides - 1):
		b.i.append_array([base, base + s + 1, base + s])
		var j := base + (n - 1) * sides
		b.i.append_array([j, j + s, j + s + 1])
