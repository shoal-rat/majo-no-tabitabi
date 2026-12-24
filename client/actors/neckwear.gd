@tool
extends RefCounted
## What the cast wears round the neck. The household women have a wrapped shawl: one strip of soft wool that starts under the right
## breast, goes round the right shoulder, the back and the left shoulder, crosses the chest over its own beginning and is tucked in
## under the right arm. It is laid out on the standing figure (arms down) and taken back to the bind pose with the weights it will
## hang from. Under it lies the blouse's gathered yoke; both stand where the model has a row of beads and two flat collar flaps. The
## examiner has a jabot in two tiers, she and Fran a stand collar with a split and a pleated ribbon tie, Saya a shirt collar, a cravat
## and a waistcoat, the men an open shirt collar with two points in place of the model's loose crescents.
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
	[Vector3(-0.140, 1.150, 0.088), Vector3(-0.156, 1.104, 0.102), Vector3(-0.166, 1.052, 0.110), Vector3(-0.174, 0.984, 0.110)],
	[Vector3(-0.146, 1.146, 0.030), Vector3(-0.160, 1.100, 0.034), Vector3(-0.168, 1.048, 0.038), Vector3(-0.176, 0.980, 0.040)]]
const BACK := 5                            # the step in the middle of her back
const TUCKED := Vector2(0.74, 0.82)        # from here on the end is tucked in between arm and side, and hangs on the trunk alone
const FOLD := 0.0105                       # m
## a tier of the jabot from its gathers down to its hem: height, half width, how far forward; the lower tier first
const TIERS := [[[1.206, 0.030, 0.118], [1.182, 0.052, 0.128], [1.156, 0.068, 0.132], [1.134, 0.077, 0.133], [1.118, 0.080, 0.132]],
	[[1.274, 0.018, 0.078], [1.254, 0.036, 0.101], [1.230, 0.054, 0.121], [1.206, 0.068, 0.133], [1.188, 0.074, 0.137]]]
## the line a ribbon tie hangs along, from the top of its knot (height, how far forward): over Fran's blouse, over the examiner's jabot
const OVER_BLOUSE := [Vector2(1.286, 0.0660), Vector2(1.270, 0.0790), Vector2(1.255, 0.0885), Vector2(1.235, 0.0985), Vector2(1.210, 0.1075),
	Vector2(1.180, 0.1145), Vector2(1.145, 0.1195), Vector2(1.110, 0.1225), Vector2(1.078, 0.1220)]
const OVER_JABOT := [Vector2(1.286, 0.0710), Vector2(1.270, 0.0890), Vector2(1.255, 0.1085), Vector2(1.235, 0.1300), Vector2(1.210, 0.1440),
	Vector2(1.180, 0.1510), Vector2(1.145, 0.1500), Vector2(1.110, 0.1490), Vector2(1.078, 0.1470)]
## the ribbon from the split of the collar down to the knot (two rows), then the knot: height, half width, how far forward (the knot:
## before the line), depth of the colour
const KNOT := [[1.3105, 0.0090, 0.0350, 0.3], [1.2895, 0.0105, 0.0600, 0.8], [1.2900, 0.0145, 0.0030, 0.2], [1.2835, 0.0165, 0.0170, 0.0],
	[1.2755, 0.0164, 0.0135, 0.0], [1.2670, 0.0145, 0.0108, 0.1], [1.2600, 0.0112, 0.0045, 0.6]]
## the yoke from its little frill down over the chest: height, half width, how far it reaches forward and back, how much narrower it
## is over the shoulders (part), how far it fills out before them (the opening of the shawl shows nothing else)
const YOKE := [[1.3215, 0.0520, 0.0420, 0.0620, 0.0, 0.0], [1.3125, 0.0465, 0.0370, 0.0570, 0.0, 0.0], [1.2990, 0.0600, 0.0500, 0.0680, 0.0, 0.004],
	[1.2790, 0.0890, 0.0690, 0.0840, 0.0, 0.012], [1.2480, 0.1300, 0.0800, 0.0850, 0.10, 0.016], [1.2050, 0.1480, 0.1010, 0.0900, 0.16, 0.016]]
