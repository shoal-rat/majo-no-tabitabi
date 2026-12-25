extends RefCounted
## The corrections of data/world_fixes.json to what the bake itself draws. A static chunk is generated and nothing in it
## can be moved, so each tile is corrected as it streams in (called by world.gd):
##   cuts    {chunk: [{wm, box: [x0, y0, z0, x1, y1, z1], why}]}  the triangles of material wm that lie inside the box
##           go, from the picture and from the city's collision shell
##   trees   {chunk: [{proto, at: [x, z], size, yaw, hue, why}]}  a tree of the grove's kit where a baked one was cut; nobody
##           fells it (grove.lone), and the bake's own cylinder stays its trunk
##   kits    {name: {boxes: [[x, y0, y1, z, hx, hz]], cyls: [[x, y0, y1, z, r]]}}  the solids of a drawn thing in its own
##           frame, in the order of the collision bake's rows
##   solids  {chunk: [{kit, at: [x, y, z], yaw, why}]}  where such a thing stands without anything to stop a walker;
##           {drop: true, at: [x, y, z], why} takes the bake's own box there away (its thing was cut)
##   roofs   {chunk: [{at: [x, z], ridge, slope, over: [u, v], why}]}  a house of the country whose box reaches up to the ridge:
##           the box ends at the eaves and the gable roof lies on it as it is drawn (ridge along the box's own x, slope in m
##           per m, over: how far the roof hangs over the walls); {at, top, why} sets the box's height and no more
##   own     [tag]  things the game itself builds, with a solid of their own that goes when they go (a puzzle's heap once it is
##           broken): the bake's copy of that solid would stay behind as an invisible wall

const SLACK := 0.02
const SHELLS := "res://data/shells/%s.bin"     # what the country's landmarks draw and the bake has no solid for (tools/world/shells.py)
const RUNS := "res://data/cut_runs.json"       # which triangles the cuts take, by number (tools/world/cut_runs.gd)

var details := true    # the client's own additions to the landmarks are drawn (countryside.gd), so they are solid
var trees := {}        # chunk -> rows of `trees`
var tags: Array = []   # what the collision bake's cylinders belong to (colliders.json), set before setup()
var _own := {}      # the tags of `own`, by number
var _cuts := {}     # chunk -> {wm: [AABB]}
var _runs := {}     # chunk -> {mesh: {of: how many indices it has, runs: [[first index, how many], ...], shade: the same in its shadow mesh}}
var _boxes := {}    # chunk -> rows for the chunk's body
var _cyls := {}
var _drops := {}    # chunk -> [Vector2]
var _roofs := {}    # chunk -> [row]


func setup(fixes: Dictionary) -> void:
	for tag: String in fixes.get("own", []):
		_own[tags.find(tag)] = true
	var cuts: Dictionary = fixes.get("cuts", {})
	for key: String in cuts:
		var mats: Dictionary = _cuts.get_or_add(key, {})
		for r: Dictionary in cuts[key]:
			var b: Array = r.box
			var at := Vector3(b[0], b[1], b[2])
			mats.get_or_add(int(r.wm), []).append(AABB(at, Vector3(b[3], b[4], b[5]) - at).grow(SLACK))
	trees = fixes.get("trees", {})
	if FileAccess.file_exists(RUNS) and DisplayServer.get_name() != "headless":     # (nothing is drawn there: the tests read the meshes)
		_runs = JSON.parse_string(FileAccess.get_file_as_string(RUNS))
	_roofs = fixes.get("roofs", {})
	var kits: Dictionary = fixes.get("kits", {})
	var solids: Dictionary = fixes.get("solids", {})
	for key: String in solids:
		for s: Dictionary in solids[key]:
			if s.get("drop", false):
				_drops.get_or_add(key, []).append(Vector2(s.at[0], s.at[2]))
				continue
			var kit: Dictionary = kits[s.kit]
			var yaw := float(s.get("yaw", 0.0))
			var to := Transform3D(Basis(Vector3.UP, yaw), Vector3(s.at[0], s.at[1], s.at[2]))
			for b: Array in kit.get("boxes", []):
				var p := to * Vector3(b[0], b[1], b[3])
				_boxes.get_or_add(key, []).append([p.x, p.y, p.y + b[2] - b[1], p.z, b[4], b[5], yaw])
			for c: Array in kit.get("cyls", []):
				var p := to * Vector3(c[0], c[1], c[3])
				_cyls.get_or_add(key, []).append([p.x, p.y, p.y + c[2] - c[1], p.z, c[4]])


## A static chunk before it is shown.
func cut(key: String, chunk: Node3D) -> void:
	if _cuts.has(key):
		_cut(chunk, chunk.transform, _cuts[key], _runs.get(key, {}))


func _cut(n: Node, to: Transform3D, mats: Dictionary, known: Dictionary) -> void:
	var mi := n as MeshInstance3D
	var m := mi.mesh.surface_get_material(0) if mi and mi.mesh else null
	var id := int(m.resource_name.substr(2)) if m and m.resource_name.begins_with("wm") else -1
	if mats.has(id) and not _blank(mi.mesh, known.get(str(mi.name), {})):
		var a := mi.mesh.surface_get_arrays(0)
		var gone := taken(a, to, mats[id])
		var left: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in range(gone.size() - 1, -1, -1):
			left = left.slice(0, gone[k][0]) + left.slice(gone[k][0] + gone[k][1])
		var mesh: ArrayMesh = null                      # a new one: the imported scene is shared by later visits
		if not left.is_empty():
			a[Mesh.ARRAY_INDEX] = left
			mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mesh.surface_set_material(0, m)
		mi.mesh = mesh
	for c in n.get_children():
		if c is Node3D:
			_cut(c, to * (c as Node3D).transform, mats, known)


