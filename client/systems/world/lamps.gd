extends RefCounted
## Lamp pools by night: port of the web's light r3 (web src/world/sky.js updateLampPools, render/veilhook.js lamp block).
## The glowing lanterns (web glow materials: MeshBasicMaterial, not tone mapped, bright: warm flames and the City of
## Magic's pale witch lights; materials.json rows) light the ground and walls round them with no light objects: their positions come from the baked chunk geometry
## (each lantern mesh's vertices clustered in 0.5 m cells; every compact cluster is one lamp), and every lamp near the
## camera is splatted into a 128 x 128 m camera-centred map (1 m texels, snapped to 8 m) that render/lamps.gdshaderinc
## reads (globals mv_lamp_map / mv_lamp_box). Fixed shader cost, no per-lamp loop, no shadow, no popping.
## Only by night (smoothstep(.45, .85) of the sky's night / eclipse); the map is re-baked only when it moves or the
## lamp set changes. Owned by systems/world/world.gd (update each frame); see docs/systems/world.md.

const RES := 128
const CELL := 1.0
const SNAP := 8.0
const CS := 0.5            # clustering cell (m)
const SCAN_S := 1.5        # look for new lantern meshes every 1.5 s
const BUDGET_US := 3000    # clustering time per frame
const CHECK := 6           # frames between looks at the lamp set while the camera stays in its square
const LUM := Vector3(0.2126, 0.7152, 0.0722)

var lamps: Array = []      # [x, y, z, reach, size, colour (linear Vector3), born, node, node origin]
var used := 0
var bakes := 0
var night_k := 0.0
var _ids := {}             # lantern material id -> its colour (linear)
var _seen := {}            # instance ids of meshes already looked at
var _queue: Array = []     # [MeshInstance3D, surface, colour]
var _img: Image
var _tex: ImageTexture
var _acc := PackedFloat32Array()
var _box := Vector4(0.0, 0.0, 1.0 / (RES * CELL), 0.0)
var _ox := 1e9
var _oz := 1e9
var _sig := -1.0
var _t := 0.0
var _frame := 0
var _last := -99
var _ramp := false
var _scan_t := 99.0
var _ready := false


## web isLampMat: a glow material (basic, not tone mapped, not faded out) of a warm, bright colour; also the pale blue
## globes on the City of Magic's posts and over its fountain.
static func is_lamp_row(row: Dictionary) -> bool:
	if str(row.get("type", "")) != "MeshBasicMaterial" or row.get("toneMapped", true) != false:
		return false
	if row.get("transparent", false) and float(row.get("opacity", 1.0)) < 0.5:
		return false
	var ud: Dictionary = row.get("userData", {}) if row.get("userData") is Dictionary else {}
	var c: Array = row.get("colorLinear", [0, 0, 0])
	if ud.get("glowAtFullStrength") is Array:
		c = ud["glowAtFullStrength"]   # town lamps register by their full colour (web)
	return (float(c[0]) > 0.9 and float(c[0]) >= float(c[2]) * 1.6 and float(c[0]) + float(c[1]) > 1.3
		or float(c[2]) > 1.2 and float(c[1]) > 1.0 and float(c[2]) > float(c[0]) * 2.0)


## web lampColour: the pool colour of a lamp (linear x strength), its hue pushed toward amber. A witch light is weaker and
## keeps its own cold green-blue: the street reads as warm doors and windows between cool posts.
static func lamp_colour(mc: Vector3, size: float) -> Vector3:
	var m := maxf(maxf(mc.x, mc.y), maxf(mc.z, 1e-3))
	var k := minf(1.0, m / 2.4) * 5.0 * minf(1.0, maxf(0.3, size / 0.9))
	if mc.z > mc.x * 2.0:
		return Vector3(0.34, 0.68, 1.0) * (k * 0.70)
	return Vector3(k, minf(0.78, maxf(mc.y / m * 0.96, 0.49)) * k, minf(0.39, maxf(mc.z / m * 0.68, 0.19)) * k)


func _setup(rows: Array) -> void:
	_ready = true
	for row in rows:
		if row is Dictionary and is_lamp_row(row):
			var c: Array = row.get("colorLinear", [1, 1, 1])
			_ids[int(row.get("id", -1))] = Vector3(float(c[0]), float(c[1]), float(c[2]))
	_img = Image.create_empty(RES, RES, false, Image.FORMAT_RGBAH)
	_tex = ImageTexture.create_from_image(_img)
	_acc.resize(RES * RES * 4)
	RenderingServer.global_shader_parameter_set("mv_lamp_map", _tex)
	RenderingServer.global_shader_parameter_set("mv_lamp_box", _box)


