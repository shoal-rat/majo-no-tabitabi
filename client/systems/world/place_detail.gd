extends "res://systems/world/atelier_mesh.gd"
## Landmarks already present in the bake. A row is [site, x, z, yaw, floor?].
## The first two pier boards follow the 5 pi / 16 heading in parts.json.
const LAYOUT := {
	"19_11": [["pier", 2360, 350, 5.0 * PI / 16.0, 0]],
	"19_9": [["lighthouse", 2355, -15, -1.57]],
	"18_8": [["mills", 2220, -440, 0.9]],
	"12_11": [["bridge", 560, 350, 0.22 - PI * 0.5]],
	"7_8": [["abbey", -620, -450, 0.7], ["shrine", -565, -299, PI]],
	"18_11": [["well", 2100, 300, 0.5]],
	"15_9": [["circle", 1420, -200, 0.0]],
	"6_11": [["crown", -915, 465, 0.2]],
	"13_9": [["shrine", 1000, -179, PI]],
	"11_9": [["shrine", 482, -151, 0.0]],
	"5_9": [["shrine", -1062, -214, 0.0]],
	"3_8": [["shrine", -1731, -332, PI]],
	"1_8": [["gate", -2160, -459, 0.0, 30], ["avenue", -2160, -497, 0.0, 30]],
	"1_7": [["fountain", -2165, -516, 0.0, 30], ["square", -2165, -516, 0.0, 30],
		["cathedral", -2160, -680, 0.0, 46], ["steps", -2160, -556, 0.0, 30]],
	"0_7": [["fountain", -2308, -564, 0.0, 30]],
	"2_7": [["fountain", -2010, -560, 0.0, 30]],
	"5_11": [["lane", -1250, 420, 0.0, 50]]
}
const FABRIC := preload("res://render/ornament.gdshader")
const PETAL := Color("fb7580")
const IRIS := Color("bb92e8")
const GLAZE := Color("3b9aaa")
const FIELD := Color("a39b8a")       # a stone from the fields round about
const BED := 7                       # .. painted as the country's rock is (render/country_rock.gdshaderinc)
const NEARER := {"low": 0.5, "med": 0.76}        # the share of its range a landmark's detail keeps
const VERTICAL := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
var _cache := {}
var _stops := {}           # like _cache: [feet, radius, height] of what stops a walker
var _material: ShaderMaterial
var _site: Transform3D
var _height: Callable
var _solids: Array = []


func material() -> ShaderMaterial:
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = FABRIC
		_material.render_priority = 1      # after the walls: what they hide is then never painted (2 % of a frame in the towns)
	return _material


static func _place(row: Array, height: Callable) -> Transform3D:
	var y: float = row[4] if row.size() == 5 else height.call(row[1], row[2])
	var xf := Transform3D(Basis(U, row[3]), Vector3(row[1], y, row[2]))
	# The church alone uses the aerial model scale from the city bake.
	if row[0] == "cathedral":
		xf.basis = xf.basis.scaled(Vector3.ONE * 1.45)
	return xf


func _kit(row: Array, height: Callable):
	var kit = new()
	kit._site = _place(row, height)
	kit._height = height
	kit.call("_" + str(row[0]))
	return kit


## The landmarks of a chunk whose meshes are not made yet (main thread) …
func missing(key: String) -> Array:
	if G.quality.get("compact_world", false):
		return []
	return LAYOUT.get(key, []).filter(func(row): return not _cache.has(row[0] + key))


## … and their kits, filled on any thread. attach() makes the meshes.
func fill(rows: Array, key: String, height: Callable) -> Dictionary:
	var out := {}
	for row in rows:
		out[row[0] + key] = _kit(row, height)
	return out


