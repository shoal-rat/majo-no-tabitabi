extends Node
## winds — the air that carries her (docs/systems/winds.md). Twenty-nine places the sun warms send up a column of air that the
## broom and the wings can circle in; slopes turn the breeze up, brooks have a wind of their own, cold water lies heavy at
## night. A column is an updraft of the elements' wind, so sails, hats and leaves feel the same one. In between, things cross
## her way through the sky (sky.gd). Numbers: air.gd; what one sees of a column: signs.gd.
##
##   under(pos) -> Vector3   the whole wind there, lift in y (the wings ask, and the broom)
##   column                  the warm spot she is inside of, or null; deep 0…1 how far
##   calm                    a race, a lesson, a story scene, a sleeping wind bell: nothing of this works
##   met(kind, n)            something has crossed her way: it gets its lines in the journal

const Air := preload("res://systems/winds/air.gd")
const Signs := preload("res://systems/winds/signs.gd")
const Crossings := preload("res://systems/winds/sky.gd")

const KINDS := ["air", "ridge", "geese", "kite", "sparks", "storm", "courier", "letter"]   # as they stand in the journal
const NEAR := 60.0           # m round a column within which it is one of the elements' winds
const SEEN := 760.0          # its birds and seeds
const STAYS := 60.0          # m another one must be nearer to take their place
const FAR := 1700.0          # its cloud
const PITCH := 24.0          # m either way for the slope under her
const TIPS := 3              # so often is she told how to stay in, unless she has stayed in
const TIP_GAP := 45.0        # s between two of them
const KNOWS := 7.0           # s in a column: straight through it are four


class Spot:
	var id := ""
	var at := Vector3.ZERO   # the middle of its foot
	var r := 28.0
	var h := 170.0
	var birds := "eagle"
	var n := 6
	var drift := "seed"
	var own := false
	var mark := ""
	var power := 0.0         # now, 0…1
	var d := INF             # from her, over the ground
	var rank := INF          # the same for the choice of those one sees: one that is shown already has a start
	var kettle := 0.0        # the height its birds are at (signs.gd)
	var field = null         # the elements' wind while she is about


var spots: Array[Spot] = []
var close: Array[Spot] = []      # those that show birds and seeds, nearest first
var _wide: Array[Spot] = []      # those that show their cloud
var column: Spot = null
var deep := 0.0
var lift := 0.0                  # what the air under her does, smoothed (the camera and the sound follow it)
var slope := 0.0                 # what of it the slope under her gives
var flow := Vector2.ZERO         # the wind of the valley she is in, (x, z)
var calm := true
var here := Vector3.ZERO
var signs
var sky                          # what crosses her way (sky.gd)
var _still: Array = []
var _brooks: Array = []          # PackedVector2Array, downstream
var _look_t := 0.0
var _look_n := 0                 # the quarter of a second it is: at the even ones it looks round, at the third at the clouds
var _feel_t := 0.0
var _base := Vector3.ZERO        # slopes, valley and cold water at her place
var _want := Vector3.ZERO
var _ridge_t := 0.0              # s a slope has been carrying her
var _stay := 0.0                 # s she has been in this column
var _tip_t := 0.0                # s until she may be told once more
var _none := {}                  # the state while there is no journey
var _ready_ok := false


func setup() -> void:
	var W = G.sys("world")
	var D: Dictionary = G.data("winds", {})
	_still = D.get("still", [])
	for row: Dictionary in D.get("spots", []):
		var s := Spot.new()
		s.id = str(row.id)
		s.r = float(row.r)
		s.h = float(row.h)
		s.birds = str(row.birds)
		s.n = int(row.n)
		s.drift = str(row.drift)
		s.own = bool(row.get("own", false))
		s.mark = str(row.get("mark", ""))
		var x := float(row.p[0])
		var z := float(row.p[1])
		s.at = Vector3(x, (W.height_at(x, z) if W else 0.0) + float(row.get("base", 0.0)), z)
		spots.append(s)
	for row: Dictionary in G.data("map/regions", {}).get("rivers", []):
		var line := PackedVector2Array()
		for p: Array in row.pts:
			line.append(Vector2(p[0], p[1]))
		if row.id == "westbrook":     # drawn from its mouth
			line.reverse()
		_brooks.append(line)
	signs = Signs.new(self)
	sky = Crossings.new(self)
	for n: Node3D in [signs.root, sky.root]:
		(G.world_root if G.world_root else self).add_child(n)
	_ready_ok = true


