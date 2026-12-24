extends RefCounted
## The stones in the meadows round the trial lake (docs/systems/world.md). The bake has one slab there and one heap of plates,
## set down 266 times the same way up. Of their places every second one holds a company of stones now: a large one and two or
## three that have come off it, of six shapes, sunk a third to a half into the turf, turned and tilted freely. They lie where
## the ground falls, never on a way, and they are solid. Read on the plots' worker threads: a chunk's stones follow from its
## places alone.

const Forms := preload("res://systems/regions/forms.gd")
const Kit := preload("res://systems/world/wonder_mesh.gd")
const BAKED := ["im_trial_basin_shore_shelf_1", "im_trial_basin_shore_shelf_moss_2", "im_trial_basin_shore_ledge_3", "im_trial_basin_shore_ledge_moss_4"]
const AREA := Rect2i(1480, -280, 520, 460)      # m: all of them
## half its size (m), how boxy (Forms.sack), how much of its height the turf hides, a lean of its own (rad)
const SHAPES := [
	[Vector3(1.55, 0.72, 1.05), 2.8, 0.38, 0.05],     # a whale's back
	[Vector3(1.02, 0.90, 0.92), 3.7, 0.34, 0.10],     # a block
	[Vector3(1.42, 0.50, 1.00), 4.6, 0.36, 0.26],     # a slab on edge
	[Vector3(0.74, 1.24, 0.66), 3.0, 0.42, 0.16],     # a tooth
	[Vector3(0.86, 0.74, 0.80), 2.5, 0.40, 0.0],      # round
	[Vector3(1.22, 0.80, 0.70), 5.2, 0.46, 0.34]]     # a broken corner
const TONE := Color("a89c88")

var _rows := {}                  # chunk -> the baked slabs' places
var _way := PackedByteArray()    # how far the next way is (0.1 m), a metre and a bit a cell, over AREA
var _step := 2.0
var _wide := 0


## The ways out of the ground's data (half floats: height, distance to a way, to a river, shade).
func survey(data: PackedByteArray, n: int) -> void:
	_step = 5120.0 / n
	_wide = int(AREA.size.x / _step)
	var deep := int(AREA.size.y / _step)
	var i0 := int((AREA.position.x + 2560.0) / _step)
	var j0 := int((AREA.position.y + 2560.0) / _step)
	_way.resize(_wide * deep)
	for j in deep:
		for i in _wide:
			_way[j * _wide + i] = clampi(int(data.decode_half(((j0 + j) * n + i0 + i) * 8 + 2) * 10.0), 0, 255)


func way(x: float, z: float) -> float:
	var i := int((x - AREA.position.x) / _step)
	var j := int((z - AREA.position.y) / _step)
	return _way[j * _wide + i] * 0.1 if i >= 0 and i < _wide and j >= 0 and (j + 1) * _wide <= _way.size() else 25.0


func setup(world, low: bool) -> void:
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://render/field_stone.gdshader")
	skin.set_shader_parameter("moss", 1.0)
	for k in SHAPES.size():
		var s: Array = SHAPES[k]
		var kit := Kit.new()
		var half: Vector3 = s[0]
		Forms.sack(kit, Vector3.UP * half.y * (1.0 - 2.0 * float(s[2])), half, Basis(Vector3.BACK, float(s[3])), TONE, 311 + k, 5 if low else 7, float(s[1]), 1.25)
		for i in kit._p.size():
			kit._uvs[i] = Vector2(0.0, maxf(0.0, kit._p[i].y))      # metres over the turf (field_stone.gdshader)
		var id := "field_stone_%d" % k
		world._protos[id] = {"id": id, "kind": "instanced", "source": "field stone %d" % k}
		world._proto_mesh[id] = [[kit.build(), -1, false, -1, "", 0.0]]
		world._src_looks["field stone %d" % k] = [world._proto_mesh[id][0][0], skin, true]
	for key: String in world._inst:
		for b: Dictionary in world._inst[key].blocks:
			if b.proto == BAKED[0]:
				var f := FileAccess.open(world.DIR + "instances/" + str(world._inst[key].file), FileAccess.READ)
				f.seek(int(b.offset))
				_rows[key] = f.get_buffer(int(b.count) * int(b.stride) * 4).to_float32_array()


