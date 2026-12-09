extends RefCounted
## fx/bodies — the shaped bodies that ride a projectile (web fx/magic.js projStart / projDraw / projEnd): a fireball
## (fire orb) trails the web's flight mantles (fireVolumes.js combustion.flight: a main lobe, 4 coiling layers (2 on
## low), 3 hot fragments peeling off its trailing edge (none on low)); an ice lance flies as the web's faceted frost
## prism (air-frost.js frostPrism). One MultiMesh of a (u around, v along) grid bent in fx_body.gdshader; live bodies
## are packed into the first slots every frame and the rest are not drawn; nothing alive → hidden (no draw).
##
##   watch(list)   per frame, the spells' live projectiles (systems/spells/projectiles.gd Proj: id, alive, el, shape,
##                 pos, vel, size): bodies start with a projectile, follow it and fade out (.06 s) once it is gone

const SHADER := preload("res://systems/fx/fx_body.gdshader")
const FX_LAYER := 1 << 19      # render layer 20, as every fx mesh (decals skip it)
const CAP := 64
const FADE := 0.06             # web projEnd: h.kill(0.06)
const PRISM_DUR := 1.0         # web projStart base dur 1; a held body holds mid-life (shapes.js update)
const ROWS := [0.0, 0.1, 0.19, 0.3, 0.4, 0.5, 0.58, 0.66, 0.76, 0.88, 1.0]   # v rows: the prism's breaks at .19 / .66
const COLS := 25               # u columns (24 segments: the prism's 8 faces fall on columns)


class Body:
	extends RefCounted
	var id := -1               # the projectile's id
	var prism := false
	var i := 0                 # index in its projectile's set (the web's offsets along the flight)
	var custom := Color()
	var color := Color()
	var start := 0.0
	var fade := -1.0           # s left fading out (-1: live)
	var xf := Transform3D()


var now := 0.0
var q := 1.0
var spawned := 0
var _mm: MultiMesh
var _node: MultiMeshInstance3D
var _mat: ShaderMaterial
var _live: Array = []
var _pool: Array = []
var _seen := {}                # projectile id -> the frame it was last seen
var _frame := 0


func setup(parent: Node, quality: float) -> void:
	q = quality
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var ca := Color("317bbc").srgb_to_linear()
	var cb := Color("e9ffff").srgb_to_linear()
	_mat.set_shader_parameter("prism_a", Vector3(ca.r, ca.g, ca.b))
	_mat.set_shader_parameter("prism_b", Vector3(cb.r, cb.g, cb.b))
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = _grid()
	_mm.instance_count = CAP
	_mm.visible_instance_count = 0
	_node = MultiMeshInstance3D.new()
	_node.name = "fx_bodies"
	_node.multimesh = _mm
	_node.material_override = _mat
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.layers = FX_LAYER
	_node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	_node.visible = false
	parent.add_child(_node)


## The (u, v) grid: UV = (u, v); the shader bends it. Outward faces wind clockwise (Godot's front faces).
static func _grid() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ROWS.size():
		for i in COLS:
			var u := float(i) / (COLS - 1)
			st.set_uv(Vector2(u, ROWS[j]))
			st.add_vertex(Vector3(u, ROWS[j], 0.0))
	for j in ROWS.size() - 1:
		for i in COLS - 1:
			var a := j * COLS + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + COLS)
			st.add_index(a + 1)
			st.add_index(a + COLS + 1)
			st.add_index(a + COLS)
	return st.commit()


## The frame of a body: Y along `axis`, X from world up (web fwd UP) turned `start` round Y.
static func _basis(axis: Vector3, start: float) -> Basis:
	var y := axis.normalized() if axis.length_squared() > 1e-8 else Vector3.UP
	var x := Vector3.UP - y * y.y
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT - y * y.x
	x = x.normalized()
	var z := x.cross(y)
	if start != 0.0:
		var xs := x * cos(start) + z * sin(start)
		z = -x * sin(start) + z * cos(start)
		x = xs
	return Basis(x, y, z)


func _take() -> Body:
	if _live.size() >= CAP:
		return null
	var b: Body = _pool.pop_back() if not _pool.is_empty() else Body.new()
	b.fade = -1.0
	_live.append(b)
	spawned += 1
	return b


