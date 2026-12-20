class_name CraftModels
extends RefCounted
## What a craft part looks like and how it is shaped: the visual (the web prop model, or a port of the web's
## procedural builder), its Jolt collision shapes and the buoyancy cells (systems/craft/part.gd). One spec per type,
## cached; every spawn instantiates its own visual and shares the shapes.
##
## Body origin = the centre of the visual's box (the web kit is "centred on the collider centre"). Sizes and masses
## follow web src/props/prop.js: collider = box / cylinder (along local y) / sphere of the shrunk model box, hull for
## logs (here a cylinder along the log), mass = density × collider volume × MASS_SCALE unless the row gives one.

const MODEL_DIRS := ["res://assets/web/models/props/", "res://assets/web/models/refined/", "res://assets/web/models/nature/",
	"res://assets/web/models/journey/"]

static var _specs: Dictionary = {}
static var _scenes: Dictionary = {}
static var _manifest: Dictionary = {}
static var _look: Script
static var _look_checked := false
static var _mats: Dictionary = {}
static var _tinted: Dictionary = {}   # "<material id>|<tint>" -> tinted copy (shared by every part with that tint)


static func look_cls() -> Script:
	if not _look_checked:
		_look_checked = true
		if ResourceLoader.exists("res://systems/look/look.gd"):
			_look = load("res://systems/look/look.gd")
	return _look


## A toon material when the look exists (web toon()), else a plain one. Cached by colour and surface.
static func mat(c: Color, surface := "wood", emissive := 0.0) -> Material:
	var key := "%s_%s_%.2f" % [c.to_html(), surface, emissive]
	if _mats.has(key):
		return _mats[key]
	var m: Material = null
	var L := look_cls()
	if L and emissive <= 0.0:
		m = L.toon(c, {"surface": surface})
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = c
		sm.roughness = 0.85
		if emissive > 0.0:
			sm.emission_enabled = true
			sm.emission = c
			sm.emission_energy_multiplier = emissive
		m = sm
	_mats[key] = m
	return m


static func manifest_row(asset_id: String) -> Dictionary:
	if _manifest.is_empty():
		var p := "res://assets/web/manifest.json"
		if FileAccess.file_exists(p):
			var v = JSON.parse_string(FileAccess.get_file_as_string(p))
			_manifest = v if v is Dictionary else {"_": 1}
		else:
			_manifest = {"_": 1}
	var r = _manifest.get(asset_id)
	return r if r is Dictionary else {}


static func model_path(asset_id: String) -> String:
	var r := manifest_row(asset_id)
	var f := str(r.get("file", ""))
	if f != "" and ResourceLoader.exists("res://assets/web/" + f):
		return "res://assets/web/" + f
	for d in MODEL_DIRS:
		if ResourceLoader.exists(d + asset_id + ".glb"):
			return d + asset_id + ".glb"
	return ""


## Only the luggage pair opts in. Keep their wood, magic and mass
## rules, with a large brush and a slender handle instead of a board.
const Travel := preload("res://systems/craft/travel_kit.gd")


static func fitted(type: String, pattern: String) -> Dictionary:
	if pattern == "travelling_case" and type == "crate_small":
		if not _specs.has(pattern):
			var suit := _shaped(type, {"mass": 9.0, "shrink": 1.0}, Travel.CASE)
			suit.size = Travel.CASE
			suit.build = Travel.loose_case
			_specs[pattern] = suit
		return _specs[pattern]
	if pattern == "birch_broom" and type == "plank":
		if not _specs.has(pattern):
			var stick := {"mass": 4.0, "surface": "wood", "size": Travel.BESOM, "shapes": [], "cells": _cells(),
				"half": Travel.BESOM * 0.5, "radius": Travel.BESOM.length() * 0.5, "volume": 0.0, "com": Vector3.ZERO,
				"build": Travel.loose_broom}
			_box_part(stick, Vector3(0, 0.015, -0.67), Vector3(0.281, 0.181, 0.579))
			_box_part(stick, Vector3(0, -0.003, -0.317), Vector3(0.112, 0.109, 0.129))
			_box_part(stick, Vector3(0, -0.032, 0.347), Vector3(0.054, 0.054, 1.21), 0.043)
			_specs[pattern] = stick
		return _specs[pattern]
	return spec(type)


