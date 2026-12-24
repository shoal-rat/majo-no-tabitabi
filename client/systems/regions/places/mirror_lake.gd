extends "res://systems/regions/place.gd"
## 镜湖, the Mirror Lake under the snow peak (docs/systems/regions.md): a round white temple on the isle with its stair
## down to the water, a boathouse and a long jetty on the north shore, lotus in the western shallows, a terrace over it
## all on the south slope. From the western beach she skips flat stones: the closer the ring round her hand is to the
## fixed one when she lets go, the more the stone spins and the longer it runs; glints on the water show where it would
## touch if she let go now. Five glass bells float out there; a stone that touches the water beside one rings it, and
## when all five have rung the lake is hers.

const F := Forms
const ISLE := Vector2(214.0, 391.0)
const STAIR_DIR := Vector2(-0.31, 0.951)      # from the temple down to the landing
const BOATS := Vector2(97.0, 312.5)
const OUT := Vector2(0.56, 0.829)             # from the boathouse to deep water
const JETTY := 31.0
const BEACH := Vector2(11.0, 357.0)
const VIEW := Vector2(152.0, 519.0)
const BELLS := [[27.0, -0.10], [35.0, 0.30], [41.0, -0.34], [52.0, 0.06], [63.0, -0.16]]   # m from the beach, angle off its middle line
const MARBLE := Color("f1ece2")
const VERDIGRIS := Color("63ad9f")
const GOLD := Color("e2b25e")
const NOTES := [1.0, 1.125, 1.265, 1.5, 1.687, 2.0, 2.25, 2.53, 3.0]
const HOLD := 0.30             # radius of the fixed ring (m)
const SWEEP := 1.15            # s for the moving one to go out and back
const GLINTS := 12             # as many touches are shown

var bells: Array = []          # [Vector3, ring 0..1 (fading), rung?]
var phase := 0                 # 0 nothing in her hand, 1 a stone ready, 2 a stone on its way
var hops := 0
var swing := 0.0
var _spin := 0.0
var _pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _stone: MeshInstance3D
var _rings: Array = []
var _bell_mm: MultiMeshInstance3D
var _glints: MultiMeshInstance3D
var _glint: StandardMaterial3D
var _grip = null
var _t := 0.0


func make_materials() -> void:
	var fade := GradientTexture2D.new()
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5, 0.5)
	fade.fill_to = Vector2(1.0, 0.5)
	fade.width = 64
	fade.height = 64
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	fade.gradient = g
	_glint = StandardMaterial3D.new()
	_glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glint.vertex_color_use_as_albedo = true
	_glint.albedo_texture = fade
	_glint.cull_mode = BaseMaterial3D.CULL_DISABLED


func _floor() -> float:
	return ground(ISLE.x, ISLE.y) + 0.85


# ---- seen from afar --------------------------------------------------------------------------------------------------
func far() -> void:
	_temple(part("temple"))
	var k = part("boathouse")
	_boathouse(k)
	_jetty(k)


func _temple(k) -> void:
	var c := Vector3(ISLE.x, _floor(), ISLE.y)
	# three round steps on a footing of field stone
	k.lathe(c, PackedVector2Array([Vector2(5.0, -4.5), Vector2(4.82, -0.52), Vector2(4.82, -0.36)]), F.SLATE_STONE.lightened(0.12), 40, F.FIELD_STONE)
	for i in 3:
		var r := 4.82 - 0.42 * i
		k.lathe(c + Vector3.UP * (-0.36 + 0.18 * i), PackedVector2Array([Vector2(r, -0.02), Vector2(r, 0.15), Vector2(r - 0.03, 0.18), Vector2(r - 0.45, 0.18)]), MARBLE, 40, F.WORN)
	k.lathe(c + Vector3.UP * 0.18, PackedVector2Array([Vector2(3.62, 0.0), Vector2(0.01, 0.0)]), MARBLE.darkened(0.04), 40, F.PAVING)
	# the star of eight in the floor
	for i in 8:
		var a: Vector3 = k.radial(TAU * i / 8.0)
		var q: Vector3 = k.radial(TAU * (i + 0.5) / 8.0)
		var z: Vector3 = k.radial(TAU * (i - 0.5) / 8.0)
		var o := c + Vector3.UP * 0.186
		k.face(o, o + z * 0.8, o + a * 2.25, o + q * 0.8, Color("6fa8b8") if i % 2 else GOLD.lightened(0.15), 0)
	var y := c + Vector3.UP * 0.18
	for i in 8:
		var at: Vector3 = y + k.radial(TAU * (i + 0.5) / 8.0 + _stair_yaw()) * 3.02
		k.block(at + Vector3.UP * 0.06, Vector3(0.66, 0.12, 0.66), MARBLE, Basis(Vector3.UP, TAU * (i + 0.5) / 8.0 + _stair_yaw()))
		k.lathe(at, PackedVector2Array([Vector2(0.29, 0.12), Vector2(0.31, 0.19), Vector2(0.25, 0.25), Vector2(0.225, 0.32), Vector2(0.235, 1.3), Vector2(0.195, 3.28),
			Vector2(0.225, 3.32), Vector2(0.205, 3.38), Vector2(0.30, 3.52)]), MARBLE, 14)
		k.block(at + Vector3.UP * 3.58, Vector3(0.68, 0.13, 0.68), MARBLE, Basis(Vector3.UP, TAU * (i + 0.5) / 8.0 + _stair_yaw()))
	# the ring they carry, its cornice, the dome over it
	var e := y + Vector3.UP * 3.64
	k.lathe(e, PackedVector2Array([Vector2(2.74, 0.42), Vector2(2.74, 0.0), Vector2(3.30, 0.0), Vector2(3.30, 0.20), Vector2(3.35, 0.21), Vector2(3.35, 0.44),
		Vector2(3.68, 0.58), Vector2(3.70, 0.68), Vector2(3.40, 0.72)]), MARBLE, 40)
	k.lathe(e + Vector3.UP * 0.31, PackedVector2Array([Vector2(3.362, 0.0), Vector2(3.362, 0.055)]), GOLD, 40, k.BRASS)
	var dome := PackedVector2Array()
	for i in 13:
		var a := PI * 0.5 * i / 12.0
		dome.append(Vector2(maxf(3.42 * cos(a), 0.10), 0.70 + 2.55 * pow(sin(a), 0.92)))
	k.lathe(e, dome, VERDIGRIS, 40, 0)
	var inside := PackedVector2Array()
	for i in range(9, -1, -1):
		var a := PI * 0.5 * i / 10.0
		inside.append(Vector2(2.76 * cos(a), 0.40 + 2.2 * sin(a)))
	k.lathe(e, inside, Color("3d6c9c"), 32)
	for i in 16:
		var d: Vector3 = k.radial(TAU * i / 16.0)
		var path := PackedVector3Array()
		for q in 9:
			var a := PI * 0.5 * q / 8.6
			path.append(e + d * (3.45 * cos(a)) + Vector3.UP * (0.70 + 2.58 * pow(sin(a), 0.92)))
		k.cord(path, 0.035, VERDIGRIS.darkened(0.16), 0, 4)
	# painted stars on the inside of the dome, seen from the bench
	for i in 26:
		var a := i * 2.399
		var up := 0.18 + 1.1 * fmod(i * 0.618, 1.0)
		var d: Vector3 = k.radial(a) * cos(up) + Vector3.UP * sin(up)
		k.bead(e + Vector3(d.x * 2.68, 0.40 + d.y * 2.12, d.z * 2.68), 0.045 + 0.03 * (i % 3), 0.05, GOLD.lightened(0.25), k.BRASS)
	var tip := e + Vector3.UP * 3.25
	k.lathe(tip, PackedVector2Array([Vector2(0.34, 0.0), Vector2(0.30, 0.12), Vector2(0.10, 0.22), Vector2(0.09, 0.42), Vector2(0.24, 0.58), Vector2(0.24, 0.66), Vector2(0.08, 0.84), Vector2(0.03, 1.5), Vector2(0.01, 1.7)]), GOLD, 12, k.BRASS)
	# a gilt swallow turns on the tip
	var w := tip + Vector3.UP * 1.45
	for s in [-1.0, 1.0]:
		k.face(w, w + Vector3(0.10, 0.02, 0.16), w + Vector3(s * 0.62, 0.20, -0.18), w + Vector3(0, 0.02, -0.12), GOLD, k.BRASS)
		k.face(w + Vector3(0, 0.02, -0.12), w + Vector3(s * 0.62, 0.20, -0.18), w + Vector3(0.10, 0.02, 0.16), w, GOLD, k.BRASS)
	k.beam(w + Vector3(0, 0, -0.42), w + Vector3(0, 0.02, 0.30), 0.09, GOLD, k.BRASS)
	_stairs(k, c)


