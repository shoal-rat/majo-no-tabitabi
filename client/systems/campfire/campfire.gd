extends Node
## campfire — to sit down at a fire: let the hours go by, cook two things into one brew, change what hangs on the broom.
## docs/systems/campfire.md. There is one at every wayside fire (regions/places/fireside.gd), in every camp she has settled
## (combat/goals.gd), and any flame of hers on level open ground can become one (own_fire.gd).
##
##   add({id, pos, kind: "wayside" | "camp" | "own", out (yaw of the view, else the widest is looked for), side (1 | -1),
##       fire: Node3D, spout: Vector3, enabled: Callable}) -> handle with remove()      a fire she can sit down at
##   sit(spot)              the whole of it; awaitable
##   sitting                the one she sits at, {} when she does not
##   has(id) -> bool        this brew is in her; left() -> seconds of play it stays
##   drink(row)             what a brew does at once, and for how long the rest of it lasts
## The hours go by through byways.rest(), the one way time is waited away in this game.
## State: state.campfire {brew, till (play time), known: [brews], read: [hints], said: [lines], cup (play time)}, all
## optional. Events: campfire:sit {id, kind}, campfire:rest {hours}, campfire:brew {id, first}.

const Brews := preload("res://systems/campfire/brews.gd")
const Sitting := preload("res://systems/campfire/sitting.gd")
const OwnFire := preload("res://systems/campfire/own_fire.gd")
const Effects := preload("res://systems/campfire/effects.gd")
const REACH := 2.9
const CUP_EVERY := 480.0       # s of play between two cups that do her good

var data: Dictionary = {}
var spots: Array = []
var sitting: Dictionary = {}
var own: OwnFire
var effects: Effects
var _brew := ""
var _till := 0.0
var _scene: Sitting
var _slow := 0.0
var _on_map := false


class Handle:
	extends RefCounted
	var spot: Dictionary
	var home: WeakRef

	func remove() -> void:
		var f = home.get_ref()
		if f:
			f.drop(spot)


func setup() -> void:
	data = G.data("brews", {})
	own = OwnFire.new(self)
	effects = Effects.new(self)


func start(_loaded = null) -> void:
	var L = G.sys("wilds")
	if L and L.has_method("add_marker_source") and not _on_map:
		_on_map = true
		L.add_marker_source(_markers)
	if _scene:
		_scene.abort()
	own.out()
	var st := cstate()
	_brew = str(st.get("brew", ""))
	_till = float(st.get("till", 0.0))
	if left() <= 0.0:
		_brew = ""
	effects.changed(_brew)


func cstate() -> Dictionary:
	var sv = G.sys("save")
	if sv == null or not (sv.state is Dictionary):
		return {}
	if not (sv.state.get("campfire") is Dictionary):
		sv.state["campfire"] = {}
	return sv.state.campfire


func now() -> float:
	var sv = G.sys("save")
	return float(sv.state.get("playTime", 0.0)) if sv and sv.state is Dictionary else 0.0


# ---- fires -----------------------------------------------------------------------------------------------------------

func add(o: Dictionary) -> Handle:
	var h := Handle.new()
	h.spot = o
	h.home = weakref(self)
	spots.append(o)
	var I = G.sys("interact")
	if I:
		o["hot"] = I.add({"pos": o.pos + Vector3.UP * 0.6, "radius": float(o.get("radius", REACH)), "priority": 2, "prompt": G.t("campfire.do.sit"),
			"enabled": func(): return can_sit(o), "on_interact": func(): sit(o)})
	return h


func drop(o: Dictionary) -> void:
	if is_same(sitting, o) and _scene:
		_scene.abort()
	if o.get("hot"):
		o.hot.remove()
	spots = spots.filter(func(s): return not is_same(s, o))


## She has both hands free and nobody is after her.
func can_sit(o: Dictionary) -> bool:
	if not sitting.is_empty() or G.mode != "play" or (o.get("enabled") is Callable and not o.enabled.call()):
		return false
	var P = G.sys("player")
	var C = G.sys("combat")
	var B = G.sys("byways")
	var W = G.sys("weather")
	return P != null and P.grounded and not P.on_broom and not P.dead and not (C and C.in_combat) and (B == null or B.can_talk()) \
		and (W == null or W.state.get("eclipse_age") == null)


