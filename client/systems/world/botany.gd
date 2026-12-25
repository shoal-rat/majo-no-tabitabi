extends RefCounted
## Spatially restricted, opaque relief over the streamed flora. One draw per
## nearby species, irrespective of how many 256 m chunks meet at the camera. Plants are gathered every PAD metres she
## moves, a turn of the camera only picks among the gathered groups.
## Keep the source MultiMesh as the authority for felling and char / rewind.
const Shape := preload("res://systems/world/botanical_mesh.gd")
const Surface := preload("res://render/botany.gdshader")
const CELL := 12.0        # m: also the grain in which plants out of view are left out
const PAD := 1.5
var _root: Node3D
var _look: Script
var _prototype: Callable
var _tier := 0
var _meadow: RefCounted
var _cells := {}   # Vector2i -> Array[Group]
var _chunks := {}  # stream key -> Array[Group]
var _batches := {}
var _materials := {}   # source material -> shared near variant
var _at := Vector3.INF
var _near_at := Vector3.INF          # where the groups last gathered their plants
var _around: Array[Group] = []       # the groups with plants within reach
var _planes := Projection.IDENTITY
var _max_range := 0.0
var _templates := {}
var _waiting: Array[Template] = []


class Template:
	var mesh := ArrayMesh.new()
	var shape := Shape.new()
	var task := -1
	var variants: Array[ShaderMaterial] = []
	var reach: float
	var bounds: AABB


class Batch:
	var mm: MultiMesh
	var view: MultiMeshInstance3D
	var reach: float
	var used := 0
	var template: Template

	var rows := PackedFloat32Array()   # the plants drawn, 20 numbers each

	static func _outside(box: AABB, plane: Vector4) -> bool:
		var dir := Vector3(plane.x, plane.y, plane.z)
		return box.get_support(dir).dot(dir) + plane.w < 0.0

	## Upload what `rows` holds, in one piece. Spare slots stay invisible; doubling is rare.
	func publish() -> void:
		used = rows.size() / 20
		if used > mm.instance_count:
			mm.instance_count = maxi(used, mm.instance_count * 2)
		if used > 0:
			rows.resize(mm.instance_count * 20)
			mm.buffer = rows
		mm.visible_instance_count = used


class Group:
	var cell: Vector2i
	var source: MultiMesh
	var batch: Batch
	var ids := PackedInt32Array()
	var xyz := PackedVector3Array()
	var vertical := PackedFloat32Array()
	var buf := PackedFloat32Array()      # the block as it was loaded (shared, not copied)
	var read := false                    # a tree of it was felled or charred: ask the block itself from then on
	var near := PackedFloat32Array()     # the rows of its plants within reach
	var box := AABB()                    # round them, with their leaves

	## Gather the plants within reach of p. Asking a MultiMesh for a row reads the GPU back the first time, a stall of
	## many milliseconds, so the loaded block answers as long as nothing has changed in it.
	func gather(p: Vector3, reach: float) -> void:
		near.clear()
		box = AABB()
		var r2 := reach * reach
		var tall := not vertical.is_empty()
		for j in xyz.size():
			var d := p - xyz[j]
			if tall:
				d.y *= vertical[j]
			if d.length_squared() >= r2:
				continue
			var i := ids[j]
			var a := i * 20
			var xf: Transform3D
			if read or buf.is_empty():
				xf = source.get_instance_transform(i)
				if xf.basis.x.length_squared() < 0.00001:
					continue
				var c := source.get_instance_color(i)
				var u := source.get_instance_custom_data(i)
				near.append_array([xf.basis.x.x, xf.basis.y.x, xf.basis.z.x, xf.origin.x, xf.basis.x.y, xf.basis.y.y, xf.basis.z.y, xf.origin.y,
					xf.basis.x.z, xf.basis.y.z, xf.basis.z.z, xf.origin.z, c.r, c.g, c.b, c.a, u.r, u.g, u.b, u.a])
			else:
				xf = Transform3D(Vector3(buf[a], buf[a + 4], buf[a + 8]), Vector3(buf[a + 1], buf[a + 5], buf[a + 9]),
					Vector3(buf[a + 2], buf[a + 6], buf[a + 10]), Vector3(buf[a + 3], buf[a + 7], buf[a + 11]))
				if xf.basis.x.length_squared() < 0.00001:
					continue
				near.append_array(buf.slice(a, a + 20))
			var leaves := xf * batch.template.bounds
			box = leaves if near.size() == 20 else box.merge(leaves)
		if not near.is_empty():   # and room for a small step or turn of the camera between two looks
			box = box.grow(PAD + 0.52 + 0.064 * batch.reach)

	func distance_squared(p: Vector3, i: int) -> float:
		var delta := p - xyz[i]
		if not vertical.is_empty():
			delta.y *= vertical[i]
		return delta.length_squared()


func setup(parent: Node3D, look: Script, quality: String, meadow: RefCounted, prototype: Callable) -> void:
	if not look:
		return
	_root = parent
	_look = look
	_meadow = meadow
	_prototype = prototype
	_tier = 1 if quality == "low" else 2 if quality == "med" else 3