func _stair_yaw() -> float:
	return atan2(STAIR_DIR.x, STAIR_DIR.y)


## Where the stair ends: a landing just over the water.
func _landing() -> Vector3:
	return Vector3(ISLE.x + STAIR_DIR.x * 18.6, 0.42, ISLE.y + STAIR_DIR.y * 18.6)


func _stairs(k, c: Vector3) -> void:
	var b := Basis(Vector3.UP, _stair_yaw())
	var from := 4.55
	var to := 17.2
	var foot := _landing()
	var drop := c.y - 0.36 - foot.y
	var n := maxi(8, roundi(drop / 0.17))
	var rest := n / 2                    # a wider step half way
	var run := (to - from - 1.1) / n
	var z := from
	var y := c.y - 0.36
	for i in n:
		var deep := run + (1.1 if i == rest else 0.0)
		y -= drop / n
		k.block(c + b * Vector3(0, 0, z + deep * 0.5) + Vector3.UP * (y - c.y - 0.9), Vector3(2.9, 1.8, deep + 0.02), MARBLE.darkened(0.03 + 0.03 * (i % 2)), b, F.WORN)
		if i % 6 == 0 or i == n - 1:
			for s in [-1.0, 1.0]:
				k.block(c + b * Vector3(s * 1.72, 0, z + run * 3.0) + Vector3.UP * (y - c.y - 0.92), Vector3(0.5, 2.7, run * 6.4), F.SLATE_STONE.lightened(0.16), b, F.FIELD_STONE)
				k.block(c + b * Vector3(s * 1.72, 0, z + run * 3.0) + Vector3.UP * (y - c.y + 0.47), Vector3(0.62, 0.11, run * 6.5), MARBLE, b, F.WORN)
		z += deep
	# the landing, with four mooring posts
	k.block(foot + Vector3.DOWN * 1.6, Vector3(6.4, 3.2, 3.6), F.SLATE_STONE.lightened(0.12), b, F.FIELD_STONE)
	k.block(foot + Vector3.DOWN * 0.03, Vector3(6.6, 0.14, 3.8), MARBLE, b, F.PAVING)
	for s in [-1.0, 1.0]:
		k.beam(foot + b * Vector3(s * 3.0, -2.0, 2.15), foot + b * Vector3(s * 3.0, 0.95, 2.15), 0.17, F.OAK, F.WOOD)
		k.hoop(foot + b * Vector3(s * 3.0, 0.72, 2.15), 0.13, 0.03, F.RED, Basis.IDENTITY, 10, 0)


func _boat_yaw() -> float:
	return atan2(OUT.x, OUT.y)


## The boathouse stands on posts with its open end to the lake.
func _boathouse(k) -> void:
	var b := Basis(Vector3.UP, _boat_yaw())
	var c := Vector3(BOATS.x, 1.0, BOATS.y)
	var half := Vector2(3.3, 4.6)
	var tall := 2.9
	k.block(c - Vector3.UP * 0.08, Vector3(half.x * 2.0 + 0.5, 0.16, half.y * 2.0 + 0.8), F.PALE_WOOD.darkened(0.12), b, F.WOOD)
	for x in [-1.0, 0.0, 1.0]:
		for i in 4:
			var at := c + b * Vector3(x * half.x, 0, lerpf(-half.y, half.y, i / 3.0))
			k.beam(Vector3(at.x, ground(at.x, at.z) - 0.6, at.z), at + Vector3.UP * (tall if x != 0.0 else -0.1), 0.24, F.OAK, F.WOOD)
	# board and batten walls, the land side with a door
	var teal := Color("4f8a93")
	for s in [-1.0, 1.0]:
		k.block(c + b * Vector3(s * half.x, tall * 0.5, 0), Vector3(0.10, tall, half.y * 2.0), teal, b, F.WOOD)
		for i in 14:
			k.beam(c + b * Vector3(s * (half.x + 0.07), 0.05, lerpf(-half.y, half.y, (i + 0.5) / 14.0)), c + b * Vector3(s * (half.x + 0.07), tall, lerpf(-half.y, half.y, (i + 0.5) / 14.0)), 0.075, teal.lightened(0.14), F.WOOD)
		for i in 2:
			var w := c + b * Vector3(s * (half.x + 0.08), 1.62, lerpf(-2.2, 2.2, i))
			var f := b * Basis(Vector3.UP, s * PI * 0.5)
			k.block(w, Vector3(1.30, 1.02, 0.12), F.CREAM, f, F.WOOD)
			for q in 4:
				k.block(w + f * Vector3(-0.29 + 0.58 * (q % 2), -0.22 + 0.44 * (q / 2), 0.05), Vector3(0.50, 0.38, 0.06), Color("9fc3cf"), f, 10, 0.31)
	k.block(c + b * Vector3(0, tall * 0.5, -half.y), Vector3(half.x * 2.0, tall, 0.10), teal, b, F.WOOD)
	for i in 10:
		k.beam(c + b * Vector3(lerpf(-half.x, half.x, (i + 0.5) / 10.0), 0.05, -half.y - 0.07), c + b * Vector3(lerpf(-half.x, half.x, (i + 0.5) / 10.0), tall, -half.y - 0.07), 0.075, teal.lightened(0.14), F.WOOD)
	k.block(c + b * Vector3(0.9, 1.05, -half.y - 0.10), Vector3(1.25, 2.12, 0.10), F.CREAM, b, F.WOOD)
	k.block(c + b * Vector3(0.9, 1.0, -half.y - 0.15), Vector3(1.0, 1.96, 0.06), F.RED.darkened(0.12), b, F.WOOD)
	k.bead(c + b * Vector3(1.26, 1.0, -half.y - 0.22), 0.05, 0.05, GOLD, k.BRASS)
	# the roof: long shingled slopes, the lake gable open with a sunburst of slats
	var over := 0.85
	var rise := 3.3
	var top := c + Vector3.UP * tall
	var slope := rise / half.x
	for s in [-1.0, 1.0]:
		var e0 := top + b * Vector3(s * (half.x + over), -over * slope, -half.y - over)
		var e1 := top + b * Vector3(s * (half.x + over), -over * slope, half.y + over * 1.5)
		var r0 := top + b * Vector3(0, rise, -half.y - over * 0.7)
		var r1 := top + b * Vector3(0, rise, half.y + over * 2.1)
		var t := Vector3.UP * 0.16
		var col := Color("5e7391")
		if s > 0.0:
			k.face(e1 + t, e0 + t, r0 + t, r1 + t, col, F.TILES)
			k.face(e0, e1, r1, r0, F.PALE_WOOD.darkened(0.25), F.WOOD)
			k.face(e0, e0 + t, e1 + t, e1, col.darkened(0.2))
		else:
			k.face(e0 + t, e1 + t, r1 + t, r0 + t, col, F.TILES)
			k.face(e1, e0, r0, r1, F.PALE_WOOD.darkened(0.25), F.WOOD)
			k.face(e1, e1 + t, e0 + t, e0, col.darkened(0.2))
		k.beam(e1 + t * 0.4, r1 + t * 0.4, 0.17, F.CREAM, F.WOOD, 0.30)
		k.beam(e0 + t * 0.4, r0 + t * 0.4, 0.17, F.CREAM, F.WOOD, 0.30)
	k.beam(top + b * Vector3(0, rise + 0.18, -half.y - over * 0.72), top + b * Vector3(0, rise + 0.18, half.y + over * 2.12), 0.20, F.CREAM, F.WOOD)
	for z in [-half.y, half.y]:
		k.beam(top + b * Vector3(-half.x, 0, z), top + b * Vector3(half.x, 0, z), 0.24, F.OAK, F.WOOD)
		k.beam(top + b * Vector3(0, 0, z), top + b * Vector3(0, rise - 0.1, z), 0.18, F.OAK, F.WOOD)
		for i in 7:
			var a := PI * (i + 1) / 8.0
			var far_end := Vector3(cos(a) * half.x, 0, 0)
			far_end.y = maxf(0.0, rise - absf(far_end.x) * slope) * 0.96
			k.beam(top + b * Vector3(0, 0.1, z), top + b * Vector3(far_end.x * 0.98, maxf(0.35, far_end.y), z), 0.09, F.PALE_WOOD, F.WOOD)
	var g := top - b * Vector3(0, 0, half.y)
	k.face(g + b * Vector3(half.x, 0, 0), g + b * Vector3(-half.x, 0, 0), g + Vector3.UP * rise, g + Vector3.UP * rise, teal.darkened(0.08), F.WOOD)


