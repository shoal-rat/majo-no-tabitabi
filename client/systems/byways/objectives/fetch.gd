extends "res://systems/byways/objective.gd"
## fetch — throw a stick and have it brought back: {mark (marks/dog.gd), n = 3}. The dog does the rest.

var _was := -1


func enter(_restore: bool) -> void:
	B.marks.need(str(d.mark))


func _dog():
	return B.marks.piece(str(d.mark), "dog")


func tick(_dt: float, near: bool) -> int:
	var g = _dog() if near else null
	if g == null:
		return 0
	g.plays = true
	if _was < 0 or g.brought < _was:
		_was = g.brought
	elif g.brought > _was:
		store("got", int(st.get("got", 0)) + g.brought - _was)
		_was = g.brought
	return 1 if int(st.get("got", 0)) >= int(num("n", 3.0)) else 0


func exit(_how: String) -> void:
	var g = _dog()
	if g:
		g.plays = false


func targets() -> Array:
	return [Places.at(B.marks.defs[str(d.mark)].at)]


func progress() -> String:
	return count_text(int(st.get("got", 0)), int(num("n", 3.0)))
