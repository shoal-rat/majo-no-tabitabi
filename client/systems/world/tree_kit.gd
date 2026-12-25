extends RefCounted
## The trees and shrubs of the streamed world: meshes from data/flora/trees.bin (tools/look/gen-trees.mjs), leaves from
## render/tex/canopy_atlas.png (tools/look/gen-canopy.mjs), bark from render/tex/bark.png (tools/look/gen-bark.mjs),
## light in render/crown.gdshader and render/wood.gdshader. The bake keeps the say on where a tree stands, how big it is
## and which tint it has; this kit gives it a body and systems/world/grove.gd draws it. See docs/systems/grove.md.

const HEAD := "res://data/flora/trees.json"
const BIN := "res://data/flora/trees.bin"
const ATLAS := "res://render/tex/canopy_atlas.png"
const BARK := "res://render/tex/bark.png"
const CUT := "res://data/flora/card_cut.json"     # tools/look/gen-card-cut.py
const FIGURE := {"mid": "eye", "far": "eye", "speck": "eye", "shade": "leaves", "shade_far": "solid"}   # the tiers whose cards are cut
const BLOSSOM := ["hawthorn", "cherry", "heather"]
## where the common crown starts to thin and where only its far cards are left (m), by quality
const THIN := {"low": Vector2(30, 85), "med": Vector2(45, 125), "high": Vector2(62, 180), "ultra": Vector2(85, 240)}
const FRUIT := {"apple": "c8321f", "bushBerry": "b3202c", "gorse": "f2c11d"}
## bark layer, and how readily moss takes to it
const SKIN := {"birch": [1, 0.15], "pine1": [2, 0.7], "pine2": [2, 0.7], "pine3": [2, 0.12], "stonepine": [2, 0.2],
	"cedar": [4, 1.15], "beech": [3, 1.0], "cherry": [3, 0.5], "maple1": [3, 0.8], "maple2": [3, 0.8], "maple3": [3, 0.8], "poplar": [3, 0.5]}
## A species' own leaf colour (linear). The bake drew a tint at random for every tree, which reads as confetti from afar;
## leaf() keeps a fifth of that and lets the land move the rest.
const LEAF := {"broad1": Vector3(0.165, 0.385, 0.060), "broad2": Vector3(0.125, 0.345, 0.068), "broad3": Vector3(0.195, 0.400, 0.058),
	"broad4": Vector3(0.148, 0.355, 0.058), "broad5": Vector3(0.225, 0.430, 0.066), "beech": Vector3(0.180, 0.410, 0.064),
	"oak": Vector3(0.135, 0.310, 0.050), "apple": Vector3(0.180, 0.385, 0.070), "birch": Vector3(0.265, 0.455, 0.085),
	"willow1": Vector3(0.260, 0.440, 0.110), "willow2": Vector3(0.260, 0.440, 0.110), "poplar": Vector3(0.235, 0.420, 0.100),
	"cedar": Vector3(0.070, 0.190, 0.078), "pine1": Vector3(0.078, 0.205, 0.092), "pine2": Vector3(0.066, 0.182, 0.104), "pine3": Vector3(0.118, 0.262, 0.088), "stonepine": Vector3(0.105, 0.265, 0.090),
	"ginkgo1": Vector3(0.700, 0.490, 0.014), "ginkgo2": Vector3(0.700, 0.490, 0.014),
	"bush1": Vector3(0.118, 0.300, 0.056), "bush3": Vector3(0.145, 0.335, 0.060), "bushBerry": Vector3(0.112, 0.285, 0.062), "hedge": Vector3(0.108, 0.285, 0.050), "gorse": Vector3(0.150, 0.270, 0.050), "cherry": Vector3(0.860, 0.470, 0.560), "hawthorn": Vector3(1.180, 1.090, 0.940)}
const SITE_TINT := Vector3(0.159, 0.521, 0.078)   # a place's own tree without a tint of its own

static var _species := {}
static var _meshes := {}
static var _cut := {}
static var _made := {}         # species -> {tier: arrays}, made ready by prepare()
static var _lock := Mutex.new()
static var _atlas: ImageTexture
static var _bark: Texture2DArray
static var _file: FileAccess
static var _wide := RenderingServer.get_current_rendering_method() == "gl_compatibility"
static var _drift: FastNoiseLite


static func _rows() -> Dictionary:
	if _species.is_empty():
		var v = JSON.parse_string(FileAccess.get_file_as_string(HEAD)) if FileAccess.file_exists(HEAD) else null
		_species = v.get("species", {}) if v is Dictionary else {}
		_species[""] = {}
	return _species


