extends RefCounted
## Surveyed routes use the live height grid. All dimensions below are metres.
## Mesh origins stay close to the camera for the moving parts and cloth.
const M = preload("res://systems/world/atelier_mesh.gd")
const Rock = preload("res://systems/world/sea_stacks.gd")
const Beacon := preload("res://systems/windbells/beacon.gd")
const Markers := preload("res://systems/windbells/markers.gd")
const Stoneway := preload("res://systems/windbells/stoneway.gd")
const Posts = preload("res://systems/windbells/posts.gd")
const U := Vector3.UP
const TIMBER := Color("754335")
const PALE := Color("f6dcad")
const GOLD := Color("ffb340")
const LAKE_SPRAY := Vector3(30, 0.2, 476)     # before the cliff over the lake, against whose foot the sealed wind drives the water
const CLOTH := Color("da4132")
const JADE := Color("177973")
const SNOW := Color("effafe")
const SLATE := Color("728397")
const ISLAND := Vector3(-120, 0, 866)
const SIGN := Vector3(1825, 0, -49)
const FOG_COLOURS: Array[String] = ["cloud_lit", "cloud_mid", "cloud_sh", "cloud_belly", "cloud_rim"]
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
var veil: MultiMeshInstance3D
var clearing := 0.0
var clear_sea := false
var spindrift: MeshInstance3D
var whiteout: MeshInstance3D
var snow := 0.0
var _sign := Vector3.ZERO
var _lake_live := false
var doorway: OmniLight3D
var tower: MeshInstance3D
var _sky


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
	if stone:
		Stoneway.new().lay(root, W, path, id == "pass")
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
		var g := Markers.new()
		for q in count:
			var p := _ground(from + d * ((q + 0.5) * span))
			var n := sin(13.45 * k)
			if id == "snow":
				# Alternating heel and toe on the downwind side of the snow poles.
				var foot := p + side * (0.16 if k % 2 else -0.16) + Vector3.RIGHT * 0.26
				_print(g, foot, d, k)
			elif not stone:
				g.bead(_ground(p + side * n * 0.63, 0.05), 0.11 + 0.046 * n, 0.065, PALE)
			var spacing := 8.0 if id == "snow" else (5.0 if id == "pass" or id == "south" else 13.0)
			if id != "post" and p.distance_squared_to(stake) > spacing * spacing and p.distance_to(path[-1]) > 4.0:
				stake = p
				var space := width + (1.078 if id == "sea" else 0.63)
				var offset := -space if id == "snow" or id == "south" else space
				var post := _ground(p + side * offset)
				g.stake(post, last, d, id, k)
				last = post
			k += 1
		var holder := _place(g, Vector3.ZERO, 167.0 if id != "pass" else 275.0)
		g.fasten(holder)


func _fork(p: Vector3) -> void:
	var g := Markers.new()
	g.fork()
	# The rail and the two approaches must stay clear of both arms.
	var holder := _place(g, _ground(p + Vector3(-2.187, 0, -12.092)), 146.0)
	g.fasten(holder)


func _tower(p: Vector3) -> void:
	var g := M.new()
	var h := float(Posts.TOWER)
	var frame := Basis(U, Posts.TOWER_YAW)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var foot := Vector3(x * 3.75, 0, z * 1.82)
			var top := Vector3(x * 2.82, h, z * 1.54)
			var anchor := _ground(p + frame * foot, -1.5)
			g.beam(frame.inverse() * (anchor - p), top, 0.54, TIMBER)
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
	_place(g, p, 555.0, null, true).rotation.y = Posts.TOWER_YAW


