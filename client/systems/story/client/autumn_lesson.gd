extends Node3D
## One clearing from first arrival to the last chestnut. Keep the three
## delivered drifts in the current quest. Unsafe partial throws are never
## serialized. Flames and smoke belong to the live visit.
const Roast := preload("res://systems/story/client/roast.gd")
const Mason := preload("res://systems/story/client/autumn_hearth.gd")
const Hearth := preload("res://systems/fx/hearth.gd")
const Flame := preload("res://systems/elements/ground_fire.gd")
const STEP := "c_e1_autumn"
const SAVED := "fall_drifts"
const DUE := [1.5, 4.0, 6.5]
const ARC := 0.79
const YOUNG := 2.3
## leaf fire: the ring's radius, where a spark lands, how far the grass may burn before Fran sweeps it, the pile's burn
const RING_R := 1.4
const SPARK_R := 2.9
const FIRE_LIMIT := 6.0
const FIRE_WATCH := 12.0
const PILE_BURN := 9.0
## raking: three drifts of leaves round the ring, gusted in with wind before the fire
const RAKE_FROM := [Vector2(4.8, 1.5), Vector2(-3.0, 4.2), Vector2(-1.5, -4.8)]   # offsets from the ring (x, z)
const RAKE_A := 1.5               # m: a gust from closer than this scatters the drift
const RAKE_B := 7.0               # m: from farther it barely stirs it
const RAKE_WIDE := [1.0, 10.0]    # the band after five misses
const RAKE_PUSH := 2.6            # m a good gust carries a drift (3.4 m after five misses, bent toward the ring)
const RAKE_MAX := 9.0             # m from the ring a drift can be blown at most
var B
var S
var mask := 0
var _made := false
var pile: MeshInstance3D
var pile_fire: Hearth
var drifts := []
var _rake := {"on": false, "n": 0, "misses": 0}
var _leaves := {"on": false, "lit": false, "burn": 0.0, "sparks": 0, "check_t": 0.0,
	"clear_t": 0.0, "swept": false, "wide": false}
var danger := Vector3.INF
var _landing: Array[Vector3] = []
var _source := 0
var _air = null
var _cinder: MeshInstance3D
var _flying := false
var _shot := -1.0
var _start := Vector3.ZERO
var _announced := false
var _next := -1
var _roast := Roast.new()
var _coals: MeshInstance3D
var _close := {}


func _init(stage) -> void:
	B = stage
	S = stage.S
	name = "Autumn"
	_source = get_instance_id()
	hide()


func _ground(x: float, z: float) -> float:
	return B.props._terrain(x,z)


func _build() -> void:
	_made = true
	var at: Vector3 = B.place("c_e1_ring")
	at.y = _ground(at.x,at.z)
	global_position = at
	Mason.new().surround(self,RING_R,_ground)
	pile = Mason.new().heap(self,3,B.year._density())
	_grade(pile,at)
	# the leaf fire: ~1.1 m tongues off the heap, a heavier smoke (damp leaves), embers, its light
	pile_fire = Hearth.new({"size": 1.1, "light": 0.8, "range": 14.0, "ground": 0.6, "smoke": 1.6, "spread": 0.3})
	pile_fire.position = Vector3(0, 0.6, 0)
	pile_fire.visible = false
	add_child(pile_fire)
	_cinder = Mason.new().cinder(self)
	_coals = Roast.new().hearth(self,_ground)
	_roast.prepare(self)
	for k in RAKE_FROM.size():
		var heap := Mason.new().heap(self,k,B.year._density())
		drifts.append({"id":k, "node":heap,"pos":Vector3.ZERO, "from":Vector3.ZERO, "to":Vector3.ZERO,
			"t":-1.0,"in":false})
		_landing.append(_ground_target(at,0.7+k*2.2))


## Aim at the actual grass cell, not a metre to one side. Resolve the
## landing before looking at wetness so pre-watering works reliably.
func _ground_target(at: Vector3, a: float) -> Vector3:
	var d := Vector3(cos(a),0,sin(a))
	var p := Vector3.ZERO
	for i in 5:
		p = at+d*(SPARK_R+0.36*i)
		p.x = (floorf(p.x/Flame.CELL)+0.5)*Flame.CELL
		p.z = (floorf(p.z/Flame.CELL)+0.5)*Flame.CELL
		if p.distance_to(at) >= RING_R+1.52:
			break
	p.y = _ground(p.x,p.z)+0.052
	return p


