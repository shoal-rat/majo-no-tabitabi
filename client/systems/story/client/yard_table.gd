extends "res://systems/story/client/cottage_breakfast.gd"
## The family table is already in the street when the prologue starts.
## Keep the place settings, the solid wood and the authored seats in the
## same local space. No interaction or save schema change.
const POST := Vector3(1.25, 0, -0.20)
const BULB := Vector3(0.84, 2.14, -0.20)
const HEIGHT := 0.476
const MEAL := preload("res://systems/story/client/cottage_breakfast.gd")


const Action := preload("res://systems/story/client/table_action.gd")
var cups := {}
var _raised := false
var _root: Node3D


func seat(p) -> bool:
	_raised = false
	if not p is PlayerSystem or not is_instance_valid(_root):
		return false
	return p.stage_seat(_root.to_global(Vector3(-0.42, 0.064 + HEIGHT - SEAT, 0.78)), PI)


## Use the scripted toast as the cue. A skipped line never starts a
## performance. No translated text, line index or voice duration is used.
func serve(who: String, act, actor) -> bool:
	if who == "father" and act == "cheer":
		_raised = true
		return cups.father.start(actor, "raise")
	if _raised and who == "mother":
		return cups.mother.start(actor, "raise", -1.0)
	if _raised and who == "elaina":
		_raised = false
		return cups.elaina.start(actor, "sip", -1.0)
	return false


func tick(dt: float) -> void:
	for id in cups:
		if cups[id].time >= 0.0:
			cups[id].tick(dt)


func clear() -> void:
	_raised = false
	for id in cups:
		cups[id].clear()


func furnish(root: Node3D) -> void:
	_root = root
	var solid := timber(root, "YardTimber")
	solid.set_meta(&"no_step", true)
	var table := MEAL.new()
	# Legs beyond both diners' knees.
	table.boards(0.65, 0.042)
	table.put(root, "Linen").scale = Vector3(1.28, 1.0, 1.073)
	shape(solid, U * 0.382, Vector3(1.88, 0.834, 0.886))
	for side: float in [-1, 1]:
		var at := F * side * 0.78
		bench(at + U * (HEIGHT - SEAT), 1.80, false)
		shape(solid, at + U * (HEIGHT * 0.5 - 0.01), Vector3(1.79, HEIGHT + 0.02, 0.334))
	_street_lamp()
	put(root, "SeatsAndPost")
	shape(solid, POST + U * 1.25, Vector3(0.155, 2.54, 0.155))
	shape(solid, BULB, Vector3(0.266, 0.405, 0.266))
	shape(solid, POST + Vector3(-0.237, 2.435, 0), Vector3(0.506, 0.065, 0.062))
	var light := OmniLight3D.new()
	light.light_color = Color("ffd7a0")
	light.light_energy = 0.9
	light.omni_range = 5.5
	light.position = BULB - U * 0.15
	light.shadow_enabled = false
	root.add_child(light)
	var sky = G.sys("sky")
	light.visible = sky != null and sky.weather.night > 0.5
	G.on("sky:night", light.set_visible)
	light.tree_exiting.connect(G.off.bind("sky:night", light.set_visible))
	var plates = get_script().new()
	plates._service(root, cups)
	plates.put(root, "Supper").visibility_range_end = 30.0


