extends RefCounted
## The places that ask for the five extra arts (systems/spells/tryouts/), played by her own hands on the island as it is:
## every line of feathers is flown, the shy crumbs run from her and come to a paper bird, both hour plates take her light
## on the copper star, both wells give up their lid, the moon in the reed tarn comes to one who stands still, seven seals
## fall to the pillar and to nothing less. And what the moon can carry, and what it leaves alone.

const DUST := 30

var t
var g
var P
var I
var S
var A
var W
var C
var cam
var sv
var story
var stage


func run(t_) -> void:
	t = t_
	await t.boot()
	await t.frames(2)            # the places are built when the world has said it is there
	g = t.root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	S = g.sys("spells")
	A = S.sources
	W = g.sys("world")
	C = g.sys("combat")
	cam = g.sys("camera")
	sv = g.sys("save")
	story = g.sys("story")
	stage = g.sys("ui").screens.stage
	var sky = g.sys("sky")
	var weather = g.sys("weather")
	var st0: Dictionary = sv.state.duplicate(true)
	var started0: bool = sv.started
	var disabled0: bool = sv.disabled
	var clock0: float = sky.clock_offset
	var camps0: bool = C.camps_enabled
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	g.params["god"] = true
	C.camps_enabled = false
	C.clear()
	for id in ["fire", "thread", "rewind"]:
		sv.state.abilities.erase(id)
	for id in A.BELLS:
		sv.state.flags["wind_%s_awake" % id] = true
	sv.state["inventory"] = {}
	sv.state["arts"] = {}
	sky.set_hour(10.0)
	weather.force({"cover": 0.2, "rain": 0.0})

	await _feathers()
	await _crumbs()
	await _dial("cape")
	await _dial("keep")
	await _well("tarn", true)
	await _well("stones", false)
	await _moon_hand()
	await _seals()
	await _water_moon()

	I.sim_release_all()
	A.clear()
	sv.state = st0
	sv.started = started0
	sv.disabled = disabled0
	sky.clock_offset = clock0
	weather.force(null)
	C.camps_enabled = camps0
	g.params.erase("god")
	A.start(true)
	S._refresh_rows()
	P.recalc_stats()


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _until(done: Callable, n: int) -> bool:
	for i in n:
		if done.call():
			return true
		await t.physics_frame
	return done.call()


func _spot(key: String):
	for s in A.spots:
		if s.key == key:
			return s
	return null


## Standing at x, z with everything round her in place, looking along yaw.
func _go(x: float, z: float, yaw := 0.0, y = null) -> void:
	I.sim_release_all()
	var at := Vector3(x, W.height_at(x, z) if y == null else float(y), z)
	P.teleport(at)
	await W.settle(at)
	P.teleport(at)
	_look(yaw)
	P.vel = Vector3.ZERO
	P.mana = P.max_mana
	P.stam.fill()
	S._cd.clear()
	await _ticks(30)


func _look(yaw: float, pitch := -0.18) -> void:
	P.yaw = yaw
	cam.set_behind(yaw)
	cam.pitch = pitch


func _look_at(p: Vector3) -> void:
	var d: Vector3 = p - P.pos
	_look(atan2(d.x, d.z), cam.pitch)


## The crosshair on p, as a player would lay it there.
func _aim_at(p: Vector3) -> void:
	for i in 3:
		var d: Vector3 = p - g.camera.global_position
		_look(atan2(d.x, d.z), asin(d.normalized().y))
		await _ticks(8)


## Hers, without the scene, learned at `at`.
func _hers(id: String, at := "") -> void:
	if id == "wings":
		sv.state.abilities["wings"] = true
	else:
		S.learn(id, 2, true)
	A.state()[id] = {"at": at}


func _not_hers(id: String) -> void:
	S.state().spells.erase(id)
	S.state().abilities.erase(id)
	A.state().erase(id)


func _said(text: String) -> bool:
	for n in stage.live:
		if str(n.text).contains(text):
			return true
	return false


func _dust() -> int:
	return sv.item_count("stardust")


# ---- wings ----------------------------------------------------------------------------------------------------------------

