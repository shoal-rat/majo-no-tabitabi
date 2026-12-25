extends RefCounted
## 补记 — the first leaves of 手记 → 见闻 in a journal from before (systems/onboarding/addenda.gd): the page, then its seven
## entries, each with a small pen drawing and the place of its kind that is nearest to her. Enter or the button rings that
## place on the map.

const T := preload("res://ui/theme/mv_tok.gd")
const U := preload("res://ui/widgets/mv_ui.gd")
const K := preload("res://ui/screens/menu/kit.gd")
const Notes := preload("res://systems/onboarding/addenda.gd")
const Bookmark := preload("res://ui/screens/menu/bookmark.gd")

const PEN := T.INK2
const WASH := Bookmark.WASH
const GOLD := Bookmark.GOLD


## The list's rows: the page itself, then the entries. [] in a journal that has none.
static func rows() -> Array:
	if not Notes.has():
		return []
	var out: Array = [{"addenda": "", "title": G.t("addenda.title"), "at": null}]
	for id in Notes.IDS:
		var e: Dictionary = Notes.entry(id)
		e["addenda"] = id
		out.append(e)
	return out


static func row(r, q: Dictionary) -> void:
	if q.addenda == "":
		K.row_icon(r, "journal", 17.0, T.WINE)
	else:
		K.row_icon(r, "pin", 14.0, T.WINE2 if q.at != null else T.INK3)
	K.row_title(r, q.title)


## Rings the entry's place on the map and turns to it. false when it has none.
static func mark(menu, q: Dictionary) -> bool:
	if not (q.at is Vector2):
		return false
	menu.select("map")
	menu.panes.map.fly_to(Vector3(q.at.x, q.at.y, 130.0))
	menu.panes.map.pin_at(q.at)
	return true


## all: every row of rows(). go: Callable(i), the list goes to row i.
static func detail(flow: Control, q: Dictionary, all: Array, menu, go: Callable) -> void:
	var v := K.det_flow(flow)
	if q.addenda == "":
		_page(v, all, go)
		return
	K.pressed(flow, q.addenda)
	var top := K.hbox(v, 12)
	var head := K.vbox(top)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.kick(head, [G.t("addenda.name"), "%d / %d" % [Notes.IDS.find(q.addenda) + 1, Notes.IDS.size()]], 9)
	K.big(head, q.title)
	var art := U.drawer(top, Rect2(), _ink.bind(q.addenda))
	art.custom_minimum_size = Vector2(158, 92)
	K.ink_rule(v)
	K.para(v, q.short, "display", 18.0, T.INK, 600, 0.04, 1.65)
	K.txt(v, q.text, 8.0)
	if q.where == "":
		return
	K.gap(v, 14)
	K.para(v, q.where, "body", 15.0, T.WINE, 500, 0.03, 1.5)
	K.gap(v, 14)
	var h := HFlowContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	U.button(h, G.t("addenda.mark"), "pin", false, true, 15.0).picked.connect(mark.bind(menu, q))


static func _page(v: Control, all: Array, go: Callable) -> void:
	K.kick(v, [G.t("addenda.name")], 9)
	K.big(v, G.t("addenda.title"))
	K.txt(v, G.t("addenda.text"), 6.0)
	K.ink_rule(v)
	for i in all.size():
		if str(all[i].get("addenda", "")) == "":
			continue
		var r := K.row(v)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.pad = Vector4(4, 5, 4, 5)
		K.row_title(r, all[i].title)
		K.row_chip(r, all[i].short)
		r.picked.connect(func(): go.call(i))
	K.gap(v, 8)
	K.para(v, G.t("addenda.keep"), "body", 14.0, T.WINE, 500, 0.03, 1.5)


static func _s(ci, points: Array, color := PEN, width := 1.6) -> void:
	Bookmark._stroke(ci, points, color, width)


## A bird from far: two strokes of the pen.
static func _bird(ci, x: float, y: float, w := 7.0) -> void:
	_s(ci, [x - w, y - w * 0.35, x - w * 0.4, y - w * 0.5, x, y, x + w * 0.45, y - w * 0.55, x + w, y - w * 0.3], PEN, 1.3)


