extends RefCounted
## props — the things of the byways, built in code from the same shapes and the same finish as the world's own dressing
## (systems/world/atelier_mesh.gd, render/ornament.gdshader): loose pages, storm lanterns, a bread table, letters, a
## little cloud. Each function returns a Node3D whose origin stands on the ground (or hangs, where it says so); meshes
## are built once and shared.

const Kit := preload("res://systems/world/atelier_mesh.gd")
const WP := preload("res://systems/wilds/props.gd")
const Fonts := preload("res://ui/theme/mv_fonts.gd")
const U := Vector3.UP
const R := Vector3.RIGHT
const F := Vector3.BACK
const PAPER := Color("fbeed0")
const INK := Color("5b4256")
const SEPIA := Color("a8714d")
const CRUST := Color("c9803c")
const LINEN := Color("f3e6cf")
const BEAM := Color("ad7f56")     # planed timber, a few summers old
const GREYED := Color("d6c8b2")   # timber that has stood in the weather
const WOOD := 9               # ornament finish: planed timber with a grain
const ROCK := 7

const FILES := ["props", "props_farm", "props_road", "props_beasts", "props_town", "props_sky", "props_coast", "props_west", "props_night", "props_table", "props_sun"]

static var _where: Dictionary = {}
static var _meshes: Dictionary = {}
static var _mat: ShaderMaterial


## The thing named `fn` in the data (a function of this file or of one that builds on it), given `arg` when there is one.
static func make(fn: String, arg = null) -> Node3D:
	if _where.is_empty():
		for f in FILES:
			var g: GDScript = load("res://systems/byways/%s.gd" % f)
			for m in g.get_script_method_list():
				_where[m.name] = g
	var me: GDScript = _where.get(fn)
	if me == null:
		push_warning("[byways] no such thing: " + fn)
		return Node3D.new()
	return me.call(fn) if arg == null else me.call(fn, arg)


static func finish() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://render/ornament.gdshader")
	return _mat