func _jetty(k) -> void:
	var b := Basis(Vector3.UP, _boat_yaw())
	var a := Vector3(BOATS.x, 0.86, BOATS.y) + b * Vector3(0, 0, 4.9)
	var n := int(JETTY / 0.62)
	for i in n:
		var tone: float = 0.05 * sin(i * 2.1) + 0.03 * sin(i * 0.7)
		k.block(a + b * Vector3(0.02 * sin(i * 1.7), 0, i * 0.62 + 0.3), Vector3(1.95, 0.09, 0.56), F.PALE_WOOD.lightened(tone + 0.02), b, F.WOOD)
	for s in [-1.0, 1.0]:
		k.beam(a + b * Vector3(s * 0.78, -0.13, 0), a + b * Vector3(s * 0.78, -0.13, JETTY), 0.16, F.OAK, F.WOOD)
		for i in 11:
			var p := a + b * Vector3(s * 1.0, 0, i * 3.05 + 0.4)
			k.beam(Vector3(p.x, ground(p.x, p.z) - 0.5, p.z), p + Vector3.UP * (0.55 if i % 2 else 0.12), 0.19, F.OAK, F.WOOD)
			if i % 2:
				k.hoop(p + Vector3.UP * 0.40, 0.125, 0.028, Color("d8c08c"), Basis.IDENTITY, 10, 0)
	var e := _jetty_end()
	k.block(e + Vector3.DOWN * 0.0, Vector3(5.2, 0.12, 4.4), F.PALE_WOOD.lightened(0.03), b, F.WOOD)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var p := e + b * Vector3(x * 2.45, 0, z * 2.05)
			k.beam(Vector3(p.x, ground(p.x, p.z) - 0.5, p.z), p + Vector3.UP * 0.75, 0.21, F.OAK, F.WOOD)


func _jetty_end() -> Vector3:
	return Vector3(BOATS.x, 0.86, BOATS.y) + Basis(Vector3.UP, _boat_yaw()) * Vector3(0, 0, 4.9 + JETTY + 2.0)


# ---- near ------------------------------------------------------------------------------------------------------------
func near() -> void:
	_isle(part("isle", {"to": 420.0}))
	_shore(part("shore", {"to": 380.0}))
	_terrace(part("terrace", {"to": 520.0}))
	_lamps(part("lamps", {"to": 300.0, "shadow": false}))
	_lotus()
	_reeds()
	_walls()


func _isle(k) -> void:
	var c := Vector3(ISLE.x, _floor() + 0.18, ISLE.y)
	# a shallow bowl on a foot in the middle, water in it
	k.lathe(c, PackedVector2Array([Vector2(0.42, 0.0), Vector2(0.38, 0.10), Vector2(0.16, 0.20), Vector2(0.14, 0.62), Vector2(0.52, 0.80), Vector2(0.66, 0.94), Vector2(0.60, 0.96), Vector2(0.10, 0.84)]), MARBLE, 22)
	k.lathe(c + Vector3.UP * 0.92, PackedVector2Array([Vector2(0.59, 0.0), Vector2(0.01, 0.0)]), Color("8ed0dc"), 22, k.SPRAY)
	# benches between the columns, all but the side of the stair
	for i in range(1, 8):
		if i == 4:
			continue
		var a := TAU * i / 8.0 + _stair_yaw()
		F.bench(k, c + k.radial(a) * 2.95, a + PI, 1.55, Color("6f9fc0") if i % 2 else F.CREAM)
	# urns at the head and the foot of the stair, roses up two columns
	var b := Basis(Vector3.UP, _stair_yaw())
	for s in [-1.0, 1.0]:
		k.pot(c + b * Vector3(s * 2.0, -0.55, 4.5), 1.5, 3 if s > 0 else 8, Color("f0a7bd"))
		k.pot(_landing() + b * Vector3(s * 2.6, 0.04, -1.2), 1.5, 5 if s > 0 else 2, F.CREAM)
	for i in [2, 6]:
		var at: Vector3 = c + k.radial(TAU * (i + 0.5) / 8.0 + _stair_yaw()) * 3.26
		k.ivy(at + Vector3.UP * 3.4, 3.2, i * 3, k.radial(TAU * (i + 0.5) / 8.0 + _stair_yaw()))
	# boulders along the isle's edge
	for i in 26:
		var a := TAU * i / 26.0 + 0.3 * sin(i * 5.1)
		var r := 9.0
		while r < 24.0 and ground(ISLE.x + sin(a) * r, ISLE.y + cos(a) * r) > 0.25:
			r += 0.4
		var p := on_ground(ISLE.x + sin(a) * r, ISLE.y + cos(a) * r)
		if Vector2(p.x - _landing().x, p.z - _landing().z).length() < 5.0:
			continue
		_boulder(k, p, 0.5 + 0.55 * fmod(i * 0.618, 1.0), i)
	F.punt(k, _landing() + b * Vector3(1.2, -0.44, 3.1), _stair_yaw() + PI * 0.5 + 0.08, 4.8, 1.2, Color("3f6d86"))


