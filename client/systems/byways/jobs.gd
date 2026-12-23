extends RefCounted
## jobs — the day work on the two boards (data/byways/jobs.json: byways with a `job` {board, ways: [way, …], shift?}). A job is a byway
## like any other (nodes, objectives, a page in the journal), only that a board gives it (marks/board.gd), that it is there again the
## next morning with the next of its ways, and that it pays by the day: FIRST for a way she has never done, AGAIN after that, whatever
## she kept on top (the variable `extra`), and never more than DAY_MAX from day work in one game day. A board has room for ROOM slips:
## of more jobs than that one stays away by turns. The variants of the ring courses (systems/trials/rings.gd) are paid out of the
## same purse.
##   jobs.day() · jobs.way(id) · jobs.open(id) · jobs.on_board(board) → [id] · jobs.wins(key) · jobs.pay(key, extra) → stardust
## Saved in state.byways.jobs: {day, dust, n: {"job:way": times}, won: {job: times she came first}}; made when the first one is paid.

const Cond := preload("res://systems/byways/cond.gd")
const FIRST := 40
const AGAIN := 10
const DAY_MAX := 60
const DAWN := 5.0              # the hour at which a new day's papers are up
const ROOM := 2                # slips on a board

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


## The way this job has today: the next one each morning, and in the long run each of them on each of the board's turns.
func way(id: String) -> String:
	var ways: Array = B.quests[id].job.ways
	return str(ways[posmod(day() + floori(day() / 3.0) + int(B.quests[id].job.get("shift", 0)), ways.size())])


## May she take it now? Once a day, when it is one of today's.
func open(id: String) -> bool:
	var r: Dictionary = B.rec(id)
	return not str(r.get("s", "")) in ["active", "aside"] and int(r.get("day", -1000)) != day() and on_board(str(B.quests[id].job.board)).has(id)


## Today's jobs of a board, whether they are still to be had or not: those the story allows, by turns when they are too many.
func on_board(board: String) -> Array:
	var all: Array = B.order.filter(func(id):
		var q: Dictionary = B.quests[id]
		return q.has("job") and str(q.job.board) == board and Cond.test(q.get("offer", {}).get("when", {})))
	return all if all.size() <= ROOM else range(ROOM).map(func(i): return all[posmod(day() + i, all.size())])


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