## A mesh drawn once by `draw(kit)` and shared under `key`.
static func mesh(key: String, draw: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		var k := Kit.new()
		draw.call(k)
		_meshes[key] = k.build()
	return _meshes[key]


static func node(key: String, draw: Callable, reach := 90.0, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = key.to_pascal_case()
	mi.mesh = mesh(key, draw)
	mi.material_override = finish()
	mi.visibility_range_end = reach
	mi.visibility_range_end_margin = 4.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## One written word on a thing (a page, a label, a sign).
static func word(text: String, height: float, color := INK, role := "body", reach := 40.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Fonts.face(role, 600)
	l.font_size = 96
	l.pixel_size = height / 96.0
	l.modulate = color
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.visibility_range_end = reach
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l


static func glow(col: Color, k := 1.0, o := {}) -> ShaderMaterial:
	return WP.glow(col, k, o)


## A small mesh with a glowing face of its own (a flame, a lit window), its material free to be dimmed.
static func ember(r: float, h: float, col: Color, k: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 10
	s.rings = 6
	mi.mesh = s
	mi.material_override = glow(col, k)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---- paper -----------------------------------------------------------------------------------------------------------

static func _sheet(k, w: float, h: float, curl: float, sway: float, ruled: int) -> void:
	var cols := 6
	var rows := 7
	var at := func(i: int, j: int) -> Vector3:
		var u := float(i) / cols - 0.5
		var v := float(j) / rows - 0.5
		# an old page never lies flat: rolled along one diagonal, one corner turned up
		var z := curl * (cos((u + v) * PI) - 0.6) + curl * 0.9 * pow(maxf(0.0, u + v - 0.55), 2.0) * 9.0
		return Vector3(u * w, v * h, z)
	for j in rows:
		for i in cols:
			var edge := i == 0 or j == 0 or i == cols - 1 or j == rows - 1
			var col := PAPER.darkened(0.11 if edge else 0.02 * ((i + j) % 2))
			k.face(at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1), col, k.SILK,
				sway * absf(float(j) / rows - 0.5), sway * absf(float(j + 1) / rows - 0.5))
	for n in ruled:
		var v := 0.36 - n * 0.095
		var left := -0.38
		var right := 0.37 - 0.23 * float((n * 7) % 3) / 2.0
		for side in [1.0, -1.0]:
			for s in 4:
				var a := lerpf(left, right, s / 4.0)
				var b := lerpf(left, right, (s + 1) / 4.0)
				var za: float = curl * (cos((a + v) * PI) - 0.6) + side * 0.006
				var zb: float = curl * (cos((b + v) * PI) - 0.6) + side * 0.006
				var q := [Vector3(a * w, v * h, za), Vector3(b * w, v * h, zb), Vector3(b * w, (v + 0.018) * h, zb), Vector3(a * w, (v + 0.018) * h, za)]
				if side < 0.0:
					q.reverse()
				k.face(q[0], q[1], q[2], q[3], SEPIA, k.SILK, sway * absf(v), sway * absf(v))


## A loose leaf of the old recipe book, hanging in the air by its middle, with the word it is about.
static func page(text := "") -> Node3D:
	var n := Node3D.new()
	n.name = "Page"
	n.add_child(node("page", func(k): _sheet(k, 0.56, 0.74, 0.07, 0.16, 8), 120.0))
	if text != "":
		for s in [0.0, PI]:
			var l := word(text, 0.30, Color("7b2f3a"), "title", 60.0)
			l.position = Vector3(0.0, 0.0, 0.045 if s == 0.0 else -0.012)
			l.rotation.y = s
			n.add_child(l)
	return n


static func letter() -> Node3D:
	return node("letter", func(k):
		k.block(Vector3.ZERO, Vector3(0.34, 0.22, 0.012), PAPER)
		for s in [-1.0, 1.0]:
			k.beam(Vector3(s * 0.165, 0.105, 0.009), Vector3(0, -0.012, 0.012), 0.007, SEPIA)
		k.bead(Vector3(0, -0.012, 0.012), 0.032, 0.016, Color("b23a48")), 90.0)


## The slip of paper that hangs by somebody with a word for a passing witch: folded once, a red thread, a seal with two
## ribbon ends.
static func slip() -> Node3D:
	return node("slip", func(k):
		var fold := 0.050
		var red := Color("c23f45")
		k.face(Vector3(-0.088, 0.125, fold), Vector3(0, 0.135, 0), Vector3(0, -0.135, 0), Vector3(-0.088, -0.145, fold), PAPER, k.SILK, 0.0, 0.10)
		k.face(Vector3(0, 0.135, 0), Vector3(0.088, 0.125, fold), Vector3(0.088, -0.145, fold), Vector3(0, -0.135, 0), PAPER.darkened(0.10), k.SILK, 0.0, 0.10)
		for s in [-1.0, 1.0]:
			for i in 4:
				var y := 0.088 - i * 0.036
				var end := 0.074 - 0.016 * ((i + int(s > 0.0)) % 3)
				var q := [Vector3(s * 0.016, y, 0.012), Vector3(s * end, y - 0.002, 0.004 + fold * end / 0.088), Vector3(s * end, y - 0.011, 0.004 + fold * end / 0.088), Vector3(s * 0.016, y - 0.009, 0.012)]
				if s < 0.0:
					q.reverse()
				k.face(q[0], q[1], q[2], q[3], SEPIA, k.SILK, 0.04, 0.04)
		k.face(Vector3(-0.090, 0.132, fold + 0.002), Vector3(0, 0.142, 0.003), Vector3(0, 0.130, 0.003), Vector3(-0.090, 0.120, fold + 0.002), k.GILT)
		k.face(Vector3(0, 0.142, 0.003), Vector3(0.090, 0.132, fold + 0.002), Vector3(0.090, 0.120, fold + 0.002), Vector3(0, 0.130, 0.003), k.GILT)
		for s in [-1.0, 1.0]:
			k.face(Vector3(s * 0.004 - 0.011, -0.080, 0.030), Vector3(s * 0.004 + 0.011, -0.080, 0.030), Vector3(s * 0.034 + 0.011, -0.225 + 0.02 * s, 0.045), Vector3(s * 0.034 - 0.011, -0.215 + 0.02 * s, 0.045), red.darkened(0.08 if s < 0.0 else 0.0), k.SILK, 0.06, 0.30)
		k.lathe(Vector3(0, -0.075, 0.022), PackedVector2Array([Vector2(0.034, 0), Vector2(0.031, 0.013), Vector2(0.018, 0.012), Vector2(0.002, 0.017)]), red, 9, k.BASE, Basis(R, PI * 0.5))
		k.cord(PackedVector3Array([Vector3(0, 0.135, 0), Vector3(0.012, 0.21, 0.0), Vector3(-0.008, 0.30, 0.0)]), 0.0040, red), 70.0, false)


# ---- 1: the recipe book ----------------------------------------------------------------------------------------------

static func _cloth_table(k, w: float, dep: float, h: float, cloth: Color) -> void:
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			k.beam(Vector3(x * w * 0.42, 0, z * dep * 0.40), Vector3(-x * w * 0.10, h, z * dep * 0.40), 0.045, BEAM, WOOD)
	k.block(Vector3(0, h, 0), Vector3(w, 0.035, dep), BEAM, Basis.IDENTITY, WOOD)
	k.block(Vector3(0, h + 0.021, 0), Vector3(w * 0.74, 0.008, dep + 0.02), cloth)
	for s in [-1.0, 1.0]:
		for i in 6:
			var x0 := w * 0.74 * (i / 6.0 - 0.5)
			var x1 := w * 0.74 * ((i + 1) / 6.0 - 0.5)
			var z: float = s * (dep * 0.5 + 0.012)
			var y1 := h - 0.20 - (0.045 if i % 2 else 0.0)
			var q := [Vector3(x0, h + 0.02, z), Vector3(x1, h + 0.02, z), Vector3(x1, y1, z), Vector3(x0, y1, z)]
			if s > 0.0:
				q.reverse()
			k.face(q[0], q[1], q[2], q[3], cloth.darkened(0.07 * (i % 2)), k.SILK, 0.0 if s < 0.0 else 0.05, 0.05 if s < 0.0 else 0.0)


static func _loaf(k, p: Vector3, s: float, yaw: float, col := CRUST) -> void:
	var b := Basis(U, yaw)
	k.lathe(p, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.105, 0.0), Vector2(0.125, 0.045), Vector2(0.098, 0.105), Vector2(0.05, 0.128), Vector2(0.002, 0.133)]),
		col, 10, k.BASE, b.scaled_local(Vector3(s * 1.45, s, s)))
	for i in 3:
		var x := (i - 1) * 0.075 * s
		k.beam(p + b * Vector3(x - 0.02 * s, 0.121 * s, -0.052 * s), p + b * Vector3(x + 0.02 * s, 0.121 * s, 0.052 * s), 0.017 * s, Color("f3cf8f"))


