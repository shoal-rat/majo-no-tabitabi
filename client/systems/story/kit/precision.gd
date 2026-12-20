extends Node
## precision — a K2 precision prop (EXPANSION §3 K2; docs/systems/story.md §kit K2): a light thing a gust of the right
## strength rattles and a too-strong one knocks over. props.gd builds one for a prop row with `precision`.
##   tilt   the body pivots on its base edge under gravity. A gust gives it tilt energy (GUST_E J/kg per m/s); where
##          that energy carries it (the peak) is solved at the gust, the motion is integrated in fixed substeps toward
##          it: the same gusts give the same result every time.
##   window no motion: the gust's strength alone decides (under soft: nothing · soft..hard: rattled · over hard: toppled).
## Gusts come from her casts (props.gust_cast / gust_applied) or push(strength, dir) (scenes, tests).
##   PR.push(s, dir, element?, dist?) → verdict · PR.verdict(s) · PR.log_rows() · PR.set_wide(on) · PR.state
##   PR.rattle_deg() · PR.topple_deg()
## Events prop:rattled {id, peak, gust} · prop:toppled {id, peak, gust} · prop:reset {id} (peak in degrees, gust m/s).
## Idle it does no per-frame work (physics runs only while it moves, lies down or has an event to send).

const G_ACC := 9.8
const GUST_E := 0.01          # J/kg of tilt energy per m/s of gust
const WIND_R := 14.0          # the wind's small cone (spells/forms.gd _wind_small): reach m, half angle rad, push m/s
const WIND_HALF := 0.62
const WIND_PUSH := 19.0
const NEAR := 1.5             # push_cone: a body this close is pushed whatever the angle
const BOLT_R := 1.0           # a landing this close (m) is a gust of BOLT m/s
const BOLT := 5.0
const AREA_R := 2.5           # wider landings (blasts, the wind's own area) are not bolts
const LOG_N := 8
const SUB := 8                # substeps per physics tick
const BOUNCE := 0.35          # what is left of the spin when it lands back on its base
const SETTLE := 0.35          # rad/s: slower than this back on its base → still
const FALL_MIN := 0.6         # rad/s: a toppling prop never stalls on its edge
const SOFT := 4.0             # window defaults, m/s
const HARD := 10.0

var id := ""
var holder: Node3D
var body: Node3D
var size := Vector3(0.4, 0.4, 0.4)
var shape := "box"
var cfg: Dictionary = {}
var mode := "tilt"
var wide := false
var state := "still"          # still | tilting | down
var _h := 0.2                 # height of the centre above the base
var _balance := 0.2           # mass centre of a heavy-footed or unevenly filled prop
var _w := 0.1                 # the narrowest half base: the default topple angle
var _pw := 0.1                # half base toward the current tilt: the pivot edge
var _phi := 0.0               # tilt, rad
var _om := 0.0                # rad/s
var _peak := 0.0              # rad: where this gust's energy carries it
var _top := 0.0               # the largest tilt of this rocking, rad
var _falls := false
var _fell := false
var _gust := 0.0
var _dir := Vector3(0, 0, 1)  # holder-local, horizontal
var _axis := Vector3(1, 0, 0)
var _down_t := 0.0
var _pend: Array = []         # window: events to send on the next tick [[name, payload]]
var _log: Array = []
var strikes := 0  # Monotonic even within one timer tick or past the rolling log.
var _layer := 1
var _wind_pow := 1.0
var _wind_ms := -1000


func _init(pid: String, h: Node3D, b: Node3D, sz: Vector3, shp: String, c) -> void:
	id = pid
	holder = h
	body = b
	size = sz
	shape = shp
	cfg = c if c is Dictionary else {}
	mode = str(cfg.get("mode", "tilt"))
	_h = maxf(0.02, size.y * 0.5)
	_balance = clampf(float(cfg.get("balance_height", _h)), 0.02, maxf(0.02, size.y))
	_w = maxf(0.01, minf(size.x, size.z) * 0.5)
	_pw = _w
	name = "precision"
	set_physics_process(false)


func elements() -> Array:
	var e = cfg.get("elements", ["wind"])
	return e if e is Array else [str(e)]


func rattle_deg() -> float:
	var r := float(cfg.get("rattle", 4.0))
	return r * 0.6 if wide else r


func topple_deg() -> float:
	var t := float(cfg.get("topple", rad_to_deg(atan2(_w, _balance))))
	return maxf(t, minf(t * 1.5, 40.0)) if wide else t