func _street_lamp() -> void:
	lathe(POST, [Vector2(0.137, -0.05), Vector2(0.137, 0.087), Vector2(0.105, 0.115),
		Vector2(0.10, 0.28), Vector2(0.068, 0.342), Vector2(0.056, 2.42),
		Vector2(0.073, 2.47), Vector2(0.001, 2.47)], OAK)
	for y: float in [0.104, 0.289, 1.932, 2.407, 2.466]:
		var r := 0.114 if y < 0.32 else 0.069
		var at := POST + U * y
		lathe(at, [Vector2(r, -0.02), Vector2(r, 0.026)], SLATE, 12)
		hoop(at + U * 0.025, r, 0.009, GILT)
	bead(POST + U * 2.538, 0.065, 0.095, GILT, BRASS)
	var bar := POST + U * 2.435
	beam(bar, bar - R * 0.51, 0.044, IRON)
	beam(bar - R * 0.41, BULB + U * 0.187, 0.019, IRON)
	cord([bar - U * 0.49, bar - Vector3(0.094, 0.29, 0), bar - Vector3(0.20, 0.17, 0),
		bar - Vector3(0.296, 0.128, 0), bar - Vector3(0.33, 0, 0)], 0.018, SLATE)
	hoop(bar - Vector3(0.172, 0.114, 0), 0.081, 0.013, GILT, Basis(R, PI * 0.5))
	lamp(BULB, 0.73)
	hoop(BULB + U * 0.089, 0.107, 0.008, GILT, Basis.IDENTITY, 6)
	hoop(BULB - U * 0.115, 0.078, 0.008, GILT, Basis.IDENTITY, 6)


func _service(root: Node3D, serving: Dictionary) -> void:
	# Three settings, one still empty. The blue rim matches the runner.
	for seat: Vector2 in [Vector2(-0.40, -0.26), Vector2(-0.42, 0.26), Vector2(0.49, 0.26)]:
		var at := Vector3(seat.x, TOP + 0.002, seat.y)
		var side := signf(seat.x)
		var place := at + R * side * 0.298
		saucer(place)
		var who := "father" if side > 0 else ("mother" if seat.y < 0 else "elaina")
		var hand := Action.new()
		var china := MEAL.new()
		china.tea(Vector3.ZERO, side)
		hand.place(china.put(root, "Teacup_" + who), place + U * 0.007)
		hand.piece.visibility_range_end = 24.0
		serving[who] = hand
		lathe(at, [Vector2(0.076, 0), Vector2(0.105, 0.016), Vector2(0.133, 0.043),
			Vector2(0.13, 0.051), Vector2(0.117, 0.039), Vector2(0.096, 0.025)], CROCKERY, 20)
		hoop(at + U * 0.049, 0.13, 0.003, BLUE, Basis.IDENTITY, 20, BASE)
		lathe(at, [Vector2(0.109, 0.033), Vector2(0.001, 0.033)], Color("ca5c2e"), 20)
		for j in 7:
			var sprig := at + U * 0.033 + radial(2.41 * j) * (0.036 + 0.006 * j)
			bead(sprig, 0.012, 0.006, LIME if j % 3 else HONEY)
		var spoon := at - R * side * 0.166
		beam(spoon + U * 0.007 - F * 0.071, spoon + U * 0.007 + F * 0.071, 0.008, GILT, BRASS)
		bead(spoon - F * signf(seat.y) * 0.071 + U * 0.009, 0.022, 0.007, GILT, BRASS)
	var p := Vector3(-0.01, TOP + 0.006, -0.024)
	lathe(p, [Vector2(0.114, 0), Vector2(0.185, 0.02), Vector2(0.18, 0.03),
		Vector2(0.124, 0.013), Vector2(0.001, 0.013)], CROCKERY, 24)
	hoop(p + U * 0.027, 0.177, 0.004, BLUE, Basis.IDENTITY, 24, BASE)
	loaf(p + U * 0.014)
	_jug(Vector3(0.64, TOP + 0.004, -0.172))
	p = Vector3(0.321, TOP + 0.004, -0.148)
	lathe(p, [Vector2(0.078, 0), Vector2(0.142, 0.046), Vector2(0.137, 0.053),
		Vector2(0.098, 0.023), Vector2(0.001, 0.009)], TEAL, 16)
	hoop(p + U * 0.05, 0.14, 0.004, GILT)
	for j in 6:
		var apple := p + (radial(j * TAU / 5.0) * 0.081 + U * 0.061 if j < 5 else U * 0.111)
		bead(apple, 0.047, 0.043, RED if j % 2 else HONEY)
		beam(apple + U * 0.032, apple + Vector3(0.009, 0.052, 0), 0.006, OAK)
		leaf(apple + U * 0.042, radial(2.1 * j) * 0.035 + U * 0.012, 0.013, LEAF, U)