func reset(active: bool) -> void:
	stop()
	if not active:
		return
	if not _made:
		_build()
	show()
	var vars = S.vars()
	var value = vars.get(SAVED,0) if vars is Dictionary else 0
	if (value is int or value is float) and value >= 0 and value <= 7 and int(value) == value:
		mask = int(value)
	var c := ring_pos()
	for k in drifts.size():
		var d: Dictionary = drifts[k]
		var o: Vector2 = RAKE_FROM[k]
		var q := Vector3(c.x+o.x,0,c.z+o.y)
		q.y = _ground(q.x,q.z)
		d.pos = q
		d.t = -1.0
		d["in"] = bool(mask & (1<<k))
		if d["in"]:
			_rake.n += 1
		d.node.visible = not d["in"]
		d.node.global_position = q
		_grade(d.node,q)
		d.node.material_override.set_shader_parameter("lift",0.0)
	_pile_reset()
	_gather()


func _grade(heap: MeshInstance3D, q: Vector3) -> void:
	var slope := Vector2(_ground(q.x+0.5,q.z)-_ground(q.x-0.5,q.z), _ground(q.x,q.z+0.5)-_ground(q.x,q.z-0.5))
	heap.material_override.set_shader_parameter("grade",slope)


func stop() -> void:
	_roast.clear()
	_close = {}
	_end_air()
	_shot = -1.0
	mask = 0
	_next = -1
	_rake.on = false
	_rake.misses = 0
	_rake.n = 0
	_leaves.on = false
	danger = Vector3.INF
	if visible:
		var e = G.sys("elements")
		if e and e.fire:
			_quench(e.fire)
		var sp = G.sys("spells")
		if sp and sp.prop_cast == _flick:
			sp.prop_cast = Callable()
	hide()


func _quench(fire) -> void:
	var c := ring_pos()
	fire.extinguish(c.x,c.z,FIRE_WATCH + 4.0,_source)


func _pile_reset() -> void:
	_coals.hide()
	_end_air()
	_shot = -1.0
	danger = Vector3.INF
	_announced = false
	_leaves.check_t = 0.0
	pile.material_override.set_shader_parameter("scorch",0.0)
	pile.visible = true
	pile.scale = Vector3.ONE
	_leaves.lit = false
	_leaves.burn = 0.0
	_leaves.sparks = 0
	_leaves.clear_t = 0.0
	if pile_fire:
		pile_fire.visible = false


func _gather() -> void:
	pile.visible = _rake.n > 0
	pile.scale = Vector3.ONE*(0.45+0.55*float(_rake.n)/float(drifts.size()))


func ring_pos() -> Vector3:
	return global_position


func play(ok: Callable) -> void:
	var c := ring_pos()
	if mask == 0:
		await B.say(STEP,{"insert":{"eye":c+Vector3(1.11,9.43,6.42), "aim":c, "fov":57.0,"object_only":true}})
		if not ok.call():
			return
	if mask != 7 and not await rake_task(ok):
		return
	var focus := c+Vector3.UP*0.37
	await B.say("c_e1_rakeDone",{"insert":{"eye":c+Vector3(1.99,1.42,2.38),"aim":focus,
		"fov":37.0,"object_only":true}})
	if not ok.call() or not await leaves_task(ok) or not ok.call():
		return
	_close = {}
	await B.say("c_e1_leavesEnd",{"insert":_close, "insert_line":5, "perform":_share})
	if ok.call():
		_roast.clear()


func _share(who: String, act, actor) -> bool:
	if not _roast.serve(who,act,actor):
		return false
	# Frame the actual pose after the previous turns in this conversation.
	_close.merge(_roast.reaction(actor))
	return true


func objective() -> String:
	if _rake.on:
		return G.t("story.ep1.rakeAim")
	if _leaves.on:
		if danger.is_finite():
			return G.t("story.ep1.out")
		return G.t("story.ep1.watch" if _leaves.lit else "story.ep1.task.leaves")
	return ""


func target():
	if _rake.on:
		if _next < 0 or drifts[_next]["in"]:
			var best := INF
			var pos: Vector3 = B.P().pos
			_next = -1
			for i in drifts.size():
				var d = drift_pos(i)
				if d == null:
					continue
				var dist := pos.distance_squared_to(d)
				if dist < best:
					best = dist
					_next = i
		if _next >= 0:
			return [drift_pos(_next)]
		return []
	if _leaves.on:
		if danger.is_finite():
			return [danger]
		return [] if _leaves.lit else [ring_pos()]
	return null


