extends "res://systems/byways/objective.gd"
## talk — words with somebody, or alone over a thing: {npc | at, dlg (or {by: variable, value: dlg}), var?, prompt?, auto? (metres: they speak first when
## she comes this near), rest?}. The script's `result:` (else the number of the choice) goes into `var`; a result named
## in `again` ("not yet") leaves the talk open. The words may ask about the run: if "bw:lit>=4", do "bw:where=pier".

var _busy := false


func enter(_restore: bool) -> void:
	if not d.has("npc"):
		hot(place("at") + Vector3(0, float(d.get("lift", 0.7)), 0), str(d.get("prompt", "look")), func(): speak(), {"radius": num("r", 2.6)})


func tick(_dt: float, _near: bool) -> int:
	if d.has("auto") and not _busy and B.can_talk():
		var p := _where()
		if p != Vector3.INF and flat_to(p) < float(d.auto) and absf(here().y - p.y) < 6.0:
			B.talking = true
			_auto()
	return 0


func _auto() -> void:
	await speak()
	B.talking = false


func speak() -> void:
	if _busy or over:
		return
	_busy = true
	var dlg = d.dlg
	if dlg is Dictionary:
		dlg = dlg[str(run.vars.get(str(dlg.by), ""))]
	var res: Dictionary = await B.say(str(dlg), str(d.get("npc", "")), run)
	_busy = false
	if over or run.closed or res.get("aborted", false):
		return
	var r = res.get("result")
	if r != null and d.has("again") and str(r) == str(d.again):
		if str(r) == "rest":
			await B.rest(num("rest", 1.0))
		return
	give(r if r != null else float(res.get("choice", 0) if res.get("choice") != null else 0))
	run.settle(self)


## Words nobody waits for any more are let go.
func exit(how: String) -> void:
	if _busy and how != "done":
		B.hush()


func _where() -> Vector3:
	if not d.has("npc"):
		return place("at")
	var p = B.people.pos_of(str(d.npc))
	return p if p is Vector3 else Vector3.INF


func targets() -> Array:
	var p := _where()
	return [] if p == Vector3.INF or d.get("quiet", false) else [p]


func area() -> Dictionary:
	return {"p": _where(), "r": num("area", 30.0)} if d.get("quiet", false) and _where() != Vector3.INF else {}
