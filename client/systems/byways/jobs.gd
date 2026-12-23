extends RefCounted
## jobs — the day work on the two boards (data/byways/jobs.json: byways with a `job` {board, ways: [way, …], paper: "text key"}). A job
## is a byway like any other (nodes, objectives, a page in the journal), only that a board gives it (marks/board.gd), that it is there again
## the next morning with the next of its ways, and that it pays by the day: FIRST for a way she has never done, AGAIN after that, whatever
## she kept on top (the variable `extra`), and never more than DAY_MAX from day work in one game day. The variants of the ring
## courses (systems/trials/rings.gd) are paid out of the same purse.
##   jobs.day() · jobs.way(id) · jobs.open(id) · jobs.on_board(board) → [id] · jobs.wins(key) · jobs.pay(key, extra) → stardust
## Saved in state.byways.jobs: {day, dust, n: {"job:way": times}, won: {job: times she came first}}; made when the first one is paid.

const Cond := preload("res://systems/byways/cond.gd")
const FIRST := 40
const AGAIN := 10
const DAY_MAX := 60
const DAWN := 5.0              # the hour at which a new day's papers are up

var B


func _init(byways) -> void:
	B = byways


func purse() -> Dictionary:
	var j = B.bstate().get("jobs")
	if not (j is Dictionary):
		j = {"day": -1, "dust": 0, "n": {}, "won": {}}
		B.bstate()["jobs"] = j
	for k in ["n", "won"]:
		if not (j.get(k) is Dictionary):
			j[k] = {}
	return j


## Which game day it is: it changes at dawn, and stays the same while the sun is held.
func day() -> int:
	return roundi((B.clock() / 60.0 - fposmod(B.hour() - DAWN, 24.0)) / 24.0)


## The way this job has today.
func way(id: String) -> String:
	var ways: Array = B.quests[id].job.ways
	return str(ways[posmod(day() + int(B.quests[id].job.get("shift", 0)), ways.size())])


## May she take it now? Once a day, and only what its `when` allows.
func open(id: String) -> bool:
	var r: Dictionary = B.rec(id)
	if str(r.get("s", "")) in ["active", "aside"] or int(r.get("day", -1000)) == day():
		return false
	return Cond.test(B.quests[id].get("offer", {}).get("when", {}))


func on_board(board: String) -> Array:
	return B.order.filter(func(id): return B.quests[id].has("job") and str(B.quests[id].job.board) == board)


func wins(key: String) -> int:
	return int(purse().won.get(key, 0))


## A piece of day work is done: what it pays, and it is paid. first: she came in first (the next time they fly faster). clear: false
## when it did not come off (a race lost): that pays AGAIN, and FIRST still waits for her.
func pay(key: String, extra := 0, first := false, clear := true) -> int:
	var p := purse()
	if int(p.get("day", -1)) != day():
		p["day"] = day()
		p["dust"] = 0
	var n := int(p.n.get(key, 0))
	if clear:
		p.n[key] = n + 1
	if first:
		var who := key.get_slice(":", 0)
		p.won[who] = int(p.won.get(who, 0)) + 1
	var dust := mini((FIRST if clear and n == 0 else AGAIN) + extra, DAY_MAX - int(p.dust))
	if dust > 0:
		p["dust"] = int(p.dust) + dust
		var P = G.sys("player")
		var w = G.sys("wilds")
		if w and P:
			w.grant({"dust": dust}, P.pos + Vector3(0, 0.6, 0))
	return maxi(0, dust)
