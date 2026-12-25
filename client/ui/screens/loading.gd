extends Control
## The boot / loading screen (web index.template.html #boot + core/boot.js progress): an open page of the sketchbook, the
## name in ink, a road drawn in pencil from a cottage to a far tower. What is done of it is inked in crimson, and she flies
## along it. Under it the current step (core.boot.*), or the byte count while assets are fetched (core.boot.bytes,
## "… 38.4 / 83.0 MB"). While the title screen is up it stays as a backdrop only (web #boot.under). Fades out over .8 s.
##   ui.show_loading(true | false)      ui.boot_progress({frac, text, got, total, retry})
## Everything stands on a 1280×720 stage that is scaled to the window: the first page of all is shown before ui sets the
## window's scale.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const D_ := preload("res://ui/widgets/mv_draw.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")

const STAGE := Vector2(1280, 720)
const FROM := 286.0            # the road, left to right
const TO := 990.0
const PENCIL := Color(100 / 255.0, 82 / 255.0, 74 / 255.0, 0.62)
## what she flies over: [where on the road, picture, size]
const SIGHTS := [[0.24, "mark_grove", 82.0], [0.50, "mark_arch", 72.0], [0.76, "mark_mill", 88.0]]

var ui
var page: Control
var group: Control
var title: Label
var done_box: Control  # cuts the crimson line off where she is
var witch: Control
var sights: Array = []
var msg: Label
var frac := 0.0
var _shown := 0.0      # she eases toward frac (web transition: width .25s)
var on := false
var _k := 0.0
var _t := 0.0


func first_paint() -> void:
	U.tr_fn = G.t
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup(null)
	set_on(true)
	progress({"frac": 0.02, "text": G.t("core.boot.assets")})


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = T.PARCH
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page = MvBox.make(self, "leaf", Rect2())
	group = Control.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.size = STAGE
	add_child(group)
	title = U.tlabel(group, "core.title", {}, "display", 84, T.INK, 700, 0.18, false, 1.2)
	U.drawer(group, Rect2(490, 256, 300, 14), func(ci):
		D_.pen(ci, Vector2(0, 7), Vector2(134, 7), 1.3, T.a(T.INK2, 0.75), 50.0)
		U.star(ci, Vector2(150, 7), 12, T.WINE, 0.12)
		D_.pen(ci, Vector2(166, 7), Vector2(300, 7), 1.3, T.a(T.INK2, 0.75), 50.0))
	U.drawer(group, Rect2(Vector2.ZERO, STAGE), func(ci): _road(ci, PENCIL, 1.5))
	for s in SIGHTS:
		var at := _at(s[0]) + Vector2(0, 14.0 + s[2] * 0.5)
		var d := U.drawer(group, Rect2(at - Vector2.ONE * s[2] * 0.5, Vector2.ONE * s[2]), func(ci):
			D_.paint(ci, s[1], Rect2(Vector2.ZERO, ci.size)))
		sights.append(d)
	done_box = Control.new()
	done_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	done_box.clip_contents = true
	group.add_child(done_box)
	U.drawer(done_box, Rect2(Vector2.ZERO, STAGE), func(ci): _road(ci, T.WINE, 3.0))
	U.drawer(group, Rect2(Vector2.ZERO, STAGE), func(ci):
		D_.paint(ci, "mark_roof", Rect2(FROM - 128, _at(0.0).y - 78, 116, 116))
		D_.paint(ci, "mark_spire", Rect2(TO + 6, _at(1.0).y - 92, 122, 122)))
	witch = U.drawer(group, Rect2(0, 0, 150, 94), func(ci): D_.paint(ci, "witch", Rect2(0, 0, 150, 94)))
	msg = U.tlabel(group, "core.boot.waking", {}, "body", 18, T.INK2, 400, 0.06, false, 1.3)
	visible = false
	resized.connect(_layout)


## A point of the road, u = 0 … 1: x runs evenly, so what is done can be cut off with a rectangle.
static func _at(u: float) -> Vector2:
	return Vector2(lerpf(FROM, TO, u), 424.0 - 24.0 * u - 32.0 * sin(u * TAU * 1.12 + 0.35) * (1.0 - 0.35 * u))


## The road in dashes, all of it.
static func _road(ci: CanvasItem, col: Color, w: float) -> void:
	var n := 34
	for i in n:
		var pts := PackedVector2Array()
		for j in 4:
			pts.append(_at((i + 0.2 + 0.6 * j / 3.0) / n))
		D_.stroke(ci, pts, w, col, 2.5, 2.5, i * 0.37)


func _layout() -> void:
	# the edge of the leaf lies outside the window
	page.position = Vector2(-14, -14)
	page.size = size + Vector2(28, 28)
	var k := minf(size.x / STAGE.x, size.y / STAGE.y)
	if k <= 0.0:
		return
	group.scale = Vector2(k, k)
	group.position = (size - STAGE * k) * 0.5
	var ts := title.get_minimum_size()
	title.size = ts
	title.position = Vector2((STAGE.x - ts.x) * 0.5, 144)
	var ms := msg.get_minimum_size()
	msg.size = ms
	msg.position = Vector2((STAGE.x - ms.x) * 0.5, 566)
	_travel()


func _travel() -> void:
	var p := _at(_shown)
	done_box.size = Vector2(p.x, STAGE.y)
	witch.position = p + Vector2(-80, -82 + 2.2 * sin(_t * 2.1))
	for i in sights.size():
		var near := clampf((_shown - float(SIGHTS[i][0])) / 0.06 + 0.5, 0.0, 1.0)
		sights[i].modulate.a = lerpf(0.42, 1.0, near)


func set_on(v: bool) -> void:
	on = v
	if v:
		visible = true
		_layout()


## {frac 0..1, text, got, total (MB), retry}
func progress(p) -> void:
	if not (p is Dictionary):
		return
	frac = clampf(float(p.get("frac", frac)), 0.0, 1.0)
	if ui == null:
		_shown = frac
		_travel()
	var tx := str(p.get("text", ""))
	if tx == "" and p.has("got") and p.has("total"):
		var args := {"got": "%.1f" % float(p.got), "total": "%.1f" % float(p.total)}
		tx = G.t("core.boot.retry" if p.get("retry", false) else "core.boot.bytes", args)
	if tx != "" and tx != msg.text:
		U.unbind(msg)       # a fed text no longer follows the key
		msg.text = tx
		_layout()


func update(rdt: float) -> void:
	var want := 1.0 if on else 0.0
	if _k != want:
		_k = move_toward(_k, want, rdt / 0.8)
		modulate.a = _k
		if _k <= 0.0:
			visible = false
	if not visible:
		return
	_t += rdt
	if _shown != frac:
		_shown = move_toward(_shown, frac, rdt / 0.25 * maxf(0.05, absf(frac - _shown)))
	_travel()
	# under the title screen only the backdrop stays (web #boot.under)
	var t = ui.scr("title")
	group.visible = not (t and t.open)


func gallery(scene: String) -> bool:
	if scene != "loading":
		return false
	set_on(true)
	_k = 1.0
	modulate.a = 1.0
	progress({"frac": 0.46, "got": 38.4, "total": 83.0})
	_shown = 0.46
	return true
