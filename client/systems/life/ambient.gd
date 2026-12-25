extends RefCounted
## life module `ambient` — the City of Magic's ambient life and light (port of web src/world/life/city-ambient.js and
## src/world/city-mist.js, numbers as in web 2.1.0; see docs/systems/life-ambient.md). Purely visual: no colliders,
## no physics, no save, no events.
##
## One MultiMesh per kind, all motion in the shaders from one time uniform (u_time, wraps at 3600 s like the web):
##   smoke     camera-facing puffs rising from the chimneys (dress.smoke [x, y, z, flues])      ambient_smoke
##   lanterns  floating paper lanterns over the squares and avenues (dress.lanterns)            ambient_lantern
##   pigeons   pecking round the three fountains (dress.pigeons, centred on plan.squares)       ambient_body kind 0
##   cats      loafing on ridges and roof terraces, tail and head moving (dress.cats)           ambient_body kind 1
##   glints    sparkles in the spell shops' windows (dress.glints)                              ambient_glint
##   books     the bookseller's floating cart (dress.books; none in the 2.1.0 export)           ambient_body kind 2
##   windows   warm lit windows that come up as the light falls (dress.windows, 5982)           ambient_window
##   mist      the cloud skirt below the walls (life_city mist, web createCityMist puffs)        ambient_mist
## Tiers (web tier()): T0 = low: smoke from a third of the chimneys × 3 puffs + pigeons × 6 (two draws);
## T1 = med: smoke × 4, pigeons × 12, lanterns, cats, glints × 5, books, windows; T2 = high and ultra: smoke × 6,
## pigeons × 18, the rest as T1. Mist: 70 puffs × web density (low .5, med .75, high 1).
## The group is shown only while the camera is within 420 m of (BELL.x - 2, BELL.z - 90); the mist while it is within
## 2600 m of the BELL box centre. Light = sky.weather.sunlight (web G.env.light): windows k = (0.72 - light) / 0.4,
## opacity 0.85 k; smoke greys with it; the mist follows night and rain.
##
## API (G.sys("life").modules.ambient): build(T) (rebuilds at a tier), apply_view(cam, sunlight, night, rain),
## T, near, mist_on, windows_k, counts {kind: instances}, mist_n, stats(), shots().

const Geo := preload("res://systems/life/ambient_geo.gd")
const Books := preload("res://systems/world/book_cart.gd")
const SH_BODY := preload("res://systems/life/ambient_body.gdshader")
const SH_SMOKE := preload("res://systems/life/ambient_smoke.gdshader")
const SH_GLINT := preload("res://systems/life/ambient_glint.gdshader")
const SH_LANTERN := preload("res://systems/life/ambient_lantern.gdshader")
const SH_WINDOW := preload("res://systems/life/ambient_window.gdshader")
const SH_MIST := preload("res://systems/life/ambient_mist.gdshader")

const KINDS := ["smoke", "lanterns", "pigeons", "cats", "glints", "books", "windows"]
const NEAR := 420.0
const MIST_FAR := 2600.0
const MIST_DENSITY := [0.5, 0.75, 1.0]
const PIGEON_SNAP := 4.0
const U_TIME := &"u_time"
const U_LIGHT := &"u_light"
const U_OPACITY := &"u_opacity"
const U_DAY := &"u_day"
const U_ALPHA := &"u_alpha"

var life
var T := 2
var time := 0.0
var near := false
var mist_on := false
var light := 1.0
var windows_k := 0.0
var own_panes := false       ## the city's house fronts light their own rooms (systems/world/facades.gd): no cards on them
var counts: Dictionary = {}
var mist_n := 0
var tris: Dictionary = {}
var spots: Dictionary = {}       # decoded spots per kind (web CITY_DRESS) + "mist"
var ok := false

var _node: Node3D                # holds the group and the mist
var _group: Node3D               # web 'city-ambient' (420 m test)
var _mist: MultiMeshInstance3D
var _win: MultiMeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _smoke_mat: ShaderMaterial
var _win_mat: ShaderMaterial
var _book_mat: ShaderMaterial
var _mist_mat: ShaderMaterial
var _near_c := Vector2(-2162.0, -610.0)
var _mist_c := Vector2(-2157.0, -609.0)
var _built := false
var _sky


