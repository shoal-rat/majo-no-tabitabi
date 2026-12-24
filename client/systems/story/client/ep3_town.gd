extends Node
## ep3 town — 塔冠之国 (scripts docs/story/scripts/ep3-04.md … ep3-08.md).
##   ep3-04 the gate: c_e3_queue (the farmer drawn to the bouquet) · c_e3_wand (cast at the guard or wait) · the trial's
##          stopped / contraband with their lines replaced (the third answer, the bouquet kept or handed over)
##   ep3-05 … ep3-08 below (the stall, the notice, the dusk brazier, the wall lamps, the inn, the dawn)
## The gate's props: a trestle table, a cold brazier with a basket of confiscated flowers (lit at dusk in ep3-06).

const Hearth := preload("res://systems/fx/hearth.gd")   # the brazier's fire and the inn candle (fx flame cards)
const GATE := ["crown", "c_e3_queue", "stopped", "c_e3_wand", "contraband"]
const Q_WALK := 1.25            # m/s, the queue's people
const DRIFT := 0.55             # m/s, the farmer drawn to the bouquet

var X
var built4 := false
var g4: Node3D
var basket: Node3D
var brazier: Node3D             # the iron bowl on its legs (its fire, fire_fx, is a child of it)

# the queue
var q_state := ""               # "" | "arrive" | "line" | "drift" | "pull" | "done"
var q_t := 0.0
var f_pos := Vector3.ZERO       # the farmer, moved by hand while he drifts
var f_home := Vector3.ZERO
var her_spot := Vector3.ZERO
var hide_t := 0.0
var _hot = null                 # the hide hotspot
var _hiding := false
var _huh := false
var _walkers := {}              # id -> {from, to, t, dur, yaw, stride}

# the wand
var w4_state := ""              # "" | "wait" | "gust" | "senior" | "done"
var w4_t := 0.0
var s_from := Vector3.ZERO


func _init(st) -> void:
	X = st
	name = "town"


func owns(id: String) -> bool:
	return id in OWN5


# ---- lifecycle --------------------------------------------------------------------------------------------------------

func reset(k: String, restore: bool) -> void:
	_hide_hot(false)
	_hiding = false
	_huh = false          # the farmer's notice is per play of the scene (a second play in one session starts clean)
	hide_t = 0.0
	q_t = 0.0
	for id in _walkers.keys():
		_halt(id)
	q_state = ""
	w4_state = ""
	var town: bool = k != "" and (k in GATE or X.like(k) in ["tour", "inn", "dawnGate", "crown", "stopped"])
	if town:
		_build4()
	if g4:
		X.props.stand(g4, town)
	if k == "c_e3_queue" and not X.done("e3_queue"):
		q_state = "line" if restore else "arrive"
		her_spot = X.anchor("c_e3_queueEnd")
	if k == "c_e3_wand" and not X.done("e3_wand"):
		w4_state = "wait"
		w4_t = 0.0
		s_from = X.anchor("seniorGuard")
	reset5(k, restore)


func tick(dt: float) -> void:
	_walk(dt)
	_child_hat(dt)
	_lantern_follow()   # also while a scene plays (c_e3_south: he walks off with it)
	var k: String = X.key
	if k == "" or G.mode != "play":
		return
	var P = X.P()
	if P == null:
		return
	match k:
		"c_e3_queue":
			_queue(P, dt)
		"c_e3_wand":
			_wand(P, dt)
	tick5(P, dt)


# ---- the gate's props ---------------------------------------------------------------------------------------------------

func _build4() -> void:
	if built4:
		return
	built4 = true
	var Pr = X.props
	g4 = Pr.group("e3_gate")
	# the trestle table where bags are opened
	var t: Vector3 = X.anchor("c_e3_table")
	var yaw: float = X.face("c_e3_table")
	var tab := Node3D.new()
	tab.position = Vector3(t.x, X.height(t.x, t.z), t.z)
	tab.rotation.y = yaw
	g4.add_child(tab)
	var wood = Pr.mat(0x7a5a3c, "paint")
	Pr.mesh(tab, Pr.box, wood, Vector3(0, 0.82, 0), Vector3(1.6, 0.06, 0.7))
	for sx in [-0.7, 0.7]:
		for sz in [-0.28, 0.28]:
			Pr.mesh(tab, Pr.box, wood, Vector3(sx, 0.4, sz), Vector3(0.06, 0.8, 0.06))
	# an open bag and a folded cloth on it
	Pr.mesh(tab, Pr.box, Pr.mat(0x8c6a44, "paint"), Vector3(-0.35, 0.98, 0.0), Vector3(0.42, 0.26, 0.28))
	Pr.mesh(tab, Pr.box, Pr.mat(0xd9d2c0, "paint"), Vector3(0.3, 0.88, 0.05), Vector3(0.38, 0.06, 0.3))
	Pr.solid(tab, Vector3(1.6, 0.9, 0.7), Vector3(0, 0.45, 0))
	# the brazier: an iron bowl on three legs, cold; a basket of wilted flowers beside it
	var b: Vector3 = X.anchor("c_e3_brazier")
	var br := Node3D.new()
	br.name = "brazier"
	br.position = Vector3(b.x, X.height(b.x, b.z), b.z)
	g4.add_child(br)
	brazier = br
	var iron = Pr.mat(0x2e2c2a, "metal")
	var bowl = Pr.mesh(br, Pr.cyl, iron, Vector3(0, 0.95, 0), Vector3(0.75, 0.22, 0.75))
	bowl.name = "bowl"
	for i in 3:
		var a := TAU * i / 3.0
		Pr.mesh(br, Pr.cyl, iron, Vector3(cos(a) * 0.26, 0.45, sin(a) * 0.26), Vector3(0.05, 0.9, 0.05), Vector3(sin(a) * 0.18, 0, -cos(a) * 0.18))
	Pr.mesh(br, Pr.cyl, Pr.mat(0x3a3836, "paint"), Vector3(0, 1.04, 0), Vector3(0.66, 0.04, 0.66))  # old ash
	Pr.solid(br, Vector3(0.8, 1.1, 0.8), Vector3(0, 0.55, 0))
	basket = Node3D.new()
	basket.position = Vector3(0.85, 0, 0.35)
	br.add_child(basket)
	Pr.mesh(basket, Pr.cyl, Pr.mat(0xa88a5a, "paint"), Vector3(0, 0.18, 0), Vector3(0.5, 0.36, 0.5))
	var wilt := [0xa8564c, 0x6a74a0, 0xb8a050, 0x8a7a8a]
	for i in 9:
		var a := TAU * i / 9.0 + 0.3
		var hm = Pr.mat(int(wilt[i % wilt.size()]), "paint")
		Pr.mesh(basket, Pr.sphere, hm, Vector3(cos(a) * 0.16, 0.4 + 0.03 * (i % 3), sin(a) * 0.16), Vector3(0.07, 0.05, 0.07))


