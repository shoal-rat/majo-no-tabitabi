extends RefCounted
## A knot has come to her: the cord ties itself in the lower third of the picture, then its name and what it does. It takes
## no key, stops nothing and goes by itself. A talk or a scene needs the same third: then it steps aside, and comes again
## later when it was up too short a time to be read.

const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const CER = preload("res://ui/screens/ceremony.gd")
const Cords = preload("res://systems/knots/cords.gd")
const W := 520.0
const H := 118.0
const TIE := 1.15              # s until it is tied
const STAY := 6.6
const READ := 4.0             # s after which she can have read it

static var _open: Node
static var _life: Tween
static var _row: Array


static func show(ui, k, id: String, tied: bool) -> void:
	if ui == null or not is_instance_valid(ui.layers.get("hud")):
		return
	if is_instance_valid(_open):
		_open.queue_free()
	var root := Control.new()
	root.name = "knot_card"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	ui.layers.hud.add_child(root)
	_open = root
	_row = [id, tied]
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = Vector2(-W * 0.5, -H - 34.0)
	c.size = Vector2(W, H)
	root.add_child(c)
	MvBox.make(c, "paper", Rect2(0, 0, W, H))
	var state := [0.0]
	var cord := U.drawer(c, Rect2(16, 8, 102, 102), func(ci): Cords.draw(ci, id, Vector2(51, 51), 42.0, k.tint(id), state[0]))
	var tw := W - 132.0 - 24.0
	var kick := U.label(c, G.t("knots.got"), "display", 11.5, T.BRASS3, 600, 0.2, false, 1.3)
	kick.position = Vector2(132, 14)
	var name := U.label(c, G.t("knots.%s.name" % id), "display", 21, T.INK, 700, 0.06, false, 1.3)
	name.position = Vector2(132, 28)
	var after := "tied" if tied else ("no_loop" if k.loops() == 0 else "kept")
	var does := U.label(c, G.t("knots.%s.does" % id) + G.t("knots.got." + after), "body", 13, T.INK2, 400, 0.02, false, 1.45)
	U.wrap(does, TextServer.AUTOWRAP_WORD_SMART)
	does.position = Vector2(132, 57)
	does.size = Vector2(tw, 56)
	CER.sfx("cloth_rustle", 0.7)
	c.modulate.a = 0.0
	var tw_ := c.create_tween()
	_life = tw_
	tw_.tween_property(c, "modulate:a", 1.0, 0.25)
	tw_.parallel().tween_method(func(x: float):
		state[0] = x
		cord.queue_redraw(), 0.0, 1.0, TIE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw_.tween_callback(func(): CER.sfx("ui_chime", 0.7))
	tw_.tween_interval(STAY - TIE)
	tw_.tween_property(c, "modulate:a", 0.0, 0.5)
	tw_.tween_callback(root.queue_free)


static func is_up() -> bool:
	return is_instance_valid(_open) and not _open.is_queued_for_deletion()


## The card goes now. Returns its row [id, tied] when it has to come again, else nothing.
static func aside() -> Array:
	if not is_up():
		return []
	var read := _life.get_total_elapsed_time() >= READ
	_life.kill()
	var root := _open
	_open = null
	var out := root.create_tween()
	out.tween_property(root, "modulate:a", 0.0, 0.2)
	out.tween_callback(root.queue_free)
	return [] if read else _row
