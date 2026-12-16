extends RefCounted
## One jar per active apprenticeship. Keep facts (which animals, not
## coordinates or node ids) on the existing quest so a save during any
## catch, conversation or detour can rebuild the garden and its clues.
const GARDEN := preload("res://systems/story/client/gecko_garden.gd")
const STEP := "c_e1_geckos"
const JAR := "glassJar"
const NS := "story.ep1.jar."
const TOTAL := 5
const PIN := 3
const PROMPTS := ["ask", "again", "mark", "erase"]
const HUSH := 0.53

var B
var props
var book := {}
var _pick := -1
var _asked := false
var _wait := PackedFloat32Array()
var _coach := ""
var _count := -1
var _left_table := false
var _near := false
var _next_scan := 0.0
var _guide: Array = []
var _answer := ""
var _answer_t := 0.0


static func _integer(v, limit: int) -> int:
	return clampi(int(v), 0, limit) if v is float or v is int else 0


static func index(kind) -> int:
	if not kind is String:
		return -1
	for i in TOTAL:
		if GARDEN.HOMES[i][0] == kind:
			return i
	return -1


static func clean(v) -> Dictionary:
	var raw: Dictionary = v if v is Dictionary else {}
	var got: Array = []
	if raw.get("caught") is Array:
		for k in raw.caught:
			if index(k) >= 0 and not got.has(k):
				got.append(k)
	var runs := {}
	var saved: Dictionary = raw.darts if raw.get("darts") is Dictionary else {}
	for row in GARDEN.HOMES:
		runs[row[0]] = _integer(saved.get(row[0]), 5)
	var level := _integer(raw.get("read"), PIN)
	var hint = raw.get("hint")
	if level == 0 or index(hint) < 0 or got.has(hint):
		hint = ""
		level = 0
	return {"caught": got, "darts": runs, "hint": hint, "read": level,
		"boardOpen": is_same(raw.get("boardOpen"), true) or got.has(GARDEN.BOARD),
		"firstDart": is_same(raw.get("firstDart"), true), "reminded": is_same(raw.get("reminded"), true)}


func _init(stage) -> void:
	B = stage
	props = B.props


func _save() -> void:
	# Respect --nosave. No separate file or cloud request.
	B.S.save()
	var q = G.sys("quests")
	if q:
		q.refresh()


func _amount() -> int:
	return book.caught.size()


func _point(i: int):
	if not props.gecko_free(i):
		return null
	var g: Dictionary = props.geckos[i]
	var p = B.P()
	if p == null or (g.kind == GARDEN.WALL and p.pos.z < g.home.z):
		return null # no reaching through the house
	if g.kind == GARDEN.BOARD and is_instance_valid(props.plank) and props.plank.held:
		return null
	return props.gecko_pos(i)


func _choose(i: int) -> void:
	_pick = i


func _teacher():
	if not _left_table or book.read == PIN or _amount() == TOTAL:
		return null
	return B.place("c_e1_tableFran")


func _ask_teacher() -> void:
	_asked = true


func targets() -> Array:
	if book.read == PIN:
		var i := index(book.hint)
		if i >= 0 and props.geckos[i].free:
			if _guide.is_empty():
				_guide.resize(1)
			_guide[0] = props.gecko_pos(i) + Vector3.UP * 0.48
			return _guide
	_guide.clear()
	return _guide


func _next() -> String:
	# Only pick once, at the first request. Moving, saving and looking up
	# a second clue must not silently switch to a different animal.
	if book.hint != "":
		return book.hint
	var best := INF
	var name := ""
	var p = B.P()
	for g in props.geckos:
		if g.free:
			var d: float = p.pos.distance_to(g.home) if p else 0.0
			if g.kind == GARDEN.BOARD and _amount() >= 2:
				d *= 0.50
			if d < best:
				best = d
				name = g.kind
	return name


func _text() -> String:
	if book.read == 0:
		return G.t(NS + "first")
	var spot: String = book.hint
	if spot == GARDEN.BOARD and book.boardOpen:
		spot = "grass"
	if spot == GARDEN.TREE and props.geckos[index(spot)].low:
		spot = "stump"
	var words: String = G.t(NS + spot + str(mini(2, book.read)))
	return B.S.fill(words)


func note() -> Dictionary:
	if _amount() == TOTAL:
		return {}
	return {"count": _amount(), "label": G.t(NS + PROMPTS[book.read]),
		"clue": _text(), "page": G.t(NS + "count", {"n": _amount()}),
		"seal": G.t(NS + ("guiding" if book.read == PIN else "optional"))}


