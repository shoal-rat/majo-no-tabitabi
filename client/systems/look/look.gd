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
##   FlowerSea (systems/look/flower_sea.gd): the flower sea's heads and loose petals (meshes, materials, particles)
##   Look.grass_flood(grass_node, patch, nx, nz, origin)   the flooded trial lake's heights under the blades
##   Look.grass_clear(grass_node, zones)          where grass stays off or short: room floors, pool water, the web's
##       settlements, city box, crown ring, flower sea, farm plots; Look.grass_clear_at(zones, x, z, ground) → the
##       factor on the CPU (1 = untouched, 0 = bare)
## System node (G.sys("look")): apply_quality(row), set_look(name), quality, seasons (the story season on the land round
## a chapter's home ground: systems/look/seasons.gd).

const SURFACE_RIM := {"stone": 0.045, "rock": 0.055, "plaster": 0.035, "wood": 0.065, "bark": 0.055, "thatch": 0.08,
	"paper": 0.09, "cloth": 0.07, "earth": 0.035, "tile": 0.08, "paint": 0.09, "metal": 0.20}
const LOOK_DEFAULTS := {"rim": 0.3, "spec": 0.0, "specPower": 24.0, "wrap": 0.4, "shadowTint": 1.0, "trans": 0.0, "band": 0.0}
## web surfaces.js SURFACES: kind -> [layer of the surface library (surfaces()), metres per tile, albedo amp, bump, fine amp]
const SURFACES := {"paint": [0, 4.0, 0.5, 0.3, 0.0], "wood": [1, 1.6, 0.85, 0.6, 0.1], "plaster": [2, 5.3, 0.22, 0.10, 0.0],
	"stone": [3, 2.2, 0.85, 0.7, 0.08], "rock": [4, 6.0, 0.85, 0.85, 0.1], "thatch": [5, 1.5, 0.95, 0.7, 0.08],
	"tile": [6, 1.8, 0.8, 0.9, 0.05], "cloth": [7, 0.6, 0.35, 0.25, 0.04], "paper": [8, 1.2, 0.35, 0.15, 0.04],
	"metal": [9, 1.4, 0.6, 0.3, 0.05], "earth": [10, 2.8, 0.7, 0.6, 0.1], "bark": [11, 1.3, 0.85, 0.85, 0.12]}
## The baked flora's surface detail by species (web procgen.js / countryside-species.js `mat.surface`, the bake keeps
## none): every tree's trunk and limbs carry bark (a "mul" part without a map; the birch has its own bark map), the
## boulders, cliffs and mossy rocks rock with rim .22 / wrap .3, the dry walls rock and the fence wood (rim .2 / wrap
## .35), the hay bales paint (rim .25 / wrap .45). key -> [surface, rim, wrap]; trees by their def kind.
const FLORA_SURFACE := {"boulder2": ["rock", 0.22, 0.3], "boulder3": ["rock", 0.22, 0.3], "boulder4": ["rock", 0.22, 0.3],
	"boulder5": ["rock", 0.22, 0.3], "cliff1": ["rock", 0.22, 0.3], "moss1": ["rock", 0.22, 0.3], "moss2": ["rock", 0.22, 0.3],
	"drywall": ["rock", 0.2, 0.35], "fence": ["wood", 0.2, 0.35], "haybale": ["paint", 0.25, 0.45]}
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
const FINISH := {"stretch": [0.17, 0.11, 0.035, 0.0], "voile": [0.20, 0.08, 0.03, 0.0], "wool": [0.15, 0.035, 0.05, 0.0],
	"linen": [0.19, 0.06, 0.05, 0.0], "leather": [0.30, 0.15, 0.05, -0.5], "brass": [0.61, 0.15, 0.012, 0.56], "glass": [0.53, 0.12, 0.005, 0.8]}
## Her travelling clothes' cloth sheets, dyed after the game's own paintings (tools/look/dye.gd): they take the place of the
## sheets the model carries.
const SHEETS := {"cloth_traveller_wool": "res://render/tex/traveller_silks.webp", "cloth_traveller_linen": "res://render/tex/traveller_silks.webp",
	"cloth_traveller_leather": "res://render/tex/traveller_silks.webp", "cloth_traveller_brass": "res://render/tex/traveller_silks.webp",
	"cloth_traveller_glass": "res://render/tex/traveller_silks.webp", "cloth_witch_hat": "res://render/tex/witch_hat.webp"}
## ... and her parts of one plain colour, in the same plum and rose.
const DYES := {"cloth_elaina_overcoat": Color("442f46"), "cloth_elaina_turnback": Color("d9a7bf"), "cloth_elaina_hemWelt": Color("a5728f"),
	"cloth_elaina_ankle": Color("543350"), "cloth_elaina_outsole": Color("b07a92"), "cloth_elaina_roseToe": Color("c08aa5")}
## round 19: the ink width of skin and clothes (x the face / hair weights' base 1)
const BODY_INK := 1.0
const KINDS := {"cloth": 0, "skin": 1, "face": 2, "hair": 3, "eye": 4, "line": 5, "fur": 6}
## The characters' surface classes (client only, render/cel.gdshader surf): what a cloth part is made of decides how it
## takes the light. class -> [surf id, rim, sheen, gloss, detail strength, detail tile m (render/tex/char_detail.png)]
const SURF := {"wool": [1, 0.34, 0.7, 0.0, 0.05, 0.022], "felt": [2, 0.3, 0.35, 0.0, 0.05, 0.05],
	"cotton": [3, 0.32, 0.3, 0.0, 0.05, 0.018], "silk": [4, 0.4, 0.6, 0.0, 0.03, 0.02],
	"leather": [5, 0.3, 0.3, 0.7, 0.12, 0.05], "metal": [6, 0.45, 0.0, 0.9, 0.0, 0.0], "glass": [7, 0.5, 0.0, 1.0, 0.0, 0.0]}
## part name -> class when the finish does not say (web finish "woven" and parts without one), first match wins; ""
## keeps the plain cel cloth (wood: her broom and wand)
const SURF_NAMES := [["broom|wand|wood|twig|staff", ""], ["metal|brass|gold|button|buckle|clasp|brooch", "metal"], ["gem|glass|jewel", "glass"],
	["leather|sole|boot|shoe|ankle|toe|belt|strap|book|satchel", "leather"], ["ribbon|bow|sash|silk|satin|organza|accent", "silk"],
	["hat", "felt"], ["coat|cloak|robe|cape|lining|turnback|hemwelt|edge|wool", "wool"]]
const COOL := Color(0.93, 0.82, 0.97)       # cloth and hair: a lilac shade, as in the paintings (a blue one read as cold)
const WARM := Color(1.0, 0.8, 0.82)
## parts that never cast shadow-map shadows (web celify `tiny`)
## Grass rings per tier (web flora/grass.js RINGS): cell m, inner m, outer m, blades per cell, segments, width k.
## r19: the two near rings hold about a quarter fewer blades (web 104 / 80 on high, 96 / 76 on med): the broad ribbon
## blades (render/grass.gdshader RIBBON_NEAR) close the field with fewer of them.
const GRASS_RINGS := {
	"high": [[0.8, 0.0, 4.5, 76, 4, 1.0], [0.8, 3.5, 13.0, 58, 3, 1.0], [1.25, 10.0, 30.0, 56, 2, 1.9],
		[2.2, 24.0, 62.0, 44, 1, 2.6], [3.6, 50.0, 125.0, 26, 1, 4.2]],
	"med": [[0.9, 0.0, 4.5, 70, 3, 1.1], [0.9, 3.5, 13.0, 54, 2, 1.1], [1.5, 9.0, 30.0, 46, 2, 2.1],
		[2.8, 24.0, 60.0, 36, 1, 3.0], [4.2, 48.0, 100.0, 16, 1, 4.6]],
}
## A ring is hidden from the broom once the ground is farther below (m) than 1.6 x its radius, within these bounds: its
## blades are under a pixel wide there and the terrain has their colour. The near rings are a third of the triangles.
const RING_TOP := [22.0, 120.0]
## Wild flower rings per tier: cell m (one spray each), outer m, inner m, fade band m (the next ring grows in over this
## ring's fade band). Beyond them a drift is the coloured tips of the grass blades, then paint on the ground.
const FLOWER_RINGS := {"high": [[2.2, 21.0, 0.0, 8.0], [3.4, 74.0, 13.0, 28.0]],
	"med": [[2.5, 18.0, 0.0, 7.0], [3.8, 62.0, 11.0, 24.0]],
	"low": [[2.9, 15.0, 0.0, 6.0], [4.4, 50.0, 9.0, 20.0]]}
## Episode three's flower sea grows its own flowers (web data/journey-map.js FLOWER_SEA x, z, r): no wild spray in it.
const FLOWER_SEA := Vector3(-1330.0, 255.0, 64.0)
const FLOWER_SECTORS := 8
## A wedge's box is as high as the ground under it (_grass_box): m under its lowest and over its highest spot, and how far
## a ring goes before its boxes are taken anew.
const GRASS_ROOM := Vector2(2.0, 5.0)
const GRASS_STRIDE := 6.0
const GRASS_SEA := 0.3            # render/grass.gdshader water_y: nothing grows on ground below this
## Where grass stays off (Look.grass_clear): at most 32 boxes / discs and 8 settlements near the camera
## (render/grass.gdshader arrays), regrowth band [0, 1] m (web grass.js homeEdge), picked again every 16 m she moves;
## a farm ring reaches 200 m from its village (web paddyFarm).
const GRASS_CLEAR_MAX := 32
const GRASS_SETTLE_MAX := 8
const GRASS_CLEAR_BAND := [0.0, 1.0]
const GRASS_CLEAR_STEP := 16.0
const FARM_REACH := 200.0
## Things lying on the grass keep it down under them (Look.grass_hold): the 16 nearest within 60 m of the camera,
## looked at again every 0.25 s (render/grass.gdshader press_*).
const GRASS_HOLD_MAX := 16
const GRASS_HOLD_R := 60.0
const GRASS_HOLD_STEP := 250
## Rice on the young and ripe plots (render/grass.gdshader paddy_crops), by the web's detail levels per tier (web
## terrain/paddies.js profiles): [near m, mid m, reach m, mid stride, far stride]: every hill grows within near, one in
## `stride` beyond; past the reach the terrain's far rice paint takes over. Off, those beds are bare and painted.
const PADDY_CROPS := true
const PADDY_LODS := {"high": [7.2, 21.0, 60.0, 2.0, 5.0], "med": [6.2, 17.0, 50.0, 3.0, 7.0],
	"low": [5.2, 13.5, 38.0, 4.0, 9.0]}
## The web plants its rice by paddyLayout.js farmWeight, whose shrine term keeps off Fran's forest glade (POI.forest);
## the ground paint and the grass take the hometown as the shrine (web plotGLSL with trSettle[0]).
const PADDY_SHRINE := Vector2(2055.0, -34.0)
## The terrain's lawn detail tiles (web terrain/detail.js GRASS and CLOVER, 2.4 m and 1.5 m tiles, and a short sward for the
## lands with low grass), each with its normals: the layers of its lawn_tiles.
const LAWN_TILES := ["res://render/tex/ground_grass.png", "res://render/tex/ground_grass_n.png",
	"res://render/tex/ground_clover.png", "res://render/tex/ground_clover_n.png",
	"res://render/tex/ground_turf.png", "res://render/tex/ground_turf_n.png"]
const TINY := "Eye|FaceEyeline|FaceEyelash|FaceBrow|FaceMouth|FaceLines|HairBack|cloth_trim|cloth_foot|cloth_elaina_(metal|gem|paper|stitch|rose$|hemWelt|outsole)"

const SEASONS := preload("res://systems/look/seasons.gd")
const Lands := preload("res://systems/world/lands.gd")
const CEL_HEAD := preload("res://systems/look/cel_head.gd")
const FittedLight := preload("res://systems/look/actor_light.gd")
const CHAR_AO := preload("res://systems/look/char_ao.gd")
const Faces := preload("res://actors/faces.gd")
static var _ao_mats := {}
static var _head_c_cache := {}
## World._season_of kinds → the flora shaders' season_kind (render/flora.gdshader, render/flora_card.gdshader)
const SEASON_KINDS := {"conifer": 1, "broadleaf": 2, "bush": 3, "trunk": 4, "fern": 5, "plant": 6, "rock": 7}

static var _shaders := {}
static var _cel_ds: Shader
static var _cel_cut: Shader
static var _strands: Texture2D
static var _noise: Texture2D
static var _surf: TextureLayered
static var _char_detail: Texture2D
static var _uv_m_cache := {}
const FlowerSea = preload("res://systems/look/flower_sea.gd")

