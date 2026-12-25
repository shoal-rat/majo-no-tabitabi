extends "res://systems/regions/place.gd"
## 染坊, the dyers' yard of the Painted Downs (docs/systems/regions.md): eight vats round a mast, and behind each of them its
## own lengths of cloth on two long bars, so that the yard lies in the valley like a flower with eight petals. All but a few faded
## samples are undyed: the dyers are away selling, the vats hold clear water. A tag at each says which earth it wants and where that
## lies. What she pours in climbs in the cloth behind the vat, in one ribbon of the mast, and out in the hills in every
## eighth pennant and streamer. She walks between the lengths and they give way; a gust fills the whole yard.
## Learnt from the drying grounds of Nantong's dyers and the vats of Fes, seen from above.

const F := Forms
const Dyes := preload("res://systems/regions/dyes.gd")
const Shore := preload("res://systems/regions/shore.gd")
const U_ := Vector3.UP
const MIDDLE := Vector2(1552.0, 712.0)
const VATS := 6.3                                # m from the mast
const RIM := 1.32                                # m, a vat's outer edge
const BARS := [9.4, 18.2]                        # m from the mast: where a bar begins and ends
const SPLAY := 0.19                              # rad to either side of a petal's middle
const TALL := [4.5, 6.4]                         # m, the bar's height at both ends
const MAST := 11.6
const EACH := 6                                  # lengths on a bar

var cloth: ShaderMaterial
var _y := 0.0
var _gust := 0.0
var _hop := 0.0


func make_materials() -> void:
	cloth = Dyes.cloth()


## The middle of petal i as an angle: the lanes between them lie north, east, south and west and half-way.
static func turn_of(i: int) -> float:
	return (i + 0.5) * TAU / 8.0


static func out(turn: float) -> Vector3:
	return Vector3(cos(turn), 0, sin(turn))


func _vat(i: int) -> Vector3:
	var d := out(turn_of(i)) * VATS
	return Vector3(MIDDLE.x + d.x, _y, MIDDLE.y + d.z)


## Both ends of a bar, side -1 or 1.
func _bar(i: int, side: float) -> Array:
	var d := out(turn_of(i) + side * SPLAY)
	var e := out(turn_of(i) + side * SPLAY * 0.62)           # the bars run a little towards each other, outward
	var tall: float = 0.5 * sin(i * 2.4 + side)
	return [Vector3(MIDDLE.x, _y + float(TALL[0]) + tall * 0.6, MIDDLE.y) + d * float(BARS[0]), Vector3(MIDDLE.x, _y + float(TALL[1]) + tall, MIDDLE.y) + e * float(BARS[1])]


func _lengths() -> Array:
	var rows := []
	for i in 8:
		for s in [-1.0, 1.0]:
			var ends := _bar(i, s)
			var a: Vector3 = ends[0]
			var b: Vector3 = ends[1]
			var along := (b - a).normalized()
			var flat := Vector3(along.x, 0, along.z).normalized()
			for q in EACH:
				var t := (q + 0.5) / EACH
				var p := a.lerp(b, t) - U_ * 0.06
				var hem := 0.42 + 0.5 * fmod((i * 7 + q * 3 + s) * 0.618, 1.0)
				var old: bool = (2 * i + int(s > 0.0)) % 3 > 0 and q == (i * 5 + (3 if s > 0.0 else 1)) % EACH      # one of last year's hangs among the new
				rows.append([Transform3D(Basis(flat, U_, flat.cross(U_)).scaled_local(Vector3(a.distance_to(b) / EACH * 0.90, p.y - _y - hem, 1.0)), p), i, fmod((i * 5 + q + s) * 0.618, 1.0), Dyes.LENGTH, 1.0 if old else 0.0])
	return rows


