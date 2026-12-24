extends RefCounted
## Craft (round 2): parts float on Jolt buoyancy, the star thread lifts / swings / carries, knots tie (the magnet),
## snips cut, sails take her gust, a 6-log raft runs upright under one gust at web speeds, and the rewind restores a
## fire's scorch, a crater, a felled tree and a broken part. Real time on the game's 60 Hz physics (~60 s).

var t
var g
var C
var P
var W
var I
var lake := Vector3.INF      # a point of open water in the flooded trial lake (≥ 3 m deep)
var shore := Vector3.INF     # dry ground beside it
var runs := 0                # rewinds before this file


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("craft")
	P = g.sys("player")
	W = g.sys("world")
	I = g.sys("input")
	g.mode = "play"
	t.ok(C != null, "craft system")
	if C == null or P == null or W == null:
		return
	runs = int(C.rewind.stats.runs)
	_numbers()
	var was_flooded: bool = W.flooded
	await _find_lake()
	t.ok(lake != Vector3.INF, "found open water in the trial lake")
	if lake == Vector3.INF:
		W.set_flooded(was_flooded)
		return
	await _float()
	await _raft_gust()
	await _thread()
	await _knots()
	await _trees_and_rewind()
	await _site()
	W.set_flooded(was_flooded)


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _numbers() -> void:
	t.eq(float(CraftData.THREAD.RANGE), 20.0, "THREAD.RANGE (web)")
	t.eq(float(CraftData.KNOT.REACH), 0.35, "KNOT.REACH (web)")
	t.eq(float(CraftData.SAIL.GUST), 2.5, "SAIL.GUST (web)")
	t.eq(float(CraftData.REWIND.DUR), 1.8, "REWIND.DUR (web)")
	var s: Dictionary = CraftModels.spec("log")
	t.ok(absf(float(s.mass) - 23.0) < 4.0, "log mass ≈ web hull (0.55 × 0.42 m³ × 100): %.1f" % float(s.mass))
	for part in ["log", "log_short", "plank"]:
		var timber := CraftModels.spec(part)
		var a := timber.build.call() as MeshInstance3D
		var b := timber.build.call() as MeshInstance3D
		t.ok(a != null and b != null and a.mesh == b.mesh, part + " shares one cut, not per-spawn geometry")
		if not a or not b:
			continue
		var span := a.mesh.get_aabb().size
		var error: Vector3 = (span * 0.5 - timber.half).abs()
		t.ok(error[error.max_axis_index()] < 0.006, part + " both tips and the cross section fit the collider")
		var normals: PackedVector3Array = a.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var valid := true
		for n in normals:
			valid = valid and n.is_normalized()
		t.ok(valid, part + " all cut faces have unit normals")
		a.free()
		b.free()
	var sl: Dictionary = CraftModels.spec("sail")
	t.ok(absf(float(sl.mass) - 22.0) < 1.0, "sail mass = web (0.07 × shrunk box × 100): %.1f" % float(sl.mass))


func _find_lake() -> void:
	W.set_flooded(true)
	# as the trailer's c02 / c04: from the trial lake out to its north shore
	var o := Vector3(1725, 0, -48)
	var out := Vector3(1690 - 1725, 0, -205 + 48).normalized()
	var rs := -1.0
	var r := 0.0
	while r < 300.0:
		if W.height_at(o.x + out.x * r, o.z + out.z * r) > 0.3:
			rs = r
			break
		r += 0.5
	if rs < 0.0:
		return
	shore = o + out * (rs + 2.6)
	shore.y = W.height_at(shore.x, shore.z)
	r = rs
	while r > 0.0:
		var x := o.x + out.x * r
		var z := o.z + out.z * r
		var ok := true
		for d in [Vector2.ZERO, Vector2(8, 0), Vector2(-8, 0), Vector2(0, 8), Vector2(0, -8)]:
			if W.height_at(x + d.x, z + d.y) > -3.5:
				ok = false
		if ok:
			lake = Vector3(x, 0, z)
			break
		r -= 1.0
	P.teleport(shore + Vector3(0, 0.1, 0))
	W.settle(shore)
	await _ticks(10)
	print("  lake at %s (%.1f m from shore), shore %s" % [lake, rs - r, shore])


