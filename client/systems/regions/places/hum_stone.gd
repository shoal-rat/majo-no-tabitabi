extends "res://systems/regions/wayside.gd"
## A standing stone with a hole through it. Every so often the wind hums a line of a tune in it; a gust sent through the
## hole makes it sing out, and the notes cut round the hole light up one by one. Four stones, four lines. When all have
## sung, each of them knows the whole tune. Through the hole one looks at something worth looking at.
## Learnt from Mên-an-Tol in Cornwall and the Blowing Stone of Kingston Lisle.

const Song := preload("res://systems/audio/stone_song.gd")
const MID := 1.46                               # the hole's height (m)
const HOLE := 0.33
# its outline: [direction (degrees), how far that side lies from the hole (m)], for each of the four
const SIDES := [
	[[-4, 0.72], [48, 0.88], [96, 0.92], [146, 1.02], [183, 0.98], [222, 1.34], [270, 1.74], [322, 1.10]],
	[[2, 0.96], [40, 0.98], [82, 0.86], [128, 0.80], [176, 0.72], [216, 1.12], [270, 1.74], [318, 1.36]],
	[[-6, 0.80], [62, 1.06], [112, 0.84], [160, 0.86], [190, 0.90], [226, 1.24], [270, 1.74], [316, 1.18]],
	[[4, 0.88], [36, 0.90], [88, 1.10], [134, 0.90], [178, 0.80], [220, 1.18], [270, 1.74], [324, 1.24]],
]
const REACH := 15.0                             # m a gust carries

var b := Basis()                                # +z looks out through the hole
var hole := Vector3.ZERO
var _ink: ShaderMaterial
var _song := -1.0                               # s into the line that is being sung
var _line := 0
var _whole := false
var _first := false
var _hum := 6.0


func make_materials() -> void:
	_ink = ShaderMaterial.new()
	_ink.shader = preload("res://render/stone_song.gdshader")


func plant() -> void:
	super()
	b = F.basis(float(row.get("yaw", 0.0)))
	hole = foot + U_ * MID


func _rim(a: float) -> float:
	var s := 0.0
	for q: Array in SIDES[k_]:
		s += pow(maxf(0.0, cos(a - deg_to_rad(float(q[0])))) / float(q[1]), 13.0)
	return pow(s, -1.0 / 13.0) + 0.012 * sin(a * 7.0 + 2.0 * k_)


func _inner(a: float) -> float:
	return HOLE * (1.0 + 0.045 * sin(a * 3.0 + k_))


func _thick(a: float) -> float:
	return 0.225 + 0.028 * sin(a * 3.0 + 1.0 + k_) + 0.085 * maxf(0.0, -sin(a))


## The stone's skin over angle a at r from the hole's middle: how far out along z.
func _skin(a: float, r: float) -> float:
	var u := clampf((r - _inner(a)) / (_rim(a) - _inner(a)), 0.0, 1.0)
	var cx := pow(absf(2.0 * u - 1.0), 1.0 / 0.72)
	return _thick(a) * pow(sqrt(maxf(0.0, 1.0 - cx * cx)), 0.62)


