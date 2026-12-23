extends "res://systems/regions/place.gd"
## 苔泉, the moss spring of the Hollow Cedars (docs/systems/regions.md): water comes out between mossy boulders, runs down a
## bamboo into a hollowed stone and fills a pool so still that the maples stand in it twice. Beside the stone lies a bed of
## pebbles, and under it a jar is buried upside down. A ladle of water poured on the pebbles drips into the jar, and the
## jar sings (systems/audio/jar_song.gd): four ladles, four lines of one tune, heard best at the bamboo that goes down to it.
## Learnt from the water basins and buried jars of Kyoto's gardens.

const F := Forms
const Wayside := preload("res://systems/regions/wayside.gd")
const U_ := Vector3.UP
const C := Vector2(-903.0, -1083.0)
const R := 3.3                                 # m: the pool (data/regions.json basin)
const JAR := Vector2(-908.8, -1086.2)
const STONE := Vector2(-907.0, -1088.3)        # the hollowed stone
const HIGH := 0.62                             # its rim over the ground

var level := 0.0
var _ladle: Node3D
var _rest := Transform3D()
var _over := Transform3D()
var _t := -1.0                                 # s since the ladle was taken, -1: it lies on the stone
var _line := 0                                 # which line comes next
var _sung := false


func near() -> void:
	var y := 0.0
	for a in 16:
		y += ground(C.x + cos(a * TAU / 16.0) * (R + 1.6), C.y + sin(a * TAU / 16.0) * (R + 1.6)) / 16.0
	level = y - 0.20
	var k := part("stones", {"to": 260.0, "finish": Wayside.stone()})
	k.rng.seed = 6
	var hard := PackedVector3Array()
	for i in 9:                                              # the boulders it comes out of, high in the middle
		var a := lerpf(-2.9, -0.35, i / 8.0) + k.jitter(-0.06, 0.06) as float
		var r := R + 1.9 + [0.6, 0.1, 0.9, 0.3, 1.2, 0.2, 0.8, 0.0, 0.7][i] as float
		var h := [0.55, 0.95, 1.55, 1.25, 1.75, 1.15, 1.35, 0.85, 0.5][i] as float
		var p := on_ground(C.x + cos(a) * r, C.y + sin(a) * r)
		hard.append_array(F.sack(k, p + U_ * h * 0.62, Vector3(h * 0.92 + 0.35, h, h * 0.78 + 0.25), Basis(U_, a * 2.1), Color("7f8779").darkened(k.jitter(0.0, 0.12)), 310 + i, 8 if not low else 5, 3.2, 1.0))
	const RIM := 23
	for i in RIM:                                            # and the lesser ones, shoulder to shoulder round its edge
		var a := (i + k.jitter(-0.18, 0.18) as float) * TAU / RIM + 0.2
		var flat := absf(angle_difference(a, 1.2)) < 0.5         # low ones to step on, on the side one comes from
		var r := R - 0.42 + k.jitter(-0.05, 0.20) as float
		var h: float = 0.17 if flat else k.jitter(0.20, 0.46)
		var p := Vector3(C.x + cos(a) * r, level, C.y + sin(a) * r)
		F.sack(k, p + U_ * (h * 0.30 - 0.04), Vector3(0.60 + k.jitter(-0.06, 0.12) as float, h, 0.44 + 0.25 * h), Basis(U_, PI * 0.5 - a + k.jitter(-0.2, 0.2) as float), Color("868c7c").darkened(k.jitter(0.0, 0.14)), 330 + i, 5, 3.4, 1.1)
	var s := on_ground(STONE.x, STONE.y)
	hard.append_array(F.sack(k, s + U_ * 0.16, Vector3(0.66, 0.46, 0.60), Basis(U_, 0.7), Color("7d8478"), 350, 7, 3.6, 0.6))
	for q in k._p.size():
		var p: Vector3 = k._p[q]
		k._uvs[q] = Vector2(0.0, maxf(0.0, p.y - ground(p.x, p.z)))
	solid_faces(hard)
	_things(part("things", {"to": 170.0}))
	var one = Kit.new()
	F.sack(one, Vector3.ZERO, Vector3(0.085, 0.045, 0.065), Basis(), Color("5a626c"), 3, 3, 3.0, 0.6)
	var bits := PackedFloat32Array()
	var j := on_ground(JAR.x, JAR.y)
	for i in 170:
		var a := i * 2.39996
		var r := 1.12 * sqrt((i + 0.5) / 170.0)
		if Vector2(cos(a), sin(a)).distance_to(Vector2(0.28, 0.0) / maxf(r, 0.01)) * r < 0.10:
			continue
		var p := Vector3(j.x + cos(a) * r, 0, j.z + sin(a) * r)
		p.y = ground(p.x, p.z) + 0.02 + 0.05 * (1.0 - r / 1.2)
		bits.append_array(row_of(Transform3D(Basis(Vector3(sin(i * 3.1) * 0.25, 1, cos(i * 1.7) * 0.25).normalized(), i * 1.3).scaled(Vector3.ONE * (0.75 + 0.5 * fposmod(i * 0.618, 1.0))), p)))
	sow("pebbles", one.build(), bits, {"to": 60.0, "cell": 40.0, "shadow": false})
	_dip(part("ladle", {"to": 60.0}))


