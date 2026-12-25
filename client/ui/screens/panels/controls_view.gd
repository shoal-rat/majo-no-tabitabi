extends Control
## The controls table (web panels.js createControls): two columns of groups, each row = the live key caps (right-aligned
## in 132u) + what they do. The walk row and the spell digits are rebuilt from the live bindings, so rebound keys show.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")

const GAP := 52.0
const ROW_H := 31.0
const PAD := Vector2(6, 4)
const LINE_C := Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.22)

const TOUCH_GROUPS := [
	{"head": "move", "rows": [["stick"], ["look"], ["jump"], ["sprint"], ["dodge"], ["broom"], ["descend"]]},
	{"head": "buttons", "rows": [["attack"], ["cast"], ["swap"], ["guard"], ["heal"], ["interact"]]},
	{"head": "other", "rows": [["corner"], ["client.ui.journal"], ["skip"]]},
]

const PAD_GROUPS := [
	{"head": "move", "rows": [["move", "LS"], ["look", "RS"], ["jump", "jump"], ["descend", "descend"], ["sprint", "sprint"], ["dodge", "dodge"], ["broom", "broom"]]},
	{"head": "fight", "rows": [["attack", "attack"], ["guard", "guard"], ["lock", "lock"], ["heal", "heal"]]},
	{"head": "spell", "rows": [["cast", "cast"], ["wheel", "wheel"], ["client.ui.padSelect", "RS"], ["summon", "summon"], ["ultimate", "ultimate"]]},
	{"head": "misc", "rows": [["interact", "interact"], ["map", "map"], ["pause", "pause"],
		["client.ui.page", "LB / RB"], ["client.ui.padConfirm", "A / B"]]},
]

const GROUPS := [
	{"head": "move", "rows": [["move", "@move"], ["look", "@mouse"], ["jump", "jump"], ["descend", "descend"], ["sprint", "sprint"], ["dodge", "dodge"], ["broom", "broom"]]},
	{"head": "fight", "rows": [["attack", "attack"], ["guard", "guard"], ["lock", "lock"], ["heal", "heal"]]},
	{"head": "spell", "rows": [["cast", "cast"], ["select", "@select"], ["wheel", "wheel"], ["summon", "summon"], ["ultimate", "ultimate"]]},
	{"head": "misc", "rows": [["interact", "interact"], ["map", "map"], ["journal", "journal"], ["spellbook", "spellbook"], ["pause", "pause"]]},
]

var ui
var scroll: ScrollContainer
var content: Control
var _rule_x := -1.0
var _blocks: Array = []


func _init(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll = ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(content)
	resized.connect(_layout)
	render()


## the caps of one row: [labels], plus whether "/" goes between them
func _caps(spec: String) -> Array:
	var inp = ui.input
	if inp.using_pad:
		return [[inp.PAD_LABEL.get(spec, spec)], false]
	var play_input = G.sys("input")
	var trackpad: bool = play_input != null and play_input.trackpad.enabled
	match spec:
		"@move":
			var out := []
			for a in ["forward", "left", "back", "right"]:
				var l: Array = inp.key_labels(a)
				out.append(l[0] if l.size() else "")
			return [out, false]
		"@mouse":
			return [[G.t("client.pad.finger" if trackpad else "ui.controls.mouse")], false]
		"@select":
			var a: Array = inp.key_labels("el1")
			var b: Array = inp.key_labels("el8")
			return [[a[0] if a.size() else "", "–", b[0] if b.size() else "", G.t("client.pad.two" if trackpad and play_input.trackpad.swipe_enabled else "ui.controls.wheelScroll")], false]
	return [inp.key_labels(spec), true]


func render() -> void:
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	_blocks.clear()
	var rule := U.drawer(content, Rect2(), func(ci):
		if _rule_x >= 0.0:
			ci.draw_rect(Rect2(_rule_x, 0, 1, ci.size.y), LINE_C))
	rule.name = "colrule"
	var groups := PAD_GROUPS if ui.input.using_pad else GROUPS
	for g in (TOUCH_GROUPS if ui.touch != null else groups):
		var b := {"head": Control.new(), "rows": []}
		b.head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(b.head)
		var hl := U.tlabel(b.head, ("ui.touch.guide." if ui.touch != null else "ui.controls.groups.") + g.head, {}, "display", 14, T.BRASS3, 600, 0.24, false, 1.0)
		hl.name = "l"
		var line := U.drawer(b.head, Rect2(), func(ci):
			U.hgrad(ci, Rect2(0, 0, ci.size.x, 1), Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.5), Color(148 / 255.0, 113 / 255.0, 47 / 255.0, 0.0)))
		line.name = "line"
		for row in g.rows:
			var r := Control.new()
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			content.add_child(r)
			var ks := HBoxContainer.new()
			ks.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ks.alignment = BoxContainer.ALIGNMENT_END
			ks.add_theme_constant_override("separation", 4)
			r.add_child(ks)
			var cs: Array = [[], false] if ui.touch != null else _caps(row[1])
			var labels: Array = cs[0]
			for i in labels.size():
				var l := str(labels[i])
				if l == "–":
					_or(ks, l)
					continue
				if i > 0 and cs[1]:
					_or(ks, "/")
				var k := U.keycap(ks, l, true, true)
				k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var key := ("ui.touch.guide." if ui.touch != null else "ui.controls.") + str(row[0])
			if str(row[0]).begins_with("client."):
				key = row[0]
			var ds := U.tlabel(r, key, {}, "body", 14.5, T.INK, 400, 0.04, false, 1.16 if ui.touch != null else 1.4)
			b.rows.append({"node": r, "ks": ks, "ds": ds, "h": _height()})
		_blocks.append(b)
	_layout()