## Which triangles of a surface lie inside the boxes: runs of its indices, [first, how many].
static func taken(surface: Array, to: Transform3D, boxes: Array) -> Array:
	var v: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var out := []
	for i in range(0, ix.size(), 3):
		if _inside(boxes, to * v[ix[i]], to * v[ix[i + 1]], to * v[ix[i + 2]]):
			if not out.is_empty() and out[-1][0] + out[-1][1] == i:
				out[-1][1] += 3
			else:
				out.append([i, 3])
	return out


## The quick way: triangles known by number fall into one point where they lie, in the video memory. To read a mesh back from
## there stops the frame for 13 ms and more. Not in a browser: WebGL never lets an index buffer be written to by this call,
## so the mesh is read back there, once per chunk while it loads.
static func _blank(mesh: ArrayMesh, known: Dictionary) -> bool:
	if OS.has_feature("web") or known.is_empty() or mesh.surface_get_array_index_len(0) != int(known.of) or mesh.shadow_mesh == null:
		return false
	for one: Array in [[mesh, known.runs], [mesh.shadow_mesh, known.shade]]:
		var wide := 2 if one[0].surface_get_array_len(0) <= 65536 else 4
		for r: Array in one[1]:
			var point := PackedByteArray()
			point.resize(int(r[1]) * wide)
			RenderingServer.mesh_surface_update_index_region(one[0].get_rid(), 0, int(r[0]) * wide, point)
	return true


static func _inside(boxes: Array, a: Vector3, b: Vector3, c: Vector3) -> bool:
	for box: AABB in boxes:
		if box.has_point(a) and box.has_point(b) and box.has_point(c):
			return true
	return false


## A tile of the collision bake as it was read from disk (on any thread), corrected.
func collision(key: String, data) -> Variant:
	if not (data is Dictionary):
		return data
	if data.has("cyls"):
		data.cyls = data.cyls.filter(func(c: Array) -> bool: return c.size() < 6 or not _own.has(int(c[5])))
	if _drops.has(key):
		data.boxes = data.boxes.filter(func(b: Array) -> bool:
			return not _drops[key].any(func(p: Vector2) -> bool: return p.distance_to(Vector2(b[0], b[3])) < 0.02))
	if _boxes.has(key):
		data.boxes = data.get("boxes", []) + _boxes[key]
	if _cyls.has(key):
		data.cyls = data.get("cyls", []) + _cyls[key]
	if _cuts.has(key) and data.has("contacts"):
		data.contacts = _shell(data.contacts, _cuts[key])
	for file: String in [SHELLS % key, SHELLS % (key + "_more")]:
		if FileAccess.file_exists(file) and (details or not file.ends_with("_more.bin")):
			var raw := FileAccess.get_file_as_bytes(file)
			data.contacts = data.get("contacts", PackedVector3Array()) \
					+ raw.slice(4).decompress(raw.decode_u32(0) * 36, FileAccess.COMPRESSION_DEFLATE).to_vector3_array()
	for r: Dictionary in _roofs.get(key, []):
		for b: Array in data.get("boxes", []):
			if Vector2(b[0], b[3]).distance_to(Vector2(r.at[0], r.at[1])) < SLACK:
				if r.has("top"):
					b[2] = float(r.top)
				else:
					b[2] = float(r.ridge) - float(r.slope) * float(b[5])
					data.contacts = data.get("contacts", PackedVector3Array()) + gable(b, r)
	return data


## The two slopes and the two gable ends over a house's box, in world metres.
static func gable(b: Array, r: Dictionary) -> PackedVector3Array:
	var to := Transform3D(Basis(Vector3.UP, float(b[6])), Vector3(b[0], 0.0, b[3]))
	var u := float(b[4]) + float(r.over[0])
	var v := float(b[5]) + float(r.over[1])
	var eaves := float(r.ridge) - float(r.slope) * v
	var out := PackedVector3Array()
	for s: float in [-1.0, 1.0]:
		var a := to * Vector3(-u, r.ridge, 0)
		var c := to * Vector3(u, r.ridge, 0)
		var d := to * Vector3(u, eaves, s * v)
		var e := to * Vector3(-u, eaves, s * v)
		out.append_array(PackedVector3Array([a, c, d, a, d, e] if s < 0.0 else [a, d, c, a, e, d]))
		var x := s * float(b[4])
		var foot := [to * Vector3(x, b[2], -b[5]), to * Vector3(x, b[2], b[5]), to * Vector3(x, r.ridge, 0)]
		out.append_array(PackedVector3Array([foot[0], foot[1], foot[2]] if s < 0.0 else [foot[1], foot[0], foot[2]]))
	return out


func _shell(faces: PackedVector3Array, mats: Dictionary) -> PackedVector3Array:
	for boxes: Array in mats.values():
		var low := INF
		var high := -INF
		for box: AABB in boxes:
			low = minf(low, box.position.y)
			high = maxf(high, box.end.y)
		# from the back, so that what is still to be looked at keeps its place
		for i in range(faces.size() - 3, -1, -3):
			var y := faces[i].y
			if y >= low and y <= high and _inside(boxes, faces[i], faces[i + 1], faces[i + 2]):
				var last := faces.size() - 3   # the order of a shell's triangles means nothing
				for j in 3:
					faces[i + j] = faces[last + j]
				faces.resize(last)
	return faces
