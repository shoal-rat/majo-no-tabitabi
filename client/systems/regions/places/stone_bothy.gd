extends "res://systems/regions/place.gd"
## 采石人的小屋, the quarrymen's bothy on the cliff of the Organ Shore (docs/systems/regions.md): its gable is laid of short
## columns with their ends outward, its turf roof is tied down with stones. Beside it eight splinters of basalt hang from a
## beam. Each stroke is the next note of the tune the holed stones know, at whatever pace she likes; when a line is
## finished and the hall below is hers, the sea gives the same line back. Learnt from the blackhouses of Lewis, the walls of
## Stolpen, the musical stones of Skiddaw and the old hanging chimes of stone.

const F := Forms
const Columns := preload("res://systems/regions/columns.gd")
const Shore := preload("res://systems/regions/shore.gd")
const SeaOrgan := preload("res://systems/audio/sea_organ.gd")
const U_ := Vector3.UP
const HUT := Vector2(1752.5, -750.5)
const YAW := -2.72                              # the way the gable with the door looks: out to sea
const HZ := 1.85                                # half the gable's width, half the length of the house, the walls' height
const HX := 2.6
const TALL := 1.95
const RACK := Vector2(1759.0, -764.5)
const SCALE := [-3, 0, 2, 4, 7, 9, 12, 14]      # the slabs, long to short
const HIGH := 2.18                              # the beam they hang from

var stone: ShaderMaterial
var chime: ShaderMaterial
var _slabs: MultiMesh
var _hang: Array = []                           # Transform3D of each, at rest, about the point it hangs from
var _sway := PackedFloat32Array()
var _loud := PackedFloat32Array()
var _line := 0
var _note := 0
var _t := 0.0
var _reply := -1.0


func make_materials() -> void:
	var noise: Texture2D = load("res://render/tex/noise4.png")
	stone = ShaderMaterial.new()
	stone.shader = load("res://render/basalt.gdshader")
	stone.set_shader_parameter("look_noise", noise)
	chime = stone.duplicate()
	chime.set_shader_parameter("rock", Vector3(0.105, 0.108, 0.128))
	_loud.resize(16)
	_sway.resize(SCALE.size())
	chime.set_shader_parameter("ring", _loud)


func _b() -> Basis:
	return F.basis(YAW - PI * 0.5)                  # the house's own x axis comes out through the door


func far() -> void:
	var at := on_ground(HUT.x, HUT.y)
	var b := _b()
	var k := part("house", {"to": 900.0})
	k.rng.seed = 12
	var up := at + U_ * 0.10
	k.block(at - U_ * 1.35, Vector3(HX * 2.0 + 0.9, 2.94, HZ * 2.0 + 0.9), F.SLATE_STONE.darkened(0.15), b, F.FIELD_STONE)
	for s in [-1.0, 1.0]:                                  # the long walls, dry stone, leaning in a little
		k.block(up + b * Vector3(0, TALL * 0.5, s * (HZ - 0.16)), Vector3(HX * 2.0 - 0.3, TALL + 0.1, 0.52), F.SLATE_STONE.darkened(0.08), b, F.FIELD_STONE)
	k.block(up + b * Vector3(-HX + 0.24, TALL * 0.5 + 0.3, 0), Vector3(0.5, TALL + 0.7, HZ * 2.0 - 0.2), F.SLATE_STONE.darkened(0.08), b, F.FIELD_STONE)
	var turf := Color("7c8a4a")
	var ridge: float = F.roof_on(k, up + U_ * TALL, b, HX + 0.05, HZ, turf, false, 0.62, false)
	var rise := (HZ + 0.62) * 0.98
	for i in 5:                                              # ropes over it, a stone at each end
		var x := lerpf(-HX - 0.1, HX + 0.1, i / 4.0)
		var way := PackedVector3Array()
		for q in 9:
			var v := lerpf(-1.0, 1.0, q / 8.0)
			way.append(up + U_ * TALL + b * Vector3(x, ridge + 0.03 - absf(v) * rise, v * (HZ + 0.62)))
		k.cord(way, 0.022, Color("b59a66"), F.STRAW, 5)
		for s in [-1.0, 1.0]:
			var e: Vector3 = up + U_ * TALL + b * Vector3(x, ridge - rise - 0.02, s * (HZ + 0.66))
			k.cord(PackedVector3Array([e, e - U_ * 0.34]), 0.018, Color("b59a66"), F.STRAW, 4)
			F.sack(k, e - U_ * 0.44, Vector3(0.13, 0.15, 0.12), Basis(U_, i * 1.3), Color("6f7480"), 40 + i, 3, 3.2, 0.7)
	k.flowers(up + U_ * (TALL + ridge - 0.04) + b * Vector3(0.7, 0, 0.05), 0.30, 3, Color("e7a2bd"))
	k.flowers(up + U_ * (TALL + ridge - 0.04) + b * Vector3(-1.5, 0, -0.05), 0.26, 5, Color("f2d46a"))
	# the chimney, and its smoke-blackened cowl
	k.block(up + b * Vector3(-HX + 0.42, TALL + ridge + 0.05, 0), Vector3(0.56, 0.95, 0.62), F.SLATE_STONE.darkened(0.12), b, F.FIELD_STONE)
	k.block(up + b * Vector3(-HX + 0.42, TALL + ridge + 0.58, 0), Vector3(0.70, 0.10, 0.76), F.SLATE_STONE.darkened(0.3), b, F.WORN)
	_door(k, up, b)
	_gable(up, b)
	_rack(part("rack", {"to": 420.0}))