const BAND := [[1.3195, 0.0478, 0.0482, 0.0482], [1.3125, 0.0432, 0.0436, 0.0436], [1.2980, 0.0500, 0.0500, 0.0500]]      # its inside, the same way
const OVER_SHOULDER := [1.3235, 1.3160, 1.3150, 1.3080, 1.2860, 1.2620]     # its heights at the sides, where it goes over the shoulders
## half a man's collar from its front edge round to the nape: degrees at the neck, then degrees, height and reach of the lower edge
const LEAF := [[8.0, 24.0, 1.2240, 0.0900], [13.0, 31.0, 1.2310, 0.0930], [20.0, 41.0, 1.2400, 0.0955], [31.0, 53.0, 1.2480, 0.0970],
	[45.0, 66.0, 1.2570, 0.0985], [62.0, 79.0, 1.2670, 0.0960], [80.0, 93.0, 1.2700, 0.0930], [99.0, 109.0, 1.2690, 0.0935],
	[119.0, 126.0, 1.2660, 0.0970], [139.0, 144.0, 1.2640, 0.1000], [160.0, 162.0, 1.2625, 0.0965], [180.0, 180.0, 1.2620, 0.0955]]
## its fall from the crease to the edge, with a line of stitching before it: share of the way, depth of the colour
const FALL := [[0.08, 0.0], [0.26, 0.0], [0.48, 0.0], [0.70, 0.0], [0.86, 0.0], [0.90, 0.6], [0.94, 0.0], [1.0, 0.1], [1.0, 0.7]]
## Saya's, inside her jacket: the same, her cravat, one side laid over the other and tucked into the waistcoat (height, half width, how far forward), one front of her waistcoat
## (height, inner and outer edge, how far forward, how far its outer edge goes back under the lapel) and the way across it (share of the width, lift, depth of the colour)
const LEAF_SMALL := [[9.0, 31.0, 1.2440, 0.1060], [14.0, 38.0, 1.2530, 0.0985], [22.0, 46.0, 1.2650, 0.0890], [34.0, 56.0, 1.2760, 0.0800],
	[50.0, 69.0, 1.2850, 0.0730], [70.0, 86.0, 1.2900, 0.0690], [95.0, 104.0, 1.2930, 0.0680]]
const CRAVAT := [Vector3(1.2900, 0.0180, 0.0520), Vector3(1.2800, 0.0265, 0.0720), Vector3(1.2640, 0.0320, 0.0925), Vector3(1.2520, 0.0335, 0.1010),
	Vector3(1.2340, 0.0315, 0.1100), Vector3(1.2080, 0.0255, 0.1145), Vector3(1.1840, 0.0185, 0.1135), Vector3(1.1640, 0.0110, 0.1080), Vector3(1.1500, 0.0050, 0.1040)]
const FRONT := [[1.2620, 0.0470, 0.0585, 0.0855, 0.0086], [1.2380, 0.0360, 0.0600, 0.0985, 0.0040], [1.2120, 0.0230, 0.0570, 0.1075, 0.0],
	[1.1860, 0.0090, 0.0500, 0.1130, 0.0010], [1.1640, -0.0030, 0.0420, 0.1155, 0.0058], [1.1320, -0.0040, 0.0400, 0.1020, 0.0],
	[1.0900, -0.0040, 0.0320, 0.0860, 0.0], [1.0430, -0.0040, 0.0300, 0.0765, 0.0]]