func setup(l) -> void:
	life = l
	T = tier_of(float(l.tier))
	var LC: Dictionary = G.data("life_city", {})
	var bell: Dictionary = G.data("bellcrown", {}).get("BELL", {})
	if not bell.is_empty():
		_near_c = Vector2(float(bell.x) - 2.0, float(bell.z) - 90.0)
		_mist_c = Vector2(float(bell.boxX), float(bell.boxZ))
	_decode(LC)
	ok = not spots.is_empty()
	if ok:
		build(T)


## life tier (1 high, .65 med, .3 low, 1.3 ultra) → web tier 0 / 1 / 2 (ultra = high).
static func tier_of(t: float) -> int:
	return 2 if t >= 0.95 else (1 if t >= 0.5 else 0)


static func hash01(a: float, b := 0.0) -> float:
	var s := sin(a * 127.1 + b * 311.7) * 43758.5453
	return s - floor(s)


func _decode(LC: Dictionary) -> void:
	var D: Dictionary = LC.get("dress", {})
	if D.is_empty():
		return
	spots["smoke"] = D.get("smoke", [])
	spots["lanterns"] = D.get("lanterns", [])
	spots["cats"] = D.get("cats", [])
	spots["glints"] = D.get("glints", [])
	spots["books"] = D.get("books", D.get("bookCart", []))
	# the export recovers a fountain as the mean of its 18 birds: put it back on its square's centre
	var squares: Array = LC.get("plan", {}).get("squares", [])
	var pg: Array = []
	for q in D.get("pigeons", []):
		var s: Array = q.duplicate()
		var best := PIGEON_SNAP
		for sq in squares:
			var d := Vector2(float(sq.x) - float(q[0]), float(sq.z) - float(q[2])).length()
			if d < best:
				best = d
				s[0] = float(sq.x)
				s[2] = float(sq.z)
		pg.append(s)
	spots["pigeons"] = pg
	# windows: base64 int16 × 5 (x, y, z dm; yaw, width scale ‰)
	var w: Array = []
	var raw := Marshalls.base64_to_raw(str(D.get("windows", "")))
	for i in range(0, raw.size() - 9, 10):
		w.append([raw.decode_s16(i) * 0.1, raw.decode_s16(i + 2) * 0.1, raw.decode_s16(i + 4) * 0.1, raw.decode_s16(i + 6) * 0.001, raw.decode_s16(i + 8) * 0.001])
	spots["windows"] = w
	spots["mist"] = LC.get("mist", [])


## (Re)build every mesh for web tier t (0 low, 1 med, 2 high / ultra).
func build(t: int) -> void:
	_free()
	T = t
	_node = Node3D.new()
	_node.name = "ambient"
	life.root.add_child(_node)
	_group = Node3D.new()
	_group.name = "city-ambient"
	_group.visible = false
	_node.add_child(_group)
	for k in KINDS:
		counts[k] = 0
	if t > 0:
		_smoke(spots.smoke, 6 if t == 2 else 4)
		_lanterns(spots.lanterns)
		_pigeons(spots.pigeons, 18 if t == 2 else 12)
		_cats(spots.cats)
		_glints(spots.glints, 5)
		_books(spots.books)
		_windows(spots.windows)
	else:   # phones and the low tier: smoke from a third of the chimneys and the pigeons only (two draws)
		var third: Array = []
		for i in range(0, spots.smoke.size(), 3):
			third.append(spots.smoke[i])
		_smoke(third, 3)
		_pigeons(spots.pigeons, 6)
	_mist_build(roundi(70.0 * clampf(MIST_DENSITY[t], 0.4, 1.0)))
	near = false
	mist_on = false
	_built = true


func _free() -> void:
	if _node and is_instance_valid(_node):
		_node.get_parent().remove_child(_node)
		_node.free()
	_node = null
	_group = null
	_mist = null
	_win = null
	_smoke_mat = null
	_win_mat = null
	_book_mat = null
	_mist_mat = null
	_mats.clear()
	counts.clear()
	tris.clear()
	mist_n = 0
	_built = false


# ---------------------------------------------------------------- MultiMesh plumbing

