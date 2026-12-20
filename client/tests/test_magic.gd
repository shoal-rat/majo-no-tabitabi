extends RefCounted
## systems/elements + systems/spells (+ the magic facade): every element casts small and big, the reactions fire from
## the right pairs, ground fire spreads and is put out, fields turn and fade on the web's clocks, the fusions take,
## clashes resolve, her cast rules hold (mana, cooldown, gauge). Time runs by calling the systems' _process directly.

var g
var E
var S
var events: Array = []


func _ev(name: String) -> Callable:
	return func(p): events.append([name, p])


func _seen(name: String, key := "", val = null) -> bool:
	for e in events:
		if e[0] != name:
			continue
		if key == "" or (e[1] is Dictionary and e[1].get(key) == val):
			return true
	return false


func _run_for(sec: float, step := 0.05) -> void:
	var n := int(ceil(sec / step))
	for i in n:
		E._process(step)
		S.entities.update(step, true)
		S._process(step)


## put her near the test spot (forms clamp their reach to her position)
func _stand(p: Vector3) -> void:
	var P = g.sys("player")
	if P:
		P.set_pos(_ground(p.x, p.z) + Vector3(0, 0.05, 0))


func _ground(x: float, z: float) -> Vector3:
	var W = g.sys("world")
	return Vector3(x, W.height_at(x, z), z)


func run(t) -> void:
	await t.boot()
	g = t.root.get_node("G")
	E = g.sys("elements")
	S = g.sys("spells")
	t.ok(E != null, "elements system registered")
	t.ok(S != null, "spells system registered")
	t.ok(g.sys("magic") != null, "magic facade registered")
	if E == null or S == null:
		return
	for n in ["element:applied", "element:reaction", "element:combo", "spell:cast", "spell:clash", "spell:meteor", "field:added"]:
		g.on(n, _ev(n))
	# a quiet dry spot near home, away from her
	var W = g.sys("world")
	var home: Vector3 = W.anchor("home")
	var base := Vector3.INF
	for i in range(3, 40):
		for j in 8:
			var a := j * TAU / 8.0
			var x := home.x + cos(a) * i * 4.0
			var z := home.z + sin(a) * i * 4.0
			if E.can_burn_at(Vector3(x, 0, z)) and W.water_level_at(x, z) == -INF:
				base = _ground(x, z)
				break
		if base != Vector3.INF:
			break
	t.ok(base != Vector3.INF, "found burnable ground near home")
	if base == Vector3.INF:
		return
	await _reactions(t, base + Vector3(30, 0, 0))
	await _ground_fire(t, base)
	await _fields(t, base + Vector3(-30, 0, 0))
	await _casts(t, base)
	await _fusions(t, base + Vector3(0, 0, 40))
	await _clash_and_rules(t, base)
	await _craters(t, base + Vector3(0, 0, -40))
	S.clear()
	E.clear()


# ---------------------------------------------------------------------------------------------------------------------
func _prop(at: Vector3, material := "wood", o: Dictionary = {}):
	var oo := {"kind": "prop", "material": material, "pos": _ground(at.x, at.z), "radius": 0.6, "height": 1.6, "center": false, "team": "neutral"}
	oo.merge(o, true)
	return E.register(oo)


func _reacted(type: String) -> bool:
	return _seen("element:reaction", "type", type)