func _request() -> void:
	B.task_card("story.ep1.task.rake",int(_rake.n),drifts.size(),G.t("story.ep1.rakeAim") if _rake.misses > 0 else "")


## Gust the three drifts of leaves into the ring (the heap grows with each). A gust from RAKE_A … RAKE_B m carries the
## drifts it reaches RAKE_PUSH m along the wind, and the ring's stones catch a drift blown across it; closer scatters it,
## farther barely stirs it (misses; hint after three, a wider band bent toward the ring after five). → true when done.
func rake_task(ok: Callable) -> bool:
	_rake.on = true
	var hinted := false
	_request()
	while true:
		await get_tree().process_frame
		if not ok.call():
			_rake.on = false
			return false
		if int(_rake.n) >= drifts.size():
			break
		if int(_rake.misses) >= 3 and not hinted:
			hinted = true
			await B.say("c_e1_rakeHint")
			if ok.call():
				_request()
	_rake.on = false
	if not await B.hold(0.6,ok):
		return false
	B.coach({})
	return ok.call()


func drift_pos(k: int):
	var d: Dictionary = drifts[k]
	return null if bool(d["in"]) or not (d.node as Node3D).visible else (d.node as Node3D).global_position


func _rake_cast(p: Dictionary) -> void:
	if not _rake.on or str(p.get("spell", "")) != "wind":
		return
	var from: Vector3 = p.get("pos", Vector3.ZERO)
	var dir: Vector3 = p.get("dir", Vector3.FORWARD)
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	var c := ring_pos()
	var wide: bool = int(_rake.misses) >= 5
	var a: float = float(RAKE_WIDE[0]) if wide else RAKE_A
	var b: float = float(RAKE_WIDE[1]) if wide else RAKE_B
	var hit := ""
	for d in drifts:
		if bool(d["in"]) or float(d.t) >= 0.0:
			continue
		var v: Vector3 = (d.pos as Vector3) - from
		v.y = 0.0
		var along := v.dot(dir)
		if along < 0.0 or along > 12.0 or (v - dir * along).length() > 1.0 + along * 0.15:
			continue
		var push := dir
		if along < a:
			# too close: the drift bursts and lands off to one side
			push = (dir + Vector3(-dir.z, 0, dir.x) * (1.0 if fmod(B._clock, 2.0) < 1.0 else -1.0)).normalized()
			hit = "strong" if hit != "ok" else hit
			_drift_go(d, (d.pos as Vector3) + push * 1.6, c)
			continue
		if along > b:
			hit = "weak" if hit == "" else hit
			continue
		if wide:
			var to_ring := c - (d.pos as Vector3)
			to_ring.y = 0.0
			push = (dir + to_ring.normalized() * 0.8).normalized()
		hit = "ok"
		_drift_go(d, (d.pos as Vector3) + push * (3.4 if wide else RAKE_PUSH), c)
	match hit:
		"strong":
			_rake.misses = int(_rake.misses) + 1
			B.toast(G.t("story.ep1.scatter"))
		"weak":
			_rake.misses = int(_rake.misses) + 1
			B.toast(G.t("story.ep1.weak"))


## Send a drift along a gust: the ring's stones catch it if its path crosses the ring; never farther than RAKE_MAX out.
func _drift_go(d: Dictionary, to: Vector3, c: Vector3) -> void:
	var from: Vector3 = d.pos
	var seg := to - from
	seg.y = 0.0
	var L := seg.length()
	if L > 0.01:
		var k := clampf((c - from).dot(seg) / (L * L), 0.0, 1.0)
		var near := from + seg * k
		if Vector2(near.x - c.x, near.z - c.z).length() < RING_R - 0.3:
			to = near
	var off := Vector2(to.x - c.x, to.z - c.z)
	if off.length() > RAKE_MAX:
		off = off.normalized() * RAKE_MAX
		to = Vector3(c.x + off.x, 0.0, c.z + off.y)
	to.y = _ground(to.x, to.z)
	d.from = from
	d.to = to
	d.t = 0.0
	var sp = G.sys("spells")
	if sp:
		sp.sfx("canopy",from,1.05,1.17)


