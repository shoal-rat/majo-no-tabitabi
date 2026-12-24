extends RefCounted
## sky — what crosses her way up there (docs/systems/winds.md): geese that leave her a place in their line, a kite that got
## away, sparks on a clear night, a storm of its own, a courier in a hurry, a letter in pieces. One at a time, 75 to 140 s
## of flight apart, never close to the story's goal or to anything she is about, never in a race, a lesson, a scene, an
## eclipse. Every one of them can be left alone. Each is a script in crossings/:
##   begin(p, v) -> bool     has it room here? Then it is on its way
##   tick(dt, p) -> bool     true when it is over
##   part()                  there is no place for it here (a race, a sleeping wind bell): it goes the way it would go by itself
##   leave()                 away with it at once
##   birds(flock, rows, t)   (some) what it adds to the birds of signs.gd
##   push(p) -> Vector3      (some) the wind it brings

const SCRIPTS := {
	"geese": preload("res://systems/winds/crossings/geese.gd"),
	"sparks": preload("res://systems/winds/crossings/sparks.gd"),
	"kite": preload("res://systems/winds/crossings/kite.gd"),
	"storm": preload("res://systems/winds/crossings/storm.gd"),
	"courier": preload("res://systems/winds/crossings/courier.gd"),
	"letter": preload("res://systems/winds/crossings/letter.gd"),
}
const FIRST := 40.0            # s of flight before the first
const GAP_LOW := 75.0          # and between two of them
const GAP_HIGH := 140.0
const AGAIN := 6.0             # nothing had room: it looks once more after this
const SAME := 420.0            # and between two of the same kind: a night has only a few to choose from
const LOW := 14.0              # m over the ground: below that she is not up in the sky
const CLEAR := 250.0           # m round what she is about
const PURSE := 60              # stardust a game day, all of them together

var S                          # winds
var root := Node3D.new()
var now = null
var kind := ""
var rng := RandomNumberGenerator.new()
var _wait := FIRST
var _last := ""
var _since := 0.0              # s of flight since then
var _bag: Array = []


func _init(winds) -> void:
	S = winds
	root.name = "winds_sky"
	rng.seed = 20261


func tick(dt: float, p: Vector3, flying: bool) -> void:
	if now != null:
		if S.calm:
			if G.mode != "play":
				stop()
				return
			now.part()
		if now.tick(dt, p):
			_over()
		return
	if not flying:
		return
	_wait -= dt
	_since += dt
	if _wait > 0.0:
		return
	_wait = AGAIN
	if not _room(p):
		return
	var v: Vector3 = G.sys("player").vel
	for i in SCRIPTS.size():
		var k := _next()
		if (k != _last or _since > SAME) and start(k, p, v):
			return


## Starts one of them here and now; false when it has no room.
func start(what: String, p: Vector3, v: Vector3) -> bool:
	if now != null:
		return false
	var c = SCRIPTS[what].new()
	c.D = self
	if not c.begin(p, v):
		return false
	now = c
	kind = what
	return true


func stop() -> void:
	if now != null:
		now.leave()
		_over()


func _over() -> void:
	now = null
	_last = kind
	_since = 0.0
	kind = ""
	_wait = rng.randf_range(GAP_LOW, GAP_HIGH)


