extends Node
## ep3 wood — the deep wood on day one (ep3-01 「无天之林」: the fork, the moss gap, the wood's mouth, the wood's magic)
## and on day two (ep3-09 「灰色的林道」: the boot prints, the vines that creep back, the ordinary gust). Scripts
## docs/story/scripts/ep3-01.md, ep3-09.md. Part of the chapter stage (ep3_stage.gd).
##
## The way is the web's lane (journey-map DEEPWOOD.lane). The wood keeps a traveller on it: more than OFF m off the lane
## in these steps, a short fade and she is back on it where she left it, facing on (seconds, never a trip back).

const DAY1 := ["canopy", "snag", "c_e3_fork", "c_e3_moss", "c_e3_gust"]
const OWN1 := ["c_e3_fork", "c_e3_moss", "c_e3_gust"]
const OFF := 18.0
const CEIL := 11.0
const PART_SEC := 12.0
const MANA_RATE := 3.0          # extra mana per second under the canopy (her own regen comes on top)

var X       # the stage
var lane: PackedVector2Array = PackedVector2Array()
var built1 := false
var g1: Node3D
var lintel = null               # the craft log across the boulders (the star thread lifts it)
var lintel_rest := Vector3.ZERO
var curtain: Node3D
var curtain_body: StaticBody3D
var boughs: Node3D
var boughs_body: StaticBody3D
var parted := 0.0               # seconds the moss stays parted
var lifted := false
var misses := 0
var flung := false
var _open := 0.0                # eased 0..1 curtain opening
var _push := 0.0
var _bump_t := 0.0
var _motes = null
var _mana_told := false
var _loop_n := 0
var _moving_back := false
# lane coordinates of the set pieces (s = metres along the lane)
var s_fork := 0.0
var s_moss := 0.0
var s_edge := 0.0
var p_fork_mouth := Vector3.ZERO
var p_fork_end := Vector3.ZERO
var p_moss := Vector3.ZERO
var p_edge := Vector3.ZERO
var d_moss := Vector3.FORWARD
var d_edge := Vector3.FORWARD


func _init(st) -> void:
	X = st
	name = "ep3_wood"
	for v in X.FB.LANE:
		lane.append(v)
	G.on("craft:grab", func(e):
		if lintel and e is Dictionary and e.get("body") == lintel:
			lifted = true)
	G.on("craft:release", func(_e): lifted = false)


func owns(_id: String) -> bool:
	return false


# ---- the lane ------------------------------------------------------------------------------------------------------------

## A point at s m along the lane (y = ground) and the lane's direction there.
func at_s(s: float) -> Array:
	var acc := 0.0
	for i in lane.size() - 1:
		var a: Vector2 = lane[i]
		var b: Vector2 = lane[i + 1]
		var L := a.distance_to(b)
		if s <= acc + L or i == lane.size() - 2:
			var t := clampf((s - acc) / L, 0.0, 1.0)
			var p := a.lerp(b, t)
			var d := (b - a) / L
			return [Vector3(p.x, X.height(p.x, p.y), p.y), Vector3(d.x, 0.0, d.y)]
		acc += L
	return [Vector3.ZERO, Vector3.FORWARD]


## [s along the lane, lateral distance (+ right of travel)] of a point (no allocation beyond the result).
func lane_of(p: Vector3) -> Vector2:
	var best := 1e9
	var bs := 0.0
	var blat := 0.0
	var acc := 0.0
	for i in lane.size() - 1:
		var a: Vector2 = lane[i]
		var b: Vector2 = lane[i + 1]
		var ab := b - a
		var L := ab.length()
		var t := clampf(((p.x - a.x) * ab.x + (p.z - a.y) * ab.y) / (L * L), 0.0, 1.0)
		var q := a + ab * t
		var dx := p.x - q.x
		var dz := p.z - q.y
		var d := dx * dx + dz * dz
		if d < best:
			best = d
			bs = acc + t * L
			var r := Vector2(-ab.y, ab.x) / L
			blat = dx * r.x + dz * r.y
		acc += L
	return Vector2(bs, blat)


static func yaw_x(v: Vector3) -> float:
	return atan2(-v.z, v.x)


# ---- day one: building ---------------------------------------------------------------------------------------------------

