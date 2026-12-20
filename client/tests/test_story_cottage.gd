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
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(12)
	r.ok(not scene.sheet.visible and scene.basket.global_position.distance_to(scene.rest) < 0.02, "no loose cloth from a previous life")
	r.sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	r.sv.dir = folder
	r.sv.disabled = disabled
	r.sv.started = false
