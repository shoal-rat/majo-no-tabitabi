extends RefCounted
## ep3 props: the small set pieces chapter three adds (boulders, moss, bluebells, brambles, boughs; the town's stall,
## notice, sill, brazier, lamps, helmet; the grey lane's prints and vines). Low-poly meshes in the look's toon material,
## built on demand under one root (G.world_root), shared meshes and materials, colliders as static boxes on the world
## layer. Nothing here runs per frame.

const WORLD_LAYER := 1

var stage
var root: Node3D
var _mats := {}
var sphere: SphereMesh
var cyl: CylinderMesh
var box: BoxMesh
var quad: QuadMesh


func _init(st) -> void:
	stage = st


func ensure() -> Node3D:
	if root and is_instance_valid(root):
		return root
	root = Node3D.new()
	root.name = "ep3_props"
	(G.world_root if G.world_root else stage).add_child(root)
	sphere = SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	cyl = CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	box = BoxMesh.new()
	quad = QuadMesh.new()
	return root


func group(nm: String, at := Vector3.ZERO, yaw := 0.0) -> Node3D:
	ensure()
	var g := Node3D.new()
	g.name = nm
	root.add_child(g)
	g.global_position = at
	g.rotation.y = yaw
	return g


func mat(hex: int, surface := "paint") -> Material:
	var k := "%x_%s" % [hex, surface]
	if not _mats.has(k):
		_mats[k] = Look.toon(Color.hex((hex << 8) | 0xff), {"surface": surface})
	return _mats[k]


func glow_mat(c: Color, add := true) -> StandardMaterial3D:
	var k := "glow_%s_%s" % [c.to_html(), add]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if add:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = c
		_mats[k] = m
	return _mats[k]


