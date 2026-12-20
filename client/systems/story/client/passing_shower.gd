extends Node3D
## A small low cloud and its own precipitation. The single skin is a
## smooth union along radial rays. Every lobe contains the origin, so
## a ray can only exit once. The viewed underside is just as important
## as the sunlit crown. No depth copies, alpha sorting or cloud cards.
const Light := preload("res://systems/story/client/passing_shower.gdshader")
const Patina := preload("res://systems/story/client/rain_bead.gdshader")
const Builder := preload("res://systems/world/atelier_mesh.gd")
const Weave := preload("res://systems/story/client/cottage_weave.gd")
const U := Vector3.UP
const G0 := 12.6
const SPEED := 3.48
const NODULES := [
	Vector4(-0.49, 0.024, 0.04, 0.58), Vector4(0.42, 0.13, 0.08, 0.60),
	Vector4(-0.081, 0.59, 0.0, 0.77), Vector4(0.17, 0.06, 0.52, 0.60),
	Vector4(0.086, 0.05, -0.55, 0.61), Vector4(-0.38, 0.18, 0.352, 0.55),
	Vector4(-0.33, 0.2, -0.362, 0.548), Vector4(0.325, -0.026, -0.392, 0.524),
	Vector4(-0.198, -0.19, 0.113, 0.51), Vector4(0.315, -0.125, 0.203, 0.49)]
static var _envelope: ArrayMesh
var skin: MeshInstance3D
var pigment: ShaderMaterial
var beads: MultiMesh
var shards: MultiMesh
var line: Node3D
var flying := PackedVector3Array()
var start := PackedVector3Array()
var contact := PackedVector3Array()
var age := PackedFloat32Array()
var duration := PackedFloat32Array()
var frozen := PackedByteArray()
var _serial := 0
var _drain := 0.0
var _grow := 0.0
var _size := 1.0
var _light := 0.0
var _water := 0.0
var _ice := 0.0
var _direction := Vector3.ZERO
var _clock := 0.0
var _active := false
var _sound_wait := 0.0


static func _outer(d: Vector3) -> Vector3:
	var x := 0.73
	for b: Vector4 in NODULES:
		var h := Vector3(b.x, b.y, b.z)
		var a := h.dot(d)
		var r := a + sqrt(a*a + b.w*b.w - h.length_squared())
		var mix_by := maxf(0.0, 0.094 - absf(x-r))
		x = maxf(r,x) + mix_by*mix_by/0.376
	var curl := 0.024*sin(10.0*d.x+2.7*d.z)*cos(8.9*d.y+4.4*d.z)
	curl += 0.018*cos(13.0*d.z-5.8*d.y)*sin(9.4*d.x-6.2*d.y)
	return d * (x+curl) * Vector3(1.69,1.12,1.32)


