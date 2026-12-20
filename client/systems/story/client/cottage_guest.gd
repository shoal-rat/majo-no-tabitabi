extends "res://systems/story/client/cottage_joinery.gd"
## Eight feet on the barrel, a strand attached to the rafter. A near
## miss rocks the line. A good breeze carries her through the casement.
const Bath := preload("res://systems/story/client/cottage_bath.gd")
const VELVET := Color("472e46")
const RUST := Color("995845")
const DEW := Color("d8ffff")
const HOOK := Vector3(-0.5, 2.273, 0.58)
const WINDOW := Bath.SILL
const LAUNCH := Bath.RIM

var visitor: Node3D
var feet: MeshInstance3D
var thread: MeshInstance3D
var mode := "rim"
var elapsed := 0.0
var goal := Vector3.ZERO
var missed := false


func perch(shed: Node3D) -> Node3D:
	visitor = Node3D.new()
	visitor.name = "Silk"
	shed.add_child(visitor)
	# A dark silhouette and one pair of glints remain distinct from
	# the warm boards even at handheld scale.
	bead(-F * 0.044, 0.071, 0.056, VELVET)
	for s: float in [-1, 1]:
		for i in 4:
			var start := Vector3(s * 0.034, 0, (i - 1.5) * 0.024)
			var knee := Vector3(s * (0.092 - 0.008 * absf(i-1.5)), 0.024, start.z * 2.1)
			var tip := Vector3(s * 0.125, -0.035, start.z * 3.2)
			cord([start, knee, tip], 0.0065, VELVET, BASE, 5)
			bead(knee, 0.008, 0.008, RUST)
		for j in 3:
			bead(Vector3(s * 0.032, 0.042, j * 0.023 - 0.068), 0.009, 0.006, GILT)
	bead(F * 0.046, 0.053, 0.043, RUST)
	for s: float in [-1, 1]:
		var eye := Vector3(s * 0.021, 0.019, 0.086)
		bead(eye, 0.019, 0.022, Color("251d36"))
		bead(eye + Vector3(-0.004, 0.007, 0.017), 0.006, 0.006, DEW, LAMP)
	feet = put(visitor, "Guest")
	var silk := preload("res://systems/story/client/cottage_joinery.gd").new()
	silk.cord([Vector3.ZERO, U], 0.0048, DEW, BRASS)
	for y in [0.09, 0.152, 0.296, 0.328, 0.6, 0.84]:
		silk.bead(U * y, 0.014 if y < 0.3 else 0.008, 0.018, DEW, LAMP)
	thread = silk.put(visitor, "Dew")
	thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reset(false)
	return visitor


func reset(active: bool) -> void:
	mode = "rim"
	missed = false
	elapsed = 0.0
	visitor.position = LAUNCH
	visitor.visible = active
	feet.rotation = Vector3(0, 1.12, 0)
	_tether(HOOK)


func busy() -> bool:
	return mode in ["swing", "slam", "out"]


func _tether(end: Vector3) -> void:
	var v := end - visitor.position
	var length := v.length()
	thread.visible = length > 0.011
	if thread.visible:
		thread.basis = axis_basis(v / length).scaled_local(Vector3(1, length, 1))


func gust(kind: String, dir: Vector3) -> void:
	elapsed = 0.0
	match kind:
		"ok":
			mode = "out"
			var camera = G.sys("camera")
			if camera and camera.has_method("glance"):
				var room := visitor.get_parent() as Node3D
				var eye := room.to_global(Vector3(0.74, 1.028, 0.816))
				var start := visitor.global_position + U * 0.083
				camera.glance({"eye": eye, "aim": start, "fov": 32.0, "object_only": true},
					room.to_global(WINDOW), 1.92)
		"strong":
			mode = "slam"
			var along := Vector3(dir.x, 0, dir.z).normalized()
			goal = (LAUNCH + along * 1.14 + U * 0.37).clamp(Vector3(-1.398,0.92,-1.06), Vector3(1,1.3,1.06))
		_:
			mode = "swing"


