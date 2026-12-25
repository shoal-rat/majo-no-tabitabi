extends RefCounted
## What a land still knows when she comes back to it, or when the journey is loaded again (systems/regions, docs/systems/
## regions.md): begin() runs at every approach and must take nothing from her; lists by number survive JSON; a waited night
## counts as a night.

var t
var g
var R
var sky
var flags: Dictionary


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	R = g.sys("regions")
	sky = g.sys("sky")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)                                     # she stays at home: nothing may be put away behind her back
	var sv = g.sys("save")
	flags = sv.flags()
	var kept: Dictionary = sv.state.duplicate(true)
	var hour: float = sky.hour()
	var mode: String = g.mode
	_loaded_lists()
	await _hamlet()
	await _broken_off()
	_boat()
	_scarecrow()
	_days()
	_guests()
	_dusk()
	_organ()
	_sleeper()
	_rain()
	_tower()
	_cloth()
	_rink()
	sky.set_hour(hour)
	g.mode = mode
	sv.state = kept
	R.settle(g.sys("player").pos)
	R.set_process(true)


## The place, standing and awake, with nothing remembered.
func _come(id: String) -> Object:
	var p = R.place(id)
	t.ok(p != null, id + " is there")
	if p == null:
		return null
	var c: Array = p.row.centre if p.row.has("centre") else p.row.site
	R.settle(Vector3(float(c[0]), 40.0, float(c[1])))
	p.state().clear()
	p.begin()
	return p


## As the save writes and reads it: every number comes back as a float.
func _through_the_save(p) -> void:
	var st: Dictionary = p.state()
	var back: Dictionary = JSON.parse_string(JSON.stringify(st))
	st.clear()
	st.merge(back)
	p.begin()


func _loaded_lists() -> void:
	var p = _come("west_cove")
	p._take(0)
	p._take(1)
	p._fit()
	p._take(2)
	_through_the_save(p)
	t.ok(range(6).filter(func(i): return p._hot[i].o.enabled.call()) == [3, 4, 5], "west cove: only the panes she has not found can still be picked up")
	t.ok(p.near_root.get_node("pane0").visible and not p.near_root.get_node("found2").visible, "what she fitted is in the frame, what she carries is not on the sand")
	p = _come("home_cove")
	p._launched(0)
	p._launched(1)
	_through_the_save(p)
	t.ok(p.hulls[0][2] == 1.0 and p.hulls[1][2] == 1.0 and p.hulls[2][2] == 0.0, "home cove: the boats she sent out are out")
	p._launched(0)
	t.ok(not p.state().get("done", false), "and none of them counts twice")
	p = _come("amber_cove")
	p._look(1)
	p._look(2)
	_through_the_save(p)
	t.ok(p._rise[1] == 1.0 and p._rise[2] == 1.0 and p._rise[0] == 0.0, "amber cove: the pieces she uncovered lie open")
	p._look(1)
	p._look(2)
	t.ok(not p.state().get("done", false), "and none of them counts twice")


## Two heaps are cleared before she knocks for the first time: the greeting must not swallow their stories.
func _hamlet() -> void:
	var p = _come("buried_hamlet")
	var all: int = p.HEAPS.size()
	p._uncover(0, 1.0)
	p._uncover(1, 1.0)
	await _knock(p)
	t.ok(bool(p.state().get("met", false)), "somebody opens")
	t.eq(int(p.state().get("told", 0)), 0, "the greeting tells of neither")
	await _knock(p)
	t.eq(int(p.state().get("told", 0)), 3, "the second knock brings both stories")
	for i in range(2, all):
		p._uncover(i, 1.0)
	await _knock(p)
	t.ok(int(p.state().get("told", 0)) == (1 << all) - 1 and bool(p.state().get("done", false)), "and the last one the rest")
	p.state().clear()
	p.begin()
	for i in all:
		p._uncover(i, 1.0)
	await _knock(p)
	t.ok(not p.state().get("done", false), "all cleared before they have met: the greeting is not the end")
	await _knock(p)
	t.ok(bool(p.state().get("done", false)), "the next knock is")


func _knock(p) -> void:
	var dialogue = g.sys("story").dialogue
	g.mode = "play"
	p._knock()
	for i in 600:
		if not p._talk:
			break
		dialogue.skip()
		g.sys("ui").cancel_dialogue()
		await t.frames(1)
	t.ok(not p._talk, "the talk comes to its end")


## The journey is read again in the middle of a talk that would settle something: what has been loaded knows nothing of it.
func _broken_off() -> void:
	var p = _come("buried_hamlet")
	for i in p.HEAPS.size():
		p._uncover(i, 1.0)
	await _knock(p)
	await _load_in_the_middle(p, p._knock)
	for id: String in R.places:
		if R.places[id].tongue == "milestone":
			p = _come(id)
			break
	await _load_in_the_middle(p, p._ask)


