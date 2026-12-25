extends RefCounted
## ep2-13 · 抵房钱 — the bill worked off on the broom (docs/story/scripts/ep2-13.md).
##   c_e2_bill   the innkeeper: no discount, but three deliveries for half the bill (or haggle for seventy per cent if
##               not one cup falls; ledger ep2_bill: deal | haggle).
##   c_e2_tray1  the copyist's window balcony up the canyon street
##   c_e2_tray2  the laundry balcony, under the lines across the street
##   c_e2_tray3  the grand inn's windy roof terrace; then the tray goes back to the hatch and the bill is settled
##               (ledger ep2_cups: cups that fell, ep2_cut: 70 | 50)
## Each delivery starts at the kitchen hatch: the tray hangs under her broom on the star thread, a teapot and three cups
## on it. The cups stick while she flies smoothly and slide when the tray's acceleration beats their grip (a hard turn,
## a hard stop); one past the rim falls. Fail forward: after three falls the tray is calmer (more grip), after five
## the cups stop at the rim. A fallen cup is replaced at the hatch on the next trip.

const X = preload("res://systems/story/client/ep2_lib.gd")

## step → where the tray goes, who takes it, their words, their seat, how far beside their front she draws up (rad: the
## laundry's lines run straight out from its balcony)
const TRAYS := {"c_e2_tray1": ["c_e2_scribe", "e2Scribe", "c_e2_tray1_a", "c_e2_scribeSeat", 0.0],
	"c_e2_tray2": ["c_e2_laundry", "e2Laundry", "c_e2_tray2_a", "c_e2_laundrySeat", 0.6],
	"c_e2_tray3": ["c_e2_terrace", "e2Guest", "c_e2_tray3_a", "c_e2_guestSeat", 0.0]}
const RIM := 0.3            # m from the tray's centre
const HANG := 2.1           # m below her
const GRIP := 4.6           # m/s² of tray acceleration the cups hold against (static)
const GRIP_CALM := 7.6      # after three falls
const SLIDE := 2.6          # m/s² of kinetic friction
const CUPS := 3


static func play(S, step: Dictionary, ok: Callable) -> void:
	var id := str(step.get("id", ""))
	if id == "c_e2_bill":
		await _bill(S, ok)
	elif TRAYS.has(id):
		await _deliver(S, id, ok)


static func _bill(_S, ok: Callable) -> void:
	var r := await X.say("c_e2_bill_a", {"npc": "innkeeper"})
	if not ok.call():
		return
	var haggle := X.choice(r) == 1
	X.lset("bill", "haggle" if haggle else "deal")
	X.lset("cups", 0)
	await X.say("c_e2_bill_haggle" if haggle else "c_e2_bill_deal", {"npc": "innkeeper"})
	if not ok.call():
		return
	await X.say("c_e2_bill_b", {"npc": "innkeeper"})


static func _deliver(S, id: String, ok: Callable) -> void:
	var stg = X.stage()
	var row: Array = TRAYS[id]
	var to: Vector3 = S.anchor(row[0])
	var T := _tray()
	var st := _laid(T, int(X.lget("cups", 0)))
	if stg:
		stg.tray_target(to)
	X.coach("tray.cups", {"n": CUPS, "of": CUPS}, 3.0)
	var hot = X.hot(to, "c_e2_deliver", func(): st.given = true, {"radius": 3.2, "broom": true})
	while ok.call() and not st.given:
		var dt := maxf(G.get_process_delta_time(), 1.0 / 240.0)
		var P = X.player()
		if P:
			_swing(st, T, P.pos + Vector3(0, 0.9, 0), dt)
		await G.frame
	X.unhot(hot)
	if stg:
		stg.tray_target(null)
	var left := 0
	for c in st.cups:
		if c.on:
			left += 1
	X.lset("cups", int(st.fell))
	T.root.queue_free()
	if not ok.call():
		return
	await X.draw_up(ok, row[1], row[3], row[4])
	if not ok.call():
		return
	await X.say(row[2], {"npc": row[1]})
	if id != "c_e2_tray3" or not ok.call():
		return
	# the empty tray back to the hatch; the bill
	var kh: Vector3 = S.anchor("c_e2_kitchen")
	if stg:
		stg.tray_target(kh)
	await X.press(ok, kh, "c_e2_hatchTray", {"radius": 3.0, "broom": true})
	if stg:
		stg.tray_target(null)
	if not ok.call():
		return
	var cut := 70 if str(X.lget("bill", "deal")) == "haggle" and int(X.lget("cups", 0)) == 0 else 50
	X.lset("cut", cut)
	await X.say("c_e2_tray_end", {"npc": "innkeeper"})


## The tray laid: three cups on it, `fell` of them lost on the trips before.
static func _laid(T: Dictionary, fell: int) -> Dictionary:
	var st := {"cups": [], "fell": fell, "prev": Vector3.INF, "acc": Vector3.ZERO, "tp": Vector3.INF, "tv": Vector3.ZERO,
		"slid": 0.0, "given": false}
	for k in CUPS:
		var a := TAU * k / CUPS + 0.5
		st.cups.append({"o": Vector2(cos(a), sin(a)) * 0.15, "v": Vector2.ZERO, "on": true, "node": T.cups[k]})
	return st


