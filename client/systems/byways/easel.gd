extends CanvasLayer
## easel — the sketchbook over the view: four pencil corners that close in as the thing comes into the frame, a line
## running round it while she draws, and the finished page (an ink drawing of what she saw) that lies on the screen for a
## moment and slips away. show_state(aim, done) each frame · take(caption) · fold(). It frees itself.

const INK := Color("#4a3a44")
const PAPER := Color("#f8eed8")
const Fonts := preload("res://ui/theme/mv_fonts.gd")

const LINES := """shader_type canvas_item;
uniform vec4 ink : source_color;
uniform vec4 paper : source_color;
float lum(sampler2D t, vec2 uv) { return dot(texture(t, uv).rgb, vec3(0.3, 0.59, 0.11)); }
void fragment() {
	vec2 p = TEXTURE_PIXEL_SIZE * 1.4;
	float a = lum(TEXTURE, UV + vec2(-p.x, -p.y)), b = lum(TEXTURE, UV + vec2(p.x, p.y));
	float c = lum(TEXTURE, UV + vec2(p.x, -p.y)), d = lum(TEXTURE, UV + vec2(-p.x, p.y));
	float m = lum(TEXTURE, UV);
	float edge = smoothstep(0.045, 0.20, length(vec2(a - b, c - d)));
	// the darks are hatched, the lights left as paper
	vec2 q = UV / TEXTURE_PIXEL_SIZE;
	float hatch = smoothstep(0.35, 0.65, abs(fract((q.x + q.y) * 0.16) - 0.5) * 2.0) * (1.0 - smoothstep(0.16, 0.42, m));
	float wash = (1.0 - smoothstep(0.05, 0.75, m)) * 0.24;
	vec3 wet = mix(paper.rgb, texture(TEXTURE, UV).rgb, 0.22);
	COLOR = vec4(mix(wet, ink.rgb, clamp(edge * 0.85 + hatch * 0.35 + wash, 0.0, 0.95)), COLOR.a);
}"""

var _aim := 0.0
var _done := 0.0
var _alpha := 0.0
var _away := false
var _c: Control
static var _shader: Shader


func _ready() -> void:
	layer = 6
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_frame)
	add_child(_c)


func show_state(aim: float, done: float) -> void:
	_aim = lerpf(_aim, aim, 0.15)
	_done = done


func fold() -> void:
	_away = true


func _process(dt: float) -> void:
	_alpha = move_toward(_alpha, 0.0 if _away else 1.0, dt * 3.0)
	if _away and _alpha <= 0.0:
		queue_free()
		return
	_c.queue_redraw()


func _rect() -> Rect2:
	var s := _c.size
	var h := s.y * lerpf(0.74, 0.56, _aim)
	var w := h * 1.32
	return Rect2((s - Vector2(w, h)) * 0.5, Vector2(w, h))


func _draw_frame() -> void:
	var r := _rect()
	var arm := r.size.y * 0.09
	var k := r.size.y / 420.0
	for pass_i in 2:
		var col := Color(INK, 0.45 * _alpha) if pass_i == 0 else Color(PAPER, (0.55 + 0.45 * _aim) * _alpha)
		var w := (5.0 if pass_i == 0 else 2.6) * k
		for sx in 2:
			for sy in 2:
				var p := r.position + r.size * Vector2(sx, sy)
				_c.draw_line(p, p + Vector2(arm * (1 - 2 * sx), 0), col, w, true)
				_c.draw_line(p, p + Vector2(0, arm * (1 - 2 * sy)), col, w, true)
	if _done > 0.0:
		var pts := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y), r.position])
		var left := _done * (r.size.x + r.size.y) * 2.0
		for i in 4:
			var leg := pts[i].distance_to(pts[i + 1])
			if left <= 0.0:
				break
			_c.draw_line(pts[i], pts[i].lerp(pts[i + 1], minf(1.0, left / leg)), Color(PAPER, _alpha), 3.4 * k, true)
			left -= leg


## The drawing: what the frame held, in ink on paper, laid on the view and drawn away to the journal.
func take(caption: String) -> void:
	var r := _rect()
	_c.visible = false
	set_process(false)
	var img: Image = null
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		img = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		queue_free()
		return
	var k := float(img.get_width()) / maxf(1.0, _c.size.x)
	img = img.get_region(Rect2i(r.position * k, r.size * k))
	img.resize(480, maxi(1, int(480.0 * img.get_height() / maxf(1.0, img.get_width()))), Image.INTERPOLATE_LANCZOS)
	var h := r.size.y * 0.82
	var sheet := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = PAPER
	box.shadow_color = Color(0.1, 0.05, 0.1, 0.35)
	box.shadow_size = 18
	box.set_corner_radius_all(3)
	sheet.add_theme_stylebox_override("panel", box)
	sheet.size = Vector2(h * 1.32 + h * 0.09, h * 1.18)
	sheet.position = (_c.size - sheet.size) * 0.5
	sheet.pivot_offset = sheet.size * 0.5
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)
	var pic := TextureRect.new()
	pic.texture = ImageTexture.create_from_image(img)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.size = Vector2(h * 1.32, h)
	pic.position = Vector2(h * 0.045, h * 0.045)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = LINES
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("ink", INK)
	m.set_shader_parameter("paper", PAPER)
	pic.material = m
	sheet.add_child(pic)
	if caption != "":
		var l := Label.new()
		l.text = caption
		l.add_theme_font_override("font", Fonts.face("body", 500))
		l.add_theme_font_size_override("font_size", int(h * 0.055))
		l.add_theme_color_override("font_color", INK)
		l.position = Vector2(h * 0.06, h * 1.06)
		sheet.add_child(l)
	sheet.rotation = -0.02
	sheet.scale = Vector2.ONE * 1.12
	sheet.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(sheet, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(sheet, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.7)
	tw.tween_property(sheet, "position", sheet.position + Vector2(-_c.size.x * 0.5, _c.size.y * 0.42), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(sheet, "scale", Vector2.ONE * 0.25, 0.55)
	tw.parallel().tween_property(sheet, "rotation", -0.5, 0.55)
	tw.parallel().tween_property(sheet, "modulate:a", 0.0, 0.55)
	tw.tween_callback(queue_free)
