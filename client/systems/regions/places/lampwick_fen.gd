extends "res://systems/regions/place.gd"
## 灯芯泽, the Lampwick Fen: a raised bog on the old road's low ground, its pools drawn in rings round a black tarn
## (docs/systems/regions.md). In the tarn stand eleven soft rushes as tall as towers, the plant whose pith once burned in
## every lamp; six still carry a cold flame. The flames of the other five have wandered off, and come out after dark: each
## has its own way of being won, and then follows her home along the boardwalk. With every wick the mist sinks; with the
## last the frogs sing the holed stones' tune to its end.
## Learnt from Männikjärve and Endla in Estonia (rings of pools, islets with crooked pines), the twin boards of Oze,
## Kushiro's rushes and the pools of the Flow Country.

const F := Forms
const Rush := preload("res://systems/regions/giant_rush.gd")
const Shore := preload("res://systems/regions/shore.gd")
const Choir := preload("res://systems/audio/frog_song.gd")
const U_ := Vector3.UP
const C := Vector2(-352, 86)                   # the tarn's middle, where the boards widen to a round
const DEEP := 1.5                              # m of water in the pools
const OPEN := Rect2(-560, -72, 400, 244)       # where the sheet of water may lie
const CELL := 2.5                              # m, a cell of it
const DUSK := 18.4
const DAWN := 5.6
const ROUND := 3.7                             # radius of the deck

# [dx, dz, height, radius at the foot, leans towards, by (m), where its flowers hang (0..1)]
const RUSHES := [
	[7.5, -3.0, 34.0, 1.05, 1.80, 2.4, 0.83], [-6.8, -5.6, 31.0, 0.95, -2.10, 2.0, 0.80], [-2.6, 8.4, 32.5, 1.00, -0.45, 2.9, 0.84],
	[10.5, 8.0, 28.5, 0.90, 1.10, 2.2, 0.81], [-12.4, 3.2, 29.5, 0.92, -1.20, 3.2, 0.82], [2.4, -13.0, 30.0, 0.95, 2.70, 2.6, 0.85],
	[17.5, -6.5, 27.0, 0.88, 2.10, 3.4, 0.80], [-16.0, -11.5, 26.0, 0.86, -2.35, 3.0, 0.83], [-9.5, 17.0, 27.5, 0.88, -0.30, 3.3, 0.81],
	[6.5, 20.0, 25.0, 0.85, 0.50, 3.0, 0.84], [20.5, 11.0, 25.5, 0.86, 1.25, 3.7, 0.82],
]
enum { SHY, PLAYFUL, SLEEPY, AFRAID, CAUGHT }
const NAMES := ["shy", "playful", "sleepy", "afraid", "caught"]
const WICKS := [1, 3, 5, 8, 10]                # which rush each belongs to
const NOTES := [1.0, 1.26, 0.75, 1.5, 1.12]    # the pitch it chimes at

const RAFT := Vector2(-284, 126)
const LILY := Vector2(-291.4, 129.0)
const WHIRL := Vector2(-461.5, 21.5)
const HAUNT := Vector2(-297, 105)              # the playful one's
const LAMPS := [-446.0, -432.0, -418.8, -406.0, -394.0, -382.0, -369.5]   # x of the old lanterns the frightened one goes by
const BURNS := 25.0                            # s a lantern she has lit keeps burning
const THROW := 26.0                            # m her spells reach a light

const BOARD := Color("d3c6aa")
const PEAT := Color("4a3a2c")
const MOSS := Color("8a9a3c")

var level := 13.2
var line := PackedVector3Array()               # the boards' middle line every 2 m, west to east; y their top
var spur := PackedVector3Array()               # from the line to the raft
var lit := PackedFloat32Array()
var wisps: Array = []                          # {at, vel, mode, t, bright, seen, …}
var singing := [0.0, 0.0, 0.0]                 # s each house still sings
var rush_mat: ShaderMaterial
var mist_mat: ShaderMaterial
var fire_mat: ShaderMaterial
var _wet := PackedByteArray()
var _nx := 0
var _sheet: MeshInstance3D
var _fire: MultiMeshInstance3D
var _glow: OmniLight3D
var _carry: OmniLight3D
var _burn := PackedFloat32Array()              # the old lanterns: s they still burn
var _lamp_at := PackedVector3Array()
var _sacs: MultiMeshInstance3D
var _frogs: Array = []                         # [house, where its sac hangs, size]
var _whirl: Node3D
var _lily: MultiMeshInstance3D
var _open := 0.0
var _bar: Node3D
var _bar_up := 0.0
var _choir := -1.0                             # s since the choir began, -1 silent
var _slow := 0.0
var _hum := 0.0
var _thick := 1.0
var _last := Vector3.INF
var _going := Vector2.ZERO                     # her pace over the ground, m/s
var _night_ := 0.0
var _told := 0


func make_materials() -> void:
	level = float(row.get("level", 13.2))
	var noise: Texture2D = load("res://render/tex/noise4.png")
	rush_mat = ShaderMaterial.new()
	rush_mat.shader = load("res://render/lamp_rush.gdshader")
	rush_mat.set_shader_parameter("look_noise", noise)
	mist_mat = ShaderMaterial.new()
	mist_mat.shader = load("res://render/fen_mist.gdshader")
	mist_mat.set_shader_parameter("look_noise", noise)
	mist_mat.render_priority = 3
	fire_mat = ShaderMaterial.new()
	fire_mat.shader = load("res://render/cold_flame.gdshader")
	fire_mat.set_shader_parameter("look_noise", noise)
	fire_mat.render_priority = 4
	lit.resize(RUSHES.size())
	lit.fill(1.0)
	_burn.resize(LAMPS.size())
	for i in WICKS.size():
		wisps.append({"at": Vector3.ZERO, "vel": Vector3.ZERO, "mode": "away", "t": 0.0, "bright": 0.0, "near": 0.0})
	_lay()


## Where a rush's foot stands.
func bed() -> Vector3:
	return Vector3(C.x, level - DEEP, C.y)


func tip(i: int) -> Vector3:
	return Rush.axis(RUSHES[i], bed(), 1.0)


## The boards' line, resampled and set at its height: over the wet by half a metre, down to the turf at both ends.
func _lay() -> void:
	if not line.is_empty():
		return
	var pts := PackedVector2Array()
	for p: Array in row.get("walk", []):
		pts.append(Vector2(p[0], p[1]))
	if pts.size() < 2:
		return
	if pts[0].x > pts[-1].x:
		pts.reverse()
	line = _even(pts)
	var from := line[0]
	for p in line:                                           # the spur leaves where the raft is nearest
		if Vector2(p.x, p.z).distance_to(RAFT) < Vector2(from.x, from.z).distance_to(RAFT):
			from = p
	var to := RAFT + (Vector2(from.x, from.z) - RAFT).normalized() * 3.2
	spur = _even(PackedVector2Array([Vector2(from.x, from.z), Vector2(from.x, from.z).lerp(to, 0.5) + Vector2(1.4, 0.3), to]))
	for i in spur.size():
		spur[i].y = lerpf(from.y, level + 0.46, smoothstep(0.0, 1.0, float(i) / (spur.size() - 1)))


func _even(pts: PackedVector2Array) -> PackedVector3Array:
	var long := 0.0
	for i in range(1, pts.size()):
		long += pts[i - 1].distance_to(pts[i])
	var n := maxi(2, roundi(long / 2.0))
	var out := PackedVector3Array()
	var i := 1
	var gone := 0.0
	for q in n + 1:
		var want := long * q / n
		while i < pts.size() - 1 and gone + pts[i - 1].distance_to(pts[i]) < want:
			gone += pts[i - 1].distance_to(pts[i])
			i += 1
		var p := pts[i - 1].lerp(pts[i], clampf((want - gone) / maxf(pts[i - 1].distance_to(pts[i]), 0.01), 0.0, 1.0))
		out.append(Vector3(p.x, maxf(ground(p.x, p.y) + 0.20, level + 0.52), p.y))
	var y := PackedFloat32Array()
	for q in out.size():                                     # no jolts: the highest of its neighbours, evened out
		var top := -INF
		for e in range(maxi(0, q - 2), mini(out.size(), q + 3)):
			top = maxf(top, out[e].y)
		y.append(top)
	for q in out.size():
		var sum := 0.0
		var many := 0
		for e in range(maxi(0, q - 3), mini(out.size(), q + 4)):
			sum += y[e]
			many += 1
		var end := minf(q, out.size() - 1 - q) / 3.0
		out[q].y = lerpf(ground(out[q].x, out[q].z) + 0.09, sum / many, smoothstep(0.0, 1.0, end))
	return out


## The boards' line at an x.
func on_line(x: float) -> Vector3:
	for i in range(1, line.size()):
		if line[i].x >= x:
			return line[i - 1].lerp(line[i], clampf((x - line[i - 1].x) / maxf(line[i].x - line[i - 1].x, 0.01), 0.0, 1.0))
	return line[-1]


func _along(x: float) -> Vector3:
	return (on_line(x + 1.5) - on_line(x - 1.5)).normalized()