# ---- always there ----------------------------------------------------------------------------------------------------
func far() -> void:
	_y = ground(MIDDLE.x, MIDDLE.y)
	var mid := Vector3(MIDDLE.x, _y, MIDDLE.y)
	var k = part("yard", {"to": 760.0})
	k.rng.seed = 21
	# the mast, a wheel at its top for the ribbons
	k.lathe(mid, PackedVector2Array([Vector2(1.25, -0.5), Vector2(1.2, 0.26), Vector2(1.05, 0.36), Vector2(0.01, 0.38)]), F.SLATE_STONE.lightened(0.12), 18, F.WORN)
	k.beam(mid, mid + U_ * MAST, 0.24, F.OAK, F.WOOD, 0.24)
	k.hoop(mid + U_ * (MAST - 0.7), 1.05, 0.075, F.OAK.lightened(0.1), Basis(), 24, F.WOOD)
	for i in 4:
		var d := out(i * PI / 4.0) * 1.05
		k.beam(mid + U_ * (MAST - 0.7) + d, mid + U_ * (MAST - 0.7) - d, 0.06, F.OAK, F.WOOD, 0.06)
	k.bead(mid + U_ * (MAST + 0.12), 0.22, 0.34, Color("e4b357"), 4)
	for i in 8:
		for s in [-1.0, 1.0]:
			var ends := _bar(i, s)
			var a: Vector3 = ends[0]
			var b: Vector3 = ends[1]
			var side := (b - a).cross(U_).normalized()
			k.beam(a - (b - a).normalized() * 0.35, b + (b - a).normalized() * 0.45, 0.11, F.PALE_WOOD.darkened(0.12), F.WOOD, 0.11)
			for e: Vector3 in [a, a.lerp(b, 0.5), b]:         # shear legs, tied where they cross
				var foot := ground(e.x, e.z) - 0.35
				for q in [-1.0, 1.0]:
					k.beam(Vector3(e.x, foot, e.z) + side * 0.62 * float(q), e + U_ * 0.42 - side * 0.14 * float(q), 0.10, F.PALE_WOOD.darkened(0.2), F.WOOD, 0.10)
				k.hoop(e + U_ * 0.05, 0.12, 0.05, F.ROPE_PALE, Basis(), 8, 0)
	for i in 8:
		var v := _vat(i)
		var stone := F.SLATE_STONE.lerp(Dyes.earth(i), 0.22).lightened(0.08)
		k.lathe(v, PackedVector2Array([Vector2(RIM + 0.10, -0.4), Vector2(RIM + 0.06, 0.40), Vector2(RIM - 0.02, 0.52), Vector2(RIM - 0.26, 0.54), Vector2(RIM - 0.32, 0.46), Vector2(RIM - 0.34, 0.05)]), stone, 20, F.WORN)
		for q in 7:                                          # what has run over the rim, a stain on the ground side
			var a := turn_of(i) + PI + (q - 3) * 0.32
			var at := v + out(a) * (RIM + 0.075)
			k.beam(at + U_ * 0.44, at + U_ * (0.44 - 0.12 - 0.22 * (k.jitter(0.0, 1.0) as float)), 0.09, Dyes.earth(i).lerp(Dyes.ink(i), 0.6), 0, 0.02)
	_house(k)
	# the cloth: rough from afar, fine near by (near())
	_parts.append(["lengths_afar", Dyes.many(Dyes.weave(2, 5, 1.0, 0.0), _lengths()), {"finish": cloth, "from": 95.0, "to": 1500.0}])
	var bands := []
	for i in 8:
		var from := mid + U_ * (MAST - 0.72) + out(turn_of(i)) * 1.05
		var ends := _bar(i, -1.0)
		var to: Vector3 = (Vector3(ends[0]) + Vector3(_bar(i, 1.0)[0])) * 0.5 + U_ * 0.1
		var d := to - from
		var across := d.cross(U_).normalized()
		bands.append([Transform3D(Basis(across * 0.55, -d, across.cross(d).normalized()), from), i, i * 0.37, Dyes.BAND])
	_parts.append(["ribbons", Dyes.many(Dyes.weave(2, 14, 1.0, 0.0), bands), {"finish": cloth, "to": 700.0}])


## The dyers' house at the end of the valley, its door open to the yard; bales, baskets, a cart that stayed behind.
func _house(k) -> void:
	var h := _house_at()
	F.hut(k, h[0], h[1], Vector3(6.4, 2.7, 4.4), Color("b9654a"), true, 3.4)
	var b: Basis = F.basis(h[1])
	var at: Vector3 = h[0]
	F.steps(k, at + b * Vector3(-1.45, 0.30, 2.62), h[1], 1.7, 2)
	for i in 3:                                              # rolled cloth beside the door, still cream
		var p := at + b * Vector3(0.9 + 0.5 * i, 0.34 + (0.30 if i == 1 else 0.0), 2.86)
		k.cord(PackedVector3Array([p - b.x * 0.62, p + b.x * 0.62]), 0.17, Color("e8dabb").darkened(0.05 * i), 0, 9)
	F.basket(k, at + b * Vector3(2.5, 0.0, 3.3), 0.3, 1.15)
	F.pot(k, at + b * Vector3(-2.9, 0.0, 3.1), 0.8, 0.9)


