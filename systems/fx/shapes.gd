extends RefCounted
## fx shapes: soft additive fresnel meshes (web src/fx/shapes.js) — shock domes, fireballs, the moon bubble shell,
## tornado funnels, light pillars, flat rings and discs. One shared material (fx_shape.gdshader); colour, alpha and
## look per instance. Each shape grows (from grow0 .35 to grow) and fades over its life (life 0 = it stays until
## removed). o.up turns the shape's axis (a ring facing the line of a cast: web kit.shock); a ring's band is o.width of
## its radius wide (.32).

const FX_LAYER := 1 << 19      # render layer 20: every fx mesh (decals skip it)

const SHADER := preload("res://systems/fx/fx_shape.gdshader")
const KINDS := {"sphere": 0, "dome": 1, "cone": 2, "column": 3, "ring": 4, "disc": 5, "fireball": 0}
const FRESNEL := {"sphere": 2.2, "dome": 2.6, "cone": 1.4, "column": 1.6, "ring": 1.0, "disc": 1.0, "fireball": -1.6}
const SPIN := {"sphere": 1.5, "dome": 1.2, "cone": 6.0, "column": 3.0, "ring": 2.0, "disc": 1.0, "fireball": 3.0}
const CAP := 48


class Shape:
	extends RefCounted
	var _s
	var node: MeshInstance3D
	var kind := "sphere"
	var birth := 0.0
	var life := 0.0
	var grow := 1.0
	var grow0 := 0.35
	var spin := 0.0
	var out_at := INF
	var out_dur := 0.3
	var removed := false
	var _k := 1.0             # current life envelope
	var pos: Vector3:
		set(v):
			pos = v
			if node:
				node.global_position = v
	var radius: float = 1.0:
		set(v):
			radius = v
			_scale()
	var height: float = 1.0:
		set(v):
			height = v
			_scale()
	var alpha: float = 1.0:
		set(v):
			alpha = v
			_look()
	var color: Color = Color.WHITE:
		set(v):
			color = v
			_look()

	func remove(fade := 0.3) -> void:
		if removed or _s == null:
			return
		if fade <= 0.0:
			_s._free(self)
		else:
			out_at = _s.now
			out_dur = fade

	func _scale(g := 1.0) -> void:
		if node == null:
			return
		var r := maxf(radius * g, 0.001)
		var h := r
		if kind == "cone" or kind == "column":
			h = maxf(height, 0.001)
		node.scale = Vector3(r, h, r)

	func _look(k := -1.0) -> void:
		if node == null:
			return
		if k >= 0.0:
			_k = k
		var c := color.srgb_to_linear()
		node.set_instance_shader_parameter("color", Vector4(c.r * 1.6, c.g * 1.6, c.b * 1.6, alpha * _k))


var root: Node3D
var now := 0.0
var _mat: ShaderMaterial
var _meshes := {}
var _pool := {}               # kind -> Array[MeshInstance3D]
var _live: Array = []


func setup(parent: Node3D) -> void:
	root = parent
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER


func _mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	match kind:
		"dome":
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 1.0
			s.is_hemisphere = true
			s.radial_segments = 40
			s.rings = 12
			m = s
		"cone":
			var c := CylinderMesh.new()   # a funnel: narrow foot, wide top, base at y 0
			c.top_radius = 1.0
			c.bottom_radius = 0.25
			c.height = 1.0
			c.cap_top = false
			c.cap_bottom = false
			c.radial_segments = 32
			c.rings = 6
			m = c
		"column":
			var c := CylinderMesh.new()
			c.top_radius = 1.0
			c.bottom_radius = 1.0
			c.height = 1.0
			c.cap_top = false
			c.cap_bottom = false
			c.radial_segments = 32
			c.rings = 4
			m = c
		"ring", "disc":
			var q := QuadMesh.new()
			q.size = Vector2(2.0, 2.0)
			q.orientation = PlaneMesh.FACE_Y
			m = q
		_:
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 2.0
			s.radial_segments = 40
			s.rings = 20
			m = s
	if kind == "cone" or kind == "column":   # foot at y 0 (pos = the base of the funnel / pillar)
		var arr: Array = m.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i].y += 0.5
		arr[Mesh.ARRAY_VERTEX] = v
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m = am
	_meshes[kind] = m
	return m