# ---- always there ----------------------------------------------------------------------------------------------------
func far() -> void:
	surface("rushes far", Rush.build(RUSHES, bed(), false), {"finish": rush_mat, "from": 0.0 if low else 95.0, "to": 3400.0})
	surface("mist", _mist(), {"finish": mist_mat, "shadow": false, "to": 1100.0})
	# where the water lies: the fen's own hollows and no others
	_nx = int(OPEN.size.x / CELL)
	var nz := int(OPEN.size.y / CELL)
	var in_ := PackedByteArray()                              # 1: lower than the water
	in_.resize(_nx * nz)
	var away := PackedInt32Array()
	for j in nz:
		for i in _nx:
			if ground(OPEN.position.x + (i + 0.5) * CELL, OPEN.position.y + (j + 0.5) * CELL) < level + 0.10:
				in_[j * _nx + i] = 1
				if i == 0 or j == 0 or i == _nx - 1 or j == nz - 1:
					away.append(j * _nx + i)
	while not away.is_empty():                                # what runs out over the edge is a valley, not a pool
		var q := away[-1]
		away.remove_at(away.size() - 1)
		if in_[q] == 0:
			continue
		in_[q] = 0
		for d in [-1, 1, -_nx, _nx]:
			var e: int = q + d
			if e >= 0 and e < in_.size() and absi(e % _nx - q % _nx) <= 1 and in_[e]:
				away.append(e)
	_wet = in_.duplicate()                                    # one cell further: the shore is the ground's, not the cells'
	for j in range(1, nz - 1):
		for i in range(1, _nx - 1):
			if in_[j * _nx + i] == 0:
				for d in [-1, 1, -_nx, _nx, -_nx - 1, -_nx + 1, _nx - 1, _nx + 1]:
					if in_[j * _nx + i + d]:
						_wet[j * _nx + i] = 1
						break


## Four sheets over the bog, their rims thinning out.
func _mist() -> Array:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tri := PackedInt32Array()
	var sheets := 2 if low else 4
	for q in sheets:
		var first := p.size()
		var y: float = level + [0.35, 0.80, 1.30, 1.85][q if not low else q * 2]
		for r in 7:
			var k := r / 6.0
			for s in 48:
				var a := TAU * s / 48.0
				var wide := k * (1.0 + 0.05 * sin(a * 3.0 + q) + 0.04 * sin(a * 7.0 - q * 2.0))
				p.append(Vector3(-348.0 + cos(a) * 205.0 * wide, y, 62.0 + sin(a) * 140.0 * wide))
				n.append(U_)
				uv.append(Vector2(1.0 - smoothstep(0.55, 1.0, k), 0.0))
				uv2.append(Vector2(q / 3.0 if not low else q * 0.66, 0.0))
				if r:
					var e := (s + 1) % 48
					var lo := first + (r - 1) * 48
					var hi := first + r * 48
					tri.append_array(PackedInt32Array([lo + s, hi + s, hi + e, lo + s, hi + e, lo + e]))
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = p
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_TEX_UV2] = uv2
	out[Mesh.ARRAY_INDEX] = tri
	return out


## Once the landmark stands in the world: the water, the flames and their light.
func _found() -> void:
	var ws = G.sys("water")
	if ws and ws.has_method("add_sheet"):
		_sheet = ws.add_sheet(OPEN.position.x, OPEN.position.y, level, CELL, _nx, _wet)
		_sheet.visibility_range_end = 2600.0
	var q := ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	q.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = RUSHES.size() + WICKS.size() + LAMPS.size()
	_fire = MultiMeshInstance3D.new()
	_fire.name = "flames"
	_fire.multimesh = mm
	_fire.material_override = fire_mat
	_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire.custom_aabb = AABB(Vector3(-620, level - 2.0, -140), Vector3(560, 60, 420))
	root.add_child(_fire)
	draws += 1
	for i in LAMPS.size():
		var p := on_line(LAMPS[i])
		var side := _along(LAMPS[i]).cross(U_).normalized()
		_lamp_at.append(p + side * 0.92 + U_ * 1.28)
	_glow = OmniLight3D.new()
	_glow.position = Vector3(C.x, level + 15.0, C.y)
	_carry = OmniLight3D.new()
	for l: OmniLight3D in [_glow, _carry]:
		l.light_color = Color(0.42, 0.86, 1.0)
		l.light_energy = 0.0
		l.visible = false
		l.omni_attenuation = 1.1
		root.add_child(l)
	_glow.omni_range = 46.0
	_carry.omni_range = 8.0


## A flame of the one MultiMesh. which: the rush it burns on, -1 one that wanders, -2 a lantern's warm one.
func _put(i: int, at: Vector3, bright: float, size: float, which: float) -> void:
	_fire.multimesh.set_instance_transform(i, Transform3D(Basis(), at))
	_fire.multimesh.set_instance_custom_data(i, Color(which, bright, size, fposmod(i * 0.137, 1.0)))


# ---- built when she comes --------------------------------------------------------------------------------------------
func near() -> void:
	if not low:
		surface("rushes", Rush.build(RUSHES, bed(), true), {"finish": rush_mat, "to": 95.0})
	_boards(part("boards", {"to": 330.0}))
	_deck(part("deck", {"to": 330.0}))
	_gate(part("gate", {"to": 420.0}))
	_raft(part("raft", {"to": 360.0}))
	_small()
	var k = part("whirl", {"to": 130.0, "shadow": false})     # about its own foot: tick() turns it
	for i in 46:
		var u := i / 45.0
		var a := u * TAU * 3.4
		var r: float = lerpf(0.55, 1.75, u) * k.jitter(0.86, 1.12)
		var p := Vector3(cos(a) * r, 0.15 + u * 2.3, sin(a) * r)
		var d := Vector3(-sin(a), 0.22, cos(a))
		F.petal(k, p, p + d * k.jitter(0.16, 0.34), k.jitter(0.03, 0.07), [Color("c9b06a"), Color("a88b45"), Color("8c9a48")][i % 3], Vector3(cos(a), 0.5, sin(a)))
	k = part("bar", {"to": 300.0})                            # about its pivot, pointing along +x
	for i in 9:
		k.beam(Vector3(0.55 * i - 0.9, 0, 0), Vector3(0.55 * (i + 1) - 0.9, 0, 0), 0.115 - 0.004 * i, F.RED if i % 2 else F.CREAM, F.PAINTED)
	k.block(Vector3(-0.98, -0.34, 0), Vector3(0.36, 0.52, 0.34), F.SLATE_STONE, Basis(Vector3.BACK, 0.12), F.WORN)
	k.cord(PackedVector3Array([Vector3(-0.98, -0.02, 0), Vector3(-0.98, -0.12, 0)]), 0.02, F.ROPE_PALE)


## Two lanes of long planks on sleepers, as over the marsh of Oze; posts where the wet is deep.
func _boards(k) -> void:
	for way: PackedVector3Array in [line, spur]:
		for i in way.size() - 1:
			var a := way[i]
			var b := way[i + 1]
			if way == line and Vector2(a.x - C.x, a.z - C.y).length() < ROUND - 0.4 and Vector2(b.x - C.x, b.z - C.y).length() < ROUND - 0.4:
				continue
			var d := (b - a).normalized()
			var x := U_.cross(d).normalized()
			for lane in [-1.0, 1.0]:
				for s in [-1.0, 1.0]:
					var off: Vector3 = x * (lane * 0.40 + s * 0.158)
					var tone := BOARD.darkened(k.jitter(0.0, 0.20)).lerp(Color("9aa08a"), k.jitter(0.0, 0.28))
					k.beam(a + off - d * 0.03 + U_ * (k.jitter(-0.007, 0.007) - 0.03), b + off + d * 0.03 + U_ * (k.jitter(-0.007, 0.007) - 0.03), 0.055, tone, F.WOOD, 0.295)
			k.beam(a - x * 0.92 - U_ * 0.14, a + x * 0.92 - U_ * 0.14, 0.17, PEAT.lightened(0.12), F.WOOD)
			var deep := a.y - ground(a.x, a.z)
			if deep > 0.42:
				for s in [-0.74, 0.74]:
					k.beam(a + x * s - U_ * (minf(deep, 2.6) + 0.5), a + x * s - U_ * 0.10, 0.13, PEAT, F.WOOD)
	# lamps where the way bends, a bench half way on either side
	for q in _posts():
		_lamp_post(k, q, true)
	for x in [-424.0, -309.0]:
		var p := on_line(x)
		var d := _along(x)
		var side := d.cross(U_).normalized() * (1.0 if x < C.x else -1.0)
		var b := Basis(d, U_, d.cross(U_))
		for i in 9:
			k.block(p + side * (0.98 + 0.27 * i * 0.62) - U_ * 0.03, Vector3(2.5, 0.055, 0.155), BOARD.darkened(k.jitter(0.0, 0.2)), b, F.WOOD)
		for s in [-1.1, 1.1]:
			for o in [1.0, 2.3]:
				k.beam(p + side * o + d * s - U_ * 1.4, p + side * o + d * s - U_ * 0.06, 0.13, PEAT, F.WOOD)
		F.bench(k, p + side * 1.95, atan2(-side.x, -side.z), 1.9)
	for i in LAMPS.size():
		var p := on_line(LAMPS[i])
		_lamp_post(k, [p, _along(LAMPS[i]).cross(U_).normalized()], false)


## Lamps that always burn: [the line's point, towards which side].
func _posts() -> Array:
	var out := []
	for x in [-497.0, -476.0, -334.5, -318.0, -300.0, -281.5, -262.0, -242.0]:
		out.append([on_line(x), _along(x).cross(U_).normalized() * (-1.0 if out.size() % 2 else 1.0)])
	return out


func _lamp_post(k, q: Array, burns: bool) -> void:
	var p: Vector3 = q[0]
	var side: Vector3 = q[1]
	var foot := p + side * 0.92
	k.beam(foot - U_ * 1.6, foot + U_ * 1.62, 0.085, PEAT.lightened(0.10), F.WOOD)
	k.beam(foot + U_ * 1.56 + side * 0.06, foot + U_ * 1.56 - side * 0.30, 0.05, PEAT.lightened(0.10), F.WOOD)
	if burns:
		k.lamp(foot + U_ * 1.24 - side * 0.22, 0.62)
	else:                                                    # an old one: a cage, its panes gone grey
		var c := foot + U_ * 1.28
		k.lathe(c + U_ * 0.13, PackedVector2Array([Vector2(0.15, 0.0), Vector2(0.10, 0.07), Vector2(0.03, 0.12)]), F.IRON, 6)
		k.lathe(c - U_ * 0.17, PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.125, 0.03)]), F.IRON, 6)
		for s in 6:
			var o: Vector3 = k.radial(TAU * s / 6.0)
			k.beam(c + o * 0.115 - U_ * 0.15, c + o * 0.14 + U_ * 0.13, 0.014, F.IRON)