## The kit's species of a prototype id ("flora_oak", "im_siteTree_birch_8"), "" when the kit has none.
static func species_of(id: String) -> String:
	if id.ends_with("_detail"):
		return ""
	var s := id.get_slice("_", 2) if id.begins_with("im_siteTree_") else id.trim_prefix("flora_")
	return s if s != "" and _rows().has(s) else ""


static func has(species: String) -> bool:
	return species != "" and _rows().has(species)


static func row(species: String) -> Dictionary:
	return _rows().get(species, {})


## How many times the size of the common trees a species is made: a giant keeps its crown, and is seen, that much further.
static func stature(species: String) -> float:
	return clampf(float(row(species).get("height", 10.0)) / 20.0, 1.0, 3.0)


## The bole's radius (m) so many metres over its foot, above the roots; tall = how high this very tree stands.
static func girth(species: String, up: float, tall: float) -> float:
	var o := row(species)
	var k := tall / maxf(float(o.get("height", tall)), 0.01)
	var r := float(o.get("trunkR", 0.3))
	var t: Array = o.get("taper", [10.0, 0.34])
	return k * r * lerpf(1.0, float(t[1]), pow(clampf(up / k / float(t[0]), 0.0, 1.0), 0.85)) * (1.04 + 0.04 * exp(-up / k / r / 6.0))


static func has_tier(species: String, tier: String) -> bool:
	return (row(species).get("mesh", {}) as Dictionary).has(_body(tier))


## The body of the file that a tier wears: a shade is the far one, its cards cut (_cut_cards).
static func _body(tier: String) -> String:
	return "far" if tier.begins_with("shade") else tier.trim_suffix("_out")


static func _format() -> int:
	return ((Mesh.ARRAY_CUSTOM_RGBA_FLOAT if _wide else Mesh.ARRAY_CUSTOM_RGBA8_UNORM) << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)


## The four bytes of CUSTOM0 as four floats: of bytes the Compatibility renderer hands the shader only the first, and a crown
## without its cards' ranks and numbers neither thins with distance nor blossoms.
static func _widen(bytes: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(bytes.size())
	for i in bytes.size():
		out[i] = bytes[i] / 255.0
	return out


static func _arrays(species: String, tier: String, cut := true) -> Array:
	var at = (row(species).get("mesh", {}) as Dictionary).get(_body(tier))
	if not at is Array:
		return []
	if _file == null:
		_file = FileAccess.open(BIN, FileAccess.READ)
		if _file == null:
			return []
	_file.seek(int(at[0]))
	var nv := int(at[1])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _file.get_buffer(nv * 12).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = _file.get_buffer(nv * 12).to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = _file.get_buffer(nv * 8).to_vector2_array()
	a[Mesh.ARRAY_TEX_UV2] = _file.get_buffer(nv * 8).to_vector2_array()
	a[Mesh.ARRAY_CUSTOM0] = _file.get_buffer(nv * 4)
	a[Mesh.ARRAY_CUSTOM1] = _file.get_buffer(nv * 16).to_float32_array()
	a[Mesh.ARRAY_INDEX] = _file.get_buffer(int(at[2]) * 4).to_int32_array()
	if cut and FIGURE.has(tier):
		_cut_cards(a, FIGURE[tier])
	if tier != "wood" and tier != "trunk":
		_outside_in(a, species)
	if _wide:
		a[Mesh.ARRAY_CUSTOM0] = _widen(a[Mesh.ARRAY_CUSTOM0])
	return a


## The bodies of a species made ready, on any thread (grove.pack): to cut their cards takes 5 to 12 ms, which the frame that
## shows the first such tree need not wait for.
static func prepare(species: String) -> void:
	_lock.lock()
	if not _made.has(species):
		_made[species] = {}
		for tier: String in (row(species).get("mesh", {}) as Dictionary).keys() + ["shade", "shade_far"]:
			if not _meshes.has(species + "/" + tier):
				_made[species][tier] = _arrays(species, tier)
	_lock.unlock()


## One tier's mesh, built once from the raw arrays. The cards' real extent is the shader's: owners set their own boxes.
static func mesh(species: String, tier: String) -> ArrayMesh:
	tier = tier.trim_suffix("_out")
	var key := species + "/" + tier
	if not _meshes.has(key):
		_lock.lock()
		var ready: Dictionary = _made.get(species, {})
		var a: Array = ready.get(tier, [])
		if a.is_empty():
			a = _arrays(species, tier)
		ready.erase(tier)
		_lock.unlock()
		var m: ArrayMesh = null
		if not a.is_empty():
			m = ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, _format())
			m.custom_aabb = m.get_aabb().grow(1.4 if float(row(species).get("height", 5.0)) > 2.0 else 0.35)
		_meshes[key] = m
	return _meshes[key]


