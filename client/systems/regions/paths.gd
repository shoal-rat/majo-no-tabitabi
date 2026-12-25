extends RefCounted
## What stands along the footpaths (data/map/trails.json, systems/world/trails.gd): a finger post where paths part, stone
## steps where they climb. Built once on a worker thread by regions.gd, by the same calls as a place. The posts of one square
## of the country are one draw, their boards another; the steps are sown in cells and drawn near her only. The words on the
## boards are a few labels that move to the posts she is close to.
##
##   nearest_post(x, z) -> int, posts: [{x, z, boards: [[place, yaw, paces], …]}]   a place is a region, a site or lm.<landmark>

const Kit := preload("res://systems/world/wonder_mesh.gd")
const Forms := preload("res://systems/regions/forms.gd")
const U := Vector3.UP
const STEEP := 0.42             # rise over run from which a path has steps
const RISE := 0.19              # m from step to step
const CELL := 80.0
const SQUARE := 320.0           # m: the posts within one are one draw
const SEEN := 115.0             # m steps are drawn
const READ := 26.0              # m from which a board has its words
const TOP := 2.16               # m: the highest board, the next ones lower by GAP
const GAP := 0.32
const LABELS := 16              # two posts of four boards, both sides

var id := "paths"
var sys
var W
var root: Node3D
var posts: Array = []
var steps := 0
var _made: Array = []           # [name, MultiMesh, far (m, 0 = always), shadow]
var _heights := PackedFloat32Array()
var _labels: Array = []
var _shown: Array = [-1, -1]
var _t := 0.0


func adopt(regions) -> void:
	sys = regions
	W = regions.W
	root = Node3D.new()
	root.name = id
	regions.root.add_child(root)


func build(_near: bool) -> void:
	_made = []
	var T = W._mp.trails if W and W._mp else null
	if T == null:
		return
	posts = T.posts
	_posts()
	_steps(T)


# ---- the posts -------------------------------------------------------------------------------------------------------
func _posts() -> void:
	if posts.is_empty():
		return
	var poles := {}
	var boards := {}
	_heights.resize(posts.size())
	for i in posts.size():
		var p: Dictionary = posts[i]
		var y: float = W.height_at(p.x, p.z)
		_heights[i] = y
		var lean := Basis(Vector3(sin(i * 2.1), 0, cos(i * 2.1)).normalized(), 0.02 + 0.03 * fposmod(i * 0.618, 1.0))
		var key := Vector2i(floori(p.x / SQUARE), floori(p.z / SQUARE))
		if not poles.has(key):
			poles[key] = PackedFloat32Array()
			boards[key] = PackedFloat32Array()
		poles[key].append_array(sys.Place.row_of(Transform3D(lean * Basis(U, _free_side(p.boards)), Vector3(p.x, y, p.z))))
		for j in p.boards.size():
			boards[key].append_array(sys.Place.row_of(_board(i, j)))
	var k = Kit.new()
	k.rng.seed = 4
	k.limb(-U * 0.5, Vector3(0.01, 1.2, 0.01), Vector3(0.0, 2.42, 0.0), 0.085, 0.066, 8, Forms.OAK.lightened(0.10))
	k.lathe(U * 2.40, PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.185, 0.03), Vector2(0.09, 0.13), Vector2(0.004, 0.19)]), Color("5f7f86"), 8, Forms.WORN)
	for i in 6:                                              # stones wedged round its foot
		var a := TAU * i / 6.0
		Forms.crag(k, Vector3(cos(a), 0.0, sin(a)) * 0.21 + U * 0.03, Vector3(0.13, 0.10, 0.10), a, Forms.SLATE_STONE.lightened(0.05 * (i % 3)), i, -1000.0, 1)
	k.beam(U * 2.28, Vector3(0.0, 2.30, 0.34), 0.030, Forms.IRON)
	k.beam(Vector3(0, 2.10, 0.0), Vector3(0.0, 2.28, 0.22), 0.020, Forms.IRON)
	k.lamp(Vector3(0.0, 2.06, 0.34), 0.62)
	var post: ArrayMesh = k.build()
	k = Kit.new()
	var wood: Color = Forms.PALE_WOOD.lightened(0.10)
	k.block(Vector3(0, 0, 0.62), Vector3(0.045, 0.235, 1.10), wood, Basis(), Forms.WOOD)
	k.block(Vector3(0, 0, 1.17), Vector3(0.045, 0.166, 0.166), wood, Basis(Vector3.RIGHT, PI * 0.25), Forms.WOOD)
	for z in [0.09, 0.16]:
		k.bead(Vector3(0.030, 0.0, z), 0.012, 0.012, Forms.IRON, 4)
		k.bead(Vector3(-0.030, 0.0, z), 0.012, 0.012, Forms.IRON, 4)
	var board: ArrayMesh = k.build()
	for key: Vector2i in poles:
		_many("posts %d %d" % [key.x, key.y], post, poles[key], 0.0, true)
		_many("boards %d %d" % [key.x, key.y], board, boards[key], 0.0, true)


