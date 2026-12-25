extends "res://systems/regions/place.gd"
## 天水阶, the sky stair: a hill of water terraces beside the road over the steppe (docs/systems/regions.md). Five tall
## wheels lift the brook to its top, hub to foot; from there the water comes down through twenty-six rows of paddies.
## The paddies are in five courses with a sluice each, all on the long stair. A sluice turns its own course and the ones
## beside it from empty to full or back. When all five stand full the hill is one mirror from top to bottom, and stays so.

const Terraces := preload("res://systems/regions/terraces.gd")
const F := Forms
const COURSES := 5
const START := [false, true, true, true, false]   # the sluices that part the beginning from "all full" (any three do)
# the wheels: x, z, radius; each stands on the ground there, its hub's flume feeds the next one's basin
const WHEELS := [[-745.0, -140.0, 18.0], [-775.0, -88.0, 16.5], [-803.0, -65.0, 15.0], [-828.0, -36.0, 13.5], [-848.0, -5.0, 12.0]]
const STAIR_A := Vector2(-878.0, -117.0)
const STAIR_B := Vector2(-870.4, 63.0)
const WIDE := 3.2
const PLAZA_R := 12.5
const WHEAT := Color("d9b36a")
# islands of turf with a tree, on the shoulders of the hill (the trees: data/regions.json, tools/map/gen-woods.mjs)
const ISLES := [[-978.0, 6.0], [-1002.0, 62.0], [-944.0, 118.0], [-776.0, 74.0], [-742.0, 18.0], [-836.0, 176.0], [-790.0, 150.0]]

const DAM := 0.95              # m: half the width of the dams that carry the country's footpaths over the paddies
const CLIMB := 0.62            # rise over run of their steps
## A footpath that would run into the lowest wheel's basin goes round it: from the first of these points on by the others.
const ROUND := {"tea_way_2": [Vector2(-731.9, -86.2), Vector2(-724.6, -106.0), Vector2(-723.4, -131.0), Vector2(-727.5, -149.0), Vector2(-737.0, -152.5), Vector2(-745.0, -151.0)]}

var T: Terraces                # the cut of the hill
var paddy: ShaderMaterial
var plan: Dictionary = {}      # level -> [fields round the hill, offset 0..1, crops]
var falls: Array = []
var fill := PackedFloat32Array([0, 0, 0, 0, 0])
var want := PackedFloat32Array([0, 0, 0, 0, 0])
var gates: Array = []          # [foot of the sluice (Vector3), its level]
var top := 0.0                 # the height of the paved round at the top
var _wheels: MultiMeshInstance3D
var _axles: Array = []         # [hub (Vector3), radius, speed]
var _hand: Array = []          # the hand wheels: [node, angle, angle to reach]
var _stair := PackedVector3Array()   # the stair's line every metre
var _dams: Array = []          # one a crossing: its deck, a point every half metre
var _open: Array = []          # and for each the path beyond its two ends, where that lies on the meadow
var _dammed: Dictionary = {}   # square metre -> how far from the middle of a dam
var _turn := 0.0
var _star := Vector4.ZERO      # the evening star: where it stands in the west, how bright
var _star_t := 0.0
var _lift_t := 0.0
var _her_k := 0.0
var _last := Vector3.INF


func make_materials() -> void:
	T = W._mp.cut_of(id) if W._mp else null
	if T == null:
		return
	paddy = ShaderMaterial.new()
	paddy.shader = preload("res://render/paddy.gdshader")
	paddy.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	var ws = G.sys("water")
	if ws and ws.get("sky_probe"):
		paddy.set_shader_parameter("sky_tex", ws.sky_probe.texture())
		ws.sky_probe.mats.append(paddy)
	paddy.set_shader_parameter("hub", Vector4(T.hub.x, T.hub.y, T.S, T.hi))
	paddy.set_shader_parameter("course", Vector2(T.lo, (T.hi - T.lo + 1) / float(COURSES)))
	paddy.set_shader_parameter("full", fill)
	paddy.set_shader_parameter("stair", Vector4(STAIR_A.x, STAIR_A.y, STAIR_B.x, STAIR_B.y))
	paddy.set_shader_parameter("stair_half", WIDE * 0.5 + 0.17)
	var dir := Vector3(-0.86, 0.36, -0.36).normalized()
	_star = Vector4(dir.x, dir.y, dir.z, 0.0)
	paddy.set_shader_parameter("star", _star)
	_fields()
	_line()


## Which fields there are and what stands in them. Neighbours differ; the open water keeps to the lower rows and the
## spurs, the irises to a broad band across the middle, the red weed to a few pockets.
func _fields() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2701
	var img := Image.create_empty(32, 40, false, Image.FORMAT_RGBA8)
	for level in range(T.lo, T.hi + 1):
		var up := float(level - T.lo) / (T.hi - T.lo)
		var cnt := clampi(roundi(lerpf(17.0, 4.0, pow(up, 0.8)) + rng.randf_range(-1.5, 1.5)), 3, 24)
		var off := rng.randf()
		var crops := []
		var last := -1
		for s in cnt:
			var r := rng.randf()
			var band := 1.0 - absf(up - 0.52) * 3.2
			var crop := 0
			if r < 0.30:
				crop = 1
			elif r < 0.30 + 0.34 * maxf(band, 0.12):
				crop = 2
			elif r < 0.68 and up < 0.8:
				crop = 3
			elif r < 0.76:
				crop = 4
			if crop == last and crop != 0:
				crop = 0
			last = crop
			crops.append(crop)
			img.set_pixel(s, level, Color(crop / 255.0, rng.randf(), 0, 1))
		plan[level] = [cnt, off, crops]
		img.set_pixel(31, level, Color(cnt / 255.0, off, 0, 1))
		plan[level][1] = roundf(off * 255.0) / 255.0
	paddy.set_shader_parameter("fields", ImageTexture.create_from_image(img))


func wet(x: float, z: float) -> bool:
	return T != null and is_finite(T.floor_at(x, z))


## The crop at a place (render/paddy.gdshader does the same per pixel).
func crop_at(x: float, z: float) -> int:
	var level := floori(T.t_at(x, z) / T.S)
	if not plan.has(level):
		return 0
	var turn := atan2(z - T.hub.y, x - T.hub.x) / TAU + 0.5
	return plan[level][2][int(fposmod(turn + plan[level][1], 1.0) * plan[level][0]) % int(plan[level][0])]


## The stair's line up the hill, the sluices on it, the paved round at its head.
func _line() -> void:
	top = T.cap
	var n := int(STAIR_A.distance_to(STAIR_B))
	for i in n + 1:
		var p := STAIR_A.lerp(STAIR_B, float(i) / n)
		var y: float = T.t_at(p.x, p.y) + T.BRIM + 0.08 if T.w_at(p.x, p.y) > 0.05 else ground(p.x, p.y) + 0.12
		_stair.append(Vector3(p.x, minf(y, top), p.y))
	for i in range(1, n):          # no dip and no jump in it
		_stair[i].y = maxf(_stair[i].y, _stair[i - 1].y)
	for q in COURSES:
		var level: float = (T.lo + (q + 0.5) * (T.hi - T.lo + 1) / float(COURSES)) * T.S
		for p in _stair:
			if p.y >= minf(level, top - 3.0):
				gates.append(p)
				break


func _stair_at(z: float) -> Vector3:
	return _stair[clampi(int(z - STAIR_A.y), 0, _stair.size() - 1)]


## The surface under a thing that stands on the hill: the paddy's bank, or the ground outside.
func _deck(x: float, z: float) -> float:
	return ground(x, z)