func _build1() -> void:
	if built1:
		return
	built1 = true
	# the set pieces' places (data/story/ep3/places.json; on the lane: the fork 8 m past the last light shaft, the moss
	# gap 26 m past the snag, the mouth 18 m before the lane's end)
	p_fork_mouth = X.anchor("c_e3_forkMouth")
	p_fork_end = X.anchor("c_e3_forkEnd")
	s_fork = lane_of(p_fork_mouth).x
	s_moss = lane_of(X.anchor("c_e3_moss")).x
	s_edge = lane_of(X.anchor("c_e3_edge")).x
	var f: Array = at_s(s_fork)
	var fd: Vector3 = f[1]
	var fr := Vector3(-fd.z, 0, fd.x)
	g1 = X.props.group("ep3_wood_day1", p_fork_mouth)
	var P = X.props
	# the fork: a boulder in the way, bluebells on the right under a thin shaft, dead bracken off to the left
	var mid: Array = at_s(s_fork + 7.0)
	P.boulder(g1, _loc(mid[0]), 4.5, 3.2, yaw_x(fd), true)
	for k in 4:
		var b: Array = at_s(s_fork + 4.0 + k * 4.0)
		var bp: Vector3 = b[0] + fr * (2.6 + (k % 2) * 1.2)
		bp.y = X.height(bp.x, bp.z)
		P.bluebells(g1, _loc(bp), 1.6, 26)
	var sp: Vector3 = at_s(s_fork + 10.0)[0] + fr * 3.0
	sp.y = X.height(sp.x, sp.z)
	P.shaft(g1, _loc(sp), 13.0, 0.22)
	for k in 5:
		var bk: Vector3 = at_s(s_fork + 6.0 + k * 4.0)[0] - fr * (4.0 + k * 3.2)
		bk.y = X.height(bk.x, bk.z)
		P.bracken(g1, _loc(bk), 2.0, 9)
	# the moss gap: two boulders, the log across them, the curtain, brambles either side
	var m: Array = at_s(s_moss)
	p_moss = m[0]
	d_moss = m[1]
	var mr := Vector3(-d_moss.z, 0, d_moss.x)
	var yaw := yaw_x(mr)
	for side in [-1.0, 1.0]:
		var c: Vector3 = p_moss + mr * side * 4.5
		c.y = X.height(c.x, c.z)
		P.boulder(g1, _loc(c), 5.4, 4.2, yaw, true)
		var br: Vector3 = p_moss + mr * side * 12.6
		br.y = X.height(br.x, br.z)
		P.bramble(g1, _loc(br), 11.0, 3.2, yaw)
	lintel_rest = p_moss + Vector3(0, 4.35, 0)
	curtain = P.curtain(g1, 3.8, 3.9, 9, 0x6f8a52, 0x56703f)
	curtain.position = _loc(p_moss)
	curtain.rotation.y = yaw
	curtain_body = P.solid(g1, Vector3(3.8, 4.2, 0.5), _loc(p_moss) + Vector3(0, 2.1, 0), Vector3(0, yaw, 0))
	# the wood's mouth: low boughs across the last of the way
	var e: Array = at_s(s_edge)
	p_edge = e[0]
	d_edge = e[1]
	var er := Vector3(-d_edge.z, 0, d_edge.x)
	var eyaw := yaw_x(er)
	boughs = P.curtain(g1, 7.5, 7.0, 13, 0x4f7a3a, 0x3f6a32)
	boughs.position = _loc(p_edge)
	boughs.rotation.y = eyaw
	boughs_body = P.solid(g1, Vector3(7.5, 13.0, 0.6), _loc(p_edge) + Vector3(0, 6.5, 0), Vector3(0, eyaw, 0))
	for side in [-1.0, 1.0]:
		var br2: Vector3 = p_edge + er * side * 9.0
		br2.y = X.height(br2.x, br2.z)
		P.bramble(g1, _loc(br2), 10.5, 3.0, eyaw)


func _loc(p: Vector3) -> Vector3:
	return p - g1.global_position


