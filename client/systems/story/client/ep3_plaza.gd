extends Node
## ep3 plaza — the first afternoon in 塔冠之国 after the notice (ep3-05, docs/story/scripts/ep3-05.md §3–§5).
##   c_e3_well    the two old folk at the well, overheard (the trial's `tour_well` lines, as subtitles; she keeps
##                control). They talk while she is near and on foot. Staring at them from close by, running at them,
##                a cast or landing the broom beside them makes them change the subject; the line comes again 3 s
##                later. Turning the windlass is a cover: drawing water, she can stand right beside them. A hint at 3
##                hushes; from 5, staring no longer counts and a hush is short.
##   c_e3_belfry  up the belfry: from beside its spire she finds the sea's red speck herself (her view on it for a
##                moment); a thought after 25 s, the camera finds it after 45 s; then the trial's `tour_belfry` lines.
##                The sea itself lies below the canopy from here: what shows is a haze of red petals the wind lifts
##                off it, just over the trees (shown only in this step).
##   herbs        (no step) a water cast on the herb box under the child's window: the herbs lift, a bud shows, and
##                the child pinches it off (a country where even herbs may not flower).
##   c_e3_dawnWell (ep3-08, docs/story/scripts/ep3-08.md) the same two at dawn, overheard the same way: last night at
##                the north gate. The town after one night, told by what the well talks about.
## The two afternoon steps mark the trial's tour stops they replace, so `tour` ends as soon as it starts. Part of the
## chapter stage (ep3_stage.gd).

## overheard steps: lines, the var counting heard lines, the save flag, the hush lines
const LISTEN := {
	"c_e3_well": ["tour_well", "e3_heard", "e3_well", "c_e3_wellHush"],
	"c_e3_dawnWell": ["c_e3_dawnWell", "e3_heard2", "e3_dawnWell", "c_e3_dawnHush"],
}
const AFTERNOON := ["c_e3_stall", "c_e3_notice", "c_e3_well", "c_e3_belfry", "tour"]
const DAY := ["c_e3_stall", "c_e3_notice", "c_e3_well", "c_e3_belfry", "tour", "c_e3_dawnWell"]
const R_HEAR := 7.0             # m: she hears them
const R_STARE := 3.2            # m: staring from this close hushes them
const STARE_T := 1.6            # s of staring
const RUN := 5.0                # m/s: running at them (within 2 m)
const HUSH := 3.0               # s: the line again after this (widened: 1.5)
const CRANK := 6.0              # s: one bucket
const LOOK_DEG := 10.0          # the speck: her view this close to it
const LOOK_T := 0.8             # s
const TOP_R := 6.0              # m round the belfry's top
const BELFRY_HINT := 25.0       # s at the top
const BELFRY_GIVE := 45.0

var X
var g: Node3D
var built := false

# the well
var _lines: Array = []
var _i := 0
var _t := 0.0
var _dur := 0.0
var _on := false
var _hold := 0.0
var _stare := 0.0
var _was_broom := false
var _hot = null
var _cranking := false
var _crank_t := 0.0
var _winch: Node3D
var _bucket: Node3D
var _drank := false
var _ctx := {}

# the belfry
var _haze: MeshInstance3D
var _top_t := 0.0
var _look_t := 0.0
var _hinted := false
var _finding := false

# the herbs
var _herbs: Node3D
var _bud: Node3D
var _herb_told := false
var _herbing := false
var _coached := false


func _init(st) -> void:
	X = st
	name = "ep3_plaza"


func owns(_id: String) -> bool:
	return false


func play(_step: Dictionary, _ok: Callable) -> void:
	pass


# ---- lifecycle --------------------------------------------------------------------------------------------------------