const LAP := [[0.0, -0.0060, 0.9], [0.0, -0.0008, 0.35], [0.03, 0.0012, 0.0], [0.08, 0.0002, 0.3], [0.14, 0.0, 0.0], [0.4, 0.0, 0.0], [0.7, 0.0, 0.0], [1.0, -0.002, 0.4]]
const WAISTCOAT := Color("e1cbbc")
const FLAPS := Vector2i(343, 613)        # the model's own flat collar, by vertex: the folded one replaces it
## half of a stand collar from the split round to the nape: degrees below and above, how little it curls out there; its rows:
## share of the height, depth of the colour (the last three go down inside, to the neck)
const SPLIT := [[7.0, 5.0, 0.0], [10.0, 8.0, 0.4], [16.0, 14.0, 0.8], [28.0, 27.0, 1.0], [45.0, 45.0, 1.0], [65.0, 65.0, 1.0], [90.0, 90.0, 1.0],
	[115.0, 115.0, 1.0], [145.0, 145.0, 1.0], [180.0, 180.0, 1.0]]
const RISE := [[0.0, 0.75], [0.35, 0.2], [0.7, 0.0], [0.93, 0.0], [1.0, 0.0], [0.93, 0.4], [0.6, 0.9], [0.18, 1.0]]
const NECK := Vector2(0.0325, 0.0435)      # m, the neck at a man's collar, at the throat and at the nape …
const THROAT := Vector2(0.0270, 0.0455)    # … and inside a stand collar, which ends in the skin
const VALLEY := Color("b39a94")
const CREASE := Color(0.60, 0.50, 0.56)    # of a coloured ribbon (linear)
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


## The collar surface with the gathered yoke in place of its flaps, all round the neck and plain behind; the cuffs stay.
static func yoke(a: Array, skin: Skin, fine: bool) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var cuffs := PackedInt32Array()
	for panel: Array in Islands.panels(a):
		if absf(p[panel[0]].x) > 0.3:
			_look_out(a, panel)
			cuffs.append_array(PackedInt32Array(panel))
	var s := Grid.Sheet.plain(YOKE.size(), 101 if fine else 25, binds[0])
	var tone := PackedColorArray()
	tone.resize(cuffs.size())
	tone.fill(Color.WHITE)
	for r in s.rows:
		var open := smoothstep(1.306, 1.262, float(YOKE[r][0])) + 0.5 * smoothstep(1.314, 1.3215, float(YOKE[r][0]))
		for j in s.cols:
			var u := 2.0 * j / (s.cols - 1) - 1.0
			var deg := remap(absf(u), 0.0, 0.84, 0.0, 118.0) if absf(u) < 0.84 else remap(absf(u), 0.84, 1.0, 118.0, 180.0)
			var turn := deg_to_rad(deg * signf(u))
			var pleat := cos(turn * 24.0 + 0.8 * sin(3.0 * turn)) * smoothstep(150.0, 118.0, deg) if fine else 0.0
			var side := absf(sin(turn))
			var y := lerpf(YOKE[r][0], OVER_SHOULDER[r], smoothstep(0.55, 0.95, side))
			var wide: float = YOKE[r][1] * (1.0 - YOKE[r][4] * smoothstep(0.70, 0.97, side))
			var reach: float = YOKE[r][2] + 0.010 + YOKE[r][5] * pow(sin(2.0 * turn), 2.0) if cos(turn) > 0.0 else YOKE[r][3] - 0.010
			var out := Vector3(sin(turn), 0.0, cos(turn))
			var i := r * s.cols + j
			s.p[i] = Vector3(out.x * wide, y, out.z * reach - 0.010) + out * (0.0032 + 0.0026 * open * pleat)
			s.uv[i] = Vector2(4.0 * j / (s.cols - 1), 1.0 - float(r) / (s.rows - 1))
			_trunk(s, i, y, binds, 1.0)
			tone.append(_inked(Color.WHITE.lerp(VALLEY.srgb_to_linear(), open * maxf(-pleat, 0.0) * 0.8), 0.0 if r < 3 else 1.0))
	s.dress()
	if s.n[s.cols * 3 + s.cols / 2].z < 0.0:
		s.turn = true
		s.dress()
	# a plain band inside the frill: past the chin one looks at the back of its pleats
	var band := Grid.Sheet.plain(BAND.size(), 25, binds[0], not s.turn)
	for r in band.rows:
		for j in band.cols:
			var turn := TAU * (float(j) / (band.cols - 1) - 0.5)
			var i := r * band.cols + j
			band.p[i] = Vector3(sin(turn) * float(BAND[r][1]), BAND[r][0], cos(turn) * float(BAND[r][2] if cos(turn) > 0.0 else BAND[r][3]) - 0.010)
			band.uv[i] = Vector2(4.0 * j / (band.cols - 1), 0.5)
			_trunk(band, i, band.p[i].y, binds, 1.0)
			tone.append(_inked(Color.WHITE.lerp(VALLEY.srgb_to_linear(), 0.5), 0.0))
	band.dress()
	var whole := Grid.surface([s, band], a, cuffs)
	whole[Mesh.ARRAY_COLOR] = tone
	return whole


