extends RefCounted
## ep2-17 · 真假宝石 — with the brooch back, the same jeweller (docs/story/scripts/ep2-17.md).
##   c_e2_jeweller  all courtesy now; she asks for a proper test; three stones on black velvet: hers, the window's
##                  best, the house's pride
##   c_e2_stones    test them with the elements, by the element system's own hits (each stone is a reactor, "hit"
##                  callback): fire heats a stone (it glows for 10 s); water on a hot stone hisses — glass cracks, a
##                  true stone stays clear; wind on a wet stone dries it and its colour shows. A bowl of cold well water
##                  stands by the tray: a hot stone (the one heated last) can be dipped in it instead of the water
##                  spell, the same rule (glass cracks, a true stone hisses and stays clear). Done when the glass is
##                  found. Fail forward: the hint after three casts that touch no stone, after five a single fire or
##                  water cast on the glass cracks it. Then what she says to his apology (ledger ep2_stones).

const X = preload("res://systems/story/client/ep2_lib.gd")

const STONES := [
	{"id": "hers", "glass": false, "tint": Color("6a8fd8")},
	{"id": "window", "glass": true, "tint": Color("d85a6a")},
	{"id": "house", "glass": false, "tint": Color("6ad89a")},
]
const HOT := 10.0
const WET := 12.0
## the water bowl beside the tray on the counter (from the tray's top)
const BOWL := Vector3(0.68, 0.0, 0.06)


static func play(S, step: Dictionary, ok: Callable) -> void:
	match str(step.get("id", "")):
		"c_e2_jeweller":
			await X.say("c_e2_jeweller_a", {"npc": "jeweller"})
		"c_e2_stones":
			await _test(S, ok)


static func _test(S, ok: Callable) -> void:
	var at: Vector3 = S.anchor("c_e2_stoneTray")
	var top := at + Vector3(0, 1.02, 0)
	var root := Node3D.new()
	X.root().add_child(root)
	# the velvet tray on the counter
	X.box(Vector3(1.0, 0.03, 0.42), "soot", top + Vector3(0, -0.02, 0), root)
	var E = G.sys("elements")
	var fx = G.sys("fx")
	var st := {"found": false, "tested": 0, "miss": 0, "pending": [], "t": 0.0}
	var stones: Array = []
	for i in STONES.size():
		var d: Dictionary = STONES[i]
		var p := top + Vector3(-0.36 + i * 0.36, 0.05, 0)
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.05
		sm.height = 0.08
		sm.radial_segments = 8
		sm.rings = 4
		m.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(d.tint, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.1
		mat.metallic = 0.3
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.45, 0.15)
		mat.emission_energy_multiplier = 0.0
		m.material_override = mat
		root.add_child(m)
		m.global_position = p
		var s := {"d": d, "node": m, "mat": mat, "hot": 0.0, "wet": 0.0, "done": false, "cracked": false, "r": null}
		var hit := func(_r, el, _power, _h):
			_on_hit(st, s, str(el), fx)
		if E:
			s.r = E.register_node(m, "prop", "crystal", {"radius": 0.12, "height": 0.1, "on": {"hit": hit}})
		stones.append(s)
	# the bowl of well water: a hot stone dipped in it meets cold water like the spell's
	var bowl_at := top + BOWL
	_bowl(bowl_at, root)
	var dip := func():
		var best = null
		for s in stones:
			if float(s.hot) > 0.0 and not s.cracked and (best == null or float(s.hot) > float(best.hot)):
				best = s
		if best != null and not st.get("dipping", false):
			_dip(st, best, bowl_at, fx)
	var at_bowl := func(_o):
		if st.found or st.get("dipping", false):
			return null
		for s in stones:
			if float(s.hot) > 0.0 and not s.cracked:
				return bowl_at
		return null
	var hb = X.hot(at_bowl, "c_e2_bowl", dip, {"radius": 2.4, "priority": 12})
	X.bark(ok, "c_e2_stones_bowl")
	X.coach("stones.hint", {}, 6.0)
	# a cast of hers that touches no stone within 1.5 s is a miss
	var cast := func(e):
		if e is Dictionary and str(e.get("caster", "")) == "player":
			st.pending.append(float(st.t))
	var on_cast := X.on("spell:cast", cast)
	var h = null
	var sp = G.sys("spells")
	if sp == null or not sp.knows("fire"):
		# an old save without fire (the bowl stands in for water): tap the stones by hand, the glass rings false
		h = X.hot(top, "c_e2_trayLook", func(): _crack(st, stones[1], fx), {"radius": 2.4})
	var last := -1
	while ok.call() and not st.found:
		var dt := G.get_process_delta_time()
		st.t = float(st.t) + dt
		for s in stones:
			if float(s.hot) > 0.0:
				s.hot = maxf(0.0, float(s.hot) - dt)
				(s.mat as StandardMaterial3D).emission_energy_multiplier = 1.6 * minf(1.0, float(s.hot) / 3.0)
			if float(s.wet) > 0.0:
				s.wet = maxf(0.0, float(s.wet) - dt)
		# misses: casts with no stone touched since
		while st.pending.size() > 0 and float(st.t) - float(st.pending[0]) > 1.5:
			st.pending.remove_at(0)
			st.miss = int(st.miss) + 1
			if int(st.miss) == 3:
				X.coach("stones.hint", {}, 5.0)
		if int(st.tested) != last:
			last = st.tested
			X.coach("stones.count", {"n": st.tested}, 3.0)
		await G.frame
	X.off("spell:cast", on_cast)
	X.unhot(h)
	X.unhot(hb)
	for s in stones:
		if E and s.r != null:
			E.unregister(s.r)
		s.r = null  # the hit callback captured s, including its crystal material
	if not ok.call():
		root.queue_free()
		return
	await X.say("c_e2_stones_glass", {"npc": "jeweller"})
	if not ok.call():
		root.queue_free()
		return
	var r := await X.say("c_e2_stones_end", {"npc": "jeweller"})
	if ok.call():
		X.lset("stones", ["gem", "me", "window"][clampi(X.choice(r), 0, 2)])
		await X.say("c_e2_stones_reply", {"npc": "jeweller"})
	root.queue_free()


