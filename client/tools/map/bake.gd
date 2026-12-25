extends SceneTree
## The painted map bake (docs/systems/ui.md "Map"): run `tools/map/bake.sh` after every world bake (assets/world/).
## It reads the baked world and paints the island seen from straight above, into assets/map/ (gitignored):
##   1. splats: every tree a soft dome (its crown radius, its leaf tint) summed into a float buffer; the ground cover
##      (wheat, lavender, heather, gorse, hedges, reeds, flower fields) into a second one
##   2. buildings: the static chunks and the parts, rendered straight down per tile (orthographic, lit from the
##      north-west, a clear background)
##   3. paint: tools/map/paint.gdshader turns the heights, water depth, path distance, canopy, ground cover and the
##      building render into the painted tile
## Levels: 2048 px (one image), 4096 and 8192 px (1024² tiles) over the baked 5120 m square, each painted at its own
## pixel size (roads and shores keep a few pixels at every level). Files: map.json (levels, the land cells of the
## explored-map grid, the world it was baked from) + L<level>_<i>_<j>.res (Image, BC1 sRGB with mipmaps).
##   tools/map/bake.sh [--levels=2048,4096,8192] [--no-static] [--preview=<file.jpg>]
##   tools/map/bake.sh --crop=<x>,<z>,<size m>,<px> --out=<file.png> [--no-static]    one area, for looking at it
## Round 20's landforms (docs/systems/map-design.md) are painted as the game shows them: the height patch of
## data/map/ on the heights and the data texture, the flora it drops or moves, the landforms' rock (towers, stacks,
## arch, bridge, floating isles), their trees, falls, brooks and high pools (not the mist). --no-map leaves them out.

const MapPatch = preload("res://systems/world/map_patch.gd")
const Landforms = preload("res://systems/world/landforms.gd")
const Woods = preload("res://systems/world/woods.gd")
const TreeKit = preload("res://systems/world/tree_kit.gd")
const HALF := 2560.0
const W := "res://assets/world/"
const OUT := "res://assets/map/"
const RENDER := 2048        # painted tile (px)
const SAVE := 1024          # saved tile (px), levels above RENDER
const MARGIN := 40          # building render beyond the tile (px): outlines and shadows at the seams
const CANOPY := 4096        # tree splat buffer (px over the whole square)
const COVER := 2048         # ground cover buffer
const FOG_CELL := 64.0      # explored-map grid (m), see ui/screens/menu/map_fog.gd
## the explored map's regions, as ui/screens/menu/map_fog.gd REGIONS (the runtime ignores the regions of a bake whose
## list differs)
const REGIONS := ["hometown", "eastmoor", "wilds", "deepwood", "highpass", "bellcrown"]
## ground cover: proto → [weight, radius (m), colour override (linear) or null]
const COVER_KIND := {
	"flora_wheat": [1.0, 2.6, null], "flora_lavender": [1.0, 2.4, null], "flora_heather": [0.8, 2.4, null],
	"flora_gorse": [0.7, 2.2, null], "flora_hedge": [1.2, 1.7, null], "flora_reed1": [0.5, 1.8, null],
	"flora_reed2": [0.5, 1.8, null], "flora_flower1": [0.2, 2.2, null], "flora_flower2": [0.2, 2.2, null],
	"flora_flower4": [0.2, 2.2, null], "im_flowerSea_heads_17": [0.55, 2.0, Color(0.82, 0.32, 0.42)],
}
## the places' site trees (instanced, no tint in the bake): leaf colour by species (linear)
const SITE_TINT := {"broad2": Color(0.22, 0.40, 0.10), "ginkgo1": Color(0.65, 0.37, 0.07), "maple1": Color(0.41, 0.09, 0.14),
	"birch": Color(0.23, 0.40, 0.12)}

var args := {}
var _protos := {}
var _mat_rows: Array = []
var _tex_rows: Array = []
var _mats := {}
var data_tex: ImageTexture
var wood_tex: ImageTexture
var noise_tex: ImageTexture
var canopy_vp: SubViewport
var cover_vp: SubViewport
var static_vp: SubViewport
var cam: Camera3D
var near_vps: Array = []      # land mask, blur x, blur y: nearness to the shore
var paint_vp: SubViewport
var paint_mat: ShaderMaterial
var has_static := false
var stats := {}
var _hgrid := PackedFloat32Array()   # the height grid (with the patch)
var _hraw := PackedFloat32Array()    # as baked
var _hn := 0
var _mp = null                       # systems/world/map_patch.gd (null: --no-map, or no patch)
var _lf = null                       # systems/world/landforms.gd, built off-line on _ground
var _ground: Ground
var woods := Woods.new()             # where the trees stand (null plan with --no-map)