## The model's cuffs look into the sleeve: turn a panel round an arm so that it looks out.
static func _look_out(a: Array, panel: Array) -> void:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var mid := Vector3.ZERO
	for i: int in panel:
		mid += p[i] / panel.size()
	var out := 0.0
	var own := {}
	for i: int in panel:
		var d := p[i] - mid
		out += n[i].y * d.y + n[i].z * d.z
		own[i] = true
	if out >= 0.0:
		return
	for i: int in panel:
		n[i] = -n[i]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for j in range(0, index.size(), 3):
		if own.has(index[j]):
			var k := index[j + 1]
			index[j + 1] = index[j + 2]
			index[j + 2] = k
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = index


## The examiner's blouse with two tiers of pleated linen down the front.
static func jabot(a: Array, skin: Skin, fine: bool) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var tone := _white(a)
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
				tone.append(Color.WHITE.lerp(VALLEY.srgb_to_linear(), clampf(0.25 - 0.75 * pleat, 0.0, 1.0) * (0.35 + 0.5 * open)))
		s.dress()
		if s.n[s.cols + s.cols / 2].z < 0.0:
			s.turn = true
			s.dress()
		sheets.append(s)
	return _added(a, sheets, tone, binds)


## The men's collar: a low stand that leaves the neck free, folded over, lying on the shirt inside the waistcoat's opening.
static func points(a: Array, skin: Skin) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var tone := PackedColorArray()
	var whole := Grid.surface(_leaves(binds, LEAF, Vector3(0.058, 0.060, 0.066), Vector3(1.255, 1.284, 0.007), tone, NECK), a)
	whole[Mesh.ARRAY_COLOR] = tone
	return whole


## Both halves of a folded collar: `ring` how far the neck reaches aside, forward and back, `rise` its foot, its crease in front and
## how much higher that lies at the side. With `close` its inside goes over to the neck instead of down to the foot, and the leaves
## stand off the shirt's front a little.
static func _leaves(binds: PackedInt32Array, leaf: Array, ring: Vector3, rise: Vector3, tone: PackedColorArray, close := Vector2.ZERO) -> Array:
	var sheets := []
	for side: float in [1.0, -1.0]:
		var s := Grid.Sheet.plain(3 + FALL.size(), leaf.size(), binds[0], side < 0.0)
		for r in s.rows:
			for j in s.cols:
				var top := deg_to_rad(leaf[j][0])
				var end := deg_to_rad(leaf[j][1])
				var z := cos(top)
				var crease := rise.y + rise.z * (1.0 - z)
				var neck := Vector3(sin(top) * ring.x * side, 0.0, z * (ring.y if z > 0.0 else ring.z) - 0.008)
				var i := r * s.cols + j
				var deep := 0.8 - 0.35 * r
				if r == 0 and close:
					s.p[i] = _at_neck(top, side, crease - 0.004, close)
				elif r < 3:
					s.p[i] = neck * float([1.06, 0.955, 0.985][r]) + Vector3.UP * float([rise.x, crease - 0.005, crease][r])
				else:
					var t: float = FALL[r - 3][0]
					var reach: float = leaf[j][3]
					var out := Vector3(sin(0.5 * (top + end)) * side, 0.55, cos(0.5 * (top + end))) / 1.14
					var edge := Vector3(sin(end) * reach * side, leaf[j][2], cos(end) * reach)
					var full := lerpf(0.0125, 0.0075, smoothstep(0.6, 1.05, top)) if close else 0.0075
					s.p[i] = (neck * 1.02 + Vector3.UP * crease).lerp(edge, t) + out * (full * sin(PI * pow(t, 0.75)) - (0.0026 if r == s.rows - 1 else 0.0))
					deep = FALL[r - 3][1]
				s.uv[i] = Vector2(float(j) / (s.cols - 1), float(r) / (s.rows - 1))
				tone.append(Color.WHITE.lerp(VALLEY.srgb_to_linear(), maxf(deep, 0.0)))
		s.dress()
		sheets.append(s)
	return sheets


