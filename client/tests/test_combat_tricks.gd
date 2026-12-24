extends RefCounted
## What foes do for one another (systems/combat/tricks.gd), each trick played: it starts, it does what it says, and the
## answer to it works. Also the turns (two at arm's length, two from afar) and the warning of a blow from outside the picture.

var t
var g
var C
var P
var S
var E
var base := Vector3.ZERO
var cues: Array = []


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	S = g.sys("spells")
	E = g.sys("elements")
	var before := [g.mode, C.camps_enabled, C.story_calm, g.params.has("god"), P.pos]
	g.mode = "play"
	C.camps_enabled = false
	C.story_calm = false
	g.params["god"] = true
	g.params["nohitstop"] = true
	base = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)      # open grass
	var W = g.sys("world")
	P.teleport(base)
	await W.settle(base)
	await _ticks(4)
	for id in CombatTricks.roles:
		t.ok(C.TYPES.has(id) and CombatTricks.COL.has(CombatTricks.roles[id].trick), "every role is a real foe with a real trick: " + id)
		for k in ["combat.trick.", "combat.advice.", "combat.answer."]:
			t.ok(g._text.has(k + CombatTricks.roles[id].trick), "its texts are there: " + k + CombatTricks.roles[id].trick)
	await _wall()
	await _sling()
	await _howl()
	await _dust()
	await _lend()
	await _brace()
	await _link()
	await _hook()
	await _fence()
	await _burrow()
	await _turns()
	await _cue()
	_advice()
	await _fresh()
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


## An empty field, she stands in the middle and looks along +z.
func _fresh() -> void:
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


func _foe(type: String, x: float, z: float, o := {}) -> Foe:
	var at := base + Vector3(x, 0, z)
	at.y = C.land_at(at.x, at.z)
	var opts := {"aggro": true, "yaw": PI}
	opts.merge(o, true)
	var e: Foe = C.spawn(type, at, opts)
	e.data["trick_t"] = 99.0
	e.cd = 99.0
	for k in ["cd", "big_cd", "swoop_cd"]:
		if e.data.has(k):
			e.data[k] = 99.0
	return e


func _charm(from: Vector3, to: Vector3):
	return S.proj.spawn({"el": "sun", "shape": "charm", "pos": from, "vel": (to - from).normalized() * 30.0, "size": 0.2,
		"radius": 0.25, "team": "player", "owner": "player", "damage": 12.0, "spell": "charm", "life": 2.0,
		"impact": func(p, h):
			if h.reactor != null and h.reactor.foe != null:
				C.hit(h.reactor.foe, {"amount": 12.0, "element": "sun", "source": P, "kind": "charm"})
			return ""})


func _spell(el: String, at: Vector3, r := 1.6) -> void:
	E.apply(el, at, r, 1.0, {"team": "player", "source": "player", "damage": 0, "quiet": true})


# ---- the tricks --------------------------------------------------------------------------------------------------------

