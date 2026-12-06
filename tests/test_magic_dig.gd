extends RefCounted
## systems/elements/destruction.gd (craters, heaps, slump, crater ponds, burns, the rewind hooks) on the baked world.
## Runs the destruction node on its own (systems/elements adds it as a child in the game).

const DS := preload("res://systems/elements/destruction.gd")


## A meadow point near the home anchor that magic may dig: outside every story guard, gentle, dry, off the paths.
static func find_spot(w, ds) -> Vector3:
	var home: Vector3 = w.anchor("home")
	for ring in [110.0, 130.0, 150.0, 170.0, 200.0, 240.0]:
		for k in 24:
			var a := float(k) / 24.0 * TAU
			var x := snappedf(home.x + cos(a) * ring, 2.0) + 0.5
			var z := snappedf(home.z + sin(a) * ring, 2.0) + 0.5
			if absf(x) > 2400.0 or absf(z) > 2400.0:
				continue
			var ok := true
			for d in [Vector2.ZERO, Vector2(14, 0), Vector2(-14, 0), Vector2(0, 14), Vector2(0, -14)]:
				var px: float = x + d.x
				var pz: float = z + d.y
				if w.carve_guard(px, pz) > 0.0 or w.height_at(px, pz) < 6.0 or w.ground_normal(px, pz).y < 0.97 \
						or w.water_level_at(px, pz) > -INF:
					ok = false
					break
			if ok and ds.river_dist(x, z, 60.0) > 60.0 and ds._line_dist("roads", x, z, 30.0) > 30.0:
				return Vector3(x, w.height_at(x, z), z)
	return Vector3.INF