static func _box_part(o: Dictionary, centre: Vector3, size: Vector3, pitch := 0.0) -> void:
	var box := BoxShape3D.new()
	box.size = size
	o.shapes.append([box, Transform3D(Basis(Vector3.RIGHT, pitch), centre)])
	var v := size.x * size.y * size.z
	_box_cells(o.cells, centre, size * 0.5, v)
	o.volume += v


## The spec of a part type: {shapes: [[Shape3D, Transform3D]], cells: {c, h, ax, r, v}, volume, mass, com, radius,
## half, size, build: Callable -> Node3D (a new visual), surface}. Shared by all parts of the type.
static func spec(type: String) -> Dictionary:
	if _specs.has(type):
		return _specs[type]
	var def := CraftData.row(type)
	var s := {}
	if str(def.get("build", "")) != "":
		s = _built(type, def)
	else:
		s = _modelled(type, def)
	_specs[type] = s
	return s


static func _modelled(type: String, def: Dictionary) -> Dictionary:
	var aid := str(def.get("model", ""))
	var path := model_path(aid)
	var scl := float(manifest_row(aid).get("scale", 1.0)) * float(def.get("scale", 1.0))
	var rot_y := float(def.get("rotY", 0.0))
	var box := AABB(Vector3(-0.4, -0.4, -0.4), Vector3(0.8, 0.8, 0.8))
	var ps: PackedScene = null
	if path != "":
		if not _scenes.has(path):
			_scenes[path] = load(path)
		ps = _scenes[path]
	if ps:
		var n: Node3D = ps.instantiate()
		n.scale = Vector3.ONE * scl
		n.rotation.y = rot_y
		box = _aabb_of(n)
		n.free()
	var size := box.size
	var centre := box.get_center()
	var spec := _shaped(type, def, size)
	spec.size = size
	if type in ["log", "log_short", "plank"] and ps:
		# Reuse one cut per part type, sized from the actual physical shape.
		# The mesh and material are shared, only the instance can be highlighted.
		var profile: Array = spec.shapes[0]
		var cut := preload("res://systems/craft/hewn_wood.gd").new().cut(profile[0], profile[1].basis)
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://render/ornament.gdshader")
		spec.build = func() -> Node3D:
			var view := MeshInstance3D.new()
			view.mesh = cut
			view.material_override = finish
			return view
		return spec
	spec.build = func() -> Node3D:
		var holder := Node3D.new()
		if ps:
			var m: Node3D = ps.instantiate()
			m.scale = Vector3.ONE * scl
			m.rotation.y = rot_y
			m.position = -centre
			holder.add_child(m)
			var L := look_cls()
			if L:
				L.apply(m, aid)
			if def.has("tint"):
				_tint(m, CraftData.col(def.tint))
		else:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = size
			mi.mesh = bm
			mi.material_override = mat(CraftData.col(def.get("tint"), Color(0.6, 0.45, 0.3)))
			holder.add_child(mi)
		return holder
	return spec