func _reactions(t, at: Vector3) -> void:
	var info := {"team": "player", "source": "player", "damage": 0, "no_ground": true}
	# fire on wood → it catches; water → out
	var r = _prop(at)
	# web catch chance = flammable × (.6 + .6 × power): wood .8 at power 1 is 96 %, at power 2 certain
	E.apply("fire", r.pos + Vector3(0, 0.8, 0), 1.5, 2.0, info)
	t.ok(E.st(r, "burning") > 0.0 and _reacted("ignite"), "fire ignites a wooden prop")
	events.clear()
	var big = _prop(at + Vector3(0, 0, 4), "wood", {"radius": 1.0, "height": 2.4})
	E.ignite(big, 1.0, info)
	E.apply("wind", big.pos + Vector3(0, 0.8, 0), 2.0, 1.0, info.merged({"dir": Vector3(1, 0, 0)}))
	t.ok(_reacted("fan"), "wind fans a big burning prop")
	E.unregister(big)
	events.clear()
	E.apply("water", r.pos + Vector3(0, 0.8, 0), 1.5, 1.0, info)
	t.ok(E.st(r, "burning") == 0.0 and _reacted("steam"), "water puts it out (steam)")
	t.ok(E.st(r, "wet") > 0.0, "and soaks it")
	# wet + ice → frozen; frozen + fire → melt; frozen + heavy earth → shatter
	events.clear()
	E.apply("ice", r.pos + Vector3(0, 0.8, 0), 1.5, 1.0, info)
	t.ok(E.st(r, "frozen") > 0.0 and _reacted("freeze"), "ice freezes a wet prop")
	events.clear()
	E.apply("fire", r.pos + Vector3(0, 0.8, 0), 1.5, 1.0, info)
	t.ok(E.st(r, "frozen") == 0.0 and _reacted("melt"), "fire melts the ice")
	E.soak(r, 12.0)
	E.apply("ice", r.pos + Vector3(0, 0.8, 0), 1.5, 1.0, info)
	events.clear()
	E.apply("earth", r.pos + Vector3(0, 0.8, 0), 1.5, 2.0, info.merged({"heavy": true}))
	t.ok(_reacted("shatter"), "a heavy earth blow shatters the frozen prop")
	# wet + thunder → conduct; wet + earth → mire
	var s = _prop(at + Vector3(4, 0, 0), "metal")
	E.soak(s, 12.0)
	events.clear()
	E.apply("thunder", s.pos + Vector3(0, 0.8, 0), 1.5, 1.0, info)
	t.ok(_reacted("conduct") or _reacted("split"), "thunder runs through a wet prop")
	var m = _prop(at + Vector3(-4, 0, 0), "flesh", {"kind": "creature", "living": true, "team": "enemy"})
	E.soak(m, 12.0)
	events.clear()
	E.apply("earth", m.pos + Vector3(0, 0.8, 0), 1.5, 1.0, info)
	t.ok(E.st(m, "muddy") > 0.0 or _reacted("mire"), "earth on a wet creature turns it muddy")
	# sun on a frozen thing → thaw
	E.soak(m, 12.0)
	E.freeze(m)
	events.clear()
	E.apply("sun", m.pos + Vector3(0, 0.8, 0), 1.5, 2.0, info)
	t.ok(E.st(m, "frozen") == 0.0 and _reacted("thaw"), "strong sun thaws a frozen creature (−3 s per power)")
	for q in [r, s, m]:
		E.unregister(q)
	await t.frames(1)


func _ground_fire(t, at: Vector3) -> void:
	E.extinguish_ground(at, 40.0)
	var n0: int = E.ignite_ground(at, 1.2, 1.0)
	t.ok(n0 > 0 and E.burning_at(at), "ground fire catches on grass (%d cells)" % n0)
	var c0: int = E.fire_count
	_run_for(3.0, 0.1)
	t.ok(E.fire_count > c0, "ground fire spreads (%d → %d cells in 3 s)" % [c0, E.fire_count])
	# drawn as the web's tongues: a middle one per cell (layer 1), a front one near the camera (layer 2), a back one per
	# hot 6 m patch (layer 0); seen from 8 m
	var gf = E.fire
	var cam = g.camera
	var cam0: Vector3 = cam.global_position if cam is Node3D and cam.is_inside_tree() else Vector3.ZERO
	if cam is Node3D and cam.is_inside_tree():
		cam.global_position = at + Vector3(0, 3, 8)
	gf._style()
	var lay := {}
	if gf._flames != null:
		for i in gf._flames._last.size():
			if gf._flames._last[i].w > 0.001:
				lay[int(gf._flames._last2[i].x)] = true
	t.ok(lay.has(0) and lay.has(1) and lay.has(2), "ground fire draws back, middle and front tongues (%s)" % str(lay.keys()))
	t.ok(gf._glow_n > 0 and gf._smoke_n > 0 and gf._ember_n > 0,
		"hot patches pool firelight and loop smoke and embers (web emitGround: %d glows, %d smoke, %d embers)" % [gf._glow_n, gf._smoke_n, gf._ember_n])
	gf._pick_lights()
	var lit := 0
	for w in gf._lt_w:
		lit += 1 if w > 0.0 else 0
	t.ok(gf._lights.size() == 4 and lit > 0, "fire lights stand over the nearest hot patches (web pickLights: %d of 4)" % lit)
	if cam is Node3D and cam.is_inside_tree():
		cam.global_position = cam0
	t.ok(E.nearest_burning(at, 14.0) != null, "audio sees the fire (nearest_burning)")
	if gf.count > 0:
		_check_burning_floor(t, gf, gf.cells.values()[0])
	var out: int = E.extinguish_ground(at, 40.0)
	t.ok(out > 0 and E.fire_count == 0, "water puts the ground fire out (%d cells)" % out)
	_run_for(1.5, 0.1)
	t.ok(gf._lights.is_empty(), "the fire lights fade out and are given back once the fire is out")
	E.wet_ground(at, 6.0)
	t.eq(E.ignite_ground(at, 1.2, 1.0), 0, "wet ground does not catch")
	await t.frames(1)


