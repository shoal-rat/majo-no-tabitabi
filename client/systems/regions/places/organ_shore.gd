extends "res://systems/regions/place.gd"
## 低音岸, the Organ Shore: a cliff of black columns half a mile long, a causeway of their stumps before it, and in a bay of
## the cliff a hall where the sea blows five rows of stone pipes (docs/systems/regions.md). The swell plays a phrase; she
## stands on the islet and sends a gust to the pipes in the same order, or knocks at them. Three phrases make the first half
## of the tune the holed stones know (systems/audio/stone_song.gd); then every swell plays a line of it. East of the hall
## the columns stand out from an arch like the ribs of a fan, and the sea and her broom go through.
## Learnt from the Giant's Causeway, Staffa's cave, Svartifoss, the fan of columns at Yangnam and the Sea Organ of Zadar.

const F := Forms
const Columns := preload("res://systems/regions/columns.gd")
const Shore := preload("res://systems/regions/shore.gd")
const Steam := preload("res://systems/regions/steam.gd")
const SeaOrgan := preload("res://systems/audio/sea_organ.gd")
const U_ := Vector3.UP
const X0 := 1552.0
const X1 := 2208.0
const Z0 := -1040.0
const Z1 := -774.0
const WIDE := 2.2                               # m across a column
const RISER := 0.46                             # m from terrace to terrace: she steps up without a jump
const CREST := 24.0                             # m: higher ground than this is the plateau, not the causeway
const HALL := Vector2(1936.0, -903.0)           # the middle of the islet
const ISLET := 1.38                             # its height
# the five rows of pipes, low to high: which way from the islet (rad from the south, west positive), half their width, height
const ROWS := [[-1.86, 0.36, 21.0], [-0.95, 0.34, 17.0], [0.0, 0.32, 14.0], [0.93, 0.30, 11.4], [1.80, 0.28, 9.2]]
const RING := [19.4, 23.8]                      # m from the islet at which they stand
const PHRASES := [[2, 3, 4], [4, 3, 2, 1], [1, 2, 3, 2, 1, 0]]      # which rows, in order
const BEAT := 1.05                              # s between two notes of the sea's
const SWELL := [9.0, 13.0]                      # s between two swells
const TIDE := Vector2(1700.0, -990.5)           # the steps that ring under her feet: eight broad ones down into the water
const TIDE_ROWS := 8
const TIDE_FIRST := 516                         # the first of them, counted in rows of the honeycomb from z = 0
const FAN := [[21.0, 31.0, 2.3], [31.0, 47.0, 2.7], [47.0, 72.0, 3.3], [72.0, 118.0, 4.1]]
const STACKS := [[1822.0, -1012.0, 9.0, 47.0], [1841.0, -1021.0, 5.0, 23.0], [1668.0, -1019.0, 7.6, 34.0], [2002.0, -986.0, 8.0, 40.0], [2017.0, -979.0, 4.6, 20.0], [2152.0, -1004.0, 6.6, 29.0]]   # x, z, radius, height: what the sea has left standing
const CLIFF := 1                                # the meshes a column can belong to: the wall in pieces of WALL m
const WALL := 164.0
const FLOOR := 5                                # … and the tiles of the causeway from here on, TILE m each
const TILE := 110.0
const AFAR := 690.0                             # m: from here on a coarser honeycomb stands for both
const DEEP := 5.6                               # m the wall stands before the edge of the ground, whose mesh is coarse from afar

var stone: ShaderMaterial
var haze: ShaderMaterial
var feather: ShaderMaterial
var C                                           # the honeycomb of the whole shore
var notes := PackedVector3Array()               # where each row sounds: the middle of its mouths
var solved := 0
var playing := -1                               # the note of the sea's phrase that comes next, -1: it is silent
var heard: Array = []                           # what she has played since
var line := 0                                   # the line of the tune the next swell plays, once the hall is hers
var _loud := PackedFloat32Array()
var _next := 4.0                                # s to the next swell
var _wait := 0.0                                # s to the next note
var _sent: Array = []                           # gusts on their way: [row, s]
var _timed: Array = []                          # notes of a line under way: [s, row]
var _surf := PackedVector3Array()               # where the swell breaks
var _step := -1
var _hum := 0.0
var _perch := PackedVector3Array()              # where the birds sit
var _scares: Array = []                         # Vector4 each: x, z, radius, seconds since
var _look_out := 0.0
var _fan_hard := PackedVector3Array()
var _gw := 0
var _gh := 0
var _g := PackedFloat32Array()                  # the ground, every two metres
var _floor := PackedFloat32Array()              # … and under each column
var _near_wall := PackedFloat32Array()          # m to the plateau's edge, from below
var _brow := PackedFloat32Array()               # how high the plateau is there
var _near_low := PackedFloat32Array()           # m to the causeway, from above
var _near_way := PackedFloat32Array()           # m to the walks along the causeway
var _near_stair := PackedFloat32Array()         # m to the middle of the stair
var _stair := PackedVector3Array()              # its line, every half metre
var _stair_at := PackedInt32Array()             # … and which point of it is nearest


func make_materials() -> void:
	stone = ShaderMaterial.new()
	stone.shader = load("res://render/basalt.gdshader")
	stone.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	_loud.resize(16)
	stone.set_shader_parameter("ring", _loud)
	haze = Steam.wisp_material(0.75, 0.42, 620.0)
	feather = ShaderMaterial.new()
	feather.shader = load("res://render/seabird.gdshader")
	feather.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	for q: Array in ROWS:
		var p := _toward(q[0], 21.6)
		notes.append(Vector3(p.x, 4.4, p.y))


static func _toward(turn: float, r: float) -> Vector2:
	return HALL + Vector2(-sin(turn), cos(turn)) * r


