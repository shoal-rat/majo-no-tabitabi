extends RefCounted
## Physical checks at the island from a stopped broom, on foot and in
## the upper gallery. These tests are isolated from real save slots.
const Beacon := preload("res://systems/windbells/beacon.gd")
const U := Vector3.UP
const F := Vector3.BACK
var t
var g
var world
var bells
var p
var sv
var inp
var base := Vector3.ZERO
var space: PhysicsDirectSpaceState3D


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	world = g.sys("world")
	bells = g.sys("windbells")
	p = g.sys("player")
	sv = g.sys("save")
	inp = g.sys("input")
	var snapshot: Dictionary = sv.state.duplicate(true)
	var was: bool = sv.started
	var disabled: bool = sv.disabled
	var start: Vector3 = p.pos
	var old_mode: String = g.mode
	sv.disabled = true
	sv.started = true
	sv.state = sv.default_state()
	sv.state.abilities.broom = true
	sv.state.flags["majo_brooch"] = true
	bells._start(null)
	g.mode = "play"
	base = bells.ISLE
	base.y = world.height_at(base.x, base.z)
	world.settle(base + U * 3.0)
	space = p.body.get_world_3d().direct_space_state
	p.teleport(base - F * 6.24)
	await _ticks(10)
	_gallery()
	t.ok(not bells.answer._near(), "no message under the unbroken sea fog")
	sv.set_flag("wind_sea_awake")
	bells._start(null)
	await _walk()
	await _knock()
	inp.sim_release_all()
	sv.state = snapshot
	sv.started = was
	sv.disabled = disabled
	bells._start(null)
	g.mode = old_mode
	p.teleport(start)


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _hit(a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(base + a, base + b))


func _gallery() -> void:
	var mast = bells.scenery.root.get_node_or_null("TideLantern")
	t.ok(mast != null and mast.get_node_or_null("Gallery") != null, "tower and its physical shell exist under the fog")
	if not mast:
		return
	var body = mast.get_node("Gallery")
	var barrier = mast.get_node("DoorAndLantern")
	var deck := U * Beacon.DECK
	for i in 12:
		var out := Vector3(sin(TAU * i / 12.0), 0, cos(TAU * i / 12.0))
		var perch := deck + out * 2.61
		var floor_hit := _hit(perch + U * 2.0, perch - U)
		t.ok(floor_hit.get("collider") == body and absf(floor_hit.position.y - base.y - Beacon.DECK) < 0.015,
			"the balcony accepts a landing from bearing " + str(i))
		var eye := perch + U * 0.85
		t.ok(_hit(eye, eye + out * 1.94).get("collider") == barrier, "continuous inside railing " + str(i))
		t.ok(_hit(eye, eye - out * 1.94).get("collider") == barrier, "the lamp is solid " + str(i))
		var at := U * 4.68
		t.ok(_hit(at + out * 5.2, at).get("collider") == body, "no gaps in the shaft " + str(i))
	var trim = mast.get_node("Copperwork")
	t.ok(trim.visibility_range_end < mast.visibility_range_end and trim.visibility_range_end > 120.0,
		"only near views need the individual stones, shutters and fittings")
	for i in 2:
		var edge := -F * (3.865 + i * 0.49)
		var step := _hit(edge + U * 1.0, edge - U * 0.079)
		t.ok(step.get("collider") == body and absf(step.position.y - base.y - (2 - i) * Beacon.TOE) < 0.01,
			"step matches the physical threshold " + str(i))


func _walk() -> void:
	var entry := base - F * 6.39
	p.teleport(entry)
	g.sys("camera").set_behind(0.0)
	await _ticks(12)
	inp.sim_down("forward")
	await _ticks(49)
	inp.sim_release_all()
	await _ticks(10)
	var z: float = base.z - p.pos.z
	t.ok(p.grounded and z >= 3.88 and z < 4.39, "approach on foot stops outside the door (%s)" % p.pos)
	t.ok(p.pos.y > base.y + 0.134, "boots land above the apron")
	var rim := base + U * Beacon.DECK - F * 2.66
	p.teleport(rim + U * 0.91, false)
	await _ticks(40)
	t.ok(p.grounded and absf(p.pos.y - rim.y) < 0.03, "hold a landing on the southern gallery")
	var cam = g.sys("camera")
	p.yaw = 0.0
	cam.set_behind(0.0)
	cam.snap()
	await t.frames(13)
	var view := (g.camera.global_position as Vector3).distance_to(rim + U * 1.4)
	t.ok(view > 3.61, "keep a view over the rail (%.2f)" % view)
	inp.sim_tap("broom")
	await _ticks(58)
	t.ok(p.on_broom, "mount on the deck")
	inp.sim_down("jump")
	await _ticks(68)
	inp.sim_release_all()
	await _ticks(46)
	t.ok(p.on_broom and p.pos.y > rim.y + 2.8, "free hover beside the cap")
	inp.sim_tap("broom")
	await _ticks(136)
	t.ok(p.grounded and p.pos.distance_to(rim) < 0.47, "dismiss over the gallery without vaulting onto the roof (%s)" % p.pos)

