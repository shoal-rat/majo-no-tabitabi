extends RefCounted
## The air that carries her (systems/winds): the numbers of air.gd, the warm spots on the map as it is, circling up a column
## on the broom and on her wings with real keys, what a slope and the cold water at night do, that nothing of it works in a
## race or by a sleeping wind bell, that a straight way takes as long as without it, and the save.

const Air := preload("res://systems/winds/air.gd")

var t
var g
var P
var S
var W
var sv
var I


func run(t_) -> void:
	t = t_
	_numbers()
	_ring()
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	S = g.sys("winds")
	W = g.sys("world")
	sv = g.sys("save")
	I = g.sys("input")
	t.ok(S != null, "winds system registered")
	if S == null:
		return
	await sv.flow.start_journey("new")
	await t.frames(4)
	sv.started = true
	g.mode = "play"
	g.params["god"] = true
	sv.state.abilities["broom"] = true
	sv.state.abilities["wings"] = true
	for f in ["majo_named", "majo_repaired", "majo_finished"]:
		sv.set_flag(f, true)
	_spots()
	await _day()
	await _circle_broom()
	_told()
	await _fades()
	await _circle_wings()
	await _isle()
	await _slope()
	await _breaths()
	await _cold_water()
	_save()


func _numbers() -> void:
	t.ok(Air.warmth(6.0, 0.2, 0.0) == 0.0 and Air.warmth(23.0, 0.2, 0.0) == 0.0, "no warm ground at night or at dawn")
	t.ok(Air.warmth(13.0, 0.2, 0.0) > 0.99, "all of it at one o'clock under a clear sky")
	t.ok(Air.warmth(13.0, 0.9, 0.0) < 0.15 and Air.warmth(13.0, 0.3, 0.6) == 0.0, "little under a closed sky, none in the rain")
	t.ok(Air.warmth(2.0, 0.2, 0.0, true) > 0.7 and Air.warmth(2.0, 0.9, 1.0, true) > 0.25, "a kiln gives at night and in the rain too")
	t.ok(Air.ridge(Vector2(4, 0), Vector2(1, 0), 5.0) > 4.0, "a breeze against a steep slope goes up")
	t.ok(Air.ridge(Vector2(4, 0), Vector2(-1, 0), 5.0) == Air.LEE, "behind the crest it comes down, gently")
	t.eq(Air.ridge(Vector2(4, 0), Vector2(0.1, 0), 5.0), 0.0, "a meadow turns no wind up")
	t.eq(Air.ridge(Vector2(4, 0), Vector2(1, 0), 60.0), 0.0, "nor does a slope 60 m below her")
	t.ok(Air.sink(1.0, 5.0) == Air.COLD and Air.sink(0.0, 5.0) == 0.0 and Air.sink(1.0, 60.0) == 0.0, "cold water: at night, low")
	t.ok(Air.valley(Vector2(1, 0), 0.0, 0.0).x < 0.0 and Air.valley(Vector2(1, 0), 0.0, 1.0).x > 0.0, "up the valley by day, down by night")
	for c: float in [0.0, 0.7, 2.1, -1.9]:
		var w := Air.aside(Vector2(3, -2), c)
		t.ok(absf(w.dot(Vector2(sin(c), cos(c)))) < 1e-5, "the wind pushes a broom aside, never along (%.1f)" % c)
	t.ok(Air.broom(20.0, 13.0, 50.0, false) == Air.BROOM_UP and Air.broom(-9.0, 13.0, 50.0, false) == Air.BROOM_DOWN, "the broom takes no more than its share")
	t.ok(Air.broom(8.0, 13.0, 0.5, false) == 0.0 and Air.broom(8.0, 13.0, 50.0, true) < 1.5, "a landing stays a landing")
	t.ok(Air.broom(8.0, 0.0, 50.0, false) == 4.0 and Air.broom(-1.0, 0.0, 50.0, false) == -1.0, "a broom that stands in the air takes half of what lifts")


