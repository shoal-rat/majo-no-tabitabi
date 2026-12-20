extends RefCounted
## Trial steps retain their ids. Enforce agreement between the object on
## screen, the story marker and the interact handler after a load.
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const TEST_DIR := "user://test_cottage_linen/"
const CHAPTER := "apprentice"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var folder: String = r.sv.dir
	var disabled: bool = r.sv.disabled
	r.sv.dir = TEST_DIR
	r.sv.disabled = false
	r.sv.erase()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to(CHAPTER, "request")
	await r.f(12)
	var b = Stage.of(r.S)
	var scene = b.props.linen
	var home: Vector3 = b.place("franDoor")
	var cloth: Vector3 = b.place("c_e1_fallen")
	var dry: Vector3 = b.place("c_e1_dry")
	r.eq(r.Q.index_of(CHAPTER,"request") + 1, r.Q.index_of(CHAPTER,"chores"), "two existing interactions")
	r.eq(r.Q.index_of(CHAPTER,"chores") + 1, r.Q.index_of(CHAPTER,"c_e1_day1"), "no new gate")
	r.eq(r.S.current().action, "object", "the sheet itself is actionable")
	r.ok(scene.sheet.visible and scene.sheet.global_position.is_equal_approx(cloth), "cloth on the right patch of grass")
	r.ok(r.S.target(r.S.current()).distance_to(cloth) < 0.01 and r.Q.targets(CHAPTER)[0].distance_to(cloth) < 0.01, "marker and interact on the cloth")
	r.ok(b.place("c_e1_franLie").distance_to(cloth) < 3.2 and home.distance_to(cloth) > 16.0, "beside the teacher")
	await r.place(home+Vector3.BACK*2.0)
	r.ok(not r._story_offered(), "no conversation through the door")
	await r.place(cloth+Vector3.RIGHT*1.14)
	await r.checkpoint("beside the clothesline")
	r.ok(r._story_offered() and scene.sheet.visible, "available after a load")
	r.eq(r.S._step_prompt(), r.g.t("story.prompt.c_e1_pickLinen"), "the hand prompt names the sheet")
	var cam = r.g.sys("camera")
	# Actual saved camera at the start of the night flight. The lens
	# could sit just under the sail with a bare strut across both faces.
	var aim := dry + Vector3(3.43,1.37,2.01)
	var rear := dry + Vector3(0.148,2.20,-0.779)
	r.ok(cam.dialogue_blocked(aim,rear), "the lens stops in front of the valance")
	for side: float in [-1,1]:
		var brace := dry + Vector3(side*0.707,2.215,-0.106)
		r.ok(cam.dialogue_blocked(brace+Vector3.RIGHT,brace-Vector3.RIGHT), "both canopy braces meet the lens")
	var mid: Vector3 = scene.load_pos + Vector3.UP*0.39
	r.ok(cam.dialogue_blocked(mid+Vector3.LEFT*1.65, mid), "protect Fran's low reverse shot over the towels")
	var eye := cloth+Vector3(3.2, 1.3, 0)
	r.ok(not scene.catches(eye, Vector3.RIGHT, r.P), "ignore a departing gust")
	r.inp.sim_tap("interact")
	await r.f(26)
	r.ok(r.S.dialogue.active and scene.sheet.global_position.y > cloth.y + 0.18, "lift while the first line is read")
	await r.f(48)
	r.ok(not scene.sheet.visible, "cloth collected")
	await r.read(func(): return r.step() != "request", 20)
	await r.f(6)
	r.eq(r.step(), "chores", "put the laundry away")
	r.ok(r.Q.targets(CHAPTER)[0].distance_to(dry) < 0.02 and dry.distance_to(home) < 6.0, "shelter, not the distant lesson field")
	await r.f(80)
	r.eq(scene._standing.collision_layer, 0, "flight leaves no obstacle by the line")
	r.ok(scene.basket.global_position.distance_to(scene.load_pos) > 2.5, "the basket shows the direction")
	await r.place(dry + Vector3.BACK * 1.8)
	await r.checkpoint("a step away from the shelter")
	r.ok(r._story_offered() and scene.basket.global_position.distance_to(dry) < 2.0 and not scene.sheet.visible, "can deliver immediately after loading")
	r.inp.sim_tap("interact")
	await r.f(60)
	r.ok(scene.basket.global_position.distance_to(scene.rest) < 0.01, "feet of the basket on the timber shelf")
	await r.read(func(): return r.step() != "chores", 20)
	await r.f(9)
	r.eq(r.step(), "c_e1_day1", "the same first morning follows")
	r.ok(scene._shelved.collision_layer > 0 and not scene._eddy.visible, "shelved with no lingering gust")
	r.ok(scene.basket.visible and scene.basket.global_position.distance_to(scene.rest) < 0.01, "the result stays visible")
	r.Q.debug_skip_to(CHAPTER, "request")
	await r.f(10)
	await r.place(cloth+Vector3(4.0, 0, 0))
	await Lesson._gust(r, cloth+Vector3(4, 0, 0), cloth+Vector3.UP*0.25)
	await r.f(20)
	r.ok(r.S.busy and r.S.dialogue.active, "directed wind can lift it too")
	await r.read(func(): return r.step() != "request", 20)
	await r.f(6)
	r.eq(r.step(), "chores", "wind and hand agree")
	b.year._set_wet(0.61)
	r.ok(is_equal_approx(scene._cloth.get_shader_parameter("soak"), 0.61), "summer rain reaches the moving hems")
	scene.scene("c_e1_day1", true)
	r.eq(scene.wet, 0.0, "no wet tint after leaving")
	await _bath(r, b)
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(12)
	r.ok(not scene.sheet.visible and scene.basket.global_position.distance_to(scene.rest) < 0.02, "no loose cloth from a previous life")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false

