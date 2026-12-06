class_name TrialSculpt
extends RefCounted
## Sculpted activity props (web errands-props.js sculptedProp, wilds-pages.js carve): the vertex-coloured GLBs in
## assets/web/models/sculpt/<file>.glb, two or three LODs (nodes <file>_LOD0..2), toon materials from the manifest's
## `mats` knobs (Look.apply). Used by the ring gates, the page sites and the errands' props.
##
##   TrialSculpt.make("ring_willow", {k = 2.5, glow = mat, cast = false}) -> Node3D | null
##   TrialSculpt.glow_material(color, k, {additive, alpha}) -> ShaderMaterial   (web glowDynamic; "glow" param)
##   TrialSculpt.set_glow(mat, k)
## LOD plan (web lodPlan): mobile / low start on LOD1; med LOD0 to 14k m, LOD1 to 42k m; high LOD0 to 22k m, LOD1 to
## 64k m, then LOD2. A surface whose material is named Glow_* takes opts.glow, or is dropped without one.

const DIR := "res://assets/web/models/sculpt/"

static var _scenes: Dictionary = {}


static func exists(file: String) -> bool:
	return ResourceLoader.exists(DIR + file + ".glb")


static func make(file: String, opts: Dictionary = {}) -> Node3D:
	var path := DIR + file + ".glb"
	var ps: PackedScene = _scenes.get(path)
	if ps == null:
		if not ResourceLoader.exists(path):
			return null
		ps = load(path) as PackedScene
		if ps == null:
			return null
		_scenes[path] = ps
	var root := ps.instantiate() as Node3D
	if root == null:
		return null
	root.name = str(opts.get("name", file))
	var cls = _look()
	if cls:
		cls.apply(root, "sculpt_" + file, {"outline": false})
	var glow = opts.get("glow")
	var cast: bool = opts.get("cast", true)
	var plan := _lod_plan(float(opts.get("k", 1.0)))
	for lod in root.get_children():
		var lv := _lod_index(str(lod.name))
		var rng: Array = plan.get(lv, [])
		for mi in _meshes(lod):
			for i in mi.mesh.get_surface_count():
				var src: Material = mi.mesh.surface_get_material(i)
				var nm := src.resource_name if src else ""
				if nm.begins_with("Glow"):
					mi.set_surface_override_material(i, glow if glow is Material else _hidden())
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lv < 0:
				continue
			if rng.is_empty():
				mi.visible = false
				continue
			mi.visibility_range_begin = float(rng[0])
			mi.visibility_range_end = float(rng[1])
	return root


## [[begin, end] per LOD index]; a missing index is not drawn (web lodPlan, k scales the distances).
static func _lod_plan(k: float) -> Dictionary:
	var q: Dictionary = G.quality if G.quality is Dictionary else {}
	var tier := str(q.get("name", "high"))
	if bool(q.get("mobile", false)):
		return {1: [0.0, 12.0 * k], 2: [12.0 * k, 0.0]}
	if tier == "low":
		return {1: [0.0, 24.0 * k], 2: [24.0 * k, 0.0]}
	if tier == "med":
		return {0: [0.0, 14.0 * k], 1: [14.0 * k, 42.0 * k], 2: [42.0 * k, 0.0]}
	return {0: [0.0, 22.0 * k], 1: [22.0 * k, 64.0 * k], 2: [64.0 * k, 0.0]}


static func _lod_index(n: String) -> int:
	var i := n.rfind("_LOD")
	if i < 0:
		return -1
	return int(n.substr(i + 4))


static func _meshes(n: Node) -> Array:
	var out: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		out.append(n)
	return out.filter(func(m): return m.mesh != null)


static func _look():
	if ResourceLoader.exists("res://systems/look/look.gd"):
		return load("res://systems/look/look.gd")
	return null


static var _hidden_mat: StandardMaterial3D
static func _hidden() -> Material:
	if _hidden_mat == null:
		_hidden_mat = StandardMaterial3D.new()
		_hidden_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hidden_mat.albedo_color = Color(0, 0, 0, 0)
	return _hidden_mat


## web glowDynamic(color, k): an unshaded emissive material whose strength changes at run time (set_glow).
## opts: additive (bool), alpha (0..1, transparent when < 1), cull (false = double-sided).
static func glow_material(color: Color, k := 1.0, opts: Dictionary = {}) -> ShaderMaterial:
	var variant := "glow_add" if opts.get("additive", false) else ("glow_alpha" if float(opts.get("alpha", 1.0)) < 1.0 else "glow")
	if not _glow_shaders.has(variant):
		_glow_shaders[variant] = load("res://systems/trials/%s.gdshader" % variant)
	var m := ShaderMaterial.new()
	m.shader = _glow_shaders[variant]
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("glow", k)
	m.set_shader_parameter("alpha", float(opts.get("alpha", 1.0)))
	m.set_shader_parameter("use_vc", 1.0 if opts.get("vertex_color", variant == "glow_add") else 0.0)
	if variant != "glow":
		m.render_priority = 1
	return m


static var _glow_shaders: Dictionary = {}


static func set_glow(m: Material, k: float) -> void:
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("glow", k)


static func toon(color: Color, opts: Dictionary = {}) -> Material:
	var cls = _look()
	if cls:
		return cls.toon(color, opts)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m
