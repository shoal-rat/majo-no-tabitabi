@tool
extends RefCounted
## Fit the short-haired householder. The original costume pass shortened
## only the eye materials, then dropped the cheek below a hard cut. That
## opened two dark slits under the lids even in the neutral pose.
##
## The GLB keeps the original expression *deltas*. Lift all absolute keys
## back to the same face space first. No other character data is needed.
static func unwarp(p: Vector3, eye: bool) -> Vector3:
	var y := p.y
	var lower := not eye and y > 1.279 and y < 1.383
	if eye:
		y = 1.4 + (y - 1.4) / 0.72
	elif lower:
		y = 1.355 + (y - 1.345) * (0.076 / (0.086 if y > 1.345 else 0.066))
	var cheek := maxf(0.0, 1.0 - absf(y - 1.355) / 0.076)
	var scale_x := (1.0 + 0.112 * (0.42 + 0.58 * cheek)) * (1.0 + 0.04 * cheek)
	return Vector3(p.x / scale_x, y, p.z - (0.005 * cheek if lower else 0.0))


static func align(base: Array, shapes: Array[Array], eye: bool) -> void:
	var neutral: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var original := neutral.duplicate()
	for i in original.size():
		original[i] = unwarp(neutral[i], eye)
	for row in shapes:
		var points: PackedVector3Array = row[Mesh.ARRAY_VERTEX]
		if points == neutral:
			row[Mesh.ARRAY_VERTEX] = original
			continue
		for i in points.size():
			points[i] = original[i] + (points[i] - neutral[i])
		row[Mesh.ARRAY_VERTEX] = points
	base[Mesh.ARRAY_VERTEX] = original


## Warp the solid face, lid, lash and eyeball together. Keep the square
## jaw, lower brow, smaller eye opening and broad mouth. The bridge of
## the nose separates the two sockets without a discontinuity.
static func sculpt(p: Vector3) -> Vector3:
	var x := absf(p.x)
	var h := p.y
	var cheek := 1.0 - smoothstep(0.017, 0.083, absf(h - 1.354))
	var front := smoothstep(0.005, 0.052, p.z)
	var orbit := front * (1.0 - smoothstep(0.021, 0.050, absf(h - 1.397)))
	orbit *= smoothstep(0.004, 0.019, x) * (1.0 - smoothstep(0.052, 0.078, x))
	var temple := 1.0 - smoothstep(1.405, 1.45, h)
	var jaw := 1.0 - smoothstep(1.333, 1.385, h)
	var mouth := front * (1.0 - smoothstep(0.015, 0.034, x)) * (1.0 - smoothstep(0.013, 0.027, absf(h - 1.345)))
	var bridge := front * (1.0 - smoothstep(0.0, 0.016, x)) * (1.0 - smoothstep(0.0, 0.025, absf(h - 1.372)))
	var dx := x * (0.047 + 0.105 * cheek + 0.115 * jaw + 0.148 * mouth)
	dx -= (x - 0.033) * 0.123 * orbit
	var dy := -0.013 * jaw - 0.0018 * cheek * temple
	dy -= orbit * ((h - 1.398) * 0.338 + (x - 0.031) * 0.02)
	var dz := 0.006 * jaw + 0.003 * bridge + 0.0013 * cheek * front
	var chin := 1.0 - smoothstep(0.0, 0.033, x)
	dy += 0.0028 * jaw * front * chin
	# The body still carries the matching, unscaled seam at the nape.
	# Taper the entire sculpt before it reaches that open edge of the head.
	return p + smoothstep(0.021, 0.059, p.z) * Vector3(signf(p.x) * dx, dy, dz)


## The last band of the lash atlas is the brow. Thicken it by moving its
## two edges, taper at the temples and keep the original expression keys.
static func brow(base: Array, shapes: Array[Array], mat: StandardMaterial3D) -> Material:
	var uv: PackedVector2Array = base[Mesh.ARRAY_TEX_UV]
	var colors := PackedColorArray()
	colors.resize(uv.size())
	colors.fill(Color.WHITE)
	for i in uv.size():
		if uv[i].y > 0.67:
			colors[i] = Color("7d7075").srgb_to_linear()
	base[Mesh.ARRAY_COLOR] = colors
	_brow(base, uv)
	for shape in shapes:
		_brow(shape, uv)
	var line := mat.duplicate() as StandardMaterial3D
	line.vertex_color_use_as_albedo = true
	return line


static func _brow(d: Array, uv: PackedVector2Array) -> void:
	var points: PackedVector3Array = d[Mesh.ARRAY_VERTEX].duplicate()
	for i in points.size():
		if uv[i].y > 0.67:
			var p := points[i]
			var t := clampf((absf(p.x) - 0.018) / 0.037, 0.0, 1.0)
			var edge := 1.0 if uv[i].y < 0.8 else -1.0
			p.y += (0.00053 + 0.00091 * (1.0 - t)) * edge - 0.0023 + 0.0019 * (1.0 - t)
			p.z += 0.0014
			points[i] = p
	d[Mesh.ARRAY_VERTEX] = points
