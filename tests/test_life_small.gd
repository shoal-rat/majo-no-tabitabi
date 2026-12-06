extends RefCounted
## Life module `small` (web src/world/life.js manager + life/kinds.js + life/meshes.js; docs/systems/life-small.md):
##   caps       caps_for(tier) per tier (web CAPS × max(0.5, tier), at least 4); the live MultiMeshes hold them; a
##              low-tier (0.3) module builds smaller buffers and smaller flocks
##   spawn      every group type spawns by id near her (forced) and lands in stats().by; its body draws instances
##   flee       a perched flock bursts up when she walks into it; one she is far from flushes from a threat (L.scare)
##   recycle    a group far behind her fades out and is removed by the manager
##   draws      five bodies, at most five draws with every body live; caps hold under a flood of groups
##   manager    left alone, the manager spawns groups on its own, only where the land matches (sun land in 2.1.0)
## Runs in the baked world: she is teleported round the flower valley (-450, 330).

const Small := preload("res://systems/life/small.gd")

var t
var g
var L
var S
var P
var base := Vector3.ZERO


class Stub:
	extends Node
	var root: Node3D
	var tier := 0.3
	var threats: Array = []
	var player_info := {"x": 0.0, "y": 0.0, "z": 0.0, "yaw": 0.0, "fast": false, "speed": 0.0, "broom": false, "valid": true}


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	L = g.sys("life")
	t.ok(L != null, "life system registered")
	if L == null:
		return
	S = L.modules.get("small")
	t.ok(S != null, "life loads systems/life/small.gd")
	if S == null:
		return
	P = g.sys("player")
	var mode0: String = g.mode
	var pos0: Vector3 = P.pos if P else Vector3.ZERO
	g.mode = "play"
	g.params["god"] = true
	await _go(-452.0, 318.0)
	_caps()
	await _low_tier()
	await _spawn_each()
	await _flee_her()
	await _flee_threat()
	await _recycle()
	await _draws()
	await _manager()
	_bench()
	S.clear()
	# leave the game as found: later files (story duels) need her mortal, in their own mode and place
	if P:
		P.teleport(pos0)
		P.vel = Vector3.ZERO
	g.params.erase("god")
	g.mode = mode0


# ---- helpers ------------------------------------------------------------------------------------------------------------
func _go(x: float, z: float) -> void:
	var W = g.sys("world")
	var y: float = W.height_at(x, z) if W else 0.0
	if P:
		P.teleport(Vector3(x, y + 0.05, z))
		P.vel = Vector3.ZERO
	await t.frames(3)
	base = Vector3(x, y, z)


## wait until cond() holds (game time, s), true if it did
func _until(cond: Callable, secs: float) -> bool:
	var t0: float = S.time
	var guard := 0
	while not cond.call():
		await t.frames(1)
		guard += 1
		if S.time - t0 > secs or guard > 20000:
			return cond.call()
	return true


func _wait(secs: float) -> void:
	var t0: float = S.time
	var guard := 0
	while S.time - t0 < secs and guard < 20000:
		await t.frames(1)
		guard += 1


# ---- caps -----------------------------------------------------------------------------------------------------------------
func _caps() -> void:
	t.eq(Small.caps_for(1.0), {"bird": 150, "insect": 110, "frog": 10, "fish": 24, "jelly": 12, "leaper": 6}, "caps on high = web CAPS")
	t.eq(Small.caps_for(0.65), {"bird": 98, "insect": 72, "frog": 7, "fish": 16, "jelly": 8, "leaper": 4}, "caps on med = × 0.65")
	t.eq(Small.caps_for(0.3), {"bird": 75, "insect": 55, "frog": 5, "fish": 12, "jelly": 6, "leaper": 4}, "caps on low = × max(0.5, tier)")
	t.eq(Small.caps_for(1.3), {"bird": 195, "insect": 143, "frog": 13, "fish": 31, "jelly": 16, "leaper": 8}, "caps on ultra = × 1.3")
	var c: Dictionary = Small.caps_for(L.tier)
	t.eq(S.b_bird.mm.instance_count, c.bird, "bird MultiMesh holds the tier's bird cap")
	t.eq(S.b_insect.mm.instance_count, c.insect, "insect MultiMesh holds the tier's insect cap")
	t.eq(S.b_frog.mm.instance_count, c.frog + c.leaper, "frog MultiMesh holds frogs + leapers")
	t.eq(S.b_fish.mm.instance_count, c.fish, "fish MultiMesh holds the tier's fish cap")
	t.eq(S.b_jelly.mm.instance_count, c.jelly, "jelly MultiMesh holds the tier's jelly cap")


