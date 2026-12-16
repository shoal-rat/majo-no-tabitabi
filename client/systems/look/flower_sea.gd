extends RefCounted
## The flower sea's look (chapter three's clearing; docs/systems/look.md "The flower sea"): the heads and the loose
## petals, painted once by tools/look/gen-flowers.mjs (render/tex/flower_*.png) and shaded by render/flower_head.gdshader
## and render/flower_petal.gdshader. All static; built once and shared.
##
##   const FlowerSea = preload("res://systems/look/flower_sea.gd")
##   FlowerSea.head_mesh() → ArrayMesh      one clump: a main head (10 segments) and four side heads (8, 6, 6, 6) as cups
##                                           of two rings, four stalks, a card of painted side views (a bunch, UV2.x 16) and a
##                                           bed of heads seen from above (UV2.x 24); 120 tris. The shader shapes it per band (UV = the disc
##                                           coordinate, UV2.x = the head 0..4, + 8 on a stalk vertex, UV2.y unused)
##   FlowerSea.horizon_mesh() → ArrayMesh    only the 60 non-degenerate triangles of a distant clump. Keeps
##                                           the complete central cup for the scripted five-point star.
##   FlowerSea.head_material() → ShaderMaterial   the heads' own look (systems/look sets it on the world:
##                                           world.set_source_look(SOURCE, head_mesh(), head_material(), false))
##   FlowerSea.head_shader() → Shader       the heads' shader (the story's K5 copy patches its code)
##   FlowerSea.stem_mesh() → ArrayMesh / stem_material()   the stems (world source STEMS): a camera-facing strip of
##                                           three segments and two leaves (10 tris; render/flower_stem.gdshader)
##   FlowerSea.petal_mesh() → ArrayMesh     one loose petal: a 4 cm card, cupped across and curled along (8 tris)
##   FlowerSea.petals(p: CPUParticles3D, size_min, size_max)   dress a particle system as loose petals (mesh,
##                                           material, tumble, a random seed per particle); colours = band colours
##   FlowerSea.band_gradient(cols: Array) → Gradient   an initial-colour ramp of band colours (sRGB in, linear out)

const SOURCE := "flowerSea:heads"
const STEMS := "flowerSea:stems"
const STEM_SHADER := "res://render/flower_stem.gdshader"
const HEADS_TEX := "res://render/tex/flower_heads.png"
const HEADS_MASK := "res://render/tex/flower_heads_m.png"
const BED_TEX := "res://render/tex/flower_bed.png"
const BED_MASK := "res://render/tex/flower_bed_m.png"
const SEA_BANDS := "res://render/tex/flower_sea_bands.png"   # the band of each spot (tools/look/gen-sea-bands.py)
const PETALS_TEX := "res://render/tex/flower_petals.png"
const HEAD_SHADER := "res://render/flower_head.gdshader"
const PETAL_SHADER := "res://render/flower_petal.gdshader"
## the clump: [segments, rotation of the polygon] per head (the shader places, sizes and tilts them)
enum Form { CUP, STAR, FAN, FIELD, SPECK }
const HEADS := [[10, 0.0], [8, 0.4], [6, 1.1], [6, 2.3], [6, 0.7]]
const RING := 0.42     # the inner ring (cup) as a fraction of the head radius
const PETAL_LEN := 0.04
const PETAL_W := 0.034

static var _head_mesh: ArrayMesh
static var _horizon: ArrayMesh
static var _head_mat: ShaderMaterial
static var _petal_mesh: ArrayMesh
static var _stem_mesh: ArrayMesh
static var _stem_mat: ShaderMaterial
static var _petal_mat: ShaderMaterial


static func head_shader() -> Shader:
	return load(HEAD_SHADER)


static func head_mesh() -> ArrayMesh:
	if not _head_mesh:
		_head_mesh = _model(Form.CUP)
		_head_mesh.set_meta("horizon_mesh", horizon_mesh())
		_head_mesh.set_meta("fresh_mesh", _model(Form.FAN))
		_head_mesh.set_meta("field_mesh", _model(Form.FIELD))
		_head_mesh.set_meta("speck_mesh", _model(Form.SPECK))
	return _head_mesh


static func horizon_mesh() -> ArrayMesh:
	if not _horizon:
		_horizon = _model(Form.STAR)
	return _horizon


