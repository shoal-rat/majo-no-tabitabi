extends RefCounted
## A page assembled on opening, from the same save and target providers as play.
## There is no second quest log to reconcile after a save import or a step remap.
const K := preload("res://ui/screens/menu/kit.gd")
const U := preload("res://ui/widgets/mv_ui.gd")
const T := preload("res://ui/theme/mv_tok.gd")
const D_ := preload("res://ui/widgets/mv_draw.gd")
const WORDS := "client.book."
const WASH := Color("#7fb0a4", 0.72)
const GOLD := Color("#f0a93c")
const STEPS := {"deliver": "deliver", "reply": "letterback", "chase": "chase", "return": "hatback",
	"light": "lightstove", "warm": "warm", "freeze": "freeze", "across": "across", "stars": "stars", "tell": "read"}


static func page() -> Dictionary:
	var sv = G.sys("save")
	var Q = G.sys("quests")
	var E = G.sys("errands")
	var story = G.sys("story")
	var bells = G.sys("windbells")
	var flags: Dictionary = sv.flags() if sv else {}
	var leaf := {"bookmark": true, "title": G.t(WORDS + "heading"), "main_at": null, "side_at": null,
		"main": "", "aside": "", "things": "", "sketch": "sky"}
	var items := PackedStringArray()
	var post: int = bells.stage(bells.POST) if bells and not bells.routes.is_empty() else 0
	if post == 1 or post == 2:
		items.append(G.t(WORDS + ("post" if post == 1 else "stamp")))
	if story and story.flowers and story.flowers.bouquet() == "elaina":
		items.append(G.t(WORDS + "flowers"))
	var id = Q.tracked_id() if Q else null
	if id != null:
		var step := str(Q.step_id(id))
		if step in ["c_e1_geckos", "c_e1_greens"] and story and story.layer:
			var stage = story.layer.module("ep1")
			var jar: Dictionary = stage.field_note() if stage else {}
			if not jar.is_empty():
				leaf["clue"] = jar.label
				leaf["caught"] = jar.count
				if step == "c_e1_greens":
					leaf.merge(jar)
					leaf.sketch = "foliage"
					return leaf
				leaf.main = jar.clue
				leaf.aside = jar.page
				leaf.things = jar.seal
				leaf.sketch = "jar"
				return leaf
		# Each entry covers one continuous scene, including its short action beats.
		var ix: int = Q.step_index(id)
		var steps: Array = Q.defs[id].steps
		for i in range(mini(ix, steps.size() - 1), -1, -1):
			var key := WORDS + "leaf." + str(steps[i].id)
			if G.has_text(key):
				leaf.main = G.t(key)
				break
		# The meeting is over once the lesson starts. Keep the note and its
		# map button on the same hoop, including a resumed field turn.
		if id == "mages" and step == "c_e2_lesson" and story and story.layer:
			var line: String = story.layer.module_objective(step)
			if not line.is_empty():
				leaf.main = G.t(WORDS + "saya", {"line": line})
		if id == "mages" and step == "wilds" and post in [1, 2]:
			leaf.main = G.t(WORDS + "east" + str(post))
		var targets: Array = Q.targets(id)
		for p in targets:
			if p is Vector3 and p.is_finite():
				leaf.main_at = p
				break
		# The first flight deliberately withholds the name and pin.
		if id == "mages" and step == "lake" and not flags.get("wind_arch_seen", false):
			leaf.main = G.t(WORDS + "bearing")
			leaf.main_at = null
	if leaf.main == "":
		leaf.main = G.t(WORDS + "roam")
	var latest := -1.0
	if E:
		for e in E.errands:
			var sid = E.step_of(e.id)
			if sid == null or not STEPS.has(sid):
				continue
			if e.id == "er_letter":
				items.append(G.t(WORDS + ("delivered" if sid == "deliver" else "reply")))
			if e.id == "er_hat" and sid == "return":
				items.append(G.t(WORDS + "hat"))
			var when := float(E.rec(e.id).get("met_at", 0.0))
			if when >= latest:
				latest = when
				leaf.aside = G.t(WORDS + STEPS[sid])
				leaf.side_at = E.target(e.id)
				leaf.sketch = "letter" if e.id == "er_letter" else "sky"
		var ferry = E.ferry
		if ferry and ferry.stage() != "":
			var s: String = ferry.stage()
			if ferry.carrying:
				items.append(G.t(WORDS + ("stray" if s == "found" else "light")))
			if latest < 0.0 or ferry.carrying or (s == "promise" and float(flags.get("journey_ferry_at", 0.0)) >= latest):
				var key: String = {"seen": "shore", "promise": "promise", "held": "return"}.get(s, s)
				if G.has_text(WORDS + key):
					leaf.aside = G.t(WORDS + key)
					leaf.side_at = ferry.home if s == "held" or s == "promise" else null
					leaf.sketch = "lamp"
	if items.is_empty() and sv:
		var bread := int(sv.state.get("inventory", {}).get("dango", 0))
		if bread > 0:
			items.append(G.t(WORDS + "bread", {"n": bread}))
	if not items.is_empty():
		leaf.things = G.t(WORDS + "carry", {"things": "、".join(items)})
	return leaf