func _bath(r, stage) -> void:
	r.Q.debug_skip_to(CHAPTER, "c_e1_spider")
	await r.f(12)
	var props = stage.props
	var room: Node3D = props.shed
	var p = r.P
	var bath = props.Bath
	await r.place(room.to_global(Vector3(2.7, 0.0, 0.0)))
	var tub: Vector3 = room.to_global(bath.TUB)
	var at: Vector3 = props.at("spider")
	var hole: Vector3 = props.at("shedWindow")
	r.ok(at.distance_to(room.to_global(bath.RIM)) < 0.002, "the guest sits on the rim")
	r.ok(room.has_meta("grass_hold") and room.get_node("CedarBath").mesh.get_surface_count() == 1, "one opaque shelter and a cropped floor")
	r.ok(not p.ray(tub + Vector3.UP, tub).is_empty(), "the tub supports a foot")
	r.ok(not p.ray(tub + Vector3.UP, tub + Vector3.UP * 4).is_empty(), "shingles support a landing")
	r.ok(not p.ray(tub + Vector3.UP, tub + Vector3.UP + Vector3.BACK * 2).is_empty(), "the old walk through the side is closed")
	r.ok(p.ray(at, at + (hole - at) * 1.7).is_empty(), "thread can actually leave by the window")
	var origin: Vector3 = room.to_global(Vector3(2.7, 1.15, 0))
	var path: Vector3 = at - origin
	var guest = props.guest
	r.eq(guest.judge(origin, path.normalized(), 1.6, 5), "ok", "wind from the open door")
	r.eq(guest.judge(room.to_global(Vector3(1,1,1.71)), path.normalized(), 1.6, 5), "door", "no casts through the side")
	r.eq(guest.judge(origin, (path - Vector3.BACK * 1.68).normalized(), 1.6, 5), "left", "tell a near miss which way to turn")
	r.eq(guest.judge(at - path * 0.37, path.normalized(), 1.6, 5), "strong", "too close to the tub")
	r.eq(guest.judge(at - path * 1.87, path.normalized(), 1.6, 5), "weak", "not enough reach")
	guest.gust("weak", path.normalized())
	guest.tick(0.22, 0.0)
	r.ok(props.spider_busy() and props.at("spider").distance_to(at) > 0.2, "the spider swings on the rafter")
	guest.tick(1.43, 0.0)
	r.ok(not props.spider_busy() and props.at("spider").distance_to(at) < 0.001, "ready again")
	p.teleport(tub, false)
	bath.recover(room,p)
	r.ok(room.to_local(p.pos).x > 1.9, "an older save inside the barrel resumes at the door")
	await r.f(8)
	var clear: Vector3 = p.pos
	bath.recover(room,p)
	r.eq(p.pos, clear, "a second load makes no change")