func _or(box: Node, s: String) -> void:
	var l := U.label(box, s, "body", 12, T.INK3, 400, 0.0, false, 1.0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func keys() -> void:
	if ui.input.D or ui.input.U:
		scroll.scroll_vertical += roundi(_height()) * (1 if ui.input.D else -1)


func _height() -> float:
	return 39.0 if ui.touch != null else ROW_H


func _block_h(b: Dictionary) -> float:
	return b.rows.reduce(func(h, r): return h + float(r.h), 6.0 + 14.0 + 8.0 + 16.0)


func _layout() -> void:
	if size.x <= 0 or _blocks.is_empty():
		return
	var W := size.x - 10.0
	var cw := (W - PAD.x * 2.0 - GAP) * 0.5
	var total := 0.0
	for b in _blocks:
		for r in b.rows:
			r.h = _height()
			if ui.touch != null:          # whole sentences: two lines take the room of two
				U.wrap(r.ds, TextServer.AUTOWRAP_WORD_SMART)
				r.ds.size = Vector2(cw - 12, 0)
				r.h = maxf(r.h, r.ds.get_minimum_size().y + 18.0)
		total += _block_h(b)
	# balance: the first column takes groups until it holds about half
	var split := _blocks.size()
	var acc := 0.0
	for i in _blocks.size():
		if acc > 0.0 and acc + _block_h(_blocks[i]) * 0.5 > total * 0.5:
			split = i
			break
		acc += _block_h(_blocks[i])
	var x := PAD.x
	var y := PAD.y
	var H := 0.0
	for i in _blocks.size():
		if i == split:
			x = PAD.x + cw + GAP
			y = PAD.y
		var b: Dictionary = _blocks[i]
		var hd: Control = b.head
		hd.position = Vector2(x, y + 6)
		hd.size = Vector2(cw, 14)
		var l: Label = hd.get_node("l")
		var lw := l.get_minimum_size().x
		l.position = Vector2(0, -3)
		l.size = Vector2(lw, 20)
		var line: Control = hd.get_node("line")
		line.position = Vector2(lw + 10, 7)
		line.size = Vector2(maxf(0.0, cw - lw - 10), 1)
		y += 28.0
		for r in b.rows:
			var n: Control = r.node
			n.position = Vector2(x, y)
			n.size = Vector2(cw, r.h)
			var ks: HBoxContainer = r.ks
			ks.position = Vector2(6, 0)
			ks.size = Vector2(132, ROW_H)
			var ds: Label = r.ds
			if ui.touch != null:
				ds.position = Vector2(6, 3)
				ds.size = Vector2(cw - 12, r.h - 6)
				y += r.h
				continue
			var dh := ds.get_minimum_size().y
			ds.position = Vector2(6 + 132 + 14, (ROW_H - dh) * 0.5)
			ds.size = Vector2(cw - 6 - 132 - 14 - 6, dh)
			y += ROW_H
		y += 16.0
		H = maxf(H, y)
	_rule_x = PAD.x + cw + GAP * 0.5
	content.custom_minimum_size = Vector2(W, H + PAD.y)
	content.size = content.custom_minimum_size
	content.get_node("colrule").size = content.size
	content.get_node("colrule").queue_redraw()


func content_height() -> float:
	return content.custom_minimum_size.y
