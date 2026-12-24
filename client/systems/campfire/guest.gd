extends RefCounted
## An animal that comes to the fire: out of the dark or the grass it walks up, settles where it is warm and looks into the
## flames; when she gets up it goes its way. Which one depends on the land and the hour.

const Life := preload("res://systems/combat/wildlife.gd")
const Little := preload("res://systems/campfire/little.gd")
const FROM := 11.0             # m it comes from
## land or hour → who may come; "" = nobody this time
const WHO := {"night": ["fox", "hedgehog", "owl", ""], "day": ["robin", "robin", "", ""], "woods": ["fox", "owl", "hedgehog", "deer", ""],
	"field": ["hedgehog", "fox", "owl", ""], "shore": ["robin", "", ""], "snow": ["fox", "owl", ""], "high": ["fox", "deer", "owl", ""], "wet": ["frog", "frog", ""]}
## how near the fire each dares, and the clip while it stays (little.gd moves its own)
const PLACE := {"fox": [1.75, "Idle"], "deer": [3.6, "Idle"], "frog": [1.35, "Frog_Idle"], "hedgehog": [1.25, ""], "owl": [1.45, ""], "robin": [1.15, ""]}

var kind := ""
var node: Node3D
var there := false
var _ap: AnimationPlayer
var _path: Array[Vector3] = []
var _i := 0
var _look := Vector3.ZERO
var _speed := 1.0
var _clips: Dictionary
var _now := ""
var _off := false
var _little: Little


## Who comes tonight: a kind or "".
static func pick(land: String, night: bool, rng: RandomNumberGenerator) -> String:
	var row: Array = WHO.get(land, WHO.field) if rng.randf() < 0.6 else WHO["night" if night else "day"]
	var who: String = row[rng.randi() % row.size()]
	if not night:
		return "robin" if who in ["owl", "hedgehog"] else who
	return "hedgehog" if who == "robin" else who


## b: the fire's frame (+z the view); it comes from ahead and to the right, where one sees it come.
static func come(who: String, fire: Vector3, b: Basis):
	var g = new()
	g.kind = who
	if Little.KINDS.has(who):
		g._little = Little.new(who)
		g.node = g._little
		g._speed = Little.KINDS[who].speed
		G.world_root.add_child(g.node)
	else:
		var row: Dictionary = Life.KINDS.get(who, {})
		var path := "res://assets/web/models/refined/%s.glb" % row.get("asset", "")
		var ps = load(path) if ResourceLoader.exists(path) else null
		if not ps is PackedScene:
			return null
		g.node = ps.instantiate()
		Look.apply(g.node, str(row.asset), {"creature": true})
		G.world_root.add_child(g.node)
		g.node.scale = Vector3.ONE * float(row.scale)
		g._clips = row.clips
		g._speed = row.walk
		g._ap = g.node.find_child("AnimationPlayer", true, false)
	g._look = fire
	var near: float = PLACE[who][0]
	var far_: float = Little.KINDS[who].from if g._little else 5.5 if who == "frog" else FROM
	var W = G.sys("world")
	for d: Vector3 in [Vector3(0.62, 0, 0.78) * far_, Vector3(0.60, 0, 0.80) * lerpf(far_, near, 0.55) + Vector3(0.5, 0, 0), Vector3(0.40, 0, 0.92) * near]:
		var p: Vector3 = fire + b * d
		p.y = W.height_at(p.x, p.z)
		g._path.append(p)
		if who == "owl" and g._path.size() < 3:
			continue                                     # (over the bushes)
		if not W.fit(p, 0.3, 0.8) or p.y < W.SEA + 0.1:
			g.node.queue_free()
			return null
	g.node.global_position = g._path[0]
	g.node.rotation.y = atan2(g._path[1].x - g._path[0].x, g._path[1].z - g._path[0].z)
	g._clip(str(g._clips.get("move", "")))
	return g


func _clip(want: String) -> void:
	if _ap == null or _now == want:
		return
	for a in _ap.get_animation_list():
		if str(a).get_slice("|", str(a).get_slice_count("|") - 1) == want:
			_ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
			_ap.play(a, 0.25)
			_now = want
			return


func update(dt: float) -> void:
	if node == null:
		return
	if _i < _path.size() - 1:
		var to := _path[_i + 1]
		var d := to - node.global_position
		d.y = 0.0
		var far := d.length()
		var by_fire := _path[0] if _off else _path[-1]
		var rest := Vector2(by_fire.x - node.global_position.x, by_fire.z - node.global_position.z).length()
		if far < 0.08:
			_i += 1
			return
		var step := minf(far, _speed * dt * (_little.pace(rest) if _little else 1.0))
		var p := node.global_position + d / far * step
		p.y = G.sys("world").height_at(p.x, p.z)
		if _little:
			p.y += _little.lift(rest)
			_little.go(dt, step, rest)
		node.global_position = p
		_turn(atan2(d.x, d.z), dt * 5.0)
		return
	if _off:
		node.queue_free()
		node = null
		return
	if _little:
		_little.stay(dt)
	if not there:
		there = _turn(atan2(_look.x - node.global_position.x, _look.z - node.global_position.z), dt * 3.0)
		_clip(str(PLACE[kind][1]))


func _turn(yaw: float, k: float) -> bool:
	node.rotation.y = lerp_angle(node.rotation.y, yaw, clampf(k, 0.0, 1.0))
	return absf(angle_difference(node.rotation.y, yaw)) < 0.06


## Already there (the hours have gone by).
func settle() -> void:
	if node and _i < _path.size() - 1:
		_i = _path.size() - 1
		node.global_position = _path[-1]
		node.rotation.y = atan2(_look.x - _path[-1].x, _look.z - _path[-1].z)


func leave() -> void:
	if node == null or _off:
		return
	_off = true
	there = false
	_path.reverse()
	_i = 0
	_clip(str(_clips.get("move", "")))


func free_now() -> void:
	if node:
		node.queue_free()
		node = null
