extends "res://systems/regions/wayside.gd"
## An old milestone with a face under its moss. It answers one question a day, truthfully: what lies nearby that she has
## not seen, where the two arms of the next finger post lead, or something about itself. Each of the four has a word for
## one of the others and asks her to pass it on.
## Learnt from the milestones of the Ichirizuka on the old Tōkaidō and the worn faces of roadside dōsojin.

const DAY := 1440.0                             # s of play in a day (systems/sky)
const TO := [1, 2, 3, 0]                        # whom each sends its word to
const FAR_OFF := 1500.0                         # m within which it knows things
const WIDE := 0.40
const TALL := [1.22, 1.08, 1.30, 0.86]
const DEEP := 0.21

var b := Basis()                                # +z its face
var _lids: MeshInstance3D
var _jaw: MeshInstance3D
var _eyes: MeshInstance3D
var _open := 0.0
var _talk := false
var _t := 0.0


func plant() -> void:
	super()
	b = F.basis(float(row.get("yaw", 0.0))) * Basis(Vector3.BACK, [0.05, -0.09, 0.03, 0.02][k_]) * Basis(Vector3.RIGHT, -0.05)


func _h() -> float:
	return TALL[k_]


## Half the stone's thickness at x, y of its own frame (y from the ground), 0 at its outline.
func _skin(x: float, y: float) -> float:
	var h := _h()
	var w := _half(y)
	var e := clampf(1.0 - pow(absf(x) / maxf(w, 0.01), 4.0), 0.0, 1.0)
	var top := clampf(1.0 - pow(maxf(0.0, (y - h * 0.72) / (h * 0.28)), 3.0), 0.0, 1.0)
	return DEEP * pow(e, 0.36) * (0.45 + 0.55 * sqrt(top)) * (1.08 - 0.12 * y / h)


## Half its width at height y: straight sides, a round head.
func _half(y: float) -> float:
	var h := _h()
	var neck := h * 0.66
	var w := WIDE * (1.06 - 0.08 * clampf(y / h, 0.0, 1.0)) + 0.012 * sin(y * 11.0 + k_)
	if y <= neck:
		return w
	var u := clampf((y - neck) / (h - neck), 0.0, 1.0)
	return w * sqrt(maxf(0.0, 1.0 - u * u))


func _chip(x: float, y: float) -> float:                     # the eldest has lent a corner to a cart
	return clampf((x + y - _h() * 0.90 - 0.16) * 5.0, 0.0, 1.0) if k_ == 0 else 0.0


func far() -> void:
	plant()
	var k = part("stone", {"to": 420.0, "finish": stone()})
	var base := Color(["a09f9d", "9a978f", "a8a096", "9aa3ad"][k_])
	var h := _h()
	var nx := 22
	var ny := 26
	var f: int = k._p.size()
	for side in [1.0, -1.0]:
		for j in ny + 1:
			var y := lerpf(-0.30, h - 0.002, pow(float(j) / ny, 0.86))
			for i in nx + 1:
				var s := -1.0 + 2.0 * i / nx
				var w := _half(y)
				var x := w * signf(s) * (1.0 - pow(1.0 - absf(s), 1.7))
				var p := _face_point(x, y, side)
				var e := 0.012
				var n := (_face_point(x + e, y, side) - _face_point(x - e, y, side)).cross(_face_point(x, y + e, side) - _face_point(x, y - e, side))
				n = Vector3(signf(x), 0.4, 0) if n.length_squared() < 1e-12 else n.normalized() * side
				if absf(s) > 0.94 or y > h * 0.97:
					n = (n + Vector3(signf(x) * absf(s), maxf(0.0, y / h - 0.6) * 2.0, 0)).normalized()
				var c := base.lerp(Color("d2ccc0"), 0.6 * _chip(x, y))
				var cheek := exp(-(pow(x / 0.24, 4.0) + pow((y - _brow() + 0.09) / 0.23, 4.0))) if side > 0.0 else 0.0
				c.a = 1.0 - 0.85 * cheek                     # nothing grows on its face: travellers stroke it
				k.point(foot + b * p, b * n, c, 0, 0.0)
	var row_ := nx + 1
	for q in 2:
		var o := f + q * row_ * (ny + 1)
		for j in ny:
			for i in nx:
				var i0 := o + j * row_ + i
				if q == 0:                                   # front: x to the right, y up, seen from +z
					k._tri.append_array(PackedInt32Array([i0, i0 + row_ + 1, i0 + 1, i0, i0 + row_, i0 + row_ + 1]))
				else:
					k._tri.append_array(PackedInt32Array([i0, i0 + 1, i0 + row_ + 1, i0, i0 + row_ + 1, i0 + row_]))
	for i in 7:
		var a := TAU * i / 7.0 + k_
		var p := foot + F.basis(float(row.get("yaw", 0.0))) * Vector3(cos(a) * 0.50, 0, sin(a) * 0.34)
		p.y = ground(p.x, p.z) + 0.02
		F.crag(k, p, Vector3(0.17, 0.10, 0.14), a * 1.3, base.darkened(0.06 * (i % 3)), 120 + i + k_ * 9, -1000.0, 2)
	rise(k, 0)


