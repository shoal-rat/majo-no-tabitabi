extends "res://systems/byways/objective.gd"
## spin — bring one of the hill's sails to its own pace with gusts: {i (0-2), hold = 5 s, safe? (a mended sail does not
## tear), keep (the variable that says it has found it)}. The mills themselves are marks/mills.gd; the ring round the hub is
## blue (too slow), gold (right) or red (too fast). Pushed far beyond, the cloth tears (-1).

var _t := 0.0


func _m():
	return B.marks.piece("mills", "mills")


func enter(_restore: bool) -> void:
	if float(run.vars.get(str(d.keep), 0.0)) > 0.0:
		_t = num("hold", 5.0) + 1.0


func tick(dt: float, near: bool) -> int:
	if _t > num("hold", 5.0):
		return 1
	var m = _m()
	if not near or m == null or m.hub(int(d.i)) == Vector3.INF:
		return 0
	var i := int(d.i)
	hear(m.hub(i), 45.0)
	if not m.free[i]:
		m.release()
	var s: int = m.state(i)
	_t = _t + dt if s == 0 else maxf(0.0, _t - dt * 0.7)
	var k := clampf(_t / (num("hold", 5.0) / slack()), 0.0, 1.0)
	var past := clampf((m.w[i] - m.BAND[i][1]) / (m.TEAR[i] - m.BAND[i][1]), 0.0, 1.0)
	m.ring(i, m.BLUE.lerp(m.GOLD, clampf(m.w[i] / m.BAND[i][0], 0.0, 1.0) ** 3.0) if s < 0 else (m.GOLD if s == 0 else m.GOLD.lerp(m.RED, 0.35 + 0.65 * past)), k)
	if m.w[i] > m.TEAR[i]:
		if d.get("safe", false):
			m.w[i] = m.BAND[i][1]
		else:
			B.sfx("tear", {"pos": m.hub(i), "vol": 1.0})
			B.burst("pages", m.hub(i), {"scale": 1.6})
			m.tear(i)
			run.vars["torn"] = float(i)
			return -1
	if k >= 1.0:
		m.hold(i)
		m.ring(i, null)
		run.vars[str(d.keep)] = 1.0
		B.sfx("chime", {"pos": m.hub(i), "pitch": m.NOTE[i] * 1.2, "vol": 1.0})
		B.burst("sparkle_hang", m.hub(i), {"scale": 1.8, "color": m.GOLD})
		return 1
	return 0


func on_event(name: String, e: Dictionary) -> void:
	var m = _m()
	if name != "spell:cast" or m == null or m.hub(int(d.i)) == Vector3.INF:
		return
	if gust_hits(e, m.hub(int(d.i)), 7.5, 34.0):
		m.push(int(d.i))
		B.sfx("whoosh", {"pos": m.hub(int(d.i)), "vol": 0.6, "pitch": 0.8})
		if m.state(int(d.i)) > 0:
			miss()


func exit(_how: String) -> void:
	var m = _m()
	if m:
		m.ring(int(d.i), null)


func targets() -> Array:
	var m = _m()
	var h: Vector3 = m.hub(int(d.i)) if m else Vector3.INF
	return [h - Vector3(0, 1.6, 0)] if h != Vector3.INF else [place("at")]


func progress() -> String:
	var m = _m()
	if m == null:
		return ""
	var s: int = m.state(int(d.i))
	return B.tt("ui.spin." + ("slow" if s < 0 else ("right" if s == 0 else "fast")))


func live() -> bool:
	return true