## [where, which way it looks]
func _house_at() -> Array:
	var p := on_ground(MIDDLE.x + 26.0, MIDDLE.y)
	return [Vector3(p.x, maxf(p.y, _y) + 0.05, p.z), -PI * 0.5]


# ---- near by ---------------------------------------------------------------------------------------------------------
func near() -> void:
	var mid := Vector3(MIDDLE.x, _y, MIDDLE.y)
	_parts.append(["lengths", Dyes.many(Dyes.weave(7, 15, 1.0, 0.3), _lengths()), {"finish": cloth, "to": 95.0}])
	var rounds := []
	for i in 8:
		rounds.append([Transform3D(Basis().scaled(Vector3(RIM - 0.30, 1.0, RIM - 0.30)), _vat(i) + U_ * 0.40), i, i * 0.29, Dyes.LIQUOR])
	_parts.append(["liquor", Dyes.many(Dyes.liquor(), rounds), {"finish": cloth, "to": 260.0, "shadow": false}])
	solid_cylinder(mid - U_ * 0.3, 1.15, 0.68)
	solid_cylinder(mid, 0.2, MAST)
	var k = part("tools", {"to": 150.0})
	k.rng.seed = 5
	for i in 8:
		var v := _vat(i)
		solid_cylinder(v - U_ * 0.3, RIM + 0.05, 0.86)
		var o := out(turn_of(i))
		var s := o.cross(U_)
		# a paddle across the rim, a tag on a post with a dab of the colour
		k.beam(v + s * 1.55 + U_ * 0.60 - o * 0.35, v - s * 1.1 + U_ * 0.36 - o * 0.1, 0.05, F.OAK, F.WOOD, 0.05)
		k.block(v - s * 0.95 + U_ * 0.38 - o * 0.1, Vector3(0.34, 0.03, 0.20), F.OAK.lightened(0.1), Basis(U_, turn_of(i)), F.WOOD)
		var post := _tag(i)
		k.beam(post - U_ * 0.3, post + U_ * 0.98, 0.07, F.OAK, F.WOOD, 0.07)
		var f := F.basis(atan2(-o.x, -o.z)) * Basis(Vector3.RIGHT, -0.35)
		k.block(post + U_ * 1.05, Vector3(0.62, 0.40, 0.035), F.PALE_WOOD, f, F.WOOD)
		k.block(post + U_ * 1.05 + f * Vector3(0.21, 0.0, 0.021), Vector3(0.10, 0.28, 0.006), Dyes.ink(i), f)
		for e: Vector3 in _bar(i, -1.0) + _bar(i, 1.0):
			solid_cylinder(Vector3(e.x, _y - 0.2, e.z), 0.34, e.y - _y + 0.3)
	# stools to sit on and wring, a trough, pegs in a bucket
	for i in 3:
		var p := on_ground(MIDDLE.x + cos(0.12 + i * 2.1) * 3.6, MIDDLE.y + sin(0.12 + i * 2.1) * 3.6)
		k.lathe(p, PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.15, 0.30), Vector2(0.24, 0.34), Vector2(0.24, 0.41), Vector2(0.01, 0.42)]), F.PALE_WOOD, 10, F.WOOD)
	var h := _house_at()
	solid_box(Transform3D(F.basis(h[1]), h[0] + U_ * 0.85), Vector3(6.7, 4.3, 4.8))
	solid_roof(h[0] + U_ * 3.07, F.basis(h[1]), 3.2, 2.2, true)


## Where the tag of a vat stands: on the side of the mast.
func _tag(i: int) -> Vector3:
	var t := turn_of(i) + 0.27
	return on_ground(MIDDLE.x + cos(t) * (VATS - 1.15), MIDDLE.y + sin(t) * (VATS - 1.15))


func begin() -> void:                 # the cloth is seen from afar, long before she comes
	Dyes.show()


