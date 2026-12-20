extends RefCounted
## Instanced fire meshes: many burning cells (the 2 m grass-fire grid, burning props) in one instanced draw
## (fx_flame.gdshader). set_cell(i, pos, size, strength[, layer, aspect]) each time a cell changes; strength 0 hides it.
## Also the timed tongues of a fireball bloom (web elements/flames.js burst + emitTimed): bloom(pos, normal, R, big).

const FX_LAYER := 1 << 19      # render layer 20: every fx mesh (decals skip it)
const EMBER := 10              # Flames.set_loop kinds (fx_flame.gdshader custom z)
const SMOKE := 11
const GLOW := 12

const SHADER := preload("res://systems/fx/fx_flame.gdshader")
const Ribbons := preload("res://systems/fx/ribbons.gd")


class Flames:
	extends RefCounted
	var _f
	var _mm: MultiMesh
	var _mmi: MultiMeshInstance3D
	var _max := 0
	var thermal := false # Timed tongues use stable random phases through slot swaps.
	var grass := false   # Set once before filling a ground-fire handle. Only the GPU tag differs.
	var _last := PackedVector4Array()   # last pos + size, strength per cell (skip unchanged writes)
	var _last2 := PackedVector2Array()  # last layer, aspect per cell
	var _seeds := PackedFloat32Array()  # allocated only for mobile tongues
	var removed := false
	var count: int:
		get: return _mm.visible_instance_count if _mm else 0
		set(v):
			if _mm:
				_mm.visible_instance_count = clampi(v, 0, _max)
				# a scene teardown can free the node before the handle is removed
				if is_instance_valid(_mmi):
					_mmi.visible = _mm.visible_instance_count > 0   # nothing to draw: no draw call

	## Layer -1 lets the seed choose between back, middle and front.
	## Height follows strength for zero aspect or size times the absolute
	## aspect for a fixed tongue. A negative aspect selects a sheltered grate.
	func set_cell(i: int, pos: Vector3, size: float, strength: float, layer := -1, aspect := 0.0, phase := 0.0) -> void:
		if removed or i < 0 or i >= _max:
			return
		var key := Vector4(pos.x + size * 1000.0, pos.y, pos.z, strength)
		var key2 := Vector2(layer, aspect)
		if _last[i] == key and _last2[i] == key2 and (not thermal or _seeds[i] == phase):
			return
		_last[i] = key
		_last2[i] = key2
		var seed := float(i % 97) / 97.0
		var band := float(layer + (5 if grass and layer >= 0 else 1))
		if thermal:
			_seeds[i] = phase
			seed = phase
			band = -2.0 - layer
		var s := maxf(size, 0.01)
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), pos))
		_mm.set_instance_custom_data(i, Color(clampf(strength, 0.0, 1.5), seed, band, aspect))
		if i >= _mm.visible_instance_count:
			_mm.visible_instance_count = i + 1
			if is_instance_valid(_mmi):
				_mmi.visible = true

	## The same draw also carries sparks, smoke and light. EMBER / SMOKE loops at `pos` (the
	## source's foot), `heat` = ember heat or smoke density (0 hides), `a` = (spread m, rise m, puff size m), `b` = (wind
	## x, wind z m/s, rate 1/s), `swirl` in metres (negative for confined hearth sparks). GLOW lights a patch `a.x` by `a.y` m, `heat` its light
	func set_loop(i: int, kind: int, pos: Vector3, seed: float, heat: float, a := Vector3.ZERO, b := Vector3.ZERO, swirl := 0.0) -> void:
		if removed or i < 0 or i >= _max:
			return
		var key := Vector4(pos.x + a.x * 1000.0 + b.z * 1e5, pos.y + a.y * 1000.0 + swirl * 1e5, pos.z + a.z * 1000.0, heat + seed * 100.0)
		var key2 := Vector2(kind + b.x * 0.001, b.y)
		if _last[i] == key and _last2[i] == key2:
			return
		_last[i] = key
		_last2[i] = key2
		_mm.set_instance_transform(i, Transform3D(Basis(a, b, Vector3(swirl, 0.0, 0.0)), pos))
		_mm.set_instance_custom_data(i, Color(maxf(heat, 0.0), seed, float(kind), 0.0))
		if i >= _mm.visible_instance_count:
			_mm.visible_instance_count = i + 1
			if is_instance_valid(_mmi):
				_mmi.visible = true

	func remove() -> void:
		if removed:
			return
		removed = true
		if _f:
			_f._free(self)
			_f = null


