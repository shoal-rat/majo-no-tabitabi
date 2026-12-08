extends RefCounted
## ep2-16 · 摊牌之夜 — the night it comes out (docs/story/scripts/ep2-16.md). The confrontation itself is the web's
## return / hat / lastNight; these two steps sit around it.
##   c_e2_opening  before the web return: at the window, how she means to open it (ledger ep2_open: gentle | direct)
##   c_e2_conjure  between the web return and the web hat: a small circle of light in the air; she casts into it (any
##                 element) and it opens like a flower, the hat taking shape in it. Fail forward: the hint after three
##                 casts that miss it, any cast after five; with no spells at all (an old save) E draws it.

const X = preload("res://systems/story/client/ep2_lib.gd")

const HIT_R := 0.9


static func play(S, step: Dictionary, ok: Callable) -> void:
	match str(step.get("id", "")):
		"c_e2_opening":
			var r := await X.say("c_e2_opening_a")
			if not ok.call():
				return
			var direct := X.choice(r) == 1
			X.lset("open", "direct" if direct else "gentle")
			await X.say("c_e2_opening_direct" if direct else "c_e2_opening_gentle")
		"c_e2_conjure":
			await _conjure(S, ok)


static func _conjure(S, ok: Callable) -> void:
	await X.say("c_e2_conjure_a", {"npc": "saya"})
	if not ok.call():
		return
	var at: Vector3 = S.anchor("c_e2_circle")
	var fx = G.sys("fx")
	# the circle: a thin glowing ring, slowly turning
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.26
	tm.outer_radius = 0.3
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.material_override = X.mat("glow")
	X.root().add_child(ring)
	ring.global_position = at
	if fx:
		fx.burst("magic_circle", at, {"scale": 0.35})
	X.coach("conjure.cast", {}, 5.0)
	var st := {"hit": false, "miss": 0, "t": 0.0}
	var cast := func(e):
		if st.hit:
			return
		if X.cast_hits(e, "", at, HIT_R * (2.2 if int(st.miss) >= 5 else 1.0), 6.0) or (int(st.miss) >= 5 and e is Dictionary and str(e.get("caster", "")) == "player"):
			st.hit = true
		elif e is Dictionary and str(e.get("caster", "")) == "player":
			st.miss = int(st.miss) + 1
			if int(st.miss) == 3:
				X.coach("conjure.hint", {}, 5.0)
			X.bark(func(): return true, "c_e2_conjure_miss")
	var on_cast := X.on("spell:cast", cast)
	var h = null
	var sp = G.sys("spells")
	if sp == null or not (sp.knows("fire") or sp.knows("water") or sp.knows("wind") or sp.knows("ice")):
		h = X.hot(at, "c_e2_circle", func(): st.hit = true, {"radius": 2.4})
	while ok.call() and not st.hit:
		var dt := G.get_process_delta_time()
		st.t = float(st.t) + dt
		ring.rotation.y = float(st.t) * 0.8
		ring.scale = Vector3.ONE * (1.0 + 0.06 * sin(float(st.t) * 3.0))
		await G.get_tree().process_frame
	X.off("spell:cast", on_cast)
	X.unhot(h)
	if not ok.call():
		ring.queue_free()
		return
	# it opens: the ring widens and fades, motes rise
	if fx:
		fx.burst("summon", at, {"scale": 0.5})
	var t := 0.0
	while t < 1.2 and ok.call():
		t += G.get_process_delta_time()
		ring.scale = Vector3.ONE * (1.0 + t * 2.4)
		await G.get_tree().process_frame
	ring.queue_free()
	await X.say("c_e2_conjure_b")