func _float() -> void:
	# the natural breeze turns and swells with the time, and drives what floats: this is about the water, in a light air
	var E = g.sys("elements")
	for i in (2000 if E else 0):
		if E.weather.breeze.length() < 1.9:
			break
		E.time += 4.0
		E.weather.update(0.0)
	var lg: CraftPart = C.spawn("log", lake + Vector3(0, 1.2, 0), {"yaw": 0.4})
	await _ticks(300)
	var wl: float = lg.water_level()
	t.ok(absf(wl) < 0.01, "log water level = sea level (%.2f)" % wl)
	t.ok(lg.submerged > 0.35 and lg.submerged < 0.75, "a log floats about half under (wood 0.55): %.2f" % lg.submerged)
	t.ok(lg.linear_velocity.length() < 1.0, "the log settles on the water, up and down with its waves (%.2f m/s)" % lg.linear_velocity.length())
	var crate: CraftPart = C.spawn("crate", lake + Vector3(3, 1.2, 0))
	var ball: CraftPart = C.spawn("iron_ball", lake + Vector3(-3, 1.2, 0))
	await _ticks(240)
	t.ok(crate.global_position.y > -0.5, "a wooden crate floats (y %.2f)" % crate.global_position.y)
	t.ok(ball.global_position.y < -1.0, "an iron ball sinks (y %.2f)" % ball.global_position.y)
	# a cube of wood (0.55) really rests tilted on an edge; it must not roll over and over
	t.ok(crate.angular_velocity.length() < 0.5, "the crate settles on the water (spin %.2f)" % crate.angular_velocity.length())
	for p in [lg, crate, ball]:
		C.remove_part(p)


## A 6-log raft with a sail: one gust of her wind sends it running and it stays upright, no faster than the web's
## formula allows (each part gets ≤ SAIL.GUST m/s, then the water drag slows it).
func _raft_gust() -> void:
	# the breeze is pinned still: it turns with the time since boot (systems/elements/weather.gd update), so alone the
	# gust met a helping breeze and in the suite another one; the bound below measures her gust, not the day's wind
	var wx = g.sys("weather")
	if wx and wx.has_method("force"):
		wx.force({"cover": 0.36, "rain": 0.0, "warmth": 0.32, "wind": 0.0})
	var yaw := 0.7
	var R: Dictionary = C.build_raft(lake + Vector3(0, 0.15, 0), 6, yaw, true)
	t.eq(R.logs.size(), 6, "raft: six logs")
	t.ok(R.sail != null, "raft: a sail")
	t.eq(C.assembly_of(R.logs[0]).size(), 7, "raft: every part tied into one assembly")
	await _ticks(240)
	var sail: CraftPart = R.sail
	var mid: CraftPart = R.logs[2]
	t.ok(sail.global_basis.y.dot(Vector3.UP) > 0.96, "raft floats upright at rest (sail up·UP %.3f)" % sail.global_basis.y.dot(Vector3.UP))
	t.ok(mid.submerged > 0.2 and mid.submerged < 0.9, "raft logs ride in the water (%.2f under)" % mid.submerged)
	var fwd := Basis(Vector3.UP, yaw).z
	var start := mid.global_position
	var n: int = C.gust(sail.global_position - fwd * 6.0, fwd, false)
	t.eq(n, 1, "her gust catches the sail")
	var vmax := 0.0
	var tilt_min := 1.0
	for i in 300:
		await t.physics_frame
		var v := Vector2(mid.linear_velocity.x, mid.linear_velocity.z).length()
		vmax = maxf(vmax, v)
		tilt_min = minf(tilt_min, sail.global_basis.y.dot(Vector3.UP))
	var moved: float = (mid.global_position - start).dot(fwd)
	print("  raft gust: vmax %.2f m/s, moved %.2f m in 5 s, min up·UP %.3f" % [vmax, moved, tilt_min])
	t.ok(moved > 1.0, "the raft runs forward after one gust (%.2f m)" % moved)
	t.ok(tilt_min > cos(deg_to_rad(20.0)), "the raft stays upright through the gust (min tilt %.1f°)" % rad_to_deg(acos(clampf(tilt_min, -1, 1))))
	t.ok(vmax <= float(CraftData.SAIL.GUST) * 0.75 + 1.0, "no faster than the web gust (Δv ≤ %.2f + breeze): %.2f" % [float(CraftData.SAIL.GUST) * 0.75, vmax])
	for p in C.assembly_of(mid):
		C.remove_part(p)
	if wx and wx.has_method("force"):
		wx.force(null)