func _spawn_lintel() -> void:
	if lintel and is_instance_valid(lintel):
		return
	var C = G.sys("craft")
	if C == null or not C.has_method("spawn"):
		return
	var mr := Vector3(-d_moss.z, 0, d_moss.x)
	lintel = C.spawn("log", lintel_rest, {"basis": Basis(Vector3.UP, yaw_x(mr) + PI / 2.0), "sleep": true, "persistent": false})


func _free_lintel() -> void:
	if lintel and is_instance_valid(lintel):
		var C = G.sys("craft")
		if C and C.has_method("remove_part"):
			C.remove_part(lintel)
	lintel = null


# ---- lifecycle ---------------------------------------------------------------------------------------------------------

func reset(k: String, restore: bool) -> void:
	reset2(k, restore)
	var day1 := k in DAY1
	if day1:
		_build1()
	if g1:
		X.props.stand(g1, day1)
	if day1 and k in ["c_e3_moss"] and not X.done("e3_moss"):
		_spawn_lintel()
	elif not (k == "c_e3_moss"):
		_free_lintel()
	parted = 0.0
	_open = 1.0 if X.done("e3_moss") else 0.0
	flung = X.done("e3_gust")
	if curtain_body:
		X.props.set_solid(curtain_body, day1 and not X.done("e3_moss"))
	if boughs_body:
		X.props.set_solid(boughs_body, day1 and not flung)
	if boughs:
		_pose_boughs(1.0 if flung else 0.0)
	if curtain:
		_pose_curtain(_open)
	misses = 0
	_push = 0.0
	if _motes and not day1:
		_motes.stop()
		_motes = null


func tick(dt: float) -> void:
	var k: String = X.key
	if k in DAY2:
		tick2(dt)
	if not (k in DAY1):
		return
	var P = X.P()
	if P == null:
		return
	var p: Vector3 = P.pos
	var in_wood: bool = X.FB._ellipse(p.x, p.z) < 0.95 and X.flat(p, Vector3(X.FB.SEA.x, 0, X.FB.SEA.z)) > X.FB.SEA.y + 4.0
	_magic(P, in_wood, dt)
	if not (k in OWN1):
		return
	var lp := lane_of(p)
	if G.mode == "play" and not X.S.busy:
		_ceiling(P, lp, dt)
		if absf(lp.y) > OFF and lp.x < s_edge + 1.0 and not _moving_back:
			_turn_back(P, lp)
			return
	match k:
		"c_e3_fork":
			if G.mode == "play" and not X.S.busy and X.flat(p, p_fork_mouth) < 10.0 and X.once("fork"):
				X.say("c_e3_fork")
		"c_e3_moss":
			_moss(P, p, lp, dt)
		"c_e3_gust":
			_edge(P, p, lp, dt)
	if curtain:
		var want := 1.0 if (parted > 0.0 or lifted or X.done("e3_moss")) else 0.0
		if parted > 0.0:
			parted = maxf(0.0, parted - dt)
		if absf(_open - want) > 0.001:
			_open = move_toward(_open, want, dt * (2.5 if want > _open else 0.25))
			_pose_curtain(_open)
			X.props.set_solid(curtain_body, _open < 0.6)


## Her mana refills faster under the canopy; motes drift into her.
func _magic(P, in_wood: bool, dt: float) -> void:
	if in_wood and G.mode == "play":
		if P.mana < P.max_mana:
			P.add_mana(MANA_RATE * dt)
		if _motes == null:
			var F = G.sys("fx")
			if F and F.has_method("emitter"):
				_motes = F.emitter("motes", {"pos": P.pos + Vector3(0, 1.0, 0), "radius": 2.5, "rate": 3.0, "color": Color("fff2c4")})
		if _motes:
			_motes.pos = P.pos + Vector3(0, 1.0, 0)
		if not _mana_told and X.key in OWN1 and not X.led("manaTold", false):
			_mana_told = true
			X.set_led("manaTold", true)
			X.toast("story.ui.e3_mana", "sun", 3.5)
	elif _motes:
		_motes.stop()
		_motes = null


