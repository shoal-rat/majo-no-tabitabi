@tool
extends RefCounted
## The household women from the shoulders up. A wrapped shawl over the blouse: one strip of soft wool that starts under her right breast, goes round the
## right shoulder, the back and the left shoulder, crosses the chest and is thrown over its own beginning. It is laid out on the
## standing figure (arms down) and taken back to the bind pose with the weights it will hang from. Under it the blouse's gathered
## yoke. They stand where the model has a row of beads and two flat collar flaps.
const Grid := preload("res://actors/cloth_grid.gd")
const Islands := preload("res://actors/cloth_islands.gd")
## where the strip goes: at each step the neck edge, two lines over the shoulder, the hem
const STRIP := [
	[Vector3(0.035, 1.185, 0.118), Vector3(0.040, 1.150, 0.126), Vector3(0.045, 1.115, 0.126), Vector3(0.050, 1.080, 0.120)],
	[Vector3(-0.030, 1.240, 0.098), Vector3(-0.055, 1.190, 0.119), Vector3(-0.070, 1.145, 0.127), Vector3(-0.080, 1.095, 0.124)],
	[Vector3(-0.066, 1.296, 0.046), Vector3(-0.115, 1.255, 0.088), Vector3(-0.155, 1.185, 0.100), Vector3(-0.170, 1.090, 0.104)],
	[Vector3(-0.074, 1.318, 0.000), Vector3(-0.140, 1.303, 0.012), Vector3(-0.200, 1.215, 0.030), Vector3(-0.228, 1.080, 0.036)],
	[Vector3(-0.056, 1.320, -0.050), Vector3(-0.128, 1.292, -0.052), Vector3(-0.186, 1.190, -0.066), Vector3(-0.205, 1.030, -0.078)],
	[Vector3(0.000, 1.316, -0.080), Vector3(0.000, 1.262, -0.098), Vector3(0.000, 1.130, -0.112), Vector3(0.000, 0.975, -0.126)],
	[Vector3(0.056, 1.320, -0.050), Vector3(0.128, 1.292, -0.052), Vector3(0.186, 1.190, -0.066), Vector3(0.205, 1.030, -0.078)],
	[Vector3(0.074, 1.318, 0.002), Vector3(0.140, 1.303, 0.014), Vector3(0.200, 1.215, 0.034), Vector3(0.226, 1.075, 0.042)],
	[Vector3(0.064, 1.294, 0.050), Vector3(0.115, 1.255, 0.092), Vector3(0.156, 1.180, 0.108), Vector3(0.170, 1.075, 0.114)],
	[Vector3(0.030, 1.238, 0.102), Vector3(0.062, 1.186, 0.126), Vector3(0.084, 1.130, 0.138), Vector3(0.098, 1.052, 0.138)],
	[Vector3(-0.020, 1.196, 0.128), Vector3(-0.002, 1.148, 0.142), Vector3(0.006, 1.098, 0.149), Vector3(0.006, 1.032, 0.148)],
	[Vector3(-0.072, 1.170, 0.126), Vector3(-0.076, 1.124, 0.140), Vector3(-0.080, 1.076, 0.146), Vector3(-0.086, 1.010, 0.146)],
	[Vector3(-0.112, 1.158, 0.114), Vector3(-0.128, 1.112, 0.128), Vector3(-0.140, 1.060, 0.134), Vector3(-0.150, 0.992, 0.134)]]
const FOLD := 0.0105                       # m
## the yoke from its little frill down over the chest: height, half width, how far it reaches forward and back
const YOKE := [[1.3215, 0.0520, 0.0420, 0.0620], [1.3125, 0.0465, 0.0370, 0.0570], [1.2990, 0.0600, 0.0500, 0.0680], [1.2790, 0.0890, 0.0690, 0.0840],
	[1.2480, 0.1300, 0.0800, 0.0850], [1.2050, 0.1480, 0.1010, 0.0900]]
