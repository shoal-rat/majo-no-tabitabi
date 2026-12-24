class_name TrialRings
extends RefCounted
## Ring courses between landmarks (web src/gameplay/wilds-rings.js, data RINGS / RING_PAY in data/gen/wilds.json).
## No menu, no countdown: the first ring of each course always hangs in the air as an invitation; flying through it on
## the broom starts the clock. The next ring glows (the others dim to 0.15), a compass marker (layer "race") points to
## it, the HUD tracker shows the time every 0.1 s. Best time + best medal in state.wilds.rings[id] = {best, medal}
## (medal 0 gold .. 3 none); a better medal pays the difference of RING_PAY. Given up when she is off the broom > 4 s,
## > 320 m from the next ring or > 300 s. Not right after a finish (3 s). Events race:start {id, kind} /
## race:finish {id, kind, time, best, medal} | {id, kind, time: null, aborted: true} (the web names; quests re-push their tracker).
## A course she has a medal on has more to it (kind): "night" backwards through the lit last ring, "rival" against the letter
## carrier, and her best run as a ghost: ring_company.gd. Their records are kept under "<id>:<kind>", with the best run's trace.
##
## The gate (web makeWitchRing): the sculpted willow hoop (sculpt ring_willow, hoop radius 3.6 m, scaled to the course
## radius) and a soft gold additive glow inside it (a thin core torus + a halo fading inward, vertex colours). Strength
## = 2.2 × ((active ? 1 : 0.15) + pulse × 2), a pass pulses (×3) and swells it (×1.25) for ~0.7 s.

const MEDALS := ["gold", "silver", "bronze"]
const RING_R := 3.6
const STR := 2.2
const GOLD := Color(1.0, 0.8, 0.46)
const OFF_BROOM := 4.0
const FAR := 320.0
const SLOW := 300.0
const REARM := 3.0
const Company := preload("res://systems/trials/ring_company.gd")

var T                       # the trials system
var courses: Array = []     # [{def, rings: [{pos, normal, node, glow, pulse, active}], len}]
var run = null              # {c, kind, key, seq (its rings in the order they are flown), dir (1 | -1 against their normals), t, next, off_t}
var company                 # ring_company.gd: the ghost, the night lights, the letter carrier
var time := 0.0
var _hud_t := 0.0
var _last_end := -99.0
var _prev := Vector3.INF
var _root: Node3D
var _pulsing: Array = []
static var _glow_mesh: ArrayMesh
static var _glow_mat: ShaderMaterial


func _init(trials) -> void:
	T = trials


func build(parent: Node3D) -> void:
	_root = Node3D.new()
	_root.name = "rings"
	parent.add_child(_root)
	var W = G.sys("world")
	for def in T.wd().get("RINGS", []):
		var pts: Array = []
		for r in def.rings:
			var x := float(r[0])
			var z := float(r[1])
			var h: float = W.height_at(x, z) if W else 0.0
			pts.append(Vector3(x, maxf(h, 0.0) + float(r[2]), z))
		var rings: Array = []
		for i in pts.size():
			var pos: Vector3 = pts[i]
			var n := Vector3.ZERO
			if i < pts.size() - 1:
				n = (pts[i + 1] - pos).normalized()
			else:
				n = (pos - pts[i - 1]).normalized()
			if i > 0 and i < pts.size() - 1:
				n = (n + (pos - pts[i - 1]).normalized()).normalized()
			var rec := {"pos": pos, "normal": n, "node": null, "glow": null, "pulse": 0.0, "active": true}
			_make_gate(rec, float(def.radius), str(def.id), i)
			rec.node.visible = i == 0
			rings.append(rec)
		var length := 0.0
		for i in range(1, pts.size()):
			length += (pts[i] as Vector3).distance_to(pts[i - 1])
		courses.append({"def": def, "rings": rings, "len": length})
	company = Company.new(self)


# ---- the gate ----------------------------------------------------------------------------------------------------------