## Her own soft ceiling for the chapter's wood steps (the web's for canopy / snag): 11 m over the ground until the mouth.
func _ceiling(P, lp: Vector2, dt: float) -> void:
	if lp.x > s_edge + 1.0:
		return
	var p: Vector3 = P.pos
	var lim: float = X.height(p.x, p.z) + CEIL
	if p.y <= lim:
		return
	P.body.global_position.y = maxf(lim, p.y - 14.0 * dt)
	if P.on_broom and P.broom:
		P.broom.vy = minf(P.broom.vy, 0.0)
	elif P.vel.y > 0.0:
		P.vel.y = 0.0


## Off the lit way: a soft fade, back on the lane where she left it, facing on.
func _turn_back(P, lp: Vector2) -> void:
	_moving_back = true
	X.S.busy = true
	P.set_control(false)
	X.fade(1.0, 0.35)
	if not await X.wait(0.4):
		_moving_back = false
		return
	var a: Array = at_s(maxf(lp.x - 2.0, 0.0))
	var to: Vector3 = a[0]
	var d: Vector3 = a[1]
	var y: float = to.y + (2.2 if P.on_broom else 0.05)
	P.put(Vector3(to.x, y, to.z), not P.on_broom)
	P.yaw = atan2(d.x, d.z)
	if P.on_broom and P.broom:
		P.broom.heading = P.yaw
		P.broom.course = P.yaw
		P.broom.speed = 0.0
	var cam = G.sys("camera")
	if cam:
		cam.snap()
	X.fade(0.0, 0.6)
	P.set_control(true)
	X.S.busy = false
	_loop_n += 1
	if _loop_n == 1:
		await X.say("c_e3_loop")
	else:
		X.toast("story.ui.e3_loop", "", 2.4)
	_moving_back = false


# ---- the moss gap ---------------------------------------------------------------------------------------------------------

func _moss(P, p: Vector3, lp: Vector2, dt: float) -> void:
	if lintel == null or not is_instance_valid(lintel):
		_spawn_lintel()
	if lintel and is_instance_valid(lintel) and lintel.global_position.y > lintel_rest.y + 0.7:
		lifted = true
		if X.once("mossThread"):
			X.say("c_e3_mossThread")
	if G.mode != "play" or X.S.busy:
		return
	var d: float = X.flat(p, p_moss)
	if d < 9.0 and X.once("mossSeen"):
		X.say("c_e3_mossSeen")
		return
	# pressing into the closed curtain: a bump every 2 s (a miss); after five misses, pushing for 2 s parts it
	if _open < 0.6 and d < 2.4 and absf(lp.y) < 2.2:
		_push += dt
		_bump_t -= dt
		if _bump_t <= 0.0:
			_bump_t = 2.0
			_miss()
			if misses < 3:
				X.toast("story.ui.e3_mossPush", "", 1.8)
		if misses >= 5 and _push > 2.0:
			part(false)
	else:
		_push = 0.0
	# through the gap (or past it any way at all)
	if lp.x > s_moss + 1.8:
		X.finish("e3_moss")


func _miss() -> void:
	misses += 1
	if misses == 3:
		X.toast("story.ui.e3_mossHint", "", 4.5)
	elif misses == 5:
		X.toast("story.ui.e3_mossEasy", "", 2.6)


## Part the moss (wind): it is flung back and stays open PART_SEC s; the first time with her lines.
func part(by_wind: bool) -> void:
	parted = PART_SEC
	X.sfx("hit_wind", p_moss)
	X.fx("leaves", p_moss + Vector3(0, 1.2, 0) + d_moss * 3.0, {"dir": d_moss, "count": 30, "scale": 1.4})
	if by_wind and X.once("mossWind"):
		X.say("c_e3_mossWind")


func _pose_curtain(k: float) -> void:
	if curtain == null:
		return
	var n := curtain.get_child_count()
	for i in n:
		var pv: Node3D = curtain.get_child(i)
		var side := -1.0 if i < n / 2 else 1.0
		pv.rotation = Vector3(-1.25 * k * (0.7 + 0.3 * fmod(i * 0.37, 1.0)), 0.0, side * 0.9 * k)
	if lifted and lintel and is_instance_valid(lintel):
		curtain.position.y = lintel.global_position.y - lintel_rest.y + _loc(p_moss).y


# ---- the wood's mouth -------------------------------------------------------------------------------------------------------