## The ground the patch and the landforms stand on (systems/world/world.gd height_at / ground_normal, the lake unflooded).
class Ground:
	var h: PackedFloat32Array
	var n := 0
	var _mp = null   # world/woods.gd asks the world for districts and brooks; the picture does without

	func height_at(x: float, z: float) -> float:
		var u := clampf((x + 2560.0) / 2.0, 0.0, n - 1.001)
		var v := clampf((z + 2560.0) / 2.0, 0.0, n - 1.001)
		var i := int(u)
		var j := int(v)
		var fu := u - i
		var fv := v - j
		var k := j * n + i
		return lerpf(lerpf(h[k], h[k + 1], fu), lerpf(h[k + n], h[k + n + 1], fu), fv)

	func ground_normal(x: float, z: float) -> Vector3:
		return Vector3(height_at(x - 1.0, z) - height_at(x + 1.0, z), 2.0, height_at(x, z - 1.0) - height_at(x, z + 1.0)).normalized()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	# a bake that stops drawing frames must not hang: quit after --timeout seconds (default 900)
	create_timer(float(args.get("timeout", "900")), true, false, true).timeout.connect(func():
		push_error("[map-bake] timed out")
		quit(2))
	_run.call_deferred()


func _ms(t0: int) -> int:
	return Time.get_ticks_msec() - t0


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(W + "world.json"))
	if not (meta is Dictionary) or not meta.has("terrain"):
		push_error("[map-bake] no baked world at %s (run the world bake first)" % W)
		quit(1)
		return
	for row in JSON.parse_string(FileAccess.get_file_as_string(W + "protos.json")).get("protos", []):
		_protos[row.id] = row
	var t := Time.get_ticks_msec()
	_load_inputs(meta)
	stats["inputs_ms"] = _ms(t)
	t = Time.get_ticks_msec()
	await _check_blend()
	_build_splats()
	print("[map-bake] inputs %d ms, splats %s trees / %s cover" % [stats.inputs_ms, stats.trees, stats.cover])
	stats["splats_ms"] = _ms(t)
	t = Time.get_ticks_msec()
	if not args.has("no-static"):
		_build_static()
	stats["static_load_ms"] = _ms(t)
	_build_near()
	for vp in near_vps:              # one at a time: each reads the one before
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await _frames(2)
	_build_paint()
	await _frames(3)
	if args.has("crop"):
		var c: PackedStringArray = str(args.crop).split(",")
		var img := await _paint_tile(float(c[0]) - float(c[2]) * 0.5, float(c[1]) - float(c[2]) * 0.5, float(c[2]), int(c[3]))
		img.save_png(str(args.get("out", "user://map_crop.png")))
		print("[map-bake] crop -> %s (%d ms)" % [args.get("out", "user://map_crop.png"), _ms(t0)])
		quit(0)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for f in DirAccess.get_files_at(OUT):
		if f.begins_with("L") and f.ends_with(".res"):
			DirAccess.remove_absolute(OUT + f)
	var levels: Array = []
	for s in str(args.get("levels", "2048,4096,8192")).split(","):
		levels.append(int(s))
	var rows: Array = []
	t = Time.get_ticks_msec()
	var bytes := 0
	var sea_hex := "256f93"
	for li in levels.size():
		var px: int = levels[li]
		var n := maxi(1, px / RENDER)
		var tile_m := 2.0 * HALF / n
		var per := RENDER / SAVE if px > RENDER else 1
		for tj in n:
			for ti in n:
				var img := await _paint_tile(-HALF + ti * tile_m, -HALF + tj * tile_m, tile_m, mini(px, RENDER))
				if li == 0:
					sea_hex = img.get_pixel(2, 2).to_html(false)
				if li == 0 and args.has("preview"):
					var pv := img.duplicate()
					pv.convert(Image.FORMAT_RGB8)
					pv.save_jpg(str(args.preview), 0.9)
				for sj in per:
					for si in per:
						var sub := img if per == 1 else img.get_region(Rect2i(si * SAVE, sj * SAVE, SAVE, SAVE))
						bytes += _save(sub, OUT + "L%d_%d_%d.res" % [li, ti * per + si, tj * per + sj])
		rows.append({"px": px, "n": n * per, "tile": px / (n * per)})
		print("[map-bake] level %d: %d px, %d tiles" % [li, px, (n * per) * (n * per)])
	stats["paint_ms"] = _ms(t)
	var man := {"version": 1, "half": HALF, "levels": rows, "file": "L%d_%d_%d.res",
		"format": "Image BC1 (S3TC) sRGB with mipmaps", "sea": "#" + sea_hex, "fog": _fog_land(meta),
		"world": {"web": meta.get("web", {}), "height_bytes": int(meta.terrain.get("bytes", 0))}, "landforms": _landform_meta(),
		"baked": Time.get_datetime_string_from_system(true), "ms": _ms(t0), "bytes": bytes, "stats": stats}
	var f := FileAccess.open(OUT + "map.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(man, "\t"))
	f.close()
	print("[map-bake] done: %d files, %.1f MB, %.1f s  %s" % [_count(rows), bytes / 1048576.0, _ms(t0) / 1000.0, JSON.stringify(stats)])
	quit(0)


## The patch the bake painted (data/map/patch.bin's md5) and its height at the Frostwatch's summit, as baked and as
## painted (tests/test_map.gd: the painted one is the game's)
func _landform_meta() -> Dictionary:
	if _mp == null:
		return {}
	var s: Dictionary = _mp.L.get("summit", {})
	var x := float(s.get("x", 0.0))
	var z := float(s.get("z", 0.0))
	var raw := Ground.new()
	raw.h = _hraw
	raw.n = _hn
	return {"patch_md5": FileAccess.get_md5("res://data/map/patch.bin"), "summit": [x, z, snappedf(_ground.height_at(x, z), 0.01),
		snappedf(raw.height_at(x, z), 0.01)]}


func _count(rows: Array) -> int:
	var n := 0
	for r in rows:
		n += int(r.n) * int(r.n)
	return n


## An off-screen 1x1 window counts as hidden and the main loop stops drawing it: draw by hand (tools/perf/probe.gd).
func _frames(n: int) -> void:
	for i in n:
		await process_frame
		RenderingServer.force_draw(false, 0.0)


func _save(img: Image, path: String) -> int:
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	var err := ResourceSaver.save(img, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("[map-bake] save %s: %d" % [path, err])
	return FileAccess.get_file_as_bytes(path).size()


# ---- inputs -----------------------------------------------------------------------------------------------------

func _load_inputs(meta: Dictionary) -> void:
	var t: Dictionary = meta.terrain
	var d: Dictionary = t.data
	var db := FileAccess.get_file_as_bytes(W + str(d.file))
	_hn = int(t.n)
	_hraw = FileAccess.get_file_as_bytes(W + str(t.file)).to_float32_array()
	_hgrid = _hraw.duplicate()
	_ground = Ground.new()
	_ground.h = _hgrid
	_ground.n = _hn
	var mp = MapPatch.new()
	if not args.has("no-map") and _hgrid.size() == _hn * _hn and mp.load_data():
		_mp = mp
		mp.apply_heights(_hgrid, _hn, [PackedFloat32Array(), 0, 0, 0, 0])
		mp.apply_data(db, int(d.n), _hgrid, _hn)
		woods.load_data()
		var lf = Landforms.new()
		lf.W = _ground
		lf.MP = mp
		lf.L = mp.L
		lf._q = "high"
		lf._build()
		_lf = lf
		stats["landforms"] = {"regions": mp.regions.size(), "groups": lf._groups.size(), "water": lf._water.size()}
	var di := Image.create_from_data(int(d.n), int(d.n), false, Image.FORMAT_RGBAH, db)
	data_tex = ImageTexture.create_from_image(di)
	var wd: Dictionary = t.get("woodland", {})
	var wi: Image = Woods.floor_image() if woods.ok else null
	if wi:
		pass
	elif not wd.is_empty() and FileAccess.file_exists(W + str(wd.file)):
		wi = Image.create_from_data(int(wd.n), int(wd.n), false, Image.FORMAT_R8, FileAccess.get_file_as_bytes(W + str(wd.file)))
	else:
		wi = Image.create(8, 8, false, Image.FORMAT_R8)
	wood_tex = ImageTexture.create_from_image(wi)
	var nzd: Dictionary = t.get("noise", {})
	var ni := Image.create_from_data(int(nzd.n), int(nzd.n), false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(W + str(nzd.file)))
	ni.generate_mipmaps()
	noise_tex = ImageTexture.create_from_image(ni)


## The splat shader writes sqrt(w) so that the additive blend (source factor = source alpha) sums w; check it once.
func _check_blend() -> void:
	var vp := _splat_vp(8)
	var mm := _mm([[4.0, 4.0, 8.0, Color(1, 0, 0), 0.5], [4.0, 4.0, 8.0, Color(0, 1, 0), 0.25]], 1.0)
	vp.add_child(mm)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await _frames(2)
	var c := vp.get_texture().get_image().get_pixel(4, 4)
	print("[map-bake] blend check: %s (want ~0.5, 0.25, 0, 0.75)" % c)
	if absf(c.a - 0.75) > 0.08:
		push_warning("[map-bake] the additive blend does not sum weights as expected: canopy shading will be off")
	vp.queue_free()


func _splat_vp(px: int) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.use_hdr_2d = true
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	root.add_child(vp)
	return vp


## items: [px x, px y, px diameter, colour (linear), weight]
func _mm(items: Array, _unused: float) -> MultiMeshInstance2D:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_2D
	m.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	m.mesh = q
	m.instance_count = items.size()
	var buf := PackedFloat32Array()
	buf.resize(items.size() * 12)
	var o := 0
	for it in items:
		var s: float = it[2]
		var c: Color = it[3]
		buf[o] = s; buf[o + 1] = 0.0; buf[o + 2] = 0.0; buf[o + 3] = it[0]
		buf[o + 4] = 0.0; buf[o + 5] = s; buf[o + 6] = 0.0; buf[o + 7] = it[1]
		buf[o + 8] = c.r; buf[o + 9] = c.g; buf[o + 10] = c.b; buf[o + 11] = it[4]
		o += 12
	m.buffer = buf
	var mi := MultiMeshInstance2D.new()
	mi.multimesh = m
	var sm := ShaderMaterial.new()
	sm.shader = load("res://tools/map/splat.gdshader")
	mi.material = sm
	return mi


func _build_splats() -> void:
	var trees: Array = []
	var cover: Array = []
	var ks := float(CANOPY) / (2.0 * HALF)
	var kc := float(COVER) / (2.0 * HALF)
	var inst: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(W + "instances.json"))
	var blocks: Array = []   # [proto, buffer, stride]
	for row in inst.get("chunks", []):
		var bytes := FileAccess.get_file_as_bytes(W + "instances/" + str(row.file))
		var patched: bool = _mp != null and _mp.touches(str(row.get("key", "")))
		for b in row.blocks:
			var stride := int(b.stride)
			var buf := bytes.slice(int(b.offset), int(b.offset) + int(b.count) * stride * 4).to_float32_array()
			var pid := str(b.proto)
			if woods.ok and (Woods.BUSH.has(pid) or str(_protos.get(pid, {}).get("def", {}).get("kind", "")) == "tree"):
				buf = woods.thin(pid, buf, stride, PackedInt32Array())
			if patched:
				buf = _mp.ground_block(buf, stride, _ground)
			blocks.append([pid, buf, stride])
	for key: String in woods._chunks:
		for pid: String in woods._chunks[key]:
			var buf := PackedFloat32Array()
			woods.grow(_ground, key, pid, buf, PackedInt32Array())
			blocks.append([pid, buf, Woods.STRIDE])
	if _lf:
		for pid in _lf._inst:
			blocks.append([str(pid), _lf._inst[pid], 20])
	for blk: Array in blocks:
		var pid: String = blk[0]
		var buf: PackedFloat32Array = blk[1]
		var stride: int = blk[2]
		var pr: Dictionary = _protos.get(pid, {})
		var kind := str(pr.get("def", {}).get("kind", pr.get("kind", "")))
		var site := pid.begins_with("im_siteTree_")
		var cov = COVER_KIND.get(pid)
		if kind != "tree" and not site and cov == null:
			continue
		var species := TreeKit.species_of(pid)
		var crown := float(TreeKit.row(species).R[0]) if species != "" else float(pr.get("crown", {}).get("rx", 3.0))
		var site_tint: Color = Color(0.22, 0.40, 0.10)
		if site:
			for k in SITE_TINT:
				if pid.contains("_" + k + "_"):
					site_tint = SITE_TINT[k]
		for i in buf.size() / stride:
			var o := i * stride
			var x: float = buf[o + 3]
			var z: float = buf[o + 11]
			var sc := Vector3(buf[o + 1], buf[o + 5], buf[o + 9]).length()
			if cov != null:
				var cc: Color = cov[2] if cov[2] != null else Color(buf[o + 12] * buf[o + 16], buf[o + 13] * buf[o + 17], buf[o + 14] * buf[o + 18])
				cover.append([(x + HALF) * kc, (z + HALF) * kc, 2.0 * float(cov[1]) * kc, cc, float(cov[0])])
				continue
			var r := 4.0 if site else crown * sc * 1.3 + 1.6
			var tint := site_tint if site else Color(buf[o + 12] * buf[o + 16], buf[o + 13] * buf[o + 17], buf[o + 14] * buf[o + 18])
			if species != "" and not site:
				var leaf := TreeKit.leaf(species, x, z, Vector3(tint.r, tint.g, tint.b))
				tint = Color(leaf.x, leaf.y, leaf.z)
			if not site and buf[o + 19] < -0.5:      # charred
				tint = Color(0.05, 0.045, 0.04)
			trees.append([(x + HALF) * ks, (z + HALF) * ks, 2.0 * r * ks, tint, 1.0])
	stats["trees"] = trees.size()
	stats["cover"] = cover.size()
	canopy_vp = _splat_vp(CANOPY)
	canopy_vp.add_child(_mm(trees, 0.0))
	canopy_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	cover_vp = _splat_vp(COVER)
	cover_vp.add_child(_mm(cover, 0.0))
	cover_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---- buildings --------------------------------------------------------------------------------------------------

func _build_static() -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(W + "materials.json"))
	_mat_rows = m.get("materials", [])
	_tex_rows = m.get("textures", [])
	static_vp = SubViewport.new()
	static_vp.size = Vector2i(RENDER + 2 * MARGIN, RENDER + 2 * MARGIN)
	static_vp.own_world_3d = true
	static_vp.transparent_bg = true
	static_vp.msaa_3d = Viewport.MSAA_4X
	static_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(static_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.89, 0.96)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	static_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.light_energy = 0.95
	static_vp.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.55, -0.72, 0.42), Vector3.UP)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 1.0
	cam.far = 2400.0
	cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	static_vp.add_child(cam)
	var holder := Node3D.new()
	static_vp.add_child(holder)
	var n := 0
	for row in JSON.parse_string(FileAccess.get_file_as_string(W + "chunks.json")).get("chunks", []):
		var path := W + str(row.file)
		if not ResourceLoader.exists(path):
			continue
		var s = load(path)
		if s is PackedScene:
			var node: Node = s.instantiate()
			_apply_materials(node)
			holder.add_child(node)
			n += 1
	for row in JSON.parse_string(FileAccess.get_file_as_string(W + "parts.json")).get("parts", []):
		var path := W + str(row.file)
		if not ResourceLoader.exists(path):
			continue
		var s = load(path)
		if s is PackedScene:
			var node: Node3D = s.instantiate()
			_apply_materials(node)
			var a: Array = row.transform
			node.transform = Transform3D(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11]))
			holder.add_child(node)
			n += 1
	n += _landform_nodes(holder)
	stats["static_nodes"] = n
	has_static = n > 0
	if args.has("probe"):
		var q: PackedStringArray = str(args.probe).split(",")
		_probe(holder, Vector2(float(q[0]), float(q[1])))


