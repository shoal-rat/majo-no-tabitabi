extends Node3D
## rider — somebody on a broom who belongs to no cast: the child from the roofs who races her, the letter carrier of the ring courses, and
## the pale shape that flies her own best run once more. The body is loaded in the background; until it is there the broom flies alone.
##   Rider.make({asset, file (under assets/web/models/), tint? [[material regex, "#colour"]], scale? = 1, pale? (a ghost of that colour),
##              foot? (no broom: somebody who stands there), clip? = "sit_broom"})
##   → add it to the tree, then fly(p, v, dt) every frame: she sits at p, looks along v, leans into her turns · wait(p, to, dt) hovers.

const Travellers := preload("res://systems/errands/travellers.gd")
const PALE := preload("res://systems/byways/pale.gdshader")
const DIR := "res://assets/web/models/"

var actor: Actor
var _d: Dictionary
var _seat: Node3D
var _broom: Node3D
var _yaw := 0.0
var _bank := 0.0
var _pitch := 0.0
var _t := 0.0


static func make(d: Dictionary) -> Node3D:
	var r = load("res://systems/byways/rider.gd").new()
	r._d = d
	return r


func _ready() -> void:
	_seat = Node3D.new()
	add_child(_seat)
	_seat.scale = Vector3.ONE * float(_d.get("scale", 1.0))
	if not _d.get("foot", false):
		_broom = PlayerProps.broom()
		_broom.position = Broom.SEAT
		_seat.add_child(_broom)
		_fade(_broom)
	var path := DIR + str(_d.file)
	if ResourceLoader.exists(path):
		ResourceLoader.load_threaded_request(path)


func _process(dt: float) -> void:
	_t += dt
	if actor != null:
		return
	var path := DIR + str(_d.file)
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
		return
	ResourceLoader.load_threaded_get(path)
	actor = Actor.create(str(_d.asset), path)
	if actor == null:
		set_process(false)
		return
	actor.use_pose_palette()
	_seat.add_child(actor)
	var tint: Array = []
	for r in _d.get("tint", []):
		tint.append([r[0], int(Color(str(r[1])).to_rgba32() >> 8), true])
	Travellers.paint(actor, tint)
	actor.fidgets = false
	actor.play(str(_d.get("clip", "sit_broom")))
	_fade(actor)


## A ghost has one thin colour of its own, a little denser at the edges.
func _fade(n: Node3D) -> void:
	if not _d.has("pale"):
		return
	var m := ShaderMaterial.new()
	m.shader = PALE
	m.set_shader_parameter("tone", Color(str(_d.pale)))
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = m
		mi.material_overlay = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func fly(p: Vector3, v: Vector3, dt: float) -> void:
	global_position = p
	var flat := Vector2(v.x, v.z).length()
	if flat > 0.3:
		var yaw := atan2(v.x, v.z)
		var turn := wrapf(yaw - _yaw, -PI, PI)
		_yaw += turn * minf(1.0, dt * 6.0)
		_bank = lerpf(_bank, clampf(-turn * 1.4, -0.6, 0.6), minf(1.0, dt * 4.0))
		_pitch = lerpf(_pitch, clampf(-atan2(v.y, flat) * 0.6, -0.6, 0.6), minf(1.0, dt * 4.0))
	rotation = Vector3(_pitch, _yaw, _bank)


## In the air on the spot, her eyes on `to`.
func wait(p: Vector3, to: Vector3, dt: float) -> void:
	global_position = p + Vector3(0, 0.10 * sin(_t * 1.7), 0)
	_yaw += wrapf(atan2(to.x - p.x, to.z - p.z) - _yaw, -PI, PI) * minf(1.0, dt * 3.0)
	_bank = lerpf(_bank, 0.05 * sin(_t * 1.1), minf(1.0, dt * 3.0))
	_pitch = lerpf(_pitch, 0.0, minf(1.0, dt * 3.0))
	rotation = Vector3(_pitch, _yaw, _bank)