func _new_batch(id: String, species: String, part: Array, crown: Dictionary, site: bool, fruit: bool, reach: float, trunk: float) -> Batch:
	var key := species + ("_fruit" if fruit else "")
	if not _templates.has(key):
		var job := Template.new()
		var source: Array = part[0].surface_get_arrays(0)
		var branches := PackedVector3Array()
		if trunk > 0.0:
			for p in _prototype.call("flora_" + species):
				if p[4] == "trunk" and int(p[3]) != 5:
					var timber: Array = p[0].surface_get_arrays(0)
					branches = timber[Mesh.ARRAY_VERTEX]
					if timber[Mesh.ARRAY_COLOR] is PackedColorArray:
						job.shape.bark = timber[Mesh.ARRAY_COLOR]
					break
		job.shape.detail = _tier
		job.shape.trunk = trunk
		job.task = WorkerThreadPool.add_task(job.shape.grow.bind(species, source, crown, fruit, branches))
		job.reach = reach
		_templates[key] = job
		_waiting.append(job)
	var batch := Batch.new()
	batch.template = _templates[key]
	var mat := ShaderMaterial.new()
	mat.shader = Surface
	if part[4] in ["plant", "fern", "bush"]:
		_meadow.bind(mat)
	mat.set_shader_parameter("look_noise", _look.noise())
	mat.set_shader_parameter("reach", reach)
	mat.set_shader_parameter("site", site)
	mat.set_shader_parameter("floating", species.begins_with("lily"))
	mat.set_shader_parameter("season_kind", int({"conifer": 1, "broadleaf": 2, "bush": 3, "trunk": 4, "fern": 5, "plant": 6}.get(part[4], 0)))
	mat.set_shader_parameter("season_hue", float(part[5]))
	mat.set_shader_parameter("height", maxf(crown.cy + crown.ry, 0.35 if part[4] == "fern" else 0.1))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = batch.template.mesh
	mm.instance_count = 16
	mm.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.name = "Sprays_" + id
	view.layers = 1 << 17   # leave fine geometry out of water mirror passes
	view.multimesh = mm
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.extra_cull_margin = 0.9
	_root.add_child(view)
	batch.reach = reach
	batch.mm = mm
	batch.view = view
	_max_range = maxf(_max_range, reach)
	return batch


# Bake masks stay untouched until the worker finishes. Settle and shutdown
# wait for the same jobs, including ones whose source chunk has unloaded.
func prepare(wait_all := false) -> void:
	for i in range(_waiting.size() - 1, -1, -1):
		var job := _waiting[i]
		if not wait_all and not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		job.shape.publish(job.mesh)
		job.shape = null
		job.task = -1
		if job.mesh.get_surface_count():
			job.bounds = job.mesh.get_aabb()
			for mat in job.variants:
				mat.set_shader_parameter("botanical_reach", job.reach)
			invalidate()
		job.variants.clear()
		_waiting.remove_at(i)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func undercoat(m: Material, reach: float) -> Material:
	if not m is ShaderMaterial or reach <= 0.0:
		return m
	if not _materials.has(m):
		var variant: ShaderMaterial = m.duplicate()
		variant.set_shader_parameter("botanical_reach", reach)
		_materials[m] = variant
	return _materials[m]


func _thin(src: MultiMeshInstance3D, reach: float, template: Template) -> void:
	src.set_meta("botanical_reach", reach)
	src.material_override = undercoat(src.material_override, reach)
	if template and template.task >= 0 and not template.variants.has(src.material_override):
		src.material_override.set_shader_parameter("botanical_reach", 0.0)
		template.variants.append(src.material_override)


