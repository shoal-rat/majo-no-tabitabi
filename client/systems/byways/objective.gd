extends RefCounted
## objective — the base of every objective kind (objectives/<kind>.gd). A run makes one per row of its node, calls
## enter(restore) once, tick(dt, near) while it is on, on_event(name, e) for game events, and exit(how) at the end.
## tick() → 0 going on · 1 done · -1 failed. What it builds goes under `root`, its hotspots through hot(): exit() frees
## both. `st` is its saved state (plain numbers, strings, arrays), restored before enter(true).
##
## Fail forward: miss(why) counts a try that went wrong; from the third the node's hint line is shown, from the fifth
## `slack()` rises to 1.6 and the kind widens its tolerance by it.

const Places := preload("res://systems/byways/places.gd")
const Props := preload("res://systems/byways/props.gd")
const HINT_AT := 3
const EASE_AT := 5
const EASE := 1.6

var B                      # the byways system
var run                    # the run it belongs to
var d: Dictionary          # its data row
var st: Dictionary         # its saved state
var index := 0
var over := false
var root: Node3D
var _hots: Array = []
var _at: Dictionary = {}       # place(): the ones that stay where they are
var guess = null               # a height was asked here before there was a roof: the run begins it once more then
var _mown := 0                 # mow(): how many patches


func setup(r, row: Dictionary, state: Dictionary, i: int) -> void:
	run = r
	B = r.B
	d = row
	st = state
	index = i


# ---- what a kind overrides -------------------------------------------------------------------------------------------

func enter(_restore: bool) -> void:
	pass


func tick(_dt: float, _near: bool) -> int:
	return 0


func on_event(_name: String, _e: Dictionary) -> void:
	pass


func exit(_how: String) -> void:
	pass


## Points worth a pin; empty when the player is meant to look for it.
func targets() -> Array:
	return []


## {p, r}: the ground to look over, drawn as a circle on the map.
func area() -> Dictionary:
	return {}


## What goes with her on the way: wherever that is she is near, however far the pins are and whichever byway she follows.
func along() -> Array:
	return []


## Short progress for the tracker ("2 / 3", "1:20"), "" for none.
func progress() -> String:
	return ""


## True while the tracker should follow it closely (a balance, a needle).
func live() -> bool:
	return false


# ---- helpers ---------------------------------------------------------------------------------------------------------

func free_all(how: String) -> void:
	exit(how)
	for h in _hots:
		h.remove()
	_hots.clear()
	while _mown > 0:
		_mown -= 1
		G.sys("world").set_grass_zone(_patch(_mown), null)
	if root and is_instance_valid(root):
		root.queue_free()
	root = null


func holder() -> Node3D:
	if root == null:
		root = Node3D.new()
		root.name = "%s_%d" % [str(d.get("k", "o")), index]
		run.holder().add_child(root)
	return root


func _patch(i: int) -> String:
	return "byways_%s_%d_%d" % [run.id, index, i]


## The grass is kept short for r metres round p while this objective stands (what it put there would drown in it).
func mow(p: Vector3, r: float) -> void:
	var W = G.sys("world")
	if W and W.has_method("set_grass_zone"):
		W.set_grass_zone(_patch(_mown), {"kind": "paved", "x": p.x, "z": p.z, "r": r, "band": [-0.8, 1.4], "inside": 0.25})
		_mown += 1


## The ground for r metres round p is damp for a while: a fire of hers stays where she lit it (ask again now and then).
func damp(p: Vector3, r: float) -> void:
	var el = G.sys("elements")
	if el:
		el.wet_ground(p, r)


## A place of the row (its field `key`); one that stays put is worked out once.
func place(key: String) -> Vector3:
	var p = _at.get(key)
	if p == null:
		p = Places.at(d.get(key), run)
		if p != Vector3.INF and not (d[key] is Dictionary and (d[key].has("npc") or d[key].has("var"))):
			_at[key] = p
	return p


## Those that are dead go from the list, without a new one.
static func cull(foes: Array) -> void:
	for i in range(foes.size() - 1, -1, -1):
		if foes[i].dead:
			foes.remove_at(i)


