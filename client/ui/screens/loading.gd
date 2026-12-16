extends Control
## The boot / loading screen (web index.template.html #boot + core/boot.js progress): the painted still under a cool
## blue wash, the title spaced wide, a thin gold progress bar and the current step (core.boot.*), or the byte count
## while assets are fetched (core.boot.bytes, "… 38.4 / 83.0 MB"). While the title screen is up it stays as a backdrop
## only (web #boot.under). Fades out over .8 s.
##   ui.show_loading(true | false)      ui.boot_progress({frac, text, got, total, retry})
## Sizes: the web's CSS px at 1080p turned into units (÷ 1.5), so it scales with the window like the rest.

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const STILL := "res://assets/web/textures/journey/magic-country-title.webp"

var ui
var still: TextureRect
var wash: Control
var group: Control
var title: Label
var bar: Control
var msg: Label
var frac := 0.0
var _shown := 0.0      # the bar eases toward frac (web transition: width .25s)
var on := false
var _k := 0.0


func first_paint() -> void:
	U.tr_fn = G.t
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup(null)
	set_on(true)
	progress({"frac": 0.02, "text": G.t("core.boot.assets")})
	group.pivot_offset = size * 0.5
	group.scale = Vector2.ONE * clampf(size.y / 540.0, 0.92, 3.0)


func setup(u) -> void:
	ui = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = Color("#172a3e")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	still = TextureRect.new()
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(STILL):
		still.texture = load(STILL)
	add_child(still)
	still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# linear-gradient(90deg, #172a3ed9, #20374678)
	wash = MvBox.make(self, "", Rect2(), {"fill_kind": 1, "fill_angle": 90.0, "fill0": Color("#172a3ed9"), "fill1": Color("#20374678")})
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	group = Control.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(group)
	title = U.tlabel(group, "core.title", {}, "display", 20, Color("#f3ead8"), 500, 0.5, true, 1.2)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar = U.drawer(group, Rect2(0, 0, 173, 2), func(ci):
		ci.draw_rect(Rect2(0, 0, 173, 2), Color(1, 1, 1, 0.12))
		if _shown > 0.0:
			ci.draw_rect(Rect2(0, 0, 173.0 * _shown, 2), Color("#ffd98a")))
	msg = U.tlabel(group, "core.boot.waking", {}, "body", 8, Color(243 / 255.0, 234 / 255.0, 216 / 255.0, 0.6), 400, 0.15, false, 1.2)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	visible = false
	resized.connect(_layout)


func _layout() -> void:
	# a centred column: title, gap 15u, bar, gap 15u, message (web gap 22px)
	var ts := title.get_minimum_size()
	var ms := Vector2(maxf(msg.get_minimum_size().x, 300.0), msg.get_minimum_size().y)
	var gap := 14.7
	var h := ts.y + gap + 2.0 + gap + ms.y
	var y := (size.y - h) * 0.5
	title.size = Vector2(maxf(ts.x, 300.0), ts.y)
	# text-indent .5em balances the trailing letter-spacing
	title.position = Vector2((size.x - title.size.x) * 0.5 + 5.0, y)
	y += ts.y + gap
	bar.position = Vector2((size.x - 173.0) * 0.5, y)
	y += 2.0 + gap
	msg.size = ms
	msg.position = Vector2((size.x - ms.x) * 0.5, y)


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
		bar.queue_redraw()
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
	if _shown != frac:
		_shown = move_toward(_shown, frac, rdt / 0.25 * maxf(0.05, absf(frac - _shown)))
		bar.queue_redraw()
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