## A round of boards among the stems, open to the sky.
func _deck(k) -> void:
	var mid := on_line(C.x)
	var c := Vector3(C.x, mid.y, C.y)
	var d := _along(C.x)
	var x := U_.cross(d).normalized()
	var b := Basis(x, U_, x.cross(U_))
	var n := int(ROUND * 2.0 / 0.30)
	for i in n:
		var off := -ROUND + (i + 0.5) * ROUND * 2.0 / n
		var half := sqrt(maxf(0.0, ROUND * ROUND - off * off))
		k.block(c + x * off - U_ * 0.03, Vector3(0.285, 0.06, half * 2.0), BOARD.darkened(k.jitter(0.0, 0.18)), b, F.WOOD)
	for i in 14:
		var o: Vector3 = k.radial(TAU * i / 14.0)
		var e: Vector3 = k.radial(TAU * (i + 1) / 14.0)
		k.beam(c + o * ROUND - U_ * 0.12, c + e * ROUND - U_ * 0.12, 0.16, PEAT.lightened(0.10), F.WOOD)
		k.beam(c + o * (ROUND - 0.12) - U_ * 2.6, c + o * (ROUND - 0.12) - U_ * 0.06, 0.17, PEAT, F.WOOD)
	# eleven small brass wicks let into the boards, each towards its rush
	for i in RUSHES.size():
		var o := Vector3(RUSHES[i][0], 0, RUSHES[i][1]).normalized()
		k.block(c + o * 2.95 + U_ * 0.004, Vector3(0.055, 0.02, 0.42), F.BRASS_KNOB, F.basis(atan2(o.x, o.z)), 4)
		k.bead(c + o * 3.24 + U_ * 0.012, 0.055, 0.014, F.BRASS_KNOB, 4)


## The toll gate, up to its knees in peat: two posts that lean, a bar, a booth with nobody in it, what it costs.
func _gate(k) -> void:
	var g := _gate_at()
	var at: Vector3 = g[0]
	var d: Vector3 = g[1]
	var n: Vector3 = g[2]
	for s in [-1.0, 1.0]:
		var foot: Vector3 = at + n * s * 1.65
		foot.y = ground(foot.x, foot.z)
		var up: Vector3 = (U_ + d * (0.10 if s > 0.0 else -0.05) + n * s * (0.13 if s < 0.0 else 0.05)).normalized()
		var b := Basis(n, up, n.cross(up)).orthonormalized()
		var y := -0.7
		for i in 5:                                          # rough drums, worn at the rim
			var h: float = [0.62, 0.55, 0.60, 0.52, 0.34][i]
			F.sack(k, foot + up * (y + h * 0.5), Vector3(0.36 - 0.018 * i, h * 0.54, 0.36 - 0.018 * i), b * Basis(U_, 0.5 * i), F.SLATE_STONE.lightened(0.10 - 0.05 * (i % 2)), 60 + i + int(s) * 9, 6, 5.0, 0.6)
			y += h * 0.96
		k.lathe(foot + up * (y - 0.02), PackedVector2Array([Vector2(0.12, 0.0), Vector2(0.34, 0.16), Vector2(0.36, 0.24), Vector2(0.30, 0.22), Vector2(0.02, 0.10)]), F.IRON, 10, 0, b)
		k.lamp(foot + up * (y + 0.24), 0.70)
	# a third lies in the peat
	var low_ := at + d * 5.4 - n * 3.1
	low_.y = ground(low_.x, low_.z)
	for i in 3:
		F.sack(k, low_ + (d * 0.9 + n * 0.35).normalized() * (0.62 * i) + U_ * (0.10 - 0.06 * i), Vector3(0.34, 0.33, 0.33), Basis(U_, 0.4 * i) * Basis(Vector3.RIGHT, 0.2 * i), F.SLATE_STONE, 77 + i, 6, 5.0, 0.6)
	# the booth, sunk by one corner
	var hut: Vector3 = g[3]
	var yaw: float = g[4]
	var b := F.basis(yaw) * Basis(Vector3.BACK, 0.075) * Basis(Vector3.RIGHT, -0.045)
	var size := Vector3(2.0, 2.15, 1.7)
	var foot := hut - U_ * 0.34
	k.block(foot + b * Vector3(0, size.y * 0.5, 0), size, F.PLASTER.darkened(0.04), b)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.beam(foot + b * Vector3(sx * 1.0, -0.4, sz * 0.85), foot + b * Vector3(sx * 1.0, size.y, sz * 0.85), 0.15, F.OAK, F.WOOD)
		k.beam(foot + b * Vector3(sx * 1.0, size.y, -0.95), foot + b * Vector3(sx * 1.0, size.y, 0.95), 0.14, F.OAK, F.WOOD)
		k.beam(foot + b * Vector3(-1.1, size.y, sx * 0.85), foot + b * Vector3(1.1, size.y, sx * 0.85), 0.14, F.OAK, F.WOOD)
		k.beam(foot + b * Vector3(-1.0, 0.92, sx * 0.86), foot + b * Vector3(1.0, 0.92, sx * 0.86), 0.10, F.OAK, F.WOOD)
	k.block(foot + b * Vector3(0.10, 1.38, 0.86), Vector3(0.86, 0.74, 0.05), F.DARK_OAK, b, F.WOOD)        # the window, its flap propped open
	k.block(foot + b * Vector3(0.10, 1.38, 0.89), Vector3(0.74, 0.62, 0.02), Color("d9a85c"), b, 10, 0.4)
	k.block(foot + b * Vector3(0.10, 0.96, 1.06), Vector3(1.10, 0.07, 0.42), F.PALE_WOOD, b, F.WOOD)
	k.block(foot + b * Vector3(0.10, 1.94, 1.16), Vector3(0.92, 0.05, 0.66), F.INDIGO, b * Basis(Vector3.RIGHT, 0.5), F.PAINTED)
	for sx in [-0.4, 0.6]:
		k.beam(foot + b * Vector3(sx, 1.02, 0.9), foot + b * Vector3(sx, 1.86, 1.36), 0.03, F.PALE_WOOD, F.WOOD)
	k.lathe(foot + b * Vector3(0.42, 1.0, 1.10), PackedVector2Array([Vector2(0.11, 0.0), Vector2(0.12, 0.03), Vector2(0.02, 0.035)]), F.BRASS_KNOB, 12, 4, b)   # a dish for the coins
	k.bead(foot + b * Vector3(-0.22, 1.05, 1.08), 0.05, 0.055, F.BRASS_KNOB, 4)                                 # a bell
	for s in [-1.0, 1.0]:                                    # its roof: two slopes of old thatch, moss on them
		var e0 := foot + b * Vector3(-1.42, size.y - 0.16, s * 1.42)
		var e1 := foot + b * Vector3(1.42, size.y - 0.16, s * 1.42)
		var r0 := foot + b * Vector3(-1.32, size.y + 1.12, 0)
		var r1 := foot + b * Vector3(1.32, size.y + 1.12, 0)
		var t := b * Vector3(0, 0.26, 0)
		var col := F.THATCH.lerp(MOSS, 0.42)
		if s > 0.0:
			k.face(e0 + t, e1 + t, r1 + t, r0 + t, col, F.STRAW)
			k.face(e1, e0, r0, r1, col.darkened(0.45))
			k.face(e0, e1, e1 + t, e0 + t, col.darkened(0.16), F.STRAW)
		else:
			k.face(e1 + t, e0 + t, r0 + t, r1 + t, col, F.STRAW)
			k.face(e0, e1, r1, r0, col.darkened(0.45))
			k.face(e1, e0, e0 + t, e1 + t, col.darkened(0.16), F.STRAW)
		for q in [-1.0, 1.0]:
			var lo: Vector3 = e0 if q < 0.0 else e1
			var hi: Vector3 = r0 if q < 0.0 else r1
			if q * s > 0.0:
				k.face(lo + t, lo, hi, hi + t, col.darkened(0.2), F.STRAW)
			else:
				k.face(lo, lo + t, hi + t, hi, col.darkened(0.2), F.STRAW)
	for s in [-1.0, 1.0]:                                    # gables
		var p0 := foot + b * Vector3(s * 0.99, size.y - 0.05, 0.85 * s)
		var p1 := foot + b * Vector3(s * 0.99, size.y - 0.05, -0.85 * s)
		var top := foot + b * Vector3(s * 0.99, size.y + 0.92, 0)
		F.tri(k, p0, p1, top, F.PLASTER.darkened(0.10))
	k.beam(foot + b * Vector3(-1.36, size.y + 1.40, 0), foot + b * Vector3(1.36, size.y + 1.40, 0), 0.24, F.THATCH.darkened(0.25))
	for i in 5:                                              # house leeks on the ridge
		k.flowers(foot + b * Vector3(-1.1 + 0.52 * i, size.y + 1.46, 0.05), 0.16, 700 + i, [Color("e08aa0"), Color("f3e0a0")][i % 2])
	# what it costs
	var sign: Vector3 = g[5]
	var sb := F.basis(g[6]) * Basis(Vector3.BACK, -0.06)
	for s in [-1.0, 1.0]:
		k.beam(sign + sb * Vector3(s * 0.66, -0.6, 0), sign + sb * Vector3(s * 0.66, 2.30, 0), 0.11, F.OAK, F.WOOD)
	for i in 6:
		k.block(sign + sb * Vector3(0, 0.88 + 0.245 * i, 0.05), Vector3(1.52, 0.236, 0.045), F.CREAM.darkened(k.jitter(0.02, 0.12)), sb, F.PAINTED)
	k.block(sign + sb * Vector3(0, 2.36, 0.10), Vector3(1.78, 0.07, 0.42), F.THATCH.lerp(MOSS, 0.5), sb * Basis(Vector3.RIGHT, 0.24), F.STRAW)
	# flat stones from the footpath to the boards
	F.stones(k, [Vector2(-507.0, 6.6), Vector2(-503.6, 11.6), Vector2(at.x, at.z)], ground, 1.05, 0.50)