func _knock() -> void:
	var reply = bells.answer
	var dialogue = g.sys("story").dialogue
	var interact = g.sys("interact")
	t.ok(not reply._near(), "door out of reach from the upper gallery")
	# The original playthrough stopped to the left of the door after landing.
	p.teleport(base + Vector3(1.93, 0, -3.29))
	g.sys("camera").set_behind(0.0)
	await _ticks(14)
	var pick = interact.current
	t.ok(reply._near() and pick != null and pick.on_interact == reply._read,
		"can read the plate without pushing into the frame")
	var before := JSON.stringify(sv.state)
	var layers: int = g.camera.cull_mask
	inp.sim_tap("interact")
	await _ticks(7)
	t.ok(dialogue.active and dialogue.cur.id == reply.DIALOGUE, "press interact to read")
	t.ok(not sv.flag(reply.FLAG), "a glance at the plate is not a knock")
	var eye: Camera3D = g.camera
	var to_glass := base + Beacon.PLAQUE - eye.global_position
	t.ok(to_glass.length() < 3.2 and (-eye.global_basis.z).angle_to(to_glass) < deg_to_rad(15.0),
		"the plate is in the top of the frame on the first line")
	t.eq(eye.cull_mask, layers & ~p.RIDER_LAYER, "the reader cannot cover the glass in the insert")
	dialogue.reset()
	await _ticks(5)
	t.ok(not dialogue.active and not reply.active and not sv.flag(reply.FLAG), "an aborted line leaves the door ready")
	t.eq(eye.cull_mask, layers, "a cancelled close-up returns the layer to follow view")
	p.teleport(base + Vector3(0, 0.42, -4.17), false)
	await _ticks(19)
	inp.sim_tap("interact")
	await _ticks(6)
	t.ok(eye.cull_mask == (layers & ~p.RIDER_LAYER) and eye.global_position.distance_to(base + Beacon.PLAQUE) < 3.2,
		"show the ring even with a hat directly between door and lens")
	dialogue.skip()
	g.sys("ui").cancel_dialogue()
	await _ticks(6)
	t.ok(not dialogue.active and g.mode == "play" and not g.sys("camera").cinematic_active,
		"skip releases both controls and the view")
	t.eq(eye.cull_mask, layers, "skip also restores all the original layers")
	t.ok(reply.active and reply._ring.rotation.x > 0.02 and not reply._near(), "ring lifts once and holds off new reads")
	await _ticks(20)
	t.ok(reply._lamps[0].visible and not reply._lamps[1].visible, "only the first glass is lit after one stroke")
	await _ticks(27)
	t.ok(reply._lamps[1].visible and reply.active, "the second stroke starts the wait for the distant answer")
	await _ticks(133)
	var crest = bells._art._lit[bells.SEA][0]
	t.ok(crest.visible and crest.scale.x > 3.0, "the summit answers at the same time as the distant chime")
	await _ticks(99)
	t.ok(not crest.visible and crest.scale.is_equal_approx(Vector3.ONE), "the momentary glint clears")
	t.ok(not reply.active and reply._near() and absf(reply._ring.rotation.x) < 0.001, "ring comes to rest after the reply")
	t.ok(sv.flag(reply.FLAG) and bells.journal().size() == 1 and g.t("wind.lamp.entry") in bells.journal()[0].text,
		"the memory belongs to the coastal page, with no new errand")
	var after := JSON.stringify(sv.state)
	inp.sim_tap("interact")
	await _ticks(6)
	t.ok(not dialogue.active and reply.active and g.mode == "play", "on a return visit just knock")
	sv.state = sv.sanitize_merge(sv.default_state(), JSON.parse_string(before))
	bells._start(null)
	t.ok(not reply.active and not reply._lamps[0].visible and not reply._lamps[1].visible,
		"restoring the earlier journey cancels the stroke and clears both lights")
	sv.state = sv.sanitize_merge(sv.default_state(), JSON.parse_string(after))
	bells._start(null)
	t.ok(not reply.active and reply._lamps[0].visible and reply._lamps[1].visible and reply._near(),
		"both lights return silently when the save is read")
