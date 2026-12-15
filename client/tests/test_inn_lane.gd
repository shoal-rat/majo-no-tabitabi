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
	await _solids(t)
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
