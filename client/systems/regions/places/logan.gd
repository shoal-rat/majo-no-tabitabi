extends "res://systems/regions/wayside.gd"
## A tor on a hilltop, and beside it a rocking stone: tens of tons on one point, a hand sets it going. Each of the five
## knocks its own number, one to five. Rocked in the order of their numbers they wake one after the other: flowers come
## up round the tor, and at sunset the woken stones count themselves. Until its turn has come a stone goes back to sleep.
## Learnt from the Logan Rock of Treen and the Cheesewring in Cornwall, Hound Tor on Dartmoor, Rokkestenen on Bornholm
## and La Roche Tremblante at Huelgoat: granite split along the level, rounded where it lies open, its rubble downhill.

const COUNT := [3, 5, 1, 4, 2]                  # what each knocks
const SWING := 1.75                             # s for one swing there and back
const DUSK := 18.4                              # when they count themselves
const REACH := 14.0                             # m a gust carries

# The blocks: [x, z, half x, half y, half z, yaw, lies on (-1 the ground), sinks (m), leans (x, z)]; +z is where one
# comes up. The stone: [x, z, half size, yaw, the bed's half size].
const TORS := [
	[[-3.9, -0.4, 2.5, 1.55, 2.1, 0.10, -1, 0.5], [-3.7, -0.3, 2.1, 1.20, 1.8, 0.42, 0, 0.0], [-4.1, -0.5, 1.9, 0.85, 1.5, -0.20, 1, 0.0], [-3.8, -0.4, 1.2, 0.62, 1.1, 0.55, 2, 0.0],
		[3.5, -1.0, 2.2, 1.70, 2.0, -0.18, -1, 0.5], [3.7, -0.9, 2.0, 0.95, 1.6, 0.30, 4, 0.0], [3.3, -1.1, 1.5, 0.80, 1.3, -0.42, 5, 0.0],
		[-0.2, -3.6, 2.9, 1.25, 1.5, 0.05, -1, 0.4], [0.1, -3.7, 2.2, 0.80, 1.2, -0.12, 7, 0.0], [6.6, 1.6, 1.1, 0.75, 0.9, 0.7, -1, 0.3], [-6.9, 1.8, 0.9, 0.62, 1.2, -0.5, -1, 0.25]],
	[[0.0, -1.6, 1.55, 1.05, 1.5, 0.2, -1, 0.35], [0.1, -1.5, 1.25, 0.62, 1.2, 0.9, 0, 0.0], [-0.1, -1.6, 1.75, 0.66, 1.6, 0.4, 1, 0.0], [0.2, -1.5, 2.45, 0.62, 2.1, -0.3, 2, 0.0],
		[0.0, -1.7, 3.05, 0.80, 2.6, 0.15, 3, 0.0], [0.35, -1.5, 2.2, 0.52, 1.9, 0.7, 4, 0.0], [-4.6, -2.0, 1.9, 0.95, 1.4, 0.5, -1, 0.4], [4.4, -2.8, 1.6, 1.15, 1.7, -0.3, -1, 0.4], [4.6, -2.7, 1.2, 0.6, 1.2, 0.3, 7, 0.0]],
	[[-5.6, 0.0, 2.2, 0.95, 1.9, 0.10, -1, 0.4], [-2.6, -0.3, 2.3, 1.50, 1.8, -0.08, -1, 0.5], [0.6, -0.4, 2.2, 2.05, 1.9, 0.12, -1, 0.5], [3.6, -0.5, 2.1, 2.45, 1.7, -0.05, -1, 0.5],
		[3.3, -0.4, 2.7, 0.85, 1.7, 0.06, 3, 0.0], [5.6, -0.5, 2.6, 0.72, 1.3, -0.04, 4, 0.15], [0.3, -0.5, 1.9, 0.70, 1.5, -0.2, 2, 0.0], [-2.9, -0.2, 1.6, 0.55, 1.3, 0.35, 1, 0.0], [-7.7, 2.4, 1.0, 0.6, 0.8, 0.9, -1, 0.25]],
	[[-4.6, 0.4, 1.7, 1.50, 1.5, 0.3, -1, 0.4], [-3.6, -3.2, 1.8, 2.10, 1.6, 0.8, -1, 0.5], [-0.4, -4.7, 2.0, 1.75, 1.5, 0.05, -1, 0.5], [3.2, -3.6, 1.8, 2.35, 1.6, -0.7, -1, 0.5],
		[4.8, -0.1, 1.6, 1.35, 1.6, -0.2, -1, 0.4], [4.0, 3.0, 1.2, 0.80, 1.1, 0.4, -1, 0.3], [-3.5, -3.1, 1.4, 0.70, 1.2, 0.2, 1, 0.0], [3.3, -3.5, 1.5, 0.75, 1.3, -0.3, 3, 0.0], [-4.1, 3.2, 1.0, 0.65, 0.9, 1.0, -1, 0.3]],
	[[-6.9, -1.2, 1.55, 1.35, 1.45, 0.2, -1, 0.35], [-4.6, -1.2, 1.1, 0.70, 1.2, 0.0, -1, 0.35], [-2.3, -1.3, 2.2, 1.15, 1.9, 0.06, -1, 0.45], [0.9, -1.3, 2.0, 0.85, 1.6, -0.05, -1, 0.4],
		[3.7, -1.9, 1.5, 1.65, 0.85, 0.12, -1, 0.4], [4.1, -0.6, 1.6, 1.25, 0.80, -0.08, -1, 0.4], [6.9, -1.9, 0.75, 1.45, 0.75, 0.1, -1, 0.35], [7.1, -0.5, 0.75, 1.35, 0.72, -0.15, -1, 0.35]],
]
const STONES := [
	[0.3, 2.4, Vector3(1.95, 0.98, 1.30), 0.25, Vector3(1.7, 0.62, 1.4)],
	[-0.3, 3.9, Vector3(1.75, 1.05, 1.35), -0.30, Vector3(1.5, 0.55, 1.4)],
	[-1.6, 3.9, Vector3(2.15, 0.90, 1.25), 0.10, Vector3(1.8, 0.60, 1.3)],
	[0.0, -0.2, Vector3(1.70, 1.10, 1.40), 0.45, Vector3(1.6, 0.50, 1.5)],
	[-2.2, 2.9, Vector3(2.05, 0.95, 1.40), -0.12, Vector3(1.7, 0.58, 1.4)],
]
const GRANITE := ["a59d94", "9f9c9a", "a99c8f", "a39f98", "9d9890"]
const LARGE := [1.75, 1.65, 1.6, 1.7, 2.1]      # how many times as large the blocks stand there
const STONE_LARGE := 1.25