## Round 20's landforms in the building render: the rock (pale stone, grass where it faces the sky), the falls' sheets
## and foam, the brooks and the high pools; the mist stays off the map.
func _landform_nodes(holder: Node3D) -> int:
	if _lf == null:
		return 0
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	rock.roughness = 1.0
	rock.metallic_specular = 0.0
	var stone := Color(0.6, 0.56, 0.5)
	var grass := Color(0.2, 0.36, 0.09)
	var n := 0
	for k in _lf._groups:
		var acc: Array = _lf._groups[k].near
		var v: PackedVector3Array = acc[0]
		if v.is_empty():
			continue
		var nn: PackedVector3Array = acc[1]
		var cols := PackedColorArray()
		cols.resize(v.size())
		for i in v.size():
			cols[i] = stone.lerp(grass, smoothstep(0.62, 0.86, nn[i].y))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = acc[2]
		holder.add_child(_mesh_node(arr, rock))
		n += 1
	var foam := StandardMaterial3D.new()
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.cull_mode = BaseMaterial3D.CULL_DISABLED
	foam.albedo_color = Color(0.86, 0.92, 0.95, 0.45)
	var water := StandardMaterial3D.new()
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.albedo_color = Color(0.3, 0.62, 0.7)
	for wd: Array in _lf._water:
		match int(wd[0]):
			0, 2: holder.add_child(_mesh_node(wd[1], foam))
			3: holder.add_child(_mesh_node(wd[1], water))
			_: continue
		n += 1
	for p: Dictionary in _mp.L.get("pools", []):
		var disc := CylinderMesh.new()
		disc.top_radius = float(p.r)
		disc.bottom_radius = float(p.r)
		disc.height = 0.1
		var mi := MeshInstance3D.new()
		mi.mesh = disc
		mi.material_override = water
		mi.position = Vector3(float(p.x), float(p.level), float(p.z))
		holder.add_child(mi)
		n += 1
	# the Frostwatch's snow (data/map's snow mask, as render/terrain.gdshader lays it)
	for sn: Dictionary in _mp.L.get("snow", []):
		holder.add_child(_snow_node(float(sn.x), float(sn.z), float(sn.r), float(sn.line)))
		n += 1
	return n


