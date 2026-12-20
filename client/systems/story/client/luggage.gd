extends RefCounted
## The last knot at the cottage. The prompts and the release read the same
## live contact (including the brief grace period after crossing the shaft).

const Kitchen := preload("res://systems/story/client/hearth_craft.gd")
const Gear := preload("res://systems/craft/travel_kit.gd")
const CASE := "c_e1_franTrunk"
const BROOM := "c_e1_franBroom"
const PATH_KEY := "cottage_walk"
const PACK := "c_e1_packing"
const THREAD := "c_e1_trunk"
const TURN := "c_e1_turn"
const GLADE := "c_e1_glade"

var Y
var B
var key := ""
var _cue := ""
var _was_carrying := false
var _misplaced := false
var _kettle: Node3D
var parcel: Node3D
var parked: Node3D
var _straps: Node3D
var _case_mesh: Node3D
var _rest := Transform3D.IDENTITY
var _last_stick := Transform3D.IDENTITY
var _last_chest := Transform3D.IDENTITY
var _join := 1.0
var _flying := false
var _watch := false
var _walking := false
var _rise := 0.0
var _rest_glade := Transform3D.IDENTITY
var _start := Transform3D.IDENTITY
var _carry_time := 0.0


func _init(year) -> void:
	Y = year
	B = Y.B


func reset(id: String, restore: bool) -> void:
	clear()
	var stroll := not restore and key == TURN and id == GLADE
	var keep := not restore and key == THREAD and id == TURN
	if keep:
		var C = G.sys("craft")
		if C and C.mode == "aim":
			C.drop()
	key = id
	if key == PACK:
		_tea()
	if key == THREAD:
		_last_stick = Transform3D.IDENTITY
		_last_chest = Transform3D.IDENTITY
	if key in [TURN,GLADE]:
		_start = _rest
		_park(keep)
	if key == GLADE:
		_depart(stroll)
	_cue = ""
	_misplaced = false
	_was_carrying = false


func _props():
	return B.S.layer.kit.props


func _lost(a, b) -> bool:
	if a == null or b == null:
		return true
	var door: Vector3 = B.place("c_e1_packFran")
	return (not a.held and a.global_position.distance_squared_to(door) > 64.0) or \
		(not b.held and b.global_position.distance_squared_to(door) > 64.0)


func _step() -> String:
	var p = _props()
	var a = p.node(CASE)
	var b = p.node(BROOM)
	var C = G.sys("craft")
	if not C:
		return "start"
	var held = C.holding
	if _lost(a, b) and held == null:
		return "recall"
	if C.mode == "hold":
		if held == null or (held != a and held != b):
			return "leave"
		if C.offers(a, b):
			return "tie"
		if C.assembly_of(held).size() > 1:
			return "snip"
		return "case" if held == a else "broom"
	if a and b and C.assembly_of(a).has(b):
		return "done"
	if C.mode == "aim":
		return "grabBroom" if b and C.aimed == b else "aim"
	return "start"


func objective() -> String:
	return B.S.fill(G.t("story.ep1.luggage." + _step()))


func tick(dt: float) -> void:
	if key in [TURN,GLADE]:
		if _join < 1.0:
			_fraction(dt)
		if _walking:
			_on_path(dt)
		_mount()
		return
	if key != THREAD:
		return
	_remember()
	var current := _step()
	if current == _cue:
		return
	if current in ["case", "broom", "tie", "snip"]:
		_was_carrying = true
	elif _was_carrying:
		_misplaced = true
		_was_carrying = false
	_cue = current
	var q = G.sys("quests")
	if q:
		q.refresh()


func offer_return() -> void:
	B.hot(func(): return B.place("c_e1_packFran"), "story.prompt.c_e1_luggage", _recall, 4.8, _can_recall)


func _can_recall() -> bool:
	if key != THREAD or B.S.busy:
		return false
	var C = G.sys("craft")
	if not C or C.holding:
		return false
	var p = _props()
	var a = p.node(CASE)
	var b = p.node(BROOM)
	if a and b and C.assembly_of(a).has(b):
		return false
	return _misplaced or _lost(a, b) or C.assembly_of(a).size() > 1 or C.assembly_of(b).size() > 1


