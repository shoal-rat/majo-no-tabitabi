extends Control
## margin_sketch — what she drew in the margin of a byway's page (menu/roadside.gd): one thing of the quest (data/byways/sketches.json:
## {quest: {fn, arg?, turn? (rad), up? (rad), zoom?}}, a prop of systems/byways/props.gd), rendered once into a small view of its own and
## put on the paper as ink: outlines from the edges of shape and light, two hatchings where it is dark, a thin wash of its colours.

const Props := preload("res://systems/byways/props.gd")
const T := preload("res://ui/theme/mv_tok.gd")
const D_ := preload("res://ui/widgets/mv_draw.gd")
const HIGH := 214.0            # units it takes on the page, less on a full one,
const LOW := 96.0              # and below this it is left out
const VIEW := Vector2i(760, 428)
const FOV := 22.0
const CODE := """
shader_type canvas_item;
uniform vec4 ink : source_color;
uniform float seed;
const vec3 LUM = vec3(0.30, 0.56, 0.14);
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 at = UV / px;
	vec2 uv = UV + px * vec2(sin(at.y * 0.085 + seed) + 0.6 * sin(at.y * 0.21 + seed * 2.0), cos(at.x * 0.075 + seed)) * 1.1;
	vec4 c = texture(TEXTURE, uv);
	vec4 l = texture(TEXTURE, uv - vec2(px.x * 1.3, 0.0));
	vec4 r = texture(TEXTURE, uv + vec2(px.x * 1.3, 0.0));
	vec4 u = texture(TEXTURE, uv - vec2(0.0, px.y * 1.3));
	vec4 d = texture(TEXTURE, uv + vec2(0.0, px.y * 1.3));
	float shape = abs(l.a - r.a) + abs(u.a - d.a);
	float light = abs(dot(l.rgb - r.rgb, LUM)) + abs(dot(u.rgb - d.rgb, LUM));
	float line = smoothstep(0.10, 0.42, shape * 0.9 + light * 1.7);
	float dark = 1.0 - dot(c.rgb, LUM);
	float one = smoothstep(0.35, 0.95, sin((at.x + at.y * 0.8) * 0.78 + sin(at.y * 0.04) * 1.6));
	float two = smoothstep(0.35, 0.95, sin((at.x - at.y * 1.2) * 0.74 + sin(at.x * 0.05) * 1.4));
	float hatch = max(one * smoothstep(0.56, 0.74, dark), two * smoothstep(0.74, 0.90, dark)) * c.a;
	float pen = clamp(line + hatch * 0.62, 0.0, 1.0);
	COLOR = vec4(mix(mix(c.rgb, vec3(1.0), 0.12), ink.rgb, pen), max(pen * 0.9, c.a * 0.46));
}
"""
static var _shader: Shader

var _row: Dictionary
var _seed := 0.0


static func of(id: String) -> Control:
	var row = G.data("byways/sketches", {}).get(id)
	if not (row is Dictionary):
		return null
	var me = new()
	me._row = row
	me._seed = float(id.hash() % 97)
	return me


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, LOW)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fit.call_deferred()
	var view := SubViewport.new()
	view.size = VIEW
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_CLEAR_COLOR
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("#cfd6e6")
	air.environment.ambient_light_energy = 0.7
	view.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0)
	sun.light_energy = 1.1
	view.add_child(sun)
	var thing: Node3D = Props.make(str(_row.fn), _row.get("arg"))
	view.add_child(thing)
	var cam := Camera3D.new()
	cam.fov = FOV
	cam.near = 0.02
	view.add_child(cam)
	_frame(cam, _box(thing))
	cam.current = true
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var pen := ShaderMaterial.new()
	pen.shader = _shader
	pen.set_shader_parameter("ink", T.INK)
	pen.set_shader_parameter("seed", _seed)
	var sheet := TextureRect.new()
	sheet.texture = view.get_texture()
	sheet.material = pen
	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)


## It takes what the words have left of the page (kit.det_flow in the clipped column), once everything above has its size.
func _fit() -> void:
	if is_inside_tree():
		await get_tree().process_frame
	var flow := get_parent().get_parent() as Control if is_inside_tree() else null
	if flow == null:
		return
	var room := flow.size.y - position.y - 12.0
	visible = room >= LOW
	custom_minimum_size.y = clampf(room, LOW, HIGH)


## The whole thing in the picture, its foot on the strokes _draw() makes for the ground.
func _frame(cam: Camera3D, box: AABB) -> void:
	var turn := float(_row.get("turn", 0.6))
	var up := float(_row.get("up", 0.28))
	var to := Vector3(sin(turn) * cos(up), sin(up), cos(turn) * cos(up))
	var side := Vector3.UP.cross(to).normalized()
	var top := to.cross(side)
	var wide := 0.0
	var lo := INF
	var hi := -INF
	for i in 8:
		var c := box.get_endpoint(i) - box.get_center()
		wide = maxf(wide, absf(c.dot(side)))
		lo = minf(lo, c.dot(top))
		hi = maxf(hi, c.dot(top))
	var high := maxf((hi - lo) / 0.80, wide * 2.0 / 0.86 * VIEW.y / VIEW.x) / float(_row.get("zoom", 1.0))
	cam.look_at_from_position(box.get_center() + to * high * 0.5 / tan(deg_to_rad(FOV * 0.5)), box.get_center())
	cam.v_offset = lo + high * 0.38


static func _box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
		if m.mesh == null:
			continue
		var at := Transform3D.IDENTITY
		var up: Node = m
		while up != n and up is Node3D:
			at = up.transform * at
			up = up.get_parent()
		var b: AABB = at * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## The ground under it: a few strokes of the pen.
func _draw() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(_seed) + 11
	for i in 5:
		var w := size.x * r.randf_range(0.16, 0.34)
		var a := Vector2(size.x * 0.5 + r.randf_range(-0.2, 0.2) * size.x - w * 0.5, size.y * (0.90 + 0.018 * i))
		var line := PackedVector2Array()
		for j in 13:
			line.append(a + Vector2(w * j / 12.0, sin(j * 0.9 + i) * 0.8))
		D_.stroke(self, line, 1.2, T.a(T.INK2, 0.62 - 0.08 * i), 20.0, 34.0, i * 0.2)