## A chunk's stones: [shape, transform, tone, whether it is a large one].
func plan(world, key: String) -> Array:
	var out := []
	var rows: PackedFloat32Array = _rows.get(key, PackedFloat32Array())
	var rng := RandomNumberGenerator.new()
	for i in range(0, rows.size(), 20):
		rng.seed = int(rows[i + 3] * 16.0) * 92821 + int(rows[i + 11] * 16.0)
		if rng.randf() > 0.52:
			continue
		var x := rows[i + 3] + rng.randf_range(-5.0, 5.0)
		var z := rows[i + 11] + rng.randf_range(-5.0, 5.0)
		if way(x, z) < 6.0:
			continue
		var big := 0.85 + 1.15 * rng.randf() ** 2.0
		out.append(_lay(world, rng, x, z, big, 0.12, true))
		for j in rng.randi_range(2, 3):
			var a := rng.randf() * TAU
			var far := big * rng.randf_range(1.5, 2.9)
			var p := Vector2(x + cos(a) * far, z + sin(a) * far)
			if way(p.x, p.y) > 2.5:
				out.append(_lay(world, rng, p.x, p.y, big * rng.randf_range(0.20, 0.50), 0.38, false))
	return out


func _lay(world, rng: RandomNumberGenerator, x: float, z: float, size: float, tilt: float, large: bool) -> Array:
	var up: Vector3 = world.ground_normal(x, z).lerp(Vector3.UP, 0.4).normalized()
	var a := rng.randf() * TAU
	var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3(cos(a), 0.0, sin(a)), rng.randf_range(-tilt, tilt)) * Basis(Vector3.UP, rng.randf() * TAU)
	b = b * Basis.from_scale(Vector3(rng.randf_range(0.85, 1.2), rng.randf_range(0.8, 1.15), rng.randf_range(0.85, 1.2)) * size)
	var tone := rng.randf_range(0.86, 1.1)
	var warm := rng.randf_range(-0.05, 0.05)
	return [rng.randi() % SHAPES.size(), Transform3D(b, Vector3(x, world.height_at(x, z) - 0.04, z)), Color(tone + warm, tone, tone - warm), large]


## The same as rows of MultiMeshes for plots.gd, one a shape: [block, buffer, no ids, no beds].
func blocks(world, key: String) -> Array:
	var bufs: Array[PackedFloat32Array] = []
	bufs.resize(SHAPES.size())
	for s: Array in plan(world, key):
		var t: Transform3D = s[1]
		var c: Color = s[2]
		bufs[s[0]].append_array(PackedFloat32Array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z, c.r, c.g, c.b, 1.0, 0.0, 0.0, 0.0, 0.0]))
	var out := []
	for k in SHAPES.size():
		if not bufs[k].is_empty():
			out.append([{"proto": "field_stone_%d" % k, "kind": "instanced", "stride": 20, "offset": 0, "count": bufs[k].size() / 20}, bufs[k], PackedInt32Array(), null])
	return out


## What of them one walks against and climbs, in the bake's form: [x, y0, y1, z, r, tag, climbable].
func solids(world, key: String, tag: int) -> Array:
	var out := []
	for s: Array in plan(world, key):
		var t: Transform3D = s[1]
		var half: Vector3 = (SHAPES[s[0]][0] as Vector3) * t.basis.get_scale()
		var top := half.y * 2.0 * (1.0 - float(SHAPES[s[0]][2])) * 0.9
		if top < 0.42:
			continue                                 # (a step she takes)
		var r := minf(half.x, half.z) * 0.86
		var along := t.basis.x.normalized() * maxf(0.0, half.x - half.z) * 0.8
		for side: float in [-1.0, 1.0] if along.length() > 0.12 else [0.0]:
			var p := t.origin + along * side
			out.append([p.x, t.origin.y - 1.0, t.origin.y + top, p.z, r, tag, 1])
	return out