var root: Node3D
var now := 0.0
var _mat: ShaderMaterial
var _mesh: Mesh
var _live: Array = []

# fireball blooms: timed tongues in their own handle (web flames.js spawn / emitTimed), parallel arrays, no per-frame
# allocation
const BLOOM_MAX := 48
const PUFF_MAX := 12                   # bloom smoke cards: slots [0, PUFF_MAX), tongues after them
var _bl: Flames = null
var _bn := 0
var _sn := 0
var _st0 := PackedFloat32Array()       # smoke: birth, duration, base, velocity, width, seed
var _sd := PackedFloat32Array()
var _sp := PackedVector3Array()
var _sv := PackedVector3Array()
var _sw := PackedFloat32Array()
var _ss := PackedFloat32Array()
var _bt0 := PackedFloat32Array()       # birth (s, may lie ahead: a delay)
var _bd := PackedFloat32Array()        # duration (s)
var _bp := PackedVector3Array()        # base
var _bv := PackedVector3Array()        # velocity (m/s, travelled with the web's decelerating curve)
var _bw := PackedVector3Array()        # width, height, heat
var _seed_phase := 0.0
var _phase := PackedFloat32Array()
var _blay := PackedInt32Array()        # layer 0 back / 1 middle / 2 front


## One instanced draw. UV.x selects vapour / glow (0), a closed tongue
## (1..3) or a solid spark (4). Unused primitives collapse before raster.
static func combustion_mesh() -> ArrayMesh:
	var pos := PackedVector3Array([
		Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)
	])
	var uv := PackedVector2Array()
	uv.resize(4)
	var idx := PackedInt32Array([0, 1, 2, 0, 2, 3])
	for k in range(1, 5):
		var spark := k == 4
		var sides := 4 if spark else (8 if k == 1 else 6)
		var rings := 1 if spark else (6 if k == 1 else 4)
		var foot := pos.size()
		pos.append(Vector3.ZERO)
		uv.append(Vector2(k, 0))
		for row in rings:
			var y := (row + 1.0) / (rings + 1.0)
			var radius := 0.5 if spark else 0.52 * pow(sin(PI * pow(y, 0.65)), 0.52) * (1.0 - 0.58 * y)
			var base := pos.size()
			for j in sides:
				var a := TAU * j / sides + 0.38 * y
				pos.append(Vector3(cos(a) * radius, y, sin(a) * radius))
				uv.append(Vector2(k, y))
				var i := base + j
				var n := base + (j + 1) % sides
				if row == 0:
					idx.append_array(PackedInt32Array([foot, n, i]))
				else:
					idx.append_array(PackedInt32Array([i - sides, n - sides, n, i - sides, n, i]))
		var tip := pos.size()
		pos.append(Vector3.UP)
		uv.append(Vector2(k, 1))
		for j in sides:
			idx.append_array(PackedInt32Array([tip - sides + j, tip - sides + (j + 1) % sides, tip]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


func setup(parent: Node3D) -> void:
	root = parent
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mesh = combustion_mesh()


func add(n: int) -> Flames:
	var h := Flames.new()
	h._f = self
	h._max = clampi(n, 1, 4096)
	h._mm = MultiMesh.new()
	h._mm.transform_format = MultiMesh.TRANSFORM_3D
	h._mm.use_custom_data = true
	h._mm.mesh = _mesh
	h._mm.instance_count = h._max
	h._mm.visible_instance_count = 0
	h._last.resize(h._max)
	h._last2.resize(h._max)
	for i in h._max:
		h._last[i] = Vector4(INF, 0, 0, 0)
		h._mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	h._mmi = MultiMeshInstance3D.new()
	h._mmi.layers = FX_LAYER
	h._mmi.multimesh = h._mm
	h._mmi.material_override = _mat
	h._mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h._mmi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	h._mmi.visible = false
	root.add_child(h._mmi)
	_live.append(h)
	return h


func _free(h: Flames) -> void:
	_live.erase(h)
	if is_instance_valid(h._mmi):
		h._mmi.visible = false   # gone this frame, not at the frame's end
		h._mmi.queue_free()
		h._mmi = null
	h._mm = null


func update(t: float) -> void:
	now = t
	_mat.set_shader_parameter("now", now)
	if _bn > 0 or _sn > 0:
		_bloom_step()


## A fireball bloom on a surface (web elements/flames.js burst): three fat tongues rise out of the blast (R x 2.3 wide,
## R x 2.7 tall, the longest .83 s for a big one) and 8 (big) / 5 tongues lick out round it, leaning out; then smoke
## rolls off the top (2 puffs, 4 big, 1 low, none under R .5: the web's timed smoke cards, R x 1.3-1.9 wide, rising
## 1.4-2 R/s to a stop over 1.8-2.6 s, x 1.2 big). q < .6: the low set (two fat ones, three tongues).
func bloom(pos: Vector3, normal: Vector3, r: float, big: bool, q := 1.0) -> void:
	if r <= 0.0 or not _bloom_ready():
		return
	var low := q < 0.6
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var tg := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
	var ac := tg.cross(n).normalized()
	var d0 := 0.72 if big else 0.52
	var b := pos + n * r * 0.15 - Vector3(0.0, r * 0.35, 0.0)
	_tongue(b, Vector3(n.x * r * 0.8, r * 1.6, n.z * r * 0.8), r * 2.3, r * 2.7, d0 * 1.15, 1.0, 0, 0.0)
	_tongue(b, Vector3(n.x * r, r * 1.9, n.z * r), r * 1.75, r * 2.3, d0, 1.1, 1, 0.0)
	if not low:
		_tongue(b + Vector3(0.0, r * 0.1, 0.0), Vector3(n.x * r, r * 2.1, n.z * r), r * 1.2, r * 1.7, d0 * 0.8, 1.15, 2, 0.0)
	var cnt := 3 if low else (8 if big else 5)
	var ph := randf() * TAU
	for i in cnt:
		var a := ph + i * 2.39996
		var d := tg * cos(a) + ac * sin(a)
		var hh := r * randf_range(0.9, 1.45)
		_tongue(pos + d * r * 0.4 - Vector3(0.0, r * 0.25, 0.0),
			Vector3(d.x * r * 1.2 + n.x * r * 0.5, d.y * r * 1.2 + r * 1.6, d.z * r * 1.2 + n.z * r * 0.5),
			hh * 0.6, hh, d0 * randf_range(0.85, 1.45), 1.0, 2 if i % 2 else 1, randf() * 0.05)
	var sm := 0 if r < 0.5 else (1 if low else (4 if big else 2))   # no smoke off the small release puff at the wand
	for i in sm:
		_puff(pos + Vector3(randf_range(-0.4, 0.4) * r, r * 0.9, randf_range(-0.4, 0.4) * r),
			Vector3(randf_range(-0.3, 0.3) * r, r * randf_range(1.4, 2.0), randf_range(-0.3, 0.3) * r),
			r * randf_range(1.3, 1.9), randf_range(1.8, 2.6) * (1.2 if big else 1.0), d0 * 0.45 + i * 0.1)


func bloom_count() -> int:
	return _bn


## the blooms' smoke cards alive (or waiting their delay)
func puff_count() -> int:
	return _sn


## a timed smoke card of a bloom (web spawn(SMOKE ...)): its own ring of slots at the front of the bloom handle, so it
## draws behind the tongues (the web's smoke layer first)
func _puff(p: Vector3, v: Vector3, w: float, dur: float, delay: float) -> void:
	var i := _sn
	if _sn >= PUFF_MAX:
		i = 0
		for k in range(1, _sn):
			if _st0[k] < _st0[i]:
				i = k
	else:
		_sn += 1
	_st0[i] = now + delay
	_sd[i] = maxf(0.05, dur)
	_sp[i] = p
	_sv[i] = v
	_sw[i] = w
	_ss[i] = randf() * 97.0


func _bloom_ready() -> bool:
	if _bl != null and not _bl.removed:
		return true
	if root == null:
		return false
	_bl = add(PUFF_MAX + BLOOM_MAX)
	_bl.thermal = true
	_bl._seeds.resize(_bl._max)
	_phase.resize(BLOOM_MAX)
	_bn = 0
	_sn = 0
	_st0.resize(PUFF_MAX)
	_sd.resize(PUFF_MAX)
	_sw.resize(PUFF_MAX)
	_ss.resize(PUFF_MAX)
	_sp.resize(PUFF_MAX)
	_sv.resize(PUFF_MAX)
	_bt0.resize(BLOOM_MAX)
	_bd.resize(BLOOM_MAX)
	_bp.resize(BLOOM_MAX)
	_bv.resize(BLOOM_MAX)
	_bw.resize(BLOOM_MAX)
	_blay.resize(BLOOM_MAX)
	return true


func _tongue(p: Vector3, v: Vector3, w: float, h: float, dur: float, heat: float, layer: int, delay: float) -> void:
	var i := _bn
	if _bn >= BLOOM_MAX:   # full: replace the oldest
		i = 0
		for k in range(1, _bn):
			if _bt0[k] < _bt0[i]:
				i = k
	else:
		_bn += 1
	_bt0[i] = now + delay
	_bd[i] = maxf(0.05, dur)
	_bp[i] = p
	_bv[i] = v
	_bw[i] = Vector3(w, h, heat)
	_blay[i] = layer
	_seed_phase = fposmod(_seed_phase + 0.618034,1.0)
	_phase[i] = _seed_phase


## web emitTimed: a decelerating rise (travel = D (1 - (1 - a)^2) / 2), grows in the first 16 %, shrinks to 28 % and
## cools by 85 % over the second half
func _bloom_step() -> void:
	if _bl == null or _bl.removed:
		_bn = 0
		_sn = 0
		return
	var i := 0
	while i < _bn:
		var age := now - _bt0[i]
		var dd := _bd[i]
		if age >= dd:
			_bn -= 1
			if i != _bn:
				_bt0[i] = _bt0[_bn]
				_bd[i] = _bd[_bn]
				_bp[i] = _bp[_bn]
				_bv[i] = _bv[_bn]
				_bw[i] = _bw[_bn]
				_blay[i] = _blay[_bn]
				_phase[i] = _phase[_bn]
			_bl.set_cell(PUFF_MAX + _bn, Vector3.ZERO, 0.0, 0.0)
			continue
		if age < 0.0:
			_bl.set_cell(PUFF_MAX + i, Vector3.ZERO, 0.0, 0.0)
			i += 1
			continue
		var a := age / dd
		var travel := dd * (1.0 - (1.0 - a) * (1.0 - a)) * 0.5
		var s := smoothstep(0.0, 0.16, a) * (1.0 - 0.72 * smoothstep(0.4, 1.0, a))
		var w: Vector3 = _bw[i]
		var heat := w.z * (1.0 - smoothstep(0.5, 1.0, a) * 0.85)
		_bl.set_cell(PUFF_MAX + i, _bp[i] + _bv[i] * travel, maxf(0.01, w.x * s), maxf(0.02, heat), _blay[i], w.y / maxf(w.x, 1e-3), _phase[i])
		i += 1
	i = 0
	while i < _sn:
		var age := now - _st0[i]
		var dd := _sd[i]
		if age >= dd:
			_sn -= 1
			if i != _sn:
				_st0[i] = _st0[_sn]
				_sd[i] = _sd[_sn]
				_sp[i] = _sp[_sn]
				_sv[i] = _sv[_sn]
				_sw[i] = _sw[_sn]
				_ss[i] = _ss[_sn]
			_bl.set_loop(_sn, SMOKE, Vector3.ZERO, 0.0, 0.0)
			continue
		if age < 0.0:
			_bl.set_loop(i, SMOKE, Vector3.ZERO, 0.0, 0.0)
			i += 1
			continue
		var a := age / dd
		var travel := dd * (1.0 - (1.0 - a) * (1.0 - a)) * 0.5
		_bl.set_loop(i, SMOKE, _sp[i] + _sv[i] * travel, _ss[i], 0.62, Vector3(0.0, 0.0, _sw[i]), Vector3(0.0, 0.0, -maxf(0.001, a)))
		i += 1
	_bl.count = PUFF_MAX + _bn if _bn > 0 else _sn


func counts() -> int:
	return _live.size()


func clear() -> void:
	_bn = 0
	_sn = 0
	_seed_phase = 0.0
	for h in _live.duplicate():
		h.remove()