## STAR retains the entire scripted centre. Fresh cups collapse their
## inner rings at 7.5 m. The two handheld distances retain both layers
## of colour with living geometry on top of them.
static func _model(form: Form) -> ArrayMesh:
	var remote := form != Form.CUP
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for id in (1 if form == Form.SPECK else HEADS.size()):
		var seg: int = HEADS[id][0]
		if form == Form.FIELD or form == Form.SPECK:
			seg = 6 if id == 0 else 4
		var rot: float = HEADS[id][1]
		var outer := 1.0 / cos(PI / seg)   # the polygon round the painted disc (radius 1), not inside it
		var c := v.size()
		_vert(v, n, uv, uv2, Vector2.ZERO, id)
		if remote and (form != Form.STAR or id > 0):
			# Beyond ring_far the shader collapses the entire inner ring
			# to the centre. Send a fan with the identical rim instead.
			for k in seg:
				var a := rot + TAU * k / seg
				_vert(v, n, uv, uv2, Vector2(cos(a), sin(a)) * outer, id)
				idx.append_array([c, c + 1 + (k + 1) % seg, c + 1 + k])
			continue
		for k in seg:
			var a := rot + TAU * k / seg
			_vert(v, n, uv, uv2, Vector2(cos(a), sin(a)) * RING, id)
		for k in seg:
			var a := rot + TAU * k / seg
			_vert(v, n, uv, uv2, Vector2(cos(a), sin(a)) * outer, id)
		for k in seg:
			var k1 := (k + 1) % seg
			idx.append_array([c, c + 1 + k1, c + 1 + k])
			idx.append_array([c + 1 + k, c + 1 + seg + k1, c + 1 + seg + k])
			idx.append_array([c + 1 + k, c + 1 + k1, c + 1 + seg + k1])
	# The side stalks are already discarded at 16 m in the vertex shader.
	for id in range(1, 1 if remote else HEADS.size()):
		var c := v.size()
		for s in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)]:
			v.append(Vector3(0.0, -0.5 * s.y, 0.0))
			n.append(Vector3.UP)
			uv.append(s)
			uv2.append(Vector2(8 + id, 0))
		idx.append_array([c, c + 1, c + 2, c + 1, c + 3, c + 2])
	var cc := v.size()   # the bunch card: UV across 0..1, down 0..1 (the shader faces it to the camera)
	for s in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		v.append(Vector3((s.x - 0.5) * 2.0, -2.0 * s.y, 0.0))
		n.append(Vector3.UP)
		uv.append(s)
		uv2.append(Vector2(16, 0))
	idx.append_array([cc, cc + 1, cc + 2, cc + 1, cc + 3, cc + 2])
	var bc := v.size()   # the bed: UV over the tile 0..1 (the shader lays it flat under the stem top)
	for s in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		v.append(Vector3((s.x - 0.5) * 2.0, -1.0, (s.y - 0.5) * 2.0))
		n.append(Vector3.UP)
		uv.append(s)
		uv2.append(Vector2(24, 0))
	idx.append_array([bc, bc + 1, bc + 2, bc + 1, bc + 3, bc + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-3.5, -4.0, -3.5), Vector3(7.0, 5.0, 7.0))   # model units (× the head's ~0.13–0.33 m)
	m.resource_name = ["flowerSea head clump", "flowerSea distant fans", "flowerSea bloom", "flowerSea ribbons", "flowerSea horizon"][form]
	return m


static func _vert(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, d: Vector2, id: int) -> void:
	# Actual elevation comes from the shader. Keep the CPU envelope
	# constant even on the more widely circumscribed four-spoke cups.
	v.append(Vector3(d.x * 0.15, 0.05 * minf(d.length(), 1.0 / cos(PI / 6.0)), d.y * 0.15))
	n.append(Vector3.UP)
	uv.append(d)
	uv2.append(Vector2(id, 0))


static func head_material() -> ShaderMaterial:
	if _head_mat:
		return _head_mat
	var m := ShaderMaterial.new()
	m.shader = head_shader()
	m.set_shader_parameter("heads_tex", load(HEADS_TEX))
	m.set_shader_parameter("heads_m", load(HEADS_MASK))
	m.set_shader_parameter("bed_tex", load(BED_TEX))
	m.set_shader_parameter("bed_m", load(BED_MASK))
	if ResourceLoader.exists(SEA_BANDS):
		m.set_shader_parameter("sea_bands", load(SEA_BANDS))
		m.set_shader_parameter("has_bands", true)
	m.set_shader_parameter("look_noise", Look.noise())
	m.resource_name = "look flowerSea heads"
	_head_mat = m
	return m


