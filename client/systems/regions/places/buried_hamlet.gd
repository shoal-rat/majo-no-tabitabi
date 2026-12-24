extends "res://systems/regions/place.gd"
## 沙下村, the hamlet under the sand, in the White Combs (docs/systems/regions.md): the dune has walked up to it and stands
## with its foot in the houses. Two of them lie in the clear rain water up to their eaves, the bell tower looks out of the
## slope as far as its belfry, and in the last house somebody moves the front door up a floor every year. Five heaps of
## sand hide what the village has left lying; a cast of wind, or two hands, uncover it. When all five are told of in the
## attic, lamps burn at night in the windows under water. Learnt from Skagen's buried church and the dune villages of
## Kolmanskop and the Curonian Spit.

const F := Forms
const U_ := Vector3.UP
const Shore := preload("res://systems/regions/shore.gd")
const RAIN := 4.6                                            # the rain water's height
const ATTIC := Vector3(235.0, 3.25, 727.0)                   # the house that is lived in: its floor, long buried
const ATTIC_YAW := -0.24
const TOWER := Vector3(257.4, 1.5, 705.6)
const TOWER_YAW := 0.42
const SILL := 11.75                                           # the belfry's floor
# x, z, what lies there
const HEAPS := [Vector2(286.5, 694.5), Vector2(270.0, 695.8), Vector2(288.5, 791.5), Vector2(247.5, 797.0), Vector2(245.5, 716.5)]
const ROSE := Color("cf6f5c")
const BLUE := Color("5f8fae")

var _heap: Array = []             # {node, solid, at, k}: k 1 whole .. 0 blown away
var _glow: ShaderMaterial
var _lit := 0.0
var _vane: Node3D
var _bell: Node3D
var _swing := 0.0
var _push := 0.0
var _talk := false
var _mounds: Array = []            # one a heap: {mesh, faces, xf}
var _wind := 0.0


func make_materials() -> void:
	_glow = ShaderMaterial.new()
	_glow.shader = _lamp_shader()