## A ball round all of a body, its cards grown to the full: middle and radius (render/botanical_lod.gdshaderinc).
static func ball(m: ArrayMesh) -> Vector4:
	var c := m.custom_aabb.get_center()
	return Vector4(c.x, c.y, c.z, m.custom_aabb.size.length() * 0.575 + 0.6)


## The triangles of a crown from the outside in, the upper ones a little earlier: the outer cards hide the inner ones from
## the sun and from the eye alike, and what is hidden already is never painted.
static func _outside_in(a: Array, species: String) -> void:
	var r := row(species)
	var mid := Vector3(r.C[0], r.C[1], r.C[2])
	var ir := Vector3(1.0 / maxf(r.R[0], 0.05), 1.0 / maxf(r.R[1], 0.05), 1.0 / maxf(r.R[2], 0.05))
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var keys := PackedInt64Array()                  # how far in above the triangle's number
	keys.resize(idx.size() / 3)
	for i in keys.size():
		var p := ((at[idx[i * 3]] + at[idx[i * 3 + 1]] + at[idx[i * 3 + 2]]) / 3.0 - mid) * ir
		keys[i] = int(clampf(4.0 - p.length() - 0.5 * p.y, 0.0, 8.0) * 4096.0) << 32 | i
	keys.sort()
	var out := PackedInt32Array()
	out.resize(idx.size())
	for i in keys.size():
		var from := (keys[i] & 0xffffffff) * 3
		out[i * 3] = idx[from]
		out[i * 3 + 1] = idx[from + 1]
		out[i * 3 + 2] = idx[from + 2]
	a[Mesh.ARRAY_INDEX] = out


## The cards with a few corners round the painted clump instead of a whole square tile (data/flora/card_cut.json): `eye` and
## `leaves` hold all of it, `solid` is as large as the leaves are and needs no picture. A card is four corners in a row over
## one tile. A bough's corners go in pairs, along the bough: over a whole tile, or half of one up to its bend and half beyond.
## Within a card everything runs evenly.
static func _cut_cards(a: Array, figure: String) -> void:
	if _cut.is_empty():
		_cut = JSON.parse_string(FileAccess.get_file_as_string(CUT))
	var cuts: Array = _cut[figure]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var from := PackedInt32Array()                  # each new corner: the card's first old one, which one its second edge
	var edge := PackedInt32Array()                  # leads to, and how far along the two edges it stands
	var along := PackedVector2Array()
	var kept := {}                                  # an old corner outside the cards, or one at a bend -> its new number
	var out := PackedInt32Array()
	var i := 0
	while i < idx.size():
		var c := idx[i]
		if uv[c].x > -0.5 and i + 3 < idx.size() and idx[i + 3] == c:
			var pairs := idx[i + 1] != c + 1
			var third := 2 if pairs else 3
			var e1 := uv[c + 1] - uv[c]
			var e2 := uv[c + third] - uv[c]
			var tile := Vector2i(((uv[c] + uv[c + 5 - third]) * 2.0).floor())
			var cut: Array = cuts[tile.y * 4 + tile.x]
			var half := e2.length_squared() < 0.04
			if half:
				cut = []
				var wide: Array = _cut.bend[tile.y * 4 + tile.x]
				for y: float in [uv[c].y * 4.0 - tile.y, uv[c + third].y * 4.0 - tile.y]:
					var row := roundi(y * 2.0) * 2
					cut.append_array([wide[row], y, wide[row + 1], y] if cut.is_empty() else [wide[row + 1], y, wide[row], y])
			var ring := PackedVector2Array()        # the corners in turn, by how far they stand along the two edges
			for j in range(0, cut.size(), 2):
				var d := (Vector2(tile) + Vector2(cut[j], cut[j + 1])) * 0.25 - uv[c]
				ring.append(Vector2(d.dot(e1) / e1.length_squared(), d.dot(e2) / e2.length_squared()))
			var first := PackedInt32Array()
			for t in ring:
				var at := Vector2(c + (third if t.y > 0.5 else 0), snappedf(t.x, 1e-3))   # (the halves of a bough share the corners at its bend)
				if not half or not kept.has(at):
					if half:
						kept[at] = from.size()
					first.append(from.size())
					from.append(c)
					edge.append(third)
					along.append(t)
				else:
					first.append(kept[at])
			if Geometry2D.is_polygon_clockwise(ring) == Geometry2D.is_polygon_clockwise(PackedVector2Array([Vector2.ZERO, Vector2.DOWN, Vector2.ONE] if pairs else [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE])):
				for j in range(2, first.size()):
					out.append_array([first[0], first[j - 1], first[j]])
			else:                                   # a card that shows its tile the other way round still turns its face to the eye
				for j in range(2, first.size()):
					out.append_array([first[0], first[j], first[j - 1]])
			i += 6
		else:
			for j in 3:
				if not kept.has(idx[i + j]):
					kept[idx[i + j]] = from.size()
					from.append(idx[i + j])
					edge.append(0)
					along.append(Vector2.ZERO)
				out.append(kept[idx[i + j]])
			i += 3
	for slot: Array in [[Mesh.ARRAY_VERTEX, 1], [Mesh.ARRAY_NORMAL, 1], [Mesh.ARRAY_TEX_UV, 1], [Mesh.ARRAY_TEX_UV2, 1], [Mesh.ARRAY_CUSTOM0, 4], [Mesh.ARRAY_CUSTOM1, 4]]:
		var old = a[slot[0]]
		var n: int = slot[1]
		var new = old.duplicate()
		new.resize(from.size() * n)
		for k in from.size():
			var c := from[k] * n
			var e := edge[k] * n
			var t := along[k]
			for j in n:
				new[k * n + j] = old[c + j] if e == 0 else old[c + j] + (old[c + n + j] - old[c + j]) * t.x + (old[c + e + j] - old[c + j]) * t.y
		a[slot[0]] = new
	a[Mesh.ARRAY_INDEX] = out


