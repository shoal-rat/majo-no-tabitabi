extends RefCounted
## letter — somebody tore a letter up and gave it to the wind. Four pieces come down before her, one after the other, each
## in a whirl of shreds; there are a few words on it. Put together they say what is going on somewhere: a byway's rumour, and
## its place on the map.

const Silk := preload("res://systems/wilds/wind_silk.gd")
const SILK := preload("res://systems/wilds/wind_silk.gdshader")
const Strip := preload("res://systems/byways/strip.gd")
const N := 4
const NEAR := 5.0
const FALL := 1.5
const MISSES := 3              # pieces that may get past her
const GOES := 1.6              # s in which the wind takes the rest of it away
const OWN := 5                 # letters of nobody in particular, for when there is nothing left to hear
const SIZE := 2.3
const READ := 0.038            # and never smaller than this share of its distance (m of paper a metre)
const SHREDS := 9              # little ones that whirl round each piece
const MARKS := "，。、！？；：」』”’…—"

var D                          # sky.gd
var _tale := {}
var _parts := PackedStringArray()
var _have := PackedByteArray()
var _order: Array = []
var _i := 0
var _miss := 0
var _t := 0.0
var _node: MultiMeshInstance3D  # the piece itself and its shreds: one draw
var _tail = null               # the line it draws in the air
var _p := Vector3.ZERO
var _spin := 0.0
var _flutter := 0.0
var _strip
var _after := -1.0
var _away := -1.0              # s since the wind has taken the rest of it
var _floor := 0.0              # the ground under it, asked five times a second
var _look := 0.0


func begin(p: Vector3, _v: Vector3) -> bool:
	if D.sky("rain") > 0.3 or D.night() > 0.7:
		return false
	_tale = D.rumour(p)
	var text: String = _tale.text if not _tale.is_empty() else G.t("winds.letter.own.%d" % (1 + D.rng.randi() % OWN))
	_have.resize(N)
	_parts = tear(text)
	_order = [[1, 3, 0, 2], [2, 0, 3, 1], [3, 1, 2, 0]][D.rng.randi() % 3]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _scrap()
	mm.instance_count = SHREDS + 1
	_node = MultiMeshInstance3D.new()
	_node.multimesh = mm
	_node.material_override = ShaderMaterial.new()
	_node.material_override.shader = SILK
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.custom_aabb = AABB(Vector3.ONE * -9.0, Vector3.ONE * 18.0)
	D.root.add_child(_node)
	_put(p)
	return true