func _boulder(k, p: Vector3, r: float, seed: int) -> void:
	var n := 7
	var prof := [[1.0, -0.5], [1.08, 0.05], [0.82, 0.42], [0.34, 0.62], [0.01, 0.66]]
	var turn := Basis(Vector3.UP, seed * 1.7).scaled(Vector3(1.25, 0.85, 0.95) * r)
	for j in prof.size() - 1:
		for i in n:
			var q := []
			for e in [[j, i], [j, i + 1], [j + 1, i + 1], [j + 1, i]]:
				var a: float = TAU * (int(e[1]) % n) / n
				var w: float = 1.0 + 0.16 * sin((int(e[1]) % n) * 2.3 + seed) + 0.09 * sin(e[0] * 3.1 + (int(e[1]) % n) * 1.3 + seed)
				q.append(p + turn * (k.radial(a) * prof[e[0]][0] * w + Vector3.UP * prof[e[0]][1]))
			k.face(q[0], q[1], q[2], q[3], Color("a9a59a").darkened(0.14 if j == 0 else 0.0).lightened(0.06 * sin(i + seed)), F.WORN)


func _shore(k) -> void:
	var b := Basis(Vector3.UP, _boat_yaw())
	var c := Vector3(BOATS.x, 1.0, BOATS.y)
	# inside the boathouse: a boat being painted, oars on the wall, pots
	for z in [-1.2, 1.5]:
		k.beam(c + b * Vector3(-2.2, 0.02, z), c + b * Vector3(-0.2, 0.02, z), 0.13, F.OAK, F.WOOD, 0.9)
	F.punt(k, c + b * Vector3(-1.25, 0.50, 0.1), _boat_yaw(), 4.8, 1.2, F.RED.darkened(0.08))
	for i in 4:
		var x := 3.12
		k.beam(c + b * Vector3(x, 0.9 + 0.32 * i, -3.2), c + b * Vector3(x, 0.9 + 0.32 * i, -0.4), 0.05, F.PALE_WOOD, F.WOOD)
		k.block(c + b * Vector3(x, 0.9 + 0.32 * i, 0.0), Vector3(0.04, 0.19, 0.85), [F.RED, F.CREAM, Color("4f8a93"), GOLD][i], b, F.WOOD)
	k.pot(c + b * Vector3(2.4, 0.02, 3.8), 0.9, 4, F.CREAM)
	for i in 3:
		k.lathe(c + b * Vector3(2.2 - 0.5 * i, 0.0, -3.7), PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.18, 0.32), Vector2(0.15, 0.33)]), [F.RED, Color("4f8a93"), F.CREAM][i], 12, k.BRASS)
	# the path up to the door, a finger post
	F.stones(k, [Vector2(62, 262), Vector2(74, 283), Vector2(88, 298), Vector2(92.5, 305.5)], ground, 1.15, 0.52)
	F.signpost(k, on_ground(60.5, 261.0), [_boat_yaw(), _boat_yaw() + PI * 0.7])
	F.steps(k, c + b * Vector3(0.9, 0.0, -5.05), _boat_yaw() + PI, 1.7, 4)
	# at the end of the jetty: a bench, two boats alongside, a fishing rod somebody left
	var e := _jetty_end()
	F.bench(k, e + b * Vector3(0, 0.05, 1.35), _boat_yaw() + PI, 1.9)
	F.punt(k, e + b * Vector3(3.5, -0.88, -0.6), _boat_yaw() + 0.07, 4.8, 1.2, Color("3f6d86"))
	F.punt(k, e + b * Vector3(-3.5, -0.88, 0.7), _boat_yaw() + PI - 0.10, 4.6, 1.15, Color("7a9a4e"))
	k.beam(e + b * Vector3(-1.9, 0.1, 1.9), e + b * Vector3(-2.1, 1.7, 4.3), 0.028, F.PALE_WOOD, F.WOOD)
	k.lathe(e + b * Vector3(-1.5, 0.05, 1.6), PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.21, 0.30), Vector2(0.18, 0.31)]), F.THATCH, 12, F.STRAW)
	# the western beach: a bench of driftwood, a heap of flat stones, the post with the tally
	var h := on_ground(BEACH.x - 3.6, BEACH.y - 3.4)
	k.cord(PackedVector3Array([h + Vector3(-1.45, 0.30, 0.62), h + Vector3(-0.6, 0.37, 0.12), h + Vector3(0.4, 0.40, -0.30), h + Vector3(1.25, 0.36, -0.82)]), 0.17, Color("b8a892"), F.WOOD, 9)
	k.bead(h + Vector3(-1.45, 0.30, 0.62), 0.175, 0.12, Color("d2c4ac"), F.WOOD)
	k.bead(h + Vector3(1.25, 0.36, -0.82), 0.175, 0.12, Color("d2c4ac"), F.WOOD)
	k.cord(PackedVector3Array([h + Vector3(0.7, 0.40, -0.45), h + Vector3(1.0, 0.62, -0.30), h + Vector3(1.15, 0.92, -0.32)]), 0.055, Color("b8a892"), F.WOOD, 6)
	for q in [Vector3(-0.8, 0, 0.25), Vector3(0.7, 0, -0.5)]:
		k.lathe(h + q - Vector3.UP * 0.2, PackedVector2Array([Vector2(0.24, 0), Vector2(0.26, 0.3), Vector2(0.16, 0.42)]), F.SLATE_STONE, 7, F.WORN)
	var s := on_ground(BEACH.x + 0.4, BEACH.y - 1.3)
	for i in 15:
		var a := i * 2.4
		var r := 0.10 + 0.11 * sqrt(i)
		k.lathe(s + k.radial(a) * r + Vector3.UP * (0.02 + 0.10 * maxf(0.0, 1.0 - r * 1.6)), PackedVector2Array([Vector2(0.10, 0), Vector2(0.135, 0.02), Vector2(0.09, 0.045), Vector2(0.01, 0.05)]),
			F.SLATE_STONE.lightened(0.05 * sin(i * 1.9)), 8, F.WORN, Basis(Vector3.UP, a).scaled(Vector3(1.2, 1, 0.9)))
	var t := on_ground(BEACH.x - 1.6, BEACH.y - 2.6)
	k.beam(t - Vector3.UP * 0.4, t + Vector3.UP * 1.65, 0.13, F.OAK, F.WOOD)
	k.block(t + Vector3(0.06, 1.35, 0.06), Vector3(0.92, 0.60, 0.05), F.PALE_WOOD.lightened(0.12), Basis(Vector3.UP, PI * 0.35), F.WOOD)
	for i in 5:
		k.block(t + Vector3(0.06, 1.35, 0.06) + Basis(Vector3.UP, PI * 0.35) * Vector3(-0.30 + 0.15 * i, 0.02, 0.035), Vector3(0.022, 0.26, 0.012), F.DARK_OAK, Basis(Vector3.UP, PI * 0.35))


func _view_y() -> float:
	var y := 0.0
	for i in 12:
		var a := TAU * i / 12.0
		y = maxf(y, ground(VIEW.x + sin(a) * 3.9, VIEW.y + cos(a) * 3.9))
	return y + 0.06