## The gable: a wall of short columns lying on each other, their ends outward, none flush with the next.
func _gable(up: Vector3, b: Basis) -> void:
	var rise := (HZ + 0.62) * 0.98
	var c = Columns.new(0.33, Rect2(-HZ - 0.2, -TALL - rise - 0.2, HZ * 2.0 + 0.4, TALL + rise + 1.1))
	for n in c.count():
		var p: Vector2 = c.at(n)
		var h := -p.y
		c.top[n] = -0.5
		if absf(p.x) > HZ - 0.02 or h < -0.75 or h > TALL + rise * (1.0 - absf(p.x) / (HZ + 0.62)) - 0.62 * 0.98 + 0.16:
			continue
		if absf(p.x) < 0.52 and h < 1.68 or Vector2(p.x, h - 1.62).length() < 0.60:
			continue                                         # the door
		if Vector2(p.x, h - 2.86).length() < 0.24:
			continue                                         # a small light over it
		c.top[n] = 0.02 + 0.10 * c.chance(n) * c.chance(n, 1)
		c.kind[n] = 1
		c.lean[n] = 0.08
	c.settle()
	var a: Array = c.build(1)
	var o := up + b * Vector3(HX, 0, 0)
	var turned := Basis(U_.cross(b.x), b.x, -U_)             # the honeycomb lies in x and z and grows along y
	for i in a[Mesh.ARRAY_VERTEX].size():
		a[Mesh.ARRAY_VERTEX][i] = o + turned * a[Mesh.ARRAY_VERTEX][i]
		a[Mesh.ARRAY_NORMAL][i] = turned * a[Mesh.ARRAY_NORMAL][i]
	surface("gable", a, {"finish": stone, "to": 700.0})


