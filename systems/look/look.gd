class_name Look
extends Node
## look — material assignment at load and the quality tier on the renderer. Port of web src/core/assets.js toonify()
## + src/actors/celmat.js makeCelMaterial / buildOutlines + the manifest `mats` tags. See docs/systems/look.md.
##
## For other systems (all static, work without the system node):
##   Look.apply(node, asset_id = "", opts = {})  convert every mesh under node: characters (a J_Bip_C_Head bone) and
##       creatures (any Skeleton3D) get the cel shader + ink outline, everything else the world toon shader with the
##       manifest's `mats` knobs. opts: character, creature (bool overrides), outline (default true), flora (bool),
##       emissive_glow (bool). Returns node. Safe to call twice (converted materials are kept).
##   Look.toon(color, opts) → ShaderMaterial    hand-built world material (web toon()/flat()); opts: look {rim, spec,
##       specPower, wrap, shadowTint, trans, band}, surface (kind name, sets the rim like the web), vertex_color, texture
##   Look.cel(src_material, kind, extra) → ShaderMaterial   one character material (kind: cloth skin face hair eye line fur)
##   Look.kind_of(material_name) → String       the web's material-name → cel kind rule
##   Look.manifest() → Dictionary               assets/web/manifest.json (synced) rows by asset id
##   Look.grass_clear(grass_node, zones)          where grass stays off or short: room floors, pool water, the web's
##       settlements, city box, crown ring, flower sea, farm plots; Look.grass_clear_at(zones, x, z, ground) → the
##       factor on the CPU (1 = untouched, 0 = bare)
## System node (G.sys("look")): apply_quality(row), set_look(name), quality.

const SURFACE_RIM := {"stone": 0.045, "rock": 0.055, "plaster": 0.035, "wood": 0.065, "bark": 0.055, "thatch": 0.08,
	"paper": 0.09, "cloth": 0.07, "earth": 0.035, "tile": 0.08, "paint": 0.09, "metal": 0.20}
const LOOK_DEFAULTS := {"rim": 0.3, "spec": 0.0, "specPower": 24.0, "wrap": 0.4, "shadowTint": 1.0, "trans": 0.0, "band": 0.0}
## web celmat.js PRESET: p = [terminator, softness, rim, shadow weight], q = [warm band, hair spec, sheen, self light],
## k = shade multiplier, g = grain
const PRESET := {
	"cloth": {"p": [0.5, 0.05, 0.55, 1.0], "q": [0.0, 0.0, 0.12, 0.0], "k": 0.5, "g": 0.07},
	"skin": {"p": [0.46, 0.06, 0.6, 1.0], "q": [0.25, 0.0, 0.0, 0.0], "k": 0.66, "g": 0.03},
	"face": {"p": [0.4, 0.08, 0.45, 0.55], "q": [0.22, 0.0, 0.0, 0.0], "k": 0.78, "g": 0.018},
	"hair": {"p": [0.5, 0.05, 0.6, 1.0], "q": [0.0, 1.0, 0.0, 0.0], "k": 0.5, "g": 0.04},
	"eye": {"p": [0.3, 0.2, 0.0, 0.3], "q": [0.0, 0.0, 0.0, 0.12], "k": 0.86, "g": 0.0},
	"line": {"p": [0.3, 0.2, 0.0, 0.3], "q": [0.0, 0.0, 0.0, 0.0], "k": 0.9, "g": 0.0},
	"fur": {"p": [0.48, 0.07, 0.6, 1.0], "q": [0.0, 0.0, 0.18, 0.0], "k": 0.52, "g": 0.06},
}
const GARMENT := {"p": [0.47, 0.1, 0.68, 1.0], "q": [0.0, 0.0, 0.05, 0.0], "k": 0.6, "g": 0.06}
## rim, sheen, grain, glint per garment finish (web FINISH)
const FINISH := {"stretch": [0.17, 0.11, 0.035, 0.0], "voile": [0.20, 0.08, 0.06, 0.0], "wool": [0.15, 0.035, 0.15, 0.0],
	"linen": [0.19, 0.06, 0.10, 0.0], "leather": [0.30, 0.15, 0.085, -0.5], "brass": [0.61, 0.15, 0.012, 0.56], "glass": [0.53, 0.12, 0.005, 0.8]}
const KINDS := {"cloth": 0, "skin": 1, "face": 2, "hair": 3, "eye": 4, "line": 5, "fur": 6}
const COOL := Color(0.78, 0.82, 1.0)
const WARM := Color(1.0, 0.8, 0.82)
## parts that never cast shadow-map shadows (web celify `tiny`)
## Grass rings per tier (web flora/grass.js RINGS): cell m, inner m, outer m, blades per cell, segments, width k.
const GRASS_RINGS := {
	"high": [[0.8, 0.0, 4.5, 104, 3, 1.0], [0.8, 3.5, 13.0, 80, 3, 1.0], [1.25, 10.0, 30.0, 56, 2, 1.9],
		[2.2, 24.0, 62.0, 44, 1, 2.6], [3.6, 50.0, 125.0, 26, 1, 4.2]],
	"med": [[0.9, 0.0, 4.5, 96, 3, 1.1], [0.9, 3.5, 13.0, 76, 2, 1.1], [1.5, 9.0, 30.0, 46, 2, 2.1],
		[2.8, 24.0, 60.0, 36, 1, 3.0], [4.2, 48.0, 100.0, 16, 1, 4.6]],
}
## Where grass stays off (Look.grass_clear): at most 32 boxes / discs and 8 settlements near the camera
## (render/grass.gdshader arrays), regrowth band [0, 1] m (web grass.js homeEdge), picked again every 16 m she moves;
## a farm ring reaches 200 m from its village (web paddyFarm).
const GRASS_CLEAR_MAX := 32
const GRASS_SETTLE_MAX := 8
const GRASS_CLEAR_BAND := [0.0, 1.0]
const GRASS_CLEAR_STEP := 16.0
const FARM_REACH := 200.0
## Rice hills on the young and ripe plots (render/grass.gdshader paddy_crops) out to PADDY_REACH m from the camera,
## where the terrain's far rice paint takes over (the web keeps hills to 60 m). Cost at high with a screen of paddies:
## +0.34 ms at 16 m, +0.88 at 24, +1.09 at 38. Off, those beds are bare and the terrain paints them.
const PADDY_CROPS := true
const PADDY_REACH := 16.0
## The terrain's lawn detail tiles (web terrain/detail.js GRASS and CLOVER, 2.4 m and 1.5 m tiles).
const LAWN_TILES := {"lawn_tex": "res://render/tex/ground_grass.png", "lawn_nrm": "res://render/tex/ground_grass_n.png",
	"clover_tex": "res://render/tex/ground_clover.png", "clover_nrm": "res://render/tex/ground_clover_n.png"}