func _load_in_the_middle(p, talk: Callable) -> void:
	g.mode = "play"
	talk.call()
	await t.frames(2)
	t.ok(p._talk, "%s: they are talking" % p.id)
	p.state().clear()
	g.sys("story").dialogue.reset()
	await t.frames(3)
	t.ok(not p._talk and p.state().is_empty(), "%s: broken off by a load it has not taken place (%s)" % [p.id, p.state()])


## The letter boat is where it is: flying past the spring again does not throw it back to where she let it go.
func _boat() -> void:
	var p = _come("blue_spring")
	p.launch()
	var s0: float = p.boat.s
	for i in 75:                                             # (no snag can hold it yet)
		p.drift(1.0 / 30.0)
	var s: float = p.boat.s
	t.ok(p.boat.on and s > s0 + 1.0, "the boat is on its way (%.1f m)" % (s - s0))
	p.begin()
	t.ok(p.boat.on and absf(p.boat.s - s) < 0.2, "at the next approach it is still there (%.1f m)" % (p.boat.s - s0))
	_through_the_save(p)
	t.ok(p.boat.on and absf(p.boat.s - s) < 0.2 and p.boat.held is int, "and after a load (%.1f m)" % (p.boat.s - s0))


func _scarecrow() -> void:
	var P = g.sys("player")
	var farthest := ""
	for id: String in R.places:
		if R.places[id].tongue == "scarecrow" and (farthest == "" or P.pos.distance_to(R.places[id].foot) > P.pos.distance_to(R.places[farthest].foot)):
			farthest = id
	var p = _come(farthest)
	p._pick()
	p.begin()
	t.eq(p.mode, p.CARRIED, "she still has its thing when she comes by again")
	R._her = P.pos
	t.ok(P.pos.distance_to(p.foot) > 600.0, "far from the field")
	for i in 60:
		p.drift(1.0 / 30.0)
	t.ok(p._thing.transform.origin.distance_to(P.pos) < 3.0, "it is at her shoulder, not in the grass (%.0f m)" % p._thing.transform.origin.distance_to(P.pos))
	_through_the_save(p)
	t.eq(p.mode, p.CARRIED, "nor does a load take it from her")
	p._give()
	p.begin()
	t.eq(p.mode, p.WORN, "given back it stays there")


## One night waited through (systems/byways rest) is one more day for everything that counts days.
func _wait_a_night() -> void:
	flags["journey_sun_offset"] = float(flags.get("journey_sun_offset", 0.0)) + 1440.0
	var B = g.sys("byways")
	B.bstate().slept = float(B.bstate().slept) + 1440.0


func _days() -> void:
	var slept: float = g.sys("byways").bstate().slept
	var p = _come("gorge_bridge")
	p._tie()
	t.ok(p.near_root.get_node("hers").visible, "her thread on the bridge is new")
	_wait_a_night()
	p._show()
	t.ok(not p.near_root.get_node("hers").visible, "after a night it has faded")
	p = _come("white_combs")
	p.state()["plaited"] = p.today()
	p.begin()
	t.eq(p._plait, 1.0, "what she has plaited today hangs there")
	_wait_a_night()
	p.begin()
	t.eq(p._plait, 0.0, "after a night the wind has undone it")
	for id: String in R.places:
		if R.places[id].tongue == "milestone":
			p = _come(id)
			break
	p.state()["done"] = true
	p.state()["asked"] = p.today()
	t.ok(p.talk().is_empty(), "the stone has answered for today")
	_wait_a_night()
	t.ok(not p.talk().is_empty(), "after a night it talks again")
	p = _come("calf_water")
	p.state()["home"] = 1
	p.state()["posted"] = p.today()
	t.ok(not p._answer_there(), "no answer to the ice cutter's letter yet")
	_wait_a_night()
	t.ok(p._answer_there(), "after a night it lies on the shelf")
	p = _come("blossom_cove")
	p._write(0)
	t.ok(not p._answered(), "nor to the line she wrote in the sand")
	_wait_a_night()
	t.ok(p._answered(), "after a night the sea has written back")
	g.sys("byways").bstate().slept = slept


## Beasts that keep their hours come by the sun's clock.
func _guests() -> void:
	var p = _come("glass_flats")
	var kept: Array = p._guests
	var her := Vector3(p.TREE.x, 2.0, p.TREE.y)
	var near := PackedVector2Array([Vector2(her.x + 30.0, her.z)])
	sky.set_hour(23.0)
	p._guests = [["glowmoths", near, 19.0, 5.0, null, 0.0], ["cranes", near, 5.5, 19.0, null, 0.0]]
	p._guest_t = 0.0
	p.call_guests(0.5, her)
	t.ok(p._guests[0][5] > 0.0, "at eleven at night the glowmoths are called")
	t.ok(p._guests[1][5] <= 0.0, "and the cranes are not")
	p._guests = kept
	sky.set_hour(12.0)


