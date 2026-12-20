extends RefCounted
## At the cottage the first breakfast is either the loaf or the leaves.
## Keep the normal spell gate, cooldown and aim checks in both cases.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Kitchen := preload("res://systems/story/client/hearth_craft.gd")
const COOK := "c_e1_cook"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to("apprentice", COOK)
	await r.f(10)
	var b = Stage.of(r.S)
	var y = b.year
	var table = b.props.breakfast
	if not await Lesson._start(r, COOK, func(): return y._cook.on and not r.S.dialogue.active):
		return
	var teacher = r.g.sys("cast").actor("fran")
	r.ok(teacher and teacher.pose.doze > 0.95, "the sleeping teacher keeps her head down between lines")
	r.ok(table.dishes.visible and (not y.salad or not y.salad.visible), "the previous loaf is still available")
	var stove: Vector3 = y.bowl.global_position
	var base: Vector3 = y.lid.get_parent().global_position
	r.ok(base.distance_to(stove + Vector3.UP*Kitchen.STAND) < 0.001, "the foot of the kettle touches the trivet")
	r.ok(y.weed_clumps.size() == 3 and y.weed_clumps.all(func(n): return n.visible), "three harvestable plants")
	r.inp.sim_tap("interact")
	await r.read(func(): return r.step() != COOK)
	r.eq(b.lget("ep1_breakfast"), "bread", "choose the loaf without taking a single leaf")
	r.eq(r.step(), "c_e1_kettle", "prepare the water next")
	if r.step() != "c_e1_kettle":
		return
	await r.f(12)
	r.ok(not y.salad.visible and table.dishes.visible, "the bread is actually served")
	r.ok(y.lid.rotation.x < -1.0 and not y.water.visible and not y.steam.visible, "empty and open before the water")
	var fountain: Vector3 = b.place("c_e1_markKettle")
	var stand := fountain + Vector3.BACK*4.8
	await r.place(stand)
	var origin := (r.P.pos as Vector3) + Vector3.UP
	var aim := (fountain-origin).normalized()
	var kit = r.S.layer.kit
	r.ok(kit.aims_at_mark("water",origin,aim) and not kit.aims_at_mark("water",origin,Vector3.UP),
		"only an aimed spell is redirected")
	r.ok(not kit.aims_at_mark("fire",origin,aim) and not kit.aims_at_mark("water",origin-aim*31.0,aim),
		"wrong elements and long shots play normally")
	var spells = r.g.sys("spells")
	# The window beside the teacher's front door faces the outdoor stove.
	var blocked := fountain + Vector3(0,0.9,-7.5)
	var toward := (fountain - blocked).normalized()
	r.ok(not r.P.ray(blocked, fountain, true).is_empty(), "the house wall lies between the wand and the pot")
	var shot: Dictionary = spells.cast("water","small",{"origin":blocked,"dir":toward})
	r.ok(not shot.has("prop_shot"), "the kettle does not draw water through the window")
	await r.f(52)
	r.ok(not y.water.visible and int(kit._v.get("miss", 0)) == 1 and not kit._v.get("hits"),
		"a blocked shot counts as a miss, with no credit")
	if r.S.dialogue.active:
		await r.read(func():return not r.S.dialogue.active)
	r.eq(r.step(), "c_e1_kettle", "the miss line returns to the same objective")
	var before: int = spells.proj.list.size()
	await Lesson._cast(r,stand,fountain,"water")
	await r.until(func(): return y.water.visible,1.3)
	r.ok(y.water.visible and not y.steam.visible, "the pot fills without boiling")
	var elements = r.g.sys("elements")
	r.ok(elements.field_at(stove,"puddle").is_empty(), "pouring does not flood the hearth")
	r.ok(spells.proj.list.size() == before and r.S.dialogue.active, "the stream ends inside the still-displayed pot")
	await r.read(func():return r.step() == "c_e1_stove")
	await r.f(8)
	r.ok(absf(y.lid.rotation.x) < 0.01 and y.water.visible and not y.steam.visible, "put the cap on before ignition")
	await Lesson._cast(r, stand, b.place("c_e1_markBowl"),"fire")
	await r.until(func():return y.steam.visible,1.3)
	r.ok(y.steam.visible and y._bowl_lit > 0.9 and elements.field_at(stove,"puddle").is_empty(), "the fire catches instead of reacting with a puddle")
	r.eq(y.steam.position, Kitchen.LIP, "the wisp rises from the open spout")
	await r.read(func():return r.step() == "c_e1_weeds")
	await r.f(35)
	r.ok(not spells.prop_cast.is_valid() and teacher.pose.doze == 0.0, "wake for tea and relinquish the spell path")
	b.lset("ep1_breakfast","weeds")
	b.reset(r.step(),true)
	r.ok(y.salad.visible and not table.dishes.visible and y.steam.visible,"the alternate choice and hot tea on restaging")
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.ok(not y.steam.is_visible_in_tree() and not y.salad.visible and not spells.prop_cast.is_valid(), "clear the meal on leaving the scene")
	r.sv.started = false