## The way that is farthest from what the boards point at: there hangs the lantern, and hides none of them.
static func _free_side(boards_: Array) -> float:
	var out := 0.0
	var most := -1.0
	for i in 24:
		var a := TAU * i / 24.0
		var near := PI
		for b: Array in boards_:
			near = minf(near, absf(angle_difference(a, float(b[1]))))
		if near > most:
			most = near
			out = a
	return out


## Board j of post i: its +z runs the way it points.
func _board(i: int, j: int) -> Transform3D:
	var p: Dictionary = posts[i]
	var yaw := float(p.boards[j][1])
	return Transform3D(Basis(U, yaw) * Basis(Vector3.BACK, 0.03 * sin(i * 3.0 + j * 2.0)) * Basis(Vector3.RIGHT, 0.035 * sin(i * 1.3 + j * 1.9)), Vector3(p.x, _heights[i] + TOP - GAP * j, p.z))


# ---- the steps -------------------------------------------------------------------------------------------------------
func _steps(T) -> void:
	var cells := {}
	var paddies = W._mp.cut_of("sky_stair")                   # there the path runs on a dam (places/sky_stair.gd)
	steps = 0
	for l: Dictionary in T.lines:
		if l.over:
			continue
		var pts: PackedVector2Array = l.pts
		var last := INF                                      # height of the last step laid
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			var d := (b - a).normalized()
			var n := maxi(1, int(a.distance_to(b) / 0.10))
			for q in n:
				var p := a.lerp(b, float(q) / n)
				if paddies and paddies.w_at(p.x, p.y) > 0.06:
					continue
				var y: float = W.height_at(p.x, p.y)
				var up: float = W.height_at(p.x + d.x * 0.9, p.y + d.y * 0.9)
				var down: float = W.height_at(p.x - d.x * 0.9, p.y - d.y * 0.9)
				if absf(up - down) / 1.8 < STEEP or absf(y - last) < RISE:
					continue
				last = y
				var out := Vector3(d.x, 0, d.y) * (-1.0 if up > down else 1.0)      # it juts out downhill
				var h := hash(Vector2i(int(p.x * 7.0), int(p.y * 7.0)))
				var yaw := atan2(d.x, d.y) + 0.10 * sin(h * 0.013) + PI * (h & 1)
				var wide := 0.92 + 0.16 * sin(h * 0.0071)
				var xf := Transform3D(Basis(U, yaw).scaled_local(Vector3(wide, 1.0, 1.0)), Vector3(p.x, y - 0.045, p.y) + out * 0.10)
				var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
				if not cells.has(key):
					cells[key] = PackedFloat32Array()
				cells[key].append_array(sys.Place.row_of(xf))
				steps += 1
	var k = Kit.new()
	Forms.tread(k, Vector3(0.80, 0.12, 0.29), Forms.SLATE_STONE.lightened(0.06), 77)
	var slab: ArrayMesh = k.build()
	for key: Vector2i in cells:
		_many("steps %d %d" % [key.x, key.y], slab, cells[key], SEEN, false)


