extends RefCounted
## sparks — on a clear night something comes in high over the skyline, slowly, with a long tail, and breaks. Its five pieces
## hang up there for a moment and come down one after the other, slowly enough to be met on the way. Each rings a tone higher
## when she flies through it.

const N := 5
const CROSS := 3.4             # s the great one takes across the sky
const HIGH := 0.19             # rad over the skyline where it breaks: the lens sees twice as far up when she cruises
const OUT := 240.0             # m from her
const EVERY := 3.5             # s from one piece to the next
const FALL := 5.6              # m/s
const AHEAD := 5.2             # s until it crosses her height
const NEAR := 6.0              # m that count as met
const DUST := 3
const TONES := [1.0, 1.125, 1.26, 1.5, 1.68]
const COLS := ["ffe2a6", "ffd0b0", "cfe2ff", "ffe9c4", "d9ccff"]


class Spark:
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var t := -1.0              # s on its way down; below 0: still up there
	var wait := 0.0
	var from := Vector3.ZERO   # where it hung
	var way := Vector3.ZERO    # and the line it comes down on
	var low := 0.0             # here it goes out
	var col := Color.WHITE
	var trail = null
	var light = null


var D                          # sky.gd
var got := 0
var _live: Array[Spark] = []
var _t := 0.0
var _broken := false
var _a := Vector3.ZERO         # the great one comes from here
var _b := Vector3.ZERO         # and breaks there
var _tail = null
var _glow = null
var _crackle := 0.0


func begin(p: Vector3, v: Vector3) -> bool:
	if D.night() < 0.8 or D.sky("cover") > 0.42 or D.sky("rain") > 0.02:
		return false
	var yaw: float = D.course(v)
	var s := 1.0 if D.rng.randf() < 0.5 else -1.0
	var f := Vector3(sin(yaw), 0, cos(yaw))
	_b = p + v * CROSS + (f * cos(HIGH) + Vector3(0, sin(HIGH), 0)) * OUT + Vector3(f.z, 0, -f.x) * (s * -14.0)
	_a = _b + Vector3(f.z, 0, -f.x) * (s * 215.0) + Vector3(0, 34.0, 0) + f * 40.0
	var fx = G.sys("fx")
	if fx:
		_tail = fx.trail({"style": "comet", "color": Color("fff2d2"), "color2": Color("ff9a5c"), "width": 5.0, "life": 1.7, "intensity": 3.2})
		_glow = fx.light(_a, Color("ffd9a0"), 2.4, 230.0, 0.0)
	D.sfx("wind_chime", {"vol": 0.35, "pitch": 1.8})
	D.sfx("meteor", {"pos": p + (_b - p) * 0.2, "vol": 0.5, "pitch": 0.7})
	return true


func tick(dt: float, p: Vector3) -> bool:
	_t += dt
	if not _broken:
		_cross(dt, p)
		return false
	for i in range(_live.size() - 1, -1, -1):
		var s := _live[i]
		_move(s, dt, p)
		if s.trail:
			if s.t >= 0.0:           # a thread beside her, and still a tail one sees from far
				s.trail.width = 0.06 + 0.4 * smoothstep(10.0, 75.0, s.p.distance_to(p))
			s.trail.push(s.p)
		if s.light:
			s.light.pos = s.p
		if s.t >= 0.0 and s.p.distance_to(p) < NEAR:
			_met(s)
			_live.remove_at(i)
		elif s.t >= 0.0 and s.p.y < s.low:
			_drop_lines(s)
			_live.remove_at(i)
	return _live.is_empty()