# ---- seen from afar --------------------------------------------------------------------------------------------------
func far() -> void:
	if T == null:
		return
	surface("terraces far", T.mesh(Rect2i(0, 0, T.nx, T.nz), 2), {"finish": paddy, "shadow": false})
	var k = part("timber")
	var hubs := []
	for i in WHEELS.size():
		var x: float = WHEELS[i][0]
		var z: float = WHEELS[i][1]
		var r: float = WHEELS[i][2]
		var foot := _deck(x, z)
		var hub := Vector3(x, foot - 0.7 + r, z)
		hubs.append(hub)
		_axles.append([hub, r, 0.16 * sqrt(18.0 / r) * (1.0 if i % 2 == 0 else -1.0)])
		_frame(k, hub, r)
		# the basin the wheel dips into
		k.block(Vector3(x, foot - 0.6, z), Vector3(r * 0.95, 2.6, r * 0.26 + 1.5), F.SLATE_STONE, Basis(), F.FIELD_STONE)
		k.block(Vector3(x, foot + 0.74, z), Vector3(r * 0.95 - 0.7, 0.05, r * 0.26 + 0.8), Color("7fc4cf"), Basis(), k.SPRAY, 0.3)
	for i in WHEELS.size():
		var r: float = WHEELS[i][2]
		var a: Vector3 = hubs[i] + Vector3(-r * 0.10, r * 0.02, r * 0.13 + 1.2)
		var b: Vector3
		if i + 1 < WHEELS.size():
			b = Vector3(WHEELS[i + 1][0] + 1.0, _deck(WHEELS[i + 1][0], WHEELS[i + 1][1]) + 1.7, WHEELS[i + 1][1] - WHEELS[i + 1][2] * 0.13 - 1.0)
		else:
			a.y = maxf(a.y, top + 2.2)
			b = Vector3(T.hub.x + 7.0, top + 0.9, T.hub.y - 7.5)
		_flume(k, a, b)


## Two trestles that carry a wheel's axle, with stays and a walkway.
func _frame(k, hub: Vector3, r: float) -> void:
	var thick := 0.030 * r + 0.05
	for s in [-1.0, 1.0]:
		var c := hub + Vector3(0, 0, s * (r * 0.075 + 0.62))
		for q in [-1.0, 1.0]:
			var foot := Vector3(hub.x + q * r * 0.56, 0, c.z + s * r * 0.10)
			foot.y = _deck(foot.x, foot.z) - 0.4
			k.beam(foot, c + Vector3(q * 0.12 * thick, thick * 0.9, 0), thick, F.OAK, F.WOOD)
			k.block(foot + Vector3.UP * 0.1, Vector3(thick * 2.6, 1.5, thick * 2.6), F.SLATE_STONE, Basis(), F.FIELD_STONE)
		var post := Vector3(hub.x, _deck(hub.x, c.z + s * 0.5) - 0.4, c.z)
		k.beam(post, c, thick * 0.8, F.OAK.darkened(0.12), F.WOOD)
		for h in [0.34, 0.66]:
			var w: float = r * 0.56 * (1.0 - h) + thick
			var y := lerpf(post.y, c.y, h)
			k.beam(Vector3(hub.x - w, y, c.z + s * r * 0.10 * (1.0 - h)), Vector3(hub.x + w, y, c.z + s * r * 0.10 * (1.0 - h)), thick * 0.62, F.OAK.lightened(0.05), F.WOOD)
		k.lathe(c, PackedVector2Array([Vector2(0.01, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(0.01, 0.5)]), F.IRON, 10, k.BRASS, Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * r * 0.05))


