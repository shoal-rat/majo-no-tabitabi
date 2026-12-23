extends RefCounted
## piece — the base of what a mark is built from (marks/<kind>.gd). build() once she is near, tick(dt) each frame while
## she is, free_all() when she has gone; everything built hangs under `root`, hotspots, lights, loops and wind fields go
## through the helpers so that they are given back with it.

const Places := preload("res://systems/byways/places.gd")
const Props := preload("res://systems/byways/props.gd")

var B
var id := ""
var d: Dictionary
var rec: Dictionary            # {n, t, v} of the save
var root: Node3D
var _hots: Array = []
var _held: Array = []          # fx lights and audio loops
var _winds: Array = []


func setup(byways, mark_id: String, row: Dictionary, saved: Dictionary, parent: Node3D) -> void:
	B = byways
	id = mark_id
	d = row
	rec = saved
	root = Node3D.new()
	root.name = "mark_%s_%s" % [id, str(row.k)]
	parent.add_child(root)


func build() -> void:
	pass


func tick(_dt: float) -> void:
	pass


func free_all() -> void:
	for h in _hots:
		h.remove()
	for l in _held:
		if l.has_method("remove"):
			l.remove()
		elif l.has_method("stop"):
			l.stop(0.6)
	for w in _winds:
		w["dead"] = true
		w["duration"] = 0.0
	_hots.clear()
	_held.clear()
	_winds.clear()
	if root and is_instance_valid(root):
		root.queue_free()
	root = null


func add(n: Node3D, at: Vector3, yaw := 0.0, k := 1.0) -> Node3D:
	root.add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	if k != 1.0:
		n.scale = Vector3.ONE * k
	return n


## How something flat lies on the ground at p.
static func lie(p: Vector3, r := 0.8) -> Basis:
	var W = G.sys("world")
	if W == null:
		return Basis()
	var n := Vector3(W.height_at(p.x - r, p.z) - W.height_at(p.x + r, p.z), 2.0 * r, W.height_at(p.x, p.z - r) - W.height_at(p.x, p.z + r))
	return Basis(Quaternion(Vector3.UP, n.normalized()))


func hot(at: Vector3, prompt: String, fn: Callable, o := {}):
	var I = G.sys("interact")
	if I == null:
		return null
	var row := {"pos": at, "radius": 2.6, "priority": 2, "enabled": func(): return B.can_talk(),
		"prompt": func(): return B.tt("prompt." + prompt), "on_interact": fn}
	row.merge(o, true)
	var h = I.add(row)
	_hots.append(h)
	return h


func light(at: Vector3, color: Color, energy: float, reach: float):
	var fx = G.sys("fx")
	if fx == null:
		return null
	var l = fx.light(at, color, energy, reach)
	_held.append(l)
	return l


func loop(name: String, o: Dictionary):
	var a = G.sys("audio")
	if a == null:
		return null
	var l = a.loop(name, o)
	_held.append(l)
	return l


func wind(o: Dictionary) -> void:
	var el = G.sys("elements")
	if el:
		_winds.append(el.add_wind(o))


## The heading from p to the nearest star nobody has found yet (`other` when there is none left).
static func star_yaw(p: Vector3, other: float) -> float:
	var W = G.sys("wilds")
	var best := INF
	for s in (W.star_list if W and W.get("star_list") is Array else []):
		var gap := Places.flat(p, s.pos) if s.pos is Vector3 and not s.get("got", false) else INF
		if gap > 30.0 and gap < best:
			best = gap
			other = atan2(s.pos.x - p.x, s.pos.z - p.z)
	return other


static func night() -> float:
	var h: float = G.sys("byways").hour()
	return clampf(1.0 - minf(smoothstep(4.8, 6.0, h), 1.0 - smoothstep(18.4, 19.6, h)), 0.0, 1.0)
