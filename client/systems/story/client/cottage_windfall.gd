extends RefCounted
## Tree and lesson share a single source of truth. The wind moves the
## branch, never a separate icon or an invisible target behind the log.
const Timber := preload("res://systems/story/client/cottage_joinery.gd")
const Birch := preload("res://systems/story/client/windfall_mesh.gd")
const PAGE := "charcoalBoughs"
const ROWS := [[-2.4,0.5], [-1.5,-0.4], [-0.6,0.7], [0.3,-0.6], [1.1,0.3], [1.9,-0.5], [2.6,0.6]]
const MARKED := [0,2,3,6]
const CENTRE := Vector3(0,0.60,0)
const BOTTOM := Vector3(0,0.25,0)
const FLIGHT := 0.53
var root: Node3D
var wood: StaticBody3D
var branches := []
var contact := -1
var mask := 0
var _moving := 0
var _peek := 0.0
var _watcher := Vector3.ZERO
var _bearing := Vector2.ZERO


func build(trunk: Node3D) -> void:
	root = trunk
	wood = Timber.timber(root, "Timber")
	wood.collision_layer = 0
	var contact_shape := CylinderShape3D.new()
	contact_shape.radius = 0.434
	contact_shape.height = 6.4
	var collider := CollisionShape3D.new()
	collider.shape = contact_shape
	collider.position = Birch.PITH
	collider.rotation.z = PI / 2.0
	wood.add_child(collider)
	Look.grass_hold(root, Vector3(3.21,0.20,0.52))
	for i in ROWS.size():
		var n := Node3D.new()
		n.name = "Bough%d" % i
		root.add_child(n)
		n.position = Vector3(ROWS[i][0],0.75,0)
		n.rotation = Vector3(ROWS[i][1],0,0.15)
		var marked := MARKED.has(i)
		Birch.new().twig(n, i, marked)
		branches.append({"node": n, "marked": marked, "cut": false, "start": n.position,
			"rest": n.rotation, "shake": 0.0, "fall": -1.0, "landing": _landing(n, i)})
	Birch.new().log_mesh(root, branches)
	root.visible = false


## A fallen twig rolls clear of its own stump. Solve both ends against
## the ground in the log's tilted frame so the forks follow the meadow.
func _floor_at(local: Vector3) -> float:
	var p := root.to_global(local)
	p.y = G.sys("world").height_at(p.x,p.z)
	return root.to_local(p).y


func _landing(n: Node3D, i: int) -> Transform3D:
	var side := signf(n.rotation.x)
	var turn := 0.21 * sin(i*1.72)
	var start := Vector3(n.position.x, 0, side * (0.50 + 0.044 * (i % 3)))
	var yaw := Basis(Vector3.UP, turn)
	var end := start + yaw * Vector3(0,0,side*1.34)
	start.y = _floor_at(start) + 0.098
	end.y = _floor_at(end) + 0.097
	var tilt := atan2(end.y-start.y,1.34)
	var frame := yaw * Basis(Vector3.RIGHT, side * (PI / 2.0 - tilt))
	return Transform3D(frame,start)


static func saved_bits(vars) -> int:
	if vars is Dictionary:
		var v = vars.get(PAGE)
		if (v is int or v is float) and v >= 0 and v <= 15 and floorf(v) == v:
			return int(v)
	return 0


func show(active: bool, done: bool, vars) -> void:
	root.visible = active or done
	wood.collision_layer = 1 if root.visible else 0
	var next := 15 if done else (saved_bits(vars) if active else 0)
	if next == mask and _moving == 0:
		return
	mask = next
	_moving = 0
	_peek = 0.0
	for i in branches.size():
		var b: Dictionary = branches[i]
		var n: Node3D = b.node
		b.cut = b.marked and (mask & (1 << MARKED.find(i))) != 0
		b.shake = 0.0
		b.fall = -1.0
		n.transform = b.landing if b.cut else Transform3D(Basis.from_euler(b.rest), b.start)


func count() -> int:
	var total := 0
	for i in MARKED:
		if branches[i].cut:
			total += 1
	return total


## Only old saves inside the former hollow cylinder need moving.
func recover(player) -> void:
	if not root.visible or not player.body:
		return
	var p := root.to_local(player.pos)
	if absf(p.x) > 3.2 + player.radius or absf(p.z) > 0.44 + player.radius or p.y > 0.86:
		return
	var body: CharacterBody3D = player.body
	var t := body.global_transform
	if not body.test_move(t, Vector3.ZERO, null, 0.001, true):
		return
	var side := -1.0 if p.z < 0 else 1.0
	for s: float in [side,-side]:
		t.origin = root.to_global(Vector3(p.x,0.0,s*(0.62+player.radius)))
		t.origin.y = player.ground_y_at(t.origin.x,t.origin.z,t.origin.y+1.12)+0.03
		if not body.test_move(t,Vector3.ZERO,null,0.002,true):
			player.teleport(t.origin,false)
			return