func _terrace(k) -> void:
	var c := Vector3(VIEW.x, _view_y(), VIEW.y)
	k.lathe(c, PackedVector2Array([Vector2(4.7, -5.5), Vector2(4.35, 0.0), Vector2(4.35, 0.10), Vector2(4.1, 0.12)]), F.SLATE_STONE, 32, F.FIELD_STONE)
	k.lathe(c, PackedVector2Array([Vector2(4.12, 0.12), Vector2(0.01, 0.12)]), Color("cbbba4"), 32, F.PAVING)
	# a low wall on the lake's side with a brass rail
	var turn := atan2(160.0 - VIEW.x, 402.0 - VIEW.y)
	for i in 13:
		var a: float = turn + lerpf(-1.25, 1.25, (i + 0.5) / 13.0)
		k.block(c + k.radial(a) * 4.02 + Vector3.UP * 0.36, Vector3(0.84, 0.50, 0.42), F.SLATE_STONE.lightened(0.08), Basis(Vector3.UP, a), F.WORN)
	for i in 14:
		var a := turn + lerpf(-1.25, 1.25, i / 13.0)
		if i % 3 == 0 or i == 13:
			k.beam(c + k.radial(a) * 4.02 + Vector3.UP * 0.6, c + k.radial(a) * 4.02 + Vector3.UP * 1.06, 0.045, F.IRON, k.BRASS)
	var rail := PackedVector3Array()
	for i in 27:
		rail.append(c + k.radial(turn + lerpf(-1.25, 1.25, i / 26.0)) * 4.02 + Vector3.UP * 1.06)
	k.cord(rail, 0.035, GOLD, k.BRASS, 6)
	F.bench(k, c + k.radial(turn + PI) * 1.9 + Vector3.UP * 0.12, turn, 2.3, Color("6f9fc0"))
	k.lathe(c + k.radial(turn + PI - 0.95) * 2.5 + Vector3.UP * 0.12, PackedVector2Array([Vector2(0.30, 0.0), Vector2(0.10, 0.12), Vector2(0.09, 0.62), Vector2(0.46, 0.68), Vector2(0.46, 0.74), Vector2(0.01, 0.75)]), MARBLE, 16)
	# the peaks cast in brass on a slab, with a line to each
	var slab: Vector3 = c + k.radial(turn + 0.55) * 3.1 + Vector3.UP * 0.12
	k.lathe(slab, PackedVector2Array([Vector2(0.26, 0.0), Vector2(0.16, 0.14), Vector2(0.14, 0.82)]), F.SLATE_STONE, 12, F.WORN)
	var tilt := Basis(Vector3.UP, turn + 0.2) * Basis(Vector3.RIGHT, 0.5)
	k.block(slab + Vector3.UP * 0.90, Vector3(0.95, 0.07, 0.62), F.SLATE_STONE.lightened(0.1), tilt, F.WORN)
	for i in 5:
		var h: float = [0.10, 0.19, 0.13, 0.08, 0.11][i]
		var at: Vector3 = slab + Vector3.UP * 0.90 + tilt * Vector3(-0.34 + 0.17 * i, 0.045, 0.05)
		k.face(at + tilt * Vector3(-0.09, 0, 0.0), at + tilt * Vector3(0.09, 0, 0.0), at + tilt * Vector3(0.0, 0, -h * 1.4), at + tilt * Vector3(0.0, 0, -h * 1.4), GOLD, k.BRASS)
	F.stones(k, [Vector2(158, 566), Vector2(154, 548), Vector2(152.5, 531), Vector2(152, 524)], ground, 1.15, 0.50)
	F.signpost(k, on_ground(160.0, 567.0), [atan2(-6.0, -40.0)])


func _lamps(k) -> void:
	var b := Basis(Vector3.UP, _stair_yaw())
	for s in [-1.0, 1.0]:
		F.path_lamp(k, _landing() + b * Vector3(s * 2.75, 0.04, 1.35), 1.0)
		F.path_lamp(k, Vector3(ISLE.x, _floor() - 0.36, ISLE.y) + b * Vector3(s * 1.95, 0.2, 5.6), 0.9)
	k.beam(Vector3(ISLE.x, _floor() + 3.1, ISLE.y), Vector3(ISLE.x, _floor() + 6.2, ISLE.y), 0.025, GOLD, k.BRASS)
	k.lamp(Vector3(ISLE.x, _floor() + 2.85, ISLE.y), 1.35)
	var y := Basis(Vector3.UP, _boat_yaw())
	var e := _jetty_end()
	for s in [-1.0, 1.0]:
		k.lamp(e + y * Vector3(s * 2.45, 1.02, 2.05), 0.95)
	for i in 3:
		var p := Vector3(BOATS.x, 0.86, BOATS.y) + y * Vector3(1.0 if i % 2 else -1.0, 0.86, 4.9 + 6.5 + 9.15 * i)
		k.lamp(p, 0.8)
	k.beam(Vector3(BOATS.x, 5.0, BOATS.y) + y * Vector3(0, 0, 5.5), Vector3(BOATS.x, 4.1, BOATS.y) + y * Vector3(0, 0, 5.5), 0.03, F.IRON, k.BRASS)
	k.lamp(Vector3(BOATS.x, 3.9, BOATS.y) + y * Vector3(0, 0, 5.5), 1.1)
	F.path_lamp(k, on_ground(BEACH.x - 5.0, BEACH.y - 1.0), 1.6, false)
	F.path_lamp(k, Vector3(VIEW.x, _view_y() + 0.1, VIEW.y) + k.radial(atan2(160.0 - VIEW.x, 402.0 - VIEW.y) + PI + 0.8) * 3.5, 0.95)


## A clump of lotus round the origin at the water's level: leaves that float, leaves that stand, now and then a flower.
## A group of lotus leaves with its flowers. plain: as it is drawn from afar, a leaf of three triangles, a flower of one ring.
func _clump(flowers: int, seed: int, plain := false) -> ArrayMesh:
	var k = Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in 6:
		var a := i * 2.4 + rng.randf() * 0.6
		var r := 0.12 + 0.24 * sqrt(i + 0.3) * 1.25
		var up := 0.03 + 0.012 * i if i < 3 else rng.randf_range(0.26, 0.66)
		var c: Vector3 = k.radial(a) * r * 1.35 + Vector3.UP * up
		var size := rng.randf_range(0.30, 0.46)
		var tone := Color("5f9a55").lerp(Color("8dbb62"), rng.randf())
		if up > 0.2 and not plain:
			F.blade(k, Vector3(c.x * 0.8, -0.3, c.z * 0.8), c * Vector3(0.2, 1, 0.2) + Vector3.UP * 0.3, 0.016, Color("6d9b52"))
		var lean := Basis(Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized(), 0.0 if up < 0.2 else rng.randf_range(0.10, 0.34))
		var n := 9 if not plain else 5
		var from := rng.randf() * TAU
		for q in n:
			if up < 0.2 and q == n - 1:
				continue                  # the slit of a floating leaf
			var d0: Vector3 = k.radial(from + TAU * q / n)
			var d1: Vector3 = k.radial(from + TAU * (q + 1) / n)
			var dish := 0.02 if up < 0.2 else 0.12
			var m0: Vector3 = lean * (d0 * size * 0.55 + Vector3.UP * dish * 0.25)
			var m1: Vector3 = lean * (d1 * size * 0.55 + Vector3.UP * dish * 0.25)
			var e0: Vector3 = lean * (d0 * size + Vector3.UP * dish)
			var e1: Vector3 = lean * (d1 * size + Vector3.UP * dish)
			if plain:
				F.tri(k, c, c + e0, c + e1, tone.lightened(0.03), k.GREEN)
				continue
			F.tri(k, c, c + m0, c + m1, tone.lightened(0.10), k.GREEN)
			k.face(c + m0, c + e0, c + e1, c + m1, tone, k.GREEN)
	for i in flowers:
		var a := 1.1 + i * 2.7
		var c: Vector3 = k.radial(a) * 0.36 + Vector3.UP * (0.52 + 0.22 * i)
		if not plain:
			F.blade(k, Vector3(c.x * 0.7, -0.3, c.z * 0.7), c * Vector3(0.3, 1, 0.3) + Vector3.UP * 0.3, 0.014, Color("6d9b52"))
			k.lathe(c, PackedVector2Array([Vector2(0.02, 0.0), Vector2(0.05, 0.05), Vector2(0.03, 0.09), Vector2(0.004, 0.09)]), Color("f0cf62"), 6)
		for ring in [1] if plain else [0, 1, 2]:
			var many: int = [8, 7, 5][ring]
			for q in many:
				var d: Vector3 = k.radial(TAU * (q + 0.5 * ring) / many)
				var tip: Vector3 = c + d * [0.27, 0.21, 0.13][ring] + Vector3.UP * [0.07, 0.17, 0.23][ring]
				F.petal(k, c, tip, 0.135, Color("f7b9cf").lerp(Color("fff1f2"), 0.25 * ring), (Vector3.UP - d * 0.6 * ring).normalized())
	return k.build()


