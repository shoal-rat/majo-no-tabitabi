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
	t.eq(plan.perches.size(), 1065, "plan: 1065 perches (balcony / roof / bridge / wall)")
	t.eq(plan.lanes.size(), 15, "plan: 15 sky lanes")
	t.eq(plan.streets.size(), 15, "plan: 15 street lines")
	t.eq(plan.shops.size(), 147, "plan: 147 shop fronts")
	t.ok(plan.spires.size() >= 30, "plan: spires (%d)" % plan.spires.size())
	t.ok(plan.in_city(-2160.0, -560.0) and not plan.in_city(-2160.0, -200.0), "plan: inside the walls at the market, not out on the road")
	t.ok(plan.sky_at(-2160.0, -600.0) > plan.ground + 5.0, "plan: the sky grid clears the houses in the core")
	# bodies: three LODs each (web ~16k / ~3.6k / ~1k)
	var nb := 0
	var motion: Texture2D
	var atlas := Bodies.People.unpack(Bodies.People.MOTION).to_float32_array()
	for b in C.bodies:
		if not (b is Dictionary) or b.is_empty():
			continue
		nb += 1
		if motion == null:
			motion = b.tex
		t.ok(b.has("atlas") and b.tex == motion and b.n_bones < 80 and b.tex.get_width() == b.n_bones * 3 and b.tex.get_height() == b.rows,
			"%s shares its complete packed animation" % b.id)
		if b.index < 3:
			_hands(t, b, atlas)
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


## Sample the actual reduced fingers and uploaded matrix layout. During a
## greeting the back hand stays on the branch and the front hand lifts away.
func _hands(t, b: Dictionary, atlas: PackedFloat32Array) -> void:
	var a: Array = b.meshes[0].surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
	var hand := PackedInt32Array()
	for v in pos.size():
		if roundi(uv[v].x) == Bodies.P_KEEP and absf(pos[v].x) > 0.51 and pos[v].y > 1.1:
			hand.append(v)
	var worst := 0.0
	var loose := 0.0
	var deepest := 1.0
	var shaft := preload("res://actors/ride_pose.gd").new()
	for clip in [Bodies.RIDE, Bodies.BOOST, Bodies.RWAVE]:
		for f in b.frames[clip]:
			var row: int = (b.row0[clip] + f) * b.n_bones
			var nearest := Vector2(1.0, 1.0)
			for v in hand:
				var p := pos[v]
				var q := -Broom.SEAT
				for i in 4:
					var k := 4 * v + i
					if weights[k] == 0.0:
						continue
					var o := 12 * (row + roundi(idx[k]))
					for d in 3:
						q[d] += weights[k] * (Vector3(atlas[o], atlas[o + 1], atlas[o + 2]).dot(p) + atlas[o + 3])
						o += 4
				var side := 0 if p.x > 0 else 1
				if q.z * signf(p.x) < -0.07 and absf(q.z) < 0.44:
					nearest[side] = minf(nearest[side], q.distance_to(shaft._axis(q.z)))
			if clip == Bodies.RWAVE:
				loose = maxf(loose, nearest.y)
				nearest.y = nearest.x
			worst = maxf(worst, maxf(nearest.x, nearest.y))
			deepest = minf(deepest, minf(nearest.x, nearest.y))
	t.ok(worst < 0.024 and deepest > 0.009 and loose > 0.20,
		"%s holds stem in flight and through greeting, %.1f..%.1f mm from axis" % [b.id, deepest * 1000, worst * 1000])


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