# ---- people moved by hand (the queue) -------------------------------------------------------------------------------

func _go(id: String, from: Vector3, to: Vector3, speed := Q_WALK, stride := true) -> void:
	var d := Vector3(to.x - from.x, 0, to.z - from.z)
	_walkers[id] = {"from": from, "to": to, "t": 0.0, "dur": maxf(0.2, d.length() / speed), "yaw": atan2(d.x, d.z), "stride": stride}


## The legs go with it (cast.walk_pose only moves somebody), or stand still again.
func _stride(id: String, on: bool) -> void:
	var C = G.sys("cast")
	var n = C.get_npc(id) if C else null
	if n == null or (str(n.pose) == "walk") == on:
		return
	n.pose = "walk" if on else null
	C.set_pose(id, n.pose)


func _halt(id: String) -> void:
	_walkers.erase(id)
	_stride(id, false)


func _walk(dt: float) -> void:
	if _walkers.is_empty():
		return
	var C = G.sys("cast")
	if C == null:
		return
	for id in _walkers.keys():
		var w: Dictionary = _walkers[id]
		w.t += dt
		var k: float = minf(1.0, w.t / w.dur)
		var p: Vector3 = (w.from as Vector3).lerp(w.to, k)
		p.y = X.S.ground(p.x, p.z, p.y + 1.5)
		if w.stride:
			_stride(id, true)
		C.walk_pose(id, p, w.yaw)
		if k >= 1.0:
			_halt(id)
			C.set_pose(id, null)


# ---- ep3-04 the queue -------------------------------------------------------------------------------------------------

func _queue(P, dt: float) -> void:
	if X.done("e3_queue"):
		return
	match q_state:
		"arrive":
			if X.S.busy:
				return
			q_state = "line"
			await X.say("c_e3_queue", {"opens": true})
		"line":
			# she joins the end of the line, on foot
			if P.on_broom or X.S.busy or X.flat(P.pos, her_spot) > 3.0:
				return
			q_state = "advance"
			q_t = 0.0
			her_spot = P.pos
			_go("e3Trader", X.npc_pos("e3Trader"), X.anchor("crownGate") + Vector3(0, 0, 12))
			_go("e3Traveller", X.npc_pos("e3Traveller"), X.anchor("c_e3_q1"))
			f_home = X.npc_pos("e3Farmer")
			f_pos = f_home
		"advance":
			q_t += dt
			if q_t > 2.4 and not X.S.busy:
				q_state = "drift"
				q_t = 0.0
				hide_t = 0.0
				_hide_hot(true)
				X.say("c_e3_farmerNear")
		"drift":
			if not X.S.busy:
				q_t += dt     # her time to react starts when the farmer's line is read, not while it is
			_drift(P, dt)
		"pull", "done":
			pass


## The farmer drifts toward the bouquet (and follows her if she steps away); hidden behind her cloak, he stops.
func _drift(P, dt: float) -> void:
	var C = G.sys("cast")
	var I = G.sys("input")
	if _hiding:
		if I and I.held("interact"):
			hide_t += dt
		else:
			_hiding = false
			X.FB._hold("elaina")
	if hide_t > 1.1 and not _huh:
		_huh = true
		X.set_led("queue", "hid")
		X.say("c_e3_farmerHuh", {"npc": "e3Farmer"})
		q_t = minf(q_t, 6.5)
	var to: Vector3 = P.pos
	var d := Vector3(to.x - f_pos.x, 0, to.z - f_pos.z)
	var stop: bool = _hiding or _huh or d.length() < 1.15 or X.flat(f_pos, f_home) > 4.5
	if not stop and C:
		var step: Vector3 = d.normalized() * minf(d.length() - 1.1, DRIFT * (1.8 if X.flat(P.pos, her_spot) > 2.5 else 1.0) * dt)
		f_pos += step
		f_pos.y = X.S.ground(f_pos.x, f_pos.z, f_pos.y + 1.5)
		_stride("e3Farmer", true)
		C.walk_pose("e3Farmer", f_pos, atan2(d.x, d.z))
	elif not _walkers.has("e3Farmer"):
		_stride("e3Farmer", false)
	var followed: bool = X.flat(f_pos, f_home) > 3.0
	if (q_t > (8.0 if _huh else 9.0) or followed) and not X.S.busy:
		if str(X.led("queue", "")) == "":
			X.set_led("queue", "followed" if followed else "waited")
		_pull()


func _pull() -> void:
	q_state = "pull"
	_stride("e3Farmer", false)
	_hide_hot(false)
	if _hiding:
		_hiding = false
		X.FB._hold("elaina")
	var yg: Vector3 = X.npc_pos("youngGuard")
	_go("youngGuard", yg, f_pos + (yg - f_pos).normalized() * 0.9, 2.6)
	if not await X.wait(0.9) or X.key != "c_e3_queue":
		return
	if not await X.say("c_e3_queuePull", {"npc": "youngGuard", "still": true}):
		return
	_go("e3Farmer", f_pos, f_home, 1.6)
	var C = G.sys("cast")
	if C:
		C.stage(true)
	q_state = "done"
	X.finish("e3_queue")


## Hold interact to hide the bouquet behind her cloak (a hotspot on her: above every other).
func _hide_hot(on: bool) -> void:
	var I = G.sys("interact")
	if on and _hot == null and I:
		_hot = I.add({"get_pos": func(_o): return X.P().pos if X.P() else null, "radius": 2.0, "priority": 20,
			"prompt": func(): return G.t("story.ui.e3_hideVerb"),
			"enabled": func(): return q_state == "drift" and not _hiding and not _huh and not X.S.busy,
			"on_interact": func():
				_hiding = true
				X.FB._hold(null)})
		X.toast("story.ui.e3_hide", "", 4.0)
	elif not on and _hot != null:
		_hot.remove()
		_hot = null


# ---- ep3-04 the wand ----------------------------------------------------------------------------------------------------

func _wand(P, dt: float) -> void:
	if w4_state != "wait" or X.S.busy:
		return
	w4_t += dt
	# the senior pushes off the gate and walks over
	var yg: Vector3 = X.npc_pos("youngGuard")
	if w4_t > 0.6 and not _walkers.has("seniorGuard") and w4_t < 1.0:
		_go("seniorGuard", s_from, yg + (s_from - yg).normalized() * 1.2, 1.1)
	if w4_t > 6.0:
		X.set_led("wand", "held")
		_senior()


func _senior() -> void:
	w4_state = "senior"
	_halt("seniorGuard")
	var C = G.sys("cast")
	if C:
		C.stage(true)
	if not await X.say("c_e3_senior", {"npc": "seniorGuard", "still": true}):
		return
	w4_state = "done"
	X.finish("e3_wand")