func _lotus() -> void:
	var rows := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.028
	var gap := 1.45 if not low else 2.3
	for area in [Rect2(-60, 350, 118, 96), Rect2(118, 292, 86, 26), Rect2(196, 372, 46, 46)]:
		var z: float = area.position.y
		while z < area.end.y:
			var x: float = area.position.x
			while x < area.end.x:
				var at := Vector2(x + rng.randf_range(-0.6, 0.6), z + rng.randf_range(-0.6, 0.6))
				x += gap
				var depth := -ground(at.x, at.y)
				if depth < 0.30 or depth > 2.1:
					continue
				var some := n.get_noise_2d(at.x, at.y) + 0.10 - 0.16 * absf(depth - 1.0)
				if some < 0.0 or rng.randf() > 0.25 + some * 4.0:
					continue
				# open water where the stones run, at the jetty and the landing
				if at.distance_to(BEACH) < 24.0 or _off_line(at) < 7.0 or at.distance_to(Vector2(_landing().x, _landing().z)) < 7.0:
					continue
				var pick := 0 if rng.randf() < 0.62 else (1 if rng.randf() < 0.7 else 2)
				rows[pick].append_array(row_of(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5)), Vector3(at.x, 0.03, at.y))))
			z += gap
	for i in 3:
		sow("lotus %d" % i, _clump(i, 31 + i), rows[i], {"to": 190.0 if not low else 90.0, "cell": 90.0, "shadow": false, "lite": _clump(i, 31 + i, true), "fine": 48.0})


## Distance from the line the stones take over the water (m); large behind the beach.
func _off_line(p: Vector2) -> float:
	var d := _aim()
	var v := p - BEACH
	var along := v.dot(d)
	return absf(v.cross(d)) - along * 0.16 if along > 0.0 and along < 90.0 else 99.0


func _reed(plain := false) -> ArrayMesh:
	var k = Kit.new()
	for i in 5 if plain else 9:
		var d: Vector3 = k.radial(i * 2.4)
		F.blade(k, d * 0.10 * (i % 3), d * (0.18 + 0.06 * (i % 4)) + Vector3.UP * (1.15 + 0.28 * sin(i * 3.0)), 0.045 if plain else 0.031, Color("7fa64a") if i % 2 else Color("a3b75c"), d)
	for i in 1 if plain else 3:
		var d: Vector3 = k.radial(i * 2.1 + 0.4)
		var c: Vector3 = d * 0.16 + Vector3.UP * (1.42 - 0.13 * i)
		F.blade(k, d * 0.05, c - d * 0.05, 0.010, Color("93a854"))
		k.lathe(c - Vector3.UP * 0.04, PackedVector2Array([Vector2(0.012, 0), Vector2(0.034, 0.03), Vector2(0.034, 0.21), Vector2(0.006, 0.27)]), Color("7b4f2f"), 3 if plain else 5)
	return k.build()


func _reeds() -> void:
	var rows := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40
	var n := FastNoiseLite.new()
	n.seed = 21
	n.frequency = 0.045
	var gap := 1.2 if not low else 2.0
	var z := 285.0
	while z < 480.0:
		var x := -70.0
		while x < 400.0:
			var at := Vector2(x + rng.randf_range(-0.5, 0.5), z + rng.randf_range(-0.5, 0.5))
			x += gap
			if n.get_noise_2d(at.x, at.y) < 0.14:
				continue
			var y := ground(at.x, at.y)
			if y < -0.55 or y > 0.22 or rng.randf() < 0.35:
				continue
			if at.distance_to(BEACH) < 15.0 or _off_line(at) < 5.0 or at.distance_to(Vector2(_landing().x, _landing().z)) < 6.0 or at.distance_to(BOATS + OUT * 6.0) < 9.0:
				continue
			rows.append_array(row_of(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1, 1, 1) * rng.randf_range(0.75, 1.35)), Vector3(at.x, y - 0.05, at.y))))
		z += gap
	sow("reeds", _reed(), rows, {"to": 120.0 if not low else 60.0, "cell": 90.0, "shadow": false, "lite": _reed(true), "fine": 48.0})


## The stair as a slope to walk on.
func _walls() -> void:
	var b := Basis(Vector3.UP, _stair_yaw())
	var a := Vector3(ISLE.x, _floor() - 0.30, ISLE.y) + b * Vector3(0, 0, 4.4)
	var e := _landing() + b * Vector3(0, 0.04, -1.5)
	var w := b * Vector3(1.5, 0, 0)
	var low_edge := Vector3.DOWN * 1.5
	solid_faces(PackedVector3Array([a - w, a + w, e + w, a - w, e + w, e - w,
		a + w, a + w + low_edge, e + w, e + w, a + w + low_edge, e + w + low_edge, a - w, e - w, a - w + low_edge, e - w, e - w + low_edge, a - w + low_edge]))