func soft() -> float:
	return float(cfg.get("soft", SOFT)) * (0.6 if wide else 1.0)


func hard() -> float:
	return float(cfg.get("hard", HARD)) * (1.5 if wide else 1.0)


func set_wide(on: bool) -> void:
	wide = on


func log_rows() -> Array:
	return _log


func center() -> Vector3:
	return holder.global_position + Vector3(0, _h, 0) if holder else Vector3.INF


# ---- gusts ----------------------------------------------------------------------------------------------------------

## Her cast (spell:cast): the wind's cone, at the power of the landing just before it (forms.gd applies, then casts).
func gust_cast(p: Dictionary) -> void:
	var el := str(p.get("spell", ""))
	if el != "wind" or not elements().has(el) or not (p.get("pos") is Vector3) or not (p.get("dir") is Vector3):
		return
	var o: Vector3 = p.pos
	var f: Vector3 = p.dir
	f.y = clampf(f.y, -0.35, 0.5)
	f = f.normalized()
	var d := center() - o
	var l := d.length()
	if l > WIND_R or (l > NEAR and d.dot(f) / maxf(l, 1e-3) < cos(WIND_HALF)):
		return
	var pw := _wind_pow if Time.get_ticks_msec() - _wind_ms < 300 else 1.0
	push(WIND_PUSH * pw * (1.0 - l / WIND_R), f, el, l)


## An element landing (element:applied): the wind's area only notes its power; a bolt landing near is a gust.
func gust_applied(p: Dictionary) -> void:
	var el := str(p.get("element", ""))
	if not elements().has(el) or not (p.get("pos") is Vector3):
		return
	var r := float(p.get("radius", 0.0))
	if el == "wind" and r > AREA_R:
		_wind_pow = float(p.get("power", 1.0))
		_wind_ms = Time.get_ticks_msec()
		return
	if r > AREA_R:
		return
	var at: Vector3 = p.pos
	var c := center()
	var l := at.distance_to(c)
	if l > BOLT_R:
		return
	var d := Vector3(c.x - at.x, 0, c.z - at.z)
	if d.length() < 0.05:
		var P = G.sys("player")
		d = Vector3(c.x - P.pos.x, 0, c.z - P.pos.z) if P else Vector3(0, 0, 1)
	push(BOLT * float(p.get("power", 1.0)), d, el, l)


## What a gust of s m/s does to it as it stands now: "soft" | "good" | "hard".
func verdict(s: float) -> String:
	if mode == "window":
		return "soft" if s < soft() else ("good" if s <= hard() else "hard")
	var tc := deg_to_rad(topple_deg())
	var e := _energy(_om + _kick(s, tc), _phi, tc)
	if e >= _u(tc, tc):
		return "hard"
	return "good" if e >= _u(deg_to_rad(rattle_deg()), tc) else "soft"


## A gust of s m/s pushing along dir (world). Logged; returns its verdict. A prop lying down takes no gust.
func push(s: float, dir: Vector3, element := "wind", dist := 0.0) -> String:
	if state == "down" or s <= 0.0:
		return ""
	var v := verdict(s)
	strikes += 1
	_log.append({"t": Time.get_ticks_msec() / 1000.0, "element": element, "strength": snappedf(s, 0.01),
		"dist": snappedf(dist, 0.01), "verdict": v})
	while _log.size() > LOG_N:
		_log.pop_front()
	_gust = s
	if mode == "window":
		if v == "good":
			_pend.append(["prop:rattled", {"id": id, "peak": 0.0, "gust": snappedf(s, 0.01)}])
		elif v == "hard":
			_pend.append(["prop:toppled", {"id": id, "peak": 90.0, "gust": snappedf(s, 0.01)}])
		if _pend.size():
			set_physics_process(true)
		return v
	var tc := deg_to_rad(topple_deg())
	if state == "still":
		var dl := holder.global_basis.inverse() * dir if holder else dir
		dl.y = 0.0
		_dir = dl.normalized() if dl.length() > 1e-3 else Vector3(0, 0, 1)
		_axis = Vector3.UP.cross(_dir).normalized()
		_pw = _support(_dir)
		_phi = 0.0
		_om = 0.0
		_top = 0.0
		_fell = false
	_om += _kick(s, tc)
	var e := _energy(_om, _phi, tc)
	_falls = e >= _u(tc, tc)
	_peak = PI * 0.5 if _falls else tc - acos(clampf(e / (G_ACC * _len(tc)), -1.0, 1.0))
	_top = maxf(_top, _peak)
	state = "tilting"
	set_physics_process(true)
	return v


