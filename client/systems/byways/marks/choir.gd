extends "res://systems/byways/marks/piece.gd"
## choir — seals on their stones, and somebody across the water who listens: {seats: [place, …] (the last is the one far out),
## near: place (where the last one sits when it has come in), comes?: condition (then it swims over), ledge: place (a bare stone beside the
## far one), drill?: {when: condition, every} (the five sing, and out there it can be heard how long that takes), stand, eye, look, bank: place,
## tune?: {variant: [[beat, voice | [voices], pitch], …]}, hour?: [from, to] (sung every day between these), beat = 0.62,
## dust?}. sing(voice, pitch, k) lets one be heard, or several. With a tune of its own there is a concert each evening, again and
## again; whoever stays to the end once a day hears the clapping.

const Cond := preload("res://systems/byways/cond.gd")
const Beasts := preload("res://systems/byways/props_beasts.gd")
const Lens := preload("res://systems/byways/lens.gd")
const REST := 9.0              # s between two rounds of the tune
const STONE := [1.0, 0.9, 1.05, 0.95, 1.1, 1.15, 0.95, 1.0]
const SOUND := 343.0           # m/s

var _n: Array = []             # the seals
var _v := PackedFloat32Array() # how loud each one is just now
var _t := 0.0
var _song := -3.0
var _i := 0
var _look_t := 0.0
var _swim := -1.0              # 0…1: the far one is on its way in
var _in := false
var _hears := false            # she has sat down to listen
var _tune: Array = []
var _drills := false
var _drill := 0.0
var _late := 0.0               # s until what the five sang gets to the far stone


func build() -> void:
	_in = str(rec.get("v", "")) == "near" or d.has("comes") and Cond.test(d.comes)
	var seats: Array = d.seats + [d.near, d.ledge]
	for i in seats.size():
		var p := Places.at(seats[i])
		var k: float = STONE[i % STONE.size()]
		add(Props.make("tide_rock"), p, i * 1.9, k)
		Props.WP.collider(root, p, 1.25 * k, p.y - 2.5, p.y + 0.555 * k, "%s_%d" % [id, i])
	for i in 6:
		var s: Node3D = Props.make("seal", i)
		_n.append(add(s, _seat(i), 0.0, [1.0, 0.86, 1.08, 0.92, 1.14, 0.80][i]))
		_v.append(0.0)
		_face(i, 1.0)
	if d.has("tune"):
		_tune = d.tune.get(str(rec.get("v", "")), d.tune.values()[0])
		hot(Places.at(d.stand) + Vector3(0, 0.9, 0), "concert", _listen, {"radius": 3.0, "enabled": func(): return B.can_talk() and not _hears and _evening() and not _heard()})


func _seat(i: int) -> Vector3:
	var n := 6 if i == 5 and _in else i
	return Places.at(d.near if n == 6 else d.seats[i]) + Vector3(0, 0.555 * STONE[n], 0)


func _face(i: int, k: float) -> void:
	var to := Places.at(d.stand) - (_n[i] as Node3D).global_position
	_n[i].rotation.y = lerp_angle(_n[i].rotation.y, atan2(to.x, to.z) + 0.35 * sin(i * 2.3), k)


func sing(who, pitch: float, k := 1.0) -> void:
	var all: Array = who if who is Array else [who]
	for w in all:
		var i := int(w)
		_v[i] = maxf(_v[i], 0.35 + 0.65 * k)
		var p: Vector3 = _n[i].global_position
		B.sfx("howl", {"pos": p, "vol": 0.20 * k / sqrt(all.size()), "pitch": pitch * [1.5, 1.6, 1.42, 1.55, 1.35, 1.7][i]})
		B.sfx("koto", {"pos": p, "vol": 0.75 * k / sqrt(all.size()), "pitch": pitch})


func _evening() -> bool:
	return d.has("hour") and Cond.test({"hour": d.hour})


func _heard() -> bool:
	return int(B.bstate().seen.get("choir_" + id, -1)) == floori(B.clock() / B.DAY)


func _listen() -> void:
	if Lens.on(Places.at(d.eye), Places.at(d.look), Places.at(d.stand), 1.6):
		_hears = true
		_song = -1.6
		_i = 0