func _recall() -> void:
	if not _can_recall():
		return
	if _props().return_pair(CASE):
		_misplaced = false
		_cue = ""
		B.toast(G.t("story.ep1.luggage.found"))


## Pick up the pose before the kit retires both rigid bodies. The
## finished lashings tighten over the same lid at the same spot.
func _remember() -> void:
	var p = _props()
	var broom = p.node(BROOM)
	var chest = p.node(CASE)
	if broom and chest:
		_last_stick = broom.global_transform
		_last_chest = chest.global_transform


func clear() -> void:
	_walking = false
	_flying = false
	if _kettle:
		_kettle.hide()
	if is_instance_valid(parked):
		parked.hide()
	if is_instance_valid(parcel):
		parcel.hide()
	if _watch:
		var cam = G.sys("camera")
		if cam:
			cam.end_glance()
		_watch = false


func _park(keep: bool) -> void:
	if not is_instance_valid(parked):
		parked = Gear.loose_broom()
		parked.name = "PackedBroom"
		var stick := parked.get_child(0) as Node3D
		Gear.packed(stick)
		_case_mesh = stick.get_node("TravelChest")
		_straps = stick.get_node("CrossLashing")
		Y.add_child(parked)
	var place: Vector3 = B.place("c_e1_broomSpot")
	var yaw := 0.0
	if key == GLADE:
		place = B.place("c_e1_gladeFran") + Vector3(-1.07,0,0.18)
		var p = B.P()
		if p:
			place.y = p.ground_y_at(place.x, place.z, place.y+1.4)
		yaw = -0.67
	elif keep and _last_stick.origin.distance_squared_to(place) < 12.25:
		place.x = _last_stick.origin.x
		place.z = _last_stick.origin.z
		yaw = _last_stick.basis.get_euler().y
	_rest = Transform3D(Basis(Vector3.UP,yaw),place+Vector3.UP*0.082)
	_join = 0.0 if keep and _last_chest.origin.distance_squared_to(place) < 6.25 else 1.0
	_fraction(0.0)
	_mount()


func _fraction(dt: float) -> void:
	_join = minf(_join + dt * 2.15, 1.0)
	var u := smoothstep(0.0,1.0,_join)
	parked.global_transform = _last_stick.interpolate_with(_rest,u) if _join < 1.0 else _rest
	var end := _rest * Gear.GROUND * Transform3D(Basis.IDENTITY,Gear.SEAT)
	if _join < 1.0:
		end = _last_chest.interpolate_with(end,u)
		end.origin.y += sin(u*PI)*0.26
	_case_mesh.global_transform = end
	_straps.visible = _join > 0.73


func _mount() -> void:
	var C = G.sys("cast")
	var n = C.get_npc("fran") if C else null
	var present: bool = n and is_instance_valid(n.broom)
	if present and (not is_instance_valid(parcel) or parcel.get_parent() != n.broom):
		if is_instance_valid(parcel):
			parcel.queue_free()
		parcel = Node3D.new()
		parcel.name = "Parcel"
		Gear.trim(parcel)
		Gear.packed(parcel)
		n.broom.add_child(parcel)
	if is_instance_valid(parcel):
		parcel.visible = present
	parked.visible = not (present and n.broom.visible)


## The low approach is outside the porch and the bench. Keep clearance
## over the pupil before the tail and the load swing across the path.
static func route(u: float) -> Vector3:
	var t := smoothstep(0.036,0.955,u)
	var a := t*TAU
	var lift := smoothstep(0.0,0.213,u) * (1.0-smoothstep(0.786,1.0,u))
	return Vector3(-2.28*sin(a),lift*(2.45 + 0.9*sin(u*PI)),(1.0-cos(a))*2.91 + 0.46*lift)


