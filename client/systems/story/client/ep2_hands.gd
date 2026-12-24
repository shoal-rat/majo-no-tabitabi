extends RefCounted
## ep2_hands — three things her hands do in chapter two between the talks: the jeweller's scale is calmed before it is read
## (ep2_snubs.gd c_e2_scale), the grand inn's skylight is blown clean before she sees herself in it (c_e2_innHatch), and
## three loose tiles are lifted on the mended roof (ep2_ask.gd c_e2_mender). They have no lines of their own, and none of
## them can hold her up: a card after three misses, a wider aim after five, and in the end the thing gives way by itself.
##   await H.weigh(S, ok) · await H.pane(S, ok) · await H.tiles(S, ok)

const X = preload("res://systems/story/client/ep2_lib.gd")
const Lens = preload("res://systems/byways/lens.gd")

const SWING := 0.30        # rad: how far the beam swings when the stone goes in
const RATE := 1.9          # rad/s of that swing
const LEVEL := 0.09        # rad from level: a weight set down now takes the swing out of it
const REST := 0.12         # and there it stays: the stone is heavier than the weights
const ENOUGH := 12         # presses, right or wrong, after which it settles
const PANE_WAIT := 45.0    # s: then the draught of a passing tray does it
const LONG := 60.0         # s after which the scale and the tiles need her no more


## The stone lies in the left pan. Three weights go into the right one, each at the moment the beam passes level.
static func weigh(S, ok: Callable) -> void:
	var stg = X.stage()
	var parts = stg.get("scale_parts") if stg else null
	if not (parts is Dictionary) or parts.is_empty():
		return
	var at: Vector3 = S.anchor("c_e2_scale") + Vector3(0, 1.35, 0)
	var st := {"a": SWING, "t": 0.0, "n": 0, "miss": 0, "gap": 0.0}
	parts.stone.visible = true
	var put := func():
		if st.gap > 0.0 or st.n >= 3:
			return
		st.gap = 0.3
		var off := absf(float(st.a) * sin(float(st.t) * RATE))
		if off < LEVEL * (1.8 if st.miss >= 5 else 1.0) or st.n + st.miss >= ENOUGH:
			parts.weights[st.n].visible = true
			st.n += 1
			st.a *= 0.4
			X.sfx("bell_small", at, 0.35, 1.5 + 0.18 * st.n)
			return
		st.miss += 1
		st.a = minf(SWING, st.a + 0.05)
		X.sfx("bell_small", at, 0.3, 0.8)
		if st.miss == 3:
			X.coach("coach.scaleHint")
	var P = G.sys("player")
	var side: Vector3 = P.pos - at if P else Vector3.BACK
	side.y = 0.0
	Lens.on(at + side.normalized() * 1.15 + Vector3(0, 0.22, 0), at + Vector3(0, -0.04, 0), Vector3.INF)
	X.coach("coach.scale")
	var h = X.hot(at, "c_e2_weigh", put, {"radius": 3.0})
	while ok.call() and st.n < 3 and st.t < LONG:
		var dt := G.get_process_delta_time()
		st.t += dt
		st.gap = maxf(0.0, st.gap - dt)
		_beam(parts, float(st.a) * sin(float(st.t) * RATE))
		if Lens.asked(dt, false):
			Lens.off()
		await G.get_tree().process_frame
	X.unhot(h)
	# it comes to rest, the stone a little lower than the weights
	for w: Node3D in parts.weights:
		w.visible = ok.call()
	var from: float = parts.beam.rotation.z
	var t := 0.0
	while ok.call() and t < 0.9:
		t += G.get_process_delta_time()
		_beam(parts, lerpf(from, REST, smoothstep(0.0, 0.9, t)))
		await G.get_tree().process_frame
	Lens.off()


static func _beam(parts: Dictionary, a: float) -> void:
	parts.beam.rotation.z = a
	for pan: Node3D in parts.pans:
		pan.rotation.z = -a


