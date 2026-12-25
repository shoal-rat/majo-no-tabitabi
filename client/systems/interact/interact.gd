extends Node
## interact — the "press E" registry (web src/core/interact.js). NPCs, story beats, lessons, chests, stalls … register a
## hotspot; each frame the nearest one in reach (with priority) is offered on the HUD prompt pill and the interact action
## fires its on_interact. docs/systems/story.md "Interact".
##
##   var h = G.sys("interact").add({
##       get_pos = func(out: Vector3) -> Variant (Vector3 or null),   # or pos = Vector3 (a fixed point)
##       radius = 2.6,            # horizontal reach in metres; |dy| must stay under 3.2
##       prompt = "…" | Callable,  # the verb shown after the key (already translated)
##       on_interact = Callable,
##       enabled = Callable -> bool,
##       priority = 0,            # higher wins when several are in reach
##       broom = false })          # usable from the broom
##   h.remove()                    # or G.sys("interact").remove(h)
##   G.sys("interact").current     # the offered hotspot (a Dictionary) or null

const DEFAULT_RADIUS := 2.6
const MAX_DY := 3.2

var list: Array = []
var current = null
var _shown := ""


class Handle:
	extends RefCounted
	var o: Dictionary
	var owner_ref: WeakRef

	func remove() -> void:
		var s = owner_ref.get_ref()
		if s:
			s.remove(self)


func setup() -> void:
	process_physics_priority = 50   # after the player moved (input presses are per physics tick)
	G.mode_changed.connect(_mode)


## The journey is over: the calls of a prompt hold whoever asked for it, who in turn holds the prompt.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for it in list:
			it.clear()


## Nothing is on offer out of play. Under a page this node stands still, so the prompt goes here, and is offered afresh
## when play goes on.
func _mode(m: String) -> void:
	if m != "play":
		current = null
		_show("")


func _show(text: String) -> void:
	if text == _shown:
		return
	_shown = text
	var ui = G.sys("ui")
	if ui and ui.has_method("prompt"):
		ui.prompt(text)


func add(o: Dictionary) -> Handle:
	var it := {"radius": DEFAULT_RADIUS, "priority": 0, "broom": false}
	for k in o:
		it[k] = o[k]
	list.append(it)
	var h := Handle.new()
	h.o = it
	h.owner_ref = weakref(self)
	return h


func remove(h) -> void:
	var it = h.o if h is Handle else h
	list.erase(it)
	if current == it:
		current = null


## The hotspot's point this frame (or null).
static func pos_of(it: Dictionary):
	if it.has("get_pos"):
		var f: Callable = it.get_pos
		return f.call(Vector3.ZERO) if f.is_valid() else null
	return it.get("pos")


func _physics_process(_dt: float) -> void:
	var P = G.sys("player")
	var best = null
	var best_score := INF
	if P and G.mode == "play" and not P.dead:
		var pp: Vector3 = P.pos
		for it in list:
			var p = pos_of(it)
			if not (p is Vector3):
				continue
			var dx: float = p.x - pp.x
			var dz: float = p.z - pp.z
			var d2 := dx * dx + dz * dz
			var r: float = it.radius
			if d2 > r * r or absf(p.y - pp.y) > MAX_DY:
				continue
			if P.on_broom and not it.broom:
				continue
			if it.has("enabled") and not bool(it.enabled.call()):
				continue
			var score: float = d2 - float(it.priority) * 100.0
			if score < best_score:
				best_score = score
				best = it
	current = best
	var text := ""
	if best:
		var verb = best.get("prompt", "")
		if verb is Callable:
			verb = verb.call()
		if str(verb) == "":
			verb = G.t("core.interact.default") if G.has_text("core.interact.default") else ""
		text = "%s  %s" % [_key_label(), str(verb)]
	_show(text)
	if best and _pressed():
		var f = best.get("on_interact")
		if f is Callable and f.is_valid():
			f.call()


func _key_label() -> String:
	var inp = G.sys("input")
	if inp and inp.has_method("key_label"):
		return str(inp.key_label("interact"))
	return "E"


func _pressed() -> bool:
	var inp = G.sys("input")
	if inp and inp.has_method("pressed") and inp.pressed("interact"):
		if inp.has_method("consume"):
			inp.consume("interact")
		return true
	return false


## Tests / scripted runs: fire the offered hotspot as if the key were pressed. Returns false when none is offered.
func trigger() -> bool:
	if current == null:
		return false
	var f = current.get("on_interact")
	if f is Callable and f.is_valid():
		f.call()
	return true