func _wall() -> void:
	await _fresh()
	var band := [_foe("paper", -2, 9), _foe("paper", 0, 9.6), _foe("paper", 2, 9)]
	t.ok(CombatTricks.start(band[0], "wall"), "three pages in a row make a wall")
	await _secs(0.9)
	var h := CombatTricks.find("wall")
	t.ok(not h.is_empty() and h.band.size() == 3, "all three hold it")
	var hp := 0.0
	for e in band:
		hp += e.hp
	for i in 6:
		_charm(P.pos + Vector3(-2.0 + i * 0.8, 1.2, 0.8), P.pos + Vector3(-2.0 + i * 0.8, 1.3, 10.0))
		await _ticks(5)
	await _secs(0.6)
	var left := 0.0
	for e in band:
		left += e.hp
	t.eq(left, hp, "light bolts do not get through")
	var on := 0
	for e in band:
		on += int(e.atk != null and not e.atk.fired)
	t.eq(on, 0, "who holds the wall does not strike")
	_spell("fire", h.wall.global_position + Vector3.UP * 1.3)
	await _ticks(2)
	t.ok(h.wall.ended(), "fire takes the whole wall")
	var open := 0
	for e in band:
		open += int(e.dead or (e.stun_t > 0.0 and e.exposed_t > 0.0 and e.hp < e.max_hp))
	t.eq(open, 3, "and the pages behind it burn and stand open")
	await _secs(1.4)
	t.ok(CombatTricks.find("wall").is_empty(), "nothing is left of it")
	# the wind
	await _fresh()
	band = [_foe("paper", -2, 9), _foe("paper", 0, 9.6), _foe("paper", 2, 9)]
	CombatTricks.start(band[1], "wall")
	await _secs(0.9)
	h = CombatTricks.find("wall")
	E.apply("wind", P.pos + Vector3(0, 1.2, 0.4), 14.0, 1.0, {"team": "player", "source": "player", "dir": Vector3(0, 0, 1), "half_angle": 0.5, "damage": 0})
	await _ticks(2)
	t.ok(h.wall.ended(), "a gust scatters it")
	# left alone it bows and rushes her; a perfect guard breaks it
	for guard in [false, true]:
		await _fresh()
		g.params.erase("god")
		band = [_foe("paper", -2, 8), _foe("paper", 0, 8.6), _foe("paper", 2, 8)]
		CombatTricks.start(band[1], "wall")
		var struck := false
		for i in 620:
			await t.physics_frame
			h = CombatTricks.find("wall")
			if h.is_empty() or guard and h.wall.ended():
				break
			if guard:
				var near: float = h.wall.to_local(P.pos).z
				P.guarding = h.stage == "rush" and near < 1.7 and near > -1.0
				P.yaw = 0.0
				if P.guarding and C.guard_age() > 90.0:
					C._guard_t = C.time
					C._guard_on = true
			if P.hp < P.max_hp:
				struck = true
				break
		P.guarding = false
		if guard:
			t.ok(not struck, "guard at the last moment and it does nothing")
			t.ok(band[1].stun_t > 0.0 or band[0].stun_t > 0.0, "the pages lie open after it")
		else:
			t.ok(struck, "left alone the wall rushes her")
		g.params["god"] = true


func _sling() -> void:
	await _fresh()
	var b := _foe("blob", 0, 10)
	t.ok(CombatTricks.start(b, "sling"), "a mud lump throws")
	t.ok(b.atk != null and b.atk.windup >= 0.9, "after a second of warning")
	await _secs(2.6)
	var mud = null
	for f in E.fields_near(P.pos, 3.0):
		if f.kind == "mud":
			mud = f
	t.ok(mud != null, "the pool lies where she stood")
	t.ok(E.st(E.player_r, "muddy") > 0.0, "and it drags at her feet")
	_spell("fire", P.pos, 1.5)
	await _ticks(2)
	t.ok(mud == null or mud.dead, "fire bakes it away")
	await _fresh()
	b = _foe("blob", 0, 10)
	CombatTricks.start(b, "sling")
	var ball := {}
	for i in 200:
		await t.physics_frame
		for p in C.shots:
			ball = p
		if not ball.is_empty():
			break
	t.ok(not ball.is_empty() and ball.mesh is MeshInstance3D, "the ball of mud can be seen")
	C._shots._reflect(ball, P.pos + Vector3.UP, Vector3(0, 0, 1))
	await _secs(1.2)
	var theirs := false
	for f in E.fields_near(b.pos, 3.0):
		theirs = theirs or f.kind == "mud" and f.team == "player"
	t.ok(theirs, "turned back, the pool spreads under the thrower")


func _howl() -> void:
	await _fresh()
	var a := _foe("wolf", -3, 10)
	t.ok(not CombatTricks.start(a, "howl"), "a lone wolf has nobody to howl to")
	var b := _foe("wolf", 3, 10)
	t.ok(CombatTricks.start(a, "howl"), "two are a pack")
	await _secs(1.6)
	t.ok(CombatTricks.quick(a) and CombatTricks.quick(b), "the howl quickens both")
	t.ok(CombatTypes.speed_of(b) > float(b.def.speed) * 1.1, "they run faster")
	await _fresh()
	a = _foe("wolf", -3, 10)
	b = _foe("wolf", 3, 10)
	CombatTricks.start(a, "howl")
	await _secs(0.5)
	C.hit(a, {"amount": 8.0, "element": "wind", "source": P, "dir": Vector3(0, 0, 1)})
	await _secs(1.0)
	t.ok(not CombatTricks.quick(b) and a.exposed_t > 0.0, "wind breaks it and leaves the wolf open")