const TINY := "Eye|FaceEyeline|FaceEyelash|FaceBrow|FaceMouth|FaceLines|HairBack|cloth_trim|cloth_foot"

static var _shaders := {}
static var _noise: Texture2D
static var _manifest = null
static var _converted := {}      # source material → converted material (shared across clones)
static var _re_tiny: RegEx

var quality: Dictionary = {}


func setup() -> void:
	quality = G.quality
	apply_quality(quality)
	# the baked world (systems/world, r1-bake) builds its materials through this hook; null keeps its own
	if G.has_sys("world") and "material_factory" in G.sys("world"):
		G.sys("world").material_factory = Look.world_material
	if G.params.has("look-test"):
		var scene: PackedScene = load("res://scenes/look_test.tscn")
		if scene and G.world_root:
			G.world_root.add_child(scene.instantiate())


## Apply a tier row of data/quality.json to the viewport and the sky / post (G.quality by default).
func apply_quality(q: Dictionary) -> void:
	quality = q
	# the 3D renders in the sky's HDR view (systems/sky view); without it, in the root viewport
	var sky = G.sys("sky") if G.has_sys("sky") else null
	var vp: Viewport = sky.view if sky and sky.get("view") else get_viewport()
	if vp:
		var scale := float(q.get("render_scale", 1.0))
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if scale < 0.999 and bool(q.get("fsr", true)) else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = scale
		# web decision: MSAA (+ SMAA / sharpen) and no temporal AA: flora alpha and swaying meshes would ghost
		var msaa := int(q.get("msaa", 4))
		vp.msaa_3d = Viewport.MSAA_4X if msaa >= 4 else Viewport.MSAA_2X if msaa >= 2 else Viewport.MSAA_DISABLED
		vp.use_taa = bool(q.get("taa", false)) and vp.scaling_3d_mode != Viewport.SCALING_3D_MODE_FSR2
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(q.get("fxaa", false)) else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.mesh_lod_threshold = float(q.get("lod_threshold", 1.0))
	if sky:
		sky.apply_quality(q)


func set_look(name: String) -> void:
	var sky = G.sys("sky")
	if sky:
		sky.set_look(name)


# ---- static API ---------------------------------------------------------------------------------------------------

static func shader(name: String) -> Shader:
	if not _shaders.has(name):
		_shaders[name] = load("res://render/%s.gdshader" % name)
	return _shaders[name]


static func noise() -> Texture2D:
	if _noise == null:
		_noise = load("res://render/tex/noise4.png")
	return _noise


static func manifest() -> Dictionary:
	if _manifest == null:
		_manifest = {}
		var path := "res://assets/web/manifest.json"
		if FileAccess.file_exists(path):
			var v = JSON.parse_string(FileAccess.get_file_as_string(path))
			if v is Dictionary:
				_manifest = v
	return _manifest


static func kind_of(n: String) -> String:
	var r := RegEx.new()
	for pair in [["(?i)^Face$|_Face$|FaceSkin", "face"], ["(?i)EyeWhite|EyeIris|EyeHighlight|Eye$", "eye"],
			["(?i)FaceEyeline|FaceEyelash|FaceBrow|FaceMouth", "line"], ["(?i)Hair", "hair"], ["(?i)^Body$|Skin", "skin"],
			["(?i)Fox|Tail|Ear|Fur", "fur"]]:
		r.compile(pair[0])
		if r.search(n):
			return pair[1]
	return "cloth"


static func _extras(m: Material) -> Dictionary:
	if m and m.has_meta("extras") and m.get_meta("extras") is Dictionary:
		return m.get_meta("extras")
	return {}


static func _base(src: Material) -> Dictionary:
	var d := {"color": Color.WHITE, "tex": null, "alpha": 0.0, "blend": false, "vc": false, "cull": BaseMaterial3D.CULL_BACK,
		"emission": Color.BLACK, "emission_k": 0.0}
	if src is BaseMaterial3D:
		var b: BaseMaterial3D = src
		d["color"] = b.albedo_color
		d["tex"] = b.albedo_texture
		d["vc"] = b.vertex_color_use_as_albedo
		d["cull"] = b.cull_mode
		if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
			d["alpha"] = b.alpha_scissor_threshold if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.5
		elif b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			d["blend"] = true
			d["alpha"] = 0.5   # round 1: blended parts (eye highlights, face lines) draw as alpha-scissor cut-outs
		if b.emission_enabled:
			d["emission"] = b.emission
			d["emission_k"] = b.emission_energy_multiplier
	return d


