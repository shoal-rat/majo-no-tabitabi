extends "res://systems/story/kit/handwork.gd"
## The made bed of the four rooms (hearths.gd): the bake has a box for the mattress, one for the pillow, one for the cover;
## over them go a quilt that hangs down on three sides, its hem stitched, the linen turned back over it, a plump pillow
## with the dent of a head, and a head end with posts. The head is at -z, the floor at y 0.
##   Bed.model(tint) → ArrayMesh (one for each colour of quilt)

const HOME := Color("4f8f88")
const INN := Color("5378a6")
const SHEETS := [Color("cfc6b8"), Color("f1eadc"), Color("fffaf0")]
const WALNUT := Color("7b4c33")

static var _models := {}


static func model(tint: Color) -> ArrayMesh:
	if not _models.has(tint):
		_models[tint] = new()._bed(tint)
	return _models[tint]


func _bed(tint: Color) -> ArrayMesh:
	for s: float in [-1.0, 1.0]:                                                      # the head end: posts, a rail with a bow
		board(Vector3(s * 0.955, 0.80, -1.40), Vector3(0.095, 1.60, 0.115), WALNUT, Basis.IDENTITY, 0.014)
		turn(Vector3(s * 0.955, 1.60, -1.40), PackedVector2Array([Vector2(0.040, -0.01), Vector2(0.030, 0.020), Vector2(0.052, 0.050), Vector2(0.050, 0.085), Vector2(0.001, 0.112)]),
			[WALNUT, WALNUT.darkened(0.2), WALNUT.lightened(0.12), WALNUT.lightened(0.2), WALNUT.lightened(0.2)], 10)
		board(Vector3(s * 0.955, 0.36, 1.455), Vector3(0.085, 0.72, 0.085), WALNUT, Basis.IDENTITY, 0.012)
	for i in 7:
		var x := (i - 3) * 0.262
		board(Vector3(x, 1.475 + 0.035 * cos(x * 1.7), -1.40), Vector3(0.268, 0.085, 0.185), WALNUT.lightened(0.05 * (i % 2)), Basis(F, -0.055 * x), 0.014)
	_quilt(tint)
	_turn_back()
	_pillow()
	return build()


## u -1..1 across, v 0..1 from the head to the foot: the quilt's own height, and its fall over the edge.
func _quilt(tint: Color) -> void:
	var rim := tint.darkened(0.42)
	var band := Color("e6d3a6")
	var across := [-1.62, -1.60, -1.52, -1.50, -1.28, -1.06, -1.0, -0.93, -0.78, -0.62, -0.45, -0.30, -0.15, 0.0, 0.15, 0.30, 0.45, 0.62, 0.78, 0.93, 1.0, 1.06, 1.28, 1.50, 1.52, 1.60, 1.62]
	var along := [-0.34, -0.30, -0.16, 0.02, 0.20, 0.38, 0.56, 0.74, 0.92, 1.10, 1.26, 1.38, 1.455, 1.485, 1.50, 1.52]
	var rows := []
	var cols := []
	for j in along.size():
		var z: float = along[j]
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		var foot := smoothstep(1.38, 1.50, z)
		for i in across.size():
			var u: float = across[i]
			var over := maxf(absf(u) - 1.0, 0.0) / 0.62                             # 0 on top … 1 at the hem
			var fold := sin(z * 11.0 + signf(u) * 1.3) * 0.6 + sin(z * 23.0 + u) * 0.3
			var x := clampf(u, -1.0, 1.0) * 0.925 + signf(u) * (0.018 + 0.030 * over + 0.016 * over * fold)
			if over == 0.0:
				x = u * 0.94
			var puff := 0.012 * sin(u * 12.0) * sin(z * 12.0) + 0.018 * (1.0 - u * u) + 0.007 * sin(u * 3.1 + z * 2.0)
			var y := 0.962 + puff * (1.0 - over) - 0.030 * smoothstep(0.86, 1.0, absf(u)) - (0.47 + 0.022 * fold) * over
			y -= foot * (1.0 - over) * 0.05
			row.append(Vector3(x, y, z + 0.012 * over * sin(z * 7.0)))
			var seam := absf(sin(u * 6.0 + z * 6.0)) * absf(sin(u * 6.0 - z * 6.0))      # quilted in lozenges: the seams lie deeper
			var c := tint.darkened(0.16 * (1.0 - smoothstep(0.0, 0.35, seam))).lightened(0.07 * smoothstep(0.4, 1.0, seam))
			c = c.darkened(0.26 * over * (0.5 - 0.5 * fold))
			if (absf(u) > 1.50 and absf(u) < 1.61) or (z > 1.0 and z < 1.12 and over < 0.8):
				c = band.darkened(0.25 * over * (0.5 - 0.5 * fold))
			elif absf(u) >= 1.60:
				c = rim
			tone.append(c)
		rows.append(row)
		cols.append(tone)
	var drop := [[1.555, 0.84], [1.565, 0.70], [1.570, 0.57], [1.575, 0.50]]                 # and down over the foot
	for d: Array in drop:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in across.size():
			var u: float = across[i]
			var over := maxf(absf(u) - 1.0, 0.0) / 0.62
			var fold := sin(u * 9.0) * 0.6 + sin(u * 21.0 + 1.0) * 0.3
			var at: Vector3 = rows[along.size() - 1][i]
			row.append(Vector3(at.x, minf(at.y, float(d[1]) + 0.010 * fold), float(d[0]) - 0.05 * over + 0.014 * fold * (1.0 - over)))
			tone.append(tint.darkened(0.14 + 0.20 * (0.5 - 0.5 * fold)) if d[1] > 0.55 else band.darkened(0.2))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)


