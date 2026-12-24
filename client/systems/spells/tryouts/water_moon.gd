extends "res://systems/spells/tryouts/spot.gd"
## Where moon magic comes from: on a clear night a second moon lies in the reed tarn, a hand's breadth under the surface.
## It drifts in the middle and goes to pieces when somebody walks about; to a witch who stands still by the edge it comes
## of its own accord, and then she may reach for it.

const STILL := 1.6             # s it lies before her until she may reach
const OUT := 3.6               # m from the water's edge: clear of the stones and the reeds there

var calm := 0.0
var pos := Vector3.ZERO
var taken := false
var _t := 0.0
var _disc: MeshInstance3D
var _light = null
var _prompt = null
var _shy := false


func _setup(_row: Dictionary) -> void:
	art = "moon"
	key = "water_moon"
	icon = "moon"
	var r: Dictionary = A.D.get("tarn", {})
	if not r.is_empty():
		at = Vector3(float(r.x), 0, float(r.z))


func marker():
	return null                    # nobody pins a reflection to a map


static func clear_night() -> bool:
	var w = G.sys("weather")
	return w != null and float(w.state.night) > 0.62 and float(w.state.cover) < 0.58 and float(w.state.rain) < 0.05


func wanted() -> bool:
	return at.is_finite() and not A.knows(art) and (clear_night() or A.busy)


func build() -> void:
	taken = false
	calm = 0.0
	_t = 0.0
	_shy = false
	var W = G.sys("world")
	at.y = W.water_level_at(at.x, at.z) if W else 0.0
	pos = at
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * 3.4
	qm.orientation = PlaneMesh.FACE_Y
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://systems/spells/tryouts/water_moon.gdshader")
	sm.render_priority = 2
	_disc = piece(qm, sm, pos)
	var E = G.sys("elements")
	if E:
		_light = E.add_light({"pos": pos + Vector3(0, 0.9, 0), "radius": 7.5, "intensity": 0.55, "show": true, "color": Color("bcd4ff")})
	var I = G.sys("interact")
	if I:
		_prompt = I.add({"get_pos": func(_o): return pos + Vector3(0, 0.5, 0) if ripe() else null, "radius": 6.4, "priority": 3,
			"enabled": ripe, "prompt": func(): return G.t("client.arts.moon.prompt"), "on_interact": _reach})


func ripe() -> bool:
	return root != null and _t >= STILL and not A.busy and not A.knows(art)


func _reach() -> void:
	A.catch_moon()


func clear() -> void:
	var E = G.sys("elements")
	if E and _light:
		E.remove_light(_light)
	_light = null
	var I = G.sys("interact")
	if I and _prompt:
		I.remove(_prompt)
	_prompt = null
	super()


func tick(dt: float, P) -> void:
	if taken:
		_disc.visible = false
		if _light:
			_light.pos = P.pos + Vector3(0, -40, 0)
		return
	var d := Vector2(P.pos.x - at.x, P.pos.z - at.z)
	var by: bool = d.length() < float(A.D.tarn.rim) + 5.0
	var still: bool = by and P.grounded and P.speed < 0.15 and P.dodge_t <= 0.0
	var goal := at + Vector3(sin(time * 0.21) * 1.7, 0, cos(time * 0.17) * 1.3)
	if A.busy:
		still = true
	if still and d.length() > 0.5:
		var n := d.normalized() * minf(d.length() - 0.9, float(A.D.tarn.water) - OUT)
		goal = at + Vector3(n.x, 0, n.y)
	elif by and calm > 0.7 and not still:
		S.sfx("splash", pos, 0.25)
		if not _shy:
			_shy = true
			A._toast(G.t("client.arts.moon.shy"), "eye")
	calm = move_toward(calm, 1.0 if still else (0.0 if by else 0.55), dt * (0.42 if still else 2.4))
	pos = pos.move_toward(goal, dt * (0.25 + 1.9 * calm * minf(1.0, pos.distance_to(goal))))
	_t = _t + dt if still and calm > 0.9 and pos.distance_to(goal) < 0.35 else 0.0
	_disc.position = pos + Vector3(0, 0.035, 0)
	_disc.rotation.y = P.yaw
	if _light:
		_light.pos = pos + Vector3(0, 0.9, 0)
	MvDrawParam.put(_disc, &"moon", Vector4(smoothstep(0.0, 1.2, time), calm, 0, 0))
