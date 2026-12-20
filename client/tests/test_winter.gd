extends RefCounted
## Correct element, displaced reticle, wall and wrong answer have
## distinct effects. Read all six replies without touching a quest var.
const Route := preload("res://tests/story/route.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const FIRST := "c_e1_theory1"


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var here: Vector3 = r.P.pos
	await r.sv.flow.start_journey("new")
	await r.f(9)
	var winter := "c_e1_winter"
	r.Q.debug_skip_to("apprentice",winter)
	await r.f(14)
	await r.talk(winter)
	await r.read(func():return r.step() == FIRST)
	await r.f(14)
	r.ok(r.step() == FIRST and await r.until(func(): return G.sys("look").seasons.winter > 0.9,3.2),"enter through the winter title card and its snow cover")
	var b = Stage.of(r.S)
	var y = b.year
	var porch = y.winter_set
	var sp = r.g.sys("spells")
	var el = r.g.sys("elements")
	r.ok(porch and porch.visible and sp.prop_cast.is_valid(),"provide a local cast path during the lesson")
	if porch:
		await _mistakes(r,b,porch,sp)
		for i in range(1,7):
			var id := "c_e1_theory%d" % i
			r.eq(r.step(),id,"the next question")
			if r.step() != id:
				break
			var at: Vector3 = b.place(porch.MARKS[i])
			var before: int = sp.proj.list.size()
			await Lesson._cast(r,at+Vector3.BACK*5.0,at,porch.MOVES[i])
			r.ok(await r.until(func(): return porch._answered >= 0.0,1.8),"%d: land a small local spell" % i)
			await r.f(65)
			r.ok(r.S.dialogue.active and sp.proj.list.size() == before and el.fire.count == 0,
				"%d: no stray combat projectile or wildfire" % i)
			r.ok(el.field_at(at,"puddle").is_empty(),"%d: no flooding" % i)
			match i:
				1:
					r.ok(y.bowl_fire.visible and y._bowl_lit > 0.95 and porch.steam.visible, "heat wakes the fire")
				2:
					r.ok(not porch.steam.visible, "cold tea stops steaming")
				3:
					r.ok(not porch.spark.visible, "the ember goes out on its board")
				4:
					r.ok(porch.smoke.material_override.get_shader_parameter("lift") > 0.96, "the gust lifts the column")
				5:
					r.ok(porch._fallen and porch.icicle.position.y < at.y - 1.0, "the loosened icicle reaches the drift")
					await r.f(34)
					var lens = G.sys("camera")._cine
					r.ok(lens and lens.cur_look.y < at.y-2.8 and lens.from_look.y > at.y-1.0, "follow the ice down below the sill")
					r.ok(absf(porch.icicle.global_basis.y.y) < 0.18, "snow catches the point, the heavy root tips down")
				6:
					r.ok(not porch.seat_snow.visible, "clear the free seat")
					await r.read(func(): return porch._seated or r.step() != id, 85)
					r.ok(porch._seated and r.P.actor.current == "sit", "the invitation takes effect on its line")
					r.ok(r.P.talk_mark().distance_to(b.place("c_e1_markSeat")) < 0.55, "stay at the same end of the bench")
			await r.read(func(): return r.step() != id,100)
			await r.f(10)
		r.ok(r.step() == "c_e1_eave" and not sp.prop_cast.is_valid() and r.P.talk_mark() == r.P.pos,
			"free to leave the bench, with ordinary spells again")
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(12)
	r.ok(not porch.visible and porch.stool.collision_layer == 0,"no hidden obstacle on another journey")
	r.sv.started = false
	r.P.teleport(here,true)


func _mistakes(r,b,porch,sp) -> void:
	var at: Vector3 = b.place(porch.MARKS[1])
	await r.place(at+Vector3.BACK*4.8)
	var p: Vector3 = r.P.pos + Vector3.UP
	var kit = r.S.layer.kit
	r.ok(not b.year.bowl_fire.visible,"a real cold start")
	var cam: Camera3D = r.g.camera
	var original := cam.global_transform
	cam.look_at_from_position(at+Vector3(1.0,1.2,2.1),at,Vector3.UP)
	var off_axis := Vector3.RIGHT
	r.ok(kit.aims_at_mark("fire",p,off_axis,true) and not kit.aims_at_mark("fire",p,off_axis),
		"camera assists a genuine gesture, never an explicit direction")
	cam.global_transform = original
	var rear := at + Vector3(0,0.9,-7.5)
	var blocked: Dictionary = sp.cast("fire","small",{"origin":rear,"dir":(at-rear).normalized()})
	r.ok(not blocked.has("prop_shot") and not r.S.dialogue.active and int(b.lget("ep1_theory")) == 0,
		"a wall blocks the effect, not a mistake about the element")
	var away: Dictionary = sp.cast("fire","small",{"origin":p,"dir":Vector3.UP})
	await r.f(106)
	r.ok(not away.has("prop_shot") and not r.S.dialogue.active and not kit._v.get("hits") and int(b.lget("ep1_theory")) == 0,
		"an off-axis cast keeps play live and separately records the aiming miss")
	await Lesson._cast(r,at+Vector3.BACK*5.0,at,"wind")
	r.ok(await r.until(func(): return int(b.lget("ep1_theory")) == 1,2.5),"a wrong element gets the teacher's reply")
	await r.read(func():return not r.S.dialogue.active)
	await r.f(18)
	r.ok(not b.year.bowl_fire.visible and not kit._v.get("hits"),"no accidental ignition")