func _make_gate(rec: Dictionary, radius: float, id: String, i: int) -> void:
	var g := Node3D.new()
	g.name = "%s_%d" % [id, i]
	var s := radius / RING_R
	var body := TrialSculpt.make("ring_willow", {"k": 2.5, "cast": false, "name": "witchRing"})
	if body == null:
		body = _fallback_hoop()
	body.scale = Vector3.ONE * s
	g.add_child(body)
	var glow := MeshInstance3D.new()
	glow.name = "raceRingGlow"
	glow.mesh = _glow_geo()
	glow.material_override = _glow_material()
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.scale = Vector3.ONE * s
	g.add_child(glow)
	var n: Vector3 = rec.normal
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	g.transform = Transform3D(Basis.looking_at(-n, up), rec.pos)   # +z along the course (web lookAt)
	_root.add_child(g)
	rec.node = g
	rec.glow = glow
	rec.scale = s
	_apply(rec)


func _apply(rec: Dictionary) -> void:
	var k: float = STR * ((1.0 if rec.active else 0.15) + float(rec.pulse) * 2.0)
	var gm: MeshInstance3D = rec.glow
	if gm:
		MvDrawParam.put(gm, "strength", k)
		gm.scale = Vector3.ONE * float(rec.get("scale", 1.0)) * (1.0 + float(rec.pulse) * 0.25)


func _set_active(rec: Dictionary, on: bool) -> void:
	rec.active = on
	_apply(rec)


func _pass_pulse(rec: Dictionary) -> void:
	rec.pulse = 1.0
	if not _pulsing.has(rec):
		_pulsing.append(rec)
	_apply(rec)


## web ringGlowGeo: the core (a thin torus just inside the willow) + the halo band fading to nothing toward the middle.
static func _glow_geo() -> ArrayMesh:
	if _glow_mesh:
		return _glow_mesh
	var pos := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var S := 72
	var TT := 6
	var rc_big := RING_R - 0.1
	var rc := 0.045
	for i in S + 1:
		for j in TT + 1:
			var a := float(i) / S * TAU
			var b := float(j) / TT * TAU
			var rr := rc_big + rc * cos(b)
			pos.append(Vector3(cos(a) * rr, sin(a) * rr, rc * sin(b)))
			col.append(GOLD)
	for i in S:
		for j in TT:
			var a := i * (TT + 1) + j
			var c := a + TT + 1
			idx.append_array([a, c, a + 1, a + 1, c, c + 1])
	var o := pos.size()
	var r0 := RING_R - 0.62
	var r1 := RING_R - 0.12
	for i in S + 1:
		var a := float(i) / S * TAU
		pos.append(Vector3(cos(a) * r0, sin(a) * r0, 0))
		pos.append(Vector3(cos(a) * r1, sin(a) * r1, 0))
		col.append(Color.BLACK)
		col.append(GOLD * 0.32)
	for i in S:
		var a := o + i * 2
		idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	_glow_mesh = ArrayMesh.new()
	_glow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _glow_mesh


static func _glow_material() -> ShaderMaterial:
	if _glow_mat == null:
		_glow_mat = TrialSculpt.glow_material(Color.WHITE, 1.0, {"additive": true, "vertex_color": true})
	return _glow_mat


## no sculpt: a plain torus of brass (web factories makeRaceRing)
func _fallback_hoop() -> Node3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = RING_R - 0.12
	tm.outer_radius = RING_R + 0.12
	mi.mesh = tm
	mi.rotation.x = PI / 2
	mi.material_override = TrialSculpt.toon(Color("#a4824f"), {"surface": "metal"})
	var g := Node3D.new()
	g.add_child(mi)
	return g


# ---- state -------------------------------------------------------------------------------------------------------------

func rec(id: String):
	var w = T.wstate()
	var r = w.get("rings", {}).get(id) if w else null
	return r if r is Dictionary else null