static func _ring(ci, x: float, y: float, rx: float, ry: float, a0 := 0.0, a1 := TAU, color := PEN, width := 1.5) -> void:
	var path := []
	for i in 25:
		var a := lerpf(a0, a1, i / 24.0)
		path.append_array([x + cos(a) * rx, y + sin(a) * ry])
	_s(ci, path, color, width)


static func _fill(ci, points: Array, color: Color) -> void:
	var p := PackedVector2Array()
	for i in range(0, points.size(), 2):
		p.append(Vector2(points[i], points[i + 1]))
	if color == T.PARCH:         # a sheet of paper hides what is behind it, a wash does not
		ci.draw_colored_polygon(p, color)
	else:
		Bookmark.D_.fill(ci, p, color, points.size())


static func _ink(ci, id: String) -> void:
	Bookmark.ground(ci)
	match id:
		"lands":           # columns of stone in the sea
			for c: Array in [[48, 44], [62, 32], [76, 22], [90, 36], [104, 50]]:
				var x := float(c[0])
				var y := float(c[1])
				_fill(ci, [x - 7, y, x, y - 4, x + 7, y, x + 7, 70, x - 7, 70], WASH)
				_s(ci, [x - 7, 70, x - 7, y, x, y - 4, x + 7, y, x, y + 4, x - 7, y], PEN, 1.3)
				_s(ci, [x + 7, y, x + 7, 70], PEN, 1.3)
			_s(ci, [20, 72, 32, 69, 44, 73, 60, 70, 78, 74, 96, 70, 114, 74, 130, 70, 144, 73], T.BRASS, 1.5)
			_s(ci, [38, 80, 52, 77, 66, 81, 84, 77, 100, 81, 118, 78], T.BRASS, 1.2)
			_bird(ci, 122, 24)
		"ridge":           # a wall, and the wind with nowhere to go but up
			_fill(ci, [98, 18, 118, 14, 146, 24, 146, 76, 92, 76, 98, 52, 91, 36], WASH)
			_s(ci, [146, 24, 118, 14, 98, 18, 91, 36, 98, 52, 92, 76], PEN, 2.0)
			_s(ci, [106, 26, 104, 42, 109, 58, 106, 72], PEN, 1.1)
			_s(ci, [122, 24, 120, 44, 126, 62], PEN, 1.1)
			for k in 3:
				var o := k * 11.0
				_s(ci, [12 + o, 70 - o * 0.6, 40 + o * 0.7, 69 - o * 0.6, 62 + o * 0.4, 62 - o * 0.6, 76 + o * 0.1, 46 - o * 0.7, 81 - o * 0.1, 26 - o * 0.6, 79 - o * 0.3, 14 - o * 0.4], T.BRASS, 1.6)
			_bird(ci, 62, 16)
		"column":          # birds on their way round and up
			for r: Array in [[74, 34, 7], [57, 28, 6], [41, 22, 5], [27, 16, 4], [15, 10, 3]]:
				_ring(ci, 84, r[0], r[1], r[2], 0.35, TAU - 0.5, T.BRASS, 1.5)
			_bird(ci, 116, 64, 8)
			_bird(ci, 52, 50, 7)
			_bird(ci, 108, 34, 6)
			_bird(ci, 72, 20, 5)
			_bird(ci, 92, 9, 4)
			_s(ci, [30, 82, 58, 79, 84, 83, 110, 79, 138, 82], PEN, 1.3)
		"fire":            # a roof on two posts, a pennant, a ring of stones
			_fill(ci, [36, 34, 92, 16, 104, 24, 46, 44], WASH)
			_s(ci, [46, 44, 36, 34, 92, 16, 104, 24, 46, 44, 46, 76], PEN, 1.8)
			_s(ci, [98, 26, 98, 76], PEN, 1.8)
			_s(ci, [92, 16, 92, 4, 110, 8, 92, 12], T.WINE, 1.6)
			_fill(ci, [70, 74, 64, 64, 70, 52, 73, 60, 78, 46, 82, 60, 86, 56, 87, 68, 82, 74], GOLD)
			_s(ci, [70, 74, 64, 64, 70, 52, 73, 60, 78, 46, 82, 60, 86, 56, 87, 68, 82, 74], T.WINE, 1.4)
			for i in 5:
				_ring(ci, 58 + i * 9.0, 78, 4.4, 2.8, 0.0, TAU, PEN, 1.2)
			_s(ci, [118, 78, 140, 76], PEN, 1.2)
		"knot":            # a cord on the handle of the broom
			_s(ci, [10, 24, 150, 40], PEN, 5.0)
			_s(ci, [10, 23, 150, 39], Color("#c08a4e"), 2.6)
			_ring(ci, 82, 32, 6, 9, 0.0, TAU, T.WINE, 2.6)
			_s(ci, [82, 41, 70, 50, 64, 60, 72, 66, 84, 60, 96, 52, 104, 60, 97, 67, 84, 62, 72, 53, 80, 43], T.WINE, 2.4)
			_s(ci, [76, 64, 70, 74, 73, 86], T.WINE, 2.0)
			_s(ci, [90, 65, 97, 75, 93, 87], T.WINE, 2.0)
			_s(ci, [70, 83, 73, 88, 77, 84], GOLD, 1.6)
			_s(ci, [90, 85, 93, 89, 97, 85], GOLD, 1.6)
		"board":           # slips of paper on a board
			_fill(ci, [36, 12, 132, 12, 132, 70, 36, 70], Color("#c9a06a", 0.55))
			_s(ci, [36, 12, 132, 12, 132, 70, 36, 70, 36, 12], PEN, 2.0)
			_s(ci, [44, 70, 44, 86], PEN, 1.8)
			_s(ci, [124, 70, 124, 86], PEN, 1.8)
			for p: Array in [[46, 20, 24, 30, -2], [76, 24, 22, 34, 2], [104, 18, 21, 27, -1]]:
				var x := float(p[0])
				var y := float(p[1])
				var w := float(p[2])
				var h := float(p[3])
				var s := float(p[4])
				_fill(ci, [x, y, x + w, y + s, x + w - s, y + h + s, x - s, y + h], T.PARCH)
				_s(ci, [x, y, x + w, y + s, x + w - s, y + h + s, x - s, y + h, x, y], PEN, 1.1)
				for l in 3:
					_s(ci, [x + 4, y + 10 + l * 6, x + w - 5, y + 10 + l * 6], T.BRASS, 1.0)
				ci.draw_circle(Vector2(x + w * 0.5, y + 4), 1.9, T.WINE, true, -1.0, true)
		"camp":            # a cage with somebody in it, a bell on a post
			_fill(ci, [40, 36, 92, 36, 92, 74, 40, 74], WASH)
			_s(ci, [36, 36, 96, 36], PEN, 2.4)
			_s(ci, [36, 74, 96, 74], PEN, 2.4)
			for i in 6:
				_s(ci, [41 + i * 10, 36, 41 + i * 10, 74], PEN, 1.5)
			_s(ci, [52, 73, 50, 60, 54, 52, 58, 57, 66, 57, 70, 52, 74, 60, 72, 73], T.WINE, 1.7)
			ci.draw_circle(Vector2(58, 62), 1.4, T.WINE, true, -1.0, true)
			ci.draw_circle(Vector2(66, 62), 1.4, T.WINE, true, -1.0, true)
			_s(ci, [122, 80, 122, 14, 108, 14], PEN, 2.0)
			_s(ci, [108, 14, 108, 20, 101, 30, 99, 36, 117, 36, 115, 30, 108, 20], PEN, 1.5)
			ci.draw_circle(Vector2(108, 39), 2.4, GOLD, true, -1.0, true)
			_s(ci, [26, 80, 60, 82, 104, 80, 142, 82], T.BRASS, 1.3)