## Collider, buoyancy cells and mass from the model box (web prop.js physical()).
static func _shaped(type: String, def: Dictionary, size: Vector3) -> Dictionary:
	var shrink := float(def.get("shrink", 0.94))
	var shape := str(def.get("shape", "box"))
	var phys := CraftData.material(str(def.get("phys", "wood")))
	var density := float(def.get("density", phys.density))
	var o := {"shapes": [], "cells": _cells(), "volume": 0.0, "com": Vector3.ZERO, "surface": str(def.get("phys", "wood"))}
	var vol := 0.0
	if shape == "hull" or type.begins_with("log"):
		# a log: a cylinder along its longest horizontal axis (it floats lying down and rolls)
		var along_z := size.z >= size.x
		var L := (size.z if along_z else size.x)
		var r := 0.25 * ((size.x if along_z else size.z) + size.y)
		var cy := CylinderShape3D.new()
		cy.radius = r
		cy.height = L
		var xf := Transform3D(Basis.from_euler(Vector3(PI / 2, 0, 0) if along_z else Vector3(0, 0, PI / 2)), Vector3.ZERO)
		o.shapes.append([cy, xf])
		vol = PI * r * r * L
		var ax := 2 if along_z else 0
		for k in 4:
			var t := (k - 1.5) / 4.0 * L
			var c := Vector3(0, 0, t) if along_z else Vector3(t, 0, 0)
			_cell(o.cells, c, Vector3.ZERO, ax, r, L / 8.0, vol / 4.0)
		o.radius = maxf(r, L * 0.5)
		o.half = Vector3(r, r, L * 0.5) if along_z else Vector3(L * 0.5, r, r)
	elif shape == "sphere":
		var r := maxf(size.x, maxf(size.y, size.z)) * 0.5 * shrink
		var sp := SphereShape3D.new()
		sp.radius = r
		o.shapes.append([sp, Transform3D.IDENTITY])
		vol = 4.0 / 3.0 * PI * r * r * r
		_cell(o.cells, Vector3.ZERO, Vector3(r, r, r), 3, r, 0.0, vol)
		o.radius = r
		o.half = Vector3(r, r, r)
	elif shape == "cylinder":
		var r := maxf(size.x, size.z) * 0.5 * shrink
		var h := size.y * shrink
		var cy := CylinderShape3D.new()
		cy.radius = r
		cy.height = h
		o.shapes.append([cy, Transform3D.IDENTITY])
		vol = PI * r * r * h
		for k in 2:
			_cell(o.cells, Vector3(0, (k - 0.5) * h * 0.5, 0), Vector3.ZERO, 1, r, h * 0.25, vol * 0.5)
		o.radius = Vector2(r, h * 0.5).length()
		o.half = Vector3(r, h * 0.5, r)
	else:
		var he := size * 0.5 * shrink
		var bx := BoxShape3D.new()
		bx.size = he * 2.0
		o.shapes.append([bx, Transform3D.IDENTITY])
		vol = 8.0 * he.x * he.y * he.z
		_box_cells(o.cells, Vector3.ZERO, he, vol)
		o.radius = he.length()
		o.half = he
	o.volume = vol
	o.mass = float(def.mass) if def.has("mass") and float(def.mass) > 0.0 else density * vol * CraftData.MASS_SCALE
	return o


static func _cells() -> Dictionary:
	return {"c": PackedVector3Array(), "h": PackedVector3Array(), "ax": PackedInt32Array(), "r": PackedFloat32Array(),
		"l": PackedFloat32Array(), "v": PackedFloat32Array()}


## One buoyancy cell. ax: -1 box (half extents h), 0/1/2 a cylinder segment along that local axis (radius r, half
## length l), 3 a sphere (radius r). v = the volume it displaces when fully under.
static func _cell(cells: Dictionary, c: Vector3, h: Vector3, ax: int, r: float, l: float, v: float) -> void:
	cells.c.append(c)
	cells.h.append(h)
	cells.ax.append(ax)
	cells.r.append(r)
	cells.l.append(l)
	cells.v.append(v)


## A box as eight octant cells (web forces.js: floats level, rocks, rights itself).
static func _box_cells(cells: Dictionary, c: Vector3, he: Vector3, vol: float) -> void:
	for i in 8:
		var s := Vector3(he.x if i & 1 else -he.x, he.y if i & 2 else -he.y, he.z if i & 4 else -he.z) * 0.5
		_cell(cells, c + s, he * 0.5, -1, 0.0, 0.0, vol / 8.0)