static var _manifest = null
## Weathering of the world's built surfaces (r17, render/toon.gdshader weather_k / ground_field): the share each surface
## kind takes (wall-foot grime and lost sky light, rain streaks), and the ground under them, the bake's terrain data
## texture, kept from terrain_material and handed to every weathered world material (also those made before it).
const WEATHER := {"plaster": 1.0, "stone": 1.0, "tile": 1.0, "thatch": 1.0, "paint": 0.8, "wood": 0.7, "earth": 0.6, "rock": 0.6}
static var _ground: Texture2D
static var _ground_rect := Vector4()
static var _weathered: Array = []   # weakrefs of the weathered world materials, for a ground that comes later
static var _converted := {}      # source material → converted material (shared across clones)
static var _re_tiny: RegEx

var quality: Dictionary = {}
## the story season on the land round a chapter's home ground (systems/look/seasons.gd)
var seasons: Node


func _exit_tree() -> void:
	_ao_mats.clear()
	FittedLight.clear()
	CHAR_AO.release()


func setup() -> void:
	quality = G.quality
	_let_go()
	apply_quality(quality)
	seasons = SEASONS.new()
	add_child(seasons)
	seasons.setup()
	# the baked world (systems/world, r1-bake) builds its materials through this hook; null keeps its own
	if G.has_sys("world") and "material_factory" in G.sys("world"):
		G.sys("world").material_factory = Look.world_material
	# the flower sea: clumps of life-size painted flowers instead of the bake's star cut-outs, on thin leafy stems
	# instead of its 4 cm crossed cards (no shadows from either)
	if G.has_sys("world") and G.sys("world").has_method("set_source_look"):
		G.sys("world").set_source_look(FlowerSea.SOURCE, FlowerSea.head_mesh(), FlowerSea.head_material(), false)
		G.sys("world").set_source_look(FlowerSea.STEMS, FlowerSea.stem_mesh(), FlowerSea.stem_material(), false)
	if G.params.has("look-test"):
		var scene: PackedScene = load("res://scenes/look_test.tscn")
		if scene and G.world_root:
			G.world_root.add_child(scene.instantiate())


## The materials dressed for a journey that is over: one whose source nobody holds any more can never be asked for again.
static func _let_go() -> void:
	var rows := []
	for src in _converted:
		rows.append([weakref(src), _converted[src]])
	_converted.clear()
	for r in rows:
		var src = r[0].get_ref()
		if src:
			_converted[src] = r[1]
	Faces.let_go()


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
		if name == "toon":
			_wall_maps(_shaders[name])
	return _shaders[name]


## The brush work every painted wall shares and the settlements' eaves (render/wall.gdshaderinc, tools/look/gen-wall.py,
## tools/world/wall_frames.py): the shader's own defaults, so no material has to carry them.
static func _wall_maps(s: Shader) -> void:
	wall_brush(s)
	s.set_default_texture_parameter("frame_map", load("res://render/tex/wall_frames.png"))


## What of that the fittings wear too (render/ornament.gdshader). Indirect light goes by the normals of the pass before the
## picture, so a tier that has it gets the painted ones there as well.
const PAINTED_DEPTH := "\n#define PAINTED_DEPTH"
static func wall_brush(s: Shader) -> void:
	if _painted_depth() and not s.code.contains(PAINTED_DEPTH):
		s.code = s.code.replace("shader_type spatial;", "shader_type spatial;" + PAINTED_DEPTH)
	s.set_default_texture_parameter("wall_tex", load("res://render/tex/wall.png"))
	s.set_default_texture_parameter("sign_tex", load("res://render/tex/signs.png"))


static func noise() -> Texture2D:
	if _noise == null:
		_noise = load("res://render/tex/noise4.png")
	return _noise


## The characters' cloth / leather relief (render/tex/char_detail.png, tools/look/gen-char-detail.mjs).
static func char_detail() -> Texture2D:
	if _char_detail == null:
		_char_detail = load("res://render/tex/char_detail.png")
	return _char_detail


## The surface-detail library, one layer per kind in SURFACES: render/tex/surfaces_rich.png (r17,
## tools/look/gen-surfaces-rich.mjs: the web's layers with paint, plaster, stone and metal given their material's grain),
## else the web's own render/tex/surfaces.png (web surfaces.js).
static func surfaces() -> TextureLayered:
	if _surf == null:
		var rich := "res://render/tex/surfaces_rich.png"
		_surf = load(rich) if ResourceLoader.exists(rich) else load("res://render/tex/surfaces.png")
	return _surf


## Surface detail of a material (web veilhook refreshLook): k = (layer, albedo amp, bump, metres per tile) for
## look.gdshaderinc mv_surface, fine = its speckle amp (off on low, web mvQ.y). look: the material's knobs (web
## userData.look detail, bump, fine, scale). An unknown kind: no pattern; drift = the colour drift alone (web: a
## material with no surface kind, no map and not flora / terrain / water / grass keeps the drift at amp 0.6).
static func set_surface(m: ShaderMaterial, kind: String, look := {}, drift := false) -> void:
	var k: Array = SURFACES.get(kind, [])
	var detail := float(look.get("detail", 1.0))
	if k.is_empty():
		m.set_shader_parameter("surf", Vector4(-1.0, 0.6 * detail if drift else 0.0, 0.0, 1.0))
		return
	var low := G != null and str(G.quality.get("name", "high")) == "low"
	m.set_shader_parameter("surf", Vector4(k[0], float(k[2]) * detail, float(k[3]) * float(look.get("bump", 1.0)), float(look.get("scale", k[1]))))
	m.set_shader_parameter("surf_fine", 0.0 if low else float(k[4]) * float(look.get("fine", 1.0)))
	m.set_shader_parameter("surf_tex", surfaces())


## The surface kind a world / prop material's detail uses (web veilhook surfaceOf; "" none): its tag ("none" = none),
## else paint, except textured, see-through and flora / terrain / water / grass materials.
static func surface_of(tag: String, textured: bool, see_through: bool, mat_name: String) -> String:
	if tag == "none" or tag == "false":
		return ""
	if SURFACES.has(tag):
		return tag
	var n := mat_name.to_lower()
	if textured or see_through or n.begins_with("flora") or n.begins_with("terrain") or n.begins_with("water") or n.begins_with("grass"):
		return ""
	return "paint"


## Surface detail of a world / prop toon material from its tag (web refreshLook): the pattern of surface_of, or the
## drift alone where the web keeps it (no map, not a flora / terrain / water / grass material).
static func set_world_surface(m: ShaderMaterial, tag: String, textured: bool, see_through: bool, mat_name: String, look := {}) -> void:
	var kind := surface_of(tag, textured, see_through, mat_name)
	var n := mat_name.to_lower()
	var plain := not textured and not (n.begins_with("flora") or n.begins_with("terrain") or n.begins_with("water") or n.begins_with("grass"))
	set_surface(m, kind, look, plain)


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


## The surface class of a character's cloth part (SURF): the web finish first, else the part's name; cotton by default
## ("" for wood and unnamed parts: the plain cel cloth).
static func surf_of(n: String, finish := "") -> String:
	match finish:
		"brass": return "metal"
		"glass": return "glass"
		"leather": return "leather"
		"wool": return "felt" if n.findn("hat") >= 0 else "wool"
		"linen", "voile", "stretch": return "cotton"
	if n == "":
		return ""
	var r := RegEx.new()
	for pair in SURF_NAMES:
		r.compile("(?i)" + str(pair[0]))
		if r.search(n):
			return str(pair[1])
	return "cotton"


static func _extras(m: Material) -> Dictionary:
	if m and m.has_meta("extras") and m.get_meta("extras") is Dictionary:
		return m.get_meta("extras")
	return {}


static func _base(src: Material) -> Dictionary:
	var d := {"color": Color.WHITE, "tex": null, "alpha": 0.0, "blend": false, "vc": false, "cull": BaseMaterial3D.CULL_BACK,
		"emission": Color.BLACK, "emission_k": 0.0}
	if src is BaseMaterial3D:
		var b: BaseMaterial3D = src
		d["color"] = DYES.get(b.resource_name, b.albedo_color)
		d["tex"] = b.albedo_texture
		if SHEETS.has(b.resource_name) and b.albedo_texture:
			d["tex"] = load(SHEETS[b.resource_name])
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
	# the surface detail only where the caller names a kind (web kit mat.stone / mat.wood ...): untagged hand-built
	# materials (shots, glows, story props) keep the plain wash
	if opts.has("surface"):
		set_world_surface(m, str(opts.surface), opts.get("texture") != null, false, str(opts.get("name", "")),
			opts.get("look", {}) if opts.get("look") is Dictionary else {})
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
	var st = tag.get("surface", ex.get("surface", ""))
	var lk = tag.get("look", ex.get("look", {}))
	var nm := src.resource_name if src else ""
	var surface := surface_of(str(st) if st != null else "", d["tex"] != null, bool(d["blend"]), nm)
	set_knobs(m, surface, lk if lk is Dictionary else {}, nm)
	set_world_surface(m, str(st) if st != null else "", d["tex"] != null, bool(d["blend"]), nm, lk if lk is Dictionary else {})
	m.resource_name = src.resource_name if src else "toon"
	return m


## One character / creature material (web makeCelMaterial). extra: shadeK, head_c (Vector3, the head centre in bind
## space), hair_b (Vector4, web uHairB), head_rigid (bool: face / hair parts follow the head's frame, systems/look/cel_head.gd).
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
	var d := _base(src)
	var double_sided: bool = d["cull"] == BaseMaterial3D.CULL_DISABLED
	var p: Array = pr["p"].duplicate()
	var q: Array = pr["q"].duplicate()
	# g: grain, inside-of-cloth shade (double-sided garments), garment 1 / wardrobe cloth 2 (extras.shadeAmbient)
	var g := [float(pr["g"]), 0.55 if garment and double_sided else 0.0,
		(2.0 if bool(ex.get("shadeAmbient", false)) else 1.0) if garment else 0.0, 0.0]
	if garment:
		var f: Array = FINISH.get(str(ex.get("finish", "linen")), FINISH["linen"])
		p[2] = f[0]; q[2] = f[1]; g[0] = f[2]; q[3] = f[3]
	if kind == "skin" or kind == "face":
		p[2] *= 0.55
	if kind == "hair" and str(ex.get("hairStyle", "")) == "silver-witch":
		q[3] = 1.0; p[2] = 0.18
	if kind == "face" and bool(ex.get("authoredFaceNormals", false)):
		q[3] = 1.0   # the painted face key (render/cel_paint.gdshaderinc face_key_mask)
	if kind == "eye" and n.findn("Highlight") >= 0:
		q[3] = 0.6
	if kind == "eye" and n.findn("Iris") >= 0:
		q[3] = 0.2
	var sclass := surf_of(n, str(ex.get("finish", ""))) if kind == "cloth" else ""
	var sk: Array = SURF.get(sclass, [0, p[2], 0.0, 0.0, 0.0, 0.0])
	if sclass != "":
		p[2] = sk[1]
		if int(sk[0]) >= 6:
			q[3] = 0.0   # metal / glass draw their own glint (render/cel.gdshader surf)
	var combed := kind == "hair" and bool(ex.get("combed", false))
	var m := ShaderMaterial.new()
	m.shader = _cel_strands() if combed else _cel_double() if double_sided else shader("cel")
	_finish_material(m, d)
	m.set_shader_parameter("has_tex", d["tex"] != null)
	m.set_shader_parameter("kind", KINDS.get(kind, 0))
	m.set_shader_parameter("cel_p", Vector4(p[0], p[1], p[2], p[3]))
	m.set_shader_parameter("cel_q", Vector4(q[0], q[1], q[2], q[3]))
	m.set_shader_parameter("cel_g", Vector4(g[0], g[1], g[2], g[3]))
	m.set_shader_parameter("shade_tint", Vector3(shade.r, shade.g, shade.b))
	m.set_shader_parameter("tint_k", 0.35 if kind == "skin" or kind == "face" else 1.0)
	m.set_shader_parameter("surf", int(sk[0]))
	var uv_m := float(extra.get("uv_m", 0.0))
	m.set_shader_parameter("surf_k", Vector4(uv_m / float(sk[5]) if float(sk[5]) > 0.0 else 0.0,
		sk[2], sk[3], sk[4]))
	if float(sk[5]) > 0.0:
		m.set_shader_parameter("detail_tex", char_detail())
	if extra.has("head_c"):
		m.set_shader_parameter("head_c", extra["head_c"])
	m.set_shader_parameter("head_rigid", bool(extra.get("head_rigid", false)))
	m.set_shader_parameter("brim_y", float(extra.get("brim_y", 0.0)))
	if kind == "hair":
		m.set_shader_parameter("hair_b", _hair_band(src, ex, extra))
	if combed:
		m.set_shader_parameter("combed", true)
		m.set_shader_parameter("wisps", bool(extra.get("wisps", ex.get("wisps", false))))
		m.set_shader_parameter("strand_tex", strands())
	m.resource_name = n
	if d["blend"]:
		m.render_priority = 1
	return m