func num(key: String, def: float) -> float:
	return float(d.get(key, def))


static func pl():
	return G.sys("player")


static func here() -> Vector3:
	var P = G.sys("player")
	return P.pos if P else Vector3.INF


func flat_to(p: Vector3) -> float:
	return Places.flat(here(), p)


## The music and the country step back for something she has to hear at p, the nearer the more.
func hear(p: Vector3, r: float) -> void:
	var a = G.sys("audio")
	var k := 1.0 - smoothstep(r * 0.4, r, flat_to(p))
	if k > 0.01 and a and a.has_method("give_room"):
		a.give_room(0.9 * k, 0.55 * k)


## A hotspot of this objective: prompt = byways.prompt.<key>.
func hot(at, prompt: String, fn: Callable, o := {}):
	var I = G.sys("interact")
	if I == null:
		return null
	var row := {"radius": 2.8, "priority": 4, "broom": true, "enabled": func(): return B.can_talk() and not over,
		"prompt": func(): return B.tt("prompt." + prompt, run.vars), "on_interact": fn}
	row["get_pos" if at is Callable else "pos"] = at
	row.merge(o, true)
	var h = I.add(row)
	_hots.append(h)
	return h


## While she is bent over something the key is its own, whoever stands beside her, and the prompt says what it does there.
## tap: called at each press (the hotspot has taken it: nobody else reads it any more; holding is read with held()).
func own_key(prompt: String, on: Callable, tap := func(): pass) -> void:
	hot(func(_o): return pl().pos, prompt, tap, {"radius": 9.0, "priority": 9, "enabled": on})


func unhot(h) -> void:
	if h:
		h.remove()
		_hots.erase(h)


func store(key: String, v) -> void:
	st[key] = v
	B.dirty()


## Write a result into the run's variables (the row's `var`, or the given name).
func give(v, name := "var") -> void:
	if d.has(name):
		run.vars[str(d[name])] = v


func miss(why := "") -> void:
	var n := int(st.get("miss", 0)) + 1
	store("miss", n)
	if n == HINT_AT or (n > HINT_AT and n % HINT_AT == 0):
		run.hint(why)


func slack() -> float:
	return EASE if int(st.get("miss", 0)) >= EASE_AT else 1.0


## A foe of the byways with no eyes on her walks to p (its patrol is moved there).
static func send(e, p: Vector3) -> void:
	e.home = p
	e.data["wp"] = {"x": p.x, "z": p.z, "rest": false}
	e.data["wt"] = 6.0


func count_text(a: int, b: int) -> String:
	return "%d / %d" % [a, b]


static func clock_text(sec: float) -> String:
	var s := maxi(0, ceili(sec))
	return "%d:%02d" % [s / 60, s % 60]


## Did this spell:cast of hers (one of `els`: "fire", ["steam", …]) go to p: within `r` m of its line, `reach` m along it?
static func struck(e: Dictionary, els, p: Vector3, r: float, reach := 24.0) -> bool:
	var s := str(e.get("spell", ""))
	if e.get("failed", false) or not ((els as Array).has(s) if els is Array else s == str(els)) or not (e.get("pos") is Vector3 and e.get("dir") is Vector3):
		return false
	var dir: Vector3 = (e.dir as Vector3).normalized()
	var v: Vector3 = p - e.pos
	var along := maxf(0.0, v.dot(dir))
	return along <= reach and (v - dir * along).length() < r + along * 0.10


## Did this spell:cast send a gust of hers past p (within `r` m of the ray, `reach` m along it)?
static func gust_hits(e: Dictionary, p: Vector3, r: float, reach := 26.0) -> bool:
	if str(e.get("spell", "")) != "wind" or e.get("failed", false) or not (e.get("pos") is Vector3 and e.get("dir") is Vector3):
		return false
	var c = e.get("caster")
	if not (c is String and c == "player") and not (c != null and is_same(c, G.sys("player"))):
		return false
	var dir: Vector3 = (e.dir as Vector3).normalized()
	var v: Vector3 = p - e.pos
	var along := v.dot(dir)
	return along > -1.0 and along < reach and (v - dir * maxf(0.0, along)).length() < r + along * 0.12