## Windows lit from inside: nothing but light, less of it by day.
static func _lamp_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://render/look.gdshaderinc"
uniform float lit = 0.0;
varying vec2 at;
void vertex() { at = UV; }
void fragment() {
	float night = smoothstep(0.25, 0.9, mv_sky.x + 0.8 * mv_sky.y);
	float bars = step(0.06, abs(at.x - 0.5)) * step(0.06, abs(at.y - 0.5));
	float warm = 0.75 + 0.25 * sin(mv_wind.w * 1.7 + MODEL_MATRIX[3].x);
	ALBEDO = mix(vec3(0.05, 0.085, 0.11), vec3(2.9, 1.75, 0.62) * warm, lit * night) * mix(0.25, 1.0, bars);
	FOG = mv_air(VERTEX, INV_VIEW_MATRIX, CAMERA_VISIBLE_LAYERS);
}"""
	return s


# ---- the houses ------------------------------------------------------------------------------------------------------
## The kit's own panes light up at dusk; in a house nobody lives in they stay dark.
static func _dark(k, from: int) -> void:
	for i in range(from, k._uvs.size()):
		if int(k._uvs[i].x) % 32 == 10:
			k._uvs[i].x = 0.0
			k._colors[i] = Color(0.030, 0.052, 0.070)


func _houses() -> Array:                                      # floor, yaw, size, roof
	return [
		[ATTIC, ATTIC_YAW, Vector3(7.0, 2.6, 5.0), ROSE],
		[Vector3(284.0, 2.15, 748.5), 0.52, Vector3(6.4, 2.7, 4.8), BLUE],
		[Vector3(307.0, 1.95, 768.5), -0.42, Vector3(5.6, 2.6, 4.4), ROSE.lightened(0.10)],
		[Vector3(265.5, 2.15, 768.0), 1.15, Vector3(4.6, 2.3, 3.8), Color("c9a15c")],
		[Vector3(243.0, 3.0, 757.5), 0.18, Vector3(5.4, 2.5, 4.4), BLUE.lightened(0.08)],
	]


func far() -> void:
	var k := part("houses", {"to": 1100.0})
	for i in _houses().size():
		var h: Array = _houses()[i]
		var from: int = k._uvs.size()
		F.hut(k, h[0], h[1], h[2], h[3], true, 4.0)
		_dark(k, from)
		# a chimney each
		var b := F.basis(h[1])
		var top: Vector3 = h[0] + U_ * (0.32 + h[2].y)
		k.block(top + b * Vector3(-h[2].x * 0.24, 1.55, -h[2].z * 0.17), Vector3(0.66, 2.3, 0.66), Color("d9c3a4"), b, F.FIELD_STONE)
		k.block(top + b * Vector3(-h[2].x * 0.24, 2.74, -h[2].z * 0.17), Vector3(0.82, 0.12, 0.82), F.SLATE_STONE, b, F.WORN)
	_tower(k)


## Whitewashed, square, its lower three floors in the dune. Openings on all four sides of the belfry; the slope reaches the
## sill at the back, so one walks in from the sand.
func _tower(k) -> void:
	var b := F.basis(TOWER_YAW)
	var o := TOWER
	var w := 4.3
	var lime := Color("efe5d2")
	k.block(o + U_ * (SILL - TOWER.y) * 0.5, Vector3(w, SILL - TOWER.y, w), lime, b)
	# dressed stones up its corners, bare masonry where the plaster has come off, a band half way
	var stone := Color("c9bba0")
	for q in 4:
		var f := b * F.basis(q * PI * 0.5)
		for i in 15:
			var y := SILL - 0.30 - i * 0.60
			var lap := 0.52 if (i + q) % 2 else 0.86
			k.block(Vector3(o.x, y, o.z) + f * Vector3(w * 0.5 - lap * 0.5 + 0.05, 0, w * 0.5 + 0.01), Vector3(lap, 0.56, 0.09), stone.lightened(k.jitter(-0.03, 0.09)), f, F.WORN)
			k.block(Vector3(o.x, y, o.z) + f * Vector3(-w * 0.5 + (1.38 - lap) * 0.5 - 0.05, 0, w * 0.5 + 0.01), Vector3(1.38 - lap, 0.56, 0.09), stone.lightened(k.jitter(-0.03, 0.09)), f, F.WORN)
		k.block(Vector3(o.x, SILL - 4.7, o.z) + f * Vector3(0, 0, w * 0.5 + 0.03), Vector3(w + 0.14, 0.18, 0.12), F.SLATE_STONE.lightened(0.16), f, F.WORN)
		for i in 9:
			var at := Vector2(sin(i * 2.4 + q * 1.7) * 0.95, -5.6 - 0.34 * i + 0.2 * sin(q * 3.0))
			k.block(Vector3(o.x, SILL + at.y, o.z) + f * Vector3(at.x, 0, w * 0.5 + 0.004), Vector3(0.42 + 0.16 * sin(i * 5.0), 0.25, 0.04), stone.darkened(k.jitter(0.0, 0.12)), f, F.WORN)
		# a slit of a window over the band
		if q % 2 == 1:
			k.block(Vector3(o.x, SILL - 2.5, o.z) + f * Vector3(0, 0, w * 0.5 + 0.02), Vector3(0.62, 1.50, 0.06), stone, f, F.WORN)
			k.block(Vector3(o.x, SILL - 2.5, o.z) + f * Vector3(0, 0, w * 0.5 + 0.045), Vector3(0.26, 1.14, 0.03), Color("2c3a4a"), f)
	# the clock over the square that was: it stopped the year the sand came in at the door
	var face := b * F.basis(0.0)
	var dial := Vector3(o.x, SILL - 2.35, o.z) + face * Vector3(0, 0, w * 0.5 + 0.05)
	var up := Basis(face.x, face.z, -face.y)
	k.lathe(dial, PackedVector2Array([Vector2(1.02, 0.0), Vector2(1.02, 0.07), Vector2(0.92, 0.10), Vector2(0.90, 0.07)]), F.SLATE_STONE.lightened(0.1), 28, F.WORN, up)
	k.lathe(dial, PackedVector2Array([Vector2(0.90, 0.05), Vector2(0.0, 0.06)]), Color("dfe9ea"), 28, 0, up)
	for i in 12:
		var a := TAU * i / 12.0
		k.block(dial + face * Vector3(sin(a) * 0.74, cos(a) * 0.74, 0.075), Vector3(0.055, 0.19 if i % 3 == 0 else 0.11, 0.02), Color("3f6f8d"), face * Basis(Vector3.BACK, -a))
	for hand: Array in [[2.25, 0.44, 0.07], [4.15, 0.66, 0.045]]:
		var d := face * Vector3(sin(hand[0]), cos(hand[0]), 0.0)
		k.beam(dial + face.z * 0.10 - d * 0.12, dial + face.z * 0.10 + d * float(hand[1]), hand[2], Color("2f4456"), 0, 0.025)
	k.block(Vector3(o.x, SILL + 0.05, o.z), Vector3(w + 0.36, 0.22, w + 0.36), F.SLATE_STONE.lightened(0.12), b, F.WORN)
	var tall := 3.15
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.block(Vector3(o.x, SILL + 0.1 + tall * 0.5, o.z) + b * Vector3(sx * (w * 0.5 - 0.42), 0, sz * (w * 0.5 - 0.42)), Vector3(0.84, tall, 0.84), lime, b)
	# round heads over the four openings, stepped out of short blocks
	for q in 4:
		var f := b * F.basis(q * PI * 0.5)
		for i in 7:
			var a := PI * (i + 0.5) / 7.0
			var p := Vector3(cos(a) * 1.46, SILL + 0.1 + tall - 1.02 + sin(a) * 1.30, w * 0.5 - 0.42)
			k.block(Vector3(o.x, 0, o.z) + f * Vector3(p.x, 0, p.z) + U_ * p.y, Vector3(0.40, 0.70, 0.84), lime.darkened(0.05), f * Basis(Vector3.BACK, a), 0)
		k.block(Vector3(o.x, SILL + 0.1 + tall + 0.62, o.z) + f * Vector3(0, 0, w * 0.5 - 0.42), Vector3(w, 0.86, 0.84), lime, f)
		k.block(Vector3(o.x, SILL + 0.1 + tall + 1.10, o.z) + f * Vector3(0, 0, w * 0.5 + 0.02), Vector3(w + 0.34, 0.16, 0.30), F.SLATE_STONE.lightened(0.12), f, F.WORN)
	# the roof: four slopes of blue shingle, a little kick at the eaves
	var y0 := SILL + 0.1 + tall + 1.16
	for q in 4:
		var f := b * F.basis(q * PI * 0.5)
		var c := Vector3(o.x, y0, o.z)
		var e := w * 0.5 + 0.42
		var m := w * 0.5 - 0.30
		k.face(c + f * Vector3(-e, 0, e), c + f * Vector3(e, 0, e), c + f * Vector3(m, 0.75, m), c + f * Vector3(-m, 0.75, m), BLUE.darkened(0.06), F.TILES)
		k.face(c + f * Vector3(-m, 0.75, m), c + f * Vector3(m, 0.75, m), c + f * Vector3(0.05, 4.3, 0.05), c + f * Vector3(-0.05, 4.3, 0.05), BLUE, F.TILES)
	k.bead(Vector3(o.x, y0 + 4.42, o.z), 0.13, 0.26, Color("dfa855"), 4)
	# the bell's beam
	k.beam(Vector3(o.x, SILL + 3.0, o.z) + b * Vector3(-1.5, 0, 0), Vector3(o.x, SILL + 3.0, o.z) + b * Vector3(1.5, 0, 0), 0.20, F.OAK, F.WOOD, 0.20)


# ---- up close --------------------------------------------------------------------------------------------------------
func near() -> void:
	for h: Array in _houses():
		var b := F.basis(h[1])
		var s: Vector3 = h[2]
		solid_box(Transform3D(b, h[0] + U_ * (0.32 + s.y * 0.5)), Vector3(s.x, s.y + 0.6, s.z))
		# the roof one can stand on
		var top: Vector3 = h[0] + U_ * (0.37 + s.y)
		var hx := s.x * 0.5 + 0.7
		var rise := (s.z * 0.5 + 0.75) * 0.78
		var roof := PackedVector3Array()
		for q in [-1.0, 1.0]:
			var e0 := top + b * Vector3(-hx, -0.75 * 0.78 + 0.14, q * (s.z * 0.5 + 0.75))
			var e1 := top + b * Vector3(hx, -0.75 * 0.78 + 0.14, q * (s.z * 0.5 + 0.75))
			var r0 := top + b * Vector3(-hx, rise - 0.75 * 0.78 + 0.14, 0)
			var r1 := top + b * Vector3(hx, rise - 0.75 * 0.78 + 0.14, 0)
			roof.append_array(PackedVector3Array([e0, e1, r1, e0, r1, r0]))
		solid_faces(roof)
	var tb := F.basis(TOWER_YAW)
	solid_box(Transform3D(tb, Vector3(TOWER.x, (SILL + 0.16 + TOWER.y) * 0.5, TOWER.z)), Vector3(4.5, SILL + 0.16 - TOWER.y, 4.5))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			solid_box(Transform3D(tb, Vector3(TOWER.x, SILL + 2.2, TOWER.z) + tb * Vector3(sx * 1.73, 0, sz * 1.73)), Vector3(0.84, 4.2, 0.84))
	solid_box(Transform3D(tb, Vector3(TOWER.x, SILL + 6.0, TOWER.z)), Vector3(4.6, 3.4, 4.6))
	_attic(part("attic", {"to": 260.0}))
	_lagoon(part("lagoon", {"to": 260.0}))
	_treasures(part("treasures", {"to": 200.0}))
	_windows()
	_mounds.clear()
	for i in HEAPS.size():
		_mounds.append(_mound(i, 7.0, 1.28, 22, 8))


## A heap of blown sand, long down the wind, 1.3 m high at its crest, laid on the ground as it runs there. Its material is
## the ground's own. In the frame of the slope it lies on, so that it can sink into it: {mesh, faces, xf}.
func _mound(q: int, long: float, high: float, n: int, rings: int) -> Dictionary:
	var at := on_ground(HEAPS[q].x, HEAPS[q].y)
	var xf := Transform3D(lying(normal_at(at.x, at.z, 2.0), PI * 0.5 - 0.52 + 0.3 * sin(q * 2.0)), at)      # its z runs with the wind
	var into := xf.affine_inverse()
	var p := PackedVector3Array()
	var tri := PackedInt32Array()
	for r in rings + 1:
		var t := float(r) / rings
		for i in (1 if r == 0 else n):
			var a := TAU * i / n
			var wob := 1.0 + 0.10 * sin(a * 2.0 + q) + 0.06 * sin(a * 5.0 + q * 2.0)
			var out := xf.basis * Vector3(sin(a) * long * 0.36 * wob, 0.0, cos(a) * long * (0.52 if cos(a) < 0.0 else 0.34) * wob) * t
			var x := at.x + out.x + 0.40 * (1.0 - t)
			var z := at.z + out.z + 0.23 * (1.0 - t)
			p.append(into * Vector3(x, ground(x, z) + high * (0.5 + 0.5 * cos(PI * pow(t, 1.15))) - 0.16 * t * t, z))
			var j := (i + 1) % n
			if r == 1:
				tri.append_array(PackedInt32Array([0, 1 + j, 1 + i]))
			elif r > 1:
				var o := 1 + (r - 2) * n
				tri.append_array(PackedInt32Array([o + i, o + n + j, o + n + i, o + i, o + j, o + n + j]))
	var m := PackedVector3Array()
	m.resize(p.size())
	var faces := PackedVector3Array()
	for i in tri.size() / 3:
		var c := (p[tri[i * 3 + 2]] - p[tri[i * 3]]).cross(p[tri[i * 3 + 1]] - p[tri[i * 3]])
		for e in 3:
			m[tri[i * 3 + e]] += c
			faces.append(p[tri[i * 3 + e]])
	for i in m.size():
		m[i] = m[i].normalized()
	var col := PackedColorArray()
	col.resize(p.size())
	col.fill(Color(1, 1, 1, 1))                                # b 1: the ground (render/terrain.gdshader)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = m
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = tri
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"mesh": mesh, "faces": faces, "xf": xf}


## The gable of the last house: a half door where the attic window was, a lamp, a ladder laid on the sand, washing.
func _attic(k) -> void:
	k.rng.seed = 23
	var b := F.basis(ATTIC_YAW)
	var gable := ATTIC + b * Vector3(3.5, 0.32 + 2.65, 0)        # the gable's foot, at the eaves
	var f := b * F.basis(PI * 0.5)                               # +z out of it
	k.block(gable + f * Vector3(0, 0.62, 0.03), Vector3(1.10, 1.42, 0.10), F.DARK_OAK, f, F.WOOD)
	for i in 4:
		k.block(gable + f * Vector3(-0.345 + 0.23 * i, 0.38, 0.09), Vector3(0.215, 0.86, 0.05), Color("3f7f97").lightened(0.05 * (i % 2)), f, F.WOOD)
	k.block(gable + f * Vector3(0, 1.06, 0.075), Vector3(0.90, 0.46, 0.03), Color("ffd98a"), f, 10, 0.31)
	k.beam(gable + f * Vector3(-0.46, 0.83, 0.12), gable + f * Vector3(0.46, 0.83, 0.12), 0.07, F.OAK, F.WOOD, 0.10)
	k.bead(gable + f * Vector3(0.30, 0.42, 0.15), 0.035, 0.04, Color("dfa855"), 4)
	k.lamp(gable + f * Vector3(0.86, 1.02, 0.36), 0.62)
	k.beam(gable + f * Vector3(0.86, 1.30, 0.0), gable + f * Vector3(0.86, 1.30, 0.42), 0.05, F.IRON)
	# the marks of every year beside it: the door has stood at each of them
	for i in 6:
		k.block(gable + f * Vector3(-0.98, -0.72 + 0.26 * i, 0.02), Vector3(0.30, 0.035, 0.03), Color("7d5a46"), f)
	# a step of planks, a bench, two pots, a wash line to a pole
	var step := on_ground(gable.x + f.z.x * 1.0, gable.z + f.z.z * 1.0, 0.04)
	for i in 4:
		k.block(step + f * Vector3(0, 0.02, -0.36 + 0.27 * i), Vector3(1.5, 0.05, 0.23), F.DRIFT.darkened(0.03 * i), f, F.WOOD)
	var seat := on_ground(gable.x + f.z.x * 1.7 + f.x.x * -2.3, gable.z + f.z.z * 1.7 + f.x.z * -2.3)
	F.bench(k, seat, ATTIC_YAW + PI * 0.5, 1.7, Color("d9845f"))
	F.pot(k, on_ground(gable.x + f.z.x * 0.7 + f.x.x * -1.25, gable.z + f.z.z * 0.7 + f.x.z * -1.25), 0.4, 0.8)
	F.pot(k, on_ground(gable.x + f.z.x * 0.75 + f.x.x * 1.45, gable.z + f.z.z * 0.75 + f.x.z * 1.45), 1.9, 0.62)
	var pole := on_ground(gable.x + f.z.x * 4.6 + f.x.x * 3.4, gable.z + f.z.z * 4.6 + f.x.z * 3.4)
	k.limb(pole - U_ * 0.5, pole + U_ * 1.2, pole + U_ * 2.7, 0.06, 0.045, 7, F.DRIFT)
	var hook := gable + f * Vector3(1.5, 1.35, 0.05)
	var line := PackedVector3Array()
	for i in 9:
		var u := i / 8.0
		line.append(hook.lerp(pole + U_ * 2.62, u) - U_ * 0.34 * sin(PI * u))
	k.cord(line, 0.011, F.ROPE_PALE, 0, 4)
	for i in 4:
		var p := line[2 + i]
		var along := (line[3 + i] - line[2 + i]).normalized()
		F.ribbon(k, p, Vector3.DOWN, along, 0.85 + 0.2 * (i % 2), 0.55, [Color("f4ead4"), Color("9fc0cc"), Color("e9b9a0"), Color("f4ead4")][i], 1.4)
	# a net to mend and a coil of rope
	F.net(k, on_ground(seat.x + f.x.x * -2.2, seat.z + f.x.z * -2.2), F.basis(ATTIC_YAW + 1.2), 2.6, 1.3)
	for i in 4:
		k.hoop(on_ground(seat.x + 1.9 * f.z.x, seat.z + 1.9 * f.z.z, 0.05 + 0.05 * i), 0.26 - 0.02 * i, 0.03, F.ROPE_PALE, Basis(), 12, 0)
	# the ring of sand-worn posts of what was the village street
	for i in 9:
		var p := on_ground(262.0 + i * 5.6, 724.0 + 3.0 * sin(i * 1.1), -0.4)
		var tall: float = 1.1 + 1.0 * k.rng.randf()
		k.limb(p, p + Vector3(0.05, tall * 0.5, 0.03), p + Vector3(k.jitter(-0.2, 0.2), tall + 0.4, k.jitter(-0.2, 0.2)), 0.085, 0.05, 6, F.DRIFT.darkened(0.1))


## Boats on the rain water: one made fast to a chimney, one on the sand; a line of chimneys' smoke none has any more.
func _lagoon(k) -> void:
	k.rng.seed = 31
	var h: Array = _houses()[2]
	var b := F.basis(h[1])
	var pot: Vector3 = h[0] + U_ * (0.32 + h[2].y + 2.0) + b * Vector3(-h[2].x * 0.24, 0, -h[2].z * 0.17)
	var berth := Vector3(312.6, RAIN - 0.26, 775.4)
	F.skiff(k, berth, F.basis(0.65), 4.6, 1.5, Color("f3e6cb"), Color("cf6f5c"))
	var line := PackedVector3Array()
	var bow := berth + F.basis(0.65) * Vector3(0, 0.75, 2.35)
	for i in 8:
		var u := i / 7.0
		line.append(bow.lerp(pot, u) - U_ * 0.45 * sin(PI * u))
	k.cord(line, 0.018, F.ROPE_PALE, 0, 5)
	k.hoop(pot, 0.49, 0.03, F.ROPE_PALE, Basis(), 12, 0)
	var up := on_ground(297.5, 794.6, -0.02)
	F.skiff(k, up, F.basis(2.5) * Basis(Vector3.BACK, 0.28), 4.9, 1.6, Color("e8d3ae"), Color("3f7f97"))
	k.beam(on_ground(295.6, 792.4, 0.1), on_ground(299.0, 796.8, 0.12), 0.10, F.DRIFT, F.WOOD, 0.14)
	# a plank from roof to roof: the children's way to the well
	var a: Array = _houses()[1]
	var ab := F.basis(a[1])
	var p0: Vector3 = a[0] + U_ * (0.32 + a[2].y + 0.02) + ab * Vector3(a[2].x * 0.5 + 0.5, 0, a[2].z * 0.5 + 0.3)
	var p1: Vector3 = h[0] + U_ * (0.32 + h[2].y + 0.02) + b * Vector3(-h[2].x * 0.5 - 0.5, 0, -h[2].z * 0.5 - 0.3)
	var way := (p1 - p0)
	var yaw := atan2(way.x, way.z)
	var n := int(way.length() / 3.1)
	for i in range(1, n):
		var q := p0.lerp(p1, float(i) / n)
		var bed := ground(q.x, q.z)
		k.limb(Vector3(q.x, bed - 0.5, q.z), Vector3(q.x + 0.04, (bed + q.y) * 0.5, q.z), Vector3(q.x, q.y - 0.05, q.z), 0.075, 0.06, 6, F.DRIFT.darkened(0.12))
	k.block((p0 + p1) * 0.5, Vector3(0.62, 0.07, way.length() + 0.6), F.DRIFT, Basis(U_, yaw) * Basis(Vector3.RIGHT, -atan2(way.y, Vector2(way.x, way.z).length())), F.WOOD)
	solid_box(Transform3D(Basis(U_, yaw) * Basis(Vector3.RIGHT, -atan2(way.y, Vector2(way.x, way.z).length())), (p0 + p1) * 0.5 - U_ * 0.03), Vector3(0.72, 0.12, way.length() + 0.6))
	# reeds have come, a few in every shallow
	for i in 46:
		var x: float = 262.0 + k.rng.randf() * 66.0
		var z: float = 716.0 + k.rng.randf() * 72.0
		var y := ground(x, z)
		if y > RAIN + 0.15 or y < RAIN - 0.75:
			continue
		for j in 6:
			var c := Vector3(x + k.jitter(-0.35, 0.35), y - 0.05, z + k.jitter(-0.35, 0.35))
			var tall: float = RAIN - y + 0.7 + 0.8 * k.rng.randf()
			var lean: Vector3 = Vector3(0.16, 0, 0.09) * (0.5 + k.rng.randf())
			k.limb(c, c + U_ * tall * 0.6 + lean * 0.3, c + U_ * tall + lean, 0.014, 0.004, 3, Color("8fae5c").lerp(Color("cdbf78"), k.rng.randf()))


## What the heaps hide.
func _treasures(k) -> void:
	k.rng.seed = 5
	# 0 the weather vane: a brass whale on its rod, with the four letters' arms
	var p := on_ground(HEAPS[0].x, HEAPS[0].y)
	_whale(k, Transform3D(F.basis(0.6) * Basis(Vector3.BACK, 1.12), p + U_ * 0.22), 1.0)
	# 1 a blue door with its number, flat on the sand
	p = on_ground(HEAPS[1].x, HEAPS[1].y, 0.06)
	var n := normal_at(p.x, p.z)
	var b := lying(n, 0.418)
	for i in 5:
		k.block(p + b * Vector3(-0.42 + 0.21 * i, 0.03, 0), Vector3(0.205, 0.07, 2.05), Color("3d79a8").lightened(k.jitter(0.0, 0.07)), b, F.WOOD)
	for z in [-0.72, 0.0, 0.72]:
		k.block(p + b * Vector3(0, 0.08, z), Vector3(1.0, 0.05, 0.14), Color("336a95"), b, F.WOOD)
	k.bead(p + b * Vector3(0.36, 0.13, 0.12), 0.05, 0.06, Color("dfa855"), 4)
	k.block(p + b * Vector3(0, 0.12, -0.36), Vector3(0.24, 0.03, 0.30), Color("f6ecd6"), b)
	k.block(p + b * Vector3(0.0, 0.14, -0.45), Vector3(0.13, 0.02, 0.03), Color("35455a"), b)
	k.block(p + b * Vector3(0.02, 0.14, -0.36), Vector3(0.03, 0.02, 0.18), Color("35455a"), b * Basis(U_, 0.35))
	# 2 the well: a ring of stones, a roof on two posts, the bucket
	p = on_ground(HEAPS[2].x, HEAPS[2].y)
	for i in 11:
		var a := TAU * i / 11.0
		k.block(p + Vector3(sin(a) * 0.82, 0.14, cos(a) * 0.82), Vector3(0.50, 0.74, 0.32), Color("cbb894").lightened(k.jitter(-0.05, 0.08)), Basis(U_, a), F.WORN)
	k.hoop(p + U_ * 0.52, 0.84, 0.16, Color("bfae8c"), Basis(), 18, 0)
	k.block(p + U_ * 0.10, Vector3(1.3, 0.02, 1.3), Color("16323f"), Basis())
	k.bead(p + Vector3(0.9, 0.18, 0.75), 0.17, 0.34, F.OAK, F.WOOD)
	k.hoop(p + Vector3(0.9, 0.38, 0.75), 0.15, 0.014, F.IRON, Basis(Vector3.RIGHT, 1.2), 10, 4)
	# 3 a boat's name board
	p = on_ground(HEAPS[3].x, HEAPS[3].y, 0.05)
	b = F.basis(0.35) * Basis(Vector3.RIGHT, -0.5)
	k.block(p + U_ * 0.26, Vector3(1.9, 0.42, 0.07), Color("f3e6cb"), b, F.WOOD)
	k.block(p + U_ * 0.26 + b * Vector3(0, 0, -0.005), Vector3(2.02, 0.54, 0.05), Color("cf6f5c"), b, F.WOOD)
	# 4 hopscotch, chalked on the old street's flags
	p = on_ground(HEAPS[4].x, HEAPS[4].y, 0.03)
	n = Vector3(ground(p.x - 1.2, p.z) - ground(p.x + 1.2, p.z), 2.4, ground(p.x, p.z - 1.2) - ground(p.x, p.z + 1.2)).normalized()
	var way := Vector3(0.94, 0, 0.34).normalized()
	var side := n.cross(way).normalized()
	way = side.cross(n)
	b = Basis(side, n, way)
	for i in 6:
		for s in ([0.0] if i % 3 != 1 else [-0.5, 0.5]):
			var c := p + b * Vector3(s * 0.62, 0.0, -1.5 + 0.60 * i)
			k.block(c, Vector3(0.60, 0.07, 0.58), Color("b9ab92").lightened(k.jitter(0.0, 0.06)), b, F.WORN)
			for e in 4:
				var g := b * Basis(U_, e * PI * 0.5)
				k.block(c + g * Vector3(0, 0.045, 0.24), Vector3(0.50, 0.012, 0.035), Color("fbf6ea"), g)


## The whale of the vane: a flat brass body with a tail that stands up, a spout of three curls, on a rod with arms.
static func _whale(k, xf: Transform3D, s: float) -> void:
	var brass := Color("e0aa52")
	var out := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		var x := cos(a) * 0.62
		out.append(Vector2(x, sin(a) * (0.25 if sin(a) > 0.0 else 0.20) * (1.0 - 0.35 * maxf(0.0, -x))) * s)
	F.sheet(k, out, xf * Transform3D(Basis(), Vector3(0, 0.92, 0) * s), brass, 4)
	var tail := PackedVector2Array([Vector2(-0.55, -0.02), Vector2(-0.78, 0.18), Vector2(-1.02, 0.46), Vector2(-0.80, 0.40), Vector2(-0.70, 0.55), Vector2(-0.62, 0.24), Vector2(-0.45, 0.10)])
	for i in tail.size():
		tail[i] *= s
	F.sheet(k, tail, xf * Transform3D(Basis(), Vector3(0, 0.92, 0) * s), brass, 4)
	k.limb(xf * (Vector3(0, -0.5, 0) * s), xf * (Vector3(0, 0.2, 0) * s), xf * (Vector3(0, 0.75, 0) * s), 0.03 * s, 0.022 * s, 6, F.IRON)
	for q in 2:
		var d := Vector3(0.46, 0, 0) if q == 0 else Vector3(0, 0, 0.46)
		k.beam(xf * ((Vector3(0, 0.36, 0) - d) * s), xf * ((Vector3(0, 0.36, 0) + d) * s), 0.025 * s, F.IRON)
	k.bead(xf * (Vector3(0, 0.36, 0) * s), 0.05 * s, 0.07 * s, brass, 4)
	for i in 3:
		var a := (i - 1) * 0.5
		k.limb(xf * (Vector3(0.22, 1.16, 0) * s), xf * (Vector3(0.22 + a * 0.16, 1.32, 0) * s), xf * (Vector3(0.22 + a * 0.42, 1.36 - absf(a) * 0.1, 0) * s), 0.016 * s, 0.006 * s, 4, brass)


## Behind the panes of the two drowned houses: light, when it is wanted.
func _windows() -> void:
	var p := PackedVector3Array()
	var uv := PackedVector2Array()
	var tri := PackedInt32Array()
	for q in [1, 2, 3]:
		var h: Array = _houses()[q]
		var b := F.basis(h[1])
		var s: Vector3 = h[2]
		for w in [[s.x * 0.22, s.z * 0.5, 0.0], [s.x * 0.22, -s.z * 0.5, PI], [0.0, s.x * 0.5, PI * 0.5], [0.0, -s.x * 0.5, -PI * 0.5]]:
			var f := b * F.basis(w[2])
			var c: Vector3 = h[0] + U_ * 0.32 + b * (Vector3(w[0], s.y * 0.56, w[1]) if absf(w[2]) < 0.1 or absf(w[2]) > 3.0 else Vector3(w[1], s.y * 0.56, w[0]))
			var o := p.size()
			for e in 4:
				var u := Vector2(e & 1, e >> 1)
				p.append(c + f * Vector3((u.x - 0.5) * 1.04, (u.y - 0.5) * 0.82, 0.094))
				uv.append(u)
			tri.append_array(PackedInt32Array([o, o + 2, o + 3, o, o + 3, o + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = tri
	surface("windows", arrays, {"finish": _glow, "to": 420.0, "shadow": false})


# ---- in the world ----------------------------------------------------------------------------------------------------
func _found(i: int) -> bool:
	return int(state().get("found", 0)) & (1 << i) != 0


func _count() -> int:
	var n := 0
	for i in HEAPS.size():
		n += 1 if _found(i) else 0
	return n


func wake() -> void:
	_heap.clear()
	for i in HEAPS.size():
		var xf: Transform3D = _mounds[i].xf
		var at := xf.origin
		var node := MeshInstance3D.new()
		node.mesh = _mounds[i].mesh
		node.material_override = W._terrain_mat
		near_root.add_child(node)
		node.transform = xf
		var h := {"node": node, "xf": xf, "k": 0.0 if _found(i) else 1.0, "solid": null}
		if not _found(i):
			var s := ConcavePolygonShape3D.new()
			s.backface_collision = true
			s.set_faces(_mounds[i].faces)
			h.solid = solid(s, xf)
		node.visible = h.k > 0.0
		_heap.append(h)
		hotspot(at + U_ * 0.8, 2.9, "regions.buried_hamlet.dig", _dig.bind(i), func() -> bool: return not _found(i))
		hotspot(at + U_ * 0.5, 2.2, "regions.buried_hamlet.look", _look.bind(i), func() -> bool: return _found(i))
	var b := F.basis(ATTIC_YAW)
	var door := ATTIC + b * Vector3(4.4, 0, 0)
	hotspot(on_ground(door.x, door.z, 0.9), 2.0, "regions.buried_hamlet.knock", _knock, func() -> bool: return not _talk)
	# the bell under its beam
	_bell = Node3D.new()
	near_root.add_child(_bell)
	_bell.position = Vector3(TOWER.x, SILL + 2.92, TOWER.z)
	_bell.rotation.y = TOWER_YAW
	var k := Kit.new()
	k.lathe(Vector3(0, -0.98, 0), PackedVector2Array([Vector2(0.22, 0.45), Vector2(0.40, 0.0), Vector2(0.46, 0.0), Vector2(0.35, 0.16), Vector2(0.27, 0.42), Vector2(0.23, 0.70), Vector2(0.17, 0.86), Vector2(0.0, 0.90)]), Color("c8923f"), 16, 4)
	k.bead(Vector3(0, -0.98, 0), 0.075, 0.16, F.IRON, 4)
	k.cord(PackedVector3Array([Vector3(0, -1.0, 0), Vector3(0.02, -1.6, 0.01), Vector3(0, -2.05, 0)]), 0.014, F.ROPE_PALE, 0, 5)
	k.bead(Vector3(0, -2.1, 0), 0.04, 0.10, Color("cf6f5c"), 0)
	var bm := MeshInstance3D.new()
	bm.mesh = k.build()
	bm.material_override = paint()
	_bell.add_child(bm)
	hotspot(Vector3(TOWER.x, SILL + 1.1, TOWER.z), 1.9, "regions.buried_hamlet.ring", _ring)
	# the vane, once it is back on the roof
	_vane = Node3D.new()
	near_root.add_child(_vane)
	_vane.position = Vector3(TOWER.x, SILL + 0.1 + 3.15 + 1.16 + 4.45, TOWER.z)
	var v := Kit.new()
	_whale(v, Transform3D(), 1.15)
	var vm := MeshInstance3D.new()
	vm.mesh = v.build()
	vm.material_override = paint()
	_vane.add_child(vm)
	_vane.visible = bool(state().get("done", false))
	G.on("spell:cast", _cast)
	guests("dragonflies", PackedVector2Array([Vector2(290, 736), Vector2(312, 758)]), 7.0, 18.5)
	guests("frogs", PackedVector2Array([Vector2(322, 740), Vector2(276, 782)]), 17.0, 6.0)
	guests("fish", PackedVector2Array([Vector2(295, 756), Vector2(280, 760)]))
	guests("songbirds", PackedVector2Array([Vector2(290, 748), Vector2(306, 766)]), 5.5, 10.0)
	_lit = 1.0 if bool(state().get("done", false)) else 0.0
	_glow.set_shader_parameter("lit", _lit)


func sleep() -> void:
	G.off("spell:cast", _cast)
	_heap.clear()
	_bell = null
	_vane = null


func begin() -> void:
	_lit = 1.0 if bool(state().get("done", false)) else 0.0
	if _glow:
		_glow.set_shader_parameter("lit", _lit)
	for i in _heap.size():
		_heap[i].k = 0.0 if _found(i) else 1.0
		_heap[i].node.visible = not _found(i)
		_heap[i].node.transform = _heap[i].xf


func _cast(e = null) -> void:
	var c := Shore.cast_of(e, "wind")
	if c.is_empty():
		return
	var far_ := 17.0 if c.big else 11.0
	for i in HEAPS.size():
		var to: Vector2 = HEAPS[i] - Vector2(c.from.x, c.from.z)
		if not _found(i) and (to.length() < 3.6 or to.length() < far_ and to.normalized().dot(c.to) > 0.80):
			_uncover(i, 1.0)
	var bell := Vector3(TOWER.x, SILL + 1.0, TOWER.z)
	var to_bell := bell - (c.from as Vector3)
	if to_bell.length() < 14.0 and Vector2(to_bell.x, to_bell.z).normalized().dot(c.to) > 0.5:
		_ring()


func _dig(i: int) -> void:
	var P = G.sys("player")
	if P:
		P.act("kneel")
	_uncover(i, 0.35)


func _uncover(i: int, k: float) -> void:
	if _found(i):
		return
	var st := state()
	st["found"] = int(st.get("found", 0)) | (1 << i)
	_wind = k
	var at: Vector3 = _heap[i].xf.origin
	sound("gust" if k > 0.6 else "step_sand", at, 0.7, 0.9)
	var fx = G.sys("fx")
	if fx:
		fx.burst("dust", at + U_ * 0.6, {"scale": 1.9, "count": 30, "color": Color("f2e2c6")})
		fx.burst("dust", at + Vector3(1.6, 0.7, 0.9), {"scale": 2.4, "count": 24, "color": Color("f2e2c6")})
	if _heap[i].solid:
		_heap[i].solid.disabled = true
	say("found%d" % i, {}, 5.5)


func _look(i: int) -> void:
	say("found%d" % i, {}, 5.5)


## Somebody behind the half door. What is said depends on what has come to light since.
func _knock() -> void:
	var story = G.sys("story")
	if story == null or story.dialogue == null:
		return
	_talk = true
	var st := state()
	sound("hit_wood", ATTIC + U_ * 3.4, 0.4, 1.3)
	var n := _count()
	var lines: Array = []
	var it := "attic"
	var told := int(st.get("told", 0))
	if bool(st.get("done", false)):
		lines = _said(["again_1", "again_2"])
	elif not bool(st.get("met", false)):
		lines = _said(["hello_1", "hello_2", "me_1", "hello_3", "hello_4"])
	elif n == 0:
		lines = _said(["none"])
	elif n < HEAPS.size():
		lines = _said(["some_1"])
		for i in HEAPS.size():
			if _found(i) and told & (1 << i) == 0:
				lines.append_array(_said(["about%d" % i]))
				told |= 1 << i
		if lines.size() == 1:
			lines = _said(["some_2"])
	else:
		lines = []
		for i in HEAPS.size():
			if told & (1 << i) == 0:
				lines.append_array(_said(["about%d" % i]))
				told |= 1 << i
		lines.append_array(_said(["all_1", "me_2", "all_2"]))
	var r: Dictionary = await story.dialogue.play(lines, {"id": it, "skippable": true})
	_talk = false
	if r.get("aborted", false):      # the journey was left or read again in the middle of it
		return
	st["met"] = true
	st["told"] = told                # only what has been spoken of: what she had uncovered before they met comes up at the next knock
	if told == (1 << HEAPS.size()) - 1 and not bool(st.get("done", false)):
		_finish_it()


func _said(keys: Array) -> Array:
	var out := []
	for key: String in keys:
		out.append({"who": "elaina" if key.begins_with("me_") else "attic", "text": G.t("regions.buried_hamlet." + key)})
	return out


func _finish_it() -> void:
	done()
	if _vane:
		_vane.visible = true
	_ring()
	say("lit", {}, 6.0)


func _ring() -> void:
	_push = 1.0
	sound("bell", Vector3(TOWER.x, SILL + 2.0, TOWER.z), 0.85, 0.84)


func tick(dt: float, _her: Vector3) -> void:
	for h: Dictionary in _heap:
		if h.k <= 0.0 or h.solid == null or not h.solid.disabled:
			continue
		h.k = maxf(0.0, h.k - dt * (0.9 if _wind > 0.6 else 0.45))
		# it goes down the wind, flatter and longer, till the last of it has run out
		var e: float = h.k * h.k * (3.0 - 2.0 * h.k)
		h.node.transform = Transform3D((h.xf.basis as Basis) * Basis.from_scale(Vector3(1.0 + 0.5 * (1.0 - e), maxf(0.02, e), 1.0 + 0.15 * (1.0 - e))), h.xf.origin + Vector3(1.9, -0.25, 1.1) * (1.0 - e))
		if h.k <= 0.0:
			h.node.visible = false
	if _bell:
		_push = maxf(0.0, _push - dt * 0.11)
		_swing += dt * 3.3
		_bell.rotation.x = sin(_swing) * 0.62 * _push * _push + 0.02 * sin(_swing * 0.31)
	if _vane and _vane.visible:
		_vane.rotation.y = -atan2(0.5026, 0.8645) + 0.16 * sin(_swing * 0.21) + 0.05 * sin(_swing * 0.83)
	var want := 1.0 if bool(state().get("done", false)) else 0.0
	if absf(want - _lit) > 0.002:
		_lit = move_toward(_lit, want, dt * 0.25)
		_glow.set_shader_parameter("lit", _lit)