## Lucie's folding table: the cover of a book with nothing in it, a stone on it in case that goes too.
static func cover_table() -> Node3D:
	return node("cover_table", func(k):
		_cloth_table(k, 0.98, 0.62, 0.74, Color("e8b7a4"))
		var y := 0.775
		k.block(Vector3(-0.17, y, 0), Vector3(0.31, 0.02, 0.40), Color("7c3540"), Basis(F, 0.10))
		k.block(Vector3(0.17, y, 0), Vector3(0.31, 0.02, 0.40), Color("7c3540"), Basis(F, -0.10))
		k.block(Vector3(0, y - 0.004, 0), Vector3(0.05, 0.022, 0.41), Color("5e2833"))
		for s in [-1.0, 1.0]:
			k.block(Vector3(s * 0.17, y + 0.013, 0), Vector3(0.27, 0.006, 0.35), Color("f0d9ac"), Basis(F, -s * 0.10))
			for z in [-1.0, 1.0]:
				k.bead(Vector3(s * 0.30, y + 0.034, z * 0.17), 0.018, 0.014, k.GILT, k.BRASS)
		k.lathe(Vector3(0.13, y + 0.012, 0.03), PackedVector2Array([Vector2(0.002, 0), Vector2(0.07, 0.004), Vector2(0.078, 0.03), Vector2(0.045, 0.058), Vector2(0.002, 0.064)]), k.STONE.darkened(0.25), 8, ROCK)
		k.lathe(Vector3(-0.37, y - 0.01, -0.17), PackedVector2Array([Vector2(0.05, 0), Vector2(0.06, 0.09), Vector2(0.045, 0.12), Vector2(0.05, 0.13), Vector2(0.004, 0.128)]), Color("6f93a8"), 10)
		k.cord(PackedVector3Array([Vector3(-0.37, y + 0.1, -0.17), Vector3(-0.35, y + 0.27, -0.15), Vector3(-0.29, y + 0.33, -0.12)]), 0.006, k.LEAF, k.GREEN)
		k.bead(Vector3(-0.29, y + 0.34, -0.12), 0.034, 0.026, Color("f7e39a")))