func _feathers() -> void:
	var F = _spot("feathers")
	var first := true
	for id in A.BELLS:
		_hers("wings", id)
		A.state().spots.erase("feathers")
		F.clear()
		F._bell = ""
		F.at = Vector3.INF
		t.ok(F.wanted() and F.marker() is Vector3, "%s: its feathers are pinned on the map" % id)
		var dir := atan2(F.line[0].x - F.from.x, F.line[0].z - F.from.z)
		await _go(F.from.x, F.from.z, dir)
		t.ok(P.grounded and absf(P.pos.y - F.from.y) < 0.4, "%s: the ledge is firm ground (%.1f)" % [id, P.pos.y - F.from.y])
		t.ok(await _until(func(): return F.root != null, 60), "%s: they hang in the air" % id)
		var low := INF
		for i in F.N:
			low = minf(low, F.line[i].y - W.height_at(F.line[i].x, F.line[i].z))
		t.ok(low > 1.65, "%s: with room under them (%.1f m)" % [id, low])
		if first:
			P.teleport(F.line[0] - Vector3(0, 0.95, 0), false)
			await _ticks(2)
			t.eq(F.got.count(true), 0, "whoever has not opened her wings gets none")
			await _go(F.from.x, F.from.z, dir)
		var dust := _dust()
		# three steps, a jump, and the key stays down
		I.sim_move(0, 1)
		await _ticks(8)
		I.sim_down("jump")
		t.ok(await _until(func(): return P.gliding, 90), "%s: her wings open off the ledge" % id)
		var took := 0
		for n in 620:
			await t.physics_frame
			took = maxi(took, F.got.count(true))
			if took == F.N or (P.grounded and n > 20):
				break
			for k in F.N:
				var d: Vector3 = F.line[k] - P.pos
				if not F.got[k] and Vector2(d.x, d.z).dot(Vector2(P.vel.x, P.vel.z)) > 0.0:
					cam.yaw = atan2(d.x, d.z) + PI
					break
		t.eq(took, F.N, "%s: one glide takes all five" % id)
		t.ok(A.spot_done("feathers") and A.tried("wings"), "%s: done" % id)
		if first:
			t.eq(_dust() - dust, DUST, "for thirty stardust")
			await _ticks(40)
			t.ok(P.wings_tail > 0.2, "and the wind claps her on the back (%.2f)" % P.wings_tail)
		t.ok(F.marker() == null, "%s: the pin is gone" % id)
		I.sim_release_all()
		first = false
		# a tree planted in the way: the whole of it swings about the ledge, no further than it has to
		F._lay_out(id)
		var was: Array[Vector3] = F.line
		var foot := Vector3(was[2].x, W.height_at(was[2].x, was[2].z), was[2].z)
		F._find_way([{"pos": foot, "height": maxf(9.0, was[2].y - foot.y + 3.0)}])
		var near := INF
		for q: Vector3 in F.line:
			near = minf(near, Vector2(q.x - foot.x, q.z - foot.z).length())
		var turned: float = absf(Vector2(was[4].x - F.from.x, was[4].z - F.from.z).angle_to(Vector2(F.line[4].x - F.from.x, F.line[4].z - F.from.z)))
		t.ok(near > 4.5 and turned > 0.05 and turned < 0.61, "%s: a tree planted in the way stands beside it (%.1f m, %.2f rad)" % [id, near, turned])
	P.set_state("air")


# ---- paper birds ----------------------------------------------------------------------------------------------------------

