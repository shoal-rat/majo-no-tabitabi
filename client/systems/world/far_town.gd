extends RefCounted
## A town from further off (data/far_town.*, tools/world/far_town.py). Close to the camera every baluster and tile of the
## bake draws itself and its own shadow. A sub-mesh NEAR metres away hands its shadow over to a few thousand large faces and
## one solid per roof, which cost a twentieth; FAR metres away it hands over altogether, to those of its faces that are more
## than a dot from there. See docs/systems/districts.md "City fronts".

const StillShadow := preload("res://systems/world/still_shadow.gd")
const INDEX := "res://data/far_town.json"
const FACES := "res://data/far_town.bin"
const NEAR := {"low": 14.0, "med": 20.0, "high": 30.0, "ultra": 48.0}
const FAR := {"low": 90.0, "med": 125.0, "high": 160.0, "ultra": 240.0}
const STEP := 2.0           # metres the camera moves before the sub-meshes are looked at again

var _index: Dictionary = {}
var _near := 30.0
var _far := 160.0
var _held: Array = []       # [MeshInstance3D, its box in the world, casting now, its far body or null where nothing of it
							# is seen from there, seen as that body now, whether the body is there]
var _jobs: Array = []       # bodies on their way: {task, row, held, lists}
var _eye := Vector3.INF
var _paint: StandardMaterial3D


func _init() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(INDEX)) if FileAccess.file_exists(INDEX) else null
	if doc is Dictionary:
		_index = doc.chunks


func attach(local: Node3D, chunk: Dictionary) -> void:
	var row: Dictionary = _index.get(str(chunk.get("key", "")), {})
	if row.is_empty() or row.hash != chunk.get("hash"):
		return
	if _paint == null:
		_near = NEAR.get(str(G.quality.get("name")), NEAR.high)
		_far = FAR.get(str(G.quality.get("name")), FAR.high)
		_paint = StandardMaterial3D.new()
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _read(row.shade).to_vector3_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var node := MeshInstance3D.new()
	node.name = "FarShade"
	node.mesh = mesh
	node.position.y = row.floor
	node.material_override = _paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	local.add_child(node)
	_held = _held.filter(func(h): return is_instance_valid(h[0]))
	var at := Vector3(chunk.centre[0], 0.0, chunk.centre[1])
	var held := []
	for name: String in row.hand:
		var c := local.get_node_or_null(name) as MeshInstance3D
		if c:
			var box: AABB = c.transform * c.get_aabb()
			held.append([c, AABB(box.position + at, box.size), true, null, false, false])
		else:
			held.append(null)
	_held.append_array(held.filter(func(h): return h != null))
	var job := {"row": row, "held": held, "lists": []}
	job.task = WorkerThreadPool.add_task(_unpack.bind(job), false, "far town")
	_jobs.append(job)
	_eye = Vector3.INF


func _read(at: Dictionary) -> PackedByteArray:
	var file := FileAccess.open(FACES, FileAccess.READ)
	file.seek(int(at.at))
	return file.get_buffer(int(at.size)).decompress(int(at.raw), FileAccess.COMPRESSION_DEFLATE)


## On a worker thread: the bodies of one chunk, the lists of a mesh for every sub-mesh that has one.
func _unpack(job: Dictionary) -> void:
	var raw := _read(job.row.body)
	var n := int(job.row.body.n)
	var tint := Image.create_from_data(n, 1, false, Image.FORMAT_RGBA8, raw.slice(24 * n, 28 * n))
	tint.convert(Image.FORMAT_RGBAF)
	var pos := raw.slice(0, 12 * n).to_vector3_array()
	var nrm := raw.slice(12 * n, 24 * n).to_vector3_array()
	var col := tint.get_data().to_color_array()
	var idx := raw.slice(28 * n).to_int32_array()
	var v := 0
	var i := 0
	for of: Array in job.row.body.of:
		var a := []
		if of[1] > 0:
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = pos.slice(v, v + int(of[0]))
			a[Mesh.ARRAY_NORMAL] = nrm.slice(v, v + int(of[0]))
			a[Mesh.ARRAY_COLOR] = col.slice(v, v + int(of[0]))
			a[Mesh.ARRAY_INDEX] = idx.slice(i, i + int(of[1]))
		job.lists.append(a)
		v += int(of[0])
		i += int(of[1])


## Hang up the last body of a job.
func _hang(job: Dictionary) -> void:
	var a: Array = job.lists.pop_back()
	var h = job.held[job.lists.size()]
	if h != null and is_instance_valid(h[0]):
		h[5] = true
		if not a.is_empty():
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			h[3] = MeshInstance3D.new()
			h[3].name = "Far_" + str(h[0].name)
			h[3].mesh = mesh
			h[3].position.y = job.row.floor
			h[3].material_override = h[0].get_active_material(0)
			h[3].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h[3].visible = false
			h[0].get_parent().add_child(h[3])
	if job.lists.is_empty():
		_jobs.pop_front()
		_eye = Vector3.INF


## Each frame, with at most one new body. all: finish everything now.
func follow(eye: Vector3, all := false) -> void:
	while not _jobs.is_empty():
		var job: Dictionary = _jobs[0]
		if job.task >= 0 and (all or WorkerThreadPool.is_task_completed(job.task)):
			WorkerThreadPool.wait_for_task_completion(job.task)
			job.task = -1
		if job.task < 0:
			_hang(job)
		if not all:
			break
	if eye.distance_squared_to(_eye) < STEP * STEP:
		return
	_eye = eye
	for h in _held:
		if not is_instance_valid(h[0]):
			continue
		var box: AABB = h[1]
		var d := eye.distance_squared_to(eye.clamp(box.position, box.end))
		if (d < _near * _near) != h[2]:
			h[2] = not h[2]
			StillShadow.throw(h[0], h[2])
		if h[5] and (d > _far * _far) != h[4]:
			h[4] = not h[4]
			h[0].visible = not h[4]
			if h[3]:
				h[3].visible = h[4]


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for job in _jobs:
			if job.task >= 0:
				WorkerThreadPool.wait_for_task_completion(job.task)