func reset(k: String, _restore: bool) -> void:
	if _cranking:
		_crank_end(false)
	if _coached:
		_coach({})
	_on = false
	_hold = 0.0
	_stare = 0.0
	_t = 0.0
	_top_t = 0.0
	_look_t = 0.0
	_hinted = false
	_finding = false
	_herbing = false
	_herb_told = false
	_was_broom = false
	# the windlass and the herbs stay in the plaza from the stall to the dawn (no pop-in between steps)
	var show: bool = k in DAY or (k != "" and X.like(k) in ["tour", "inn", "dawnGate"])
	if show:
		_build()
	if g:
		g.visible = show
	if _bud:
		_bud.visible = false
	if _herbs:
		_herbs.visible = show and bool(X.vars().get("e3_herbs", false))
	if k == "c_e3_belfry" and not X.done("e3_belfry"):
		_build_haze()
	if _haze:
		_haze.visible = k == "c_e3_belfry" and not X.done("e3_belfry")
	var lis: bool = LISTEN.has(k) and not X.done(LISTEN[k][2])
	_hotspot(lis)
	if lis:
		var L = X.S.dialogue.lines(LISTEN[k][0]) if X.S and X.S.dialogue else null
		_lines = L if L is Array else []
		_i = int(X.vars().get(LISTEN[k][1], 0))
		var kl = X._kit_ledger()
		_ctx = {"id": "listen", "vars": kl.all() if kl else {}, "opts": {}, "partner": ""}
	if k == "tour":
		# the trial's stops this part replaced (an old save at `tour` keeps the trial's own stops)
		if X.done("e3_well"):
			X.FB._mark("spots", "well")
		if X.done("e3_belfry"):
			X.FB._mark("spots", "belfry")


func tick(dt: float) -> void:
	var k: String = X.key
	if not (k in DAY) or G.mode != "play":
		return
	var P = X.P()
	if P == null:
		return
	if _cranking:
		_crank(P, dt)
	if LISTEN.has(k):
		_well(P, dt)
	elif k == "c_e3_belfry":
		_belfry(P, dt)
	_herb_near(P)


func on_element(el: String, pos: Vector3, r: float, _e) -> void:
	if el == "water":
		_water_at(pos, r)


func on_cast(_spell: String, pos: Vector3, _dir: Vector3, _form: String) -> void:
	if LISTEN.has(X.key) and not X.done(LISTEN[X.key][2]) and X.flat(pos, _mid()) < 10.0:
		_hush("cast")


# ---- props ---------------------------------------------------------------------------------------------------------------

func _build() -> void:
	if built:
		return
	built = true
	var Pr = X.props
	g = Pr.group("e3_plaza")
	# the windlass over the trial's well: two posts, a drum with a crank, the rope and a bucket
	var w: Vector3 = X.anchor("c_e3_well")
	var well := Node3D.new()
	well.position = Vector3(w.x, X.height(w.x, w.z), w.z)
	g.add_child(well)
	var wood = Pr.mat(0x6e5236, "paint")
	for sx in [-0.85, 0.85]:
		Pr.mesh(well, Pr.box, wood, Vector3(sx, 1.0, 0), Vector3(0.1, 2.0, 0.1))
	_winch = Node3D.new()
	_winch.position = Vector3(0, 1.75, 0)
	well.add_child(_winch)
	Pr.mesh(_winch, Pr.cyl, Pr.mat(0x7a5a3c, "paint"), Vector3.ZERO, Vector3(0.14, 1.7, 0.14), Vector3(0, 0, PI / 2))
	Pr.mesh(_winch, Pr.box, wood, Vector3(0.95, 0.0, 0.12), Vector3(0.05, 0.05, 0.28))
	Pr.mesh(_winch, Pr.box, wood, Vector3(1.0, 0.0, 0.25), Vector3(0.12, 0.04, 0.04))
	_bucket = Node3D.new()
	well.add_child(_bucket)
	Pr.mesh(_bucket, Pr.cyl, Pr.mat(0x7c6448, "paint"), Vector3.ZERO, Vector3(0.28, 0.26, 0.28))
	Pr.mesh(_bucket, Pr.cyl, Pr.mat(0x3e3a36, "metal"), Vector3(0, 0.1, 0), Vector3(0.3, 0.03, 0.3))
	Pr.mesh(_bucket, Pr.cyl, Pr.mat(0xb8a77e, "paint"), Vector3(0, 0.6, 0), Vector3(0.015, 1.0, 0.015))
	_bucket_at(0.0)
	# the herb box's new growth and the bud (the box itself is the town's, under the child's window)
	var s: Vector3 = X.anchor("c_e3_sill")
	var box := Node3D.new()
	box.position = Vector3(s.x, X.height(s.x, s.z), s.z)
	box.rotation.y = X.face("c_e3_sill")
	g.add_child(box)
	_herbs = Node3D.new()
	box.add_child(_herbs)
	var leaf = Pr.mat(0x6fa648, "paint")
	for i in 6:
		Pr.mesh(_herbs, Pr.sphere, leaf, Vector3(-0.36 + i * 0.14, 1.24 + 0.03 * (i % 2), 0.2), Vector3(0.08, 0.12, 0.08))
	_herbs.visible = false
	_bud = Node3D.new()
	_bud.position = Vector3(0.06, 1.3, 0.2)
	box.add_child(_bud)
	Pr.mesh(_bud, Pr.cyl, leaf, Vector3(0, 0.04, 0), Vector3(0.01, 0.1, 0.01))
	for i in 4:
		Pr.mesh(_bud, Pr.sphere, Pr.mat(0xe8dcf0, "paint"), Vector3(0, 0.07 + i * 0.025, 0), Vector3.ONE * (0.028 - i * 0.004))
	_bud.visible = false


