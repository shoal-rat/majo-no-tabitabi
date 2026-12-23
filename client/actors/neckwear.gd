@tool
extends RefCounted
## What the cast wears round the neck. The household women have a wrapped shawl: one strip of soft wool that starts under the right
## breast, goes round the right shoulder, the back and the left shoulder, crosses the chest over its own beginning and is tucked in
## under the right arm. It is laid out on the standing figure (arms down) and taken back to the bind pose with the weights it will hang from. Under it lies
## the blouse's gathered yoke; both stand where the model has a row of beads and two flat collar flaps. The examiner has a jabot in
## two tiers, the men an open shirt collar with two points in place of the model's loose crescents.
const Grid := preload("res://actors/cloth_grid.gd")
const Islands := preload("res://actors/cloth_islands.gd")
## where the strip goes: at each step the neck edge, two lines over the shoulder, the hem
const STRIP := [
	[Vector3(0.035, 1.185, 0.118), Vector3(0.040, 1.150, 0.126), Vector3(0.045, 1.115, 0.126), Vector3(0.050, 1.080, 0.120)],
	[Vector3(-0.030, 1.240, 0.098), Vector3(-0.055, 1.190, 0.119), Vector3(-0.070, 1.145, 0.127), Vector3(-0.080, 1.095, 0.124)],
	[Vector3(-0.067, 1.302, 0.049), Vector3(-0.115, 1.262, 0.090), Vector3(-0.155, 1.185, 0.100), Vector3(-0.170, 1.090, 0.104)],
	[Vector3(-0.076, 1.328, 0.000), Vector3(-0.140, 1.312, 0.012), Vector3(-0.200, 1.215, 0.030), Vector3(-0.228, 1.080, 0.036)],
	[Vector3(-0.056, 1.320, -0.050), Vector3(-0.128, 1.292, -0.052), Vector3(-0.186, 1.190, -0.066), Vector3(-0.205, 1.030, -0.078)],
	[Vector3(0.000, 1.316, -0.080), Vector3(0.000, 1.262, -0.098), Vector3(0.000, 1.130, -0.112), Vector3(0.000, 0.975, -0.126)],
	[Vector3(0.056, 1.320, -0.050), Vector3(0.128, 1.292, -0.052), Vector3(0.186, 1.190, -0.066), Vector3(0.205, 1.030, -0.078)],
	[Vector3(0.076, 1.328, 0.002), Vector3(0.140, 1.312, 0.014), Vector3(0.200, 1.215, 0.034), Vector3(0.226, 1.075, 0.042)],
	[Vector3(0.067, 1.302, 0.053), Vector3(0.115, 1.262, 0.094), Vector3(0.156, 1.180, 0.108), Vector3(0.170, 1.075, 0.114)],
	[Vector3(0.030, 1.238, 0.108), Vector3(0.062, 1.186, 0.129), Vector3(0.084, 1.130, 0.138), Vector3(0.098, 1.052, 0.138)],
	[Vector3(-0.020, 1.196, 0.136), Vector3(-0.002, 1.148, 0.147), Vector3(0.006, 1.098, 0.149), Vector3(0.006, 1.032, 0.148)],
	[Vector3(-0.072, 1.170, 0.134), Vector3(-0.076, 1.124, 0.146), Vector3(-0.080, 1.076, 0.146), Vector3(-0.086, 1.010, 0.146)],
	[Vector3(-0.112, 1.158, 0.121), Vector3(-0.128, 1.112, 0.133), Vector3(-0.140, 1.060, 0.134), Vector3(-0.150, 0.992, 0.134)],
	[Vector3(-0.140, 1.150, 0.078), Vector3(-0.155, 1.104, 0.088), Vector3(-0.164, 1.052, 0.094), Vector3(-0.172, 0.984, 0.096)],
	[Vector3(-0.146, 1.146, 0.030), Vector3(-0.160, 1.100, 0.034), Vector3(-0.168, 1.048, 0.038), Vector3(-0.176, 0.980, 0.040)]]