## The element system hit a stone: heat, then water (steam; glass cracks), wind dries a wet one.
static func _on_hit(st: Dictionary, s: Dictionary, el: String, fx) -> void:
	st.pending.clear()
	var p: Vector3 = (s.node as Node3D).global_position
	match el:
		"fire", "sun":
			s.hot = HOT
			X.coach("stones.hot", {}, 2.0)
			if int(st.miss) >= 5 and bool(s.d.glass):
				_crack(st, s, fx)
		"water", "ice":
			if float(s.hot) > 0.0 or (int(st.miss) >= 5 and bool(s.d.glass)):
				s.hot = 0.0
				if fx:
					fx.burst("steam", p, {"scale": 0.4})
				if bool(s.d.glass):
					_crack(st, s, fx)
				else:
					X.coach("stones.steam", {}, 3.0)
				if not s.done:
					s.done = true
					st.tested = int(st.tested) + 1
			s.wet = WET
		"wind":
			if float(s.wet) > 0.0:
				s.wet = 0.0
				(s.mat as StandardMaterial3D).albedo_color = Color(s.d.tint.lightened(0.15), 1.0 if not s.d.glass else 0.6)
				X.coach("stones.dry", {}, 3.0)


## The bowl: glazed clay, a disc of water a finger below its rim.
static func _bowl(at: Vector3, root: Node3D) -> void:
	X.cyl(0.13, 0.1, 0.07, 14, "plaster", at + Vector3(0, 0.035, 0), root)
	X.cyl(0.118, 0.118, 0.004, 14, "water", at + Vector3(0, 0.062, 0), root)


## Dip a hot stone: up off the velvet, over the bowl, into the water (it meets cold water: steam, and glass cracks),
## then back to its place.
static func _dip(st: Dictionary, s: Dictionary, bowl_at: Vector3, fx) -> void:
	st["dipping"] = true
	var n: Node3D = s.node
	var home := n.global_position
	var path := [home + Vector3(0, 0.14, 0), bowl_at + Vector3(0, 0.16, 0), bowl_at + Vector3(0, 0.045, 0)]
	var from := home
	for q: Vector3 in path:
		var t := 0.0
		while t < 0.22 and is_instance_valid(n):
			t += G.get_process_delta_time()
			n.global_position = from.lerp(q, clampf(t / 0.22, 0.0, 1.0))
			await G.frame
		from = q
	if not is_instance_valid(n):
		st["dipping"] = false
		return
	X.sfx("splash", bowl_at, 0.35, 1.5)
	_on_hit(st, s, "water", fx)
	await G.get_tree().create_timer(0.6, false).timeout
	for q: Vector3 in [bowl_at + Vector3(0, 0.16, 0), home + Vector3(0, 0.14, 0), home]:
		var t := 0.0
		while t < 0.22 and is_instance_valid(n):
			t += G.get_process_delta_time()
			n.global_position = from.lerp(q, clampf(t / 0.22, 0.0, 1.0))
			await G.frame
		from = q
	st["dipping"] = false


static func _crack(st: Dictionary, s: Dictionary, fx) -> void:
	if s.cracked:
		return
	s.cracked = true
	st.found = true
	var m: StandardMaterial3D = s.mat
	m.albedo_color = Color(0.85, 0.85, 0.9, 0.55)
	m.emission_energy_multiplier = 0.0
	(s.node as Node3D).scale = Vector3(1.0, 0.9, 1.0)
	if fx:
		fx.burst("shatter_ice", (s.node as Node3D).global_position, {"scale": 0.15})
	X.coach("stones.crack", {}, 3.5)
	X.sfx("glass_shatter", (s.node as Node3D).global_position, 0.5, 1.4)
