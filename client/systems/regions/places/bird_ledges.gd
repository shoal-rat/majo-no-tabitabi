extends "res://systems/regions/place.gd"
## 白鸟崖, the lookout over the bird ledges at the west end of the Organ Shore (docs/systems/regions.md): a breastwork of short
## columns, a bench behind it, a bone whistle on a post, and a slate on which somebody counts the birds in fives. At the
## whistle the whole face of the cliff goes up, wheels over the sea and comes back (organ_shore.gd holds the birds).
## Learnt from Látrabjarg and the Farne Islands.

const F := Forms
const Columns := preload("res://systems/regions/columns.gd")
const U_ := Vector3.UP
const C := Vector2(1608.0, -932.0)
const POST := Vector2(1610.1, -933.4)
const SLATE := Vector2(1605.9, -933.3)

var stone: ShaderMaterial
var _back := -1.0


func make_materials() -> void:
	stone = ShaderMaterial.new()
	stone.shader = load("res://render/basalt.gdshader")
	stone.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))


func near() -> void:
	var c = Columns.new(0.62, Rect2(C.x - 4.2, C.y - 4.2, 8.4, 6.4))
	for n in c.count():
		var p: Vector2 = c.at(n)
		var g := ground(p.x, p.y)
		c.top[n] = g
		var d := p - C
		var r := d.length()
		var turn := atan2(d.x, -d.y)                           # 0: out to sea
		if absf(turn) > 1.75 or r < 2.55 or r > 3.55:
			continue
		var out := smoothstep(1.75, 1.2, absf(turn))
		c.top[n] = g + lerpf(0.22, 0.86, out) - 0.16 * c.chance(n) - (0.22 if r > 3.05 else 0.0)
		c.kind[n] = 1
		c.lean[n] = 0.05
		c.wear[n] = 90 if r < 2.9 else 0
	c.settle()
	surface("wall", c.build(1), {"finish": stone, "to": 260.0})
	solid_faces(c.faces)
	var k := part("things", {"to": 200.0})
	k.rng.seed = 3
	F.bench(k, on_ground(C.x, C.y + 0.4), PI, 1.8, Color("5d7f8f"))
	solid_box(Transform3D(Basis(), on_ground(C.x, C.y + 0.4) + U_ * 0.24), Vector3(1.8, 0.48, 0.45))
	# the post with the whistle
	var p := on_ground(POST.x, POST.y)
	k.beam(p - U_ * 0.3, p + U_ * 1.55, 0.12, F.OAK, F.WOOD)
	k.beam(p + Vector3(0, 1.42, 0), p + Vector3(-0.34, 1.42, 0.05), 0.07, F.OAK, F.WOOD)
	k.cord(PackedVector3Array([p + Vector3(-0.30, 1.40, 0.05), p + Vector3(-0.31, 1.24, 0.05)]), 0.010, Color("c9b98c"), F.STRAW, 4)
	F.tube(k, PackedVector3Array([p + Vector3(-0.31, 1.25, 0.05), p + Vector3(-0.315, 1.15, 0.055), p + Vector3(-0.305, 1.04, 0.06)]), PackedVector2Array([Vector2(0.020, 0.020), Vector2(0.014, 0.014), Vector2(0.018, 0.018)]), [Color("efe4c8"), Color("f4ecd6"), Color("e6d8b6")], F.WORN, 8)
	for h in [1.09, 1.13]:
		k.bead(p + Vector3(-0.31, h, 0.075), 0.005, 0.005, Color("3b332a"), 0)
	solid_cylinder(p, 0.12, 1.5)
	# the slate, tallied in fives
	var s := on_ground(SLATE.x, SLATE.y)
	var b := F.basis(0.30) * Basis(Vector3.RIGHT, -0.16)
	for x in [-0.42, 0.42]:
		k.beam(s + b * Vector3(x, -0.2, -0.10), s + b * Vector3(x, 1.42, -0.04), 0.07, F.OAK, F.WOOD)
	k.block(s + b * Vector3(0, 0.98, 0), Vector3(0.96, 0.74, 0.045), Color("39424e"), b, F.WORN)
	k.beam(s + b * Vector3(-0.50, 1.37, 0.01), s + b * Vector3(0.50, 1.37, 0.01), 0.05, F.OAK.lightened(0.1), F.WOOD)
	k.beam(s + b * Vector3(-0.50, 0.59, 0.03), s + b * Vector3(0.50, 0.59, 0.03), 0.05, F.OAK.lightened(0.1), F.WOOD, 0.10)
	for i in 23:
		var o := Vector3(-0.40 + 0.115 * (i % 8), 1.27 - 0.20 * (i / 8), 0.026)
		var strokes := [[0.0, 0.0, 0.074, 0.0], [0.037, 0.0, 0.037, -0.13], [0.037, -0.062, 0.070, -0.062], [0.010, -0.055, 0.010, -0.13], [-0.004, -0.13, 0.080, -0.13]]
		for j in 5 if i < 22 else 3:
			var q: Array = strokes[j]
			var w := Vector3(k.jitter(-0.004, 0.004), k.jitter(-0.004, 0.004), 0)
			k.beam(s + b * (o + w + Vector3(q[0], q[1], 0)), s + b * (o + w + Vector3(q[2], q[3], 0)), 0.009, Color("e9ece8"), 0, 0.004)
	k.bead(s + b * Vector3(0.22, 0.63, 0.05), 0.012, 0.022, Color("f4f4ee"), 0)
	solid_box(Transform3D(b, s + b * Vector3(0, 0.75, 0)), Vector3(1.0, 1.5, 0.16))
	F.path_lamp(k, on_ground(C.x + 2.2, C.y + 2.4), 0.85, true)


func wake() -> void:
	hotspot(on_ground(POST.x - 0.3, POST.y + 0.3, 1.2), 1.5, "regions.bird_ledges.blow", blow, func() -> bool: return _back <= 0.0)
	hotspot(on_ground(SLATE.x, SLATE.y + 0.4, 1.0), 1.3, "regions.bird_ledges.slate", func() -> void: say("tally", {}, 5.5))
	hotspot(on_ground(C.x, C.y + 0.6, 0.6), 1.3, "regions.bird_ledges.sit", _sit)


func sleep() -> void:
	_back = -1.0


func blow() -> void:
	var P = G.sys("player")
	if P:
		P.act("offer")
	sound("bone_whistle", on_ground(POST.x, POST.y, 1.4), 1.0)
	_back = 17.0
	var R = G.sys("regions")
	var organ = R.place("organ_shore") if R else null
	if organ and organ.awake:
		organ.startle(on_ground(C.x, C.y), 128.0)
	if not state().get("blown", false):
		say("up", {}, 4.5)


func tick(dt: float, _her: Vector3) -> void:
	if _back > 0.0:
		_back -= dt
		if _back <= 0.0 and not state().get("blown", false):
			say("back", {}, 5.0)
			done()
			state()["blown"] = true


func _sit() -> void:
	var P = G.sys("player")
	if P:
		P.act("sit_ground")
	say("rest", {}, 5.0)
