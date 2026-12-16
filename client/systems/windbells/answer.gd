extends RefCounted
## An optional call across the water. A pair of hinge strokes sets
## two signal lamps. An answer arrives after the round trip in air.
const Beacon := preload("res://systems/windbells/beacon.gd")
const FLAG := "wind_lantern_reply"
const FIRST := 0.29
const SECOND := 0.67
const RING := 1.64
const REACH := 2.64
const DIALOGUE := "wind_lantern"
var open := false
var active := false
var _base := Vector3.ZERO
var _door := Vector3.ZERO
var _summit := Vector3.ZERO
var _ring: MeshInstance3D
var _lamps: Array[MeshInstance3D] = []
var _time := 0.0
var _return := 0.0
var _listen := false
var _hold := false
var _remembered := false


func setup(tower: MeshInstance3D, summit: Vector3) -> void:
	_base = tower.global_position
	_door = _base + Beacon.HINGE
	_summit = summit + Vector3.UP * 2.3
	_return = SECOND + 2.0 * _door.distance_to(_summit) / 343.0
	_ring = _part(tower, Beacon.new().knocker(), Beacon.HINGE)
	_ring.name = "Knocker"
	var lens := Beacon.new().jewel()
	for side: float in [1.0, -1.0]:
		var jewel := _part(tower, lens, Beacon.PLAQUE + Vector3(0.104 * side, 0, -0.053))
		_lamps.append(jewel)
	var story = G.sys("story")
	var registry = G.sys("interact")
	if story and story.dialogue and registry:
		story.dialogue.hook("knocker", _stroke)
		registry.add({"pos": _door, "radius": REACH, "enabled": _near, "priority": 1,
			"prompt": _prompt, "on_interact": _read})


static func _part(tower: MeshInstance3D, mesh: ArrayMesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.material_override = tower.material_override
	part.visibility_range_end = 48.0
	part.visibility_range_end_margin = 3.0
	tower.add_child(part)
	return part


func restore(awake: bool, visited: bool) -> void:
	open = awake
	active = false
	_time = 0.0
	_listen = false
	_hold = false
	_remembered = open and visited
	if _ring:
		_ring.rotation.x = 0.0
	for lamp in _lamps:
		lamp.visible = _remembered


func _near() -> bool:
	if not open or active or G.mode != "play":
		return false
	var p = G.sys("player")
	var s = G.sys("story")
	if not p or not p.grounded or p.dead or p.on_broom or not s or s.busy or s.dialogue.active:
		return false
	var d: Vector3 = p.pos - _base
	return d.z < -2.91 and absf(d.y) < 1.15 and Vector2(d.x, d.z - Beacon.HINGE.z).length() <= REACH


func _prompt() -> String:
	return G.t("wind.lamp.repeat" if _remembered else "wind.lamp.read")


func _read() -> void:
	if not _near():
		return
	if _remembered:
		_start()
		return
	_listen = false
	G.sys("story").dialogue.play(DIALOGUE, {"skippable": true, "narration": _shot})


func _stroke(arg: String, ctx: Dictionary) -> void:
	if ctx.id != DIALOGUE or not open:
		return
	if arg == "listen":
		_listen = true
		_hold = false
	elif arg == "tap":
		_start()
		_hold = not ctx.skipped
		_remembered = true
		var sv = G.sys("save")
		sv.set_flag(FLAG)
		if sv.started and not sv.disabled:
			sv.write(true)


func _shot() -> Dictionary:
	if _listen:
		# Across the water from the lantern. A local focus keeps the
		# camera check on this side of the distant headland.
		var eye := _base + Vector3(3.21, 12.33, -5.51)
		var aim := eye.move_toward(_summit - Vector3.UP * 6.0, 9.0)
		return {"eye": eye, "aim": aim, "fov": 8.6, "wide": true}
	var side := -1.0 if G.sys("player").pos.x > _base.x else 1.0
	return {"eye": _base + Vector3(side * 0.88, 2.279, -5.79),
		"aim": _base + Vector3(side * 0.127, 1.753, -3.933), "fov": 38.0, "object_only": true}


func _start() -> void:
	active = true
	_time = 0.0


func _hit(i: int) -> void:
	_lamps[i].visible = true
	var audio = G.sys("audio")
	if audio:
		audio.sfx("hit_wood", {"pos": _door, "vol": 0.69, "pitch": 0.83 + 0.084 * i})
		audio.sfx("hit_metal", {"pos": _door, "vol": 0.21, "pitch": 1.15 - 0.065 * i})


## Sweep across the impact times. A slow frame should not lose a tap.
func tick(dt: float, p: Vector3) -> void:
	var from := _time
	_time += dt
	# Don't answer off screen if a reader lingers on the second line.
	if _hold and G.mode == "talk":
		_time = minf(_time, _return - 0.33)
	var t := _time if _time < FIRST else _time - (SECOND - FIRST)
	var arc := 0.982 * sin(PI * pow(clampf(t / FIRST, 0.0, 1.0), 1.41))
	_ring.rotation.x = arc
	if from < FIRST and _time >= FIRST:
		_hit(0)
	if from < SECOND and _time >= SECOND:
		_hit(1)
	if from < _return and _time >= _return:
		var audio = G.sys("audio")
		if audio and p.distance_squared_to(_door) < 96.0 * 96.0:
			audio.sfx("bell_small", {"pos": p.move_toward(_summit, 9.0), "vol": 0.94, "pitch": 0.93})
	if _time >= _return + RING:
		active = false
		_ring.rotation.x = 0.0


func flash() -> float:
	return clampf((_time - _return) / RING, 0.0, 1.0)
