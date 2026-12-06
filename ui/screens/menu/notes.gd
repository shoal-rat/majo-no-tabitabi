extends RefCounted
## 元素笔记 — the third journal page (web `src/ui/reactions.js` notesEntries / notesCount / noteRow / noteDetail):
## every element combo of the catalog (data/gen/elements.catalog.json) in book order, known ones named with their
## recipe, description, damage multiplier and count; unknown ones as ？？？ with a hint. Save: state.elementNotes.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const K = preload("res://ui/screens/menu/kit.gd")


static func _cat() -> Dictionary:
	var c = G.data("elements.catalog", {})
	return c if c is Dictionary else {}


static func _notes(state: Dictionary) -> Dictionary:
	var n = state.get("elementNotes", {})
	return n if n is Dictionary else {}


static func _name(id: String) -> String:
	return G.t("elements.combo." + id + ".name") if G.has_text("elements.combo." + id + ".name") else id


static func el_col(e: String) -> Color:
	return T.EL_COLOR.get(e, Color.WHITE)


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


## a journal row: element pictograms (15u, gap 2u), the name (or ？？？ spaced out), the kind chip (min 34u, right)
static func row(r, q: Dictionary) -> void:
	var els := K.hbox(r.box, 2)
	els.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for x in q.els:
		var i := U.icon(els, x, 15.0, el_col(x))
		i.modulate.a = 1.0 if q.known else 0.55
	if q.known:
		K.row_title(r, _name(q.id))
	else:
		var l := K.row_title(r, G.t("elements.ui.unknown"), true)
		U.style_label(l, "display", 15.0, T.INK3, 600, 0.24, false, 1.35)
	var chip := K.row_chip(r, G.t("elements.kind." + q.kind))
	chip.custom_minimum_size.x = 34
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## the detail column
static func detail(flow: Control, q: Dictionary, state: Dictionary) -> void:
	var v := K.det_flow(flow)
	K.ghost(flow, q.els[q.els.size() - 1], true, el_col(q.els[0]))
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
		var i := U.icon(r, x, 22.0, el_col(x))
		i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if q.known and G.has_text("elements.combo." + q.id + ".recipe"):
		var rl := U.label(r, G.t("elements.combo." + q.id + ".recipe"), "display", 16.0, T.INK, 600, 0.06, false, 1.4)
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if q.known:
		K.txt(v, G.t("elements.combo." + q.id + ".desc"))
		if q.mult > 1.01:
			K.gap(v, 10)
			U.label(v, G.t("elements.ui.damage", {"m": q.mult}), "display", 14.0, T.WINE, 600, 0.06, false, 1.4)
		K.gap(v, 6)
		U.label(v, G.t("elements.ui.times", {"n": q.count}), "body", 12.5, T.INK3, 400, 0.08, false, 1.5)
	else:
		K.txt(v, G.t("elements.kindSub." + q.kind))
		# .hint: a brass-edged slip (padding 11u 16u, radius 0 6u 6u 0, inset 2u brass bar)
		K.gap(v, 14)
		v.add_child(K.slip(G.t("elements.ui.hint"), G.t("elements.combo." + q.id + ".hint") if G.has_text("elements.combo." + q.id + ".hint") else ""))
	var c := count(state)
	K.gap(v, 18)
	U.label(v, G.t("elements.ui.found", {"n": c.n, "of": c.of}), "display", 12.0, T.INK3, 600, 0.16, false, 1.5)