func sit(o: Dictionary) -> void:
	if not can_sit(o):
		return
	sitting = o
	G.emit("campfire:sit", {"id": o.id, "kind": o.kind})
	_scene = Sitting.new(self, o)
	await _scene.run()
	_scene = null
	sitting = {}


## Her map: the fires beside the road she has come by.
func _markers(out: Array) -> void:
	var R = G.sys("regions")
	for id in (R.places if R else {}):
		var p = R.places[id]
		if p.tongue == "fireside" and bool(p.state().get("met", false)):
			out.append({"x": float(p.row.site[0]), "z": float(p.row.site[1]), "icon": "fire", "kind": "place", "color": "#ffb070", "label": G.t("campfire.map")})


# ---- brews -----------------------------------------------------------------------------------------------------------

func has(id: String) -> bool:
	return _brew == id


## What is in her now, "" when nothing is.
func brewed() -> String:
	return _brew


func tint(id: String) -> Color:
	return Color(str(Brews.row(data, id).get("tint", "#ffffff")))


func span(id: String) -> float:
	return maxf(1.0, Brews.lasts(data, Brews.row(data, id)))


func left() -> float:
	return maxf(0.0, _till - now()) if _brew != "" else 0.0


## What she can put in: [{id, n, icon, name}], food first as in the satchel.
func larder() -> Array:
	var col = G.sys("collect")
	var sv = G.sys("save")
	var out := []
	if col and sv:
		for id: String in col.ITEMS:
			if str(col.ITEMS[id].get("kind", "")) in ["food", "ingredient"] and sv.item_count(id) > 0:
				out.append({"id": id, "n": sv.item_count(id), "icon": col.icon_of(id), "name": G.t("gameplay.item.%s.name" % id)})
	return out


func knows(id: String) -> bool:
	return cstate().get("known", []).has(id)


## Does she know of it, from her own kettle or from what is scratched into a lid?
func heard(id: String) -> bool:
	return knows(id) or cstate().get("read", []).has(id)


## Two things out of the satchel into the kettle; {} when she has not got them.
func cook(a: String, b: String) -> Dictionary:
	var sv = G.sys("save")
	if sv == null or sv.item_count(a) < (2 if a == b else 1) or sv.item_count(b) < 1:
		return {}
	sv.add_item(a, -1)
	sv.add_item(b, -1)
	var r := Brews.of(data, a, b)
	var st := cstate()
	var known: Array = st.get_or_add("known", [])
	var first: bool = r.id != "plain" and not known.has(r.id)
	if first:
		known.append(r.id)
	drink(r)
	G.emit("campfire:brew", {"id": r.id, "first": first})
	return r


func drink(r: Dictionary) -> void:
	var P = G.sys("player")
	if P:
		P.heal(float(r.get("heal", 0.0)))
		P.add_mana(float(r.get("mana", 0.0)))
	var sec := Brews.lasts(data, r)
	if sec > 0.0:
		_brew = r.id
		_till = now() + sec
		var st := cstate()
		st["brew"] = _brew
		st["till"] = _till
		effects.changed(_brew)


## The cup that is ready when she sits down: it does her good once in a while. True when it did.
func cup() -> bool:
	var P = G.sys("player")
	var st := cstate()
	if P == null or st.has("cup") and now() - float(st.cup) < CUP_EVERY and now() >= float(st.cup):
		return false
	if P.hp >= P.max_hp and P.mana >= P.max_mana:
		return false
	st["cup"] = now()
	P.heal(P.max_hp * 0.35)
	P.add_mana(P.max_mana * 0.35)
	return true


func _process(dt: float) -> void:
	if G.mode != "play" and sitting.is_empty():
		return
	if _scene:
		_scene.update(dt)
	own.update(dt)
	if _brew != "":
		effects.update(dt)
		_slow += dt
		if _slow > 0.5:
			_slow = 0.0
			if left() <= 0.0:
				_brew = ""
				cstate().erase("brew")
				effects.changed("")
				var ui = G.sys("ui")
				if ui and G.mode == "play":
					ui.toast(G.t("campfire.gone"), {"dur": 2.4})