## A clay field oven, a night's ash still warm in its mouth.
static func field_oven() -> Node3D:
	var n := node("field_oven", func(k):
		for i in 9:
			var d: Vector3 = k.radial(TAU * i / 9.0 + 0.2)
			k.block(d * 0.55 + U * 0.10, Vector3(0.40, 0.30, 0.26), k.STONE.darkened(0.18 + 0.06 * (i % 3)), Basis(U, TAU * i / 9.0 + 0.2), ROCK)
		k.lathe(U * 0.20, PackedVector2Array([Vector2(0.60, 0.0), Vector2(0.62, 0.14), Vector2(0.52, 0.42), Vector2(0.31, 0.60), Vector2(0.12, 0.655), Vector2(0.002, 0.66)]), Color("cf8a62"), 14)
		k.lathe(Vector3(0, 0.80, -0.22), PackedVector2Array([Vector2(0.10, 0), Vector2(0.085, 0.26), Vector2(0.115, 0.28), Vector2(0.08, 0.30)]), Color("a9674a"), 9)
		for i in 7:
			var a := PI * i / 6.0
			k.block(Vector3(cos(a) * 0.235, 0.27 + sin(a) * 0.235, 0.585 - 0.07 * sin(a)), Vector3(0.13, 0.10, 0.12), Color("9b5b44"), Basis(F, a + PI * 0.5))
		# the dark of the mouth lies on the clay, inside the arch
		var mouth := [0.205, 0.27, 0.34, 0.41, 0.456].map(func(y): return [-1.0, 0.0, 1.0].map(func(s):
			var x: float = s * sqrt(0.036 - pow(maxf(0.0, y - 0.27), 2.0))
			return Vector3(x, y, sqrt(pow(remap(minf(y, 0.34), 0.20, 0.34, 0.60, 0.62) - maxf(0.0, y - 0.34) * 0.357 + 0.012, 2.0) - x * x))))
		for h in 4:
			for s in 2:
				k.face(mouth[h][s], mouth[h][s + 1], mouth[h + 1][s + 1], mouth[h + 1][s], Color("2c1c22"))
		# the soot of a good many mornings licks up from the mouth in three washes, each narrower and darker
		var dome := PackedVector2Array([Vector2(0.52, 0.556), Vector2(0.60, 0.527), Vector2(0.68, 0.450), Vector2(0.75, 0.368),
			Vector2(0.81, 0.275), Vector2(0.845, 0.155)])   # height, radius
		for j in 3:
			var top := 5 - j
			var rows := []
			for h in top + 1:
				var f := float(h) / top
				var w: float = [0.200, 0.145, 0.085][j] * (1.0 - pow(f, 1.7)) * (1.0 + 0.10 * sin(h * 2.4 + j)) + 0.004
				var r := dome[h].y + 0.016 + 0.004 * j
				rows.append([-1.0, 0.0, 1.0].map(func(s):
					var x: float = 0.035 * f * sin(1.3 + j * 0.8) + w * s
					return Vector3(x, dome[h].x, sqrt(r * r - x * x))))
			for h in top:
				for s in 2:
					k.face(rows[h][s], rows[h][s + 1], rows[h + 1][s + 1], rows[h + 1][s], Color("cf8a62").lerp(Color("5d382f"), [0.28, 0.55, 0.85][j]))
		for i in 6:
			var row := 0 if i < 3 else 1 if i < 5 else 2
			var at := Vector3(-0.98 + 0.125 * (i - [0, 3, 5][row]) + 0.062 * row, 0.055 + 0.108 * row, 0.02 * sin(i * 3.0))
			k.cord(PackedVector3Array([at - F * 0.24, at + F * 0.24]), 0.060, Color("9a7350").lightened(0.06 * (i % 3)), WOOD, 7)
			for s in [-1.0, 1.0]:
				k.lathe(at + F * s * 0.241, PackedVector2Array([Vector2(0.002, 0.0), Vector2(0.052, 0.0)]), Color("e3c08c"), 7, k.BASE, Basis(R, s * PI * 0.5))
		k.beam(Vector3(0.62, 0.03, 0.55), Vector3(0.86, 1.15, 0.12), 0.035, BEAM, WOOD)
		k.block(Vector3(0.60, 0.07, 0.60), Vector3(0.20, 0.02, 0.26), BEAM, Basis(U, 0.5), WOOD))
	var e := ember(0.13, 0.07, Color("#ff8a3a"), 1.5)
	e.position = Vector3(0, 0.29, 0.50)
	n.add_child(e)
	return n