## A flight at cruise that comes in from any side and leans either way finds its circle and stays in the column.
func _ring() -> void:
	for r: float in [11.0, 22.0, 28.0, 34.0]:
		var worst := 0.0
		var late := 0.0
		var back := 0
		for side: float in [1.0, -1.0]:
			for k in 16:
				for in_: float in [-0.7, 0.0, 0.7]:
					var a := TAU * k / 16.0
					var p := Vector2(sin(a), cos(a)) * r * 0.8        # she leans as she comes over the rim, past the middle or straight at it
					var c := a + PI + in_
					var v := 15.0
					var w := 0.0
					for i in 60 * 14:
						var turn := Air.round_turn(-p, c, v, r, side)
						if turn <= 0.0:
							back += 1
						w = lerpf(w, turn, 1.0 - exp(-5.0 / 60.0))        # the bank takes its time
						v = lerpf(v, Air.round_speed(r), 1.0 - exp(-1.7 / 60.0))
						c -= side * w / 60.0
						p += Vector2(sin(c), cos(c)) * v / 60.0
						worst = maxf(worst, p.length() / r)
						if i > 60 * 6:
							late = maxf(late, p.length() / r)
		t.eq(back, 0, "r %.0f: never turned against her lean" % r)
		t.ok(worst < 1.35, "r %.0f: the way to the circle does not lose the column (%.2f r)" % [r, worst])
		t.ok(late < 0.72, "r %.0f: after six seconds she goes round in its best half (%.2f r)" % [r, late])


func _spots() -> void:
	var ids := {}
	for s in S.spots:
		t.ok(not ids.has(s.id), "spot %s once" % s.id)
		ids[s.id] = true
		t.ok(s.at.y > 0.5, "%s: its foot is on land (%.1f)" % [s.id, s.at.y])
		t.ok(g.has_text("winds.top." + s.id), "%s has its line for the top" % s.id)
		for o in S.spots:
			if o != s and s.mark == "":
				t.ok(Vector2(o.at.x - s.at.x, o.at.z - s.at.z).length() > s.r + o.r + 60.0, "%s and %s are two columns" % [s.id, o.id])
	t.eq(S.spots.size(), 29, "twenty-nine warm spots")


func spot(id: String):
	for s in S.spots:
		if s.id == id:
			return s
	return null


func fair(hour: float) -> void:
	g.sys("sky").set_hour(hour)
	g.sys("weather").force({"cover": 0.2, "rain": 0.0, "wind": 1.0})


func ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func put(p: Vector3, yaw: float) -> void:
	P.teleport(p)
	P.body.global_position = p
	P.yaw = yaw
	P.vel = Vector3.ZERO
	g.sys("camera").yaw = yaw + PI
	g.sys("camera").pitch = -0.2


func _day() -> void:
	fair(13.0)
	var s = spot("home")
	put(s.at + Vector3(200, 30, 0), 0.0)
	await ticks(40)
	t.ok(not S.calm, "nothing speaks against it")
	t.ok(s.power > 0.95, "one o'clock: the field by home gives all it has (%.2f)" % s.power)
	t.ok(s in S.close, "its birds are out from 200 m")
	t.ok(s.field == null, "but it is not among the elements' winds yet")
	fair(23.5)
	await ticks(40)
	t.ok(s.power == 0.0 and not (s in S.close), "none of it before midnight")
	var c = spot("charcoal")
	put(c.at + Vector3(150, 30, 0), 0.0)
	await ticks(40)
	t.ok(c.power > 0.6, "the charcoal kiln goes on at night (%.2f)" % c.power)


## The side from which the land leaves the way in free: the lowest of eight.
func _open_side(s) -> float:
	var best := 0.0
	var low := INF
	for k in 8:
		var yaw := TAU * k / 8.0
		var top := -INF
		for d in range(10, 100, 10):
			top = maxf(top, W.height_at(s.at.x - sin(yaw) * d, s.at.z - cos(yaw) * d))
		if top < low - 0.5:
			low = top
			best = yaw
	return best