func far() -> void:
	plant()
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + k_
	var k = part("stone", {"to": 620.0, "finish": stone()})
	var na := 46
	var ns := 16
	var pts := PackedVector3Array()
	for i in na:
		var a := TAU * i / na
		var d := Vector3(cos(a), sin(a), 0)
		for q in ns:
			var s := TAU * q / ns
			var cx := cos(s)
			var sx := sin(s)
			var u := 0.5 + 0.5 * signf(cx) * pow(absf(cx), 0.72)
			var z := _thick(a) * signf(sx) * pow(absf(sx), 0.62)
			var r := lerpf(_inner(a), _rim(a), u)
			r += (0.020 * sin(a * 9.0 + s * 2.0 + k_) + 0.014 * sin(a * 17.0 - s * 3.0)) * smoothstep(0.1, 0.7, u)
			z *= 1.0 + 0.06 * sin(a * 7.0 + s * 3.0 + k_ * 2.0) * smoothstep(0.2, 0.6, u)
			pts.append(d * r + Vector3(0, 0, z))
	var base := Color(["a39b90", "9c9a96", "a79c8c", "9a9690"][k_])
	var f: int = k._p.size()
	for i in na:
		var a := TAU * i / na
		for q in ns:
			var p := pts[i * ns + q]
			var along := pts[((i + 1) % na) * ns + q] - pts[((i + na - 1) % na) * ns + q]
			var round_ := pts[i * ns + (q + 1) % ns] - pts[i * ns + (q + ns - 1) % ns]
			var n := along.cross(round_).normalized()
			var mid := Vector3(cos(a), sin(a), 0) * (_inner(a) + _rim(a)) * 0.5
			if n.dot(p - mid) < 0.0:
				n = -n
			var worn := 1.0 - smoothstep(_inner(a) - 0.02, _inner(a) + 0.09 + 0.05 * sin(a * 2.0 + 1.0), Vector2(p.x, p.y).length())      # polished where hands and wind have passed
			var c := base.lerp(Color("bdb5a9"), worn * 0.6)
			c.a = 1.0 - 0.8 * worn
			k.point(hole + b * p, b * n, c, 0, 0.0)
	for i in na:
		for q in ns:
			var i0 := i * ns + q
			var i1 := ((i + 1) % na) * ns + q
			var i2 := ((i + 1) % na) * ns + (q + 1) % ns
			var i3 := i * ns + (q + 1) % ns
			k._tri.append_array(PackedInt32Array([f + i0, f + i1, f + i2, f + i0, f + i2, f + i3]) if _flip(pts, i0, i1, i2, i) else PackedInt32Array([f + i0, f + i2, f + i1, f + i0, f + i3, f + i2]))
	for i in 9:                                              # packing stones round its foot
		var a := TAU * i / 9.0 + rng.randf() * 0.3
		var p := foot + b * Vector3(cos(a) * 1.02, 0, sin(a) * 0.55)
		p.y = ground(p.x, p.z) + 0.03
		F.crag(k, p, Vector3(0.30, 0.17, 0.24) * rng.randf_range(0.7, 1.25), rng.randf() * TAU, base.darkened(rng.randf_range(0.0, 0.10)), 60 + i + k_ * 11, -1000.0, 2)
	rise(k, 0)


## Whether the corners a, b, c run counter-clockwise as seen from inside the stone.
func _flip(pts: PackedVector3Array, i0: int, i1: int, i2: int, i: int) -> bool:
	var a := TAU * (i + 0.5) / 46.0
	var mid := Vector3(cos(a), sin(a), 0) * (_inner(a) + _rim(a)) * 0.5
	var n := (pts[i1] - pts[i0]).cross(pts[i2] - pts[i0])
	return n.dot((pts[i0] + pts[i1] + pts[i2]) / 3.0 - mid) < 0.0


func near() -> void:
	plant()
	var at := Song.starts(k_)
	var over := at[at.size() - 1]
	var notes: Array = Song.LINES[k_]
	var k = part("notes", {"to": 70.0, "finish": _ink, "shadow": false})
	var groove = part("groove", {"to": 60.0, "shadow": false})
	for side in [1.0, -1.0]:
		var line := PackedVector3Array()
		for j in notes.size():
			var t := (at[j] + at[j + 1]) * 0.5 / over
			var a := lerpf(PI + 0.25, -0.25, t) if side > 0.0 else lerpf(-0.25, PI + 0.25, t)       # left to right from either side
			var r := 0.465 + 0.0150 * float(notes[j][0])
			var p := Vector3(cos(a) * r, sin(a) * r, side * (_skin(a, r) + 0.006))
			var size := 0.030 + 0.011 * float(notes[j][1])
			_dot(k, p, side, size, float(j), Color("a9d6de"))
			_dot(groove, p - Vector3(0, 0, side * 0.004), side, size * 1.45, 0.0, Color("4d4a55"))
			for h in 5 if j < notes.size() - 1 else 1:
				var t1 := lerpf(t, (at[mini(j + 1, notes.size() - 1)] + at[mini(j + 2, notes.size())]) * 0.5 / over, h / 5.0)
				var a1 := lerpf(PI + 0.25, -0.25, t1) if side > 0.0 else lerpf(-0.25, PI + 0.25, t1)
				var r1 := 0.465 + 0.0150 * lerpf(float(notes[j][0]), float(notes[mini(j + 1, notes.size() - 1)][0]), smoothstep(0.0, 1.0, h / 5.0))
				line.append(hole + b * Vector3(cos(a1) * r1, sin(a1) * r1, side * (_skin(a1, r1) - 0.004)))
		groove.cord(line, 0.012, Color("55515c"), 0, 5)
		for i in k_ + 1:                                     # which line of the tune it is
			var x := (i - k_ * 0.5) * 0.105
			var a2 := atan2(-0.66, x)
			_dot(groove, Vector3(x, -0.66, side * (_skin(a2, Vector2(x, 0.66).length()) + 0.004)), side, 0.026, 0.0, Color("4d4a55"))
	k = part("green", {"to": 120.0, "shadow": false})
	var rng := RandomNumberGenerator.new()
	rng.seed = 540 + k_
	for i in 9:                                              # a few clumps against its foot
		var a := rng.randf_range(0.0, TAU)
		var p := foot + b * Vector3(cos(a) * rng.randf_range(1.15, 1.45), 0, sin(a) * rng.randf_range(0.75, 1.0))
		p.y = ground(p.x, p.z) - 0.02
		k.flowers(p, rng.randf_range(0.42, 0.62), i + k_ * 5, Color(["e9d2ff", "bcdcff", "ffe49a", "ffc6d2"][k_]))