## An open wooden channel from a to b on trestles, with the water in it.
func _flume(k, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var long := Vector2(d.x, d.z).length()
	var n := maxi(2, roundi(long / 6.5))
	var fwd := Vector3(d.x, 0, d.z).normalized()
	var side := Vector3.UP.cross(fwd)
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var q := a.lerp(b, float(i + 1) / n)
		k.beam(p, q, 1.05, F.PALE_WOOD.darkened(0.1), F.WOOD, 0.10)
		for s in [-1.0, 1.0]:
			k.beam(p + side * s * 0.50 + Vector3.UP * 0.26, q + side * s * 0.50 + Vector3.UP * 0.26, 0.09, F.PALE_WOOD, F.WOOD, 0.52)
		k.face(p + side * 0.45 + Vector3.UP * 0.33, p - side * 0.45 + Vector3.UP * 0.33, q - side * 0.45 + Vector3.UP * 0.33, q + side * 0.45 + Vector3.UP * 0.33,
			Color("86cdd6"), k.SPRAY, float(i), float(i + 1))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var g := _deck(p.x, p.z)
		if p.y - g < 1.2:
			continue
		var tall := p.y - g
		var lean := 0.42 + tall * 0.085
		for s in [-1.0, 1.0]:
			var foot: Vector3 = Vector3(p.x, 0, p.z) + side * s * lean
			foot.y = _deck(foot.x, foot.z) - 0.4
			k.beam(foot, p + side * s * 0.42 - Vector3.UP * 0.1, 0.24, F.OAK, F.WOOD)
		k.beam(p - side * 0.78 - Vector3.UP * 0.16, p + side * 0.78 - Vector3.UP * 0.16, 0.20, F.OAK, F.WOOD)
		var tiers := int(tall / 4.5)
		for t in tiers:
			var y0 := g + tall * float(t) / (tiers + 0.35)
			var y1 := g + tall * float(t + 1) / (tiers + 0.35)
			var w0 := lerpf(lean, 0.42, (y0 - g) / tall)
			var w1 := lerpf(lean, 0.42, (y1 - g) / tall)
			var o := Vector3(p.x, 0, p.z)
			k.beam(o + side * w0 + Vector3.UP * y0, o - side * w1 + Vector3.UP * y1, 0.13, F.OAK.darkened(0.1), F.WOOD)
			k.beam(o - side * w1 + Vector3.UP * y1, o + side * w1 + Vector3.UP * y1, 0.14, F.OAK.darkened(0.1), F.WOOD)


## One wheel of radius 1 about the z axis: two rims with slanted spokes, paddles and pots between them.
func _wheel_mesh() -> ArrayMesh:
	var k = Kit.new()
	var n := 32
	var half := 0.055
	for s in [-1.0, 1.0]:
		var z: float = s * half
		for ring in [[1.0, 0.024, 0.030], [0.72, 0.016, 0.020]]:
			for i in n:
				var a0 := TAU * i / n
				var a1 := TAU * (i + 1) / n
				k.beam(Vector3(cos(a0), sin(a0), 0) * ring[0] + Vector3(0, 0, z), Vector3(cos(a1), sin(a1), 0) * ring[0] + Vector3(0, 0, z), ring[1], F.OAK.lightened(0.06 if i % 2 else 0.0), 0, ring[2])
		for i in n / 2:
			var a := TAU * i / (n / 2.0)
			for w in [-1.0, 1.0]:
				var e: float = a + w * 0.23
				k.beam(Vector3(cos(a), sin(a), 0) * 0.085 + Vector3(0, 0, z), Vector3(cos(e), sin(e), 0) * 0.99 + Vector3(0, 0, z), 0.0135, F.OAK.darkened(0.08) if w > 0 else F.PALE_WOOD.darkened(0.1), 0)
		k.lathe(Vector3(0, 0, z), PackedVector2Array([Vector2(0.005, -0.02), Vector2(0.10, -0.02), Vector2(0.11, 0.0), Vector2(0.10, 0.02), Vector2(0.005, 0.02)]), F.RED.darkened(0.15), 16, 0, Basis(Vector3.RIGHT, PI * 0.5))
	k.lathe(Vector3(0, 0, -0.12), PackedVector2Array([Vector2(0.005, 0.0), Vector2(0.036, 0.0), Vector2(0.036, 0.24), Vector2(0.005, 0.24)]), F.IRON, 10, 0, Basis(Vector3.RIGHT, PI * 0.5))
	for i in n:
		var a := TAU * (i + 0.5) / n
		var out := Vector3(cos(a), sin(a), 0)
		var way := Vector3(-sin(a), cos(a), 0)
		var b := Basis(way, out, way.cross(out))
		k.block(out * 1.005, Vector3(0.010, 0.13, half * 2.0 - 0.012), F.PALE_WOOD.lightened(0.05 if i % 2 else -0.05), b)
		k.block(out * 0.955 + way * 0.045, Vector3(0.050, 0.050, half * 2.0 + 0.05), WHEAT, b * Basis(Vector3.BACK, 0.35))
		k.block(out * 1.001 + way * 0.045, Vector3(0.036, 0.004, half * 2.0 + 0.03), Color("a6dfe4"), b * Basis(Vector3.BACK, 0.35), k.SPRAY)
	return k.build()


# ---- near ------------------------------------------------------------------------------------------------------------
func near() -> void:
	if T == null:
		return
	var hx: int = T.nx / 2
	var hz: int = T.nz / 2
	for q in 4:
		var r := Rect2i((q & 1) * hx, (q >> 1) * hz, hx if q & 1 == 0 else T.nx - hx, hz if q >> 1 == 0 else T.nz - hz)
		surface("terraces %d" % q, T.mesh(r), {"finish": paddy, "shadow": false})
	for j in 4:
		for i in 3:
			solid_faces(T.faces(Rect2i(i * T.nx / 3, j * T.nz / 4, T.nx / 3 + 1, T.nz / 4 + 1), 1))
	if _dams.is_empty():
		_lay_dams()
	falls = _spills()
	surface("dykes", T.dykes(plan, falls), {"finish": paddy, "shadow": false, "to": 380.0})
	_stair_part(part("stair", {"to": 0.0}))
	_draw_dams(part("dams", {"to": 340.0}))
	_head(part("head", {"to": 420.0}))
	_places(part("places", {"to": 340.0}))
	_lamps(part("lamps", {"to": 260.0, "shadow": false}))
	_plant()


## Where a full field spills over its bank: [point, down the hill, level, width].
func _spills() -> Array:
	var out := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var h := _house()
	for level: int in plan:
		if level <= T.lo:
			continue
		var cnt: int = plan[level][0]
		for s in cnt:
			if rng.randf() < 0.42:
				continue
			var a: float = ((s + rng.randf_range(0.25, 0.75)) / cnt - plan[level][1] - 0.5) * TAU
			var r: float = T.reach(a, level * T.S)
			if r < 14.0:
				continue
			var p := Vector3(T.hub.x + cos(a) * r, level * T.S, T.hub.y + sin(a) * r)
			if T.w_at(p.x, p.z) < 0.9 or absf(p.x - _stair_at(p.z).x) < 6.5 and p.z < STAIR_B.y or Vector2(p.x - h.x, p.z - h.z).length() < 9.0 or _off_dam(p.x, p.z) < 2.9:
				continue
			out.append([p, T.down(p.x, p.z), level, rng.randf_range(1.3, 3.2)])
	return out


## Stone steps up the hill, their flanks down into the paddies, a low kerb on both sides.
func _stair_part(k) -> void:
	var n := _stair.size() - 1
	var fwd := (_stair[n] - _stair[0])
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var side := Vector3.UP.cross(fwd)
	var solid := PackedVector3Array()
	var step := _stair[0]
	var y := step.y
	var s := 0.0
	var i := 0
	while s < n:
		s += 0.1
		var u := minf(s, n - 0.001)
		var p := _stair[int(u)].lerp(_stair[int(u) + 1], u - int(u))
		if p.y - y < 0.165 and Vector2(p.x - step.x, p.z - step.z).length() < 2.4:
			continue
		var tone: Color = Color("b9a68c").lightened(0.05 + 0.07 * sin(i * 2.3))
		var a := Vector3(step.x, y, step.z)
		var b := Vector3(p.x, y, p.z)
		var w := side * WIDE * 0.5
		var rise := Vector3.UP * (p.y - y)
		k.face(a - w, a + w, b + w, b - w, tone, F.WORN)
		k.face(b - w, b + w, b + w + Vector3.UP * (p.y - y), b - w + Vector3.UP * (p.y - y), tone.darkened(0.22), F.WORN)
		for q in [-1.0, 1.0]:
			var e: Vector3 = side * q * (WIDE * 0.5)
			var f: Vector3 = side * q * (WIDE * 0.5 + 0.34)
			var hi := Vector3.UP * 0.26
			var low := Vector3.DOWN * 3.6
			if q > 0:
				k.face(a + e + hi, a + f + hi, b + f + hi, b + e + hi, tone.lightened(0.08), F.WORN)
				k.face(a + f + low, b + f + low, b + f + hi, a + f + hi, F.SLATE_STONE, F.FIELD_STONE)
				k.face(b + e, a + e, a + e + hi, b + e + hi, tone.darkened(0.1), F.WORN)
				k.face(b + e + hi, b + f + hi, b + f + hi + rise, b + e + hi + rise, tone, F.WORN)
			else:
				k.face(a + f + hi, a + e + hi, b + e + hi, b + f + hi, tone.lightened(0.08), F.WORN)
				k.face(b + f + low, a + f + low, a + f + hi, b + f + hi, F.SLATE_STONE, F.FIELD_STONE)
				k.face(a + e, b + e, b + e + hi, a + e + hi, tone.darkened(0.1), F.WORN)
				k.face(b + f + hi, b + e + hi, b + e + hi + rise, b + f + hi + rise, tone, F.WORN)
		step = p
		y = p.y
		i += 1
	for q in range(0, n, 2):
		var a := _stair[q]
		var b := _stair[mini(q + 2, n)]
		var w := side * (WIDE * 0.5 + 0.3)
		var low := Vector3.DOWN * 3.2
		solid.append_array(PackedVector3Array([a - w, a + w, b + w, a - w, b + w, b - w,
			a + w, a + w + low, b + w, b + w, a + w + low, b + w + low, a - w, b - w, a - w + low, b - w, b - w + low, a - w + low]))
	solid_faces(solid)
	# from the road to its foot
	F.stones(k, [Vector2(-884, -258), Vector2(-887, -214), Vector2(-881, -168), Vector2(-878.2, -118)], ground, 1.12, 0.50)


# ---- the country's footpaths across the hill -------------------------------------------------------------------------
## They run on over the paddies on dams, a hand over the highest bank they cross, and climb to the next row by steps that
## begin in good time. A dam goes round an island of turf; it ends where the paddies end, at the stair or at the tea bench.
func _lay_dams() -> void:
	var tea := spot("tea_bench")
	for l: Dictionary in W._mp.trails.lines if W._mp.trails else []:
		if l.over:
			continue
		var pts: PackedVector2Array = l.pts
		if ROUND.has(l.id):
			var by := PackedVector2Array(ROUND[l.id])
			var keep := 0
			while keep < pts.size() and pts[keep].distance_to(by[0]) > 1.0:
				keep += 1
			pts = pts.slice(0, keep)
			pts.append_array(by)
		pts = _every(pts)
		for i in pts.size():
			for isle: Array in ISLES:
				var off := pts[i] - Vector2(isle[0], isle[1])
				if off.length() < 3.6:
					pts[i] += off.normalized() * (3.6 - off.length())
		var line := _every(pts)
		var first := 0
		for i in line.size() + 1:
			var p := line[mini(i, line.size() - 1)]
			if i < line.size() and p.y > STAIR_A.y and p.y < STAIR_B.y and absf(p.x - _stair_at(p.y).x) < WIDE * 0.5 + 0.34:
				first = i + 1                                  # (so far it was the stair, or ran along beside it)
			elif i == line.size() or T.w_at(p.x, p.y) <= 0.06 or p.distance_to(Vector2(tea.x, tea.z)) <= 4.0:
				_lay_dam(line, first, i)
				first = i + 1
	var meet := []                                             # where two meet they have one height, and climb to it in good time
	for a in _dams.size():
		for b in a:
			_meetings(a, b, meet)
	for again in 12:
		var least := 0.0
		for m: PackedInt32Array in meet:
			var y := maxf(_dams[m[0]][m[1]].y, _dams[m[2]][m[3]].y)
			for q in 2:
				var d := m[2 * q]
				for i in range(maxi(0, m[2 * q + 1] - m[4]), mini(_dams[d].size(), m[2 * q + 1] + m[4] + 1)):
					if _dams[d][i].y < y:
						least = maxf(least, y - _dams[d][i].y)
						_dams[d][i].y = y
		if least < 0.01:
			break
		for deck in _dams:
			_ease(deck)
	for d in _dams.size():                                     # one that goes on from another laps over its end: no gap in the bend
		for end: Vector2i in [Vector2i(0, 1), Vector2i(-1, -2)]:
			var at: Vector3 = _dams[d][end.x]
			for b in _dams.size():
				if b != d and (at.distance_to(_dams[b][0]) < 0.8 or at.distance_to(_dams[b][-1]) < 0.8):
					var out: Vector3 = (at - _dams[d][end.y]) * Vector3(1, 0, 1)
					var more: PackedVector3Array = _dams[d]
					for i in 2:
						at += out.normalized() * 0.45
						if end.x == 0: more.insert(0, at)
						else: more.append(at)
					_dams[d] = more
					break
	for d in _dams.size():
		for i in _dams[d].size():
			_dams[d][i].y += 0.012 * d                         # (and do not flicker)
		_dams[d] = _down_to(_dams[d], _open[d][1])
		_dams[d].reverse()
		_dams[d] = _down_to(_dams[d], _open[d][0])
		_dams[d].reverse()


## Where a dam comes out on the meadow it goes on along its path until it has climbed down to it.
func _down_to(deck: PackedVector3Array, path: PackedVector2Array) -> PackedVector3Array:
	var y := deck[-1].y
	for p in path:
		y -= CLIMB * 0.5
		var flat_ := ground(p.x, p.y) + 0.05
		deck.append(Vector3(p.x, maxf(y, flat_), p.y))
		if y <= flat_:
			break
	return deck


## A line as points every half metre, its corners rounded; it ends where it did.
static func _every(pts: PackedVector2Array) -> PackedVector2Array:
	var raw := PackedVector2Array()
	var due := 0.0
	for i in range(1, pts.size()):
		var long := pts[i - 1].distance_to(pts[i])
		while due < long:
			raw.append(pts[i - 1].move_toward(pts[i], due))
			due += 0.5
		due -= long
	raw.append(pts[-1])
	var out := PackedVector2Array()
	for i in raw.size():
		var wide := mini(5, mini(i, raw.size() - 1 - i))
		var sum := Vector2.ZERO
		for e in range(-wide, wide + 1):
			sum += raw[i + e]
		out.append(sum / (2 * wide + 1))
	return out


func _lay_dam(line: PackedVector2Array, first: int, end: int) -> void:
	var run := line.slice(first, end)
	var n := run.size()
	if n < 12:
		return
	# the path beyond each end, where it leaves the hill and not another dam or the stair: the next ten metres of it
	var before := line.slice(maxi(0, first - 20), first) if first > 0 and T.w_at(line[first - 1].x, line[first - 1].y) <= 0.06 else PackedVector2Array()
	before.reverse()
	_open.append([before, line.slice(end, end + 20) if end < line.size() and T.w_at(line[end].x, line[end].y) <= 0.06 else PackedVector2Array()])
	var y := PackedFloat32Array()
	for i in n:
		var side := (run[mini(i + 1, n - 1)] - run[maxi(i - 1, 0)]).normalized().orthogonal()
		var high := -INF
		for u: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var p := run[i] + side * u * DAM
			high = maxf(high, ground(p.x, p.y) + (T.BRIM + 0.10 if T.w_at(p.x, p.y) > 0.12 else 0.04))
		y.append(high)
	for i in [0, n - 1]:                                     # level with the stair's kerb where it leaves it
		var s := _stair_at(run[i].y)
		if absf(run[i].x - s.x) < WIDE * 0.5 + 1.2 and run[i].y < STAIR_B.y:
			y[i] = maxf(y[i], s.y + 0.27)
	var deck := PackedVector3Array()
	for i in n:
		deck.append(Vector3(run[i].x, y[i], run[i].y))
		for v in range(-3, 4):
			for u in range(-3, 4):
				var c := Vector2i(floori(run[i].x) + u, floori(run[i].y) + v)
				_dammed[c] = minf(_dammed.get(c, INF), (Vector2(c) + Vector2(0.5, 0.5)).distance_to(run[i]))
	_ease(deck)
	_dams.append(deck)


## It climbs no faster than CLIMB: what is too steep begins sooner.
func _ease(deck: PackedVector3Array) -> void:
	for i in range(1, deck.size()):
		deck[i].y = maxf(deck[i].y, deck[i - 1].y - CLIMB * 0.5)
	for i in range(deck.size() - 2, -1, -1):
		deck[i].y = maxf(deck[i].y, deck[i + 1].y - CLIMB * 0.5)


## The points of dam a that lie beside one of dam b: [a, its point, b, its point, how many points before and behind it lie level
## with it] each: a landing of two metres where they come nearest.
func _meetings(a: int, b: int, into: Array) -> void:
	var nearest := INF
	var first := into.size()
	for i in _dams[a].size():
		var least := 1.6 * 1.6
		var with := -1
		for q in _dams[b].size():
			var d := Vector2(_dams[a][i].x - _dams[b][q].x, _dams[a][i].z - _dams[b][q].z).length_squared()
			if d < least:
				least = d
				with = q
		if with < 0:
			continue
		if least < nearest:
			nearest = least
			into.insert(first, PackedInt32Array([a, i, b, with, 2]))
			if into.size() > first + 1:
				into[first + 1][4] = 0
		else:
			into.append(PackedInt32Array([a, i, b, with, 0]))


## Metres from the middle of the nearest dam, to within 0.7 (beyond three: INF).
func _off_dam(x: float, z: float) -> float:
	return _dammed.get(Vector2i(floori(x), floori(z)), INF)


## How far out the slabs reach on one hand of a dam (share of its half width): beyond that lies turf, a little wider here and
## narrower there.
static func _hem(u: float, d: int, hand: float) -> float:
	return 0.70 + 0.075 * sin(u * 0.41 + d * 2.0 + hand * 1.3) + 0.045 * sin(u * 1.13 + hand * 2.0)


## Which way a dam's right hand points at each of its points, as long as it is wide there.
static func _hands(deck: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := deck.size() - 1
	for q in n + 1:
		var f := deck[mini(q + 1, n)] - deck[maxi(q - 1, 0)]
		out.append(Vector3.UP.cross(Vector3(f.x, 0, f.z).normalized()) * DAM)
	return out


## Slabs between two strips of turf, faced with field stones down into the mud; where it climbs a slab lies on every step and
## the turf runs up beside them.
func _draw_dams(k) -> void:
	for d: int in _dams.size():
		var deck: PackedVector3Array = _dams[d]
		var n := deck.size() - 1
		var sides := _hands(deck)
		var a := deck[0]
		var sa := sides[0]
		var from := 0.0
		var s := 0.0
		var i := 0
		while s < n:
			s += 0.2
			var u := minf(s, n - 0.001)
			var p := deck[int(u)].lerp(deck[int(u) + 1], u - int(u))
			var long := Vector2(p.x - a.x, p.z - a.z).length()
			if absf(p.y - a.y) < 0.165 and long < 1.05 + 0.4 * sin(i * 1.7) and s < n:
				continue
			var sb := sides[int(u)].lerp(sides[int(u) + 1], u - int(u))
			var b := Vector3(p.x, a.y, p.z)
			var up := Vector3.UP * (p.y - a.y)
			var tone: Color = Color("b9a68c").lightened(0.06 + 0.07 * sin(i * 2.3 + d))
			var la := a - sa * _hem(from, d, -1.0)
			var ra := a + sa * _hem(from, d, 1.0)
			var lb := b - sb * _hem(u, d, -1.0)
			var rb := b + sb * _hem(u, d, 1.0)
			k.face(la, ra, rb, lb, tone, F.WORN)
			k.face(lb, rb, rb + up, lb + up, tone.darkened(0.2), F.WORN)
			for q: float in [-1.0, 1.0]:
				var ea := a + sa * q
				var eb := b + sb * q + up
				var fa := Vector3(ea.x, minf(ground(ea.x, ea.z), a.y) - 0.5, ea.z)
				var fb := Vector3(eb.x, minf(ground(eb.x, eb.z), a.y) - 0.5, eb.z)
				if q > 0.0: k.face(fa, fb, eb, ea, F.SLATE_STONE, F.FIELD_STONE)
				else: k.face(fb, fa, ea, eb, F.SLATE_STONE, F.FIELD_STONE)
				_turf(k, [ra if q > 0.0 else la, ea, sa.normalized() * q], [rb if q > 0.0 else lb, eb, sb.normalized() * q], q, from, u, d)
			if i % 5 == 2 and up.y < 0.05:
				var hand := 1.0 if i % 2 else -1.0
				k.flowers(b + sb * hand * 0.88 + Vector3.UP * 0.03, 0.34, i + d * 7, Color("a58ee0") if i % 3 else F.CREAM)
			a = p
			sa = sb
			from = u
			i += 1
		for q in range(24, n - 12, 84):                        # a lamp every forty metres
			F.path_lamp(k, deck[q] + sides[q] * 0.82, 0.85)
		var solid := PackedVector3Array()
		for q in n:
			var u := deck[q]
			var v := deck[q + 1]
			var w := sides[q]
			var x := sides[q + 1]
			var low := Vector3.DOWN * 3.4
			solid.append_array(PackedVector3Array([u - w, u + w, v + x, u - w, v + x, v - x,
				u + w, u + w + low, v + x, v + x, u + w + low, v + x + low, u - w, v - x, u - w + low, v - x, v - x + low, u - w + low]))
		solid_faces(solid)


## One length of the turf beside the slabs, from a to b, each [its inner edge, its outer edge, the way out]: a low bolster that
## hangs a hand over the stones.
func _turf(k, a: Array, b: Array, hand: float, ua: float, ub: float, d: int) -> void:
	var first: int = k._p.size()
	for e: Array in [[a, ua], [b, ub]]:
		var inner: Vector3 = e[0][0]
		var edge: Vector3 = e[0][1]
		var out: Vector3 = e[0][2]
		var lush := 0.5 + 0.5 * sin(e[1] * 0.17 + d * 1.7 + hand) * cos(e[1] * 0.061 - hand)
		var green := Color("8bad4a").lerp(Color("648f42"), lush)
		var hang := 0.15 + 0.06 * sin(e[1] * 1.7 + hand) + 0.04 * sin(e[1] * 4.1)
		k.point(inner + Vector3.DOWN * 0.03, (Vector3.UP - out * 0.5).normalized(), green.darkened(0.22), 0, 0.0)
		k.point(inner.lerp(edge, 0.55) * Vector3(1, 0, 1) + Vector3.UP * (edge.y + 0.055), Vector3.UP, green.lightened(0.07), 0, 0.0)
		k.point(edge + out * 0.025 + Vector3.UP * 0.005, (Vector3.UP + out).normalized(), green, 0, 0.0)
		k.point(edge + out * 0.055 + Vector3.DOWN * hang, (out + Vector3.UP * 0.3).normalized(), green.darkened(0.30), 0, 0.0)
	for q in 3:
		var c := first + q
		k._tri.append_array(PackedInt32Array([c, c + 1, c + 4, c + 1, c + 5, c + 4]) if hand > 0.0 else PackedInt32Array([c, c + 4, c + 1, c + 1, c + 4, c + 5]))


## The round at the top: a pool where the last flume ends, a paved ring, benches that look out over it all.
func _head(k) -> void:
	var c := Vector3(T.hub.x, top, T.hub.y)
	var prof := PackedVector2Array([Vector2(PLAZA_R + 0.7, -6.4), Vector2(PLAZA_R + 0.12, 0.0), Vector2(PLAZA_R + 0.12, 0.34), Vector2(PLAZA_R - 0.44, 0.34), Vector2(PLAZA_R - 0.46, 0.02)])
	k.lathe(c, prof, F.SLATE_STONE, 48, F.FIELD_STONE)
	var n := 48
	for i in n:
		var a: Vector3 = k.radial(TAU * i / n)
		var b: Vector3 = k.radial(TAU * (i + 1) / n)
		k.face(c + a * (PLAZA_R - 0.4), c + b * (PLAZA_R - 0.4), c + b * 5.6, c + a * 5.6, Color("cbbba4"), F.PAVING)
		k.face(c + a * 5.7 + Vector3.UP * 0.62, c + b * 5.7 + Vector3.UP * 0.62, c + b * 5.05 + Vector3.UP * 0.62, c + a * 5.05 + Vector3.UP * 0.62, F.SLATE_STONE.lightened(0.14), F.WORN)
		k.face(c + a * 5.7, c + b * 5.7, c + b * 5.7 + Vector3.UP * 0.62, c + a * 5.7 + Vector3.UP * 0.62, F.SLATE_STONE, F.WORN)
		k.face(c + b * 5.05 - Vector3.UP * 0.3, c + a * 5.05 - Vector3.UP * 0.3, c + a * 5.05 + Vector3.UP * 0.62, c + b * 5.05 + Vector3.UP * 0.62, F.SLATE_STONE.darkened(0.25), F.WORN)
	# a bed of turf round the old tree on the south side
	var g := c + Vector3(0, 0, 9.0)
	k.lathe(g, PackedVector2Array([Vector2(1.95, -0.1), Vector2(1.9, 0.34), Vector2(1.62, 0.36)]), F.SLATE_STONE.lightened(0.1), 18, F.WORN)
	k.lathe(g, PackedVector2Array([Vector2(1.64, 0.30), Vector2(1.0, 0.44), Vector2(0.01, 0.50)]), Color("8fb04c"), 18)
	for i in 9:
		k.flowers(g + k.radial(i * 2.4) * (0.9 + 0.5 * (i % 3) / 2.0) + Vector3.UP * 0.38, 0.55, i, Color("a58ee0") if i % 2 else F.CREAM)
	# the last flume pours into a runnel in the paving that ends in the pool
	var e := Vector3(7.0, 0, -7.5)
	var d0 := e.normalized()
	var across := Vector3.UP.cross(d0)
	k.block(c + e + Vector3.UP * 0.20, Vector3(1.5, 0.46, 1.5), F.SLATE_STONE, Basis(Vector3.UP, atan2(d0.x, d0.z)), F.FIELD_STONE)
	for s in [-1.0, 1.0]:
		k.beam(c + d0 * 9.7 + across * s * 0.36 + Vector3.UP * 0.10, c + d0 * 5.6 + across * s * 0.36 + Vector3.UP * 0.10, 0.20, F.SLATE_STONE.lightened(0.1), F.WORN)
	k.face(c + d0 * 9.6 + across * 0.3 + Vector3.UP * 0.12, c + d0 * 9.6 - across * 0.3 + Vector3.UP * 0.12, c + d0 * 5.3 - across * 0.3 + Vector3.UP * 0.12, c + d0 * 5.3 + across * 0.3 + Vector3.UP * 0.12, Color("a8e4ea"), k.SPRAY, 0.0, 1.0)
	k.face(c + e + across * 0.42 + Vector3.UP * 1.20, c + e - across * 0.42 + Vector3.UP * 1.20, c + e - d0 * 0.55 - across * 0.36 + Vector3.UP * 0.42, c + e - d0 * 0.55 + across * 0.36 + Vector3.UP * 0.42, Color("c4eef0"), k.SPRAY, 0.0, 1.0)
	# a stone lily in the pool, its cup brimming
	k.lathe(c, PackedVector2Array([Vector2(0.55, -0.4), Vector2(0.30, 0.5), Vector2(0.26, 1.15), Vector2(0.95, 1.62), Vector2(1.02, 1.72), Vector2(0.88, 1.70), Vector2(0.01, 1.60)]), F.SLATE_STONE.lightened(0.1), 16, F.WORN)
	for i in 8:
		var d: Vector3 = k.radial(TAU * i / 8.0)
		k.face(c + d * 1.02 + Vector3.UP * 1.69 - d.cross(Vector3.UP) * 0.10, c + d * 1.02 + Vector3.UP * 1.69 + d.cross(Vector3.UP) * 0.10,
			c + d * 1.32 + Vector3.UP * 0.5 + d.cross(Vector3.UP) * 0.07, c + d * 1.32 + Vector3.UP * 0.5 - d.cross(Vector3.UP) * 0.07, Color("a8e4ea"), k.SPRAY, 0.0, 1.0)
	for a in [0.75, 1.75, 2.55, -2.35]:
		var d: Vector3 = k.radial(a)
		F.bench(k, c + d * (PLAZA_R - 2.0), a + PI, 2.0)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		F.path_lamp(k, c + k.radial(a) * (PLAZA_R - 0.9), 1.0)


func _house() -> Vector3:
	return spot("sluice_house") + Vector3.UP * 0.55


func _places(k) -> void:
	# the sluice keeper's house on its own shelf between the stair and the wheels
	var h := _house()
	F.hut(k, h, PI, Vector3(6.4, 2.7, 4.8), F.THATCH, false, 5.0)
	k.block(h + Vector3(0, -2.42, -3.9), Vector3(8.4, 5.0, 3.6), F.SLATE_STONE, Basis(), F.FIELD_STONE)
	F.bench(k, h + Vector3(1.6, 0.08, -3.1), PI, 1.7)
	F.steps(k, h + Vector3(4.2, 0.08, -3.9), PI * 0.5, 1.6, 4)
	for i in 3:
		k.pot(h + Vector3(-1.1 - 0.62 * i, 0.08, -2.9), 0.9, 3 + i, Color("b18bd8") if i % 2 else F.CREAM)
	# a rack with the keeper's tools, straw hats and a coil of rope
	k.beam(h + Vector3(-3.7, 0.08, -3.4), h + Vector3(-3.7, 1.9, -3.4), 0.09, F.OAK, F.WOOD)
	k.beam(h + Vector3(-3.7, 0.08, -4.9), h + Vector3(-3.7, 1.9, -4.9), 0.09, F.OAK, F.WOOD)
	k.beam(h + Vector3(-3.7, 1.75, -3.3), h + Vector3(-3.7, 1.75, -5.0), 0.08, F.OAK, F.WOOD)
	for i in 3:
		k.lathe(h + Vector3(-3.62, 1.42, -3.7 - 0.45 * i), PackedVector2Array([Vector2(0.25, 0), Vector2(0.12, 0.05), Vector2(0.09, 0.14), Vector2(0.01, 0.17)]), F.THATCH.lightened(0.1), 12, 0, Basis(Vector3.FORWARD, -PI * 0.5))
	# the tea bench under a red parasol, on a lawn over the western paddies
	var t := spot("tea_bench")
	t.y = _deck(t.x, t.z) + 0.05
	k.lathe(t - Vector3.UP * 3.0, PackedVector2Array([Vector2(4.6, -1.0), Vector2(4.3, 2.96), Vector2(4.0, 3.06), Vector2(0.01, 3.08)]), F.SLATE_STONE, 24, F.FIELD_STONE)
	k.lathe(t, PackedVector2Array([Vector2(4.1, 0.05), Vector2(3.9, 0.12), Vector2(0.01, 0.13)]), Color("8fb04c"), 24)
	t.y += 0.13
	F.parasol(k, t, 2.0, 2.6)
	F.bench(k, t + Vector3(0.2, 0, -1.15), PI, 2.1, F.RED)
	F.bench(k, t + Vector3(-1.5, 0, 0.5), PI * 0.62, 1.7, F.RED)
	k.block(t + Vector3(1.35, 0.30, 0.35), Vector3(0.75, 0.06, 0.55), F.DARK_OAK, Basis(Vector3.UP, 0.3), F.WOOD)
	k.block(t + Vector3(1.35, 0.14, 0.35), Vector3(0.6, 0.28, 0.4), F.OAK, Basis(Vector3.UP, 0.3), F.WOOD)
	k.lathe(t + Vector3(1.25, 0.33, 0.3), PackedVector2Array([Vector2(0.02, 0), Vector2(0.13, 0.03), Vector2(0.14, 0.13), Vector2(0.07, 0.20), Vector2(0.02, 0.22)]), F.IRON, 12, k.BRASS)
	for i in 2:
		k.lathe(t + Vector3(1.46 + 0.05 * i, 0.33, 0.22 + 0.2 * i), PackedVector2Array([Vector2(0.03, 0), Vector2(0.05, 0.07), Vector2(0.04, 0.07), Vector2(0.01, 0.02)]), F.CREAM, 10)
	# a sluice at each course: a frame over the channel beside the stair, a board in it
	for q in gates.size():
		_sluice(k, q)
	for i in ISLES.size():
		var at := Vector3(ISLES[i][0], 0, ISLES[i][1])
		at.y = _deck(at.x, at.z) + 0.2
		k.lathe(at, PackedVector2Array([Vector2(2.7, -2.6), Vector2(2.45, -0.1), Vector2(2.3, 0.02)]), F.SLATE_STONE, 16, F.FIELD_STONE)
		k.lathe(at, PackedVector2Array([Vector2(2.42, -0.04), Vector2(1.6, 0.20), Vector2(0.01, 0.34)]), Color("8fb04c"), 16)
		for q in 5:
			k.flowers(at + k.radial(q * 2.4 + i) * (1.1 + 0.4 * (q % 3)) + Vector3.UP * 0.16, 0.6, q + i, Color("a58ee0") if q % 2 else F.CREAM)
	# finger post by the road
	var p := on_ground(-881.5, -259.0)
	F.signpost(k, p, [0.0, PI * 0.5, -PI * 0.5])
	# egrets' stakes and a scarecrow for company
	for at in [Vector2(-935, 20), Vector2(-820, 118)]:
		var y: float = _deck(at.x, at.y)
		_scarecrow(k, Vector3(at.x, y, at.y), at.x * 0.3)


## The platform beside the stair with the sluice's frame; the hand wheel itself is a node, so it can turn.
func _sluice(k, q: int) -> void:
	var p: Vector3 = gates[q]
	var c := p + Vector3(WIDE * 0.5 + 1.9, 0, 0)
	k.block(c - Vector3.UP * 2.3, Vector3(3.6, 4.6, 4.2), F.SLATE_STONE, Basis(), F.FIELD_STONE)
	k.block(c + Vector3.UP * 0.02, Vector3(3.7, 0.12, 4.3), F.SLATE_STONE.lightened(0.12), Basis(), F.WORN)
	for s in [-1.0, 1.0]:
		k.beam(c + Vector3(1.2, 0, s * 0.95), c + Vector3(1.2, 2.5, s * 0.95), 0.20, F.OAK, F.WOOD)
	k.beam(c + Vector3(1.2, 2.45, -1.25), c + Vector3(1.2, 2.45, 1.25), 0.22, F.OAK, F.WOOD)
	k.beam(c + Vector3(1.2, 1.3, -0.95), c + Vector3(1.2, 1.3, 0.95), 0.14, F.OAK, F.WOOD)
	k.block(c + Vector3(1.22, 0.7, 0), Vector3(0.10, 1.2, 1.66), F.PALE_WOOD, Basis(), F.WOOD)
	k.lathe(c + Vector3(1.2, 1.3, 0), PackedVector2Array([Vector2(0.05, 0), Vector2(0.05, 1.5)]), F.IRON, 8, k.BRASS)
	# as many brass studs as the course's number, counted from the foot
	for i in q + 1:
		k.bead(c + Vector3(1.08, 2.45, -0.34 * q * 0.5 + 0.34 * i), 0.07, 0.07, Color("dfa855"), k.BRASS)


func _scarecrow(k, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	k.beam(at - Vector3.UP * 0.4, at + Vector3.UP * 1.85, 0.07, F.OAK, F.WOOD)
	k.beam(at + b * Vector3(-0.72, 1.36, 0), at + b * Vector3(0.72, 1.36, 0), 0.055, F.OAK, F.WOOD)
	k.lathe(at + Vector3.UP * 0.72, PackedVector2Array([Vector2(0.34, 0), Vector2(0.22, 0.42), Vector2(0.26, 0.72), Vector2(0.05, 0.80)]), F.INDIGO, 10)
	for s in [-1.0, 1.0]:
		k.beam(at + b * Vector3(s * 0.18, 1.37, 0), at + b * Vector3(s * 0.66, 1.33, 0), 0.19, F.INDIGO.lightened(0.05))
	k.bead(at + Vector3.UP * 1.72, 0.17, 0.19, WHEAT)
	k.lathe(at + Vector3.UP * 1.80, PackedVector2Array([Vector2(0.40, 0), Vector2(0.18, 0.09), Vector2(0.03, 0.25)]), F.THATCH, 12)
	k.banner(at + b * Vector3(0.55, 1.34, 0.04), 0.3, 0.5, F.RED, yaw)


func _lamps(k) -> void:
	for i in range(8, _stair.size() - 6, 15):
		var s := 1.0 if (i / 15) % 2 else -1.0
		F.path_lamp(k, _stair[i] + Vector3(s * (WIDE * 0.5 + 0.17), 0.24, 0), 0.95)


## Rice and irises as plants, in rows along the banks, near her only.
func _plant() -> void:
	var rice = Kit.new()
	for i in 7:
		var d: Vector3 = rice.radial(i * 2.4)
		F.blade(rice, Vector3.ZERO, d * (0.12 + 0.05 * (i % 3)) + Vector3.UP * (0.50 + 0.09 * sin(i * 3.0)), 0.026, Color("a9c84e") if i % 2 else Color("8db544"), d)
	var iris = Kit.new()
	for i in 5:
		var d: Vector3 = iris.radial(i * 2.4)
		F.blade(iris, Vector3.ZERO, d * 0.13 + Vector3.UP * (0.58 + 0.10 * sin(i * 2.0)), 0.036, Color("4f8f63"), d)
	for i in 2:
		var c: Vector3 = Vector3(0.07 - 0.13 * i, 0.66 - 0.10 * i, 0.03 * i)
		F.blade(iris, c * Vector3(0.4, 0, 0.4), c * Vector3(0.6, 1, 0.6), 0.008, Color("4f8f63"))
		for j in 3:
			var d: Vector3 = iris.radial(j * TAU / 3.0 + i)
			F.petal(iris, c, c + d * 0.15 - Vector3.UP * 0.05, 0.12, Color("8f78d2") if i else Color("a58ee0"))
			F.petal(iris, c, c + d * 0.05 + Vector3.UP * 0.13, 0.07, Color("b9a6ec"), d)
	var a := PackedFloat32Array()
	var b := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var gap := 1.15 if not low else 1.9
	for level: int in plan:
		var y: float = level * T.S - 0.10
		# rows at even distances from the hill's middle, as the shader draws them
		var r := 14.0
		while r < 245.0:
			r += gap
			var turns := int(TAU * r / (gap * 0.82))
			var step := TAU / turns
			var q := rng.randf()
			while q < turns:
				var ang := q * step
				var x: float = T.hub.x + cos(ang) * r
				var z: float = T.hub.y + sin(ang) * r
				var t: float = T.t_at(x, z)
				var over: float = t - level * T.S
				if over < 0.0 or over >= T.S:
					q += maxf(1.0, absf(over) * 0.35 / (step * r))   # this row is elsewhere on the hill: skip ahead
					continue
				q += 1.0
				if over < 0.42 or over > T.S - 0.30 or T.w_at(x, z) < 0.6:
					continue
				var crop := crop_at(x, z)
				if crop != 1 and crop != 2 and crop != 3 or absf(x - _stair_at(z).x) < 3.0 and z < STAIR_B.y or _off_dam(x, z) < DAM + 0.95:
					continue
				if crop == 2 and rng.randf() < 0.35:
					continue
				var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.25)), Vector3(x + rng.randf_range(-0.1, 0.1), y, z + rng.randf_range(-0.1, 0.1)))
				(b if crop == 2 else a).append_array(row_of(xf))
	var o := {"to": 58.0 if not low else 34.0, "cell": 44.0, "shadow": false}
	sow("rice", rice.build(), a, o)
	sow("iris", iris.build(), b, o)
	# grass and flowers on the banks
	var grass = Kit.new()
	for i in 7:
		var d: Vector3 = grass.radial(i * 2.4)
		F.blade(grass, d * 0.07 * (i % 3), d * (0.16 + 0.03 * (i % 4)) + Vector3.UP * (0.26 + 0.07 * sin(i * 3.0)), 0.023, Color("97b84a") if i % 2 else Color("769c40"), d)
	var bloom = Kit.new()
	for i in 4:
		var d: Vector3 = bloom.radial(i * 2.4)
		F.blade(bloom, Vector3.ZERO, d * 0.12 + Vector3.UP * 0.30, 0.024, Color("769c40"), d)
	for i in 3:
		var d: Vector3 = bloom.radial(i * 2.1 + 0.4)
		var c: Vector3 = d * 0.10 + Vector3.UP * (0.42 - 0.05 * i)
		F.blade(bloom, d * 0.02, c - d * 0.02, 0.007, Color("769c40"))
		for j in 4:
			F.petal(bloom, c, c + bloom.radial(j * TAU / 4.0 + i) * 0.085 + Vector3.UP * 0.045, 0.075, Color("f6ecff"))
	var ga := PackedFloat32Array()
	var ba := PackedFloat32Array()
	for q: Array in T.rims(0.62 if not low else 1.3):
		var p: Vector3 = q[0]
		if absf(p.x - _stair_at(p.z).x) < 2.1 and p.z < STAIR_B.y or _off_dam(p.x, p.z) < DAM + 0.95:
			continue
		var n: Vector3 = q[1]
		var side := Vector3.UP.cross(n)
		var at := p - n * rng.randf_range(0.02, 0.62) + side * rng.randf_range(-0.3, 0.3) + Vector3.UP * (T.BRIM - 0.03)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5)), at)
		var some := sin(p.x * 0.071 + q[2]) + sin(p.z * 0.083 - q[2] * 2.0)
		(ba if some > 0.7 and rng.randf() < 0.5 else ga).append_array(row_of(xf))
	for d in _dams.size():                                     # and on the dams' turf
		var deck: PackedVector3Array = _dams[d]
		var hands := _hands(deck)
		for i in deck.size() * (3 if not low else 1):
			var u := rng.randf() * (deck.size() - 1.001)
			var hand := 1.0 if i % 2 else -1.0
			var at := deck[int(u)].lerp(deck[int(u) + 1], u - int(u)) + hands[int(u)] * hand * rng.randf_range(_hem(u, d, hand) + 0.03, 1.02)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.45, 0.95)), at + Vector3.UP * 0.01)
			(ba if rng.randf() < 0.06 else ga).append_array(row_of(xf))
	var near_only := {"to": 46.0 if not low else 26.0, "cell": 40.0, "shadow": false}
	sow("bank grass", grass.build(), ga, near_only)
	sow("bank flowers", bloom.build(), ba, near_only)


