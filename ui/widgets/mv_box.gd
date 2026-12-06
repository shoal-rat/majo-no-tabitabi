extends Control
## A grimoire surface: the CSS-like box shader (ui/theme/mv_box.gdshader) with a named skin from mv_skin.gd, plus the
## filigree frame (paper / night) drawn as nine slices by a child. Children added after construction are content.
## Usage: var b := MvBox.new("paper"); b.size = ...; or MvBox.make(parent, "glass_pill", rect)

const MvArt = preload("res://ui/theme/mv_art.gd")
const MvSkin = preload("res://ui/theme/mv_skin.gd")
const SHADER := preload("res://ui/theme/mv_box.gdshader")

var skin: String = ""
var params: Dictionary = {}
var frame_kind: String = ""       # "", "paper", "night"
var frame_inset: float = 6.0
var _mat: ShaderMaterial
var _frame: Control
var _margin := 0.0
var _synced := Vector2(-1, -1)


func _init(skin_name: String = "", overrides: Dictionary = {}) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_skin(skin_name, overrides)
	resized.connect(_on_resized)


static func make(parent: Node, skin_name: String, rect := Rect2(), overrides := {}) -> Control:
	var b = load("res://ui/widgets/mv_box.gd").new(skin_name, overrides)
	if parent:
		parent.add_child(b)
	if rect.size != Vector2.ZERO:
		b.position = rect.position
		b.size = rect.size
	return b


func set_skin(skin_name: String, overrides: Dictionary = {}) -> void:
	skin = skin_name
	_mat = ShaderMaterial.new()   # fresh: a new skin starts from the shader's defaults
	_synced = Vector2(-1, -1)
	_mat.shader = SHADER
	material = _mat
	params = MvSkin.get_skin(skin_name).duplicate()
	for k in overrides:
		params[k] = overrides[k]
	frame_kind = params.get("frame", "")
	frame_inset = params.get("frame_inset", 6.0)
	for k in params:
		if k in ["frame", "frame_inset", "grain"]:
			continue
		_mat.set_shader_parameter(k, params[k])
	match params.get("grain", ""):
		"parch":
			_mat.set_shader_parameter("grain", MvArt.parch())
		"stars":
			_mat.set_shader_parameter("grain", MvArt.stars())
	var sh_r: float = params.get("sh_blur", 0.0) * 1.6 + Vector2(params.get("sh_off", Vector2.ZERO)).length()
	var sh2_r: float = params.get("sh2_blur", 0.0) * 1.6 + Vector2(params.get("sh2_off", Vector2.ZERO)).length()
	var outer := 0.0
	for o in ["out_a", "out_b", "out_c"]:
		var v: Vector2 = params.get(o, Vector2.ZERO)
		outer = maxf(outer, v.x + v.y)
	_margin = ceilf(maxf(maxf(sh_r, sh2_r), outer) + 2.0)
	_ensure_frame()
	_on_resized()


func set_param(k: String, v) -> void:
	params[k] = v
	_mat.set_shader_parameter(k, v)


func _ensure_frame() -> void:
	if frame_kind == "":
		if _frame:
			_frame.queue_free()
			_frame = null
		return
	if _frame == null:
		_frame = Control.new()
		_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.draw.connect(_draw_frame)
		add_child(_frame, false, Node.INTERNAL_MODE_FRONT)
	_frame.queue_redraw()


func _on_resized() -> void:
	_sync()
	queue_redraw()


## push the size to the shader (a box sized before it enters the tree gets no `resized`, so _draw checks too)
func _sync() -> void:
	if size == _synced:
		return
	_synced = size
	_mat.set_shader_parameter("box_size", size)
	if _frame:
		_frame.position = Vector2.ZERO
		_frame.size = size
		_frame.queue_redraw()


func _draw() -> void:
	_sync()
	var m := _margin
	draw_rect(Rect2(-m, -m, size.x + m * 2.0, size.y + m * 2.0), Color.WHITE)


func _draw_frame() -> void:
	# border-image: var(--fr-paper|night) 36 / 24u stretch, inset 6u
	var i := frame_inset
	var r := Rect2(Vector2(i, i), size - Vector2(i, i) * 2.0)
	if r.size.x < 50 or r.size.y < 50:
		return
	var name := "filigree_paper" if frame_kind == "paper" else "filigree_night"
	MvArt.nine(_frame, name, r, Vector4(36, 36, 36, 36), Vector4(24, 24, 24, 24), Color.WHITE, false)
