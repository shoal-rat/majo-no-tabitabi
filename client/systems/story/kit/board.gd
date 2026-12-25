extends Node
## board — K3 thinking board (EXPANSION §3 K3; docs/systems/story.md §kit K3), a child of the kit: clue cards she earns
## and boards that ask her to set the right card under each question. Boards: data/story/<ch>/boards.json
## {<board>: {slots: [{id, card, doubt?: dlg}], doubt?: dlg, done?: dlg}}. The page: ui/screens/board.gd.
##   B.give(card) · B.has(card) · B.cards() → [card] (earned order) · await B.open(board) → solved
##   B.place(board, slot, card) → ok · B.solved(board) · B.progress(board) → [right, slots] | null · B.notes()
## A `deduce` step: its board opens from a hotspot at `anchor` (prompt `prompt` | story.kit.board.open); the cards the
## board needs that she lacks are given when the step begins (fail-forward: a missed clue never blocks the story).
## A wrong card: the slot's (or board's) doubt line, a miss (why "wrong"); every slot right: board:solved, the step done
## after the board's `done` line. Save: state.story.kit.clues {card: 1}, .boards {<board>: {placed: {slot: card}, solved: 1}}.
## Events clue:earned {card} · board:placed {board, slot, card, ok} · board:solved {board}.

const PAGE := "res://ui/screens/board.gd"

var S
var kit
var _spot = null          # the deduce step's hotspot (interact handle)
var _st = null
var _v = null
var _opening := false


func _init(story, k) -> void:
	S = story
	kit = k
	name = "board"


func start(_loaded: bool) -> void:
	# a page still open from the journey before (a scene's open, quit to the title, a load) is put away
	var ui = G.sys("ui")
	var scr = ui.screens.get("board") if ui and ui.get("screens") is Dictionary else null
	if scr and scr.is_open:
		scr.drop()
	end_step()


func _kit_state() -> Dictionary:
	var st: Dictionary = S.story_state()
	if not (st.get("kit") is Dictionary):
		st["kit"] = {}
	return st.kit


func _clues() -> Dictionary:
	var k := _kit_state()
	if not (k.get("clues") is Dictionary):
		k["clues"] = {}
	return k.clues


func _bstate(board: String) -> Dictionary:
	var k := _kit_state()
	if not (k.get("boards") is Dictionary):
		k["boards"] = {}
	if not (k.boards.get(board) is Dictionary):
		k.boards[board] = {"placed": {}}
	if not (k.boards[board].get("placed") is Dictionary):
		k.boards[board]["placed"] = {}
	return k.boards[board]


func def(board: String):
	var d = S.get("layer")._data("boards") if S and S.get("layer") else {}
	return d.get(board) if d is Dictionary and d.get(board) is Dictionary else null


# ---- cards ----------------------------------------------------------------------------------------------------------

func give(card: String) -> void:
	if card == "" or has(card):
		return
	_clues()[card] = _clues().size() + 1   # earned order
	G.emit("clue:earned", {"card": card})


func has(card: String) -> bool:
	return _clues().has(card)


func cards() -> Array:
	var c := _clues()
	var out: Array = c.keys()
	out.sort_custom(func(a, b): return int(c[a]) < int(c[b]))
	return out


## The cards a board needs that she has not earned (a deduce step gives them when it begins).
func give_needed(board: String) -> void:
	var d = def(board)
	if d == null:
		return
	for s in d.get("slots", []):
		if s is Dictionary:
			give(str(s.get("card", "")))


## Her clue cards as journal notes (lore), through layer.notes().
func notes() -> Array:
	var out: Array = []
	for c in cards():
		var tk := "story.clue.%s.title" % c
		if G.raw(tk) != null:
			out.append({"id": "clue_" + str(c), "title": G.t(tk), "text": G.t("story.clue.%s.text" % c)})
	return out


# ---- boards ---------------------------------------------------------------------------------------------------------

