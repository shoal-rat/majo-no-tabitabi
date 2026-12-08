extends "res://tools/trailer/shot.gd"
## b13b · bar 13 beat 3 · thinking it through at night (quest `mages`, step `c_e2_think`, a `deduce` step at the desk
## c_e2_desk in her inn room, night). The client's deduction board is the K3 thinking board: a journal page over the
## world, her clue cards on the right, the board's questions on the left; there is no board on a wall and no card in
## flight. Closest honest take: a fast push-in on her at the desk by night, then {interact} opens the board page and
## she sets the right card under the first question (it stays, gold-edged; the keys as a player presses them).

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const OPEN_T := 0.55
var desk := Vector3.ZERO
var her := Vector3.ZERO
var pg
var _want := ""
var _next := -99.0
var _done := false


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "22.5", "god": "1"}


func setup(R) -> void:
	await R.story("mages", "c_e2_think")
	R.weather({"cover": 0.4, "rain": 0.0})
	desk = lib.anchor(R, "c_e2_desk")
	await R.place(Vector3(desk.x + 0.6, desk.y + 0.05, desk.z + 1.0), atan2(-0.6, -1.0))
	her = R.P.pos
	var I = G.sys("interact")
	var hot: bool = await R.until(func(): return I.current != null, 4.0)
	R.note("desk %s, she %s, offered %s" % [desk, her, hot])


func _page(R):
	return R.ui.screens.get("board") if R.ui.get("screens") is Dictionary else null


func drive(R, t: float) -> void:
	if absf(t - OPEN_T) < 0.5 / 60.0:
		R.tap("interact")
	pg = _page(R)
	if pg == null or not pg.is_open or _done or t < OPEN_T + 0.55:
		return
	if _want == "":
		var row: Dictionary = pg._slots[pg.cur_slot] if pg._slots.size() else {}
		_want = str(row.get("card", ""))
		R.note("page open: slot %d wants %s, cards %s" % [pg.cur_slot, _want, str(pg._cards)])
		_next = t
	if t < _next:
		return
	_next = t + 0.12
	if pg._cards.size() and str(pg._cards[pg.cur_card]) != _want:
		R.ui.input.press("ArrowRight")
	else:
		R.ui.input.press("Enter")
		_done = true
		R.note("set %s at t=%.2f" % [_want, t])


func camera(_R, t: float):
	var u := along(t, -handles - preroll, OPEN_T + 0.4, "inOut")
	var fwd := Vector3(desk.x - her.x, 0, desk.z - her.z).normalized()
	var side := fwd.cross(Vector3.UP)
	var a := her - fwd * 4.2 + side * 1.4 + Vector3(0, 1.9, 0)
	var b := her - fwd * 1.3 + side * 0.5 + Vector3(0, 1.5, 0)
	var look := desk.lerp(her, 0.3) + Vector3(0, 0.95, 0)
	return view(a.lerp(b, u), look, lerpf(55.0, 44.0, u))
