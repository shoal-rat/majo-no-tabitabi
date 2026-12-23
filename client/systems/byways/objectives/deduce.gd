extends "res://systems/byways/objective.gd"
## deduce — the thinking board (ui/screens/board.gd) with a byway's own cards: {board, at | npc, prompt = "think", cards:
## [card, …], slots: [{id, card} | {id, any: [card, …]}], var}. A slot with `any` takes each of those: what she concludes
## stands, right or not, and goes into `var` (the last slot's card). Words: story.board.<board>.title/.<slot>/.<slot>.hint,
## story.clue.<card>.title/.text; doubt lines byways.dlg.<board>_doubt.

var pins := Pinboard.new()
var _page                      # the board, while it is open


func enter(_restore: bool) -> void:
	pins.o = self
	if not (st.get("placed") is Dictionary):
		st["placed"] = {}
	var at = place("at") + Vector3(0, float(d.get("lift", 0.8)), 0) if d.has("at") else _npc
	hot(at, str(d.get("prompt", "think")), think, {"radius": num("r", 3.0)})


func _npc(_o):
	var p = B.people.pos_of(str(d.npc))
	return p + Vector3(0, 0.9, 0) if p is Vector3 else null


func think() -> void:
	var S = G.sys("story")
	if S == null or S.get("layer") == null or _page or over:
		return
	_page = S.layer.kit.board._page()
	if _page == null:
		return
	B.talking = true
	await _page.show_board(str(d.board), pins)
	B.talking = false
	_page = null
	if not over and not run.closed and solved():
		run.settle(self)


func solved() -> bool:
	return (st.placed as Dictionary).size() >= (d.slots as Array).size()


func set_card(slot: String, card: String) -> bool:
	for s in d.slots:
		if str(s.id) != slot:
			continue
		if (s.any as Array).has(card) if s.has("any") else str(s.card) == card:
			st.placed[slot] = card
			if s.has("any"):
				give(card)
			B.sfx("paper", {"vol": 0.6})
			B.dirty()
			return true
	miss()
	return false


class Pinboard:
	extends RefCounted
	## what the page asks of its owner (systems/story/kit/board.gd speaks the same)
	var o

	func def(_board: String) -> Dictionary:
		return {"slots": o.d.slots}

	func cards() -> Array:
		return o.d.cards

	func placed(_board: String) -> Dictionary:
		return o.st.placed

	func solved(_board: String) -> bool:
		return o.solved()

	func place(_board: String, slot: String, card: String) -> bool:
		return o.set_card(slot, card)

	func doubt(board: String, _slot: String) -> String:
		var k := "byways.dlg.%s_doubt" % board
		return k if G.has_text(k) else ""


func targets() -> Array:
	if d.has("npc"):
		var p = B.people.pos_of(str(d.npc))
		return [p] if p is Vector3 else []
	return [place("at")]


func exit(_how: String) -> void:
	over = true
	if _page:
		_page.drop()
	pins.o = null


func progress() -> String:
	return count_text((st.placed as Dictionary).size(), (d.slots as Array).size())
