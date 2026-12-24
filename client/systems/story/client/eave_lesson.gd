extends Node3D
## Fran's calendar. Resolve the same gust at the three slopes and at
## the more fragile teeth below. Keep the snow mask and the real count
## of lost icicles through a load, including during the teacher's reply.
const Craft := preload("res://systems/story/client/winter_craft.gd")
const Store := preload("res://systems/story/client/wood_store.gd")
const STEP := "c_e1_eave"
const SAVE := "winter_roof"
const EAVE := ["c_e1_eaveA", "c_e1_eaveB", "c_e1_eaveC"]
const EAVE_ICE := ["c_e1_eaveIceA", "c_e1_eaveIceB", "c_e1_eaveIceC"]
const EAVE_Z := [2.2, 0.0, -2.2]        # m along the wall (+z: toward the porch) from c_e1_leanTo
const EAVE_SNOW := [0.08, 0.16, 0.27]   # m of snow on each run
const EAVE_ICE_LEN := [0.36, 0.55, 0.8]
const EAVE_ICE_R := [0.028, 0.05, 0.08]
const EAVE_REGROW := 2.4
const TOUCHDOWN := 1.86

signal result(r: Dictionary)
var B
var S
var active := false
var resumed := false
var mask := 0
var drops := 0
var misses := 0
var weak := 0
var hat := false
var _hat_said := false
var _timing := {}
var runs: Array[Dictionary] = []
var teeth: Array[Dictionary] = []
var _generation := 0
var _miss_cd := 0.0


func _init(stage) -> void:
	B = stage
	S = stage.S
	name = "SnowLoad"


func build() -> void:
	global_transform = B.props.shelter.global_transform
	var rake := Basis(Vector3.BACK, Store.pitch)
	var ground := Craft.new()
	for i in 3:
		var z: float = EAVE_Z[i]
		var depth: float = EAVE_SNOW[i]
		var pack := Craft.new()
		pack.drift(Vector3.ZERO, Vector2(0.94,1.087), depth, 1.3 + i*2.7, true)
		for j in 3:
			var lip := Vector3(0.95 - 0.048*sin(i*1.14+j),0.0,-0.75 + j*0.68 + sin(i*1.3)*0.064)
			pack.drift(lip,Vector2(0.207,0.293),depth*(0.55 + 0.24*cos(i*2.15+j*1.76)),z+j)
		var sn := pack.put(self,"Pack%d" % i)
		sn.position = Store.CENTRE + rake * Vector3(0.118,0.001,z)
		sn.rotation.z = Store.pitch
		var m := Craft.new()
		m.drift(Vector3.ZERO, Vector2(0.71,1.12), 0.08 + depth*1.08, z)
		m.drift(Vector3(0.42,0,-0.27), Vector2(0.44,0.71), depth*0.57,z*0.7)
		var bed := m.put(self,"Foot%d" % i)
		bed.position = Vector3(TOUCHDOWN,0,z)
		runs.append({"node":sn,"p0":sn.position,"on":true,"t":0.0,"landed":bed})
		ground.drift(Vector3(2.84,0,z),Vector2(0.61,1.17),0.041+i*0.01,z)
		var tooth := Craft.new()
		tooth.frost(Vector3.ZERO, EAVE_ICE_R[i], EAVE_ICE_LEN[i], 3298+i)
		var ic := tooth.put(self,"Blade%d" % i)
		ic.position = Vector3(0.904, Store.LOW-0.207,z)
		teeth.append({"node":ic,"p0":ic.position,"state":"hang","t":0.0,"wave":0.0})
	ground.put(self,"OldDrifts")


func _field(record: Dictionary, k: String, cap: int) -> int:
	var v = record.get(k)
	return clampi(int(v),0,cap) if v is int or v is float else 0


func stop() -> void:
	_generation += 1
	if active:
		active = false
		_widen(false)
		result.emit({})


