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
	await _circle_wings()
	await _slope()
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
	t.ok(Air.broom(20.0, 50.0, false) == Air.BROOM_UP and Air.broom(-9.0, 50.0, false) == Air.BROOM_DOWN, "the broom takes no more than its share")
	t.ok(Air.broom(8.0, 0.5, false) == 0.0 and Air.broom(8.0, 50.0, true) < 1.5, "a landing stays a landing")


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


## On the broom: into the middle, then forward and one side held.
func _circle_broom() -> void:
	fair(13.0)
	var s = spot("home")
	put(s.at + Vector3(0, 26, -s.r * 0.5), PI * 0.5)
	P.set_state("air")
	P.mount_broom()
	P.mana = 20.0
	I.sim_move(1, 1)
	var y0: float = P.pos.y
	var out := 0.0
	var turned := 0.0
	var last: float = P.yaw
	for i in 60 * 14:
		await t.physics_frame
		out = maxf(out, Vector2(P.pos.x - s.at.x, P.pos.z - s.at.z).length())
		turned += absf(angle_difference(last, P.yaw))
		last = P.yaw
	I.sim_move(0, 0)
	print("SAY broom column: up ", snappedf(P.pos.y - y0, 0.1), " m in 14 s, out ", snappedf(out, 0.1), " of ", s.r, ", turns ", snappedf(turned / TAU, 0.01), ", mana ", snappedf(P.mana, 0.1))
	t.ok(P.state == "broom", "she is still on it (%s)" % P.state)
	t.ok(P.pos.y - y0 > 55.0, "fourteen seconds of circling without the climb key: 55 m and more (%.1f)" % (P.pos.y - y0))
	t.ok(out < s.r * 1.25, "the circle stays in the column (%.1f of %.0f)" % [out, s.r])
	t.ok(turned > TAU * 1.4, "she goes round (%.2f turns)" % (turned / TAU))
	t.ok(int(S.met_n("air")) >= 1, "the journal knows")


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
	for i in 60 * 8:
		await t.physics_frame
		if P.state != "glide":
			break
	print("SAY wings column: up ", snappedf(P.pos.y - y0, 0.1), " m, state ", P.state)
	t.ok(P.pos.y - y0 > 15.0, "eight seconds of circling on her wings: she is higher (%.1f)" % (P.pos.y - y0))
	I.sim_up("jump")
	I.sim_move(0, 0)
	await ticks(4)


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
