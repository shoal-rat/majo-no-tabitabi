extends RefCounted
## Approach with the movement key held. A shop counter isn't a low wall.
var g
var p
var inp
var cam
var street


func _counter(t) -> void:
	p.teleport(Vector3(-2129.83, 30.08, -502.61))
	p.yaw = PI / 2.0
	cam.set_behind(p.yaw)
	cam.snap()
	await t.frames(33)
	inp.sim_move(0, 1)
	var peak := 0.0
	var climbing := false
	for i in 95:
		await t.process_frame
		peak = maxf(peak, p.pos.y)
		climbing = climbing or p.state == "climb"
	inp.sim_move(0, 0)
	await t.frames(38)
	print("[lane] counter approach ", p.pos, " max ", peak, " climb ", climbing)
	t.ok(not climbing and peak < 30.20, "no automatic mantle through a basket or the pastry case")
	t.ok(p.pos.x < street.SHOP.x - 0.85 and p.pos.x > street.SHOP.x - 1.27, "customer stops beside the counter")
	var baker = street.people.loaves
	t.ok(baker.actor and p.pos.distance_to(baker.pos) < 2.45, "still in talking distance")
	var i = g.sys("interact")
	t.ok(i.current and i.current.get("prompt") == g.t("street.prompt", {"name": g.t("story.name.loaves")}),
		"walk-up conversation keeps its prompt")


func _height(at: Vector3) -> float:
	var hit: Dictionary = p.ray(at + Vector3.UP * 1.8, at - Vector3.UP, false)
	return hit.position.y if hit else -INF


func _solids(t) -> void:
	g.mode = "talk"
	street.update(0, 10.0, 0, true)
	await t.frames(3)
	var dry: Vector3 = street.tray.position - Vector3.RIGHT * 0.282
	var n = street.people.loaves
	t.ok(absf(_height(dry) - dry.y - 0.37) < 0.011, "baskets protect the top of the carrier")
	t.ok(absf(_height(n.pos) - n.pos.y - 0.012) < 0.006, "baker stands on the raised flagstones")
	street.update(0, 10.0, 0.8, true)
	await t.frames(3)
	var wet: Vector3 = street.tray.position + Vector3.RIGHT * 0.282
	t.ok(absf(_height(wet) - wet.y - 0.37) < 0.011, "rain carries the contact surface under cover")
	t.ok(absf(_height(dry) - dry.y + 0.023) < 0.011, "former tray position leaves just the wood")
	street.update(0, 19.0, 0.0, true)
	await t.frames(3)
	var guest = street.people.porter
	var below := _height(guest.pos + Vector3(0.39, 0, 0.12))
	t.ok(absf(below - guest.pos.y + 0.032) < 0.01, "boots clear the lower hall floor")
	t.ok(absf(_height(guest.pos) - guest.pos.y - 0.445) < 0.01, "seat top meets the sitting pose")


func _tray(t) -> void:
	var n = street.people.loaves
	var a = n.actor
	if not a or not a.pose:
		t.fail("serving baker needs the resident rig")
		return
	var sk: Skeleton3D = a.pose.get_skeleton()
	var b = a.pose._b
	street.update(0, 10.0, 0.0, true)
	await t.frames(24)
	# Weather is stepped independently from the cast in this test.
	var check := [0, 0.0, 0.0]
	var watch := func():
		if street.sheltered < 0.19 or street.sheltered > 0.81:
			return
		var load_at: Vector3 = street.tray.global_position
		var right := sk.to_global(sk.get_bone_global_pose(b.handR).origin) - load_at
		var left := sk.to_global(sk.get_bone_global_pose(b.handL).origin) - load_at
		var foot := minf(sk.to_global(sk.get_bone_global_pose(b.footL).origin).y,
			sk.to_global(sk.get_bone_global_pose(b.footR).origin).y)
		check[0] += 1
		check[1] = maxf(check[1], maxf(left.distance_to(Vector3(0.728, 0.121, 0.127)),
			right.distance_to(Vector3(0.728, 0.121, -0.127))))
		check[2] = maxf(check[2], absf(foot - street.SHOP.y - 0.115))
	a.pose.modification_processed.connect(watch)
	var exposed: Vector3 = street.tray.position
	street.update(0.16, 10.0, 0.84)
	await t.frames(4)
	t.ok(street.tray.position.is_equal_approx(exposed) and n.walking, "turn to the handle before moving the tray")
	# First reverse twice halfway across, then let both transfers finish.
	for span in [[0.84, 76], [0.0, 47], [0.81, 138], [0.0, 138]]:
		for j in span[1]:
			street.update(1.0 / 60, 10.0, span[0])
			await t.process_frame
		var stopped: Vector3 = street.tray.position
		await t.frames(5)
		t.ok(street.tray.position.is_equal_approx(stopped), "dialogue pauses the tray in either direction")
	a.pose.modification_processed.disconnect(watch)
	print("[lane] wrist samples, maximum contact error and maximum plant error ", check)
	t.ok(check[0] > 80 and check[1] < 0.016, "both hands stay on the rail through a change of weather")
	t.ok(check[2] < 0.031, "side steps keep a supporting foot under the load")
	t.ok(street.tray.position.is_equal_approx(exposed) and not n.walking and a.fidgets, "tray back outside after a shower")
	t.ok(a.reach.R == null and a.reach.L == null and a.reach.FR == null and a.reach.FL == null,
		"carrying releases both arms and feet for a conversation")