func idle() -> void:
	for c in courses:
		for i in c.rings.size():
			var r: Dictionary = c.rings[i]
			r.node.visible = run == null and (i == 0 or i == c.rings.size() - 1 and company.lit(c))
			_set_active(r, true)


func start() -> void:
	if run != null:
		finish(false, "far")
	if company:
		company.reset()
	idle()
	_prev = Vector3.INF


func crossed(r: Dictionary, from: Vector3, to: Vector3, radius: float, dir := 1.0) -> bool:
	var rp: Vector3 = r.pos
	if to.distance_to(rp) < radius * 0.9:
		return true
	var n: Vector3 = r.normal * dir
	var d0: float = (from - rp).dot(n)
	var d1: float = (to - rp).dot(n)
	if d0 > 0.0 or d1 < 0.0:
		return false
	var f: float = 0.0 if d0 == d1 else d0 / (d0 - d1)
	return from.lerp(to, f).distance_to(rp) < radius * 1.2


func _entered(c: Dictionary, r: Dictionary, p: Vector3, dir: float) -> bool:
	return absf(p.x - r.pos.x) < 30.0 and absf(p.z - r.pos.z) < 30.0 and crossed(r, _prev, p, float(c.def.radius), dir)


func begin(c: Dictionary, kind := "") -> void:
	var seq: Array = c.rings
	if kind == "night":
		seq = c.rings.duplicate()
		seq.reverse()
	run = {"c": c, "kind": kind, "key": str(c.def.id) + (":" + kind if kind != "" else ""), "seq": seq, "dir": -1.0 if kind == "night" else 1.0,
		"t": 0.0, "next": 1, "off_t": 0.0}
	for i in seq.size():
		seq[i].node.visible = true
		_set_active(seq[i], i == 1)
	for o in courses:
		if o != c:
			for r in o.rings:
				r.node.visible = false
	var r0: Dictionary = seq[0]
	_pass_pulse(r0)
	T.sfx("race_ring", {"pos": r0.pos})
	T.sfx("whoosh", {"vol": 0.6})
	T.toast(T.tt("toast.ringStart", {"name": _name(str(c.def.id), kind)}), {"icon": "flag", "dur": 2.6})
	company.begin(run)
	G.emit("race:start", {"id": str(c.def.id), "kind": kind})
	_marker()
	_hud()


static func _name(id: String, kind: String) -> String:
	var s := G.t("gameplay.wilds.ring." + id)
	return s if kind == "" else G.t("byways.rings." + kind, {"name": s})


func _marker() -> void:
	var ui = G.sys("ui")
	if ui == null:
		return
	if run == null:
		ui.set_markers([], "race")
		return
	var rings: Array = run.seq
	if run.next < rings.size():
		var r: Dictionary = rings[run.next]
		ui.set_markers([{"id": "ring_next", "pos": r.pos, "icon": "race", "color": "#ffd27a", "kind": "quest",
			"label": T.tt("marker.ring")}], "race")


func _hud() -> void:
	var ui = G.sys("ui")
	if run == null or ui == null:
		return
	var c: Dictionary = run.c
	var n: int = run.next
	var mx: int = c.rings.size() - 1
	var r = rec(run.key)
	var best = r.get("best") if r else null
	var obj: String = T.tt("ringHud", {"n": n - 1, "max": mx, "t": "%.1f" % run.t})
	if best is float or best is int:
		obj += T.tt("ringBest", {"t": "%.1f" % float(best)})
	ui.set_tracker({"title": _name(str(c.def.id), run.kind), "objective": obj, "progress": float(n - 1) / mx})