## Her gust at the young guard: he staggers back a step, the senior is there at once. One gust comes here twice, as a cast
## and as the wind that arrives: the first of them counts.
func _gust_at_guard() -> void:
	if w4_state != "wait" or X.S.busy:
		return
	w4_state = "gust"
	X.set_led("wand", "cast")
	var C = G.sys("cast")
	var yg: Vector3 = X.npc_pos("youngGuard")
	var P = X.P()
	X.fx("hit_wind", yg + Vector3(0, 1.2, 0))
	if C and P:
		var back := Vector3(yg.x - P.pos.x, 0, yg.z - P.pos.z).normalized() * 0.7
		_go("youngGuard", yg, yg + back, 2.0, false)
		C.gesture("youngGuard", "surprised")
	if await X.wait(0.5) and X.key == "c_e3_wand":
		_senior()


func hook_hide(_a, _ctx) -> void:
	X.FB._hold(null)
	X.toast("story.ui.e3_kept", "item", 3.0)


# ---- what she casts -----------------------------------------------------------------------------------------------------

func on_element(el: String, pos: Vector3, r: float, e) -> void:
	if X.key == "c_e3_wand" and el == "wind" and X.flat(pos, X.npc_pos("youngGuard")) < 2.5 + r:
		_gust_at_guard()
	on_element5(el, pos, r, e)


func on_cast(spell: String, pos: Vector3, dir: Vector3, form: String) -> void:
	if X.key == "c_e3_wand" and spell.contains("wind"):
		var yg: Vector3 = X.npc_pos("youngGuard") + Vector3(0, 1.2, 0)
		var to := yg - pos
		if to.length() < 12.0 and dir.normalized().dot(to.normalized()) > 0.8:
			_gust_at_guard()
	on_cast5(spell, pos, dir, form)


# =====================================================================================================================
# ep3-05 the stall, the ice flower, the notice; the trial's tour (well, belfry; the rampart moves to ep3-06's wall walk)

const OWN5: Array = ["c_e3_notice", "c_e3_volume", "c_e3_sill", "c_e3_ash", "c_e3_helmet"]
const TOWN_DAY := ["contraband", "c_e3_stall", "c_e3_notice", "c_e3_well", "c_e3_belfry", "tour"]

var built5 := false
var g5: Node3D
var ice_flower: Node3D
var puddle: Node3D
var stall5: Node3D
var s_state := ""               # "" | "far" | "talk" | "after"
var _iced := false
var _hat_t := 0.0


func reset5(k: String, restore: bool) -> void:
	var l: String = X.like(k)
	var show: bool = k != "" and (k in TOWN_DAY or l in ["tour", "inn", "dawnGate"])
	if show:
		_build5()
	if g5:
		X.props.stand(g5, show)
	if ice_flower:
		ice_flower.visible = show and X.led("ice", false) and l != "dawnGate"
	if puddle:
		puddle.visible = show and X.led("ice", false) and l == "dawnGate"
	s_state = ""
	_hat_t = 0.0
	_iced = false
	if k == "c_e3_stall" and not X.done("e3_stall"):
		s_state = "after" if X.vars().get("e3_stallTalked", false) else "far"
	if k == "tour" and not restore:
		X.FB._mark("spots", "rampart")
	reset8(k, restore)


func tick5(P, dt: float) -> void:
	if X.key == "c_e3_stall":
		_stall(P)
	tick8(P, dt)


## The child wears the model's own hair, not its witch's hat (as the flower girl does); checked twice a second in any
## mode, as the cast may build her again.
func _child_hat(dt: float) -> void:
	_hat_t -= dt
	if _hat_t > 0.0 or not (X.key in TOWN_DAY):
		return
	_hat_t = 0.5
	var C = G.sys("cast")
	var a = C.actor("e3Child") if C else null
	if a and C.accessory_scale(a, "Journey_ApprenticeHat") > 0.5:
		C.set_accessory(a, "Journey_ApprenticeHat", false)


