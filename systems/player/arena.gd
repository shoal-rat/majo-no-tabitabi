class_name PlayerArena
extends Node3D
## A small test world for the player (tests and captures, or when no baked island is present): heightmap terrain with a lake, a hill
## with a gentle, a steep and a cliff face, boxes for step-ups, vaults, a climbing wall with a top, a house wall with
## eaves, a ladder, and a ceiling slab for the broom. It answers the same world queries the player asks G.sys("world"):
##
##   sea_level: float                 the water surface (web SEA 0, + origin.y)
##   is_water(x, z) -> bool           water at this column (lake / sea / river)
##   height_at(x, z) -> float         the bare land height (no structures)
## `PlayerArena.new(origin)` puts it anywhere (tests park it outside the baked island, see PlayerSystem.use_arena);
## the queries take world coordinates.
##
## Collider metadata the player reads (the world bake should set the same on its static bodies):
##   climb = false       not a wall (tree and mushroom trunks, posts)
##   climb = "ladder"    a ladder: no stamina, 2.2 m/s, no sideways
##   eave = true         a house wall under a roof: she hangs under the eaves instead of mantling
##   surface = "wood" | "stone" | …   footstep surface

const SIZE := 240            # metres across (heightmap cells of 1 m)
const BASE := 2.0
const LAKE := Vector2(-45.0, 0.0)
const LAKE_R := 26.0
const HILL := Vector2(0.0, -60.0)

var sea_level := 0.0
var origin := Vector3.ZERO


func _init(at: Vector3 = Vector3.ZERO) -> void:
	name = "arena"
	origin = at
	position = at
	sea_level = at.y


func height_at(x: float, z: float) -> float:
	x -= origin.x
	z -= origin.z
	return origin.y + _local_h(x, z)


func _local_h(x: float, z: float) -> float:
	var h := BASE
	var dl := Vector2(x, z).distance_to(LAKE)
	h -= 6.0 * (1.0 - smoothstep(16.0, LAKE_R, dl))
	# hill: a south face rising at 0.3 rad, an east face at 1.0 rad (slides), a north face at 1.35 rad (a land wall)
	var d := Vector2(x, z) - HILL
	var r := d.length()
	if r < 40.0:
		var a := atan2(d.x, d.y)          # 0 = south (+z), PI/2 = east
		var s_south := tan(0.3)
		var s_east := tan(1.0)
		var s_north := tan(1.35)
		var w_e := clampf(1.0 - absf(wrapf(a - PI * 0.5, -PI, PI)) / 0.9, 0.0, 1.0)
		var w_n := clampf(1.0 - absf(wrapf(a - PI, -PI, PI)) / 0.9, 0.0, 1.0)
		var s := lerpf(lerpf(s_south, s_east, w_e), s_north, w_n)
		h += clampf((40.0 - r) * s, 0.0, 10.0)
	return h


func is_water(x: float, z: float) -> bool:
	return Vector2(x - origin.x, z - origin.z).distance_to(LAKE) < LAKE_R and height_at(x, z) < sea_level