## [the bar's middle, along the boards, to their right, the booth's foot, its yaw, the sign's foot, its yaw]
func _gate_at() -> Array:
	var d := line[1] - line[0]
	d.y = 0.0
	d = d.normalized()
	var n := d.cross(U_).normalized()                        # to the right, going east: the south side
	var at := line[0] - d * 0.9
	at.y = ground(at.x, at.z)
	var hut := at - n * 4.1 + d * 0.6
	hut.y = ground(hut.x, hut.z)
	var to := at - d * 1.6 - hut
	var sign := at + n * 3.0 - d * 1.2
	sign.y = ground(sign.x, sign.z)
	return [at, d, n, hut, atan2(to.x, to.z), sign, atan2(-d.x - n.x * 0.35, -d.z - n.z * 0.35)]


## The frogs' raft: logs bound with rope, a keeper's hut, three lodgings, and a stand with a score on it.
func _raft_basis() -> Transform3D:
	var to := Vector2(spur[0].x, spur[0].z) - RAFT
	return Transform3D(F.basis(atan2(to.x, to.y)), Vector3(RAFT.x, level + 0.44, RAFT.y))     # +z towards the boards


func _raft(k) -> void:
	var xf := _raft_basis()
	var b := xf.basis
	var at := func(x: float, y: float, z: float) -> Vector3: return xf * Vector3(x, y, z)
	for i in 17:                                             # the logs
		var x := -4.0 + 0.5 * i
		var out: float = k.jitter(-0.22, 0.22)
		var col := F.DRIFT.lerp(BOARD, 0.5).darkened(k.jitter(0.05, 0.26))
		F.tube(k, PackedVector3Array([at.call(x, -0.24, -3.3 + out), at.call(x + 0.02, -0.24, 0.0), at.call(x, -0.24, 3.2 + out)]), PackedVector2Array([Vector2(0.25, 0.25), Vector2(0.255, 0.255), Vector2(0.25, 0.25)]), [col], F.WOOD, 8)
		for s in [-1.0, 1.0]:                                # cut ends
			k.lathe(at.call(x, -0.24, (3.2 if s > 0.0 else -3.3) + out), PackedVector2Array([Vector2(0.25, 0.0), Vector2(0.12, 0.02), Vector2(0.01, 0.025)]), Color("d8b888"), 8, F.WOOD, b * Basis(Vector3.RIGHT, PI * 0.5 * s))
	for z in [-2.4, 0.1, 2.4]:
		k.beam(at.call(-4.2, -0.01, z), at.call(4.2, -0.01, z), 0.15, F.DARK_OAK, F.WOOD, 0.07)
		for i in 8:
			k.hoop(at.call(-4.0 + i * 1.0, -0.24, z + 0.10), 0.272, 0.020, F.ROPE_PALE, k.axis_basis(b.z), 10, 0)
	# the keeper's hut: he is out
	F.hut(k, at.call(2.35, -0.30, -1.70), atan2(b.z.x, b.z.z) + 0.10, Vector3(2.5, 1.95, 2.0), F.THATCH, false, 0.2)
	# the great jar on its side: the basses
	var j := at.call(-2.75, 0.44, -1.55) as Vector3
	var out_ := (b * Vector3(0.35, 0.05, 1.0)).normalized()
	k.lathe(j - out_ * 0.72, PackedVector2Array([Vector2(0.22, 0.0), Vector2(0.44, 0.10), Vector2(0.575, 0.42), Vector2(0.56, 0.80), Vector2(0.42, 1.10), Vector2(0.37, 1.18), Vector2(0.45, 1.28), Vector2(0.41, 1.30), Vector2(0.33, 1.20), Vector2(0.36, 0.95), Vector2(0.02, 0.50)]),
		Color("a8623e"), 20, F.WORN, k.axis_basis(out_))
	for q in 7:
		k.bead(j + b * Vector3(-0.75 + 0.24 * q, -0.40, 0.16 * sin(q * 2.0)), 0.20, 0.13, MOSS.darkened(k.jitter(0.0, 0.2)), 5)
	# a thatched house as high as a knee: the tenors
	var h := at.call(-0.35, 0.05, -2.10) as Vector3
	k.block(h + U_ * 0.34, Vector3(1.05, 0.68, 0.80), F.PLASTER, b)
	for sx in [-0.52, 0.52]:
		for sz in [-0.40, 0.40]:
			k.beam(h + b * Vector3(sx, 0, sz), h + b * Vector3(sx, 0.70, sz), 0.07, F.OAK, F.WOOD)
	k.lathe(h + b * Vector3(-0.12, 0.26, 0.405), PackedVector2Array([Vector2(0.21, 0.0), Vector2(0.20, 0.02), Vector2(0.01, 0.022)]), Color("3a2a22"), 14, 0, k.axis_basis(b.z))
	k.block(h + b * Vector3(0.30, 0.42, 0.405), Vector3(0.20, 0.20, 0.02), Color("d9a85c"), b, 10, 0.2)
	k.lathe(h + U_ * 0.64, PackedVector2Array([Vector2(0.86, 0.0), Vector2(0.80, 0.10), Vector2(0.52, 0.34), Vector2(0.22, 0.62), Vector2(0.05, 0.78)]), F.THATCH, 16, F.STRAW, b)
	k.lathe(h + U_ * 0.66, PackedVector2Array([Vector2(0.30, -0.02), Vector2(0.84, -0.04)]), F.THATCH.darkened(0.42), 16, 0, b)
	# teacups upside down on a shelf: the trebles
	var s0 := at.call(3.15, 0.0, 1.35) as Vector3
	var sb := b * Basis(U_, -0.95)
	k.block(s0 + U_ * 0.62, Vector3(1.75, 0.055, 0.44), F.PALE_WOOD, sb, F.WOOD)
	for sx in [-0.74, 0.74]:
		k.beam(s0 + sb * Vector3(sx, 0, 0), s0 + sb * Vector3(sx, 0.62, 0), 0.08, F.OAK, F.WOOD)
	for q in 4:
		var c := s0 + sb * Vector3(-0.62 + 0.42 * q, 0.65, -0.05)
		var cup: Color = [Color("e9eef0"), Color("9fc0cf"), Color("e7c7c0"), Color("dfe5c0")][q]
		k.lathe(c, PackedVector2Array([Vector2(0.135, 0.0), Vector2(0.140, 0.02), Vector2(0.125, 0.10), Vector2(0.085, 0.155), Vector2(0.050, 0.160), Vector2(0.050, 0.182), Vector2(0.038, 0.182), Vector2(0.002, 0.165)]), cup, 14, 0, sb)
		k.hoop(c + sb * Vector3(0.145, 0.085, 0), 0.042, 0.011, cup.darkened(0.05), k.axis_basis(sb.z), 10, 0)
	# the stand: a score, a rush for a stick, a box to stand on
	var st := at.call(-0.25, 0.0, 0.55) as Vector3
	for q in 3:
		k.beam(st + U_ * 0.42, st + b * (Basis(U_, TAU * q / 3.0) * Vector3(0, 0, 0.32)), 0.032, F.DARK_OAK, F.WOOD)
	k.beam(st + U_ * 0.40, st + U_ * 1.10, 0.035, F.DARK_OAK, F.WOOD)
	var tilt := b * Basis(Vector3.RIGHT, 0.62 - PI * 0.5)
	k.block(st + U_ * 1.16, Vector3(0.62, 0.025, 0.42), F.DARK_OAK, b * Basis(Vector3.RIGHT, 0.98), F.WOOD)
	for sx in [-0.145, 0.145]:
		k.block(st + b * Vector3(sx, 1.180, 0.016), Vector3(0.27, 0.008, 0.36), F.CREAM, b * Basis(Vector3.RIGHT, 0.98), F.PAINTED)
		for q in 8:                                          # bellies, large and small
			var u := Vector3(sx - 0.09 + 0.06 * (q % 4), 0.0, -0.09 + 0.15 * (q / 4))
			k.block(st + U_ * 1.186 + b * Basis(Vector3.RIGHT, 0.98) * u + b * Vector3(0, 0, 0.018), Vector3(0.018, 0.006, 0.018) * float([2.0, 1.0, 1.5, 0.8][(q + int(sx * 9.0) + 4) % 4]), Color("3b3144"), b * Basis(Vector3.RIGHT, 0.98))
	k.cord(PackedVector3Array([st + b * Vector3(0.24, 1.10, 0.18), st + b * Vector3(0.33, 1.42, 0.02)]), 0.009, Color("7fa04a"))
	k.block(at.call(-0.25, 0.10, 1.32), Vector3(0.70, 0.20, 0.50), F.OAK.lightened(0.10), b, F.WOOD)
	k.block(at.call(-0.25, 0.205, 1.32), Vector3(0.62, 0.02, 0.42), F.RED.darkened(0.22), b)
	# what a keeper of frogs needs
	k.lathe(at.call(1.10, 0.0, -0.55), PackedVector2Array([Vector2(0.16, 0.0), Vector2(0.20, 0.30), Vector2(0.185, 0.30), Vector2(0.15, 0.05), Vector2(0.01, 0.04)]), Color("8fa3a8"), 14, 4, b)
	F.basket(k, at.call(-3.45, 0.02, 0.85), 0.6, 0.8)
	k.beam(at.call(3.95, -1.4, -3.0), at.call(3.95, 1.9, -3.0), 0.10, PEAT, F.WOOD)
	k.beam(at.call(-3.95, -1.4, 2.9), at.call(-3.95, 1.9, 2.9), 0.10, PEAT, F.WOOD)
	for p: Vector3 in [at.call(3.95, 1.55, -3.0), at.call(-3.95, 1.55, 2.9)]:
		k.lamp(p + b * Vector3(-0.2 * signf((b.inverse() * (p - xf.origin)).x), 0, 0), 0.60)
	k.swag(at.call(3.95, 1.80, -3.0), at.call(1.30, 2.55, -1.6), 0.30, 0.012, F.ROPE_PALE)
	F.punt(k, Vector3(at.call(-5.25, 0, 0.2).x, level - 0.06, at.call(-5.25, 0, 0.2).z), atan2(b.z.x, b.z.z) + 0.06, 4.4, 1.05)
	# the singers
	_frogs = []
	var face := atan2(b.z.x, b.z.z)
	for f: Array in [[0, j + out_ * 0.34 - U_ * 0.17, face + 0.30, 1.75, "6f8a3a"], [0, at.call(-3.45, 0.02, -0.55), face + 0.75, 1.45, "8a7a3c"],
			[1, h + b * Vector3(-0.12, 0.01, 0.62), face - 0.05, 1.02, "5f9a48"], [1, h + b * Vector3(0.44, 0.01, 0.70), face + 0.2, 0.92, "86a83e"], [1, h + b * Vector3(-0.60, 0.01, 0.62), face - 0.35, 0.86, "4f8f5a"],
			[2, s0 + sb * Vector3(-0.42, 0.65, 0.12), face - 0.95, 0.50, "a8c040"], [2, s0 + sb * Vector3(0.0, 0.65, 0.13), face - 0.85, 0.44, "7fc060"], [2, s0 + sb * Vector3(0.43, 0.65, 0.12), face - 1.05, 0.48, "c8b83c"],
			[2, s0 + sb * Vector3(0.64, 0.83, -0.05), face - 0.95, 0.42, "8fc84a"]]:
		_frogs.append([f[0], F.frog(k, f[1], f[2], f[3], Color(str(f[4]))), float(f[3])])