## The table on the knoll afterwards: a cloth, a card, today's loaf under a napkin (node "Goods").
static func bread_table() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("bread_table", func(k):
		_cloth_table(k, 1.12, 0.66, 0.74, Color("9fc1d8"))
		k.lathe(Vector3(0.0, 0.765, 0.0), PackedVector2Array([Vector2(0.002, 0), Vector2(0.24, 0.0), Vector2(0.27, 0.035), Vector2(0.25, 0.04), Vector2(0.002, 0.012)]), Color("c79a5e"), 14)
		var tilt := Basis(U, -0.18) * Basis(R, -0.30)
		k.block(Vector3(0.40, 0.785, 0.10), Vector3(0.26, 0.03, 0.09), BEAM, Basis(U, -0.18), WOOD)
		k.block(Vector3(0.40, 0.875, 0.085), Vector3(0.25, 0.17, 0.012), PAPER, tilt)
		for i in 3:
			k.block(Vector3(0.40, 0.875, 0.085) + tilt * Vector3(-0.012 * i, 0.042 - 0.034 * i, 0.007), Vector3(0.17 - 0.04 * (i % 2), 0.010, 0.002), INK, tilt)
		k.lathe(Vector3(-0.40, 0.765, -0.14), PackedVector2Array([Vector2(0.05, 0), Vector2(0.06, 0.09), Vector2(0.045, 0.12), Vector2(0.004, 0.118)]), Color("d98d7a"), 10)
		k.flowers(Vector3(-0.40, 0.86, -0.14), 0.62, 5, Color("f7d774"))))
	var g := Node3D.new()
	g.name = "Goods"
	g.add_child(node("bread_loaf", func(k):
		_loaf(k, Vector3(0, 0.785, 0), 1.25, 0.35)
		k.face(Vector3(-0.23, 0.80, 0.14), Vector3(0.21, 0.80, 0.21), Vector3(0.19, 0.80, 0.30), Vector3(-0.24, 0.80, 0.24), Color("f6efe0")), 60.0))
	n.add_child(g)
	return n


## A loaf as it comes along: 0 pale dough, 1 golden, 2 burnt.
static func loaf(kind := 1) -> Node3D:
	return node("loaf_%d" % kind, func(k):
		_loaf(k, Vector3.ZERO, [0.98, 1.18, 1.10][kind], PI * 0.5, [Color("f1dfba"), Color("d98d3a"), Color("3a2622")][kind]), 70.0)


# ---- 3: the song -----------------------------------------------------------------------------------------------------