func _crumbs() -> void:
	_hers("shikigami")
	await _go(1840, -60, 2.6)
	var K = _spot("crumbs")
	t.ok(not K.wanted(), "no crumbs before she has birds to show")
	g.emit("arts:learned", {"id": "shikigami", "at": ""})
	t.ok(await _until(func(): return K.root != null, 60) and K.list.size() == 5, "five crumbs gather over her head")
	await _ticks(90)
	var near := INF
	for n in 150:
		var c: Dictionary = K.list[0]
		for q in K.list:
			if q.pos.distance_squared_to(P.pos) < c.pos.distance_squared_to(P.pos):
				c = q
		_look_at(c.pos)
		I.sim_move(0, 1)
		if n % 40 == 10:
			I.sim_tap("jump")
		await t.physics_frame
		near = minf(near, c.pos.distance_to(P.pos + Vector3(0, 1, 0)))
	I.sim_move(0, 0)
	t.ok(near >= 3.1, "run and jump as she may, none lets her come near (%.1f m)" % near)
	t.eq(K._n, 0, "and she has none")
	var dust := _dust()
	P.mana = P.max_mana
	I.sim_tap("summon")
	t.ok(await _until(func(): return S.arts.cranes != null, 120), "she sends up the paper birds")
	t.ok(await _until(func(): return A.spot_done("crumbs"), 1500), "and they bring her all five (%d)" % K._n)
	t.eq(_dust() - dust, DUST, "for thirty stardust")
	# what else they do: a pickup out of reach comes home, a beast that has seen nothing stays asleep
	var col = g.sys("collect")
	var n0: int = sv.item_count("stardust")
	col.spawn_pickup("stardust", P.pos + Vector3(9, 4.5, 6), 4)
	t.ok(await _until(func(): return sv.item_count("stardust") > n0, 700), "a pickup out of her reach is brought to her")
	if S.arts.cranes == null:
		P.mana = P.max_mana
		S._cd.clear()
		I.sim_tap("summon")
		await _until(func(): return S.arts.cranes != null, 120)
	C.calm = false
	var foe = C.spawn("wolf", P.pos + Vector3(0, 0, 13), {"roadside": true, "snap": true, "yaw": 0.0})
	var hp: float = foe.hp
	for n in 200:
		foe.yaw = 0.0
		foe.notice = 0.0
		await t.physics_frame
	t.ok(foe.hp == hp and not foe.aggro, "a wolf that looks away is not pecked awake")
	foe.aggro = true
	S.arts.cranes.t = 0.0
	t.ok(await _until(func(): return foe.hp < hp, 400), "once it comes for her they are at it")
	C.clear()
	S.arts.dismiss()
	t.ok(S.arts.cranes == null, "called off")
	await _ticks(20)


# ---- sun magic ------------------------------------------------------------------------------------------------------------

func _dial(id: String) -> void:
	_not_hers("sun")
	var D = _spot("dial_" + id)
	t.ok(D.wanted(), "%s: the plate stands there from the first day" % id)
	var f: Transform3D = D.frame()
	var far: float = D.r * D.Props.STAR * (D.HANG - D.Props.RING_Y) / (D.Props.RING_Y - D.Props.TOP)
	var place := f * Vector3(0, 0, -far)
	await _go(place.x, place.z, D.yaw, D.at.y + 0.1 if id == "keep" else null)
	t.ok(await _until(func(): return D.root != null, 60), "%s: built" % id)
	t.eq(g.sys("craft").trees_near(D.at, 5.0), [], "%s: no tree has been planted into it" % id)
	t.ok(D.marker() == null and not D._spot.visible, "%s: without sun magic it is a stone clock" % id)
	_hers("sun")
	A.state()["sun"]["tried"] = false
	S.select("sun")
	# she looks where her light would fall, and follows it to the star
	var led := false
	for n in 8:
		await _ticks(12)
		if D.on_star:
			led = true
			break
		if not D._spot.visible:
			break
		var off: Vector3 = D._spot.position - Vector3(0, D._spot.position.y, D.r * D.Props.STAR)
		var k: float = (D.Props.RING_Y - D.Props.TOP) / maxf(0.3, P.pos.y + D.HANG - D.at.y - D.Props.RING_Y)
		var to: Vector3 = P.pos + f.basis * (off * Vector3(1, 0, 1) / k)
		P.teleport(Vector3(to.x, P.pos.y + 0.3, to.z), true)
	t.ok(led, "%s: a faint spot leads her across from the copper star" % id)
	var right: Vector3 = P.pos
	# from the wrong side first
	var side: Vector3 = f * (f.affine_inverse() * right).rotated(Vector3.UP, 0.9)
	P.teleport(side + Vector3(0, 0.3, 0), true)
	_look_at(D.at)
	stage._clear_toasts()
	P.mana = P.max_mana
	S._cd.clear()
	I.sim_tap("cast")
	t.ok(await _until(func(): return _said(g.t("client.arts.sun.miss")), 200), "%s: from the wrong side the light falls on another hour" % id)
	t.ok(not A.spot_done(D.key), "%s: and nothing opens" % id)
	S.entities.clear()
	await _ticks(4)
	P.teleport(right + Vector3(0, 0.2, 0), true)
	_look_at(D.at)
	P.mana = P.max_mana
	S._cd.clear()
	await _ticks(20)
	var dust := _dust()
	var tea: int = sv.item_count("sun_tea")
	I.sim_tap("cast")
	t.ok(await _until(func(): return A.spot_done(D.key), 260), "%s: from the right one it lands on the star" % id)
	t.eq([_dust() - dust, sv.item_count("sun_tea") - tea], [DUST, 1], "%s: stardust and a tin of sun tea in the drawer" % id)
	t.ok(await _until(func(): return D._drawer.visible and D._out > 0.9, 90), "%s: the drawer stands open" % id)
	S.entities.clear()
	await _ticks(4)