func _door(k, up: Vector3, b: Basis) -> void:
	var f := b * F.basis(PI * 0.5)                            # +z out through the gable
	var o := up + b * Vector3(HX - 0.30, 0, 0)
	k.block(o + U_ * 0.98 - f.z * 0.10, Vector3(1.24, 2.4, 0.08), Color("23303c"), f)
	for i in 5:
		k.block(o + f * Vector3(-0.44 + 0.22 * i, 0.98 + 0.12 * (1.0 - absf(i - 2.0) * 0.5), 0.0), Vector3(0.205, 1.96 + 0.24 * (1.0 - absf(i - 2.0) * 0.5), 0.06), Color("3f7c86").lightened(k.jitter(-0.05, 0.05)), f, F.WOOD)
	for h in [0.45, 1.55]:
		k.beam(o + f * Vector3(-0.50, h, 0.05), o + f * Vector3(0.50, h, 0.05), 0.11, Color("37626b"), F.WOOD, 0.04)
	k.bead(o + f * Vector3(0.36, 1.02, 0.08), 0.045, 0.05, Color("dfa855"), 4)
	k.block(o + f * Vector3(0, 2.86, -0.04), Vector3(0.52, 0.52, 0.03), Color("f4d9a0"), f, 10, 0.31)
	k.block(up + b * Vector3(HX + 0.42, -0.03, 0), Vector3(0.9, 0.22, 1.5), F.SLATE_STONE.lightened(0.05), b, F.WORN)
	k.lamp(up + b * Vector3(HX + 0.30, 2.05, 0.98), 0.55)
	k.beam(up + b * Vector3(HX - 0.1, 2.30, 0.98), up + b * Vector3(HX + 0.38, 2.30, 0.98), 0.05, F.IRON)
	# what stands about: a chest of wedges, a hammer against the wall, split columns, a kettle
	var side := up + b * Vector3(HX + 0.55, 0, -1.55)
	k.block(side + U_ * 0.16, Vector3(0.44, 0.38, 0.78), Color("7d5a3a"), b, F.WOOD)
	k.block(side + U_ * 0.37, Vector3(0.50, 0.06, 0.84), Color("684a30"), b, F.WOOD)
	for i in 4:
		k.block(side + b * Vector3(-0.08 + 0.05 * i, 0.44, -0.24 + 0.15 * i), Vector3(0.05, 0.08, 0.17), Color("8e97a3"), Basis(U_, 0.4 * i) * b, 4)
	var h0 := up + b * Vector3(HX + 0.30, 0.0, 1.62)
	k.beam(h0, h0 + b * Vector3(-0.18, 1.0, 0.05), 0.04, F.OAK, F.WOOD)
	k.block(h0 + b * Vector3(-0.18, 1.02, 0.05), Vector3(0.12, 0.12, 0.27), Color("7f8791"), b, 4)


## The beam with the hanging stones, a low heap of splinters beside it, a round stone to sit on.
func _rack(k) -> void:
	k.rng.seed = 5
	var a := on_ground(RACK.x - 2.35, RACK.y + 0.12)
	var z := on_ground(RACK.x + 2.35, RACK.y - 0.12)
	var y := maxf(a.y, z.y) + HIGH
	for q: Array in [[a, -1.0], [z, 1.0]]:
		var p: Vector3 = q[0]
		for s in [-1.0, 1.0]:                               # two legs each, crossed under the beam
			k.beam(p + Vector3(0.10 * float(q[1]), -0.3, 0.46 * s), Vector3(p.x, y + 0.20, p.z - 0.10 * s), 0.13, F.OAK, F.WOOD)
		k.beam(Vector3(p.x, p.y + 0.62, p.z + 0.31), Vector3(p.x, p.y + 0.62, p.z - 0.31), 0.09, F.OAK, F.WOOD)
		for i in 4:
			k.hoop(Vector3(p.x, y + 0.02 + 0.045 * i, p.z), 0.12, 0.024, Color("b59a66"), Basis(U_, 0.5 * i), 8, 0)
	k.beam(Vector3(a.x - 0.35, y + 0.10, a.z), Vector3(z.x + 0.35, y + 0.10, z.z), 0.15, F.OAK.lightened(0.06), F.WOOD, 0.14)
	_hang.clear()
	for i in SCALE.size():
		var t := (i + 0.75) / (SCALE.size() + 0.5)
		var p := Vector3(lerpf(a.x, z.x, t), y + 0.03, lerpf(a.z, z.z, t))
		_hang.append(p)
		k.hoop(p + U_ * 0.06, 0.10, 0.016, Color("c9b98c"), k.axis_basis(Vector3.RIGHT), 9, 0)
	for i in 9:
		var p := on_ground(z.x + 0.9 + 0.32 * (i % 3) + k.jitter(-0.1, 0.1) as float, z.z + 0.5 + 0.10 * i)
		var turn := Basis(U_, k.jitter(-0.5, 0.5) as float)
		k.lathe(p + U_ * (0.10 + 0.13 * (i / 3)), PackedVector2Array([Vector2(0.01, -0.42), Vector2(0.10, -0.42), Vector2(0.105, 0.40), Vector2(0.01, 0.42)]), Color("565c68").lightened(k.jitter(-0.03, 0.07)), 6, F.WORN, turn * Basis(Vector3.RIGHT, PI * 0.5))
	var seat := on_ground(RACK.x - 0.4, RACK.y + 2.7)
	F.sack(k, seat + U_ * 0.16, Vector3(0.42, 0.30, 0.38), Basis(), Color("6f7682"), 91, 5, 4.0, 0.5)