static func _shell() -> ArrayMesh:
	if _envelope:
		return _envelope
	const A := 56
	const B := 32
	var p := PackedVector3Array([_outer(-U)])
	var idx := PackedInt32Array()
	for j in range(1,B):
		var slope := PI*j/B
		for i in A:
			var a := TAU*i/A
			p.append(_outer(Vector3(sin(a)*sin(slope), -cos(slope), cos(a)*sin(slope))))
	var last := p.size()
	p.append(_outer(U))
	for i in A:
		var k := (i+1) % A
		idx.append_array(PackedInt32Array([0, i+1, k+1, last, last-A+k, last-A+i]))
		for j in B-2:
			var a := 1+j*A+i
			var b := 1+j*A+k
			idx.append_array(PackedInt32Array([a,a+A,b+A, a,b+A,b]))
	var normals := PackedVector3Array()
	normals.resize(p.size())
	for i in range(0, idx.size(), 3):
		var a := idx[i]
		var b := idx[i+1]
		var c := idx[i+2]
		var n := (p[c]-p[a]).cross(p[b]-p[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(ArrayMesh.ARRAY_MAX)
	arrays[ArrayMesh.ARRAY_VERTEX] = p
	arrays[ArrayMesh.ARRAY_NORMAL] = normals
	arrays[ArrayMesh.ARRAY_INDEX] = idx
	_envelope = ArrayMesh.new()
	_envelope.add_surface_from_arrays(ArrayMesh.PRIMITIVE_TRIANGLES, arrays)
	return _envelope


func _batch(count: int, cold: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cut := Builder.new()
	if cold:
		cut.bead(Vector3.ZERO,0.049,0.053,Color.WHITE)
	else:
		cut.lathe(Vector3.ZERO,[Vector2(0.001,-0.076),Vector2(0.014,-0.048),
			Vector2(0.009,0.052),Vector2(0.001,0.159)],Color.WHITE,5)
	mm.mesh = cut.build()
	mm.instance_count = count
	var field := MultiMeshInstance3D.new()
	var patina := ShaderMaterial.new()
	patina.shader = Patina
	patina.set_shader_parameter("frozen", cold)
	field.material_override = patina
	field.multimesh = mm
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)
	return mm


func setup(count: int) -> void:
	visible = false
	skin = MeshInstance3D.new()
	skin.mesh = _shell()
	pigment = ShaderMaterial.new()
	pigment.shader = Light
	skin.material_override = pigment
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.extra_cull_margin = 0.25
	add_child(skin)
	beads = _batch(count, false)
	shards = _batch(count, true)
	for f in [flying, start, contact, age, duration, frozen]:
		f.resize(count)
	clear()


func clear() -> void:
	visible = false
	_active = false
	_drain = 0.0
	line = null
	_sound_wait = 0.0
	_serial = 0
	beads.visible_instance_count = 0
	shards.visible_instance_count = 0
	for i in age.size():
		age[i] = -fmod(0.618*i, 1.0)*0.63
		duration[i] = 0.0


func enter(at: Vector3, pole: Node3D) -> void:
	line = pole
	visible = true
	_active = true
	_clock = 0.0
	_light = 0.0
	_direction = Vector3.ZERO
	_water = 0.0
	_ice = 0.0
	_size = 1.0
	_grow = 0.0
	# The system itself stays at the line. Moving the emitter cannot
	# drag drops backwards or lift landed hail when another cloud appears.
	global_position = pole.global_position
	skin.global_position = at
	skin.scale = Vector3.ONE*0.124
	skin.visible = true
	_shade()


func finish() -> void:
	_active = false
	_drain = 1.35
	skin.visible = false


func gust(d: Vector3) -> void:
	_direction = d
	_light = 1.0


func swell() -> void:
	_water = 1.0


func _shade() -> void:
	pigment.set_shader_parameter("elapsed", _clock)
	pigment.set_shader_parameter("breath", _light)
	pigment.set_shader_parameter("ice", _ice)
	pigment.set_shader_parameter("water", _water)


func tick(at: Vector3, dt: float, cold: float) -> void:
	if not visible:
		return
	if not _active:
		_drain -= dt
		if _drain <= 0.0:
			clear()
			return
	else:
		_clock += dt
		_grow = move_toward(_grow,1.0,dt*3.2)
		_light = move_toward(_light,0.0,dt*1.53)
		_ice = move_toward(_ice,1.0 if cold > 0 else 0.0,dt*3.6)
		_size = (1.0+0.25*_water)*lerpf(0.124,1.0,smoothstep(0.0,1.0,_grow))
		if cold > 0:
			_size *= 0.27+0.73*cold
		skin.global_position = at
		skin.scale = Vector3.ONE*_size
		_shade()
	_fall(dt,cold>0)


func _spawn(i: int, cold: bool, player) -> void:
	_serial += 1
	var a := _serial*2.399963
	var r := 0.14+sqrt(fmod(_serial*0.41421356,1.0))*0.74
	var d := Vector3(sin(a)*1.58*r,-0.38,cos(a)*1.28*r)
	var p := skin.global_position + d * _size
	var v := Vector3(0.217+sin(a)*0.26,0.0,0.08+cos(a)*0.21) + _direction*(1.9*_light)
	# Sample the true collision surface once at emission. The initial
	# ray approximates the horizontal drift over the normal fall time.
	var hit: Dictionary = player.ray(p,p+v*0.97-U*8.0,true)
	var floor_y: float = hit.position.y if not hit.is_empty() else p.y-7.5
	var ground := maxf(p.y-floor_y-0.045,0.0)
	var end := (sqrt(SPEED*SPEED+2.0*G0*ground)-SPEED)/G0
	# The linen is not a wall to the player. A bead reaching its top
	# edge lands on the hem instead of going through the cloth.
	var local := line.to_local(p+v*0.37)
	if absf(local.z)<0.135 and absf(absf(local.x)-1.765)<0.86:
		var high := line.global_position.y+Weave.string_y(local.x)
		if high>floor_y and high<p.y:
			end = (sqrt(SPEED*SPEED+2.0*G0*(p.y-high))-SPEED)/G0
	start[i] = to_local(p)
	flying[i] = v
	age[i] = 0.0
	duration[i] = end
	frozen[i] = 1 if cold else 0
	contact[i] = start[i]+v*end-U*(SPEED+0.5*G0*end)*end


func _fall(dt: float, cold: bool) -> void:
	var n := 0
	var h := 0
	var player = G.sys("player")
	_sound_wait -= dt
	for i in age.size():
		var t := age[i]+dt
		age[i] = t
		if t < 0:
			continue
		var span := duration[i]
		if span <= 0.0 or t > span + (0.305 if frozen[i] else 0.042):
			if not _active or _grow < 0.24:
				continue
			_spawn(i, cold, player)
			t = 0.0
			span = duration[i]
			if span <= 0.0:
				continue
		var p := start[i] + flying[i]*t - U*(SPEED+0.5*G0*t)*t
		var after := t-span
		if frozen[i]:
			if after >= 0.0:
				p = contact[i] + Vector3(sin(i)*0.46*after, 6.3*after*(0.305-after), cos(i)*0.44*after)
				if after < dt and _sound_wait <= 0.0:
					_sound_wait = 0.117
					var audio = G.sys("audio")
					if audio:
						audio.sfx("sleet", {"pos":to_global(p), "vol":0.52, "pitch":1.0+0.24*cos(i*3.7)})
			shards.set_instance_transform(h, Transform3D(Basis(Vector3.FORWARD,t*6.3+i),p))
			h += 1
		else:
			var b := Basis.IDENTITY
			if after >= 0.0:
				p = contact[i]
				b = b.scaled(Vector3(2.7,0.09,2.7))
			beads.set_instance_transform(n, Transform3D(b,p))
			n += 1
	beads.visible_instance_count = n
	shards.visible_instance_count = h
