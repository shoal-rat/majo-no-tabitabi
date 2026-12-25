extends "res://tools/audit/play/states.gd"
## Every text where it stands, in every shape of window: all lines and choices of the talks, all objectives, notes, prompts,
## names of places and foes, and every row of the bag, the arts, the wardrobe, the journal, the shops, the papers. A text must
## be whole, on the screen, on its paper and on no other text; and a page that is open while the window changes must look like
## one opened afterwards. --only=talk,goals,letters,prompts,names,foes,pages,shops,cards,resize
## --shape=1280x960,… (the phone: --android-preview, one shape 844x390)

const SHAPES := ["1280x720", "1280x800", "1512x982", "1024x768", "2560x1080"]
const SLACK := 2.0
const MvBox := preload("res://ui/widgets/mv_box.gd")

var shape := ""
var seen := {}             # a fault once, not once a shape
var looked := 0


func sweep() -> void:
	await rich()
	C.camps_enabled = false
	for id in g.data("items", {}).get("ITEMS", {}):
		sv.state.inventory[id] = 9.0
	for k in sv.state.elements_notes if sv.state.get("elements_notes") is Dictionary else {}:
		sv.state.elements_notes[k] = 3
	var shapes: Array = Array(str(opts.shape).split(",")) if opts.has("shape") else (SHAPES if ui.touch == null else ["844x390"])
	for sh in shapes:
		shape = sh
		var p := str(sh).split("x")
		root.size = Vector2i(int(p[0]), int(p[1]))
		await frames(4)
		print("[texts] %s: %s units" % [sh, ui.root.size])
		for part in ["talk", "goals", "letters", "prompts", "names", "foes", "pages", "shops", "cards", "resize"]:
			if picked(part):
				var n0 := findings.size()
				await stand()
				await call("_t_" + part)
				ui.screens.stage._clear_toasts()
				await _shut_all()
				print("[texts] %s %s: %d (%d looks)" % [sh, part, findings.size() - n0, looked])


func _say(where: String, what: String) -> void:
	var k := where + what.get_slice(" (", 0)
	if not seen.has(k):
		seen[k] = true
		found("%s · %s: %s" % [shape, where, what])


func _shut_all() -> void:
	for i in 8:
		if not ui.is_open:
			break
		await tap("Escape", 2, 14)
	await until(func(): return not ui.is_open and ui._menu_depth == 0, 3.0)


# ---- the look ----------------------------------------------------------------------------------------------------------

## Every label under `top` that can be seen now.
func look(where: String, top: Node, overlaps := true) -> void:
	looked += 1
	var out := []
	_gather(top, 1.0, Rect2(Vector2.ZERO, ui.root.size), out)
	for a in out:
		var l: Label = a[0]
		var r: Rect2 = a[1]
		var s := l.text.replace("\n", " ").left(26)
		if a[3]:
			_say(where, "cut: “%s” (%s)" % [s, a[3]])
		if r.position.x < -SLACK or r.end.x > ui.root.size.x + SLACK or not a[4] and (r.position.y < -SLACK or r.end.y > ui.root.size.y + SLACK):
			_say(where, "off the screen: “%s” (%s)" % [s, r])
	if not overlaps:
		return
	for i in out.size():
		for j in range(i + 1, out.size()):
			var x: Rect2 = out[i][1].intersection(out[j][1])
			if x.size.x > 4.0 and x.size.y > 5.0 and out[i][0].text != out[j][0].text and out[i][2] > 0.5 and out[j][2] > 0.5:
				_say(where, "on top of each other: “%s” and “%s” (%s)" % [out[i][0].text.left(20), out[j][0].text.left(20), x])