const VALLEY := Color("b39a94")
const SHOULDER := Vector2(0.102, 1.229)    # the upper arm's joint, on both sides
const HANG := deg_to_rad(68.0)             # how far the arms hang from the bind pose's level
## the trunk's bones by height: upper chest, spine, hips
const TRUNK := [[0.983, 0.0, 0.0, 1.0], [1.042, 0.0, 0.29, 0.71], [1.102, 0.0, 0.84, 0.16], [1.163, 0.39, 0.61, 0.0], [1.212, 0.84, 0.16, 0.0], [1.255, 1.0, 0.0, 0.0]]


static func _binds(skin: Skin) -> PackedInt32Array:
	var out := PackedInt32Array()
	for bone in ["J_Bip_C_UpperChest", "J_Bip_C_Spine", "J_Bip_C_Hips", "J_Bip_L_UpperArm", "J_Bip_R_UpperArm"]:
		for i in skin.get_bind_count() if skin else 0:
			if skin.get_bind_name(i) == bone:
				out.append(i)
				break
	return out


## The collar surface with the gathered yoke in place of its flaps; the cuffs stay.
static func yoke(a: Array, skin: Skin, fine: bool) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var cuffs := PackedInt32Array()
	for panel: Array in Islands.panels(a):
		if absf(p[panel[0]].x) > 0.3:
			cuffs.append_array(PackedInt32Array(panel))
	var s := Grid.Sheet.plain(YOKE.size(), 85 if fine else 21, binds[0])
	var tone := PackedColorArray()
	tone.resize(cuffs.size())
	tone.fill(Color.WHITE)
	for r in s.rows:
		var y: float = YOKE[r][0]
		var open := smoothstep(1.306, 1.262, y) + 0.5 * smoothstep(1.314, 1.3215, y)
		for j in s.cols:
			var turn := deg_to_rad(lerpf(-118.0, 118.0, float(j) / (s.cols - 1)))
			var pleat := cos(turn * 24.0 + 0.8 * sin(3.0 * turn)) if fine else 0.0
			var reach: float = YOKE[r][2] + 0.010 if cos(turn) > 0.0 else YOKE[r][3] - 0.010
			var out := Vector3(sin(turn), 0.0, cos(turn))
			var i := r * s.cols + j
			s.p[i] = Vector3(out.x * float(YOKE[r][1]), y, out.z * reach - 0.010) + out * (0.0032 + 0.0026 * open * pleat)
			s.uv[i] = Vector2(4.0 * j / (s.cols - 1), 1.0 - float(r) / (s.rows - 1))
			var low := smoothstep(1.235, 1.195, y)
			s.b[4 * i + 1] = binds[1]
			s.w[4 * i] = 1.0 - 0.18 * low
			s.w[4 * i + 1] = 0.18 * low
			tone.append(Color.WHITE.lerp(VALLEY.srgb_to_linear(), open * maxf(-pleat, 0.0) * 0.8))
	s.dress()
	if s.n[s.cols * 3 + s.cols / 2].z < 0.0:
		s.turn = true
		s.dress()
	var whole := Grid.surface([s], a, cuffs)
	whole[Mesh.ARRAY_COLOR] = tone
	return whole


