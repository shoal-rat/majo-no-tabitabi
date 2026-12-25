extends RefCounted
## life modules `city` (City of Magic flyers, townsfolk, residents) and `folk` (hometown folk): the exported plan loads,
## the five bodies bake with three LODs, counts per tier follow the web, keep-out zones follow the story step, flyers
## give way to her and wave, the draws stay within 15 bodies + 1 trail, the hometown folk stand clear of the story.

const Flyers := preload("res://systems/life/city_flyers.gd")
const Crowds := preload("res://systems/life/city_crowds.gd")
const Plan := preload("res://systems/life/city_plan.gd")
const Bodies := preload("res://systems/life/city_bodies.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var L = g.sys("life")
	t.ok(L != null and L.enabled, "life system running")
	if L == null:
		return
	var C = L.modules.get("city")
	t.ok(C != null, "city module loaded (systems/life/city.gd)")
	if C != null:
		await _city(t, g, L, C)
	var F = L.modules.get("folk")
	t.ok(F != null, "folk module loaded (systems/life/folk.gd)")
	if F != null:
		await _folk(t, g, L, F)


func _city(t, g, L, C) -> void:
	var P = g.sys("player")
	var w = g.sys("world")
	var gate: Vector3 = w.anchor("gate")
	P.teleport(Vector3(-2160.0, gate.y + 2.0, -500.0))
	await t.frames(5)
	var t0 := Time.get_ticks_msec()
	await C.load_now()
	var load_ms := Time.get_ticks_msec() - t0
	t.eq(C.phase, "live", "city life live after load (err: %s)" % C.err)
	if C.phase != "live":
		return
	# the exported plan
	var plan: Plan = C.plan
	t.eq(plan.perches.size(), 593, "plan: 593 perches (balcony / roof / bridge / wall): the web's 1065 but for the 472 balconies whose washing, tea table, herbs or cauldron take the floor")
	t.eq(plan.lanes.size(), 15, "plan: 15 sky lanes")
	t.eq(plan.streets.size(), 15, "plan: 15 street lines")
	t.eq(plan.shops.size(), 147, "plan: 147 shop fronts")
	t.ok(plan.spires.size() >= 30, "plan: spires (%d)" % plan.spires.size())
	t.ok(plan.in_city(-2160.0, -560.0) and not plan.in_city(-2160.0, -200.0), "plan: inside the walls at the market, not out on the road")
	t.ok(plan.sky_at(-2160.0, -600.0) > plan.ground + 5.0, "plan: the sky grid clears the houses in the core")
	# bodies: three LODs each (web ~16k / ~3.6k / ~1k)
	var nb := 0
	var motion: Texture2D
	for b in C.bodies:
		if not (b is Dictionary) or b.is_empty():
			continue
		nb += 1
		if motion == null:
			motion = b.tex
		t.ok(b.has("atlas") and b.tex == motion and b.n_bones < 80 and b.tex.get_width() == b.n_bones * 3 and b.tex.get_height() == b.rows,
			"%s shares its complete packed animation" % b.id)
		if b.index == 0:
			_last(t, b)
		for lod in 3:
			_silhouette(t, b, lod)
		var tr: PackedInt32Array = b.tris
		t.ok(tr[0] > tr[1] and tr[1] > tr[2], "%s has distinct near, street and skyline bodies" % b.id)
		t.ok(tr[0] > 6000 and tr[0] <= 17000 and tr[1] > 1500 and tr[1] < 5500 and tr[2] > 400 and tr[2] < 2200,
			"%s LOD tris %s (web ~16k / ~3.6k / ~1k)" % [b.id, tr])
	t.eq(nb, 5, "five bodies baked (load %d ms, per body %s ms)" % [load_ms, Bodies.bake_ms])
	# counts per tier (web: high ~115 flyers, ~80 townsfolk; density x 0.7 more on low)
	var per := {}
	for tier in [0.24, 0.3, 0.65, 1.0, 1.3]:
		var d: float = tier * (0.7 if tier < 0.5 else 1.0)
		var n := 3
		for k in Flyers.role_counts(d).values():
			n += int(k)
		var fc := Crowds.folk_counts(d)
		per[tier] = [n, int(fc.balcony + fc.walk + fc.shop), Crowds.resident_count(tier)]
	t.eq(per[0.24], [24, 13, 7], "Android Low: 24 flyers, 13 town slots, 7 residents")
	t.eq(per[1.0], [116, 80, 10], "high: 116 flyers, 80 townsfolk, 10 residents")
	t.ok(per[0.3][0] < per[0.65][0] and per[0.65][0] < per[1.0][0] and per[1.0][0] < per[1.3][0], "flyer counts scale with the tier %s" % per)
	var fl: Flyers = C.flyers
	var want: Array = per[L.tier]
	t.eq(fl.flyers.size(), want[0], "flyers spawned for this tier (%.2f)" % L.tier)
	t.eq(C.crowds.folk.size() <= want[1] and C.crowds.folk.size() >= want[1] - 3, true, "townsfolk spawned for this tier (%d of %d)" % [C.crowds.folk.size(), want[1]])
	# keep-out by story step
	var z: Array = []
	plan.refresh_keep("collision", z)
	t.ok(_zone(z, "roof", 34.0) != null, "collision: the crash roof r 34")
	plan.refresh_keep("", z)
	t.ok(_zone(z, "roof", 12.0) != null and _zone(z, "roof", 34.0) == null and _zone(z, "inn") != null and _zone(z, "practice") == null and _zone(z, "gate") == null, "free roaming: roof r 12 + inn, no practice / gate zone")
	plan.refresh_keep("teach", z)
	t.ok(_zone(z, "practice") != null, "teach: the practice field is kept clear")
	plan.refresh_keep("gate", z)
	t.ok(_zone(z, "gate") != null and _zone(z, "gate").r == 42.0, "gate: the gate r 42 is kept clear")
	t.ok(z.size() >= 7, "always-on exported zones are kept (%d zones)" % z.size())
	# live: nobody visible inside the gate zone while that step is staged
	fl.step_override = "gate"
	fl.keep_t = 0.0
	await t.frames(150)
	# (anyone inside fades out at the web's 1.6 / s: none is meant to be there, none is near full size)
	var inside := 0
	for a in fl.flyers:
		if Plan.in_keep(fl.keep, a.x, a.y, a.z, 0.0) and (a.s_t > 0.0 or a.s > 0.75):
			inside += 1
	for a in C.crowds.folk:
		if Plan.in_keep(fl.keep, a.x, a.y, a.z, 0.0) and (a.s_t > 0.0 or a.s > 0.75):
			inside += 1
	t.eq(inside, 0, "gate step: nobody drawn inside a keep-out zone")
	fl.step_override = ""
	fl.keep_t = 0.0
	# draws: <= 15 body draws + 1 trail; LOD budgets
	var dmax := 0
	var trmax := 0
	var msum := 0.0
	for i in 120:
		await t.frames(1)
		dmax = maxi(dmax, C.draws())
		trmax = maxi(trmax, C.pool.tris)
		msum += C.ms
	t.ok(dmax <= 16 and dmax >= 2, "draws <= 15 bodies + 1 trail (max %d)" % dmax)
	t.ok(C.pool.buckets.size() == 15, "one MultiMesh per (body, LOD)")
	t.ok(C.pool.used[0] <= C.pool.budget[0] and C.pool.used[1] <= C.pool.budget[1], "near-LOD budgets held (%s of %s)" % [C.pool.used, C.pool.budget])
	# steady state: raw update ms over 240 frames (mean, worst)
	var rs := 0.0
	var rmax := 0.0
	for i in 240:
		await t.frames(1)
		rs += C.ms_last
		rmax = maxf(rmax, C.ms_last)
	print("  [city] stats %s · max tris %d · update ms avg (first 120) %.3f · steady mean %.3f worst %.3f" % [JSON.stringify(C.stats()), trmax, msum / 120.0, rs / 240.0, rmax])
	# the heroine: give way (never through her) and wave
	await _give_way(t, fl)
	_go_round(t, C.crowds)
	await _wave(t, fl)
	t.ok(C.err == "", "no city errors")


## In bind pose, arms are extended. Triangle counts alone let the optimizer
## keep the coat and a floating hat while pruning the head or the hands.
func _silhouette(t, b: Dictionary, lod: int) -> void:
	var mesh: ArrayMesh = b.meshes[lod]
	var a := mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bones: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
	var needed := {"left hand": 0, "right hand": 0, "left boot": 0, "right boot": 0, "face": 0, "hair": 0, "clothes": 0}
	if b.index < 3:
		needed["hat"] = 0
		needed["tail"] = 0
		needed["handle"] = 0
		needed["pouch"] = 0
	var valid := true
	for v in p.size():
		var part := roundi(uv[v].x)
		var at := p[v]
		var side := "left " if at.x > 0.0 else "right "
		if part == Bodies.P_KEEP:
			if absf(at.x) > 0.55:
				needed[side + "hand"] += 1
			if at.y < 0.09:
				needed[side + "boot"] += 1
			if at.y > 1.34 and at.z > 0.04:
				needed.face += 1
		elif part == Bodies.P_BROOM or part == Bodies.P_PARCEL:
			var local := at - Broom.SEAT
			if b.index >= 3:
				valid = false
			elif part == Bodies.P_PARCEL:
				if local.z < -0.4 and local.y > 0.1:
					needed.pouch += 1
			elif local.z > 0.60:
				needed.handle += 1
			elif local.z < -0.86 and Vector2(local.x, local.y).length() > 0.082:
				needed.tail += 1
		elif part == Bodies.P_HAIR and at.y > 1.34:
			needed.hair += 1
		elif part == Bodies.P_HAT and at.y > 1.6:
			needed.hat += 1
		elif part == Bodies.P_ROBE and at.y > 0.55:
			needed.clothes += 1
		var total := 0.0
		for j in 4:
			var k := v * 4 + j
			total += weights[k]
			valid = valid and bones[k] >= 0 and bones[k] < b.n_bones
		valid = valid and absf(total - 1.0) < 0.0002
	t.ok(valid and needed.values().min() >= 3, "%s LOD%d weighted silhouette %s" % [b.id, lod, needed])


func _last(t, b: Dictionary) -> void:
	var bucket := Bodies.Bucket.new()
	bucket.row0 = b.row0
	bucket.frames = b.frames
	bucket.fps = b.fps
	bucket.buf.resize(16)
	var a := Bodies.Agent.new()
	for c in [Bodies.MOUNT, Bodies.DISMOUNT, Bodies.RWAVE, Bodies.WAVE]:
		bucket.n = 0
		a.clip = c
		a.clip_t = b.dur[c] - 0.004
		bucket.write(a)
		var last: int = b.row0[c] + b.frames[c] - 1
		var held := bucket.buf[12] == last and bucket.buf[13] == last
		bucket.n = 0
		a.set_clip(Bodies.IDLE)
		a.prev_t += 0.05
		bucket.write(a)
		t.ok(held and bucket.buf[12] == last, Bodies.STATES[c][0] + " does not loop as it fades")
		a.prev = -1
		a.fade = 1.0


func _zone(list: Array, id: String, r := -1.0):
	for k in list:
		if k.id == id and (r < 0.0 or k.r == r):
			return k
	return null


## A flyer on a lane, the heroine parked on its path 20 m ahead: it springs aside and never passes through her.
func _give_way(t, fl: Flyers) -> void:
	var a: Flyers.Flyer = null
	for f in fl.flyers:
		if f.mode == Flyers.M_FLY and f.lead == null and f.np > 10 and f.plen - f.sp > 60.0 and f.leg != Flyers.L_LOOP:
			a = f
			break
	t.ok(a != null, "a flyer on its way")
	if a == null:
		return
	var p: Vector3 = fl._at(a, a.sp + 20.0)
	var keep_life = fl.life
	var stub := {"threats": [], "player_info": keep_life.player_info}
	fl.life = stub
	var dmin := 1e9
	var dt := 1.0 / 60.0
	for i in 240:
		fl.hx = p.x
		fl.hy = p.y
		fl.hz = p.z
		fl.hbroom = false
		fl.step_flyer(a, dt)
		if a.mode != Flyers.M_FLY:
			break
		dmin = minf(dmin, Vector3(a.x, a.y, a.z).distance_to(p))
	fl.life = keep_life
	t.ok(dmin > 1.5 and dmin < 1e8, "give way: the flyer passes no closer than 1.5 m (min %.2f m)" % dmin)


## Two walk towards each other along one street, and between them somebody stands on the very line: all three keep room.
func _go_round(t, K: Crowds) -> void:
	var on_foot: Array = K.folk.filter(func(f): return f.street.size() > 1)
	var browsers: Array = K.folk.filter(func(f): return f.mode == Crowds.M_SHOP)
	t.ok(on_foot.size() > 1 and browsers.size() > 0, "walkers and browsers are about")
	if on_foot.size() < 2 or browsers.is_empty():
		return
	var line := PackedVector2Array()
	for s: PackedVector2Array in K.plan.streets:
		for i in s.size() - 1:
			var free := s[i].distance_to(s[i + 1]) > 18.0
			var d := (s[i + 1] - s[i]).normalized()
			for k in range(1, 17):
				for lat: float in [-1.8, 0.0, 1.8]:
					var q := s[i] + d * k + Vector2(-d.y, d.x) * lat
					free = free and not K.plan.blocked(q.x, q.y)
			if free and line.is_empty():
				line = PackedVector2Array([s[i], s[i + 1]])
	t.ok(line.size() == 2, "a stretch of street 16 m long and 3.6 m wide")
	if line.is_empty():
		return
	var all := K.folk
	var residents := K.residents
	var st: Flyers = K.st
	var her := [st.hx, st.hbroom]
	st.hx = 1e5
	K.residents = []
	K.folk = [on_foot[0], on_foot[1], browsers[0]]
	var length := line[0].distance_to(line[1])
	var mid := line[0].lerp(line[1], 8.0 / length)
	for i in 2:
		var a: Crowds.Folk = on_foot[i]
		a.street = line
		a.si = 0
		a.ui = [1.0, 15.0][i] / length
		a.dir = [1, -1][i]
		a.mode = Crowds.M_WALK
		a.v = 1.1
		a.cd = 1e6
		a.lat = 0.0
		a.lat_t = 0.0
		a.x = lerpf(line[0].x, line[1].x, a.ui)
		a.z = lerpf(line[0].y, line[1].y, a.ui)
		a.y = K._gy(a.x, a.z)
	browsers[0].x = mid.x
	browsers[0].z = mid.y
	browsers[0].y = K._gy(mid.x, mid.y)
	K._see_who_stands()
	var near := 1e9
	for i in 330:
		for a: Crowds.Folk in [on_foot[0], on_foot[1]]:
			var from := Vector2(a.x, a.z)
			K._step_walker(a, 1.0 / 30.0)
			a.vx = (a.x - from.x) * 30.0
			a.vz = (a.z - from.y) * 30.0
		for pair: Array in [[0, 1], [0, 2], [1, 2]]:
			near = minf(near, Vector2(K.folk[pair[0]].x - K.folk[pair[1]].x, K.folk[pair[0]].z - K.folk[pair[1]].z).length())
	t.ok(near > 0.6, "they pass each other and the one who stands with room between them (%.2f m)" % near)
	t.ok(on_foot[0].ui * length > 10.0 and on_foot[1].ui * length < 6.0, "and get on: %.1f m, %.1f m along" % [on_foot[0].ui * length, on_foot[1].ui * length])
	K.folk = all
	K.residents = residents
	st.hx = her[0]
	st.hbroom = her[1]
	K._see_who_stands()


## On her broom within 18 m: a flyer waves (rwave); a perched witch waves on foot.
func _wave(t, fl: Flyers) -> void:
	var a: Flyers.Flyer = null
	var b: Flyers.Flyer = null
	for f in fl.flyers:
		if a == null and f.mode == Flyers.M_FLY and f.lead == null and f.leg != Flyers.L_LOOP and f.plen - f.sp > 30.0:
			a = f
		if b == null and f.mode == Flyers.M_PERCH:
			b = f
	if a:
		a.wave_cd = 0.0
		fl.hx = a.x + 8.0
		fl.hy = a.y
		fl.hz = a.z
		fl.hbroom = true
		fl.hspeed = 0.0
		fl.play = true
		fl.step_flyer(a, 1.0 / 60.0)
		t.eq(a.clip, Bodies.RWAVE, "a flyer within 18 m of her on the broom waves (rwave)")
	if b:
		b.wave_cd = 0.0
		b.t = 10.0
		fl.hx = b.x + 6.0
		fl.hy = b.y
		fl.hz = b.z
		fl.step_flyer(b, 1.0 / 60.0)
		t.eq(b.clip, Bodies.WAVE, "a perched witch within 16 m waves")
	fl.hbroom = false


func _folk(t, g, L, F) -> void:
	var P = g.sys("player")
	var w = g.sys("world")
	var home: Vector3 = w.anchor("home")
	P.teleport(home + Vector3(-12.0, 1.0, 14.0))
	await t.frames(5)
	await F.load_now()
	t.eq(F.phase, "live", "hometown folk live (err: %s)" % F.err)
	if F.phase != "live":
		return
	var n: int = F.folk.size()
	t.ok(n > 0 and n <= 12, "hometown folk present, <= 12 (%d at tier %.2f)" % [n, L.tier])
	for i in 90:
		await t.frames(1)
	var bad := []
	for a in F.folk:
		var k = F.in_story(a.x, a.z, 0.0)
		if k != "":
			bad.append("%s in %s" % [a.role, k])
	t.eq(bad, [], "hometown folk stay out of the story keep-outs")
	t.ok(F.draws() <= 6, "hometown folk draws <= 6 (%d)" % F.draws())
	print("  [folk] stats %s" % JSON.stringify(F.stats()))
