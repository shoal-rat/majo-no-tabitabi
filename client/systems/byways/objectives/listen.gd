extends "res://systems/byways/objective.gd"
## listen — a sound to be found by ear: {source: place, r = 5, hold = 2.5 (s of standing still beside it), loop? "wind_loop"
## (its voice, everywhere), vol, pitch, call? {sfx, every, pitch, vol} (a single note again and again), look? place}.
## Near it the music and the country step back; she stands still, and it is heard.

var _t := 0.0
var _still := false            # she stands and listens (whoever stirs has missed it once, not once a frame)
var _loop
var _call := 0.0
var _warm := 0.0


func enter(_restore: bool) -> void:
	var a = G.sys("audio")
	if a and d.has("loop"):
		_loop = a.loop(str(d.loop), {"pos": place("source"), "vol": num("vol", 0.7)})
		if _loop and _loop.player:
			_loop.player.pitch_scale = num("pitch", 1.0)


func tick(dt: float, near: bool) -> int:
	if not near:
		return 0
	var p := place("source")
	var P = pl()
	hear(p, num("area", 30.0))
	_call -= dt
	if d.has("call") and _call <= 0.0:
		_call = float(d.call.get("every", 2.4))
		B.sfx(str(d.call.sfx), {"pos": p, "pitch": float(d.call.get("pitch", 1.0)), "vol": float(d.call.get("vol", 0.8))})
	var there := flat_to(p) < num("r", 5.0) * slack() and absf(P.pos.y - p.y) < num("dy", 9.0)
	if there and P.speed < 0.6 and not P.on_broom and P.grounded:
		if _t <= 0.0:
			B.sfx("swish", {"vol": 0.35, "pitch": 0.6})
		_still = true
		_t += dt
		_warm = minf(1.0, _warm + dt)
	else:
		if _still and _t > 0.6:
			miss()
		_still = false
		_t = maxf(0.0, _t - dt * 2.0)
	if _t >= num("hold", 2.5):
		B.burst("sparkle_hang", p + Vector3(0, 1.2, 0), {"scale": 0.9, "color": Color("#ffe6a8")})
		B.sfx("chime", {"pos": p, "pitch": float(d.get("tone", 1.0)), "vol": 0.9})
		return 1
	return 0


func exit(_how: String) -> void:
	if _loop:
		_loop.stop(0.8)
	_loop = null


func targets() -> Array:
	return [] if d.get("quiet", false) else [place("source")]


func area() -> Dictionary:
	return {"p": place("source"), "r": num("area", 30.0)} if d.get("quiet", false) else {}


func progress() -> String:
	return "%d%%" % int(_t / num("hold", 2.5) * 100.0) if _t > 0.05 else ""


func live() -> bool:
	return _t > 0.05