## On the broom, at cruise from outside: over the rim she leans to one side and holds it.
func _circle_broom() -> void:
	fair(13.0)
	S.sky.stop()
	S.sky._wait = 1e9                  # nobody crosses her way meanwhile: a storm brings its own weather and takes the pinned one away
	for row: Array in [["home", 1.0], ["home", -1.0], ["bath", 1.0]]:        # the widest sort and the narrowest
		var s = spot(row[0])
		var side: float = row[1]
		var yaw := _open_side(s)
		var way_in := Vector3(sin(yaw), 0, cos(yaw))
		if P.on_broom:
			P.broom.dismount("dive")
		put(s.at - way_in * 70.0 + Vector3(0, 34, 0), yaw)
		await W.settle(s.at)
		put(s.at - way_in * 70.0 + Vector3(0, 34, 0), yaw)
		P.vel = way_in * 15.0
		P.set_state("air")
		P.mount_broom()
		P.broom.speed = 15.0
		P.mana = 20.0
		I.sim_move(0, 1)
		var way := 0
		while way < 600:
			await t.physics_frame
			way += 1
			if (P.pos - s.at).dot(way_in) > -s.r * 0.6:
				break
		I.sim_move(side, 1)
		var y0: float = P.pos.y
		var low := INF
		var out := 0.0
		var turned := 0.0
		var last: float = P.yaw
		for i in 60 * 14:
			await t.physics_frame
			out = maxf(out, Vector2(P.pos.x - s.at.x, P.pos.z - s.at.z).length())
			low = minf(low, P.broom._above)
			turned += angle_difference(last, P.yaw) * -side
			last = P.yaw
		I.sim_move(0, 0)
		print("SAY broom column ", s.id, ", side ", side, ": up ", snappedf(P.pos.y - y0, 0.1), " m in 14 s, out ", snappedf(out, 0.1), " of ", s.r, ", turns ", snappedf(turned / TAU, 0.01), ", at ", snappedf(P.speed, 0.1), " m/s, mana ", snappedf(P.mana, 0.1), "; in after ", snappedf(way / 60.0, 0.1), " s, ", snappedf(y0 - s.at.y, 0.1), " m over its foot of ", s.h, ", never lower over the ground than ", snappedf(low, 0.1), ", power ", snappedf(s.power, 0.01), ", rain ", snappedf(S.weather("rain"), 0.01))
		t.ok(way < 60 * 5, "nothing stands in the way in (%.1f s)" % (way / 60.0))
		t.ok(P.state == "broom", "she is still on it (%s)" % P.state)
		t.ok(P.pos.y - y0 > 60.0, "fourteen seconds of circling without the climb key: 60 m and more (%.1f)" % (P.pos.y - y0))
		t.ok(out < s.r * 0.85, "the circle stays well inside the column (%.1f of %.0f)" % [out, s.r])
		t.ok(turned > TAU * 1.5, "she goes round, the way she leans (%.2f turns)" % (turned / TAU))
		t.ok(P.mana > 55.0, "and her mana comes back (%.0f)" % P.mana)
		var C = g.sys("combat")
		var was: bool = C.in_combat
		t.ok(S.round_turn(P.pos, P.broom.course, 12.0, side) > 0.0, "a lean is a circle")
		C.in_combat = true
		t.eq(S.round_turn(P.pos, P.broom.course, 12.0, side), 0.0, "but in a fight a step aside stays one")
		C.in_combat = was
	t.ok(int(S.met_n("air")) >= 1, "the journal knows")
	t.eq(S.met_n("round"), 1, "and so does she, now that she has been carried round")


## She is told how to stay in, and told again while she only flies through; not at every one, and not for ever.
func _told() -> void:
	var was: Dictionary = S.wstate().met
	S.wstate().met = {}
	var s = spot("home")
	for i in 5:
		S._tip_t = 0.0
		S._enter(s)
		S._enter(s)
	t.eq(S.met_n("told"), S.TIPS, "three times and no more")
	S.wstate().met = {"round": 1}
	S._tip_t = 0.0
	S._enter(s)
	t.eq(S.met_n("told"), 0, "whoever has been carried round needs no word")
	S.wstate().met = was


## What one sees of a column comes and goes; it never stands there from one picture to the next.
func _fades() -> void:
	fair(13.0)
	var s = spot("home")
	put(s.at + Vector3(150, 60, 0), 0.0)
	var most := 0.0
	var shown := 0.0
	for leg in 2:
		if leg == 1:                             # over the land to where two others are the nearest
			put(spot("heart").at + Vector3(0, 60, 40), 0.0)
		var i: int = S.signs._slots.find(s)
		var last: float = S.signs._show[i] if i >= 0 else 0.0
		for n in 150:
			await t.process_frame
			var j: int = S.signs._slots.find(s)
			var now: float = S.signs._show[j] if j >= 0 else 0.0
			if leg == 0:
				most = maxf(most, now - last)
				shown = maxf(shown, now)
			last = now
	t.ok(shown > 0.8, "its birds are there (%.2f)" % shown)
	t.ok(most < 0.12, "and they came by and by (%.3f a frame at most)" % most)
	t.eq(S.signs._slots.find(s), -1, "far away it is none of those in sight")
	t.ok(S.signs._slots.any(func(x): return x != null), "others are")


func _circle_wings() -> void:
	fair(13.0)
	var s = spot("home")
	if P.on_broom:
		P.broom.dismount("dive")
	put(s.at + Vector3(0, 30, -s.r * 0.5), PI * 0.5)
	P.set_state("air")
	P.stam.value = P.stam.max
	I.sim_move(1, 1)
	await ticks(20)
	I.sim_down("jump")
	await ticks(24)
	t.ok(P.state == "glide", "her wings are open (%s)" % P.state)
	var y0: float = P.pos.y
	P.stam.value = 60.0
	for i in 60 * 8:
		await t.physics_frame
		if P.state != "glide":
			break
	print("SAY wings column: up ", snappedf(P.pos.y - y0, 0.1), " m, state ", P.state)
	t.ok(P.pos.y - y0 > 15.0, "eight seconds of circling on her wings: she is higher (%.1f)" % (P.pos.y - y0))
	t.ok(P.stam.value > 75.0, "and less tired than before: the air carries them (%.0f of 60)" % P.stam.value)
	I.sim_up("jump")
	I.sim_move(0, 0)
	await ticks(4)


