extends RefCounted
## Her own wings (the glide in systems/player/player.gd, systems/player/light_wings.gd), flown on the test ground: they
## open when jump is held on the way down, carry her at 9.5 m/s with 2.3 m/s of sink, fold when she lets go, are out of
## breath when she is, rise in a lift, answer a gust from behind and a wind from ahead, set her down softly, make too
## little noise for a beast to turn round, and stay shut over a pass whose bell is still asleep.

var t
var g
var I
var P
var C
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	I = g.sys("input")
	P = g.sys("player")
	C = g.sys("combat")
	var sv = g.sys("save")
	var had = sv.state.abilities.get("wings")
	g.mode = "play"
	g.params.erase("god")
	P.stam.god = false
	var from: Vector3 = P.pos
	base = P.use_arena() + Vector3(62, 0, -80)       # the open side of it, 190 m of grass ahead
	base.y = P.height_at(base.x, base.z)
	await _ticks(10)
	sv.state.abilities.erase("wings")
	await _without()
	sv.state.abilities["wings"] = true
	await _numbers()
	await _fold()
	await _breath()
	await _lift()
	await _tail_wind()
	await _down_softly()
	await _broom()
	await _quiet()
	_one_mesh()
	P.use_world()
	await _sleeping_bell()
	I.sim_release_all()
	P.teleport(from)
	await _ticks(5)
	if had == null:
		sv.state.abilities.erase("wings")
	else:
		sv.state.abilities["wings"] = had
	P.stam.fill()


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## In the air h metres over the test ground, facing `yaw`, falling, the second jump spent.
func _drop(h: float, yaw := 0.0) -> void:
	I.sim_release_all()
	await _ticks(2)
	P.teleport(base + Vector3(0, h, 0), false)
	P.vel = Vector3.ZERO
	P.yaw = yaw
	g.sys("camera").yaw = yaw + PI
	P.stam.fill()
	P.set("air_jumps", 0)
	await _ticks(2)
	P.air_jumps = 0


func _level() -> float:
	return Vector2(P.vel.x, P.vel.z).length()


## What v m/s on the wings are worth over the ground today: a quarter of the breeze comes on top.
func _with_breeze(v: float) -> float:
	var b: Vector3 = g.sys("elements").breeze()
	return Vector2(sin(P.yaw) * v + b.x * 0.25, cos(P.yaw) * v + b.z * 0.25).length()


func _without() -> void:
	await _drop(20.0)
	I.sim_down("jump")
	await _ticks(50)
	t.ok(not P.gliding and P.state == "air", "without the art she only falls")
	t.ok(not P._wings.visible, "and nothing opens on her back")
	I.sim_up("jump")


func _numbers() -> void:
	await _drop(40.0)
	I.sim_down("jump")
	await _ticks(4)
	t.ok(P.gliding, "in the air, jump opens the wings")
	await _ticks(160)
	t.ok(absf(_level() - _with_breeze(5.5)) < 0.2, "with her hands still she drifts at 5.5 m/s and the breeze (%.2f)" % _level())
	I.sim_move(0, 1)
	await _ticks(170)
	t.ok(absf(_level() - _with_breeze(9.5)) < 0.2, "she glides at 9.5 m/s and the breeze (%.2f)" % _level())
	t.ok(absf(-P.vel.y - 2.3) < 0.15, "and sinks 2.3 m/s (%.2f)" % -P.vel.y)
	t.ok(P._wings.visible and P._wings._open >= 1.0, "the wings stand wide open")
	var s0: float = P.stam.value
	await _ticks(60)
	t.ok(absf((s0 - P.stam.value) - 4.0) < 0.4, "a second costs 4 of her strength (%.2f)" % (s0 - P.stam.value))
	t.ok(P.GLIDE_SPEED > P.SPRINT and P.GLIDE_SPEED < Broom.CRUISE * 0.7, "faster than her feet, far slower than the broom")
	I.sim_move(0, 0)
	I.sim_up("jump")


func _fold() -> void:
	await _drop(40.0)
	I.sim_move(0, 1)
	I.sim_down("jump")
	await _ticks(60)
	t.ok(P.gliding, "she glides")
	I.sim_up("jump")
	await _ticks(3)
	t.ok(not P.gliding and P.state == "air", "she lets go: she falls")
	await _ticks(25)
	t.ok(not P._wings.visible, "the wings are gone within half a second")
	I.sim_down("jump")
	await _ticks(4)
	t.ok(P.gliding, "and open again in the same fall")
	I.sim_up("jump")
	# held from the ground on: nothing on the way up, open on the way down
	P.teleport(base)
	await _ticks(20)
	I.sim_move(0, 0)
	I.sim_down("jump")
	await _ticks(12)
	t.ok(P.state == "air" and not P.gliding, "a held jump is a jump first")
	var opened := false
	for i in 60:
		await _ticks(1)
		opened = opened or P.gliding
	t.ok(opened, "and turns into a glide at the top of it")
	I.sim_up("jump")


