extends "res://tools/audit/play/lab.gd"
## Fights that go wrong:
##   all      every kind of foe against every element, small and big, the charm, the birds, the gathered light: no error,
##            something of it hurts it, and in the end it can be beaten (or runs, or gives up)
##   place    every kind of foe set down in a wall, on a roof, over a cliff, in deep water: it does not stay in there
##   flee     she runs from three camps at once and comes back: they let go, the fight's music ends, then they fight again

const ELEMENTS := ["fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon"]

var SP


func sweep() -> void:
	SP = g.sys("spells")
	await rich()
	C.camps_enabled = false
	if picked("all"):
		await _all()
	if picked("place"):
		await _places()
	if picked("flee"):
		await _flee()


func _kinds() -> Array:
	return Array(C.TYPES.keys()).filter(func(k): return not opts.has("type") or k in str(opts.type).split(","))


func _errors(who: String) -> void:
	for e in faults.take():
		found("%s: %s" % [who, e])


func _meet(kind: String, at: Vector3, o := {}):
	o.merge({"persistent": true, "no_appear": true})
	var e = C.spawn(kind, at, o)
	if e:
		e.aggro = true
		e.home = e.pos
	return e


func _heal() -> void:
	P.hp = P.max_hp
	P.mana = P.max_mana


func _all() -> void:
	for kind in _kinds():
		await stand()
		var e = _meet(kind, P.pos + Vector3(0, 0, 6))
		if e == null:
			continue
		var lost := {}
		for id in ELEMENTS + ["charm", "shikigami", "kinkan"]:
			for form in (["small", "big"] if id in ELEMENTS else ["small"]):
				if e.dead or not e in C.enemies:
					e = _meet(kind, P.pos + Vector3(0, 0, 6))
				_heal()
				sv.state["gauge"] = 100.0
				var hp: float = e.hp
				var at: Vector3 = e.pos + Vector3.UP * e.height * 0.5
				SP.cast(id, form, {"caster": "player", "team": "player", "origin": P.pos + Vector3.UP * 1.3, "dir": (at - P.pos - Vector3.UP * 1.3).normalized(), "target": e})
				await ticks(36)
				if is_instance_valid(e) and e.hp < hp:
					lost[id + ("" if form == "small" else "+")] = roundi(hp - e.hp)
				_errors("%s ← %s %s" % [kind, id, form])
		if lost.is_empty():
			found("%s: nothing hurts it" % kind)
		# and down with it, with the plain shot held at it
		if e.dead or not e in C.enemies:
			e = _meet(kind, P.pos + Vector3(0, 0, 6))
		var sec := 0.0
		while sec < 60.0 and not e.dead and e in C.enemies:
			_heal()
			if P.pos.distance_to(e.pos) > 12.0:
				P.teleport(Vector3(e.pos.x, maxf(e.pos.y, W.height_at(e.pos.x, e.pos.z + 6)), e.pos.z + 6), true)
			var from: Vector3 = P.pos + Vector3.UP * 1.3
			var id: String = "charm" if fmod(sec, 3.0) < 2.0 else ELEMENTS[int(sec) % ELEMENTS.size()]
			SP.cast(id, "small", {"caster": "player", "team": "player", "origin": from, "dir": (e.pos + Vector3.UP * e.height * 0.5 - from).normalized(), "target": e})
			await ticks(20)
			sec += 1.0 / 3.0
		if sec >= 60.0:
			found("%s: still there after a minute (hp %.0f of %.0f, state %s)" % [kind, e.hp, e.max_hp, e.data.keys()])
		_errors("%s beaten" % kind)
		print("[fights] %-10s %5.1f s  %s" % [kind, sec, lost])
		C.clear()
		await wait(0.5)