static func locate(menu, at) -> void:
	if not (at is Vector3) or not at.is_finite():
		return
	menu.select("map")
	menu.panes.map.fly_to(Vector3(at.x, at.z, 65.0))


static func detail(flow: Control, q: Dictionary, menu, ask := Callable()) -> void:
	var v := K.det_flow(flow)
	if q.sketch == "foliage":
		preload("res://ui/screens/menu/herbarium.gd").draw_page(v, q)
	else:
		K.pressed(flow, "bookmark")
		var top := K.hbox(v, 12)
		var title := K.vbox(top)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.kick(title, [G.t(WORDS + "heading")], 9)
		K.big(title, G.t(WORDS + "title"))
		var art := U.drawer(top, Rect2(), _ink.bind(str(q.sketch), int(q.get("caught", 0))))
		art.custom_minimum_size = Vector2(158, 92)
		K.ink_rule(v)
		if q.aside != "":
			K.para(v, q.aside, "display", 18.0, T.INK, 600, 0.04, 1.65)
		K.txt(v, q.main, 10.0 if q.aside != "" else 0.0)
		if q.things != "":
			K.gap(v, 14)
			K.para(v, q.things, "body", 15.0, T.WINE, 500, 0.03, 1.5)
	K.gap(v, 20)
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 14)
	v.add_child(h)
	if q.has("clue") and ask.is_valid():
		var inp = G.sys("input")
		var text: String = q.clue
		if inp and not inp.touch:
			text = G.t("story.ep1.jar.tap", {"key": "A" if menu.ui.input.using_pad else "Enter", "line": text})
		var b := U.button(h, text, "journal", false, true, 16.0)
		b.set_sel(true)
		b.picked.connect(ask)
	for key in ["main_at", "side_at"]:
		var at = q[key]
		if at is Vector3 and at.is_finite():
			var main: bool = key == "main_at"
			var b := U.button(h, G.t(WORDS + ("find" if main else "go")), "map" if main else "pin")
			b.picked.connect(locate.bind(menu, at))


static func _stroke(ci, points: Array, color: Color, width := 1.6) -> void:
	var path := PackedVector2Array()
	for i in range(0, points.size(), 2):
		path.append(Vector2(points[i], points[i+1]))
	D_.sketch(ci, path, width, color)


## What every little drawing stands on: a round of ochre wash, begun with the pen and not closed.
static func ground(ci) -> void:
	D_.dab(ci, Vector2(84, 45), 92, Color("#eabf6c", 0.42), 1, 0.6)
	D_.arc(ci, Vector2(84, 45), 41, -2.6, 0.18, 0.9, T.a(T.BRASS3, 0.7))