func _dot(k, p: Vector3, side: float, size: float, note: float, col: Color) -> void:
	var n := b * Vector3(0, 0, side)
	var f: int = k._p.size()
	k.point(hole + b * p + n * 0.006, n, col, 0, note)
	for i in 12:
		var a := TAU * i / 12.0 * side
		k.point(hole + b * (p + Vector3(cos(a), sin(a), 0) * size), n, col, 0, note)
	for i in 12:
		k._tri.append_array(PackedInt32Array([f, f + 1 + (i + 1) % 12, f + 1 + i]))


func wake() -> void:
	for q: Array in [[-0.70, 1.35, 0.60, 2.5], [0.70, 1.35, 0.60, 2.5], [0.0, 0.42, 1.0, 1.25], [0.0, 2.15, 1.0, 0.55]]:       # open in the middle
		solid_box(Transform3D(b, foot + b * Vector3(q[0], q[1], 0)), Vector3(q[2], q[3], 0.44))
	hotspot(foot + U_ * 1.3, 2.3, "regions.hum_stone.listen", _listen, func(): return _song < 0.0)
	G.on("spell:cast", _cast)
	guests("songbirds", PackedVector2Array([Vector2(foot.x + 5.0, foot.z - 4.0)]), 6.0, 18.0)


func sleep() -> void:
	G.off("spell:cast", _cast)
	_song = -1.0


func begin() -> void:
	super()
	_song = -1.0
	_hum = 6.0
	_ink.set_shader_parameter("song", -1.0)
	_ink.set_shader_parameter("woken", 1.0 if bool(state().get("done", false)) else 0.0)


func _listen() -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("interact")
	if bool(state().get("done", false)):
		_sing()
		return
	_murmur()
	say("breath")


func _cast(e) -> void:
	var g: Dictionary = Shore.cast_of(e, "wind")
	if g.is_empty() or _song >= 0.0:
		return
	var from: Vector3 = g.from
	var dir: Vector2 = g.to
	var to := Vector2(hole.x - from.x, hole.z - from.z)
	var l := to.length()
	if l > REACH * (1.3 if g.big else 1.0) or absf(to.x * dir.y - to.y * dir.x) > 0.85 + 0.035 * l or (l > 1.3 and to.dot(dir) < 0.0):
		return
	if absf(Vector2(b.z.x, b.z.z).dot(dir)) < 0.55:          # it strikes the slab's edge
		sound("gust", hole, 0.5)
		say("beside")
		return
	_sing()


func _sing() -> void:
	_first = not bool(state().get("done", false))
	_whole = not _first and kin() == 4
	_begin_line(0 if _whole else k_)
	var fx = G.sys("fx")
	if fx:
		fx.ring(foot + U_ * 0.1, {"radius": 9.0, "color": Color("bfe9ff"), "dur": 1.6, "width": 0.12, "intensity": 0.55})


func _begin_line(line: int) -> void:
	_line = line
	_song = 0.0
	var at := Song.starts(line)
	while at.size() < 9:
		at.append(at[at.size() - 1] + 1.0)
	_ink.set_shader_parameter("starts", at)
	_ink.set_shader_parameter("choir", 0.0 if line == k_ else 1.0)
	sound("stone_song_%d" % (line + 1), hole)


## Under its breath, so that somebody passing looks round.
func _murmur() -> void:
	sound("stone_song_%d" % (k_ + 1), hole, 0.30)


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	if _song < 0.0:
		_hum -= dt
		if _hum <= 0.0:
			_hum = 21.0
			if not bool(state().get("done", false)) and her.distance_squared_to(hole) < 85.0 * 85.0:
				_murmur()
		return
	_song += dt
	_ink.set_shader_parameter("song", _song)
	if _song < Song.seconds(_line) + 0.35:
		return
	if _whole and _line < 3:
		_begin_line(_line + 1)
		return
	if _song < Song.seconds(_line) + 1.4:
		return
	_song = -1.0
	_hum = 30.0
	_ink.set_shader_parameter("song", -1.0)
	_ink.set_shader_parameter("woken", 1.0)
	if _first:
		_first = false
		finish("k%d" % k_)