## In four pieces of about the same length; a comma stays with the word before it.
static func tear(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var from := 0
	for i in N:
		var to := text.length() if i == N - 1 else maxi(from + 1, roundi(text.length() * (i + 1) / float(N)))
		while to < text.length() and MARKS.contains(text[to]):
			to += 1
		out.append(text.substr(from, to - from))
		from = to
	return out


## A torn bit of paper, 0.4 across: two lines of writing, a ragged edge, one corner turned up.
static func _scrap() -> ArrayMesh:
	var k := Silk.new()
	var rim := [Vector2(-0.20, -0.16), Vector2(-0.06, -0.185), Vector2(0.05, -0.15), Vector2(0.19, -0.175), Vector2(0.205, -0.02), Vector2(0.175, 0.15), Vector2(0.02, 0.165), Vector2(-0.10, 0.14), Vector2(-0.21, 0.155), Vector2(-0.18, 0.0)]
	var at := func(q: Vector2) -> Vector3: return Vector3(q.x, q.y, 0.30 * q.x * q.x + 0.7 * maxf(0.0, q.x + q.y - 0.16))
	for i in rim.size():
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[(i + 1) % rim.size()]
		k.face(at.call(Vector2.ZERO), at.call(a * 0.5), at.call(a), at.call(b), Color("fff6e0"), k.WING)
		k.face(at.call(Vector2.ZERO), at.call(b), at.call(b * 0.5), at.call(Vector2.ZERO), Color("fff6e0"), k.WING)
	for y: float in [0.055, -0.035]:
		for s in [-1.0, 1.0]:                          # on both faces
			var o := Vector3(0, 0, 0.006 * s)
			k.face(at.call(Vector2(-0.13, y)) + o, at.call(Vector2(0.10, y)) + o, at.call(Vector2(0.10, y + 0.022)) + o, at.call(Vector2(-0.13, y + 0.022)) + o, Color("8a6a72"), k.WING)
	return k.build()


## The next piece hangs in the air before her.
func _put(p: Vector3) -> void:
	var yaw: float = D.course(G.sys("player").vel) + D.rng.randf_range(-0.42, 0.42)
	_p = p + Vector3(sin(yaw), 0, cos(yaw)) * D.rng.randf_range(54.0, 68.0)
	_floor = D.floor_at(_p.x, _p.z)
	_look = 0.2
	_p.y = maxf(p.y + D.rng.randf_range(2.0, 6.0), _floor + 9.0)       # white against the woods, and sinking to her
	_flutter = 0.0
	var fx = G.sys("fx")
	if fx:
		if _tail:
			_tail.stop()
		_tail = fx.trail({"color": Color("fff1d6"), "width": 0.34, "life": 2.2, "intensity": 0.75})


func tick(dt: float, p: Vector3) -> bool:
	_t += dt
	if _after >= 0.0:
		_after += dt
		if _after > 5.5:
			leave()
			return true
		return false
	_spin += dt
	if _away >= 0.0:
		_away += dt
		_p.y += 7.0 * _away * dt
		_whirl()
		if _away > GOES:
			leave()
			return true
		return false
	var E = G.sys("elements")
	var b: Vector3 = E.breeze() if E else Vector3.ZERO
	_p += Vector3(b.x * 0.35 + 1.6 * cos(_spin * 1.1), -FALL + 1.1 * sin(_spin * 2.2), b.z * 0.35 + 1.6 * sin(_spin * 0.9)) * dt
	if _tail:
		_tail.push(_p)
	_whirl()
	_flutter -= dt
	if _flutter <= 0.0:
		_flutter = 1.7
		var fx = G.sys("fx")
		if fx:
			fx.burst("pages", _p, {"scale": 0.7})
		D.sfx("paper", {"pos": _p, "vol": 0.7})
	var d := _p.distance_to(p)
	_look -= dt
	if _look <= 0.0:
		_look = 0.2
		_floor = D.floor_at(_p.x, _p.z)
	if d < NEAR:
		_caught(p)
	elif _p.y < _floor + 1.0 or d > 125.0:
		_miss += 1
		if _miss > MISSES:
			part()
			return false
		_put(p)
	return false


## The piece turns over and over; its shreds go round it on a wide slope, like leaves that cannot decide.
func _whirl() -> void:
	var cam = G.sys("camera")
	var off: float = _p.distance_to(cam.cam.global_position) if cam and cam.cam else 0.0
	var big := clampf(off * READ / 0.4, SIZE, SIZE * 2.2) * (1.0 - smoothstep(0.0, GOES, _away))
	_node.global_position = _p
	var mm := _node.multimesh
	mm.set_instance_transform(0, Transform3D(Basis.from_euler(Vector3(0.9 * sin(_spin * 1.7), _spin * 1.3, 0.8 * cos(_spin * 1.3))).scaled(Vector3.ONE * big), Vector3.ZERO))
	for i in SHREDS:
		var own := fposmod(i * 0.618, 1.0)
		var a := i * 2.4 + _spin * (1.5 + own)
		var r := (1.3 + 2.4 * own) * (0.6 + 0.4 * big / SIZE)
		var q := Vector3(cos(a) * r, (own - 0.4) * 3.4 + 0.8 * sin(_spin * 1.9 + i), sin(a) * r)
		mm.set_instance_transform(i + 1, Transform3D(Basis.from_euler(Vector3(_spin * (2.0 + own) + i, a, _spin * 1.4 + i)).scaled(Vector3.ONE * big * (0.24 + 0.16 * own)), q))


func _caught(p: Vector3) -> void:
	_have[_order[_i]] = 1
	_i += 1
	var fx = G.sys("fx")
	if fx:
		fx.burst("pages", p + Vector3(0, 0.6, 0), {"scale": 0.9})
	D.sfx("paper", {"vol": 1.0, "pitch": 0.95 + 0.06 * _i})
	if _strip == null:
		_strip = Strip.new()
		D.root.add_child(_strip)
	_strip.torn(_parts, _have)
	if _i < N:
		_put(p)
		return
	_after = 0.0
	_node.visible = false
	if _tail:
		_tail.stop()
	D.S.met("letter")
	D.sfx("book_close", {"vol": 0.7})
	if not _tale.is_empty():
		D.tell(_tale, "winds.letter.whole")


## The wind has the rest of it.
func part() -> void:
	if _after < 0.0 and _away < 0.0:
		_away = 0.0
		if _tail:
			_tail.stop()


func leave() -> void:
	if _tail:
		_tail.stop()
	if _strip != null and is_instance_valid(_strip):
		_strip.fold()
	_strip = null
	if is_instance_valid(_node):
		_node.queue_free()