## One MultiMesh draw: xfs = Transform3D per instance, cust = Color per instance (INSTANCE_CUSTOM) or empty.
func _draw(kind: String, mesh: Mesh, mat: ShaderMaterial, xfs: Array, cust: Array, pad := 3.0, parent: Node3D = null) -> MultiMeshInstance3D:
	var n := xfs.size()
	counts[kind] = n
	if n == 0:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not cust.is_empty()
	# Compatibility packs instance colour and animation data in the same
	# attribute. Give vertex-painted actors an explicit white multiplier.
	mm.use_colors = mat.shader == SH_BODY
	mm.mesh = mesh
	mm.instance_count = n
	mm.buffer = _instance_buffer(xfs, cust, mm.use_colors)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for xf: Transform3D in xfs:
		lo = lo.min(xf.origin)
		hi = hi.max(xf.origin)
	var mi := MultiMeshInstance3D.new()
	mi.name = kind
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the shaders move vertices well past the instance origins (smoke rises, mist drifts): one box round them all
	mi.custom_aabb = AABB(lo - Vector3(pad, pad, pad), hi - lo + Vector3(pad, pad, pad) * 2.0)
	(parent if parent else _group).add_child(mi)
	if mat.shader != SH_WINDOW:   # the windows are still: no time uniform
		_mats.append(mat)
	tris[kind] = _tris(mesh)
	return mi


static func _instance_buffer(xfs: Array, cust: Array, painted: bool) -> PackedFloat32Array:
	var n := xfs.size()
	var has_motion := not cust.is_empty()
	var data_at := 16 if painted else 12
	var stride := data_at + (4 if has_motion else 0)
	var buf := PackedFloat32Array()
	buf.resize(n * stride)
	for i in n:
		var xf: Transform3D = xfs[i]
		var o := i * stride
		buf[o] = xf.basis.x.x; buf[o + 1] = xf.basis.y.x; buf[o + 2] = xf.basis.z.x; buf[o + 3] = xf.origin.x
		buf[o + 4] = xf.basis.x.y; buf[o + 5] = xf.basis.y.y; buf[o + 6] = xf.basis.z.y; buf[o + 7] = xf.origin.y
		buf[o + 8] = xf.basis.x.z; buf[o + 9] = xf.basis.y.z; buf[o + 10] = xf.basis.z.z; buf[o + 11] = xf.origin.z
		if painted:
			for k in 4:
				buf[o + 12 + k] = 1.0
		if has_motion:
			o += data_at
			var c: Color = cust[i]
			buf[o] = c.r; buf[o + 1] = c.g; buf[o + 2] = c.b; buf[o + 3] = c.a
	return buf


static func _tris(mesh: Mesh) -> int:
	var a := mesh.surface_get_arrays(0)
	var idx = a[Mesh.ARRAY_INDEX]
	return (idx.size() if idx != null else a[Mesh.ARRAY_VERTEX].size()) / 3


static func _xf(x: float, y: float, z: float, yaw := 0.0, s := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(s, s, s)), Vector3(x, y, z))