# ---- alive -----------------------------------------------------------------------------------------------------------
func wake() -> void:
	var c := Vector3(ISLE.x, _floor(), ISLE.y)
	solid_cylinder(c - Vector3.UP * 4.5, 4.8, 4.14)
	solid_cylinder(c - Vector3.UP * 0.4, 4.35, 0.40)
	solid_cylinder(c - Vector3.UP * 0.4, 3.95, 0.58)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0 + _stair_yaw()
		solid_cylinder(c + Vector3(sin(a), 0, cos(a)) * 3.02, 0.30, 3.7)
	solid_cylinder(c, 0.6, 1.1)
	var s := Basis(Vector3.UP, _stair_yaw())
	solid_box(Transform3D(s, _landing() - Vector3.UP * 1.6), Vector3(6.6, 3.28, 3.8))
	var b := Basis(Vector3.UP, _boat_yaw())
	var h := Vector3(BOATS.x, 1.0, BOATS.y)
	solid_box(Transform3D(b, h - Vector3.UP * 0.15), Vector3(7.1, 0.30, 10.0))
	for q in [-1.0, 1.0]:
		solid_box(Transform3D(b, h + b * Vector3(q * 3.3, 1.45, 0)), Vector3(0.2, 2.9, 9.2))
	solid_box(Transform3D(b, h + b * Vector3(-1.5, 1.45, -4.6)), Vector3(3.6, 2.9, 0.2))
	solid_box(Transform3D(b, h + b * Vector3(2.45, 1.45, -4.6)), Vector3(1.7, 2.9, 0.2))
	solid_box(Transform3D(b, h + b * Vector3(-1.25, 0.45, 0.1)), Vector3(1.3, 0.95, 4.6))
	solid_box(Transform3D(b, Vector3(BOATS.x, 0.78, BOATS.y) + b * Vector3(0, 0, 4.9 + JETTY * 0.5)), Vector3(1.95, 0.25, JETTY + 0.6))
	solid_box(Transform3D(b, _jetty_end() - Vector3.UP * 0.07), Vector3(5.2, 0.26, 4.4))
	solid_cylinder(Vector3(VIEW.x, _view_y() - 5.5, VIEW.y), 4.3, 5.62)
	guests("dragonflies", PackedVector2Array([Vector2(12, 372), Vector2(-20, 392), Vector2(26, 384), Vector2(150, 303)]), 8.0, 18.5)
	guests("frogs", PackedVector2Array([Vector2(-2, 378), Vector2(-30, 410), Vector2(60, 338), Vector2(136, 300)]), 17.0, 6.0)
	guests("cranes", PackedVector2Array([Vector2(-12, 366), Vector2(-38, 404), Vector2(118, 318), Vector2(66, 330)]), 5.0, 19.0)
	guests("glowmoths", PackedVector2Array([Vector2(214, 384), Vector2(-20, 384), Vector2(84, 318)]), 19.0, 4.5)
	guests("fish", PackedVector2Array([Vector2(118, 344), Vector2(60, 372), Vector2(206, 420)]), 5.0, 20.0)
	_bells()
	_stone = MeshInstance3D.new()
	var k = Kit.new()
	k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.01, -0.022), Vector2(0.07, -0.018), Vector2(0.095, 0.0), Vector2(0.07, 0.018), Vector2(0.01, 0.022)]), F.SLATE_STONE.lightened(0.1), 12, F.WORN)
	_stone.mesh = k.build()
	_stone.material_override = _finish("paint")
	_stone.visible = false
	near_root.add_child(_stone)
	var hoop = Kit.new()
	hoop.hoop(Vector3.ZERO, 0.985, 0.016, Color.WHITE, Basis.IDENTITY, 40, 0)
	var round_one: ArrayMesh = hoop.build()
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = round_one
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.86, 0.52, 0.95) if i else Color(1, 1, 1, 0.55)
		m.no_depth_test = true
		ring.material_override = m
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		near_root.add_child(ring)
		_rings.append(ring)
	_glints = MultiMeshInstance3D.new()
	var spots := MultiMesh.new()
	spots.transform_format = MultiMesh.TRANSFORM_3D
	spots.use_colors = true
	var flat := PlaneMesh.new()
	flat.size = Vector2(2.0, 2.0)
	spots.mesh = flat
	spots.instance_count = GLINTS * 2
	spots.visible_instance_count = 0
	_glints.multimesh = spots
	_glints.material_override = _glint
	_glints.custom_aabb = AABB(Vector3(BEACH.x - 90.0, -1.0, BEACH.y - 90.0), Vector3(180.0, 3.0, 180.0))
	_glints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_root.add_child(_glints)
	phase = 0
	hotspot(on_ground(BEACH.x, BEACH.y, 0.8), 6.0, "regions.mirror_lake.take", use)
	_grip = _hot[-1]


func _aim() -> Vector2:
	return (ISLE - BEACH).normalized()


func _bells() -> void:
	bells.clear()
	var d := _aim()
	for b: Array in BELLS:
		var p := BEACH + d.rotated(b[1]) * float(b[0])
		bells.append([Vector3(p.x, 0.0, p.y), 0.0, false])
	var k = Kit.new()
	k.hoop(Vector3.ZERO, 0.42, 0.10, F.RED, Basis.IDENTITY, 18, 0)
	for i in 4:
		var a: Vector3 = k.radial(TAU * i / 4.0)
		k.hoop(a * 0.42, 0.115, 0.022, F.CREAM, Basis(Vector3.UP.cross(a).normalized(), a, Vector3.UP).orthonormalized(), 8, 0)
		k.beam(a * 0.40, Vector3.UP * 1.18 + a * 0.05, 0.035, GOLD, k.BRASS)
	k.beam(Vector3.UP * 1.18, Vector3.UP * 0.92, 0.02, GOLD, k.BRASS)
	k.lathe(Vector3.UP * 0.50, PackedVector2Array([Vector2(0.21, 0.0), Vector2(0.18, 0.05), Vector2(0.155, 0.24), Vector2(0.09, 0.38), Vector2(0.02, 0.42)]), Color("bfe6ea"), 14, k.LAMP)
	k.bead(Vector3.UP * 0.50, 0.035, 0.06, GOLD, k.BRASS)
	k.bead(Vector3.UP * 1.24, 0.06, 0.09, GOLD, k.BRASS)
	_bell_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = k.build()
	mm.instance_count = bells.size()
	_bell_mm.multimesh = mm
	_bell_mm.material_override = _finish("paint")
	_bell_mm.visibility_range_end = 260.0
	near_root.add_child(_bell_mm)
	_place_bells(0.0)


func _place_bells(dt: float) -> void:
	_t += dt
	for i in bells.size():
		var b: Array = bells[i]
		b[1] = maxf(0.0, float(b[1]) - dt * 0.4)
		var sway := 0.05 * sin(_t * 1.1 + i * 1.9) + 0.45 * float(b[1]) * sin(_t * 9.0)
		var lean := Basis(Vector3(cos(i * 2.0), 0, sin(i * 2.0)), sway)
		_bell_mm.multimesh.set_instance_transform(i, Transform3D(lean, b[0] + Vector3.UP * (0.02 + 0.03 * sin(_t * 1.4 + i * 2.3))))


func begin() -> void:
	var st := state()
	if not (st.get("bells") is Array):
		st["bells"] = []
	for i in bells.size():
		bells[i][2] = st.bells.has(float(i)) or st.bells.has(i)


func sleep() -> void:
	phase = 0
	bells.clear()
	_rings.clear()
	_stone = null
	_bell_mm = null
	_glints = null
	_grip = null


# ---- skipping stones -------------------------------------------------------------------------------------------------
## The interact key on the beach: take a stone, then let it go.
func use() -> void:
	var P = G.sys("player")
	if P == null or phase == 2:
		return
	if phase == 0:
		phase = 1
		swing = 0.0
		P.act("pickup")
		_prompt("regions.mirror_lake.throw")
		_sfx("step_stone", Vector3(BEACH.x, 1.0, BEACH.y), 0.7, 1.3)
		return
	P.act("cast_throw")
	var way := _way(P.pos)
	throw(way[0], way[1], way[2], spin_now())


## Where the stone leaves her hand, which way and how steeply: as she looks.
func _way(her: Vector3) -> Array:
	var cam: Camera3D = near_root.get_viewport().get_camera_3d()
	var look := -cam.global_basis.z if cam else Vector3(_aim().x, 0.0, _aim().y)
	var flat := Vector2(look.x, look.z).normalized()
	return [her + Vector3(flat.x * 0.5, 1.05, flat.y * 0.5), flat, clampf(look.y + 0.14, 0.03, 0.30)]


## How good the moment is: 1 when the moving ring lies on the fixed one.
func spin_now() -> float:
	return clampf(1.0 - absf(_ring_r() - HOLD) / 0.30, 0.0, 1.0)


func _ring_r() -> float:
	return 0.13 + 0.54 * (0.5 - 0.5 * cos(swing / SWEEP * TAU))