func pass_ring() -> void:
	var c: Dictionary = run.c
	var r: Dictionary = run.seq[run.next]
	_pass_pulse(r)
	_set_active(r, false)
	var fx = G.sys("fx")
	if fx:
		fx.ring(r.pos, {"color": Color("#ffd27a"), "radius": float(c.def.radius) * 1.6, "dur": 0.45})
	T.sfx("race_ring", {"pos": r.pos})
	var cam = G.sys("camera")
	if cam and cam.has_method("fov_kick"):
		cam.fov_kick(0.2)
	run.next += 1
	if run.next < run.seq.size():
		_set_active(run.seq[run.next], true)
		_marker()
		_hud()
	else:
		finish(true)


func finish(ok: bool, reason := "far"):
	if run == null:
		return null
	var R = run
	run = null
	_last_end = time
	var ui = G.sys("ui")
	if ui:
		ui.set_tracker({})
		ui.set_markers([], "race")
	company.end(R)
	idle()
	var id := str(R.c.def.id)
	if not ok:
		T.toast(T.tt("toast.ringLost." + reason), {"icon": "flag", "dur": 3.0})
		G.emit("race:finish", {"id": id, "kind": R.kind, "time": null, "aborted": true})
		_refresh_quests()
		return null
	var tm := roundf(float(R.t) * 100.0) / 100.0
	var md: Array = R.c.def.medals.map(func(x): return float(x) * company.slack(R.kind))
	var tier := 0 if tm <= float(md[0]) else (1 if tm <= float(md[1]) else (2 if tm <= float(md[2]) else 3))
	if R.kind == "rival":
		tier = 3 if company.ahead else 0      # a race has a first and a second, no times
	var w = T.wstate()
	var prev = rec(R.key)
	var had := int(prev.get("medal", 3)) if prev and (prev.get("medal") is float or prev.get("medal") is int) else 3
	var prev_best = prev.get("best") if prev else null
	var best := minf(float(prev_best), tm) if (prev_best is float or prev_best is int) else tm
	if w:
		w["rings"][R.key] = {"best": best, "medal": float(mini(had, tier))}
		if R.kind != "rival":
			var kept: Dictionary = company.trace() if best == tm else (prev if prev else {})
			for k in ["trace", "dt"]:
				if kept.has(k):
					w["rings"][R.key][k] = kept[k]
	var dust := 0
	var B = G.sys("byways")
	if R.kind != "":
		if B:
			B.jobs.pay("ring_%s_%s" % [id, R.kind], 0, false, tier < 3)
	elif tier < had:
		var pay: Dictionary = T.wd().get("RING_PAY", {})
		var tab := [int(pay.get("gold", 100)), int(pay.get("silver", 60)), int(pay.get("bronze", 35)), 0]
		dust = tab[tier] - tab[had]
	if dust > 0:
		T.pay({"dust": dust}, T.player_pos() + Vector3(0, 1.2, 0))
	var medal = MEDALS[tier] if tier < 3 else null
	var line: String = T.tt("toast.ringDone", {"t": "%.1f" % tm, "medal": T.tt("medal." + (medal if medal else "none"))})
	if R.kind == "rival":
		line = G.t("byways.rings." + ("lost" if company.ahead else "won"), {"t": "%.1f" % tm})
	if prev_best != null and tm < float(prev_best):
		line += T.tt("toast.ringRecord")
	T.toast(line, {"icon": "flag", "dur": 5.0})
	if R.kind == "" and had == 3 and tier < 3:
		T.toast(G.t("byways.rings.more"), {"icon": "flag", "dur": 7.0})
	T.sfx("levelup" if medal else "ui_chime")
	G.emit("race:finish", {"id": id, "kind": R.kind, "time": tm, "best": best, "medal": medal})
	T.markers_dirty = true
	_refresh_quests()
	return {"time": tm, "best": best, "medal": medal}


func _refresh_quests() -> void:
	var Q = G.sys("quests")
	if Q and "markers_dirty" in Q:
		Q.markers_dirty = true