## a module built for tier 0.3 next to the live one: smaller buffers, smaller flocks than on high
func _low_tier() -> void:
	var stub := Stub.new()
	stub.root = Node3D.new()
	stub.add_child(stub.root)
	t.root.add_child(stub)
	stub.player_info.x = base.x
	stub.player_info.y = base.y
	stub.player_info.z = base.z
	var m = Small.new()
	m.setup(stub)
	t.eq(m.b_bird.mm.instance_count, 75, "low tier: bird buffer 75")
	t.eq(m.b_frog.mm.instance_count, 9, "low tier: frog buffer 5 + 4 leapers")
	var lo_max := 0
	var hi_min := 99
	for i in 12:
		var gl = m.spawn("songbirds", base.x, base.z - 6.0, true)
		lo_max = maxi(lo_max, gl.agents.size() if gl else 0)
		var gh = S.spawn("songbirds", base.x, base.z - 6.0, true)
		hi_min = mini(hi_min, gh.agents.size() if gh else 0)
	t.ok(lo_max <= 5 and lo_max >= 2, "low tier: songbird flocks of 2–5 (got max %d)" % lo_max)
	if L.tier >= 1.0:
		t.ok(hi_min >= 5, "high tier: songbird flocks of 5–9 (got min %d)" % hi_min)
	m.clear()
	stub.queue_free()
	S.clear()


# ---- every group type ------------------------------------------------------------------------------------------------------
func _spawn_each() -> void:
	var body_of := {"songbirds": "bird", "swallows": "bird", "treebirds": "bird", "starlings": "bird", "gulls": "bird",
		"gullsky": "bird", "eagles": "bird", "crows": "bird", "crowsky": "bird", "geese": "bird", "cranes": "bird",
		"bats": "bird", "butterflies": "insect", "bees": "insect", "dragonflies": "insect", "glowmoths": "insect",
		"frogs": "frog", "fish": "fish", "lightfish": "fish", "jellies": "jelly", "leapers": "leaper"}
	for id in S.kinds.by_id:
		S.clear()
		var gr = S.spawn(id, base.x, base.z - 8.0, true)
		t.ok(gr != null and gr.agents.size() > 0, "spawn(%s) makes a group with agents" % id)
		t.ok(int(S.stats().by.get(id, 0)) > 0, "stats().by lists %s" % id)
		await _wait(0.3)
		var st: Dictionary = S.stats()
		var body: String = body_of.get(id, "")
		t.ok(body != "", "%s has a known body" % id)
		if gr and gr.def.follows and S.kinds.land_match(gr.def, Vector3(1, 0, 0)) < 0.2:
			# a companion of another land (bats) leaves at once in the sun land
			var left: bool = await _until(func(): return not S.groups.has(gr), 2.0)
			t.ok(left, "%s (a night companion) leave the sun land" % id)
		elif body != "" and body != "leaper":   # leapers start under water
			t.ok(int(st.counts[body]) > 0, "%s draws %s instances (%d)" % [id, body, int(st.counts[body])])
	t.eq(S.spawn("no_such_group", base.x, base.z, true), null, "unknown id spawns nothing")
	S.clear()


# ---- reactions ---------------------------------------------------------------------------------------------------------------
func _flee_her() -> void:
	await _go(base.x + 40.0, base.z)
	var fx := base.x - 40.0
	var fz := base.z
	var gr = S.spawn("songbirds", fx, fz, true)
	t.ok(gr != null, "songbirds spawned 40 m from her")
	if gr == null:
		return
	await _wait(0.5)
	t.eq(gr.mode, S.brains.GROUND, "flock stays on the ground while she is 40 m away")
	var y0: float = gr.agents[0].y
	await _go(fx + 1.0, fz + 1.0)
	var flew: bool = await _until(func(): return gr.mode == S.brains.AIR, 2.0)
	t.ok(flew, "songbirds burst up when she walks into the flock")
	await _wait(1.0)
	var up := 0
	for a in gr.agents:
		if a.y > y0 + 1.0:
			up += 1
	t.ok(up >= gr.agents.size() / 2, "most of the flock is airborne a second later (%d / %d)" % [up, gr.agents.size()])
	# insects scatter from her too. Each butterfly hovers 0.5-4 m from the flock's spot (random dice) and minds her
	# within 2.2 m, so a small flock can sit out of reach: she steps onto one of them instead.
	var bf = S.spawn("butterflies", base.x + 0.5, base.z + 0.5, true)
	t.ok(bf != null and bf.agents.size() > 0, "butterflies spawned next to her")
	if bf == null or bf.agents.is_empty():
		return
	var keep := base
	await _go(bf.agents[0].x, bf.agents[0].z)
	base = keep
	await _until(func(): return _pushed(bf) > 0, 1.0)
	var pushed := _pushed(bf)
	t.ok(pushed > 0, "butterflies near her get a flee offset (%d)" % pushed)
	S.clear()


func _pushed(bf) -> int:
	var n := 0
	for a in bf.agents:
		if a.ox * a.ox + a.oz * a.oz > 0.0:
			n += 1
	return n