func _places() -> void:
	var wall := Vector3(2061.0, 24.0, -26.3)               # the mother's kitchen wall from the outside
	var spots := {"wall": wall, "roof": Vector3(2061.0, 40.0, -26.3), "deep": Vector3(2446.0, 0.0, -290.0), "gate": Vector3(-2157.0, 30.1, -463.0),
		"roofs": Vector3(-2147.0, 80.0, -535.0), "cliff": _cliff()}
	for name in spots:
		var at: Vector3 = spots[name]
		var near := at + Vector3(7, 0, 0)
		await stand(Vector3(near.x, maxf(at.y, W.height_at(near.x, near.z)) if name != "deep" else 0.6, near.z))
		await ticks(30)
		for kind in _kinds():
			var e = _meet(kind, at, {"snap": name in ["roof", "roofs", "cliff", "gate"]})
			if e == null:
				continue
			for i in 10:
				_heal()
				await ticks(60)
				if e.dead or not e in C.enemies:
					break
			if e in C.enemies and not e.dead:
				var land: float = W.height_at(e.pos.x, e.pos.z)
				var low: float = land if name != "deep" else W.water_level_at(e.pos.x, e.pos.z) - 1.2
				if not e.pos.is_finite() or e.pos.y < low - 0.8 and not e.hidden:
					found("%s at the %s: it is under the ground (%s, land %.1f)" % [kind, name, e.pos, land])
				elif not e.fly and not e.hidden and e.grounded and e.pos.y > C.ground_at(e.pos.x, e.pos.z, e.pos.y + 0.6) + 0.6:
					found("%s at the %s: it stands %.1f m over the ground" % [kind, name, e.pos.y - C.ground_at(e.pos.x, e.pos.z, e.pos.y + 0.6)])
				elif C.solid_fraction(e.pos + Vector3.UP * (e.height * 0.5 + 6.0), Vector3.DOWN * 5.5) < 1.0 and C.solid_fraction(e.pos + Vector3.UP * e.height * 0.5, Vector3.UP * 2.0) <= 0.01:
					found("%s at the %s: it stands in something (%s)" % [kind, name, e.pos])
			_errors("%s at the %s" % [kind, name])
			C.clear()
		print("[fights] %s done" % name)


## The top of the steepest slope round the cape.
func _cliff() -> Vector3:
	var best := MEADOW
	var steep := 0.0
	for i in 400:
		var x := 2300.0 + (i % 20) * 14.0
		var z := -200.0 + (i / 20) * 14.0
		var d: float = W.height_at(x, z) - W.height_at(x + 5.0, z)
		if d > steep:
			steep = d
			best = Vector3(x, W.height_at(x, z), z)
	return best


func _music() -> String:
	var A = g.sys("audio")
	return str(A.director.current) if "director" in A else ""


func _flee() -> void:
	await stand()
	var foes := []
	for i in 3:
		for k in ["wolf", "ember", "page", "lancer"]:
			if C.TYPES.has(k):
				var at: Vector3 = P.pos + Vector3(14, 0, 0).rotated(Vector3.UP, i * TAU / 3.0 + rng.randf() * 0.5)
				var e = C.spawn(k, at, {"no_appear": true})
				e.aggro = true
				foes.append(e)
	for i in 8:
		_heal()
		key("Mouse0", i % 2 == 0)
		await ticks(60)
	key("Mouse0", false)
	print("[fights] fighting: in_combat %s, music %s, foes %d" % [C.in_combat, _music(), C.enemies.size()])
	if not C.in_combat:
		found("flee: three camps at once and no fight")
	P.mount_broom()
	key("KeyW", true)
	key("ShiftLeft", true)
	key("Space", true)
	for i in 12:
		_heal()
		await ticks(60)
	keys_up()
	await wait(12.0)
	print("[fights] away: in_combat %s, music %s, foes %d, aggro %d" % [C.in_combat, _music(), C.enemies.size(), C.enemies.filter(func(e): return e.aggro).size()])
	if C.in_combat:
		found("flee: %.0f m away the fight goes on (%s)" % [P.pos.distance_to(MEADOW), C.enemies.filter(func(e): return e.aggro).map(func(e): return "%s %.0f m" % [e.type, e.pos.distance_to(P.pos)])])
	if _music() in ["battle", "fight", "boss", "elite", "duel"]:
		found("flee: the fight's music stays (%s)" % _music())
	await stand()
	for i in 6:
		_heal()
		await ticks(60)
	print("[fights] back: in_combat %s, foes %d" % [C.in_combat, C.enemies.size()])
	C.clear()
	await wait(12.0)
	if C.in_combat or _music() in ["battle", "fight", "boss", "elite", "duel"]:
		found("after the last foe: in_combat %s, music %s" % [C.in_combat, _music()])
	_errors("flee")