func attach(n: Node3D, chunk: Dictionary, height: Callable, kits := {}) -> void:
	var key: String = chunk.get("key", "")
	if not LAYOUT.has(key) or G.quality.get("compact_world", false):
		return
	var holder := n.get_node_or_null("chunk_" + key) as Node3D
	if not holder:
		return
	for row in LAYOUT[key]:
		var tag: String = row[0]
		var xf := _place(row, height)
		var id := tag + key
		if not _cache.has(id):
			var kit = kits[id] if kits.has(id) else _kit(row, height)
			_cache[id] = kit.build()
			_stops[id] = kit._solids
		if not _cache[id]:
			continue
		var m := MeshInstance3D.new()
		m.name = "Relief_" + tag
		m.mesh = _cache[id]
		m.material_override = material()
		m.transform = holder.transform.affine_inverse() * xf
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var reach := 440.0 if tag in ["gate", "cathedral", "lighthouse", "mills", "crown"] else 172.0
		m.visibility_range_end = reach * float(NEARER.get(G.quality.get("name"), 1.0))
		m.visibility_range_end_margin = 18.0
		m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		m.extra_cull_margin = 0.55
		holder.add_child(m)
		if not _stops[id].is_empty():
			var body := _body(_stops[id], xf)
			body.transform = holder.transform.affine_inverse()
			holder.add_child(body)