func _flee_threat() -> void:
	await _go(base.x + 40.0, base.z)
	var fx := base.x - 40.0
	var fz := base.z + 20.0
	var gr = S.spawn("songbirds", fx, fz, true)
	await _wait(0.4)
	t.eq(gr.mode, S.brains.GROUND, "a far flock sits still")
	L.scare(Vector3(fx, S.brains.ground(fx, fz), fz), 10.0)
	var flew: bool = await _until(func(): return gr.mode == S.brains.AIR, 1.0)
	t.ok(flew, "a blast (L.scare) flushes the flock she is far from")
	var fish = S.spawn("fish", fx, fz + 30.0, true)
	await _wait(0.2)
	L.scare(Vector3(fish.agents[0].x, 0.0, fish.agents[0].z), 6.0)
	var fast: bool = await _until(func(): return fish.agents[0].v_t >= 4.5, 0.4)
	t.ok(fast, "fish dart away from a threat")
	S.clear()


func _recycle() -> void:
	await _go(base.x, base.z)
	var gr = S.spawn("songbirds", base.x, base.z - 10.0, true)
	await _wait(0.5)
	t.ok(S.groups.has(gr), "group alive next to her")
	await _go(base.x + 300.0, base.z)
	var gone: bool = await _until(func(): return gr.leaving, 1.0)
	t.ok(gone, "the manager marks a group past its keep distance (120 m) as leaving")
	var removed: bool = await _until(func(): return not S.groups.has(gr), 3.0)
	t.ok(removed, "the leaving group fades out and is removed")
	var all_out := true
	for a in gr.agents:
		if a.s > 0.001:
			all_out = false
	t.ok(all_out, "its agents faded to scale 0 (no pop)")
	S.clear()


# ---- draws and caps ------------------------------------------------------------------------------------------------------
func _draws() -> void:
	await _go(base.x, base.z)
	var mmis := 0
	for n in L.root.find_children("*", "MultiMeshInstance3D", true, false):
		if String(n.name).begins_with("small_"):
			mmis += 1
	t.eq(mmis, 5, "five MultiMesh bodies (bird, insect, frog, fish, jelly)")
	for id in ["songbirds", "butterflies", "frogs", "fish", "jellies", "leapers", "geese"]:
		S.spawn(id, base.x + 2.0, base.z - 6.0, true)
	await _wait(0.3)
	var st: Dictionary = S.stats()
	t.ok(st.draws <= 5, "at most five draws with every body live (%d)" % st.draws)
	t.eq(st.draws, 5, "every body draws once")
	S.clear()
	for i in 40:
		S.spawn("butterflies", base.x, base.z - 6.0, true)
		S.spawn("songbirds", base.x, base.z - 9.0, true)
	await _wait(0.2)
	st = S.stats()
	var c: Dictionary = Small.caps_for(L.tier)
	t.ok(int(st.counts.insect) <= c.insect and int(st.counts.insect) > 0, "insects capped at %d (%d)" % [c.insect, st.counts.insect])
	t.ok(int(st.counts.bird) <= c.bird and int(st.counts.bird) > 0, "birds capped at %d (%d)" % [c.bird, st.counts.bird])
	S.clear()
	t.eq(S.stats().draws, 0, "clear() empties every body")


# ---- the spawn manager ---------------------------------------------------------------------------------------------------
func _manager() -> void:
	await _go(base.x, base.z)
	S.clear()
	var ok: bool = await _until(func(): return S.groups.size() >= 2, 4.0)
	t.ok(ok, "the manager spawns groups round her on its own (%d)" % S.groups.size())
	var land_ok := true
	for gr in S.groups:
		if gr.def.lands.x < 0.5:
			land_ok = false
	t.ok(land_ok, "only sun-land groups spawn on the journey map")
	var st: Dictionary = S.stats()
	t.ok(st.has("groups") and st.has("counts") and st.has("by") and st.has("draws"), "stats() has groups, counts, by, draws")
	t.ok(L.stats().has("small"), "life.stats() carries the small module")
	print("[life_small] manager after 4 s: %s" % JSON.stringify(st))


## CPU cost of update() with a busy 'high' scene (printed for docs/systems/life-small.md, no pass / fail)
func _bench() -> void:
	S.clear()
	var x := base.x
	var z := base.z
	for id in ["songbirds", "songbirds", "treebirds", "butterflies", "butterflies", "butterflies", "bees", "swallows",
			"starlings", "crowsky", "geese", "dragonflies", "fish", "fish", "frogs", "gulls"]:
		S.spawn(id, x + randf_range(-30.0, 30.0), z + randf_range(-30.0, 30.0), true)
	var n := 0
	for gr in S.groups:
		n += gr.agents.size()
	var dt := 1.0 / 60.0
	for i in 30:
		S.update(dt)
	var t0 := Time.get_ticks_usec()
	var frames := 300
	for i in frames:
		S.update(dt)
	var us := float(Time.get_ticks_usec() - t0) / frames
	var t1 := Time.get_ticks_usec()
	for i in frames:
		S._write()
	var wus := float(Time.get_ticks_usec() - t1) / frames
	print("[life_small] bench: %d groups, %d agents: update %.3f ms / frame (%.2f us per agent), of which write %.3f ms" % [S.groups.size(), n, us / 1000.0, us / maxf(1.0, n), wus / 1000.0])