func _check_burning_floor(t, gf, c: Dictionary) -> void:
	var world = g.sys("world")
	var ix := floori((c.x + world.HALF) / world.STEP) - 1
	var iz := floori((c.z + world.HALF) / world.STEP) - 1
	var base: PackedFloat32Array = world.deform_read(ix,iz,4,4)
	var crest := base.duplicate()
	for j in crest.size():
		crest[j] += 1.46
	var meta := {"kind":"restore", "x":c.x,"z":c.z,"r":3.0,"amount":0.0}
	var prev := Vector2(c.ay,c.by)
	var near_key: int = gf.key(c.ix - 2, c.iz)
	var far_key: int = gf.key(c.ix + 30, c.iz)
	gf.ok[near_key] = 0
	gf.ok[far_key] = 1
	world.deform_write(ix,iz,4,4,crest,meta)
	t.ok(Vector2(c.ay,c.by).is_equal_approx(prev + Vector2.ONE * 1.46), "both burning tufts follow a rising floor")
	t.ok(not gf.ok.has(near_key) and gf.ok.has(far_key), "local edits include neighbouring slope samples only")
	world.deform_write(ix,iz,4,4,base,meta)
	t.ok(Vector2(c.ay,c.by).is_equal_approx(prev), "a rewound ledge carries both tufts back down")
	gf.invalidate(-world.HALF,world.HALF,-world.HALF,world.HALF)
	t.ok(gf.ok.is_empty() and gf.cells.has(c.k), "reset clears the sparse cache while retaining active fire")


func _fields(t, at: Vector3) -> void:
	var p := _ground(at.x, at.z)
	var f = E.add_field("puddle", p, 3.0, {"team": "player"})
	t.ok(f is Dictionary and not f.is_empty() and E.field_at(p, "puddle").size() > 0, "a puddle field lies on the ground")
	E.apply("thunder", p + Vector3(0, 0.5, 0), 2.0, 1.0, {"team": "player", "damage": 0})
	t.ok(not E.field_at(p, "charged").is_empty(), "thunder charges the puddle")
	_run_for(7.0, 0.1)
	t.ok(E.field_at(p, "charged").is_empty(), "a charged puddle discharges within 6 s (web: back to a puddle)")
	_run_for(16.0, 0.2)
	t.ok(E.field_at(p).is_empty(), "the puddle dries within its 15 s life")
	# steam from fire on a puddle
	E.add_field("puddle", p, 3.0, {"team": "player"})
	E.apply("fire", p + Vector3(0, 0.5, 0), 2.0, 1.0, {"team": "player", "damage": 0})
	t.ok(not E.field_at(p, "steam").is_empty(), "fire on a puddle raises steam")
	_run_for(9.0, 0.2)
	t.ok(E.field_at(p, "steam").is_empty(), "the steam clears within its 7.5 s")
	await t.frames(1)