## Where a collar's inside meets the skin: the neck is slimmer at the throat than at the nape.
static func _at_neck(turn: float, side: float, y: float, reach: Vector2) -> Vector3:
	var r := lerpf(reach.x, reach.y, smoothstep(0.4, 1.95, turn))
	return Vector3(sin(turn) * r * side, y, cos(turn) * r - 0.008)


## Saya's blouse with the shirt's collar turned over, a soft cravat, and the two fronts of a waistcoat that close below it.
static func shirt(a: Array, skin: Skin) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var shade := VALLEY.srgb_to_linear()
	var tone := _white(a)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in p.size():                                                  # the shirt lies in the shade of what is over it, and flat below it
		if p[i].z > 0.0:
			var x := absf(p[i].x)
			tone[i] = Color.WHITE.lerp(shade, 0.45 * smoothstep(1.18, 1.23, p[i].y) * smoothstep(0.10, 0.05, x))
			p[i].z -= 0.005 * smoothstep(0.016, 0.030, x) * smoothstep(1.225, 1.200, p[i].y) * smoothstep(1.09, 1.13, p[i].y)
	a[Mesh.ARRAY_VERTEX] = p
	var index := PackedInt32Array()
	for i: int in a[Mesh.ARRAY_INDEX]:
		if i < FLAPS.x or i >= FLAPS.y:
			index.append(i)
	a[Mesh.ARRAY_INDEX] = index
	var sheets := _leaves(binds, LEAF_SMALL, Vector3(0.0485, 0.047, 0.055), Vector3(1.290, 1.3125, 0.009), tone)
	var silk := Grid.Sheet.plain(17, 17, binds[0])
	for r in silk.rows:
		var v := float(r) / (silk.rows - 1)
		var cut := _through([CRAVAT], -1, v * (CRAVAT.size() - 1))
		var loose := 0.35 + 0.65 * smoothstep(0.0, 0.45, v)
		for j in silk.cols:
			var u := 2.0 * j / (silk.cols - 1) - 1.0
			var fold := cos(PI * 2.2 * (u + 0.85 * v))                  # aslant, the way the upper side was laid
			silk.p[r * silk.cols + j] = Vector3(cut.y * u, cut.x - 0.004 * u * u * (1.0 if v < 0.35 else -1.0), cut.z - 0.35 * cut.y * u * u + 0.0026 * fold * loose)
			silk.uv[r * silk.cols + j] = Vector2(0.45 + 0.1 * u, 1.0 - v)
			tone.append(Color.WHITE.lerp(shade, clampf(maxf(-fold, 0.0) * 0.75 * loose + 0.25 * smoothstep(0.8, 1.0, absf(u)) + 0.55 * exp(-pow((u - 0.95 + 1.9 * v) / 0.09, 2.0)), 0.0, 1.0)))
	silk.dress()
	sheets.append(silk)
	var wool := WAISTCOAT.srgb_to_linear()
	for side: float in [1.0, -1.0]:
		var s := Grid.Sheet.plain(15, LAP.size(), binds[0], side < 0.0)
		for r in s.rows:
			var at := float(r) / (s.rows - 1) * (FRONT.size() - 1)
			var k := mini(int(at), FRONT.size() - 2)
			var row := []
			for d in 5:
				row.append(cubic_interpolate(FRONT[k][d], FRONT[k + 1][d], FRONT[maxi(k - 1, 0)][d], FRONT[mini(k + 2, FRONT.size() - 1)][d], at - k))
			for j in s.cols:
				var x := lerpf(row[1], row[2], LAP[j][0])
				s.p[r * s.cols + j] = Vector3(x * side, row[0], row[3] - 3.2 * x * x - float(row[4]) * pow(LAP[j][0], 2.0) + LAP[j][1] + 0.0011 * (1.0 + side))
				s.uv[r * s.cols + j] = Vector2(0.5 + x * side, 1.0 - float(r) / (s.rows - 1))
				tone.append(wool * Color.WHITE.lerp(shade, LAP[j][2]))
		s.dress()
		sheets.append(s)
	return _added(a, sheets, tone, binds)


