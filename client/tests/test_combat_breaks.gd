extends RefCounted
## Fights that are broken off (systems/combat/tricks.gd, named.gd, guardian_moves.gd): every move of the wild foes, the five
## named and the six guardians is cut short four ways: whoever does it is gone, a scene begins, the journey is loaded again,
## she falls. Afterwards nothing of it is left: no wall, no thread, nobody under the ground, no spell missing. And under an
## open menu it stands still: its clock stops, nothing strikes her, and it goes on when she closes the book.

const Own := preload("res://systems/combat/guardian_moves.gd")
const WILD := {"wall": [["paper", -2, 9], ["paper", 0, 9.6], ["paper", 2, 9]], "sling": [["blob", 0, 10]], "howl": [["wolf", -3, 10], ["wolf", 3, 10]],
	"dust": [["moth", 4, 9], ["blob", 0, 9]], "lend": [["wisp", 5, 10], ["wolf", 0, 10]], "brace": [["golem", 0, 11], ["caster", 4, 14]],
	"link": [["caster", 4, 14], ["blob", 0, 9]], "hook": [["raider", 0, 14]], "fence": [["froststag", 0, 11]], "burrow": [["embersnake", 0, 12]]}
const TRACES := ["part", "dusted", "linked", "slabs", "light", "taken"]

var t
var g
var C
var P
var S
var E
var GD
var sv
var base := Vector3.ZERO
var blows := 0        # what struck her; a fire she already carries burns out by itself


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	S = g.sys("spells")
	E = g.sys("elements")
	sv = g.sys("save")
	GD = C.guardians
	var before := [g.mode, C.camps_enabled, C.story_calm, g.params.has("god"), P.pos, S.selected]
	var fn := func(ev): blows += 0 if ev.dot else 1
	g.on("player:damaged", fn)
	g.mode = "play"
	C.camps_enabled = false
	C.story_calm = false
	g.params["god"] = true
	g.params["nohitstop"] = true
	S.learn_all()
	base = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)      # open grass
	var W = g.sys("world")
	P.teleport(base)
	await W.settle(base)
	await _ticks(4)
	var moves: Array = WILD.keys() + CombatTricks.named.keys() + Own.COL.keys()
	for id: String in moves:
		for way in ["gone", "scene", "load", "fall", "menu"]:
			await _broken(id, way)
	await _fresh()
	g.off("player:damaged", fn)
	g.mode = before[0]
	C.camps_enabled = before[1]
	C.story_calm = before[2]
	if not before[3]:
		g.params.erase("god")
	g.params.erase("nohitstop")
	P.teleport(before[4])
	await W.settle(before[4])


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _secs(s: float) -> void:
	var until: float = C.time + s
	while C.time < until:
		await t.physics_frame


func _fresh() -> void:
	C.story_calm = false
	C.clear()
	E.clear()
	P.teleport(base)
	P.vel = Vector3.ZERO
	P.yaw = 0.0
	P.guarding = false
	P.hp = P.max_hp
	P.iframes = 0.0
	P.invuln = 0.0
	await _ticks(3)


func _hush(e: Foe) -> void:
	for k in ["trick_t", "own_t", "cd", "big_cd", "swoop_cd"]:
		e.data[k] = 999.0
	e.cd = 999.0


## Set the scene and start the move: whoever does it, or null when it would not begin.
func _begin(id: String) -> Foe:
	await _fresh()
	if WILD.has(id):
		var first: Foe = null
		for q in WILD[id]:
			var at := base + Vector3(q[1], 0, q[2])
			at.y = C.land_at(at.x, at.z)
			var e: Foe = C.spawn(q[0], at, {"aggro": true, "yaw": PI})
			_hush(e)
			if first == null:
				first = e
		await _ticks(2)
		return first if CombatTricks.start(first, id) else null
	if Own.COL.has(id):
		var e: Foe = GD.wake(id, Vector3(base.x, NAN, base.z + 10.0))
		var s: Dictionary = GD._sites[id]
		_hush(e)
		s.moves.merge({"own_t": 999.0, "volley_t": 999.0, "beamed": true, "beamed2": true}, true)
		e.pos = Vector3(base.x, C.land_at(base.x, base.z + 10.0) + (e.hover if e.fly else 0.0), base.z + 10.0)
		await _ticks(2)
		return e if Own.start(s, e) else null
	for row in C.encounters.elites:
		if row.id != id:
			continue
		var gr: Dictionary = row.duplicate(true)
		gr.x = base.x
		gr.z = base.z + 9.0
		gr.erase("escorts")
		gr["alive"] = []
		C.encounters.spawn_elite(gr)
		var e: Foe = gr.alive[0]
		e.pos = Vector3(gr.x, C.land_at(gr.x, gr.z) + (e.hover if e.fly else 0.0), gr.z)
		e.yaw = PI
		e.aggro = true
		_hush(e)
		await _ticks(2)
		# the moss grows by itself
		return e if id == "mossback" or CombatNamed.start(e) else null
	return null


func _broken(id: String, way: String) -> void:
	S.select("fire")
	var e: Foe = await _begin(id)
	var what := "%s, %s: " % [id, way]
	t.ok(e != null, what + "it begins")
	if e == null:
		return
	await _secs(1.5)
	match way:
		"gone":
			C.despawn(e)
			await _secs(9.5 if id in ["fence", "wall"] else 6.0)       # what others hold up, or what stands by itself, has its time
		"scene":
			P.hp = P.max_hp
			g.params.erase("god")
			C.story_calm = true
			blows = 0
			await _secs(5.0)
			t.ok(blows == 0, what + "nothing strikes her while people talk (%d)" % blows)
			g.params["god"] = true
			C.story_calm = false
		"menu":
			var h: Dictionary = CombatTricks.live.back() if not CombatTricks.live.is_empty() else {}
			var was: float = h.get("t", 0.0)
			P.hp = P.max_hp
			g.params.erase("god")
			g.mode = "menu"
			blows = 0
			await _ticks(240)
			t.ok(blows == 0, what + "nothing strikes her under an open menu (%d)" % blows)
			t.ok(h.is_empty() or CombatTricks.live.has(h) and h.t == was, what + "it waits for her")
			g.mode = "play"
			g.params["god"] = true
			C.clear()
		"load":
			var d: Dictionary = C.save_state()
			C.clear()
			C.load_state(d)
			await _ticks(2)
		"fall":
			g.params.erase("god")
			P.iframes = 0.0
			P.invuln = 0.0
			P.take_damage(9999.0, {"source": e, "from": e.pos})
			await _secs(1.0)
			t.ok(P.dead, what + "she is down")
			for i in 900:
				if not P.dead:
					break
				await t.physics_frame
			g.params["god"] = true
			await _ticks(3)
	var live := PackedStringArray()
	for h in CombatTricks.live:
		if h.kind != "moss" or not C.enemies.has(h.by):      # that one he wears as long as he lives
			live.append(h.kind)
	t.ok(live.is_empty(), what + "the move is over " + ", ".join(live))
	for o: Foe in C.enemies:
		if o.dead or o.dormant:
			continue
		var left := PackedStringArray()
		for k in TRACES:
			if o.data.has(k):
				left.append(k)
		if o.hidden:
			left.append("hidden")
		if o.sink != 0.0:
			left.append("sunk")
		t.ok(left.is_empty(), what + "%s is itself again %s" % [o.type, ", ".join(left)])
	t.ok(S.cooldown("fire") < 10.0, what + "her fire is hers")
	if P.dead:
		P.hp = P.max_hp