## The cel shader drawing both faces (double-sided garments: the inside of a sleeve or a hem seen from below).
static func _cel_double() -> Shader:
	if _cel_ds == null:
		_cel_ds = Shader.new()
		_cel_ds.code = shader("cel").code.replace("render_mode diffuse_lambert,", "render_mode cull_disabled, diffuse_lambert,")
	return _cel_ds


## ... and for combed hair (actors/groom.gd), whose locks are cut from the strand sheet: the cut spreads over the
## samples of a pixel, so the points stay thin and whole at a distance.
static func _cel_strands() -> Shader:
	if _cel_cut == null:
		_cel_cut = Shader.new()
		_cel_cut.code = "#define MV_COVERAGE\n" + _cel_double().code.replace("render_mode cull_disabled,", "render_mode cull_disabled, alpha_to_coverage_and_one,")
	return _cel_cut


static func strands() -> Texture2D:
	if _strands == null:
		_strands = load("res://render/tex/hair_strands.png")
	return _strands


## Hair band (web hairBand + hairDarkTag): extras.hairBand {y, half, strength, teeth} (y above the head centre, metres),
## else from the hair mesh's top (extra.hair_top); z = -1 - how black the hair is (its mean albedo).
static func _hair_band(src: Material, ex: Dictionary, extra: Dictionary) -> Vector4:
	var v := Vector4.ZERO
	var hb = ex.get("hairBand")
	if hb is Dictionary and float(hb.get("y", 0.0)) > 0.0 and float(hb.get("half", 0.0)) > 0.0:
		v = Vector4(float(hb.y), float(hb.half), float(hb.get("teeth", 0.0)), float(hb.get("strength", 1.0)))
	elif float(extra.get("hair_top", 0.0)) > 0.05:
		var top := float(extra.hair_top)
		v = Vector4(top * 0.6, maxf(0.012, top * 0.12), 0.0, 1.0)
	if v.z < 0.5:
		var c := _mean_albedo(src)
		var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		var warm := (c.r - c.b) / maxf(maxf(c.r, maxf(c.g, c.b)), 1e-3)
		v.z = -1.0 - (1.0 - smoothstep(0.06, 0.2, lum)) * (1.0 - smoothstep(0.12, 0.35, warm))
	return v


## Mean albedo of a material (colour x its map's mean, sRGB values like the web's canvas read).
static func _mean_albedo(src: Material) -> Color:
	var d := _base(src)
	var c: Color = d["color"]
	var t: Texture2D = d["tex"]
	if t:
		var img := t.get_image()
		if img:
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			img.resize(4, 4, Image.INTERPOLATE_BILINEAR)
			var acc := Color(0, 0, 0)
			var k := 0
			for y in 4:
				for x in 4:
					var px := img.get_pixel(x, y)
					if px.a > 0.5:
						acc += px
						k += 1
			if k > 0:
				c = Color(c.r * acc.r / k, c.g * acc.g / k, c.b * acc.b / k)
	return c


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


## The ink hull of a cel material (web buildOutlines weights: face 0.45, hair 0.85, the rest 1; double-sided garments
## -0.85 = no pull toward the camera; mesh_k: her hair mesh x0.65, the witch hat x0.12).
static func outline_for(m: ShaderMaterial, kind: String, mesh_k := 1.0) -> ShaderMaterial:
	var o := ShaderMaterial.new()
	o.shader = shader("outline")
	o.set_shader_parameter("albedo", m.get_shader_parameter("albedo"))
	var t = m.get_shader_parameter("albedo_tex")
	if t:
		o.set_shader_parameter("albedo_tex", t)
	o.set_shader_parameter("alpha_scissor", m.get_shader_parameter("alpha_scissor"))
	var w := 0.45 if kind == "face" else 0.85 if kind == "hair" else 1.0
	var body := kind == "cloth" or kind == "skin"
	if body:   # round 19: skin and clothes in their own coloured ink, a little wider (the hat keeps its hairline)
		w = BODY_INK if is_equal_approx(mesh_k, 1.0) else 1.0
		o.set_shader_parameter("ink_k", 1.0)
	var g = m.get_shader_parameter("cel_g")
	if g is Vector4 and g.z > 0.5 and m.shader == _cel_ds:
		w = -0.85 * absf(w)
	o.set_shader_parameter("weight", w * mesh_k)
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
	var head_c := Vector3(0, 1.45, 0)
	var panels := {}
	var atlas: ImageTexture
	var ao := {}
	if character:
		var sheet := FittedLight.find(asset_id, meshes, true)
		if sheet.is_empty():          # another cut of the clothes (Low's shorter sleeves): its measures alone
			sheet = FittedLight.find(asset_id, meshes, false)
		if sheet:
			head_c = sheet.head
			panels = sheet.panel
			atlas = sheet.atlas
		else:
			head_c = _head_centre(meshes)
			ao = _char_ao(meshes)
	var brim_y := _brim(meshes, head_c) if character else 0.0
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var tiny := false
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			if src is ShaderMaterial and (src as ShaderMaterial).shader in [shader("toon"), shader("cel"), _cel_ds, _cel_cut]:
				continue
			var ak := "%d:%d" % [mi.mesh.get_instance_id(), i] if character else ""
			var baked = panels.get(ak) if character else null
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
				var ex2 := {"head_c": head_c, "head_rigid": character and kind in ["face", "hair", "eye", "line"]}
				if kind in ["face", "hair"]:
					ex2["brim_y"] = brim_y
				if kind == "hair":
					ex2["hair_top"] = mi.mesh.get_aabb().end.y - head_c.y
				if kind == "cloth":
					ex2["uv_m"] = baked[0] if baked != null else _uv_metres(mi.mesh, i)
				var cm := cel(src, kind, ex2)
				var d := _base(src)
				# The thin silver locks overlap as they bend. An extruded
				# backface draws ink through the neighbouring sheet on turns.
				# Their edge colour lives on the lit strand itself.
				var silver := kind == "hair" and ((cm.get_shader_parameter("cel_q") as Vector4).w > 0.0 or cm.shader == _cel_cut)
				if outline and not silver and not d["blend"] and float(d["alpha"]) <= 0.01 \
						and kind != "eye" and kind != "line" and n.findn("HairBack") < 0:
					cm.next_pass = outline_for(cm, kind, 0.12 if mi.name == "akari_witch_hat" else 0.65 if mi.name == "akari_hair" else 1.0)
					if src and src.has_meta(&"outline"):      # what a cut wants of its line (actors/fine_cut.gd _small, garment_fit.gd _full_gown)
						var wish: Dictionary = src.get_meta(&"outline")
						for knob: String in wish:
							(cm.next_pass as ShaderMaterial).set_shader_parameter(knob, wish[knob])
				m = cm
				_converted[key] = m
			else:
				var n2 := src.resource_name if src else ""
				m = _toon_from(src, mats.get(n2, {}), glow)
				_converted[key] = m
			# three's GLTFLoader turns vertex colours on whenever the primitive has COLOR_0; Godot's importer doesn't always
			if m is ShaderMaterial and mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
				(m as ShaderMaterial).set_shader_parameter("use_vertex_color", true)
			if atlas and baked != null and baked[1] >= 0:
				m = _ao_material(m, ak, atlas, baked[1])
			elif ao.has(ak):
				m = _ao_material(m, ak, ao[ak])
			mi.set_surface_override_material(i, m)
			if character and src and _re_tiny.search(src.resource_name):
				tiny = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tiny else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if character:
		Faces.wear(root, asset_id)
	if character and _has_bone(root, "J_Bip_C_Head") and root.get_node_or_null("cel_head") == null:
		var ch := CEL_HEAD.new()
		ch.name = "cel_head"
		root.add_child(ch)
	return root


## Offline authoring, or a new/incompatible model on a compute-capable
## renderer. Keep the live path available for modelling and custom assets.
static func _char_ao(meshes: Array) -> Dictionary:
	if G != null and str(G.quality.get("name", "high")) == "low":
		return {}
	var targets := []
	var all := []
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		all.append(mi)
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			var n := src.resource_name if src else ""
			var d := _base(src)
			if kind_of(n) in ["cloth", "skin"] and not d["blend"] and float(d["alpha"]) <= 0.01:
				targets.append([mi, i])
	return CHAR_AO.bake(all, targets)


## One material per surface where the crease shade is baked (the converted material is shared by its source material,
## which a model may use on many surfaces); clones of the model share it.
static func _ao_material(m: Material, key: String, tex: Texture2D, first := 0) -> Material:
	if not (m is ShaderMaterial):
		return m
	if _ao_mats.has(key):
		return _ao_mats[key]
	var d := (m as ShaderMaterial).duplicate() as ShaderMaterial
	d.set_shader_parameter("ao_tex", tex)
	d.set_shader_parameter("ao_first", first)
	d.set_shader_parameter("has_ao", true)
	_ao_mats[key] = d
	return d


## Metres of the mesh per unit of its UV on one surface (the median over a few hundred edges; 0 without UVs): the
## characters' detail relief is laid on the garment's own UVs at a fixed size in metres (SURF tile).
static func _uv_metres(mesh: Mesh, s: int) -> float:
	var key := "%d:%d" % [mesh.get_instance_id(), s]
	if _uv_m_cache.has(key):
		return _uv_m_cache[key]
	var out := 0.0
	if mesh is ArrayMesh:
		var arr := (mesh as ArrayMesh).surface_get_arrays(s)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv = arr[Mesh.ARRAY_TEX_UV]
		var idx = arr[Mesh.ARRAY_INDEX]
		if uv is PackedVector2Array and (uv as PackedVector2Array).size() == pos.size() and pos.size() >= 3:
			var n: int = (idx as PackedInt32Array).size() / 3 if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty() else pos.size() / 3
			var step := maxi(1, n / 300)
			var ratios := PackedFloat32Array()
			for t in range(0, n, step):
				for e in 3:
					var a := t * 3 + e
					var b := t * 3 + (e + 1) % 3
					if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
						a = idx[a]
						b = idx[b]
					var lu: float = (uv[a] as Vector2).distance_to(uv[b])
					if lu > 1e-6:
						ratios.append(pos[a].distance_to(pos[b]) / lu)
			if ratios.size() > 8:
				ratios.sort()
				out = ratios[ratios.size() / 2]
	_uv_m_cache[key] = out
	return out


## How high over the middle of the head (m) the brim of a hat lies in front, 0 without a hat: under it hair and forehead
## take a soft shade (render/cel.gdshader brim_y).
static func _brim(meshes: Array, head_c: Vector3) -> float:
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or not str(mi.name).ends_with("_hat"):
			continue
		var low := INF
		for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var z := v.z - head_c.z
			if z > 0.07 and z < 0.12 and absf(v.x) < 0.05:
				low = minf(low, v.y - head_c.y)
		return low if low < 0.2 else 0.0
	return 0.0


## The head centre in bind space (web: the box centre of the Face material's base positions, morphs left out).
static func _head_centre(meshes: Array) -> Vector3:
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat and mat.resource_name == "Face" and mi.mesh is ArrayMesh:
				if _head_c_cache.has(mi.mesh):
					return _head_c_cache[mi.mesh]
				var pos: PackedVector3Array = (mi.mesh as ArrayMesh).surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				if pos.is_empty():
					continue
				var box := AABB(pos[0], Vector3.ZERO)
				for v in pos:
					box = box.expand(v)
				_head_c_cache[mi.mesh] = box.get_center()
				return box.get_center()
	return Vector3(0, 1.45, 0)