## Rushes of the usual size round the great ones and along the tarn; lily leaves on the still water.
func _small() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417
	var clump := PackedFloat32Array()
	for i in RUSHES.size():
		var foot := Rush.axis(RUSHES[i], bed(), 0.0)
		for q in 4 if not low else 2:
			var a := rng.randf() * TAU
			var r := float(RUSHES[i][3]) + rng.randf_range(0.15, 1.3)
			var s := rng.randf_range(0.8, 1.25)
			clump.append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(foot.x + cos(a) * r, level - 0.55, foot.z + sin(a) * r))))
	for i in 74 if not low else 30:
		var a := rng.randf() * TAU
		var p := C + Vector2(cos(a), sin(a)) * 40.0
		for q in 26:                                         # in from outside until the ground dips under
			if ground(p.x, p.y) < level - 0.05:
				break
			p = p.lerp(C, 0.035)
		if on_line(p.x).distance_to(Vector3(p.x, on_line(p.x).y, p.y)) < 2.2:
			continue
		var s := rng.randf_range(0.62, 1.08)
		clump.append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, minf(ground(p.x, p.y), level) - 0.25, p.y))))
	var k = Kit.new()
	k.rng.seed = 91
	for i in 17:
		var a: float = i * 2.399
		var r := 0.05 + 0.30 * sqrt(i / 17.0)
		var foot := Vector3(cos(a) * r, 0, sin(a) * r)
		var long: float = k.jitter(1.35, 2.45)
		var out := Vector3(cos(a), 0, sin(a)) * long * k.jitter(0.08, 0.30)
		var mid := foot + out * 0.28 + U_ * long * 0.55
		var tip_ := foot + out + U_ * long
		var col := Color("54803a").lerp(Color("a3b04c"), k.jitter(0.0, 0.8))
		var side := out.cross(U_).normalized() * 0.013
		k.face(foot - side, foot + side, mid + side * 0.9, mid - side * 0.9, col.darkened(0.22), 5, 0.0, 0.35)
		k.face(mid - side * 0.9, mid + side * 0.9, tip_ + side * 0.15, tip_ - side * 0.15, col, 5, 0.35, 1.0)
		if i % 3 == 0:
			var at := mid.lerp(tip_, 0.62)
			for e in 3:                                      # a bunch of small brown ears
				k.lathe(at + Vector3(k.jitter(-0.05, 0.05), k.jitter(-0.07, 0.05), k.jitter(-0.05, 0.05)) + side * 3.0, PackedVector2Array([Vector2(0.002, -0.032), Vector2(0.020, 0.0), Vector2(0.002, 0.030)]), Color("9c6b38"), 4)
	sow("clump", k.build(), clump, {"to": 150.0, "cell": 45.0, "shadow": false})
	var pads := PackedFloat32Array()
	for i in 210 if not low else 80:
		var at := C + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf_range(0.04, 1.0)) * 31.0 if i % 3 else RAFT + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5.6, 14.0)
		if ground(at.x, at.y) > level - 0.7 or Vector2(on_line(at.x).x - at.x, on_line(at.x).z - at.y).length() < 1.7 or at.distance_to(LILY) < 1.4 or (at.distance_to(C) < ROUND + 0.8):
			continue
		if sin(at.x * 0.31) + sin(at.y * 0.37 + at.x * 0.12) < 0.1:      # in rafts, the water between left open
			continue
		var s := rng.randf_range(0.55, 1.25)
		pads.append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(at.x, level + rng.randf_range(0.012, 0.030), at.y))))
	k = Kit.new()
	var n := 14
	for i in n - 1:                                          # a round leaf with a notch, its rim a little up
		var a0 := TAU * (i + 0.5) / n
		var a1 := TAU * (i + 1.5) / n
		var p0 := Vector3(cos(a0) * 0.36, 0.014 + 0.012 * sin(a0 * 3.0), sin(a0) * 0.36)
		var p1 := Vector3(cos(a1) * 0.36, 0.014 + 0.012 * sin(a1 * 3.0), sin(a1) * 0.36)
		F.tri(k, Vector3.ZERO, p1, p0, Color("6f8f3c").lerp(Color("8c5a44"), 0.18 + 0.12 * (i % 3)))
	sow("pads", k.build(), pads, {"to": 170.0, "cell": 45.0, "shadow": false})


# ---- in her presence -------------------------------------------------------------------------------------------------
func wake() -> void:
	G.on("spell:cast", _cast)
	for way: PackedVector3Array in [line, spur]:
		for i in range(0, way.size() - 1):
			var a := way[i]
			var b := way[i + 1]
			var d := (b - a).normalized()
			var x := U_.cross(d).normalized()
			solid_box(Transform3D(Basis(x, d.cross(x), d), (a + b) * 0.5 - U_ * 0.16), Vector3(1.66, 0.32, a.distance_to(b) + 0.12))
	solid_cylinder(Vector3(C.x, on_line(C.x).y - 0.40, C.y), ROUND, 0.40)
	for i in RUSHES.size():
		solid_cylinder(Rush.axis(RUSHES[i], bed(), 0.0) - U_ * 0.5, Rush.thick(RUSHES[i], 0.06) * 0.98, 12.0)
	for x in [-424.0, -309.0]:
		var p := on_line(x)
		var d := _along(x)
		var side := d.cross(U_).normalized() * (1.0 if x < C.x else -1.0)
		var b := Basis(d, U_, d.cross(U_))
		solid_box(Transform3D(b, p + side * 1.72 - U_ * 0.16), Vector3(2.5, 0.32, 1.65))
		solid_box(Transform3D(b, p + side * 1.95 + U_ * 0.24), Vector3(1.9, 0.48, 0.48))
	var g := _gate_at()
	for s in [-1.0, 1.0]:
		var foot: Vector3 = (g[0] as Vector3) + (g[2] as Vector3) * s * 1.65
		solid_cylinder(Vector3(foot.x, ground(foot.x, foot.z) - 0.4, foot.z), 0.40, 2.6)
	solid_box(Transform3D(F.basis(g[4]), (g[3] as Vector3) + U_ * 1.1), Vector3(2.1, 3.2, 1.9))
	solid_box(Transform3D(F.basis(g[6]), (g[5] as Vector3) + U_ * 1.2), Vector3(1.5, 2.4, 0.14))
	var xf := _raft_basis()
	solid_box(xf * Transform3D(Basis(), Vector3(0, -0.24, 0)), Vector3(8.5, 0.48, 6.6))
	solid_box(xf * Transform3D(Basis(U_, 0.10), Vector3(2.35, 1.0, -1.70)), Vector3(2.5, 2.2, 2.0))
	solid_cylinder(xf * Vector3(-2.75, 0.0, -1.55), 0.62, 1.0)
	solid_box(xf * Transform3D(Basis(), Vector3(-0.35, 0.45, -2.10)), Vector3(1.1, 1.0, 0.85))
	solid_box(xf * Transform3D(Basis(U_, -0.95), Vector3(3.15, 0.35, 1.35)), Vector3(1.75, 0.7, 0.44))
	solid_cylinder(xf * Vector3(-0.25, 0.0, 0.55), 0.22, 1.1)
	# the bar, on its post
	_bar = near_root.get_node_or_null("bar")
	_whirl = near_root.get_node_or_null("whirl")
	if _whirl:
		_whirl.position = Vector3(WHIRL.x, level + 0.05, WHIRL.y)
	_label(g)
	_sacs = _many("sacs", _frogs.size(), Color("e8dfae"))
	_petals()
	# what can be done
	hotspot((g[5] as Vector3) + U_ * 1.2 + F.basis(g[6]) * Vector3(0, 0, 0.6), 2.2, "regions.lampwick_fen.look", _read)
	hotspot((g[3] as Vector3) + U_ * 1.1 + F.basis(g[4]) * Vector3(0.1, 0, 1.3), 1.9, "regions.lampwick_fen.tell", _tell, func() -> bool: return _bar_up < 0.05)
	hotspot(xf * Vector3(-0.25, 1.1, 0.75), 1.5, "regions.lampwick_fen.score", _score)
	for q in 3:
		hotspot(xf * [Vector3(-2.55, 0.8, -0.9), Vector3(-0.35, 0.9, -1.5), Vector3(3.0, 0.8, 1.05)][q], 1.6, "regions.lampwick_fen.pat%d" % q, _pat.bind(q), func() -> bool: return _choir < 0.0)
	for i in range(1, LAMPS.size()):
		hotspot(_lamp_at[i] - U_ * 0.2, 1.7, "regions.lampwick_fen.light", _light.bind(i, 0.0), _dark.bind(i))
	guests("dragonflies", PackedVector2Array([Vector2(-330, 70), Vector2(-296, 100), Vector2(-420, 66), Vector2(-466, 30)]), 7.0, 18.0)
	guests("cranes", PackedVector2Array([Vector2(-262, 60), Vector2(-388, 10), Vector2(-420, 100)]), 6.0, 17.5)
	guests("frogs", PackedVector2Array([Vector2(-342, 112), Vector2(-292, 118), Vector2(-430, 66), Vector2(-470, 60)]), 16.0, 7.0)
	guests("glowmoths", PackedVector2Array([Vector2(-262, 34), Vector2(-436, 14), Vector2(-316, 20), Vector2(-404, 150)]), 19.0, 5.0)
	_scatter()