func _ready() -> void:
	_terrain()
	_water()
	# step-ups and vaults along +x (from the spawn): 0.25, 0.45 (no jump), 1.0 platform, 2.0 ledge (vault from a jump)
	_box(Vector3(8, BASE, 0), Vector3(1.5, 0.25, 4), Color(0.55, 0.5, 0.45))
	_box(Vector3(11, BASE, 0), Vector3(1.5, 0.45, 4), Color(0.6, 0.52, 0.42))
	_box(Vector3(15, BASE, 0), Vector3(3, 1.0, 4), Color(0.5, 0.45, 0.4))
	_box(Vector3(19.5, BASE, 0), Vector3(3, 2.0, 4), Color(0.47, 0.42, 0.38))
	# the climbing wall: 6 m of stone with a walkable top
	_box(Vector3(28, BASE, 0), Vector3(6, 6.0, 8), Color(0.62, 0.6, 0.58), {"surface": "stone"})
	# a house wall with eaves (she hangs under the roof) and the roof overhang above it
	_box(Vector3(0, BASE, 18), Vector3(8, 4.0, 1.0), Color(0.82, 0.76, 0.66), {"eave": true, "surface": "wood"})
	_box(Vector3(0, BASE + 4.0, 17.2), Vector3(9, 0.25, 3.0), Color(0.45, 0.25, 0.2), {"climb": false})
	# a ladder up a tower
	_box(Vector3(-12, BASE, 10), Vector3(3, 7.0, 3), Color(0.58, 0.56, 0.52), {"surface": "stone"})
	_box(Vector3(-12, BASE, 11.7), Vector3(0.8, 7.0, 0.35), Color(0.5, 0.36, 0.22), {"climb": "ladder", "surface": "wood"})
	# a tree trunk (not a wall)
	_cyl(Vector3(-6, BASE, -8), 0.35, 5.0, Color(0.4, 0.28, 0.18), {"climb": false})
	# a pier into the lake (stand on it, climb out of the water onto it)
	_box(Vector3(-24, -1.5, 0), Vector3(6, 2.1, 2.5), Color(0.5, 0.38, 0.26), {"surface": "wood"})
	# a slab overhead for the broom's ceiling
	_box(Vector3(0, 14.0, 40), Vector3(14, 0.6, 14), Color(0.6, 0.6, 0.7))


func _terrain() -> void:
	var n := SIZE + 1
	var half := SIZE * 0.5
	var data := PackedFloat32Array()
	data.resize(n * n)
	for j in n:
		for i in n:
			data[j * n + i] = _local_h(i - half, j - half)
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = data
	var body := StaticBody3D.new()
	body.name = "terrain"
	body.set_meta("surface", "grass")
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	# the mesh: the same 1 m grid, coloured by height / slope
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var x := i - half
			var z := j - half
			var h: float = data[j * n + i]
			var hx := _local_h(x + 0.5, z) - _local_h(x - 0.5, z)
			var hz := _local_h(x, z + 0.5) - _local_h(x, z - 0.5)
			var nrm := Vector3(-hx, 1.0, -hz).normalized()
			var c := Color(0.42, 0.6, 0.32)
			if h < 0.4:
				c = Color(0.76, 0.7, 0.52)
			elif nrm.y < cos(0.85):
				c = Color(0.52, 0.5, 0.46)
			# a checker so motion reads in captures
			if (int(floor(x / 4.0)) + int(floor(z / 4.0))) % 2 == 0:
				c = c.darkened(0.06)
			st.set_color(c)
			st.set_normal(nrm)
			st.add_vertex(Vector3(x, h, z))
	for j in SIZE:
		for i in SIZE:
			var a := j * n + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + n)
			st.add_index(a + 1)
			st.add_index(a + n + 1)
			st.add_index(a + n)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mi.material_override = mat
	body.add_child(mi)


func _water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "water"
	var pm := PlaneMesh.new()
	pm.size = Vector2(LAKE_R * 2.2, LAKE_R * 2.2)
	mi.mesh = pm
	mi.position = Vector3(LAKE.x, 0.0, LAKE.y)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.48, 0.62, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mi.material_override = mat
	add_child(mi)


func _box(base: Vector3, size: Vector3, col: Color, meta: Dictionary = {}) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = base + Vector3(0, size.y * 0.5, 0)
	for k in meta:
		body.set_meta(k, meta[k])
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.9
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)
	return body


func _cyl(base: Vector3, r: float, h: float, col: Color, meta: Dictionary = {}) -> void:
	var body := StaticBody3D.new()
	body.position = base + Vector3(0, h * 0.5, 0)
	for k in meta:
		body.set_meta(k, meta[k])
	var cs := CollisionShape3D.new()
	var shp := CylinderShape3D.new()
	shp.radius = r
	shp.height = h
	cs.shape = shp
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)


## Plain light and sky for the arena when no sky system is running (the look session owns the real one).
static func add_plain_lighting(root: Node) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "arena_sun"
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(35), 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.name = "arena_env"
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.52, 0.82)
	sm.sky_horizon_color = Color(0.72, 0.8, 0.9)
	sm.ground_horizon_color = Color(0.6, 0.62, 0.6)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