func _snow_node(cx: float, cz: float, r: float, _line: float) -> MeshInstance3D:
	var st := 4.0
	var m := int(2.0 * r / st) + 1
	var al := PackedFloat32Array()
	al.resize(m * m)
	var ys := PackedFloat32Array()
	ys.resize(m * m)
	for gz in m:
		for gx in m:
			var x := cx - r + gx * st
			var z := cz - r + gz * st
			var y := _ground.height_at(x, z)
			var ny: float = _ground.ground_normal(x, z).y
			var a: float = _mp.snow_at(x, z) * smoothstep(0.12, 0.3, ny)
			al[gz * m + gx] = a * (1.0 - smoothstep(r * 0.8, r, Vector2(x - cx, z - cz).length()))
			ys[gz * m + gx] = y + 0.3
	var v := PackedVector3Array()
	var cl := PackedColorArray()
	for gz in m - 1:
		for gx in m - 1:
			var k := gz * m + gx
			if maxf(maxf(al[k], al[k + 1]), maxf(al[k + m], al[k + m + 1])) < 0.05:
				continue
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var kk := k + q.y * m + q.x
				v.append(Vector3(cx - r + (gx + q.x) * st, ys[kk], cz - r + (gz + q.y) * st))
				cl.append(Color(0.93, 0.95, 0.98, al[kk] * 0.85))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = cl
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.vertex_color_use_as_albedo = true
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mesh_node(arr, mt)