## A different little pen drawing for the page tucked into the journal.
static func _ink(ci, kind: String, caught: int) -> void:
	var ink := T.INK2
	ground(ci)
	if kind == "jar":
		# Five spaces on the label, a drop of ink per animal.
		D_.fill(ci, PackedVector2Array([Vector2(66,20),Vector2(99,20),Vector2(106,33),
			Vector2(104,72),Vector2(98,77),Vector2(65,77),Vector2(58,72),Vector2(59,33)]), WASH)
		_stroke(ci, [66,20, 66,26, 59,32, 58,41, 58,70, 62,75, 70,77, 97,77, 104,74, 106,69, 106,34, 99,26, 99,20], ink)
		_stroke(ci, [64,20, 63,14, 99,13, 101,19, 64,20, 76,24, 101,24], ink)
		_stroke(ci, [62,39, 62,63], T.PARCH, 3.1)
		_stroke(ci, [65,34, 71,30], T.PARCH, 2.8)
		_stroke(ci, [60,55, 116,50, 124,57, 118,64, 59,68], ink)
		_stroke(ci, [67,25, 55,22, 53,26, 67,25, 54,34], T.WINE, 2)
		for j in 5:
			var at := Vector2(70 + 10 * j, 61 - j)
			ci.draw_circle(at, 3.0, T.WINE if j < caught else T.PARCH, true, -1.0, true)
			D_.arc(ci, at, 3.3, 0.4, TAU + 0.2, 0.9, ink)
		# A thief poised on the rim.
		_stroke(ci, [29,29, 22,27, 24,21, 33,19, 42,20, 57,14, 71,12, 87,12], ink, 2.2)
		_stroke(ci, [51,17, 47,10, 39,12, 36,8, 39,12, 35,15], ink)
		_stroke(ci, [70,12, 73,6, 79,8], ink)
		_stroke(ci, [66,15, 73,18, 70,24], ink)
		ci.draw_circle(Vector2(84,11), 4.3, GOLD, true, -1.0, true)
		ci.draw_circle(Vector2(85,10), 1.65, ink, true, -1.0, true)
		_stroke(ci, [106,10, 113,5, 116,9, 114,14, 121,9, 125,14, 119,17, 113,16, 106,10], T.BRASS)
		return
	if kind == "letter":
		ci.draw_colored_polygon(PackedVector2Array([Vector2(41,34),Vector2(111,18),Vector2(121,60),Vector2(51,76)]), T.PARCH)
		_stroke(ci, [41,34, 111,18, 121,60, 51,76, 41,34, 83,50, 111,18], ink)
		_stroke(ci, [52,75, 73,47, 91,43, 120,59], ink, 1.1)
		ci.draw_circle(Vector2(83, 49), 6.6, T.WINE, true, -1.0, true)
		D_.dab(ci, Vector2(83, 49), 17, T.WINE2)
		D_.arc(ci, Vector2(83,49), 4, 0, 5.2, 1.2, Color("#f4c9a8"))
		_stroke(ci, [13,51, 36,46], T.BRASS)
		_stroke(ci, [27,58, 39,55], T.BRASS)
		return
	D_.fill(ci, PackedVector2Array([Vector2(14,62),Vector2(45,34),Vector2(63,47),Vector2(97,25),Vector2(142,62)]), WASH)
	_stroke(ci, [11,63, 26,54, 44,33, 54,44, 66,48, 77,39, 96,24, 114,43, 124,46, 145,62], ink, 1.35)
	_stroke(ci, [80,37, 89,35, 92,41, 97,34, 105,37, 110,38], T.PARCH, 2.4)
	if kind == "lamp":
		D_.dab(ci, Vector2(83,46), 52, Color("#fbc45b", 0.5))
		D_.arc(ci, Vector2(83,30), 8, PI, TAU, 1.6, ink)
		D_.dab(ci, Vector2(83,46), 34, GOLD, 1)
		_stroke(ci, [71,30, 95,30, 98,43, 95,60, 72,60, 68,43, 71,30], ink, 2.0)
		_stroke(ci, [83,33, 82,42, 84,57], T.PARCH, 3.2)
		_stroke(ci, [62,61, 105,61, 100,66, 67,66, 62,61], ink)
		_stroke(ci, [74,72, 94,72, 79,77, 89,77, 83,82], GOLD, 2.5)
	else:
		D_.dab(ci, Vector2(50,22), 22, GOLD, 2)
		_stroke(ci, [88,15, 94,17, 97,20, 100,15, 108,11], ink)
		_stroke(ci, [114,21, 119,24, 127,20], ink, 1.1)
	_stroke(ci, [24,68, 61,68, 37,73, 52,74], T.BRASS, 1.25)
	_stroke(ci, [97,71, 139,70, 114,75, 126,76], T.BRASS, 1.25)
