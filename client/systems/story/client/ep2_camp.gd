extends RefCounted
## ep2-01 · 第一夜 — the first night on the road (docs/story/scripts/ep2-01.md).
##   c_e2_campFire    three dry branches into the old fire ring with the star thread, then a small fire on them (a big
##                    one sets the grass alight: put it out with water); ledger ep2_fire, ep2_grass
##   c_e2_campSupper  bread toasted on a stick (how close she holds it decides golden, burnt or raw: ep2_toast), the
##                    spare hat, the book she packed (chapter one's ep1_volume), the stars
##   c_e2_campNote    the travel journal's first page (three openings: ep2_note, journal note c_e2_note_<a|b|c>), dawn
## Fail forward: hints after 3 misses, wider after 5; any result goes on.

const X = preload("res://systems/story/client/ep2_lib.gd")

const BOOKS := ["nicole", "herbs", "theory", "stars", "diary"]   # what she may have packed (c_e1_pack)
const RING_R := 1.45       # a branch inside the stones
const LOST_R := 26.0       # and one flung out of sight: it lies where it lay at first again
const LIGHT_R := 2.2       # a fire landing this close lights the stack
const EDGE := Vector2(1.0, 1.9)   # toasting: closer than .x is too hot, beyond .y not hot enough


static func play(S, step: Dictionary, ok: Callable) -> void:
	match str(step.get("id", "")):
		"c_e2_campFire":
			await _fire(S, ok)
		"c_e2_campSupper":
			await _supper(S, ok)
		"c_e2_campNote":
			await _note(S, ok)


# ---- the fire --------------------------------------------------------------------------------------------------------------