func _rake_tick(dt: float) -> void:
	if not _rake.on:
		return
	var c := ring_pos()
	for d in drifts:
		if float(d.t) < 0.0:
			continue
		d.t = float(d.t) + dt / 0.6
		var k := minf(1.0, float(d.t))
		var q: Vector3 = (d.from as Vector3).lerp(d.to, k)
		q.y = _ground(q.x, q.z) + sin(k * PI) * 0.35
		(d.node as Node3D).global_position = q
		d.node.material_override.set_shader_parameter("lift",sin(PI*k))
		if k < 1.0:
			continue
		d.t = -1.0
		d.pos = d.to
		if Vector2((d.pos as Vector3).x - c.x, (d.pos as Vector3).z - c.z).length() <= RING_R - 0.15:
			d["in"] = true
			(d.node as Node3D).visible = false
			_rake.n = int(_rake.n) + 1
			mask |= 1<<int(d.id)
			_gather()
			var vars = S.vars()
			if vars is Dictionary:
				vars[SAVED] = mask
				S.save()
			_request()
			var sp = G.sys("spells")
			if sp:
				sp.sfx("canopy",c,0.78,1.49)
		else:
			_grade(d.node,d.pos)


## Aimed ignition follows the hand to the pile. A missed bolt, splash,
## charged cast or combat target keeps the ordinary field behaviour.
func _flick(c: Dictionary) -> Dictionary:
	if not _leaves.on or _leaves.lit or c.id != "fire" or c.form != "small" or _shot >= 0.0:
		return {}
	var to := ring_pos()+Vector3.UP*0.422
	var gap: Vector3 = to-c.origin
	var aim: Vector3 = c.dir.normalized()
	var along := gap.dot(aim)
	if along < 0.0 or along > 30.0 or (gap-aim*along).length() > RING_R:
		return {}
	var p = B.P()
	if not p or not p.ray(c.origin,to,true).is_empty():
		return {}
	_start = c.origin
	_shot = 0.0
	c.S.sfx("cast_fire",_start,0.86)
	_arc(_start,0.063)
	return {"prop_shot":{"hearth":true}}


func _arc(origin: Vector3, width: float) -> void:
	var fx = G.sys("fx")
	if fx:
		_end_air()
		_air = fx.trail({"pos":origin,"color":Color("ffbd51"),"width":width,"life":0.265,"intensity":2.53,
			"style":"comet","color2":Color("ff5321")})
	_cinder.global_position = origin
	_cinder.show()
	_flying = true


func _end_air() -> void:
	_flying = false
	if _cinder:
		_cinder.hide()
	if _air:
		_air.stop()
		_air = null


func _flight(start: Vector3, end: Vector3, height: float, last: float, next: float) -> void:
	_cinder.global_position = start.lerp(end,next)+Vector3.UP*(4.0*height*next*(1.0-next))
	_cinder.rotation.y = next*7.0
	if not _air:
		return
	var steps := maxi(1,ceili(32.0*(next-last)))
	for i in steps:
		var u := lerpf(last,next,(i+1.0)/steps)
		_air.push(start.lerp(end,u)+Vector3.UP*(4.0*height*u*(1.0-u)))


func _light_pile() -> void:
	_leaves.lit = true
	_leaves.burn = 0.0
	_shot = -1.0
	_end_air()
	var pos := ring_pos()+Vector3.UP*0.422
	var sp = G.sys("spells")
	if sp:
		sp.sfx("cast_fire_2",pos,0.68,0.87)
		sp.burst("embers",pos,{"scale":0.5,"dir":Vector3.UP, "normal":Vector3.UP})
	B.task_card("story.ep1.watch")


func applied(p: Dictionary) -> void:
	if not _leaves.on or _leaves.lit or str(p.get("element", "")) != "fire":
		return
	var at = p.get("pos")
	if at is Vector3 and Vector2(at.x - ring_pos().x, at.z - ring_pos().z).length() <= RING_R + float(p.get("radius", 0.0)):
		_light_pile()