## done: the lesson is over and its work stays done (the ice before the door comes next).
func reset(in_lesson: bool, done := false) -> void:
	stop()
	_timing.clear()
	_miss_cd = 0.0
	var v = S.vars() if in_lesson else null
	var saved = v.get(SAVE) if v is Dictionary else null
	resumed = saved is Dictionary
	var row: Dictionary = saved if resumed else {}
	mask = 7 if done else _field(row,"mask",7)
	drops = _field(row,"lost",99999)
	weak = _field(row,"weak",99999)
	misses = _field(row,"misses",99999)
	hat = false
	_hat_said = false
	for i in runs.size():
		var r := runs[i]
		var n: Node3D = r.node
		n.position = r.p0
		n.rotation = Vector3.BACK * Store.pitch
		n.scale = Vector3.ONE
		r.on = not bool(mask & (1 << i))
		n.visible = r.on
		r.t = 0.0
		r.landed.visible = not bool(r.on)
		var e := teeth[i]
		e.state = "hang"
		e.t = 0.0
		e.wave = 0.0
		e.node.position = e.p0
		e.node.rotation = Vector3.ZERO
		e.node.scale = Vector3.ONE
		e.node.show()


func _save() -> void:
	var v = S.vars()
	if v is Dictionary:
		v[SAVE] = {"mask":mask,"lost":drops,"weak":weak,"misses":misses}
		S.save()


func left() -> int:
	var count := 0
	for r in runs:
		count += int(bool(r.on))
	return count


func targets() -> Array:
	var positions := []
	var kp = B.kit_props()
	if not kp:
		return positions
	# Start at the stronger end. Do not send her back to the bench
	# or request a gust on the bare boards of a finished run.
	for i in [2,1,0]:
		if runs[i].on:
			positions.append(kp.center(EAVE[i]))
	return positions


func view() -> Dictionary:
	return {"eye":to_global(Vector3(7.36,3.62,3.4)), "aim":to_global(Vector3(1.33,1.84,0)),
		"fov":42.0,"object_only":true}


func _widen(on: bool) -> void:
	var kp = B.kit_props()
	if kp:
		for id in EAVE + EAVE_ICE:
			kp.widen(id,on)


func _card() -> void:
	B.task_card("story.ep1.task.eave",3 - left(),3)


func wind() -> void:
	if active:
		_check.call_deferred(_generation)


func _mark(KP) -> void:
	for id in EAVE + EAVE_ICE:
		var rows: Array = KP.gusts(id)
		_timing[id] = float(rows[-1].t) if rows.size() else -1.0


## After a wind cast (deferred: the kit has weighed it at all six by then): which runs it cleared, which icicles it
## dropped, or that it reached the roof and did nothing.
func _check(generation: int) -> void:
	var KP = B.kit_props()
	if generation != _generation or not active or not is_inside_tree() or KP == null:
		return
	var r := {"cleared": [], "dropped": [], "weak": false}
	var touched := false
	for i in 3:
		var rows: Array = KP.gusts(EAVE[i])
		if rows.size() and float(rows[-1].t) > float(_timing.get(EAVE[i], -1.0)):
			touched = true
			if bool(runs[i].on) and str(rows[-1].verdict) != "soft":
				r.cleared.append(i)
		var ri: Array = KP.gusts(EAVE_ICE[i])
		if ri.size() and float(ri[-1].t) > float(_timing.get(EAVE_ICE[i], -1.0)):
			touched = true
			if str(teeth[i].state) == "hang" and str(ri[-1].verdict) == "hard":
				r.dropped.append(i)
	_mark(KP)
	if not touched:
		if _miss_cd <= 0.0:
			_miss_cd = 2.4
			B.toast(G.t("story.ep1.eaveAim"))
		return
	var player = B.P()
	hat = false
	for i in r.cleared:
		mask |= 1 << i
		var m := runs[i]
		m.on = false
		m.t = 0.0
		var bed: Vector3 = m.landed.global_position
		if player and Vector2(player.pos.x - bed.x, player.pos.z - bed.z).length() < 1.21:
			hat = true
	for i in r.dropped:
		teeth[i].state = "fall"
		teeth[i].t = 0.0
		drops += 1
	for e in teeth:
		e.wave = 1.0
	r.weak = r.cleared.is_empty() and r.dropped.is_empty()
	if r.weak:
		weak += 1
	if r.weak or not r.dropped.is_empty():
		misses += 1
	_save()
	result.emit(r)


