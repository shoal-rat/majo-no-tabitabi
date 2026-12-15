extends RefCounted
## Surveyed routes use the live height grid. All dimensions below are metres.
## Mesh origins stay close to the camera for the moving parts and cloth.
const M = preload("res://systems/world/atelier_mesh.gd")
const Rock = preload("res://systems/world/sea_stacks.gd")
const Posts = preload("res://systems/windbells/posts.gd")
const U := Vector3.UP
const TIMBER := Color("754335")
const PALE := Color("f6dcad")
const GOLD := Color("ffb340")
const CLOTH := Color("da4132")
const JADE := Color("177973")
const SNOW := Color("effafe")
const SLATE := Color("728397")
const ISLAND := Vector3(-120, 0, 866)
const SIGN := Vector3(1825, 0, -49)
var W
var density := 1.0
var root: Node3D
var lake_root: Node3D
var mill_blades := []
var mill_power := 0.0
var mill_open := false
var flag: MeshInstance3D
var shepherd := Vector3.ZERO
var lowered := 0.0
var pointing := false
var veil: MeshInstance3D
var clearing := 0.0
var clear_sea := false
var spindrift: MeshInstance3D
var whiteout: MeshInstance3D
var snow := 0.0
var _sign := Vector3.ZERO
var _lake_live := false


func build(parent: Node3D, world, routes: Array) -> void:
	if not world:
		return
	W = world
	density = clampf(float(G.quality.get("flora_density", 1.0)), 0.5, 1.0)
	root = Node3D.new()
	root.name = "WindRoads"
	parent.add_child(root)
	for r in routes:
		_road(r.path, r.id)
		if r.has("inner"):
			_road(r.inner, "inner")
			_tower(r.points[2])
			_fork(r.points[0])
	_farm(routes[3].points[0])
	_coast()
	whiteout = _weather(0, 720, Vector3.ZERO, Vector3(105, 70, 105))
	_lake()


func _ground(p: Vector3, lift := 0.0) -> Vector3:
	return Vector3(p.x, W.height_at(p.x, p.z) + lift, p.z)