## The great one: slow, for something so high; it sheds a few sparks and breaks.
func _cross(dt: float, p: Vector3) -> void:
	var fx = G.sys("fx")
	var k := minf(_t / CROSS, 1.0)
	var q := _a.lerp(_b, k)
	if _tail:
		_tail.push(q)
	if _glow:
		_glow.pos = q
	_crackle -= dt
	if _crackle <= 0.0 and fx:
		_crackle = 0.12
		fx.burst("sparkle_hang", q, {"color": Color("ffcf90"), "scale": 3.0})
	if k < 1.0:
		return
	_broken = true
	_t = 0.0
	if _tail:
		_tail.stop()
	if _glow:
		_glow.remove()
	if fx:
		fx.burst("sparkle_hang", _b, {"color": Color("fff0c8"), "scale": 9.0})
		fx.burst("pickup", _b, {"color": Color("ffd9a0"), "scale": 11.0})
		fx.flash(_b, Color("ffe6b8"), 7.0, 0.6, 260.0)
		fx.sky_flash(Color("ffe2b0"), 0.05)
	D.sfx("firework", {"pos": p + (_b - p) * 0.25, "vol": 0.6, "pitch": 0.62})
	D.sfx("crystal_chime", {"vol": 0.4, "pitch": 0.8, "delay": 0.25})
	for i in N:
		var s := Spark.new()
		var a := TAU * i / N + 0.4
		s.p = _b
		s.from = _b + (Vector3(cos(a), 0.55 * sin(a), 0.4 * sin(a * 2.0)) * D.rng.randf_range(18.0, 27.0))
		s.wait = 1.2 + EVERY * i
		s.col = Color(COLS[i % COLS.size()])
		if fx:
			s.trail = fx.trail({"style": "comet", "color": s.col, "color2": Color("8fb4ff"), "width": 1.5, "life": 1.3, "intensity": 2.8})
		_live.append(s)


func _move(s: Spark, dt: float, p: Vector3) -> void:
	if s.t < 0.0:
		# out of the burst, then it hangs there, sinking a little
		s.p = s.p.lerp(s.from, 1.0 - exp(-2.6 * dt))
		s.from.y -= 1.2 * dt
		s.wait -= dt
		if s.wait <= 0.0:
			_aim(s, p)
		return
	s.t += dt
	s.way += s.v * dt
	s.p = s.from.lerp(s.way, smoothstep(0.0, 2.2, s.t))


## Down to where she will be in a few seconds, give or take a turn.
func _aim(s: Spark, p: Vector3) -> void:
	var P = G.sys("player")
	var fx = G.sys("fx")
	var hers := Vector2(P.vel.x, P.vel.z).length()
	var yaw: float = D.course(P.vel) + D.rng.randf_range(-0.5, 0.5)
	var far := clampf(hers * AHEAD, 38.0, 105.0)
	var m := p + Vector3(sin(yaw), 0, cos(yaw)) * far
	m.y = maxf(p.y + D.rng.randf_range(-5.0, 7.0), D.floor_at(m.x, m.z) + 9.0)
	s.t = 0.0
	s.from = s.p
	s.v = Vector3(cos(yaw), 0, -sin(yaw)) * D.rng.randf_range(-2.8, 2.8) + Vector3(0, -FALL, 0)
	s.way = m - s.v * AHEAD
	s.low = maxf(m.y - 24.0, D.floor_at(m.x, m.z) + 2.0)
	if fx:
		if s.trail:
			s.trail.stop()
		s.trail = fx.trail({"style": "comet", "color": s.col, "color2": Color("8fb4ff"), "width": 0.46, "life": 1.4, "intensity": 3.0})
		s.light = fx.light(s.p, s.col, 2.2, 16.0, 0.0)
	D.sfx("sparkle", {"pos": p + (s.p - p) * 0.3, "vol": 0.8, "pitch": 0.8 + 0.05 * (N - _live.size())})


func _met(s: Spark) -> void:
	var fx = G.sys("fx")
	if fx:
		fx.burst("pickup", s.p, {"color": s.col, "scale": 1.8})
		fx.burst("sparkle_hang", s.p, {"color": s.col, "scale": 1.5})
		fx.flash(s.p, s.col, 3.0, 0.35, 18.0)
	D.sfx("bell_small", {"vol": 0.75, "pitch": TONES[mini(got, TONES.size() - 1)] * 1.2})
	_drop_lines(s)
	got += 1
	D.pay(DUST, s.p)
	if got == 1:
		D.S.met("sparks")
	if got == N:
		D.say("winds.sparks.all", {}, "stardust")


func _drop_lines(s: Spark) -> void:
	if s.trail:
		s.trail.stop()
	if s.light:
		s.light.remove()


## They go out where they are.
func part() -> void:
	leave()
	_broken = true


func leave() -> void:
	if _tail:
		_tail.stop()
	if _glow:
		_glow.remove()
	for s in _live:
		_drop_lines(s)
	_live.clear()