static func _mat(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


static func _body_mat(kind: int, look: Vector4) -> ShaderMaterial:
	var m := _mat(SH_BODY)
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("look_a", look)
	m.set_shader_parameter("look_noise", Look.noise())
	return m


static func _quad() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	return q


# ---------------------------------------------------------------- the kinds (web city-ambient.js)

func _smoke(list: Array, per: int) -> void:
	var xfs: Array = []
	var cu: Array = []
	for s in list:
		var x: float = s[0]
		var fl := int(s[3])
		for k in per:
			var off := ((k % fl) - (fl - 1) * 0.5) * 0.68 if fl > 1 else 0.0
			xfs.append(_xf(x + off, s[1], s[2]))
			cu.append(Color(float(k) / per + hash01(x, s[2]) * 0.37, 0, 0, 0))
	_smoke_mat = _mat(SH_SMOKE)
	_draw("smoke", _quad(), _smoke_mat, xfs, cu, 10.0)


func _lanterns(list: Array) -> void:
	var b := Geo.new()
	b.lathe([[0.001, -0.3], [0.12, -0.28], [0.22, -0.12], [0.24, 0.05], [0.2, 0.22], [0.11, 0.3], [0.001, 0.31]], 8)
	var m := _mat(SH_LANTERN)
	var g := Geo.hex(0xffb45c) * 2.1
	m.set_shader_parameter("glow_col", Vector3(g.r, g.g, g.b))
	var xfs: Array = []
	var cu: Array = []
	for s in list:
		xfs.append(_xf(s[0], s[1], s[2], 0.0, 0.9 + 0.3 * hash01(s[0], s[2])))
		cu.append(Color(hash01(s[2], s[0]), 0, 0, 0))
	_draw("lanterns", b.mesh(), m, xfs, cu, 2.0)


func _pigeons(list: Array, per: int) -> void:
	var b := Geo.new()
	var body := Geo.hex(0x8d929c)
	b.colour(body)
	var shell := Geo.new()
	shell.lathe([[0.001, -0.14], [0.055, -0.1], [0.07, 0.0], [0.055, 0.08], [0.001, 0.11]], 5)
	b.append(shell, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.1, 0)))
	b.colour(Geo.hex(0x6f8a8a))
	var head := Geo.new()
	head.lathe([[0.001, -0.04], [0.035, -0.02], [0.03, 0.03], [0.001, 0.045]], 5)
	b.append(head, Transform3D(Basis(), Vector3(0, 0.2, 0.1)))
	b.colour(Geo.hex(0xd8a05a))
	b.tri(Vector3(-0.008, 0.2, 0.14), Vector3(0.008, 0.2, 0.14), Vector3(0, 0.195, 0.17), Vector3(0, 0.3, 1))
	b.colour(body * 0.7)
	b.tri(Vector3(-0.05, 0.12, -0.12), Vector3(0.05, 0.12, -0.12), Vector3(0, 0.1, -0.24), Vector3(0, 1, 0))
	var xfs: Array = []
	var cu: Array = []
	for s in list:
		var x: float = s[0]
		var y: float = s[1]
		var z: float = s[2]
		var r: float = s[3]
		for k in per:
			var a := hash01(x + k, z) * 6.28
			var rim := k % 3 == 0
			var rr := r - 0.15 if rim else r + 0.8 + 3.5 * hash01(k, x)
			xfs.append(_xf(x + sin(a) * rr, y + (1.03 if rim else 0.0), z + cos(a) * rr, a + (hash01(k, z) - 0.5) * 2.0))
			cu.append(Color(hash01(k, x + z), 0, 0, 0))
	_draw("pigeons", b.mesh(), _body_mat(0, Vector4(0.3, 0.0, 0.4, 1.0)), xfs, cu, 1.0)


func _cats(list: Array) -> void:
	var b := Geo.new()
	var fur := Color(1, 1, 1)
	b.colour(fur)
	var loaf := Geo.new()
	loaf.lathe([[0.001, -0.2], [0.09, -0.17], [0.12, 0.0], [0.1, 0.14], [0.001, 0.2]], 7)
	b.append(loaf, Transform3D(Basis.from_scale(Vector3(1, 0.85, 1)) * Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.1, 0)))
	var head := Geo.new()
	head.lathe([[0.001, -0.07], [0.07, -0.04], [0.075, 0.02], [0.05, 0.065], [0.001, 0.075]], 7)
	b.append(head, Transform3D(Basis(), Vector3(0, 0.2, 0.17)))
	b.colour(Color(0.85, 0.72, 0.72))
	for sg in [-1.0, 1.0]:
		b.tri(Vector3(sg * 0.02, 0.255, 0.17), Vector3(sg * 0.06, 0.255, 0.15), Vector3(sg * 0.045, 0.31, 0.16), Vector3(0, 0, 1))
	b.colour(fur)
	var tail: Array = []
	for i in 7:
		var t := i / 6.0
		tail.append(Vector3(0.1 * sin(t * 2.4), 0.03 + 0.05 * t, -0.18 - 0.2 * t))
	b.tube(tail, 0.022, 4)
	var coats: Array = [0xe39a52, 0x2c2a2e, 0x9a9aa2, 0xf2ede4, 0x7a5a3e].map(func(h): return Geo.hex(h))
	var xfs: Array = []
	var cu: Array = []
	for s in list:
		xfs.append(_xf(s[0], s[1], s[2], s[3], 1.6))
		var c: Color = coats[int(hash01(s[2], s[0]) * coats.size())]
		cu.append(Color(hash01(s[0], s[2]), c.r, c.g, c.b))
	_draw("cats", b.mesh(), _body_mat(1, Vector4(0.4, 0.0, 0.4, 1.0)), xfs, cu, 1.5)