## [label, the rect of its letters, how clear, what is cut, in a scroll]
func _gather(n: Node, a: float, clip: Rect2, out: Array, scrolled := false, paper := Rect2()) -> void:
	if n is CanvasItem:
		if not n.visible:
			return
		a *= n.modulate.a
		if a < 0.2:
			return
	if n is Control and n.clip_contents:
		clip = clip.intersection(n.get_global_rect())
		scrolled = scrolled or n is ScrollContainer
	if n is Label and n.text.strip_edges() != "" and a * n.self_modulate.a * _ink(n) > 0.2:      # (not the big pale glyph behind a page)
		var f: Font = n.label_settings.font if n.label_settings else n.get_theme_font("font")
		var fs: int = n.label_settings.font_size if n.label_settings else n.get_theme_font_size("font_size")
		var box: Rect2 = n.get_global_rect()
		var w := 0.0
		var cut := ""
		if n.autowrap_mode == TextServer.AUTOWRAP_OFF:
			for part in n.text.split("\n"):
				w = maxf(w, f.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			if n.clip_text and w > n.size.x + SLACK:
				cut = "%.0f of %.0f" % [n.size.x, w]
		else:
			w = n.size.x
			if n.max_lines_visible >= 0 and n.get_line_count() > n.max_lines_visible:
				cut = "%d of %d lines" % [n.max_lines_visible, n.get_line_count()]
		var h: float = n.get_line_count() * n.get_line_height()
		var x: float = box.position.x
		if n.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			x += (n.size.x - w) * 0.5
		elif n.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			x += n.size.x - w
		var y: float = box.position.y + (maxf(0.0, n.size.y - h) * 0.5 if n.vertical_alignment == VERTICAL_ALIGNMENT_CENTER else 0.0)
		var r := Rect2(x, y, w, h)
		if absf(n.get_global_transform().get_rotation()) < 0.01 and clip.intersects(r):
			if cut == "" and not scrolled and paper.has_point(r.position + Vector2(2, 2)) and not paper.grow(4.0).encloses(r):
				cut = "%s runs off its paper %s" % [r, paper]
			out.append([n, r if not scrolled else r.intersection(clip), a, cut, scrolled])
	if n is MvBox:
		paper = n.get_global_rect()
	for c in n.get_children():                         # a paper lies under what stands beside it, too
		if c is MvBox and c.visible and c.size.x > 60.0 and (not paper.has_area() or paper.encloses(c.get_global_rect())) and c.get_child_count() == 0:
			paper = c.get_global_rect()
	for c in n.get_children():
		_gather(c, a, clip, out, scrolled, paper)


func _ink(l: Label) -> float:
	return l.label_settings.font_color.a if l.label_settings else l.get_theme_color("font_color").a


# ---- what is said ------------------------------------------------------------------------------------------------------

func _t_talk() -> void:
	var D = ui.screens.dialogue
	var ids := {}
	for ns in S.dialogue.DLG_NS:
		_lists(g.raw(ns.trim_suffix(".")), ns, ids)
	var n := 0
	for id in ids:
		for ln in ids[id]:
			if not ln is Dictionary or not ln.has("text"):
				continue
			var o := {"name": "" if str(ln.get("who", "narrator")) == "narrator" else str(g.t("story.name." + str(ln.who))),
				"text": S.dialogue.fill(ln.text), "portrait": "" if str(ln.get("who", "narrator")) == "narrator" else "res://x", "side": "right"}
			if ln.get("choices") is Array:
				o.choices = ln.choices.map(func(c): return S.dialogue.fill(c.get("text", "")))
			D.say(o)
			D._complete()
			D._show_k = 1.0
			D._layout()
			n += 1
			if D.box.position.y < 40.0 or D.box.size.y > ui.root.size.y * 0.55:
				_say(str(id), "a line too long for the box (%.0f high, from %.0f)" % [D.box.size.y, D.box.position.y])
			for c in D.choice_nodes:
				if c.node.position.y < 6.0 or c.node.position.x < 6.0 or c.node.size.x > D.W + 40.0:
					_say(str(id), "a choice off the screen (%s %s)" % [c.node.position, c.node.size])
	ui.cancel_dialogue()
	g.mode = "play"
	print("[texts] %d lines in %d talks" % [n, ids.size()])


## Every list of lines below `v`, under its key.
func _lists(v, at: String, out: Dictionary) -> void:
	if v is Array:
		if v.any(func(x): return x is Dictionary and x.has("text")):
			out[at] = v
	elif v is Dictionary:
		for k in v:
			_lists(v[k], at + str(k) + ".", out)


# ---- on the way --------------------------------------------------------------------------------------------------------

func _t_goals() -> void:
	var rows := []
	for id in Q.defs:
		for st in Q.defs[id].steps:
			rows.append([Q.title(id), Q.objective(id, st)])
	var E = g.sys("errands")
	for id in g.raw("gameplay.errands.steps") if g.raw("gameplay.errands.steps") is Dictionary else {}:
		var st = g.raw("gameplay.errands.steps." + str(id))
		for k in st if st is Dictionary else {}:
			rows.append([E.tt("title." + str(id)), E.tt("steps.%s.%s" % [id, k], {"n": 12, "need": 18})])
	var B = g.sys("byways")
	for id in B.quests:
		for k in B.quests[id].nodes:
			var goal = B.quests[id].nodes[k].get("goal")
			if goal is String:
				rows.append([B.tt(id + ".title"), B.fill(g.t(goal), {"n": 12, "need": 18, "left": 12})])
	var H = ui.screens.hud
	for r in rows:
		H.set_tracker({"title": r[0], "objective": r[1], "progress": "12 / 18"})
		H.tr_rest_k = 0.0
		H._layout_tracker()
		var t: Control = H.tracker
		var foot: float = t.get_global_rect().end.y
		if foot > ui.root.size.y * (0.42 if ui.touch else 0.5):
			_say("goal", "too tall: “%s / %s” (%.0f)" % [r[0], str(r[1]).left(30), foot])
	print("[texts] %d goals" % rows.size())
	H.set_tracker({})


## Notes, and the lines people call after her.
func _t_letters() -> void:
	var all := []
	for f in ["byways", "gameplay", "regions", "story", "knots", "campfire", "client", "winds", "elements", "combat"]:
		_strings(g.raw(f), f, all)
	all = all.filter(func(kv): return not kv[0].begins_with("story.paper"))          # (it has its own page)
	var CO = ui.screens.coach
	var n := 0
	for kv in all:
		if kv[1].length() < 24 or kv[1].length() > 160 or "\n" in kv[1]:
			continue
		n += 1
		CO.set_card({"who": "fran", "line": S.dialogue.fill(kv[1]), "subtitle": true})
		CO._k = 1.0
		CO._layout()
		var c: Rect2 = CO.card.get_global_rect()
		if c.position.x < 0.0 or c.end.x > ui.root.size.x or c.size.y > (150.0 if ui.touch else 132.0):
			_say(kv[0], "a line called after her is too long (%s)" % c)
	CO.set_card({})
	print("[texts] %d lines" % n)


func _strings(v, at: String, out: Array) -> void:
	if v is String:
		out.append([at, v])
	elif v is Dictionary:
		for k in v:
			_strings(v[k], at + "." + str(k), out)
	elif v is Array:
		for i in v.size():
			_strings(v[i] if not v[i] is Dictionary else v[i].get("text", ""), "%s.%d" % [at, i], out)


func _t_prompts() -> void:
	var H = ui.screens.hud
	var seen_p := {}
	for h in g.sys("interact").items if "items" in g.sys("interact") else []:
		seen_p[str(h.get("prompt", ""))] = true
	for f in ["byways", "regions", "ui.verb", "gameplay", "client", "wilds"]:
		var all := []
		_strings(g.raw(f), f, all)
		for kv in all:
			if kv[1].length() <= 18:
				seen_p[kv[1]] = true
	for s in seen_p:
		H.prompt("E  " + S.dialogue.fill(s))
		var r: Rect2 = H.prompt_n.get_global_rect()
		if r.position.x < 0.0 or r.end.x > ui.root.size.x or ui.touch and H.pr_band.y > 0.0 and r.size.x > H.pr_band.y - H.pr_band.x:
			_say("prompt", "too wide: “%s” (%s)" % [s, r])
	H.prompt("")


# ---- names -------------------------------------------------------------------------------------------------------------

func _t_names() -> void:
	var st = ui.screens.stage
	var rows := []
	for id in g.raw("world.place") if g.raw("world.place") is Dictionary else {}:
		rows.append([g.t("world.place." + str(id)), g.t("world.sub." + str(id)) if g.has_text("world.sub." + str(id)) else ""])
	var R = g.sys("regions")
	for row in R.rows:
		if g.has_text("regions.name." + str(row.id)):
			rows.append([g.t("regions.name." + str(row.id)), g.t("regions.sub." + str(row.id)) if g.has_text("regions.sub." + str(row.id)) else ""])
	for r in rows:
		st.banner(r[0], r[1])
		st._layout_banner()
		st.ban.modulate.a = 1.0
		look("banner", st.ban, false)
	st.banner("")
	await frames(2)


func _t_foes() -> void:
	var rows := []
	for f in ["combat", "gameplay.combat", "story", "client"]:
		var all := []
		_strings(g.raw(f), f, all)
		for kv in all:
			if (".name" in kv[0] or ".boss" in kv[0] or ".foe" in kv[0]) and kv[1].length() < 16:
				rows.append(kv[1])
	for s in rows:
		ui.boss_bar({"name": s, "sub": s, "hp": 500.0, "max": 1000.0})
		look("foe", ui.screens.hud.bars.boss, false)
	ui.boss_bar({})


# ---- the pages ---------------------------------------------------------------------------------------------------------

func _t_pages() -> void:
	for tab in ["map", "items", "spells", "wardrobe", "journal", "settings"]:
		ui.open_menu(tab)
		await wait(0.9)
		var M = ui.screens.menu
		var pane = M.panes.get(tab)
		look(tab, M)
		if tab == "journal":
			for m in pane.MODES:
				pane.mode = m
				pane.render()
				await frames(3)
				await _rows("journal " + m, pane, M)
			pane.mode = pane.MODES[0]
		elif pane and pane.has_method("_set_sel"):
			await _rows(tab, pane, M)
		await _shut_all()


## Down the list, row by row: what stands beside it.
func _rows(where: String, pane, top: Node) -> void:
	var data = pane.get("data") if pane.get("data") != null else pane.get("cards")
	var n: int = data.size() if data is Array else 0
	for i in n:
		if pane.has_method("_set_sel"):
			pane._set_sel(i, false, true)
		elif pane.has_method("_detail"):
			pane._detail(i)
		await frames(2)
		look("%s %d" % [where, i], top)
	print("[texts] %s: %d rows" % [where, n])


func _t_shops() -> void:
	var shop = g.sys("collect").shop
	for id in ["city", "pedlar"]:
		shop.open(id)
		await wait(0.8)
		var A = ui.screens.shop.active
		if A == null:
			print("[texts] shop %s does not open" % id)
			continue
		for i in A.items.size():
			ui.screens.shop._select(A, i, false)
			await frames(2)
			look("shop %s %d" % [id, i], ui.screens.shop)
		await _shut_all()


func _t_cards() -> void:
	var K = g.sys("knots")
	var Card = load("res://ui/screens/knot_card.gd")
	for id in g.raw("knots") if g.raw("knots") is Dictionary else {}:
		if g.has_text("knots.%s.does" % id):
			Card.show(ui, K, str(id), true)
			await frames(2)
			var c: Control = Card._open.get_child(0)
			c.modulate.a = 1.0
			look("knot " + str(id), c)
			for l in c.find_children("*", "Label", true, false):
				if l.position.y + l.get_line_count() * l.get_line_height() > c.size.y - 4.0:
					_say("knot " + str(id), "runs off its card (%.0f of %.0f)" % [l.position.y + l.get_line_count() * l.get_line_height(), c.size.y])
			Card._open.queue_free()
	await _paper()
	look("paper", ui.root)
	await _shut_all()


# ---- a window pulled wider or taller while a page is open ---------------------------------------------------------------

const PULLED := Vector2i(1024, 768)


func _t_resize() -> void:
	if ui.touch or root.size == PULLED:
		return
	var back := root.size
	var shop = g.sys("collect").shop
	var ways := {}
	for tab in ["map", "items", "spells", "wardrobe", "journal", "settings"]:
		ways[tab] = func(): ui.open_menu(tab)
	ways["shop"] = func(): shop.open("city")
	ways["paper"] = func(): (func(): await ui.show_newspaper()).call()
	ways["talk"] = func():
		(func(): await ui.line({"name": "提灯的人", "text": "桥那头的磨坊主说，昨天夜里有人看见一盏灯沿着河岸往上游走，走得很慢。", "choices": ["顺着河岸去找那盏灯", "算了"]})).call()
		ui.screens.dialogue._complete()
	for w in ways:
		ways[w].call()
		await wait(1.6)
		root.size = PULLED
		await frames(30)
		var live := _rects()
		ui.cancel_dialogue()
		await _shut_all()
		await until(func(): return g.mode == "play", 4.0)
		ways[w].call()
		await wait(1.6)
		var fresh := _rects()
		print("[texts] pulled %s: %d texts" % [w, fresh.size()])
		for k in fresh:
			if not live.has(k):
				_say("pulled " + w, "“%s” is not there" % k)
			elif live[k].position.distance_to(fresh[k].position) > 6.0:
				_say("pulled " + w, "“%s” stands at %s, opened afresh at %s" % [k, live[k].position, fresh[k].position])
		ui.cancel_dialogue()
		await _shut_all()
		await until(func(): return g.mode == "play", 4.0)
		root.size = back
		await frames(6)
	# and the picture she plays in
	root.size = PULLED
	await wait(1.0)
	look("pulled", ui.root)
	root.size = back
	await frames(6)


## Every text that stands there once, with its place.
func _rects() -> Dictionary:
	var out := []
	_gather(ui.root, 1.0, Rect2(Vector2.ZERO, ui.root.size), out)
	var by := {}
	var twice := {}
	for a in out:
		var k: String = a[0].text.left(24)
		if by.has(k):
			twice[k] = true
		by[k] = a[1]
	for k in twice:
		by.erase(k)
	return by