## 0 = the bucket down the shaft, 1 = up at the rim (the rope shortens with it)
func _bucket_at(f: float) -> void:
	if _bucket:
		_bucket.position = Vector3(0, lerpf(0.25, 1.15, f), 0)
		_bucket.visible = f > 0.05


# ---- c_e3_well: overheard -------------------------------------------------------------------------------------------------

func _mid() -> Vector3:
	return (X.npc_pos("e3OldA") + X.npc_pos("e3OldB")) * 0.5


func _wide() -> bool:
	return int(X.vars().get("e3_hush", 0)) >= 5


func _well(P, dt: float) -> void:
	if X.done(LISTEN[X.key][2]):
		return
	if _i >= _lines.size():
		_hold -= dt
		if _hold <= 0.0 and not _cranking:
			_coach({})
			_end_well()
		return
	var mid := _mid()
	var d: float = X.flat(P.pos, mid)
	var landed: bool = _was_broom and not P.on_broom
	_was_broom = P.on_broom
	if landed and d <= R_HEAR:
		_hush("land")
		return
	if _hold > 0.0:
		_hold -= dt
		return
	if X.S.busy and not _cranking:
		return
	var near: bool = not P.on_broom and d <= R_HEAR and absf(P.pos.y - mid.y) < 4.0
	if not near:
		if _on:
			_coach({})
			_on = false
		_stare = 0.0
		return
	if P.speed > RUN and d < 2.6:
		_hush("ran")
		return
	if not _cranking and not _wide():
		if P.speed < 0.6 and d < R_STARE and _facing(mid):
			_stare += dt
		else:
			_stare = maxf(0.0, _stare - dt * 2.0)
		if _stare >= STARE_T:
			_hush("stare")
			return
	var ln = _lines[_i]
	if not _on:
		if not (ln is Dictionary) or not X.S.dialogue._eval_if(ln.get("if"), _ctx):
			_i += 1
			return
		var who := str(ln.get("who", ""))
		var text: String = X.S.dialogue.fill(ln.get("text", ""), X.vars())
		_coach({"who": who if who != "narrator" else "", "line": text, "dur": 0.0})
		_on = true
		_t = 0.0
		_dur = 2.4 + 0.12 * text.length()
	_t += dt
	if _t >= _dur:
		_i += 1
		X.vars()[LISTEN[X.key][1]] = _i
		_on = false
		if _i >= _lines.size():
			_hold = 1.2


func _facing(at: Vector3) -> bool:
	var cam = G.sys("camera")
	var c3: Camera3D = cam.get("cam") if cam else null
	if c3 == null:
		return false
	var f: Vector3 = cam.forward
	var to: Vector3 = at - c3.global_position
	f.y = 0.0
	to.y = 0.0
	return f.length() > 0.01 and to.length() > 0.01 and f.normalized().dot(to.normalized()) > 0.8