func wake() -> void:
	G.on("spell:cast", _cast)
	for i in 8:
		var o := out(turn_of(i))
		var n := Label3D.new()
		n.text = G.t("regions.painted_downs.colour%d" % i)
		n.font = preload("res://ui/theme/mv_fonts.gd").display(600, 0.04, 56)
		n.font_size = 56
		n.pixel_size = 0.0022
		n.modulate = Color("4a3426")
		n.outline_size = 0
		n.double_sided = false
		n.visibility_range_end = 26.0
		var f := F.basis(atan2(-o.x, -o.z)) * Basis(Vector3.RIGHT, -0.35)
		n.transform = Transform3D(f, _tag(i) + U_ * 1.05 + f * Vector3(-0.06, 0.0, 0.022))
		near_root.add_child(n)
		hotspot(_vat(i) + U_ * 0.7, 2.25, "regions.dye_yard.pour", pour.bind(i), func() -> bool: return Dyes.has("found", i) and not Dyes.has("dyed", i))
		hotspot(_tag(i) + U_ * 1.0, 1.5, "regions.dye_yard.read", _read.bind(i), func() -> bool: return not Dyes.has("found", i))
	var h := _house_at()
	hotspot(h[0] + F.basis(h[1]) * Vector3(-1.45, 1.4, 2.9), 1.9, "regions.dye_yard.note", func() -> void: say("letter_done" if Dyes.count("dyed") == 8 else "letter", {}, 9.0))
	guests("butterflies", PackedVector2Array([MIDDLE + Vector2(9, 12), MIDDLE + Vector2(-12, 8)]), 7.0, 18.5)
	guests("songbirds", PackedVector2Array([MIDDLE + Vector2(4, -21), MIDDLE + Vector2(-20, 6)]), 6.0, 18.0)


func sleep() -> void:
	G.off("spell:cast", _cast)
	if cloth:
		cloth.set_shader_parameter("her", Vector4(0, -999, 0, 0))
		cloth.set_shader_parameter("gust", 0.0)


func _read(i: int) -> void:
	sound("paper", _tag(i), 0.4)
	say("hint%d" % i, {}, 6.0)


## The earth goes into the water, and the cloth begins to drink.
func pour(i: int) -> void:
	if not Dyes.has("found", i) or Dyes.has("dyed", i):
		return
	var P = G.sys("player")
	if P:
		P.act("offer")
	Dyes.put("dyed", i)
	var v := _vat(i) + U_ * 0.45
	sound("splash", v, 0.55, 0.9)
	sound("bubble", v, 0.5, 0.8, 0.4)
	sound("chime", v, 0.5, 0.84 + 0.07 * i, 0.9)
	var fx = G.sys("fx")
	if fx:
		var c := Dyes.ink(i).to_rgba32() >> 8
		fx.burst("splash", v, {"scale": 0.7, "color": c})
		fx.ring(v, {"radius": 2.6, "color": c, "dur": 1.2, "intensity": 0.7})
	var n := Dyes.count("dyed")
	say("first" if n == 1 else "all" if n == 8 else "poured", {"colour": G.t("regions.painted_downs.colour%d" % i), "left": 8 - n}, 6.0)
	if n == 8:
		var R = G.sys("regions")
		var downs = R.place("painted_downs") if R else null
		if downs:
			downs.done()
		_gust = 1.0


func _cast(e) -> void:
	var c := Shore.cast_of(e, "wind")
	if c.is_empty():
		return
	if Vector2(c.from.x - MIDDLE.x, c.from.z - MIDDLE.y).length() < 34.0:
		_gust = maxf(_gust, 1.0 if c.big else 0.7)
		sound("wings", Vector3(MIDDLE.x, _y + 3.0, MIDDLE.y), 0.35, 0.7)


func tick(dt: float, her: Vector3) -> void:
	Dyes.climb(dt)
	if _gust > 0.0:
		_gust = maxf(0.0, _gust - dt * 0.42)
		cloth.set_shader_parameter("gust", _gust * _gust)
	var near_ := Vector2(her.x - MIDDLE.x, her.z - MIDDLE.y).length() < 26.0 and her.y < _y + 5.0
	cloth.set_shader_parameter("her", Vector4(her.x, her.y if near_ else -999.0, her.z, 1.0))