## Each frame: cam = camera position, night = the sky's night (max of night and eclipse x .8), world = systems/world
## (its material rows, static chunks and story parts are where the lanterns are).
func update(cam: Vector3, night: float, dt: float, world: Object) -> void:
	if not _ready:
		var rows: Array = world.get("_mat_rows") if world else []
		if rows.is_empty():
			return
		_setup(rows)
	var k := smoothstep(0.45, 0.85, night)
	if k != night_k:
		night_k = k
		_box.w = k
		RenderingServer.global_shader_parameter_set("mv_lamp_box", _box)
	if k <= 0.0 or _ids.is_empty():
		return
	_t += dt
	_frame += 1
	_scan_t += dt
	if _scan_t > SCAN_S:
		_scan_t = 0.0
		_scan((world.get("_static") as Dictionary).values() + (world.get("_part_nodes") as Dictionary).values())
	if not _queue.is_empty():
		var t0 := Time.get_ticks_usec()
		while not _queue.is_empty() and Time.get_ticks_usec() - t0 < BUDGET_US:
			var q: Array = _queue.pop_back()
			if is_instance_valid(q[0]):
				cluster(q[0], q[1], q[2])
	_bake(cam)


## Districts are persistent across chunk swaps. Register their fixtures once.
func register_districts(node: Node3D) -> void:
	_scan([node])


func _scan(roots: Array) -> void:
	lamps = lamps.filter(func(l): return is_instance_valid(l[7]))       # chunks left behind take theirs along
	var stack: Array = roots.duplicate()
	while not stack.is_empty():
		var n = stack.pop_back()
		if not is_instance_valid(n):
			continue
		# Procedural porch / festoon batches already know the exact lantern
		# centres. Read those once per batch, with the same lifetime checks.
		if n is GeometryInstance3D and n.has_meta("lanterns"):
			var source := n as GeometryInstance3D
			var uid := source.get_instance_id()
			if not _seen.has(uid):
				_seen[uid] = true
				_place(source.get_meta("lanterns"), source, source.get_meta("lamp_size", 0.63))
		elif n is MeshInstance3D:
			var id := (n as Object).get_instance_id()
			if not _seen.has(id):
				_seen[id] = true
				var mi := n as MeshInstance3D
				if mi.mesh and mi.mesh.has_meta("lamps"):       # atelier_mesh.gd noted where it hung them
					_place(mi.mesh.get_meta("lamps"), mi)
				elif mi.mesh:
					for s in mi.mesh.get_surface_count():
						var m := mi.mesh.surface_get_material(s)
						var nm: String = m.resource_name if m else ""
						if nm.begins_with("wm") and _ids.has(int(nm.substr(2))):
							_queue.append([mi, s, _ids[int(nm.substr(2))]])
		for c in (n as Node).get_children():
			stack.append(c)


func _place(points: PackedVector3Array, source: Node3D, size := 0.63) -> void:
	var xf := source.global_transform
	for p in points:
		var pos := xf * p
		lamps.append([pos.x, pos.y, pos.z, 5.2, size, Vector3(1.78, 0.82, 0.28), _t, source, xf.origin])


## web clusterLamps: one lamp per compact cluster of a lantern surface's vertices (0.5 m cells, 26-connected); sheets
## of windows, strips and panes (more than 64 cells, longer than 1.7 m or thinner than 0.14 m) are not lanterns.
func cluster(mi: MeshInstance3D, surface: int, colour: Vector3) -> void:
	var arr := mi.mesh.surface_get_arrays(surface)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if pos.size() > 400000:
		return
	var xf := mi.global_transform
	var cells := {}
	for v in pos:
		var w := xf * v
		var key := Vector3i(floori(w.x / CS), floori(w.y / CS), floori(w.z / CS))
		var c = cells.get(key)
		if c == null:
			cells[key] = [w, w, false]
		else:
			c[0] = (c[0] as Vector3).min(w)
			c[1] = (c[1] as Vector3).max(w)
	for key0 in cells:
		var c0: Array = cells[key0]
		if c0[2]:
			continue
		c0[2] = true
		var stack: Array = [key0]
		var lo: Vector3 = c0[0]
		var hi: Vector3 = c0[1]
		var n := 0
		while not stack.is_empty():
			var kk: Vector3i = stack.pop_back()
			var cc: Array = cells[kk]
			n += 1
			lo = lo.min(cc[0])
			hi = hi.max(cc[1])
			if n > 64:
				continue
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					for dz in [-1, 0, 1]:
						var nk := kk + Vector3i(dx, dy, dz)
						var nb = cells.get(nk)
						if nb != null and not nb[2]:
							nb[2] = true
							stack.append(nk)
		var sz := hi - lo
		var mx := maxf(sz.x, maxf(sz.y, sz.z))
		var mn := minf(sz.x, minf(sz.y, sz.z))
		if n > 64 or mx > 1.7 or mn < 0.14:
			continue
		var mid := (lo + hi) * 0.5
		lamps.append([mid.x, mid.y, mid.z, minf(6.0, 2.4 + mx * 3.0), mx, colour, _t, mi, xf.origin])