## The ribbon tie of the two older witches in place of the model's flat one: a knot close under the collar, two wide tails in soft pleats.
static func ribbon(a: Array, skin: Skin, line: Array, fine: bool) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var keep := PackedInt32Array()                          # the same silk is on the cuffs
	for panel: Array in Islands.panels(a):
		var mid := Vector3.ZERO
		for i: int in panel:
			mid += p[i] / panel.size()
		if mid.y < 1.0 or absf(mid.x) > 0.03:
			keep.append_array(PackedInt32Array(panel))
	var tone := PackedColorArray()
	tone.resize(keep.size())
	tone.fill(Color.WHITE)
	var sheets := []
	for side: float in [1.0, -1.0]:
		var s := Grid.Sheet.plain(15 if fine else 7, 13 if fine else 7, binds[0])
		for r in s.rows:
			var v := float(r) / (s.rows - 1)
			var half := 0.0065 + 0.0195 * smoothstep(0.0, 0.55, v) + 0.003 * v
			var loose := 0.35 + 0.65 * sin(PI * pow(minf(v * 1.1, 1.0), 0.8))
			for j in s.cols:
				var u := 2.0 * j / (s.cols - 1) - 1.0
				var y := 1.268 - 0.186 * v - 0.011 * u * side * pow(v, 4.0) - 0.004 * (1.0 - u * u) * v
				var fold := cos(PI * (2.15 * u * side + 0.35 + 0.5 * v))
				s.p[r * s.cols + j] = Vector3(side * (0.005 + 0.0285 * pow(v, 1.15)) + half * u, y,
					_ahead(line, y) + 0.0030 * fold * loose + 0.0011 * (1.0 + side) - 0.20 * half * u * u)
				s.uv[r * s.cols + j] = Vector2(0.5 + 0.5 * u, 1.0 - v)
				tone.append(Color.WHITE.lerp(CREASE, clampf(0.85 * maxf(-fold, 0.0) * (0.45 + 0.55 * loose) + 0.55 * exp(-pow(v / 0.07, 2.0))
					+ 0.25 * smoothstep(0.8, 1.0, absf(u)), 0.0, 1.0)))
		s.dress()
		sheets.append(s)
	var knot := Grid.Sheet.plain(KNOT.size(), 11 if fine else 7, binds[0])
	for r in knot.rows:
		var cut: Array = KNOT[r]
		var tied := 0.0 if r < 2 else 1.0
		var ahead: float = cut[2] + tied * _ahead(line, cut[0])
		for j in knot.cols:
			var u := 2.0 * j / (knot.cols - 1) - 1.0
			var fold := tied * cos(PI * (2.0 * u + 0.25 + 0.05 * r))
			knot.p[r * knot.cols + j] = Vector3(cut[1] * u, cut[0] - lerpf(0.0012, 0.0035, tied) * u * u, ahead - lerpf(0.0020, 0.0095, tied) * u * u + 0.0009 * fold)
			knot.uv[r * knot.cols + j] = Vector2(0.5 + 0.2 * u, 1.0 - float(r) / (knot.rows - 1))
			tone.append(_inked(Color.WHITE.lerp(CREASE, clampf(cut[3] + 0.5 * maxf(-fold, 0.0) + 0.35 * smoothstep(0.75, 1.0, absf(u)), 0.0, 1.0)), tied))
	knot.dress()
	sheets.append(knot)
	for s: Grid.Sheet in sheets:
		for i in s.p.size():
			_trunk(s, i, s.p[i].y, binds, 1.0)
	var whole := Grid.surface(sheets, a, keep)
	whole[Mesh.ARRAY_COLOR] = tone
	return whole