var b := Basis()
var pivot := Vector3.ZERO                       # the point it stands on
var turn := Basis()
var large := 1.0
var half_ := Vector3.ONE                        # the rocking stone's half size
var _stone_: Node3D
var _bloom: Node3D
var _t := -1.0                                  # s since it was set going, -1 it lies still
var _hits := 0
var _push := 1.0                                # which end goes down first
var _own := false                               # it counts by itself (sunset)
var _hour := 12.0
var _boxes: Array = []


static func order(n: int) -> String:
	return ["一", "两", "三", "四", "五"][clampi(n - 1, 0, 4)]


func plant() -> void:
	super()
	b = F.basis(float(row.get("yaw", 0.0)))
	var s: Array = STONES[k_]
	large = LARGE[k_]
	half_ = (s[2] as Vector3) * STONE_LARGE
	var p := foot + b * Vector3(float(s[0]), 0, float(s[1])) * large
	var bed: Vector3 = (s[4] as Vector3) * STONE_LARGE
	pivot = Vector3(p.x, ground(p.x, p.z) + bed.y * 2.0 - 0.34, p.z)
	turn = b * Basis(U_, float(s[3]))


## The blocks' middles, one after the other: each knows what it lies on.
func _blocks() -> Array:
	var out := []
	for q: Array in TORS[k_]:
		var half := Vector3(q[2], q[3], q[4]) * large
		var p := foot + b * Vector3(float(q[0]), 0, float(q[1])) * large
		if int(q[6]) < 0:
			var low_ := INF
			for i in 6:
				var a := TAU * i / 6.0
				low_ = minf(low_, ground(p.x + cos(a) * half.x * 0.7, p.z + sin(a) * half.z * 0.7))
			p.y = low_ + half.y - float(q[7]) * large
		else:
			var under: Array = out[int(q[6])]
			p.y = (under[0] as Vector3).y + (under[1] as Vector3).y * 0.985 + half.y * 0.955 - float(q[7]) * large
		out.append([p, half, b * Basis(U_, float(q[5]))])
	return out