# ---- the ground, and what is near what -------------------------------------------------------------------------------
func _survey() -> void:
	_gw = int((X1 - X0) / 2.0) + 1
	_gh = int((Z1 - Z0) / 2.0) + 1
	var many := _gw * _gh
	_g.resize(many)
	for n in many:
		_g[n] = ground(X0 + (n % _gw) * 2.0, Z0 + (n / _gw) * 2.0)
	_near_way = _filled(many, 99.0)
	_near_stair = _filled(many, 99.0)
	_stair_at.resize(many)
	for t: Dictionary in row.get("trails", []):
		var pts: Array = t.pts
		var way := PackedVector3Array()
		for i in range(1, pts.size()):
			var a := Vector3(pts[i - 1][0], pts[i - 1][1], pts[i - 1][2])
			var b := Vector3(pts[i][0], pts[i][1], pts[i][2])
			var parts := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / 0.5))
			for q in parts:
				way.append(a.lerp(b, q / float(parts)))
		if str(t.id) == "column_stair":
			_stair = way
			_mark(way, _near_stair, 12.0, true)
		else:
			_mark(way, _near_way, 9.0, false)
	# how far to the plateau, and to what lies below it
	_near_wall = _filled(many, 999.0)
	_near_low = _filled(many, 999.0)
	_brow = _filled(many, 0.0)
	for n in many:
		if _g[n] > CREST and _near_stair[n] > 8.5:
			_near_wall[n] = 0.0
			_brow[n] = _g[n]
		else:
			_near_low[n] = 0.0
	_spread(_near_low, PackedFloat32Array())
	for n in many:
		if _near_wall[n] == 0.0 and _near_low[n] < 5.0:
			_brow[n] = _lip(n)
	_spread(_near_wall, _brow)


## How high the lawn is at a spot by its edge, where the ground drawn is broken already: the lawn behind it, carried on.
func _lip(n: int) -> float:
	var i := n % _gw
	var j := n / _gw
	var inland := Vector2.ZERO
	for b in range(maxi(0, j - 3), mini(_gh, j + 4)):
		for a in range(maxi(0, i - 3), mini(_gw, i + 4)):
			if _near_wall[b * _gw + a] == 0.0:
				inland += Vector2(a - i, b - j)
	var spot := Vector2(X0 + i * 2.0, Z0 + j * 2.0)
	var p := spot + inland.normalized() * 5.0
	var q := spot + inland.normalized() * 9.0
	var by := _h(p.x, p.y)
	if inland.length_squared() < 1.0 or by < CREST:
		return _highest(n, 1)
	var behind := _h(q.x, q.y)
	return clampf(by + (clampf((by - behind) * 1.25, -4.0, 1.5) if behind > CREST else 0.0), _g[n], _highest(n, 3))


