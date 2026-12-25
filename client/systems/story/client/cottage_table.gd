extends RefCounted
## Set the breakfast table, lend out the empty jar and show it again
## when the five escape. Only the current story step owns the performance.
const Breakfast := preload("res://systems/story/client/cottage_breakfast.gd")
const Glass := preload("res://systems/story/client/cottage_glass.gdshader")
const U := Vector3.UP
const PUPIL := Vector3(0, 0, 0.762)
const CAP := Vector3(0, 0.271, 0)
const RUN := 1.76
const FAN := [-2.15, 1.95, -0.61, 0.75, 0.065]

var root: Node3D
var dishes: MeshInstance3D
var cups: MeshInstance3D
var plate := preload("res://systems/story/client/table_action.gd").new()
var jar: MeshInstance3D
var lid: MeshInstance3D
var setting: MeshInstance3D
var clock := -1.0
var exits: Array[MeshInstance3D] = []
var _paint: ShaderMaterial


func build(table: Node3D, porch: Node3D) -> void:
	root = table
	var boards := Breakfast.new()
	boards.boards()
	boards.bench(Vector3(0, 0, -0.84), 0.692, false)
	boards.bench(PUPIL, 1.118, false)
	setting = boards.put(table, "Trestles")
	var body := Breakfast.timber(table, "DiningTable")
	Breakfast.shape(body, Vector3(0, 0.395, 0), Vector3(1.456, 0.798, 0.818))
	Breakfast.shape(body, Vector3(0, 0.23, -0.84), Vector3(0.662, 0.465, 0.324))
	Breakfast.shape(body, PUPIL + U * 0.23, Vector3(1.11, 0.465, 0.324))
	Look.grass_hold(table, Vector3(0.807, 0.032, 1.061))
	var seat := Breakfast.new()
	seat.bench(Vector3.ZERO, 1.6, true)
	seat.put(porch, "Spindles")
	var bench := Breakfast.timber(porch, "WinterSeat")
	Breakfast.shape(bench, Vector3(0, 0.23, 0), Vector3(1.577, 0.465, 0.375))
	Breakfast.shape(bench, Vector3(0, 0.706, -0.204), Vector3(1.576, 0.486, 0.062))
	Look.grass_hold(porch, Vector3(0.841, 0.04, 0.309))
	var pair := Breakfast.new()
	pair.pair()
	cups = pair.put(table, "TeaForTwo")
	var china := Breakfast.new()
	china.setting()
	dishes = china.put(table, "YesterdaysBread")
	plate.place(dishes, Vector3.ZERO)


func share(player) -> bool:
	if not player is PlayerSystem or not is_instance_valid(root):
		return false
	var seat := root.to_global(PUPIL + U * 0.064)
	var gaze := root.global_position - seat
	return player.stage_seat(seat, atan2(gaze.x, gaze.z))


func _make_jar() -> void:
	if jar:
		return
	var edge := Breakfast.new()
	edge.rim()
	jar = edge.put(root, "DayFour")
	jar.add_to_group(&"dialogue_foreground")
	jar.position = U * (Breakfast.TOP + 0.003)
	var cork := Breakfast.new()
	cork.stopper()
	lid = cork.put(jar, "Lid")
	lid.position = CAP
	var side := Breakfast.new()
	side.glass()
	var glaze := ShaderMaterial.new()
	glaze.shader = Glass
	var glass := side.put(jar, "BlownGlass", glaze)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func serve(day: String) -> void:
	if day == "c_e1_day4" and jar:
		jar.position = Vector3(-0.585, Breakfast.TOP + 0.003, -0.06)      # at the table's end, before nobody's face
		dishes.show()
		cups.show()
	elif day == "c_e1_day9":
		dishes.position = plate.SLIDE


func stage(id: String) -> void:
	plate.clear()
	clock = -1.0
	var present := id == "c_e1_day4" or id == "c_e1_geckos"
	if present:
		_make_jar()
	if jar:
		jar.position = U * (Breakfast.TOP + 0.003)
		jar.visible = present
		lid.transform = Transform3D(Basis.IDENTITY, CAP)
	for n in exits:
		n.visible = false
	dishes.visible = not present
	cups.visible = dishes.visible


func take() -> void:
	if jar:
		jar.visible = false


## Re-use the exact models from the hunt. Their five little golden moths
## stay behind at the hiding places. No animals or targets are respawned.
func bring_back(animals: Array) -> void:
	_make_jar()
	jar.show()
	if exits.is_empty() and animals.size() == FAN.size():
		var mesh: Mesh = animals[0].node.mesh
		_paint = mesh.surface_get_material(0).duplicate()
		_paint.set_shader_parameter("quiet", true)
		for i in FAN.size():
			var n := MeshInstance3D.new()
			n.mesh = mesh
			n.material_override = _paint
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			jar.add_child(n)
			exits.append(n)
	for i in exits.size():
		var n := exits[i]
		n.visible = true
		n.position = _inside(i)
		n.rotation = Vector3(0, FAN[i], 0)
		n.scale = Vector3.ONE * 0.52


func _inside(i: int) -> Vector3:
	return Vector3(0, 0.065 + 0.031 * i, 0)


## The narrator mentions the lid. Send the first one out immediately.
## Reading quickly, skipping or reloading never waits for the others.
func release() -> Dictionary:
	clock = 0.0
	var p := jar.global_position
	return {"eye": p + Vector3(0.549, 0.76, 0.788), "aim": p + U * 0.20, "fov": 44.0}


func tick(dt: float) -> void:
	if clock < 0.0:
		return
	clock += dt
	var t := smoothstep(0.0, 0.59, clock)
	lid.position = CAP.lerp(Vector3(0.423, 0.029, -0.159), t) + U * (0.162 * sin(PI * t))
	lid.rotation = Vector3(0.14 * sin(PI * t), t * -2.97, -0.84 * sin(PI * t))
	if _paint:
		_paint.set_shader_parameter("clock", clock * 4.7)
	for i in exits.size():
		_run(exits[i], i)
	if clock > RUN:
		clock = -1.0


func _run(n: MeshInstance3D, i: int) -> void:
	var age := clock - (0.198 + 0.093 * (4 - i))
	if age <= 0.0:
		return
	var angle: float = FAN[i]
	var d := Vector3(sin(angle), 0, cos(angle))
	# Gather at the mouth, leap onto the linen, then dive off the edge.
	var lift := smoothstep(0.0, 0.22, age)
	var leap := smoothstep(0.19, 0.436, age)
	var run := smoothstep(0.362, 0.69, age)
	var drop := clampf((age - 0.587) / 0.347, 0.0, 1.0)
	var reach := minf(0.99 / maxf(0.01, absf(d.x)), 0.59 / maxf(0.01, absf(d.z)))
	var radius := 0.075 * lift + 0.185 * leap + (reach - 0.26) * run + drop * 0.38
	var h := lerpf(_inside(i).y, 0.324, lift) + 0.055 * sin(PI * lift)
	h += 0.105 * sin(PI * leap) - 0.319 * leap + 0.017 * sin(PI * run)
	h -= drop * drop * 0.795
	n.rotation = Vector3(-1.087 * sin(PI * lift) + 0.73 * sin(PI * leap) + 1.06 * drop, angle + 0.104 * sin(31.0 * age), 0)
	n.scale = Vector3.ONE * (0.52 + 0.44 * leap)
	n.position = d * radius + U * h
	n.visible = drop < 1.0