func far() -> void:
	plant()
	var k = part("tor", {"to": 1500.0, "finish": stone()})
	var col := Color(str(GRANITE[k_]))
	_boxes = []
	var i := 0
	for q: Array in _blocks():
		_boxes.append(F.sack(k, q[0], (q[1] as Vector3) / large, (q[2] as Basis).scaled_local(Vector3.ONE * large), col, 31 + i + k_ * 17, 10 if not low else 6, 5.0))
		i += 1
	var bed: Vector3 = (STONES[k_][4] as Vector3) * STONE_LARGE
	_boxes.append(F.sack(k, pivot - U_ * bed.y * 0.985, bed, turn, col.darkened(0.04), 77 + k_, 8, 3.6, 0.5))
	rise(k, 0)
	k = part("stone", {"to": 900.0, "finish": stone()})      # about its point, set in place by _lay()
	var half := half_
	F.sack(k, U_ * half.y * 0.97, half, Basis(), col.lightened(0.05), 90 + k_, 10, 2.7, 0.75)
	for q in k._p.size():
		k._uvs[q] = Vector2(0.0, 0.9 + maxf(0.0, (k._p[q] as Vector3).y))


func near() -> void:
	plant()
	var rng := RandomNumberGenerator.new()
	rng.seed = 610 + k_
	var r0 := 4.4 * large
	var bits := PackedFloat32Array()
	for i in 46:                                             # what frost has broken off lies downhill
		var a := rng.randf() * TAU
		var r := r0 + 18.0 * pow(rng.randf(), 1.6)
		var p := foot + Vector3(cos(a), 0, sin(a)) * r
		if (p - foot).normalized().dot(b.z) > 0.82:          # the way up stays open
			continue
		p.y = ground(p.x, p.z)
		var s := rng.randf_range(0.35, 1.0) * lerpf(1.6, 0.6, (r - r0) / 18.0)
		bits.append_array(row_of(Transform3D(Basis(Vector3(rng.randf_range(-0.3, 0.3), 1, rng.randf_range(-0.3, 0.3)).normalized(), rng.randf() * TAU) * Basis.from_scale(Vector3(1.0, rng.randf_range(0.6, 0.95), rng.randf_range(0.75, 1.1)) * s), p + U_ * 0.10 * s)))
	var one = Kit.new()
	F.sack(one, Vector3.ZERO, Vector3(0.78, 0.46, 0.60), Basis(), Color(str(GRANITE[k_])), 5 + k_, 4, 3.6, 1.3)
	for q in one._p.size():
		one._uvs[q] = Vector2(0.0, 0.2 + maxf(0.0, (one._p[q] as Vector3).y))
	sow("rubble", one.build(), bits, {"to": 240.0, "cell": 70.0, "finish": stone()})
	var heath := PackedFloat32Array()
	for i in 120:                                            # heather between the blocks
		var a := rng.randf() * TAU
		var r := r0 * 0.7 + 12.0 * sqrt(rng.randf())
		var p := foot + Vector3(cos(a), 0, sin(a)) * r
		if absf((p - foot).dot(b.x)) < 1.3 and (p - foot).dot(b.z) > 0.0:
			continue
		p.y = ground(p.x, p.z) - 0.03
		heath.append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.35)), p)))
	sow("heather", _cushion(Color("6f8a4c"), Color("b98ac4"), 3), heath, {"to": 150.0, "cell": 70.0, "shadow": false})
	var bloom := PackedFloat32Array()
	for i in 210:                                            # comes up when the stone has woken
		var a := i * 2.39996
		var r := r0 * 0.8 + 14.0 * sqrt((i + 0.5) / 210.0)
		var p := foot + Vector3(cos(a), 0, sin(a)) * (r + rng.randf_range(-0.4, 0.4))
		p.y = ground(p.x, p.z) - 0.02
		bloom.append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 1.4)), p)))
	sow("bloom", _cushion(Color("7fa650"), Color(["ff9ec4", "ffe07a", "fff4ec", "8fb6ff", "ffb27a"][k_]), 5), bloom, {"to": 420.0, "cell": 70.0, "shadow": false})


