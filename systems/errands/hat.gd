class_name ErrandHat
extends RefCounted
## er_hat's lost hat (web errands.js `hat`): torn off the painter's head by the gust of his offer dialogue, it rides
## the wind across the moor from waypoint to waypoint (HAT.path, heights above the ground) toward the dead trees,
## tumbling and shying from her reaching hand; a wind spell of hers whose line passes near it catches it and carries it
## back toward her for a moment; uncaught after HAT.maxT s (or at the path's end) it settles in the tallest snag
## (HAT.landing). Caught on the broom within catchBroom m (catchR on foot). States: head · fly · stuck · held · home.
## Mid-flight is not saved: a reload puts it in the snag (step chase) or in her hands (step return).

var E                      # the errands system
var H: Dictionary = {}     # data HAT
var mesh: Node3D
var state := "head"
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var t := 0.0
var i := 0
var gust_t := 0.0
var dodge_cd := 0.0
var from := Vector3.ZERO
var landing := Vector3.ZERO
var path: Array = []
var spun := 0.0
var worn: Actor = null
var trail_t := 0.0


func _init(errands, hat_data: Dictionary) -> void:
	E = errands
	H = hat_data


func init(root: Node3D) -> void:
	_ensure(root)
	var ld: Dictionary = H.get("landing", {})
	landing = E.resolve_at(str(ld.get("lm", "")), ld)
	var W = G.sys("world")
	path.clear()
	for p in H.get("path", []):
		var x := float(p[0])
		var z := float(p[1])
		path.append(Vector3(x, (W.height_at(x, z) if W else 0.0) + float(p[2]), z))


## the hat node (made again if the actor wearing it was freed with it)
func _ensure(root: Node3D = null) -> bool:
	if mesh != null and is_instance_valid(mesh):
		return true
	var r: Node3D = root if root else E.root
	if r == null:
		return false
	mesh = ErrandProps.hat()
	mesh.visible = false
	mesh.scale = Vector3.ONE * 0.84
	r.add_child(mesh)
	worn = null
	return true


## Put it where the saved state says: on his head, in the snag, in her hands, back on his head.
func restore() -> void:
	var s = E.step_of("er_hat")
	state = "home" if E.is_done("er_hat") else ("head" if E.rec("er_hat") == null else ("stuck" if s == "chase" else "held"))
	place()


func place() -> void:
	if not _ensure():
		return
	if state == "head" or state == "home":
		var a = E.travellers.actor("otto") if E.travellers else null
		if a:
			wear(a)
		else:
			_unwear()
			mesh.visible = false
		return
	_unwear()
	mesh.scale = Vector3.ONE * 0.84
	if state == "stuck":
		pos = landing
		mesh.visible = true
		mesh.global_position = pos
		mesh.rotation = Vector3(0.35, 0.6, -0.25)
	elif state == "held":
		mesh.visible = false


func wear(rig: Actor) -> void:
	if mesh == null or not (state == "head" or state == "home") or rig == null:
		return
	if worn == rig and mesh.get_parent() is BoneAttachment3D:
		mesh.visible = true
		return
	_unwear()
	if mesh.get_parent():
		mesh.get_parent().remove_child(mesh)
	mesh.visible = true
	rig.attach(mesh, "head", Vector3(0, 0.15, -0.01), Vector3(-0.1, 0, 0))
	mesh.scale = Vector3.ONE * 0.84
	worn = rig


## off his head (the bone attachment goes with it) and back under the errands' root
func _unwear() -> void:
	if mesh == null:
		return
	var par := mesh.get_parent()
	if par == E.root:
		worn = null
		return
	var gp := mesh.global_position if mesh.is_inside_tree() else pos
	if par:
		par.remove_child(mesh)
		if par is BoneAttachment3D:
			par.queue_free()
	E.root.add_child(mesh)
	mesh.global_position = gp
	worn = null


## the actor holding it is let go (the traveller went out of range)
func on_erase(rig: Actor) -> void:
	if worn == rig:
		_unwear()
		mesh.visible = false


func launch() -> void:
	if state != "head" or not _ensure():
		return
	var otto = E.travellers.get_npc("otto") if E.travellers else null
	if mesh.is_inside_tree() and worn:
		pos = mesh.global_position
	else:
		var base: Vector3 = otto.pos if otto else landing
		pos = Vector3(base.x, base.y + 1.8, base.z)
	_unwear()
	mesh.visible = true
	mesh.global_position = pos
	mesh.scale = Vector3.ONE * 0.84
	state = "fly"
	t = 0.0
	i = 0
	gust_t = 0.0
	dodge_cd = 1.5
	vel = Vector3(2.5, 4.5, -2.0)
	E.burst("leaves", pos)
	E.sfx("gust", {"vol": 0.7})
	E.later(0.6, func():
		if state == "fly":
			E.toast(E.tt("toast.hatOff"), {"icon": "broom", "dur": 5.5}))