func _glints(list: Array, per: int) -> void:
	var xfs: Array = []
	var cu: Array = []
	for s in list:
		var x: float = s[0]
		var y: float = s[1]
		var z: float = s[2]
		for k in per:
			xfs.append(_xf(x + (hash01(k, x) - 0.5) * 1.2, y + (hash01(x, k) - 0.5) * 0.8, z + 0.15))
			cu.append(Color(float(k) / per + hash01(z, k) * 0.3, 0, 0, 0))
	_draw("glints", _quad(), _mat(SH_GLINT), xfs, cu, 1.0)


func _books(list: Array) -> void:
	if list.is_empty():
		counts["books"] = 0
		return
	var xfs: Array = []
	var cu: Array = []
	for s in list:
		xfs.append(_xf(s[0], s[1], s[2], s[3]))
		cu.append(Color(hash01(s[0], s[2]), 0, 0, 0))
	_book_mat = _body_mat(2, Vector4(0.3, 0.0, 0.4, 1.0))
	_draw("books", Books.new().flying(), _book_mat, xfs, cu, 4.65)


func _windows(list: Array) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(0.64, 1.98)
	q.center_offset = Vector3(0, 1.66, 0.0215)
	_win_mat = _mat(SH_WINDOW)
	var w := Geo.hex(0xffc27a)
	_win_mat.set_shader_parameter("warm_col", Vector3(w.r, w.g, w.b))
	var xfs: Array = []
	for s in list:
		xfs.append(Transform3D(Basis(Vector3.UP, s[3]).scaled_local(Vector3(s[4], 1, 1)), Vector3(s[0], s[1], s[2])))
	_win = _draw("windows", q, _win_mat, xfs, [], 4.0)
	if _win:
		_win.visible = false


func _mist_build(want: int) -> void:
	var pts: Array = spots.get("mist", [])
	var n := mini(want, pts.size())
	if n < 6:   # web: no room for it
		return
	var xfs: Array = []
	var cu: Array = []
	for i in n:
		var p: Array = pts[i]
		xfs.append(Transform3D(Basis(), Vector3(p[0], p[1], p[2])))
		cu.append(Color(p[3], fmod(i * 0.618, 1.0), 0.035 + ((i * 37) % 10) * 0.004, 0))
	_mist_mat = _mat(SH_MIST)
	_mist_mat.render_priority = 2
	_mist = _draw("mist", _quad(), _mist_mat, xfs, cu, 75.0, _node)
	counts.erase("mist")
	mist_n = n
	_mist.visible = false


# ---------------------------------------------------------------- runtime

func update(dt: float) -> void:
	if not ok:
		return
	if not _built:
		build(T)
	time = fmod(time + dt, 3600.0)
	for m in _mats:
		m.set_shader_parameter(U_TIME, time)
	var cam := Vector3(life.player_info.x, life.player_info.y, life.player_info.z)
	var land = G.sys("world")
	own_panes = land != null and land.trim.fronts.material != null
	# The visitor is in the street even if the lens is across it.
	if _book_mat and _group.visible:
		_book_mat.set_shader_parameter(&"visitor", cam)
	var vp: Viewport = life.root.get_viewport() if life.root and life.root.is_inside_tree() else null
	var c3: Camera3D = vp.get_camera_3d() if vp else null
	if c3:
		cam = c3.global_position
	if _sky == null:
		_sky = G.sys("sky")
	var sun := 1.0
	var night := 0.0
	var rain := 0.0
	if _sky:
		var w: Dictionary = _sky.weather
		sun = float(w.get("sunlight", 1.0))
		night = float(w.get("night", 0.0))
		rain = float(w.get("rain", 0.0))
	apply_view(cam, sun, night, rain)