func sleep() -> void:
	G.off("spell:cast", _cast)
	_bar = null
	_whirl = null
	_sacs = null
	_lily = null
	_choir = -1.0
	for w: Dictionary in wisps:
		if w.mode != "lit":
			w.mode = "away"
			w.bright = 0.0


## The state of a save: which wicks burn.
func begin() -> void:
	if far_ready and _fire == null:
		_found()
	var won := _won()
	for i in lit.size():
		lit[i] = 1.0
	for i in WICKS.size():
		lit[WICKS[i]] = 1.0 if won[i] else 0.0
		wisps[i].mode = "lit" if won[i] else "away"
		wisps[i].bright = 0.0
	_thick = _want_thick()
	_open = 1.0 if won[SLEEPY] else 0.0
	_show()
	if awake:
		_scatter()


func _won() -> Array:
	var st := state()
	if not (st.get("wisps") is Array) or (st["wisps"] as Array).size() != WICKS.size():
		st["wisps"] = [0, 0, 0, 0, 0]
	var out := []
	for v in st["wisps"]:
		out.append(int(v) == 1)
	return out


func _count() -> int:
	return _won().count(true)


func _want_thick() -> float:
	return lerpf(1.0, 0.22, float(_count()) / WICKS.size())


func _hour() -> float:
	var sky = G.sys("sky")
	return float(sky.hour()) if sky else 12.0


func _is_night() -> bool:
	var h := _hour()
	return h >= DUSK or h < DAWN


## The wick flames, the lights and the glow in the mist as they are now.
func _show() -> void:
	rush_mat.set_shader_parameter("lit", lit)
	if _fire == null:
		return
	for i in RUSHES.size():
		_put(i, tip(i), lit[i], 1.5, float(i))
	for i in WICKS.size():
		_put(RUSHES.size() + i, wisps[i].at, 0.0, 0.3, -1.0)
	for i in LAMPS.size():
		_put(RUSHES.size() + WICKS.size() + i, _lamp_at[i], 0.0, 0.16, -2.0)


func drift(dt: float) -> void:
	if _fire == null:
		return
	var moved := false
	for i in WICKS.size():
		if wisps[i].mode == "lit" and lit[WICKS[i]] < 1.0:
			lit[WICKS[i]] = minf(1.0, lit[WICKS[i]] + dt * 0.45)
			_put(WICKS[i], tip(WICKS[i]), lit[WICKS[i]], 1.5, float(WICKS[i]))
			moved = true
	if moved:
		rush_mat.set_shader_parameter("lit", lit)
	_slow -= dt
	if _slow > 0.0:
		return
	_slow = 0.25
	var sky = G.sys("sky")
	var w: Dictionary = sky.weather if sky else {}
	_night_ = clampf(float(w.get("night", 0.0)) + 0.5 * float(w.get("dusk", 0.0)), 0.0, 1.0)
	var h := _hour()
	var early := smoothstep(3.5, 5.5, h) * (1.0 - smoothstep(7.5, 10.5, h))
	_thick = move_toward(_thick, _want_thick(), 0.02)
	var burning := 0.0
	for v in lit:
		burning += v / RUSHES.size()
	mist_mat.set_shader_parameter("thick", _thick * maxf(maxf(_night_, early), 0.44 + 0.30 * float(w.get("overcast", 0.0))))
	mist_mat.set_shader_parameter("glow", Vector4(C.x, C.y, burning * _night_, 62.0))
	_glow.light_energy = 5.5 * burning * _night_
	_glow.visible = _night_ > 0.05


func tick(dt: float, her: Vector3) -> void:
	var P = G.sys("player")
	if _last != Vector3.INF:
		var v := Vector2(her.x - _last.x, her.z - _last.z) / maxf(dt, 0.001)
		_going = _going.lerp(v if v.length() < 40.0 else Vector2.ZERO, minf(1.0, dt * 8.0))
	_last = her
	var night := _is_night()
	var best := 0.0
	for i in WICKS.size():
		var w: Dictionary = wisps[i]
		if w.mode == "lit":
			continue
		if w.mode == "away":
			if night:
				_home(i)
			else:
				continue
		elif not night and w.mode != "up":
			w.mode = "away"
			_put(RUSHES.size() + i, w.at, 0.0, 0.3, -1.0)
			w.bright = 0.0
			continue
		w.t = float(w.t) + dt
		var want := 1.0
		match str(w.mode):
			"home": want = _live(i, w, dt, her)
			"with": _follow(i, w, dt, her, P)
			"up": _rise(i, w, dt)
		w.bright = move_toward(float(w.bright), want, dt * 1.6)
		if w.mode != "lit":
			_put(RUSHES.size() + i, w.at, float(w.bright), 0.30, -1.0)
		var near_ := clampf(1.0 - (w.at as Vector3).distance_to(her) / 22.0, 0.0, 1.0) * float(w.bright)
		if near_ > best:
			best = near_
			_carry.position = w.at
	_carry.visible = best > 0.02
	_carry.light_energy = 1.5 * minf(1.0, best * 1.6) * _night_
	_hum -= dt
	if _hum <= 0.0:                                          # now and then one of them rings, softly
		_hum = 2.6
		for i in WICKS.size():
			if wisps[i].mode in ["home", "with"] and i != SLEEPY and (wisps[i].at as Vector3).distance_to(her) < 26.0:
				sound("crystal_chime", wisps[i].at, 0.13, NOTES[i], 0.35 * i)
	_lanterns(dt)
	_choir_tick(dt, her)
	if _whirl:
		_whirl.rotation.y += dt * 4.2
		_whirl.visible = wisps[CAUGHT].mode == "home"
	if _bar:
		_bar_tick(dt)


## Somewhere in its own corner, at dusk.
func _scatter() -> void:
	for i in WICKS.size():
		if wisps[i].mode == "away" and _is_night():
			_home(i)


func _home(i: int) -> void:
	var w: Dictionary = wisps[i]
	w.mode = "home"
	w.t = 0.0
	w.vel = Vector3.ZERO
	w.bright = 0.0
	match i:
		SHY:
			w.at = _hide()
		PLAYFUL:
			w.at = Vector3(HAUNT.x, level + 1.5, HAUNT.y)
		SLEEPY:
			w.at = Vector3(LILY.x, level + 0.42, LILY.y)
		AFRAID:
			w["on"] = 0
			w.at = _lamp_at[0]
		CAUGHT:
			w.at = Vector3(WHIRL.x, level + 1.5, WHIRL.y)


## Behind the booth.
func _hide() -> Vector3:
	var g := _gate_at()
	return (g[3] as Vector3) + F.basis(g[4]) * Vector3(-1.5, 1.35, -1.55)


## Whether the view rests on a place.
func _looked_at(p: Vector3) -> bool:
	var cam := root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	if cam == null:
		return false
	var to := p - cam.global_position
	return to.length() < 60.0 and to.normalized().dot(-cam.global_basis.z) > 0.80