## They come in turn, in another order each time.
func _next() -> String:
	if _bag.is_empty():
		_bag = SCRIPTS.keys()
		for i in range(_bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var k: String = _bag[i]
			_bag[i] = _bag[j]
			_bag[j] = k
	return _bag.pop_back()


func _room(p: Vector3) -> bool:
	if height(p) < LOW or S.still(p.x, p.z, 0.0):
		return false
	var C = G.sys("combat")
	if C and C.in_combat:
		return false
	var B = G.sys("byways")
	if B == null:
		return true
	if not B.quiet_at(p):
		return false
	for r in B._live:
		for q: Vector3 in r.targets():
			if Vector2(q.x - p.x, q.z - p.z).length() < CLEAR:
				return false
	return true


# ---- for the crossings -------------------------------------------------------------------------------------------------

## Metres over land or water.
func height(p: Vector3) -> float:
	return p.y - floor_at(p.x, p.z)


func floor_at(x: float, z: float) -> float:
	var P = G.sys("player")
	var h: float = G.sys("world").height_at(x, z)
	return maxf(h, P.water_surface_at(x, z)) if P.world_is_water(x, z) else h


## The highest ground on the next metres of a way.
func ridge_ahead(p: Vector3, yaw: float, far: float) -> float:
	var top := -INF
	for k in 4:
		var d := far * (k + 1) / 4.0
		top = maxf(top, floor_at(p.x + sin(yaw) * d, p.z + cos(yaw) * d))
	return top


## Whether a wind bell still sleeps on the straight way to (x, z): there her broom would be caught.
func shut(p: Vector3, x: float, z: float) -> bool:
	var bells = G.sys("windbells")
	var n := ceili(Vector2(x - p.x, z - p.z).length() / 40.0)
	if bells == null:
		return false
	for i in range(1, n + 1):
		if int(bells.locked_at(p.lerp(Vector3(x, p.y, z), float(i) / n))) >= 0:
			return true
	return false


## The way she is going, or looking when she stands in the air.
func course(v: Vector3) -> float:
	return atan2(v.x, v.z) if Vector2(v.x, v.z).length() > 3.0 else float(G.sys("player").yaw)


func night() -> float:
	var W = G.sys("weather")
	return float(W.state.get("night", 0.0)) if W else 0.0


func sky(key: String) -> float:
	var W = G.sys("weather")
	return float(W.state.get(key, 0.0)) if W else 0.0


## What is left in the day's purse.
func left() -> int:
	var B = G.sys("byways")
	var w: Dictionary = S.wstate().sky
	var day: int = B.jobs.day() if B else 0
	if int(w.get("day", -1)) != day or not w.has("dust"):
		w["day"] = day
		w["dust"] = 0
	return PURSE - int(w.dust)


## Stardust out of it; how much there still was.
func pay(n: int, at: Vector3) -> int:
	n = mini(n, left())
	if n <= 0:
		return 0
	S.wstate().sky["dust"] = PURSE - left() + n
	var Wl = G.sys("wilds")
	if Wl:
		Wl.grant({"dust": n}, at)
	return n


## The nearest byway nobody has told her about: {id, text, at, r}, or {}.
func rumour(p: Vector3) -> Dictionary:
	var B = G.sys("byways")
	var best := {}
	var d0 := INF
	if B == null:
		return best
	var st: Dictionary = B.bstate()
	for id: String in B.order:
		var key := "byways.%s.rumour" % id
		if B.quests[id].has("job") or st.rumours.has(id) or st.seen.has(str(B.quests[id].giver)) or not G.has_text(key) or not B.offer_state(id) in ["open", "soon"]:
			continue
		var at: Vector3 = B.people.home_of(str(B.quests[id].giver))
		if at.is_finite() and Vector2(at.x - p.x, at.z - p.z).length() < d0:
			d0 = Vector2(at.x - p.x, at.z - p.z).length()
			best = {"id": id, "text": G.t(key), "at": at, "r": float(B.quests[id].get("rumour_r", 90.0))}
	return best


## She has heard it: a circle on the map, and what it says.
func tell(tale: Dictionary, key: String) -> void:
	G.sys("byways").rumour(str(tale.id), tale.at, float(tale.r))
	say(key, {"text": tale.text}, "side", 6.0)


## The nearest place with a name that she has not found and can get to: {id, x, z, r}, or {}.
func unfound(p: Vector3, near: float, far: float, yaw := 0.0, wide := PI) -> Dictionary:
	var Wl = G.sys("wilds")
	var best := {}
	var d0 := far
	if Wl:
		for e: Dictionary in Wl.lms:
			var d := Vector2(float(e.l.x) - p.x, float(e.l.z) - p.z).length()
			if d > near and d < d0 and not Wl.is_found(str(e.l.id)) and absf(angle_difference(yaw, atan2(float(e.l.x) - p.x, float(e.l.z) - p.z))) < wide and not shut(p, float(e.l.x), float(e.l.z)):
				d0 = d
				best = e.l
	return best


func say(key: String, args := {}, icon := "side", dur := 4.5) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t(key, args), {"icon": icon, "dur": dur})


func sfx(name: String, o := {}) -> void:
	var a = G.sys("audio")
	if a:
		a.sfx(name, o)