func _things(k) -> void:
	k.rng.seed = 8
	var s := on_ground(STONE.x, STONE.y)
	k.lathe(s + U_ * HIGH, PackedVector2Array([Vector2(0.44, -0.30), Vector2(0.45, -0.06), Vector2(0.41, 0.0), Vector2(0.335, 0.005), Vector2(0.30, -0.04), Vector2(0.24, -0.16), Vector2(0.01, -0.20)]), Color("868d80"), 16, F.WORN)
	for i in 14:                                             # the water in it
		var a0 := TAU * i / 14.0
		var a1 := TAU * (i + 1) / 14.0
		F.tri(k, s + U_ * (HIGH - 0.045), s + U_ * (HIGH - 0.045) + Vector3(cos(a1), 0, sin(a1)) * 0.305, s + U_ * (HIGH - 0.045) + Vector3(cos(a0), 0, sin(a0)) * 0.305, Color("7fb8b4"), 4)
	for t in [-0.11, 0.11]:                                  # two sticks across, for the ladle
		k.beam(s + Vector3(-0.42, HIGH + 0.025, t), s + Vector3(0.42, HIGH + 0.025, t), 0.018, Color("a9a24a"), F.WOOD)
	# out of the rocks, down to the stone; and from the stone over to the pool
	var from := Vector3(-905.6, 0, -1090.6)
	from.y = ground(from.x, from.z) + 1.28
	F.flume(k, from, Vector3(s.x + 0.16, s.y + HIGH + 0.52, s.z - 0.40), Color("a9ad58"), 0.52, ground)
	F.flume(k, s + Vector3(0.36, HIGH - 0.10, 0.14), Vector3(C.x - R * 0.80, maxf(level + 0.24, s.y + 0.02), C.y - 1.25), Color("b9b65a"), 0.26)
	# the bamboo that goes down to the jar
	var j := on_ground(JAR.x + 0.28, JAR.y)
	var lean := Vector3(-0.20, 1.0, 0.10).normalized()
	F.tube(k, PackedVector3Array([j - lean * 0.3, j + lean * 0.35, j + lean * 0.92]), PackedVector2Array([Vector2(0.050, 0.050), Vector2(0.050, 0.050), Vector2(0.049, 0.049)]), [Color("b7b257")], F.WOOD, 10)
	k.bead(j + lean * 0.91, 0.036, 0.012, Color("3d3b22"), 0)
	for h in [0.22, 0.56, 0.86]:
		k.hoop(j + lean * h, 0.053, 0.008, Color("8b8a3c"), k.axis_basis(lean), 10, 0)
	for h in [0.40, 0.43]:
		k.hoop(j + lean * h, 0.056, 0.010, Color("2c2a2a"), k.axis_basis(lean), 10, 0)
	# where one kneels, the way there, a seat, two lanterns
	var at := on_ground(JAR.x + 0.1, JAR.y + 1.55)
	k.lathe(at - U_ * 0.10, PackedVector2Array([Vector2(0.62, 0.0), Vector2(0.60, 0.14), Vector2(0.52, 0.175), Vector2(0.01, 0.18)]), Color("8d9186"), 9, F.WORN)
	F.stones(k, [Vector2(-900.6, -1077.9), Vector2(-904.4, -1078.6), Vector2(-907.6, -1081.4), Vector2(JAR.x + 0.1, JAR.y + 2.1)], ground, 0.98, 0.40)
	F.bench(k, on_ground(-900.5, -1077.0), PI, 1.7)
	F.path_lamp(k, on_ground(-910.6, -1084.0), 0.85, true)
	F.path_lamp(k, on_ground(-898.6, -1080.0), 0.95, true)
	solid_cylinder(on_ground(-910.6, -1084.0), 0.22, 1.5)
	solid_cylinder(on_ground(-898.6, -1080.0), 0.22, 1.6)
	solid_box(Transform3D(Basis(U_, PI), on_ground(-900.5, -1077.0) + U_ * 0.24), Vector3(1.7, 0.48, 0.45))