func tick(dt: float, clock: float) -> void:
	elapsed += dt
	var t := elapsed
	var a := 0.0
	match mode:
		"rim":
			feet.rotation.y = 1.12 + sin(clock * 1.3) * 0.28
			feet.position.y = 0.003 * (1.0 + sin(clock * 3.35))
			return
		"swing":
			# Pendulum with a fixed anchor. Lift off the rim before the
			# first sweep so the legs never slice into a stave.
			a = 0.31 * sin(t * 7.7) * (1.0 - smoothstep(0.18, 1.5, t))
			visitor.position = HOOK + (LAUNCH - HOOK).rotated(F, a) + U * 0.076 * sin(PI * minf(t / 1.5, 1.0))
			if t >= 1.5:
				reset(true)
				return
		"slam":
			var u := minf(1.0, t / 0.245) - smoothstep(1.57, 2.93, t)
			visitor.position = LAUNCH.lerp(goal, u)
			a = 0.28 * u
			if t >= 2.93:
				reset(true)
				return
		"out":
			# The tangent through the opening is horizontal. The thread
			# releases from the rafter, trailing behind at the narrowest point.
			# Rise on the same ease as the pan, leaving a little room
			# above the head and below the last pair of feet.
			var phase := minf(t / 1.92, 1.0)
			var u := 4.0 * phase * phase * phase if phase < 0.5 else 1.0 - pow(2.0 - 2.0 * phase, 3) * 0.5
			var v := clampf((t - 1.74) / 0.86, 0.0, 1.0)
			var exit := WINDOW + Vector3(-3.0, -0.6, 0.0)
			if v <= 0.0:
				visitor.position = LAUNCH.lerp(WINDOW, u) + U * (0.134 * sin(PI * u))
			else:
				visitor.position = WINDOW.bezier_interpolate(WINDOW - R * 0.47,
					exit + Vector3(0.5,1.17,0.45), exit, v)
			feet.rotation = Vector3(0.17 * sin(t * 5), 1.12 + t * 2.8, 0.25 * sin(t * 4))
			var tail := visitor.position + Vector3(0.52, 0.17 * sin(PI * u) + 0.34 * v, 0)
			_tether(HOOK.lerp(tail, smoothstep(0.1, 0.75, u)))
			if t >= 2.6:
				mode = "gone"
				visitor.visible = false
			return
	feet.rotation = Vector3(0, 1.12, a)
	_tether(HOOK)

## The silk catches the wind up to the lowest two drops. The tub is
## naturally below the reticle, so a small gust along the strand works
## too. Test the hand-to-spider line through the open side of the shed.
func judge(origin: Vector3, dir: Vector3, near: float, far: float) -> String:
	var room := visitor.get_parent() as Node3D
	var from := room.to_local(origin)
	var mouth := LAUNCH.lerp(from, clampf(2.1 / maxf(from.x - LAUNCH.x, 0.01), 0.0, 1.0))
	if from.x < -0.02 or absf(mouth.z) > 1.205 or mouth.y > 2.19 or mouth.y < 0.065:
		return "door"
	var d := visitor.global_position - origin
	var along := d.dot(dir)
	var off := d - dir * along
	var flow := room.global_basis.inverse() * dir
	if along <= 0.0 or along > 12.0 or flow.x >= -0.12:
		return "aim"
	var delta := off + U * clampf(-off.y, 0.0, 0.29)
	var width := minf(1.02, 0.80 + 0.073 * maxf(0.0, along - 1.0))
	if delta.length_squared() > width * width:
		if absf(delta.y) > maxf(0.48, absf(delta.z)):
			return "up" if delta.y > 0 else "down"
		return "left" if delta.z > 0 else "right"
	var current := Vector2(flow.x, flow.z).normalized()
	var exit := WINDOW - LAUNCH
	if current.dot(Vector2(exit.x, exit.z).normalized()) < 0.5:
		return "weak"
	return "strong" if along < near else ("weak" if along > far else "ok")


func hint(key: String) -> String:
	match key:
		"door": return "spiderDoor"
		"left": return "spiderLeft"
		"right": return "spiderRight"
		"down": return "spiderDown"
		"up": return "spiderUp"
		"strong": return "spiderBack"
		"weak": return "spiderNear"
		"ok": return "spiderReady"
		_: return "spiderAim"