func ask() -> void:
	if _amount() == TOTAL:
		return
	if book.read == PIN:
		book.hint = ""
		book.read = 0
	else:
		book.hint = _next()
		book.read += 1
	_answer = _text()
	_answer_t = 6.2 if book.read > 0 else 0.0
	_save()
	_refresh(0.0)


func _label() -> String:
	var p = B.P()
	var c = G.sys("craft")
	if p and p.on_broom and _near:
		return "land"
	var i := index(GARDEN.BOARD)
	if p and props.geckos[i].free and p.pos.distance_to(props.geckos[i].home) < 6.5:
		if book.boardOpen:
			if is_instance_valid(props.plank) and props.plank.held:
				return "setDown"
			return "aside"
		if c and c.mode == "aim":
			return "lift" if c.aimed == props.plank else "knot"
		if c and c.mode == "hold":
			return "move"
		return "thread"
	if _answer_t > 0.0:
		return _answer
	if book.read == PIN:
		return "guiding"
	var inp = G.sys("input")
	return "touch" if inp and inp.touch else "look"


func _refresh(dt: float) -> void:
	_answer_t -= dt
	_next_scan -= dt
	if _next_scan <= 0.0:
		_next_scan = 0.18
		_near = false
		var p = B.P()
		if p and p.on_broom:
			for g in props.geckos:
				if g.free and p.pos.distance_squared_to(g.node.global_position) < 30.25:
					_near = true
					break
	var label := _label()
	var n := _amount()
	if _coach == label and n == _count:
		return
	_coach = label
	_count = n
	var line: String = label if label == _answer else B.S.fill(G.t(NS + label))
	B.task_card("story.ep1.task.geckos", n, TOTAL, line)


func _start() -> void:
	var v: Dictionary = B.S.vars()
	var resume := v.get(JAR) is Dictionary
	book = clean(v.get(JAR))
	v[JAR] = book
	props.geckos_reset(book)
	props.breakfast.take()
	_wait.resize(TOTAL)
	_wait.fill(0.0)
	for i in TOTAL:
		B.hot(_point.bind(i), "story.prompt.c_e1_gecko", _choose.bind(i), 1.4)
	B.hot(_teacher, "story.prompt.c_e1_research", _ask_teacher, 2.0)
	if not resume:
		B.frame_exit(props.gecko_pos(index(GARDEN.TREE)), -0.02)
	book.boardOpen = props.garden.opened or book.boardOpen
	_save()
	_refresh(0.0)


func _catch(i: int) -> String:
	props.gecko_catch(i)
	var kind: String = props.geckos[i].kind
	book.caught.append(kind)
	if kind == book.hint:
		book.hint = ""
		book.read = 0
		_answer_t = 0.0
	_save()
	return "c_e1_gecko%d" % _amount()


func _disturb(dt: float, p) -> String:
	var rush: bool = B.hurrying()
	var magic: bool = B._clock - B._trail.cast_t < 0.06 and B._trail.has("cast_at")
	for i in TOTAL:
		if not props.gecko_free(i):
			continue
		var point: Vector3 = props.gecko_pos(i)
		var dist: float = p.pos.distance_to(point)
		var cast_at: bool = magic and B._trail.cast_at.distance_to(point) < 6.0
		if dist >= 4.0 or not (rush or cast_at):
			_wait[i] = maxf(0.0, _wait[i] - dt)
			continue
		# A flight overhead is one fright, even at 120 Hz. Another
		# approach counts only after half a second of calm.
		var ready := _wait[i] <= 0.0
		_wait[i] = HUSH
		if not ready or not props.gecko_dart(i):
			continue
		var g: Dictionary = props.geckos[i]
		book.darts[g.kind] = g.darts
		if not book.firstDart:
			book.firstDart = true
			return "c_e1_geckoDart1"
		if g.darts >= 3 and not book.reminded:
			book.reminded = true
			return "c_e1_geckoHint"
	return ""


func play(ok: Callable) -> bool:
	_start()
	var table: Vector3 = B.place("c_e1_table")
	while _amount() < TOTAL:
		var dt: float = await B.stepped
		if dt < 0.0 or not ok.call():
			return false
		var p = B.P()
		if not p or G.mode != "play":
			continue
		if not _left_table and p.pos.distance_to(table) > 3.2:
			_left_table = true
		if props.garden.opened and not book.boardOpen:
			book.boardOpen = true
			_answer_t = 0.0
			_save()
		var line := ""
		if _asked:
			_asked = false
			ask()
		elif _pick != -1:
			var i := _pick
			_pick = -1
			if props.gecko_free(i):
				line = _catch(i)
		else:
			line = _disturb(dt, p)
		_refresh(dt)
		if not line.is_empty():
			await B.say(line)
			if not ok.call():
				return false
	return true