## A note of a tune, hanging in the air: three sweeps of light round an opening, small bells on them, a glow that gathers
## at the rim. It faces along -z.
static func note_ring() -> Node3D:
	var n := Node3D.new()
	n.name = "NoteRing"
	var line := MeshInstance3D.new()
	line.mesh = mesh("note_ring", func(k):
		for i in 3:
			var path := PackedVector3Array()
			for j in 17:
				var t := j / 16.0
				var a := TAU * i / 3.0 + t * 2.35
				path.append(Vector3(cos(a), sin(a), 0) * lerpf(2.35, 2.85, t) + Vector3(0, 0, 0.35 * sin(t * PI)))
			for j in 16:
				k.cord(PackedVector3Array([path[j], path[j + 1]]), 0.11 * sin((j + 0.5) / 16.0 * PI) + 0.018, Color.WHITE, k.BASE, 5)
			var b := TAU * i / 3.0 + 2.5
			k.bead(Vector3(cos(b), sin(b), 0) * 2.9, 0.19, 0.25, Color.WHITE))
	line.material_override = glow(Color("#ffae2e"), 1.0)
	var halo := MeshInstance3D.new()
	if not _meshes.has("note_halo"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rim := [[1.5, 0.0], [2.25, 0.16], [2.6, 0.62], [2.95, 0.20], [3.9, 0.0]]
		for i in 40:
			for j in rim.size():
				st.set_color(Color.WHITE * rim[j][1])
				st.add_vertex(Vector3(cos(TAU * i / 40.0), sin(TAU * i / 40.0), 0) * rim[j][0])
		for i in 40:
			for j in rim.size() - 1:
				var p: int = i * rim.size() + j
				var q: int = ((i + 1) % 40) * rim.size() + j
				for v in [p, q, p + 1, p + 1, q, q + 1]:
					st.add_index(v)
		_meshes["note_halo"] = st.commit()
	halo.mesh = _meshes["note_halo"]
	halo.material_override = TrialSculpt.glow_material(Color("#ffb545"), 1.0, {"additive": true, "vertex_color": true})
	for m in [line, halo]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(m)
	return n


## How loud a note looks: 1 = the next one, wide open and bright; near 0 = one that waits, small and thin.
static func set_note(n: Node3D, k: float) -> void:
	var line := n.get_child(0) as MeshInstance3D
	var halo := n.get_child(1) as MeshInstance3D
	line.scale = Vector3.ONE * lerpf(0.40, 1.0, k)
	halo.scale = line.scale
	WP.set_glow(line.material_override, lerpf(1.05, 2.1, k))
	TrialSculpt.set_glow(halo.material_override, lerpf(0.22, 1.0, k))


# ---- 2: the lanterns -------------------------------------------------------------------------------------------------

## A lantern of oiled paper on a wooden hoop, hanging from its ring (origin at the ring). set_flame() is its light.
static func lantern() -> Node3D:
	var n := Node3D.new()
	n.name = "Lantern"
	n.add_child(node("lantern_frame", func(k):
		k.hoop(Vector3(0, 0.0, 0), 0.035, 0.007, k.IRON, Basis(R, PI * 0.5), 10)
		k.cord(PackedVector3Array([Vector3(-0.10, -0.12, 0), Vector3(-0.055, -0.045, 0), Vector3(0, -0.03, 0), Vector3(0.055, -0.045, 0), Vector3(0.10, -0.12, 0)]), 0.007, k.IRON)
		for h in [-0.12, -0.475]:
			k.lathe(Vector3(0, h, 0), PackedVector2Array([Vector2(0.004, -0.016), Vector2(0.115, -0.016), Vector2(0.122, 0.0), Vector2(0.115, 0.016), Vector2(0.004, 0.016)]), BEAM, 12, WOOD)
		for i in 8:
			var a := TAU * i / 8.0
			var path := PackedVector3Array()
			for j in 7:
				var t := j / 6.0
				path.append(k.radial(a) * (0.112 + 0.072 * sin(t * PI)) + U * lerpf(-0.465, -0.13, t))
			k.cord(path, 0.0045, k.DARK, k.BASE, 4)
		k.bead(Vector3(0, -0.525, 0), 0.02, 0.03, k.GILT, k.BRASS)
		for i in 3:
			k.cord(PackedVector3Array([Vector3(0, -0.54, 0), Vector3(0.012 * (i - 1), -0.60, 0.006), Vector3(0.02 * (i - 1), -0.67, 0.0)]), 0.0045, Color("c25a5a"), k.BASE, 4), 110.0))
	var paper := MeshInstance3D.new()
	paper.name = "Paper"
	paper.mesh = mesh("lantern_paper", func(k):
		var prof := PackedVector2Array()
		for j in 9:
			var t := j / 8.0
			prof.append(Vector2(0.105 + 0.070 * sin(t * PI) - 0.004 * (j % 2), lerpf(-0.465, -0.13, t)))
		k.lathe(Vector3.ZERO, prof, Color.WHITE, 16))
	paper.material_override = glow(Color("#ff9d45"), 1.0)
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paper.visibility_range_end = 260.0
	n.add_child(paper)
	return n


## 0 = out (grey paper), 1 = burning steadily; `t` is its own clock.
static func set_flame(n: Node3D, f: float, t: float) -> void:
	var paper := n.get_node_or_null("Paper") as MeshInstance3D
	if paper == null:
		return
	var m := paper.material_override as ShaderMaterial
	var flick := 1.0 + (0.05 + 0.30 * (1.0 - f)) * sin(t * 11.0) * sin(t * 7.3 + 1.0)
	m.set_shader_parameter("col", Color("#8d7a68").lerp(Color("#ff9d45"), smoothstep(0.0, 0.25, f)))
	m.set_shader_parameter("k", lerpf(0.55, 1.55, f) * flick)


## Old Hank's boat: the sculpted skiff, himself on the thwart with his back to the bow (+z), two oars ("OarL", "OarR"), a
## lantern on the stem.
static func home_boat(rower := true) -> Node3D:
	var n := Node3D.new()
	var hull := TrialSculpt.make("rowboat")
	if hull:
		n.add_child(hull)
	if rower:
		n.add_child(node("old_hank", func(k):
			var oil := Color("d9a441")
			k.lathe(Vector3(0, 0.36, 0.10), PackedVector2Array([Vector2(0.004, 0), Vector2(0.25, 0.0), Vector2(0.27, 0.14), Vector2(0.23, 0.42), Vector2(0.20, 0.60), Vector2(0.10, 0.68), Vector2(0.004, 0.70)]), oil, 14, k.BASE, Basis(R, -0.16))
			k.lathe(Vector3(0, 1.05, 0.0), PackedVector2Array([Vector2(0.004, 0), Vector2(0.085, 0.03), Vector2(0.105, 0.12), Vector2(0.085, 0.21), Vector2(0.004, 0.24)]), Color("e6b48e"), 12)
			for i in 5:
				k.bead(Vector3(-0.07 + i * 0.035, 1.075 - 0.02 * absf(i - 2.0), -0.075), 0.035, 0.05, Color("eee6dc"))
			k.lathe(Vector3(0, 1.20, 0.01), PackedVector2Array([Vector2(0.21, -0.035), Vector2(0.125, 0.01), Vector2(0.115, 0.09), Vector2(0.06, 0.13), Vector2(0.004, 0.135)]), oil.darkened(0.12), 14)
			for s in [-1.0, 1.0]:
				k.cord(PackedVector3Array([Vector3(s * 0.20, 0.92, 0.05), Vector3(s * 0.34, 0.70, -0.12), Vector3(s * 0.40, 0.66, -0.36)]), 0.062, oil, k.BASE, 6)
				k.bead(Vector3(s * 0.40, 0.66, -0.40), 0.055, 0.06, Color("e6b48e"))
				k.cord(PackedVector3Array([Vector3(s * 0.12, 0.42, 0.0), Vector3(s * 0.15, 0.50, -0.34), Vector3(s * 0.15, 0.18, -0.62)]), 0.075, Color("5a6a86"), k.BASE, 6), 160.0))
	for s in [-1.0, 1.0]:
		var oar := node("oar", func(k):
			k.beam(Vector3(-0.55, 0, 0), Vector3(1.75, 0, 0), 0.045, BEAM.lightened(0.2), WOOD)
			k.block(Vector3(2.02, 0, 0), Vector3(0.62, 0.022, 0.15), BEAM.lightened(0.28), Basis.IDENTITY, WOOD), 160.0)
		oar.name = "OarR" if s > 0.0 else "OarL"
		oar.position = Vector3(s * 0.92, 0.70, -0.38)
		oar.rotation.y = 0.0 if s > 0.0 else PI
		n.add_child(oar)
	var l := lantern()
	l.position = Vector3(0, 1.35, 1.95)
	set_flame(l, 0.12, 0.0)
	n.add_child(l)
	set_oars(n, 0.0, 0.0)
	return n


## t = where in the stroke (0-1), k = how hard he pulls (0: the oars rest, blades up).
static func set_oars(n: Node3D, t: float, k: float) -> void:
	var swing := 0.52 * sin(t * TAU) * k
	var dip := lerpf(0.16, -0.22 - 0.16 * cos(t * TAU), k)
	for s in [-1.0, 1.0]:
		var oar := n.get_node_or_null("OarR" if s > 0.0 else "OarL") as Node3D
		if oar:
			oar.rotation = Vector3(0.0, (0.0 if s > 0.0 else PI) + swing * s, dip)


## An iron crook with its lantern, for a post or a slope.
static func crook() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("crook", func(k):
		k.beam(Vector3(0, -0.35, 0), Vector3(0, 1.72, 0), 0.042, k.IRON)
		var path := PackedVector3Array()
		for i in 9:
			var a := PI * i / 8.0
			path.append(Vector3(0.19 - cos(a) * 0.19, 1.72 + sin(a) * 0.23, 0))
		k.cord(path, 0.019, k.IRON)
		k.hoop(Vector3(0.38, 1.695, 0), 0.03, 0.009, k.IRON, Basis(R, PI * 0.5), 8)
		k.lathe(Vector3(0, -0.02, 0), PackedVector2Array([Vector2(0.10, 0), Vector2(0.085, 0.04), Vector2(0.03, 0.06)]), k.IRON, 8)
		k.leaf(Vector3(0.01, 1.05, 0), Vector3(0.16, 0.12, 0), 0.045, k.IRON.lightened(0.1))
		k.leaf(Vector3(-0.01, 0.80, 0), Vector3(-0.14, 0.12, 0), 0.04, k.IRON.lightened(0.1)), 160.0))
	var l := lantern()
	l.position = Vector3(0.38, 1.67, 0)
	n.add_child(l)
	return n