# ---- the model ------------------------------------------------------------------------------------------------------

func _len(tc: float) -> float:
	return _balance / cos(tc)


## g × the centre's height over the pivot edge at tilt phi (per kg).
func _u(phi: float, tc: float) -> float:
	return G_ACC * _len(tc) * cos(tc - phi)


func _energy(om: float, phi: float, tc: float) -> float:
	var l := _len(tc)
	return 0.5 * (4.0 / 3.0) * l * l * om * om + _u(phi, tc)


func _kick(s: float, tc: float) -> float:
	return sqrt(1.5 * GUST_E * maxf(s, 0.0)) / _len(tc)


func _support(d: Vector3) -> float:
	if shape == "box":
		return absf(d.x) * size.x * 0.5 + absf(d.z) * size.z * 0.5
	return size.x * 0.5


func _physics_process(dt: float) -> void:
	if _pend.size():
		for e in _pend:
			G.emit(str(e[0]), e[1])
		_pend.clear()
	match state:
		"tilting":
			_step(dt)
		"down":
			_down_t -= dt
			if _down_t <= 0.0:
				_stand()
		_:
			set_physics_process(false)


func _step(dt: float) -> void:
	var tc := deg_to_rad(topple_deg())
	var k := 0.75 * G_ACC / _len(tc)
	var h := dt / float(SUB)
	for i in SUB:
		_om += -k * sin(tc - _phi) * h
		if _falls and _phi < tc:
			_om = maxf(_om, FALL_MIN)
		_phi += _om * h
		if not _falls and _phi > _peak:
			_phi = _peak
			_om = minf(_om, 0.0)
		if _phi >= tc and not _fell and _falls:
			_fell = true
			G.emit("prop:toppled", {"id": id, "peak": snappedf(topple_deg(), 0.1), "gust": snappedf(_gust, 0.01)})
		if _phi >= PI * 0.5:
			_phi = PI * 0.5
			_om = 0.0
			_touch(0.82, 0.78)
			_lie()
			break
		if _phi <= 0.0 and _om < 0.0:
			_phi = 0.0
			if -_om > 0.32:
				_touch(clampf(-_om*0.19, 0.14, 0.83), 1.0)
			_om = -_om * BOUNCE
			_peak = tc - acos(clampf(_energy(_om, 0.0, tc) / (G_ACC * _len(tc)), -1.0, 1.0))
			if _om < SETTLE:
				_settle()
				break
	_pose()


## A returning foot taps the wood. Each bounce inherits the lost
## angular speed. The side makes a lower sound when it falls flat.
func _touch(volume: float, rate: float) -> void:
	if not cfg.has("tap_pitch"):
		return
	var audio = G.sys("audio")
	if audio:
		audio.sfx("bottle_tap", {"pos": center(), "vol": volume, "pitch": float(cfg.tap_pitch) * rate})


func _settle() -> void:
	_phi = 0.0
	_om = 0.0
	state = "still"
	set_physics_process(_pend.size() > 0)
	var peak := rad_to_deg(_top)
	if peak >= rattle_deg():
		G.emit("prop:rattled", {"id": id, "peak": snappedf(peak, 0.1), "gust": snappedf(_gust, 0.01)})


func _lie() -> void:
	state = "down"
	_down_t = float(cfg.get("reset", 1.6))
	if cfg.get("breaks", false):
		body.visible = false
		if body is CollisionObject3D:
			_layer = (body as CollisionObject3D).collision_layer
			(body as CollisionObject3D).collision_layer = 0
		var C = G.sys("craft")
		if C and C.get("rewind") and C.rewind.has_method("debris"):
			C.rewind.debris(center(), Color(str(cfg.get("tint", "#cfe3ea"))), 0.35)


func _stand() -> void:
	_phi = 0.0
	_om = 0.0
	_top = 0.0
	_fell = false
	_falls = false
	state = "still"
	body.visible = true
	if body is CollisionObject3D and (body as CollisionObject3D).collision_layer == 0:
		(body as CollisionObject3D).collision_layer = _layer
	_pose()
	set_physics_process(_pend.size() > 0)
	G.emit("prop:reset", {"id": id})


## The body turned by _phi about its pivot edge (holder-local, on the base).
func _pose() -> void:
	if body == null:
		return
	if _phi <= 0.0:
		body.transform = Transform3D.IDENTITY
		return
	var b := Basis(_axis, _phi)
	var p := _dir * _pw
	body.transform = Transform3D(b, p - b * p)