func _build5() -> void:
	if built5:
		return
	built5 = true
	var Pr = X.props
	g5 = Pr.group("e3_town")
	# the child's window: frame, dark panes, a sill, shutters painted with flowers, a box of herbs and peppers
	var w: Vector3 = X.anchor("c_e3_sill")
	var win := Node3D.new()
	win.position = Vector3(w.x, X.height(w.x, w.z), w.z)
	win.rotation.y = X.face("c_e3_sill")
	g5.add_child(win)
	var frame = Pr.mat(0x5a4632, "paint")
	Pr.mesh(win, Pr.box, Pr.mat(0x2a3440, "paint"), Vector3(0, 1.75, 0.01), Vector3(0.9, 1.0, 0.02))
	for y in [1.22, 2.28]:
		Pr.mesh(win, Pr.box, frame, Vector3(0, y, 0.04), Vector3(1.04, 0.07, 0.07))
	for x in [-0.49, 0.0, 0.49]:
		Pr.mesh(win, Pr.box, frame, Vector3(x, 1.75, 0.04), Vector3(0.06, 1.1, 0.06))
	Pr.mesh(win, Pr.box, Pr.mat(0x8a6a48, "paint"), Vector3(0, 1.17, 0.13), Vector3(1.2, 0.06, 0.28))   # the sill
	var paint = Pr.mat(0x4f8580, "paint")
	var dots := [0xd8473c, 0xf0c43a, 0xf2ead8, 0x9a6ec8]
	for sx in [-1.0, 1.0]:
		var sh = Pr.mesh(win, Pr.box, paint, Vector3(sx * 0.74, 1.75, 0.04), Vector3(0.44, 1.06, 0.04))
		for i in 5:
			var dy := -0.36 + i * 0.18
			var dm = Pr.mat(int(dots[(i + int(sx + 1.0)) % dots.size()]), "paint")
			Pr.mesh(win, Pr.sphere, dm, Vector3(sx * 0.74 + (0.08 if i % 2 == 0 else -0.08), 1.75 + dy, 0.07), Vector3(0.07, 0.07, 0.02))
		sh.name = "shutter"
	Pr.mesh(win, Pr.box, Pr.mat(0x7a5a3c, "paint"), Vector3(0, 1.02, 0.2), Vector3(1.0, 0.2, 0.22))       # the box
	var herb = Pr.mat(0x5d8a3e, "paint")
	for i in 8:
		Pr.mesh(win, Pr.sphere, herb, Vector3(-0.42 + i * 0.12, 1.16 + 0.02 * (i % 2), 0.2), Vector3(0.09, 0.1, 0.09))
	for i in 3:
		Pr.mesh(win, Pr.sphere, Pr.mat(0xc8352e, "paint"), Vector3(-0.3 + i * 0.28, 1.2, 0.27), Vector3(0.035, 0.06, 0.035))
	# the ice flower (made in ep3-05) and the puddle it leaves (ep3-08), on the sill
	ice_flower = Node3D.new()
	ice_flower.position = Vector3(0.25, 1.21, 0.15)
	win.add_child(ice_flower)
	var ice = Pr.glow_mat(Color(0.78, 0.92, 1.0, 0.8), false)
	for i in 6:
		var a := TAU * i / 6.0
		Pr.mesh(ice_flower, Pr.sphere, ice, Vector3(cos(a) * 0.055, 0.08, sin(a) * 0.055), Vector3(0.05, 0.016, 0.03), Vector3(0, -a, 0.6))
	Pr.mesh(ice_flower, Pr.sphere, ice, Vector3(0, 0.085, 0), Vector3.ONE * 0.025)
	Pr.mesh(ice_flower, Pr.cyl, ice, Vector3(0, 0.04, 0), Vector3(0.012, 0.08, 0.012))
	ice_flower.visible = false
	puddle = Node3D.new()
	puddle.position = Vector3(0.25, 1.205, 0.15)
	win.add_child(puddle)
	Pr.mesh(puddle, Pr.cyl, Pr.glow_mat(Color(0.7, 0.82, 0.9, 0.55), false), Vector3.ZERO, Vector3(0.2, 0.004, 0.13))
	puddle.visible = false
	# the stall: a trestle and a bucket of paper flowers (folded: square heads on wire stems)
	var st: Vector3 = X.anchor("c_e3_stall")
	var stall := Node3D.new()
	stall5 = stall
	stall.position = Vector3(st.x, X.height(st.x, st.z), st.z)
	stall.rotation.y = X.face("c_e3_stall")
	g5.add_child(stall)
	var wood = Pr.mat(0x8a6a48, "paint")
	Pr.mesh(stall, Pr.box, wood, Vector3(0, 0.74, 0), Vector3(1.3, 0.05, 0.6))
	for sx in [-0.55, 0.55]:
		Pr.mesh(stall, Pr.box, wood, Vector3(sx, 0.37, 0), Vector3(0.06, 0.74, 0.5))
	Pr.solid(stall, Vector3(1.3, 0.8, 0.6), Vector3(0, 0.4, 0))
	var paper := [0xe8a0a0, 0xf2e2a0, 0xa8c0e8, 0xf4f0e8]
	for b in 2:
		var bx := -0.3 + b * 0.6
		Pr.mesh(stall, Pr.cyl, Pr.mat(0x6a7a86, "metal"), Vector3(bx, 0.9, 0), Vector3(0.24, 0.28, 0.24))
		for i in 9:
			var a := TAU * i / 9.0 + b
			var hp := Vector3(bx + cos(a) * 0.08, 1.2 + 0.05 * (i % 3), sin(a) * 0.08)
			Pr.mesh(stall, Pr.cyl, Pr.mat(0x4a6a3a, "paint"), (hp + Vector3(bx, 0.9, 0)) * 0.5, Vector3(0.008, 0.32, 0.008))
			Pr.mesh(stall, Pr.box, Pr.mat(int(paper[(i + b) % paper.size()]), "paint"), hp, Vector3(0.08, 0.05, 0.08), Vector3(0.3, a, 0.2))
	# the notice board at the belfry's foot: a framed board, one notice with a drawing of a shawl
	var n: Vector3 = X.anchor("c_e3_notice")
	var nb := Node3D.new()
	nb.position = Vector3(n.x, X.height(n.x, n.z), n.z)
	nb.rotation.y = X.face("c_e3_notice")
	g5.add_child(nb)
	Pr.mesh(nb, Pr.box, Pr.mat(0x6a5038, "paint"), Vector3(0, 1.65, 0.0), Vector3(1.3, 1.0, 0.06))
	Pr.mesh(nb, Pr.box, Pr.mat(0xf0e8d4, "paint"), Vector3(0.12, 1.68, 0.035), Vector3(0.46, 0.62, 0.01))
	Pr.mesh(nb, Pr.box, Pr.mat(0xb8d0dc, "paint"), Vector3(0.12, 1.76, 0.042), Vector3(0.3, 0.2, 0.004), Vector3(0, 0, 0.12))
	for i in 7:
		Pr.mesh(nb, Pr.sphere, Pr.mat(0xffffff, "paint"), Vector3(-0.02 + i * 0.045, 1.655, 0.045), Vector3(0.012, 0.012, 0.004))
	for i in 4:
		Pr.mesh(nb, Pr.box, Pr.mat(0x5a5048, "paint"), Vector3(0.12, 1.52 - i * 0.04, 0.042), Vector3(0.34 - i * 0.05, 0.008, 0.004))
	Pr.mesh(nb, Pr.box, Pr.mat(0xe6dcc6, "paint"), Vector3(-0.38, 1.6, 0.035), Vector3(0.3, 0.4, 0.01), Vector3(0, 0, -0.08))
	# the inn room (ep3-07): a small desk with a candle, her bag at the foot of the bed
	var dk: Vector3 = X.anchor("c_e3_desk")
	var desk := Node3D.new()
	desk.position = Vector3(dk.x, X.height(dk.x, dk.z), dk.z)
	desk.rotation.y = X.face("c_e3_desk")
	g5.add_child(desk)
	var dw = Pr.mat(0x6e5236, "paint")
	Pr.mesh(desk, Pr.box, dw, Vector3(0, 0.74, 0), Vector3(0.9, 0.05, 0.55))
	for sx in [-0.4, 0.4]:
		for sz in [-0.22, 0.22]:
			Pr.mesh(desk, Pr.box, dw, Vector3(sx, 0.36, sz), Vector3(0.05, 0.72, 0.05))
	Pr.mesh(desk, Pr.cyl, Pr.mat(0xf0e6cc, "paint"), Vector3(0.3, 0.84, -0.12), Vector3(0.05, 0.14, 0.05))
	var flame := Hearth.new({"kind": "candle", "size": 0.085})
	flame.position = Vector3(0.3, 0.91, -0.12)
	desk.add_child(flame)
	Pr.solid(desk, Vector3(0.9, 0.78, 0.55), Vector3(0, 0.39, 0))
	var bg: Vector3 = X.anchor("c_e3_bag")
	var bag := Node3D.new()
	bag.position = Vector3(bg.x, X.height(bg.x, bg.z), bg.z)
	bag.rotation.y = X.face("c_e3_bag")
	g5.add_child(bag)
	var leather = Pr.mat(0x7a4e30, "paint")
	Pr.mesh(bag, Pr.box, leather, Vector3(0, 0.16, 0), Vector3(0.42, 0.32, 0.22))
	Pr.mesh(bag, Pr.box, Pr.mat(0x5e3a24, "paint"), Vector3(0, 0.3, 0.06), Vector3(0.43, 0.06, 0.14), Vector3(0.35, 0, 0))
	Pr.mesh(bag, Pr.box, Pr.mat(0xc8b27a, "metal"), Vector3(0, 0.24, 0.115), Vector3(0.05, 0.05, 0.01))