func update(dt: float, playing: bool) -> void:
	time += dt
	if not _pulsing.is_empty():
		for i in range(_pulsing.size() - 1, -1, -1):
			var r: Dictionary = _pulsing[i]
			r.pulse = maxf(0.0, float(r.pulse) - dt * 1.5)
			_apply(r)
			if r.pulse <= 0.0:
				_pulsing.remove_at(i)
	var P = G.sys("player")
	if P == null:
		return
	var p: Vector3 = P.pos
	if not playing or _prev == Vector3.INF:
		_prev = p
		if not playing:
			return
	company.update(dt, p)
	if run == null:
		# the first ring starts the course (on the broom, not right after a finish), at night the last one starts it backwards
		if P.on_broom and time - _last_end > REARM:
			for c in courses:
				if _entered(c, c.rings[0], p, 1.0):
					begin(c, "rival" if company.asked == str(c.def.id) else "")
				elif company.lit(c) and _entered(c, c.rings.back(), p, -1.0):
					begin(c, "night")
				if run != null:
					break
		_prev = p
		return
	run.t += dt
	company.fly(run, p, dt)
	var rings: Array = run.seq
	if run.next < rings.size() and crossed(rings[run.next], _prev, p, float(run.c.def.radius), run.dir):
		pass_ring()
	_prev = p
	if run == null:
		return
	run.off_t = 0.0 if P.on_broom else run.off_t + dt
	if run.off_t > OFF_BROOM:
		finish(false, "broom")
	elif run.next < rings.size() and p.distance_to(rings[run.next].pos) > FAR:
		finish(false, "far")
	elif run.t > SLOW:
		finish(false, "slow")
	if run != null:
		_hud_t -= dt
		if _hud_t <= 0.0:
			_hud_t = 0.1
			_hud()


# ---- providers ---------------------------------------------------------------------------------------------------------

func markers(out: Array) -> void:
	for c in courses:
		var start := str(c.def.start)
		if not T.is_found(start):
			continue
		var r: Dictionary = c.rings[0]
		out.append({"x": r.pos.x, "z": r.pos.z, "icon": "flag", "label": T.tt("ring." + str(c.def.id)), "kind": "race", "color": "#ffd27a"})


func journal() -> Array:
	var out: Array = []
	for c in courses:
		var id := str(c.def.id)
		var r = rec(id)
		var m = r.get("medal") if r else null
		out.append({"id": id, "name": T.tt("ring." + id), "from": T.lm_name(str(c.def.start)),
			"best": r.get("best") if r else null, "medal": MEDALS[int(m)] if (m is float or m is int) and int(m) < 3 else null,
			"len": roundi(float(c.len)), "medals": c.def.medals})
		for kind in ["night", "rival"]:
			var v = rec(id + ":" + kind)
			if v == null:
				continue
			var won := int(v.medal) < 3
			var row := {"id": id + ":" + kind, "name": _name(id, kind), "from": T.lm_name(str(c.def.start)), "best": v.get("best"),
				"medal": MEDALS[int(v.medal)] if won else null, "len": roundi(float(c.len)),
				"medals": c.def.medals.map(func(x): return snappedf(float(x) * company.slack(kind), 0.1))}
			if kind == "rival":        # a first and a second, no medals
				row.merge({"medals": [], "word": G.t("byways.rings.row." + ("won" if won else "lost"), {"t": "%.1f" % float(v.best)})}, true)
			out.append(row)
	return out


func running() -> String:
	return str(run.c.def.id) if run != null else ""


func next_ring():
	return run.seq[run.next] if run != null and run.next < run.seq.size() else null


func ring(id: String, i: int):
	for c in courses:
		if str(c.def.id) == id:
			return c.rings[i] if i >= 0 and i < c.rings.size() else null
	return null


func course(id: String):
	for c in courses:
		if str(c.def.id) == id:
			return c
	return null


## the nearest idle first ring within m metres (onboarding's ring beat)
func near(m: float) -> bool:
	var p: Vector3 = T.player_pos()
	if run != null:
		return false
	for c in courses:
		if (c.rings[0].pos as Vector3).distance_to(p) < m:
			return true
	return false