func _many(name_: String, mesh: Mesh, rows: PackedFloat32Array, far: float, shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = rows.size() / 12
	mm.buffer = rows
	_made.append([name_, mm, far, shadow])


# ---- on the main thread ----------------------------------------------------------------------------------------------
func attach(_near: bool) -> void:
	for m: Array in _made:
		var mi := MultiMeshInstance3D.new()
		mi.name = m[0]
		mi.multimesh = m[1]
		mi.material_override = sys.Place.paint()
		mi.visibility_range_end = m[2]
		if m[2] > 0.0:
			mi.visibility_range_end_margin = 10.0
		if not m[3]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_made = []
	if posts.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "solid"
	var pole := CylinderShape3D.new()
	pole.radius = 0.12
	pole.height = 2.6
	for i in posts.size():
		var cs := CollisionShape3D.new()
		cs.shape = pole
		cs.position = Vector3(posts[i].x, _heights[i] + 1.2, posts[i].z)
		body.add_child(cs)
	root.add_child(body)
	for i in LABELS:
		var n := Label3D.new()
		n.font = preload("res://ui/theme/mv_fonts.gd").display(600, 0.04, 60)
		n.font_size = 60
		n.pixel_size = 0.00172
		n.modulate = Color("2c1c1e")
		n.outline_size = 0
		n.double_sided = false
		n.visible = false
		root.add_child(n)
		_labels.append(n)


func nearest_post(x: float, z: float, but := -1) -> int:
	var best := -1
	var least := READ
	for i in posts.size():
		var d := Vector2(posts[i].x - x, posts[i].z - z).length()
		if d < least and i != but:
			least = d
			best = i
	return best


## Every half second: the two nearest posts get their words.
func tick(dt: float, her: Vector3) -> void:
	_t -= dt
	if _t > 0.0 or _labels.is_empty():
		return
	_t = 0.5
	var one := nearest_post(her.x, her.z)
	var two := nearest_post(her.x, her.z, one) if one >= 0 else -1
	if one == _shown[1] or two == _shown[0]:                 # each keeps its labels while it stays near
		var o := one
		one = two
		two = o
	for s in 2:
		var i: int = [one, two][s]
		if _shown[s] == i:
			continue
		_shown[s] = i
		for j in LABELS / 4:
			for side in 2:
				var n: Label3D = _labels[s * LABELS / 2 + j * 2 + side]
				n.visible = i >= 0 and j < posts[i].boards.size()
				if not n.visible:
					continue
				var b: Array = posts[i].boards[j]
				n.text = words(b)
				var face := Basis(Vector3(0, 0, -1), U, Vector3(1, 0, 0)) if side == 0 else Basis(Vector3(0, 0, 1), U, Vector3(-1, 0, 0))
				var x := 0.0245 if side == 0 else -0.0245
				n.transform = _board(i, j) * Transform3D(face, Vector3(x, 0.0, 0.64))


## "听雨桥 · 八百步"
static func words(board: Array) -> String:
	var to := str(board[0])
	var key := "gameplay.wilds.lm." + to.trim_prefix("lm.") if to.begins_with("lm.") else "regions.name." + to
	var n := int(board[2])
	n = roundi(n / 10.0) * 10 if n < 100 else (roundi(n / 50.0) * 50 if n < 500 else roundi(n / 100.0) * 100)
	return G.t("regions.sign.board", {"place": G.t(key), "n": _numeral(n)})


## A number as it would be carved: 1200 → 一千二百 where the language has such digits, else 1200.
static func _numeral(n: int) -> String:
	var d := G.t("regions.sign.digits")
	if d.length() != 13 or n <= 0 or n > 9999:
		return str(n)
	var out := ""
	var gap := false
	for q in [[1000, 12], [100, 11], [10, 10], [1, -1]]:
		var v: int = n / int(q[0]) % 10
		if v == 0:
			gap = out != ""
			continue
		if gap and n % (int(q[0]) * 10) != 0:
			out += d[0]
		gap = false
		out += d[v] + (d[q[1]] if int(q[1]) >= 0 else "")
	return out