var _blows: Array = []


func _thread() -> void:
	g.on("physics:impact", func(e): _blows.append(e))
	var at := shore + Vector3(0, 0, 0)
	P.teleport(at + Vector3(0, 0.1, 0))
	await _ticks(20)
	var lp := at + Vector3(3.0, 0, 1.0)
	lp.y = W.height_at(lp.x, lp.z) + 0.5
	var lg: CraftPart = C.spawn("log", lp)
	await _ticks(60)
	C.set_aim(lg.global_position, lg)
	t.ok(C.grab(lg), "the thread catches a log")
	t.eq(C.mode, "hold", "thread mode hold")
	t.ok(lg.held, "the log is held")
	if P.actor and P.actor.has("cast_channel"):
		t.eq(P.actor.upper_state, "cast_channel", "lifting uses the focus loop")
	var h: Vector3 = C.hand()
	# lift: aim up in front of her
	C.set_aim(h + Vector3(2.0, 3.0, 1.0) * 3.0)
	await _ticks(60)
	t.ok(lg.global_position.y > lp.y + 2.0, "lift: the log rises along her aim (%.2f → %.2f)" % [lp.y, lg.global_position.y])
	# swing: sweep the aim round her
	var a0 := atan2(lg.global_position.x - h.x, lg.global_position.z - h.z)
	for i in 60:
		var a := a0 + i / 60.0 * 1.6
		C.set_aim(h + Vector3(sin(a), 0.5, cos(a)) * 8.0)
		await t.physics_frame
	await _ticks(20)
	t.ok(absf(float(P.move_mul) - float(CraftData.THREAD.WALK)) < 0.001, "she walks at THREAD.WALK while carrying (%.2f)" % float(P.move_mul))
	var a1 := atan2(lg.global_position.x - h.x, lg.global_position.z - h.z)
	t.ok(absf(angle_difference(a0, a1)) > 1.0, "swing: the log follows the aim round her (%.2f rad)" % absf(angle_difference(a0, a1)))
	var d: float = lg.global_position.distance_to(h)
	t.ok(d >= float(CraftData.THREAD.DIST_MIN) - 0.5 and d <= float(CraftData.THREAD.DIST_MAX) + 0.5, "carried at a thread distance (%.2f m)" % d)
	C.release(false)
	t.ok(not lg.held and C.mode == "aim", "let go")
	t.ok(not C.ready_to_tie, "the knot grace window ends on release")
	if P.actor:
		t.ok(P.actor.upper_state != "cast_channel", "releasing frees both hands before a conversation")
	await _ticks(2)
	t.ok(float(P.move_mul) == 1.0, "full stride once the part is let go")
	await _ticks(90)
	t.ok(lg.global_position.y < W.height_at(lg.global_position.x, lg.global_position.z) + 1.5, "the log falls back to the ground")
	t.ok(_blows.any(func(e): return e.body == lg and e.speed > 3.0 and e.pos.distance_to(lg.global_position) < 6.0), "its blow on the ground is announced, so that it sounds")
	if P.actor and P.actor.has("hit"):
		C.grab(lg)
		P.play_action("hit")
		C.drop()
		t.eq(P.actor.upper_state, "hit", "putting the thread away never cancels a newer action")
	C.drop()
	C.clear_aim()
	C.remove_part(lg)