func _mesh_node(arr: Array, mat: Material) -> MeshInstance3D:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## --probe=x,z: the meshes over a point and their materials (finding what paints oddly)
func _probe(n: Node, at: Vector2) -> void:
	if n is MeshInstance3D and n.mesh:
		var b: AABB = n.global_transform * n.mesh.get_aabb()
		if at.x >= b.position.x and at.x <= b.end.x and at.y >= b.position.z and at.y <= b.end.z:
			var ids := []
			for s in n.mesh.get_surface_count():
				var m: Material = n.mesh.surface_get_material(s)
				var nm := m.resource_name if m else ""
				var row: Dictionary = _mat_rows[int(nm.substr(2))] if nm.begins_with("wm") and int(nm.substr(2)) < _mat_rows.size() else {}
				ids.append("%s(%s %s %s map=%s)" % [nm, row.get("name", ""), row.get("type", ""), row.get("color", ""), row.get("map")])
			print("[probe] %s  %s  y %.1f..%.1f  %s" % [n.get_path(), b.size, b.position.y, b.end.y, ", ".join(ids)])
	for c in n.get_children():
		_probe(c, at)


func _apply_materials(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh:
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				var nm: String = m.resource_name if m else String(mi.name)
				if nm.begins_with("wm"):
					mi.set_surface_override_material(s, _material(int(nm.substr(2))))
	for c in n.get_children():
		_apply_materials(c)


## A plain lit material from the world's material row (systems/world/world.gd _placeholder, without glow).
func _material(id: int) -> Material:
	if _mats.has(id):
		return _mats[id]
	var row: Dictionary = _mat_rows[id] if id >= 0 and id < _mat_rows.size() else {}
	# not seen from above: glows and lamp light (unshaded), the falls' and pools' water (the paint draws water), the
	# crop fields' ground sheet (the ground cover splat paints the fields)
	var ty := str(row.get("type", ""))
	if ty == "MeshBasicMaterial" or ty == "ShaderMaterial" or str(row.get("name", "")) == "flora-fields" or row.is_empty():
		var hid := StandardMaterial3D.new()
		hid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hid.albedo_color = Color(0, 0, 0, 0)
		hid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[id] = hid
		return hid
	var m := StandardMaterial3D.new()
	m.roughness = 1.0
	m.metallic_specular = 0.0
	var col := Color.WHITE
	if row.get("color") is String:
		col = Color.html(row.color)
	if bool(row.get("vertexColors", false)):
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = false
	match str(row.get("side", "front")):
		"double": m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"back": m.cull_mode = BaseMaterial3D.CULL_FRONT
	var op := float(row.get("opacity", 1.0))
	if bool(row.get("transparent", false)) and op < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		col.a = op
	if float(row.get("alphaTest", 0.0)) > 0.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = float(row.alphaTest)
	m.albedo_color = col
	if row.get("map") != null:
		var ti := int(row.map)
		if ti >= 0 and ti < _tex_rows.size() and ResourceLoader.exists(W + str(_tex_rows[ti].get("file", ""))):
			m.albedo_texture = load(W + str(_tex_rows[ti].file))
			var rp: Array = _tex_rows[ti].get("repeat", [1, 1])
			m.uv1_scale = Vector3(float(rp[0]), float(rp[1]), 1.0)
	_mats[id] = m
	return m


# ---- paint ------------------------------------------------------------------------------------------------------

## The land mask blurred (~50 m): how near the shore a water pixel lies, for the broad pale shallows.
func _build_near() -> void:
	var src: Texture2D = data_tex
	for i in 3:
		var vp := SubViewport.new()
		vp.size = Vector2i(1024, 1024)
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(vp)
		var r := ColorRect.new()
		r.size = Vector2(1024, 1024)
		var m := ShaderMaterial.new()
		m.shader = load("res://tools/map/blur.gdshader")
		m.set_shader_parameter("src", src)
		m.set_shader_parameter("mode", 0 if i == 0 else 1)
		m.set_shader_parameter("dir", Vector2(1, 0) if i == 1 else Vector2(0, 1))
		m.set_shader_parameter("sigma", 10.0)
		r.material = m
		vp.add_child(r)
		near_vps.append(vp)
		src = vp.get_texture()


func _build_paint() -> void:
	paint_vp = SubViewport.new()
	paint_vp.size = Vector2i(RENDER, RENDER)
	paint_vp.disable_3d = true
	paint_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(paint_vp)
	var rect := ColorRect.new()
	rect.size = Vector2(RENDER, RENDER)
	paint_mat = ShaderMaterial.new()
	paint_mat.shader = load("res://tools/map/paint.gdshader")
	paint_mat.set_shader_parameter("data_tex", data_tex)
	if _mp != null and not _mp.L.get("snow", []).is_empty():
		var sn: Dictionary = _mp.L.snow[0]
		paint_mat.set_shader_parameter("snow_zone", Vector4(sn.x, sn.z, sn.r, sn.line))
	paint_mat.set_shader_parameter("wood_tex", wood_tex)
	paint_mat.set_shader_parameter("noise_tex", noise_tex)
	paint_mat.set_shader_parameter("canopy_tex", canopy_vp.get_texture())
	paint_mat.set_shader_parameter("cover_tex", cover_vp.get_texture())
	paint_mat.set_shader_parameter("half_ext", HALF)
	paint_mat.set_shader_parameter("near_tex", near_vps[2].get_texture())
	paint_mat.set_shader_parameter("has_static", has_static)
	if has_static:
		paint_mat.set_shader_parameter("static_tex", static_vp.get_texture())
	rect.material = paint_mat
	paint_vp.add_child(rect)


func _paint_tile(x0: float, z0: float, size_m: float, px: int) -> Image:
	var mpp := size_m / px
	if paint_vp.size.x != px:
		paint_vp.size = Vector2i(px, px)
		(paint_vp.get_child(0) as Control).size = Vector2(px, px)
	if has_static:
		var mg := MARGIN * mpp
		static_vp.size = Vector2i(px + 2 * MARGIN, px + 2 * MARGIN)
		cam.size = size_m + 2.0 * mg
		cam.position = Vector3(x0 + size_m * 0.5, 1200.0, z0 + size_m * 0.5)
		paint_mat.set_shader_parameter("static_rect", Vector4(x0 - mg, z0 - mg, size_m + 2.0 * mg, 0.0))
		static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await _frames(2)
	paint_mat.set_shader_parameter("tile", Vector4(x0, z0, size_m, mpp))
	paint_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await _frames(2)
	return paint_vp.get_texture().get_image()


# ---- the explored-map grid --------------------------------------------------------------------------------------

## The explored-map grid (ui/screens/menu/map_fog.gd, FOG_CELL m): which cells the veil may cover (land, a cell
## where an eighth of the samples stand above the sea, and two cells around it) and the region of each (the nearest
## of map_fog REGIONS' places), one byte per cell, base64.
func _fog_land(meta: Dictionary) -> Dictionary:
	var t: Dictionary = meta.terrain
	var n := int(t.n)
	var h := _hgrid if _hgrid.size() == n * n else FileAccess.get_file_as_bytes(W + str(t.file)).to_float32_array()
	var cells := int(2.0 * HALF / FOG_CELL)
	var up := PackedByteArray()
	up.resize(cells * cells)
	var land := 0
	for cj in cells:
		for ci in cells:
			var c := 0
			for sj in 8:
				for si in 8:
					var x := -HALF + ci * FOG_CELL + (si + 0.5) * FOG_CELL / 8.0
					var z := -HALF + cj * FOG_CELL + (sj + 0.5) * FOG_CELL / 8.0
					var i := clampi(int((x + HALF) / 2.0), 0, n - 1)
					var j := clampi(int((z + HALF) / 2.0), 0, n - 1)
					if h[j * n + i] > 0.0:
						c += 1
			if c >= 8:
				up[cj * cells + ci] = 1
				land += 1
	var veil := PackedByteArray()
	veil.resize(cells * cells)
	for j in cells:
		for i in cells:
			for dj in range(-2, 3):
				for di in range(-2, 3):
					var a := i + di
					var b := j + dj
					if di * di + dj * dj <= 5 and a >= 0 and a < cells and b >= 0 and b < cells and up[b * cells + a] == 1:
						veil[j * cells + i] = 1
	var regions: Array = REGIONS
	var poi: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/gen/world.json")).get("POI", {})
	var cs: Array = []
	for id in regions:
		var p = poi.get(id)
		cs.append(Vector2(float(p.x), float(p.z)) if p is Dictionary else Vector2(INF, INF))
	var reg := PackedByteArray()
	reg.resize(cells * cells)
	for k in cells * cells:
		if veil[k] == 0:
			continue
		var c := Vector2(-HALF + (k % cells + 0.5) * FOG_CELL, -HALF + (k / cells + 0.5) * FOG_CELL)
		var bd := INF
		for r in cs.size():
			var d: float = c.distance_squared_to(cs[r])
			if d < bd:
				bd = d
				reg[k] = r + 1
	return {"cell": FOG_CELL, "n": cells, "land_cells": land, "regions": regions,
		"veil": Marshalls.raw_to_base64(veil), "region": Marshalls.raw_to_base64(reg)}