## The per-frame state from the camera position and the light (web tick() + city-mist update()).
func apply_view(cam: Vector3, sunlight: float, night: float, rain: float) -> void:
	if not _built:
		return
	var dx := cam.x - _near_c.x
	var dz := cam.z - _near_c.y
	var nr := dx * dx + dz * dz < NEAR * NEAR
	if _group.visible != nr:
		_group.visible = nr
	near = nr
	light = clampf(sunlight, 0.02, 1.0)   # web daylightAt floor
	if near:
		if _smoke_mat:
			_smoke_mat.set_shader_parameter(U_LIGHT, light)
		if _win:
			windows_k = clampf((0.72 - light) / 0.4, 0.0, 1.0)
			var on := windows_k > 0.01 and not own_panes
			if _win.visible != on:
				_win.visible = on
			_win_mat.set_shader_parameter(U_OPACITY, 0.85 * windows_k)
	if _mist:
		var mx := cam.x - _mist_c.x
		var mz := cam.z - _mist_c.y
		mist_on = mx * mx + mz * mz < MIST_FAR * MIST_FAR
		if _mist.visible != mist_on:
			_mist.visible = mist_on
		if mist_on:
			var day := 1.0 - night
			_mist_mat.set_shader_parameter(U_DAY, day)
			_mist_mat.set_shader_parameter(U_ALPHA, (0.54 - 0.22 * rain) * (0.45 + 0.55 * day))


func clear() -> void:
	_free()


## Draw calls now on screen (one per visible MultiMesh).
func draws() -> int:
	var d := 0
	if _group and _group.visible:
		for c in _group.get_children():
			if c.visible:
				d += 1
	if _mist and _mist.visible:
		d += 1
	return d


func stats() -> Dictionary:
	return {"ok": ok, "tier": T, "near": near, "mist_on": mist_on, "light": snappedf(light, 0.001),
		"windows_k": snappedf(windows_k, 0.001), "counts": counts.duplicate(), "mist": mist_n, "draws": draws(),
		"meshes": (_group.get_child_count() if _group else 0) + (1 if _mist else 0)}


# ---------------------------------------------------------------- staged captures (systems/life/shots.gd)

func shots() -> Dictionary:
	return {"ambient_day": _shot_day, "ambient_roofs": _shot_roofs, "ambient_dusk": _shot_dusk, "ambient_mist": _shot_mist}


## Late morning on the west fountain square at a pigeon's height: birds pecking round the basin and on its rim,
## lanterns over the square (the roofs, cats and smoke are ambient_roofs).
func _shot_day(s) -> void:
	await s.place(-2300.0, -552.0, PI, 10.0, 90)
	await s.view(Vector3(-2302.5, 32.6, -557.0), Vector3(-2308.5, 30.9, -565.0), 40)


## Late morning on the roofs west of the square: a cat on its ridge facing her, two chimneys smoking behind it
## (dress.cats[5]; the camera spot was picked clear of the roofs with the plan's sky grid).
func _shot_roofs(s) -> void:
	await s.place(-2300.0, -552.0, PI, 10.0, 90)
	var c: Array = spots.cats[5] if spots.cats.size() > 5 else [-2345.92, 64.5, -563.11, 0.0]
	var at := Vector3(c[0], c[1] + 0.25, c[2])
	await s.view(at + Vector3(3.8, 2.7, 1.0), at + Vector3(0, 0.9, 0), 40)


## Dusk (19:00) on the central square: warm windows coming up, the lanterns glowing over the square.
func _shot_dusk(s) -> void:
	await s.place(-2165.0, -500.0, PI, 19.0, 90)
	await s.view(Vector3(-2160.0, 36.0, -488.0), Vector3(-2166.0, 40.0, -530.0), 40)


## The town from outside to the east, below the walls: the mist skirt round the plateau.
func _shot_mist(s) -> void:
	var W = G.sys("world")
	var x := -1650.0
	var z := -720.0
	await s.place(x, z, -PI / 2.0, 9.5, 120)
	var y: float = W.height_at(x, z) if W else 30.0
	print("[ambient] mist shot ground %.1f m" % y)
	await s.view(Vector3(x, y + 60.0, z), Vector3(-1950.0, 25.0, -620.0), 60)