# ---- moon magic -----------------------------------------------------------------------------------------------------------

func _well(id: String, set_down: bool) -> void:
	_not_hers("moon")
	var O = _spot("well_" + id)
	await _go(O.at.x + 0.3, O.at.z + 1.5, PI)
	t.ok(await _until(func(): return O.root != null and O.lid != null, 60), "%s: a stone lid on a well" % id)
	_look_at(O.at)
	await _ticks(10)
	I.sim_tap("interact")
	t.ok(await _until(func(): return story.dialogue.active, 60), "%s: she pushes" % id)
	g.sys("ui").screens.dialogue._complete()
	g.sys("ui").screens.dialogue._finish(-1)
	await _until(func(): return not story.dialogue.active, 60)
	await _ticks(20)
	t.ok(O.lid.global_position.distance_to(O.seat()) < 0.05, "%s: and the lid does not care" % id)
	t.eq(g.sys("craft").trees_near(O.at, 4.0), [], "%s: no tree has been planted into it" % id)
	_hers("moon")
	S.select("moon")
	await _go(O.at.x + 0.4, O.at.z + 4.6, PI)
	_look_at(O.seat())
	cam.pitch = -0.28
	await _ticks(25)
	t.ok(is_same(S.arts.moon_target(), O.lid), "%s: the moon sees it" % id)
	g.params.erase("god")          # her magic counts
	var mana: float = P.mana
	var dust := _dust()
	var mochi: int = sv.item_count("moon_mochi")
	I.sim_tap("cast")
	t.ok(await _until(func(): return S.arts.holding != null, 90), "%s: it takes hold" % id)
	await _ticks(40)
	t.ok(is_same(S.arts.holding, O.lid) and O.lid.global_position.y > O.seat().y + 0.5, "%s: 240 kg come up like a tray" % id)
	t.ok(P.mana < mana - 3.0, "%s: and it takes some of her magic (%.0f of %.0f)" % [id, P.mana, mana])
	g.params["god"] = true
	for n in 60:
		_look(P.yaw + 0.02, -0.2)
		await t.physics_frame
	t.ok(await _until(func(): return A.spot_done(O.key), 120), "%s: carried aside, it lets the basket up" % id)
	t.eq([_dust() - dust, sv.item_count("moon_mochi") - mochi], [DUST, 1], "%s: stardust and a moon mochi" % id)
	if set_down:
		I.sim_tap("attack")
		await _until(func(): return S.arts.holding == null, 30)
		t.ok(S.arts.holding == null and O.lid.linear_velocity.length() < 12.0, "%s: she sets it down" % id)
	else:
		I.sim_tap("cast")
		var fast := 0.0
		for n in 20:
			await t.physics_frame
			if S.arts.holding == null:
				fast = maxf(fast, O.lid.linear_velocity.length())
		t.ok(S.arts.holding == null and fast > 20.0, "%s: or hurls it (%.0f m/s)" % [id, fast])
	t.ok(await _until(func(): return O.lid == null or O.lid.linear_velocity.length() < 0.3, 500), "%s: it comes to rest" % id)
	t.ok(O._basket.visible and O._up > 0.9, "%s: the basket stays up" % id)


