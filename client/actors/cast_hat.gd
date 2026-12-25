@tool
extends RefCounted
## Continue the real slope of the brim into the crown. A band separately
## swept along the tip spline can slice through the turned brim. Lay each
## band on the finished crown and fasten the student's bow to that band.
## The sheet under the brim meets the upper one along the rim.
const Islands := preload("res://actors/cloth_islands.gd")
const STRIDE := 43
const ROWS := 32
const BRIM := 66
var _net := PackedVector3Array()
var _rim := PackedVector3Array()          # the brim's outer edge
var _inner := PackedVector3Array()        # the lower sheet's edge at the crown,
var _outer := PackedVector3Array()        # the one outside,
var _gap := PackedVector3Array()          # and how far that one rises


static func layers(part: MeshInstance3D) -> Dictionary:
	var role := str(part.name).get_slice("_", 0)
	var hat := part.get_parent().get_node_or_null(role + "_hat") as MeshInstance3D
	var silk := part.get_parent().get_node_or_null(role + "_hatRibbon") as MeshInstance3D
	if not hat or not silk or not hat.mesh or not silk.mesh:
		return {}
	var top := hat.mesh.surface_get_arrays(0)
	var ribbon := silk.mesh.surface_get_arrays(0)
	var cutter = new()
	if not cutter._crown(top) or not cutter._silk(ribbon, role):
		return {}
	var out := {hat.name: top, silk.name: ribbon}
	var lining := part.get_parent().get_node_or_null(role + "_hatUnder") as MeshInstance3D
	if lining and lining.mesh:
		var under := lining.mesh.surface_get_arrays(0)
		if cutter._lining(under):
			out[lining.name] = under
			var dust := part.get_parent().get_node_or_null(role + "_starDust") as MeshInstance3D
			if dust and dust.mesh:
				var stars := dust.mesh.surface_get_arrays(0)
				cutter._dust(stars)
				out[dust.name] = stars
	return out


func _crown(a: Array) -> bool:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var rim := PackedVector3Array()
	var grid := PackedInt32Array()
	rim.resize(BRIM + 1)
	_rim.resize(BRIM + 1)
	grid.resize(STRIDE * (ROWS + 1))
	grid.fill(-1)
	for panel in Islands.panels(a):
		if panel.size() == grid.size():
			for i in panel:
				var x := roundi(uv[i].x * (STRIDE - 1))
				var y := roundi((1.0 - uv[i].y) * ROWS)
				grid[y * STRIDE + x] = i
		elif panel.size() == (BRIM + 1) * 6:
			for i in panel:
				if uv[i].y < 0.001:
					rim[roundi(uv[i].x * BRIM)] = p[i]
				elif uv[i].y > 0.999:
					_rim[roundi(uv[i].x * BRIM)] = p[i]
	if grid.has(-1) or rim.has(Vector3.ZERO):
		return false
	_net.resize(grid.size())
	for x in STRIDE:
		# Brim starts at the face, the crown starts at the right temple.
		var u := fposmod(0.25 - float(x) / (STRIDE - 1), 1.0) * BRIM
		var j := floori(u)
		var join := rim[j].lerp(rim[j + 1], u - j)
		var radial := Vector3(join.x, 0, join.z + 0.013).normalized()
		var correction := join + radial * 0.0015 - Vector3.UP * 0.006 - p[grid[x]]
		for y in ROWS + 1:
			var k := y * STRIDE + x
			var index := grid[k]
			p[index] += correction * (1.0 - smoothstep(0.0, 0.39, float(y) / ROWS))
			_net[k] = p[index]
	a[Mesh.ARRAY_VERTEX] = p
	return true


## The lower sheet hung 6 mm below the upper one, and from a face's height her hair showed between the two.
func _lining(a: Array) -> bool:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	_inner.resize(BRIM + 1)
	_outer.resize(BRIM + 1)
	_gap.resize(BRIM + 1)
	for i in p.size():
		var x := roundi(uv[i].x * BRIM)
		if uv[i].y < 0.001:
			_outer[x] = p[i]
			_gap[x] = _rim[x] - p[i]
		elif uv[i].y > 0.999:
			_inner[x] = p[i]
	if _inner.has(Vector3.ZERO) or _outer.has(Vector3.ZERO) or _rim.has(Vector3.ZERO):
		return false
	for i in p.size():
		var out := 1.0 - uv[i].y
		p[i] += _gap[roundi(uv[i].x * BRIM)] * out * out
	a[Mesh.ARRAY_VERTEX] = p
	return true


## The star dust under Fran's brim (ten vertices a star) goes with the cloth it lies on.
func _dust(a: Array) -> void:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in range(0, p.size(), 10):
		var near := INF
		var lift := Vector3.ZERO
		for x in BRIM + 1:
			var from := Vector2(_inner[x].x, _inner[x].z)
			var along := Vector2(_outer[x].x, _outer[x].z) - from
			var to := Vector2(p[i].x, p[i].z) - from
			var out := to.dot(along) / along.length_squared()
			var off := (to - along * out).length()
			if out > 0.0 and off < near:
				near = off
				lift = _gap[x] * minf(out * out, 1.0)
		for k in range(i, mini(i + 10, p.size())):
			p[k] += lift
	a[Mesh.ARRAY_VERTEX] = p


func _silk(a: Array, role: String) -> bool:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bands := []
	var bows := []
	for panel in Islands.panels(a):
		if panel.size() == 305:
			var mean := 0.0
			for i in panel:
				mean += p[i].y
			bands.append([mean / panel.size(), panel])
		elif panel.size() == 135:
			bows.append(panel)
	bands.sort_custom(func(x, y): return x[0] < y[0])
	# Up the crown: a band's middle, half its width, its slant, and where round the crown it stands highest. The older witch
	# wears two broad ones wound aslant; the model's other two rings go.
	var spans := [Vector4(0.126, 0.049, 0.012, 0.155)]
	if role == "fran":
		spans = [Vector4(0.118, 0.034, 0.055, 0.02), Vector4(0.232, 0.032, 0.030, 0.14)]
	if bands.size() < spans.size():
		return false
	var spare := {}
	for k in bands.size():
		var span: Vector4 = spans[mini(k, spans.size() - 1)]
		for i in bands[k][1]:
			var u := uv[i].x
			p[i] = _over(u, span.x + span.y * (1.0 - 2.0 * uv[i].y) + span.z * cos(TAU * (u - span.w)))
			if k >= spans.size():
				spare[i] = true
	if not spare.is_empty():
		var tri: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for i in range(0, tri.size(), 3):
			if not spare.has(tri[i]):
				kept.append_array(tri.slice(i, i + 3))
		a[Mesh.ARRAY_INDEX] = kept
	if not bows.is_empty():
		var clasp := _over(0.887, 0.133)
		for panel in bows:
			for i in panel:
				var q := p[i] - Vector3(0.065, 1.527, -0.055)
				q.y += maxf(0.0, q.x) * 0.58
				p[i] = clasp + q
	a[Mesh.ARRAY_VERTEX] = p
	return true


func _over(u: float, t: float) -> Vector3:
	var x := u * (STRIDE - 1)
	var y := t * ROWS
	var col := mini(floori(x), STRIDE - 2)
	var row := floori(y)
	var i := row * STRIDE + col
	var a := _net[i]
	var b := _net[i + 1]
	var c := _net[i + STRIDE]
	var d := _net[i + STRIDE + 1]
	var lo := a.lerp(b, x - col)
	var hi := c.lerp(d, x - col)
	var n := (hi - lo).cross(b - a + d - c).normalized()
	return lo.lerp(hi, y - row) + n * 0.0028