func _face_point(x: float, y: float, side: float) -> Vector3:
	var z := _skin(x, y) * (1.0 - 0.75 * _chip(x, y))
	if side > 0.0:                                           # sockets, nose, cheeks
		var c := _brow()
		for s in [-1.0, 1.0]:
			z -= 0.050 * exp(-(pow((x - s * 0.135) / 0.070, 2.0) + pow((y - c) / 0.050, 2.0)))
			z += 0.022 * exp(-(pow((x - s * 0.20) / 0.085, 2.0) + pow((y - c + 0.15) / 0.070, 2.0)))
			z += 0.026 * exp(-(pow((x - s * 0.135) / 0.095, 2.0) + pow((y - c - 0.075) / 0.028, 2.0)))
		z += 0.070 * exp(-(pow(x / 0.045, 2.0) + pow((y - c + 0.085) / 0.085, 2.0)))
		z -= 0.034 * exp(-(pow(x / 0.120, 4.0) + pow((y - c + 0.235) / 0.024, 2.0)))
	return Vector3(x, y, z * side)


func _on_face(x: float, y: float, out: float) -> Vector3:
	return _face_point(x, y, 1.0) + Vector3(0, 0, out)


## The height of its eyes.
func _brow() -> float:
	return _h() * 0.70


func near() -> void:
	plant()
	var c := _brow()
	var k = part("eyes", {"to": 70.0, "shadow": false})      # each about its own middle: _show() sets them
	k.bead(Vector3.ZERO, 0.047, 0.047, Color("f3e7c8"))
	k.lathe(Vector3(0, 0, 0.0375), PackedVector2Array([Vector2(0.027, 0.0), Vector2(0.024, 0.0085), Vector2(0.004, 0.0105)]), Color(["7a5a34", "56707c", "3f7a5c", "8a5f8e"][k_]), 12, 0, k.axis_basis(Vector3(0, 0, 1)))
	k.lathe(Vector3(0, 0, 0.0455), PackedVector2Array([Vector2(0.014, 0.0), Vector2(0.012, 0.004), Vector2(0.002, 0.005)]), Color("1c1824"), 10, 0, k.axis_basis(Vector3(0, 0, 1)))
	k.bead(Vector3(0.011, 0.013, 0.047), 0.0055, 0.0055, Color.WHITE)
	k = part("lids", {"to": 70.0, "shadow": false})          # a cap over each ball, its rim dark
	var skin := Color(["a09f9d", "9a978f", "a8a096", "9aa3ad"][k_]).darkened(0.10)
	k.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.055, 0.0), Vector2(0.053, 0.018), Vector2(0.041, 0.038), Vector2(0.022, 0.050), Vector2(0.002, 0.055)]), skin, 16)
	k.lathe(Vector3(0, -0.004, 0), PackedVector2Array([Vector2(0.046, 0.0), Vector2(0.057, 0.0), Vector2(0.056, 0.006)]), skin.darkened(0.62), 16)
	k = part("jaw", {"to": 70.0, "shadow": false})           # the lower lip, about the mouth's middle
	var lip := PackedVector3Array()
	var wide := PackedVector2Array()
	for i in 9:
		var x := lerpf(-0.115, 0.115, i / 8.0)
		lip.append(Vector3(x, -0.022 + 0.9 * x * x, 0.012 - 1.1 * x * x))
		wide.append(Vector2(0.017, 0.019) * (1.0 - 0.55 * pow(absf(x) / 0.115, 3.0)))
	F.tube(k, lip, wide, [skin.lightened(0.16)], 0, 8)
	k = part("face", {"to": 90.0, "shadow": false})
	var slit := PackedVector3Array()
	for i in 9:                                              # the line of its mouth, and a fold under each eye
		var x := lerpf(-0.118, 0.118, i / 8.0)
		slit.append(foot + b * _on_face(x, c - 0.232 + (0.5 if k_ != 1 else -0.2) * x * x, 0.001))
	k.cord(slit, 0.0065, skin.darkened(0.62), 0, 5)
	for s in [-1.0, 1.0]:
		var fold := PackedVector3Array()
		for i in 7:
			var a := lerpf(PI * 1.12, PI * 1.88, i / 6.0)
			fold.append(foot + b * _on_face(s * 0.135 + cos(a) * 0.064, c + 0.004 + sin(a) * 0.058, 0.002))
		k.cord(fold, 0.007, skin.darkened(0.30), 0, 5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 610 + k_
	var moss := Color("8aa54e")
	for s in [-1.0, 1.0]:                                    # moss brows, each its own temper
		for i in 26:
			var u := rng.randf()
			var x: float = s * lerpf(0.050, 0.225, u)
			var y: float = c + 0.088 + 0.030 * sin(PI * u) + 0.035 * (u - 0.5) * float([1.0, -1.2, -0.4, -1.5][k_])
			var at := Vector3(x, y, 0)
			at.z = _face_point(x, y, 1.0).z
			var long: float = rng.randf_range(0.045, 0.085) * float([1.35, 1.6, 0.9, 0.7][k_])
			F.petal(k, foot + b * at, foot + b * (at + Vector3(s * long * (0.35 + 0.5 * u), -long * rng.randf_range(0.10, 0.55), long * 0.55)), 0.022, moss.lightened(rng.randf_range(-0.05, 0.22)), b * Vector3(0, 0.4, 1))
	if k_ in [0, 1]:                                         # the two eldest have grown beards
		for i in 46:
			var x := rng.randf_range(-0.17, 0.17)
			var y := c - 0.285 - rng.randf_range(0.0, 0.10) - 0.6 * x * x
			var at := Vector3(x, y, _face_point(x, y, 1.0).z)
			var long := rng.randf_range(0.08, 0.17) * (1.0 - 2.0 * absf(x))
			F.petal(k, foot + b * at, foot + b * (at + Vector3(x * 0.25, -long, 0.035)), 0.030, moss.darkened(rng.randf_range(0.0, 0.16)), b * Vector3(0, 0.1, 1))
	for s in [-1.0, 1.0]:                                    # what is carved under the face: paces, worn away
		for i in 3:
			var y := c - 0.44 - 0.085 * i
			if y < 0.10:
				continue
			var x0: float = s * 0.035
			var x1: float = s * (0.17 - 0.03 * i)
			k.beam(foot + b * Vector3(x0, y, _skin(x0, y) + 0.001), foot + b * Vector3(x1, y, _skin(x1, y) + 0.001), 0.013, F.SLATE_STONE.darkened(0.30), F.WORN)
	k = part("green", {"to": 120.0, "shadow": false})
	for i in 12:
		var a := rng.randf() * TAU
		var p := foot + F.basis(float(row.get("yaw", 0.0))) * Vector3(cos(a) * rng.randf_range(0.55, 0.95), 0, -absf(sin(a)) * rng.randf_range(0.35, 0.8) + 0.1)
		p.y = ground(p.x, p.z)
		k.flowers(p, rng.randf_range(0.20, 0.34), i + k_ * 3, Color(["fff0c4", "d9c8ff", "ffcfd8", "cfe6ff"][k_]))


func wake() -> void:
	solid_box(Transform3D(b, foot + b * Vector3(0, _h() * 0.5 - 0.1, 0)), Vector3(WIDE * 2.0, _h() + 0.2, DEEP * 2.0))
	hotspot(foot + b * Vector3(0, _h() * 0.75, 0.3), 2.2, "regions.milestone.ask", _ask, func(): return not _talk)
	var eyes: MeshInstance3D = near_root.get_node_or_null("eyes")
	if eyes:                                                 # the second of each pair
		for n in ["eyes", "lids"]:
			var one: MeshInstance3D = near_root.get_node(n)
			var two: MeshInstance3D = one.duplicate()
			two.name = n + "2"
			near_root.add_child(two)
	_eyes = eyes
	_lids = near_root.get_node_or_null("lids")
	_jaw = near_root.get_node_or_null("jaw")
	_open = 0.0
	_face(Vector3.INF)


func sleep() -> void:
	_eyes = null
	_lids = null
	_jaw = null


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	_t += dt
	var close := her.distance_squared_to(foot) < 6.5 * 6.5
	var want := (1.0 if _talk else (0.55 if close and _today() != int(state().get("asked", -1)) else 0.0))
	_open = move_toward(_open, want, dt * 1.4)
	if near_root and her.distance_squared_to(foot) < 40.0 * 40.0:
		_face(her)


func _face(her: Vector3) -> void:
	if _eyes == null or _lids == null or _jaw == null:
		return
	var c := _brow()
	var blink := 1.0 - 0.95 * maxf(0.0, 1.0 - absf(fposmod(_t, 4.7) - 0.12) / 0.12)
	var o := _open * blink
	var look := Vector3(0, 0, 1)
	if her.is_finite():
		look = (b.inverse() * (her + U_ * 1.35 - foot) - Vector3(0, c, 0.1)).normalized()
		look = Vector3(clampf(look.x, -0.5, 0.5), clampf(look.y, -0.35, 0.45), maxf(look.z, 0.75)).normalized()
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var at := Vector3(s * 0.135, c, _face_point(s * 0.135, c, 1.0).z + 0.004)
		var eye: MeshInstance3D = _eyes if i == 0 else near_root.get_node("eyes2")
		var lid: MeshInstance3D = _lids if i == 0 else near_root.get_node("lids2")
		var g := Basis.looking_at(-look, U_)
		eye.transform = Transform3D(b * g, foot + b * at)
		# the lid is a cap over the ball: shut it looks out, open it is rolled back under the brow
		var tilt := s * float([0.24, -0.20, -0.10, -0.30][k_])      # stern, drowsy, merry, shy
		lid.transform = Transform3D(b * Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, lerpf(1.02, -0.30, o)), foot + b * at)
	var y := c - 0.235
	var speak := 0.0
	if _talk:
		speak = 0.012 * (0.5 + 0.5 * sin(_t * 11.0)) * (0.5 + 0.5 * sin(_t * 3.7))
	_jaw.transform = Transform3D(b, foot + b * Vector3(0, y - speak, _face_point(0.0, y - 0.03, 1.0).z - 0.004))