func play(ok: Callable) -> void:
	if not resumed:
		await B.say("c_e1_eave", {"insert":view()})
		if not ok.call():
			return
	var kp = B.kit_props()
	if not kp or not kp.precise(EAVE[0]):
		push_warning("[ep1] no precision data for wood store")
		return
	B.task = "wind"
	B.ready_wind()
	_mark(kp)
	active = true
	var generation := _generation
	_widen(misses >= 5)
	_save()
	if left() > 0:
		_card()
	while left() > 0:
		var r: Dictionary = await result
		if generation != _generation or not ok.call() or r.is_empty():
			return
		if r.dropped.size():
			if drops == r.dropped.size():
				await B.say("c_e1_eaveDrop", {"insert":view()})
			else:
				B.toast(G.t("story.ep1.eaveDrop"))
		elif r.weak:
			if weak == 1:
				await B.say("c_e1_eaveWeak")
			else:
				B.toast(G.t("story.ep1.eaveWeak"))
		if generation != _generation or not ok.call():
			return
		if hat and not _hat_said:
			_hat_said = true
			await B.say("c_e1_eaveHat")
		if generation != _generation or not ok.call():
			return
		if misses == 3 and left() > 0 and (r.weak or not r.dropped.is_empty()):
			await B.say("c_e1_eaveHint", {"insert":view()})
		if not ok.call() or generation != _generation:
			return
		if misses >= 5:
			_widen(true)
		if left() > 0:
			_card()
	active = false
	_widen(false)
	B.task = ""
	B.coach({})
	B.lset("ep1_eave",drops)
	# Hold for the final pack to reach the lawn, including the case in
	# which the last gust also dislodged a tooth.
	await B.wait(1.13)
	if ok.call() and generation == _generation:
		await B.say("c_e1_eaveEnd",{"insert":view()})


static func powder(at: Vector3, size: float, impact := false) -> void:
	var sp = G.sys("spells")
	if sp:
		sp.burst("snow", at, {"scale":size,"normal":Vector3.UP})
		if impact:
			sp.sfx("hit_wind",at,0.22,0.68)


func tick(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_miss_cd = maxf(0.0,_miss_cd-dt)
	for i in runs.size():
		var e := runs[i]
		var n: Node3D = e.node
		if bool(e.on) or not n.visible:
			continue
		var t: float = float(e.t) + dt
		e.t = t
		var start: Vector3 = e.p0
		if t < 0.48:
			n.position = start + Vector3.RIGHT.rotated(Vector3.BACK,Store.pitch) * (3.77*t*t)
			continue
		var air := t-0.48
		var y := 2.39 - 1.35*air - 4.905*air*air
		var tumble := smoothstep(0.0,0.60,air)
		n.position = Vector3(0.934+1.63*air,y,start.z)
		n.rotation.z = Store.pitch - 0.77*tumble
		n.scale = Vector3(1.0-0.47*tumble,1.0+0.38*tumble,1.0-0.2*tumble)
		if y <= 0.49:
			n.hide()
			e.landed.show()
			powder(e.landed.global_position + Vector3.UP*0.26,0.64,true)
			var p = B.P()
			if hat and p and p.pos.distance_squared_to(e.landed.global_position) < 1.75:
				powder(p.pos + Vector3.UP*1.72,0.45)
	for i in teeth.size():
		var e := teeth[i]
		var n: Node3D = e.node
		match str(e.state):
			"hang":
				if e.wave > 0.0:
					e.wave = maxf(0.0,e.wave-dt)
					n.rotation.x = 0.068*sin((1.0-float(e.wave))*(19.0-3.0*i))*float(e.wave)
			"fall":
				e.t = float(e.t) + dt
				var t: float = e.t
				n.rotation.x = t*0.81
				n.position = e.p0 + Vector3(0.72*t,-4.905*t*t,0.0)
				if n.position.y <= float(EAVE_ICE_LEN[i])*cos(n.rotation.x)+0.04:
					n.hide()
					e.state = "gone"
					e.t = 0.0
					var p := n.global_position + Vector3.DOWN*float(EAVE_ICE_LEN[i])+Vector3.UP*0.06
					var sp = G.sys("spells")
					if sp:
						sp.burst("shatter_ice",p,{"scale":0.29,"normal":Vector3.UP})
						sp.sfx("shatter_ice",p,0.49,1.21-0.16*i)
			"gone":
				e.t = float(e.t) + dt
				if float(e.t) >= EAVE_REGROW:
					n.position = e.p0
					n.rotation = Vector3.ZERO
					e.wave = 0.0
					n.scale = Vector3(1,0.05,1)
					n.show()
					e.state = "grow"
					e.t = 0.0
					powder(n.global_position,0.18)
			"grow":
				e.t = float(e.t) + dt
				var k := minf(1.0,float(e.t)/0.7)
				n.scale = Vector3(1,maxf(0.05,k),1)
				if k >= 1.0:
					e.state = "hang"
