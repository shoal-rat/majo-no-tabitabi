extends RefCounted
## The two encounters with the same toy. Keep the hub at the end of the
## handle as the child turns. Only the coloured paper comes off in a gust.
const Art := preload("res://systems/world/atelier_mesh.gd")
const SPAN := 0.428
const DRIVE := 3.5
const RISE := 0.9
const RETURN := 0.46
const RECALL := 5.0
const STICK := Vector3(-0.0565, -0.0155, -0.012)

var stick: MeshInstance3D
var head: MeshInstance3D
var sparkle: MeshInstance3D
var spin := 0.0
var speed := 0.0
var loose := false
var fly := -1.0
var floor_time := 0.0
var landing := Vector3.ZERO
var _source := Transform3D.IDENTITY
var _rest := Basis.IDENTITY
var _returning := -1.0
var _hold := {"w": 1.0, "wrist": Vector3.ZERO, "shaft": Vector3(-0.30, 1, 0.09)}     # leaned out: the wheel turns beside the child's hat, not before the face
var _actor: Actor
var _sk: Skeleton3D
var _wrist := -1
var _foot := Vector3.ZERO
var _anchor := Transform3D.IDENTITY


func _mount(parent: Node3D, art: Art, title: String) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = title
	mesh.mesh = art.build()
	mesh.material_override = G.sys("world").details.material()
	mesh.visible = false
	parent.add_child(mesh)
	return mesh


func build(parent: Node3D) -> void:
	var a := Art.new()
	a.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0, -0.566), Vector2(0.008, -0.565),
			Vector2(0.009, -0.558), Vector2(0.007, -0.04), Vector2(0.011, -0.025),
			Vector2(0.011, 0.008), Vector2(0.0, 0.012)]), Color("a96737"), 9)
	a.beam(Vector3(0, 0, -0.014), Vector3(0, 0, 0.048), 0.011, Art.GILT, Art.BRASS)
	for i in 3:
		a.hoop(Vector3(0, -0.021 - i * 0.011, 0), 0.009, 0.002, Art.CREAM)
	a.hoop(Vector3(0, -0.54, 0), 0.01, 0.002, Art.TEAL)
	stick = _mount(parent, a, "PinwheelStem")
	a = Art.new()
	var shades := [Color("ed4247"), Color("ffb437"), Color("219ee3"), Color("fff7dc")]
	for i in 4:
		var b := Basis(Vector3.BACK, i * PI * 0.5)
		var ink: Color = shades[i]
		_wing(a, b, ink)
	a.hoop(Vector3(0, 0, 0.054), 0.022, 0.004, Art.CREAM, Basis(Vector3.RIGHT, PI / 2.0))
	a.bead(Vector3(0, 0, 0.045), 0.022, 0.022, Art.GILT, Art.BRASS)
	a.bead(Vector3(0, 0, 0.061), 0.011, 0.011, Art.RED)
	head = _mount(parent, a, "FoldedPaper")
	a = Art.new()
	# Only visible on the cobbles. Leave the paper itself clear of labels.
	for i in 4:
		var frame := Basis(Vector3.UP, PI * 0.5 * i)
		var p := frame * Vector3(0.24, 0, 0)
		a.face(p - frame.z * 0.031, p + frame.x * 0.010, p + frame.z * 0.031, p - frame.x * 0.022, Art.CREAM, Art.LAMP)
		var tip := p + Vector3.UP * (0.17 if i % 2 else 0.23)
		for axis in [Vector3.RIGHT, Vector3.BACK]:
			a.face(tip + Vector3.UP * 0.047, tip + axis * 0.015, tip - Vector3.UP * 0.047, tip - axis * 0.015, Art.GILT, Art.LAMP)
	sparkle = _mount(parent, a, "PaperGlints")
	sparkle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## One triangular free corner and a curled return to the same eyelet.