static func _fire(S, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("camp")
	var ring: Vector3 = S.anchor("c_e2_fireRing")
	await X.say("c_e2_campFire_a")
	if not ok.call():
		return
	# three dry branches lying round the camp
	var craft = G.sys("craft")
	var parts: Array = []
	# along the verge both ways, where the grass beside the road is short (the road runs at about 0.32 rad here)
	var spots := [Vector2(8.5, 0.37), Vector2(9.5, 3.34), Vector2(7.5, 3.59)]
	var homes: Array = []
	for sp: Vector2 in spots:
		var a: float = sp.y
		var x: float = ring.x + cos(a) * sp.x
		var z: float = ring.z + sin(a) * sp.x
		var y: float = S.ground(x, z, ring.y + 6.0) + 0.25
		homes.append([Vector3(x, y, z), a + 1.2])
		var p = craft.spawn("log_short", Vector3(x, y, z), {"yaw": a + 1.2, "persistent": true}) if craft else null
		parts.append(p)
	# a branch that snaps (a bolt, a hard landing) or is gone down the road is replaced where it first lay: the stack can always
	# be built
	var spare := {"t": 0.0}
	var restock := func():
		if craft == null:
			return
		for k in parts.size():
			var p = parts[k]
			var here: bool = p != null and is_instance_valid(p) and p.alive
			if here and X.flat(p.global_position, ring) > LOST_R and not (craft.mode == "hold" and craft._hold.get("body") == p):
				craft.remove_part(p)
				here = false
			if not here:
				parts[k] = craft.spawn("log_short", homes[k][0], {"yaw": homes[k][1], "persistent": true})
	var st := {"miss": 0, "check": -1.0, "before": 0, "carry": false, "t": 0.0, "idle": 0.0, "last": 0}
	var in_ring := func() -> int:
		var n := 0
		for p in parts:
			if p != null and is_instance_valid(p) and X.flat(p.global_position, ring) < RING_R * (1.6 if st.miss >= 5 else 1.0):
				n += 1
		return n
	# no thread (an old save) or five misses: she can also pick a branch up and set it in the stones
	var hots: Array = []
	var add_carry := func():
		if st.carry:
			return
		st.carry = true
		for k in parts.size():
			hots.append(_carry_hot(k, parts, ring))
	if craft == null or not craft.knows("thread"):
		add_carry.call()
	var released := func(_e):
		st.check = st.t + 1.2
		st.before = in_ring.call()
	var on_rel := X.on("craft:release", released)
	X.coach("coach.thread")
	var last := -1
	while ok.call():
		var n: int = in_ring.call()
		if n != last:
			last = n
			X.coach("count.branches", {"n": n}, 3.0)
		if n >= parts.size():
			break
		# a thread that never catches (no let-go to count) still widens: a while with no branch brought in
		st.idle = 0.0 if n > int(st.last) else float(st.idle) + G.get_process_delta_time()
		st.last = n
		if float(st.idle) > 40.0 and not st.carry:
			st.miss = maxi(int(st.miss), 5)
			add_carry.call()
		if st.check > 0.0 and st.t >= st.check:
			st.check = -1.0
			if n <= int(st.before):
				st.miss += 1
				if st.miss == 3:
					X.coach("coach.threadHint")
				if st.miss == 5:
					add_carry.call()
		await G.frame
		st.t += G.get_process_delta_time()
		spare.t += G.get_process_delta_time()
		if spare.t > 2.0:
			spare.t = 0.0
			restock.call()
	X.off("craft:release", on_rel)
	for h in hots:
		X.unhot(h)
	if not ok.call():
		_clear(craft, parts)
		return
	await X.say("c_e2_campFire_b")
	if not ok.call():
		_clear(craft, parts)
		return
	# a small fire on the stack (a big one: the grass)
	var f := {"lit": false, "big": false, "form": "", "miss": 0, "grass": false}
	var cast := func(e):
		if e is Dictionary and str(e.get("caster", "")) == "player" and str(e.get("spell", "")) == "fire":
			f.form = str(e.get("form", ""))
	var on_cast := X.on("spell:cast", cast)
	var applied := func(e):
		if f.lit or not (e is Dictionary) or str(e.get("element", "")) != "fire" or str(e.get("team", "")) == "enemy":
			return
		var at = e.get("pos")
		if not (at is Vector3):
			return
		var d := X.flat(at, ring)
		if d < LIGHT_R * (2.0 if f.miss >= 5 else 1.0):
			f.lit = true
			f.big = f.form == "big"
		elif d < 30.0:
			f.miss += 1
			if f.miss == 3:
				X.coach("coach.fireHint")
	var on_app := X.on("element:applied", applied)
	X.coach("coach.fire")
	var light_h = null
	if not X.knows("fire"):
		var by_hand := func(): f.lit = true
		light_h = X.hot(ring, "c_e2_light", by_hand, {"radius": 2.8})
	await X.until(ok, func(): return f.lit)
	X.unhot(light_h)
	X.off("spell:cast", on_cast)
	X.off("element:applied", on_app)
	_clear(craft, parts)
	if not ok.call():
		return
	if stg:
		stg.fire(true)
	var E = G.sys("elements")
	if f.big and E and E.can_burn_at(ring + Vector3(2.2, 0, 0)):
		f.grass = true
		for k in 4:
			var a := 0.4 + k * 1.57
			E.ignite_ground(ring + Vector3(cos(a) * 2.3, 0, sin(a) * 2.3), 1.2, 1.0)
		X.lset("grass", true)
		await X.say("c_e2_campFire_grass")
		X.coach("coach.grass")
		# out when nothing round the ring burns (water puts it out; left alone it burns itself out)
		var calm := func() -> bool:
			for k in 12:
				var a := k * TAU / 12.0
				var r := 1.6 + (k % 3) * 1.6
				if E.burning_at(ring + Vector3(cos(a) * r, 0, sin(a) * r)):
					return false
			return true
		await X.until(ok, calm, 120.0)
		if not ok.call():
			return
		E.extinguish_ground(ring, 7.0)
		await X.say("c_e2_campFire_out")
	else:
		await X.say("c_e2_campFire_lit")


## An E spot on a branch lying outside the stones: she sets it on the stack.
static func _carry_hot(k: int, parts: Array, ring: Vector3):
	# the branch is read from the array each time: a lambda must not hold a part that may be freed
	var at := func(_o):
		var p = parts[k]
		if p != null and is_instance_valid(p) and X.flat(p.global_position, ring) >= RING_R:
			return p.global_position
		return null
	var put := func():
		var p = parts[k]
		if p == null or not is_instance_valid(p):
			return
		p.global_position = ring + Vector3(cos(k * 2.1) * 0.35, 0.35 + 0.18 * k, sin(k * 2.1) * 0.35)
		p.linear_velocity = Vector3.ZERO
	return X.hot(at, "c_e2_branch", put, {"radius": 2.4})


static func _clear(craft, parts: Array) -> void:
	for p in parts:
		if craft and p != null and is_instance_valid(p):
			craft.remove_part(p)


# ---- supper: the bread ------------------------------------------------------------------------------------------------------

static func _supper(S, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("camp")
		stg.fire(true)
	var ring: Vector3 = S.anchor("c_e2_fireRing")
	await X.say("c_e2_campSupper_a")
	if not ok.call():
		return
	# bread on a stick held out in front of her: doneness by how close it is to the fire
	var root := X.root()
	var stick := Node3D.new()
	root.add_child(stick)
	var shaft := X.cyl(0.012, 0.016, 1.1, 5, "bark", Vector3(0, 0, -0.55), stick)
	shaft.rotation.x = PI / 2
	var bread := X.box(Vector3(0.16, 0.12, 0.22), "bread", Vector3(0, 0, -1.05), stick)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e8c891")
	bread.material_override = mat
	var c := {"v": 0.0, "done": false}
	X.coach("coach.toast")
	var at_her := func(_o):
		var P0 = X.player()
		return P0.pos if P0 else null
	var take := func(): c.done = true
	var h = X.hot(at_her, "c_e2_toastDone", take, {"radius": 3.0, "priority": 12})
	var raw := Color("e8c891")
	var gold := Color("c9822f")
	var burnt := Color("3b2a20")
	while ok.call() and not c.done:
		var P = X.player()
		var dt := G.get_process_delta_time()
		if P:
			var fwd := Vector3(sin(P.yaw), 0, cos(P.yaw))
			var hand: Vector3 = P.pos + Vector3(0, 1.05, 0) + fwd * 0.35
			stick.global_position = hand
			stick.look_at(hand + fwd + Vector3(0, -0.25, 0), Vector3.UP)
			var tip := hand + fwd * 1.05
			var d := X.flat(tip, ring)
			if d < EDGE.x:
				c.v += dt * 0.55
			elif d < EDGE.y:
				c.v += dt * 0.24
		var v: float = c.v
		mat.albedo_color = raw.lerp(gold, clampf(v, 0.0, 1.0)) if v <= 1.0 else gold.lerp(burnt, clampf((v - 1.0) / 0.6, 0.0, 1.0))
		if v >= 1.6:
			break
		await G.frame
	X.unhot(h)
	stick.queue_free()
	if not ok.call():
		return
	var res := "golden"
	if c.v < 0.7:
		res = "raw"
	elif c.v > 1.3:
		res = "burnt"
	X.lset("toast", res)
	await X.say("c_e2_toast_" + res)
	if not ok.call():
		return
	await X.say("c_e2_campSupper_hat")
	if not ok.call():
		return
	var book = X.ep1("volume")          # the word of her choice at home (c_e1_pack); an old save may have a number
	await X.say("c_e2_campSupper_" + (book if book is String and book in BOOKS else "vol%d" % clampi(int(book) if book is int or book is float else 1, 1, 5)))
	if not ok.call():
		return
	# the stars: the view tips up to the sky
	var cam = G.sys("camera")
	var P2 = X.player()
	if cam and P2:
		cam.cinematic(P2.pos + Vector3(-1.6, 1.2, -1.2), P2.pos + Vector3(4.0, 14.0, 6.0), 2.2)
	await X.say("c_e2_campSupper_stars")
	if cam:
		cam.release()


# ---- the journal's first page -------------------------------------------------------------------------------------------------

static func _note(S, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("camp")
		stg.fire(true)
	var ctx = await X.say("c_e2_campNote_a")
	if not ok.call():
		return
	var k := maxi(0, X.choice(ctx))
	var which: String = ["a", "b", "c"][mini(k, 2)]
	X.lset("note", which)
	X.flag("c_e2_note_" + which)
	var end_id := "c_e2_campNote_end_" + which
	if which == "c" and bool(X.lget("grass", false)):
		end_id = "c_e2_campNote_end_c_grass"
	await X.say(end_id)
	if not ok.call():
		return
	# the night passes: the fire goes down to embers, the sky turns
	if stg:
		stg.fire(false)
	S.beats.hour("dawn", true)
	await X.wait(ok, 1.4)
	if not ok.call():
		return
	await X.say("c_e2_campNote_dawn")