func add(o: Dictionary, col: Color) -> Shape:
	var h := Shape.new()
	h._s = self
	var kind := str(o.get("kind", "sphere"))
	if not KINDS.has(kind):
		kind = "sphere"
	h.kind = kind
	if _live.size() >= CAP:
		h.removed = true
		return h
	var pool: Array = _pool.get(kind, [])
	var mi: MeshInstance3D
	if pool.size() > 0:
		mi = pool.pop_back()
	else:
		mi = MeshInstance3D.new()
		mi.layers = FX_LAYER
		mi.mesh = _mesh(kind)
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	mi.visible = true
	mi.basis = Basis()
	var up = o.get("up")
	if up is Vector3 and (up as Vector3).length_squared() > 1e-8:
		var y: Vector3 = (up as Vector3).normalized()
		if y.dot(Vector3.UP) < 0.9999:
			mi.basis = Basis(Quaternion(Vector3.UP, y)) if y.dot(Vector3.UP) > -0.9999 else Basis(Vector3.RIGHT, PI)
	mi.set_instance_shader_parameter("age", 0.0)
	h.node = mi
	h.birth = now
	h.life = maxf(0.0, float(o.get("life", 0.0)))
	h.grow = float(o.get("grow", 1.0))
	h.grow0 = float(o.get("grow0", 0.35))
	h.spin = float(o.get("spin", 0.0))
	var fr: float = float(o.get("width", 0.32)) if kind == "ring" else FRESNEL[kind]
	mi.set_instance_shader_parameter("prm", Vector4(fr, KINDS[kind], SPIN[kind] * (1.0 + absf(h.spin)), randf()))
	h.pos = o.get("pos", Vector3.ZERO)
	h.height = float(o.get("height", 1.0))
	h.radius = float(o.get("radius", 1.0))
	h.alpha = float(o.get("alpha", 1.0))
	h.color = col
	_live.append(h)
	_animate(h, 0.0)
	return h


func _free(h: Shape) -> void:
	if h.removed:
		return
	h.removed = true
	if h.node:
		h.node.visible = false
		if not _pool.has(h.kind):
			_pool[h.kind] = []
		_pool[h.kind].append(h.node)
		h.node = null


## life envelope: grows from .35 (fast, eased) to `grow`, fades in at once and out over the second half
func _animate(h: Shape, dt: float) -> bool:
	var k := 1.0
	var g := 1.0
	if h.life > 0.0:
		var t := (now - h.birth) / h.life
		if t >= 1.0:
			_free(h)
			return false
		if h.node:
			h.node.set_instance_shader_parameter("age", t)
		g = lerpf(h.grow0, h.grow, 1.0 - pow(1.0 - t, 3.0))
		k = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.35, 1.0, t))
	if now >= h.out_at:
		var ok := 1.0 - (now - h.out_at) / maxf(h.out_dur, 1e-3)
		if ok <= 0.0:
			_free(h)
			return false
		k *= ok
	if h.spin != 0.0 and h.node:
		h.node.rotate_object_local(Vector3.UP, h.spin * dt)
	h._scale(g)
	h._look(k)
	return true


func update(t: float, dt: float) -> void:
	now = t
	_mat.set_shader_parameter("now", now)
	var i := _live.size() - 1
	while i >= 0:
		var h: Shape = _live[i]
		if h.removed or not _animate(h, dt):
			_live[i] = _live[_live.size() - 1]
			_live.pop_back()
		i -= 1


func counts() -> int:
	return _live.size()


func clear() -> void:
	for h in _live:
		_free(h)
	_live.clear()