const TUCKED := Vector2(0.74, 0.82)        # from here on the end is tucked in between arm and side, and hangs on the trunk alone
const FOLD := 0.0105                       # m
## a tier of the jabot from its gathers down to its hem: height, half width, how far forward; the lower tier first
const TIERS := [[[1.190, 0.030, 0.120], [1.172, 0.050, 0.126], [1.150, 0.066, 0.129], [1.130, 0.075, 0.130], [1.116, 0.078, 0.129]],
	[[1.252, 0.020, 0.096], [1.232, 0.038, 0.113], [1.208, 0.055, 0.127], [1.186, 0.068, 0.135], [1.170, 0.073, 0.137]]]
## the yoke from its little frill down over the chest: height, half width, how far it reaches forward and back
const YOKE := [[1.3215, 0.0520, 0.0420, 0.0620], [1.3125, 0.0465, 0.0370, 0.0570], [1.2990, 0.0600, 0.0500, 0.0680], [1.2790, 0.0890, 0.0690, 0.0840],
	[1.2480, 0.1300, 0.0800, 0.0850], [1.2050, 0.1480, 0.1010, 0.0900]]
## half a man's collar from its front edge round to the nape: degrees at the neck, then degrees, height and reach of the lower edge
const LEAF := [[8.0, 24.0, 1.2240, 0.0900], [13.0, 31.0, 1.2310, 0.0930], [20.0, 41.0, 1.2400, 0.0955], [31.0, 53.0, 1.2480, 0.0970],
	[45.0, 66.0, 1.2570, 0.0985], [62.0, 79.0, 1.2670, 0.0960], [80.0, 93.0, 1.2700, 0.0930], [99.0, 109.0, 1.2690, 0.0935],
	[119.0, 126.0, 1.2660, 0.0970], [139.0, 144.0, 1.2640, 0.1000], [160.0, 162.0, 1.2625, 0.0965], [180.0, 180.0, 1.2620, 0.0955]]
## its fall from the crease to the edge, with a line of stitching before it: share of the way, depth of the colour
const FALL := [[0.08, 0.0], [0.26, 0.0], [0.48, 0.0], [0.70, 0.0], [0.86, 0.0], [0.90, 0.6], [0.94, 0.0], [1.0, 0.1], [1.0, 0.7]]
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
			_trunk(s, i, y, binds, 1.0)
			tone.append(Color.WHITE.lerp(VALLEY.srgb_to_linear(), open * maxf(-pleat, 0.0) * 0.8))
	s.dress()
	if s.n[s.cols * 3 + s.cols / 2].z < 0.0:
		s.turn = true
		s.dress()
	var whole := Grid.surface([s], a, cuffs)
	whole[Mesh.ARRAY_COLOR] = tone
	return whole


## The examiner's blouse with two tiers of pleated linen down the front.
static func jabot(a: Array, skin: Skin, fine: bool) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var count: int = a[Mesh.ARRAY_VERTEX].size()
	var tone := PackedColorArray()
	tone.resize(count)
	tone.fill(Color.WHITE)
	var sheets := []
	for tier: Array in TIERS:
		var s := Grid.Sheet.plain(tier.size(), 33 if fine else 13, binds[0])
		for r in s.rows:
			var cut: Array = tier[r]
			var open := float(r) / (s.rows - 1)
			for j in s.cols:
				var u := 2.0 * j / (s.cols - 1) - 1.0
				var pleat := cos(PI * 6.0 * (u + 0.05 * sin(5.0 * u)))
				var i := r * s.cols + j
				s.p[i] = Vector3(cut[1] * u, cut[0] + 0.015 * open * u * u - 0.004 * open * pleat, cut[2] - 0.22 * cut[1] * u * u + 0.0075 * open * pleat)
				s.uv[i] = Vector2(4.0 * j / (s.cols - 1), 1.0 - open)
				_trunk(s, i, s.p[i].y, binds, 1.0)
				tone.append(Color.WHITE.lerp(VALLEY.srgb_to_linear(), clampf(0.25 - 0.75 * pleat, 0.0, 1.0) * (0.35 + 0.5 * open)))
		s.dress()
		if s.n[s.cols + s.cols / 2].z < 0.0:
			s.turn = true
			s.dress()
		sheets.append(s)
	var whole := Grid.surface(sheets, a, PackedInt32Array(range(count)))
	whole[Mesh.ARRAY_COLOR] = tone
	return whole