# ---- alive -----------------------------------------------------------------------------------------------------------
func wake() -> void:
	if T == null:
		return
	var far_one := root.get_node_or_null("terraces far")
	if far_one:
		far_one.visibility_range_begin = 0.0
		far_one.visible = false
	solid_cylinder(Vector3(T.hub.x, top - 6.0, T.hub.y), PLAZA_R + 0.1, 6.02)
	pool(T.hub.x, T.hub.y, 5.12, top + 0.40)
	for q in gates.size():
		var c: Vector3 = gates[q] + Vector3(WIDE * 0.5 + 1.9, 0, 0)
		solid_box(Transform3D(Basis(), c - Vector3.UP * 2.25), Vector3(3.7, 4.66, 4.3))
		var w := MeshInstance3D.new()
		w.mesh = _hand_wheel()
		w.material_override = _finish("paint")
		w.position = c + Vector3(1.02, 1.3, 0)
		w.visibility_range_end = 120.0
		near_root.add_child(w)
		_hand.append([w, 0.0, 0.0])
		hotspot(c + Vector3(0.4, 0.6, 0), 2.6, "regions.sky_stair.turn", turn_sluice.bind(q))
	for isle: Array in ISLES:
		solid_cylinder(Vector3(isle[0], _deck(isle[0], isle[1]) - 1.0, isle[1]), 2.3, 1.42)
	var t := spot("tea_bench")
	t.y = _deck(t.x, t.z)
	solid_cylinder(t - Vector3.UP, 4.0, 1.18)
	solid_cylinder(t, 0.10, 2.6)
	var h := _house()
	solid_box(Transform3D(Basis(), h + Vector3(0, 1.67, 0)), Vector3(6.4, 3.3, 4.8))
	solid_roof(h + Vector3(0, 3.07, 0), Basis(), 3.2, 2.4)
	solid_box(Transform3D(Basis(), h + Vector3(0, -2.4, -1.6)), Vector3(8.4, 4.97, 8.2))
	guests("cranes", PackedVector2Array([Vector2(-948, -22), Vector2(-925, 34), Vector2(-990, 78), Vector2(-905, 130), Vector2(-792, 104), Vector2(-760, 48), Vector2(-812, 20), Vector2(-930, -78)]), 5.5, 19.0)
	guests("dragonflies", PackedVector2Array([Vector2(-890, -84), Vector2(-864, -30), Vector2(-888, 20), Vector2(-958, -52), Vector2(-930, 90)]), 8.0, 18.0)
	guests("frogs", PackedVector2Array([Vector2(-886, -96), Vector2(-866, -50), Vector2(-954, -66), Vector2(-868, 40)]), 17.5, 6.0)
	guests("glowmoths", PackedVector2Array([Vector2(-894, -76), Vector2(-882, -6), Vector2(-966, -50), Vector2(-860, 96)]), 19.0, 4.5)