func _today() -> int:
	var sv = G.sys("save")
	return int(float(sv.state.get("playTime", 0.0)) / DAY) if sv and sv.state is Dictionary else 0


func _ask() -> void:
	if _talk:
		return
	var story = G.sys("story")
	if story == null or story.dialogue == null:
		return
	var st := state()
	var mail := _mail()
	if int(st.get("asked", -1)) == _today() and mail < 0:
		sound("rock_fall", foot, 0.10, 0.6)
		say("asleep")
		return
	_talk = true
	var said := talk()
	var shots := {}
	for i in said.size():                                    # its own lines show its face
		if str(said[i].who).begins_with("milestone"):
			shots[i] = {"eye": foot + b * Vector3(0.62, _brow() + 0.10, 1.75), "aim": foot + b * Vector3(-0.06, _brow() - 0.10, 0.1), "object_only": true, "fov": 38.0}
	await story.dialogue.play(said, {"id": id, "skippable": true, "inserts": shots})
	_talk = false
	if mail >= 0:
		sys.state(_kin_id(mail))["passed"] = true
	if int(st.get("asked", -1)) != _today():
		st["asked"] = _today()
		st["sent"] = true
		if not bool(st.get("done", false)):
			finish()


func _kin_id(k: int) -> String:
	for id_ in sys.places:
		var p = sys.places[id_]
		if p.tongue == tongue and p.k_ == k:
			return id_
	return ""