func _farm(p: Vector3) -> void:
	shepherd = _ground(p + Vector3(1.0, 0, 1.6))
	var pole := _ground(shepherd + Vector3(0.9, 0, -0.5))
	var g := M.new()
	g.beam(-U * 0.4, U * 3.65, 0.12, TIMBER)
	g.bead(U * 3.69, 0.16, 0.15, GOLD, M.BRASS)
	g.beam(Vector3(0.09, 0.7, 0), Vector3(0.09, 3.55, 0), 0.022, PALE)
	_place(g, pole, 175.0)
	g = M.new()
	Markers.pennant(g, Vector3.ZERO, Vector3(0.89, 0, 0.456), 1.1, CLOTH)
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


func _lantern(base: Vector3) -> void:
	tower = MeshInstance3D.new()
	tower.name = "TideLantern"
	tower.mesh = Beacon.new().mark()
	tower.material_override = W.details.material()
	tower.position = base
	tower.visibility_range_end = 930.0
	tower.visibility_range_end_margin = 24.0
	root.add_child(tower)
	var trim := MeshInstance3D.new()
	trim.name = "Copperwork"
	trim.mesh = Beacon.new().finish()
	trim.material_override = tower.material_override
	trim.visibility_range_end = Beacon.NEAR
	trim.visibility_range_end_margin = 14.0
	tower.add_child(trim)
	var shell := StaticBody3D.new()
	shell.name = "Gallery"
	shell.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = Beacon.new().hull()
	shell.add_child(collision)
	tower.add_child(shell)
	var jamb := StaticBody3D.new()
	jamb.name = "DoorAndLantern"
	jamb.collision_mask = 0
	jamb.set_meta("climb", false)
	var door := CollisionShape3D.new()
	door.shape = Beacon.new().lintel()
	jamb.add_child(door)
	tower.add_child(jamb)
	var cap := CollisionShape3D.new()
	cap.shape = Beacon.new().lantern()
	jamb.add_child(cap)
	_sky = G.sys("sky")
	doorway = OmniLight3D.new()
	doorway.name = "EntryLamps"
	doorway.position = Vector3(0.0, 2.631, -4.969)
	doorway.light_color = Color("ffbf74")
	doorway.omni_range = 4.977
	doorway.omni_attenuation = 0.967
	doorway.light_specular = 0.184
	doorway.shadow_enabled = false
	doorway.visible = false
	tower.add_child(doorway)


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
	_lantern(_ground(ISLAND))
	veil = _fog()
	spindrift = _weather(1, 240, LAKE_SPRAY, Vector3(110, 117, 98))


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
	Markers.pennant(flag_kit, U * 6.5, Vector3(0.57, 0, -0.822), 3.7, CLOTH)
	Markers.pennant(flag_kit, U * 4.04, Vector3(0.61, 0, -0.792), 1.42, GOLD)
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
		Markers.pennant(g, U * 2.19, Vector3(-0.85, 0, 0.527), 0.56, JADE)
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


## The sea fog over the skerry (fog_bank.gdshader): fourteen great heads, a heap some 70 m high and 280 m across, six billows
## on each and one or two on those. Its cover is the same on every tier.
func _fog() -> MultiMeshInstance3D:
	var heads: Array[Transform3D] = []
	var puffs: Array[Transform3D] = []
	var data := PackedVector4Array()
	for i in 14:
		var h := Vector3(fposmod(i * 0.7548, 1.0), fposmod(i * 0.5698 + 0.3, 1.0), fposmod(i * 0.3247 + 0.6, 1.0))
		var out := sqrt((i + 0.4) / 14.0)
		var r := lerpf(44.0, 25.0, out) * (0.86 + 0.3 * h.x)
		var c := Vector3(cos(i * 2.4) * 116.0 * out, r * lerpf(0.62, 0.12, out * h.y), sin(i * 2.4) * 116.0 * out)
		heads.append(Transform3D(Basis(U, i * 1.7).scaled(Vector3.ONE * r), c))
		var w := ISLAND + c
		data.append(Vector4(w.x, w.y, w.z, r))
		for j in 6:
			var up := lerpf(0.02, 0.92, fposmod(j * 0.618 + h.z, 1.0))
			var a := j * 2.4 + h.x * TAU
			var d := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
			var q := r * (0.36 + 0.17 * fposmod(j * 0.755 + h.y, 1.0))
			var at := c + d * r * 0.84
			puffs.append(Transform3D(Basis(U, j * 1.1).scaled(Vector3.ONE * q), at))
			for k in 1 + (j + i) % 2:
				var b := (d + Vector3(cos(a + 1.9 + k * 2.6), 0.55, sin(a + 1.9 + k * 2.6)) * 0.8).normalized()
				puffs.append(Transform3D(Basis(U, k * 0.9).scaled(Vector3.ONE * q * (0.46 + 0.1 * k)), at + b * q * 0.82))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://systems/windbells/fog_bank.gdshader")
	mat.set_shader_parameter("heads", data)
	mat.set_shader_parameter("middle", ISLAND)
	if _sky:
		mat.set_shader_parameter("cloud_billow", _sky.banks.mat.get_shader_parameter("cloud_billow"))
	var small := _billows(puffs, 16, mat)
	var great := _billows(heads, 36, mat)
	great.position = ISLAND
	great.add_child(small)
	root.add_child(great)
	return great