## Take the meshes and the pictures from disk again, in place (tools/look/studio.gd).
static func reload() -> void:
	_species = {}
	_cut = {}
	_made = {}
	_file = null
	for key: String in _meshes:
		var m: ArrayMesh = _meshes[key]
		var a := _arrays(key.get_slice("/", 0), key.get_slice("/", 1))
		if m and not a.is_empty():
			m.clear_surfaces()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, _format())
	if _atlas:
		_atlas.set_image(_levels(Image.load_from_file(ProjectSettings.globalize_path(ATLAS))))
	if _bark:
		_bark.create_from_images(_layers(Image.load_from_file(ProjectSettings.globalize_path(BARK))))


## The leaf atlas with its coverage-keeping mips (the strip holds every level, one under the other).
static func atlas() -> Texture2D:
	if _atlas == null and ResourceLoader.exists(ATLAS):
		_atlas = ImageTexture.create_from_image(_levels((load(ATLAS) as Texture2D).get_image()))
	return _atlas


static func _levels(strip: Image) -> Image:
	strip.convert(Image.FORMAT_RGBA8)
	var w := strip.get_width()
	var data := PackedByteArray()
	var y := 0
	var n := w
	while n >= 1:
		data.append_array(strip.get_region(Rect2i(0, y, n, n)).get_data())
		y += n
		n >>= 1
	return Image.create_from_data(w, w, true, Image.FORMAT_RGBA8, data)


## The leaf tint of a tree at (x, z): its species' green, warmer and cooler from hill to hill (0.4 km), lighter and darker
## from grove to grove (90 m). Maples and ginkgos turn grove by grove.
static func leaf(species: String, x: float, z: float, baked: Vector3) -> Vector3:
	if _drift == null:
		_drift = FastNoiseLite.new()
		_drift.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_drift.fractal_type = FastNoiseLite.FRACTAL_NONE
		_drift.frequency = 1.0
	var near := _drift.get_noise_2d(x / 90.0 + 71.0, z / 90.0 - 13.0)
	if species.begins_with("maple"):
		var t := clampf(0.5 + near * 0.62 + (_drift.get_noise_2d(x / 17.0, z / 17.0)) * 0.12, 0.0, 1.0)
		var c := Vector3(0.40, 0.33, 0.055).lerp(Vector3(0.60, 0.235, 0.045), smoothstep(0.0, 0.4, t)).lerp(Vector3(0.52, 0.095, 0.050), smoothstep(0.4, 0.75, t))
		return c.lerp(Vector3(0.36, 0.055, 0.085), smoothstep(0.75, 1.0, t)).lerp(baked, 0.15)
	var own = LEAF.get(species)
	if own == null:
		return baked
	var warm := _drift.get_noise_2d(x / 420.0, z / 420.0)
	var c2: Vector3 = own * Vector3(1.0 + 0.22 * warm, 1.0 + 0.05 * warm, 1.0 - 0.24 * warm) * (1.0 + 0.17 * near)
	return c2.lerp(baked, 0.20)