func _sing_on(dt: float) -> void:
	var beat := float(d.get("beat", 0.62))
	_song += dt
	while _i < _tune.size() and _song > float(_tune[_i][0]) * beat:
		sing(_tune[_i][1], float(_tune[_i][2]), 0.9 if _hears else 0.6)
		_i += 1
	var end := float(_tune[-1][0]) * beat
	if _hears and _song > end + 2.2:
		_hears = false
		Lens.off()
		_clap()
		B.bstate().seen["choir_" + id] = floori(B.clock() / B.DAY)
		G.sys("wilds").grant({"dust": int(d.get("dust", 8))}, G.sys("player").pos)
		B.save_quiet()
	if _song > end + REST:
		_song = -0.5
		_i = 0


func _clap() -> void:
	var p := Places.at(d.bank)
	for i in 6:
		B.get_tree().create_timer(0.35 + 0.42 * i, false).timeout.connect(func(): B.sfx("hit_wood", {"pos": p, "vol": 0.55, "pitch": 1.5}))


func tick(dt: float) -> void:
	_t += dt
	if not _tune.is_empty() and (_hears or _evening()):
		if _hears and (not Lens.open() or Lens.asked(dt, false)):
			_hears = false
			Lens.off()
		_sing_on(dt)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 1.0
		_drills = d.has("drill") and Cond.test(d.drill.when)
		if _swim < 0.0 and not _in and d.has("comes") and Cond.test(d.comes):
			_swim = 0.0
			B.sfx("splash", {"pos": _n[5].global_position, "vol": 0.7})
	if _swim >= 0.0:
		_swim_in(dt)
	if _drills:
		_drill_on(dt)
	for i in 6:
		_v[i] = move_toward(_v[i], 0.0, dt * 0.9)
		var rest := 0.05 + 0.05 * sin(_t * 0.9 + i * 1.7)
		if _swim < 0.0 or i < 5:
			Beasts.set_seal(_n[i], maxf(rest, smoothstep(0.0, 0.5, _v[i])))
			_n[i].scale.y = _n[i].scale.x * (1.0 + 0.012 * sin(_t * 1.6 + i))


## The five begin over there; what they sang is heard by her when it gets to her, and by the sixth when it gets to it: it answers at once.
func _drill_on(dt: float) -> void:
	var P = G.sys("player")
	_drill += dt
	if _drill >= float(d.drill.every):
		_drill = 0.0
		for i in 5:
			_v[i] = 1.0
		_late = Places.flat(_n[5].global_position, _n[0].global_position) / SOUND
		var from: Vector3 = P.pos + (_n[0].global_position - P.pos).limit_length(22.0)
		B.get_tree().create_timer(Places.flat(P.pos, _n[0].global_position) / SOUND, false).timeout.connect(func():
			for q in [1.0, 1.25, 1.5]:
				B.sfx("koto", {"pos": from, "vol": 0.42, "pitch": q}))
	elif _late > 0.0:
		_late -= dt
		if _late <= 0.0:
			sing(5, 1.0, 1.0)


## Off its stone, under water with only the head to be seen, up on the other one.
func _swim_in(dt: float) -> void:
	var a := Places.at(d.seats[5]) + Vector3(0, 0.555 * STONE[5], 0)
	var b := Places.at(d.near) + Vector3(0, 0.555 * STONE[6], 0)
	_swim = minf(1.0, _swim + dt * 5.5 / Places.flat(a, b))
	var p := a.lerp(b, smoothstep(0.08, 0.92, _swim))
	p.y = lerpf(a.y, b.y, _swim) - 1.02 * smoothstep(0.02, 0.06, _swim) * smoothstep(1.0, 0.95, _swim) + 0.04 * sin(_t * 3.0)
	var s: Node3D = _n[5]
	s.global_position = p
	s.rotation.y = lerp_angle(s.rotation.y, atan2(b.x - a.x, b.z - a.z), 1.0 - exp(-dt * 3.0))
	if _swim >= 1.0:
		_swim = -1.0
		_in = true
		_face(5, 1.0)
		B.sfx("splash", {"pos": b, "vol": 0.5, "pitch": 1.2})


func free_all() -> void:
	if _hears:
		Lens.off()
	super()