## One frame of the tray, in steps of 1/60 s along the way her hand has come: a frame that takes long (a street that comes in)
## throws no cup off, and when she is put somewhere else the tray goes with her. `gust`: what the wind pulls at it (m/s²).
static func _swing(st: Dictionary, T: Dictionary, hand: Vector3, dt: float, gust := Vector3.ZERO) -> void:
	var from: Vector3 = st.get("hand", hand)
	st["hand"] = hand
	if from.distance_to(hand) > 4.0 + 60.0 * dt:
		for k in ["tp", "prev"]:
			if st[k] != Vector3.INF:
				st[k] += hand - from
		from = hand
	var n := clampi(ceili(dt * 60.0 - 0.01), 1, 30)
	for i in n:
		st.tv = (st.tv as Vector3) + gust * (dt / n)
		_tick(st, T, from.lerp(hand, float(i + 1) / n), dt / n)


## It swings under her (a damped spring), its acceleration slides the cups; a cup past the rim falls (or, after five, stops
## there).
static func _tick(st: Dictionary, T: Dictionary, hand: Vector3, dt: float) -> void:
	var want := hand - Vector3(0, HANG, 0)
	if st.tp == Vector3.INF:
		st.tp = want
	# the tray on its thread: a spring toward its hanging point, damped (it trails a little and swings back)
	var tv: Vector3 = st.tv
	tv += ((want - (st.tp as Vector3)) * 38.0 - tv * 9.0) * dt
	st.tv = tv
	st.tp = (st.tp as Vector3) + tv * dt
	var tp: Vector3 = st.tp
	# its acceleration (smoothed), level part only
	var v := Vector3.ZERO if st.prev == Vector3.INF else (tp - (st.prev as Vector3)) / dt
	var a_raw := (v - (st.get("v0", v) as Vector3)) / dt
	st["v0"] = v
	st.prev = tp
	st.acc = (st.acc as Vector3).lerp(Vector3(a_raw.x, 0, a_raw.z), minf(1.0, dt * 8.0))
	var acc: Vector3 = st.acc
	var a2 := Vector2(acc.x, acc.z)
	var grip := GRIP_CALM if int(st.fell) >= 3 else GRIP
	for c in st.cups:
		if not c.on:
			continue
		var cv: Vector2 = c.v
		if cv.length() < 0.02 and a2.length() < grip:
			cv = Vector2.ZERO
		else:
			# in the tray's frame the cups feel -a; friction against their slide
			cv += (-a2 - (cv.normalized() * SLIDE if cv.length() > 0.001 else Vector2.ZERO)) * dt
			if cv.length() < 0.02 and a2.length() < grip:
				cv = Vector2.ZERO
		var o: Vector2 = c.o + cv * dt
		if o.length() > RIM:
			if int(st.fell) >= 5:
				o = o.normalized() * RIM
				cv = Vector2.ZERO
			else:
				c.on = false
				(c.node as Node3D).visible = false
				st.fell = int(st.fell) + 1
				var n := 0
				for cc in st.cups:
					if cc.on:
						n += 1
				X.coach("tray.fell", {}, 3.5)
				X.coach("tray.cups", {"n": n, "of": CUPS}, 3.0)
				if int(st.fell) == 3:
					X.coach("tray.calm", {}, 5.0)
				X.sfx("glass", tp, 0.6, 1.3)
				var fx = G.sys("fx")
				if fx:
					fx.burst("spark", tp + Vector3(o.x, 0, o.y), {"scale": 0.3})
				continue
		if cv.length() > 0.3 and float(st.slid) <= 0.0:
			st.slid = 4.0
			X.coach("tray.slide", {}, 2.0)
		c.v = cv
		c.o = o
		(c.node as Node3D).position = Vector3(o.x, 0.07, o.y)
	st.slid = maxf(0.0, float(st.slid) - dt)
	# place the tray (tilted a little by its acceleration) and the thread
	var root: Node3D = T.root
	root.global_position = tp
	root.rotation = Vector3(clampf(acc.z * 0.012, -0.25, 0.25), 0.0, clampf(-acc.x * 0.012, -0.25, 0.25))
	var th: Node3D = T.thread
	var mid := (hand + tp) * 0.5
	th.global_position = mid
	var d := hand - tp
	if d.length() > 0.05:
		th.global_basis = Basis(Quaternion(Vector3.UP, d.normalized())).scaled(Vector3(1, d.length(), 1))


## The tray: a wooden disc with a rim, a teapot, three cups; the thread a thin glowing rod.
static func _tray() -> Dictionary:
	var root := Node3D.new()
	X.root().add_child(root)
	X.cyl(0.34, 0.34, 0.03, 18, "wood", Vector3(0, 0, 0), root)
	X.cyl(0.35, 0.35, 0.05, 18, "darkwood", Vector3(0, 0.01, 0), root)
	var pot := X.sphere(0.09, "plaster", Vector3(0, 0.11, 0), root)
	pot.scale = Vector3(1, 0.85, 1)
	X.cyl(0.012, 0.02, 0.1, 6, "plaster", Vector3(0.1, 0.13, 0), root).rotation.z = -0.9
	var cups: Array = []
	for k in CUPS:
		var c := X.cyl(0.035, 0.028, 0.06, 8, "plaster", Vector3.ZERO, root)
		cups.append(c)
	var thread := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.008
	cm.height = 1.0
	cm.radial_segments = 4
	thread.mesh = cm
	thread.material_override = X.mat("glow")
	X.root().add_child(thread)
	root.tree_exiting.connect(func(): thread.queue_free())
	return {"root": root, "cups": cups, "thread": thread}
