extends RefCounted
## Ordinary journey saves store the safe ground below a flight. A guided
## lesson additionally records a hovering return on the *same* stretch.
## This does not grant abilities or let an old height defeat new scenery.

const KEY := "flight_return"


static func capture(p,v,st: Dictionary) -> void:
	if not p or not (v is Dictionary) or str(v.get("kit_step","")) != str(st.id):
		return
	if p.on_broom and not p.broom.braking and not p.wind_landing and not p.dead:
		v[KEY] = {"height":snappedf(p.pos.y,0.01),"heading":snappedf(p.broom.heading,0.001)}
	else:
		# An intentional landing differs from a pre-feature save.
		v[KEY] = false


static func restore(p,v,st: Dictionary,points: PackedVector3Array) -> bool:
	if not p or not (v is Dictionary) or str(v.get("kit_step","")) != str(st.id):
		return false
	var i := int(v.get("next",0))
	if i < 0 or i >= points.size() or v.get("ok",false):
		return false
	var to := points[i]
	var from := points[i-1] if i > 0 else to
	if not from.is_finite() or not to.is_finite():
		return false
	var pos: Vector3 = p.pos
	var line := Vector2(to.x-from.x,to.z-from.z)
	var off := Vector2(pos.x-from.x,pos.z-from.z)
	var along := clampf(off.dot(line)/maxf(0.001,line.length_squared()),0.0,1.0)
	var miss := (off-line*along).length()
	var sample = v.get(KEY)
	if v.has(KEY):
		if not (sample is Dictionary) or not (sample.get("height") is float or sample.get("height") is int) \
				or not (sample.get("heading") is float or sample.get("heading") is int):
			return false
		var h := float(sample.height)
		if miss > 46.0 or h > maxf(to.y,from.y)+32.0:
			return false
		return p.resume_hover(h,float(sample.heading))
	# Existing saves have only the ground position. On the high sections
	# interpolate between two known points without advancing the counter.
	if i == 0 or miss > 16.0:
		return false
	var expected := lerpf(from.y,to.y,along)
	if expected-pos.y < 8.0:
		return false
	return p.resume_hover(expected,atan2(to.x-pos.x,to.z-pos.z))