## Whose word she carries for this one, -1 nobody's.
func _mail() -> int:
	for k in 4:
		if TO[k] != k_:
			continue
		var from := _kin_id(k)
		if from == "":
			continue
		var st: Dictionary = sys.state(from)
		if bool(st.get("sent", false)) and not bool(st.get("passed", false)):
			return k
	return -1


## What is said this time, as lines for the dialogue (systems/story/dialogue.gd).
func talk() -> Array:
	var me := "milestone_%d" % k_
	var st := state()
	var out := []
	var tell := func(who: String, key: String, args := {}, more := {}):
		var l := {"who": who, "text": G.t("regions.milestone." + key, args)}
		l.merge(more)
		out.append(l)
	var mail := _mail()
	if mail >= 0:
		tell.call("elaina", "mail%d" % mail, {}, {"act": "talk"})
		tell.call(me, "got%d" % mail)
		tell.call("elaina", "mail_end%d" % mail)
	if int(st.get("asked", -1)) == _today():
		return out
	if not bool(st.get("done", false)):
		tell.call(me, "hello%d" % k_)
		tell.call("elaina", "reply%d" % k_, {}, {"act": "talk"})
		tell.call(me, "rule%d" % k_)
	else:
		tell.call(me, "again%d" % k_)
	out[out.size() - 1]["choices"] = [{"text": G.t("regions.milestone.q_near"), "goto": "near"}, {"text": G.t("regions.milestone.q_road"), "goto": "road"},
			{"text": G.t("regions.milestone.q_self%d" % k_), "goto": "self"}]
	var n := unseen()
	if n.is_empty():
		tell.call(me, "near_none", {}, {"label": "near"})
	else:
		tell.call(me, "near", {"dir": n.dir, "n": n.n, "what": n.what}, {"label": "near"})
	tell.call("elaina", "near_end%d" % (0 if n.is_empty() else 1), {}, {"goto": "end" if _told() else "word"})
	var r := road()
	if r.size() < 2:
		tell.call(me, "road_none", {}, {"label": "road"})
	else:
		tell.call(me, "road", {"a": r[0].what, "da": r[0].dir, "na": r[0].n, "b": r[1].what, "db": r[1].dir, "nb": r[1].n}, {"label": "road"})
	tell.call("elaina", "road_end", {}, {"goto": "end" if _told() else "word"})
	tell.call(me, "self%d_1" % k_, {}, {"label": "self"})
	tell.call("elaina", "self%d_2" % k_)
	tell.call(me, "self%d_3" % k_, {}, {"goto": "end" if _told() else "word"})
	if not _told():
		tell.call(me, "word%d" % k_, {}, {"label": "word"})
		tell.call("elaina", "word_end%d" % k_)
	return out