## The linen folded back over the quilt's upper end.
func _turn_back() -> void:
	var rows := []
	var cols := []
	for q: Array in [[-0.395, 0.835], [-0.365, 0.955], [-0.30, 0.992], [-0.18, 0.994], [-0.085, 0.990], [-0.070, 0.978]]:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 25:
			var u := (i / 12.0 - 1.0) * 1.42
			var over := maxf(absf(u) - 1.0, 0.0) / 0.42
			var ripple := sin(u * 5.0 + 0.6) * 0.5 + sin(u * 13.0) * 0.25
			row.append(Vector3(clampf(u, -1.0, 1.0) * 0.952 + signf(u) * 0.034 * over, float(q[1]) + 0.010 * ripple * (1.0 - over) - 0.030 * smoothstep(0.86, 1.0, absf(u)) - 0.34 * over,
				float(q[0]) + 0.012 * sin(u * 7.0)))
			tone.append((SHEETS[1] as Color).lerp(SHEETS[2], 0.5 + 0.5 * ripple).lerp(SHEETS[0], 0.55 * over + (0.7 if float(q[0]) < -0.38 else 0.0)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)


func _pillow() -> void:
	var rows := []
	var cols := []
	for j in 11:
		var v := j / 5.0 - 1.0
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		for i in 15:
			var u := i / 7.0 - 1.0
			var full := pow(maxf(1.0 - pow(absf(u), 3.4), 0.0), 0.42) * pow(maxf(1.0 - pow(absf(v), 2.8), 0.0), 0.46)
			var dent := exp(-(u * u * 9.0 + (v - 0.15) * (v - 0.15) * 5.0))
			var crease := sin(u * 9.0 + v * 4.0) * 0.5 * (1.0 - dent)
			var ear := 1.0 + 0.055 * pow(absf(u * v), 3.0)
			row.append(Vector3(u * 0.665 * ear, 0.812 + 0.225 * full - 0.055 * dent + 0.007 * crease, -0.875 + v * 0.345 * ear))
			tone.append((SHEETS[0] as Color).lerp(SHEETS[1], smoothstep(0.0, 0.6, full)).lerp(SHEETS[2], smoothstep(0.75, 1.0, full) * 0.8).darkened(0.09 * dent + 0.05 * maxf(-crease, 0.0)))
		rows.append(row)
		cols.append(tone)
	sheet(rows, cols)