## The men's collar: a low stand that leaves the neck free, folded over, lying on the shirt inside the waistcoat's opening.
static func points(a: Array, skin: Skin) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var sheets := []
	var tone := PackedColorArray()
	for side: float in [1.0, -1.0]:
		var s := Grid.Sheet.plain(3 + FALL.size(), LEAF.size(), binds[0], side < 0.0)
		for r in s.rows:
			for j in s.cols:
				var top := deg_to_rad(LEAF[j][0])
				var end := deg_to_rad(LEAF[j][1])
				var z := cos(top)
				var crease := 1.284 + 0.007 * (1.0 - z)
				var ring := Vector3(sin(top) * 0.058 * side, 0.0, z * (0.060 if z > 0.0 else 0.066) - 0.008)
				var i := r * s.cols + j
				var deep := 0.8 - 0.35 * r
				if r < 3:
					s.p[i] = ring * float([1.06, 0.955, 0.985][r]) + Vector3.UP * float([1.255, crease - 0.005, crease][r])
				else:
					var t: float = FALL[r - 3][0]
					var reach: float = LEAF[j][3]
					var out := Vector3(sin(0.5 * (top + end)) * side, 0.55, cos(0.5 * (top + end))) / 1.14
					var edge := Vector3(sin(end) * reach * side, LEAF[j][2], cos(end) * reach)
					s.p[i] = (ring * 1.02 + Vector3.UP * crease).lerp(edge, t) + out * (0.0075 * sin(PI * pow(t, 0.75)) - (0.0026 if r == s.rows - 1 else 0.0))
					deep = FALL[r - 3][1]
				s.uv[i] = Vector2(float(j) / (s.cols - 1), float(r) / (s.rows - 1))
				tone.append(Color.WHITE.lerp(VALLEY.srgb_to_linear(), maxf(deep, 0.0)))
		s.dress()
		sheets.append(s)
	var whole := Grid.surface(sheets, a)
	whole[Mesh.ARRAY_COLOR] = tone
	return whole


## Hang a point on the trunk's three bones by its height, with the share `k` of its weight.
static func _trunk(s: Grid.Sheet, i: int, y: float, binds: PackedInt32Array, k: float) -> void:
	var row := 0
	while row < TRUNK.size() - 2 and y > TRUNK[row + 1][0]:
		row += 1
	var f := clampf(inverse_lerp(TRUNK[row][0], TRUNK[row + 1][0], y), 0.0, 1.0)
	for d in 3:
		s.b[4 * i + d] = binds[d]
		s.w[4 * i + d] = k * lerpf(TRUNK[row][d + 1], TRUNK[row + 1][d + 1], f)


## The shawl as one surface; `side` -1 wraps it the other way round.
static func arrays(skin: Skin, fine: bool, side: float) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return []
	var s := Grid.Sheet.plain(15 if fine else 8, 65 if fine else 29, binds[0])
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
			var k := full * (0.55 + 0.45 * pow(sin(3.0 * PI * along + 1.0), 2.0)) * (1.0 - 0.7 * smoothstep(0.92, 1.0, along))
			s.p[r * s.cols + j] += s.n[r * s.cols + j] * (FOLD * crest * k)
			deep[r * s.cols + j] = clampf(-crest * k, 0.0, 1.0)
	for i in s.p.size():
		_hang(s, i, binds, 1.0 - smoothstep(TUCKED.x, TUCKED.y, float(i % s.cols) / (s.cols - 1)))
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


## Weights like the blouse's under it (the arm's share grows over the shoulder, `free` of it), and the point where the arms are level.
static func _hang(s: Grid.Sheet, i: int, binds: PackedInt32Array, free: float) -> void:
	var p := s.p[i]
	var high := clampf((p.y - 1.15) / 0.14, 0.0, 1.0)
	var arm := free * smoothstep(0.115 - 0.055 * high, 0.195 + 0.055 * high, absf(p.x))
	_trunk(s, i, p.y, binds, 1.0 - arm)
	s.b[4 * i + 3] = binds[3] if p.x > 0.0 else binds[4]
	s.w[4 * i + 3] = arm
	var x := absf(p.x) - SHOULDER.x
	var y := p.y - SHOULDER.y
	var c := arm * cos(HANG) + 1.0 - arm
	var e := arm * sin(HANG)
	s.p[i] = Vector3(signf(p.x) * ((c * x - e * y) / (c * c + e * e) + SHOULDER.x), (e * x + c * y) / (c * c + e * e) + SHOULDER.y, p.z)