## The shawl as one surface; `side` -1 wraps it the other way round.
static func arrays(skin: Skin, fine: bool, side: float) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return []
	var s := Grid.Sheet.plain(15 if fine else 8, 57 if fine else 25, binds[0])
	var last := STRIP.size() - 1
	var deep := PackedFloat32Array()
	deep.resize(s.rows * s.cols)
	for j in s.cols:
		var along := float(j) / (s.cols - 1)
		var lines: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
		for d in 4:
			lines[d] = _through(STRIP, d, along * last)
		for r in s.rows:
			s.p[r * s.cols + j] = _through([lines], -1, 3.0 * r / (s.rows - 1))
			s.uv[r * s.cols + j] = Vector2(4.0 * along, float(r) / (s.rows - 1))
	s.dress()
	if s.n[s.cols * (s.rows / 2) + s.cols / 2].z > 0.0:         # the back must look back
		s.turn = true
		s.dress()
	for r in s.rows:
		var t := float(r) / (s.rows - 1)
		var full := pow(sin(PI * (0.05 + 0.90 * t)), 0.4)
		for j in s.cols:
			var along := float(j) / (s.cols - 1)
			# the folds run round with the strip and close up towards the thrown end
			var wave := cos(TAU * (3.3 * pow(t, 0.9) + 0.55 * sin(2.2 * PI * along + 0.3) * t + 0.10 * sin(9.0 * along + 2.0) + 0.35 * along))
			var crest := signf(wave) * pow(absf(wave), 0.7 if wave > 0.0 else 1.4)
			var k := full * (0.55 + 0.45 * pow(sin(3.0 * PI * along + 1.0), 2.0))
			s.p[r * s.cols + j] += s.n[r * s.cols + j] * (FOLD * crest * k)
			deep[r * s.cols + j] = clampf(-crest * k, 0.0, 1.0)
	for i in s.p.size():
		_hang(s, i, binds)
		if side < 0.0:
			s.p[i].x = -s.p[i].x
			s.b[4 * i + 3] = binds[3] + binds[4] - s.b[4 * i + 3]
	s.turn = s.turn != (side < 0.0)
	s.dress()
	var a := Grid.surface([s])
	var tone := PackedColorArray()
	for d in deep:
		tone.append(Color.WHITE.lerp(VALLEY.srgb_to_linear(), d))
	a[Mesh.ARRAY_COLOR] = tone
	return a


## Catmull-Rom through the steps: line `d` of the strip, or (d < 0) across its four lines.
static func _through(table: Array, d: int, x: float) -> Vector3:
	var row: Array = table[0]
	var n := row.size() if d < 0 else table.size()
	var i := clampi(floori(x), 0, n - 2)
	var a: Vector3 = row[i] if d < 0 else table[i][d]
	var b: Vector3 = row[i + 1] if d < 0 else table[i + 1][d]
	var before: Vector3 = 2.0 * a - b if i == 0 else (row[i - 1] if d < 0 else table[i - 1][d])
	var after: Vector3 = 2.0 * b - a if i == n - 2 else (row[i + 2] if d < 0 else table[i + 2][d])
	return a.cubic_interpolate(b, before, after, x - i)


## Weights like the blouse's under it (the arm's share grows over the shoulder), and the point where the arms are level.
static func _hang(s: Grid.Sheet, i: int, binds: PackedInt32Array) -> void:
	var p := s.p[i]
	var high := clampf((p.y - 1.15) / 0.14, 0.0, 1.0)
	var arm := smoothstep(0.115 - 0.055 * high, 0.195 + 0.055 * high, absf(p.x))
	var k := 0
	while k < TRUNK.size() - 2 and p.y > TRUNK[k + 1][0]:
		k += 1
	var f := clampf(inverse_lerp(TRUNK[k][0], TRUNK[k + 1][0], p.y), 0.0, 1.0)
	for d in 3:
		s.b[4 * i + d] = binds[d]
		s.w[4 * i + d] = (1.0 - arm) * lerpf(TRUNK[k][d + 1], TRUNK[k + 1][d + 1], f)
	s.b[4 * i + 3] = binds[3] if p.x > 0.0 else binds[4]
	s.w[4 * i + 3] = arm
	var x := absf(p.x) - SHOULDER.x
	var y := p.y - SHOULDER.y
	var c := arm * cos(HANG) + 1.0 - arm
	var e := arm * sin(HANG)
	s.p[i] = Vector3(signf(p.x) * ((c * x - e * y) / (c * c + e * e) + SHOULDER.x), (e * x + c * y) / (c * c + e * e) + SHOULDER.y, p.z)