func _jug(p: Vector3) -> void:
	lathe(p, [Vector2(0.063, 0), Vector2(0.086, 0.012), Vector2(0.113, 0.086),
		Vector2(0.109, 0.142), Vector2(0.061, 0.198), Vector2(0.065, 0.253),
		Vector2(0.079, 0.264), Vector2(0.074, 0.27), Vector2(0.059, 0.257), Vector2(0.051, 0.204)], TEAL, 20)
	lathe(p + U * 0.205, [Vector2(0.053, 0), Vector2(0.001, 0)], NAVY, 18)
	hoop(p + U * 0.147, 0.106, 0.005, LINEN, Basis.IDENTITY, 20, BASE)
	hoop(p + U * 0.057, 0.104, 0.004, LINEN, Basis.IDENTITY, 20, BASE)
	hoop(p + U * 0.268, 0.075, 0.004, GILT, Basis.IDENTITY, 20)
	for j in 10:
		var a := j * TAU / 10.0
		var d := radial(a)
		var at := p + U * 0.103 + d * 0.111
		block(at, Vector3(0.026, 0.026, 0.005), LINEN, Basis(U, a) * Basis(F, PI * 0.25))
	cord([p + Vector3(0.06, 0.229, 0), p + Vector3(0.13, 0.224, 0), p + Vector3(0.157, 0.205, 0),
		p + Vector3(0.158, 0.179, 0), p + Vector3(0.135, 0.134, 0), p + Vector3(0.094, 0.118, 0)], 0.011, TEAL, BASE, 7)


## Old builds let players save at ground height inside the furniture. If
## the save lacked a height the initial snap may already have put her on
## top. Only correct those overlapping footprints, never a real landing.
static func recover(root: Node3D, player, saved) -> void:
	if not saved is Dictionary or not player.body:
		return
	var local := root.to_local(player.pos)
	if absf(local.x) > 1.9 or absf(local.z) > 1.5:
		return
	var y := local.y
	if saved.get("y") is float or saved.get("y") is int:
		y = minf(y, float(saved.y) - root.global_position.y)
	else:
		y = 0.0
	if not _overlap(root, Vector3(local.x, y, local.z), player.radius, player.height):
		return
	var xy := Vector2(local.x, local.z)
	var best := Vector3.INF
	var d := INF
	for p: Vector2 in [Vector2(-1.60, clampf(local.z, -0.84, 0.84)), Vector2(local.x, 1.58),
			Vector2(local.x, -1.58), Vector2(1.96, clampf(local.z, -0.84, 0.84))]:
		var distance := p.distance_squared_to(xy)
		if distance >= d:
			continue
		var at := root.to_global(Vector3(p.x, 0, p.y))
		var floor_y: float = player.ground_y_at(at.x, at.z, at.y + 0.48)
		if absf(floor_y - at.y) > 0.15:
			continue
		var t: Transform3D = player.body.global_transform
		t.origin = Vector3(at.x, floor_y + 0.045, at.z)
		if not player.body.test_move(t, Vector3.ZERO, null, 0.01, true, 4):
			best = t.origin
			d = distance
	if best.is_finite():
		player.teleport(best - U * 0.025, false)
		var cam = G.sys("camera")
		if cam and cam.has_method("snap"):
			cam.snap()


## Exact distance between the vertical spine of the player's capsule
## and the local, axis-aligned planks. A foot on a bench edge can clear
## the tabletop even though a full cylinder would hit it.
static func _overlap(root: Node3D, feet: Vector3, radius: float, height: float) -> bool:
	var middle := feet + U * height * 0.5
	var axis := U * (height * 0.5 - radius)
	var limit := radius - 0.004
	for slab: CollisionShape3D in root.get_node("YardTimber").get_children():
		var half := (slab.shape as BoxShape3D).size * 0.5
		var delta := (middle - slab.position).abs() - half - axis
		if delta.max(Vector3.ZERO).length_squared() < limit * limit:
			return true
	return false