func _casts(t, at: Vector3) -> void:
	S.learn_all()
	var prior := events.size()
	for key in ["origin","dir","point"]:
		var o := {}
		o[key] = Vector3.INF
		t.ok(S.cast("wind","small",o).get("failed",false),"reject stale "+key)
	t.eq(events.size(),prior,"bad aim reaches no world or spell listeners")
	t.eq(S.level("fire"), 2, "learn_all: fire at level 2")
	t.ok(S.knows("kinkan") and S.knows("guard") and S.knows("shikigami"), "learn_all: every art")
	_stand(at + Vector3(0, 0, -12))
	# her spells start at her right hand bone (web S.handPos), not a fixed offset in front of her
	# (her model follows a smoothed position: wait until it has caught up with the teleport)
	var P = g.sys("player")
	for i in 120:
		await t.frames(1)
		if P == null or P.actor == null or P.actor.global_position.distance_to(P.pos) < 0.5:
			break
	var hb = P.actor.bone_pos("handR") if P and P.actor else null
	t.ok(hb is Vector3 and hb.distance_to(P.pos) < 1.6, "the right hand bone is near her")
	if hb is Vector3:
		t.ok(S.hand_pos().distance_to(hb) < 0.001, "hand_pos is the right hand bone")
	var origin := at + Vector3(0, 1.5, -12)
	var point := at
	var dir := (point - origin).normalized()
	for id in ["charm", "fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon"]:
		for form in ["small", "big"]:
			if form == "big" and id == "charm":
				continue
			events.clear()
			var h: Dictionary = S.cast(id, form, {"caster": "player", "team": "player", "origin": origin, "dir": dir, "point": point, "target": null})
			t.ok(_seen("spell:cast", "spell", id), "%s %s casts (spell:cast)" % [id, form])
			if id == "moon" and form == "small":
				t.ok(h.get("failed", false) or h.has("grabbed"), "moon small grabs or reports nothing to grab")
			_run_for(2.5, 0.05)
			if id == "sun" and form == "big" and h.has("stop"):
				h.stop.call()
				h.stop.call()
				t.ok(not h.alive, "a second stop on a retired beam is harmless")
			if id == "earth" and form == "small":
				# the handle, not the live list: a stray strike or the tornado may crumble it within the 2.5 s
				t.ok(h.get("pillar") != null, "earth small raised a pillar")
			if id == "moon" and form == "big":
				t.ok(S.time_bubbles.size() >= 1, "moon big opened a time bubble")
			if id == "ice" and form == "big":
				t.ok(S.entities.daises.size() >= 1, "ice big raised a dais")
			if id == "wind" and form == "big":
				t.ok(S.fusions.tornadoes.size() >= 1, "wind big raised a tornado")
			if id == "sun" and form == "small":
				t.ok(S.entities.ents.any(func(e): return e.kind == "lightorb"), "sun small left a light orb")
	_run_for(10.0, 0.1)
	t.eq(S.proj.count, 0, "every projectile landed or expired")
	await t.frames(1)