## A light that has not been won yet does what it does. Comes back: how bright it is.
func _live(i: int, w: Dictionary, dt: float, her: Vector3) -> float:
	var to: Vector3 = her + U_ * 1.35 - (w.at as Vector3)
	var far_ := to.length()
	if far_ < (12.0 if i != SLEEPY else 6.0) and not bool(w.get("met", false)):
		w["met"] = true
		if i != SLEEPY or _open < 0.5:
			say("meet_" + NAMES[i])
	match i:
		SHY:
			var seen := _looked_at(w.at)
			if seen:                                         # stands still; stared at from near by it slips away
				w.near = float(w.near) + dt
				if far_ < 6.0 and float(w.near) > 5.0:
					w.near = 0.0
					w.at = _hide()
					w.bright = 0.0
				return 0.38
			w.near = 0.0
			if far_ < 34.0 and _going.length() < 7.0:
				var step := minf(dt * (2.3 + 0.05 * far_), maxf(0.0, far_ - 0.7))
				w.at = (w.at as Vector3) + to.normalized() * step
				w.at.y = maxf(w.at.y, maxf(ground(w.at.x, w.at.z), level) + 0.9)
			if far_ < 1.5:
				_join(i, w)
			return 0.9
		PLAYFUL:
			var flat := Vector2(to.x, to.z)
			var way := flat.normalized()
			var closing := -_going.dot(way)                  # > 0: she comes nearer
			var want := Vector2.ZERO
			var at2 := Vector2(w.at.x, w.at.z)
			if closing < -1.6 and flat.length() < 46.0:
				want = way * (_going.length() + 2.8)
				w["after"] = 1.2
			elif float(w.get("after", 0.0)) > 0.0 and closing < 0.6:
				w["after"] = float(w["after"]) - dt
				want = way * 3.0
			elif closing > 0.5 and flat.length() < 15.0:
				w["after"] = 0.0
				want = -way * 8.2
				if at2.distance_to(HAUNT) > 24.0:            # round, not away for good
					want = want.rotated(1.15 if (at2 - HAUNT).cross(-way) > 0.0 else -1.15) + (HAUNT - at2).normalized() * 3.0
			else:
				want = Vector2(cos(float(w.t) * 1.3), sin(float(w.t) * 1.7)) * 1.5 + (HAUNT - at2) * 0.09
			var v := Vector2(w.vel.x, w.vel.z).lerp(want, minf(1.0, dt * 3.2))
			w.vel = Vector3(v.x, 0, v.y)
			w.at = (w.at as Vector3) + w.vel * dt
			var high := maxf(ground(w.at.x, w.at.z), level) + 1.45 + 0.25 * sin(float(w.t) * 2.1)
			w.at.y = lerpf(w.at.y, high, minf(1.0, dt * 3.0))
			if flat.length() < 1.5 and float(w.get("after", 0.0)) > 0.0:
				_join(i, w)
			return 1.0
		SLEEPY:
			if _open > 0.0:
				_open = minf(1.0, _open + dt * 0.35)
				_bloom()
				w.at = Vector3(LILY.x, level + 0.42 + 0.9 * smoothstep(0.6, 1.0, _open), LILY.y)
				var P = G.sys("player")
				if _open >= 1.0 and not (P and P.on_broom) and (far_ < 6.0 or not bool(w.get("lost", false))):
					w["lost"] = false
					_join(i, w)
				return lerpf(0.22, 1.0, _open)
			return 0.17 + 0.05 * sin(float(w.t) * 1.1)
		AFRAID:
			var on := int(w.get("on", 0))
			if w.has("hop"):                                 # on its way to the next lantern
				var u := float(w["hop"]) + dt / 0.95
				w["hop"] = u
				var a: Vector3 = _lamp_at[int(w["from"])]
				w.at = a.lerp(_lamp_at[on], smoothstep(0.0, 1.0, u)) + U_ * 1.1 * sin(PI * clampf(u, 0.0, 1.0))
				if u >= 1.0:
					w.erase("hop")
					w.t = 0.0
					_burn[on] = maxf(_burn[on], 20.0)
					sound("crystal_chime", w.at, 0.22, 1.0 + 0.12 * on)
				return 1.0
			w.at = _lamp_at[on] + Vector3(0.02 * sin(float(w.t) * 9.0), 0.0, 0.0)
			if on == LAMPS.size() - 1:
				if float(w.t) > 0.9:
					w.mode = "up"
					w.t = 0.0
					w["from_"] = w.at
				return 1.0
			if on > 0 and _burn[on] <= 0.0:                  # out: back it runs
				w["from"] = on
				w["on"] = 0
				w["hop"] = 0.0
				say("out")
				return 1.0
			if _burn[on + 1] > 0.0 and float(w.t) > 0.5:
				w["from"] = on
				w["on"] = on + 1
				w["hop"] = 0.0
			return 0.65 + 0.2 * sin(float(w.t) * 7.0)
		CAUGHT:
			var o := Vector2(w.at.x, w.at.z) - WHIRL
			var ring := Vector2(cos(float(w.t) * 3.1), sin(float(w.t) * 3.1)) * 0.75
			var v := Vector2(w.vel.x, w.vel.z)
			var mid := o - (w.get("ring", Vector2.ZERO) as Vector2)
			v += (-1.9 * mid - 0.34 * v) * dt
			mid += v * dt
			w["ring"] = ring
			w.vel = Vector3(v.x, 0, v.y)
			w.at = Vector3(WHIRL.x + mid.x + ring.x, level + 1.45 + 0.35 * sin(float(w.t) * 2.3), WHIRL.y + mid.y + ring.y)
			if mid.length() > 8.0:
				w["free"] = true
				_join(i, w)
			return 1.0
	return 1.0


## Won: it comes along.
func _join(i: int, w: Dictionary) -> void:
	w.mode = "with"
	w.t = 0.0
	w.near = 0.0
	say("with_" + NAMES[i])
	sound("crystal_chime", w.at, 0.42, NOTES[i])
	sound("crystal_chime", w.at, 0.34, NOTES[i] * 1.5, 0.16)
	var fx = G.sys("fx")
	if fx:
		fx.ring(w.at, {"radius": 1.1, "color": Color(0.5, 0.9, 1.0), "dur": 0.7, "intensity": 0.8})


## Beside her shoulder, each in its own place; too fast for it on the broom.
func _follow(i: int, w: Dictionary, dt: float, her: Vector3, P) -> void:
	var yaw := float(P.yaw) if P and "yaw" in P else 0.0
	var b := F.basis(yaw)
	var a := 2.2 + 0.72 * i
	var want := her + b * Vector3(sin(a) * 1.15, 1.35 + 0.16 * sin(float(w.t) * 1.9 + i), cos(a) * 1.15)
	var at: Vector3 = w.at
	w.at = at.lerp(want, 1.0 - exp(-dt * 3.4))
	if at.distance_to(want) > 16.0 or (P and "on_broom" in P and P.on_broom):
		w.near = float(w.near) + dt
		if float(w.near) > 2.2:
			w.near = 0.0
			_home(i)
			if i == SLEEPY:                                  # it stays awake, by its flower, till she comes there on foot
				_open = 0.5
				w["lost"] = true
			say("lost")
		return
	w.near = 0.0
	if Vector2(her.x - C.x, her.z - C.y).length() < ROUND + 4.5:
		w.mode = "up"
		w.t = 0.0
		w["from_"] = w.at


## Up round its own rush to the wick.
func _rise(i: int, w: Dictionary, dt: float) -> void:
	var u := clampf(float(w.t) / 6.5, 0.0, 1.0)
	var r: Array = RUSHES[WICKS[i]]
	var k := smoothstep(0.0, 1.0, u)
	var t := lerpf(0.16, 1.0, k)
	var a := float(w.t) * 2.3
	var stem: Vector3 = Rush.axis(r, bed(), t) + Vector3(cos(a), 0, sin(a)) * (Rush.thick(r, t) + 0.9) * (1.0 - smoothstep(0.85, 1.0, u))
	w.at = (w["from_"] as Vector3).lerp(stem, smoothstep(0.0, 0.32, u))
	if int(float(w.t) * 2.0) != int((float(w.t) - dt) * 2.0):
		sound("crystal_chime", w.at, 0.24, NOTES[i] * (1.0 + 0.09 * int(float(w.t) * 2.0)))
	if u >= 1.0:
		w.mode = "lit"
		w.bright = 0.0
		_put(RUSHES.size() + i, w.at, 0.0, 0.3, -1.0)
		var won: Array = state().get("wisps", [0, 0, 0, 0, 0])
		won[i] = 1
		state()["wisps"] = won
		sound("lantern_ignite", w.at, 0.8, 0.8)
		var fx = G.sys("fx")
		if fx:
			fx.ring(w.at, {"radius": 5.0, "color": Color(0.5, 0.9, 1.0), "dur": 1.4, "intensity": 1.0})
		var n := _count()
		if n < WICKS.size():
			say("lit", {"n": n, "all": WICKS.size()})
		else:
			_sing(true)
			done()
			say("done", {}, 7.0)


# ---- her spells ------------------------------------------------------------------------------------------------------
func _cast(e) -> void:
	var gust := Shore.cast_of(e, "wind")
	if not gust.is_empty() and wisps[CAUGHT].mode == "home":
		var w: Dictionary = wisps[CAUGHT]
		var to := Vector2(w.at.x - gust.from.x, w.at.z - gust.from.z)
		if to.length() < THROW and to.normalized().dot(gust.to) > 0.86:
			var push: Vector2 = gust.to * (12.0 if gust.big else 7.4)
			w.vel = (w.vel as Vector3) + Vector3(push.x, 0, push.y)
			sound("crystal_chime", w.at, 0.3, 1.3)
	if not Shore.cast_of(e, "fire").is_empty():
		var from: Vector3 = e.pos
		var dir: Vector3 = (e.dir as Vector3).normalized()
		for i in range(1, LAMPS.size()):
			var to := _lamp_at[i] - from
			var along := to.dot(dir)
			if along > 0.0 and along < THROW and (to - dir * along).length() < 0.9 + along * 0.05:
				_light(i, along / 24.0)
				break


## A lantern she may still light.
func _dark(i: int) -> bool:
	return _is_night() and _burn[i] <= 0.0 and wisps[AFRAID].mode in ["home"] and int(wisps[AFRAID].get("on", 0)) < i