func start(_loaded := false) -> void:
	column = null
	deep = 0.0
	lift = 0.0
	_look_t = 0.0
	_look_n = 0
	sky.stop()
	sky.rng.randomize()


## save.state.winds: tops (warm spots she has been carried up), met (what has crossed her way, how often), sky (the day's purse).
func wstate() -> Dictionary:
	var sv = G.sys("save")
	var st: Dictionary = sv.state if sv and sv.state is Dictionary else _none
	if not (st.get("winds") is Dictionary):
		st["winds"] = {}
	var w: Dictionary = st.winds
	for k in ["tops", "met", "sky"]:
		if not (w.get(k) is Dictionary):
			w[k] = {}
	return w


# ---- the wind ----------------------------------------------------------------------------------------------------------

## The whole wind at pos, lift in y. Slopes, valleys and cold water are worked out ten times a second for her own place.
func under(pos: Vector3) -> Vector3:
	var E = G.sys("elements")
	var out: Vector3 = E.wind_at(pos) if E else Vector3.ZERO
	if calm:
		return out
	if column:
		var to := Air.draw(Vector2(column.at.x - pos.x, column.at.z - pos.z), column.r)
		out.x += to.x * 1.6
		out.z += to.y * 1.6
	return out + _base


## What of it reaches the broom: x, z a push aside, y lift.
func broom_air(pos: Vector3, course: float, speed: float, above: float, down: bool, carried: float) -> Vector3:
	if calm:
		return Vector3.ZERO
	var air := under(pos)
	var push := Air.aside(Vector2(_base.x, _base.z), course)
	if column and carried > 0.01:
		push += Air.draw(Vector2(column.at.x - pos.x, column.at.z - pos.z), column.r) * carried
	return Vector3(push.x, Air.broom(air.y, speed, above, down), push.y)


## The turn a column gives a broom that leans into it (rad/s; 0 outside, and in a fight: there a step aside stays one):
## side +1 to her right.
func round_turn(pos: Vector3, course: float, speed: float, side: float) -> float:
	if column == null or calm:
		return 0.0
	var C = G.sys("combat")
	if C and C.in_combat:
		return 0.0
	return Air.round_turn(Vector2(column.at.x - pos.x, column.at.z - pos.z), course, speed, column.r, side)


func round_speed() -> float:
	return Air.round_speed(column.r) if column else 0.0


## In a town the houses break the wind, up to their roofs.
func still(x: float, z: float, above: float) -> bool:
	if above < 45.0:
		for c: Array in _still:
			var dx := x - float(c[0])
			var dz := z - float(c[1])
			if dx * dx + dz * dz < float(c[2]) * float(c[2]):
				return true
	return false


func _feel(p: Vector3) -> Vector3:
	slope = 0.0
	flow = Vector2.ZERO
	var W = G.sys("world")
	var E = G.sys("elements")
	var P = G.sys("player")
	if W == null or E == null:
		return Vector3.ZERO
	var ground: float = W.height_at(p.x, p.z)
	var wet: bool = P.world_is_water(p.x, p.z)
	var floor_y: float = maxf(ground, P.water_surface_at(p.x, p.z)) if wet else ground
	var above := p.y - floor_y
	if still(p.x, p.z, above):
		return Vector3.ZERO
	var night := weather("night")
	var out := Vector3.ZERO
	if wet:
		out.y += Air.sink(night, above)
	elif above < Air.RIDGE_HIGH:
		var steep := Vector2(W.height_at(p.x + PITCH, p.z) - W.height_at(p.x - PITCH, p.z),
				W.height_at(p.x, p.z + PITCH) - W.height_at(p.x, p.z - PITCH)) / (2.0 * PITCH)
		var b: Vector3 = E.breeze()
		slope = Air.ridge(Vector2(b.x, b.z), steep, above)
		out.y += slope
	var here := Vector2(p.x, p.z)
	for line: PackedVector2Array in _brooks:
		var best := INF
		var down := Vector2.ZERO
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(here, line[i], line[i + 1])
			var d := here.distance_squared_to(q)
			if d < best:
				best = d
				down = line[i + 1] - line[i]
		if best < Air.VALLEY_WIDE * Air.VALLEY_WIDE:
			var v := Air.valley(down.normalized(), sqrt(best), night) * (1.0 - smoothstep(50.0, 110.0, above))
			flow += v
	out.x += flow.x
	out.z += flow.y
	if sky.now and sky.now.has_method("push"):
		out += sky.now.push(p)
	return out