func mesh(parent: Node3D, m: Mesh, mt: Material, pos := Vector3.ZERO, sc := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = m
	o.material_override = mt
	o.position = pos
	o.scale = sc
	o.rotation = rot
	parent.add_child(o)
	return o


## A static collision box on the world layer (local to parent); returns the body (disable it with set_solid).
func solid(parent: Node3D, size: Vector3, pos := Vector3.ZERO, rot := Vector3.ZERO) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = WORLD_LAYER
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	b.position = pos
	b.rotation = rot
	parent.add_child(b)
	return b


static func set_solid(b: StaticBody3D, on: bool) -> void:
	if b and is_instance_valid(b):
		b.collision_layer = WORLD_LAYER if on else 0


## A set piece is there or it is not: seen, and in the way (a body goes on stopping her when only its picture is hidden).
static func stand(n: Node3D, on: bool) -> void:
	n.visible = on
	for b in n.find_children("*", "StaticBody3D", true, false):
		set_solid(b, on)


func ground(parent: Node3D, x: float, z: float) -> float:
	return stage.height(x, z) - parent.global_position.y


# ---- the wood ---------------------------------------------------------------------------------------------------------

## A mossy boulder (lumpy: three squashed spheres), `size` m across, its base sunk into the ground; with a box collider.
func boulder(parent: Node3D, at: Vector3, size: float, h: float, yaw := 0.0, collide := true) -> Node3D:
	var g := Node3D.new()
	parent.add_child(g)
	g.position = at
	g.rotation.y = yaw
	var rock := mat(0x8a8576, "stone")
	var moss := mat(0x5f7d3a, "paint")
	mesh(g, sphere, rock, Vector3(0, h * 0.42, 0), Vector3(size * 0.5, h * 0.62, size * 0.36))
	mesh(g, sphere, rock, Vector3(size * 0.18, h * 0.3, size * 0.1), Vector3(size * 0.36, h * 0.5, size * 0.3), Vector3(0, 0.7, 0))
	mesh(g, sphere, moss, Vector3(0, h * 0.86, 0), Vector3(size * 0.44, h * 0.16, size * 0.32))
	mesh(g, sphere, moss, Vector3(-size * 0.2, h * 0.6, size * 0.2), Vector3(size * 0.2, h * 0.14, size * 0.12), Vector3(0.4, 0, 0.3))
	if collide:
		solid(g, Vector3(size * 0.95, h, size * 0.68), Vector3(0, h * 0.5, 0))
	return g


## A bramble thicket: dark thorny mounds, a collider `w` × 5 m × `d`.
func bramble(parent: Node3D, at: Vector3, w: float, d: float, yaw := 0.0) -> Node3D:
	var g := Node3D.new()
	parent.add_child(g)
	g.position = at
	g.rotation.y = yaw
	var leaf := mat(0x2f4a2a, "paint")
	var dark := mat(0x3a2f36, "wood")
	var n := maxi(3, int(w / 1.6))
	for i in n:
		var u := (float(i) / maxf(1.0, n - 1) - 0.5) * w
		var hh := 1.6 + fmod(absf(u) * 1.7, 1.1)
		mesh(g, sphere, leaf, Vector3(u, hh * 0.45, fmod(u * 0.37, d * 0.3)), Vector3(1.3, hh * 0.55, d * 0.45))
		mesh(g, cyl, dark, Vector3(u + 0.4, hh * 0.7, 0.2), Vector3(0.04, hh * 0.9, 0.04), Vector3(0.5, 0, 0.6))
	solid(g, Vector3(w, 5.0, d), Vector3(0, 2.5, 0))
	return g


## A patch of bluebells: n thin stems with nodding blue heads within r m (no collider).
func bluebells(parent: Node3D, at: Vector3, r: float, n: int) -> Node3D:
	var g := Node3D.new()
	parent.add_child(g)
	g.position = at
	var stem := mat(0x4f7a3a, "paint")
	var bell := mat(0x5a6fd6, "paint")
	for i in n:
		var a := i * 2.39996
		var rr := r * sqrt((i + 0.5) / float(n))
		var p := Vector3(cos(a) * rr, 0, sin(a) * rr)
		p.y = stage.height(g.global_position.x + p.x, g.global_position.z + p.z) - g.global_position.y
		var hh := 0.22 + fmod(i * 0.137, 0.12)
		mesh(g, cyl, stem, p + Vector3(0, hh * 0.5, 0), Vector3(0.008, hh, 0.008))
		mesh(g, sphere, bell, p + Vector3(0.03, hh, 0), Vector3(0.035, 0.05, 0.035), Vector3(0, 0, 0.6))
	return g


## Dead bracken (the dark side of the fork): brown fronds in clumps.
func bracken(parent: Node3D, at: Vector3, r: float, n: int) -> Node3D:
	var g := Node3D.new()
	parent.add_child(g)
	g.position = at
	var brown := mat(0x6a5236, "paint")
	for i in n:
		var a := i * 2.39996
		var rr := r * sqrt((i + 0.5) / float(n))
		var p := Vector3(cos(a) * rr, 0.35, sin(a) * rr)
		p.y += stage.height(g.global_position.x + p.x, g.global_position.z + p.z) - g.global_position.y
		mesh(g, sphere, brown, p, Vector3(0.5, 0.06, 0.16), Vector3(0.5, a, 0.4))
		mesh(g, sphere, brown, p + Vector3(0.1, 0.1, 0), Vector3(0.42, 0.05, 0.13), Vector3(-0.3, a + 1.2, 0.5))
	return g


## A light shaft from the canopy to the floor (additive cone, no collider).
func shaft(parent: Node3D, at: Vector3, h := 14.0, alpha := 0.35) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = 0.8
	m.bottom_radius = 1.8
	m.height = h
	m.radial_segments = 12
	m.cap_top = false
	m.cap_bottom = false
	var o := mesh(parent, m, glow_mat(Color(1.0, 0.95, 0.78, alpha)), at + Vector3(0, h * 0.5, 0))
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o


## A hanging curtain (moss or boughs): `strands` vertical ribbons of `w` × `h` m, hanging from local y = h; returns the
## pivot node (rotate its children to part it). Colour by kind.
func curtain(parent: Node3D, w: float, h: float, strands: int, hex: int, hex2: int) -> Node3D:
	var g := Node3D.new()
	g.name = "curtain"
	parent.add_child(g)
	var m1 := mat(hex, "cloth")
	var m2 := mat(hex2, "cloth")
	for i in strands:
		var u := (float(i) / maxf(1.0, strands - 1) - 0.5) * w
		var pivot := Node3D.new()
		pivot.position = Vector3(u, h, 0)
		g.add_child(pivot)
		var len := h * (0.82 + fmod(i * 0.29, 0.18))
		var o := mesh(pivot, box, m1 if i % 2 else m2, Vector3(0, -len * 0.5, fmod(i * 0.11, 0.2) - 0.1), Vector3(w / strands * 1.25, len, 0.05))
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g


## A ring of flowers on a twisted green stem (the crown, the wreath): a detached Node3D to attach to a bone.
## heads: [hex] cycled round the ring; r m; n heads.
func ring(heads: Array, r: float, n: int, stem := 0x4f7a3a, head_r := 0.035) -> Node3D:
	ensure()
	var o := Node3D.new()
	o.name = "e3_ring"
	var sm := mat(stem, "paint")
	for k in 16:
		var a := TAU * k / 16.0
		mesh(o, sphere, sm, Vector3(cos(a) * r, sin(a * 3.0) * 0.006, sin(a) * r), Vector3(0.022, 0.016, 0.022))
	for k in n:
		var a := TAU * (k + 0.5) / n
		var hm := mat(int(heads[k % heads.size()]), "paint")
		var c := Vector3(cos(a) * r, 0.012, sin(a) * r)
		mesh(o, sphere, hm, c, Vector3(head_r, head_r * 0.6, head_r))
		mesh(o, sphere, mat(0xf3d36a, "paint"), c + Vector3(0, head_r * 0.45, 0), Vector3.ONE * head_r * 0.35)
	for c in o.get_children():
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o

