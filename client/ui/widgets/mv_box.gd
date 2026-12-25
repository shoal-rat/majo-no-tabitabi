extends Control
## A sheet of the sketchbook: the box shader (ui/theme/mv_box.gdshader) with a named skin from mv_skin.gd. Paper, washes,
## torn edges and ruled frames are all in the shader. Children added after construction are content.
## Usage: var b := MvBox.new("paper"); b.size = ...; or MvBox.make(parent, "glass_pill", rect)

const MvArt = preload("res://ui/theme/mv_art.gd")
const MvSkin = preload("res://ui/theme/mv_skin.gd")
const SHADER := preload("res://ui/theme/mv_box.gdshader")

var skin: String = ""
var params: Dictionary = {}
var _mat: ShaderMaterial
static var _cut := 0               # sheets cut so far: no two have the same edge
var _seed := Vector2.ZERO
var _margin := 0.0
var _synced := Vector2(-1, -1)


func _init(skin_name: String = "", overrides: Dictionary = {}) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut += 1
	_seed = Vector2(fmod(_cut * 0.6180340, 1.0), fmod(_cut * 0.7548777, 1.0))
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
	for k in params:
		if k == "grain":
			continue
		_mat.set_shader_parameter(k, params[k])
	_mat.set_shader_parameter("pigment", MvArt.pigment())
	_mat.set_shader_parameter("seed", _seed)
	if params.has("pic"):
		_mat.set_shader_parameter("pic_on", 1.0)
		_mat.set_shader_parameter("pic_aspect", float(params.pic.get_width()) / maxf(1.0, params.pic.get_height()))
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
	_margin = ceilf(maxf(maxf(sh_r, sh2_r), outer) + 2.0 + float(params.get("edge", 0.0)) * 1.2)
	_on_resized()


func set_param(k: String, v) -> void:
	params[k] = v
	_mat.set_shader_parameter(k, v)


func _on_resized() -> void:
	_sync()
	queue_redraw()


## push the size to the shader (a box sized before it enters the tree gets no `resized`, so _draw checks too)
func _sync() -> void:
	if size == _synced:
		return
	_synced = size
	_mat.set_shader_parameter("box_size", size)


func _draw() -> void:
	_sync()
	var m := _margin
	draw_rect(Rect2(-m, -m, size.x + m * 2.0, size.y + m * 2.0), Color.WHITE)