func _knots() -> void:
	var at := shore
	var a_pos := at + Vector3(2.5, 0, -1.5)
	a_pos.y = W.height_at(a_pos.x, a_pos.z) + 0.4
	var b_pos := a_pos + Vector3(0, 0, 0.75)
	b_pos.y = W.height_at(b_pos.x, b_pos.z) + 0.4
	var a: CraftPart = C.spawn("log", a_pos, {"yaw": PI / 2})
	var b: CraftPart = C.spawn("log", b_pos, {"yaw": PI / 2})
	await _ticks(90)
	C.set_aim(a.global_position, a)
	t.ok(C.grab(a), "catch the first log")
	# hold it just beside the other one
	var want: Vector3 = b.global_position + (a.global_position - b.global_position).normalized() * 0.68
	var h: Vector3 = C.hand()
	if C.holding:
		C._hold.dist = h.distance_to(want)
	C.set_aim(want)
	var seen := 0
	for i in 90:
		await t.physics_frame
		seen = maxi(seen, int(C.stats_row().preview))
	t.ok(seen > 0, "knots show where the held log would tie (magnet within %.2f m)" % float(CraftData.KNOT.REACH))
	var drift := Vector2(a.drive_pos.x - want.x, a.drive_pos.z - want.z)
	t.ok(drift.length() < 0.01, "a steady reticle holds the same spot through the wrist raise and turn (%.3f m)" % drift.length())
	var mana0: float = P.mana
	t.ok(C.ready_to_tie, "the prompt agrees with a magnet release")
	C._draw(0.10)
	t.ok(C._latched and C._filament > 0.9 and C.knots.count > 0, "live knot, visible clasp and thread agree")
	var last := float(C._last_chime)
	C._draw(0.10)
	t.eq(C._last_chime, last, "no repeated chime while hovering")
	if C._preview_n > 0:
		# Stay within the same simulation frame to test the release window
		# without a second physics query replacing the contact.
		C._kept_n = C._preview_n
		for i in C._preview_n:
			C._copy_pv(C._preview[i], C._kept[i])
		C._preview_n = 0
		C._keep_t = 0.12
		C._draw(0.01)
		t.ok(C.ready_to_tie and C.knots.count >= C._kept_n, "last contact remains visible throughout grace")
	var made: int = C.release(true)
	t.ok(not C._latched and C._filament == 0.0, "put away the clasp on release")
	if P.actor:
		t.ok(P.actor.upper_state != "cast_channel", "the knot does not leave a spell loop playing")
	t.ok(made >= 1, "letting go ties the logs (%d knot)" % made)
	t.ok(P.mana <= mana0 - float(CraftData.KNOT.MANA) + 0.5, "a knot costs KNOT.MANA")
	t.eq(C.assembly_of(a).size(), 2, "the two logs are one assembly")
	await _ticks(60)
	var gap0: float = a.global_position.distance_to(b.global_position)
	C.set_aim(a.global_position, a)
	C.grab(a)
	t.eq(C._hold.set.size(), 2, "catching one carries the whole assembly")
	t.ok(a._highlight and b._highlight, "both branches glow while carried")
	C.set_aim(C.hand() + Vector3(0, 2.0, 0) + (a.global_position - C.hand()))
	await _ticks(60)
	t.ok(absf(a.global_position.distance_to(b.global_position) - gap0) < 0.08, "the knot holds while carried")
	t.ok(b.global_position.y > W.height_at(b.global_position.x, b.global_position.z) + 0.8, "the tied log comes along up")
	var n: int = C.snip(a)
	t.ok(n >= 1, "snip cuts the knot")
	t.eq(C.assembly_of(a).size(), 1, "after the snip they are apart")
	C.release(false)
	C.drop()
	C.clear_aim()
	await _ticks(30)
	t.ok(not a._highlight and not b._highlight, "dropping a split bundle clears both materials")
	C.remove_part(a)
	C.remove_part(b)