func weather(key: String, fallback := 0.0) -> float:
	var W = G.sys("weather")
	return float(W.state.get(key, fallback)) if W else fallback


func hour() -> float:
	var K = G.sys("sky")
	return K.hour() if K else 12.0


func _is_calm() -> bool:
	if G.mode != "play":
		return true
	var S = G.sys("story")
	if S and S.get("busy"):
		return true
	var T = G.sys("trials")
	if T and str(T.race_running) != "":
		return true
	var P = G.sys("player")
	var bells = G.sys("windbells")
	if bells and P and int(bells.locked_at(P.pos)) >= 0:
		return true
	var M = G.sys("spells")
	if M and P and not P.on_broom and M.get("sources") and M.sources.wants_calm(P.pos):
		return true
	var C = G.sys("combat")
	return C != null and C.get("spar") != null and C.spar.active


# ---- what is near ------------------------------------------------------------------------------------------------------

func _survey(p: Vector3) -> void:
	calm = _is_calm()
	var h := hour()
	var cover := weather("cover", 0.3)
	var rain := weather("rain")
	var B = G.sys("byways")
	close.clear()
	_wide.clear()
	for s in spots:
		s.d = Vector2(s.at.x - p.x, s.at.z - p.z).length()
		if s.d > FAR:
			if s.power > 0.0:
				s.power = 0.0
				s.kettle = 0.0
				_blow(s)
			continue
		s.power = Air.warmth(h, cover, rain, s.own)
		s.rank = s.d - (STAYS if signs.shows(s) else 0.0)
		if s.d > SEEN:
			s.kettle = 0.0
		if s.mark != "" and s.power > 0.0 and (B == null or B.mark(s.mark) == null):
			s.power = 0.0
		if s.d < SEEN and s.power > 0.05:
			_sort_in(close, s)
		if s.power > 0.08 and s.mark == "":
			_sort_in(_wide, s)
		_blow(s)
	if close.size() > Signs.MOST:
		close.resize(Signs.MOST)
	signs.columns()


static func _sort_in(row: Array[Spot], s: Spot) -> void:
	var i := 0
	while i < row.size() and row[i].rank < s.rank:
		i += 1
	row.insert(i, s)


## Within reach it is one of the elements' winds.
func _blow(s: Spot) -> void:
	var on: bool = not calm and s.mark == "" and s.power > 0.05 and s.d < s.r + NEAR
	if on:
		if s.field == null or s.field.dead:
			var E = G.sys("elements")
			s.field = E.add_wind({"kind": "updraft", "pos": s.at, "radius": s.r, "height": s.h, "swirl": Air.SWIRL}) if E else null
		if s.field != null:
			s.field.strength = Air.CORE * s.power
	elif s.field != null:
		s.field.dead = true
		s.field = null


func _physics_process(dt: float) -> void:
	if not _ready_ok:
		return
	var P = G.sys("player")
	if P == null or P.get("body") == null:
		return
	var p: Vector3 = P.pos
	here = p
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.25
		if _look_n % 2 == 0:
			_survey(p)
		elif _look_n == 3:
			signs.clouds(_wide)
		_look_n = (_look_n + 1) % 4
	var flying: bool = not calm and (P.on_broom or P.gliding)
	_feel_t -= dt
	if _feel_t <= 0.0:
		_feel_t = 0.1
		_want = _feel(p) if flying else Vector3.ZERO
		if not flying:
			slope = 0.0
			flow = Vector2.ZERO
	_base = _base.lerp(_want, 1.0 - exp(-3.0 * dt))
	_ridge_t = _ridge_t + dt if flying and column == null and sky.now == null and _base.y > 1.8 else 0.0
	if _ridge_t > 5.0:
		_ridge_t = -40.0
		met("ridge")
	_tip_t = maxf(0.0, _tip_t - dt)
	_inside(p if flying else Vector3.INF, dt)
	if flying and lift >= Air.REFRESH and not (P.on_broom and P.broom.boosting):
		P.mana = minf(P.max_mana, P.mana + Air.MANA * dt)
		if P.gliding and not P.stam.winded:
			P.stam.value = minf(P.stam.max, P.stam.value + Air.BREATH * dt)
	sky.tick(dt, p, flying)