func _breath() -> void:
	await _drop(40.0)
	I.sim_move(0, 1)
	I.sim_down("jump")
	await _ticks(30)
	P.stam.value = 1.0
	await _ticks(30)
	t.ok(P.stam.winded and not P.gliding, "out of breath the wings give way")
	I.sim_up("jump")
	await _ticks(3)
	I.sim_down("jump")
	await _ticks(20)
	t.ok(not P.gliding, "and do not open again until she has caught it")
	I.sim_up("jump")
	P.stam.fill()


func _lift() -> void:
	var E = g.sys("elements")
	if E == null:
		return
	await _drop(30.0)
	I.sim_down("jump")
	await _ticks(60)
	E.add_wind({"kind": "gust", "pos": P.pos, "dir": Vector3(0, 1, 0), "radius": 14.0, "strength": 9.0, "duration": 2.0, "visual": false})
	var top := -99.0
	for i in 60:
		await _ticks(1)
		top = maxf(top, P.vel.y)
	t.ok(top > 0.5, "a lift carries her up (%.1f m/s)" % top)
	t.ok(P.wings_lift > 0.0, "and the wings know it")
	I.sim_up("jump")


## A gust at her back: the speed gains what the wind has always given, and the wings spread to it; in her face they lie back.
func _tail_wind() -> void:
	var E = g.sys("elements")
	if E == null:
		return
	# the natural breeze turns with the time: measure while it blows across her
	for i in 2000:
		if absf(E.weather.breeze.z) < 0.3:
			break
		E.time += 4.0
		E.weather.update(0.0)
	await _drop(45.0)
	I.sim_move(0, 1)
	I.sim_down("jump")
	await _ticks(120)
	var calm := {"v": _level(), "fan": P._wings._fan, "sweep": P._wings._sweep}
	E.add_wind({"kind": "gust", "pos": P.pos + Vector3(0, -2, 8), "dir": Vector3(0, 0, 1), "radius": 30.0, "height": 20.0, "strength": 9.0, "duration": 1.6, "visual": false})
	var beat := 0.0
	P._wings._next = 0.42          # a lazy beat falls due as the gust gets up
	for i in 60:
		await _ticks(1)
		beat = maxf(beat, P._wings._beat)
	t.ok(P.wings_tail > 0.6, "she has the wind at her back (%.2f)" % P.wings_tail)
	t.ok(P._wings._fan > calm.fan + 0.05 and P._wings._sweep < calm.sweep, "the feathers spread to it")
	t.ok(_level() > calm.v + 0.4 and _level() < calm.v + 3.0, "it carries her a little faster (%.1f to %.1f m/s)" % [calm.v, _level()])
	for i in 40:
		await _ticks(1)
		beat = maxf(beat, P._wings._beat)
	t.ok(beat > 0.45, "one deep beat answers it, also when a lazy one was under way (%.2f)" % beat)
	await _ticks(80)
	calm.sweep = P._wings._sweep
	E.add_wind({"kind": "gust", "pos": P.pos + Vector3(0, -2, 12), "dir": Vector3(0, 0, -1), "radius": 30.0, "height": 20.0, "strength": 14.0, "duration": 2.6, "visual": false})
	await _ticks(70)
	t.ok(P.wings_tail < -0.4 and P._wings._sweep > calm.sweep + 0.05, "in a head wind they lie back (%.2f)" % P.wings_tail)
	I.sim_up("jump")
	I.sim_move(0, 0)


func _down_softly() -> void:
	await _drop(7.0)
	P.hp = P.max_hp
	I.sim_move(0, 1)
	I.sim_down("jump")
	var brake := 0.0
	for i in 400:
		await _ticks(1)
		brake = maxf(brake, P._wings._flare)
		if P.grounded:
			break
	t.ok(P.grounded, "the glide ends on the ground")
	t.ok(brake > 0.3, "the wings cup the air over the last metres")
	t.eq(P.hp, P.max_hp, "and she is not hurt")
	t.ok(P.land_lock <= 0.0 and P.control, "nor held up")
	I.sim_up("jump")
	I.sim_move(0, 0)
	await _ticks(30)
	t.ok(not P._wings.visible, "the wings are put away")
	# from very high too: only a fall without wings hurts
	await _drop(60.0)
	await _ticks(70)
	I.sim_down("jump")
	await _ticks(60)
	I.sim_move(0, 1)
	for i in 1500:
		await _ticks(1)
		if P.grounded:
			break
	t.ok(P.grounded and P.hp == P.max_hp, "opened late in a long fall they still set her down whole")
	I.sim_up("jump")
	I.sim_move(0, 0)