## One splinter: six-sided, flat, its hole at the top. Its own height is 1, from the hanging point down.
func _splinter() -> ArrayMesh:
	var p := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var u2 := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	var ring := [Vector2(1.0, 0.0), Vector2(0.62, 0.85), Vector2(-0.58, 0.9), Vector2(-1.0, 0.1), Vector2(-0.6, -0.85), Vector2(0.55, -0.9)]
	var rows := [[-0.13, 0.55], [-0.17, 0.92], [-0.55, 1.0], [-0.93, 0.95], [-1.0, 0.60]]
	for j in rows.size() - 1:
		for i in 6:
			var a: Vector2 = ring[i]
			var c: Vector2 = ring[(i + 1) % 6]
			var f := p.size()
			var out := Vector3(a.y - c.y, 0, c.x - a.x).normalized() * -1.0
			for q: Array in [[a, rows[j], -1.0], [c, rows[j], 1.0], [c, rows[j + 1], 1.0], [a, rows[j + 1], -1.0]]:
				var e: Vector2 = q[0]
				p.append(Vector3(e.x * 0.125 * float(q[1][1]), q[1][0], e.y * 0.055 * float(q[1][1])))
				nn.append(out)
				uv.append(Vector2(float(q[2]) * 0.8, float(q[1][0]) * 0.4))
				u2.append(Vector2(0.31, 40.0))
				col.append(Color(0.75 if absf(float(q[1][0]) + 0.55) < 0.1 else 0.25, 1.0, 1.0, 0.0))
			ix.append_array(PackedInt32Array([f, f + 1, f + 2, f, f + 2, f + 3]))
	for e: Array in [[0, -0.13, 1.0], [4, -1.0, -1.0]]:
		var f := p.size()
		for i in 6:
			var a: Vector2 = ring[i]
			p.append(Vector3(a.x * 0.125 * float(rows[e[0]][1]), e[1], a.y * 0.055 * float(rows[e[0]][1])))
			nn.append(Vector3(0, e[2], 0))
			uv.append(Vector2(0.5, 0.0))
			u2.append(Vector2(1.31, 40.0))
			col.append(Color(0.6, 1.0, 1.0, 0.0))
		for i in range(1, 5):
			ix.append_array(PackedInt32Array([f, f + i + 1, f + i]) if float(e[2]) > 0.0 else PackedInt32Array([f, f + i, f + i + 1]))
	for t in range(0, ix.size(), 3):                         # whichever way they were listed: outward
		var a := p[ix[t]]
		var n := (p[ix[t + 1]] - a).cross(p[ix[t + 2]] - a)
		if n.dot(nn[ix[t]]) > 0.0:
			var w := ix[t + 1]
			ix[t + 1] = ix[t + 2]
			ix[t + 2] = w
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Columns.arrays(p, nn, uv, u2, col, ix))
	return m