func _place(g, p: Vector3, far: float, parent: Node3D = null, solid := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = g.build()
	m.material_override = W.details.material()
	m.visibility_range_end = far
	m.visibility_range_end_margin = minf(far * 0.1, 24.0)
	m.position = p
	(parent if parent else root).add_child(m)
	if solid:
		m.create_trimesh_collision()
	return m


## A forked pennant, stitched hem, spar and tie. Vertex weights only free the tail.
func _vane(g, p: Vector3, d: Vector3, s: float, colour: Color) -> void:
	var side := U.cross(d)
	var a := p
	for k in range(1, 7):
		var t := k / 6.0
		var b := p + (d * (2.5 * t) + side * (0.32 * sin(7.7 * t)) + U * (0.22 * sin(4.1 * t) - 0.15 * t)) * s
		for h in [-1.0, 1.0]:
			var fork := d * (0.55 * s if k == 6 else 0.0)
			g.face(a, a + U * h * 0.39 * s, b + U * h * 0.39 * s + fork, b,
				PALE if k == 2 else colour, M.SILK, t - 1.0 / 6.0, t)
		a = b


func _post(g, p: Vector3, d: Vector3, id: String, k: int) -> void:
	var high := 1.48 if id == "snow" else (3.4 if id == "sea" else 1.12)
	var end := p + U * high
	if id == "sea":
		end += d * 0.55
	g.beam(p - U * 0.48, end, 0.18, TIMBER)
	g.beam(end - U * 0.34, end - U * 0.14, 0.216, CLOTH if id != "pass" else GOLD)
	if id == "snow":
		g.bead(end, 0.21, 0.14, SNOW)
		g.beam(end - U * 0.75, end - U * 0.51, 0.21, PALE)
		g.beam(end - U * 0.27, end - U * 0.27 + d * 0.56, 0.13, TIMBER)
		g.bead(end - U * 0.46 + d * 0.48, 0.11, 0.16, GOLD, M.LAMP)
		_vane(g, end - U * 0.28, Vector3(0.94, 0, 0.34), 0.44, CLOTH)
		g.bead(p, 0.62, 0.31, SNOW)
	elif id == "sea":
		_vane(g, end - U * 0.41, (d + Vector3.BACK * 0.5).normalized(), 0.97, CLOTH)
		g.bead(end, 0.15, 0.19, GOLD, M.BRASS)
	elif id == "pass" or id == "inner":
		g.block(end, Vector3(0.31, 0.1, 0.31), PALE)
		if k % 2 == 0:
			g.lamp(end + U * 0.32, 0.72)


## Fit each corner separately so a rising tread cannot float over a side slope.
func _tile(g, p: Vector3, d: Vector3, half: float, span: float, paint: Color, lift: float, depth: float) -> void:
	var side := d.cross(U) * half
	var lo := d * span
	var a := _ground(p - side - lo, lift)
	var b := _ground(p + side - lo, lift)
	var c := _ground(p + side + lo, lift)
	var e := _ground(p - side + lo, lift)
	g.face(a, b, c, e, paint)
	if depth > 0.0:
		var step := U * depth
		g.face(a, a - step, b - step, b, paint.darkened(0.27))
		g.face(e, e - step, a - step, a, paint.darkened(0.2))
		g.face(b, b - step, c - step, c, paint.darkened(0.2))


## Separate soles and heels, always conforming to the same triangles as the feet.
func _print(g, p: Vector3, dir: Vector3, k: int) -> void:
	var turn := 1.0 if k % 2 else -1.0
	var d := dir.rotated(U, turn * 0.097 + 0.056 * sin(k * 1.24))
	var side := d.cross(U)
	var last_l := Vector3.ZERO
	var last_r := Vector3.ZERO
	for j in 6:
		var step: float = [-0.156, -0.126, -0.049, 0.041, 0.132, 0.171][j]
		var w: float = [0.044, 0.067, 0.056, 0.087, 0.072, 0.032][j]
		var v := p + d * step
		var left := _ground(v - side * w, 0.058)
		var right := _ground(v + side * w, 0.058)
		if j > 0:
			var tint := Color("7c96b2") if j in [2, 4] else Color("98afc4")
			g.face(last_l, last_r, right, left, tint)
		last_l = left
		last_r = right


func _road(path: PackedVector3Array, id: String) -> void:
	var stone := id == "pass" or id == "sea"
	var width := 1.57 if id == "pass" else (1.12 if id == "sea" else 0.68)
	var step := 0.78 if stone or id == "snow" else 1.12
	var k := 0
	var last := Vector3.INF
	var stake := Vector3.INF
	for j in range(1, path.size()):
		var from := path[j - 1]
		var line := (path[j] - from) * Vector3(1, 0, 1)
		var d := line.normalized()
		var side := d.cross(U)
		var count := ceili(line.length() / step)
		var span := line.length() / count
		var g := M.new()
		for q in count:
			var p := _ground(from + d * ((q + 0.5) * span))
			var n := sin(13.45 * k)
			if id == "snow":
				# Alternating heel and toe on the downwind side of the snow poles.
				var foot := p + side * (0.16 if k % 2 else -0.16) + Vector3.RIGHT * 0.26
				_print(g, foot, d, k)
			elif stone:
				var cut := n * 0.34
				for sign_x in [-1, 1]:
					var half: float = (width - cut * sign_x) * 0.5
					var tint := Color("bbad97") if id == "pass" else Color("aba392")
					_tile(g, p + side * (cut + sign_x * half), d, half - 0.02, span * 0.486,
						tint.lightened(0.085 * sin(k * 23.7 + sign_x)), 0.067, 0.24)
				if k % 4 == 0:
					g.bead(_ground(p + side * (width + 0.1)), 0.32, 0.23, SLATE)
			else:
				g.bead(_ground(p + side * n * 0.63, 0.05), 0.11 + 0.046 * n, 0.065, PALE)
			var spacing := 8.0 if id == "snow" else (5.0 if id == "pass" or id == "south" else 13.0)
			if id != "post" and p.distance_squared_to(stake) > spacing * spacing and p.distance_to(path[-1]) > 4.0:
				stake = p
				var post := _ground(p + side * (width + 0.46) * (-1.0 if id == "snow" or id == "south" else 1.0))
				_post(g, post, d, id, k)
				if last.is_finite() and (id == "pass" or id == "south"):
					g.beam(last + U * 0.85, post + U * 0.85, 0.1, TIMBER)
					g.beam(last + U * 0.45, post + U * 0.45, 0.085, TIMBER)
				last = post
			k += 1
		_place(g, Vector3.ZERO, 167.0 if id != "pass" else 275.0)


## Two small boots cut into the timber at the fork, a broad sole towards
## the stairs and a lighter one along the spine.
func _fork(p: Vector3) -> void:
	var g := M.new()
	g.beam(U * -0.5, U * 1.87, 0.13, TIMBER)
	for side: int in [-1, 1]:
		var d := Vector3(side, 0, 0)
		var a := U * (1.29 + side * 0.23) + Vector3.BACK * 0.12
		g.block(a + d * 0.35, Vector3(1.22, 0.37, 0.13), Color("7c4024"))
		var tip := a + d * 0.88 + Vector3.BACK * 0.074
		for h in [-1, 1]:
			g.beam(tip, tip - d * 0.13 + U * h * 0.096, 0.035, GOLD)
		for j in 2:
			var toe := a + d * (0.28 + j * 0.24) + Vector3.BACK * 0.072 + U * (0.063 if j else -0.063)
			g.bead(toe, 0.069, 0.063 if side < 0 else 0.037, PALE)
			g.block(toe - d * 0.104, Vector3(0.058, 0.071, 0.032), PALE)
	g.beam(U * 1.76, U * 1.86, 0.17, GOLD, M.BRASS)
	_place(g, _ground(p + Vector3(-1.36, 0, -5.14)), 95.0)


func _tower(p: Vector3) -> void:
	var g := M.new()
	var h := float(Posts.TOWER)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var foot := Vector3(x * 3.75, 0, z * 1.82)
			var top := Vector3(x * 2.82, h, z * 1.54)
			g.beam(_ground(p + foot, -1.5) - p, top, 0.54, TIMBER)
			for i in 4:
				var mid := foot.lerp(top, (i + 1) * 0.25)
				var bot := foot.lerp(top, i * 0.25)
				g.beam(mid, mid * Vector3(1, 1, -1), 0.32, TIMBER)
				g.beam(bot, mid * Vector3(1, 1, -1), 0.22, TIMBER)
				g.block(mid, Vector3(0.73, 0.45, 0.73), GOLD, Basis.IDENTITY, M.BRASS)
		g.banner(Vector3(x * 3.45, h - 0.18, 1.8), 2.13, 14.5, CLOTH)
	g.block(U * (h - 0.2), Vector3(10.2, 0.54, 4.6), TIMBER)
	var pull := Vector3(1.22, 1.43, 0.91)
	var high := Vector3(pull.x, h + 5.57, pull.z)
	g.cord(PackedVector3Array([pull + U * 0.213, high, high + U * 0.17, U * (h + 7.57)]), 0.043, PALE)
	g.hoop(pull, 0.24, 0.046, GOLD, Basis(Vector3.RIGHT, PI / 2))
	g.hoop(Vector3(pull.x, h + 0.07, pull.z), 0.147, 0.039, GOLD)
	g.lathe(pull - U * 0.25, PackedVector2Array([Vector2(0.097, -0.25), Vector2(0.043, -0.065),
		Vector2(0.084, -0.037), Vector2(0.048, 0.01)]), CLOTH, 12)
	_place(g, p, 555.0, null, true)


func _farm(p: Vector3) -> void:
	shepherd = _ground(p + Vector3(1.0, 0, 1.6))
	var pole := _ground(shepherd + Vector3(0.9, 0, -0.5))
	var g := M.new()
	g.beam(-U * 0.4, U * 3.65, 0.12, TIMBER)
	g.bead(U * 3.69, 0.16, 0.15, GOLD, M.BRASS)
	g.beam(Vector3(0.09, 0.7, 0), Vector3(0.09, 3.55, 0), 0.022, PALE)
	_place(g, pole, 175.0)
	g = M.new()
	_vane(g, Vector3.ZERO, Vector3(0.89, 0, 0.456), 1.1, CLOTH)
	flag = _place(g, pole + U * 3.15, 195.0)
	for site in [Vector3(1622, 0, 402), Vector3(1540, 0, 544)]:
		var hub := _ground(site)
		g = M.new()
		g.lathe(Vector3.ZERO, PackedVector2Array([Vector2(4.3, -4), Vector2(4.2, 1.2),
			Vector2(2.94, 10.1), Vector2(3.21, 12.8)]), PALE, 14)
		g.lathe(U * 12.6, PackedVector2Array([Vector2(3.83, -0.6), Vector2(3.77, -0.19),
			Vector2(2.74, 1.67), Vector2(0.45, 3.36), Vector2(0, 3.61)]), CLOTH, 14)
		for j in 10:
			var a := j * PI * 0.2
			var axis := Vector3(sin(a), 0, cos(a))
			g.beam(axis * 4.12, axis * 3.13 + U * 12.3, 0.22, TIMBER)
			g.block(axis * 3.66 + U * 5.3, Vector3(0.91, 1.58, 0.23), SLATE, Basis(U, a))
			g.block(axis * 3.83 + U * 4.53, Vector3(1.05, 0.18, 0.31), TIMBER, Basis(U, a))
		g.hoop(U * 8.0, 3.45, 0.18, TIMBER)
		g.block(Vector3(0, 1.12, 4.17), Vector3(1.74, 2.64, 0.27), TIMBER)
		g.beam(U * 11, U * 11 + Vector3.BACK * 4.92, 0.65, TIMBER)
		var tower := _place(g, hub, 555.0, null, true)
		tower.rotation.y = atan2(1474.0 - site.x, 532.0 - site.z)
		tower.scale = Vector3.ONE * (2.12 if site.z < 500.0 else 1.48)
		g = M.new()
		for j in 4:
			var d := Vector3(cos(j * PI * 0.5), sin(j * PI * 0.5), 0)
			var side := Vector3.BACK.cross(d)
			g.beam(Vector3.ZERO, d * 9.41, 0.19, TIMBER)
			for k in 6:
				var p0 := d * (2.05 + k * 1.16)
				var p1 := p0 + d * 1.16
				var span := side * (1.14 + k * 0.15)
				g.face(p0, p1, p1 + span, p0 + span, CLOTH if k == 4 else PALE)
				g.beam(p0, p0 + span * 1.15, 0.08, TIMBER)
		g.bead(Vector3.ZERO, 0.77, 0.77, GOLD, M.BRASS)
		mill_blades.append(_place(g, Vector3(0, 11, 4.88), 555.0, tower))


func _coast() -> void:
	# The skerry itself belongs to the terrain grid. Only its fog recedes.
	var g := Rock.new()
	g._stack(Vector3(-13, 0, 8), 9, 29, 21, 0.46, 0.44, true)
	g._stack(Vector3(-20, 0, 5), 6, 20, 37, 0.58, 0.38, true)
	g._stack(Vector3(11, 0, 11), 9, 18, 64, 0.41, 0.37, true)
	for j in 17:
		var d := Vector3(sin(1.84 + j * 0.29), 0, cos(1.84 + j * 0.29))
		var p := d * (24.0 + 5.6 * sin(j * 1.24))
		var h := 2.15 + 6.05 * absf(sin(j * 2.12))
		g._stack(p, 1.4 + 0.29 * h, h, j + 76, 0.49, 0.7, true)
	_place(g, ISLAND, 940.0, null, true)
	var strand := M.new()
	for i in roundi(62 * density):
		var d := Vector3(cos(2.4 * i), 0, sin(2.4 * i))
		var p := _ground(ISLAND + d * (7.5 + 13.0 * absf(sin(i * 9.16)))) - ISLAND
		if p.y > 1.0 and absf(p.x) > 3.6:
			strand.bead(p, 0.48 + 0.93 * absf(cos(i)), 0.51, Color("739143") if i % 4 else SLATE)
			if i % 2:
				strand.flowers(p + U * 0.43, 1.48, i, Color("ffd288"))
	_place(strand, ISLAND, 197.0)
	var kit := M.new()
	var base := _ground(ISLAND)
	kit.lathe(Vector3.ZERO, PackedVector2Array([Vector2(3.5, -2.7), Vector2(2.8, 2.6),
		Vector2(2.12, 13.9), Vector2(3.16, 14.2)]), PALE, 12)
	kit.lathe(U * 14, PackedVector2Array([Vector2(3.1, 0), Vector2(3.16, 0.5), Vector2(2.13, 0.68)]), TIMBER)
	kit.lamp(U * 16.65, 12.0)
	kit.hoop(U * 11, 2.49, 0.33, CLOTH)
	kit.hoop(U * 4, 2.72, 0.52, CLOTH)
	for i in 12:
		var angle := TAU * i / 12
		var d := Vector3(sin(angle), 0, cos(angle))
		kit.beam(U * 14.5 + d * 2.95, U * 15.58 + d * 2.95, 0.083, TIMBER)
	kit.hoop(U * 15.58, 2.95, 0.11, TIMBER)
	for i in 6:
		var a := i * TAU / 6
		var d := Vector3(sin(a), 0, cos(a))
		kit.block(U * 8.29 + d * 2.58, Vector3(0.6, 1.36, 0.16), SLATE, Basis(U, a))
		kit.block(U * 7.59 + d * 2.63, Vector3(0.84, 0.13, 0.23), TIMBER, Basis(U, a))
	kit.block(Vector3(0, 1.21, -3.08), Vector3(1.55, 2.54, 0.43), TIMBER)
	_place(kit, base, 930.0, null, true)
	veil = _weather(2, 19, ISLAND, Vector3(264, 120, 245))
	spindrift = _weather(1, 395, Vector3(30, 0.2, 476), Vector3(110, 117, 98))


## An arch with a cut-back waterline and three bedding planes. The opening
## is the actual hole in the collision mesh. Its long axis is north-south.
func _gate() -> void:
	var rock := Rock.new()
	var foliage := M.new()
	var prev := PackedVector3Array()
	var bands := [Color("787785"), Color("a7968c"), Color("c7ab92"), Color("8c827d"),
		Color("c1b09c"), Color("bca585"), Color("89a447"), Color("79a641")]
	for i in 37:
		var theta := PI * i / 36
		var b := maxf(0.0, sin(theta))
		var x := cos(theta)
		var lower := Vector3(0, -2.7 + 18.45 * pow(b, 0.81) + 1.45 * sin(4.0 * theta),
			x * (12.52 + 1.31 * sin(theta * 4.8) + 0.41 * sin(7.7 * i)))
		var upper := Vector3(0, -3.4 + (33.0 + 5.4 * x) * pow(b, 0.48) + sin(i * 0.86) - 0.46 * absf(sin(i * 2.7)),
			x * (23.3 + 0.82 * cos(4.7 * i)))
		var ring := PackedVector3Array()
		for j in 17:
			var layer := mini(j, 16 - j)
			var d := Vector3.RIGHT if j < 8 else Vector3.LEFT
			var weight: float = [0.0, 0.018, 0.18, 0.37, 0.395, 0.74, 0.91, 1.0, 1.04][layer]
			var edge: float = [0.0, 4.26, 5.15, 5.06, 5.52, 5.2, 4.94, 4.31, 0.0][layer]
			if layer != 0 and layer != 8:
				edge += 0.51 * sin(i * 1.83 + j * 0.41) + 0.36 * sin(i * 0.92)
			var here := lower.lerp(upper, weight) + d * edge
			ring.append(here)
			if layer == 7 and here.y > 1.0 and (i * 3 + j) % 5 < 3:
				foliage.bead(here - U * 0.1, 0.68 + b * 0.43, 0.47, Color("7fa448"))
				foliage.ivy(here + d * 0.41, 1.44 + 2.58 * absf(sin(1.7 * i)), i, d)
			if i and j:
				var k := mini(j - 1, 16 - j)
				var tint: Color = bands[k]
				var shade := 0.078 * sin(6.91 * i + k) + 0.035 * sin(2.4 * i)
				tint = tint.lightened(shade)
				rock.face(prev[j - 1], ring[j - 1], here, prev[j], tint)
		prev = ring
	# Fragmented buttresses where the water has undercut the softer material.
	for j in 13:
		var side := 1.0 if j % 2 else -1.0
		var size := 1.6 + 2.43 * absf(sin(j * 3.7))
		var p := Vector3(4.45 * sin(j * 3.98), 0, side * (18.9 + 1.43 * floorf(j * 0.5)))
		rock._stack(p, size, size * (4.17 - 0.29 * j), j + 47, 0.52, 0.74, true)
	var origin := Vector3(1724, 0, -42)
	_place(rock, origin, 930.0, lake_root, true)
	_place(foliage, origin, 212.0, lake_root)


func _lake() -> void:
	lake_root = Node3D.new()
	lake_root.name = "Counterwind"
	root.add_child(lake_root)
	_gate()
	var flag_kit := M.new()
	flag_kit.beam(U * -5.0, U * 8.25, 0.28, TIMBER)
	flag_kit.bead(U * 8.36, 0.37, 0.38, GOLD, M.BRASS)
	_vane(flag_kit, U * 6.5, Vector3(0.57, 0, -0.822), 3.7, CLOTH)
	_vane(flag_kit, U * 4.04, Vector3(0.61, 0, -0.792), 1.42, GOLD)
	_place(flag_kit, Vector3(1724, 29, -44), 930.0, lake_root)
	# Rebuild the shore only after the flooded heightfield is installed.
	_lake_live = true
	_set_lake(false)
	var I = G.sys("interact")
	if I:
		I.add({"pos": SIGN + U * 1.8, "radius": 3.4, "priority": 1, "prompt": G.t("wind.shore.prompt"),
			"enabled": func(): return _lake_live, "on_interact": _read_sign})


func _set_lake(show: bool) -> void:
	if _lake_live == show:
		return
	_lake_live = show
	lake_root.visible = show
	for child in lake_root.get_children():
		for body in child.get_children():
			if body is StaticBody3D:
				body.collision_layer = 1 if show else 0
	if show and _sign == Vector3.ZERO:
		_sign = _ground(SIGN)
		var g := M.new()
		g.beam(-U * 0.4, Vector3(0.18, 2.28, 0), 0.14, TIMBER)
		g.block(Vector3(0.05, 1.7, 0), Vector3(2.1, 0.65, 0.17), TIMBER, Basis(Vector3.BACK, -0.1))
		for s in [-1.0, 1.0]:
			var edge := Vector3(0, 1.68, s * 0.103)
			g.beam(edge + Vector3.RIGHT * 0.68, edge - Vector3.RIGHT * 0.6, 0.055, PALE)
			g.beam(edge - Vector3.RIGHT * 0.64, edge + Vector3(-0.41, 0.18, 0), 0.05, PALE)
			g.beam(edge - Vector3.RIGHT * 0.64, edge + Vector3(-0.41, -0.18, 0), 0.05, PALE)
		_vane(g, U * 2.19, Vector3(-0.85, 0, 0.527), 0.56, JADE)
		_place(g, _sign, 171.0, lake_root)
		g = M.new()
		var stones := roundi(162 * density)
		for i in stones:
			var t := i / (stones - 1.0)
			var p := Vector3(1844.0 - 26.0 * t, 0, -48.0 + 8.0 * sin(t * PI) + 1.17 * sin(i * 2.33))
			p = _ground(p, 0.018)
			if p.y > 0.24:
				g.bead(p, 0.135 + 0.052 * sin(i * 8.4), 0.073, PALE if i % 3 else SLATE)
		_place(g, Vector3.ZERO, 112.0, lake_root)


func _read_sign() -> void:
	var story = G.sys("story")
	if story and not story.busy and not story.dialogue.active:
		story.dialogue.play([{"who": "narrator", "text": G.t("wind.shore.line")}], {"cam": false, "skippable": true})


func _weather(mode: int, n: int, p: Vector3, size: Vector3) -> MeshInstance3D:
	var g := M.new()
	# Preserve the cover of the fog and the whiteout. Only thin the fine spray
	# and flakes. The first 132 and 38 sheets respectively carry the larger curls.
	var sheets := 132 if mode == 1 else 38
	var count := n if mode == 2 else sheets + roundi((n - sheets) * density)
	for i in count:
		var b := Vector3(sin(12.54 * i), cos(7.43 * i), sin(1.74 * i))
		g.face(b, b + Vector3.RIGHT, b + Vector3.RIGHT + U, b + U, SNOW, i, 0.0, 1.0)
	var node := _place(g, p, 960.0)
	node.custom_aabb = AABB(-size, 2.0 * size)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://systems/windbells/weather.gdshader")
	mat.set_shader_parameter("effect", mode)
	node.material_override = mat
	return node


func restore(sea: bool, south: bool) -> void:
	if not W:
		return
	clear_sea = sea
	clearing = 1.0 if sea else 0.0
	mill_open = south
	mill_power = 1.0 if south else 0.0
	pointing = false
	lowered = 0.0
	_flag_height()
	veil.visible = not sea
	veil.material_override.set_shader_parameter("opening", clearing)
	whiteout.visible = false
	spindrift.visible = false
	snow = 0.0
	_set_lake(W.flooded)


func _flag_height() -> void:
	flag.position.y = W.height_at(flag.position.x, flag.position.z) + 3.15 - 2.08 * lowered
	flag.scale.y = maxf(0.035, 1.0 - lowered * lowered)
	flag.visible = lowered < 1.0


func awaken(id: String) -> void:
	if id == "sea":
		clear_sea = true
	elif id == "south":
		mill_open = true


func reveal(dt: float, p: Vector3) -> void:
	if clear_sea and clearing < 1.0:
		clearing = minf(1, clearing + dt / 3.6)
		veil.material_override.set_shader_parameter("opening", clearing)
		veil.visible = clearing < 1.0
	if mill_open and p.distance_squared_to(shepherd) < 550.0 * 550.0:
		mill_power = move_toward(mill_power, 1.0, 0.39 * dt)
		for j in mill_blades.size():
			var rate := smoothstep(0.27 if j == 0 else 0.0, 1.0, mill_power)
			mill_blades[j].rotation.z += rate * dt * (0.65 if j == 0 else 0.87)


func tick(dt: float, p: Vector3, region: int) -> void:
	if not W:
		return
	_set_lake(W.flooded)
	spindrift.visible = p.distance_squared_to(spindrift.position) < 585.0 * 585.0
	reveal(dt, p)
	if mill_open and lowered > 0.0:
		lowered = move_toward(lowered, 0.0, dt * 0.39)
		_flag_height()
	if not mill_open and not pointing and p.distance_squared_to(shepherd) < 21.0 * 21.0:
		pointing = true
	if not mill_open and pointing and lowered < 1.0:
		lowered = move_toward(lowered, 1.0, dt * 0.54)
		_flag_height()
	if region == 1 or snow > 0.0:
		var nearest := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(214, -530), Vector2(366, -658))
		var goal := 1.0 - smoothstep(25.0, 102.0, Vector2(p.x, p.z).distance_to(nearest)) if region == 1 else 0.0
		if snow != goal:
			snow = move_toward(snow, goal, dt * 0.69)
			whiteout.visible = snow > 0.0
			whiteout.material_override.set_shader_parameter("strength", snow)
		whiteout.position = p