## A low cushion with small bells or stars on it.
func _cushion(leaf: Color, flower: Color, many: int) -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 21 + k_
	for i in 9:
		var a := i * 2.4
		var d := Vector3(cos(a), 0, sin(a))
		F.petal(k, d * 0.05, d * 0.24 + U_ * float(k.jitter(0.12, 0.24)), 0.13, leaf.lightened(float(k.jitter(0.0, 0.14))), (U_ - d * 0.3).normalized())
	for i in many * 4:
		var a := i * 2.4 + 0.7
		var r := 0.06 + 0.20 * sqrt(float(i) / (many * 4))
		var p := Vector3(cos(a) * r, 0.16 + 0.17 * (1.0 - r / 0.26) + float(k.jitter(0.0, 0.05)), sin(a) * r)
		var d := Vector3(cos(a), 0.9, sin(a)).normalized()
		var x := d.cross(Vector3(0.3, 0.2, 0.9)).normalized()
		var y := d.cross(x)
		for j in 4:
			var e := x * cos(TAU * j / 4.0) + y * sin(TAU * j / 4.0)
			F.petal(k, p, p + e * 0.052 + d * 0.012, 0.050, flower.lightened(float(k.jitter(0.0, 0.18))), d)
	return k.build()


func wake() -> void:
	for h: PackedVector3Array in _boxes:
		var c := ConvexPolygonShape3D.new()
		c.points = h
		solid(c, Transform3D())
	var half := half_
	var hull := PackedVector3Array()
	for i in 26:
		var y := 1.0 - 2.0 * (i + 0.5) / 26.0
		var r := sqrt(1.0 - y * y)
		hull.append(pivot + turn * (Vector3(cos(i * 2.39996) * r, y, sin(i * 2.39996) * r) * half * 1.04 + U_ * half.y))
	var s := ConvexPolygonShape3D.new()
	s.points = hull
	solid(s, Transform3D())
	for end: float in [-1.0, 1.0]:
		hotspot(pivot + turn * Vector3(end * (half.x + 0.35), half.y * 0.6, 0.2), 1.9, "regions.logan.push", _hand.bind(end), func(): return _t < 0.0)
	G.on("spell:cast", _cast)
	guests("songbirds", PackedVector2Array([Vector2(foot.x + 7.0, foot.z - 5.0), Vector2(foot.x - 9.0, foot.z + 4.0)]), 6.0, 18.0)
	guests("eagles", PackedVector2Array([Vector2(foot.x, foot.z)]), 8.0, 17.0)


func sleep() -> void:
	G.off("spell:cast", _cast)
	_t = -1.0


func begin() -> void:
	super()
	_stone_ = root.get_node_or_null("stone")
	_bloom = near_root.get_node_or_null("bloom") if near_root else null
	_t = -1.0
	_lay(0.0, 0.0)
	_flowers()


func _flowers() -> void:
	if near_root == null:
		return
	var woken := bool(state().get("done", false))
	for n in near_root.get_children():
		if str(n.name).begins_with("bloom"):
			n.visible = woken


func _hand(end: float) -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("cast_lob")
	push(end)


func _cast(e) -> void:
	var g: Dictionary = Shore.cast_of(e, "wind")
	if g.is_empty() or _t >= 0.0:
		return
	var from: Vector3 = g.from
	var dir: Vector2 = g.to
	var to := Vector2(pivot.x - from.x, pivot.z - from.z)
	var l := to.length()
	if l > REACH or (l > 2.5 and to.dot(dir) < l * 0.86):
		return
	push(-signf((turn.x).dot(Vector3(dir.x, 0, dir.y))))