func _fusions(t, at: Vector3) -> void:
	var p := _ground(at.x, at.z)
	_stand(p + Vector3(0, 0, -14))
	var origin := p + Vector3(0, 1.5, -14)
	events.clear()
	var tw: Dictionary = S.cast("wind", "big", {"caster": "player", "team": "player", "origin": origin, "dir": Vector3(0, 0, 1), "point": p})
	t.ok(tw.has("tornado") and S.fusions.tornadoes.size() == 1, "wind big raises a tornado")
	_run_for(0.8, 0.05)
	E.apply("fire", p + Vector3(0, 3, 0), 2.0, 1.0, {"team": "player", "source": "player", "damage": 0})
	t.ok(S.fusions.tornadoes.size() == 1 and S.fusions.tornadoes[0].el == "fire", "her fire into her tornado makes a fire whirl")
	t.ok(_seen("element:combo", "id", "firewhirl"), "firewhirl combo")
	E.apply("water", p + Vector3(0, 3, 0), 2.0, 1.0, {"team": "player", "source": "player", "damage": 0})
	t.ok(S.fusions.tornadoes[0].el == "water" and _seen("element:combo", "id", "steamcloud"), "water into the fire whirl: steam, then a waterspout")
	S.entities.stop_tornado(S.fusions.tornadoes[0].ent)
	_run_for(2.0, 0.1)
	t.eq(S.fusions.tornadoes.size(), 0, "the tornado ends")
	# rain + thunder = thunderstorm
	events.clear()
	var rain_cast: Dictionary = S.cast("water", "big", {"caster": "player", "team": "player", "origin": origin, "dir": Vector3(0, 0, 1), "point": p})
	var stop_rain: Callable = rain_cast.stop
	_run_for(1.0, 0.05)
	t.ok(S.fusions.rains.size() == 1, "water big gathers a rain cloud")
	E.apply("thunder", p + Vector3(0, 1, 0), 2.0, 1.0, {"team": "player", "source": "player", "damage": 0})
	t.ok(S.fusions.rains.size() == 1 and S.fusions.rains[0].el == "thunder" and _seen("element:combo", "id", "thunderstorm"), "thunder into her rain: a thunderstorm")
	_run_for(2.0, 0.1)
	t.ok(_seen("element:applied", "element", "thunder"), "the storm strikes")
	stop_rain.call()
	t.ok(rain_cast.zone is Dictionary and rain_cast.zone.t == rain_cast.zone.duration, "stop kept at cast time ends the delayed rain")
	# Expiry in combat and explicit stops must also retire the cast handle.
	var beam: Dictionary = S.cast("sun", "big", {"caster": "player", "team": "player", "dir": Vector3.RIGHT})
	var stop: Callable = beam.stop
	if not beam.local:
		g.sys("combat").beam_stop(beam.combat)
		_run_for(0.1)
		t.ok(not beam.alive and S.stats().beams == 0, "an expired beam retires its issuing handle")
	else:
		stop.call()
	var fresh: Dictionary = S.cast("sun", "big", {"caster": "player", "team": "player", "dir": Vector3.RIGHT})
	stop.call()
	t.ok(fresh.alive, "an old callback cannot cancel a later channel")
	S.clear()
	t.ok(not fresh.alive and S.stats().beams == 0, "clearing a live spell cuts the beam even outside input")
	# pillar + her thunder = lightning rod
	var q := _ground(p.x + 20, p.z)
	S.cast("earth", "small", {"caster": "player", "team": "player", "origin": q + Vector3(0, 1.5, -10), "dir": Vector3(0, 0, 1), "point": q})
	_run_for(0.6, 0.05)
	var pl: Dictionary = S.entities.pillars[-1] if not S.entities.pillars.is_empty() else {}
	t.ok(not pl.is_empty(), "earth small raises a pillar")
	if not pl.is_empty():
		E.apply("thunder", Vector3(q.x, S.entities.pillar_top(pl) - 1.0, q.z), 1.5, 1.0, {"team": "player", "source": "player", "damage": 0})
		t.ok(pl.rod > 0.0 and _seen("element:combo", "id", "lightningrod"), "her thunder on her pillar: a lightning rod")
	# dais + her fire = steamblast
	var d := _ground(p.x - 20, p.z)
	S.cast("ice", "big", {"caster": "player", "team": "player", "origin": d + Vector3(0, 1.5, -10), "dir": Vector3(0, 0, 1), "point": d})
	_run_for(0.9, 0.05)
	t.ok(S.entities.daises.size() >= 1, "ice big raises a dais")
	if not S.entities.daises.is_empty():
		var da: Dictionary = S.entities.daises[-1]
		E.apply("fire", Vector3(d.x, da.gy + 1.0, d.z), 2.0, 1.0, {"team": "player", "source": "player", "damage": 0})
		t.ok(_seen("element:combo", "id", "steamblast"), "her fire on her dais: a steamblast")
	S.clear()
	t.ok(S.entities._structures.is_empty(), "clearing removes every structure binding")
	await t.frames(1)