static func bark() -> Texture2DArray:
	if _bark == null and ResourceLoader.exists(BARK):
		_bark = Texture2DArray.new()
		_bark.create_from_images(_layers((load(BARK) as Texture2D).get_image()))
	return _bark


static func _layers(strip: Image) -> Array[Image]:
	strip.convert(Image.FORMAT_RGBA8)
	var w := strip.get_width()
	var out: Array[Image] = []
	for i in strip.get_height() / w:
		var img := strip.get_region(Rect2i(0, i * w, w, w))
		img.generate_mipmaps()
		out.append(img)
	return out


static func _lin(hex: String) -> Vector3:
	var c := Color.html(hex).srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


## A crown material: tier 0 mid, 1 near, 2 far, 3 speck. Season kind and hue as in World._season_of. out: it stands past the
## end of the sun's shadow maps.
static func crown(species: String, tier: int, look: Script, season: int, hue: float, quality := "high", out := false) -> ShaderMaterial:
	var r := row(species)
	var m := ShaderMaterial.new()
	m.shader = load("res://render/crown_out.gdshader" if out else "res://render/crown.gdshader")
	var c: Array = r.C
	var e: Array = r.R
	m.set_shader_parameter("atlas", atlas())
	m.set_shader_parameter("look_noise", look.noise())
	m.set_shader_parameter("crown_c", Vector3(c[0], c[1], c[2]))
	m.set_shader_parameter("crown_ir", Vector3(1.0 / maxf(e[0], 0.05), 1.0 / maxf(e[1], 0.05), 1.0 / maxf(e[2], 0.05)))
	m.set_shader_parameter("tier", tier)
	if quality == "low":   # no MSAA there
		m.set_shader_parameter("cut", Vector2(0.42, 0.0))
	m.set_shader_parameter("thin", THIN.get(quality, THIN.high))
	if quality == "ultra":   # there bounced light would lay the sky's blue on the shade a second time
		m.set_shader_parameter("bounce", 0.12)
	m.set_shader_parameter("bark_col", _lin(str(r.get("bark", "#7a5f4b"))))
	m.set_shader_parameter("blossom", 1.0 if BLOSSOM.has(species) else 0.0)
	if BLOSSOM.has(species):
		m.set_shader_parameter("twig_col", Vector3(0.17, 0.26, 0.09))
		m.set_shader_parameter("leafy", 0.30 if species == "hawthorn" else 0.0)
	if FRUIT.has(species):
		m.set_shader_parameter("fruit_col", _lin(FRUIT[species]))
	m.set_shader_parameter("season_kind", season)
	m.set_shader_parameter("season_hue", hue)
	m.resource_name = "crown %s %d" % [species, tier]
	return m


## The crown in the sun's shadow maps: near by it shows its leaves, farther off (far) only their figures.
static func shade(species: String, far: bool, season: int, look: Script) -> ShaderMaterial:
	var r := row(species)
	var m := ShaderMaterial.new()
	m.shader = load("res://render/crown_shade_far.gdshader" if far else "res://render/crown_shade.gdshader")
	m.set_shader_parameter("look_noise", look.noise())
	m.set_shader_parameter("crown_top", float(r.C[1]) + maxf(float(r.R[1]), 0.05))
	m.set_shader_parameter("season_kind", season)
	if not far:
		m.set_shader_parameter("atlas", atlas())
	m.resource_name = "shade %s%s" % [species, " far" if far else ""]
	return m


## The bole and limbs: close = the detailed body.
static func wood(species: String, look: Script, close: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://render/wood.gdshader")
	var skin: Array = SKIN.get(species, [0, 1.0])
	m.set_shader_parameter("bark", bark())
	m.set_shader_parameter("look_noise", look.noise())
	m.set_shader_parameter("layer", float(skin[0]))
	m.set_shader_parameter("moss", float(skin[1]))
	m.set_shader_parameter("climbs", 2.3 * stature(species) ** 1.5)
	m.set_shader_parameter("size", stature(species))
	m.set_shader_parameter("evergreen", bool(row(species).get("evergreen", false)))
	m.set_shader_parameter("bark_col", _lin(str(row(species).get("bark", "#7a5f4b"))))
	m.set_shader_parameter("close", close)
	if row(species).get("conifer", false) and not close:
		m.set_shader_parameter("crown_in", Vector2((float(row(species).C[1]) - float(row(species).R[1])) * 0.5, 0.45))
	m.resource_name = "wood " + species
	return m
