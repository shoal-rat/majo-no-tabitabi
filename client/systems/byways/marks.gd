extends RefCounted
## marks — what a byway leaves behind for good (data/byways/marks.json: id → {at: place, pieces: [{k, …}]}): lamps that
## burn every night, mills that turn, a cloud that stays, a footbridge, a letterbox. The save keeps only id → {n, t, v}
## (how many, since when, which variant); the pieces (marks/<k>.gd) are built when she comes within 160 m and let go
## beyond 190. put(id, n, v) · drop(id) · piece(id, k) → the live piece, null while far away.
## A row with `when` is dressing instead: a giver's table, a stage of their story, there as long as the condition holds
## (it neither comes nor goes before her eyes). `grass`: [[place, r], …] kept short round it. `more`: metres added to the 160 (mist over a whole wood).

const Places := preload("res://systems/byways/places.gd")
const Cond := preload("res://systems/byways/cond.gd")
const Timber := preload("res://systems/byways/timber.gd")
const DIR := "res://systems/byways/marks/"
const KINDS := ["prop", "lamps", "mills", "cloud", "stones", "stall", "letterbox", "garden", "footbridge", "flock", "mist", "pool", "nest", "boat", "stags", "comb", "beacon", "angle", "choir", "mirror", "shade", "dog",
	"board"]
const CAP := {"mobile": 40, "low": 40, "med": 80, "high": 160}
const NEAR := 160.0
const FAR := 190.0

var B
var defs: Dictionary = {}
var live: Dictionary = {}      # id → [pieces]
var _held: Dictionary = {}     # id → s it has waited for her to look away
var _guess: Dictionary = {}    # id → where a height was asked before there was a roof (a lamp seen from afar): put up again then
var held := false              # nothing new is built until the screen is dark (byways.rest)
var _root: Node3D
var _t := 0.0
var _last := Vector3.INF       # where she was at the last look round: a jump (a loaded journey, a waking) builds at once
var _fresh := 0.0              # s after a jump or a load: the things of the place are put up at once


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
	var P = G.sys("player")
	var at := Places.at(defs[id].at)
	if P and not held and at != Vector3.INF and Places.flat(at, P.pos) < NEAR:
		_build(id)   # in the same frame: what it takes the place of is gone at the end of it
	G.emit("byway:mark", {"id": id})


## The screen is dark: what waited for it is built now.
func wake() -> void:
	held = false
	_t = 0.0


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
		if _last == Vector3.INF or _last.distance_to(P.pos) > 40.0:
			_fresh = 2.0
		_last = P.pos
		_fresh -= 0.5
		for id in defs:
			var at := Places.at(defs[id].at)
			if at == Vector3.INF:
				continue
			var d := Places.flat(at, P.pos) - float(defs[id].get("more", 0.0))
			var on := _on(id)
			if live.has(id):
				if d > FAR or (not on and (d > 60.0 or not B.people._watched(at))):
					_clear(id)
				elif _guess.has(id) and Places.sure(_guess[id]):
					_clear(id)
					_build(id)
			elif on and not held and d < NEAR and (rec(id) != null or d > 45.0 or _fresh > 0.0 or _unseen(id, at)):
				_build(id)
	for id in live:
		for p in live[id]:
			p.tick(dt)


## Not before her eyes, unless she has been looking for as long as people are patient.
func _unseen(id: String, at: Vector3) -> bool:
	if not B.people._watched(at):
		return true
	_held[id] = float(_held.get(id, 0.0)) + 0.5
	return _held[id] > B.people.PATIENCE


## Something is about to be used there: it stands now, whoever looks.
func need(id: String) -> void:
	if defs.has(id) and not live.has(id) and _on(id):
		_build(id)


## Is it there at all: made by an end, or its condition holds.
func _on(id: String) -> bool:
	return Cond.test(defs[id].when) if defs[id].has("when") else rec(id) != null


func _build(id: String) -> void:
	var out: Array = []
	var n := 0
	for k in live:
		n += live[k].size()
	if n + defs[id].get("pieces", []).size() > int(CAP.get(str(G.quality.get("name", "high")), 80)):
		return
	_mow(id, true)
	_held.erase(id)
	_timber(id, false)
	Places.unsure = null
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
	if Places.unsure != null:
		_guess[id] = Places.unsure


func _clear(id: String) -> void:
	if live.has(id):
		_mow(id, false)
		_timber(id, true)
	for p in live.get(id, []):
		p.free_all()
	live.erase(id)
	_guess.erase(id)


## Is there a mark standing round p?
func stands(p: Vector3) -> bool:
	for id in live:
		if Places.flat(Places.at(defs[id].at), p) < Timber.REACH:
			return true
	return false


## The timber of a run that lies on this mark.
func _timber(id: String, on: bool) -> void:
	for r in B.runs.values():
		if r.things.size():
			Timber.hold(r.things, Places.at(defs[id].at), on)


func _mow(id: String, on: bool) -> void:
	var W = G.sys("world")
	if W == null or not W.has_method("set_grass_zone"):
		return
	var i := 0
	for g in defs[id].get("grass", []):
		var at := Places.at(g[0]) if on else Vector3.INF
		W.set_grass_zone("byways_%s_%d" % [id, i], {"kind": "paved", "x": at.x, "z": at.z, "r": float(g[1]), "band": [-0.8, 1.4], "inside": 0.25} if at.is_finite() else null)
		i += 1


func dispose() -> void:
	reset()