func _edge(P, p: Vector3, lp: Vector2, dt: float) -> void:
	if G.mode != "play" or X.S.busy or flung:
		return
	var d: float = X.flat(p, p_edge)
	if d < 12.0 and X.once("edge"):
		X.say("c_e3_edge")
		return
	if d < 2.6:
		_push += dt
		if _push > 1.5 and X.once("edgeHint"):
			X.toast("story.ui.e3_edgeHint", "", 3.5)
	else:
		_push = 0.0
	if lp.x > s_edge + 1.5:
		flung = true
		_pose_boughs(1.0)
		X.say("c_e3_gust")
		X.finish("e3_gust")


func _pose_boughs(k: float) -> void:
	if boughs == null:
		return
	var n := boughs.get_child_count()
	for i in n:
		var pv: Node3D = boughs.get_child(i)
		var side := -1.0 if i < n / 2 else 1.0
		pv.rotation = Vector3(-1.45 * k, 0.0, side * 1.1 * k * (0.6 + 0.4 * fmod(i * 0.53, 1.0)))


## The gust that comes out enormous: the boughs thrown back, the wind out over the sea, petals tumbling back over her.
func _gust() -> void:
	if flung or X.S.busy:
		return
	flung = true
	X.S.busy = true
	var ses: int = X.S.session
	var P = X.P()
	P.set_control(false)
	if P.on_broom and P.broom:
		P.broom.speed = 0.0
	X.props.set_solid(boughs_body, false)
	X.sfx("hit_wind", p_edge)
	var tw := create_tween()
	tw.tween_method(_pose_boughs, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var E = G.sys("elements")
	if E and E.has_method("add_wind"):
		E.add_wind({"kind": "gust", "pos": p_edge + d_edge * 10.0, "dir": d_edge, "radius": 14.0, "height": 8.0, "strength": 2.0, "duration": 1.4})
	X.fx("leaves", p_edge + Vector3(0, 2, 0) + d_edge * 4.0, {"dir": d_edge, "count": 60, "scale": 2.0})
	var sea_pt: Vector3 = p_edge + d_edge * 22.0
	sea_pt.y = X.height(sea_pt.x, sea_pt.z)
	X.sea.wind(sea_pt, d_edge, 1.5)
	var cam = G.sys("camera")
	if cam:
		var c: Vector3 = P.pos + Vector3(0, 2.2, 0) - d_edge * 3.5 + Vector3(-d_edge.z, 0, d_edge.x) * 1.8
		cam.cinematic(c, sea_pt + Vector3(0, 1.5, 0), 1.1)
	if not await X.wait(1.5):
		return
	# the petals come back over her
	X.sea.wind(P.pos + d_edge * 2.0, -d_edge, 1.2)
	await X.S.dialogue.play("c_e3_gust", {"cam": false, "keep_cam": true})
	if ses != X.S.session:
		return
	if cam:
		cam.release()
	X.finish("e3_gust")
	X.S.busy = false
	P.set_control(true)


# ---- what she casts -----------------------------------------------------------------------------------------------------------

func on_element(el: String, pos: Vector3, r: float, _info) -> void:
	var k: String = X.key
	if k in DAY2:
		element2(el, pos, r)
		return
	if k == "c_e3_moss" and _open < 0.6 and curtain:
		var d: float = X.flat(pos, p_moss)
		var reach := (9.0 if misses >= 5 else 3.2) + r
		if el == "wind":
			if d < reach:
				part(true)
			elif d < 16.0:
				_miss()
		elif el == "fire" and d < reach and X.once("mossFire"):
			X.fx("steam", p_moss + Vector3(0, 1.5, 0))
			X.say("c_e3_mossFire")
	elif k == "c_e3_gust" and el == "wind" and not flung and X.flat(pos, p_edge) < 4.5 + r:
		_gust()


func on_cast(spell: String, pos: Vector3, dir: Vector3, _form: String) -> void:
	var k: String = X.key
	if spell == "wind" and k in DAY2:
		_wind2(pos)
		return
	if spell != "wind" or not (k in DAY1):
		return
	var P = X.P()
	if P == null or X.FB._ellipse(P.pos.x, P.pos.z) > 0.95:
		return
	# the wood's magic: her wind goes on further than she aimed it
	var d := Vector3(dir.x, 0, dir.z).normalized()
	var E = G.sys("elements")
	if E and E.has_method("add_wind"):
		E.add_wind({"kind": "gust", "pos": pos + d * 9.0, "dir": d, "radius": 5.0, "height": 3.0, "strength": 1.1, "duration": 0.7})
	X.fx("leaves", pos + d * 11.0 + Vector3(0, 0.6, 0), {"dir": d, "count": 18})
	# aimed at the curtain or the boughs (a wind that never lands there still counts when it flies at them)
	if k == "c_e3_moss" and _open < 0.6 and curtain and _aimed(pos, d, p_moss, 16.0):
		part(true)
	elif k == "c_e3_gust" and not flung and _aimed(pos, d, p_edge, 18.0):
		_gust()


func _aimed(from: Vector3, d: Vector3, at: Vector3, rng: float) -> bool:
	var v := Vector3(at.x - from.x, 0, at.z - from.z)
	var L := v.length()
	return L < rng and L > 0.1 and v.dot(d) / L > 0.86


# =====================================================================================================================
# ep3-09 day two, the grey lane: his boot prints (the kit's follow_trail draws them; c_e3_print0 … 6), the quiet wood
# (closed bluebells, no shafts, a 7 m ceiling under the trees), the vines across the lane's last stretch. Wind does not
# stir them and comes out ordinary; fire scorches a wall open and it creeps shut behind her once she is through (never
# ahead of her, and never while she is in it). Wall 1 leaves a gap by its south trunk; wall 2 sags high in the middle.

const DAY2 := ["c_e3_prints", "c_e3_vines"]
const CEIL2 := 7.0
const VINE_GREEN := 0x4a5a46
const VINE_DARK := 0x2c2a26

var built2 := false
var g2: Node3D
var walls: Array = []           # [{node, vines, meshes, bodies, pos, s, burnt, wait, near_t, back_told}]
var _m_green: Material
var _m_dark: Material
var _hint_told := false


func reset2(k: String, _restore: bool) -> void:
	var day2: bool = k in DAY2 or (X.like(k) in ["grey", "field"])
	if day2:
		_build2()
	if g2:
		X.props.stand(g2, day2)
	for w in walls:
		w.burnt = false
		w.wait = 0.0
		w.near_t = 0.0
		_wall_whole(w, true)
		if not day2:
			for body in w.bodies:
				X.props.set_solid(body, false)
	_hint_told = false


func tick2(dt: float) -> void:
	if G.mode != "play" or X.S.busy:
		return
	var P = X.P()
	if P == null:
		return
	var p: Vector3 = P.pos
	var lp := lane_of(p)
	var mouth: Vector3 = X.anchor("c_e3_mouth")
	# the low grey ceiling under the trees (not out on the field)
	if X.flat(p, Vector3(X.FB.SEA.x, 0, X.FB.SEA.z)) > X.FB.SEA.y + 2.0:
		var lim: float = X.height(p.x, p.z) + CEIL2
		if p.y > lim:
			P.body.global_position.y = maxf(lim, p.y - 14.0 * dt)
			if P.on_broom and P.broom:
				P.broom.vy = minf(P.broom.vy, 0.0)
			elif P.vel.y > 0.0:
				P.vel.y = 0.0
	match X.key:
		"c_e3_prints":
			if X.flat(p, X.anchor("c_e3_print0")) < 14.0 and X.once("prints"):
				X.say("c_e3_prints")
			elif X.flat(p, X.anchor("c_e3_print3")) < 12.0 and X.once("quiet"):
				X.say("c_e3_quiet")
		"c_e3_vines":
			if walls.size() > 0 and X.flat(p, walls[0].pos) < 16.0 and X.once("vines"):
				X.say("c_e3_vines")
			for w in walls:
				_wall_tick(w, p, lp, dt)
			if X.flat(p, mouth) < 6.0 or (lp.x > lane_of(mouth).x - 1.0 and absf(lp.y) < 12.0):
				X.finish("e3_vines")


func _wall_tick(w: Dictionary, p: Vector3, lp: Vector2, dt: float) -> void:
	var past: bool = lp.x > float(w.s) + 2.5
	var d: float = X.flat(p, w.pos)
	if w.burnt:
		# it creeps shut behind her: once she is through, or after a while with her well away from it
		w.wait += dt
		if (past and d > 4.0) or (w.wait > 20.0 and d > 6.0):
			_regrow(w, past)
	elif not past and d < 7.0:
		w.near_t += dt
		if w.near_t > 20.0 and not _hint_told:
			_hint_told = true
			X.toast("story.ui.e3_vineHint", "", 5.0)


func element2(el: String, pos: Vector3, r: float) -> void:
	if X.key != "c_e3_vines":
		return
	for w in walls:
		if X.flat(pos, w.pos) > 3.6 + r or absf(pos.y - float(w.pos.y) - 1.4) > 3.0:
			continue
		if el == "fire" and not w.burnt:
			_burn(w)
		elif el == "wind" and X.once("vineWind"):
			X.say("c_e3_vineWind")


## Her wind in the lane: an ordinary gust today (the wood's magic is gone: no push past her aim, no leaves flung).
func _wind2(pos: Vector3) -> void:
	if X.key == "c_e3_vines":
		for w in walls:
			if X.flat(pos, w.pos) < 14.0 and X.once("vineWind"):
				X.say("c_e3_vineWind")
				return


func _burn(w: Dictionary) -> void:
	w.burnt = true
	w.wait = 0.0
	_wall_whole(w, false)
	X.fx("smoke", w.pos + Vector3(0, 1.4, 0))
	X.sfx("ignite", w.pos)
	if X.once("vineFire"):
		X.say("c_e3_vineFire")


func _regrow(w: Dictionary, behind: bool) -> void:
	var P = X.P()
	if P and X.flat(P.pos, w.pos) < 1.8:
		return
	w.burnt = false
	w.wait = 0.0
	_wall_whole(w, true)
	w.vines.scale = Vector3(1.0, 0.3, 1.0)
	create_tween().tween_property(w.vines, "scale", Vector3.ONE, 2.4).set_trans(Tween.TRANS_SINE)
	X.fx("leaves", w.pos + Vector3(0, 1.0, 0), {"count": 8, "power": 0.4})
	if behind and X.once("vineBack"):
		X.say("c_e3_vineBack")


func _wall_whole(w: Dictionary, on: bool) -> void:
	var m: Material = _m_green if on else _m_dark
	for mi in w.meshes:
		mi.material_override = m
	if not on:
		w.vines.scale = Vector3(1.0, 0.28, 1.0)
	for b in w.bodies:
		X.props.set_solid(b, on)


func _build2() -> void:
	if built2:
		return
	built2 = true
	var Pr = X.props
	g2 = Pr.group("e3_lane2")
	_m_green = Pr.mat(VINE_GREEN, "paint")
	_m_dark = Pr.mat(VINE_DARK, "paint")
	# closed bluebells along the prints under the trees
	for id in ["c_e3_print2", "c_e3_print3", "c_e3_print4", "c_e3_print5"]:
		var a: Vector3 = X.anchor(id)
		_closed_bells(g2, Vector3(a.x + 2.5, X.height(a.x + 2.5, a.z - 1.5), a.z - 1.5), 1.4, 14)
	# the two walls across the lane, each square to it
	for i in 2:
		var a: Vector3 = X.anchor("c_e3_vine%d" % (i + 1))
		a.y = X.height(a.x, a.z)
		var s := lane_of(a).x
		var at: Array = at_s(s)
		var dir: Vector3 = at[1]
		var node := Node3D.new()
		node.position = a
		node.rotation.y = atan2(dir.x, dir.z)      # local z along the lane, local x across it
		g2.add_child(node)
		var w := {"node": node, "pos": a, "s": s, "burnt": false, "wait": 0.0, "near_t": 0.0, "meshes": [], "bodies": []}
		_vine_wall(w, i == 1)
		walls.append(w)


## A wall of living vines strung trunk to trunk across the lane (7 m). round: a 1.5 m gap by the south trunk.
## sag: strung high in the middle (she walks under), down to the ground at both ends.
func _vine_wall(w: Dictionary, sag: bool) -> void:
	var Pr = X.props
	var node: Node3D = w.node
	var bark = Pr.mat(0x4e4640, "paint")
	var half := 3.5
	for sx in [-half - 0.4, half + 0.4]:
		var at: Vector3 = node.global_transform * Vector3(sx, 0, 0)
		var foot := minf(0.0, X.height(at.x, at.z) - at.y) - 0.2      # the lane's shoulders can lie lower than its middle
		Pr.mesh(node, Pr.cyl, bark, Vector3(sx, (6.0 + foot) * 0.5, 0), Vector3(0.36, 6.0 - foot, 0.36))
		Pr.solid(node, Vector3(0.5, 6.0 - foot, 0.5), Vector3(sx, (6.0 + foot) * 0.5, 0))      # the trunk stays when the vines burn
	var vines := Node3D.new()
	node.add_child(vines)
	w.vines = vines
	var gap := 0.0 if sag else 1.5
	var x0 := -half + gap
	var span := 2.0 * half - gap
	# strands across, each a run of short twisted segments with a sag
	for r in 6:
		var h0 := 0.35 + r * 0.45
		var n := 9
		for j in n:
			var u0 := x0 + span * j / n
			var u1 := x0 + span * (j + 1) / n
			var um := (u0 + u1) * 0.5
			var t := (um - x0) / span
			var y := h0 - sin(t * PI) * 0.25
			if sag:
				y = maxf(y, 1.9 + r * 0.3) if absf(um) < 1.3 else y
			var mi = Pr.mesh(vines, Pr.cyl, _m_green, Vector3(um, y, fmod(r * 0.17 + j * 0.05, 0.24) - 0.12),
				Vector3(0.06 + 0.02 * (r % 2), (u1 - u0) * 1.15, 0.06), Vector3(0, 0, PI * 0.5 + 0.15 * sin(j * 1.7 + r)))
			w.meshes.append(mi)
	# hanging tendrils and a few leaves
	for j in 12:
		var u := x0 + span * (j + 0.5) / 12.0
		var top := 2.9
		var bottom := 0.3 + fmod(j * 0.37, 0.8)
		if sag and absf(u) < 1.3:
			bottom = 2.0
		var mi2 = Pr.mesh(vines, Pr.cyl, _m_green, Vector3(u, (top + bottom) * 0.5, 0.08), Vector3(0.03, top - bottom, 0.03))
		w.meshes.append(mi2)
		var lf = Pr.mesh(vines, Pr.box, _m_green, Vector3(u + 0.08, bottom + 0.3, 0.1), Vector3(0.14, 0.02, 0.09), Vector3(0.3, j, 0.4))
		w.meshes.append(lf)
	# what stops her: the strung part (wall 1: all of it below 3 m; wall 2: the ends, and the middle only overhead)
	if sag:
		var side := half - 1.3
		for sx in [-1.3 - side * 0.5, 1.3 + side * 0.5]:
			w.bodies.append(Pr.solid(node, Vector3(side, 3.0, 0.4), Vector3(sx, 1.5, 0)))
		w.bodies.append(Pr.solid(node, Vector3(2.6, 1.2, 0.4), Vector3(0, 2.6, 0)))
	else:
		w.bodies.append(Pr.solid(node, Vector3(span, 3.0, 0.4), Vector3(x0 + span * 0.5, 1.5, 0)))


func _closed_bells(parent: Node3D, at: Vector3, r: float, n: int) -> void:
	var Pr = X.props
	var g := Node3D.new()
	parent.add_child(g)
	g.position = at
	var stem = Pr.mat(0x4a6a3e, "paint")
	var bud = Pr.mat(0x4c5688, "paint")
	for i in n:
		var a := i * 2.39996
		var rr := r * sqrt((i + 0.5) / float(n))
		var p := Vector3(cos(a) * rr, 0, sin(a) * rr)
		p.y = X.height(at.x + p.x, at.z + p.z) - at.y
		var hh := 0.2 + fmod(i * 0.137, 0.1)
		Pr.mesh(g, Pr.cyl, stem, p + Vector3(0, hh * 0.5, 0), Vector3(0.008, hh, 0.008))
		Pr.mesh(g, Pr.sphere, bud, p + Vector3(0.02, hh, 0), Vector3(0.018, 0.05, 0.018), Vector3(0, 0, 0.9))