## They notice her: a change of subject, the line again after a pause. Counted as a miss (hint at 3, wider at 5).
func _hush(_why: String) -> void:
	if not LISTEN.has(X.key) or X.done(LISTEN[X.key][2]) or _hold > 0.0 or _i >= _lines.size():
		return
	var P = X.P()
	if P == null or X.flat(P.pos, _mid()) > R_HEAR * 1.5:
		return
	var v: Dictionary = X.vars()
	var n := int(v.get("e3_hush", 0)) + 1
	v["e3_hush"] = n
	_on = false
	_stare = 0.0
	_hold = 1.5 if n >= 5 else HUSH
	var H = X.S.dialogue.lines(LISTEN[X.key][3])
	if H is Array and H.size() and H[(n - 1) % H.size()] is Dictionary:
		var ln: Dictionary = H[(n - 1) % H.size()]
		_coach({"who": str(ln.get("who", "")), "line": X.S.dialogue.fill(ln.get("text", ""), v), "dur": _hold})
	if n == 3:
		X.toast("story.ui.e3_wellHint", "", 5.0)


func _end_well() -> void:
	_hotspot(false)
	if X.key == "c_e3_well":
		X.FB._mark("spots", "well")
		X.toast("story.ui.tour.well", "map", 2.4)
	X.finish(LISTEN[X.key][2])


func _hotspot(on: bool) -> void:
	var I = G.sys("interact")
	if on and _hot == null and I:
		_hot = I.add({"get_pos": func(_o): return X.anchor("c_e3_well") + Vector3(0, 1.0, 0), "radius": 2.0, "priority": 20,
			"prompt": func(): return G.t("story.ui.e3_crank"),
			"enabled": func(): return LISTEN.has(X.key) and not _cranking and not X.S.busy,
			"on_interact": func(): _crank_start()})
	elif not on and _hot != null:
		_hot.remove()
		_hot = null


func _crank_start() -> void:
	var P = X.P()
	if P == null or P.on_broom:
		return
	_cranking = true
	_crank_t = 0.0
	_stare = 0.0
	P.set_control(false)
	var w: Vector3 = X.anchor("c_e3_well")
	P.yaw = atan2(w.x - P.pos.x, w.z - P.pos.z)
	X.sfx("hit_wood", w)


func _crank(_P, dt: float) -> void:
	_crank_t += dt
	var f := clampf(_crank_t / CRANK, 0.0, 1.0)
	if _winch:
		_winch.rotation.x = -_crank_t * 3.2
	_bucket_at(f)
	if _crank_t >= CRANK:
		_crank_end(true)


func _crank_end(full: bool) -> void:
	_cranking = false
	var P = X.P()
	if P:
		P.set_control(true)
	if full:
		X.sfx("splash", X.anchor("c_e3_well") + Vector3(0, 1.0, 0))
		if not _drank:
			_drank = true
			X.toast("story.ui.e3_drank", "", 2.6)
		create_tween().tween_method(_bucket_at, 1.0, 0.0, 2.0).set_delay(1.2)
	else:
		_bucket_at(0.0)


# ---- c_e3_belfry: the red speck --------------------------------------------------------------------------------------------

func _belfry(P, dt: float) -> void:
	if X.done("e3_belfry") or _finding or X.S.busy:
		return
	var top: Vector3 = X.anchor("c_e3_belfry")
	if X.flat(P.pos, top) > TOP_R or P.pos.y < top.y - 6.0:
		_look_t = 0.0
		return
	_top_t += dt
	var cam = G.sys("camera")
	var c3: Camera3D = cam.get("cam") if cam else null
	if c3:
		var to := _speck() - c3.global_position
		var ang := rad_to_deg(acos(clampf(cam.forward.normalized().dot(to.normalized()), -1.0, 1.0)))
		_look_t = _look_t + dt if ang < LOOK_DEG else 0.0
	if _look_t >= LOOK_T or _top_t >= BELFRY_GIVE:
		_found()
	elif _top_t >= BELFRY_HINT and not _hinted:
		_hinted = true
		var H = X.S.dialogue.lines("c_e3_belfryHint")
		if H is Array and H.size() and H[0] is Dictionary:
			_coach({"who": "elaina", "line": X.S.dialogue.fill(H[0].get("text", ""), X.vars()), "dur": 5.0})


## The red haze over the sea: just above the canopy, so it shows from the belfry (the sea's own heads are hidden by the
## trees from there).
func _speck() -> Vector3:
	var s: Vector3 = X.FB.SEA
	return Vector3(s.x, X.height(s.x, s.z) + 20.0, s.z)