static func _aim(home: Vector3, u: float) -> Vector3:
	var middle := Vector3(0,1.46,2.4)
	return home + route(u).lerp(middle,0.22) + Vector3.UP*0.98


func _show(home: Vector3, span: float) -> void:
	var cam = G.sys("camera")
	if not cam or not cam.cam or cam.cinematic_active:
		return
	var first := _aim(home,0.0)
	var high := _aim(home,0.5)
	var size: Vector2 = cam.cam.get_viewport().get_visible_rect().size
	var fov := clampf(44.0*1.25*size.y/maxf(size.x,1.0),43.0,72.0)
	for offset: Vector3 in [Vector3(-6.42,2.26,3.04),Vector3(6.88,2.5,6.2),Vector3(-6.62,2.52,6.53),Vector3(-1.75,2.8,10.45)]:
		var eye := home+offset
		if cam.dialogue_blocked(_aim(home,0.30),eye) or cam.dialogue_blocked(_aim(home,0.70),eye):
			continue
		cam.glance({"eye":eye,"aim":first,"fov":fov,"wide":true,"pair":true},high,span)
		if cam.showing_pair:
			_watch = true
			return


func turn(span: float) -> void:
	var C = G.sys("cast")
	var home = C.pos_of("fran") if C else null
	if not home is Vector3 or key != TURN:
		return
	var cam = G.sys("camera")
	var t := 0.0
	var last := Vector3.ZERO
	var flight := {"air":Vector3.ZERO,"dip":0.0,"gaze":0.0,"bank":0.0,"pitch":0.0,"stop":0.0}
	_flying = true
	_show(home,span)
	while t < span and Y.is_inside_tree() and key == TURN and _flying:
		var dt: float = await B.stepped
		if dt < 0.0 or key != TURN or not _flying:
			return
		t += dt
		var u := clampf(t/span,0.0,1.0)
		var off := route(u)
		var velocity := (off-last)/maxf(0.001,dt)
		var speed := smoothstep(0.32,5.4,velocity.length())
		var arc := smoothstep(0.036,0.955,u)*TAU
		var yaw := atan2(-2.28*cos(arc),2.91*sin(arc))
		var sweep := sin(u*PI)
		flight.air = velocity
		flight.dip = speed*0.38
		flight.gaze = minf(1.0,1.95*sweep)*0.72
		flight.bank = -0.47*sweep*speed
		flight.stop = smoothstep(0.65,0.86,u)*(1.0-smoothstep(0.89,1.0,u))
		flight.pitch = clampf(-velocity.y*0.071 + float(flight.stop)*0.12,-0.28,0.36)
		C.air_pose("fran",home+off,yaw,true,flight)
		last = off
		if _watch:
			_watch = cam.pan_glance(_aim(home,u))
	C.air_pose("fran",home,0.0,false)
	_flying = false
	if _watch:
		cam.end_glance()
		_watch = false


func _tea() -> void:
	if not _kettle:
		var body := Kitchen.new()
		body.pot_body()
		_kettle = body.put(Y,"TheMorningKettle")
		var cap := Kitchen.new()
		cap.cap()
		cap.put(_kettle,"Cap").position = Vector3.UP*0.189
		_kettle.rotation.y = -1.02
	var spot: Vector3 = B.place("c_e1_trunkSpot")+Vector3(-0.49,0.008,-0.27)
	_kettle.global_position = spot
	_kettle.show()


## The little kettle she taught the pupil to fill comes home with
## her. Pull out on the last line to reveal the two playable objects.
func pack_shots() -> Dictionary:
	var p = _props()
	var chest = p.node(CASE)
	var stick = p.node(BROOM)
	if not chest or not stick or not _kettle:
		return {}
	var tea := _kettle.global_position + Vector3.UP*0.146
	var face: Vector3 = chest.global_position
	var middle := face.lerp(stick.global_position,0.47)
	var width := clampf(face.distance_to(stick.global_position)*0.46,0.83,1.5)
	return {
		3: {"eye":tea+Vector3(-0.54,0.36,0.74),"aim":tea+Vector3(0.074,-0.04,0),"fov":38.0,"object_only":true},
		13: {"eye":middle+Vector3(1.44,2.28,2.24)*width,"aim":middle+Vector3(0.085,0,0.154),"fov":45.0,"object_only":true}
	}