## web magic.js projStart: the bodies of one projectile
func _start(p) -> void:
	var s := float(p.size)
	if p.el == "fire":
		var phase := float(p.id) * 2.39996
		_mantle(p.id, 0, 1.17 * s, 0.0, 3.0 * s, phase, 0.0, 1.0, 7.0)
		var layers := 2 if q < 0.6 else 4
		for i in layers:
			_mantle(p.id, 1 + i, s * (0.35 if i % 2 == 1 else 0.46), s * (0.63 if i % 2 == 1 else 0.78),
				s * [4.35, 3.55, 5.1, 2.95][i], phase + i * TAU / layers, 2.55 if i % 2 == 1 else 1.82, 0.85 if i % 2 == 1 else 0.47, 7.0)
		if q >= 0.6:
			for i in 3:
				_mantle(p.id, 5 + i, s * (0.14 + 0.045 * i), s * 0.48, s * (1.12 + 0.22 * i), phase + 1.8 + i * 2.17, 1.7, 0.63, 11.0)
	else:
		var b := _take()
		if b == null:
			return
		b.id = p.id
		b.prism = true
		b.i = 0
		b.start = randf() * TAU
		b.custom = Color(s * 0.54, s * 3.6, now, PRISM_DUR)
		b.color = Color(randf(), 0.0, 1.15, -100.0)


func _mantle(id: int, i: int, width: float, flank: float, length: float, start: float, twist: float, heat: float, wobble: float) -> void:
	var b := _take()
	if b == null:
		return
	b.id = id
	b.prism = false
	b.i = i
	b.start = 0.0
	b.custom = Color(width, flank, length, start)
	b.color = Color(twist, heat, 1.0, wobble)


## web magic.js projDraw: a fireball's mantles trail back from just ahead of it (the main lobe 1.03 x size, the rest
## .69 x size); an ice lance's prism grows from 2.2 x size behind it along the flight
func _follow(b: Body, p) -> void:
	var v: Vector3 = p.vel
	var d := v.normalized() if v.length_squared() > 1e-8 else Vector3(0, 0, 1)
	var s := float(p.size)
	if b.prism:
		b.xf = Transform3D(_basis(d, b.start), p.pos - d * s * 2.2)
		if now > b.custom.b + PRISM_DUR * 0.8:
			b.custom.b = now - PRISM_DUR * 0.5
	else:
		b.xf = Transform3D(_basis(-d, 0.0), p.pos + d * (1.03 if b.i == 0 else 0.69) * s)


## Per frame: the projectiles in `list` that carry a body (fire orbs, ice lances).
func watch(list) -> void:
	_frame += 1
	if list is Array:
		for p in list:
			if p == null or not p.alive:
				continue
			var fire: bool = p.el == "fire" and p.shape == "orb"
			if not fire and not (p.el == "ice" and p.shape == "lance"):
				continue
			if not _seen.has(p.id):
				_start(p)
			_seen[p.id] = _frame
			for b in _live:
				if b.id == p.id and b.fade < 0.0:
					_follow(b, p)


func update(t: float, dt: float) -> void:
	now = t
	if _live.is_empty():
		return
	var n := 0
	var i := 0
	while i < _live.size():
		var b: Body = _live[i]
		if b.fade < 0.0 and int(_seen.get(b.id, -1)) != _frame:
			b.fade = FADE
			_seen.erase(b.id)
		if b.fade >= 0.0:
			b.fade -= dt
			if b.fade <= 0.0:
				_live[i] = _live[_live.size() - 1]
				_live.pop_back()
				_pool.append(b)
				continue
		var c := b.color
		if b.fade >= 0.0:
			c.b *= b.fade / FADE
		_mm.set_instance_transform(n, b.xf)
		_mm.set_instance_custom_data(n, b.custom)
		_mm.set_instance_color(n, c)
		n += 1
		i += 1
	_mm.visible_instance_count = n
	_node.visible = n > 0
	_mat.set_shader_parameter("now", now)


func count() -> int:
	return _live.size()


func clear() -> void:
	for b in _live:
		_pool.append(b)
	_live.clear()
	_seen.clear()
	_mm.visible_instance_count = 0
	_node.visible = false