## Light the pile; it spits three sparks into the grass outside the ring (the world's grass fire); water or wind on them.
## Grass burning past 6 m: Fran sweeps it out (a miss) and piles new leaves. Done: the pile burned down, nothing burning.
func leaves_task(ok: Callable) -> bool:
	var E = G.sys("elements")
	var sp = G.sys("spells")
	if sp:
		sp.prop_cast = _flick
	var misses := 0
	var hinted := false
	_leaves.on = true
	_leaves.swept = false
	_leaves.wide = false
	_pile_reset()
	B.task_card("story.ep1.task.leaves")
	while true:
		await get_tree().process_frame
		if not ok.call():
			_leaves.on = false
			return false
		if _leaves.swept:
			_leaves.swept = false
			misses += 1
			_leaves.on = false
			_end_air()
			if E and E.fire:
				_quench(E.fire)
			await B.say("c_e1_leavesFran")
			if not ok.call():
				return false
			if misses >= 3 and not hinted:
				hinted = true
				await B.say("c_e1_leavesHint")
			if misses >= 5:
				_leaves.wide = true
			if not ok.call():
				return false
			_pile_reset()
			_leaves.on = true
			B.task_card("story.ep1.task.leaves")
			continue
		if _leaves.lit and float(_leaves.burn) >= PILE_BURN and float(_leaves.clear_t) >= 2.0:
			break
	_leaves.on = false
	if sp and sp.prop_cast == _flick:
		sp.prop_cast = Callable()
	B.coach({})
	return true


func _spark(fire, start: Vector3, dt: float) -> void:
	var i: int = _leaves.sparks
	if i >= (1 if _leaves.wide else 3):
		return
	var t := float(_leaves.burn)-float(DUE[i])+ARC
	if t < 0.0:
		return
	if not _flying:
		_arc(start,0.145)
	var at := _landing[i]
	_flight(start,at,1.52,clampf((t-dt)/ARC,0.0,1.0),minf(t/ARC,1.0))
	if t < ARC:
		return
	_end_air()
	_leaves.sparks += 1
	var caught: bool = fire.ember(at.x,at.z,_source,YOUNG)
	var sp = G.sys("spells")
	if sp:
		sp.burst("embers" if caught else "hit_water",at,{"scale":0.27 if caught else 0.142, "normal":Vector3.UP,"dir":Vector3.UP})
		sp.sfx("cast_fire_2" if caught else "splash",at,0.4,1.52)
	if caught:
		_leaves.clear_t = 0.0
		_leaves.check_t = 0.0
		if not _announced:
			_announced = true
			var lines = G.raw("story.dlg.client.c_e1_leavesSpark")
			if lines is Array and not lines.is_empty():
				B.toast(str(lines[0].text),1.25)
	elif not danger.is_finite():
		B.toast(G.t("story.ep1.wetAsh"),1.36)


func tick(dt: float) -> void:
	if _roast.t >= 0.0:
		_roast.tick(dt)
	if not visible or G.mode != "play":
		return
	_rake_tick(dt)
	if not _leaves.on:
		return
	var E = G.sys("elements")
	if not E or not E.fire:
		return
	var c := ring_pos()
	if _shot >= 0.0:
		var last := _shot
		var goal := c+Vector3.UP*0.422
		_shot = minf(1.0,last+dt/clampf(goal.distance_to(_start)/28.0,0.145,0.89))
		_flight(_start,goal,0.223,last,_shot)
		if _shot >= 1.0:
			_light_pile()
	if _leaves.lit:
		_leaves.burn += dt
		var k: float = clampf(1.0 - float(_leaves.burn) / PILE_BURN, 0.0, 1.0)
		pile.scale = Vector3(1.0, 0.25 + 0.75 * k, 1.0)
		pile.material_override.set_shader_parameter("scorch",1.0-k)
		pile_fire.visible = k > 0.02
		pile_fire.heat = 0.25 + 0.85 * k
		pile_fire.position.y = 0.121 + 0.386*pile.scale.y
		pile_fire.ground = pile_fire.position.y
		_coals.visible = k < 0.26
		if k <= 0.0:
			pile.visible = false
		_spark(E.fire,c+Vector3.UP*0.72,dt)
	_leaves.check_t -= dt
	if _leaves.check_t > 0.0:
		return
	# Only the stones need protection. Renew while the lesson runs.
	_leaves.check_t = 0.16
	E.fire.wet(c.x,c.z,RING_R+0.12,0.74)
	var far := 0.0
	var last := danger.is_finite()
	danger = Vector3.INF
	for cell in E.fire.cells.values():
		if cell.s <= 0.0 or cell.source != _source:
			continue
		var d := Vector2(float(cell.x)-c.x,float(cell.z)-c.z).length()
		if d > far:
			far = d
			danger = Vector3(cell.ax,cell.ay+0.56,cell.az)
	if last != danger.is_finite():
		B.task_card("story.ep1.out" if danger.is_finite() else "story.ep1.watch")
	if far > FIRE_LIMIT:
		_leaves.swept = true
		return
	_leaves.clear_t = 0.0 if danger.is_finite() else float(_leaves.clear_t) + 0.16