## A wind spell cast by her: when its line passes close to the hat, the gust catches it and brings it back.
func gust(p: Vector3, dir: Vector3) -> bool:
	if state != "fly" and state != "stuck":
		return false
	var d := pos - p
	var along := d.dot(dir)
	if along < 0.0 or along > float(H.get("gustReach", 48)):
		return false
	var off := (d - dir * along).length()
	if off > float(H.get("gustR", 3.2)) + along * 0.06:
		return false
	if state == "stuck":
		state = "fly"
		i = path.size()
		t = minf(t, float(H.get("maxT", 80)) - 20.0)
	gust_t = float(H.get("gustT", 1.6))
	from = p
	dodge_cd = gust_t + 1.2
	E.burst("hit_wind", pos)
	E.burst("leaves", pos)
	E.toast(E.tt("toast.hatGust"), {"icon": "broom", "dur": 2})
	return true


func catch_it() -> void:
	state = "held"
	mesh.visible = false
	E.burst("pickup", pos)
	E.sfx("sparkle")
	E.sfx("ui_chime", {"vol": 0.5})
	E.toast(E.tt("toast.hatCaught"), {"icon": "item", "dur": 3})
	if E.step_of("er_hat") == "chase":
		E.advance("er_hat")


func _reach(P) -> float:
	return float(H.get("catchBroom", 3.3)) if P.on_broom else float(H.get("catchR", 2.6))


func update(dt: float, playing: bool, time: float) -> void:
	if not _ensure():
		return
	if state == "head" or state == "home":
		var a = E.travellers.actor("otto") if E.travellers else null
		if a and worn != a:
			wear(a)
		return
	if state == "held":
		return
	var P = G.sys("player")
	if state == "stuck":
		mesh.rotation.z = -0.25 + sin(time * 2.3) * 0.08
		if playing and P and P.pos.distance_to(pos - Vector3(0, 0.9, 0)) < _reach(P):
			catch_it()
		return
	# flying: riding the wind from waypoint to waypoint toward the snags, tumbling, shying from her hand
	t += dt
	var end := i >= path.size()
	var tgt: Vector3 = landing if end else path[i]
	var d := tgt - pos
	var dist := d.length()
	if not end and dist < 7.0:
		i += 1
	if t > float(H.get("maxT", 80)) and not end:
		i = path.size()
	if end and dist < 0.8 and gust_t <= 0.0:
		state = "stuck"
		pos = landing
		mesh.global_position = pos
		mesh.rotation = Vector3(0.35, 0.6, -0.25)
		E.toast(E.tt("toast.hatStuck"), {"icon": "eye", "dur": 3.5})
		E.dirty()
		return
	var speed := float(H.get("speed", 7.2))
	var sp := minf(speed, 1.2 + dist * 0.8) if end else speed
	var w := d / maxf(dist, 0.001) * sp
	w.x += sin(t * 1.3) * 2.2
	w.y += sin(t * 2.1) * 1.4
	w.z += cos(t * 1.1) * 2.2
	var el = G.sys("elements")
	if el and el.has_method("wind_at"):
		var wind: Vector3 = el.wind_at(pos)
		w.x += wind.x * 0.3
		w.z += wind.z * 0.3
	if gust_t > 0.0:
		gust_t -= dt
		var to: Vector3 = (P.pos if P else from) + Vector3(0, 1.2, 0)
		w = to - pos
		w = w / maxf(w.length(), 0.001) * float(H.get("gustSpeed", 10))
	elif P and playing:
		dodge_cd -= dt
		if P.pos.distance_to(pos) < 7.0 and dodge_cd <= 0.0:
			# it shies away from the reaching hand: a sideways skip and a hop up
			var a := Vector3(pos.x - P.pos.x, 0, pos.z - P.pos.z).normalized()
			var sgn := 1.0 if sin(t * 7.7) > 0.0 else -1.0
			var dodge := float(H.get("dodge", 11))
			vel.x += (-a.z * sgn * 0.8 + a.x * 0.6) * dodge
			vel.z += (a.x * sgn * 0.8 + a.z * 0.6) * dodge
			vel.y += 3.5
			dodge_cd = 2.4
	var k := 1.0 - exp(-dt * (4.0 if gust_t > 0.0 else 1.4))
	vel = vel.lerp(w, k)
	pos += vel * dt
	var W = G.sys("world")
	var g: float = W.height_at(pos.x, pos.z) if W else -INF
	if pos.y < g + 1.2:
		pos.y = g + 1.2
		vel.y = maxf(vel.y, 1.0)
	mesh.global_position = pos
	# a trail of torn leaves on the wind, so the eye can follow it against the sky (only while she is near)
	trail_t -= dt
	if trail_t <= 0.0:
		trail_t = 0.45
		if P and P.pos.distance_to(pos) < 160.0:
			E.burst("leaves", pos, {"scale": 0.6})
	spun += dt * (3.0 + vel.length() * 0.3)
	mesh.rotation = Vector3(sin(spun) * 0.9, spun * 0.7, cos(spun * 0.8) * 0.6)
	if playing and P and t > 1.2 and P.pos.distance_to(pos - Vector3(0, 0.9, 0)) < _reach(P):
		catch_it()