## Both marked and unmarked twigs catch the wind. First test the camera
## reticle, then solve the true direction from the casting hand to that
## spot. Do not bend a spell through a wall or onto a target behind her.
func _closest(origin: Vector3, dir: Vector3, radius: float, length: float) -> int:
	var best := radius * radius
	var found := -1
	for i in branches.size():
		var b: Dictionary = branches[i]
		if b.cut:
			continue
		var delta: Vector3 = (b.node as Node3D).to_global(CENTRE) - origin
		var along := dir.dot(delta)
		if along <= 0.0 or along > length:
			continue
		var off := (delta - dir * along).length_squared()
		if off < best:
			found = i
			best = off
	return found


func focus(hand: Vector3, dir: Vector3) -> Vector3:
	var lens: Camera3D = G.camera
	if not root.visible or not lens or hand.distance_squared_to(root.global_position) > 20.0*20.0:
		return Vector3.ZERO
	var eye: Vector3 = lens.global_position - G.sys("camera").lens_offset
	var i := _closest(eye,-lens.global_basis.z,0.48,24.0)
	if i < 0:
		return Vector3.ZERO
	var point: Vector3 = branches[i].node.to_global(CENTRE)
	var delta := point - hand
	if delta.dot(dir) < 0.2 or delta.slide(dir).length_squared() > 1.24*1.24:
		return Vector3.ZERO
	var cb = G.sys("combat")
	if not cb or not cb.clear_segment(eye,point) or not cb.clear_segment(hand,point):
		return Vector3.ZERO
	return delta.normalized()


func judge(origin: Vector3, dir: Vector3, forgiving: bool) -> String:
	contact = _closest(origin,dir,1.3 if forgiving else 0.90,30.0)
	if contact < 0:
		return "aim"
	var b: Dictionary = branches[contact]
	var point: Vector3 = b.node.to_global(CENTRE)
	var along := (point-origin).dot(dir)
	var cb = G.sys("combat")
	if cb and not cb.clear_segment(origin,point):
		return "aim"
	if along > (15.0 if forgiving else 10.0):
		if along <= 14.0:
			_shake(b,0.38,point)
		return "weak"
	if not b.marked:
		_shake(b,1.0,point)
		return "green"
	return "strong" if along < 2.5 else "ok"


static func _sound(p: Vector3, sample: String, volume: float, pitch: float) -> void:
	var audio = G.sys("audio")
	if audio:
		audio.sfx(sample, {"pos": p, "vol": volume, "pitch": pitch})


func _shake(b: Dictionary, power: float, point: Vector3) -> void:
	if b.shake <= 0.0:
		_moving += 1
	b.shake = power
	_sound(point,"leaves",power*0.50,1.22)


func cut(rough: bool) -> void:
	if not MARKED.has(contact):
		return
	var b: Dictionary = branches[contact]
	if b.cut:
		return
	if b.shake <= 0.0:
		_moving += 1
	b.shake = 0.0
	b.cut = true
	b.fall = 0.0
	mask |= 1 << MARKED.find(contact)
	var pos: Vector3 = b.node.to_global(BOTTOM)
	var fx = G.sys("fx")
	if fx:
		fx.burst("wood_break" if rough else "leaves",pos,{"dir":Vector3.UP,"scale":0.74 if rough else 0.43})
	_sound(pos,"wood_break" if rough else "hit_wood",0.86 if rough else 0.72,0.90 if rough else 1.46)


func watch(at: Vector3) -> void:
	_peek = 0.48
	_watcher = at
	var cam = G.sys("camera")
	if cam:
		_bearing = Vector2(cam.yaw,cam.pitch)


func stop() -> void:
	_peek = 0.0
	var cam = G.sys("camera")
	if cam:
		cam.end_glance()


func tick(dt: float) -> void:
	if _peek > 0.0:
		_peek -= dt
		var p = G.sys("player")
		var input = G.sys("input")
		var cam = G.sys("camera")
		if not p or p.speed > 0.44 or not cam or _bearing.distance_squared_to(Vector2(cam.yaw,cam.pitch)) > 0.0025 \
				or (input and (input.pressed("cast") or input.pressed("attack"))):
			_peek = 0.0
		elif _peek <= 0.0:
			var aim := _watcher + Vector3.UP*1.26
			var axis: Vector3 = (p.pos - _watcher).slide(Vector3.UP).normalized()
			var eye := aim + axis.rotated(Vector3.UP, -0.32) * 3.65 - Vector3.UP * 0.06
			cam.glance({"eye":eye, "aim":aim-Vector3.UP*0.18, "fov":28.0, "object_only":true},aim,0.89)
	if _moving == 0:
		return
	for b in branches:
		var n: Node3D = b.node
		if b.fall >= 0.0:
			b.fall += dt
			var k := minf(1.0,b.fall/FLIGHT)
			var to: Transform3D = b.landing
			var rest := Transform3D(Basis.from_euler(b.rest),b.start)
			n.transform = rest.interpolate_with(to,k)
			n.position.z = lerpf(rest.origin.z,to.origin.z,k*(2.0-k))
			n.position.y += k * (1.0-k) * 1.28
			if k >= 1.0:
				n.transform = to
				b.fall = -1.0
				_moving -= 1
				_sound(n.global_position,"leaves",0.31,0.94)
		elif b.shake > 0.0:
			b.shake = maxf(0.0,b.shake-dt*1.72)
			n.rotation.z = b.rest.z+sin(b.shake*16.0)*0.18*b.shake
			if b.shake <= 0.0:
				_moving -= 1