func _hand_wheel() -> ArrayMesh:
	var k = Kit.new()
	var turned := Basis(Vector3.BACK, PI * 0.5)
	k.hoop(Vector3.ZERO, 0.46, 0.035, F.RED, turned, 20, 0)
	k.bead(Vector3.ZERO, 0.10, 0.08, Color("dfa855"), k.BRASS)
	for i in 6:
		var a := TAU * i / 6.0
		k.beam(Vector3.ZERO, Vector3(0, cos(a), sin(a)) * 0.60, 0.035, F.OAK)
		k.bead(Vector3(-0.02, cos(a) * 0.61, sin(a) * 0.61), 0.045, 0.06, F.PALE_WOOD)
	return k.build()


func sleep() -> void:
	_hand.clear()
	var far_one := root.get_node_or_null("terraces far")
	if far_one:
		far_one.visible = true


func begin() -> void:
	for q in COURSES:
		want[q] = 1.0 if course_full(q) else 0.0
		fill[q] = want[q]
	if paddy:
		paddy.set_shader_parameter("full", fill)


## state().turned: how often each sluice has been turned since the beginning, kept as 0 or 1.
func turned() -> Array:
	var st := state()
	if not (st.get("turned") is Array) or st.turned.size() != COURSES:
		st["turned"] = [0, 0, 0, 0, 0]
	return st.turned