## Something solid of the world's (not a part, not her) at p: the trunk colliders.
func _solid_at(p: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p
	q.collision_mask = 1
	for h in C.root.get_world_3d().direct_space_state.intersect_point(q, 8):
		if not (h.get("collider") is CraftPart) and not (h.get("collider") is CharacterBody3D):
			return true
	return false


## A burn ({x, z, r, s}, s ≥ 0.08) or a crater ([x, z, r, depth], |depth| ≥ 0.3) within r of p: what the rewind scans.
func _ground_near(list: Array, p: Vector3, r: float) -> bool:
	for e in list:
		var x: float = float(e.x) if e is Dictionary else float(e[0])
		var z: float = float(e.z) if e is Dictionary else float(e[1])
		var on: bool = float(e.s) >= 0.08 if e is Dictionary else absf(float(e[3])) >= 0.3
		if on and Vector2(x - p.x, z - p.z).length() < r:
			return true
	return false


## A real tree of the baked world falls (hidden instance, trunk collider off, logs, a stump) and the 溯光 stands it up
## again; then a charred tree, a scorch, a crater (magic's ground, or craft's stand-in without magic) and a broken crate
## are rewound.
func _trees_and_rewind() -> void:
	var restored := []
	g.on("craft:restored", func(e): restored.append(str(e.kind) + ":" + str(e.sub)))
	C.learn("rewind", true)
	var tr := {}
	var bd := INF
	for x in C.trees_near(shore, 80.0):
		var free: bool = not C.trees._guarded(x.pos.x, x.pos.z) and not C.trees.ancient(C.trees.find(x.pos, 1.0))
		if float(x.height) > 4.0 and free and x.pos.distance_to(shore) < bd:   # (not one that stands guard over a camp or a place)
			bd = x.pos.distance_to(shore)
			tr = x
	t.ok(not tr.is_empty(), "a standing tree of the baked world near the lake")
	if tr.is_empty():
		return
	var tp: Vector3 = tr.pos
	var stand := tp + Vector3(5.0, 0, 0)
	stand.y = W.height_at(stand.x, stand.z)
	P.teleport(stand + Vector3(0, 0.1, 0))
	W.settle(stand)
	await _ticks(30)
	var td: Dictionary = C.trees.find(tp, 1.0)
	# the instance chunk streams in on the world's own schedule
	for i in 300:
		if W.is_loaded("instances", td.key) and W.is_loaded("colliders", td.key):
			break
		await t.physics_frame
	var own: Dictionary = C.trees.drawn(td)
	t.ok(not own.is_empty() and own.xf.is_equal_approx(td.xf), "the tree she stands at is the one the world draws")
	t.ok(_solid_at(tp + Vector3(0, 1.2, 0)), "the trunk has its collider")
	t.ok(C.fell_tree(tp, Vector3(0, 0, 1)), "the tree is felled")
	var rec = C.trees.wrecks.get(td.id)
	t.ok(rec != null, "a wreck record keeps it for the rewind")
	t.ok(not _solid_at(tp + Vector3(0, 1.2, 0)), "the felled trunk's collider is off")
	t.ok(C.trees.drawn(td).xf.basis.y.length() < 0.01, "the standing tree is hidden")
	# it falls as a Jolt body hinged at the stump (systems/physics notes): tilting under gravity mid-fall
	var body = rec.get("body")
	t.ok(body is RigidBody3D, "the trunk falls as a rigid body")
	var fall_dur := 1.1 + float(tr.height) * 0.06
	await _ticks(int(fall_dur * 0.5 * 60.0))
	if body is RigidBody3D and is_instance_valid(body):
		var tilt := rad_to_deg((body as RigidBody3D).global_basis.y.angle_to(Vector3.UP))
		var lean := (body as RigidBody3D).global_basis.y.dot(Vector3(0, 0, 1))
		t.ok(tilt > 8.0 and tilt < 85.0 and lean > 0.0, "half way it leans the way it was felled (%.0f°)" % tilt)
		print("  craft: tree h %.1f m, %.0f° at half its %.2f s fall" % [float(tr.height), tilt, fall_dur])
	await _ticks(int((fall_dur * 0.5 + 0.8) * 60.0))
	t.ok(rec.logs.size() >= 1, "it lands as logs (%d)" % rec.logs.size())
	var lt := float(rec.get("land_t", -1.0))
	t.ok(lt > fall_dur * 0.5 and lt < fall_dur + 0.29, "its crown strikes the ground in about the web's time (%.2f s of %.2f)" % [lt, fall_dur])
	var reach := 0.0
	for lg in rec.logs:
		if is_instance_valid(lg):
			reach = maxf(reach, (lg.global_position - tp).dot(Vector3(0, 0, 1)))
	t.ok(reach > 1.0, "the logs lie where the trunk came down, out along the fall (%.1f m)" % reach)
	t.ok(rec.stump != null and is_instance_valid(rec.stump), "a stump stays")
	t.ok(C.trees_near(tp, 1.0).is_empty(), "a felled tree no longer stands")
	var logs: Array = rec.logs.duplicate()
	# 溯光 on the stump
	P.mana = P.max_mana
	var m0: float = P.mana
	t.ok(C.rewind.restore_at(tp + Vector3(0, 0, 1.2)), "the rewind takes the felled tree")
	t.eq(str(C.rewind.run.get("kind", "")), "flora", "rewind kind flora")
	var cost := roundf(16.0 + 2.0 * minf(10.0, maxf(1.2, float(td.trunk_r) * 3.0 + 0.8) + float(tr.height)))
	t.ok(absf((m0 - P.mana) - cost) < 1.0, "the rewind costs MANA + PER_M × min(10, size + height): %.0f (want %.0f)" % [m0 - P.mana, cost])
	await _ticks(20)
	t.ok(C.rewind._ring.visible, "the tick ring turns while it runs")
	await _ticks(int(float(CraftData.REWIND.DUR) * 60.0) + 30)
	t.ok(not C.trees.wrecks.has(td.id), "the tree stands again")
	t.ok(restored.has("flora:rise"), "craft:restored (flora, rise)")
	t.ok(_solid_at(tp + Vector3(0, 1.2, 0)), "its trunk collider is back")
	t.ok(C.trees.drawn(td).get("xf", Transform3D()).is_equal_approx(own.xf), "the world's tree is back")
	var gone := true
	for p in logs:
		if is_instance_valid(p) and p.alive:
			gone = false
	t.ok(gone, "its logs flew back into the trunk")
	t.ok(rec.stump == null, "the stump went with it")
	# a burnt-out tree gets its colours back
	t.ok(C.char_tree(tp), "fire chars a standing tree")
	t.ok(C.trees.drawn(td).tint.g < own.tint.g * 0.6, "and it shows")
	P.mana = P.max_mana
	t.ok(C.rewind.restore_at(tp + Vector3(0.6, 0, 0)), "the rewind takes the charred tree")
	await _ticks(int(float(CraftData.REWIND.DUR) * 60.0) + 30)
	t.ok(restored.has("flora:unchar") and not C.trees.wrecks.has(td.id), "the charred tree is whole again")
	var hale: Dictionary = C.trees.drawn(td)
	t.ok(hale.tint.is_equal_approx(own.tint) and hale.land.is_equal_approx(own.land), "its own colours are back")
	# a scorch and a crater: magic's burns / scars when magic is there, else craft's stand-in
	var S = C.rewind._src()
	var D = G.sys("elements").destruction if S != C.stand_in and G.sys("elements") else null
	t.ok(S == C.stand_in or D != null, "the rewind reads magic's ground when magic is there")
	var bp := stand + Vector3(-4.0, 0, 6.0)
	if D:
		D.scorch_star(bp.x, bp.z, 1.2, 1.6, 6, 1.0)
	else:
		S.burn(bp, 2.0, 1.0)
	t.ok(_ground_near(S.burns, bp, 2.0), "a scorch is on the ground")
	P.mana = P.max_mana
	t.ok(C.rewind.restore_at(bp), "the rewind takes a scorch")
	t.eq(str(C.rewind.run.get("kind", "")), "burn", "rewind kind burn")
	await _ticks(int(float(CraftData.REWIND.DUR) * 60.0) + 30)
	t.ok(not _ground_near(S.burns, bp, 2.0), "the scorch drained out of the ground")
	var cp := stand + Vector3(-5.0, 0, -6.0)
	if D:
		D.carve(cp.x, cp.z, 2.5, -1.2)
	else:
		S.crater(cp, 2.5, 1.2)
	t.ok(_ground_near(S.scars(), cp, 1.0), "a crater is dug")
	P.mana = P.max_mana
	t.ok(C.rewind.restore_at(cp), "the rewind takes a crater")
	t.eq(str(C.rewind.run.get("kind", "")), "crater", "rewind kind crater")
	await _ticks(int(float(CraftData.REWIND.DUR) * 60.0) + 30)
	t.ok(not _ground_near(S.scars(), cp, 1.0), "the crater's earth flowed back")
	# a broken crate gathers itself where it broke
	var crp := stand + Vector3(-2.0, 0, 3.0)
	crp.y = W.height_at(crp.x, crp.z) + 0.6
	var crate: CraftPart = C.spawn("crate", crp)
	await _ticks(60)
	var at := crate.global_position
	var nb0: int = C.rewind.broken.size()
	crate.break_apart({"by": "test"})
	t.eq(C.rewind.broken.size(), mini(nb0 + 1, C.rewind._keep()), "a broken part is remembered")
	P.mana = P.max_mana
	t.ok(C.rewind.restore_at(at), "the rewind takes the broken crate")
	await _ticks(int(float(CraftData.REWIND.DUR) * 60.0) + 30)
	var back := false
	for p in C.parts_near(at, 1.5):
		if p.type == "crate":
			back = true
			C.remove_part(p)
	t.ok(back, "the crate is whole again on the spot")
	t.ok(not C.rewind.restore_at(stand + Vector3(0, 0, -14.0)), "nothing to rewind on bare ground")
	t.eq(int(C.rewind.stats.runs) - runs, 5, "five rewinds ran")


## A craft site (web SITES mend_lake_road): near it the broken lantern post is remembered; the back-light stands it up
## again, the site is marked mended and craft:site is emitted.
func _site() -> void:
	var site: Dictionary = {}
	for s in CraftData.SITES:
		if str(s.id) == "mend_lake_road":
			site = s
	t.ok(not site.is_empty(), "the lake road's mending site (web SITES)")
	if site.is_empty():
		return
	var got := []
	g.on("craft:site", func(e): got.append(str(e.id)))
	var at := Vector3(float(site.x) + 6.0, 0, float(site.z))
	at.y = W.height_at(at.x, at.z)
	P.teleport(at + Vector3(0, 0.1, 0))
	await _ticks(90)
	var rec = null
	for r in C.rewind.sites:
		if r.get("site") == "mend_lake_road":
			rec = r
	t.ok(rec != null, "the broken post is remembered when she comes near")
	if rec == null:
		return
	P.mana = P.max_mana
	var sv = g.sys("save")
	var st0: int = sv.upgrade("stamina") if sv else 0
	var sd0: int = sv.item_count("stardust") if sv else 0
	var spot := Vector3(rec.x, rec.y, rec.z)
	t.ok(C.rewind.restore_at(spot), "the back-light takes the broken post")
	t.eq(str(C.rewind.run.get("kind", "")), "prop", "rewind kind prop (a site)")
	await _ticks(int(float(CraftData.REWIND.DUR) * 60.0) + 30)
	var post: CraftPart = null
	for p in C.parts_near(spot, 2.0):
		if p.type == "lantern_post":
			post = p
	t.ok(post != null and post.group == "fixed", "the lantern post stands again, fixed")
	t.ok(C.lessons.state().sites.has("mend_lake_road"), "the site is marked mended")
	t.ok(got.has("mend_lake_road"), "craft:site emitted")
	if sv:
		t.eq(sv.upgrade("stamina"), mini(5, st0 + 1), "mending pays a stamina level")
		t.eq(sv.item_count("stardust"), sd0 + 40, "and 40 stardust")
	await _ticks(90)
	var again := false
	for r in C.rewind.sites:
		if r.get("site") == "mend_lake_road":
			again = true
	t.ok(not again, "a mended site is not broken again")
	if post:
		C.remove_part(post)