static func _filled(n: int, v: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	a.fill(v)
	return a


func _mark(way: PackedVector3Array, into: PackedFloat32Array, wide: float, which: bool) -> void:
	var reach := ceili(wide / 2.0)
	for q in range(0, way.size(), 2):
		var p := way[q]
		var a := int((p.x - X0) / 2.0)
		var b := int((p.z - Z0) / 2.0)
		for j in range(maxi(0, b - reach), mini(_gh, b + reach + 1)):
			for i in range(maxi(0, a - reach), mini(_gw, a + reach + 1)):
				var d := Vector2(X0 + i * 2.0 - p.x, Z0 + j * 2.0 - p.z).length()
				if d < into[j * _gw + i]:
					into[j * _gw + i] = d
					if which:
						_stair_at[j * _gw + i] = q


## Distances grow outward from the zeros (two sweeps); `also` is carried along from the nearest zero.
func _spread(d: PackedFloat32Array, also: PackedFloat32Array) -> void:
	var carry := not also.is_empty()
	for sweep in 2:
		var s := 1 if sweep == 0 else -1
		for jj in _gh:
			var j := jj if s == 1 else _gh - 1 - jj
			for ii in _gw:
				var i := ii if s == 1 else _gw - 1 - ii
				var n := j * _gw + i
				var best := d[n]
				if best == 0.0:
					continue
				var from := -1
				var e := i - s
				var up := j - s
				if e >= 0 and e < _gw and d[n - s] + 2.0 < best:
					best = d[n - s] + 2.0
					from = n - s
				if up >= 0 and up < _gh:
					var m := up * _gw + i
					if d[m] + 2.0 < best:
						best = d[m] + 2.0
						from = m
					if i > 0 and d[m - 1] + 2.83 < best:
						best = d[m - 1] + 2.83
						from = m - 1
					if i < _gw - 1 and d[m + 1] + 2.83 < best:
						best = d[m + 1] + 2.83
						from = m + 1
				if from >= 0:
					d[n] = best
					if carry:
						also[n] = also[from]


func _highest(n: int, r: int) -> float:
	var i := n % _gw
	var j := n / _gw
	var h := -99.0
	for b in range(maxi(0, j - r), mini(_gh, j + r + 1)):
		for a in range(maxi(0, i - r), mini(_gw, i + r + 1)):
			h = maxf(h, _g[b * _gw + a])
	return h


func _lowest(n: int, r: int) -> float:
	var i := n % _gw
	var j := n / _gw
	var h := 999.0
	for b in range(maxi(0, j - r), mini(_gh, j + r + 1)):
		for a in range(maxi(0, i - r), mini(_gw, i + r + 1)):
			h = minf(h, _g[b * _gw + a])
	return h


## The ground's height, from the survey.
func _h(x: float, z: float) -> float:
	var u := clampf((x - X0) / 2.0, 0.0, _gw - 1.001)
	var v := clampf((z - Z0) / 2.0, 0.0, _gh - 1.001)
	var n := int(v) * _gw + int(u)
	u -= int(u)
	v -= int(v)
	if u + v <= 1.0:                                         # the two triangles the ground is drawn with
		return _g[n] + u * (_g[n + 1] - _g[n]) + v * (_g[n + _gw] - _g[n])
	return _g[n + _gw + 1] + (1.0 - u) * (_g[n + _gw] - _g[n + _gw + 1]) + (1.0 - v) * (_g[n + 1] - _g[n + _gw + 1])


## The highest ground under a column: it must not come through.
func _under(p: Vector2, r: float) -> float:
	var h := _h(p.x, p.y)
	for i in 12:
		var d := Vector2.from_angle(i * PI / 6.0) * (r if i % 2 else r * 0.866)
		h = maxf(h, _h(p.x + d.x, p.y + d.y))
	var a := int((p.x - X0) / 2.0)
	var b := int((p.y - Z0) / 2.0)
	for j in range(maxi(0, b), mini(_gh, b + 2)):             # and the corners of its triangles that lie inside
		for i in range(maxi(0, a), mini(_gw, a + 2)):
			if Vector2(X0 + i * 2.0 - p.x, Z0 + j * 2.0 - p.y).length_squared() < r * r:
				h = maxf(h, _g[j * _gw + i])
	return h + 0.03


func _texel(x: float, z: float) -> int:
	return clampi(roundi((z - Z0) / 2.0), 1, _gh - 2) * _gw + clampi(roundi((x - X0) / 2.0), 1, _gw - 2)


# ---- every column's height -------------------------------------------------------------------------------------------
func _plan() -> void:
	var broad := FastNoiseLite.new()
	broad.seed = 41
	broad.frequency = 1.0 / 17.0
	var bits := FastNoiseLite.new()
	bits.seed = 42
	bits.frequency = 1.0 / 11.0
	var last := (FLOOR + int((X1 - X0) / TILE)) as int
	_floor = PackedFloat32Array()
	_floor.resize(C.count())
	C.wave = 0.07
	for n in C.count():
		var at_: Vector2 = C.at(n)
		if at_.x < X0 + 3.0 or at_.x > X1 - 3.0 or at_.y < Z0 + 3.0 or at_.y > Z1 - 3.0:
			C.top[n] = -30.0
			continue
		var q := _texel(at_.x, at_.y)
		C.top[n] = _h(at_.x, at_.y)
		var stair := _near_stair[q]
		var from_hall := at_.distance_to(HALL)
		var own := _under(at_, C.r)
		_floor[n] = own
		if (from_hall < 30.0 or absf(at_.x - TIDE.x) < 18.0) and _furnish(n, at_, from_hall, own):
			continue
		var stack := _stack(at_, C.chance(n), C.chance(n, 1))
		if stack > 0.0:
			C.top[n] = stack
			C.kind[n] = CLIFF + mini(3, int((at_.x - X0) / WALL))
			C.lean[n] = 0.07
			continue
		if stair < 3.9 or own < -0.62:
			continue
		var c0: float = C.chance(n)
		var c1: float = C.chance(n, 1)
		var lump := broad.get_noise_2d(at_.x, at_.y) * 0.5 + 0.5
		var piece := CLIFF + mini(3, int((at_.x - X0) / WALL))
		var wall := _near_wall[q]
		if own > CREST or (wall < DEEP and stair > 10.5):
			var low_ := _near_low[q]
			var gorge := stair < 10.5
			if low_ > 1.4 + 3.0 * lump and not gorge and (low_ > 14.0 or _highest(q, 2) - _lowest(q, 2) < 3.6):
				continue                                     # turf from here on: the ground has come up to the plateau
			var brow := _brow[q]
			var broken := 0.0
			if c0 > 0.62:
				broken = lerpf(0.4, 1.7, c1) if c0 < 0.86 else lerpf(1.8, 5.0, c1)
			if gorge:                                        # both walls of the cleft go up by steps of their own
				broken += maxf(0.0, brow - own) * smoothstep(6.3, 4.1, stair + 1.2 * (lump - 0.5)) * 0.72
			if low_ > 4.5 and not gorge:
				brow = own + 0.5
				broken = minf(broken, 0.9)
			elif wall < 2.4 and not gorge:                    # only the front rows are broken low: the ground would look over them
				broken = minf(broken, 0.7)
			C.top[n] = maxf(own + 0.15, brow + 0.35 * c1 - broken)
			C.kind[n] = piece
			C.lean[n] = 0.05 + 0.10 * c1
			continue
		var way := _near_way[q]
		var bed := own + 0.08 + (0.34 * (bits.get_noise_2d(at_.x, at_.y) * 0.5 + 0.5) if way > 3.2 else 0.0)
		var top := RISER * ceilf(bed / RISER)
		var free := way > 5.2 and from_hall > 31.0 and stair > 8.0
		var share := 1.30 * lump + 0.30 - (wall - DEEP) / 12.0 * 1.45 + 0.20 * (c0 - 0.5)
		if stair < 10.5 and share < 0.2 and own > 8.0:
			C.top[n] = maxf(own + 0.15, top)                 # the flank of the shelf the stair runs on
			C.kind[n] = piece
			C.lean[n] = 0.05
			continue
		if free and share > 0.17:                             # stumps before the cliff, the nearer the taller
			var h := lerpf(top, _brow[q], pow(minf(1.0, share), 1.2))
			C.top[n] = maxf(own + 0.15, h - 2.2 * c1)
			C.kind[n] = piece
			C.lean[n] = 0.05 + 0.13 * c1
			continue
		C.kind[n] = mini(last, FLOOR + int((at_.x - X0) / TILE))
		C.wear[n] = int(235.0 * smoothstep(3.6, 1.2, way))
		if way > 3.4 and from_hall > 26.0:
			if c0 > 0.90 and top - RISER > own + 0.02:
				top -= RISER
			elif c0 < 0.10:
				top += RISER
			elif c0 < 0.23:
				top += 0.05 + 0.09 * c1                       # a little proud of its neighbours
			var heap := broad.get_noise_2d(at_.y * 0.8 + 900.0, at_.x * 0.8) * 0.5 + 0.5      # here and there a hummock of them
			if heap > 0.62 and way > 6.5:
				top += RISER * floorf((heap - 0.62) * 46.0 * (0.45 + 0.9 * c1))
		C.top[n] = top
	# the walks: no step that would stop her
	C.ease(func(n: int) -> bool: return C.wear[n] > 0 and C.group[n] == 0 and C.kind[n] >= FLOOR, RISER, _floor)
	_ledges()


## How high a stack in the sea stands at a spot, 0 beside them.
func _stack(p: Vector2, c0: float, c1: float) -> float:
	for q: Array in STACKS:
		var d := p.distance_to(Vector2(q[0], q[1])) / float(q[2]) + 0.16 * (c1 - 0.5)
		if d < 1.0:
			return maxf(1.2, float(q[3]) * (1.0 - 0.62 * pow(maxf(d, 0.0), 1.7)) - (float(q[3]) * 0.30 * c1 if c0 > 0.55 else 0.0))
	return 0.0


## The hall and the steps: the few columns whose height is not chance's. True if this is one of them.
func _furnish(n: int, p: Vector2, d: float, own: float) -> bool:
	var across := absf(p.x - HALL.x)
	var top := -99.0
	if d < 4.7:                                               # the islet
		top = ISLET
	elif p.y < HALL.y and p.y > -925.0 and across < 1.75:      # stepping stones to it from the bar
		top = 0.92 + 0.12 * C.chance(n, 1)
	elif absf(p.y + 926.0) < 2.6 and across < 24.0:            # the bar across the channel, and the way down to it on both banks
		top = 0.86 + 0.08 * C.chance(n, 1) if across < 10.5 else RISER * ceilf(own / RISER)
	else:
		var s := _tide_row(p)
		if s >= 0:
			top = 2.35 - 0.36 * s
	if top > -90.0:
		C.top[n] = maxf(own + 0.02, top)
		C.wear[n] = 200
		C.kind[n] = mini(FLOOR + int((X1 - X0) / TILE), FLOOR + int((p.x - X0) / TILE))
		return true
	if d > RING[0] and d < RING[1]:
		var turn := atan2(-(p.x - HALL.x), p.y - HALL.y)
		for i in ROWS.size():
			var off: float = (turn - float(ROWS[i][0])) / float(ROWS[i][1])
			if absf(off) < 1.0:
				C.kind[n] = CLIFF + mini(3, int((p.x - X0) / WALL))
				C.group[n] = i + 1
				C.top[n] = maxf(own, 2.0) + float(ROWS[i][2]) * (1.0 - 0.46 * pow(absf(off), 1.4)) + (1.1 if d > 21.8 else 0.0) + 0.5 * C.chance(n, 1)
				return true
	return false


## Which of the broad steps a spot belongs to, -1: none. The highest is 0.
func _tide_row(p: Vector2) -> int:
	if absf(p.x - TIDE.x) > 15.0 + 2.0 * sin(p.y):
		return -1
	var r := WIDE / Columns.ROOT3 * 1.5
	var s := roundi(-p.y / r) - TIDE_FIRST                   # the lattice's own rows
	return s if s >= 0 and s < TIDE_ROWS else -1


## Where the gulls sit: broken columns with nothing over them, thick to the west, a few everywhere.
func _ledges() -> void:
	for n in C.count():
		if C.kind[n] == 0 or C.kind[n] >= FLOOR or C.group[n] > 0 or C.top[n] < 11.0 or _floor[n] > CREST:
			continue
		var p: Vector2 = C.at(n)
		var west := smoothstep(95.0, 35.0, absf(p.x - 1612.0))
		if C.chance(n, 5) < 0.06 + 0.42 * west and C.top[n] < 52.0:
			C.birds[n] = int(255.0 * (0.45 + 0.55 * C.chance(n, 6)))


# ---- always there ----------------------------------------------------------------------------------------------------
func far() -> void:
	_survey()
	var f: Dictionary = row.get("fan", {})
	if f.has("nx"):
		var wave := FastNoiseLite.new()
		wave.seed = 7
		wave.frequency = 0.9
		var reach := func(turn: float) -> float:
			return lerpf(50.0, 104.0, pow(maxf(0.0, cos(turn)), 0.72)) * (1.0 + 0.16 * wave.get_noise_2d(turn * 3.1, 4.0) + 0.07 * wave.get_noise_2d(turn * 13.0, 9.0))
		var half := func(turn: float, out: float) -> float:
			return lerpf(9.6, 6.2, clampf((out - 21.0) / 80.0, 0.0, 1.0)) + 3.2 * wave.get_noise_2d(turn * 5.0, out * 0.05)
		var made: Array = Columns.fan(Vector3(f.x, 0.0, f.z), Vector3(f.nz, 0.0, -f.nx), Vector3(f.nx, 0.0, f.nz), FAN, reach, half)
		surface("fan", made[0], {"finish": stone, "to": 3400.0})
		_fan_hard = made[1]
	_from_afar()


## Wall and causeway as they look from a long way off: fewer, broader columns.
func _from_afar() -> void:
	for q: Array in [["wall_afar", 2.0, 2900.0], ["bed_afar", 4.0, 2300.0]]:
		var wide: float = WIDE * q[1]
		var big = Columns.new(wide, Rect2(X0, Z0, X1 - X0, Z1 - Z0))
		var is_wall: bool = q[1] == 2.0
		for n in big.count():
			var p: Vector2 = big.at(n)
			if p.x < X0 + 6.0 or p.x > X1 - 6.0 or p.y < Z0 + 6.0 or p.y > Z1 - 6.0:
				big.top[n] = -30.0
				continue
			var t := _texel(p.x, p.y)
			big.top[n] = _g[t]
			var own := _under(p, big.r)
			var c0: float = big.chance(n)
			var stack := _stack(p, c0, big.chance(n, 1)) if is_wall else 0.0
			if stack > 0.0:
				big.top[n] = stack
				big.kind[n] = 1
				big.lean[n] = 0.05
				continue
			if _near_stair[t] < 7.0 or own < -1.6 or (own <= CREST and _g[t] < -1.2):
				continue
			if own > CREST or (is_wall and _near_wall[t] < DEEP):
				if not is_wall or _near_low[t] > 9.0:
					continue
				big.top[n] = maxf(own + 0.2, _brow[t] - (4.0 * big.chance(n, 1) if c0 > 0.7 else 0.0))
			else:
				var stump := lerpf(1.0, 0.1, (_near_wall[t] - DEEP) / 9.0) + 0.5 * (c0 - 0.5)
				if is_wall:
					if stump < 0.17:
						continue
					big.top[n] = maxf(own + 0.2, lerpf(own, _brow[t], pow(minf(1.0, stump), 1.2)))
				else:
					big.top[n] = RISER * ceilf((own + 0.2) / RISER) + RISER * floorf(c0 * 2.2)
			big.kind[n] = 1
			big.lean[n] = 0.05 if is_wall else 0.02
		big.settle()
		surface(q[0], big.build(1), {"finish": stone, "from": AFAR, "to": q[2], "shadow": is_wall})


# ---- the causeway, the stair, the small things -----------------------------------------------------------------------
func near() -> void:
	C = Columns.new(WIDE, Rect2(X0, Z0, X1 - X0, Z1 - Z0))
	_plan()
	C.settle()
	for i in FLOOR - CLIFF:
		surface("cliff%d" % i, C.build(CLIFF + i), {"finish": stone})
		_split(C.faces, 82.0)
	for i in int((X1 - X0) / TILE) + 1:
		surface("floor%d" % i, C.build(FLOOR + i), {"finish": stone})
		solid_faces(C.faces)
	solid_faces(_fan_hard)
	_steps()
	_find_surf()
	_haze()
	_keys()
	_flock()


## A long wall's triangles go to the physics in pieces of so many metres.
func _split(faces: PackedVector3Array, wide: float) -> void:
	var by := {}
	for i in range(0, faces.size(), 3):
		var key := int((faces[i].x - X0) / wide)
		if not by.has(key):
			by[key] = PackedVector3Array()
		by[key].append_array(faces.slice(i, i + 3))
	for key: int in by:
		solid_faces(by[key])


## The stair: narrower columns, one tread each, down the cleft and along the shelf.
func _steps() -> void:
	if _stair.is_empty():
		return
	var box := Rect2(_stair[0].x, _stair[0].z, 0.0, 0.0)
	for p in _stair:
		box = box.expand(Vector2(p.x, p.z))
	var S = Columns.new(WIDE * 0.6, box.grow(7.0))
	var under := PackedFloat32Array()
	under.resize(S.count())
	for n in S.count():
		var p: Vector2 = S.at(n)
		if p.x < X0 + 3.0 or p.y < Z0 + 3.0 or p.x > X1 - 3.0 or p.y > Z1 - 3.0:
			S.top[n] = -30.0
			continue
		var q := _texel(p.x, p.y)
		S.top[n] = _g[q] - 0.5
		if _near_stair[q] > 7.0:
			continue
		var best := 99.0
		var y := 0.0
		var which := 0
		for i in range(maxi(0, _stair_at[q] - 8), mini(_stair.size(), _stair_at[q] + 9)):
			var d := Vector2(_stair[i].x - p.x, _stair[i].z - p.y).length_squared()
			if d < best * best or best > 98.0:
				best = sqrt(d)
				y = _stair[i].y
				which = i
		if best > 4.9:
			continue
		var c0: float = S.chance(n)
		var kerb := smoothstep(2.9, 3.5, best) if which > 1 and which < _stair.size() - 2 else 0.0      # open at both ends
		under[n] = _under(p, S.r)
		S.top[n] = maxf(y + 0.17 + 0.05 * c0 + kerb * (0.25 + 0.75 * c0 * c0), under[n])
		S.kind[n] = 1
		S.lean[n] = lerpf(0.02, 0.10, kerb)
		S.wear[n] = int(245.0 * smoothstep(3.0, 0.8, best))
	S.ease(func(n: int) -> bool: return S.kind[n] > 0 and S.wear[n] > 0, 0.40, under)
	S.settle()
	surface("stair", S.build(1), {"finish": stone, "to": 330.0})
	_split(S.faces, 60.0)


## Where the swell runs up on the outermost columns, a spot every sixteen metres.
func _find_surf() -> void:
	_surf.clear()
	for q: Array in STACKS:
		_surf.append(Vector3(float(q[0]) - 2.0, 0.2, float(q[1]) - float(q[2]) - 0.6))
	for n in C.count():
		if C.kind[n] < FLOOR or C.top[n] > 0.75 or C.top[n] < -0.4 or C.wear[n] > 0:
			continue
		var p: Vector2 = C.at(n)
		if p.y > -925.0 or p.distance_to(HALL) < 30.0:
			continue
		var open := false
		for m in C.around(n):
			if m >= 0 and C.top[m] < -1.0:
				open = true
		if not open:
			continue
		var alone := true
		for s in _surf:
			if Vector2(s.x - p.x, s.z - p.y).length_squared() < 256.0:
				alone = false
				break
		if alone:
			_surf.append(Vector3(p.x, 0.2, p.y))


## Spray that hangs over the edge of the causeway and drifts in.
func _haze() -> void:
	var rows := []
	for i in _surf.size():
		rows.append([_surf[i] + Vector3(0, 2.0, 5.0 + 4.0 * sin(i * 2.1)), Vector3(0.86, 0, 0.5), 13.0 + 4.0 * sin(i * 1.3), 2.6 + 0.9 * sin(i * 2.7), 0.62 + 0.3 * sin(i * 1.9)])
	if not rows.is_empty():
		surface("haze", Steam.wisps(rows), {"finish": haze, "shadow": false, "to": 700.0})


## On the islet: a seat, and before it a low stone with five round pits, one for each row of pipes.
func _keys() -> void:
	var k = part("keys", {"to": 120.0})
	var at_ := Vector3(HALL.x, ISLET, HALL.y)
	F.bench(k, at_ + Vector3(0, 0.02, -1.9), 0.0, 1.8, Color("355f73"))
	for i in 5:
		var turn := float(ROWS[i][0]) * 0.62
		var p := at_ + Vector3(-sin(turn) * 3.1, 0.0, cos(turn) * 3.1)
		var h := 0.30 + 0.10 * i
		var face := Basis(U_, -turn)
		k.lathe(p, PackedVector2Array([Vector2(0.40, -0.12), Vector2(0.38, h - 0.05), Vector2(0.33, h), Vector2(0.25, h - 0.015)]), Color("59616b").lerp(Color("77828a"), i * 0.2), 6, F.WORN, face)
		k.lathe(p, PackedVector2Array([Vector2(0.25, h - 0.015), Vector2(0.17, h - 0.055), Vector2(0.002, h - 0.075)]), Color("4f8f88"), 12, k.BRASS, face)
		k.hoop(p + Vector3(0, h - 0.008, 0), 0.25, 0.024, Color("7fa79c"), face, 14, F.WORN)


## White birds on the ledges, most of them to the west.
func _flock() -> void:
	_perch.clear()
	var rows := PackedFloat32Array()
	var own := PackedFloat32Array()
	for n in C.count():
		if C.birds[n] < 120 or C.chance(n, 7) > (0.52 if not low else 0.25):
			continue
		var p: Vector2 = C.at(n)
		for i in 1 + int(C.chance(n, 8) * 2.4):
			var a: float = C.chance(n, 9 + i) * TAU
			var spot_ := Vector3(p.x + cos(a) * 0.62, C.top[n] - 0.01, p.y + sin(a) * 0.62)
			_perch.append(spot_)
			var s: float = 1.0 + 0.35 * C.chance(n, 12 + i)
			rows.append_array(row_of(Transform3D(Basis(U_, PI + (C.chance(n, 15 + i) - 0.5) * 2.6).scaled(Vector3(s, s, s)), spot_)))
			own.append(C.chance(n, 18 + i))
	var many := own.size()
	if many == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _bird()
	mm.instance_count = many
	var buf := PackedFloat32Array()
	for i in many:
		buf.append_array(rows.slice(i * 12, i * 12 + 12))
		buf.append_array(PackedFloat32Array([own[i], 0.0, 0.0, 0.0]))
	mm.buffer = buf
	_parts.append(["birds", mm, {"finish": feather, "to": 460.0, "shadow": false}])


## One bird, looking to +z, its wings spread; the shader folds them. UV2.x: how far out on a wing.
func _bird() -> ArrayMesh:
	var p := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	var white := Color("f6f4ee").srgb_to_linear()
	var grey := Color("9aa7b8").srgb_to_linear()
	var dark := Color("2b2f3a").srgb_to_linear()
	var beak := Color("e8a13a").srgb_to_linear()
	# the body, turned round its length: [z, middle's height, radius]
	var turned := func(rings: Array, tone: Callable) -> void:
		var f := p.size()
		for j in rings.size():
			for i in 5:
				var a := (i + 0.25) * TAU / 5.0
				var d := Vector3(cos(a), sin(a), 0)
				p.append(Vector3(0, rings[j][1], rings[j][0]) + d * float(rings[j][2]))
				nn.append(d)
				uv2.append(Vector2.ZERO)
				col.append(tone.call(d.y, rings[j][0]))
		for j in rings.size() - 1:
			for i in 5:
				var a := f + j * 5 + i
				var b := f + j * 5 + (i + 1) % 5
				ix.append_array(PackedInt32Array([a, a + 5, b, b, a + 5, b + 5]))
	turned.call([[-0.24, 0.085, 0.006], [-0.09, 0.094, 0.062], [0.05, 0.10, 0.072], [0.13, 0.125, 0.046], [0.19, 0.168, 0.042], [0.235, 0.166, 0.014]],
		func(y: float, z: float) -> Color: return grey if y > 0.35 and z < 0.06 else white)
	turned.call([[0.225, 0.164, 0.014], [0.285, 0.152, 0.002]], func(_y: float, _z: float) -> Color: return beak)
	for s in [-1.0, 1.0]:
		var f := p.size()
		var out := [[0.045, 0.09, -0.085, 0.0], [0.20, 0.105, -0.075, 0.40], [0.36, 0.06, -0.085, 0.72], [0.50, -0.05, -0.10, 1.0]]
		for q: Array in out:
			for e in 2:
				p.append(Vector3(s * float(q[0]), 0.125, float(q[1 + e])))
				nn.append(U_)
				uv2.append(Vector2(s * maxf(0.03, float(q[3])), 0.0))
				col.append(dark if float(q[3]) > 0.9 else (grey if e == 0 else white.lerp(grey, 0.5)))
		for j in 3:
			ix.append_array(PackedInt32Array([f + j * 2, f + j * 2 + 2, f + j * 2 + 1, f + j * 2 + 1, f + j * 2 + 2, f + j * 2 + 3]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = nn
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## Every bird within r of a spot goes up.
func startle(at_: Vector3, r: float) -> void:
	if _scares.size() >= 4:
		_scares.pop_front()
	_scares.append(Vector4(at_.x, at_.z, r, 0.0))
	sound("feathers" if _has_sound("feathers") else "paper", at_, 0.5, 1.2)


func _has_sound(what: String) -> bool:
	var au = G.sys("audio")
	return au != null and au.has(what)


func _birds(dt: float, her: Vector3) -> void:
	if not _scares.is_empty():
		var list := PackedVector4Array()
		for i in range(_scares.size() - 1, -1, -1):
			_scares[i].w += dt
			if _scares[i].w > 26.0:
				_scares.remove_at(i)
		for i in 4:
			list.append(_scares[i] if i < _scares.size() else Vector4.ZERO)
		feather.set_shader_parameter("scare", list)
	_look_out -= dt
	if _look_out > 0.0 or _perch.is_empty():
		return
	_look_out = 0.25
	var P = G.sys("player")
	var r := 17.0 if P and P.on_broom else 7.0
	for i in range(randi() % 5, _perch.size(), 5):
		if _perch[i].distance_squared_to(her) < r * r:
			for s: Vector4 in _scares:
				if Vector2(s.x - her.x, s.y - her.z).length() < s.z * 0.7:
					return
			startle(her, r + 19.0)
			return


# ---- in her presence -------------------------------------------------------------------------------------------------
func wake() -> void:
	G.on("spell:cast", _cast)
	_next = 3.0
	playing = -1
	heard.clear()
	_sent.clear()
	_timed.clear()
	hotspot(Vector3(HALL.x, ISLET + 0.6, HALL.y - 1.9), 1.5, "regions.organ_shore.sit", _sit)
	for i in ROWS.size():
		var p := _toward(ROWS[i][0], 18.4)
		hotspot(on_ground(p.x, p.y, 1.2), 2.3, "regions.organ_shore.knock", _knock.bind(i))
	for q: Array in [["haze", 18.0], ["birds", 45.0]]:       # what these move by in their shaders
		var h := near_root.get_node_or_null(str(q[0])) as GeometryInstance3D
		if h:
			h.extra_cull_margin = q[1]
	guests("gulls", PackedVector2Array([Vector2(1660, -1000), Vector2(1800, -985), Vector2(1990, -950)]), 5.0, 20.0)
	guests("gullsky", PackedVector2Array([Vector2(1608, -935), Vector2(1880, -940), Vector2(2098, -960)]), 5.0, 20.0)
	guests("crabs", PackedVector2Array([Vector2(1740, -992), Vector2(1840, -965)]), 0.0, 24.0)


func sleep() -> void:
	G.off("spell:cast", _cast)


func begin() -> void:
	solved = clampi(int(state().get("phrases", 0)), 0, PHRASES.size())
	line = int(state().get("line", 0)) % SeaOrgan.StoneSong.LINES.size()
	playing = -1
	heard.clear()


func tick(dt: float, her: Vector3) -> void:
	_swell(dt, her)
	_tread(her)
	_pass(dt, her)
	_birds(dt, her)
	var far_ := Vector2(her.x - HALL.x, her.z - HALL.y).length()
	if far_ < 46.0 or (far_ < 150.0 and (playing >= 0 or not _timed.is_empty())):      # the band is still while the sea plays
		var au = G.sys("audio")
		if au:
			au.give_room(0.92 if far_ < 46.0 else 0.6, 0.30)
	for i in range(_sent.size() - 1, -1, -1):
		_sent[i][1] -= dt
		if _sent[i][1] <= 0.0:
			var r: int = _sent[i][0]
			_sent.remove_at(i)
			answer(r)
	for i in range(_timed.size() - 1, -1, -1):
		_timed[i][0] -= dt
		if _timed[i][0] <= 0.0:
			light(_timed[i][1], 0.85)
			_timed.remove_at(i)


## The pipes' light goes down as their note does.
func drift(dt: float) -> void:
	var lit := false
	for i in range(1, 15):
		if _loud[i] > 0.0:
			_loud[i] = maxf(0.0, _loud[i] - dt * (0.42 if i < 6 else 0.8) * (0.25 + _loud[i]))
			lit = true
	if lit:
		stone.set_shader_parameter("ring", _loud)


func light(r: int, how := 1.0) -> void:
	_loud[r + 1] = maxf(_loud[r + 1], how)


## Every ten seconds or so the sea comes in: it breaks along the causeway, and in the hall it plays.
func _swell(dt: float, her: Vector3) -> void:
	if playing >= 0:
		_wait -= dt
		if _wait <= 0.0:
			var tune: Array = PHRASES[solved]
			sing(tune[playing], 0.9)
			playing += 1
			_wait = BEAT
			if playing >= tune.size():
				playing = -1
				heard.clear()
				_next = 15.0                                  # hers now; if she is silent it plays again
				if not state().get("told", false) and _here(her, 26.0):
					state()["told"] = true
					say("turn", {}, 6.0)
		return
	_next -= dt
	if _next > 0.0:
		return
	_next = randf_range(SWELL[0], SWELL[1])
	var fx = G.sys("fx")
	var hits := 0
	var from := randi() % maxi(1, _surf.size())
	for i in _surf.size():
		var p := _surf[(from + i * 7) % _surf.size()]
		if hits < 3 and p.distance_squared_to(her) < 130.0 * 130.0:
			hits += 1
			if fx:
				fx.burst("splash", p, {"scale": 2.2 + randf(), "count": 1.4})
			if hits == 1:
				sound("splash_big", p, 0.35, 0.62)
	if not _here(her, 90.0) or not _sent.is_empty():
		return
	heard.clear()                                                 # she broke off in the middle: the phrase begins again
	for i in ROWS.size():
		if fx:
			var m := _toward(ROWS[i][0], 16.4)
			fx.burst("splash", Vector3(m.x, 0.25, m.y), {"scale": 1.1, "count": 0.7})
	if solved < PHRASES.size():
		playing = 0
		_wait = 0.7
	else:
		play_line()


func _here(her: Vector3, r: float) -> bool:
	return Vector2(her.x - HALL.x, her.z - HALL.y).length_squared() < r * r and her.y < 40.0


## One line of the tune by the sea alone, the rows' lights running along.
func play_line() -> void:
	sound("sea_organ_song_%d" % (line + 1), Vector3(HALL.x, 7.0, HALL.y + 14.0), 1.0)
	var at_ := SeaOrgan.LEAD
	for n: Array in SeaOrgan.StoneSong.LINES[line]:
		_timed.append([at_, SeaOrgan.row_of(int(n[0]))])
		at_ += float(n[1]) * SeaOrgan.BEAT
	line = (line + 1) % SeaOrgan.StoneSong.LINES.size()
	state()["line"] = line
	_next = SeaOrgan.seconds(int(posmod(line - 1, 4))) + randf_range(6.0, 9.0)


## A row of pipes sounds.
func sing(r: int, how := 1.0) -> void:
	light(r, how)
	sound("sea_organ_%d" % (r + 1), notes[r], how)
	var fx = G.sys("fx")
	if fx:
		var m := _toward(ROWS[r][0], 17.2)
		fx.burst("splash", Vector3(m.x, 0.6, m.y), {"scale": 1.2 * how, "count": 0.8})


## A gust of hers inside the hall goes to the row it is aimed at. Any of her spells pushes the air.
func aimed(e) -> int:
	if not (e is Dictionary):
		return -1
	var c := Shore.cast_of(e, str(e.get("spell", "")))
	if c.is_empty() or not _here(c.from, 21.0) or c.from.y > 12.0:          # (she may stand at the pipes' feet)
		return -1
	var o := Vector2(c.from.x, c.from.z) - HALL
	var to: Vector2 = c.to
	var b := o.dot(to)
	var hit := o + to * (-b + sqrt(maxf(0.0, b * b - o.length_squared() + 21.6 * 21.6)))
	var turn := atan2(-hit.x, hit.y)
	var best := -1
	var least := 0.50
	for i in ROWS.size():
		var d := absf(angle_difference(turn, float(ROWS[i][0])))
		if d < least:
			least = d
			best = i
	return best


func _cast(e) -> void:
	var r := aimed(e)
	if r < 0:
		return
	var from := Vector2(e.pos.x, e.pos.z)
	_sent.append([r, clampf(from.distance_to(_toward(ROWS[r][0], 20.0)) / 26.0, 0.25, 0.9)])
	var ws = G.sys("water")
	if ws:
		var m := _toward(ROWS[r][0], 11.0)
		ws.ripple(m.x, m.y, 0.9)


func _knock(r: int) -> void:
	var P = G.sys("player")
	if P:
		P.act("offer")
	sound("logan_knock", notes[r] - U_ * 1.5, 0.35, 1.2)
	_sent.append([r, 0.35])


## A row has sounded because of her: does it go on with the phrase?
func answer(r: int) -> void:
	sing(r)
	if solved >= PHRASES.size() or playing >= 0:
		return
	var tune: Array = PHRASES[solved]
	_next = maxf(_next, 15.0)                                     # time to find the next one
	if heard.size() < tune.size() and tune[heard.size()] == r:
		heard.append(r)
		if heard.size() == tune.size():
			_done_phrase()
		return
	heard.clear()
	if tune[0] == r:
		heard.append(r)
	else:
		_next = 3.5                                          # the sea says it once more
		var st := state()
		st["slips"] = int(st.get("slips", 0)) + 1
		if int(st["slips"]) in [2, 6]:
			say("again", {}, 5.0)


func _done_phrase() -> void:
	solved += 1
	heard.clear()
	state()["phrases"] = solved
	_next = 3.2
	var fx = G.sys("fx")
	for i in ROWS.size():
		_timed.append([0.55 + 0.12 * i, i])
		if fx:
			var p := _toward(ROWS[i][0], 20.4)
			fx.ring(Vector3(p.x, 0.4, p.y), {"radius": 5.0, "color": 0x7df0d2, "dur": 1.4, "delay": 0.4 + 0.12 * i})
	if solved < PHRASES.size():
		say("phrase%d" % solved, {}, 5.0)
	else:
		say("whole", {}, 6.5)
		done()


func _sit() -> void:
	var P = G.sys("player")
	if P:
		P.act("sit_ground")
	say("rest" if solved < PHRASES.size() else "rest_done", {}, 5.0)


## The broad steps: each gives a soft note of its own as she treads on it.
func _tread(her: Vector3) -> void:
	var s := _tide_row(Vector2(her.x, her.z)) if absf(her.x - TIDE.x) < 18.0 and absf(her.z - TIDE.y) < 18.0 else -1
	var P = G.sys("player")
	if s < 0 or P == null or P.on_broom or not P.grounded:
		_step = -1
		return
	if s == _step:
		return
	_step = s
	var semis: int = [16, 14, 12, 9, 7, 4, 2, -3][s]
	var r := SeaOrgan.row_of(semis % 12 if semis > 9 else semis)
	sound("sea_organ_%d" % (r + 1), her + U_ * 0.2, 0.42, pow(2.0, (semis - int(SeaOrgan.NOTES[r])) / 12.0))
	var fx = G.sys("fx")
	if fx:
		fx.ring(her + U_ * 0.06, {"radius": 2.2, "color": 0x7df0d2, "dur": 0.8, "intensity": 0.8})
	if not state().get("trod", false):
		state()["trod"] = true
		say("trod", {}, 5.0)


## Flying fast through the Fan makes the whole of it hum.
func _pass(dt: float, her: Vector3) -> void:
	_hum = maxf(0.0, _hum - dt)
	var f: Dictionary = row.get("fan", {})
	if _hum > 0.0 or not f.has("nx") or her.y > 16.0:
		return
	var d := Vector2(her.x - float(f.x), her.z - float(f.z))
	if absf(d.dot(Vector2(f.nx, f.nz))) > 9.0 or d.length() > 17.0:
		return
	var P = G.sys("player")
	if P == null or float(P.speed) < 12.0:
		return
	_hum = 6.0
	for q: Array in [[1, 0.5], [3, 0.5], [2, 1.0]]:
		sound("sea_organ_%d" % q[0], her + U_ * 6.0, 0.75, q[1])
	var fx = G.sys("fx")
	if fx:
		fx.ring(her, {"radius": 13.0, "color": 0x9fe8ff, "dur": 1.2})
	if not state().get("fan", false):
		state()["fan"] = true
		say("fan", {}, 5.0)