## Keep the usual quest destination and save id. Before this walk existed
## a glade save put both witches at the clover. It still should.
func _depart(just_left: bool) -> void:
	var record = B.S.vars()
	var old = record.get(PATH_KEY) if record is Dictionary else null
	var cast = G.sys("cast")
	var company = B.S.layer.kit.companions
	if not cast or not company or not record is Dictionary:
		return
	if not just_left and not old is Dictionary:
		return
	var home: Vector3 = B.place("c_e1_packFran")
	var end: Vector3 = B.place("c_e1_gladeFran")
	var route_pts := [home,home+Vector3(0.52,0,2.14),home+Vector3(2.42,0,4.42),
		home+Vector3(6.78,0,8.52),end]
	var leg := 1
	var progress := 0.0
	if not just_left:
		if not (typeof(old.get("leg")) in [TYPE_INT, TYPE_FLOAT] and typeof(old.get("u")) in [TYPE_INT, TYPE_FLOAT]):
			return
		leg = clampi(int(old.leg),1,route_pts.size()-1)
		progress = clampf(float(old.u),0.0,1.0)
	var pos: Vector3 = route_pts[leg-1].lerp(route_pts[leg],progress)
	pos.y = B.S.ground(pos.x,pos.z,pos.y+1.0)
	# The cast can tick a frame before or after a quest changes.
	cast.stage()
	var n = cast.get_npc("fran")
	if not n:
		return
	var first: float = -0.53 if just_left else B.face_to(route_pts[leg-1],route_pts[leg])
	company.stroll("fran",route_pts,leg,pos,first,1.93,7.4)
	var cam = G.sys("camera")
	var player = B.P()
	if just_left and player and cam and player.speed < 0.4 and not cam.free_fly and cam.rig == null and cam.track == null:
		cam.set_behind(B.face_to(player.pos,route_pts[2]))
		cam.snap()
	_rest_glade = _rest
	_walking = true
	_rise = 0.0 if just_left else 1.0
	_carry_time = 0.0
	record[PATH_KEY] = {"leg":leg,"u":progress}
	_on_path(0.0)


func _on_path(dt: float) -> void:
	var company = B.S.layer.kit.companions
	var record = B.S.vars()
	var live: Dictionary = company.stroll_state("fran")
	if live.is_empty() or not (record is Dictionary):
		_walking = false
		parked.global_transform = _rest_glade
		return
	var i: int = live.leg
	var pos: Vector3 = live.pos
	var t: float = live.u
	record[PATH_KEY].leg = i
	record[PATH_KEY].u = t
	_carry_time += dt
	_rise = minf(1.0,_rise+dt*1.16)
	var follow := pos + Vector3(-1.06,0.98,0.51) + Vector3.UP*0.058*sin(_carry_time*4.77)
	# Keep the levitating case above a pupil crossing between the two.
	var pupil = B.P()
	if pupil:
		var along_stick := Vector3(0.728,0,0.686)
		var below := Geometry3D.get_closest_point_to_segment(pupil.pos,follow-along_stick,follow+along_stick)
		var gap := Vector2(below.x-pupil.pos.x,below.z-pupil.pos.z).length()
		var lift := (1.0-smoothstep(0.74,2.1,gap))*clampf(pupil.pos.y+2.42-follow.y,0.0,2.3)
		follow.y += lift
	var yaw := 0.815
	var beside := Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-0.062),follow)
	var along := _start.interpolate_with(beside,smoothstep(0.0,1.0,_rise))
	var land := smoothstep(0.60,1.0,t) if live.last else 0.0
	parked.global_transform = along.interpolate_with(_rest_glade,land)
	if live.done:
		_walking = false
		company.stop("fran")
		parked.global_transform = _rest_glade
		record.erase(PATH_KEY)