## What she says at the top of the bay's column is true: the floating isle lies within one breath of her wings.
func _isle() -> void:
	fair(13.0)
	var s = spot("bay")
	var isle := Vector3(1108, 178, -924)
	var yaw := atan2(isle.x - s.at.x, isle.z - s.at.z)
	var from: Vector3 = s.at + Vector3(sin(yaw), 0, cos(yaw)) * s.r
	from.y = s.at.y + s.h * Air.TOP
	if P.on_broom:
		P.broom.dismount("dive")
	put(isle + Vector3(0, 6, 0), yaw)
	await W.settle(isle)
	put(from, yaw)
	P.set_state("air")
	P.stam.value = P.stam.max
	I.sim_move(0, 1)
	await ticks(20)
	I.sim_down("jump")
	var n := 0
	while P.state != "ground" and P.pos.y > isle.y - 15.0 and n < 60 * 30:
		var to: Vector3 = isle - P.pos
		if Vector2(to.x, to.z).length() < 9.0:          # over the meadow she folds them
			I.sim_up("jump")
			I.sim_move(0, 0)
		else:
			g.sys("camera").yaw = atan2(to.x, to.z) + PI
		await t.physics_frame
		n += 1
	I.sim_up("jump")
	I.sim_move(0, 0)
	print("SAY isle: ", snappedf(n / 60.0, 0.1), " s of gliding, ", P.state, " at ", P.pos.snapped(Vector3.ONE * 0.1), ", breath left ", roundi(P.stam.value))
	t.ok(P.state == "ground" and absf(P.pos.y - isle.y) < 9.0, "from the top of the bay's column she lands on the floating isle (%s, %s)" % [P.state, P.pos.snapped(Vector3.ONE)])


## The breeze against the wall of the Long Edge holds her wings up.
func _slope() -> void:
	S.start()
	var E = g.sys("elements")
	var at := Vector3(612, 0, -440)
	var b: Vector3 = E.breeze()
	at.y = W.height_at(at.x, at.z) + 6.0
	var slope := Vector2(W.height_at(at.x + 24, at.z) - W.height_at(at.x - 24, at.z), W.height_at(at.x, at.z + 24) - W.height_at(at.x, at.z - 24)) / 48.0
	t.ok(slope.length() > 0.4, "the edge is steep there (%.2f)" % slope.length())
	var f: Vector3 = S._feel(at)
	var push: float = Vector2(b.x, b.z).dot(slope)
	t.ok(signf(f.y) == signf(push), "with the wind from %s the air goes %s (%.2f)" % [b.snapped(Vector3.ONE * 0.1), "up" if push > 0 else "down", f.y])


## What one sees of it goes over the ground and never through it, on a slope and in a valley.
func _breaths() -> void:
	var low := INF
	for m: Array in [[612, -440], [1060, 400], [-780, -820], [2200, 60], [120, 525]]:
		put(Vector3(m[0], maxf(W.height_at(m[0], m[1]), 0.0) + 24.0, m[1]), 0.6)
		await ticks(2)
		S.flow = Vector2(-1.2, 0.9)
		for i in 12:
			S.signs._blow(i % 2 == 0)
		for i in S.signs.BREATHS:
			for p: Vector4 in [S.signs._from[i], S.signs._over[i], S.signs._into[i]]:
				low = minf(low, p.y - W.height_at(p.x, p.z))
	t.ok(low > 1.4, "a breath of wind keeps over the ground (%.1f)" % low)
	S.flow = Vector2.ZERO


func _cold_water() -> void:
	fair(1.0)
	await t.frames(3)
	var at := Vector3(160, 0, 440)
	at.y = P.water_surface_at(at.x, at.z) + 6.0
	t.ok(P.world_is_water(at.x, at.z), "the mirror lake")
	t.ok(S._feel(at).y < -1.2, "at one in the night its air lies down (%.2f)" % S._feel(at).y)
	fair(13.0)
	await t.frames(3)
	t.ok(absf(S._feel(at).y) < 0.05, "by day it does not")


func _save() -> void:
	sv.state.erase("winds")
	var w: Dictionary = S.wstate()
	t.ok(w.has("tops") and w.has("met"), "an old save gets its rows")
	S.met("geese")
	S.met("geese")
	t.eq(S.met_n("geese"), 2, "met twice")
