extends Node
## travel_notes — the nine wayside travel notes (web src/gameplay/travel-notes.js; data data/gen/waysides.json
## WAYSIDES; words gameplay.travelNotes.<id>.{title, text, action}). Optional discoveries along the stretches the anime
## leaves off screen (the mill, the folds, the carts, the standing stones, the reed bank, the lookout, the pass): a map
## mark records where she has actually been (save.state.discovered["journey_<id>"], within 32 m), the journal records
## what she did there (flag journey_<id>, set by the wayside's interact prompt). Neither advances the story.
##   westFold  her rest there heals her every time (the prompt stays)
##   reedBank  the cranes rise off the reeds (G.sys("life").spawn("cranes", x, z, true) when the life system has it)
##   mill      also recorded by a wind spell aimed at the sails from close by (d < 28, aimed, |dy − 5| < 13)
## The set pieces themselves are world builders (web world/builders/journey-waysides.js), not this system.
##
##   var TN = G.sys("travel_notes")
##   TN.markers() → map pins (story's map provider) · TN.journal() → lore entries · TN.record(id) · TN.points

var points: Array = []          # {id, x, z, angle, radius, pos}
var by_id: Dictionary = {}
var _handles: Array = []
var ready_ok := false


func setup() -> void:
	var d = G.data("waysides", {})
	var rows: Array = d.get("WAYSIDES", []) if d is Dictionary else []
	var W = G.sys("world")
	for site in rows:
		var id := str(site.id)
		var off := 3.75 if id == "mill" else (2.35 if id.ends_with("Cart") else 0.0)
		var a := float(site.get("angle", 0.0))
		var x := float(site.x) + sin(a) * off
		var z := float(site.z) + cos(a) * off
		var p := {"id": id, "x": float(site.x), "z": float(site.z), "angle": a, "radius": float(site.get("radius", 5)),
			"pos": Vector3(x, W.height_at(x, z) if W else 0.0, z)}
		points.append(p)
		by_id[id] = p
	var I = G.sys("interact")
	if I:
		for p in points:
			var id: String = p.id
			_handles.append(I.add({"pos": p.pos, "radius": 4.5 if id == "mill" else 4.0, "priority": -1,
				"enabled": _enabled.bind(id),
				"prompt": func(): return _text(id, "action"),
				"on_interact": func(): record(id)}))
	G.on("spell:cast", _on_cast)
	ready_ok = true


static func key(id: String) -> String:
	return "journey_" + id


func _text(id: String, field: String) -> String:
	return G.t("gameplay.travelNotes." + id + "." + field)


func _state() -> Dictionary:
	var sv = G.sys("save")
	return sv.state if sv and sv.state is Dictionary else {}


func _flags() -> Dictionary:
	var st := _state()
	if st.is_empty():
		return {}
	if not (st.get("flags") is Dictionary):
		st["flags"] = {}
	return st.flags


func _discovered() -> Dictionary:
	var st := _state()
	if st.is_empty():
		return {}
	if not (st.get("discovered") is Dictionary):
		st["discovered"] = {}
	return st.discovered


func _enabled(id: String) -> bool:
	if _state().is_empty():
		return false
	return id == "westFold" or not _flags().get(key(id), false)


## Note the wayside in the journal (first time) — westFold heals her every time, reedBank sends the cranes up.
func record(id: String) -> bool:
	var p = by_id.get(id)
	var st := _state()
	if p == null or st.is_empty():
		return false
	var flags := _flags()
	var first: bool = not flags.get(key(id), false)
	if not first and id != "westFold":
		return false
	flags[key(id)] = true
	if id == "westFold":
		var P = G.sys("player")
		if P:
			P.hp = P.max_hp
	if id == "reedBank":
		var L = G.sys("life")
		if L and L.has_method("spawn"):
			L.spawn("cranes", float(p.x), float(p.z), true)
	var ui = G.sys("ui")
	if ui:
		ui.toast(_text(id, "text"), {"icon": "journal", "dur": 5})
	if first:
		var sv = G.sys("save")
		if sv and sv.started and not sv.disabled:
			sv.write(true)
	return true


func _on_cast(ev) -> void:
	if not (ev is Dictionary) or ev.get("failed", false) or str(ev.get("spell", "")) != "wind":
		return
	var c = ev.get("caster")
	if not ((c is String and c == "player") or (c != null and not (c is String) and is_same(c, G.sys("player")))):
		return
	if not (ev.get("pos") is Vector3) or not (ev.get("dir") is Vector3) or not by_id.has("mill"):
		return
	var pos: Vector3 = ev.pos
	var dir: Vector3 = ev.dir
	var mill: Dictionary = by_id.mill
	var x: float = mill.x - pos.x
	var z: float = mill.z - pos.z
	var d := sqrt(x * x + z * z)
	var aim := dir.x * x + dir.z * z
	if d < 28.0 and aim > d * 0.83 and absf(pos.y - (mill.pos as Vector3).y - 5.0) < 13.0:
		record("mill")


func _process(_dt: float) -> void:
	if not ready_ok:
		return
	var sv = G.sys("save")
	var P = G.sys("player")
	if sv == null or not sv.started or G.mode != "play" or P == null or _state().is_empty():
		return
	var p: Vector3 = P.pos
	for site in points:
		if absf(p.x - site.x) < 32.0 and Vector2(p.x - site.x, p.z - site.z).length() < 32.0 and p.y - (site.pos as Vector3).y < 49.0:
			var dk := key(site.id)
			var disc := _discovered()
			if not disc.get(dk, false):
				disc[dk] = true
				var Q = G.sys("quests")
				if Q:
					Q.markers_dirty = true


func markers() -> Array:
	var out: Array = []
	var disc := _discovered()
	var errands = G.sys("errands")
	if errands and errands.ferry and errands.ferry.stage() != "":
		var at: Vector3 = errands.ferry.home
		out.append({"x": at.x, "z": at.z, "label": G.t("client.ferry.map"), "kind": "place", "icon": "journal", "color": "#c67d40"})
	for p in points:
		if disc.get(key(p.id), false):
			out.append({"x": p.x, "z": p.z, "label": _text(p.id, "title"), "kind": "place", "icon": "journal", "color": "#87966d"})
	return out


func journal() -> Array:
	var out: Array = []
	var flags := _flags()
	var errands = G.sys("errands")
	if errands and errands.ferry and errands.ferry.done:
		out.append({"id": "journey_ferry", "title": G.t("client.ferry.entry"),
			"text": G.t("client.book." + errands.ferry.stage())})
	for p in points:
		if flags.get(key(p.id), false):
			out.append({"id": key(p.id), "title": _text(p.id, "title"), "text": _text(p.id, "text")})
	return out