static func _aabb_of(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[root, root.transform]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node = it[0]
		var xf: Transform3D = it[1]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var b: AABB = xf * (n as MeshInstance3D).mesh.get_aabb()
			out = b if first else out.merge(b)
			first = false
		for c in n.get_children():
			if c is Node3D:
				stack.append([c, xf * (c as Node3D).transform])
	return out if not first else AABB(Vector3(-0.4, -0.4, -0.4), Vector3(0.8, 0.8, 0.8))


# ---- procedural builders (web props/models.js) ----------------------------------------------------------------------

static func _mesh(m: Mesh, material: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	return mi


static func _boxm(sx: float, sy: float, sz: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return b


static func _cylm(r0: float, r1: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _built(type: String, def: Dictionary) -> Dictionary:
	match type:
		"sail":
			return _sail(def)
		"lantern_post":
			return _lantern_post(def)
	# other procedural props: a plain shape in their colour (web builders are richer; craft only needs the body)
	var col := CraftData.col(def.get("tint"), Color(0.62, 0.46, 0.3))
	var size := Vector3(0.6, 0.6, 0.6)
	match type:
		"crate_small":
			size = Vector3(0.6, 0.55, 0.6)
		"hay":
			size = Vector3(1.0, 0.55, 0.6)
			col = Color("d9b46a")
		"iron_ball":
			size = Vector3(0.6, 0.6, 0.6)
			col = Color("3a3d45")
		"snowball":
			size = Vector3(0.7, 0.7, 0.7)
			col = Color("f4f8ff")
		"ice_block":
			size = Vector3(0.8, 0.8, 0.8)
			col = Color("bfe8ff")
		"firework", "water_jar":
			size = Vector3(0.62, 0.8, 0.62)
			col = Color("d8362c") if type == "firework" else Color("c0703f")
	var o := _shaped(type, def, size)
	o.size = size
	var shape := str(def.get("shape", "box"))
	var surface := str(def.get("el", "wood"))
	o.build = func() -> Node3D:
		var h := Node3D.new()
		var m: Mesh
		if shape == "sphere":
			var sm := SphereMesh.new()
			sm.radius = size.x * 0.5
			sm.height = size.x
			m = sm
		elif shape == "cylinder":
			m = _cylm(size.x * 0.5, size.x * 0.5, size.y, 16)
		else:
			m = _boxm(size.x, size.y, size.z)
		h.add_child(_mesh(m, mat(col, surface), Vector3.ZERO))
		return h
	return o


## 帆: a mast on a cross of two planks, a yard and a cream sailcloth bellied a little to the front (web sail()). The
## cloth faces local +z. Mass as the web (density 0.07 × the shrunk box 1.5 × 2.3 × 1.1); the buoyancy is the wood's
## own small volume, and the centre of mass sits low in the foot and mast, not in the middle of the box.
static func _sail(def: Dictionary) -> Dictionary:
	var size := Vector3(1.5, 2.3, 1.1)
	var c := size * 0.5     # the visual is built from the foot (y = 0); body origin = box centre
	var o := {"shapes": [], "cells": _cells(), "surface": "wood", "size": size}
	var foot_a := BoxShape3D.new()
	foot_a.size = Vector3(1.1, 0.08, 0.2)
	var foot_b := BoxShape3D.new()
	foot_b.size = Vector3(0.2, 0.08, 1.1)
	var mast := BoxShape3D.new()
	mast.size = Vector3(0.1, 2.3, 0.1)
	var cloth := BoxShape3D.new()
	cloth.size = Vector3(1.45, 1.42, 0.08)
	o.shapes.append([foot_a, Transform3D(Basis(), Vector3(0, 0.04 - c.y, 0))])
	o.shapes.append([foot_b, Transform3D(Basis(), Vector3(0, 0.04 - c.y, 0))])
	o.shapes.append([mast, Transform3D(Basis(), Vector3(0, 1.19 - c.y, 0))])
	o.shapes.append([cloth, Transform3D(Basis(), Vector3(0, 1.43 - c.y, 0.08))])
	_box_cells(o.cells, Vector3(0, 0.04 - c.y, 0), Vector3(0.55, 0.04, 0.55), 2.0 * 1.1 * 0.08 * 0.2)
	_cell(o.cells, Vector3(0, 1.19 - c.y, 0), Vector3(0.05, 1.15, 0.05), -1, 0.0, 0.0, 0.1 * 2.3 * 0.1)
	_cell(o.cells, Vector3(0, 1.43 - c.y, 0.08), Vector3(0.72, 0.71, 0.03), -1, 0.0, 0.0, 1.45 * 1.42 * 0.02)
	var shrunk := size * 0.94
	o.volume = 0.0
	for v in o.cells.v:
		o.volume += v
	o.mass = float(def.get("density", 0.07)) * shrunk.x * shrunk.y * shrunk.z * CraftData.MASS_SCALE
	o.com = Vector3(0, 0.7 - c.y, 0)
	o.radius = (size * 0.5).length()
	o.half = size * 0.5
	o.build = func() -> Node3D:
		var h := Node3D.new()
		var root := Node3D.new()
		root.position = -c
		h.add_child(root)
		var wood := mat(Color("a77b52"), "wood")
		var dark := mat(Color("6b4a33"), "wood")
		var cl := mat(Color("f1e6cd"), "cloth")
		var rope := mat(Color("c9a86a"), "cloth")
		root.add_child(_mesh(_boxm(1.1, 0.08, 0.2), dark, Vector3(0, 0.04, 0)))
		root.add_child(_mesh(_boxm(0.2, 0.08, 1.1), dark, Vector3(0, 0.04, 0)))
		root.add_child(_mesh(_cylm(0.045, 0.055, 2.3, 10), wood, Vector3(0, 1.19, 0)))
		root.add_child(_mesh(_boxm(1.5, 0.05, 0.05), wood, Vector3(0, 2.2, 0.02)))
		for y in [2.2, 0.7]:
			var tr := TorusMesh.new()
			tr.inner_radius = 0.046
			tr.outer_radius = 0.074
			tr.rings = 10
			tr.ring_segments = 6
			root.add_child(_mesh(tr, rope, Vector3(0, y, 0)))
		for i in 5:   # the cloth in five panels, bellied forward in the middle
			var u := (i - 2) / 2.0
			var belly := 0.09 * (1.0 - u * u)
			root.add_child(_mesh(_boxm(0.29, 1.42, 0.02), cl, Vector3(u * 0.58, 1.43, 0.06 + belly)))
		return h
	return o


## 灯笼柱 (web lantern_post): post + arm, a ribbed paper lantern with lacquered caps. Fixed (craft sites).
static func _lantern_post(_def: Dictionary) -> Dictionary:
	var o := {"shapes": [], "cells": _cells(), "surface": "wood", "size": Vector3(0.9, 2.5, 0.3), "volume": 0.05,
		"mass": 20.0, "com": Vector3.ZERO, "radius": 1.3, "half": Vector3(0.45, 1.25, 0.15)}
	var cy := CylinderShape3D.new()
	cy.radius = 0.12
	cy.height = 2.34
	o.shapes.append([cy, Transform3D(Basis(), Vector3(0, 1.17, 0))])
	o.build = func() -> Node3D:
		var h := Node3D.new()
		var wood := mat(Color("6b4a33"), "wood")
		var cap := mat(Color("2b2238"), "wood")
		var paper := mat(Color("fff1d6"), "paper")
		h.add_child(_mesh(_cylm(0.075, 0.1, 2.3, 9), wood, Vector3(0, 1.15, 0)))
		h.add_child(_mesh(_boxm(0.72, 0.08, 0.08), wood, Vector3(0.3, 2.22, 0)))
		h.add_child(_mesh(_boxm(0.26, 0.08, 0.26), mat(Color("4a4650"), "stone"), Vector3(0, 0.04, 0)))
		var lan := SphereMesh.new()
		lan.radius = 0.16
		lan.height = 0.38
		h.add_child(_mesh(lan, paper, Vector3(0.62, 1.94, 0)))
		h.add_child(_mesh(_cylm(0.09, 0.09, 0.05, 10), cap, Vector3(0.62, 2.14, 0)))
		h.add_child(_mesh(_cylm(0.09, 0.09, 0.05, 10), cap, Vector3(0.62, 1.74, 0)))
		return h
	return o


## The catalog tint multiplies the model's colours (web prop.js: instance colour = def.tint). One tinted material per
## source material and tint, shared.
static func _tint(n: Node, c: Color) -> void:
	if c.is_equal_approx(Color.WHITE):
		return
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var mi := n as MeshInstance3D
		if mi.material_override:
			mi.material_override = _tinted_mat(mi.material_override, c)
		else:
			for i in mi.mesh.get_surface_count():
				var src: Material = mi.get_active_material(i)
				if src:
					mi.set_surface_override_material(i, _tinted_mat(src, c))
	for ch in n.get_children():
		_tint(ch, c)


static func _tinted_mat(src: Material, c: Color) -> Material:
	var key := "%d|%s" % [src.get_instance_id(), c.to_html(false)]
	var m: Material = _tinted.get(key)
	if m == null:
		m = src.duplicate()
		if m is ShaderMaterial:
			var a = (m as ShaderMaterial).get_shader_parameter("albedo")
			(m as ShaderMaterial).set_shader_parameter("albedo", (a if a is Color else Color.WHITE) * Color(c.r, c.g, c.b, 1.0))
		elif m is BaseMaterial3D:
			(m as BaseMaterial3D).albedo_color *= Color(c.r, c.g, c.b, 1.0)
		_tinted[key] = m
	return m