func course_full(q: int) -> bool:
	if bool(state().get("done", false)):
		return true
	var t := turned()
	var full := true
	for i in range(maxi(0, q - 1), mini(COURSES - 1, q + 1) + 1):
		if START[i] != (int(t[i]) == 1):
			full = not full
	return full


func turn_sluice(q: int) -> void:
	if q < _hand.size():
		_hand[q][2] += TAU * 1.5
	var a = G.sys("audio")
	if a:
		a.sfx("hit_wood", {"pos": gates[q], "vol": 0.5, "pitch": 0.7})
		a.sfx("splash", {"pos": gates[q], "vol": 0.8, "delay": 0.35})
	if bool(state().get("done", false)):
		var ui = G.sys("ui")
		if ui:
			ui.toast(G.t("regions.sky_stair.brim"))
		return
	var t := turned()
	t[q] = 1 - int(t[q])
	var all := true
	for i in COURSES:
		var now := course_full(i)
		want[i] = 1.0 if now else 0.0
		all = all and now
	if all:
		done()
		say("done")
	else:
		var ui = G.sys("ui")
		if ui:
			var n := 0
			for i in COURSES:
				n += int(want[i])
			ui.toast(G.t("regions.sky_stair.some", {"n": n, "all": COURSES}))


func drift(dt: float) -> void:
	if _wheels == null:
		if not far_ready or T == null:
			return
		_wheels = MultiMeshInstance3D.new()
		_wheels.name = "wheels"
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _wheel_mesh()
		mm.instance_count = _axles.size()
		_wheels.multimesh = mm
		_wheels.material_override = _finish("paint")
		root.add_child(_wheels)
		draws += 1
	_turn += dt
	for i in _axles.size():
		var r: float = _axles[i][1]
		var a := _turn * float(_axles[i][2])
		_wheels.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, a).scaled(Vector3(r, r, r)), _axles[i][0]))
	_star_t -= dt
	if _star_t <= 0.0:
		_star_t = 1.0
		var sky = G.sys("sky")
		if sky:
			var w: Dictionary = sky.weather
			_star.w = clampf(float(w.night) + float(w.get("dusk", 0.0)) * 0.5, 0.0, 1.0) * (1.0 - float(w.get("overcast", 0.0)))
			paddy.set_shader_parameter("star", _star)
	var moving := false
	for q in COURSES:
		if fill[q] != want[q]:
			fill[q] = move_toward(fill[q], want[q], dt * 0.55)
			moving = true
	if moving:
		paddy.set_shader_parameter("full", fill)


func tick(dt: float, at: Vector3) -> void:
	for h in _hand:
		if h[1] != h[2]:
			h[1] = move_toward(h[1], h[2], dt * 5.0)
			h[0].rotation.x = h[1]
	# rings where she wades
	var on: float = T.floor_at(at.x, at.z)
	var wet := absf(at.y - on) < 0.5
	var stir := 0.0
	if _last != Vector3.INF and wet:
		stir = clampf(Vector2(at.x - _last.x, at.z - _last.z).length() / maxf(dt, 0.001) / 4.0, 0.0, 1.0)
	_last = at
	var k := move_toward(_her_k, stir, dt * 1.6)
	if k > 0.0 or _her_k > 0.0:
		paddy.set_shader_parameter("her", Vector4(at.x, on, at.z, k))
	_her_k = k
	# a save made on the hill puts her back before its solids stand: lift her out of the plain hill below
	_lift_t -= dt
	if _lift_t <= 0.0 and _shapes.is_empty():
		_lift_t = 0.5
		var P = G.sys("player")
		if P and on > -1e8 and at.y < on - 0.8 and P.has_method("teleport"):
			P.teleport(Vector3(at.x, on + 0.05, at.z))
