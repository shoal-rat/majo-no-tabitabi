extends "res://systems/world/atelier_mesh.gd"
## Short moss rosettes with a pair of bowed sporophytes. One reusable
## clump, one short-range draw per group of moss cushions. Roots come
## from the actual sculpt faces, including overhangs, not terrain height.
const MOSS_TIP := 27
const STIPE := Color("bd7132")
const CASE := Color("efbc58")
const SHADES := [Color("94b946"), Color("59873d"), Color("b2c852"), Color("779840")]
const LIMIT := 520
var _rosette: ArrayMesh


func _sprig(at: Vector3, dir: Vector3, height: float, hue: Color) -> void:
	var side := U.cross(dir) * height * 0.19
	var stem := at + U * height
	var shoulder := stem * 0.63 + at * 0.37 + dir * (0.32 * height)
	var tip := stem + dir * (0.89 * height)
	var normal := (U - dir * 0.58).normalized()
	var i := _p.size()
	point(at, normal, hue.darkened(0.35), MOSS_TIP, 0.0)
	point(shoulder - side, normal, hue, MOSS_TIP, 0.51)
	point(shoulder + side, normal, hue.darkened(0.13), MOSS_TIP, 0.51)
	point(tip, normal, hue.lightened(0.11), MOSS_TIP, 1.0)
	_tri.append_array(PackedInt32Array([i, i+1, i+2, i+2, i+1, i+3]))


func _capsule(a: Vector3, d: Vector3, h: float) -> void:
	var side := U.cross(d)
	var p := a + h * (U + 0.24 * d)
	var q := p + 0.029 * d + U * 0.017
	var wing := side * 0.0028
	var mid := p.lerp(q, 0.58)
	var i := _p.size()
	for c in [-1, 1]:
		var x: Vector3 = wing * c
		point(a + x, d, STIPE.darkened(0.32), MOSS_TIP, 0.0)
		point(p + x, d, STIPE, MOSS_TIP, 0.88)
		point(mid + x * 3.4, U, CASE, MOSS_TIP, 0.95)
		point(q + x * 0.7, U, CASE.lightened(0.12), MOSS_TIP, 1.0)
	for j in 3:
		var b := i + j
		_tri.append_array(PackedInt32Array([b, b+4, b+1, b+1, b+4, b+5]))


func _model() -> ArrayMesh:
	if not _rosette:
		for j in 11:
			var d := radial(j * 2.4)
			var k := 0.4 + 0.2 * (j % 4)
			_sprig(d * 0.032 * (1.0 - k) - 0.002 * U, d, 0.035 + 0.052 * k, SHADES[j % SHADES.size()])
		_capsule(R * 0.009, (R + F).normalized(), 0.131)
		_capsule(-R * 0.011, -R, 0.101)
		_rosette = build()
	return _rosette


## Twelve numbers a clump (its transform, as a multimesh takes it). An
## area-weighted deterministic sample. The original index buffer can
## change between exports, but re-entering the same tile gives the same
## clumps. Clamp the amount of detail even on unusually large sites.
func scatter(surface: Array) -> PackedFloat32Array:
	if not (surface[Mesh.ARRAY_INDEX] is PackedInt32Array and surface[Mesh.ARRAY_COLOR] is PackedColorArray):
		return PackedFloat32Array()
	var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var tint: PackedColorArray = surface[Mesh.ARRAY_COLOR]
	var rng := RandomNumberGenerator.new()
	rng.seed = 6383
	var placed := PackedFloat32Array()
	for j in range(0, index.size(), 3):
		var a := points[index[j]]
		var u := points[index[j+1]] - a
		var v := points[index[j+2]] - a
		var n := v.cross(u)
		if n.y < 0.0:
			n = -n
		if n.y < 0.001:
			continue
		var density := 2.8
		if tint.size() == points.size():
			# Densest near the dim selvedge of each tuft.
			density += 5.2 * (1.0 - smoothstep(0.12, 0.23, tint[index[j]].g))
		var count := mini(4, floori(0.5 * n.length() * density + rng.randf()))
		if count == 0:
			continue
		n = n.normalized()
		var frame := axis_basis(n)
		for k in count:
			var x := rng.randf()
			var y := rng.randf()
			if x + y > 1.0:
				x = 1.0 - x
				y = 1.0 - y
			var pivot := a + u * x + v * y - n * 0.006
			var basis := frame.rotated(n, rng.randf_range(-PI, PI))
			basis = basis.scaled(Vector3.ONE * rng.randf_range(0.35, 1.2))
			placed.append_array([basis.x.x, basis.y.x, basis.z.x, pivot.x, basis.x.y, basis.y.y, basis.z.y, pivot.y,
				basis.x.z, basis.y.z, basis.z.z, pivot.z])
			if placed.size() >= LIMIT * 12:
				return placed
	return placed


## Which of the bake's materials (materials.json) moss grows on: the soft caps of the sculpted rocks. They share their tags
## with masonry and unpainted props, and their numbers differ between the dry and the flooded bake.
static func grows_on(row: Dictionary) -> bool:
	var ud = row.get("userData")
	var lk = ud.get("look") if ud is Dictionary else null
	return lk is Dictionary and str(row.get("name", "")) == "+svc" and str(ud.get("surface", "")) == "none" \
		and (row.get("map") == null or int(row["map"]) < 0) and not bool(row.get("transparent", false)) \
		and is_equal_approx(float(lk.get("rim", 0)), 0.3) and is_equal_approx(float(lk.get("wrap", 0)), 0.5)


func attach(mi: MeshInstance3D, surface: int, material: Material) -> void:
	if mi.has_node("MossTips"):
		return
	var known: Dictionary = mi.get_meta(&"moss", {})   # mesh_notes.gd
	var placed: PackedFloat32Array = known[surface] if known.has(surface) else scatter(mi.mesh.surface_get_arrays(surface))
	if placed.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _model()
	batch.instance_count = placed.size() / 12
	batch.buffer = placed
	var node := MultiMeshInstance3D.new()
	node.name = "MossTips"
	node.multimesh = batch
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 52.0
	node.visibility_range_end_margin = 4.0
	node.extra_cull_margin = 0.17
	mi.add_child(node)
