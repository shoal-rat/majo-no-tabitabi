extends Control
## Shared vector signs on the settings page and the in-play camera indicator.
const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const GOLD := Color("#ebd29c")
const LIGHT := Color("#94efdb")
const INK := Color("#224f56")

var _stage := ""
var _status: Label
var _title: Label
var _mirror: TextureRect
var _dial: Control
var _angle := 0.0


static func draw_hand(ci: Control, c: Vector2, kind: int, k: float, tint: Color) -> void:
	ci.draw_arc(c, 26 * k, 0.1, TAU - 0.1, 60, T.a(tint, 0.5), 1.0, true)
	U.star(ci, c + Vector2(26 * k, 0), 6 * k, tint)
	# Wrist and palm. Fingers point out from the knuckles on a shallow arc.
	var palm := c + Vector2(0, 5) * k
	ci.draw_circle(palm, 9.5 * k, tint, true, -1.0, true)
	ci.draw_line(palm, palm + Vector2(0, 12) * k, tint, 11 * k, true)
	for i in 4:
		var root := c + Vector2(-7.5 + 5.0 * i, 1) * k
		var d := Vector2(-4 + 2.5 * i, [-14, -18, -16, -11][i])
		if kind == 1 or (kind == 2 and i > 1) or (kind >= 3 and i > 0):
			d = Vector2(0, -5 if i in [1, 2] else -3)
		elif kind == 2:
			d.x = -3 if i == 0 else 6
		elif kind >= 3:
			d = Vector2(0, -17) if kind == 3 else Vector2(9, -9)
		ci.draw_line(root, root + d * k, tint, 4.1 * k, true)
		ci.draw_circle(root + d * k, 2.05 * k, tint, true, -1.0, true)
	if kind == 4:
		var tip := c + Vector2(1.5, -8) * k
		ci.draw_circle(tip, 4.1*k, tint, true, -1.0, true)
		ci.draw_arc(tip, 7*k, 0.0, TAU, 28, tint, 1.0, true)
	var thumb := c + Vector2(-10, -1) * k if kind != 0 else c + Vector2(-15, 0) * k
	ci.draw_line(palm + Vector2(-4, 4) * k, thumb, tint, 5 * k, true)
	ci.draw_circle(thumb, 2.5 * k, tint, true, -1.0, true)


static func guide(parent: Control, inp) -> Control:
	const SIGNS := ["palm", "fist", "split", "index", "aim"]
	var box := U.drawer(parent, Rect2(), func(ci):
		for i in SIGNS.size():
			var x: float = ci.size.x * (i + 0.5) / float(SIGNS.size())
			draw_hand(ci, Vector2(x, 39), i, 1.03, INK)
			if i > 0:
				var a := Vector2(ci.size.x * i / float(SIGNS.size()), 24)
				ci.draw_line(a, a + Vector2(0, 92), T.a(T.BRASS3, 0.35), 1, true)
		ci.draw_line(Vector2(18, 133), Vector2(ci.size.x - 18, 133), T.a(T.BRASS3, 0.35)))
	box.mouse_filter = MOUSE_FILTER_IGNORE
	for i in SIGNS.size():
		for j in 2:
			var key: String = SIGNS[i]
			var lb := U.tlabel(box, "client.hand." + key + ("Note" if j else ""), {}, "body" if j else "display",
				14 if j else 17, T.INK2 if j else T.INK, 400 if j else 600)
			lb.anchor_left = i / float(SIGNS.size())
			lb.anchor_right = (i + 1) / float(SIGNS.size())
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lb.position.y = 96 if j else 68
	var lock: Array = inp.bindings.get("lock", [])
	var keys := {"key": inp.code_label("KeyT") if lock.size() > 0 and lock[0] == "Mouse1" and lock.has("KeyT") else inp.key_label("lock")}
	for i in 3:
		var key: String = ["keys", "privacy", "webHint" if OS.has_feature("web") else "macHint"][i]
		var lb := U.tlabel(box, "client.hand." + key, keys, "body", 14, INK if i == 0 else T.INK2, 500)
		lb.position = Vector2(24, 140 + 25 * i)
	return box