## Posts and pots stop a walker where they are drawn (a scaled site scales them too, not the body).
static func _body(rows: Array, xf: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	var k := xf.basis.get_scale().x
	for r: Array in rows:
		var form := CylinderShape3D.new()
		form.radius = r[1] * k
		form.height = r[2] * k
		var cs := CollisionShape3D.new()
		cs.shape = form
		cs.position = xf * (r[0] as Vector3) + U * form.height * 0.5
		body.add_child(cs)
	return body


func pot(p: Vector3, s: float, seed: int, tint: Color) -> void:
	super(p, s, seed, tint)
	_solids.append([p, 0.25 * s, 0.75 * s])


func _ground(x: float, z: float) -> Vector3:
	var p := _site * Vector3(x, 0, z)
	var h: float = _height.call(p.x, p.z)
	return Vector3(x, h - _site.origin.y, z)


func _pier() -> void:
	# Leave the boarding side open opposite the nets. Four turns at each
	# post and bowed rope instead of a straight railing.
	for i in 6:
		for s in [-1, 1]:
			var p := Vector3(s * 1.2, 1.68, i * 3.6)
			var h := 0.86 if s < 0 else 0.42
			lathe(p, PackedVector2Array([Vector2(0.12, -0.15), Vector2(0.117, h), Vector2(0.001, h + 0.01)]), OAK, 8)
			for k in 3:
				hoop(p + U * (h - 0.12 - 0.057 * k), 0.13, 0.031, ROPE, Basis.IDENTITY, 10, BASE)
			hoop(p + U * (h - 0.015), 0.122, 0.031, IRON, Basis.IDENTITY, 8)
			if i < 5 and (s < 0 or i % 3 == 0):
				var a := p + U * (h - 0.13)
				swag(a, a + F * 3.6, 0.26, 0.035, ROPE)
			if i % 2 == 0 and s < 0:
				lamp(p + U * (h + 0.27), 1.05)
			if s < 0 and i in [1, 3]:
				for j in 12:
					var f := 0.34 + 0.22 * j
					var q := p + Vector3(-0.15, 0.34 - 0.14 * sin(PI * f / 3.6), f)
					for side in [-1, 1]:
						beam(q, q + Vector3(-0.16, -1.32, side * 0.69), 0.022, ROPE)
					if j % 3 == 0:
						bead(q, 0.093, 0.13, CREAM if j % 2 else RED)
				swag(p + Vector3(-0.15, 0.35, 0), p + Vector3(-0.15, 0.35, 3.6), 0.14, 0.035, ROPE)
	# Ladder, iron shoes, coiled line and a signal mast.
	for s in [-1, 1]:
		beam(Vector3(s * 0.36, -0.3, 21.21), Vector3(s * 0.36, 2.1, 21.21), 0.072, OAK)
	for i in 7:
		beam(Vector3(-0.36, 0.02 + i * 0.26, 21.21), Vector3(0.36, 0.02 + i * 0.26, 21.21), 0.075, ROPE)
	for i in 5:
		hoop(Vector3(-0.74, 1.72 + i * 0.012, 17.1), 0.19 + i * 0.043, 0.027, ROPE, Basis.IDENTITY, 16, BASE)
	var post := Vector3(-1.16, 1.63, 20.38)
	beam(post, post + U * 4.8, 0.13, DARK)
	bead(post + U * 4.84, 0.125, 0.23, GILT, BRASS)
	banner(post + U * 4.48 - F * 0.68, 1.15, 2.04, TEAL, PI * 0.5)
	lamp(post + U * 3.4 + F * 0.31, 1.37)
	beam(post + U * 3.84, post + U * 3.84 + F * 0.4, 0.069, IRON)
	# Boat shed. A pitched cap and battened face on the plain export.
	var base := _ground(-2.8, -3)
	var b := Basis(U, 0.2)
	for s in [-1, 1]:
		block(base + b * Vector3(s * 0.92, 2.72, 0), Vector3(2.07, 0.13, 3.3), SLATE, b * Basis(F, -s * 0.39))
		beam(base + b * Vector3(0, 3.12, 1.57), base + b * Vector3(s * 1.94, 2.35, 1.57), 0.14, OAK)
	# Sink each corner post into the measured slope.
	for side in [-1, 1]:
		for end in [-1, 1]:
			var q := base + b * Vector3(1.49 * side, 0, 1.24 * end)
			var ground := _ground(q.x, q.z)
			if q.y > ground.y + 0.06:
				beam(ground - U * 0.19, q + U * 0.48, 0.19, DARK)
				beam(ground + U * 0.13, q - b.x * side * 0.62, 0.099, OAK)
	for i in 9:
		var a := base + b * Vector3(i * 0.39 - 1.56, 0, 1.325)
		beam(a - U * 0.2, a + U * (3.04 - absf(i - 4) * 0.15), 0.095, OAK)
	beam(base + b * Vector3(-1.64, 2.39, 1.39), base + b * Vector3(1.64, 2.39, 1.39), 0.12, DARK)
	hoop(base + b * Vector3(-0.84, 1.67, 1.46), 0.35, 0.087, RED, b * VERTICAL)
	lamp(base + b * Vector3(1.1, 1.96, 1.52), 1.2)


func _lighthouse() -> void:
	for i in range(1, 7):
		var r := 2.91 - i * 0.12
		hoop(U * (0.9 + 3 * i), r, 0.059, STONE, Basis.IDENTITY, 32, BASE)
	var top := U * 18.9
	hoop(top + U * 0.25, 2.61, 0.079, GILT, Basis.IDENTITY, 32)
	hoop(top + U * 1.27, 2.49, 0.043, GILT, Basis.IDENTITY, 32)
	hoop(top + U * 2.52, 1.51, 0.078, GILT, Basis.IDENTITY, 32)
	for i in 16:
		var a := TAU * i / 16.0
		var d := radial(a)
		var p := top + d * 2.48
		beam(p + U * 0.34, p + U * 1.25, 0.062, SLATE)
		bead(p + U * 1.29, 0.077, 0.11, GILT, BRASS)
		beam(top + d * 2.09 - U * 0.89, p, 0.18, STONE)
		var t := radial(a + PI / 2)
		var c := top + d * 1.37
		face(c - t * 0.21 + U * 0.96, c + t * 0.21 + U * 0.96, c + t * 0.21 + U * 2.24, c - t * 0.21 + U * 2.24, GLASS, LENS, a, a)
		if i % 4 == 0:
			swag(p + U * 1.16, top + radial(a + PI * 0.5) * 2.48 + U * 1.16, 0.41, 0.036, IRON)
		if i % 4 == 2:
			banner(d * 2.55 + U * 18.76, 1.29, 3.55, TEAL, a)
	var p := Vector3(0, 0.95, 2.98)
	for i in 4:
		block(p + Vector3(0, -0.32 - 0.18 * i, 0.28 + i * 0.39), Vector3(1.97 + i * 0.21, 0.24, 0.46), STONE)
	for s in [-1, 1]:
		lamp(p + Vector3(s * 1.0, 1.75, 0), 1.2)
		pot(p + Vector3(s * 1.42, 0.10, 0.12), 1.55, 3, PETAL)


func _mills() -> void:
	for mill in [[0, 0, 1.15], [-17, 9, 0.92], [14, 13, 0.85]]:
		var p := _ground(mill[0], mill[1]) - U * 0.2
		var scale: float = mill[2]
		# The sails are animated by the existing mill hub. Keep the new
		# timber belt inside their sweep and below the curb.
		var r := 2.88 * scale
		var h := 5.05 * scale
		for i in 16:
			var a := i * TAU / 16.0
			var d := radial(a)
			var b := radial(a + TAU / 16.0)
			var q := p + d * r + U * h
			var end := p + b * r + U * h
			beam(q - d * 0.7, q, 0.125, DARK)
			beam(q - d * 0.33 - U * 0.74, q, 0.077, OAK)
			beam(q, end, 0.16, DARK, BASE, 0.29)
			beam(q, q + U * 0.72, 0.06, OAK)
			beam(q + U * 0.72, end + U * 0.72, 0.074, ROPE)
			if i % 4 == 0:
				banner(q + U * 0.6 + d * 0.08, 0.75 * scale, 1.6 * scale, RED if i else TEAL, a)
	# Braced rail along the outer field edge, following the slope.
	var prev := Vector3.ZERO
	for i in 12:
		var p := _ground(-16 + i * 2.38, 21.5 + sin(i * 0.8) * 1.2)
		beam(p - U * 0.24, p + U * 1.05, 0.117, OAK)
		if i:
			for h in [0.42, 0.87]:
				beam(prev + U * h, p + U * h, 0.104, ROPE)
		if i % 3 == 0:
			flowers(p + F * 0.22, 1.75, i, CREAM)
		prev = p


func _bridge() -> void:
	var top := maxf(_ground(-13, 0).y, _ground(13, 0).y) + 3.4
	for s in [-1, 1]:
		for i in 8:
			if s > 0 and i == 5:
				continue
			var p := Vector3(-11.25 + 1.5 * i, top + 0.71, 1.35 * s)
			block(p, Vector3(1.46, 0.095, 0.46), MOSS if i % 3 == 1 else STONE)
			ivy(p + F * (s * 0.25), 0.94 + 0.62 * sin(i * 7.0), i, F * s)
			if i in [0, 7]:
				lamp(p + U * 0.47, 1.68)
		for j in 13:
			var a := PI * (j + 0.5) / 13
			var p := Vector3(-6 + cos(a) * 5.14, top - 2.8 + sin(a) * 5.14, s * 1.56)
			block(p, Vector3(1.195, 0.26, 0.17), STONE, Basis(F, PI / 2 + a))
		var p := _ground(-1.27, s * 1.83)
		flowers(p, 1.6, 3, IRIS)


func _abbey() -> void:
	var rose := Vector3(0, 7.42, -5.95)
	hoop(rose, 0.81, 0.126, STONE, VERTICAL, 20, BASE)
	hoop(rose + F * 0.08, 0.57, 0.049, GILT, VERTICAL)
	for i in 6:
		var a := TAU * i / 6.0
		hoop(rose + Vector3(sin(a) * 0.37, cos(a) * 0.37, 0.11), 0.205, 0.04, STONE, VERTICAL, 10)
	for s in [-1, 1]:
		for k in 4:
			var p := Vector3(s * 3.5, 0, -4.9 + 3.3 * k)
			var h := 3.91 - (0.83 * k if s > 0 else 0.57 * (3 - k))
			ivy(p + U * h + R * (s * 0.48), h * 0.92, k, R * s)
			ivy(p + U * h + F * 1.13, h * 0.62, k + 2)
			flowers(_ground(p.x + s * 0.62, p.z + 0.34), 2.3, k, IRIS)
		for k in 5:
			ivy(Vector3(s * (1.55 + 0.46 * k), 6.68 - k * 0.38, -5.96), 1.85 + 1.26 * sin(k * 2.0), k)
		beam(rose + U * 1.71, Vector3(s * 3.96, 5.55, -6.02), 0.22, STONE)
		block(Vector3(s * 1.19, 2.01, -5.89), Vector3(0.23, 3.25, 0.25), STONE)


func _well() -> void:
	var axis := Basis(F, PI / 2)
	for i in 10:
		hoop(Vector3(-0.4 + 0.046 * i, 1.53, 0), 0.156, 0.026, ROPE, axis, 10, BASE)
	beam(Vector3(-0.22, 1.52, 0.17), Vector3(-0.22, 0.66, 0.17), 0.031, ROPE)
	for i in 9:
		var a := TAU * i / 9.0
		ivy(U * 0.91 + radial(a) * 1.05, 0.75, i, radial(a))
	for s in [-1, 1]:
		lamp(Vector3(s * 1.03, 1.96, 0.44), 0.84)
		pot(_ground(s * 1.13, 0.63), 1.46, 4, PETAL)
		ivy(Vector3(s * 1.06, 2.42, 0.05), 1.28, s, R * s)
	beam(Vector3(-1.37, 2.48, 0.72), Vector3(1.37, 2.48, 0.72), 0.078, OAK)


func _circle() -> void:
	_standing(13, 11.0)


func _crown() -> void:
	_standing(12, 13.2)


func _standing(n: int, r: float) -> void:
	for i in n:
		var a := TAU * i / n
		var p := _ground(sin(a) * r, cos(a) * r)
		for j in 3:
			var d := radial(a + 0.8 + j * 1.7)
			var q := _ground(p.x + d.x * 0.74, p.z + d.z * 0.74)
			var k := 0.85 + 0.3 * fposmod(i * 0.618 + j * 0.37, 1.0)
			bead(q, (0.44 + 0.10 * j) * k, (0.23 + 0.09 * j) * k, MOSS if j % 2 else FIELD, BASE if j % 2 else BED)
			if not j:
				flowers(q + U * 0.16, 1.85, i, IRIS)
	# Small stones set in the ground, spaced like the outer ring.
	for i in n * 3:
		var a := TAU * i / (n * 3)
		var p := _ground(sin(a) * r * 0.42, cos(a) * r * 0.42)
		block(p, Vector3(0.67, 0.27, 0.52), FIELD if i % 2 else FIELD.lerp(MOSS, 0.4), Basis(U, a + 0.35 * sin(i * 2.4)), BED)
		if i % 3 == 0:
			flowers(p + U * 0.06, 1.63, i, CREAM)


func _shrine() -> void:
	swag(Vector3(-0.65, 2.14, 0.57), Vector3(0.65, 2.14, 0.57), 0.18, 0.025, ROPE)
	for s in [-1, 1]:
		pot(_ground(s * 0.67, 0.34), 1.12, s, IRIS)
		lamp(Vector3(s * 0.62, 1.78, 0.48), 0.85)
		ivy(Vector3(s * 0.53, 2.31, 0.08), 2.08, s, R * s)


# Centre the raised enamel and giltwork around a light, leaving its
# transparent centre open. A vertical hoop lies in the local XY plane.
func _dial(p: Vector3, r: float) -> void:
	hoop(p, r, 0.043 * r, GILT, VERTICAL, 36)
	hoop(p, r * 0.81, 0.016 * r, CREAM, VERTICAL, 36)
	for i in 12:
		var rot := Basis(F, TAU * i / 12)
		var d := rot.y
		var c := p + d * r * 0.91
		block(c, Vector3(0.047, 0.19, 0.068) * r, GILT, rot, BRASS)
		if i % 3 == 0:
			bead(c + F * r * 0.06, 0.071 * r, 0.106 * r, GLASS, LAMP)


func _gate() -> void:
	for s in [-1, 1]:
		var x: float = 11.46 * s
		for i in range(1, 4):
			var p := Vector3((6.82 + i * 2.35) * s, 6.42, 8.26)
			block(p, Vector3(0.52, 12.95, 0.65), STONE)
			for h in [0.35, 1.05, 12.86, 13.61]:
				block(Vector3(p.x, h, 8.4), Vector3(0.84, 0.27, 0.86), CREAM)
		for y in [6.82, 13.82]:
			block(Vector3(x, y, 8.4), Vector3(10.24, 0.33, 0.88), SLATE)
			block(Vector3(x, y + 0.22, 8.49), Vector3(10.44, 0.14, 0.94), GILT, Basis.IDENTITY, BRASS)
		for rz in [-1, 1]:
			banner(Vector3(x, 23.96, 9.12 * rz), 4.21, 14.6, TEAL, 0.0 if rz == 1 else PI)
		for i in 4:
			var p := Vector3((7.73 + 2.28 * i) * s, 4.56, 8.97)
			beam(p - F * 0.87 + U * 0.8, p + U * 0.8, 0.12, IRON)
			lamp(p, 2.52)
		for i in 12:
			var a := (i + 0.5) * PI / 24
			var d := Vector3(s * sin(a), cos(a), 0)
			block(Vector3(0, 16, 8.28) + d * 7.01, Vector3(0.84, 0.92, 0.62), STONE if i % 2 else CREAM, Basis(F, -a * s))
		for j in 3:
			block(Vector3(s * 6.79, 8.0, 8.21 + j * 0.19), Vector3(0.68 - j * 0.15, 16.0, 0.33), CREAM if j != 1 else GILT)
		for i in 6:
			ivy(Vector3((15.5 - 0.42 * i) * s, 6.93, 8.89), 1.6 + sin(i * 1.7), i)
	_dial(Vector3(0, 27.68, 8.86), 3.49)
	for i in 8:
		var rot := Basis(F, i * PI / 4)
		block(Vector3(0, 27.68, 8.86) + rot.y * 1.5, Vector3(0.43, 1.87 if i % 2 else 2.45, 0.29), GILT, rot, BRASS)
	bead(Vector3(0, 27.68, 8.92), 0.94, 1.09, GLAZE, LAMP)


func _cathedral() -> void:
	var p := Vector3(0, 16.2, 14.53)
	_dial(p, 4.29)
	for i in 16:
		var a := i * TAU / 16
		var rot := Basis(F, a)
		var q := p + rot.y * 4.85
		block(q, Vector3(0.43, 1.08 if i % 2 else 1.77, 0.39), STONE, rot)
		bead(q + rot.y * 0.34 + F * 0.23, 0.14, 0.16, GILT, BRASS)
	for s in [-1, 1]:
		beam(Vector3(s * 6.91, 22.03, 14.33), Vector3(0, 31.42, 14.33), 0.34, GILT, BRASS)
		for k in range(1, 7):
			var c := Vector3(k * s, 30.98 - k * 1.35, 14.45)
			beam(c - U * 0.72, c + U * 0.88, 0.16, STONE)
			bead(c + U * 0.77, 0.19, 0.33, GILT, BRASS)
		banner(Vector3(10.6 * s, 22.1, 15.87), 2.95, 13.75, TEAL)
		for x in [7.03, 14.11]:
			var q := Vector3(s * x, 0, 15.36)
			block(q + U * 12.01, Vector3(0.63, 24.02, 0.54), STONE)
			for h in [1.32, 7.1, 11.86, 17.92, 23.54]:
				block(q + U * h, Vector3(0.98, 0.39, 0.96), CREAM)
				block(q + U * (h + 0.27), Vector3(1.05, 0.115, 1.04), GILT, Basis.IDENTITY, BRASS)
		for i in range(1, 5):
			var q := Vector3(s * (4.03 + i * 0.66), 0, 14.67)
			beam(q + U * 0.61, q + U * 9.68, 0.31, STONE)
			bead(q + U * 9.72, 0.24, 0.46, GILT, BRASS)
		lamp(Vector3(s * 3.86, 4.7, 14.92), 2.0)
		beam(Vector3(s * 3.86, 5.3, 14.92), Vector3(s * 3.86, 5.3, 14.02), 0.12, IRON)
		for i in 5:
			pot(Vector3(s * (4.97 + i * 1.53), 0, 16.11), 2.4, i, IRIS if i % 2 else PETAL)
	# Ribbing on the golden spires and gilded finials, visible from rooftops.
	for s in [-1, 1]:
		for i in 8:
			var d := radial(TAU * i / 8)
			var c := Vector3(s * 10.6, 36.9, 11.6)
			beam(c + d * 3.39, c + U * 21.85, 0.092, CREAM, BRASS)
		bead(Vector3(s * 10.6, 58.74, 11.6), 0.31, 0.43, GILT, BRASS)


func _fountain() -> void:
	for i in 8:
		var a := TAU * i / 8
		var d := radial(a)
		var rot := Basis(U, a)
		var p := d * 3.43 + U * 0.43
		block(p, Vector3(2.17, 0.34, 0.075), TEAL, rot)
		for h in [-0.181, 0.181]:
			block(p + U * h, Vector3(2.27, 0.041, 0.085), GILT, rot, BRASS)
		for j in range(-2, 3):
			block(p + rot.x * j * 0.435 + d * 0.045, Vector3(0.181, 0.181, 0.053), GLAZE if j else CREAM,
				rot * Basis(F, PI / 4), BRASS)
		var path := PackedVector3Array()
		for j in 18:
			var t := j / 17.0
			path.append(d * (1.47 + 0.94 * t) + U * (3.03 + 0.39 * t - 2.62 * t * t))
		cord(path, 0.043, WATER, SPRAY, 6)
		var end := d * 2.41 + U * 0.812
		hoop(end, 0.27, 0.023, CREAM, Basis.IDENTITY, 14, SPRAY)
		for k in 6:
			bead(end + radial(k * 2.4) * 0.18, 0.042, 0.07 + 0.047 * cos(k * 8.0), WATER, SPRAY, k * 0.21)
		var spout := d * 1.44 + U * 2.93
		bead(spout, 0.16, 0.15, GILT, BRASS)
		if i % 2:                              # a lantern on an iron crook that stands on the rim
			var foot := d * 3.28 + U * 1.02
			block(foot + U * 0.04, Vector3(0.21, 0.08, 0.21), GILT, rot, BRASS)
			cord(PackedVector3Array([foot, foot + U * 0.7, foot + U * 1.24, foot + U * 1.45 + d * 0.06, foot + U * 1.53 + d * 0.19,
				foot + U * 1.45 + d * 0.32, foot + U * 1.19 + d * 0.38]), 0.032, IRON, BASE, 6)
			lamp(d * 3.66 + U * 1.83, 1.32)
	hoop(U * 2.94, 1.595, 0.045, GILT, Basis.IDENTITY, 24)
	hoop(U * 2.54, 0.87, 0.06, GILT)
	_dial(U * 4.21, 0.97)
	hoop(U * 4.21, 0.86, 0.039, CREAM, Basis(F, 0.4), 24)


func _standard(p: Vector3, yaw: float, color: Color) -> void:
	var d := radial(yaw + PI * 0.5)
	_solids.append_array([[p, 0.24, 0.56], [p, 0.1, 5.56]])
	block(p + U * 0.28, Vector3(0.37, 0.56, 0.37), SLATE)
	beam(p + U * 0.41, p + U * 5.56, 0.122, IRON)
	for h in [0.58, 0.82, 3.54, 4.98, 5.52]:
		block(p + U * h, Vector3(0.22, 0.09, 0.22), GILT, Basis(U, PI / 4), BRASS)
	bead(p + U * 5.68, 0.116, 0.23, GILT, BRASS)
	beam(p + U * 4.95, p + U * 4.95 - d * 0.59, 0.061, IRON)
	beam(p + U * 4.55, p + U * 4.95 - d * 0.53, 0.044, IRON)
	lamp(p + U * 4.45 - d * 0.5, 1.66)
	banner(p + U * 5.17 + d * 0.62, 1.05, 2.25, color, yaw)


func _square() -> void:
	# Two arcades of festive standards, with pendants above head height.
	for i in 4:
		var a := TAU * i / 4 + PI * 0.25
		var p := radial(a) * 7.91
		var b := radial(a + PI / 2) * 7.91
		_standard(p, a, TEAL if i % 2 else RED)
		var start := p + U * 5.46
		var end := b + U * 5.46
		swag(start, end, 1.02, 0.026, DARK)
		for k in range(1, 10):
			var t := k * 0.1
			var q := start.lerp(end, t) - U * (4.08 * t * (1.0 - t))
			if k % 2:
				lamp(q - U * 0.31, 1.03)
			else:
				banner(q, 0.64, 0.91, TEAL if k % 4 else RED, a + PI / 4)
	# Radial clinker inlay kept flush with the plaza.
	for i in 32:
		var a := i * TAU / 32
		var d := radial(a)
		block(d * 4.58 + U * 0.074, Vector3(0.78, 0.026, 0.071), STONE, Basis(U, a))
		block(d * 4.94 + U * 0.074, Vector3(0.23, 0.026, 0.23), GLAZE if i % 2 else GILT, Basis(U, a + PI / 4))


func _avenue() -> void:
	for i in 3:
		for s in [-1, 1]:
			_standard(Vector3(s * 4.75, 0, i * 10.8), 0 if s == 1 else PI, TEAL if i % 2 else RED)


func _steps() -> void:
	for s in [-1, 1]:
		var prev := Vector3.ZERO
		for i in 13:
			var p := Vector3(s * 4.25, (4 * i + 1) * 16.0 / 52.0 + 1.35, -(4 * i + 0.5) * 37.2 / 52.0)
			block(p, Vector3(0.69, 0.14, 2.91), STONE)
			block(p + U * 0.082, Vector3(0.71, 0.048, 2.86), GILT, Basis.IDENTITY, BRASS)
			if i % 3 == 0:
				lamp(p + U * 0.56, 1.93)
			else:
				block(p + U * 0.21, Vector3(0.47, 0.28, 2.37), RED)
				for k in 5:
					flowers(p + U * 0.32 + F * (k * 0.45 - 0.9), 1.24, k, IRIS if k % 2 else PETAL)
			if i:
				beam(prev + U * 0.71 - R * s * 0.32, p + U * 0.71 - R * s * 0.32, 0.063, IRON)
			prev = p


func _lane() -> void:
	for i in 2:
		var z := 5.0 + 9.34 * i
		var a := Vector3(-3.76, 4.02, z)
		var b := Vector3(3.76, 4.02, z)
		swag(a, b, 0.59, 0.026, IRON)
		for j in range(1, 10):
			var t := j * 0.1
			var p := a.lerp(b, t) - U * (2.36 * t * (1.0 - t))
			if j in [2, 5, 8]:
				lamp(p - U * 0.27, 0.91)
			else:
				banner(p, 0.53, 0.81, RED if (i + j) % 3 else TEAL)
		for s in [-1, 1]:
			var p := Vector3(s * 3.58, 0, z)
			for h in [3.11, 4.02]:
				block(p + U * h, Vector3(0.31, 0.13, 0.15), OAK)
			beam(p + U * 3.11, p + U * 4.02, 0.11, IRON)
			for k in [-1, 1]:
				pot(p + F * 2.14 * k - R * s * 0.21, 1.16, k + i, PETAL if i else IRIS)