## Quint's stand by the well: a trestle with a row of pegs, where the lanterns wait for dusk.
static func lantern_stand() -> Node3D:
	var n := Node3D.new()
	n.add_child(node("lantern_stand", func(k):
		for x in [-1.05, 1.05]:
			for z in [-1.0, 1.0]:
				k.beam(Vector3(x, 0, z * 0.34), Vector3(x, 1.52, 0), 0.06, BEAM, WOOD)
			k.beam(Vector3(x, 0.45, -0.24), Vector3(x, 0.45, 0.24), 0.045, BEAM, WOOD)
		k.beam(Vector3(-1.2, 1.52, 0), Vector3(1.2, 1.52, 0), 0.075, BEAM, WOOD)
		for i in 6:
			k.beam(Vector3(-0.88 + i * 0.352, 1.50, 0), Vector3(-0.88 + i * 0.352, 1.47, 0.12), 0.018, k.IRON)
		k.lathe(Vector3(0.66, 0, 0.55), PackedVector2Array([Vector2(0.004, 0), Vector2(0.16, 0), Vector2(0.18, 0.28), Vector2(0.15, 0.30), Vector2(0.004, 0.27)]), Color("8f5f42"), 10, WOOD)
		k.block(Vector3(0.66, 0.31, 0.55), Vector3(0.20, 0.03, 0.13), Color("5f7f93"), Basis(U, 0.4))))
	var row := Node3D.new()
	row.name = "Row"
	for i in 6:
		var l := lantern()
		l.name = "Lantern%d" % i
		l.position = Vector3(-0.88 + i * 0.352, 1.46, 0.12)
		l.scale = Vector3.ONE * 0.9
		set_flame(l, 0.0, 0.0)
		row.add_child(l)
	n.add_child(row)
	return n
