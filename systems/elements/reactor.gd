extends RefCounted
## A reactor (web src/elements/reactor.js): anything that takes part in 万物相生 — her, props, trees, lanterns,
## pillars, daises, dummies. `pos` is the BASE (feet / foot of the trunk) unless `center` (props: physics bodies), the
## body spans y0 .. y0 + height. Status timers are seconds left (0 = off).
##
## A foe is not registered: elements wraps it in a reactor with `foe` set, whose statuses live in `foe.status`
## (combat ticks them) — read and write statuses through `elements.st(r, id)` / `elements.set_st(r, id, v)`.

const C := preload("res://systems/elements/consts.gd")

static var _next_id := 1

var id := 0
var owner = null              # whatever registered it (a Node, a Dictionary …)
var node: Node3D = null       # pos follows this node (global_position) when set
var get_pos := Callable()     # or this Callable -> Vector3
var foe = null                # combat's Foe for the wrapper of a foe
var kind := "prop"            # prop | creature | tree | structure | lantern | pillar | dais | dummy …
var material := "wood"
var team := "neutral"
var radius := 0.5
var height := 1.0
var center := false
var flammable := 0.8
var burn_time := 16.0
var conductive := false
var freezable := true
var living := false
var immune := {}              # element or status id -> true
var on := {}                  # name -> Callable(r, a, b, c): hit, ignite, extinguish, burnout, burn_tick, wet, dry,
                              # freeze, thaw, shock, shatter, light
var data := {}
var pos := Vector3.ZERO

# statuses (seconds left)
var burning := 0.0
var wet := 0.0
var frozen := 0.0
var shocked := 0.0
var lit := 0.0
var muddy := 0.0
var chilled := 0.0
var fuel := 0.0
var charred := false
var dead := false

# bookkeeping (elements)
var cell := -1
var active := false
var spread_t := 0.0
var burn_age := 0.0
var fx_h = null               # flames emitter while burning
var self_spread := true       # false: never spreads to the ground (her)
var mover := false


func _init(o: Dictionary = {}) -> void:
	id = _next_id
	_next_id += 1
	kind = str(o.get("kind", "prop"))
	material = str(o.get("material", "wood"))
	if not C.MATERIALS.has(material):
		material = "wood"
	var m: Dictionary = C.MATERIALS[material]
	owner = o.get("owner")
	team = str(o.get("team", "neutral"))
	radius = maxf(0.1, float(o.get("radius", 0.5)))
	height = maxf(0.1, float(o.get("height", radius * 2.0)))
	center = bool(o.get("center", kind == "prop"))
	flammable = float(o.get("flammable", m.flammable))
	burn_time = float(o.get("burn_time", m.burn_time))
	conductive = bool(o.get("conductive", m.conductive))
	freezable = bool(o.get("freezable", m.freezable))
	living = bool(o.get("living", m.living or kind == "creature"))
	for k in o.get("immune", []):
		immune[str(k)] = true
	on = o.get("on", {})
	data = o.get("data", {})
	if o.get("node") is Node3D:
		node = o.node
		mover = true
	if o.get("get_pos") is Callable and (o.get_pos as Callable).is_valid():
		get_pos = o.get_pos
		mover = true
	if o.get("pos") is Vector3:
		pos = o.pos
	refresh()
	fuel = burn_time
	spread_t = randf() * C.SPREAD_EVERY


## Re-read the position from the node / Callable / foe.
func refresh() -> void:
	if foe != null:
		pos = foe.pos
	elif node != null:
		if is_instance_valid(node):
			pos = node.global_position
		else:
			node = null
	elif get_pos.is_valid():
		var p = get_pos.call()
		if p is Vector3:
			pos = p


func y0() -> float:
	return pos.y - height * 0.5 if center else pos.y


func cy() -> float:
	return pos.y if center else pos.y + height * 0.5


func top() -> Vector3:
	return Vector3(pos.x, cy(), pos.z)


## Distance from p to the body (a vertical cylinder); <= 0 inside (web distTo).
func dist_to(p: Vector3) -> float:
	var dh := Vector2(p.x - pos.x, p.z - pos.z).length() - radius
	var a := y0()
	var b := a + height
	var dv := a - p.y if p.y < a else (p.y - b if p.y > b else 0.0)
	var h := maxf(dh, 0.0)
	if h > 0.0 or dv > 0.0:
		return sqrt(h * h + dv * dv)
	return dh


## Movement factor the owner applies: 0 frozen, × .45 muddy, × .7 chilled, else 1.
func speed_mul() -> float:
	if frozen > 0.0:
		return 0.0
	var k := 1.0
	if muddy > 0.0:
		k = C.MUD_SLOW
	if chilled > 0.0:
		k = minf(k, C.CHILL_SLOW)
	return k


func call_on(name: String, a = null, b = null, c = null):
	var fn = on.get(name)
	if not (fn is Callable and (fn as Callable).is_valid()):
		return null
	var n: int = (fn as Callable).get_argument_count()
	match n:
		0:
			return (fn as Callable).call()
		1:
			return (fn as Callable).call(self)
		2:
			return (fn as Callable).call(self, a)
		3:
			return (fn as Callable).call(self, a, b)
	return (fn as Callable).call(self, a, b, c)


func has_on(name: String) -> bool:
	var fn = on.get(name)
	return fn is Callable and (fn as Callable).is_valid()