## What the moon carries: loose things and small foes. Not what is tied, not what is far, not a big beast.
func _moon_hand() -> void:
	_hers("moon")
	S.select("moon")
	await _go(1840, -60, 0.0)
	var cr = g.sys("craft")
	var here: Vector3 = P.pos
	var up := Vector3(0, 0.7, 0)
	var crate: CraftPart = cr.spawn("crate", here + Vector3(0, 0, 6) + up)
	await _ticks(70)
	await _aim_at(crate.global_position)
	t.ok(is_same(S.arts.moon_target(), crate), "a loose crate")
	var other: CraftPart = cr.spawn("crate", crate.global_position + Vector3(1.05, 0.1, 0))
	await _ticks(30)
	cr.tie(crate, other)
	await _ticks(10)
	t.ok(not is_same(S.arts.moon_target(), crate) and not is_same(S.arts.moon_target(), other), "tied to another one the moon leaves it: that is the thread's work")
	cr.remove_part(other)
	await _ticks(5)
	P.mana = P.max_mana
	S._cd.clear()
	I.sim_tap("cast")
	t.ok(await _until(func(): return is_same(S.arts.holding, crate), 90), "untied it comes")
	await _ticks(40)
	t.ok(crate.global_position.distance_to(P.pos) < 5.5 and crate.global_position.y > P.pos.y + 1.0, "it floats before her")
	var foe = C.spawn("wolf", here + Vector3(0, 0, 11), {"snap": true})
	foe.stun(3.0)
	var hp: float = foe.hp
	await _aim_at(foe.pos + Vector3(0, 0.5, 0))
	S._cd.clear()
	I.sim_tap("cast")
	t.ok(await _until(func(): return foe.hp < hp or foe.dead, 120), "thrown, it hits (%.0f of %.0f left)" % [foe.hp, hp])
	C.clear()
	if is_instance_valid(crate) and crate.alive:
		cr.remove_part(crate)
	await _ticks(5)
	var out: CraftPart = cr.spawn("crate", here + Vector3(0, 0.7, 19))
	await _ticks(50)
	await _aim_at(out.global_position)
	t.eq(S.arts.moon_target(), null, "nineteen metres are too far")
	cr.remove_part(out)
	# at night her magic comes back slower than the moon takes it, and runs out in the middle of it
	g.sys("sky").set_hour(23.0)
	crate = cr.spawn("crate", here + Vector3(0, 0, 6) + up)
	await _ticks(60)
	await _aim_at(crate.global_position)
	g.params.erase("god")
	P.mana = 9.0
	S._cd.clear()
	I.sim_tap("cast")
	await _until(func(): return S.arts.holding != null, 90)
	t.ok(await _until(func(): return S.arts.holding == null, 260), "with the magic gone the thing comes down")
	g.params["god"] = true
	g.sys("sky").set_hour(10.0)
	# what is taken away while it floats leaves her with an empty hand
	await _ticks(60)
	await _aim_at(crate.global_position)
	P.mana = P.max_mana
	S._cd.clear()
	I.sim_tap("cast")
	t.ok(await _until(func(): return is_same(S.arts.holding, crate), 90), "she takes it again")
	cr.remove_part(crate)
	await _ticks(5)
	t.eq(S.arts.holding, null, "gone in mid-air: her hand is empty")