func _dust() -> void:
	await _fresh()
	var m := _foe("moth", 4, 9)
	var b := _foe("blob", 0, 9)
	var c := _foe("blob", 1.8, 9)
	t.ok(CombatTricks.start(m, "dust"), "a bat dusts an ally")
	await _secs(1.1)
	var who: Foe = b if b.data.has("dusted") else c
	t.ok(who.data.has("dusted"), "the dust sticks")
	var hp := who.hp
	C.hit(who, {"amount": 12.0, "element": "sun", "source": P, "kind": "charm"})
	t.eq(who.hp, hp, "light slides off it")
	C.hit(who, {"amount": 12.0, "element": "ice", "source": P})
	t.ok(who.hp < hp, "other spells do not")
	var other: Foe = c if who == b else b
	var hp2 := other.hp
	C.hit(who, {"amount": 5.0, "element": "fire", "source": P})
	await _ticks(2)
	t.ok(not who.data.has("dusted") and (other.dead or other.hp <= hp2 - 30.0), "fire blows it up with everyone near")
	await _fresh()
	m = _foe("moth", 4, 9)
	b = _foe("blob", 0, 9)
	CombatTricks.start(m, "dust")
	await _secs(6.4)
	t.ok(not b.data.has("dusted") and CombatTricks.live.is_empty(), "the dust falls off by itself")


func _lend() -> void:
	await _fresh()
	var w := _foe("wisp", 5, 10)
	var a := _foe("wolf", 0, 10)
	t.ok(CombatTricks.start(w, "lend"), "a lost light lends its fire")
	await _secs(1.2)
	t.ok(a.ward != null and a.ward.el == "fire" and a.ward.hp == 120.0, "the ally wears a ward of 120")
	await _secs(2.0)
	t.ok(Vector2(w.pos.x - a.pos.x, w.pos.z - a.pos.z).length() < 4.0, "the light keeps close to it")
	C.damage(w, 500.0, {"element": "water", "source": P})
	await _ticks(3)
	t.ok(w.dead and a.ward == null, "put the light out and the ward goes")
	await _fresh()
	w = _foe("wisp", 5, 10)
	var s := _foe("embersnake", 0, 10)
	s.ward.hp = 0.0
	s.ward.down_t = 9.0
	t.ok(CombatTricks.start(w, "lend"), "a snake whose own ward is down gets it back")
	await _secs(1.2)
	t.ok(s.ward.hp >= 100.0, "rekindled")
	C.damage(w, 500.0, {"element": "water", "source": P})
	await _ticks(3)
	t.ok(s.ward != null, "its own ward stays its own")


func _brace() -> void:
	await _fresh()
	var gm := _foe("golem", 0, 11)
	var c := _foe("caster", 4, 14)
	gm.armor = 0.0
	gm.yaw = PI
	t.ok(CombatTricks.start(gm, "brace"), "a pass guard raises slabs")
	await _secs(1.5)
	var hp := gm.hp
	C.damage(gm, 40.0, {"element": "ice", "source": P, "dir": Vector3(sin(gm.yaw), 0, cos(gm.yaw)) * -1.0})
	t.ok(hp - gm.hp <= 6.0 and hp > gm.hp, "from the front next to nothing gets through")
	hp = gm.hp
	C.damage(gm, 40.0, {"element": "ice", "source": P, "dir": Vector3(sin(gm.yaw), 0, cos(gm.yaw))})
	t.ok(hp - gm.hp >= 39.0, "from behind everything does")
	await _secs(2.0)
	var to := CombatAttacks.flat_dir(c.pos, P.pos)
	var off := gm.pos - c.pos
	t.ok(off.dot(to) > 0.5 and off.length() < 6.5, "it stands between her and the weakest")
	for i in 3:
		C.damage(gm, 30.0, {"element": "thunder", "source": P, "dir": Vector3(sin(gm.yaw), 0, cos(gm.yaw)) * -1.0})
	t.ok(not gm.data.has("slabs") and gm.stun_t > 0.5 and gm.exposed_t > 0.0, "thunder breaks the slabs and staggers it")
	await _fresh()
	g.params.erase("god")
	gm = _foe("golem", 0, 11)
	gm.yaw = PI
	CombatTricks.start(gm, "brace")
	await _secs(5.0)
	t.ok(gm.data.has("slabs") and P.hp >= P.max_hp, "behind them it does no harm")
	await _secs(4.0)
	t.ok(not gm.data.has("slabs") and P.hp < P.max_hp, "but slabs she lets stand come flying")
	g.params["god"] = true