func _dusk() -> void:
	var p = _come("cinder_crown")
	var was: float = sky.info.get("dusk", 0.0)
	var night: float = sky.weather.get("night", 0.0)
	sky.weather["night"] = 0.0
	sky.info["dusk"] = 0.0
	p.drift(0.1)
	t.eq(p._night_, 0.0, "by day the wells are only warm")
	sky.info["dusk"] = 1.0
	p.drift(0.1)
	t.ok(p._night_ > 0.3, "at dusk their light is on the steam already (%.2f)" % p._night_)
	sky.info["dusk"] = was
	sky.weather["night"] = night


## She has played half a phrase and stands there: the sea says it again.
func _organ() -> void:
	var p = _come("organ_shore")
	var isle := Vector3(p.HALL.x, p.ISLET, p.HALL.y)
	p._sent.clear()
	p.playing = -1
	p.answer(p.PHRASES[0][0])
	t.ok(p.heard.size() == 1 and p._next >= 12.0, "a right note gives her time for the next (%.0f s)" % p._next)
	var again := false
	for i in 30 * 40:
		p.tick(1.0 / 30.0, isle)
		again = again or p.playing >= 0
	t.ok(again, "she does not go on: the swell plays the phrase once more")


## The sleeper she left behind waits by its flower until she comes there on foot.
func _sleeper() -> void:
	var p = _come("lampwick_fen")
	var i: int = p.SLEEPY
	var w: Dictionary = p.wisps[i]
	p._open = 1.0
	w.at = Vector3(p.LILY.x, p.level + 1.3, p.LILY.y)
	p._join(i, w)
	var away := Vector3(p.LILY.x + 60.0, p.level + 1.0, p.LILY.y)
	p._follow(i, w, 2.3, away, {"on_broom": true, "yaw": 0.0})
	t.eq(str(w.mode), "home", "too fast for it on the broom")
	for k in 30 * 8:
		p._live(i, w, 1.0 / 30.0, away)
	t.eq(str(w.mode), "home", "it does not follow somebody who is long gone")
	for k in 30 * 4:
		p._live(i, w, 1.0 / 30.0, Vector3(p.LILY.x + 2.5, p.level + 1.0, p.LILY.y))
		if str(w.mode) == "with":
			break
	t.eq(str(w.mode), "with", "but comes along when she stands by its flower")


func _rain() -> void:
	var p = _come("white_combs")
	var wet = p.get("_wet")
	t.ok(wet is PackedByteArray and wet.size() == p.wet_cells().size(), "where the rain will stand is known before it rains")


## The tower falls, goes under and rocks itself quiet in one movement.
func _tower() -> void:
	var p = _come("calf_water")
	var l: Dictionary = p._loose[0]
	l.t = 0.0
	l.said = 0
	var turn := 0.0
	var step := 0.0
	var was: Transform3D = l.node.transform
	for i in 60 * 14:
		p._fall_on(l, 1.0 / 60.0)
		var now: Transform3D = l.node.transform
		if i > 95:
			turn = maxf(turn, was.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion()))
			step = maxf(step, was.origin.distance_to(now.origin))
		was = now
	t.ok(turn < 0.05 and step < 0.12, "it never jumps (%.3f rad and %.2f m at most from one frame to the next)" % [turn, step])
	p.begin()


## The long cloths over the downs are seen from far off, so they have their colours before she is near.
func _cloth() -> void:
	var Dyes = load("res://systems/regions/dyes.gd")
	for id: String in ["painted_downs", "dye_yard"]:
		var p = R.place(id)
		var c: Array = p.row.centre if p.row.has("centre") else p.row.site
		R.settle(Vector3(float(c[0]) + 2400.0 * (1.0 if float(c[0]) < 0.0 else -1.0), 60.0, float(c[1])))
		Dyes.state().erase("dyed")
		Dyes.show()
		Dyes.put("dyed", 2)
		p.begin()                                            # a journey was loaded
		t.ok(Dyes._have[2] == 1.0 and Dyes._have[1] == 0.0, id + ": the cloth hangs in the colours she has given it")
	Dyes.state().clear()
	Dyes.show()


## She walked off with the stone in her hand: the next time the prompt asks her to play, not to push.
func _rink() -> void:
	var p = _come("seal_rink")
	var hack := Vector3(p.HACK.x, p.LEVEL + 0.5, p.HACK.y)
	p.use()
	for i in 30 * 30:
		p.tick(1.0 / 30.0, hack)
		if p.phase == p.AIM:
			break
	t.ok(p.phase == p.AIM and p._grip.o.prompt == g.t("regions.seal_rink.push"), "it is her turn to push")
	p.tick(1.0 / 30.0, hack + Vector3(200.0, 0.0, 200.0))
	t.ok(p.phase == p.IDLE and p._grip.o.prompt == g.t("regions.seal_rink.play"), "she has left, the game is over and can be begun")
