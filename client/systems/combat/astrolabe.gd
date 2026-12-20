extends MeshInstance3D
## A spell's family and count are readable before its first projectile.
## The instrument has no clock of its own. Rings wind inwards with the
## cast, leaving the wand hand and line of sight open even at arm's length.
const TINT := {
	"wind": Color("46f1ba"), "water": Color("3ec1ff"), "ice": Color("7fe4ff"),
	"fan": Color("ffac4e"), "rain": Color("ffca6c"), "bubbles": Color("52caff"),
	"frost": Color("67ecff"), "beam": Color("ffdc86"), "volley": Color("c49bff"),
}
var _pages := {}
var _st := SurfaceTool.new()
var _spin := 0.0


func _init() -> void:
	name = "fran_aim"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 0.4
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://systems/combat/astrolabe.gdshader")
	material_override = mat
	visible = false


func open(key: String) -> void:
	if not _pages.has(key):
		_pages[key] = _build(key)
	mesh = _pages[key]
	MvDrawParam.put(self, "tint", TINT[key])
	visible = true


func follow(tip: Vector3, aim: Vector3, head: Vector3, side: Vector3, t: float) -> void:
	var dir := tip.direction_to(aim)
	var up := Vector3.FORWARD if absf(dir.y) > 0.985 else Vector3.UP
	var face := Basis.looking_at(dir, up) if dir.length_squared() > 0.01 else Basis.IDENTITY
	# Float a palm ahead of the point, pinching down on the crosshair at release.
	var size := lerpf(0.74, 0.53, smoothstep(0.64, 1.0, t))
	global_transform = Transform3D(face.scaled(Vector3.ONE * size), tip + dir * 0.135 + side * (0.25 - 0.17 * t * t))
	MvDrawParam.put(self, "head", head)
	MvDrawParam.put(self, "gather", t)


func _build(key: String) -> ArrayMesh:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_spin = 1.0
	for i in 4:
		var a := i * TAU / 4.0
		_arc(0.90, a + 0.08, a + 1.49, 0.038)
		_arc(0.99, a + 0.25, a + 1.15, 0.012)
		_gem(_rad(a, 0.90), _rad(a, 0.12), 0.073)
	_spin = -1.0
	for i in 12:
		var a := i * TAU / 12.0
		_arc(0.745, a, a + 0.316, 0.023)
		if i % 2 == 0:
			_gem(_rad(a + 0.4, 0.745), _rad(a + 0.4, 0.055), 0.043)
	_spin = 0.0
	match key:
		"fan", "volley":
			var count := 5 if key == "fan" else 6
			for i in count:
				var a := PI * (0.03 + 0.94 * i / (count - 1))
				var r := _rad(a, 1.0)
				_gem(r * 0.55, r * (0.30 + 0.12 * sin(a)), 0.105)
				_glint(r * 1.10, 0.09)
		"rain":
			for i in 7:
				var p := Vector2((i - 3) * 0.294, (0.64 if i % 2 else -0.37) - sin(i * 1.68) * 0.25)
				var d := Vector2(0.17, 0.455)
				_ray(p + d, p, 0.058)
				_glint(p, 0.18)
		"bubbles", "water":
			for i in (3 if key == "bubbles" else 1):
				var center := _rad(i * TAU / 3.0 + 1.17, 0.467)
				var r := 0.38 - 0.049 * i
				_arc(r, 0.0, TAU, 0.055, center)
				_arc(r * 0.73, 1.75, 2.64, 0.044, center)
				_arc(r * 0.84, 4.78, 5.37, 0.028, center)
				_glint(center + Vector2(-0.2, 0.98) * r, 0.094)
		"frost", "ice":
			for i in 6:
				var a := PI / 2.0 + i * TAU / 6.0
				var r := _rad(a, 1.0)
				_ray(r * 0.21, r * 0.86, 0.066)
				for side in [-1, 1]:
					_ray(r * 0.41, r * 0.41 + _rad(a + 0.875 * side, 0.33), 0.053)
				if key == "frost":
					_gem(r * 0.925, r * 0.21, 0.102)
		"wind":
			for i in 3:
				var a := i * TAU / 3.0
				_arc(0.377, a + 0.2, a + 3.32, 0.067, _rad(a, 0.47))
				_gem(_rad(a + 0.41, 0.46), _rad(a - 0.43, 0.21), 0.085)
		"beam":
			for i in 8:
				var r := _rad(i * TAU / 8.0, 1.0)
				_gem(r * 0.7, r * (0.3 if i % 2 else 0.535), 0.085)
	_st.index()
	return _st.commit()


func _rad(a: float, length: float) -> Vector2:
	return Vector2(cos(a), sin(a)) * length


func _arc(r: float, a: float, b: float, w: float, center := Vector2.ZERO) -> void:
	var n := ceili((b - a) * (r + 0.4) * 8.0)
	for i in n:
		var l := _rad(lerpf(a, b, float(i) / n), 1.0)
		var h := _rad(lerpf(a, b, float(i + 1) / n), 1.0)
		_quad(center + l * r, center + h * r, l * w, h * w)


func _ray(a: Vector2, b: Vector2, w: float) -> void:
	var side := a.direction_to(b).orthogonal() * w
	_quad(a, b, side * 0.5, side * 1.27)


func _quad(a: Vector2, b: Vector2, u: Vector2, v: Vector2) -> void:
	_vert(a - u, -1.0)
	_vert(a + u, 1.0)
	_vert(b - v, -1.0)
	_vert(b - v, -1.0)
	_vert(a + u, 1.0)
	_vert(b + v, 1.0)


func _glint(center: Vector2, w: float) -> void:
	_gem(center, Vector2.UP * w * 1.3, w * 0.425)
	_gem(center, Vector2.RIGHT * w, w * 0.3)


func _gem(p: Vector2, d: Vector2, w: float) -> void:
	var side := d.orthogonal().normalized() * w
	var corners := [p - d, p + side, p + d, p - side]
	for i in 4:
		_vert(corners[i], 1.0)
		_vert(corners[(i + 1) % 4], 1.0)
		_vert(p, 0.0, w * 0.95 if i < 2 else w * 0.72)


func _vert(p: Vector2, edge: float, depth := 0.0) -> void:
	_st.set_uv(Vector2(edge, _spin))
	_st.add_vertex(Vector3(p.x, p.y, _spin * 0.06 + depth))