func _link() -> void:
	await _fresh()
	var c := _foe("caster", 4, 14)
	var b := _foe("blob", 0, 9)
	t.ok(CombatTricks.start(c, "link"), "a mage holds a thread to an ally")
	await _secs(1.0)
	t.ok(b.data.has("linked"), "it holds")
	var hp := b.hp
	C.damage(b, 40.0, {"element": "ice", "source": P})
	t.ok(absf(hp - b.hp - 10.0) < 1.5, "three quarters of the harm go into it (%.0f)" % (hp - b.hp))
	C.damage(c, 8.0, {"element": "fire", "source": P, "reflected": true})
	t.ok(not b.data.has("linked") and c.stun_t > 0.5, "a bolt turned back at him cuts it")
	await _fresh()
	c = _foe("caster", 4, 14)
	b = _foe("blob", 0, 9)
	CombatTricks.start(c, "link")
	await _secs(1.0)
	C.damage(c, c.max_hp * 0.2, {"element": "ice", "source": P})
	t.ok(not b.data.has("linked"), "so does hurting him enough")


func _hook() -> void:
	await _fresh()
	g.params.erase("god")
	var r := _foe("raider", 0, 14)
	r.pos.y = base.y + 1.5
	r.data["dy"] = 0.0
	t.ok(CombatTricks.start(r, "hook"), "a raider aims his grapnel")
	var far := CombatTypes.dist_p(r)
	var from: Vector3 = P.pos
	var least: float = P.hp                 # a drop she is pulled over may heal her again
	var until: float = C.time + 2.2
	while C.time < until:
		await t.physics_frame
		least = minf(least, P.hp)
	t.ok(least < P.max_hp, "it hits who stands still")
	var moved := Vector2(P.pos.x - from.x, P.pos.z - from.z).length()
	t.ok(moved > 3.5 and moved < 8.5 and (P.pos - from).dot(r.pos - from) > 0.0, "and pulls her towards him, some six metres (%.1f)" % moved)
	await _fresh()
	r = _foe("raider", 0, 14)
	CombatTricks.start(r, "hook")
	await _secs(0.78)
	P.teleport(P.pos + Vector3(3.2, 0, 0))
	await _secs(1.4)
	t.eq(P.hp, P.max_hp, "a step aside in the last moment and it misses")
	await _fresh()
	r = _foe("raider", 0, 14)
	CombatTricks.start(r, "hook")
	var hook := {}
	for i in 200:
		await t.physics_frame
		for p in C.shots:
			hook = p
		if not hook.is_empty():
			break
	C._shots._reflect(hook, P.pos + Vector3.UP, Vector3(0, 0, 1))
	await _secs(1.0)
	t.ok(not r.data.get("mounted", true) and r.exposed_t > 0.0, "a perfect guard pulls him off the broom")
	g.params["god"] = true
	t.ok(far > 8.0, "(thrown from afar)")


func _fence() -> void:
	await _fresh()
	var s := _foe("froststag", 0, 11)
	t.ok(CombatTricks.start(s, "fence"), "a stag closes the way behind her")
	await _secs(1.3)
	var h := CombatTricks.find("fence")
	t.ok(not h.is_empty() and h.spikes.size() >= 3, "three spikes and more")
	if h.is_empty():
		return
	var back := 0
	for x in h.spikes:
		back += int(x.at.z < P.pos.z - 1.0)
	t.ok(back >= 3, "on the far side from him")
	var one: Dictionary = h.spikes[0]
	t.ok(not g.sys("world").fit(one.at, 0.3, 1.5), "they stand in the way like stone")
	t.ok(s.data.get("charge_next", false), "the charge comes next")
	_spell("fire", one.at + Vector3.UP, 0.8)
	await _secs(1.0)
	t.ok(not h.spikes.has(one), "fire melts one")
	# his own antlers
	var two: Dictionary = h.spikes[h.spikes.size() / 2]
	s.pos = two.at + Vector3(0, 0, 5.0)
	s.pos.y = C.land_at(s.pos.x, s.pos.z)
	s.data["charge"] = 1.0
	s.data["charge_v"] = Vector3(0, 0, -17.0)
	s.data["hit"] = true
	s.data["run_start"] = s.pos
	s.data["run_axis"] = Vector3(0, 0, -1)
	s.data["run_span"] = 9.0
	s.data["run_width"] = 1.5
	await _secs(0.7)
	t.ok(s.stun_t > 0.4 and not h.spikes.has(two), "run into them he is stunned and the ice breaks")
	await _secs(9.0)
	t.ok(CombatTricks.find("fence").is_empty(), "the rest melts by itself")


