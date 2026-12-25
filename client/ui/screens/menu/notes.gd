extends RefCounted
## 元素笔记 — the third journal page (web `src/ui/reactions.js` notesEntries / notesCount / noteRow / noteDetail):
## every element combo of the catalog (data/gen/elements.catalog.json) in book order, known ones named with their
## recipe, description, damage multiplier and count; unknown ones as ？？？ with a hint. Save: state.elementNotes.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const K = preload("res://ui/screens/menu/kit.gd")


static func _cat() -> Dictionary:
	var c = G.data("elements.catalog", {})
	return c if c is Dictionary else {}


static func _notes(state: Dictionary) -> Dictionary:
	var n = state.get("elementNotes", {})
	return n if n is Dictionary else {}


static func _name(id: String) -> String:
	return G.t("elements.combo." + id + ".name") if G.has_text("elements.combo." + id + ".name") else id


## Every combo in book order: [{id, kind, els, mult, known, count}]
static func entries(state: Dictionary) -> Array:
	var c := _cat()
	var combos: Dictionary = c.get("COMBOS", {})
	var notes := _notes(state)
	var out := []
	for kind in c.get("COMBO_KINDS", []):
		for id in c.get("COMBO_IDS", []):
			var d: Dictionary = combos.get(id, {})
			if d.get("kind", "") != kind:
				continue
			var n := int(notes.get(id, 0))
			out.append({"id": id, "kind": kind, "els": d.get("els", []), "mult": float(d.get("mult", 1.0)), "known": n > 0, "count": n})
	return out


static func count(state: Dictionary) -> Dictionary:
	var ids: Array = _cat().get("COMBO_IDS", [])
	var notes := _notes(state)
	var n := 0
	for id in ids:
		if notes.get(id, 0):
			n += 1
	return {"n": n, "of": ids.size()}


## a journal row: its elements as dabs, the name (or ？？？ spaced out), the kind chip (min 34u, right)
static func row(r, q: Dictionary) -> void:
	var els := K.hbox(r.box, 3)
	els.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for x in q.els:
		K.el_dab(els, x, 23.0, q.known)
	if q.known:
		K.row_title(r, _name(q.id))
	else:
		var l := K.row_title(r, G.t("elements.ui.unknown"), true)
		U.style_label(l, "display", 15.0, K.PENCIL, 400, 0.24, false, 1.35)
	var chip := K.row_chip(r, G.t("elements.kind." + q.kind))
	chip.custom_minimum_size.x = 34
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## Its elements run into one another in the corner of the page; a combo she does not know is a question mark in pencil.
static func _blots(flow: Control, q: Dictionary) -> void:
	var s := Vector2(270, 190)
	var art := Control.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not q.known:
		U.drawer(art, Rect2(Vector2.ZERO, s), _unknown)
		K.corner(flow, art, s, 0.5)
		return
	var n: int = q.els.size()
	for i in n:
		var c := Vector2(95.0 + (s.x - 190.0) * (i / (n - 1.0) if n > 1 else 1.0), 95.0)
		U.drawer(art, Rect2(), func(ci): D_.paint(ci, "blot_" + q.els[i], Rect2(c - Vector2(88, 88), Vector2(176, 176)), Color(1, 1, 1, 0.8), i * 1.9))
	for i in n:
		var c := Vector2(95.0 + (s.x - 190.0) * (i / (n - 1.0) if n > 1 else 1.0), 95.0)
		var ic := U.icon(art, q.els[i], 74.0, T.a(T.PARCH, 0.95))
		ic.position = c - Vector2(37 + (14.0 if i == 0 and n > 1 else -14.0 if n > 1 else 0.0), 37)
	K.corner(flow, art, s, 0.45)


static func _unknown(ci: CanvasItem) -> void:
	var col := T.a(K.PENCIL, 0.42)
	var c := Vector2(180, 84)
	for k in 2:         # gone over twice, the second time lighter
		var o := Vector2(k * 2.2, k * 1.4)
		D_.sketch(ci, PackedVector2Array([c + o + Vector2(-30, -30), c + o + Vector2(-20, -54), c + o + Vector2(6, -62), c + o + Vector2(30, -46), c + o + Vector2(28, -18),
			c + o + Vector2(6, 2), c + o + Vector2(0, 22), c + o + Vector2(1, 36)]), 3.4 - k * 1.6, col)
		D_.arc(ci, c + o + Vector2(1, 58), 4.0, 0.3, TAU, 3.0 - k, col)
	for i in 3:
		D_.pen(ci, Vector2(120 + i * 9, 164 + i * 6), Vector2(236 - i * 13, 162 + i * 6), 1.0, T.a(K.PENCIL, 0.34), 30.0, 1.0)


## the detail column
static func detail(flow: Control, q: Dictionary, state: Dictionary) -> void:
	var v := K.det_flow(flow)
	_blots(flow, q)
	var parts := [G.t("elements.kind." + q.kind)]
	if not q.known:
		parts.append(G.t("elements.ui.unknownKick"))
	K.kick(v, parts)
	K.big(v, _name(q.id) if q.known else G.t("elements.ui.unknown"))
	# .rcp: 配方 + the element pictograms + the recipe line
	K.gap(v, 10)
	var r := K.hbox(v, 8)
	var lb := U.label(r, G.t("elements.ui.recipe"), "display", 11.5, T.BRASS3, 600, 0.24, false, 1.0)
	lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	K.gap(r, 1, 4 - 8 + 4)
	for x in q.els:
		K.el_dab(r, x, 32.0, q.known)
	if q.known and G.has_text("elements.combo." + q.id + ".recipe"):
		var rl := U.label(r, G.t("elements.combo." + q.id + ".recipe"), "display", 16.0, T.INK, 600, 0.06, false, 1.4)
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if q.known:
		K.txt(v, G.t("elements.combo." + q.id + ".desc"))
		if q.mult > 1.01:
			K.gap(v, 10)
			U.label(v, G.t("elements.ui.damage", {"m": q.mult}), "display", 14.0, T.WINE, 600, 0.06, false, 1.4)
		K.gap(v, 6)
		U.label(v, G.t("elements.ui.times", {"n": q.count}), "body", 12.5, T.INK2, 400, 0.08, false, 1.5)
	else:
		K.txt(v, G.t("elements.kindSub." + q.kind))
		K.gap(v, 14)
		v.add_child(K.slip(G.t("elements.ui.hint"), G.t("elements.combo." + q.id + ".hint") if G.has_text("elements.combo." + q.id + ".hint") else ""))
	var c := count(state)
	K.gap(v, 18)
	U.label(v, G.t("elements.ui.found", {"n": c.n, "of": c.of}), "display", 12.0, T.INK2, 600, 0.16, false, 1.5)
