extends "res://systems/byways/objective.gd"
## fish — bring up what hangs on the line in the mist: {mark (marks/angle.gd), catch: [{what, say, pull, beat, secs}, …]}. One
## after the other; what is up stays up, whoever stops may go on later.

func _piece():
	return B.marks.piece(str(d.mark), "angle")


func enter(_restore: bool) -> void:
	B.marks.need(str(d.mark))


func tick(_dt: float, near: bool) -> int:
	var p = _piece() if near else null
	if p == null:
		return 0
	if p.rows.is_empty():
		p.rows = d.catch
		p.landed = int(st.get("got", 0))
		p.lost = 0
	p.ease = slack()
	if p.lost > 0:
		p.lost = 0
		miss()
	if p.landed > int(st.get("got", 0)):
		store("got", p.landed)
	return 1 if p.landed >= d.catch.size() and p.state == "" else 0


func exit(_how: String) -> void:
	var p = _piece()
	if p:
		p.rows = []


func progress() -> String:
	return count_text(int(st.get("got", 0)), d.catch.size()) if d.catch.size() > 1 else ""


func targets() -> Array:
	return [Places.at(B.marks.defs[str(d.mark)].at)]


func live() -> bool:
	var p = _piece()
	return p != null and p.state != ""
