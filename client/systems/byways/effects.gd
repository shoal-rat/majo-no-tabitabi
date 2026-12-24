extends RefCounted
## effects — what a byway does to the world when a node begins, ends or fails, and at its end: a list of rows, each with
## one or more of these fields (carried out in this order).
##   grant {dust, items: {id: n}, upgrade} · flag / unflag "name" · var {name: value | "+1" | "-1"} · seen "key"
##   world "mark" | {id, n? (number | variable), v? (variant | "bed_$color": the variable's value goes in)} (a lasting change, marks.gd) · unworld "mark"
##   stand "mark" (dressing whose condition has just come true is there at once, whoever looks)
##   npc {id, at?, face?} (moved while she is not looking) · rest h (game hours pass behind a dark screen)
##   rain {place, r, s} (a shower of its own) · cue {cover?, wind?, warmth?, s} (the sky for a while, never in a scene)
##   spawn {t, n, r, place, aggro?} · stock {shop, row} · rumour {place, r, id} (a circle on the map) · unrumour id
##   sfx {id, place?, vol?} or "id" · burst {id, place, scale?, color?} · toast / banner / note "text key"
##   say {dlg, npc?} (spoken as soon as she is free to listen)

const Places := preload("res://systems/byways/places.gd")


static func do(list, run = null) -> void:
	for row in (list if list is Array else ([list] if list is Dictionary else [])):
		if row is Dictionary:
			_row(row, run)


static func _row(e: Dictionary, run) -> void:
	var B = G.sys("byways")
	var sv = G.sys("save")
	var P = G.sys("player")
	if e.has("grant"):
		var w = G.sys("wilds")
		var at: Vector3 = Places.at(e.at, run) if e.has("at") else (P.pos if P else Vector3.ZERO)
		if w:
			w.grant(e.grant, at)
	if e.has("flag") and sv:
		sv.set_flag(str(e.flag), true)
	if e.has("unflag") and sv:
		sv.set_flag(str(e.unflag), false)
	if e.has("var") and run:
		for k in e["var"]:
			var v = e["var"][k]
			if v is String and (v.begins_with("+") or v.begins_with("-")) and v.substr(1).is_valid_float():
				run.vars[str(k)] = float(run.vars.get(str(k), 0.0)) + v.to_float()
			else:
				run.vars[str(k)] = v
	if e.has("seen"):
		B.bstate().seen[str(e.seen)] = 1
	if e.has("world"):
		var m: Dictionary = e.world if e.world is Dictionary else {"id": e.world}
		var n = m.get("n", 1)
		var v := str(m.get("v", ""))
		if v.contains("$") and run:
			v = v.get_slice("$", 0) + str(run.vars.get(v.get_slice("$", 1), ""))
		if run and B.marks.rec(str(m.id)) == null:
			B.rec(run.id).get_or_add("made", []).append(str(m.id))   # leave() takes it back
		B.marks.put(str(m.id), run.vars.get(n, 1) if n is String and run else n, v)
	if e.has("unworld"):
		B.marks.drop(str(e.unworld))
	if e.has("stand"):
		B.marks.need(str(e.stand))
	if e.has("npc"):
		B.people.move(str(e.npc.id), Places.at(e.npc.at, run) if e.npc.has("at") else Vector3.INF, float(e.npc.get("face", 0.0)))
	if e.has("rest"):
		B.rest(float(e.rest))
	if e.has("rain"):
		var el = G.sys("elements")
		var at := Places.at(e.rain, run)
		if el and at != Vector3.INF:
			el.add_rain(at.x, at.z, float(e.rain.get("r", 18.0)), float(e.rain.get("s", 30.0)))
	if e.has("cue"):
		B.sky_cue(e.cue, Places.at(e.cue, run))
	if e.has("spawn"):
		B.spawn(e.spawn, Places.at(e.spawn, run))
	if e.has("stock"):
		var col = G.sys("collect")
		var shop = col.get("shop") if col else null
		if shop and shop.has_method("add_stock"):
			shop.add_stock(str(e.stock.shop), e.stock.row)
	if e.has("rumour"):
		B.rumour(str(e.rumour.id), Places.at(e.rumour, run), float(e.rumour.get("r", 60.0)))
	if e.has("unrumour"):
		B.bstate().rumours.erase(str(e.unrumour))
	if e.has("sfx"):
		var s: Dictionary = e.sfx if e.sfx is Dictionary else {"id": e.sfx}
		var o := {"vol": float(s.get("vol", 0.7))}
		var at := Places.at(s, run)
		if at != Vector3.INF:
			o["pos"] = at
		B.sfx(str(s.id), o)
	if e.has("burst"):
		var at := Places.at(e.burst, run)
		if at != Vector3.INF:
			B.burst(str(e.burst.id), at, e.burst)
	for k in ["toast", "banner", "note"]:
		if e.has(k):
			B.call(k, str(e[k]), run)
	if e.has("say"):
		B.say_soon(str(e.say.dlg), str(e.say.get("npc", "")), run)