func _bookshop(t) -> void:
	var centre := Vector3(-2103.986, 30.0, -541.747)
	var out := Vector3(0.316, 0, 0.949).normalized()
	p.teleport(centre + out * 3.0 + Vector3.UP * 0.08)
	p.yaw = deg_to_rad(198.436)
	cam.set_behind(p.yaw)
	cam.snap()
	await t.frames(32)
	t.ok(absf(_height(centre) - 30.823) < 0.012, "parked cart shields the covers")
	t.ok(_height(centre + out * 0.84) < 30.13, "open pavement in front of the wheels")
	inp.sim_move(0, 1)
	var peak := 0.0
	for i in 97:
		await t.process_frame
		peak = maxf(peak, p.pos.y)
	inp.sim_move(0, 0)
	await t.frames(8)
	var gap: float = (p.pos - centre).dot(out)
	print("[lane] bookshop ", p.pos, " max ", peak, " gap ", gap)
	t.ok(peak < 30.19 and p.grounded, "running into a cart does not step through its books and into the awning")
	t.ok(gap > 0.685 and gap < 0.78, "the customer stops by the wheel")
	inp.sim_move(0, -1)
	await t.frames(16)
	inp.sim_move(0, 0)
	t.ok((p.pos - centre).dot(out) > gap + 0.62, "back away immediately")
	# A player may still jump onto the cart. Holding forward after
	# that jump used to attach to the wall behind the display.
	p.teleport(centre + out * 3.4 + Vector3.UP * 0.08)
	cam.set_behind(deg_to_rad(198.436))
	cam.snap()
	await t.frames(32)
	inp.sim_move(0, 1)
	await t.frames(17)
	inp.sim_down("jump")
	await t.frames(14)
	inp.sim_up("jump")
	var climbing := false
	for i in 122:
		await t.process_frame
		climbing = climbing or p.state == "climb"
	inp.sim_move(0, -1)
	await t.frames(38)
	inp.sim_move(0, 0)
	t.ok(not climbing, "a deliberate jump cannot latch onto the wall through the awning")
	t.ok(p.grounded and p.pos.y < 30.15, "jump down to the lane")


func _doorway(t) -> void:
	# Outside the inn, around the corner, and at the bend behind the books.
	for view in [Vector4(-2119.22, -500.67, 354.6, -18.8), Vector4(-2107.99, -503.24, 32.2, -13.2),
			Vector4(-2106.76, -557.23, -89.6, 9.9)]:
		p.teleport(Vector3(view.x, 30.06, view.y))
		cam.yaw = deg_to_rad(view.z)
		cam.pitch = deg_to_rad(view.w)
		cam.snap()
		await t.frames(32)
		var first: Vector3 = g.camera.global_position
		var lateral := Vector3(cos(cam.yaw), 0, -sin(cam.yaw))
		var face: Vector3 = p.visual_pos + Vector3.UP * 1.41
		print("[lane] view ", view, " arm ", cam.dist, " side ", cam._corner)
		t.ok(first.distance_to(face) > 1.74, "pull around a post instead of losing the traveller")
		for dx in [0.0, 0.32, -0.32]:
			t.ok(p.ray(face + lateral * dx, first, false).is_empty(), "the post clears the head and shoulders")
		await t.frames(16)
		t.ok(first.distance_to(g.camera.global_position) < 0.035, "holding still does not switch shoulders")
		t.ok(absf(cam.yaw - deg_to_rad(view.z)) < 0.001 and absf(cam.pitch - deg_to_rad(view.w)) < 0.001,
			"the sight direction remains under player control")
	p.teleport(Vector3(-2117.54, 30.41, -500.52))
	cam.yaw = deg_to_rad(-2.9)
	cam.pitch = deg_to_rad(-17.4)
	cam.snap()
	await t.frames(29)
	t.ok(cam.dist < 0.66 and cam._corner == 0, "no path behind a solid wall")
	inp.sim_move(0, 1)
	var clear := true
	var span := 0.0
	for i in 60:
		await t.process_frame
		if p.pos.z < -502.53 or i == 58:
			span = cam.dist
			break
		clear = clear and p.ray(p.visual_pos + Vector3.UP * 1.41, g.camera.global_position, false).is_empty()
	inp.sim_move(0, 0)
	await t.frames(12)
	print("[lane] away from wall ", p.pos, " recovered ", span)
	t.ok(clear and span > 1.09 and cam.dist > 1.64, "coming off the wall recovers a clear view within two steps")


func run(t) -> void:
	await t.boot()
	g = t.root.get_node("G")
	p = g.sys("player")
	inp = g.sys("input")
	cam = g.sys("camera")
	street = g.sys("cast").street
	var sv = g.sys("save")
	var old: Dictionary = sv.state.duplicate(true)
	var was_started: bool = sv.started
	var disabled: bool = sv.disabled
	var at: Vector3 = p.pos
	var facing: float = p.yaw
	var mode: String = g.mode
	var angle := Vector2(cam.yaw, cam.pitch)
	var sky = g.sys("sky")
	var h = sky._hold_h
	var hour: float = sky.hour()
	sv.disabled = true
	sv.started = true
	sv.state = sv.default_state()
	g.mode = "play"
	sky._hold_h = 11.0
	sky.set_hour(11.0)
	g.sys("world").settle(street.SHOP + Vector3.UP * 2.0)
	inp.sim_release_all()
	await _counter(t)
	await _bookshop(t)
	await _doorway(t)
	await _solids(t)
	await _tray(t)
	inp.sim_release_all()
	sv.state = old
	sv.started = was_started
	sv.disabled = disabled
	sky._hold_h = h
	sky.set_hour(hour)
	g.mode = mode
	p.teleport(at)
	p.yaw = facing
	cam.yaw = angle.x
	cam.pitch = angle.y
	cam.snap()
	street._reset(null)
	await t.settle_crowds()