## Trace the paper's outer edge and the two painted stripes across the curl.
func _wing(a: Art, b: Basis, ink: Color) -> void:
	var axle := b * Vector3(0.005, 0.005, 0)
	var tip := b * Vector3(-0.109, 0.147, -0.003)
	var fold := b * Vector3(0.019, 0.133, 0.006)
	var bent := b * Vector3(0.090, 0.124, 0.012)
	var crest := b * Vector3(0.100, 0.064, 0.119)
	var eye := b * Vector3(0.005, -0.003, 0.046)
	var rim := PackedVector3Array([tip, fold])
	for j in range(1, 10):
		rim.append(fold.bezier_interpolate(bent, crest, eye, j / 9.0))
	var edges := [0.0, 0.76, 0.78, 0.87, 0.91, 1.0]
	for k in range(1, rim.size()):
		var inlay := Art.GILT if ink.g > 0.87 else Art.CREAM
		var hue := ink.lerp(Color("79375f"), 0.32 * sin((k - 1) * PI / 9.0)).lightened(0.24 * smoothstep(5, 9, k))
		for j in range(1, edges.size()):
			var c := hue if j % 2 else inlay
			a.face(axle.lerp(rim[k], edges[j]), axle.lerp(rim[k-1], edges[j]),
				axle.lerp(rim[k-1], edges[j - 1]), axle.lerp(rim[k], edges[j - 1]), c)
	a.cord(rim, 0.0014, Art.CREAM, Art.BASE, 4)
	a.cord(PackedVector3Array([axle, tip]), 0.001, ink.lightened(0.18), Art.BASE, 4)


func show_for(active: bool, anchor: Transform3D) -> void:
	_anchor = anchor
	stick.visible = active
	head.visible = active
	sparkle.visible = false
	loose = false
	fly = -1.0
	_returning = -1.0
	speed = 0.0
	floor_time = 0.0
	if not active:
		_detach()


func _detach() -> void:
	if is_instance_valid(_sk) and _sk.skeleton_updated.is_connected(_follow):
		_sk.skeleton_updated.disconnect(_follow)
	if is_instance_valid(_actor) and _actor.pose and is_same(_actor.reach.R, _hold):
		_actor.reach.R = null
	_sk = null
	_actor = null
	_wrist = -1


func _offer(actor) -> void:
	_detach()
	if actor == null or actor.pose == null or actor.skeleton == null:
		return
	var sk := actor.skeleton as Skeleton3D
	var shoulder := sk.find_bone("J_Bip_R_UpperArm")
	var elbow := sk.find_bone("J_Bip_R_LowerArm")
	_wrist = sk.find_bone("J_Bip_R_Hand")
	if mini(shoulder, mini(elbow, _wrist)) < 0:
		return
	var pivot := sk.get_bone_global_rest(shoulder).origin
	var fore := sk.get_bone_global_rest(elbow).origin
	var arm := fore.distance_to(pivot) + fore.distance_to(sk.get_bone_global_rest(_wrist).origin)
	_hold.wrist = pivot + Vector3(-0.32, -0.37, 0.50) * arm
	_actor = actor
	_sk = sk
	_actor.reach.R = _hold
	_sk.skeleton_updated.connect(_follow)


## The cast can sidestep or look at the speaker instead of the player.
## Follow the final wrist in the skeleton callback, before modifiers
## revert to their inputs. The handle sits 37 mm behind the paper.
func _follow() -> void:
	if not is_instance_valid(_sk) or not is_instance_valid(stick) or not stick.visible:
		return
	var hand := _sk.global_transform * _sk.get_bone_global_pose(_wrist)
	var frame := hand.basis.orthonormalized()
	var grip := hand * STICK
	stick.global_transform = Transform3D(Basis(-frame.y, frame.z, -frame.x), grip + frame.z * SPAN)
	if not loose and _returning < 0.0:
		_fix_head()


## Frame the actual turning axle and the child's reaction together. Keep
## the lens on the coloured face even if approached from across the road.
func detail() -> Dictionary:
	if not stick.visible or loose or not head.visible:
		return {}
	var centre := head.global_position
	var aim := centre.lerp(_foot + Vector3.UP * 1.10, 0.48) + Vector3.DOWN * 0.182
	var normal := stick.global_basis.z.slide(Vector3.UP).normalized()
	var hand := (centre - _foot).slide(Vector3.UP).slide(normal).normalized()
	var eye := aim + (normal - hand * 0.76).normalized() * 1.45 + Vector3.UP * 0.07
	return {"eye": eye, "aim": aim, "fov": 40.0}


func _hub() -> Vector3:
	return stick.global_position + stick.global_basis.z * 0.037


func _fix_head() -> void:
	head.global_transform = Transform3D(stick.global_basis * Basis(Vector3.BACK, spin), _hub())