func solved(board: String) -> bool:
	var k := _kit_state()
	return k.get("boards") is Dictionary and k.boards.get(board) is Dictionary and int(k.boards[board].get("solved", 0)) == 1


func placed(board: String) -> Dictionary:
	return _bstate(board).placed


func progress(board: String):
	var d = def(board)
	if d == null:
		return null
	var slots: Array = d.get("slots", [])
	var n := 0
	var pl := placed(board)
	for s in slots:
		if s is Dictionary and str(pl.get(str(s.get("id", "")), "")) == str(s.get("card", "")):
			n += 1
	return [n, slots.size()] if slots.size() > 1 else null


## Set card under slot. Right: it stays; wrong: it does not, the doubt line, a miss. → right?
func place(board: String, slot: String, card: String) -> bool:
	var d = def(board)
	if d == null or not has(card):
		return false
	var row = null
	for s in d.get("slots", []):
		if s is Dictionary and str(s.get("id", "")) == slot:
			row = s
	if row == null:
		return false
	var ok := str(row.get("card", "")) == card
	if ok:
		placed(board)[slot] = card
	G.emit("board:placed", {"board": board, "slot": slot, "card": card, "ok": ok})
	if not ok and kit and _st != null and str(_st.get("board", "")) == board:
		kit.wrong_card(_st)
	if ok and not solved(board):
		var all_right := true
		for s in d.get("slots", []):
			if s is Dictionary and str(placed(board).get(str(s.get("id", "")), "")) != str(s.get("card", "")):
				all_right = false
		if all_right:
			_bstate(board)["solved"] = 1
			G.emit("board:solved", {"board": board})
	return ok


## The doubt line for a wrong card under slot (the slot's, else the board's): a dialogue id or "".
func doubt(board: String, slot: String) -> String:
	var d = def(board)
	if d == null:
		return ""
	for s in d.get("slots", []):
		if s is Dictionary and str(s.get("id", "")) == slot and str(s.get("doubt", "")) != "":
			return str(s.doubt)
	return str(d.get("doubt", ""))


## The page over the paused world; returns when it is closed: solved?
func open(board: String) -> bool:
	if def(board) == null:
		push_warning("[kit] unknown board " + board)
		return false
	var scr = _page()
	if scr == null:
		return solved(board)
	await scr.show_board(board, self)
	return solved(board)


func _page():
	var ui = G.sys("ui")
	if ui == null or not (ui.get("screens") is Dictionary) or not (ui.get("layers") is Dictionary):
		return null
	if ui.screens.has("board"):
		return ui.screens.board
	if not ui.layers.has("host") or not ResourceLoader.exists(PAGE):
		return null
	var s = load(PAGE).new()
	s.name = "board"
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.layers.host.add_child(s)
	ui.screens["board"] = s
	s.setup(ui)
	return s


# ---- the deduce step --------------------------------------------------------------------------------------------------

func begin_step(st: Dictionary, v: Dictionary) -> void:
	end_step()
	_st = st
	_v = v
	var a := str(st.get("anchor", ""))
	var I = G.sys("interact")
	if a == "" or I == null:
		return
	var at: Vector3 = S.anchor(a)
	if at == Vector3.INF:
		return
	var pk := str(st.get("prompt", ""))
	_spot = I.add({"pos": at, "radius": 2.6, "priority": 5,
		"prompt": func(): return G.t("story.prompt." + pk) if pk != "" else G.t("story.kit.board.open"),
		"enabled": func(): return G.mode == "play" and not S.busy and not _opening and not v.get("ok"),
		"on_interact": func(): _open_step()})


func end_step() -> void:
	if _spot != null:
		_spot.remove()
	_spot = null
	_st = null
	_v = null


func busy() -> bool:
	return _opening


func _open_step() -> void:
	if _st == null or _opening:
		return
	var st: Dictionary = _st
	_opening = true
	await S.beats.relight()
	var ok: bool = _st != null and is_same(_st, st) and await open(str(st.get("board", "")))
	_opening = false
	if ok and kit:
		kit.board_solved(st)