func near() -> void:
	var b := _b()
	var at := on_ground(HUT.x, HUT.y)
	solid_box(Transform3D(b, at + U_ * (TALL * 0.5 + 0.1)), Vector3(HX * 2.0 + 0.1, TALL + 0.5, HZ * 2.0 + 0.2))
	solid_box(Transform3D(b, at + U_ * (TALL + 0.8)), Vector3(HX * 2.0 + 0.9, 1.0, HZ * 1.6))
	solid_box(Transform3D(b, at - U_ * 1.35), Vector3(HX * 2.0 + 0.9, 2.94, HZ * 2.0 + 0.9))
	for s in [-2.35, 2.35]:
		solid_cylinder(on_ground(RACK.x + s, RACK.y, -0.2), 0.18, 2.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _splinter()
	mm.instance_count = SCALE.size()
	for i in SCALE.size():
		mm.set_instance_transform(i, _at(i, 0.0))
		mm.set_instance_color(i, Color(1.0, 1.0, (i + 1) / 16.0, 1.0))
	_slabs = mm
	_parts.append(["slabs", mm, {"finish": chime, "to": 160.0}])


func _long(i: int) -> float:
	return lerpf(1.62, 0.92, i / float(SCALE.size() - 1))


func _at(i: int, swing: float) -> Transform3D:
	var s := Vector3(lerpf(1.18, 0.86, i / 7.0), _long(i), 1.0)
	return Transform3D(Basis(Vector3.RIGHT, swing) * Basis(U_, 0.06 * sin(i * 2.3)).scaled_local(s), _hang[i])


func wake() -> void:
	G.on("spell:cast", _cast)
	_line = int(state().get("line", 0)) % 4
	_note = 0
	hotspot(on_ground(RACK.x, RACK.y + 0.3, 1.1), 2.4, "regions.stone_bothy.strike", strike)
	guests("songbirds", PackedVector2Array([RACK + Vector2(5.0, 4.0), HUT + Vector2(-5.0, 2.0)]), 6.0, 18.5)
	guests("butterflies", PackedVector2Array([RACK + Vector2(-5.0, 5.0)]), 8.0, 18.0)


func sleep() -> void:
	G.off("spell:cast", _cast)
	_slabs = null
	_reply = -1.0


## Any stroke is right: it is always the tune's next note.
func strike() -> void:
	var P = G.sys("player")
	if P:
		P.act("offer")
	var notes: Array = SeaOrgan.StoneSong.LINES[_line]
	_sound(SCALE.find(int(notes[_note][0])), 1.0)
	_note += 1
	if _note < notes.size():
		return
	_note = 0
	var was := _line
	_line = (_line + 1) % 4
	var st := state()
	st["line"] = _line
	var told := int(st.get("told", 0))                      # a bit for each line she has finished
	if told & (1 << was) == 0:
		told |= 1 << was
		st["told"] = told
		say("line%d" % was, {}, 5.0)
	if told == 15:
		done()
	var organ = _organ()
	if organ and organ.awake and organ.solved >= organ.PHRASES.size():
		organ.line = was
		_reply = 1.7


func _organ():
	var R = G.sys("regions")
	return R.place("organ_shore") if R else null


func _sound(i: int, how: float) -> void:
	if i < 0 or _slabs == null:
		return
	_loud[i + 1] = maxf(_loud[i + 1], how)
	_sway[i] = maxf(_sway[i], 0.17 * how)
	var p: Vector3 = _hang[i] - U_ * _long(i) * 0.55
	sound("slab_ring", p, 0.85 * how, pow(2.0, SCALE[i] / 12.0))
	var fx = G.sys("fx")
	if fx and how > 0.6:
		fx.ring(p, {"radius": 0.9, "color": 0x7df0d2, "dur": 0.6, "intensity": 0.7})


## A gust sets all of them going, near ones first.
func _cast(e) -> void:
	var c := Shore.cast_of(e, "wind")
	if c.is_empty() or _hang.is_empty():
		return
	for i in SCALE.size():
		var d := Vector2(_hang[i].x - c.from.x, _hang[i].z - c.from.z)
		if d.length() < 12.0 and (d.normalized().dot(c.to) > 0.72 or d.length() < 1.5):
			_loud[i + 1] = maxf(_loud[i + 1], 0.6)
			_sway[i] = 0.34
			sound("slab_ring", _hang[i] - U_, 0.42, pow(2.0, SCALE[i] / 12.0), d.length() * 0.05 + 0.11 * (i % 3))


func tick(dt: float, _her: Vector3) -> void:
	_t += dt
	var lit := false
	for i in SCALE.size():
		if _loud[i + 1] > 0.0:
			_loud[i + 1] = maxf(0.0, _loud[i + 1] - dt * 0.9)
			lit = true
		if _sway[i] > 0.0:
			_sway[i] = maxf(0.0, _sway[i] - dt * 0.045 - _sway[i] * dt * 0.5)
			if _slabs:
				_slabs.set_instance_transform(i, _at(i, _sway[i] * sin(_t * (4.6 + 0.25 * i))))
	if lit:
		chime.set_shader_parameter("ring", _loud)
	if _reply > 0.0:
		_reply -= dt
		if _reply <= 0.0:
			var organ = _organ()
			if organ and organ.awake:
				organ.play_line()
				if not state().get("answered", false):
					state()["answered"] = true
					say("answer", {}, 5.0)