## web lampAlive: a lamp counts while its mesh is in the tree, shown, and has not moved.
static func alive(l: Array) -> bool:
	var mi = l[7]
	if not is_instance_valid(mi) or not (mi as Node3D).is_inside_tree() or not (mi as Node3D).is_visible_in_tree():
		return false
	return ((mi as Node3D).global_transform.origin - (l[8] as Vector3)).length() < 0.01


func _bake(cam: Vector3) -> void:
	var size := RES * CELL
	var ox := roundf((cam.x - size * 0.5) / SNAP) * SNAP
	var oz := roundf((cam.z - size * 0.5) / SNAP) * SNAP
	if ox == _ox and oz == _oz and not _ramp and _frame % CHECK != 0:
		return
	var sig := lamps.size() * 7.13
	var ramp := false
	for i in lamps.size():
		var l: Array = lamps[i]
		if l[0] < ox - 6.0 or l[0] > ox + size + 6.0 or l[2] < oz - 6.0 or l[2] > oz + size + 6.0:
			continue
		if not alive(l):
			sig += i * 0.37
			continue
		if _t - float(l[6]) < 0.8:
			ramp = true
		sig += (l[5] as Vector3).x * (i + 1) * 0.011 + (l[5] as Vector3).y * 0.7
	var moved := ox != _ox or oz != _oz
	var changed := absf(sig - _sig) > 1e-6 or ramp or (_ramp and not ramp)
	if not moved and (not changed or _frame - _last < 3):
		return
	_last = _frame
	_ramp = ramp
	_ox = ox
	_oz = oz
	_sig = sig
	_acc.fill(0.0)
	used = 0
	for l in lamps:
		if l[0] < ox - 6.0 or l[0] > ox + size + 6.0 or l[2] < oz - 6.0 or l[2] > oz + size + 6.0 or not alive(l):
			continue
		var fade := minf(1.0, (_t - float(l[6])) / 0.8)
		var lc := lamp_colour(l[5], float(l[4]))
		var lum := lc.dot(LUM) * fade
		if lum <= 0.0:
			continue
		used += 1
		var r: float = l[3]
		var r2 := r * r
		var gx: float = (float(l[0]) - ox) / CELL - 0.5
		var gz: float = (float(l[2]) - oz) / CELL - 0.5
		var i0 := maxi(0, ceili(gx - r / CELL))
		var i1 := mini(RES - 1, floori(gx + r / CELL))
		var j0 := maxi(0, ceili(gz - r / CELL))
		var j1 := mini(RES - 1, floori(gz + r / CELL))
		for j in range(j0, j1 + 1):
			var dz := (j - gz) * CELL
			for ii in range(i0, i1 + 1):
				var dx := (ii - gx) * CELL
				var q := (dx * dx + dz * dz) / r2
				if q >= 1.0:
					continue
				var f := (1.0 - q) * (1.0 - q) * fade   # a broad core, a soft rim
				var o := (j * RES + ii) * 4
				_acc[o] += lc.x * f
				_acc[o + 1] += lc.y * f
				_acc[o + 2] += lc.z * f
				_acc[o + 3] += lum * f * float(l[1])
	_img.set_data(RES, RES, false, Image.FORMAT_RGBAF, _acc.to_byte_array())
	_img.convert(Image.FORMAT_RGBAH)
	_tex.update(_img)
	_box.x = ox
	_box.y = oz
	RenderingServer.global_shader_parameter_set("mv_lamp_box", _box)
	bakes += 1