func _billows(at: Array[Transform3D], round: int, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = round
	ball.rings = round / 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.custom_aabb = AABB(Vector3(-240, -40, -240), Vector3(480, 170, 480))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 960.0
	return node


func _weather(mode: int, n: int, p: Vector3, size: Vector3) -> MeshInstance3D:
	var g := M.new()
	# Preserve the cover of the whiteout. Only thin the fine spray and flakes. The first 46 and 38 sheets respectively are
	# the fans, the veils and the larger curls.
	var sheets := 46 if mode == 1 else 38
	var count := sheets + roundi((n - sheets) * density)
	for i in count:
		var b := Vector3(sin(12.54 * i), cos(7.43 * i), sin(1.74 * i))
		g.face(b, b + Vector3.RIGHT, b + Vector3.RIGHT + U, b + U, SNOW, i, 0.0, 1.0)
	var node := _place(g, p, 960.0)
	node.custom_aabb = AABB(-size, 2.0 * size)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://systems/windbells/weather.gdshader")
	mat.set_shader_parameter("effect", mode)
	mat.set_shader_parameter("look_noise", preload("res://render/tex/noise4.png"))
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
	spindrift.material_override.set_shader_parameter("strength", 1.0 - clearing)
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
	if doorway and _sky:
		var night: float = _sky.weather.night
		var warmth := night * (1.0 - smoothstep(53.0, 91.0, p.distance_to(ISLAND)))
		if warmth > 0.006:
			doorway.light_energy = warmth * 2.08
			doorway.visible = true
		elif doorway.visible:
			doorway.visible = false
	if veil.visible and _sky:
		for k: String in FOG_COLOURS:      # the colours of the clouds over it, hour by hour
			veil.material_override.set_shader_parameter(k, _sky.sky_mat.get_shader_parameter(k))
	if clear_sea and clearing < 1.0:
		clearing = minf(1, clearing + dt / 3.6)
		veil.material_override.set_shader_parameter("opening", clearing)
		veil.visible = clearing < 1.0
		spindrift.material_override.set_shader_parameter("strength", 1.0 - clearing)
	if mill_open and p.distance_squared_to(shepherd) < 550.0 * 550.0:
		mill_power = move_toward(mill_power, 1.0, 0.39 * dt)
		for j in mill_blades.size():
			var rate := smoothstep(0.27 if j == 0 else 0.0, 1.0, mill_power)
			mill_blades[j].rotation.z += rate * dt * (0.65 if j == 0 else 0.87)


func tick(dt: float, p: Vector3, region: int) -> void:
	if not W:
		return
	_set_lake(W.flooded)
	spindrift.visible = clearing < 1.0 and p.distance_squared_to(LAKE_SPRAY) < 585.0 * 585.0      # (gone with the wind that threw it)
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