func index_block(key: String, id: String, part: Array, src: MultiMeshInstance3D, buf: PackedFloat32Array, protos: Dictionary) -> void:
	# The atlas id is a sampling detail. Non-atlas crops, aquatic plants
	# and fallen wood belong to this pass too. Preserve solid trunk meshes.
	if not _tier or not (src.material_override is ShaderMaterial):
		return
	var site := id.begins_with("im_siteTree_")
	var species := id.get_slice("_", 2) if site else id.trim_prefix("flora_").trim_suffix("_detail")
	var row: Dictionary = protos.get("flora_" + species, {})
	var crown: Dictionary = row.get("crown", {})
	if crown.is_empty() or (site and not part[2]):
		return
	var wood := species in ["stump", "log1", "logMoss", "fallen1"]
	var tree: bool = row.def.kind == "tree"
	var shrub: bool = part[4] == "bush"
	if wood:
		if part[4] != "trunk":
			return
	elif tree:
		if part[4] == "trunk" and int(part[3]) != 5:
			return
	elif row.def.kind != "plant":
		return
	var fruit := false
	if part[2] and not site:
		for pr in row.parts:
			if int(pr.wm) == int(part[1]) and pr.get("rule") is Dictionary:
				fruit = pr.rule.get("mode") == "mul"
	# A crop's stem and head (or a pad and flower) share one transform.
	# Register a single whole plant, regardless of GLB traversal order.
	var main := part
	if not tree and not shrub and not wood and row.parts.size() > 1:
		for other in _prototype.call("flora_" + species):
			if int(other[1]) == int(row.parts[0].wm):
				main = other
				break
	var reach := 10.0
	if tree:
		reach = clampf(23.0 + maxf(crown.rx, crown.rz) * 1.62, 25.0, 68.0)
	elif shrub or wood:
		reach = 16.0
	elif species in ["wheat", "lavender"]:
		reach = 8.0
	reach *= [0.0, 0.49, 0.74, 1.0][_tier]
	var kind := ("site_" if site else "") + species + ("_fruit" if fruit else "")
	if not _batches.has(kind):
		var primary := main
		if id.ends_with("_detail"):
			for other in _prototype.call("flora_" + species):
				if other[4] == part[4] and (other[2] or int(other[3]) == 5):
					primary = other
					break
		_batches[kind] = _new_batch(kind, species, primary, crown, site, fruit, reach, float(row.def.get("trunkR", 0.0)))
	var batch: Batch = _batches[kind]
	if not wood:
		_thin(src, reach, batch.template)
	if id.ends_with("_detail") or main[0] != part[0]:
		return
	src.set_meta("spray_batch", kind)
	if not _chunks.has(key):
		_chunks[key] = []
	var by_cell := {}
	for i in src.multimesh.instance_count:
		var a := i * 20
		var p := Vector3(buf[a + 3], buf[a + 7], buf[a + 11])
		var cell := _cell(p)
		var group: Group = by_cell.get(cell)
		if not group:
			group = Group.new()
			group.batch = batch
			group.cell = cell
			group.source = src.multimesh
			group.buf = buf
			by_cell[cell] = group
			_chunks[key].append(group)
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(group)
		group.ids.append(i)
		group.xyz.append(p)
		# The near envelope is taller, never wider, for scaled trees.
		# Herbs keep an ordinary sphere with no per-instance scale data.
		if tree or wood:
			var size := Vector3(buf[a + 1], buf[a + 5], buf[a + 9]).length()
			group.vertical.append(1.0 / clampf(size, 1.0, 2.35))
		if _at.is_finite() and group.distance_squared(_at, group.ids.size() - 1) < (reach + PAD) * (reach + PAD):
			invalidate()


# The one tree leaving its batch keeps the same foliage through the entire
# fall and reversal. Craft recolours both copies from the original pigments.
func on_pivot(pivot: Node3D, src: MultiMeshInstance3D, copy: MultiMeshInstance3D) -> void:
	var batch: Batch = _batches.get(src.get_meta("spray_batch", ""))
	if not batch:
		return
	var twig := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = batch.mm.mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, copy.multimesh.get_instance_transform(0))
	twig.multimesh = mm
	twig.material_override = batch.view.material_override
	twig.layers = batch.view.layers
	twig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	twig.extra_cull_margin = copy.extra_cull_margin
	twig.set_meta("cu", copy.get_meta("cu"))
	pivot.add_child(twig)


func drop(key: String) -> void:
	if not _chunks.has(key):
		return
	for g: Group in _chunks[key]:
		var groups: Array = _cells[g.cell]
		groups.erase(g)
		if groups.is_empty():
			_cells.erase(g.cell)
	_chunks.erase(key)
	invalidate()


func invalidate() -> void:
	_at = Vector3.INF
	_near_at = Vector3.INF


## A tree in this block has been felled, charred or stood up again.
func changed(source: MultiMesh) -> void:
	for key in _chunks:
		for g: Group in _chunks[key]:
			if g.source == source:
				g.read = true
	invalidate()


static func _turned(a: Vector4, b: Vector4) -> bool:
	return Vector3(a.x, a.y, a.z).distance_squared_to(Vector3(b.x, b.y, b.z)) > 0.0036


func follow(p: Vector3, planes := Projection.IDENTITY) -> void:
	if not _tier:
		return
	if p.distance_squared_to(_at) < PAD * PAD and not (_turned(planes.x, _planes.x) or _turned(planes.y, _planes.y) or _turned(planes.z, _planes.z) or _turned(planes.w, _planes.w)):
		return
	_at = p
	_planes = planes
	if p.distance_squared_to(_near_at) >= PAD * PAD:
		_near_at = p
		_around.clear()
		var c := _cell(p)
		var radius := ceili((_max_range + PAD) / CELL)
		for z in range(c.y - radius, c.y + radius + 1):
			for x in range(c.x - radius, c.x + radius + 1):
				for g: Group in _cells.get(Vector2i(x, z), []):
					if g.batch.template.task >= 0:
						continue
					g.gather(p, g.batch.reach + PAD)
					if not g.near.is_empty():
						_around.append(g)
	for id in _batches:
		if _batches[id]:
			(_batches[id] as Batch).rows.clear()
	var cull := planes != Projection.IDENTITY
	for g in _around:
		if cull and (Batch._outside(g.box, planes.x) or Batch._outside(g.box, planes.y) or Batch._outside(g.box, planes.z) or Batch._outside(g.box, planes.w)):
			continue
		g.batch.rows.append_array(g.near)
	for id in _batches:
		var batch: Batch = _batches[id]
		if batch and (batch.used > 0 or not batch.rows.is_empty()):
			batch.publish()