func _inside(p: Vector3, dt: float) -> void:
	var into: Spot = null
	var k := 0.0
	if p.is_finite():
		for s in close:
			if s.d > s.r + 40.0:
				continue
			var dy := p.y - s.at.y
			var d := Vector2(p.x - s.at.x, p.z - s.at.z).length()
			if d < s.r and dy > 0.0 and dy < s.h * 1.05 and s.power > 0.15:
				into = s
				k = sqrt(1.0 - d * d / (s.r * s.r)) * smoothstep(0.0, 12.0, dy)
				break
	if into != null:
		if column != into:
			column = into
			_enter(into)
	elif column != null and (not p.is_finite() or column.power < 0.05 or Vector2(p.x - column.at.x, p.z - column.at.z).length() > column.r * 1.35 or p.y > column.at.y + column.h * 1.25):
		column = null
	if column != null and k > 0.0:
		_stay += dt
		if _stay > KNOWS and _stay - dt <= KNOWS:
			wstate().met["round"] = 1
	deep = lerpf(deep, k, 1.0 - exp(-2.6 * dt))
	lift = lerpf(lift, under(p).y if p.is_finite() else 0.0, 1.0 - exp(-4.0 * dt))
	if column and p.y > column.at.y + column.h * Air.TOP and not wstate().tops.has(column.id):
		_top(column)


## The first time she is carried anywhere she is told how to stay in, and again at the next ones while she only flies through.
func _enter(_s: Spot) -> void:
	_stay = 0.0
	if met_n("air") == 0:
		G.emit("winds:first", {})
	if met_n("round") == 0 and met_n("told") < TIPS and _tip_t <= 0.0:
		_tip_t = TIP_GAP
		wstate().met["told"] = met_n("told") + 1
		_line("winds.first.broom" if G.sys("player").on_broom else "winds.first.wings", "side", 6.0)
	met("air")


## Carried to where the birds turn away: the land lies open. The stray stars in sight are marked, and the place has its line.
func _top(s: Spot) -> void:
	var w := wstate()
	w.tops[s.id] = 1
	var P = G.sys("player")
	var Wl = G.sys("wilds")
	if Wl:
		Wl.sight_from(P.pos, 900.0, {"silent": true})
	signs.crest(s)
	_line("winds.top." + s.id, "journal", 6.5)
	G.emit("winds:top", {"id": s.id, "n": w.tops.size(), "of": spots.size()})


func _line(key: String, icon: String, dur: float) -> void:
	var ui = G.sys("ui")
	if ui and G.has_text(key):
		ui.toast(G.t(key), {"icon": icon, "dur": dur})


# ---- the journal -------------------------------------------------------------------------------------------------------

func met_n(kind: String) -> int:
	return int(wstate().met.get(kind, 0))


func met(kind: String) -> void:
	var m: Dictionary = wstate().met
	m[kind] = int(m.get(kind, 0)) + 1
	if int(m[kind]) == 1:
		G.emit("winds:met", {"kind": kind})


## The pages under "sights": the warm air with the places she has been up from, and whatever has crossed her way.
func journal() -> Array:
	var out: Array = []
	var w := wstate()
	for k: String in KINDS:
		if int(w.met.get(k, 0)) == 0:
			continue
		var text := G.t("winds.met.%s.text" % k)
		if k == "air" and not w.tops.is_empty():
			var names: Array = []
			for s in spots:
				if w.tops.has(s.id):
					names.append(G.t("winds.place." + s.id))
			text += "\n\n" + G.t("winds.met.tops", {"n": names.size(), "of": spots.size(), "list": "、".join(names)})
		out.append({"id": "winds_" + k, "title": G.t("winds.met.%s.title" % k), "text": text})
	return out


func _process(dt: float) -> void:
	if _ready_ok:
		signs.tick(dt)


func _exit_tree() -> void:
	for k in [signs, sky]:
		if k and is_instance_valid(k.root):
			k.root.queue_free()