func throw(from: Vector3, dir: Vector2, up: float, spin: float) -> void:
	_spin = spin
	_pos = from
	_vel = _start(dir, up, spin)
	hops = 0
	phase = 2
	_prompt("regions.mirror_lake.take")
	_sfx("throw", from, 0.7, 1.2)


static func _start(dir: Vector2, up: float, spin: float) -> Vector3:
	var v := lerpf(13.0, 24.0, spin)
	return Vector3(dir.x * v, up * v * 0.5, dir.y * v)


## Its speed after it has touched the water; ZERO: too slow or too steep, it goes under.
static func _off(v: Vector3, spin: float) -> Vector3:
	var run := Vector2(v.x, v.z).length()
	if run < 4.2 or -v.y / run > 0.62:
		return Vector3.ZERO
	var keep := lerpf(0.80, 0.90, spin)
	return Vector3(v.x * keep, maxf(1.0, -v.y * 0.42) + run * 0.045, v.z * keep)


## Where a stone let go like this would touch the water.
func touches(from: Vector3, dir: Vector2, up: float, spin: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var p := from
	var v := _start(dir, up, spin)
	while out.size() < GLINTS:
		var t := (v.y + sqrt(v.y * v.y + 19.6 * maxf(p.y, 0.0))) / 9.8
		p = Vector3(p.x + v.x * t, 0.0, p.z + v.z * t)
		v = _off(Vector3(v.x, v.y - 9.8 * t, v.z), spin)
		if v == Vector3.ZERO or ground(p.x, p.z) >= -0.04:
			break
		out.append(p)
	return out


func _prompt(key: String) -> void:
	if _grip:
		_grip.o.prompt = G.t(key)


func _sfx(name: String, at: Vector3, vol: float, pitch: float) -> void:
	var a = G.sys("audio")
	if a:
		a.sfx(name, {"pos": at, "vol": vol, "pitch": pitch})


func tick(dt: float, her: Vector3) -> void:
	if _bell_mm:
		_place_bells(dt)
	if phase == 1:
		swing = fmod(swing + dt, SWEEP)
		if Vector2(her.x - BEACH.x, her.z - BEACH.y).length() > 9.0 or G.mode != "play":
			phase = 0
			_prompt("regions.mirror_lake.take")
	_show_rings(her)
	if phase == 2:
		fly(dt)


func _show_rings(her: Vector3) -> void:
	if _rings.size() < 2:
		return
	var on := phase == 1
	for r in _rings:
		r.visible = on
	if _stone:
		_stone.visible = phase > 0
	if _glints and not on:
		_glints.multimesh.visible_instance_count = 0
	if not on:
		return
	var cam: Camera3D = near_root.get_viewport().get_camera_3d()
	if cam == null:
		return
	var P = G.sys("player")
	var side := cam.global_basis.x
	var at := her + Vector3.UP * 1.12 + side * 0.42 - cam.global_basis.z * 0.25
	_stone.global_position = at
	_stone.rotation = Vector3(0.5, swing * 3.0, 0.2)
	var face := cam.global_basis * Basis(Vector3.RIGHT, PI * 0.5)
	_rings[0].global_transform = Transform3D(face.scaled(Vector3.ONE * HOLD), at)
	_rings[1].global_transform = Transform3D(face.scaled(Vector3.ONE * _ring_r()), at)
	var hue := Color(1.0, 0.86, 0.52, 0.95).lerp(Color(0.55, 1.0, 0.86, 1.0), smoothstep(0.75, 1.0, spin_now()))
	_rings[1].material_override.albedo_color = hue
	var way := _way(her)
	var spots := touches(way[0], way[1], way[2], spin_now())
	_glints.multimesh.visible_instance_count = spots.size() * 2
	var gold := Color(1.0, 0.74, 0.30).lerp(Color(1.5, 1.06, 0.40), smoothstep(0.75, 1.0, spin_now()))
	var along := Vector3(way[1].x, 0.0, way[1].y)
	for i in spots.size():                                   # a streak on the water and a spark over it, larger the farther off
		var far := spots[i].distance_to(her)
		var spark := 0.12 + 0.0065 * far
		_glints.multimesh.set_instance_transform(i * 2, Transform3D(Basis(along.cross(Vector3.UP) * (0.40 + 0.014 * far), Vector3.UP, along * (0.40 + 0.030 * far)), spots[i] + Vector3.UP * 0.05))
		_glints.multimesh.set_instance_transform(i * 2 + 1, Transform3D(face.scaled(Vector3.ONE * spark), spots[i] + Vector3.UP * (0.12 + spark)))
		_glints.multimesh.set_instance_color(i * 2, Color(gold, 0.55 - 0.03 * i))
		_glints.multimesh.set_instance_color(i * 2 + 1, Color(gold, 0.95 - 0.045 * i))


## The stone's way over the water, in steps of at most 1/60 s.
func fly(dt: float) -> void:
	while dt > 0.0 and phase == 2:
		var h := minf(dt, 1.0 / 60.0)
		dt -= h
		_vel.y -= 9.8 * h
		_pos += _vel * h
		var bed := ground(_pos.x, _pos.z)
		if _pos.y <= 0.0 and bed < -0.04:
			_touch()
		elif _pos.y <= bed and bed >= -0.04:
			_sfx("step_stone", _pos, 0.8, 1.1)
			_end()
	if _stone and phase == 2:
		_stone.visible = true
		_stone.global_transform = Transform3D(Basis(Vector3.UP, _t * 40.0) * Basis(Vector3.RIGHT, 0.12), _pos + Vector3.UP * 0.02)


func _touch() -> void:
	var on := _off(_vel, _spin)
	var ws = G.sys("water")
	_pos.y = 0.0
	if on == Vector3.ZERO:
		if ws:
			ws.ripple(_pos.x, _pos.z, 1.0)
			ws.spray(_pos, 0.5)
		_sfx("splash", _pos, 0.35, 1.4)
		_end()
		return
	hops += 1
	_vel = on
	_pos.y = 0.012
	if ws:
		ws.ripple(_pos.x, _pos.z, 0.6)
		ws.spray(_pos, 0.16)
	_sfx("crystal_chime", _pos, 0.42, NOTES[mini(hops - 1, NOTES.size() - 1)])
	_sfx("splash", _pos, 0.16, 1.9)
	for i in bells.size():
		if Vector2(bells[i][0].x - _pos.x, bells[i][0].z - _pos.z).length() < 3.4:
			ring(i)


func ring(i: int) -> void:
	bells[i][1] = 1.0
	_sfx("bell_small", bells[i][0], 0.9, NOTES[[0, 2, 3, 4, 5][i]])
	var st := state()
	if bells[i][2]:
		return
	bells[i][2] = true
	st.bells.append(i)
	var ui = G.sys("ui")
	if st.bells.size() >= BELLS.size():
		if ui:
			ui.toast(G.t("regions.mirror_lake.done"))
		done()
	elif ui:
		ui.toast(G.t("regions.mirror_lake.bell", {"n": st.bells.size(), "all": BELLS.size()}))


func _end() -> void:
	phase = 0
	var st := state()
	var best := maxi(int(st.get("best", 0)), hops)
	var better := best > int(st.get("best", 0))
	st["best"] = best
	var ui = G.sys("ui")
	if ui and hops > 0:
		var key := "regions.mirror_lake.best" if better else "regions.mirror_lake.hops"
		ui.toast(G.t(key, {"n": hops, "best": best}))
	elif ui:
		ui.toast(G.t("regions.mirror_lake.none"))
