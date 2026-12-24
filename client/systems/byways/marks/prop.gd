extends "res://systems/byways/marks/piece.gd"
## prop — a thing that stays: {file (sculpt) | fn (props.gd; arg?), at, face?, toward? "star" (it points at one), size?,
## col? [r, h] (solid), night? (seen from dusk to dawn only), light? [colour, energy, reach, height], look? "script" (a key
## to look at it), lie? (flat on the slope), afloat? (it rides on the water, `draft` m deep)}.

var _node: Node3D
var _lamp
var _night_t := 0.0


func build() -> void:
	var at := Places.at(d.at)
	if not at.is_finite():
		return
	_node = Props.make(str(d.fn), d.get("arg")) if d.has("fn") else TrialSculpt.make(str(d.file), {"k": float(d.get("lod", 1.0))})
	if _node == null:
		return
	if d.get("afloat", false):
		at.y -= float(d.get("draft", 0.2))
	add(_node, at, star_yaw(at, Places.yaw(d.at, float(d.get("face", 0.0)))) if d.has("toward") else Places.yaw(d.at, float(d.get("face", 0.0))), float(d.get("size", 1.0)))
	if d.get("lie", false):
		_node.basis = lie(at) * _node.basis
	if d.has("col"):
		Props.WP.collider(root, at, float(d.col[0]), at.y - 0.3, at.y + float(d.col[1]), id)
	if d.has("look"):
		hot(at + Vector3(0, 0.8, 0), str(d.get("prompt", "look")), func(): B.say_soon(str(d.look)))


func tick(dt: float) -> void:
	if _node and d.get("afloat", false):
		var water = G.sys("water")
		var p := _node.global_position
		_node.global_position.y = lerpf(p.y, (water.surface_at(p.x, p.z) if water else 0.0) - float(d.get("draft", 0.2)), 1.0 - exp(-dt * 3.0))
		_node.rotation.x = 0.03 * sin(B.time * 0.9)
		_node.rotation.z = 0.045 * sin(B.time * 1.23)
	_night_t -= dt
	if _night_t > 0.0 or _node == null:
		return
	_night_t = 1.0
	var n := night()
	if d.get("night", false):
		_node.visible = n > 0.3
	if d.has("light"):
		if n > 0.3 and _lamp == null:
			_lamp = light(_node.global_position + Vector3(0, float(d.light[3]), 0), Color(str(d.light[0])), float(d.light[1]), float(d.light[2]))
		elif n <= 0.3 and _lamp:
			_lamp.remove()
			_held.erase(_lamp)
			_lamp = null
