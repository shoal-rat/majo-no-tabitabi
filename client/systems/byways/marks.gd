extends RefCounted
## marks — what a byway leaves behind for good (data/byways/marks.json: id → {at: place, pieces: [{k, …}]}): lamps that
## burn every night, mills that turn, a cloud that stays, a footbridge, a letterbox. The save keeps only id → {n, t, v}
## (how many, since when, which variant); the pieces (marks/<k>.gd) are built when she comes within 160 m and let go
## beyond 190. put(id, n, v) · drop(id) · piece(id, k) → the live piece, null while far away.
## A row with `when` is dressing instead: a giver's table, a stage of their story, there as long as the condition holds
## (it neither comes nor goes before her eyes). `more`: metres added to the 160 (mist over a whole wood).

const Places := preload("res://systems/byways/places.gd")
const Cond := preload("res://systems/byways/cond.gd")
const DIR := "res://systems/byways/marks/"
const KINDS := ["prop", "lamps", "mills", "cloud", "stones", "stall", "letterbox", "garden", "footbridge", "flock", "mist"]
const NEAR := 160.0
const FAR := 190.0

var B
var defs: Dictionary = {}
var live: Dictionary = {}      # id → [pieces]
var _root: Node3D
var _t := 0.0
var _last := Vector3.INF       # where she was at the last look round: a jump (a loaded journey, a waking) builds at once


func _init(byways, root: Node3D) -> void:
	B = byways
	_root = root
	defs = G.data("byways/marks", {})


## The saved row of a mark, null when it was never made.
func rec(id: String):
	var r = B.bstate().marks.get(id)
	return r if r is Dictionary else null


func put(id: String, n = 1, v := "") -> void:
	if not defs.has(id):
		push_warning("[byways] unknown mark " + id)
		return
	B.bstate().marks[id] = {"n": int(n) if n is float or n is int else 1, "t": B.clock(), "v": v}
	_clear(id)
	_t = 0.0
	G.emit("byway:mark", {"id": id})


func drop(id: String) -> void:
	B.bstate().marks.erase(id)
	_clear(id)


func reset() -> void:
	for id in live.keys():
		_clear(id)
	_t = 0.0
	_last = Vector3.INF


func piece(id: String, k: String):
	for p in live.get(id, []):
		if p.d.k == k:
			return p
	return null


func update(dt: float) -> void:
	var P = G.sys("player")
	if P == null:
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		var jumped := _last == Vector3.INF or _last.distance_to(P.pos) > 40.0
		_last = P.pos
		for id in defs:
			var at := Places.at(defs[id].at)
			if at == Vector3.INF:
				continue
			var d := Places.flat(at, P.pos) - float(defs[id].get("more", 0.0))
			var on := _on(id)
			if live.has(id):
				if d > FAR or (not on and (d > 60.0 or not B.people._watched(at))):
					_clear(id)
			elif on and d < NEAR and (rec(id) != null or d > 45.0 or jumped or not B.people._watched(at)):
				_build(id)
	for id in live:
		for p in live[id]:
			p.tick(dt)


## Is it there at all: made by an end, or its condition holds.
func _on(id: String) -> bool:
	return Cond.test(defs[id].when) if defs[id].has("when") else rec(id) != null


func _build(id: String) -> void:
	var out: Array = []
	var r = rec(id)
	if r == null:
		r = {"n": 1, "v": ""}
	for row in defs[id].get("pieces", []):
		if row.has("v") and str(row.v) != str(r.get("v", "")):
			continue
		var p = load(DIR + str(row.k) + ".gd").new()
		p.setup(B, id, row, r, _root)
		out.append(p)
		p.build()
	live[id] = out


func _clear(id: String) -> void:
	for p in live.get(id, []):
		p.free_all()
	live.erase(id)


func dispose() -> void:
	reset()