func _clash_and_rules(t, at: Vector3) -> void:
	var p := at + Vector3(0, 40, 0)   # open air: no house or tree in the way
	events.clear()
	S.shoot({"el": "fire", "origin": p + Vector3(-6, 0, 0), "vel": Vector3(20, 0, 0), "team": "player", "owner": "player", "life": 2.0})
	S.shoot({"el": "water", "origin": p + Vector3(6, 0, 0), "vel": Vector3(-20, 0, 0), "team": "enemy", "life": 2.0})
	_run_for(0.6, 0.02)
	t.ok(_seen("spell:clash", "result", "steam"), "fire meets water mid-air: steam")
	events.clear()
	var big = S.shoot({"el": "fire", "origin": p + Vector3(-6, 0, 2), "vel": Vector3(20, 0, 0), "team": "player", "power": 3.0, "life": 2.0})
	S.shoot({"el": "wind", "origin": p + Vector3(6, 0, 2), "vel": Vector3(-20, 0, 0), "team": "enemy", "power": 1.0, "life": 2.0})
	_run_for(0.6, 0.02)
	t.ok(_seen("spell:clash", "result", "a") or _seen("spell:clash", "result", "b"), "a heavier shot wins a clash")
	S.clear()
	# her cast rules
	var P = g.sys("player")
	P.mana = 100.0
	S._cd.clear()
	var h = S.try_cast("fire", "small", true)
	t.ok(h != null, "try_cast fire small")
	t.ok(absf(P.mana - 88.0) < 0.01, "fire small costs 12 mana (mana %.1f)" % P.mana)
	t.ok(S.cooldown("fire", "small") > 0.3, "fire small cools down .42 s")
	t.ok(S.try_cast("fire", "small", true) == null, "no recast during the cooldown")
	S.gauge = 0.0
	t.ok(S.try_cast("kinkan", "small", true) == null, "kinkan needs a full gauge")
	events.clear()
	g.emit("element:combo", {"id": "x", "team": "player", "big": true})
	t.ok(absf(S.gauge - 0.06) < 1e-4, "a big combo of hers fills the gauge by .06")
	S.clear()
	await t.frames(1)


func _craters(t, at: Vector3) -> void:
	if E.destruction == null:
		t.ok(false, "destruction (craters) present")
		return
	var W = g.sys("world")
	# home is a story place (no digging): take the dig test's meadow spot
	var spot: Vector3 = load("res://tests/test_magic_dig.gd").find_spot(W, E.destruction)
	t.ok(spot.is_finite(), "a diggable meadow near home")
	if not spot.is_finite():
		return
	at = spot
	_stand(at + Vector3(0, 0, -20))
	var h0: float = W.height_at(at.x, at.z)
	events.clear()
	S.cast("earth", "big", {"caster": "player", "team": "player", "origin": at + Vector3(0, 1.5, -20), "dir": Vector3(0, 0, 1), "point": _ground(at.x, at.z)})
	_run_for(1.6, 0.05)
	t.ok(_seen("spell:meteor"), "the meteor lands")
	var h1: float = W.height_at(at.x, at.z)
	t.ok(h0 - h1 > 2.0, "the meteor digs a crater (%.2f m deep)" % (h0 - h1))
	# the save system's write collects the craters; a loaded journey gets them back, a new one starts unscarred
	var st := {}
	G.emit("save:collect", st)
	t.ok(st.get("magicTerrain") is Dictionary and not (st.magicTerrain.get("stamps", []) as Array).is_empty(), "save:collect stores the crater")
	E.load_state({})
	await t.frames(2)
	t.ok(absf(W.height_at(at.x, at.z) - h0) < 0.3, "an empty terrain state fills it")
	E.load_state(st.magicTerrain)
	await t.frames(2)
	t.ok(h0 - W.height_at(at.x, at.z) > 2.0, "the saved terrain digs it again")
	E.uncarve(at.x, at.z, 12.0, 0.0)   # k = what stays of the carving: 0 = all gone
	await t.frames(2)
	t.ok(absf(W.height_at(at.x, at.z) - h0) < 0.3, "uncarve fills it back (%.2f m off)" % absf(W.height_at(at.x, at.z) - h0))