## One grass patch: B blades in an S x S m cell (web grass.js patchGeometry: n x n soft clumps, n = max(2, round(sqrt(B /
## 12))), blades spread .34 / n of the cell round a clump's centre and facing out from it, 1 in 5 loose between them,
## evenly scattered). All vertices of a blade sit at its root; render/grass.gdshader grows it on the ground. Per vertex:
## UV = (side x the level's width, t) at the web's levels (3 segments: widths 1 / .72 / .4 at t 0 / .42 / .76, 2: 1 / .52
## at 0 / .55, then the tip), UV2 = (height hash, clump hash), COLOR = (facing / TAU, lean, keep, width hashes), VERTEX.y =
## the blade's distance from its clump centre (web cR, 0..1) or -1 loose, -2 a loose basal leaf (web: loose and a hash
## over .72). The facing is the web's fountain: normalize(outward x cR x 1.6 + a random way x (.45 | 1 loose)).
const BLADE_LEVELS := {4: [[0.81, 0.0], [1.0, 0.25], [0.79, 0.55], [0.38, 0.81]], 3: [[1.0, 0.0], [0.72, 0.42], [0.4, 0.76]], 2: [[1.0, 0.0], [0.52, 0.55]], 1: [[1.0, 0.0]]}
static func grass_patch(cell: float, blades: int, segs: int, seed := 7, ridged := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var levels: Array = BLADE_LEVELS.get(segs, BLADE_LEVELS[1])
	var n := maxi(2, roundi(sqrt(blades / 12.0)))
	var centres: Array[Vector2] = []
	var clump_h: Array[float] = []
	for k in n * n:
		centres.append(Vector2((k % n + 0.2 + 0.6 * rng.randf()) / n, (k / n + 0.2 + 0.6 * rng.randf()) / n))
		clump_h.append(rng.randf())
	var spread := 0.34 / n
	var g := int(ceil(sqrt(float(blades))))
	for b in blades:
		var root: Vector2
		var out := Vector2.ZERO   # web dir0: outward from the clump centre x cR
		var ch: float
		var kind := 0.0
		var loose := rng.randf() < 0.2
		if loose:
			root = Vector2((b % g + rng.randf()) / g, (b / g % g + rng.randf()) / g)
			ch = rng.randf()
			kind = -2.0 if rng.randf() > 0.72 else -1.0
		else:
			var ci := rng.randi() % centres.size()
			var r := sqrt(rng.randf())
			var a := rng.randf() * TAU
			out = Vector2(cos(a), sin(a)) * r
			root = (centres[ci] + out * spread).clamp(Vector2(0.001, 0.001), Vector2(0.999, 0.999))
			ch = clump_h[ci]
			kind = r
		root *= cell
		var y0 := rng.randf() * TAU
		var fwd := (out * 1.6 + Vector2(cos(y0), sin(y0)) * (1.0 if loose else 0.45) + Vector2(1e-4, 0.0)).normalized()
		var col := Color(fposmod(fwd.angle(), TAU) / TAU, rng.randf(), rng.randf(), rng.randf())
		var u2 := Vector2(rng.randf(), ch)
		var base := verts.size()
		for lv in levels:
			for side in ([-1.0, 0.0, 1.0] if ridged else [-1.0, 1.0]):
				verts.append(Vector3(root.x, kind, root.y))
				uvs.append(Vector2(side * lv[0], lv[1]))
				uv2s.append(u2)
				cols.append(col)
				norms.append(Vector3.UP)
		verts.append(Vector3(root.x, kind, root.y))
		uvs.append(Vector2(0.0, 1.0))
		uv2s.append(u2)
		cols.append(col)
		norms.append(Vector3.UP)
		var pitch := 3 if ridged else 2
		for k in segs - 1:
			for j in pitch - 1:
				var a := base + k * pitch + j
				idx.append_array([a, a + 1, a + pitch + 1, a, a + pitch + 1, a + pitch])
		var top := base + (segs - 1) * pitch
		for j in pitch - 1:
			idx.append_array([top + j, top + j + 1, top + pitch])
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
	# blades are grown in the shader (ground height from the field): a tall box keeps the patch from being culled until
	# grass_follow knows the ground
	mesh.custom_aabb = AABB(Vector3(-1.5, -200.0, -1.5), Vector3(cell + 3.0, 800.0, cell + 3.0))
	return mesh


## Keep shared materials, meshes and deterministic cell origins. Grass receives the same sector culling as flowers, only
## the innermost ring stays a single draw.
static func _batches(node: Node3D, wedges: Array, patch: Mesh, m: ShaderMaterial, cell: float, label: String, top: float) -> void:
	for w in wedges.size():
		var cells: Array = wedges[w]
		if cells.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = patch
		mm.instance_count = cells.size()
		for c in cells.size():
			mm.set_instance_transform(c, Transform3D(Basis.IDENTITY, cells[c]))
		var mi := MultiMeshInstance3D.new()
		mi.name = label if w == 0 and label.begins_with("Ring") else "%s_%d" % [label, w]
		_set_cells_rect(mi, cells, cell)
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 1 << 17   # render layer 18: left out of the water mirror like the grass (web reflect.js skips flora)
		mi.set_meta("cell", cell)
		mi.set_meta("top", top)
		mi.material_override = m
		node.add_child(mi)


## Grass cells on world-fixed grids. The outer rings are split for frustum culling.
## field = the bake's field texture (r height, g path m, b river m) over field_rect (x0, z0, w, d); without one the
## blades stand on ground_y. Rings past q.grass_range are dropped; q.flora_density scales the blades per cell.
## ground_noise = the bake's terrain noise (web gNoise: plaza rims, yard islands, vegetable tones), else the look's.
## Keep it centred with grass_follow(node, camera_pos, …) (cheap: moves each ring by whole cells).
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
		# Close the gaps around the camera on the sparse preset. Keep
		# the outer rings, total range and flower budgets unchanged.
		var near_density := lerpf(dens, 1.0, 0.32) if dens < 0.7 and i < 2 else dens
		var blades := maxi(4, int(float(r[3]) * near_density))
		var patch := grass_patch(cell, blades, int(r[4]), 7 + i * 13, i == 0)
		var reach_in := maxf(lo - band_lo * 0.5 - cell * 1.5, 0.0)
		var reach_out := hi + band_hi * 0.5 + cell * 1.5
		node.set_meta("reach", maxf(float(node.get_meta("reach", 0.0)), reach_out))
		var n := int(ceil(reach_out / cell))
		var sectors := FLOWER_SECTORS if i >= 1 else 1
		var wedges := []
		for w in sectors:
			wedges.append([])
		for j in range(-n, n):
			for k in range(-n, n):
				var c := Vector2((k + 0.5) * cell, (j + 0.5) * cell)
				var dist := c.length()
				if dist + cell * 0.71 >= reach_in and dist - cell * 0.71 <= reach_out:
					var w := int(floor((c.angle() + PI) / TAU * sectors)) % sectors if sectors > 1 else 0
					wedges[w].append(Vector3(k * cell, 0.0, j * cell))
		var m := ShaderMaterial.new()
		m.shader = shader("grass")
		m.set_shader_parameter("look_noise", noise())
		m.set_shader_parameter("ground_noise", ground_noise if ground_noise else noise())
		m.set_shader_parameter("ring", Vector4(lo, hi, band_lo, band_hi))
		m.set_shader_parameter("last_ring", 1.0 if last else 0.0)
		m.set_shader_parameter("width_k", float(r[5]))
		m.set_shader_parameter("segs", float(r[4]))
		m.set_shader_parameter("cell", cell)
		m.set_shader_parameter("blade_density", float(blades) / (cell * cell))
		m.set_shader_parameter("paddy_crops", PADDY_CROPS)
		m.set_shader_parameter("paddy_reach", paddy_reach(q))
		var pl := paddy_lod(q)
		m.set_shader_parameter("paddy_lod", Vector4(pl[0], pl[1], pl[3], pl[4]))
		m.set_shader_parameter("paddy_shrine", PADDY_SHRINE)
		m.set_shader_parameter("ground_y", ground_y)
		if field:
			m.set_shader_parameter("field", field)
			m.set_shader_parameter("has_field", true)
			m.set_shader_parameter("field_rect", field_rect)
		_set_wood(m)
		_batches(node, wedges, patch, m, cell, "Ring%d" % i, clampf(1.6 * hi, RING_TOP[0], RING_TOP[1]))
	# the wild flower sprays (web grass.js flowerRings): one spray per cell, rings that hand over by growing / shrinking
	var fr: Array = FLOWER_RINGS.get(str(q.get("name", "high")), FLOWER_RINGS.high)
	for i in fr.size():
		var r: Array = fr[i]
		var cell: float = r[0]
		var r_out: float = r[1]
		var r_in: float = r[2]
		# their own clear zones are picked out to here
		node.set_meta("reach_flowers", maxf(float(node.get_meta("reach_flowers", 0.0)), r_out + 1.5 * cell + 3.0))
		var mesh := flower_patch(i > 0, q.get("compact_world", false))
		mesh.custom_aabb = AABB(Vector3(-2.0, -200.0, -2.0), Vector3(cell + 4.0, 800.0, cell + 4.0))
		var m := ShaderMaterial.new()
		m.shader = shader("grass")
		m.set_shader_parameter("flowers", true)
		m.set_shader_parameter("flower_ring", Vector4(r_in, r_out, float(fr[i - 1][3]) if i > 0 else 0.0, float(r[3])))
		m.set_shader_parameter("mesh_rays", float(FLOWER_RAYS[1 if i > 0 else 0]))
		m.set_shader_parameter("head_r", 0.215 if i > 0 else 0.183)
		m.set_shader_parameter("flower_sea", FLOWER_SEA)
		m.set_shader_parameter("look_noise", noise())
		m.set_shader_parameter("ground_noise", ground_noise if ground_noise else noise())
		m.set_shader_parameter("cell", cell)
		m.set_shader_parameter("ground_y", ground_y)
		if field:
			m.set_shader_parameter("field", field)
			m.set_shader_parameter("has_field", true)
			m.set_shader_parameter("field_rect", field_rect)
		_set_wood(m)
		# the ring's cells in FLOWER_SECTORS wedges, one MultiMesh each: the camera's frustum culls the wedges behind
		# and beside it (the web draws only the view cone's range of its angle-sorted cells). The cells at her feet are a
		# draw of their own: with them every wedge would reach into the view.
		var n := int(ceil(r_out / cell)) + 2
		var wedges: Array = []
		for w in FLOWER_SECTORS + 1:
			wedges.append([])
		for j in range(-n, n + 1):
			for k in range(-n, n + 1):
				var dist := Vector2(k + 0.5, j + 0.5).length() * cell
				if dist >= r_in - 1.5 * cell and dist <= r_out + 1.5 * cell + 3.0:
					var w := int(floor((atan2(j + 0.5, k + 0.5) + PI) / TAU * FLOWER_SECTORS)) % FLOWER_SECTORS if dist > 2.5 * cell else FLOWER_SECTORS
					wedges[w].append(Vector3(k * cell, 0.0, j * cell))
		_batches(node, wedges, mesh, m, cell, "Flowers%d" % i, clampf(1.6 * r_out, RING_TOP[0], RING_TOP[1]))
	return node


## One wild flower spray: stems with two leaves, each with heads of petals round a centre (the far rings: three stems,
## two heads, fewer petals, no leaves). The heads are not built here: every petal and centre vertex carries where it
## sits on its head (polar), and render/grass.gdshader (flowers) gives each head its flower (petal count, width, cup,
## size, tilt, colour) by the petal colour of the place. CUSTOM0 = the stem's spot in the cell (u, v), yaw, variation;
## CUSTOM1 = role (0 stem, 1 leaf, 2 petal, 3 centre), petal index k, rank (the order the wake takes them), side l
## (-1..1 across the petal; the centre: 0 apex, 1 rim); CUSTOM2 = the head's centre (spray space), r (0..1 out along the
## petal; the centre's rim index). VERTEX = the form (stems, leaves) or the head's centre (petals, centres).
const FLOWER_RAYS := [8, 5]       # petals per head in the mesh (near, far): a head of fewer petals folds the rest away
static func flower_patch(distant: bool, compact := false) -> ArrayMesh:
	var stems: Array = [[0.24, 0.4], [0.53, 0.57], [0.75, 0.32]] if distant else [[0.16, 0.4], [0.4, 0.31], [0.63, 0.58], [0.77, 0.71]]
	var rays: int = FLOWER_RAYS[1 if distant else 0]
	# Paired shoulders and a scalloped lip. Even the far spray has a
	# shaped tip. The folds share the shader's species and contact data.
	var outline: Array = [[0.1, 0.0], [0.72, -0.88], [1.0, 0.0], [0.72, 0.88]] if distant else \
		[[0.09, 0.0], [0.46, -0.91], [0.81, -0.92], [1.0, -0.36], [1.0, 0.36], [0.81, 0.92], [0.46, 0.91]]
	# The mobile strip keeps the near spray's species, petal count, hit
	# response and seeds. Triangulate the cup from the heart instead of
	# adding a centre rib and a separate edge for every side of each petal.
	if compact and not distant:
		outline = [[0.08, 0.0], [0.61, -0.94], [0.97, -0.47], [0.97, 0.47], [0.61, 0.94]]
	var rim_n := 4 if distant else 7
	var g := {"pos": [], "c0": [], "c1": [], "c2": [], "idx": []}
	for j in stems.size():
		var bl := [float(stems[j][0]), float(stems[j][1]), j * 2.399 + 0.34, fmod(j * 0.373 + 0.12, 1.0)]
		_fp_ribbon(g, bl, Vector3.ZERO, Vector3(0.035, 0.99, 0.015), 0.014 if distant else 0.009, not distant)
		if not distant:
			for lf in [[0.2, 1.0], [0.43, -1.0]]:
				var t: float = lf[0]
				var sd: float = lf[1]
				var a := _fp_add(g, bl, Vector3(0.0, t, 0.0), [1.0, 0.0, 0.0, 0.0])
				var b := _fp_add(g, bl, Vector3(sd * 0.07, t + 0.08, -0.032), [1.0, 0.0, 0.0, 0.0])
				var c := _fp_add(g, bl, Vector3(sd * 0.17, t + 0.18, 0.03), [1.0, 0.0, 0.0, 0.0])
				var d := _fp_add(g, bl, Vector3(sd * 0.06, t + 0.115, 0.041), [1.0, 0.0, 0.0, 0.0])
				g.idx.append_array([a, b, c, a, c, d])
		for k in (2 if distant else 3):
			var ang: float = bl[2] + (k + 1) * 2.35
			var ctr := Vector3(0.035, 0.99, 0.015) if k == 0 else Vector3(cos(ang) * (0.11 + 0.02 * k), 0.7 + 0.09 * k, sin(ang) * 0.105)
			if k > 0:
				_fp_ribbon(g, bl, Vector3(0.02, ctr.y - 0.18, 0.009), ctr, 0.009 if distant else 0.005, not distant)
			for k2 in rays:
				var rank := (fmod(k2 * (2 if distant else 5) + k + j, rays) + 0.5) / rays
				var first: int = g.pos.size()
				for o: Array in outline:
					_fp_add(g, bl, ctr, [2.0, float(k2), rank, float(o[1])], ctr, float(o[0]))
				if distant:
					g.idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
				elif compact:
					g.idx.append_array([first, first+1, first+2, first, first+2, first+3, first, first+3, first+4])
				else:
					var rib := _fp_add(g, bl, ctr, [2.0, float(k2), rank, 0.0], ctr, 0.55)
					for e in outline.size():
						g.idx.append_array([rib, first + e, first + (e + 1) % outline.size()])
			var apex := _fp_add(g, bl, ctr, [3.0, 0.0, 0.0, 0.0], ctr, 0.0)
			for e in rim_n:
				_fp_add(g, bl, ctr, [3.0, 0.0, 0.0, 1.0], ctr, float(e))
			for e in rim_n:
				g.idx.append_array([apex, apex + 1 + e, apex + 1 + (e + 1) % rim_n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(g.pos)
	var nrm := PackedVector3Array()
	nrm.resize(g.pos.size())
	nrm.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array(g.c0)
	arr[Mesh.ARRAY_CUSTOM1] = PackedFloat32Array(g.c1)
	arr[Mesh.ARRAY_CUSTOM2] = PackedFloat32Array(g.c2)
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(g.idx)
	var fmt := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
	return mesh


static func _fp_add(g: Dictionary, bl: Array, p: Vector3, c1: Array, ctr := Vector3.ZERO, r := 0.0) -> int:
	g.pos.append(p)
	g.c0.append_array(bl)
	g.c1.append_array(c1)
	g.c2.append_array([ctr.x, ctr.y, ctr.z, r])
	return g.pos.size() - 1


static func _fp_ribbon(g: Dictionary, bl: Array, a: Vector3, b: Vector3, w: float, tube: bool) -> void:
	if tube:
		# A slender three-sided stem with a real cross-section so the
		# flower never floats when seen edge on. Keep far ribbons cheap.
		var first: int = g.pos.size()
		for j in 3:
			var t := j * TAU / 3.0
			var edge := Vector3(cos(t), 0.0, sin(t)) * w
			_fp_add(g, bl, a + edge, [0.0, 0.0, 0.0, 0.0])
			_fp_add(g, bl, b + edge * 0.6, [0.0, 0.0, 0.0, 0.0])
		for j in 3:
			var x := first + j * 2
			var y := first + (j + 1) % 3 * 2
			g.idx.append_array([x, y, y + 1, x, y + 1, x + 1])
		return
	var i := _fp_add(g, bl, a - Vector3(w, 0.0, 0.0), [0.0, 0.0, 0.0, 0.0])
	_fp_add(g, bl, a + Vector3(w, 0.0, 0.0), [0.0, 0.0, 0.0, 0.0])
	_fp_add(g, bl, b + Vector3(w * 0.6, 0.0, 0.0), [0.0, 0.0, 0.0, 0.0])
	_fp_add(g, bl, b - Vector3(w * 0.6, 0.0, 0.0), [0.0, 0.0, 0.0, 0.0])
	g.idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


## Re-centre grass rings on a point (the camera): each ring snaps to its own cell grid, so blades never swim. above = its
## height over the ground: the rings too small to see from there are hidden (RING_TOP). ground = World.ground_span: with
## it every wedge gets a box as high as its ground, so the view leaves out what lies over, under and beside it.
static func grass_follow(node: Node3D, pos: Vector3, above := 0.0, ground := Callable()) -> void:
	var p := Vector2(pos.x, pos.z)
	node.set_meta("follow_at", p)
	if node.has_meta("clear_zones") and p.distance_to(node.get_meta("clear_at", Vector2.INF)) > GRASS_CLEAR_STEP:
		_grass_clear_near(node, p)
	var turns := 8                    # boxes a call: a ring's reach far enough round it to wait for their turn
	for i in node.get_child_count():
		var ring := node.get_child(i) as GeometryInstance3D
		var cell: float = ring.get_meta("cell", 1.0)
		var next := Vector3(floorf(pos.x / cell) * cell, 0.0, floorf(pos.z / cell) * cell)
		if ring.global_position != next:
			ring.global_position = next
		if ground.is_valid():
			var gone := next.distance_to(ring.get_meta("boxed", Vector3.INF))
			if gone > GRASS_STRIDE * 2.0 or (gone > GRASS_STRIDE and turns > 0):
				turns -= 1
				_grass_box(ring, next, ground)
		ring.visible = above < float(ring.get_meta("top", INF)) * (1.05 if ring.visible else 0.95) \
			and not ring.get_meta("bare", false) and not ring.get_meta("sunk", false)
	var now := Time.get_ticks_msec()
	if now - _hold_ms >= GRASS_HOLD_STEP or now < _hold_ms:
		_hold_ms = now
		_grass_hold_near(node, p)


## The box of a wedge whose ring stands at `at`, over the ground it may cover until the next one is due.
static func _grass_box(mi: GeometryInstance3D, at: Vector3, ground: Callable) -> void:
	var lo: Vector2 = mi.get_meta("cells_lo") - Vector2(2.0, 2.0)
	var hi: Vector2 = mi.get_meta("cells_hi") + Vector2(2.0, 2.0)
	var pad := GRASS_STRIDE * 2.0
	var y: Vector2 = ground.call(Rect2(at.x + lo.x - pad, at.z + lo.y - pad, hi.x - lo.x + 2.0 * pad, hi.y - lo.y + 2.0 * pad))
	mi.custom_aabb = AABB(Vector3(lo.x, y.x - GRASS_ROOM.x, lo.y), Vector3(hi.x - lo.x, y.y - y.x + GRASS_ROOM.x + GRASS_ROOM.y, hi.y - lo.y))
	mi.set_meta("sunk", y.y < GRASS_SEA - 0.3)
	mi.set_meta("boxed", at)


static var _holds: Array = []
static var _hold_ms := 0
static var _hold_a := PackedVector4Array()
static var _hold_b := PackedVector4Array()


## Something lying on the grass keeps the blades and flowers down under its footprint, with a short band round it
## where they come back: a prop for good, a rigid body (a craft part: logs, crates, barrels) only while it rests
## (asleep or frozen, not held), and only where its bottom lies on the ground (not up on a roof, a table or in her
## hands). half = the half extents of its box in its own frame, centred on it; Vector3.ZERO: the box of its meshes,
## taken the first time it is near. Freed nodes drop out by themselves.
static func grass_hold(n: Node3D, half := Vector3.ZERO) -> void:
	n.set_meta("grass_hold", AABB(-half, half * 2.0) if half != Vector3.ZERO else AABB())
	if not _holds.has(n):
		_holds.append(n)


static func _hold_rests(h: Node3D) -> bool:
	if h is RigidBody3D:
		var b := h as RigidBody3D
		return (b.sleeping or b.freeze) and b.get("held") != true
	return true


## The footprint on the ground of a box (local AABB under the node's transform) as an oriented rectangle: centre x, z
## + its long axis (unit), and half length, half width, the bottom's height.
static func _hold_rect(xf: Transform3D, box: AABB) -> Array:
	var c := xf * box.get_center()
	var hb := box.size * 0.5
	var ax := [xf.basis.x * hb.x, xf.basis.y * hb.y, xf.basis.z * hb.z]
	var u := Vector2.ZERO
	for a: Vector3 in ax:
		if a.x * a.x + a.z * a.z > u.length_squared():
			u = Vector2(a.x, a.z)
	if u.length_squared() < 1e-6:
		return []
	u = u.normalized()
	var v := Vector2(-u.y, u.x)
	var hu := 0.0
	var hv := 0.0
	var hy := 0.0
	for a: Vector3 in ax:
		hu += absf(a.x * u.x + a.z * u.y)
		hv += absf(a.x * v.x + a.z * v.y)
		hy += absf(a.y)
	return [Vector4(c.x, c.z, u.x, u.y), Vector4(hu, hv, c.y - hy, 0.0)]


static func _grass_hold_near(node: Node3D, p: Vector2) -> void:
	var near: Array = []
	var i := _holds.size() - 1
	while i >= 0:
		var h = _holds[i]
		if not is_instance_valid(h):
			_holds.remove_at(i)
		elif (h as Node3D).is_inside_tree() and (h as Node3D).is_visible_in_tree() and _hold_rests(h):
			var g: Vector3 = (h as Node3D).global_position
			var dd := Vector2(g.x - p.x, g.z - p.y).length_squared()
			if dd < GRASS_HOLD_R * GRASS_HOLD_R:
				near.append([dd, h])
		i -= 1
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var pa := PackedVector4Array()
	var pb := PackedVector4Array()
	for e: Array in near:
		if pa.size() >= GRASS_HOLD_MAX:
			break
		var h: Node3D = e[1]
		var box: AABB = h.get_meta("grass_hold", AABB())
		if box.size == Vector3.ZERO:
			box = _hold_mesh_box(h)
			h.set_meta("grass_hold", box)
			if box.size == Vector3.ZERO:
				continue
		var r := _hold_rect(h.global_transform, box)
		if not r.is_empty():
			pa.append(r[0])
			pb.append(r[1])
	if pa == _hold_a and pb == _hold_b and node.has_meta("hold_set"):
		return
	_hold_a = pa
	_hold_b = pb
	node.set_meta("hold_set", true)
	for k in node.get_child_count():
		var mi := node.get_child(k) as MultiMeshInstance3D
		if mi and mi.material_override is ShaderMaterial:
			var m := mi.material_override as ShaderMaterial
			m.set_shader_parameter("press_a", pa)
			m.set_shader_parameter("press_b", pb)
			m.set_shader_parameter("press_n", pa.size())


## The box of a node's meshes in its own frame (a prop handed over without its size).
static func _hold_mesh_box(h: Node3D) -> AABB:
	var box := AABB()
	var inv := h.global_transform.affine_inverse()
	for vi in h.find_children("*", "VisualInstance3D", true, false):
		var b: AABB = (inv * (vi as VisualInstance3D).global_transform) * (vi as VisualInstance3D).get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	return box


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
	# At boot a ring may not have followed the camera yet. Never send the
	# whole map to a fixed-size local uniform buffer, even for one frame.
	_grass_clear_near(node, node.get_meta("follow_at", Vector2.ZERO))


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
	var lim_fl := maxf(float(node.get_meta("reach_flowers", 0.0)) + GRASS_CLEAR_STEP, lim)
	var near: Array = []
	var near_fl: Array = []
	for zn: Dictionary in node.get_meta("clear_zones", []):
		var o := _zone_out(zn, p)
		if o < lim:
			near.append(zn)
		if o < lim_fl:
			near_fl.append(zn)
	node.set_meta("clear_at", p)
	_grass_clear_set(node, near, near_fl)
	_grass_hide_bare(node, p, near_fl)


## A ring or flower wedge whose every cell lies in a bare box (the City of Magic, a room floor: inside 0, no water
## level) is hidden: the shader would clear every blade, but its vertices would still run (in the city on high: the
## three near grass rings and most flower wedges, measured in docs/systems/look.md "Frame cost"). Its cells' rect
## (_set_cells_rect) is taken round the camera, one cell for the ring's snap and GRASS_CLEAR_STEP for the next pick.
static func _grass_hide_bare(node: Node3D, p: Vector2, zones: Array) -> void:
	for i in node.get_child_count():
		var mi := node.get_child(i) as GeometryInstance3D
		if mi == null or not mi.has_meta("cells_lo"):
			continue
		var pad := float(mi.get_meta("cell", 1.0)) + GRASS_CLEAR_STEP
		var lo: Vector2 = p + (mi.get_meta("cells_lo") as Vector2) - Vector2(pad, pad)
		var hi: Vector2 = p + (mi.get_meta("cells_hi") as Vector2) + Vector2(pad, pad)
		var bare := false
		for zn: Dictionary in zones:
			if zn.has("hx") and not zn.has("y") and float(zn.get("inside", 0.0)) <= 0.0 \
					and not str(zn.get("kind", "")) in ["settle", "farm"]:
				var band: Array = zn.get("band", GRASS_CLEAR_BAND)
				var m := 1.0 - minf(float(band[0]), 0.0)   # the blades come back from band[0] m outside the edge
				var c := Vector2(float(zn.x), float(zn.z))
				var h := Vector2(float(zn.hx), float(zn.hz)) - Vector2(m, m)
				if lo.x >= c.x - h.x and lo.y >= c.y - h.y and hi.x <= c.x + h.x and hi.y <= c.y + h.y:
					bare = true
					break
		mi.set_meta("bare", bare)
		mi.visible = not bare


## The rect (relative to the ring's snapped centre) that a ring's or wedge's cells cover, for _grass_hide_bare.
static func _set_cells_rect(mi: Node, cells: Array, cell: float) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c: Vector3 in cells:
		lo = lo.min(Vector2(c.x, c.z))
		hi = hi.max(Vector2(c.x + cell, c.z + cell))
	mi.set_meta("cells_lo", lo)
	mi.set_meta("cells_hi", hi)


## The zones into every ring's material: the grass rings `zones`, the wild flower rings (which reach further out)
## `zones_fl` (the same when empty).
static func _grass_clear_set(node: Node3D, zones: Array, zones_fl := []) -> void:
	var pk_grass := _clear_pack(zones)
	var pk_fl := _clear_pack(zones_fl) if not zones_fl.is_empty() else pk_grass
	for i in node.get_child_count():
		var mi := node.get_child(i) as MultiMeshInstance3D
		if mi and mi.material_override is ShaderMaterial:
			var m := mi.material_override as ShaderMaterial
			var pk: Dictionary = pk_fl if m.get_shader_parameter("flowers") == true else pk_grass
			m.set_shader_parameter("clear_zone", pk.zone)
			m.set_shader_parameter("clear_aux", pk.aux)
			m.set_shader_parameter("clear_n", (pk.zone as PackedVector4Array).size())
			m.set_shader_parameter("settle", pk.settle)
			m.set_shader_parameter("settle_n", (pk.settle as PackedVector4Array).size())
			m.set_shader_parameter("farm", pk.farm)


## The flooded trial lake (World.set_flooded): the bake's height patch (nx x nz samples 2 m apart from origin) under
## every ring, so the blades stand on the flooded heights, not 12 m over the water on the dry field's; an empty patch
## turns it off.
static func grass_flood(node: Node3D, patch: PackedFloat32Array, nx: int, nz: int, origin: Vector2) -> void:
	if node == null:
		return
	var on := patch.size() == nx * nz and nx > 1 and nz > 1
	var tex: Texture2D = null
	if on:
		tex = ImageTexture.create_from_image(Image.create_from_data(nx, nz, false, Image.FORMAT_RF, patch.to_byte_array()))
	for i in node.get_child_count():
		var mi := node.get_child(i) as MultiMeshInstance3D
		if mi and mi.material_override is ShaderMaterial:
			var m := mi.material_override as ShaderMaterial
			m.set_shader_parameter("flood_tex", tex)
			m.set_shader_parameter("flood_rect", Vector4(origin.x, origin.y, 2.0 * nx, 2.0 * nz) if on else Vector4.ZERO)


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
					var vil := Vector4(c.x, c.y, float(zn.r0), float(zn.r1))
					var fw := paddy_farm(Vector2(x, z), ground, float(fld.slope), float(fld.road), float(fld.river), vil, c)
					var pl := plot_at(x, z)
					if PADDY_CROPS and (pl.kind == "young" or pl.kind == "ripe") and minf(fw, paddy_farm(Vector2(x, z), ground,
							float(fld.slope), float(fld.road), float(fld.river), vil, PADDY_SHRINE)) > 0.33:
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


## The tier's rice detail levels (PADDY_LODS; ultra takes high's) and the reach of its hills (m from the camera).
static func paddy_lod(q: Dictionary) -> Array:
	return PADDY_LODS.get(str(q.get("name", "high")), PADDY_LODS.high)


static func paddy_reach(q: Dictionary) -> float:
	return float(paddy_lod(q)[2])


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
static var _atlas_mips: Dictionary = {}
const FLORA_ATLAS_MIPS := "res://render/tex/flora_atlas_mips.png"
static var _toon_double: Shader


## The toon look for a baked world material (systems/world material_factory; row = assets/world/materials.json row,
## instance parts add "instanced", "card", "map"). Toon / Lambert rows become render/toon.gdshader with the row's
## colour, vertex (or MultiMesh instance) colours, alpha test, emissive, map and userData.look knobs. Instanced
## flora (foliage cards and the untyped web flora parts) get the flora look (_world_flora). The shared glow rows are lamp
## glass (render/glow.gdshader); other unlit rows and custom web shaders return null: the world keeps its own for those.
static func world_material(row: Dictionary) -> Material:
	var ty := str(row.get("type", ""))
	var untyped := row.get("type") == null or ty == ""   # the web's custom flora materials carry no three type
	# the places' site trees (web decor.js procTree: makeFloraMaterial, typed as three's toon) too: through the toon path
	# the birch bark's data map read as a colour and its trunk went yellow-green
	if bool(row.get("instanced", false)) and (bool(row.get("card", false)) or untyped or str(row.get("name", "")) == "flora"):
		return _world_flora(row)
	var tags = row.get("userData")
	if ty == "MeshBasicMaterial" and row.get("toneMapped") == false and tags is Dictionary and tags.get("shared", false) and row.get("map") == null:
		var c: Array = row.get("colorLinear", [1.0, 1.0, 1.0])       # lamp glass; rows a story beat dims keep the world's own
		var lamp := ShaderMaterial.new()
		lamp.shader = shader("glow")
		lamp.set_shader_parameter("glow", Vector3(c[0], c[1], c[2]))
		lamp.resource_name = "look wm%d glass" % int(row.get("id", -1))
		return lamp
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
	var lk: Dictionary = ud.get("look", {}) if ud.get("look") is Dictionary else {}
	var textured := row.get("map") != null and int(row["map"]) >= 0
	var see_through := bool(row.get("transparent", false))
	var nm := str(row.get("name", ""))
	var tag := str(ud.get("surface", "")) if ud.get("surface") != null else ""
	# siteRockMats in rock-family.js shares its bake tags with masonry
	# and unpainted props. Match the two distinct sculpt families, never
	# a numeric material ID (the flooded and dry bakes can renumber them).
	if nm == "+svc" and not textured and not see_through:
		if tag == "stone" and is_equal_approx(float(lk.get("rim", 0)), 0.22) and is_equal_approx(float(lk.get("wrap", 0)), 0.3):
			tag = "rock"
			m.set_shader_parameter("field_layer", 1)
			lk = lk.merged({"scale": 2.45, "detail": 0.69, "bump": 0.56}, true)
		elif preload("res://systems/world/moss.gd").grows_on(row):
			m.set_shader_parameter("field_layer", 2)
			m.set_meta(&"moss_cap", true)
	set_knobs(m, surface_of(tag, textured, see_through, nm), lk, nm)
	set_world_surface(m, tag, textured, see_through, nm, lk)
	m.set_shader_parameter("season_snow", 1.0)   # the story's winter lies on the baked world (systems/look/seasons.gd)
	_weather(m, surface_of(tag, textured, see_through, nm))
	if str(row.get("name", "")) == "flora-fields":
		_set_fields(m)
		if _ground:
			m.set_shader_parameter("ground_field", _ground)
			m.set_shader_parameter("ground_rect", _ground_rect)
		_weathered.append(weakref(m))      # (told of the ground later, if it is not there yet: the paths cross the fields)
	if str(row.get("season", "")) == "trunk":
		m.set_shader_parameter("season_bark", 1.0)
	m.resource_name = "look wm%d %s" % [int(row.get("id", -1)), str(row.get("name", ""))]
	return m


## The countryside's painted crop fields (web flora/fields.js) on the bake's merged parcel mesh ("flora-fields"). The
## bake keeps the mesh but not its per-vertex parcel data, so render/toon.gdshader finds the parcel under each fragment:
## render/tex/fields.json (the web's own plan, tools/look/gen-fields.mjs) becomes a parameter texture (two texels per
## parcel: centre x, z, axis cos, sin | half width, depth, kind, seed % 997 / 1000) and a 16 m grid holding up to four
## candidate parcels per cell (index + 1). Built once.
const FIELD_KINDS := {"lavender": 0, "wheat": 1, "barley": 2, "hay": 3, "poppy": 4}
const FIELD_CELL := 16.0
static var _fields := []


static func _set_fields(m: ShaderMaterial) -> void:
	if _fields.is_empty():
		_fields = [null]
		var v = JSON.parse_string(FileAccess.get_file_as_string("res://render/tex/fields.json")) if FileAccess.file_exists("res://render/tex/fields.json") else null
		var rows: Array = []
		for f in (v.get("fields", []) if v is Dictionary else []):
			if FIELD_KINDS.has(str(f.kind)):
				rows.append(f)
		if rows.is_empty() or rows.size() > 254:
			return
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		var par := Image.create(rows.size(), 2, false, Image.FORMAT_RGBAF)
		for i in rows.size():
			var f: Dictionary = rows[i]
			var r := Vector2(float(f.hw), float(f.hd)).length() + 2.0
			lo = lo.min(Vector2(float(f.x), float(f.z)) - Vector2(r, r))
			hi = hi.max(Vector2(float(f.x), float(f.z)) + Vector2(r, r))
			par.set_pixel(i, 0, Color(float(f.x), float(f.z), float(f.c), float(f.s)))
			par.set_pixel(i, 1, Color(float(f.hw), float(f.hd), float(FIELD_KINDS[str(f.kind)]), float(int(f.seed) % 997) / 1000.0))
		lo = (lo / FIELD_CELL).floor() * FIELD_CELL
		var n := Vector2i(((hi - lo) / FIELD_CELL).ceil())
		var grid := Image.create(n.x, n.y, false, Image.FORMAT_RGBA8)
		var fill := PackedByteArray()
		fill.resize(n.x * n.y * 4)
		for i in rows.size():
			var f: Dictionary = rows[i]
			var r := Vector2(float(f.hw), float(f.hd)).length() + 2.0
			var c := Vector2(float(f.x), float(f.z))
			var a := Vector2i(((c - Vector2(r, r) - lo) / FIELD_CELL).floor())
			var b := Vector2i(((c + Vector2(r, r) - lo) / FIELD_CELL).floor())
			for gy in range(maxi(a.y, 0), mini(b.y, n.y - 1) + 1):
				for gx in range(maxi(a.x, 0), mini(b.x, n.x - 1) + 1):
					var o := (gy * n.x + gx) * 4
					for k in 4:
						if fill[o + k] == 0:
							fill[o + k] = i + 1
							break
		grid.set_data(n.x, n.y, false, Image.FORMAT_RGBA8, fill)
		_fields = [ImageTexture.create_from_image(grid), ImageTexture.create_from_image(par), Vector4(lo.x, lo.y, n.x, FIELD_CELL)]
	if _fields.size() < 3:
		return
	m.set_shader_parameter("field_paint", true)
	m.set_shader_parameter("field_grid", _fields[0])
	m.set_shader_parameter("field_par", _fields[1])
	m.set_shader_parameter("field_rect", _fields[2])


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
	# the part's colour rule (web flora/material.js): its proto part in protos.json by the material id
	var part: Dictionary = _flora_part(int(row.get("id", -1)))
	m.set_shader_parameter("inst_kind", 2 if bool(part.get("site", false)) else 1)
	m.set_shader_parameter("tint_part", str(part.get("mode", "tint")) != "mul")
	m.set_shader_parameter("painted", bool(part.get("painted", false)))
	var base = part.get("base")
	if base is Color:
		m.set_shader_parameter("base_col", Vector4(base.r, base.g, base.b, 1.0))
	if part.get("vcol") is Texture2D:   # the part's own vertex colours (bark shading, ring bands) by vertex index
		m.set_shader_parameter("vcol_tex", part.vcol)
		m.set_shader_parameter("has_vcol", true)
	var atlas := bool(part.get("atlas", card))
	if textured:
		var tex := flora_atlas(int(row["map"])) if atlas else _world_texture(int(row["map"]))
		if tex:
			# linear data maps (the foliage atlas, the birch bark) are read raw, as three reads a NoColorSpace texture;
			# the bark (tex_mode 2) is a FLORA_TEX read too (web specimenTrees.js barkPart mat.tex), from a repeating map
			var data := str(_world_tex_row(int(row["map"])).get("colorSpace", "srgb")) != "srgb"
			m.set_shader_parameter(("albedo_lin" if atlas else "bark_lin") if data else "albedo_tex", tex)
			m.set_shader_parameter("tex_mode", (1 if atlas else 2) if data else 0)
	var cut := float(row.get("alphaTest", 0.0))
	if cut <= 0.0 and textured and bool(part.get("atlas", false)):
		cut = 0.42   # web makeFloraMaterial: the atlas' alpha test
	# only cards and atlas sprites cut out: the bark map and the site trees' plain trunks are solid (their rows carry the
	# atlas' alpha test all the same)
	m.set_shader_parameter("alpha_scissor", (cut if cut > 0.0 else 0.5) if card or (textured and atlas) else 0.0)
	# cards and atlas sprites are leaves (wrap, rim, translucency: LEAF_LOOKS by species); the rest, the birch's bark too,
	# get the bark light. Web refreshLook on its 'flora' material: translucency .55 on every part, bark rim .055, wrap .4
	# (rocks, walls, fences: FLORA_SURFACE); the blossom tree's limbs keep a quarter of the shadow tint (procgen.js)
	var leaf := card or (textured and atlas)
	m.set_shader_parameter("leaf", 1.0 if leaf else 0.0)
	var key := str(part.get("key", ""))
	if FLORA_COL2.has(key):
		var c2 := Color.html(FLORA_COL2[key]).srgb_to_linear()
		m.set_shader_parameter("col2", Vector3(c2.r, c2.g, c2.b))
	if leaf:
		# the painted broadleaf with the bake's clumps take the web's LEAF_LOOK: crownPlane darkens their cores now
		var needle := bool(part.get("painted", false)) and not (card and bool(part.get("clumps", false)))
		var lk: Array = PAINTED_LOOK if needle else LEAF_LOOKS.get(key, [0.28, 0.55, 0.75, 1.0])
		m.set_shader_parameter("look_a", Vector4(lk[0], 0.0, lk[1], lk[3]))
		m.set_shader_parameter("look_b", Vector4(lk[2], 24.0, 0.0, 0.0))
	else:
		var sf: Array = part.get("surface", ["", 0.055, 0.4])
		m.set_shader_parameter("look_a", Vector4(float(sf[1]), 0.0, float(sf[2]), 0.25 if key == "hawthorn" else 1.0))
		m.set_shader_parameter("look_b", Vector4(0.55, 24.0, 0.0, 0.0))
	if not leaf and part.has("surface"):
		set_surface(m, str(part.surface[0]))
	# trunks, limbs (the birch's bark map too), rocks, walls: closed, always lit on their own outward normal
	m.set_shader_parameter("solid", not leaf and (part.has("surface") or textured or bool(part.get("site", false))))
	# the bake's leaf clumps (CUSTOM0, web aLeaf): the clumps' hue drift, their lit tops and the painted crowns' planes
	var clumps := leaf and bool(part.get("clumps", false))
	m.set_shader_parameter("has_leaf", clumps)
	# the crown as one soft volume (web VERT_CROWN, core CORE_LEAF) on the leaf cards: the specimen trees, broad5, the
	# bushes, and the painted broadleaf crowns (web crownPlane, by clump: only with the bake's clumps; an older bake
	# leaves them their own shade). The site trees carry it in their row (web fCrown / fCrownR), the baked ones in
	# protos.json.
	if card and (clumps or not bool(part.get("painted", false))):
		var fu: Dictionary = (row.get("userData", {}) as Dictionary).get("fU", {}) if row.get("userData") is Dictionary else {}
		var cc = part.get("crown_c")
		var ci = part.get("crown_ir")
		if fu.get("fCrown") is Dictionary and fu.get("fCrownR") is Dictionary:
			var fc: Dictionary = fu.fCrown.get("value", {})
			var fr: Dictionary = fu.fCrownR.get("value", {})
			if float(fc.get("w", 0.0)) > 0.5:
				cc = Vector3(float(fc.x), float(fc.y), float(fc.z))
				ci = Vector3(float(fr.x), float(fr.y), float(fr.z))
		if cc is Vector3 and ci is Vector3:
			m.set_shader_parameter("crown_c", Vector4(cc.x, cc.y, cc.z, 1.0))
			m.set_shader_parameter("crown_ir", ci)
			var vc = part.get("crown_vc")
			if vc is Color:
				m.set_shader_parameter("crown_vc", Vector3(vc.r, vc.g, vc.b))
	# the story seasons (systems/look/seasons.gd): the part's kind from the world (World._season_of)
	var sk: int = SEASON_KINDS.get(str(row.get("season", "")), 0)
	if sk > 0:
		m.set_shader_parameter("season_kind", sk)
		if card:
			m.set_shader_parameter("season_hue", float(row.get("season_hue", 0.5)))
	m.resource_name = "look wm%d flora%s" % [int(row.get("id", -1)), " card" if card else ""]
	return m


## The baked flora's crowns painted with the canopy pigment (web procgen.js: broadTree with the broadleaf tile, the
## conifers' needle tiers). The specimen trees (birch, willow, maple, ginkgo: specimenTrees.js) and broad5 (bush tile)
## are not painted.
const PAINTED_CROWNS := ["broad1", "broad2", "broad3", "broad4", "beech", "oak", "ancient", "apple", "pine1", "pine2", "pine3"]
## Leaf look knobs (web userData.look): [rim, wrap, translucency, shadow tint]. The conifers' painted needle tiers take
## the needle look (procgen.js conifer). The painted broadleaf crowns take the web's LEAF_LOOK (.28, .55, .75) when the
## bake carries their clumps (crownPlane gives them the web's darker cores, round 15); with an older bake they keep the
## needle look (LEAF_LOOK read 15-20 levels too light on the bake's own shade). The specimen crowns (specimenTrees.js)
## and the rest by species, LEAF_LOOK otherwise.
const PAINTED_LOOK := [0.04, 0.57, 0.24, 1.0]
const LEAF_LOOKS := {"birch": [0.13, 0.55, 0.48, 1.0], "willow1": [0.13, 0.55, 0.48, 1.0], "willow2": [0.13, 0.55, 0.48, 1.0],
	"maple1": [0.13, 0.55, 0.48, 1.0], "maple2": [0.13, 0.55, 0.48, 1.0], "maple3": [0.13, 0.55, 0.48, 1.0],
	"ginkgo1": [0.13, 0.55, 0.48, 1.0], "ginkgo2": [0.13, 0.55, 0.48, 1.0], "hawthorn": [0.28, 0.6, 0.75, 0.2]}
## The atlas' second colour where its tint mask is off (web fCol2, sRGB hex; 0.3, 0.45, 0.2 linear otherwise): fern
## stems, the flowers' and reeds' stalks, the berries' dark side.
const FLORA_COL2 := {"fern1": "4f7a32", "fern2": "4f7a32", "flower1": "5f9a3a", "flower2": "5f9a3a", "flower4": "5f9a3a",
	"reed1": "6a4522", "reed2": "6a4522", "bushBerry": "8a1a22"}
static var _flora_rules := {}


## A baked flora part by its material id (protos.json; every flora part has its own wm id): mode "tint" | "mul",
## atlas (the painted foliage atlas, web FLORA_TEX: the bake's "data" texture, R shade, G tint mask, B glow, A cover), painted (broadleaf crown pigment), and for a "mul" part of a tinted
## species its own colours (base: the mean of its vertex colours, linear; vcol: all of them by vertex index). The bake keeps one instance colour, the species' tint
## c0, and Godot multiplies it into COLOR on every part; the web lights a "mul" part (a trunk, a stem) with the land
## multiplier c1 instead, so a trunk took the leaves' green and went near black. Empty for unknown ids.
static func _flora_part(wm: int) -> Dictionary:
	if wm < 0:
		return {}
	if _flora_rules.is_empty():
		_flora_rules[-1] = {}
		var v = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/protos.json")) if FileAccess.file_exists("res://assets/world/protos.json") else null
		for r in (v.get("protos", []) if v is Dictionary else []):
			var tinted := false
			for pt in r.get("parts", []):
				if pt.get("rule") is Dictionary and str(pt.rule.get("mode", "")) == "tint":
					tinted = true
			var key := str(r.get("key", ""))
			# the bake keeps no tint or land colour for the places' site trees (web decor.js procTree: instanced flora
			# with their own aCol0 / aCol1): leaf cards take the default leaf tint, the rest their own colour
			var site := str(r.get("source", "")).begins_with("siteTree:")
			if site:
				key = str(r.source).substr(9)
			for pt in r.get("parts", []):
				var rule: Dictionary = pt.get("rule") if pt.get("rule") is Dictionary else {}
				var mp = pt.get("map")
				if site:
					var leafy: bool = mp != null and str(_world_tex_row(int(mp)).get("kind", "")) == "data"
					rule = {"mode": "tint" if leafy else "mul", "crown": leafy}
				var d := {"site": site, "mode": str(rule.get("mode", "tint")), "crown": bool(rule.get("crown", false)),
					"atlas": mp != null and str(_world_tex_row(int(mp)).get("kind", "")) == "data", "proto": str(r.get("file", "")), "mesh": str(pt.get("mesh", "")),
					"painted": bool(rule.get("crown", false)) and PAINTED_CROWNS.has(key), "key": key,
					"own": tinted and str(rule.get("mode", "")) == "mul"}
				# the part's surface detail (FLORA_SURFACE): a plain "mul" part (no map) of a tree is its trunk and limbs
				if str(rule.get("mode", "")) == "mul" and mp == null:
					var tree: bool = site or (r.get("def") is Dictionary and str(r.def.get("kind", "")) == "tree")
					if tree:
						d["surface"] = ["bark", 0.055, 0.4]
					elif FLORA_SURFACE.has(key):
						d["surface"] = FLORA_SURFACE[key]
				# the crown volume (web batches.js crownC / crownR, model space) of a leaf card part; a tree's close
				# detail model shares its parts' materials and has none of its own
				var cw = r.get("crown")
				var prev: Dictionary = _flora_rules.get(int(pt.get("wm", -1)), {})
				if cw is Dictionary and bool(pt.get("card", false)):
					d["crown_c"] = Vector3(float(cw.cx), float(cw.cy), float(cw.cz))
					d["crown_ir"] = Vector3(1.0 / maxf(0.05, float(cw.rx)), 1.0 / maxf(0.05, float(cw.ry)), 1.0 / maxf(0.05, float(cw.rz)))
				elif prev.has("crown_c"):
					d["crown_c"] = prev.crown_c
					d["crown_ir"] = prev.crown_ir
				_flora_rules[int(pt.get("wm", -1))] = d
	var d: Dictionary = _flora_rules.get(wm, {})
	if not d.is_empty() and not d.has("clumps"):
		# a leaf part's mean colour (the crown's hue) and whether the bake kept its leaf clumps (CUSTOM0)
		d["clumps"] = false
		if str(d.get("mode", "")) == "tint" and (d.has("crown_c") or bool(d.get("atlas", false))):
			var cm: Array = _mesh_colours("res://assets/world/" + str(d.proto), str(d.mesh))
			d["clumps"] = cm[2]
			if d.has("crown_c"):
				d["crown_vc"] = cm[0]
	if bool(d.get("own", false)) and not d.has("base"):
		var mc: Array = _mesh_colours("res://assets/world/" + str(d.proto), str(d.mesh))
		d["base"] = mc[0]
		d["vcol"] = mc[1]
	return d


## The places' site trees (web decor.js procTree): each tree's leaf tint, which the bake drops (every instance colour
## 1), so the City of Magic's courtyards went lime green. Derived from the web's own placement: the courtyard trees
## (bellcrown.js courtyardTrees: tree i stands at a grid point of i; west of x -60 golden ginkgo, north of z -120 mauve
## maples, the inn's corner pale birches, the rest olive; its colour palette[i % 3]) and the four yard trees by the
## hometown house (journey-rooms.js). site-local x, z → sRGB hex.
const SITE_CITY := Vector2(-2160.0, -520.0)
const SITE_CITY_PAL := {"west": ["cba45b", "d1ad63", "b3a063"], "upper": ["995f69", "956f77", "ab8075"],
	"inn": ["a1b193", "a2ac81", "95ab83"], "rest": ["81975e", "8d9c67", "738b5d"]}
const SITE_YARD := Vector2(2055.0, -35.0)
const SITE_YARD_TINTS := [[-12.0, 5.0, "90a56e"], [13.0, -7.0, "98aa7c"], [-11.0, -11.0, "71875d"], [9.0, -14.0, "98aa7c"]]
static var _site_grid := {}


## A site tree's leaf tint (linear) at world x, z, or null where no web site tree stands.
static func site_tree_tint(x: float, z: float):
	var rx := x - SITE_CITY.x
	var rz := z - SITE_CITY.y
	if absf(rx) < 300.0 and absf(rz) < 300.0:
		if _site_grid.is_empty():
			for i in 2600:
				var g := Vector2i(-226 + ((i + 11) * 89) % 460, -242 + ((i + 8) * 59) % 306)
				if not _site_grid.has(g):
					_site_grid[g] = i
		var key := Vector2i(roundi(rx), roundi(rz))
		if not _site_grid.has(key) or absf(rx - key.x) > 0.05 or absf(rz - key.y) > 0.05:
			return null
		var i: int = _site_grid[key]
		var pal: Array = SITE_CITY_PAL.west if rx < -60.0 else SITE_CITY_PAL.upper if rz < -120.0 \
			else SITE_CITY_PAL.inn if rx > 28.0 and rz > -7.0 else SITE_CITY_PAL.rest
		return Color.html(pal[i % 3]).srgb_to_linear()
	for t: Array in SITE_YARD_TINTS:
		if Vector2(x - SITE_YARD.x - float(t[0]), z - SITE_YARD.y - float(t[1])).length() < 0.5:
			return Color.html(t[2]).srgb_to_linear()
	return null


## The site trees' tints into a baked instance block (World load: row-major 3x4 transform, colour, custom): custom =
## (tint, 1) where site_tree_tint knows the tree; render/flora + flora_card read it for site trees (inst_kind 2).
static func site_tree_tints(buf: PackedFloat32Array, stride: int) -> PackedFloat32Array:
	if stride < 20:
		return buf
	for i in buf.size() / stride:
		var o := i * stride
		var c = site_tree_tint(buf[o + 3], buf[o + 11])
		if c is Color:
			buf[o + 16] = c.r
			buf[o + 17] = c.g
			buf[o + 18] = c.b
			buf[o + 19] = 1.0
	return buf


## The vertex colours (linear) of the mesh node `mesh` in a baked GLB: [their mean (Color) or null, a 1-row float
## texture of them by vertex index (render/flora.gdshader reads it with VERTEX_ID: the web's bark shading, 0.78 at a
## trunk's root to 1.0, and its ring bands) or null, whether it carries the bake's leaf clumps (CUSTOM0)]. The mesh is
## the one the world draws (same resource, same order).
static func _mesh_colours(path: String, mesh: String) -> Array:
	if not ResourceLoader.exists(path):
		return [null, null, false]
	var n: Node = (load(path) as PackedScene).instantiate()
	var out := [null, null, false]
	var mi := n.find_child(mesh, true, false) as MeshInstance3D
	if mi and mi.mesh and mi.mesh.get_surface_count() > 0:
		var arrs := mi.mesh.surface_get_arrays(0)
		out[2] = arrs[Mesh.ARRAY_CUSTOM0] != null and not arrs[Mesh.ARRAY_CUSTOM0].is_empty()
		var cols = arrs[Mesh.ARRAY_COLOR]
		if cols is PackedColorArray and cols.size() > 0:
			var acc := Vector3.ZERO
			for c in cols:
				acc += Vector3(c.r, c.g, c.b)
			acc /= float(cols.size())
			out[0] = Color(acc.x, acc.y, acc.z)
			if cols.size() <= 16384:
				var img := Image.create_empty(cols.size(), 1, false, Image.FORMAT_RGBF)
				for i in cols.size():
					img.set_pixel(i, 0, cols[i])
				out[1] = ImageTexture.create_from_image(img)
	n.free()
	return out


static func _world_tex_row(id: int) -> Dictionary:
	_world_texture(id)
	return _world_tex_rows[id] if id >= 0 and id < _world_tex_rows.size() else {}


static func _double_sided_toon() -> Shader:
	if _toon_double == null:
		_toon_double = Shader.new()
		_toon_double.code = shader("toon").code.replace("render_mode diffuse_lambert,", "render_mode cull_disabled, diffuse_lambert,")
		_wall_maps(_toon_double)
	return _toon_double


## The painted foliage atlas (bake texture `id`, web FLORA_TEX) with the web's coverage mips (atlas.js coverageMips):
## render/tex/flora_atlas_mips.png holds every level stacked (tools/look/gen-flora-mips.mjs from the bake's level 0,
## which has no mips: far crowns cut out of a full-size alpha read went to speckle). The bake's own texture when the
## strip does not match it.
static func flora_atlas(id: int) -> Texture2D:
	if _atlas_mips.has(id):
		return _atlas_mips[id]
	var base := _world_texture(id)
	var tex: Texture2D = base
	var strip: Texture2D = load(FLORA_ATLAS_MIPS) if base and ResourceLoader.exists(FLORA_ATLAS_MIPS) else null
	var w := base.get_width() if base else 0
	if strip and w == base.get_height() and strip.get_width() == w and strip.get_height() == 2 * w - 1:
		var src := strip.get_image()
		src.convert(Image.FORMAT_RGBA8)
		var data := PackedByteArray()
		var row := 0
		var lw := w
		while lw >= 1:
			data.append_array(src.get_region(Rect2i(0, row, lw, lw)).get_data())
			row += lw
			lw >>= 1
		var img := Image.create_from_data(w, w, true, Image.FORMAT_RGBA8, data)
		tex = ImageTexture.create_from_image(img)
	_atlas_mips[id] = tex
	return tex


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


## The lawn's detail tiles (LAWN_TILES; tools/look/gen-ground.mjs) as one array: the web's renderer gives a material 13
## texture units, and the ground needs them all.
static var _lawn: Texture2DArray


static func lawn_tiles() -> Texture2DArray:
	if _lawn == null:
		var layers: Array[Image] = []
		for path: String in LAWN_TILES:
			if ResourceLoader.exists(path):
				layers.append((load(path) as Texture2D).get_image())
		if layers.size() == LAWN_TILES.size():
			_lawn = Texture2DArray.new()
			_lawn.create_from_images(layers)
	return _lawn


## The terrain look for the baked island: render/terrain.gdshader over the bake's data texture (terrain/
## data_rgba16f.bin: height, footpath m, river m, wall shade) covering rect (x0, z0, w, d).
## A world toon material weathers by its surface kind (WEATHER; data/quality.json "weathering", off on phones: the
## brush of the painted walls, half a dozen reads per wall pixel);
## the painted kind also finds its window glass (render/toon.gdshader glass_k).
static func _weather(m: ShaderMaterial, kind: String) -> void:
	var wk := float(WEATHER.get(kind, 0.0))
	if wk <= 0.0 or (G != null and not bool(G.quality.get("weathering", true))):
		return
	m.set_shader_parameter("weather_k", wk)
	if kind == "paint":
		m.set_shader_parameter("glass_k", 1.0)
	if _ground:
		m.set_shader_parameter("ground_field", _ground)
		m.set_shader_parameter("ground_rect", _ground_rect)
	_weathered.append(weakref(m))


static func terrain_material(field: Texture2D, rect: Vector4) -> ShaderMaterial:
	if field:
		_ground = field
		_ground_rect = rect
		for w in _weathered:
			var wm = w.get_ref()
			if wm is ShaderMaterial:
				wm.set_shader_parameter("ground_field", field)
				wm.set_shader_parameter("ground_rect", rect)
		_weathered = _weathered.filter(func(w): return w.get_ref() != null)
	var m := ShaderMaterial.new()
	m.shader = ground_shader()
	m.set_shader_parameter("look_noise", noise())
	if field:
		m.set_shader_parameter("field", field)
		m.set_shader_parameter("has_field", true)
		m.set_shader_parameter("field_rect", rect)
	m.set_shader_parameter("ground_noise", noise())
	m.set_shader_parameter("rock_tiles", load("res://render/tex/rock_tiles.png"))   # tools/look/gen-facets.mjs
	Lands.publish()
	_set_wood(m)
	var tiles := lawn_tiles()
	m.set_shader_parameter("lawn_tiles", tiles)
	m.set_shader_parameter("has_lawn_tex", tiles != null)
	return m


## The forest floor under the crowns (world/woods.gd; the bake's terrain/woodland_r8.bin without a plan): the terrain
## lays humus there, the grass grows thin and dark. Loaded once; null without the bake.
static var _wood: Texture2D
static var _wood_tried := false


static func woodland() -> Texture2D:
	if not _wood_tried:
		_wood_tried = true
		var plan: Image = null if G.params.has("no-map") else preload("res://systems/world/woods.gd").floor_image()
		if plan:
			_wood = ImageTexture.create_from_image(plan)
			return _wood
		var w = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/world.json")) if FileAccess.file_exists("res://assets/world/world.json") else null
		var wd: Dictionary = w.get("terrain", {}).get("woodland", {}) if w is Dictionary else {}
		var path := "res://assets/world/" + str(wd.get("file", ""))
		if not wd.is_empty() and FileAccess.file_exists(path):
			var n := int(wd.n)
			_wood = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_R8, FileAccess.get_file_as_bytes(path)))
	return _wood


static func _set_wood(m: ShaderMaterial) -> void:
	var t := woodland()
	m.set_shader_parameter("wood_tex", t)
	m.set_shader_parameter("has_wood", t != null)


## The ground's shader, close by or far off (systems/world/ground_skin.gd). Indirect light goes by the depth pass's normals:
## a tier that has it gets the painted planes there too, for a second run of the shader's body.
static func ground_shader(far := false) -> Shader:
	return shader(("terrain_far" if far else "terrain") + ("_gi" if _painted_depth() else ""))


## And past the end of the sun's shadow maps; null where indirect light needs the engine's own loops over the lights.
static func ground_beyond() -> Shader:
	return null if _painted_depth() else shader("terrain_out")


static func _painted_depth() -> bool:
	return G != null and (bool(G.quality.get("sdfgi", false)) or bool(G.quality.get("ssil", false)))


## The ground paint where the grass stays off (web terrain/shader.js trSettle, trFarm): the settlement and farm rows
## of zones (the grass_clear list; boxes and discs are ignored) go to the terrain material m once at load, with the
## bake's terrain noise (else the look's). All eight settlements fit; the terrain needs no near pick.
static func terrain_ground(m: ShaderMaterial, zones: Array, ground_noise: Texture2D = null) -> void:
	if m == null:
		return
	var pk := _clear_pack(zones.filter(func(z: Dictionary) -> bool: return z.get("kind") in ["settle", "farm"]))
	m.set_shader_parameter("settle", pk.settle)
	m.set_shader_parameter("settle_n", (pk.settle as PackedVector4Array).size())
	m.set_shader_parameter("farm", pk.farm)
	m.set_shader_parameter("paddy_reach", paddy_reach(G.quality) if PADDY_CROPS else 0.0)
	m.set_shader_parameter("facet_ao", 0.38 if bool(G.quality.get("ssao", false)) and not _painted_depth() else 0.0)
	m.set_shader_parameter("ground_noise", ground_noise if ground_noise else noise())