static func stem_mesh() -> ArrayMesh:
	if _stem_mesh:
		return _stem_mesh
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var ys := [0.0, 0.35, 0.7, 1.0]
	for i in ys.size():   # the stem: UV.x across (-1, 1), UV.y foot .. top
		for x in [-1.0, 1.0]:
			v.append(Vector3(x * 0.1, ys[i], 0.0))
			n.append(Vector3.BACK)
			uv.append(Vector2(x, ys[i]))
			uv2.append(Vector2.ZERO)
		if i > 0:
			var a := (i - 1) * 2
			idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	for leaf in [1, 2]:   # two leaves: UV.x across, UV.y base .. tip
		var c := v.size()
		for t in [0.0, 0.5, 1.0]:
			for x in [-1.0, 1.0]:
				v.append(Vector3(x * 0.5, 0.1 * leaf, t))
				n.append(Vector3.UP)
				uv.append(Vector2(x, t))
				uv2.append(Vector2(leaf, 0))
		idx.append_array([c, c + 1, c + 2, c + 1, c + 3, c + 2, c + 2, c + 3, c + 4, c + 3, c + 5, c + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-6.0, 0.0, -6.0), Vector3(12.0, 1.05, 12.0))   # x, z in the bake's ~3.5 cm units
	m.resource_name = "flowerSea stem"
	# flower_stem.gdshader collapses the entire stalk at 30 m.
	m.set_meta("stalk_limit", 30.0)
	_stem_mesh = m
	return m


static func stem_material() -> ShaderMaterial:
	if _stem_mat:
		return _stem_mat
	var m := ShaderMaterial.new()
	m.shader = load(STEM_SHADER)
	m.set_shader_parameter("look_noise", Look.noise())
	m.resource_name = "look flowerSea stems"
	_stem_mat = m
	return m


static func petal_mesh() -> ArrayMesh:
	if _petal_mesh:
		return _petal_mesh
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	# Rolled margins with a narrow foot and a gently notched lip.
	for j in 6:
		var t := float(j) / 5.0
		var width := 0.41 + 0.59 * sin(PI * (0.82 * t + 0.016))
		for i in 5:
			var u := float(i) / 4.0
			var edge := u * 2.0 - 1.0
			var x := edge * 0.5 * PETAL_W * width
			var y := PETAL_LEN * (t - 0.5 - 0.06 * t * t * cos(edge * TAU))
			var z := PETAL_W * edge * edge * 0.22 - PETAL_LEN * (0.21 * t * t + 0.073 * t * edge)
			v.append(Vector3(x, y, z))
			n.append(Vector3(-edge * 0.52 + t * 0.073, 0.42 * t, 1.0).normalized())
			uv.append(Vector2(u, 1.0 - t))
	for j in 5:
		for i in 4:
			var a := j * 5 + i
			idx.append_array([a, a + 1, a + 5, a + 1, a + 6, a + 5])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3.ONE * -0.04, Vector3.ONE * 0.08)
	m.resource_name = "flowerSea petal"
	_petal_mesh = m
	return m


static func petal_material() -> ShaderMaterial:
	if _petal_mat:
		return _petal_mat
	var m := ShaderMaterial.new()
	m.shader = load(PETAL_SHADER)
	m.set_shader_parameter("petal_tex", load(PETALS_TEX))
	m.set_shader_parameter("look_noise", Look.noise())
	m.resource_name = "look flowerSea petals"
	_petal_mat = m
	return m


## Dress a particle system as loose petals: the petal card and its material, sizes size_min..size_max (m, the petal's
## length), a tumble (the shader spins each petal about its own axis at the particle's angular velocity) and a random
## seed per particle (anim offset 0..1). Its colours stay the caller's (band colours, linear).
static func petals(p: CPUParticles3D, size_min := 0.022, size_max := 0.05) -> void:
	p.mesh = petal_mesh()
	p.material_override = petal_material()
	p.scale_amount_min = size_min / PETAL_LEN
	p.scale_amount_max = size_max / PETAL_LEN
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -420.0
	p.angular_velocity_max = 420.0
	p.anim_offset_min = 0.0
	p.anim_offset_max = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## An initial-colour ramp (one colour per particle, never changing in flight) of band colours given as sRGB.
static func band_gradient(cols: Array, offsets: Array = []) -> Gradient:
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var off := PackedFloat32Array()
	var lin := PackedColorArray()
	for i in cols.size():
		off.append(float(offsets[i]) if i < offsets.size() else float(i) / cols.size())
		lin.append((cols[i] as Color).srgb_to_linear())
	g.offsets = off
	g.colors = lin
	return g