static func _ahead(line: Array, y: float) -> float:
	for k in line.size() - 1:
		if y >= line[k + 1].x:
			return lerpf(line[k].y, line[k + 1].y, clampf((line[k].x - y) / (line[k].x - line[k + 1].x), 0.0, 1.0))
	return line[-1].y


## The two older witches' stand collar: two halves that part in front and curl out a little at the split.
static func stand(a: Array, skin: Skin) -> Array:
	var binds := _binds(skin)
	if binds.size() < 5:
		return a
	var tone := _white(a)
	var sheets := []
	for side: float in [1.0, -1.0]:
		var s := Grid.Sheet.plain(RISE.size(), SPLIT.size(), binds[0], side < 0.0)
		for r in s.rows:
			var v: float = RISE[r][0]
			for j in s.cols:
				var free: float = 1.0 - SPLIT[j][2]
				var turn := deg_to_rad(lerpf(SPLIT[j][0], SPLIT[j][1], v) + 9.0 * v * v * free)
				var z := cos(turn)
				var out := 0.007 * free * v * v - (0.0022 if r > 4 else 0.0) - 0.004 * v + 0.004 * v * v
				s.p[r * s.cols + j] = Vector3(sin(turn) * (0.052 + out) * side, lerpf(1.281, 1.325 - 0.010 * z, v), z * ((0.050 if z > 0.0 else 0.060) + out) - 0.008) \
					if r < s.rows - 1 else _at_neck(turn, side, 1.289, THROAT)
				s.uv[r * s.cols + j] = Vector2(turn / TAU, v)
				tone.append(_inked(Color.WHITE.lerp(VALLEY.srgb_to_linear(), minf(float(RISE[r][1]) + (0.35 if j == 0 else 0.0), 1.0)), 0.0 if j < 3 else 1.0))
		s.dress()
		sheets.append(s)
	return _added(a, sheets, tone, binds)


## A colour with its share of the ink line (render/outline.gdshader reads it from the alpha): none on the pleats of a frill
## seen from the side and where a ribbon comes out of a collar's split, or the line breaks into specks there.
static func _inked(c: Color, line: float) -> Color:
	return Color(c, line)


static func _white(a: Array) -> PackedColorArray:
	if a[Mesh.ARRAY_COLOR] != null:
		return a[Mesh.ARRAY_COLOR].duplicate()
	var tone := PackedColorArray()
	tone.resize(a[Mesh.ARRAY_VERTEX].size())
	tone.fill(Color.WHITE)
	return tone


## The garment with the sheets sewn on, hung on the trunk by their height.
static func _added(a: Array, sheets: Array, tone: PackedColorArray, binds: PackedInt32Array) -> Array:
	for s: Grid.Sheet in sheets:
		for i in s.p.size():
			_trunk(s, i, s.p[i].y, binds, 1.0)
	var whole := Grid.surface(sheets, a, PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size())))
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
	if s.n[s.cols * (s.rows / 2) + roundi(BACK * (s.cols - 1) / last)].z > 0.0:         # the back must look back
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