## Sets it going: `end` is the one that goes down first.
func push(end := 1.0, alone := false) -> void:
	if _t >= 0.0:
		return
	_t = 0.0
	_hits = 0
	_push = -1.0 if end < 0.0 else 1.0
	_own = alone
	state()["rocked"] = true


## Its lean s seconds after the push: n full swings that touch the bed, then it comes to rest.
static func lean(s: float, n: int) -> float:
	var over := n * SWING
	var wave := sin(TAU * s / SWING)
	if s < over:
		return 0.062 * (1.0 - 0.30 * s / over) * wave * smoothstep(0.0, 0.35, s)
	return 0.040 * exp(-(s - over) * 1.35) * wave


func drift(dt: float) -> void:
	if _t < 0.0:
		_dusk()
		return
	_t += dt
	var n := int(COUNT[k_])
	var at := (_hits + 0.25) * SWING                         # the pushed end touches at the turn of each swing
	if _hits < n and _t >= at:
		_hits += 1
		_knock()
	_lay(lean(_t, n) * _push, exp(-(_t - at + SWING) * 9.0) if _hits > 0 else 0.0)
	if _t > n * SWING + 3.4:
		_t = -1.0
		_lay(0.0, 0.0)
		_rest(n)


func _lay(a: float, shiver: float) -> void:
	if _stone_ == null:
		_stone_ = root.get_node_or_null("stone") if root else null
		if _stone_ == null:
			return
	var half := half_
	# it rolls on its belly: the point it stands on moves towards the end that goes down
	var roll := turn * Basis(Vector3.BACK, -a + 0.0022 * shiver * sin(_t * 95.0))
	_stone_.transform = Transform3D(roll, pivot + turn.x * a * half.x * 0.55)


func _knock() -> void:
	var half := half_
	var p := pivot + turn * Vector3(_push * half.x * 0.62, 0.04, 0)
	sound("logan_knock", p, 0.95, [1.0, 0.94, 1.07, 0.90, 1.03][k_])
	var fx = G.sys("fx")
	if fx:
		fx.burst("dust", p, {"scale": 0.8})
		fx.ring(Vector3(pivot.x, pivot.y - 0.45, pivot.z), {"radius": 5.5 + 1.2 * _hits, "color": 0xf0e2c0, "dur": 0.9, "width": 0.16, "intensity": 0.7})
		if awake and G.sys("player") and (G.sys("player").pos as Vector3).distance_squared_to(pivot) < 144.0:
			fx.shake(0.10, 0.16)


## It lies still again. Its turn has come when as many have woken as it knocks, less one.
func _rest(n: int) -> void:
	if _own:
		return
	if bool(state().get("done", false)):
		say("again", {"n": order(n)})
		return
	if n == kin() + 1:
		say("woke", {"n": order(n)}, 6.0)
		done()
		_flowers()
		var fx = G.sys("fx")
		if fx:
			fx.burst("petals", pivot + U_ * 1.6, {})
			fx.shake(0.16, 0.7)
		if n == COUNT.size():
			say("all", {}, 8.0)
			sound("rumble", foot, 0.5, 0.7, 0.8)
		return
	var told := false
	for i in COUNT.size():
		var o: Dictionary = sys.state("logan_%d" % (i + 1))
		told = told or bool(o.get("told", false))
	say("asleep" if told else "first", {"n": order(n)}, 7.0)
	state()["told"] = true


## At sunset those that have woken count themselves, one after the other.
func _dusk() -> void:
	var sky = G.sys("sky")
	if sky == null or not sky.has_method("hour"):
		return
	var h: float = sky.hour()
	var at := DUSK + 0.12 * (int(COUNT[k_]) - 1)
	if _hour < at and h >= at and h - _hour < 0.5 and bool(state().get("done", false)):
		push(1.0, true)
	_hour = h