func _init() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(243, 64)
	_title = U.label(self, "", "display", 13, GOLD, 600, 0.1)
	_title.position = Vector2(77, 9)
	_status = U.label(self, "", "body", 15, T.STAR, 500)
	_status.position = Vector2(64, 31)
	_mirror = TextureRect.new()
	_mirror.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mirror.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mirror.mouse_filter = MOUSE_FILTER_IGNORE
	_mirror.position = Vector2(6, 6)
	_mirror.size = Vector2(231, 160)
	_mirror.material = ShaderMaterial.new()
	_mirror.material.shader = preload("res://ui/widgets/hand_mirror.gdshader")
	add_child(_mirror)
	_dial = U.drawer(self, Rect2(68, 56, 154, 7), _draw_dial)


func _draw_dial(ci: Control) -> void:
	ci.draw_line(Vector2(0, 3), Vector2(154, 3), T.a(GOLD, 0.54), 1.0, true)
	ci.draw_line(Vector2(77, 0), Vector2(77, 6), GOLD, 1.0, true)
	U.star(ci, Vector2(77 + _angle * 74, 3), 9, LIGHT)


func refresh(hand, screen: Vector2, top: float) -> void:
	visible = hand != null and hand.live
	if not visible:
		_mirror.texture = null
		return
	var camera = hand.source
	var show_picture: bool = camera.mirror and camera.texture != null
	var extra := 170.0 if show_picture else 0.0
	if _mirror.visible != show_picture or size.y != 68 + extra:
		_mirror.visible = show_picture
		size.y = 68 + extra
		_title.position.y = extra + 8
		_status.position.y = extra + 29
		_dial.position.y = extra + 56
		queue_redraw()
	_mirror.texture = camera.texture if show_picture else null
	if show_picture:
		_mirror.material.set_shader_parameter("face", camera.face)
		_mirror.material.set_shader_parameter("tip", camera.tip if hand.finger_visible() else Vector2(-1, -1))
		_mirror.material.set_shader_parameter("beauty", 0.0 if camera.beauty == 0 else (0.58 if camera.beauty == 1 else 0.93))
	var next_angle: float = hand.bearing / deg_to_rad(48)
	if absf(next_angle - _angle) > 0.002:
		_angle = next_angle
		_dial.queue_redraw()
	position = Vector2(screen.x - size.x - 22, maxf(64, top + 14))
	var next: String = hand.stage
	if next == "raise":
		next = hand.raise_hint()
	if next == "point":
		next = hand.pointer.point_hint
	if next == "draw" and not hand.training:
		var spells = G.sys("spells")
		if spells and spells.beaming:
			next = "beam"
		elif spells and spells.selected == null:
			next = "charm"
	if _stage != next:
		_stage = next
		_mirror.material.set_shader_parameter("guide", hand.stage == "raise" or hand.stage == "prepare")
		_title.text = G.t("client.hand.live")
		_status.text = G.t("client.hand." + _stage)
		queue_redraw()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#13283be6")
	box.border_color = T.a(GOLD, 0.7)
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var closed := _stage in ["draw", "beam", "charm"]
	var tint := LIGHT if closed or _stage in ["ready", "repeat"] else GOLD
	draw_circle(Vector2(68, size.y - 51), 3.4, tint, true, -1, true)
	var sign_id := 2 if _stage == "repeat" else (1 if closed else 0)
	if _stage in ["choose", "selected", "wheelHold"]:
		sign_id = 3
	elif _stage in ["pointHold", "point", "adjust", "assist", "releaseLock", "locked", "unlocked"]:
		sign_id = 4
	draw_hand(self, Vector2(32, size.y - 34), sign_id, 0.86, tint)