func _told() -> bool:
	return bool(state().get("sent", false))


## "东北", "六百": the way and the paces from here to there.
func _way_to(at: Vector2) -> Dictionary:
	var d := at - Vector2(foot.x, foot.z)
	var names := G.t("regions.milestone.dirs").split("|")
	var a := fposmod(atan2(d.x, -d.y), TAU)                  # north 0, east a quarter
	var paces := d.length() / 0.75
	var n := roundi(paces / 10.0) * 10 if paces < 100.0 else (roundi(paces / 50.0) * 50 if paces < 1000.0 else roundi(paces / 100.0) * 100)
	return {"dir": names[roundi(a / (TAU / 8.0)) % 8] if names.size() == 8 else "", "n": sys.paths._numeral(n) if sys.paths else str(n)}


## The nearest thing she has not been to: {dir, n, what}, {} when she knows everything round here.
func unseen() -> Dictionary:
	var best := {}
	var least := FAR_OFF
	var W_ = G.sys("wilds")
	if W_:
		for e: Dictionary in W_.lms:
			var at := Vector2(float(e.l.x), float(e.l.z))
			var d := at.distance_to(Vector2(foot.x, foot.z))
			if d < least and d > 25.0 and not W_.is_found(str(e.l.id)):
				least = d
				best = {"at": at, "what": W_.lm_name(str(e.l.id))}
	for r: Dictionary in sys.rows + sys.sites:
		if r.has("site") and not bool(r.get("named", false)):
			continue
		var at := Vector2(float(r.centre[0]), float(r.centre[1]))
		var d := at.distance_to(Vector2(foot.x, foot.z))
		if d < least and not bool(sys.state(str(r.id)).get("seen", false)):
			least = d
			best = {"at": at, "what": G.t("regions.name." + str(r.id))}
	if best.is_empty():
		return {}
	best.merge(_way_to(best.at))
	return best


## Two places the nearest finger post points to.
func road() -> Array:
	if sys.paths == null or sys.paths.posts.is_empty():
		return []
	var post: Dictionary = {}
	var least := INF
	for p: Dictionary in sys.paths.posts:
		var d := Vector2(p.x - foot.x, p.z - foot.z).length()
		if d < least and p.boards.size() > 1:
			least = d
			post = p
	var out := []
	for q: Array in post.get("boards", []):
		var at := _where(str(q[0]))
		if not at.is_finite() or out.size() == 2:
			continue
		var one := _way_to(at)
		one["what"] = G.t(("gameplay.wilds.lm." + str(q[0]).trim_prefix("lm.")) if str(q[0]).begins_with("lm.") else "regions.name." + str(q[0]))
		out.append(one)
	return out


func _where(place: String) -> Vector2:
	if place.begins_with("lm."):
		var W_ = G.sys("wilds")
		if W_:
			for e: Dictionary in W_.lms:
				if str(e.l.id) == place.trim_prefix("lm."):
					return Vector2(float(e.l.x), float(e.l.z))
		return Vector2.INF
	for r: Dictionary in sys.rows + sys.sites:
		if str(r.id) == place:
			return Vector2(float(r.centre[0]), float(r.centre[1]))
	return Vector2.INF
