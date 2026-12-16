extends RefCounted
## One optional request pinned outside the inn. Independent of the exam
## board inside, the main tracker and the five travelling errands.
const Notice := preload("res://systems/errands/bulletin.gd")
const Lane := preload("res://systems/errands/book_lane.gd")
const Martins := preload("res://systems/errands/martins.gd")
const Frontage := preload("res://systems/errands/shop_lane.gd")
# Wall anchors along the two trades, the alley and its return.
const BAY := [
	Vector4(-2109.376, 30, -544, 1.79765),
	Vector4(-2106.399, 30, -544, -1.249),
	Vector4(-2112, 30, -557.005, -0.947),
	Vector4(-2110.572, 30, -540.332, 0.226799),
	Vector4(-2103.998, 30, -542.269, 0.321751),
	Vector4(-2110.656, 30, -554.732, 0.083)
]
const KEY := "inn_martins"
const BOARD := Vector3(-2114.86, 30.078, -504.242)
const TURN := Vector3(-2107.14, 30.00, -541.15)
const EAVE := Vector3(-2108.65, 30.00, -556.553)
const YAW := 0.624
const FRONT := Vector3(0.584, 0, 0.812)
const DIST := 144.0

var E
var root: Node3D
var mat: Material
var notice: Node3D
var thank_you: Node3D
var parcel: Node3D
var brace: Node3D
var birds
var status := ""
enum Stage { ROOF, SHAWL, BOXES, NEST, FIRST_LINE, NEXT_LINE, VINES, STREET, DONE }
var _stage := Stage.ROOF
var _woodwork: Lane
var _roof: Node3D
var _kit: Frontage
var _bay := 0
var _version := 0
var _lift := 1.0
var _telling := false
var _heard := false
var _visiting := 0.0


func _init(errands) -> void:
	E = errands
	var actions = G.sys("interact")
	if actions:
		actions.add({"pos": BOARD, "priority": -2, "radius": 2.34, "enabled": _can_read,
			"prompt": _paper_prompt, "on_interact": _read})
		# Aim for the outer lip. From a normal stop just past the
		# corner the origin behind the wood is another 70 cm away.
		actions.add({"pos": EAVE + FRONT * 0.70, "priority": -2, "radius": 2.79, "enabled": _can_visit,
			"prompt": _roof_prompt, "on_interact": _visit})


func restore() -> void:
	_version += 1
	_visiting = 0.0
	_heard = false
	_lift = 1.0
	_telling = false
	var sv = G.sys("save")
	var value = sv.flags().get(KEY, "") if sv else ""
	status = value if value is String and value in ["out", "home"] else ""
	_show_status()


func _write(next: String) -> void:
	var sv = G.sys("save")
	if not sv:
		return
	status = next
	sv.set_flag(KEY, next)
	E.dirty()
	E.save_quiet()
	_show_status()


func _show_status() -> void:
	if notice:
		notice.visible = status != "home"
		thank_you.visible = status == "home"
		parcel.visible = status.is_empty()
	if brace:
		brace.visible = status == "home"
		birds.settled(brace.visible, _lift >= 1.0)
		_raise(0.0)


func mark_route(pins: Array) -> void:
	if status == "out":
		pins.append({"x": TURN.x, "z": TURN.z, "icon": "side", "kind": "quest",
			"color": E.MARK_ACTIVE, "label": G.t("guild.map")})


func add_keepsake(items: Array) -> void:
	if not status.is_empty():
		items.append({"id": KEY, "name": G.t("guild.title" if status == "out" else "guild.memory"),
			"text": G.t("guild.route" if status == "out" else "guild.end")})


func comment(id: String) -> String:
	if status.is_empty() or id not in ["doorhost", "porter", "loaves"]:
		return ""
	return G.t("guild." + id + "." + status)


func _reach(at: Vector3, front: Vector3) -> bool:
	var p = G.sys("player")
	var story = G.sys("story")
	if _telling or not p or not p.grounded or p.dead or p.on_broom or not story or not story.dialogue \
			or not E.can_talk() or not root or not root.visible:
		return false
	var d: Vector3 = p.pos - at
	return absf(d.y) < 1.08 and d.dot(front) > 0.15


func _can_read() -> bool:
	return notice and _reach(BOARD, Vector3.BACK)


func _can_visit() -> bool:
	return brace and _reach(EAVE, FRONT)


func _paper_prompt() -> String:
	if status == "home":
		return G.t("guild.reply")
	return G.t("guild.letter" if status == "out" else "guild.board")


func _roof_prompt() -> String:
	if status == "home":
		return G.t("guild.visit")
	return G.t("guild.fit" if status == "out" else "guild.clue")


func _read() -> void:
	if not _can_read():
		return
	var session := _version
	var tale := "guild.offer" if status.is_empty() else ("guild.thanks" if status == "home" else "guild.follow")
	E.sfx("paper", {"pos": BOARD + Vector3.UP * 1.6, "vol": 0.62})
	_telling = true
	var result: Dictionary = await G.sys("story").dialogue.play(tale, {"narration": _board_view, "skippable": true})
	if session != _version:
		return
	_telling = false
	if status.is_empty() and not result.aborted and not result.skipped and result.choice == 1:
		_write("out")
		E.sfx("ui_page", {"vol": 0.56})
		E.toast(G.t("guild.route"), {"dur": 7.0, "icon": "side"})


