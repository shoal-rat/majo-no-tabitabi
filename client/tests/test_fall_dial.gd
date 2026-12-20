extends RefCounted
## The actual combat hit radius and the ring the pupil learns to read
## must match. A last-moment dodge still in the circle is a success.
const Route := preload("res://tests/story/route.gd")
const Scenes := preload("res://systems/story/scenes.gd")
const Gust := preload("res://systems/story/client/trial_gust.gd")
const Dial := preload("res://systems/combat/fall_dial.gd")


class Hillside:
	extends RefCounted

	func ground_at(x: float, z: float, _top: float) -> float:
		return 11.0 + x * 0.21 - z * 0.32


func run(t) -> void:
	await t.boot()
	var r = Route.new(t)
	var c = r.g.sys("combat")
	var fx: CombatFx = c.fx
	var origin := Vector3(0,11,0)
	var slope := Dial.slope(Hillside.new(),origin,2.0,0.0)
	r.ok(slope.is_equal_approx(Vector4(0.21,-0.32,-0.21,0.32)), "the floor samples agree with a linear hill")
	var mark := fx.warn(origin,Gust.RADIUS,1.42,Gust.ROSE)
	var shape: Mesh = mark.mi.mesh
	var positions: PackedVector3Array = shape.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var outer := 0.0
	for p in positions:
		outer = maxf(outer,Vector2(p.x,p.z).length())
	r.ok(is_equal_approx(outer*mark.mi.scale.x,Gust.RADIUS), "verticals stay inside the true rim")
	fx.drive_mark(mark,0.30)
	fx.step(2.0)
	r.ok(mark.alive and mark.mi.visible, "an owner's pause cannot prematurely hide the mark")
	fx.release(mark)
	r.ok(not mark.alive and not mark.mi.visible, "no detached rune when an attack is cancelled")
	var repeat := fx.warn(origin,3.8,0.33,"ice")
	r.ok(mark.mi == repeat.mi and repeat.mi.mesh == shape, "pool the entire slope mesh")
	fx.step(0.24)
	r.ok(repeat.alive and is_equal_approx(repeat.mi.scale.x,3.8), "the edge stays fixed throughout wind-up")
	fx.step(0.10)
	r.ok(not repeat.alive, "an ordinary mark does expire")
	r.eq(Scenes.response(1.65,false,99.0,0.30),"dodge","a dodge just before contact within the mark")
	r.eq(Scenes.response(1.72,false,99.0,0.0),"hit","a stationary pupil on the rim")
	r.eq(Scenes.response(1.721,true,0.0,0.0),"clear","a miss does not trigger a phantom parry")
	r.eq(Scenes.response(0.2,true,0.13,0.0),"parry","a fresh barrier")
	r.eq(Scenes.response(0.2,true,0.55,0.0),"block","a held barrier")
	await r.sv.flow.start_journey("new")
	await r.f(9)
	r.Q.debug_skip_to("apprentice","storm")
	await r.f(6)
	var trial: Vector3 = r.S.anchor("franTrial")
	var s = r.S.scenes
	await r.place(trial+Vector3.RIGHT*3.0)
	r.ok(r.Q.targets("apprentice").is_empty(), "the destination beam disappears during the test")
	var line: String = r.Q.objective("apprentice",r.S.current())
	r.ok(not "{" in line and "闪避" in line, "the current dodge and guard bindings")
	if await r.until(func(): return s.phase == 1,3.0):
		var h = s._mark
		await r.place(trial+Vector3.RIGHT*22.0)
		r.ok(not s.signal_grp.visible and not h.alive, "leaving removes both moving and stationary parts")
		r.eq(r.Q.targets("apprentice").size(),1,"a marker leads back from outside the clearing")
	else:
		r.ok(false,"teacher must begin casting")
	await r.place(trial+Vector3.RIGHT*3.0)
	if await r.until(func(): return s.phase == 1 and s.interval < 0.071,4.0):
		r.inp.sim_tap("dodge")
		await r.f(12)
		var v: Dictionary = r.S.vars()
		r.eq(int(v.get("evaded",0)),1,"successful dodge after leaving and returning")
		r.eq(int(v.get("stormHits",0)),0,"no report of a hit while protected")
	else:
		r.ok(false,"a returning player can resume")
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(8)
	r.ok(s._mark.is_empty() and not s.signal_grp.visible, "no prompt from a previous journey")