func _light(i: int, late := 0.0) -> void:
	if not _dark(i):
		return
	_burn[i] = BURNS + late
	sound("ignite", _lamp_at[i], 0.45, 1.2, late)
	if late == 0.0:
		var P = G.sys("player")
		if P and P.has_method("act"):
			P.act("interact")


func _lanterns(dt: float) -> void:
	var w: Dictionary = wisps[AFRAID]
	for i in LAMPS.size():
		if _burn[i] <= 0.0 and i > 0:
			continue
		_burn[i] = maxf(0.0, _burn[i] - dt)
		var k := clampf(_burn[i] * 0.4, 0.0, 1.0) * (0.86 + 0.14 * sin(w.t * 11.0 + i))
		if w.mode == "home" and not w.has("hop") and int(w.get("on", 0)) == i:
			k = 0.0                                          # its own light is there
		_put(RUSHES.size() + WICKS.size() + i, _lamp_at[i], k, 0.17, -2.0)


# ---- the frogs -------------------------------------------------------------------------------------------------------
func _score() -> void:
	sound("paper", _raft_basis().origin + U_, 0.5)
	say("notes", {}, 6.0)


## A knock on a house: its lodgers sing for a while. All three at once, and the choir falls in.
func _pat(q: int) -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("interact")
	var at: Vector3 = _raft_basis() * [Vector3(-2.55, 0.4, -0.9), Vector3(-0.35, 0.4, -1.5), Vector3(3.0, 0.6, 1.05)][q]
	sound("hit_wood", at, 0.20, [0.6, 1.0, 1.6][q])
	if not _is_night():
		sound("frog_burp", at, 0.5, [0.8, 1.1, 1.6][q], 0.25)
		if _told % 3 == 0:
			say("by_day")
		_told += 1
		return
	singing[q] = 9.0
	if minf(singing[0], minf(singing[1], singing[2])) > 0.0:
		_sing(false)


func _sing(everywhere: bool) -> void:
	_choir = 0.0
	singing = [0.0, 0.0, 0.0]
	var at := _raft_basis().origin
	if everywhere:                                           # from all the pools
		at = Vector3(C.x + 12.0, level + 0.5, C.y + 14.0)
	sound("frog_choir", at, 0.9)


func _choir_tick(dt: float, her: Vector3) -> void:
	var raft := _raft_basis().origin
	var here := her.distance_to(raft) < 90.0
	for q in 3:
		if singing[q] > 0.0:
			var was: float = singing[q]
			singing[q] = maxf(0.0, was - dt)
			var gap: float = [0.86, 0.66, 0.44][q]
			if int(was / gap) != int(singing[q] / gap):
				sound(["frog_low", "frog_mid", "frog_high"][q], raft, 0.5)
	if _choir >= 0.0:
		_choir += dt
		if _choir > Choir.seconds():
			_choir = -1.0
		elif _choir > 3.0 and _open <= 0.0 and wisps[SLEEPY].mode == "home":
			_open = 0.01
	elif bool(state().get("done", false)) and _is_night() and here and singing.max() <= 0.0:
		_slow_song -= dt                                     # once they know it they sing it again, now and then
		if _slow_song <= 0.0:
			_slow_song = 95.0
			_sing(false)
	if _sacs == null or not here:
		return
	for i in _frogs.size():
		var f: Array = _frogs[i]
		var loud := 0.0
		if _choir >= 0.0:
			loud = _voice(int(f[0]), _choir)
		elif singing[int(f[0])] > 0.0:
			var gap: float = [0.86, 0.66, 0.44][int(f[0])]
			loud = sin(PI * clampf(fposmod(-float(singing[int(f[0])]), gap) / gap * 1.35, 0.0, 1.0))
		var s := float(f[2]) * lerpf(0.045, 0.135, loud)
		_sacs.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), f[1]))


var _slow_song := 40.0


## How full a voice's sacs stand at a moment of the tune.
func _voice(who: int, t: float) -> float:
	var beat := t / Choir.BEAT
	for q: Array in Choir.TUNE:
		if int(q[0]) == who and beat >= float(q[2]) and beat < float(q[2]) + float(q[3]):
			return sin(PI * clampf((beat - float(q[2])) / float(q[3]) * 1.1, 0.0, 1.0))
	return 0.0


## Round pale throats, scaled one by one.
func _many(part_name: String, count: int, col: Color) -> MultiMeshInstance3D:
	var k = Kit.new()
	k.lathe(Vector3(0, -1, 0), PackedVector2Array([Vector2(0.02, 0.0), Vector2(0.60, 0.20), Vector2(0.95, 0.70), Vector2(1.0, 1.0), Vector2(0.95, 1.30), Vector2(0.60, 1.80), Vector2(0.02, 2.0)]), col, 12)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = k.build()
	mm.instance_count = count
	for i in count:
		var s: float = float(_frogs[i][2]) * 0.045
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), _frogs[i][1]))
	var mi := MultiMeshInstance3D.new()
	mi.name = part_name
	mi.multimesh = mm
	mi.material_override = _finish("paint")
	mi.visibility_range_end = 90.0
	near_root.add_child(mi)
	return mi


## The lily the sleeper lies in: two rings of petals, shut round it.
func _petals() -> void:
	var k = Kit.new()
	var n := 5
	for i in n:                                              # one petal along +y, hollow towards -z
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var w0 := 0.17 * sin(PI * clampf(u0 * 0.86 + 0.12, 0.0, 1.0))
		var w1 := 0.17 * sin(PI * clampf(u1 * 0.86 + 0.12, 0.0, 1.0))
		var z0 := 0.12 * sin(PI * u0 * 0.9)
		var z1 := 0.12 * sin(PI * u1 * 0.9)
		var c0 := Color("f7d7e0").lerp(Color("fffaf2"), u0)
		for s in [-1.0, 1.0]:
			var a := Vector3(0, u0 * 0.62, z0)
			var b := Vector3(0, u1 * 0.62, z1)
			var a2 := Vector3(s * w0, u0 * 0.62, z0 - w0 * 0.55)
			var b2 := Vector3(s * w1, u1 * 0.62, z1 - w1 * 0.55)
			if s > 0.0:
				k.face(a, a2, b2, b, c0, 19)
				k.face(b, b2, a2, a, c0.darkened(0.06), 19)
			else:
				k.face(a2, a, b, b2, c0, 19)
				k.face(b2, b, a, a2, c0.darkened(0.06), 19)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = k.build()
	mm.instance_count = 17
	_lily = MultiMeshInstance3D.new()
	_lily.name = "lily"
	_lily.multimesh = mm
	_lily.material_override = _finish("paint")
	_lily.visibility_range_end = 120.0
	near_root.add_child(_lily)
	_bloom()


func _bloom() -> void:
	if _lily == null:
		return
	var at := Vector3(LILY.x, level + 0.03, LILY.y)
	for i in 17:
		var ring := 0 if i < 9 else 1
		var a := TAU * i / 9.0 if ring == 0 else TAU * (i - 9 + 0.5) / 8.0
		var lean := lerpf(0.10 + 0.05 * ring, [1.22, 0.72][ring], smoothstep(0.0, 1.0, _open))
		var s: float = [1.25, 1.02][ring]
		var b := Basis(U_, a) * Basis(Vector3.RIGHT, lean)
		_lily.multimesh.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(s, s, s)), at + Basis(U_, a) * Vector3(0, 0, 0.09)))


# ---- the gate --------------------------------------------------------------------------------------------------------
func _label(g: Array) -> void:
	var b: Basis = F.basis(g[6]) * Basis(Vector3.BACK, -0.06)
	var rows: PackedStringArray = G.t("regions.lampwick_fen.toll").split("\n")
	for i in rows.size():
		var n := Label3D.new()
		var size := 74 if i == 0 else 56
		n.font = preload("res://ui/theme/mv_fonts.gd").display(600, 0.05, size)
		n.font_size = size
		n.pixel_size = 0.00215
		n.text = rows[i]
		n.modulate = Color("3a2422")
		n.outline_size = 0
		n.double_sided = false
		n.visibility_range_end = 26.0
		n.position = (g[5] as Vector3) + b * Vector3(0, 2.105 - 0.245 * i, 0.082)
		n.basis = b
		near_root.add_child(n)


func _read() -> void:
	say("read", {}, 6.0)


## Witches pay with a story: of the last place she has found.
func _tell() -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("talk")
	var what := ""
	var wilds = G.sys("wilds")
	if wilds and "lms" in wilds:
		var known := []
		for l: Dictionary in wilds.lms:
			if wilds.is_found(str(l.l.id)):
				known.append(str(l.l.id))
		if not known.is_empty():
			what = str(wilds.lm_name(known[int(state().get("told", 0)) * 7 % known.size()]))
	state()["told"] = int(state().get("told", 0)) + 1
	_bar_up = 0.06
	sound("bell_small", (_gate_at()[3] as Vector3) + U_ * 1.2, 0.5)
	if what == "":
		say("told_road")
	else:
		say("told", {"what": what})


func _bar_tick(dt: float) -> void:
	var g := _gate_at()
	if _bar_up >= 0.05:                                      # up, and down again when she has gone on
		var gone := Vector2(_last.x - g[0].x, _last.z - g[0].z).length() > 24.0
		_bar_up = clampf(_bar_up + (-dt * 0.4 if gone else dt * 0.55), 0.0, 1.0)
	var n: Vector3 = g[2]
	var from: Vector3 = (g[0] as Vector3) - n * 1.65 + U_ * 1.18
	var a := smoothstep(0.0, 1.0, _bar_up) * 1.30
	var x := (n * cos(a) + U_ * sin(a)).normalized()
	var z := x.cross(U_ if a < 1.0 else -n).normalized()
	_bar.transform = Transform3D(Basis(x, z.cross(x), z), from)