func tick(dt: float) -> void:
	if not stick.visible:
		return
	var c = G.sys("cast")
	var n = c.get_npc("c_e1_child") if c else null
	var actor = n.actor if n else null
	_foot = n.holder.global_position if n and n.holder else _anchor.origin
	if not is_instance_valid(_actor) or _actor != actor:
		if actor != null or is_instance_valid(_sk):
			_offer(actor)
	if not is_instance_valid(_sk):
		var basis := _anchor.basis
		stick.global_transform = Transform3D(basis, _foot + basis * Vector3(-0.19, 1.17, 0.29))
	if fly >= 0.0:
		fly += dt
		var k := minf(1.0, fly / RISE)
		var hop := sin(minf(k / 0.81, 1.0) * PI) * 1.08 + 0.105 * sin(smoothstep(0.81, 1.0, k) * PI)
		var at := _source.origin.lerp(landing, 1.0 - (1.0 - k) * (1.0 - 0.53 * k))
		var roll := Basis(Vector3.RIGHT, TAU * smoothstep(0.0, 0.91, k))
		head.global_transform = Transform3D(_source.basis.slerp(_rest, k) * roll, at + Vector3.UP * hop)
		if k >= 1.0:
			fly = -1.0
			sparkle.visible = true
			sparkle.global_position = landing - Vector3.UP * 0.025
	elif loose:
		floor_time += dt
		sparkle.rotation.y = floor_time * 1.39
		sparkle.scale = Vector3.ONE * (1.0 + 0.085 * sin(4.2 * floor_time))
	elif _returning >= 0.0:
		_returning += dt
		var k := smoothstep(0.0, RETURN, _returning)
		head.global_position = _source.origin.lerp(_hub(), k) + Vector3.UP * (sin(PI * k) * 0.68)
		head.global_basis = _source.basis.slerp(stick.global_basis * Basis(Vector3.BACK, spin), k)
		if k >= 1.0:
			_returning = -1.0
			speed = 3.6
	else:
		# Integrate angular velocity, including the fractional last tick.
		var step := minf(dt, speed / DRIVE)
		spin = fposmod(spin + (speed - 0.5 * DRIVE * step) * step, TAU)
		speed = maxf(0.0, speed - DRIVE * step)
		_fix_head()


## Test a short, wide lane over the actual street before letting go.
## The player can pick up from either side. An obstructed throw falls
## short or sideways instead of crossing a shop front or landing on a roof.
static func reachable(p, base: Vector3, end: Vector3) -> Vector3:
	var d := (end - base).slide(Vector3.UP)
	if d.length_squared() < 0.0001:
		return Vector3.INF
	var side := d.normalized().cross(Vector3.UP) * 0.24
	for v in [Vector3.ZERO, side, -side]:
		var edge: Vector3 = v + Vector3.UP * 0.28
		if not p.ray(base + edge, end + edge, true).is_empty():
			return Vector3.INF
		if not p.ray(base + edge + Vector3.UP, end + edge + Vector3.UP, true).is_empty():
			return Vector3.INF
	var ground: Dictionary = p.ray(end + Vector3.UP * 0.38, end - Vector3.UP * 0.39, true)
	if ground.is_empty() or (ground.normal as Vector3).y < 0.91:
		return Vector3.INF
	return ground.position


func drop(p, dir: Vector3) -> void:
	loose = true
	_source = head.global_transform
	floor_time = 0.0
	speed = 0.0
	var d := dir.slide(Vector3.UP).normalized()
	if d.length_squared() < 0.5:
		d = Vector3.FORWARD
	var dest := Vector3.INF
	for v in [d * 3.2, d * 1.92, d.rotated(Vector3.UP, 0.79) * 2.4, d.rotated(Vector3.UP, -0.79) * 2.4]:
		dest = reachable(p, _foot, _foot + (v as Vector3))
		if dest.is_finite():
			break
	if not dest.is_finite():
		dest = _foot.lerp(p.pos, 0.35)
		dest.y = _foot.y
	landing = dest + Vector3.UP * 0.054
	_rest = Basis(Vector3.UP, atan2(d.x, d.z)) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.22)
	sparkle.visible = false
	fly = 0.0


func reattach() -> void:
	loose = false
	fly = -1.0
	floor_time = 0.0
	sparkle.visible = false
	_source = head.global_transform
	_returning = 0.0