func _burrow() -> void:
	await _fresh()
	var s := _foe("embersnake", 0, 12)
	t.ok(CombatTricks.start(s, "burrow"), "a snake digs in")
	await _secs(0.8)
	t.ok(s.hidden and s.sink > 1.5, "it is gone from sight")
	var hp := s.hp
	C.damage(s, 50.0, {"element": "ice", "source": P})
	t.eq(s.hp, hp, "and out of reach")
	t.ok(not C._lockable(s), "no lock on it")
	var marked := false
	var up := false
	for i in 300:
		await t.physics_frame
		var h := CombatTricks.find("burrow")
		marked = marked or h.get("stage", "") == "mark"
		if h.is_empty():
			up = true
			break
	t.ok(marked and up and not s.hidden and s.sink == 0.0, "a ring first, then it comes up")
	t.ok(CombatTypes.dist_p(s) < 2.5, "where she stood")
	t.ok(s.exposed_t > 0.5, "half out of the ground it is open")
	await _fresh()
	s = _foe("embersnake", 0, 14)
	CombatTricks.start(s, "burrow")
	await _secs(0.9)
	_spell("water", s.pos + Vector3.UP * 0.2, 2.0)
	await _ticks(2)
	t.ok(not s.hidden and s.stun_t > 1.0 and s.exposed_t > 1.0, "water on the smoke drives it up")


# ---- turns and the warning -----------------------------------------------------------------------------------------------

func _turns() -> void:
	await _fresh()
	var ring := []
	for i in 6:
		var a := TAU * i / 6.0
		var b := _foe("blob_small", sin(a) * 4.0, cos(a) * 4.0)
		b.cd = 0.0
		ring.append(b)
	var most := 0
	var blows := {}
	for i in 420:
		await t.physics_frame
		most = maxi(most, CombatTricks.striking(true))
		for b in ring:
			if b.attack_id > 0:
				blows[b.id] = true
	t.ok(most == 2, "never more than two strike at arm's length (%d)" % most)
	t.ok(blows.size() >= 5, "and everybody gets a turn (%d of 6)" % blows.size())
	await _fresh()
	for i in 5:
		var c := _foe("caster", -8.0 + i * 4.0, 13.0)
		c.data.cd = 0.0
	most = 0
	for i in 360:
		await t.physics_frame
		most = maxi(most, CombatTricks.striking(false))
	t.ok(most == 2, "nor more than two from afar (%d)" % most)
	# the story's waves are not held back
	await _fresh()
	var n := 0
	for i in 4:
		var c := _foe("caster", -6.0 + i * 4.0, 13.0, {"persistent": true})
		n += int(CombatTricks.may(c, "volley"))
	t.eq(n, 4, "foes of the story keep their own time")


func _cue() -> void:
	await _fresh()
	cues.clear()
	var on := func(ev): cues.append(ev)
	g.on("combat:cue", on)
	var cam: Camera3D = g.camera
	var ahead: Vector3 = -cam.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	for s in [1.0, -1.0]:
		cues.clear()
		var at: Vector3 = P.pos + ahead * 9.0 * s
		var c := _foe("caster", at.x - base.x, at.z - base.z)
		c.attack("volley", 0.5, 0.2, func(_e, _a): pass)
		var warned := cues.filter(func(x): return x.kind == "threat")
		if s > 0.0:
			t.ok(warned.is_empty(), "a blow she can see needs no warning")
		else:
			t.ok(warned.size() == 1 and warned[0].direction.dot(ahead) < -0.5, "one from behind is announced, with its side")
		C.despawn(c)
	g.off("combat:cue", on)


func _advice() -> void:
	C.encounters.state.seen.erase("trick_howl")
	CombatTricks.meet("howl")
	CombatTricks.meet("howl")
	t.eq(int(C.encounters.state.seen.trick_howl), 2, "she is told the second time")
	CombatTricks.solved("howl", P.pos)
	CombatTricks.meet("howl")
	t.ok(int(C.encounters.state.seen.trick_howl) >= 9, "and never again once she found the answer")
	for k: String in g._text:
		if k.begins_with("combat.advice."):
			t.ok(not "{" in CombatTricks.advice(k.trim_prefix("combat.advice.")), "the key is written into the advice: " + k)