## The moon in the reed tarn, on a clear night only.
func _water_moon() -> void:
	_not_hers("moon")
	A.state().erase("caught")
	var M = _spot("water_moon")
	var sky = g.sys("sky")
	var weather = g.sys("weather")
	await _go(-1102.28, 330.27, PI)
	t.ok(not M.wanted(), "by day there is no moon in the tarn")
	sky.set_hour(22.0)
	weather.force({"cover": 0.95, "rain": 0.0})
	await _ticks(20)
	t.ok(not M.wanted(), "nor under clouds")
	weather.force({"cover": 0.2, "rain": 0.0})
	t.ok(await _until(func(): return M.root != null, 200), "on a clear night it lies there")
	await _until(func(): return M.calm > 0.5, 200)
	for n in 70:
		_look(atan2(M.at.x - P.pos.x, M.at.z - P.pos.z))
		I.sim_move(1, 0)
		await t.physics_frame
	I.sim_move(0, 0)
	t.ok(M.calm < 0.3 and not M.ripe(), "it goes to pieces when she walks about")
	var stood := 0
	for n in 1100:
		if M.ripe():
			break
		await t.physics_frame
		stood += 1
	t.ok(M.ripe(), "and comes to her when she stands still (%.0f s)" % (stood / 60.0))
	t.ok(Vector2(M.pos.x - P.pos.x, M.pos.z - P.pos.z).length() < 6.4, "within reach")
	_look_at(M.pos)
	await _ticks(6)
	I.sim_tap("interact")
	t.ok(await _until(func(): return A.busy or story.dialogue.active, 90), "she reaches for it")
	var box = g.sys("ui").screens.dialogue
	var lines := 0
	for n in 8:
		for k in 90:
			if box.cur != null or not story.dialogue.active:
				break
			await t.frames(1)
		if box.cur == null:
			break
		lines += 1
		await _ticks(10)
		box._complete()
		box._finish(-1)
		await t.frames(4)
	t.eq(lines, 4, "four thoughts")
	var card = g.sys("ui").screens.ceremony
	for n in 120:
		if card.L != null:
			break
		await t.frames(1)
	if card.L != null:
		card._finish_reveal(card.L)
	await t.frames(10)
	t.ok(A.knows("moon") and A.state().moon.at == "tarn", "the moon is hers")
	t.ok(await _until(func(): return M.root == null, 60), "and the tarn is empty")


# ---- the gathered light ---------------------------------------------------------------------------------------------------

func _seals() -> void:
	var T = g.sys("trials")
	var site: Dictionary = T.pages.sites[2]
	_not_hers("kinkan")
	_hers("kinkan", str(site.def.id))
	var K = _spot("seals")
	K._site = ""
	t.ok(K.wanted() and K.at.distance_to(site.center) < 0.1, "the seals stand round the stone that taught it")
	await _go(site.center.x + 3.0, site.center.z + 3.0, 0.8)
	t.ok(await _until(func(): return K.root != null, 60), "seven seals of ink")
	S.gauge = 0.0
	t.ok(await _until(func(): return K.there.min() > 0.9, 300), "they draw themselves, one after another")
	t.ok(S.gauge > 0.2, "inside the ring her light gathers by itself (%.2f)" % S.gauge)
	# one alone
	var E = g.sys("elements")
	E.apply("wind", K._nodes[0].position, 0.6, 1.0, {"source": "player", "team": "player", "damage": 5, "spell": "wind", "kind": "spell"})
	await _ticks(3)
	t.ok(K.there[0] < 0.1 and K.there[3] > 0.9, "one struck alone goes out")
	t.ok(await _until(func(): return K.there[0] > 0.9, 200), "and is drawn again by the other six")
	t.ok(not A.spot_done("seals"), "so that will not do")
	S.gauge = 1.0
	P.teleport(site.center + Vector3(0.0, 0.3, 4.5), true)
	_look(PI, -0.30)
	await _ticks(20)
	var dust := _dust()
	S._cd.clear()
	I.sim_tap("ultimate")
	var least := 1.0
	for n in 300:
		if A.spot_done("seals"):
			break
		await t.physics_frame
		least = minf(least, S.gauge)
	t.ok(A.spot_done("seals"), "the pillar strikes all seven")
	t.ok(least < 0.05, "and takes the whole gauge (%.2f)" % least)
	t.eq(_dust() - dust, DUST, "for thirty stardust")
	t.ok(await _until(func(): return P.control and S.arts.kinkans.is_empty(), 400), "then she has her hands back")