func _build_haze() -> void:
	if _haze:
		return
	var q := QuadMesh.new()
	q.size = Vector2(18.0, 7.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.88, 0.2, 0.24, 0.8)
	m.albedo_texture = tex
	m.disable_fog = true
	_haze = MeshInstance3D.new()
	_haze.mesh = q
	_haze.material_override = m
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	X.props.ensure().add_child(_haze)
	_haze.global_position = _speck()


func _found() -> void:
	_finding = true
	_coach({})
	var ses: int = X.S.session
	X.S.busy = true
	var P = X.P()
	if P:
		P.set_control(false)
		if P.on_broom and P.broom:
			P.broom.speed = 0.0
			P.broom.vy = maxf(P.broom.vy, 0.0)
	# from beside the spire, over the roofs and the wall, to the haze over the trees
	var top: Vector3 = X.anchor("c_e3_belfry")
	var sp := _speck()
	var out := Vector3(sp.x - top.x, 0.0, sp.z - top.z).normalized()
	var at := Vector3(top.x, top.y - 1.0, top.z) + out * 3.0
	if P:
		# hovering there herself (it is the best place to look from), or in the way: then as she sees it, past her brim
		var face: Vector3 = P.visual_pos + Vector3.UP * 1.2
		if face.distance_to(Geometry3D.get_closest_point_to_segment(face, at - out, sp)) < 1.9:
			at = face + out * 1.5 + Vector3.UP * 0.2
	var cam = G.sys("camera")
	if cam:
		await cam.cinematic(at, sp, 1.6)
	if ses != X.S.session:
		return
	await X.S.dialogue.play("tour_belfry", {"cam": false, "keep_cam": true})
	if ses != X.S.session:
		return
	if cam:
		cam.release()
	X.S.busy = false
	if P:
		P.set_control(true)
	X.FB._mark("spots", "belfry")
	X.toast("story.ui.tour.belfry", "map", 2.4)
	X.finish("e3_belfry")


# ---- the herbs ---------------------------------------------------------------------------------------------------------

func _box() -> Vector3:
	var s: Vector3 = X.anchor("c_e3_sill")
	var f: float = X.face("c_e3_sill")
	return Vector3(s.x, X.height(s.x, s.z) + 1.1, s.z) + Vector3(0, 0, 0.2).rotated(Vector3.UP, f)


func _herb_open() -> bool:
	return X.key in AFTERNOON and bool(X.vars().get("e3_stallTalked", false)) and not bool(X.vars().get("e3_herbs", false))


func _herb_near(P) -> void:
	if _herb_told or not _herb_open() or X.S.busy:
		return
	if X.flat(P.pos, _box()) < 3.0 and not P.on_broom:
		_herb_told = true
		X.toast("story.ui.e3_herbHint", "", 4.0)


func _water_at(pos: Vector3, r: float) -> void:
	if _herbing or not _herb_open():
		return
	var b := _box()
	if X.flat(pos, b) > 1.3 + r * 0.5 or absf(pos.y - b.y) > 2.5:
		return
	_herbing = true
	X.vars()["e3_herbs"] = true
	if _herbs:
		_herbs.visible = true
		_herbs.scale = Vector3(1, 0.3, 1)
		create_tween().tween_property(_herbs, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _bud:
		_bud.visible = true
		_bud.scale = Vector3.ONE * 0.1
		create_tween().tween_property(_bud, "scale", Vector3.ONE, 1.0).set_delay(0.5)
	X.fx("hit_water", b, {"count": 8, "power": 0.4})
	if not await X.wait(1.4) or not await X.say("c_e3_herbs", {"npc": "e3Child", "still": true}):
		return
	_herbing = false
	X.S.save()


## do: e3:plaza.pinch — the child pinches the bud off
func hook_pinch(_a, _ctx) -> void:
	if _bud:
		_bud.visible = false
	X.sfx("pickup", _box())


# ---- helpers -------------------------------------------------------------------------------------------------------------

func _coach(o: Dictionary) -> void:
	_coached = not o.is_empty()
	var ui = G.sys("ui")
	if ui and ui.has_method("coach"):
		ui.coach(o)