func _visit() -> void:
	if not _can_visit():
		return
	var session := _version
	var tale := "guild.nest" if status == "home" else "guild.trace"
	_telling = true
	if status == "out":
		# Commit the visible action once, before the optional caption.
		tale = "guild.return"
		_lift = 0.0
		_write("home")
		_visiting = 1.52
	elif status == "home":
		_visiting = 0.32
	await G.sys("story").dialogue.play(tale, {"narration": _nest_view, "skippable": true})
	if session == _version:
		_telling = false


func _board_view() -> Dictionary:
	return {"eye": BOARD + Vector3(-0.27, 1.66, 1.73), "aim": BOARD + Vector3(0, 1.35, 0.16),
		"object_only": true, "fov": 48.0}


func _nest_view() -> Dictionary:
	var frame := Basis(Vector3.UP, YAW)
	var near := status == "home" and _lift >= 1.0
	var eye := Vector3(0.346, 2.158, 1.937) if near else Vector3(0.47, 1.81, 2.11)
	var aim := Vector3(0, 2.026 if near else 2.008, 0.36)
	return {"eye": EAVE + frame * eye, "aim": EAVE + frame * aim,
		"object_only": true, "fov": 35.2 if near else 43.0}


func _raise(dt: float) -> void:
	var was := _lift
	_lift = minf(1.0, _lift + dt * 1.09)
	var ease := smoothstep(0.0, 0.86, _lift)
	var back := smoothstep(0.29, 0.88, _lift)
	var hook := smoothstep(0.81, 1.0, _lift)
	brace.position = Vector3(0, -0.657 * (1.0 - ease) + 0.018 * (1.0 - hook), 0.311 * (1.0 - back))
	brace.rotation.z = 0.085 * (1.0 - ease)
	if was < 0.91 and _lift >= 0.91:
		E.sfx("hit_wood", {"pos": EAVE + Vector3.UP * 2.1, "vol": 0.55, "pitch": 1.28})


func tick(dt: float, p: Vector3) -> void:
	var near := p.distance_squared_to(BOARD) < DIST * DIST or p.distance_squared_to(EAVE) < DIST * DIST
	if root and root.visible != near:
		root.visible = near
	if not near:
		return
	if not root:
		_board()
		return
	if _stage != Stage.DONE:
		_dress()
	if not brace:
		return
	if _lift < 1.0:
		_raise(dt)
	var to_roof := p.distance_squared_to(EAVE)
	if to_roof < 64.0 * 64.0:
		birds.tick(dt)
	var perch := EAVE + FRONT * 0.56 + Vector3.UP * 2.13
	if status == "out" and not _heard and to_roof < 10.85 * 10.85:
		_heard = true
		E.sfx("martin", {"pos": perch, "pitch": 1.035})
	if _visiting > 0.0:
		_visiting -= dt
		if _visiting <= 0.0:
			E.sfx("martin", {"pos": perch, "vol": 0.57, "pitch": 0.914})


func _model(parent: Node3D, g, limit := 64.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = g.build()
	m.material_override = mat
	m.visibility_range_end = limit
	parent.add_child(m)
	return m


func _board() -> void:
	root = Node3D.new()
	root.name = "BookLane"
	E.root.add_child(root)
	mat = G.sys("world").details.material()
	var frame := Notice.new()
	frame.mount()
	var board := _model(root, frame, 86.0)
	board.position = BOARD
	frame.bounds(board)
	var paper := Notice.new()
	paper.sheet(false)
	notice = _model(board, paper, 46.0)
	var art := Notice.new()
	art.sheet(true)
	thank_you = _model(board, art, 46.0)
	var post := Notice.new()
	post.package()
	parcel = _model(board, post, 46.0)
	_show_status()


## A section per frame, batched into the same final meshes. In a fresh
## district the two interactions are available before the shop signs.
func _dress() -> void:
	match _stage:
		Stage.ROOF:
			_woodwork = Lane.new()
			_woodwork.roof()
			_stage = Stage.SHAWL
		Stage.SHAWL:
			_woodwork.hanging()
			_stage = Stage.BOXES
		Stage.BOXES:
			_woodwork.boxes()
			_roof = _model(root, _woodwork, 78.0)
			_roof.position = EAVE
			_roof.rotation.y = YAW
			_woodwork.bounds(_roof)
			_woodwork = null
			birds = Martins.new()
			birds.setup(_roof, mat)
			_stage = Stage.NEST
		Stage.NEST:
			var baskets := Martins.new()
			baskets.cups()
			brace = _model(_roof, baskets, 46.0)
			_show_status()
			_stage = Stage.FIRST_LINE
		Stage.FIRST_LINE:
			_woodwork = Lane.new()
			_woodwork.drying(false)
			_stage = Stage.NEXT_LINE
		Stage.NEXT_LINE:
			_woodwork.drying(true)
			_stage = Stage.VINES
		Stage.VINES:
			_woodwork.vines()
			_model(root, _woodwork, 74.0).position = TURN
			_woodwork = null
			_stage = Stage.STREET
		Stage.STREET:
			_frontage()


func _frontage() -> void:
	if not _kit:
		_kit = Frontage.new()
		if _bay < 3:
			_kit.facade(_bay)
			return
	_kit.frontage(_bay)
	var house := _model(root, _kit, 56.0)
	var origin: Vector4 = BAY[_bay]
	house.position = Vector3(origin.x, origin.y, origin.z)
	house.rotation.y = origin.w
	_kit.stops(_bay, house)
	_kit = null
	_bay += 1
	if _bay == BAY.size():
		_stage = Stage.DONE