## Heights on the 2 m cells of a square around p (half-size m metres).
static func grid(w, p: Vector3, m: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var x0 := snappedf(p.x - m, 2.0)
	var z0 := snappedf(p.z - m, 2.0)
	var n := int(2.0 * m / 2.0) + 1
	for j in n:
		for i in n:
			out.append(w.height_at(x0 + i * 2.0, z0 + j * 2.0))
	return out


## The worst rise between neighbouring cells beyond the slump limit around p (m).
static func wall_excess(w, p: Vector3, m: float) -> float:
	var worst := 0.0
	var x0 := snappedf(p.x - m, 2.0)
	var z0 := snappedf(p.z - m, 2.0)
	var n := int(m)
	for j in n:
		for i in n:
			var ax := x0 + i * 2.0
			var az := z0 + j * 2.0
			for o in [Vector2(2, 0), Vector2(0, 2), Vector2(2, 2), Vector2(-2, 2)]:
				var bx: float = ax + o.x
				var bz: float = az + o.y
				var dh: float = absf(w.height_at(ax, az) - w.height_at(bx, bz))
				var lim := maxf(1.45 * (o.length() / 2.0), absf(w.base_height_at(ax, az) - w.base_height_at(bx, bz)))
				worst = maxf(worst, dh - lim)
	return worst


static func max_diff(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var m := 0.0
	for i in mini(a.size(), b.size()):
		m = maxf(m, absf(a[i] - b[i]))
	return m


func physics(t, n := 3) -> void:
	for i in n:
		await t.physics_frame


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	if w == null or not w.ready_ok:
		t.fail("world not ready: no bake in assets/world?")
		return
	var ds = DS.new()
	t.root.add_child(ds)
	await t.frames(1)
	ds.clear()

	# ---- guards from the bake: home is a story place, the meadow is not
	t.ok(w.carve_guard(2220, 50) >= 0.999, "home is guarded (carve_guard %.2f)" % w.carve_guard(2220, 50))
	t.ok(w.carve_guard(-2160, -560) >= 0.999, "the City of Magic is guarded")
	t.ok(w.protection_at(2221, 49) >= 0.999 and w.protection_at(2300, 200) == 0.0, "protection_at: home 1, open land 0")
	var P := find_spot(w, ds)
	t.ok(P.is_finite(), "a meadow spot near home (%s)" % str(P))
	if not P.is_finite():
		ds.queue_free()
		return
	var pl = g.sys("player")
	if pl and pl.has_method("teleport"):
		pl.teleport(P + Vector3(0, 0, 24))
	await t.frames(5)
	w.settle(P)
	await physics(t)
	var before := grid(w, P, 30.0)
	var h0: float = w.height_at(P.x, P.z)
	var base_lip := 0.0
	for k in 16:
		var a := k / 16.0 * TAU
		base_lip = maxf(base_lip, w.height_at(P.x + cos(a) * 11.0, P.z + sin(a) * 11.0) - h0)

	# ---- a meteor-size crater: r 9, 4 m deep, rim 0.28
	var heard := []
	var on_def := func(e): heard.append(e)
	g.on("terrain:deformed", on_def)
	var t0 := Time.get_ticks_usec()
	var ev: Dictionary = ds.deform(P.x, P.z, 9.0, -4.0, {"rim": 0.28})
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	g.off("terrain:deformed", on_def)
	t.ok(not ev.is_empty() and heard.size() == 1 and absf(float(heard[0].r) - 13.05) < 0.01, "deform emits terrain:deformed (r %s)" % str(heard[0].r if heard.size() else null))
	t.ok(ev.has("x0") and ev.x0 < P.x - 13.0 and ev.x1 > P.x + 13.0, "event rectangle covers the crater + slump margin (%s..%s)" % [str(ev.get("x0")), str(ev.get("x1"))])
	var drop: float = h0 - w.height_at(P.x, P.z)
	t.ok(drop > 3.5 and drop < 4.05, "centre drops ~4 m (%.2f m)" % drop)
	t.ok(absf(w.deform_offset_at(P.x, P.z) + drop) < 0.02, "deform_offset_at = the drop (%.3f)" % w.deform_offset_at(P.x, P.z))
	t.ok(absf(w.base_height_at(P.x, P.z) - h0) < 0.001, "base_height_at keeps the baked ground")
	var lip := -INF
	for k in 32:
		var a := k / 32.0 * TAU
		for d in [9.5, 10.5, 11.5]:
			var x: float = P.x + cos(a) * d
			var z: float = P.z + sin(a) * d
			lip = maxf(lip, w.height_at(x, z) - w.base_height_at(x, z))
	t.ok(lip > 0.3, "the lip rises beyond r (%.2f m)" % lip)
	print("  [magic_dig] meteor crater deform: %.1f ms, slump passes %d" % [ms, ds.st.slump_passes])

	# walls no steeper than the slump limit (1.45 m per 2 m step, x√2 diagonally, or the land's own slope)
	var worst := wall_excess(w, P, 22.0)
	t.ok(worst < 0.02, "slump keeps every wall within the limit (worst excess %.3f m)" % worst)

	# the collider follows at once; the mesh after deform_flush
	await physics(t)
	var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(P.x, h0 + 40.0, P.z), Vector3(P.x, h0 - 40.0, P.z))
	var hit := space.intersect_ray(q)
	t.ok(not hit.is_empty() and absf(hit.position.y - w.height_at(P.x, P.z)) < 0.15, "a ray lands on the new crater floor (%s, floor %.2f)" % [str(hit.get("position")), w.height_at(P.x, P.z)])
	w.deform_flush()
	t.ok(w.stats().deform_tiles >= 1, "the touched tiles rebuilt")
	t.eq(ds.scars(), [[P.x, P.z, 9.0, 4.0]], "scars() lists the crater (depth > 0)")

	# ---- crater pond: fills below the lip, freezes into a sheet, thaws
	t.ok(ds.fill_pond(P.x, P.z, 1.0), "water fills the dry crater")
	var pond: Dictionary = ds.pond_at(P.x, P.z)
	t.ok(not pond.is_empty() and pond.level > w.height_at(P.x, P.z) + 0.15, "a pond stands in the bowl (%s)" % str(pond.get("level")))
	for i in 30:
		ds.fill_pond(P.x, P.z, 2.0)
	pond = ds.pond_at(P.x, P.z)
	var low_lip := INF
	for k in 16:
		var a := k / 16.0 * TAU
		var hi := -INF
		for d in range(1, 14):
			hi = maxf(hi, w.height_at(P.x + cos(a) * d, P.z + sin(a) * d))
		low_lip = minf(low_lip, hi)
	t.ok(pond.level <= low_lip - 0.2 and pond.level > w.height_at(P.x, P.z) + 2.0, "filled to just below the lowest lip (level %.2f, lip %.2f)" % [pond.level, low_lip])
	ds._ponds.update(0.016)
	t.ok(pond.node != null, "the pond draws")
	t.ok(ds.freeze_pond(P.x, P.z) and pond.frozen > 90.0, "ice freezes it (%.0f s)" % pond.frozen)
	await physics(t)
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(P.x + 1.0, h0 + 40.0, P.z), Vector3(P.x + 1.0, h0 - 40.0, P.z)))
	t.ok(not hit.is_empty() and absf(hit.position.y - (pond.level + 0.04)) < 0.05, "she can stand on the ice (%s, sheet %.2f)" % [str(hit.get("position")), pond.level + 0.04])
	t.ok(not ds.fill_pond(P.x, P.z, 1.0), "a frozen pond takes no more water")
	ds.thaw(P.x, P.z, 3.0)
	ds._ponds.update(0.05)
	t.ok(pond.frozen == 0.0 and pond.plat == RID(), "fire thaws it (the sheet goes)")
	var lv: float = pond.level
	ds._ponds.update(24.0)
	t.ok(pond.level < lv - 0.09, "filled water soaks away (%.2f → %.2f m)" % [lv, pond.level])

	# ---- burns: noted per 4 m cell, healed by the rewind
	ds.note_burn(P.x + 30.0, P.z, 3.0, 1.0)
	var near := 0
	for b in ds.burns:
		if Vector2(b.x - (P.x + 30.0), b.z - P.z).length() < 3.0 and b.s > 0.95:
			near += 1
	t.eq(near, 1, "note_burn remembers the scorch")
	t.ok(ds.burns.size() >= 2, "the crater rim burnt too (%d cells)" % ds.burns.size())
	t.eq(ds.unburn(P.x + 30.0, P.z, 2.0, 0.5), 0, "unburn above 0 only fades the mark")
	t.eq(ds.unburn(P.x + 30.0, P.z, 2.0, 0.0), 1, "unburn to 0 drops the cell")

	# ---- save / load round trip
	var saved: Dictionary = ds.save_state()
	var dug := grid(w, P, 30.0)
	t.eq(saved.stamps.size(), 1, "the save keeps the stamp")
	t.eq(saved.ponds.size(), 1, "the save keeps the pond")
	ds.clear()
	t.ok(max_diff(grid(w, P, 30.0), before) < 0.001, "clear() restores the baked land")
	t.eq(ds.scars(), [], "no scars after clear")
	ds.load_state(JSON.parse_string(JSON.stringify(saved)))
	t.ok(max_diff(grid(w, P, 30.0), dug) < 0.001, "load_state replays the same crater (max %.4f m)" % max_diff(grid(w, P, 30.0), dug))
	t.eq(ds.ponds.size(), 1, "the pond comes back")
	t.ok(ds.burns.size() >= 1, "the burns come back")

	# ---- the rewind: uncarve scales the crater, 0 restores the land
	t.eq(ds.uncarve(P.x, P.z, 0.8, 1.0), 1, "uncarve k 1 touches the crater")
	t.ok(max_diff(grid(w, P, 30.0), dug) < 0.001, "k 1 = as dug")
	ds.uncarve(P.x, P.z, 0.8, 0.6)
	var mid: float = h0 - w.height_at(P.x, P.z)
	t.ok(mid > 1.5 and mid < drop - 0.5, "k 0.6 = shallower (%.2f m)" % mid)
	ds.uncarve(P.x, P.z, 0.8, 0.0)
	t.ok(max_diff(grid(w, P, 30.0), before) < 0.02, "k 0 restores the heights (max %.4f m)" % max_diff(grid(w, P, 30.0), before))
	t.eq(ds.scars(), [], "the stamp leaves the save")
	ds._ponds.update(0.016)
	ds._ponds.update(0.016)
	t.eq(ds.ponds.size(), 0, "its pond drains with it")

	# ---- overlapping scars: uncarving one replays only its patch, exactly as a full replay
	ds.deform(P.x, P.z, 6.0, -2.5)
	ds.deform(P.x + 10.0, P.z, 5.0, -2.0, {"rim": 0.3})
	ds.deform(P.x + 5.0, P.z + 6.0, 3.6, 1.1, {"rim": 0.0})
	var C := Vector3.INF
	for o in [Vector3(-60, 0, 0), Vector3(0, 0, 60), Vector3(0, 0, -60), Vector3(60, 0, 0)]:
		if w.carve_guard(P.x + o.x, P.z + o.z) == 0.0 and w.carve_guard(P.x + o.x * 1.15, P.z + o.z * 1.15) == 0.0 \
				and w.height_at(P.x + o.x, P.z + o.z) > 2.0:
			C = P + o
			break
	ds.deform(C.x, C.z, 4.0, -1.5)
	var all: Array = ds.stamp_list().duplicate(true)
	t.eq(all.size(), 4, "four stamps %s" % str(all))
	ds.uncarve(P.x + 10.0, P.z, 0.8, 0.0)
	var mid_pc := (P + C) * 0.5
	var patched := grid(w, mid_pc, 55.0)
	var rest := [all[0], all[2], all[3]]
	ds.clear()
	ds.load_state({"stamps": rest})
	var full := grid(w, mid_pc, 55.0)
	t.ok(max_diff(patched, full) < 1e-4, "patch replay = full replay (max %.6f m)" % max_diff(patched, full))
	t.eq(ds.stamp_list(), rest, "the other stamps stay")

	# ---- a narrow deep pit (r 2.4, 4 m) slumps into a bowl she can walk out of
	ds.clear()
	var sp0: int = ds.st.slump_passes
	ds.deform(P.x, P.z, 2.4, -4.0, {"rim": 0.42})
	worst = wall_excess(w, P, 12.0)
	t.ok(ds.st.slump_passes > sp0 and worst < 0.02, "the pit's walls slump (%d passes, worst excess %.3f m)" % [ds.st.slump_passes - sp0, worst])

	# ---- the blast rules
	ds.clear()
	var Q := Vector3(P.x, w.height_at(P.x, P.z) + 0.5, P.z)
	ds.blast("fire", Q, 2.6, 1.0)
	await t.frames(2)
	t.eq(ds.scars().size(), 0, "a small fire bolt only scorches")
	g.emit("element:applied", {"element": "fire", "pos": Q, "radius": 6.0, "power": 1.4, "team": "player", "info": {"kind": "big"}})
	await t.frames(2)
	var sc: Array = ds.scars()
	t.ok(sc.size() == 1 and absf(sc[0][2] - 2.85) < 0.01 and absf(sc[0][3] - 0.85) < 0.01, "a charged fire blast digs r 2.85, 0.85 m (%s)" % str(sc))
	ds.blast("thunder", Vector3(Q.x + 20.0, NAN, Q.z), 2.0, 1.0)
	await t.frames(2)
	t.ok(ds.scars().size() == 2 and absf(ds.scars()[1][2] - 1.6) < 0.01, "a thunder strike digs r 1.6")
	var tx := roundf((Q.x + 20.0) * 4.0) / 4.0
	var tz := roundf(Q.z * 4.0) / 4.0
	var offs := []
	for i in 40:
		ds.blast("thunder", Vector3(Q.x + 20.0, NAN, Q.z), 4.0, 2.0)
		await t.frames(1)
		offs.append(snappedf(w.deform_offset_at(tx, tz), 0.01))
	t.ok(offs[-1] < offs[0] - 0.2, "repeated great strikes drill deeper (%s)" % str(offs.slice(0, 40, 6)))
	t.ok(offs.min() > -2.2 - 0.06 and absf(offs[-1] - offs[-2]) <= 0.011, "and close in on the 2.2 m cap, never past it (%.2f m)" % offs.min())
	var n0: int = ds.scars().size()
	ds.blast("fire", Vector3(Q.x - 25.0, NAN, Q.z), 6.0, 1.4, {"team": "enemy"})
	await t.frames(2)
	t.eq(ds.scars().size(), n0, "enemy magic never reshapes the land")
	var hp: Vector3 = w.anchor("home")
	ds.blast("fire", Vector3(hp.x + 30.0, NAN, hp.z + 30.0), 6.0, 1.4)
	await t.frames(2)
	t.ok(ds.scars().size() == n0 and ds.st.skipped >= 1, "home is never dug")
	var E := Q + Vector3(-20, 0, 12)
	E.y = w.height_at(E.x, E.z) + 1.0
	g.emit("element:applied", {"element": "earth", "pos": E, "radius": 2.8, "power": 1.0, "team": "player", "info": {"heavy": true, "no_ground": true}})
	await t.frames(2)
	sc = ds.scars()
	t.ok(sc.size() == n0 + 1 and absf(sc[-1][2] - 3.6) < 0.01 and sc[-1][3] < 0.0, "a rock pillar heaves a mound (%s)" % str(sc[-1]))
	t.eq(ds.remnants.size(), 1, "broken rock lies on the heave")
	var M := Q + Vector3(40, 0, -20)
	ds.deform(M.x, M.z, 9.0, -4.0, {"rim": 0.28})
	g.emit("spell:meteor", {"pos": Vector3(M.x, w.height_at(M.x, M.z), M.z), "crater": true})
	var b0: int = ds.st.blasts
	await t.frames(2)
	t.eq(ds.st.blasts, b0 + 1, "spell:meteor runs the meteor rule")

	# ---- the lists the craft rewind reads
	t.ok(ds.burns.size() > 0 and ds.burns[0].has("s"), "burns: [{x, z, r, s}]")
	var fs := []
	t.ok(ds.scar_feed(Q.x, Q.z, fs) >= 2 and fs[0] is Vector4, "scar_feed gives the grass its bare discs (%d)" % fs.size())
	var stt: Dictionary = ds.stats()
	t.ok(stt.scars == ds.scars().size() and stt.carves >= 4, "stats %s" % str(stt))
	ds.clear()
	t.eq(w.stats().deform_tiles, 0, "clear() leaves no deform")
	ds.queue_free()
	await t.frames(1)