## The ladle, about the middle of its handle: the cup at +x.
func _dip(k) -> void:
	k.beam(Vector3(-0.30, 0.0, 0.0), Vector3(0.24, 0.0, 0.0), 0.013, Color("c9bd6a"), F.WOOD, 0.016)
	k.lathe(Vector3(0.275, -0.035, 0.0), PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.042, 0.075), Vector2(0.037, 0.075), Vector2(0.034, 0.012), Vector2(0.002, 0.010)]), Color("bdb05c"), 12, F.WOOD)


func wake() -> void:
	pool(C.x, C.y, R - 0.15, level, 1.0)
	_ladle = near_root.get_node_or_null("ladle") as Node3D
	var s := on_ground(STONE.x, STONE.y)
	_rest = Transform3D(Basis(U_, 0.25), s + U_ * (HIGH + 0.045) + Vector3(0.02, 0, 0.0))
	var j := on_ground(JAR.x, JAR.y)
	var away := Vector3(j.x - s.x, 0, j.z - s.z).normalized()
	_over = Transform3D(F.basis(atan2(away.x, away.z) - PI * 0.5), j + U_ * 0.62 - away * 0.30)
	if _ladle:
		_ladle.transform = _rest
	_line = int(state().get("line", 0)) % 4
	hotspot(j + Vector3(0.1, 0.7, 1.0), 2.0, "regions.moss_spring.pour", pour, func() -> bool: return _t < 0.0)
	guests("butterflies", PackedVector2Array([C + Vector2(4.5, 3.0), C + Vector2(-6.0, 4.0)]), 7.5, 18.0)
	guests("songbirds", PackedVector2Array([C + Vector2(5.5, 5.5), C + Vector2(-9.0, 3.0)]), 6.0, 18.5)
	guests("glowmoths", PackedVector2Array([C + Vector2(2.0, 4.0), C + Vector2(-7.0, 0.0)]), 19.0, 5.0)
	guests("frogs", PackedVector2Array([C + Vector2(3.6, 1.2)]), 0.0, 24.0)


func sleep() -> void:
	_ladle = null
	_t = -1.0


func pour() -> void:
	var P = G.sys("player")
	if P:
		P.act("kneel")
	_t = 0.0
	_sung = false
	sound("splash", on_ground(STONE.x, STONE.y, HIGH), 0.16, 1.7)


func tick(dt: float, _her: Vector3) -> void:
	if _t < 0.0 or _ladle == null:
		return
	_t += dt
	var u := smoothstep(0.15, 0.85, _t) - smoothstep(2.2, 3.0, _t)
	var tip := smoothstep(0.85, 1.25, _t) - smoothstep(1.9, 2.2, _t)
	var xf := _rest.interpolate_with(_over, u)
	xf.origin.y += 0.28 * sin(u * PI)
	xf.basis = xf.basis * Basis(Vector3.RIGHT, -1.75 * tip)
	_ladle.transform = xf
	if _t > 1.05 and not _sung:
		_sung = true
		var j := on_ground(JAR.x, JAR.y, 0.1)
		var fx = G.sys("fx")
		if fx:
			fx.burst("splash", j + U_ * 0.10, {"scale": 0.30})
		sound("splash", j, 0.18, 1.45)
		sound("jar_song_%d" % (_line + 1), on_ground(JAR.x + 0.2, JAR.y, 0.8), 1.0, 1.0, 0.7)
		var st := state()
		var heard := int(st.get("heard", 0)) | (1 << _line)
		var fresh := heard != int(st.get("heard", 0))
		st["heard"] = heard
		if fresh:
			say("song%d" % _line, {}, 7.0)
			if heard == 15:
				done()
		else:
			say("again%d" % (_line % 3), {}, 5.0)
		_line = (_line + 1) % 4
		st["line"] = _line
	if _t > 6.5:                                             # the next ladle once the last drops are thin
		_t = -1.0
		_ladle.transform = _rest
