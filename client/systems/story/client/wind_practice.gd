extends RefCounted
## The three quiet wind roses before the duel. All geometry is made
## once on first use and shared. No work outside the practice.
const Rose := preload("res://systems/story/client/rose_mesh.gd")
const Enamel := preload("res://systems/story/client/rose.gdshader")
const REACH := 35.0
const WIDTH := 1.65
const NOTES := [0,5,8] # B E G, the same opening as the falling star

var roses: Array[MeshInstance3D] = []
var trace: MeshInstance3D
var spots := PackedVector3Array()
var time := 0.0
var active := -1
var sent := -1
var touched := -1.0
var pending := {}
var _material: ShaderMaterial
var _root: Node3D


func _piece(mesh: ArrayMesh, label: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = mesh
	piece.material_override = _material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.layers = 1 << 19
	piece.extra_cull_margin = 0.76
	_root.add_child(piece)
	return piece


func begin(parent: Node3D, positions: PackedVector3Array, at: int) -> void:
	_root = parent
	spots = positions
	if roses.is_empty():
		_material = ShaderMaterial.new()
		_material.shader = Enamel
		var mould := Rose.new().rosette()
		for i in 3:
			roses.append(_piece(mould,"WindRose%d"%(i+1)))
		trace = _piece(Rose.new().thread(),"Messenger")
		MvDrawParam.put(trace,"wind",Vector4(0,0,0,1))
	_root.visible = true
	time = 0.0
	active = at
	sent = -1
	touched = -1.0
	pending.clear()
	pose()


func stop(linger: bool) -> void:
	var spells = G.sys("spells")
	if spells and spells.wind_focus == focus:
		spells.wind_focus = Callable()
	pending.clear()
	if _root and not (linger and active == 3 and touched >= 0.0):
		active = -1
		_root.visible = false
		touched = -1.0


func _clear(origin: Vector3, dest: Vector3) -> bool:
	var player = G.sys("player")
	return player and player.ray(origin,dest,true).is_empty()


## Only a free aim cast at the actual rose can use the sightline.
## The wand must have a clear path too, including a hand inside a rock.
func focus(hand: Vector3, _requested: Vector3) -> Vector3:
	var lens: Camera3D = G.camera
	if not lens or not pending.is_empty() or active < 0 or active >= 3 or not _root.visible:
		return Vector3.ZERO
	var mark := spots[active]
	var eye: Vector3 = lens.global_position - G.sys("camera").lens_offset
	var ray := -lens.global_basis.z
	var delta := mark-hand
	if delta.dot(ray) <= 0.05 or delta.length_squared() > REACH*REACH:
		return Vector3.ZERO
	var view := mark-eye
	if view.dot(ray) <= 0.0 or view.slide(ray).length_squared() > 0.93*0.93:
		return Vector3.ZERO
	if not _clear(eye,mark) or not _clear(hand,mark):
		return Vector3.ZERO
	return delta.normalized()


func launch(origin: Vector3, aim: Vector3, data: Dictionary) -> bool:
	if not pending.is_empty() or active < 0 or active >= 3 or int(data.get("stars",0)) != active:
		return false
	if not origin.is_finite() or not aim.is_finite() or aim.is_zero_approx():
		return false
	var delta := spots[active]-origin
	var ray := aim.normalized()
	if delta.dot(ray) <= 0 or delta.length_squared() > REACH*REACH or delta.slide(ray).length_squared() > WIDTH*WIDTH:
		return false
	if not _clear(origin,spots[active]):
		return false
	var interval := clampf(0.058+delta.length()*0.008,0.078,0.265)
	pending = {"start": time, "duration": interval, "from": origin, "data": data}
	return true


func advance(dt: float) -> bool:
	time += dt
	return not pending.is_empty() and time >= pending.start + pending.duration


func take(data: Dictionary) -> int:
	if pending.is_empty():
		return -1
	var valid: bool = is_same(data,pending.data) and active == int(data.get("stars",0))
	pending.clear()
	if not valid:
		return -1
	touched = time
	sent = active
	active += 1
	var audio = G.sys("audio")
	if audio:
		audio.sfx("rose_chime",{"pos": spots[sent], "pitch": pow(2.0,NOTES[sent]/12.0)})
	return active


func _send(start: Vector3, target: Vector3, u: float, lift: float) -> void:
	var delta := target-start
	var d := delta + Vector3.UP*lift*PI*cos(PI*u)
	if d.is_zero_approx():
		return
	var pos := start.lerp(target,u)+Vector3.UP*lift*sin(PI*u)
	var axis := d.normalized()
	var aim := Basis.looking_at(axis, Vector3.RIGHT if absf(axis.y) > 0.98 else Vector3.UP)
	var scale := minf(1.0,delta.length()*0.22)*smoothstep(0.0,0.12,u)*(1.0-smoothstep(0.84,1.0,u))
	if scale < 0.01:
		return
	trace.global_transform = Transform3D(aim*Basis(Vector3.BACK, u*5.7)*scale,pos)
	trace.visible = true


func pose() -> void:
	var age := time-touched if touched >= 0.0 else 9.0
	if active == 3 and age >= 0.44:
		_root.visible = false
		return
	var cam: Camera3D = G.camera
	var eye := cam.global_position if cam else spots[0]+Vector3.BACK*16
	trace.visible = false
	for i in roses.size():
		var part := roses[i]
		var ringing := i==sent and age<0.44
		part.visible = i>=active or ringing
		if not part.visible:
			continue
		var open := 1.0 if ringing else smoothstep(0.087,0.33,age) if i==active else 0.0
		var rise := 0.102*sin(time*2.7+i*1.52)
		var size := lerpf(0.52,1.0,open)
		if ringing:
			rise += 1.2*age
			size *= 1.0-smoothstep(0.12,0.449,age)
		var p := spots[i]+Vector3.UP*rise
		var view := eye-p
		if view.length_squared() < 0.20:
			part.visible = false
			continue
		view = view.normalized()
		var basis := Basis.looking_at(view, Vector3.RIGHT if absf(view.y)>0.98 else Vector3.UP,true)
		var tilt := 0.24*sin(2.24*time+float(i))
		part.global_transform = Transform3D(basis*Basis(Vector3.UP,tilt)*size,p)
		MvDrawParam.put(part,"wind",Vector4(time+0.38*i,open,age if ringing else -1.0,0.0))
	if not pending.is_empty():
		_send(pending.from,spots[active],(time-pending.start)/pending.duration,0.0)
	elif sent >= 0 and active < 3 and age<0.29:
		_send(spots[sent],spots[active],age/0.29,1.12)