func _stall(P) -> void:
	if X.done("e3_stall") or X.S.busy:
		return
	var st: Vector3 = X.anchor("c_e3_stall")
	var d: float = X.flat(P.pos, st)
	match s_state:
		"far":
			if d < 9.0 and not P.on_broom:
				s_state = "near"
				X.say("c_e3_stallCall", {"npc": "e3Child"})
		"near":
			if d < 2.8 and not P.on_broom:
				s_state = "talk"
				_stall_talk()
		"after":
			if _iced:
				return
			if X.led("ice", false):      # it stands on the sill, but the journey was left before the child had found her words
				_ice_words()
			elif d > 16.0:
				X.finish("e3_stall")


func _stall_talk() -> void:
	if not await X.say("c_e3_stall", {"npc": "e3Child", "still": true}):
		return
	X.vars()["e3_stallTalked"] = true
	X.S.save()
	s_state = "after"
	X.toast("story.ui.e3_iceHint", "", 4.5)


func hook_buy(_a, _ctx) -> void:
	X.sfx("coin")
	X.toast("story.ui.e3_paperBought", "item", 2.4)


## The ice flower on the sill: an ice cast landing on it (from the stall's talk until the inn).
func _ice_at(pos: Vector3, r: float) -> void:
	if X.led("ice", false) or _iced or not (X.key in TOWN_DAY and X.key != "contraband"):
		return
	if X.key == "c_e3_stall" and not bool(X.vars().get("e3_stallTalked", false)):
		return     # the child has not asked for anything yet
	var sill: Vector3 = X.anchor("c_e3_sill")
	sill.y = X.height(sill.x, sill.z) + 1.2
	var d: float = X.flat(pos, sill)
	var v: Dictionary = X.vars()
	var miss := int(v.get("e3_miss_ice", 0))
	var reach := (2.4 if miss >= 5 else 0.9) + r * 0.5
	if d < reach and absf(pos.y - sill.y) < 2.5:
		_iced = true
		X.set_led("ice", true)
		if ice_flower:
			ice_flower.visible = true
			ice_flower.scale = Vector3.ONE * 0.2
			create_tween().tween_property(ice_flower, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		X.fx("hit_ice", sill + Vector3(0, 0.1, 0.2), {"count": 12, "power": 0.5})
		X.sfx("freeze", sill)
		if await X.wait(0.9):
			_ice_words()
	elif d < 7.0:
		v["e3_miss_ice"] = miss + 1
		if miss + 1 == 3:
			X.toast("story.ui.e3_iceMiss", "", 3.0)


func _ice_words() -> void:
	_iced = true
	if not await X.say("c_e3_iceFlower", {"npc": "e3Child", "still": true}):
		return
	_iced = false
	if X.key == "c_e3_stall":
		X.finish("e3_stall")


## The town's look steps.
func play(step: Dictionary, ok: Callable) -> void:
	var id := str(step.get("id", ""))
	match id:
		"c_e3_notice":
			await X.S.dialogue.play("c_e3_notice", {})
			if ok.call():
				X.toast("story.ui.e3_cloth", "map", 3.0)
		_:
			await play8(step, ok)


# =====================================================================================================================
# ep3-06 the dusk brazier, the wall lamps, the south lamp · ep3-07 the volume and the board (the inn) · ep3-08 below

const LAMP_R := 39.6            # the wall walk round the town centre
const NIGHT := ["c_e3_dusk", "c_e3_lamps", "c_e3_south"]
## Lamplight feeds her mana, as the web's lit lanterns do (player.js mana regen, §3.4 fix2: + 10/s × lamp, where lamp =
## (light at her head - daylight) × 1.8 and a lit lantern's light reaches 8 m). The circuit costs ten fire casts
## (~140 mana) at dusk, when daylight regen is low; without this she runs dry before the gate lamp.
const LAMP_MANA := 10.0
const LAMP_GLOW_R := 8.0

var lamps: Array = []           # [{node, glass, light, pos, on}] lamp 0 is over the north gate (its step id keeps "south")
var _lamp_mat_off: Material
var _lamp_mat_on: Material
var _lamp_mat_hard: Material
var fire_fx = null              # the brazier's fire (a hearth node under the bowl) while it burns
var d_state := ""               # "" | "wait" | "talk" | "light" | "self" | "lit" | "burns" | "after"
var _last_form := "small"
var lantern: Node3D
var _south_on := false


func reset8(k: String, restore: bool) -> void:
	_think = k == "c_e3_board" and not restore
	var l: String = X.like(k)
	var night: bool = k in NIGHT or l in ["inn"]
	if night or k == "tour":
		_build_lamps()
	for i in lamps.size():
		var lp: Dictionary = lamps[i]
		X.props.stand(lp.node, k != "" and (night or l in ["tour", "dawnGate"] or k in TOWN_DAY))
		_lamp_show(i, _lamp_state(i) if night else 0)
	# the brazier burns from the dusk talk until the inn
	var burning: bool = (k == "c_e3_dusk" and X.done("e3_duskLit")) or k in ["c_e3_lamps", "c_e3_south"] or l == "inn"
	_brazier(burning)
	if basket:
		basket.visible = k in GATE or k in TOWN_DAY or k == "c_e3_dusk"
	d_state = ""
	if k == "c_e3_dusk" and not X.done("e3_dusk"):
		d_state = "burns" if X.done("e3_duskLit") else "wait"
	_south_on = false
	if lantern:
		lantern.visible = false
	if k == "c_e3_south" and not X.done("e3_south"):
		_build_lantern()
		lantern.visible = true
		# he is already on the road, slowly, when the step begins; the lamp's light only shows him
		_go("brother", X.anchor("c_e3_road0"), X.anchor("c_e3_road1"), 0.5)
	if k == "c_e3_lamps" and not restore and not X.done("e3_lamps"):
		X.toast("story.ui.e3_lampHint", "", 5.0)
	reset_dawn(k, restore)


func tick8(P, dt: float) -> void:
	for i in lamps.size():
		if not lamps[i].firm and _wall_in(lamps[i].pos):
			_seat_lamp(i)
	match X.key:
		"c_e3_board":
			_think_line()
		"c_e3_dusk":
			_dusk(P)
		"c_e3_south":
			_south_tick(P)
	_lamp_mana(P, dt)
	tick_dawn(P, dt)


## The web's lantern term for the lights this chapter puts up (LAMP_MANA): each lit wall lamp and the burning brazier
## light her by smoothstep(1 - d / 8 m); with daylight `day` (her own regen's: sunlight × (1 - night)) the lamps add
## (1 - day) × that, so lamplight counts at dusk and night and hardly at noon.
func _lamp_mana(P, dt: float) -> void:
	if P.mana >= P.max_mana or (lamps.is_empty() and fire_fx == null) or (P.on_broom and P.broom and P.broom.boosting):
		return
	var at: Vector3 = P.pos + Vector3(0, 1.0, 0)
	var dark := 1.0
	for lp in lamps:
		if lp.on:
			dark *= 1.0 - _glow(lp.pos.distance_to(at))
	if fire_fx != null and is_instance_valid(fire_fx):
		dark *= 1.0 - _glow(fire_fx.global_position.distance_to(at))
	if dark >= 1.0:
		return
	var day := 1.0
	var sky = G.sys("sky")
	if sky and "weather" in sky:
		day = clampf(float(sky.weather.get("sunlight", 1.0)) * (1.0 - float(sky.weather.get("night", 0.0))), 0.0, 1.0)
	P.add_mana(LAMP_MANA * clampf((1.0 - dark) * (1.0 - day) * 1.8, 0.0, 1.0) * dt)


func _glow(d: float) -> float:
	if d >= LAMP_GLOW_R:
		return 0.0
	var k := 1.0 - d / LAMP_GLOW_R
	return k * k * (3.0 - 2.0 * k)


## The lantern in the brother's hand, wherever he walks (from tick(), before the play-mode gate).
func _lantern_follow() -> void:
	if lantern and lantern.visible:
		var b = X.npc("brother")
		if b and b.anchor != null:
			lantern.global_position = b.pos + Vector3(-0.32, 0.85, 0.12).rotated(Vector3.UP, b.yaw)


# ---- the brazier at dusk ----------------------------------------------------------------------------------------------

## The brazier burning (from the dusk talk until the inn): the fire on its old ash, ~.8 m tongues, smoke off the day's
## flowers, embers and its light (systems/fx/hearth.gd). The bowl is the gate's prop (built with the town).
func _brazier(on: bool) -> void:
	if on and fire_fx == null and brazier and is_instance_valid(brazier):
		fire_fx = Hearth.new({"size": 0.8, "light": 0.6, "range": 12.0, "ground": 1.06, "smoke": 0.8, "spread": 0.2})
		fire_fx.position = Vector3(0, 1.06, 0)
		brazier.add_child(fire_fx)
	elif not on and fire_fx != null:
		if is_instance_valid(fire_fx):
			fire_fx.queue_free()
		fire_fx = null


func _dusk(P) -> void:
	if X.done("e3_dusk") or X.S.busy:
		return
	match d_state:
		"wait":
			if X.flat(P.pos, X.anchor("c_e3_brazier")) < 6.0 and not P.on_broom:
				d_state = "talk"
				await X.say("c_e3_dusk", {"npc": "seniorGuard", "still": true})
				if d_state == "talk":       # neither hook ran (a load mid-line)
					d_state = "wait"
		"burns":                            # the journey was left in the middle of the old guard's talk: he begins it again
			if X.flat(P.pos, X.anchor("c_e3_brazier")) < 6.0 and not P.on_broom:
				d_state = "lit"
				_lit_then_talk()


func hook_duskLight(_a, _ctx) -> void:
	d_state = "light"
	X.toast("story.ui.e3_fireHint", "", 4.0)


func hook_duskSelf(_a, _ctx) -> void:
	d_state = "self"
	X.set_led("lit", "him")
	_dusk_self()


func _dusk_self() -> void:
	if not await X.wait(0.2):
		return
	var b: Vector3 = X.anchor("c_e3_brazier")
	for i in 6:
		X.fx("spark", b + Vector3(0, 1.1, 0), {"count": 6})
		X.sfx("spark", b)
		if not await X.wait(0.45) or X.key != "c_e3_dusk":
			return
	if await X.say("c_e3_duskSelf", {"npc": "seniorGuard", "still": true}):
		_lit_then_talk()


func _lit_then_talk() -> void:
	X.finish("e3_duskLit")
	_brazier(true)
	if not await X.say("c_e3_duskTalk", {"npc": "seniorGuard", "still": true}):
		return
	d_state = "after"
	X.finish("e3_dusk")


func _fire_at_brazier(pos: Vector3, r: float) -> void:
	if X.key != "c_e3_dusk" or d_state != "light" or X.S.busy:
		return
	var b: Vector3 = X.anchor("c_e3_brazier")
	b.y = X.height(b.x, b.z) + 1.0
	var v: Dictionary = X.vars()
	var miss := int(v.get("e3_miss_brazier", 0))
	if X.flat(pos, b) < (2.6 if miss >= 5 else 1.1) + r * 0.3 and absf(pos.y - b.y) < 2.5:
		d_state = "lit"
		X.set_led("lit", "her")
		_brazier(true)
		X.sfx("ignite", b)
		if await X.say("c_e3_duskLit", {"npc": "seniorGuard", "still": true}):
			_lit_then_talk()
	elif X.flat(pos, b) < 8.0:
		v["e3_miss_brazier"] = miss + 1
		if miss + 1 == 3:
			X.toast("story.ui.e3_fireMiss", "", 3.0)


# ---- the wall lamps -----------------------------------------------------------------------------------------------------

func _build_lamps() -> void:
	if not lamps.is_empty():
		return
	var Pr = X.props
	var root = Pr.group("e3_lamps")
	_lamp_mat_off = Pr.mat(0x4a5058, "paint")
	_lamp_mat_on = Pr.glow_mat(Color(1.0, 0.78, 0.42, 0.95), false)
	_lamp_mat_hard = Pr.glow_mat(Color(1.0, 0.45, 0.18, 1.0), false)
	var iron = Pr.mat(0x2a2826, "metal")
	var lights: bool = X.sea._q() >= 1.0
	for i in 10:
		var n := Node3D.new()
		root.add_child(n)
		Pr.mesh(n, Pr.cyl, iron, Vector3(0, 0.7, 0), Vector3(0.07, 1.4, 0.07))
		var glass = Pr.mesh(n, Pr.box, _lamp_mat_off, Vector3(0, 1.62, 0), Vector3(0.32, 0.42, 0.32))
		Pr.mesh(n, Pr.cyl, iron, Vector3(0, 1.88, 0), Vector3(0.28, 0.1, 0.28))
		Pr.mesh(n, Pr.box, iron, Vector3(0, 1.4, 0), Vector3(0.36, 0.04, 0.36))
		Pr.solid(n, Vector3(0.4, 1.95, 0.4), Vector3(0, 0.98, 0))   # so a cast stops on the lamp
		var li: OmniLight3D = null
		if lights:
			li = OmniLight3D.new()
			li.light_color = Color(1.0, 0.74, 0.42)
			li.light_energy = 1.6
			li.omni_range = 7.0
			li.position = Vector3(0, 1.6, 0)
			li.visible = false
			n.add_child(li)
		lamps.append({"node": n, "glass": glass, "light": li, "pos": Vector3.ZERO, "on": false, "firm": false})
		_seat_lamp(i)


## Lamp i on the wall walk: round from the north gate (angle PI: -z); one that would stand on a tower's roof moves along to
## the walk. While the wall is out of reach only the land under it is known (not firm): once more when it is in (tick8).
func _seat_lamp(i: int) -> void:
	var c := Vector3(float(X.FB.CROWN.x), float(X.FB.CROWN.get("y", 50.0)), float(X.FB.CROWN.z))
	var a0 := PI + TAU * i / 10.0
	var at := Vector3.ZERO
	for da: float in [0.0, 0.07, -0.07, 0.14, -0.14, 0.21, -0.21]:
		at.x = c.x + sin(a0 + da) * LAMP_R
		at.z = c.z + cos(a0 + da) * LAMP_R
		at.y = X.S.ground(at.x, at.z, 80.0)
		if at.y < c.y + 9.5:
			break
	var lp: Dictionary = lamps[i]
	lp.node.position = at
	lp.pos = at + Vector3.UP * 1.62
	lp.firm = _wall_in(at)


func _wall_in(at: Vector3) -> bool:
	var W = G.sys("world")
	return W == null or W.ground_ready(at.x, at.z)


## 0 off · 1 lit · 2 lit too hard (saved in the quest vars, so a load keeps the circuit)
func _lamp_state(i: int) -> int:
	var v = X.vars().get("e3_lamps")
	return int(v.get(str(i), 0)) if v is Dictionary else 0


func _lamp_set(i: int, st: int) -> void:
	var v: Dictionary = X.vars()
	var m: Dictionary = v.get("e3_lamps") if v.get("e3_lamps") is Dictionary else {}
	m[str(i)] = st
	v["e3_lamps"] = m
	_lamp_show(i, st)
	X.S.save()


func _lamp_show(i: int, st: int) -> void:
	if i >= lamps.size():
		return
	var lp: Dictionary = lamps[i]
	lp.on = st > 0 and lp.node.visible
	lp.glass.material_override = _lamp_mat_off if st == 0 else (_lamp_mat_hard if st == 2 else _lamp_mat_on)
	if lp.light:
		lp.light.visible = st > 0
		lp.light.light_energy = 2.6 if st == 2 else 1.6


func _lit_count() -> int:
	var n := 0
	for i in range(1, lamps.size()):
		if _lamp_state(i) > 0:
			n += 1
	return n


func _lamp_fire(el: String, pos: Vector3, r: float) -> void:
	var k: String = X.key
	if not (k == "c_e3_lamps" or k == "c_e3_south") or X.S.busy:
		return
	var v: Dictionary = X.vars()
	var miss := int(v.get("e3_miss_lamps", 0))
	var reach := (2.4 if miss >= 5 else 1.2) + r * 0.3
	var hit := -1
	var near := false
	for i in lamps.size():
		if (i == 0) != (k == "c_e3_south"):
			continue
		var lp: Vector3 = lamps[i].pos
		var d: float = X.flat(pos, lp)
		if d < reach and absf(pos.y - lp.y) < 2.5:
			hit = i
			break
		if d < 7.0 and absf(pos.y - lp.y) < 5.0:
			near = true
	if hit < 0:
		if near and el == "fire":
			v["e3_miss_lamps"] = miss + 1
			if miss + 1 == 3:
				X.toast("story.ui.e3_lampMiss", "", 3.0)
		return
	if el == "water":
		if _lamp_state(hit) > 0:
			_lamp_set(hit, 0)
			X.fx("extinguish", lamps[hit].pos)
			X.sfx("lantern_out", lamps[hit].pos)
		return
	if el != "fire" or _lamp_state(hit) == 1:
		return
	var hard: bool = _last_form == "big" or r >= 3.5
	_lamp_set(hit, 2 if hard else 1)
	X.fx("ignite", lamps[hit].pos, {"count": 8})
	X.sfx("lantern_ignite", lamps[hit].pos)
	if hard:
		X.fx("smoke", lamps[hit].pos + Vector3(0, 0.3, 0))
		X.set_led("scorched", int(X.led("scorched", 0)) + 1)
		if not v.get("e3_hardTold", false):
			v["e3_hardTold"] = true
			X.say("c_e3_lampHard")
	if hit == 0:
		_south_beat()
		return
	var n := _lit_count()
	X.toast("story.ui.e3_lamps", "", 2.0, {"n": n})
	if n >= 9:
		X.finish("e3_lamps")


# ---- the last lamp, over the north gate: the young guard out of uniform on the road to the wood ---------------------------

func _build_lantern() -> void:
	if lantern:
		return
	var Pr = X.props
	lantern = Pr.group("e3_lantern")
	Pr.mesh(lantern, Pr.box, Pr.glow_mat(Color(1.0, 0.8, 0.45, 1.0), false), Vector3.ZERO, Vector3(0.14, 0.2, 0.14))
	if X.sea._q() >= 1.0:
		var li := OmniLight3D.new()
		li.light_color = Color(1.0, 0.76, 0.42)
		li.light_energy = 1.4
		li.omni_range = 6.0
		lantern.add_child(li)


func _south_tick(P) -> void:
	if X.done("e3_south") or _south_on:
		return
	if X.vars().get("e3_lamps") is Dictionary and _lamp_state(0) > 0 and not X.S.busy:
		_south_beat()


func _south_beat() -> void:
	if _south_on or X.done("e3_south"):
		return
	_south_on = true
	var from: Vector3 = X.npc_pos("brother")
	_walkers.erase("brother")
	_go("brother", from, X.anchor("c_e3_road2"), 1.5)
	X.S.busy = true
	var P = X.P()
	if P:
		P.set_control(false)
		if P.on_broom and P.broom:
			P.broom.speed = 0.0
	var cam = G.sys("camera")
	var lp: Vector3 = lamps[0].pos if not lamps.is_empty() else from + Vector3(0, 9, 0)
	if cam:
		# over the battlements and out along the road he takes: his light grows small there
		var out := Vector3(lp.x - float(X.FB.CROWN.x), 0, lp.z - float(X.FB.CROWN.z)).normalized()
		cam.cinematic(lp + Vector3(0, 1.2, 0) + out * 2.2, from + (X.anchor("c_e3_road2") - from).limit_length(20.0), 1.6)
	if not await X.wait(1.8) or X.key != "c_e3_south":
		return
	X.S.busy = false
	if not await X.say("c_e3_south", {"keep_cam": true, "still": true}):
		return
	if cam:
		cam.release()
	if P:
		P.set_control(true)
	X.finish("e3_south")


# ---- what she casts (town, scenes five to eight) --------------------------------------------------------------------

func on_element5(el: String, pos: Vector3, r: float, e) -> void:
	if el == "ice":
		_ice_at(pos, r)
		_lump_at(pos, r)
		return
	# a fire left burning on the ground (a field) is not her aim at a lamp
	var info = e.get("info") if e is Dictionary else null
	if info is Dictionary and str(info.get("kind", "")) == "field":
		return
	if el == "fire":
		_fire_at_brazier(pos, r)
		_lamp_fire(el, pos, r)
	elif el == "water":
		_lamp_fire(el, pos, r)


func on_cast5(spell: String, _pos: Vector3, _dir: Vector3, form: String) -> void:
	if spell.contains("fire"):
		_last_form = form


# ---- ep3-07 the inn: the volume, the board --------------------------------------------------------------------------

## The board (c_e3_board) is the kit's deduce step (K3: data/story/ep3/boards.json e3_lure; its page, the doubt line,
## hints after 3 misses, the right card marked after 5, the done line). Here only her line as the step begins.
var _think := false


func _think_line() -> void:
	if _think and not X.S.busy:
		_think = false
		X.say("c_e3_boardOpen")


func play8(step: Dictionary, ok: Callable) -> void:
	var id := str(step.get("id", ""))
	match id:
		"c_e3_volume":
			await X.S.dialogue.play("c_e3_volume", {})
		_:
			await play_dawn(step, ok)


# =====================================================================================================================
# ep3-08 the dawn: the puddle on the sill (an ice cast at it leaves a lump, not a flower), the cold ash, the junior's
# helmet on its peg by the bag table; the trial's dawnGate talk is replaced in the locale (docs/story/scripts/ep3-08.md)

const DAWN := ["c_e3_sill", "c_e3_dawnWell", "c_e3_ash", "c_e3_helmet", "dawnGate"]

var peg: Node3D
var helmet: Node3D
var strap: Node3D
var lump: Node3D


func reset_dawn(k: String, _restore: bool) -> void:
	var dawn: bool = k in DAWN
	if dawn:
		_build_dawn()
	if helmet:
		helmet.visible = dawn
		_strap_show()
	if lump:
		lump.visible = dawn and bool(X.vars().get("e3_sillLump", false))
	if puddle and lump and lump.visible:
		puddle.visible = false
	if stall5:
		X.props.stand(stall5, not dawn and g5.visible)


func tick_dawn(_P, _dt: float) -> void:
	pass


func play_dawn(step: Dictionary, _ok: Callable) -> void:
	var id := str(step.get("id", ""))
	var P = X.P()
	if P and P.has_method("play_action"):
		P.play_action("interact", {"face": X.S.target(step)})
	await X.S.dialogue.play(id, {"npc": "e3Child" if id == "c_e3_sill" else ""})


func _build_dawn() -> void:
	if peg:
		return
	var Pr = X.props
	var a: Vector3 = X.anchor("c_e3_peg")
	peg = Node3D.new()
	peg.name = "e3_peg"
	peg.position = Vector3(a.x, X.height(a.x, a.z), a.z)
	peg.rotation.y = X.face("c_e3_peg")
	if g4:
		g4.add_child(peg)
	else:
		Pr.group("e3_dawn").add_child(peg)
	var wood = Pr.mat(0x6a4c32, "paint")
	Pr.mesh(peg, Pr.cyl, wood, Vector3(0, 0.85, 0), Vector3(0.1, 1.7, 0.1))
	Pr.mesh(peg, Pr.box, wood, Vector3(0, 0.03, 0), Vector3(0.5, 0.06, 0.5))
	Pr.mesh(peg, Pr.cyl, wood, Vector3(0, 1.5, 0.12), Vector3(0.03, 0.22, 0.03), Vector3(PI * 0.5, 0, 0))
	Pr.solid(peg, Vector3(0.3, 1.7, 0.3), Vector3(0, 0.85, 0))
	# the helmet: a steel cap with a brim and a plume socket, hung by its strap from the peg
	helmet = Node3D.new()
	helmet.position = Vector3(0, 1.36, 0.2)
	peg.add_child(helmet)
	var steel = Pr.mat(0x8c939c, "metal")
	Pr.mesh(helmet, Pr.sphere, steel, Vector3(0, 0.06, 0), Vector3(0.22, 0.17, 0.24))
	Pr.mesh(helmet, Pr.cyl, steel, Vector3(0, -0.02, 0), Vector3(0.27, 0.02, 0.29))
	Pr.mesh(helmet, Pr.cyl, Pr.mat(0x5a3a2a, "paint"), Vector3(0, 0.2, 0), Vector3(0.025, 0.06, 0.025))
	strap = Node3D.new()
	strap.position = Vector3(0.1, -0.03, 0.02)
	helmet.add_child(strap)
	Pr.mesh(strap, Pr.box, Pr.mat(0x4a3424, "paint"), Vector3(0, -0.14, 0), Vector3(0.025, 0.28, 0.006))
	helmet.visible = false
	# the lump an ice cast leaves on the wet sill
	if puddle:
		lump = Node3D.new()
		lump.position = puddle.position
		puddle.get_parent().add_child(lump)
		var ice = Pr.glow_mat(Color(0.78, 0.92, 1.0, 0.8), false)
		Pr.mesh(lump, Pr.sphere, ice, Vector3(0, 0.035, 0), Vector3(0.09, 0.05, 0.07), Vector3(0.2, 0.5, 0.1))
		Pr.mesh(lump, Pr.sphere, ice, Vector3(0.04, 0.06, 0.02), Vector3(0.04, 0.035, 0.035))
		lump.visible = false


func _strap_show() -> void:
	if strap == null:
		return
	var tucked := bool(X.vars().get("e3_strap", false))
	strap.scale = Vector3(1.0, 0.25 if tucked else 1.0, 1.0)
	strap.rotation.z = 0.0 if tucked else 0.12


## An ice cast landing on the wet sill before she looks: a lump of ice, not a flower.
func _lump_at(pos: Vector3, r: float) -> void:
	if X.key != "c_e3_sill" or X.S.busy or lump == null or bool(X.vars().get("e3_sillLump", false)):
		return
	var sill: Vector3 = X.anchor("c_e3_sill")
	sill.y = X.height(sill.x, sill.z) + 1.2
	if X.flat(pos, sill) < 1.6 + r * 0.5 and absf(pos.y - sill.y) < 2.5:
		X.vars()["e3_sillLump"] = true
		lump.visible = true
		if puddle:
			puddle.visible = false
		X.fx("hit_ice", sill + Vector3(0, 0.1, 0.2), {"count": 10, "power": 0.5})
		X.sfx("freeze", sill)


func if_sillLump(_a, _ctx) -> bool:
	return bool(X.vars().get("e3_sillLump", false))


## Touching the cold ash: grey flakes lift on the wind (and a scrap of cloth when the bouquet burned).
func hook_ashFlakes(_a, _ctx) -> void:
	var b: Vector3 = X.anchor("c_e3_brazier")
	b.y = X.height(b.x, b.z) + 1.1
	var kept: bool = X.led("kept", false)
	X.fx("petals", b, {"color": Color(0.72, 0.7, 0.66), "count": 6 if kept else 14, "power": 0.5})
	X.fx("dust", b, {"color": Color(0.55, 0.54, 0.52), "power": 0.4})


func hook_strap(_a, _ctx) -> void:
	X.vars()["e3_strap"] = true
	_strap_show()
	X.S.save()
