extends SceneTree
## The clearance and lighting tools use the same cast and rest-model fitting order.
const Cast := preload("res://tools/look/bake_actor_light.gd")
const Cache := preload("res://actors/clearance.gd")
var _rows := {}
var _actor
var _pose


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var write := args.has("--write-clearance")
	if not args.has("--nosave") or write == args.has("--check-clearance"):
		push_error("Use --nosave with --write-clearance or --check-clearance")
		quit(1)
		return
	_actor = load("res://actors/actor.gd")
	_pose = load("res://actors/actor_pose.gd")
	var ok := _each(write)
	quit(0 if ok else 1)


func _each(write: bool) -> bool:
	var variants := 0
	for name in Cast.CAST + Cast.OTHERS:
		var journey: bool = name in Cast.CAST
		var id: String = "char_" + name if journey else name
		var path: String = "res://assets/web/models/%s/%s.glb" % ["journey" if journey else "chars", name]
		if not ResourceLoader.exists(path):
			return false
		_rows[id] = {}
		for tier in ["high", "low"]:
			root.get_node("G").quality = {"name": tier}
			var model := (load(path) as PackedScene).instantiate()
			var a = _actor.new()
			var ok := _measure(model, id, a, write)
			a.free()
			if not ok:
				push_error("Clearance mismatch for %s (%s)" % [id, tier])
				return false
		variants += _rows[id].size()
	if write:
		var data := var_to_bytes({"version": Cache.VERSION, "patterns": _rows})
		var f := FileAccess.open(Cache.PATH, FileAccess.WRITE)
		if not f or not f.store_buffer(Cache.Shape.digest(data).hex_decode()) or not f.store_buffer(data):
			return false
		f.close()
	elif _rows != Cache._patterns:
		return false
	print("[clearance] ", _rows.size(), " rigs, ", variants, " measured cuts ", "written" if write else "verified")
	return true


## Deliberately bypass the runtime lookup and calculate all measurements anew.
func _measure(m: Node3D, id: String, a, write: bool) -> bool:
	a.add_child(m)
	a.asset_id = id
	a.model = m
	_actor.fit_rest_mesh(m, id)
	var sk := m.find_child("Skeleton3D", true, false) as Skeleton3D
	var meshes := m.find_children("*", "MeshInstance3D", true, false)
	var key := Cache.layout(sk, meshes)
	if key.is_empty():
		return false
	var count: int = _pose.ENV_NB * _pose.ENV_NS
	if not write and Cache.find(id, sk, meshes, count).is_empty():
		return false
	a.skeleton = sk
	for mi: MeshInstance3D in meshes:
		if mi.mesh and mi.mesh.get_blend_shape_count() >= 5:
			a._face_mesh = mi
			break
	a._drape_long_cloth()
	var panels := PackedStringArray()
	for mi in a._cloth_mis:
		panels.append(str(mi.name))
	var pose = _pose.new()
	a.pose = pose
	sk.add_child(pose)
	a._hand_envelope()
	if pose.body_env.size() != count or pose.body_rest.size() != count:
		return false
	var row := {"reach": pose.body_env, "rest": pose.body_rest, "arm": pose.arm_r,
		"cuff": pose.cuff_r, "hat": a._hat_brim(), "panels": panels, "mesh": _geometry(meshes)}
	if _rows[id].has(key) and _rows[id][key] != row:
		return false
	_rows[id][key] = row
	return true


static func _geometry(meshes: Array) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	for mi: MeshInstance3D in meshes:
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			for key in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				if a[key] != null and a[key].size() > 0:
					h.update(a[key].to_byte_array())
	return h.finish().hex_encode()