static func _finish_material(m: ShaderMaterial, d: Dictionary) -> void:
	m.set_shader_parameter("albedo", d["color"])
	if d["tex"]:
		m.set_shader_parameter("albedo_tex", d["tex"])
	m.set_shader_parameter("use_vertex_color", d["vc"])
	m.set_shader_parameter("alpha_scissor", d["alpha"])
	m.set_shader_parameter("look_noise", noise())
	var e: Color = d["emission"]
	m.set_shader_parameter("emission_col", e)
	m.set_shader_parameter("emission_k", d["emission_k"] if e.r + e.g + e.b > 0.01 else 0.0)


## World / prop material from knobs (web toon() / flat(); opts.look overrides, opts.surface sets the rim).
static func toon(color: Color, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader("toon")
	var d := {"color": color, "tex": opts.get("texture"), "alpha": float(opts.get("alpha_scissor", 0.0)), "vc": bool(opts.get("vertex_color", false)),
		"emission": opts.get("emission", Color.BLACK), "emission_k": float(opts.get("emission_k", 1.0))}
	_finish_material(m, d)
	set_knobs(m, str(opts.get("surface", "")), opts.get("look", {}), str(opts.get("name", "")))
	return m


## look_a / look_b of a toon material from a surface kind + look knobs (web refreshLook).
static func set_knobs(m: ShaderMaterial, surface: String, look: Dictionary, mat_name := "") -> void:
	var flora := mat_name.to_lower().begins_with("flora")
	var L := LOOK_DEFAULTS.duplicate()
	L["rim"] = SURFACE_RIM.get(surface, 0.12 if flora else LOOK_DEFAULTS["rim"])
	if flora:
		L["trans"] = 0.55
	for k in look:
		L[k] = float(look[k])
	m.set_shader_parameter("look_a", Vector4(L["rim"], L["spec"], L["wrap"], L["shadowTint"]))
	m.set_shader_parameter("look_b", Vector4(L["trans"], L["specPower"], L["band"], 0.0))


static func _toon_from(src: Material, tag: Dictionary, glow: bool) -> Material:
	var d := _base(src)
	var m := ShaderMaterial.new()
	m.shader = shader("toon")
	if glow:
		d["emission_k"] = 2.5
	_finish_material(m, d)
	var ex := _extras(src)
	var surface := str(tag.get("surface", ex.get("surface", "paint")))
	set_knobs(m, surface, tag.get("look", ex.get("look", {})), src.resource_name if src else "")
	m.resource_name = src.resource_name if src else "toon"
	return m


## One character / creature material (web makeCelMaterial).
static func cel(src: Material, kind := "", extra := {}) -> ShaderMaterial:
	var n := src.resource_name if src else ""
	if kind == "":
		kind = kind_of(n)
	var ex := _extras(src)
	var garment := bool(ex.get("garment", false)) and kind == "cloth"
	var pr: Dictionary = GARMENT if garment else PRESET.get(kind, PRESET["cloth"])
	var shade := Color(1, 1, 1)
	var sc = ex.get("shadeColor")
	if sc is Array and sc.size() >= 3:
		shade = Color(float(sc[0]), float(sc[1]), float(sc[2]))
	var l := (shade.r + shade.g + shade.b) / 3.0
	if l > 0.001:
		shade = shade * (1.0 / maxf(l, 0.5))
	var tone := WARM if kind == "skin" or kind == "face" else COOL
	shade = shade.lerp(tone, 0.5) * tone * (float(pr["k"]) * float(extra.get("shadeK", 1.0)))
	var p: Array = pr["p"].duplicate()
	var q: Array = pr["q"].duplicate()
	var g := [float(pr["g"]), 0.0, 1.0 if garment else 0.0, 0.0]
	if garment:
		var f: Array = FINISH.get(str(ex.get("finish", "linen")), FINISH["linen"])
		p[2] = f[0]; q[2] = f[1]; g[0] = f[2]; q[3] = f[3]
	if kind == "skin" or kind == "face":
		p[2] *= 0.55
	if kind == "hair" and str(ex.get("hairStyle", "")) == "silver-witch":
		q[3] = 1.0; p[2] = 0.18
	if kind == "eye" and n.findn("Highlight") >= 0:
		q[3] = 0.6
	if kind == "eye" and n.findn("Iris") >= 0:
		q[3] = 0.2
	var d := _base(src)
	var m := ShaderMaterial.new()
	m.shader = shader("cel")
	_finish_material(m, d)
	m.set_shader_parameter("kind", KINDS.get(kind, 0))
	m.set_shader_parameter("cel_p", Vector4(p[0], p[1], p[2], p[3]))
	m.set_shader_parameter("cel_q", Vector4(q[0], q[1], q[2], q[3]))
	m.set_shader_parameter("cel_g", Vector4(g[0], g[1], g[2], g[3]))
	m.set_shader_parameter("shade_tint", Vector3(shade.r, shade.g, shade.b))
	m.set_shader_parameter("tint_k", 0.35 if kind == "skin" or kind == "face" else 1.0)
	m.resource_name = n
	if d["blend"]:
		m.render_priority = 1
	return m


## Tree / bush / plant material (flora shader): leaves sway and glow through, trunks stay stiff.
static func flora_material(src: Material, leaf: bool, height: float) -> ShaderMaterial:
	var d := _base(src)
	var m := ShaderMaterial.new()
	m.shader = shader("flora")
	m.set_shader_parameter("albedo", d["color"])
	if d["tex"]:
		m.set_shader_parameter("albedo_tex", d["tex"])
	m.set_shader_parameter("use_vertex_color", d["vc"])
	m.set_shader_parameter("alpha_scissor", d["alpha"])
	m.set_shader_parameter("look_noise", noise())
	m.set_shader_parameter("leaf", 1.0 if leaf else 0.0)
	m.set_shader_parameter("look_a", Vector4(0.28 if leaf else 0.055, 0.0, 0.55 if leaf else 0.4, 1.0))
	m.set_shader_parameter("look_b", Vector4(0.75 if leaf else 0.0, 24.0, 0.0, 0.0))
	m.set_shader_parameter("sway_h", maxf(height, 0.5))
	m.resource_name = src.resource_name if src else "flora"
	return m


static func outline_for(m: ShaderMaterial, kind: String) -> ShaderMaterial:
	var o := ShaderMaterial.new()
	o.shader = shader("outline")
	o.set_shader_parameter("albedo", m.get_shader_parameter("albedo"))
	var t = m.get_shader_parameter("albedo_tex")
	if t:
		o.set_shader_parameter("albedo_tex", t)
	o.set_shader_parameter("alpha_scissor", m.get_shader_parameter("alpha_scissor"))
	o.set_shader_parameter("weight", 0.5 if kind == "face" else 0.85 if kind == "hair" else 1.0)
	return o


static func _has_bone(root: Node, bone: String) -> bool:
	for s in root.find_children("*", "Skeleton3D", true, false):
		if (s as Skeleton3D).find_bone(bone) >= 0:
			return true
	return false


## Convert every mesh under root (web toonify). asset_id picks the manifest row (its `mats` knobs).
static func apply(root: Node, asset_id := "", opts := {}) -> Node:
	if root == null:
		return root
	var row: Dictionary = manifest().get(asset_id, {}) if asset_id != "" else {}
	var mats: Dictionary = row.get("mats", {}) if row.get("mats") is Dictionary else {}
	var skinned := not root.find_children("*", "Skeleton3D", true, false).is_empty()
	var character: bool = opts.get("character", _has_bone(root, "J_Bip_C_Head"))
	var creature: bool = not character and bool(opts.get("creature", skinned))
	var outline: bool = opts.get("outline", true)
	var glow: bool = opts.get("emissive_glow", false)
	var flora: bool = opts.get("flora", asset_id.begins_with("tree_") or asset_id.begins_with("plant_") or asset_id.begins_with("bush_"))
	var size: Array = row.get("size", [1, 1, 1]) if row.get("size") is Array else [1, 1, 1]
	var height := float(size[1]) / maxf(float(row.get("scale", 1.0)), 1e-3)
	if _re_tiny == null:
		_re_tiny = RegEx.new()
		_re_tiny.compile(TINY)
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var tiny := false
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			if src is ShaderMaterial and (src as ShaderMaterial).shader in [shader("toon"), shader("cel")]:
				continue
			var key: Resource = src if src else mi.mesh
			var m: Material
			if _converted.has(key):
				m = _converted[key]
			elif flora:
				var fn := src.resource_name.to_lower() if src else ""
				m = flora_material(src, not (fn.contains("trunk") or fn.contains("bark") or fn.contains("stem") or fn.contains("wood")), height)
				_converted[key] = m
			elif character or creature:
				var n := src.resource_name if src else ""
				var kind := kind_of(n) if character else ("eye" if n.findn("eye") >= 0 else "fur")
				var cm := cel(src, kind)
				var d := _base(src)
				if outline and not d["blend"] and kind != "eye" and kind != "line":
					cm.next_pass = outline_for(cm, kind)
				m = cm
				_converted[key] = m
			else:
				var n2 := src.resource_name if src else ""
				m = _toon_from(src, mats.get(n2, {}), glow)
				_converted[key] = m
			# three's GLTFLoader turns vertex colours on whenever the primitive has COLOR_0; Godot's importer doesn't always
			if m is ShaderMaterial and mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
				(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
			mi.set_surface_override_material(i, m)
			if character and src and _re_tiny.search(src.resource_name):
				tiny = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tiny else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


## One grass patch: B blades in an S x S m cell (web grass.js patch geometry: soft clumps of blades leaning outward,
## ~1/5 loose between them). All vertices of a blade sit at its root; render/grass.gdshader grows it on the ground.
static func grass_patch(cell: float, blades: int, segs: int, seed := 7) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var centres: Array[Vector2] = []
	var clump_h: Array[float] = []
	for cy in 2:
		for cx in 2:
			centres.append(Vector2((cx + 0.2 + 0.6 * rng.randf()) * 0.5, (cy + 0.2 + 0.6 * rng.randf()) * 0.5) * cell)
			clump_h.append(0.1 + 0.9 * rng.randf())
	var g := int(ceil(sqrt(float(blades))))
	for b in blades:
		var root: Vector2
		var yaw: float
		var ch := 0.0
		if rng.randf() < 0.2:
			root = Vector2((b % g + rng.randf()) / g, (b / g % g + rng.randf()) / g) * cell
			yaw = rng.randf() * TAU
		else:
			var ci := rng.randi() % centres.size()
			var a := rng.randf() * TAU
			root = centres[ci] + Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * 0.16 * cell
			yaw = a + rng.randf_range(-0.4, 0.4)
			ch = clump_h[ci]
		root = Vector2(fposmod(root.x, cell), fposmod(root.y, cell))
		var col := Color(fposmod(yaw, TAU) / TAU, rng.randf(), rng.randf(), rng.randf())
		var u2 := Vector2(rng.randf(), ch)
		var base := verts.size()
		for k in segs:
			for side in [-1.0, 1.0]:
				verts.append(Vector3(root.x, 0.0, root.y))
				uvs.append(Vector2(side, float(k) / segs))
				uv2s.append(u2)
				cols.append(col)
				norms.append(Vector3.UP)
		verts.append(Vector3(root.x, 0.0, root.y))
		uvs.append(Vector2(0.0, 1.0))
		uv2s.append(u2)
		cols.append(col)
		norms.append(Vector3.UP)
		for k in segs - 1:
			var a := base + k * 2
			idx.append_array([a, a + 1, a + 3, a, a + 3, a + 2])
		var top := base + (segs - 1) * 2
		idx.append_array([top, top + 1, top + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# blades are grown in the shader (ground height from the field): a tall box keeps the patch from being culled
	mesh.custom_aabb = AABB(Vector3(-1.5, -200.0, -1.5), Vector3(cell + 3.0, 800.0, cell + 3.0))
	return mesh


## The grass around the camera: one MultiMeshInstance3D per ring (one draw call each), cells on world-fixed grids.
## field = the bake's field texture (r height, g path m, b river m) over field_rect (x0, z0, w, d); without one the
## blades stand on ground_y. Rings past q.grass_range are dropped; q.flora_density scales the blades per cell.
## ground_noise = the bake's terrain noise (web gNoise: plaza rims, yard islands, vegetable tones), else the look's.
## Keep it centred with grass_follow(node, camera_pos) (cheap: moves each ring by whole cells).
static func grass(field: Texture2D, field_rect: Vector4, q: Dictionary, ground_y := 0.0, ground_noise: Texture2D = null) -> Node3D:
	var tier := "med" if str(q.get("name", "high")) in ["low", "med"] else "high"
	var reach := float(q.get("grass_range", 125.0))
	var dens := float(q.get("flora_density", 1.0))
	var used: Array = []
	for r in GRASS_RINGS[tier]:
		if r[1] < reach:
			used.append(r)
	var node := Node3D.new()
	node.name = "Grass"
	for i in used.size():
		var r: Array = used[i]
		var cell: float = r[0]
		var last := i == used.size() - 1
		var lo := 0.0 if i == 0 else (float(r[1]) + float(used[i - 1][2])) * 0.5
		var band_lo := 0.0 if i == 0 else maxf(float(used[i - 1][2]) - float(r[1]), 0.0)
		var hi := minf(float(r[2]), reach) if last else (float(r[2]) + float(used[i + 1][1])) * 0.5
		var band_hi := 0.0 if last else maxf(float(r[2]) - float(used[i + 1][1]), 0.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var blades := maxi(4, int(float(r[3]) * dens))
		mm.mesh = grass_patch(cell, blades, int(r[4]), 7 + i * 13)
		var reach_in := maxf(lo - band_lo * 0.5 - cell * 1.5, 0.0)
		var reach_out := hi + band_hi * 0.5 + cell * 1.5
		node.set_meta("reach", maxf(float(node.get_meta("reach", 0.0)), reach_out))
		var n := int(ceil(reach_out / cell))
		var cells := PackedVector3Array()
		for j in range(-n, n):
			for k in range(-n, n):
				var c := Vector2((k + 0.5) * cell, (j + 0.5) * cell)
				var dist := c.length()
				if dist + cell * 0.71 >= reach_in and dist - cell * 0.71 <= reach_out:
					cells.append(Vector3(k * cell, 0.0, j * cell))
		mm.instance_count = cells.size()
		for c in cells.size():
			mm.set_instance_transform(c, Transform3D(Basis.IDENTITY, cells[c]))
		var mi := MultiMeshInstance3D.new()
		mi.name = "Ring%d" % i
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("cell", cell)
		var m := ShaderMaterial.new()
		m.shader = shader("grass")
		m.set_shader_parameter("look_noise", noise())
		m.set_shader_parameter("ground_noise", ground_noise if ground_noise else noise())
		m.set_shader_parameter("ring", Vector4(lo, hi, band_lo, band_hi))
		m.set_shader_parameter("last_ring", 1.0 if last else 0.0)
		m.set_shader_parameter("width_k", float(r[5]))
		m.set_shader_parameter("cell", cell)
		m.set_shader_parameter("blade_density", float(blades) / (cell * cell))
		m.set_shader_parameter("paddy_crops", PADDY_CROPS)
		m.set_shader_parameter("paddy_reach", PADDY_REACH)
		m.set_shader_parameter("ground_y", ground_y)
		if field:
			m.set_shader_parameter("field", field)
			m.set_shader_parameter("has_field", true)
			m.set_shader_parameter("field_rect", field_rect)
		mi.material_override = m
		node.add_child(mi)
	return node


## Re-centre grass rings on a point (the camera): each ring snaps to its own cell grid, so blades never swim.
static func grass_follow(node: Node3D, pos: Vector3) -> void:
	for i in node.get_child_count():
		var ring := node.get_child(i) as Node3D
		var cell: float = ring.get_meta("cell", 1.0)
		ring.global_position = Vector3(floorf(pos.x / cell) * cell, 0.0, floorf(pos.z / cell) * cell)
	var p := Vector2(pos.x, pos.z)
	node.set_meta("follow_at", p)
	if node.has_meta("clear_zones") and p.distance_to(node.get_meta("clear_at", Vector2.INF)) > GRASS_CLEAR_STEP:
		_grass_clear_near(node, p)


## Where grass does not grow or stays short (render/grass.gdshader, web grass.js gGround). zones = Array of:
##   {x, z, hx, hz} a box | {x, z, r} a disc; optional y (only where the ground lies below y: a pool's level),
##       band [from, to] (m outside the edge where the blades come back; default GRASS_CLEAR_BAND = [0, 1], the web's
##       homeEdge / cabinEdge), inside (what is left inside: 0 bare, 0.42 low turf)
##   {kind "settle", x, z, r, w = kind + plaza radius fraction}   a web settlement (gSettle)
##   {kind "farm", x, z, r0, r1}                                  the plots round a village (web gFarm)
## Call it at load and when the zones change; systems/world feeds it (World.grass_clear_zones). Every blade vertex
## tests what its ring holds (about 0.1 ms a frame per zone on high), so the rings only hold what lies within their
## reach + GRASS_CLEAR_STEP of the camera: grass_follow picks again each time the camera has gone GRASS_CLEAR_STEP m.
static func grass_clear(node: Node3D, zones: Array) -> void:
	node.set_meta("clear_zones", zones.duplicate())
	if node.has_meta("follow_at"):
		_grass_clear_near(node, node.get_meta("follow_at"))
	else:
		_grass_clear_set(node, zones)


## How far (m) a point lies outside what a zone can touch (<= 0: inside).
static func _zone_out(zn: Dictionary, p: Vector2) -> float:
	var q := Vector2(absf(p.x - float(zn.x)), absf(p.y - float(zn.z)))
	match str(zn.get("kind", "")):
		"settle":   # the settlement's reach, or its plaza's trimmed rim (7 m) when that reaches further
			return q.length() - maxf(float(zn.r), fposmod(float(zn.w), 1.0) * float(zn.r) + 7.0) - 2.5
		"farm":
			return q.length() - FARM_REACH
	var band: Array = zn.get("band", GRASS_CLEAR_BAND)
	var e := q.length() - float(zn.r) if zn.has("r") else (q - Vector2(float(zn.hx), float(zn.hz))).max(Vector2.ZERO).length()
	return e - float(band[1])


static func _grass_clear_near(node: Node3D, p: Vector2) -> void:
	var lim := float(node.get_meta("reach", 125.0)) + GRASS_CLEAR_STEP
	var near: Array = []
	for zn: Dictionary in node.get_meta("clear_zones", []):
		if _zone_out(zn, p) < lim:
			near.append(zn)
	node.set_meta("clear_at", p)
	_grass_clear_set(node, near)


static func _grass_clear_set(node: Node3D, zones: Array) -> void:
	var pk := _clear_pack(zones)
	for i in node.get_child_count():
		var mi := node.get_child(i) as MultiMeshInstance3D
		if mi and mi.material_override is ShaderMaterial:
			var m := mi.material_override as ShaderMaterial
			m.set_shader_parameter("clear_zone", pk.zone)
			m.set_shader_parameter("clear_aux", pk.aux)
			m.set_shader_parameter("clear_n", (pk.zone as PackedVector4Array).size())
			m.set_shader_parameter("settle", pk.settle)
			m.set_shader_parameter("settle_n", (pk.settle as PackedVector4Array).size())
			m.set_shader_parameter("farm", pk.farm)


## The shader's grass factor at a point (1 = grass as before, 0 = bare; rice plots (PADDY_CROPS, near the camera) and
## vegetable rows count as 1), for tests and CPU scatter. The ground noise is taken as 0.5 (no ragged plaza rim, no yard islands). Farms need the field
## at the point: fld = {road, river, slope} (m, m, 1 - normal.y); without it they are left out.
static func grass_clear_at(zones: Array, x: float, z: float, ground: float, fld := {}) -> float:
	var amt := 1.0
	var plaza := 0.0
	var in_set := 0.0
	for zn: Dictionary in zones:
		var q := Vector2(absf(x - float(zn.x)), absf(z - float(zn.z)))
		match str(zn.get("kind", "")):
			"settle":
				var r := float(zn.r)
				in_set = maxf(in_set, 1.0 - smoothstep(r * 0.8, r, q.length()))
				var pr := fposmod(float(zn.w), 1.0) * r
				plaza = maxf(plaza, 1.0 - smoothstep(pr - 1.0, pr + 2.5, q.length()))
				continue
			"farm":
				if not fld.is_empty():
					var c := Vector2(float(zn.x), float(zn.z))
					var fw := paddy_farm(Vector2(x, z), ground, float(fld.slope), float(fld.road), float(fld.river),
						Vector4(c.x, c.y, float(zn.r0), float(zn.r1)), c)
					var pl := plot_at(x, z)
					if PADDY_CROPS and (pl.kind == "young" or pl.kind == "ripe") and fw > 0.33:
						pass   # rice: the shader gathers the blades on the hills (count as 1)
					elif fw > 0.5:
						amt *= (0.0 if pl.kind != "vegetable" else (1.0 if pl.rows >= 0.45 else 0.0) * (1.0 - pl.dike * 0.7))
					else:
						amt *= (1.0 - fw * 2.0) * (1.0 - smoothstep(0.12, 0.4, fw))
				continue
		var e := q.length() - float(zn.r) if zn.has("r") else maxf(q.x - float(zn.hx), q.y - float(zn.hz))
		if ground <= float(zn.get("y", 1e9)):
			var band: Array = zn.get("band", GRASS_CLEAR_BAND)
			amt *= lerpf(float(zn.get("inside", 0.0)), 1.0, smoothstep(float(band[0]), float(band[1]), e))
	return amt * (1.0 - plaza) * (1.0 - in_set * 0.08)


## web terrain/paddyLayout.js paddyFarm (village = x, z, inner r, outer r; shrine = the hometown): 0..1 farm weight.
static func paddy_farm(p: Vector2, h: float, slope: float, road: float, river: float, village: Vector4, shrine: Vector2) -> float:
	var d := p.distance_to(Vector2(village.x, village.y))
	if d <= village.z or d >= 200.0 or h <= 1.4 or h >= 22.0 or road <= 3.5 or river <= 16.0:
		return 0.0
	var edge := 11.0 * sin(p.x * 0.031 + p.y * 0.018) + 12.0 * sin(p.y * 0.025 - p.x * 0.011)
	var shoulder := 5.0 * sin(p.y * 0.049 + p.x * 0.026)
	return smoothstep(village.z, village.z + 10.0, d) * (1.0 - smoothstep(village.w - 50.0, village.w, d + edge)) \
		* (1.0 - smoothstep(0.06, 0.13, slope)) * smoothstep(1.4, 2.2, h) * (1.0 - smoothstep(16.0, 22.0, h)) \
		* smoothstep(3.5, 6.0, road) * smoothstep(16.0, 22.0, river) * smoothstep(95.0, 125.0, p.distance_to(shrine) + shoulder)


## web paddyLayout.js plotAt on the rotated 26 x 17 m plot grid: {kind young | soil | ripe | vegetable, rows, dike}
## (rows: the grass shader's vegetable row wave 0..1, dike: 1 on the bank between plots).
static func plot_at(x: float, z: float) -> Dictionary:
	var u := 0.94 * x + 0.34 * z
	var v := -0.34 * x + 0.94 * z
	var cu := floorf(u / 26.0)
	var cv := floorf(v / 17.0)
	var a := fposmod(cu + 15.0, 251.0)
	var b := fposmod(cv + 29.0, 251.0)
	var sd := fposmod(a * 43.0 + b * 83.0 + a * b * 7.0, 251.0) / 251.0
	var e := minf(minf(u - cu * 26.0, 26.0 - (u - cu * 26.0)), minf(v - cv * 17.0, 17.0 - (v - cv * 17.0)))
	return {"kind": "young" if sd < 0.32 else "soil" if sd < 0.55 else "ripe" if sd < 0.8 else "vegetable",
		"rows": 0.5 + 0.5 * sin(u * 9.0 + sd * 6.0), "dike": 1.0 - smoothstep(0.45, 0.85, e)}


static func _clear_pack(zones: Array) -> Dictionary:
	var zv := PackedVector4Array()
	var aux := PackedVector4Array()
	var st := PackedVector4Array()
	var farm := Vector4.ZERO
	for zn: Dictionary in zones:
		match str(zn.get("kind", "")):
			"settle":
				if st.size() < GRASS_SETTLE_MAX:
					st.append(Vector4(float(zn.x), float(zn.z), float(zn.r), float(zn.w)))
				continue
			"farm":
				farm = Vector4(float(zn.x), float(zn.z), float(zn.r0), float(zn.r1))
				continue
		if zv.size() == GRASS_CLEAR_MAX:
			push_warning("[look] more than %d grass-free zones near the camera: the rest grow grass" % GRASS_CLEAR_MAX)
			continue
		var band: Array = zn.get("band", GRASS_CLEAR_BAND)
		zv.append(Vector4(float(zn.x), float(zn.z), float(zn.r), -1.0) if zn.has("r") else \
			Vector4(float(zn.x), float(zn.z), float(zn.hx), float(zn.hz)))
		aux.append(Vector4(float(zn.get("y", 1e9)), float(band[0]), float(band[1]), float(zn.get("inside", 0.0))))
	return {"zone": zv, "aux": aux, "settle": st, "farm": farm}


static var _world_tex_rows: Array = []
static var _world_tex: Dictionary = {}
static var _toon_double: Shader


## The toon look for a baked world material (systems/world material_factory; row = assets/world/materials.json row,
## instance parts add "instanced", "card", "map"). Toon / Lambert rows become render/toon.gdshader with the row's
## colour, vertex (or MultiMesh instance) colours, alpha test, emissive, map and userData.look knobs. Instanced
## flora (foliage cards and the untyped web flora parts) get the flora look (_world_flora). Unlit (MeshBasic) and
## custom web shaders return null: the world keeps its own for those.
static func world_material(row: Dictionary) -> Material:
	var ty := str(row.get("type", ""))
	var untyped := row.get("type") == null or ty == ""   # the web's custom flora materials carry no three type
	if bool(row.get("instanced", false)) and (bool(row.get("card", false)) or untyped):
		return _world_flora(row)
	if (ty != "MeshToonMaterial" and ty != "MeshLambertMaterial") or bool(row.get("card", false)):
		return null
	var m := ShaderMaterial.new()
	var double := str(row.get("side", "front")) == "double"
	m.shader = _double_sided_toon() if double else shader("toon")
	var col := Color.WHITE
	if row.get("color") is String:
		col = Color.html(row["color"])
	var op := float(row.get("opacity", 1.0))
	var cut := float(row.get("alphaTest", 0.0))
	if bool(row.get("transparent", false)) and op < 0.999:
		cut = maxf(cut, 0.5)   # round 1: blended world parts draw as cut-outs, like Look._base
		col.a = op
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("use_vertex_color", bool(row.get("vertexColors", false)) or bool(row.get("instanced", false)))
	m.set_shader_parameter("alpha_scissor", cut)
	m.set_shader_parameter("look_noise", noise())
	if row.get("emissive") is String and row["emissive"] != "#000000":
		m.set_shader_parameter("emission_col", Color.html(row["emissive"]))
		m.set_shader_parameter("emission_k", float(row.get("emissiveIntensity", 1.0)))
	if row.get("map") != null and int(row["map"]) >= 0:
		var tex := _world_texture(int(row["map"]))
		if tex:
			m.set_shader_parameter("albedo_tex", tex)
	var ud: Dictionary = row.get("userData", {}) if row.get("userData") is Dictionary else {}
	set_knobs(m, str(ud.get("surface", "paint")), ud.get("look", {}) if ud.get("look") is Dictionary else {}, str(row.get("name", "")))
	m.resource_name = "look wm%d %s" % [int(row.get("id", -1)), str(row.get("name", ""))]
	return m


## Instanced flora parts of the bake (web flora/material.js): foliage cards get render/flora_card.gdshader (they turn
## to the camera), the other parts (bush masses, trunks, ferns, moss) render/flora.gdshader. Both carry the flora
## light with the web ambient; the world's plain fallbacks had none (the environment's ambient is black), so a
## backlit bush went black. Instance colours are linear, like the world's own fallback.
static func _world_flora(row: Dictionary) -> ShaderMaterial:
	var card := bool(row.get("card", false))
	var m := ShaderMaterial.new()
	m.shader = shader("flora_card" if card else "flora")
	var col := Color.WHITE
	if row.get("color") is String:
		col = Color.html(row["color"])
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("use_vertex_color", true)
	m.set_shader_parameter("look_noise", noise())
	var textured := row.get("map") != null and int(row["map"]) >= 0
	if textured:
		var tex := _world_texture(int(row["map"]))
		if tex:
			m.set_shader_parameter("albedo_tex", tex)
	var cut := float(row.get("alphaTest", 0.0))
	m.set_shader_parameter("alpha_scissor", cut if cut > 0.0 else (0.5 if card or textured else 0.0))
	# cards and textured sprites are leaves (wrap, rim, translucency); plain parts get the softer bark light
	var leaf := card or textured
	m.set_shader_parameter("leaf", 1.0 if leaf else 0.0)
	m.set_shader_parameter("look_a", Vector4(0.28 if leaf else 0.055, 0.0, 0.55 if leaf else 0.4, 1.0))
	m.set_shader_parameter("look_b", Vector4(0.75 if leaf else 0.0, 24.0, 0.0, 0.0))
	m.resource_name = "look wm%d flora%s" % [int(row.get("id", -1)), " card" if card else ""]
	return m


static func _double_sided_toon() -> Shader:
	if _toon_double == null:
		_toon_double = Shader.new()
		_toon_double.code = shader("toon").code.replace("render_mode diffuse_lambert,", "render_mode cull_disabled, diffuse_lambert,")
	return _toon_double


static func _world_texture(id: int) -> Texture2D:
	if _world_tex.has(id):
		return _world_tex[id]
	if _world_tex_rows.is_empty():
		var v = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/materials.json")) if FileAccess.file_exists("res://assets/world/materials.json") else null
		_world_tex_rows = v.get("textures", []) if v is Dictionary else []
	var tex: Texture2D = null
	if id < _world_tex_rows.size():
		var path := "res://assets/world/" + str(_world_tex_rows[id].get("file", ""))
		if ResourceLoader.exists(path):
			tex = load(path)
		elif FileAccess.file_exists(path):
			tex = ImageTexture.create_from_image(Image.load_from_file(path))
	_world_tex[id] = tex
	return tex


## The terrain look for the baked island: render/terrain.gdshader over the bake's data texture (terrain/
## data_rgba16f.bin: height, footpath m, river m, wall shade) covering rect (x0, z0, w, d).
static func terrain_material(field: Texture2D, rect: Vector4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader("terrain")
	m.set_shader_parameter("look_noise", noise())
	if field:
		m.set_shader_parameter("field", field)
		m.set_shader_parameter("has_field", true)
		m.set_shader_parameter("field_rect", rect)
	m.set_shader_parameter("ground_noise", noise())
	# the web's lawn detail layers GRASS and CLOVER (terrain/detail.js; tools/look/gen-ground.mjs writes the tiles)
	var ok := true
	for k in ["lawn_tex", "lawn_nrm", "clover_tex", "clover_nrm"]:
		var path: String = LAWN_TILES[k]
		var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
		ok = ok and t != null
		m.set_shader_parameter(k, t)
	m.set_shader_parameter("has_lawn_tex", ok)
	return m


## The ground paint where the grass stays off (web terrain/shader.js trSettle, trFarm): the settlement and farm rows
## of zones (the grass_clear list; boxes and discs are ignored) go to the terrain material m once at load, with the
## bake's terrain noise (else the look's). All eight settlements fit; the terrain needs no near pick.
static func terrain_ground(m: ShaderMaterial, zones: Array, ground_noise: Texture2D = null) -> void:
	if m == null:
		return
	var pk := _clear_pack(zones)
	m.set_shader_parameter("settle", pk.settle)
	m.set_shader_parameter("settle_n", (pk.settle as PackedVector4Array).size())
	m.set_shader_parameter("farm", pk.farm)
	m.set_shader_parameter("paddy_reach", PADDY_REACH if PADDY_CROPS else 0.0)
	m.set_shader_parameter("ground_noise", ground_noise if ground_noise else noise())