## The glass is grey with the dust of the roofs: a breath of wind on it.
static func pane(S, ok: Callable) -> void:
	var stg = X.stage()
	var dust = stg.get("pane_dust") if stg else null
	if not (dust is Node3D) or not dust.visible:
		return
	var at: Vector3 = S.anchor("c_e2_grandHatch") + Vector3(0, 0.3, 0)
	var st := {"blown": false, "miss": 0, "t": 0.0}
	var heard := func(e):
		if st.blown or not (e is Dictionary) or str(e.get("caster", "")) != "player" or e.get("failed", false):
			return
		var wide: bool = st.miss >= 5
		if X.cast_hits(e, "" if wide else "wind", at, 3.5 if wide else 1.8, 18.0):
			st.blown = true
			return
		st.miss += 1
		if st.miss == 3:
			X.coach("coach.paneHint")
	var on_cast := X.on("spell:cast", heard)
	X.coach("coach.pane")
	var watch := func() -> bool:
		st.t += G.get_process_delta_time()
		return st.blown or st.t > PANE_WAIT
	await X.until(ok, watch)
	X.off("spell:cast", on_cast)
	X.sfx("whoosh", at, 0.5, 1.4)
	if S.scenes:
		S.scenes.burst(at, Color("cfc3ae"), 0.7)
	dust.visible = false
	await X.wait(ok, 0.7)


## Three tiles whose seams are wider than the others: each comes up on her thread and goes back where it was.
static func tiles(S, ok: Callable) -> void:
	var spot: Vector3 = S.anchor("c_e2_menderSpot")
	var root := X.root()
	if root == null:
		return
	var st := {"left": 0}
	var made: Array = []
	for k in 24:
		if made.size() >= 3:
			break
		var a := k * 2.4
		var p := spot + Vector3(sin(a), 0, cos(a)) * (1.0 + 0.05 * k)
		p.y = S.ground(p.x, p.z, spot.y + 1.3)
		if absf(p.y - spot.y) > 0.8 or made.any(func(o): return o.at.distance_to(p) < 0.85):
			continue
		var up := Vector3(S.ground(p.x - 0.2, p.z, p.y + 0.8) - S.ground(p.x + 0.2, p.z, p.y + 0.8), 0.4,
			S.ground(p.x, p.z - 0.2, p.y + 0.8) - S.ground(p.x, p.z + 0.2, p.y + 0.8)).normalized()
		if up.y < 0.6:
			continue
		var tile := X.box(Vector3(0.42, 0.045, 0.32), "tile", p + up * 0.04, root)
		tile.basis = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, 0.35 - 0.3 * made.size())
		made.append({"at": p, "up": up, "node": tile, "t": -1.0, "hot": null})
	st.left = made.size()
	if made.is_empty():
		return
	X.coach("coach.tiles")
	for o: Dictionary in made:
		o.hot = X.hot(o.at + o.up * 0.3, "c_e2_liftTile", func():
			if o.t < 0.0:
				o.t = 0.0
				X.unhot(o.hot)
				o.hot = null
				X.sfx("whoosh", o.at, 0.25, 2.0), {"radius": 2.6})
	var t := 0.0
	while ok.call() and st.left > 0:
		var dt := G.get_process_delta_time()
		t += dt
		for o: Dictionary in made:
			if t > LONG and o.t < 0.0:
				o.t = 0.0
			if o.t < 0.0 or o.t >= 1.5:
				continue
			o.t += dt
			# up, over so that its under side shows, and down again into the row
			var lift := sin(clampf(o.t / 1.5, 0.0, 1.0) * PI)
			o.node.position = o.at + o.up * (0.04 + 0.42 * lift)
			o.node.basis = Basis(Quaternion(Vector3.UP, o.up)) * Basis(Vector3.RIGHT, 2.2 * lift)
			if o.t >= 1.5:
				st.left -= 1
				X.sfx("bell_small", o.at, 0.2, 0.7)
		await G.get_tree().process_frame
	for o in made:
		X.unhot(o.hot)
		o.node.queue_free()