func _broom() -> void:
	var sv = g.sys("save")
	var had = sv.state.abilities.get("broom")
	sv.state.abilities["broom"] = true
	P.mana = P.max_mana
	await _drop(40.0)
	I.sim_down("jump")
	await _ticks(40)
	I.sim_tap("broom")
	await _ticks(40)
	t.ok(P.on_broom and not P.gliding and not P._wings.visible, "the broom comes when it is called, and the wings go")
	I.sim_up("jump")
	P.dismount_broom()
	await _ticks(3)
	if had == null:
		sv.state.abilities.erase("broom")


## A patrol that looks the other way hears her feet at 3.7 m, but not her wings.
func _quiet() -> void:
	if C == null:
		return
	var old := [C.calm, C.camps_enabled]
	C.clear()
	C.calm = false
	C.camps_enabled = false
	g.params["god"] = true
	var heard := {}
	for wings in [true, false]:
		I.sim_release_all()
		await _ticks(2)
		var at := base + Vector3(3.7, 4.4 if wings else 0.0, -8.0)
		var wolf: Foe = C.spawn("wolf", base, {"roadside": true, "snap": false, "yaw": -PI * 0.5})
		P.teleport(at, not wings)
		P.yaw = 0.0
		g.sys("camera").yaw = PI
		I.sim_move(0, 1)
		if wings:
			P.air_jumps = 0
			await _ticks(2)
			P.air_jumps = 0
			P.stam.fill()
			I.sim_down("jump")
		else:
			I.sim_down("sprint")
		var most := 0.0
		var flown := 0
		for i in 110:
			# it stands where it stands, its back to the way she takes
			wolf.pos = base
			wolf.yaw = -PI * 0.5
			await _ticks(1)
			most = maxf(most, 1.0 if wolf.aggro else wolf.notice)
			flown += 1 if P.gliding else 0
			if P.pos.z > base.z + 6.0:
				break
		t.ok(P.pos.z > base.z + 5.0, "she came past (%.1f)" % (P.pos.z - base.z))
		if wings:
			t.ok(flown > 60, "on her wings (%d ticks)" % flown)
		heard[wings] = most
		C.despawn(wolf)
	t.ok(heard[false] > 0.15, "a wolf hears her run past behind it (%.2f)" % heard[false])
	t.ok(heard[true] == 0.0, "but not glide past (%.2f)" % heard[true])
	I.sim_release_all()
	C.clear()
	C.calm = old[0]
	C.camps_enabled = old[1]
	g.params.erase("god")


func _one_mesh() -> void:
	var m: Mesh = P._wings.mesh
	var tris := 0
	for i in m.get_surface_count():
		tris += int(m.surface_get_array_index_len(i) / 3.0) if m.surface_get_array_index_len(i) > 0 else int(m.surface_get_array_len(i) / 3.0)
	t.eq(m.get_surface_count(), 1, "both wings are one draw")
	t.ok(tris <= 2200, "of %d triangles" % tris)


## Over a pass whose bell is asleep the wind lends nothing: it says so when she asks, and only then.
func _sleeping_bell() -> void:
	var B = g.sys("windbells")
	if B == null or g.sys("world") == null:
		return
	var sv = g.sys("save")
	var r: Dictionary = B.routes[1]
	var tag: String = r.tags[2]
	var was = sv.flag(tag)
	sv.set_flag(tag, false)
	var stage = g.sys("ui").scr("stage")
	stage._clear_toasts()
	B._cooldown = 0.0
	var spot: Vector3 = r.points[1] + Vector3.UP * 40.0
	P.teleport(spot, false)
	P.air_jumps = 0
	await _ticks(2)
	t.ok(B.locked_at(P.pos) >= 0, "she is over a sleeping pass")
	P.air_jumps = 0
	I.sim_down("jump")
	await _ticks(2)
	t.ok(not P.gliding and not P._wings.visible, "the wings stay shut")
	var said := false
	for n in stage.live:
		said = said or str(n.text).contains(g.t("wind." + r.id + ".name"))
	t.ok(said, "and she is told whose wind it is that sleeps")
	I.sim_up("jump")
	sv.set_flag(tag, true)
	await _ticks(2)
	P.air_jumps = 0
	I.sim_down("jump")
	await _ticks(3)
	t.ok(P.gliding, "once the bell rings they open there as well")
	I.sim_up("jump")
	sv.set_flag(tag, was)
	stage._clear_toasts()
