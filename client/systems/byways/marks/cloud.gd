extends "res://systems/byways/marks/piece.gd"
## cloud — the tenth sheep afterwards: {at: place (over the fold), garden: place}. "keep": it stands among the others over
## the wall and comes a little nearer when she does. "free": it rides high over the hill, and flies along behind her broom
## for a while when she passes. "wet": it comes back now and then to rain on one small patch.

var _n: Node3D
var _p := Vector3.ZERO
var _with := 0.0


func build() -> void:
	var v := str(rec.get("v", "keep"))
	_n = Props.make("raincloud" if v == "wet" else "cloudlet")
	_p = _rest(v)
	add(_n, _p)
	if v == "wet":
		_n.scale = Vector3.ONE * 0.7


func _rest(v: String) -> Vector3:
	var at := Places.at(d.at if v != "wet" else d.garden)
	return at + Vector3(0, {"keep": 1.75, "free": 24.0, "wet": 4.0}.get(v, 2.0), 0)


func tick(dt: float) -> void:
	var P = G.sys("player")
	if P == null:
		return
	var v := str(rec.get("v", "keep"))
	var to := _rest(v)
	if v == "keep":
		var gap: float = P.pos.distance_to(to)
		if gap < 9.0 and P.speed < 3.0:
			to = to.lerp(P.pos + Vector3(0, 1.5, 0), clampf(1.0 - 2.6 / maxf(gap, 0.1), 0.0, 0.6))
		_p = _p.lerp(to, 1.0 - exp(-dt * 0.7))
	elif v == "free":
		to += Vector3(sin(B.time * 0.07) * 26.0, 3.0 * sin(B.time * 0.21), cos(B.time * 0.07) * 26.0)
		if P.on_broom and _with <= 0.0 and _p.distance_to(P.pos) < 38.0:
			_with = 40.0
			B.sfx("wind_chime", {"pos": _p, "vol": 0.6, "pitch": 1.2})
		_with = maxf(0.0, _with - dt) if P.on_broom and P.pos.distance_to(_rest(v)) < 150.0 else 0.0
		if _with > 0.0:
			to = P.pos + Vector3(-sin(P.yaw) * 5.0, 1.2, -cos(P.yaw) * 5.0)
			_p = _p.lerp(to, 1.0 - exp(-dt * 2.0))
		else:
			_p += (to - _p).limit_length(9.0) * minf(1.0, dt * 0.8)
	else:
		_p = _p.lerp(to + Vector3(sin(B.time * 0.2) * 0.6, 0, cos(B.time * 0.17) * 0.6), 1.0 - exp(-dt))
		var rain := _n.get_node_or_null("Rain") as Node3D
		if rain:
			rain.visible = fmod(B.time, 90.0) < 40.0
	_n.global_position = _p + Vector3(0, 0.10 * sin(B.time * 1.4), 0)
	_n.rotation.y = 0.3 * sin(B.time * 0.3)
