extends RefCounted
## The ground's three materials. Close by it wears render/terrain.gdshader; what lies farther off than reach() wears
## render/terrain_far.gdshader, the same body with everything left out that has faded away by then; and past the end of the
## sun's shadow maps render/terrain_out.gdshader, which works its light out itself. So where one hands over to the other the
## picture is the same (docs/systems/look.md "The ground, near and far"; tests/test_ground_skin.gd).
##   put(key, value)           whoever changes a parameter of the ground says it here: all of them take it
##   wear(piece)               a tile, a rock of the landforms: it wears the one for its distance from now on. Say it again
##                             when it gets another mesh
##   lamp(at, range)           a lamp whose light shows from beyond the shadow maps: the ground it reaches keeps the far one
##   follow(eye, fov, lines)   every frame, the camera and the lines its view is drawn in

const FADE := 190.0      # m: the lawn's strokes, the paths' grain and the tide marks end here (DET_FAR in the shader)
const FINE := 0.216      # m to a pixel: the rock's chips and near strokes end here (step_k 4 in the shader)
const STEP := 8.0        # m the eye may move before the pieces are looked at again
const SLACK := 12.0      # m: ... so the far one begins that much later
const HOLD := 16.0       # m between going over and coming back: nothing flickers at the line

var near: ShaderMaterial
var far: ShaderMaterial
var past: ShaderMaterial # (the far one itself where indirect light needs the engine's own loops)
var out := FADE + SLACK  # m: from here on the far one shows the same picture
var maps := INF          # m: no shadow map reaches farther
var _at := Vector3(INF, INF, INF)
var _pieces := {}        # MeshInstance3D -> its box in the world
var _makes := {}         # the kinds of mesh both materials are ready for
var _lamps: Array[Vector4] = []
var _lamplit := {}       # the pieces one of them reaches


## Without a far shader (no look system) there is one material.
func _init(m: ShaderMaterial, far_shader: Shader, past_shader: Shader = null, shadows := INF) -> void:
	near = m
	far = m
	if far_shader:
		far = m.duplicate()
		far.shader = far_shader
	past = far
	if past_shader:
		past = m.duplicate()
		past.shader = past_shader
		maps = shadows


func put(key: StringName, value: Variant) -> void:
	for m in all():
		m.set_shader_parameter(key, value)


func all() -> Array[ShaderMaterial]:
	var out_: Array[ShaderMaterial] = [near]
	for m: ShaderMaterial in [far, past]:
		if not m in out_:
			out_.append(m)
	return out_


## Beyond how many metres nothing of what the far one leaves out can show: a long lens and a fine screen push it out.
static func reach(fov: float, lines: float) -> float:
	return maxf(FADE, FINE * lines * 0.5 / tan(deg_to_rad(clampf(fov, 1.0, 170.0)) * 0.5))


func wear(piece: MeshInstance3D) -> void:
	_pieces[piece] = piece.global_transform * piece.mesh.get_aabb()
	_lamplit.erase(piece)
	for l in _lamps:
		_light_up(piece, l)
	_dress(piece)
	_ready_for(piece)


func lamp(at: Vector3, reach_: float) -> void:
	var l := Vector4(at.x, at.y, at.z, reach_)
	if l in _lamps:
		return
	_lamps.append(l)
	for piece in _pieces:
		_light_up(piece, l)
	_at = Vector3(INF, INF, INF)   # the next follow() looks at every piece


func _light_up(piece: Variant, l: Vector4) -> void:
	var box: AABB = _pieces[piece]
	var at := Vector3(l.x, l.y, l.z)
	if at.distance_to(at.clamp(box.position, box.end)) < l.w:
		_lamplit[piece] = true


## A shader is built anew for every kind of mesh, and a frame that draws the first of its kind waits for it. So all
## materials meet each kind at once, on a twin nobody sees, and none is new when a rock comes near.
func _ready_for(piece: MeshInstance3D) -> void:
	var make := (piece.mesh as ArrayMesh).surface_get_format(0) if piece.mesh is ArrayMesh else 0
	if _makes.has(make) or far == near:
		return
	_makes[make] = true
	for m in all():
		var twin := MeshInstance3D.new()
		twin.mesh = piece.mesh
		twin.material_override = m
		twin.visible = false
		piece.add_child(twin)


func follow(eye: Vector3, fov: float, lines: float) -> void:
	var line := reach(fov, lines) + SLACK
	if absf(line - out) < 4.0 and eye.distance_squared_to(_at) < STEP * STEP:
		return
	out = line
	_at = eye
	for piece in _pieces.keys():
		if is_instance_valid(piece):
			_dress(piece)
		else:
			_pieces.erase(piece)
			_lamplit.erase(piece)


func _dress(piece: MeshInstance3D) -> void:
	var box: AABB = _pieces[piece]
	var d := _at.distance_to(_at.clamp(box.position, box.end)) if _at.is_finite() else 0.0
	var m := near if d <= (out + HOLD if piece.material_override == near else out) else far
	if m == far and d > maxf(maps, out) + (0.0 if piece.material_override == past else HOLD) and not _lamplit.has(piece):
		m = past
	if piece.material_override != m:
		piece.material_override = m
