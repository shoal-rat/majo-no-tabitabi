extends Control
## The title screen (web `src/ui/title.js`): a picture of the game by the hour of the stored journey (ui/theme/mv_stills.gd),
## drifting slowly nearer, under a thin indigo wash; the name in pale letters with a painted compass over it and a pen rule
## under it, the menu on strips of paper torn off at the right (continue with the place and time of the save, new journey,
## settings, controls), the key hint, the version, and the load line while the world still wakes behind it (continue / new
## are dimmed; a choice made early is kept and carried out when ready).
##   var id = await ui.show_title({has_save, save_info: {place | player: Vector3, play_time, hour}, ready: Signal | bool})

const Updates = preload("res://ui/desktop_update.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const TravelNotes = preload("res://systems/travel_notes/travel_notes.gd")
const D_ := preload("res://ui/widgets/mv_draw.gd")
const Stills := preload("res://ui/theme/mv_stills.gd")

const LEFT := 0.074
const QUIET := Color(1, 248 / 255.0, 234 / 255.0, 0.9)
const SHORT := [0.0, 26.0, 10.0, 34.0]     # no two strips are torn off at the same length
const SLIDE := 10.0        # how far the chosen strip is drawn out
const LINE_X := 61.0       # where the words of a strip begin

class Wait extends RefCounted:
	signal done(v)

var ui
var R: Control
var view: Control            # the picture of her hour and the washes over it
var pic: TextureRect
var name_box: Control
var nm: Label
var orn: Control
var tag: Label
var menu: Control
var items: Array = []        # [{id, btn, info}]
var foot: HBoxContainer
var ver: Label
var _edition_text := ""
var _update_poll := 0.0
var load_box: Control
var load_tx: Label
var load_fill: Control
var load_frac := 0.0
var _stage_text := ""
var _progress_at := 0
var _slow_hint := false
var _entering := false
const STALL_MS := 45000
var open := false
var world_ready := true
var queued := ""
var busy := false
var sel := 0
var _t := 0.0
var _w: Wait
var _modal := {}
var _has_save := false


func setup(u) -> void:
	ui = u
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build(save_info: Dictionary) -> void:
	R = Control.new()
	R.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(R)
	R.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = T.PARCH
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view = U.layer(R)
	pic = _picture(Stills.pick(save_info))
	if not world_ready:
		# While the world still loads she comes from the loading page: the picture is painted on its paper.
		view.modulate.a = 0.0
		view.create_tween().tween_property(view, "modulate:a", 1.0, 0.7)
	# a wash of indigo from the left and one along the foot, so that pale letters stand on any hour's picture
	for o in [
		{"fill_kind": 1, "fill_angle": 90.0, "fill0": Color(24 / 255.0, 33 / 255.0, 66 / 255.0, 0.80), "fill1": Color(30 / 255.0, 42 / 255.0, 80 / 255.0, 0.52),
			"fill2": Color(36 / 255.0, 50 / 255.0, 92 / 255.0, 0.0), "fill_mid": 0.5, "fill_end": 0.66},
		{"fill_kind": 1, "fill_angle": 0.0, "fill0": Color(20 / 255.0, 28 / 255.0, 58 / 255.0, 0.62), "fill1": Color(20 / 255.0, 28 / 255.0, 58 / 255.0, 0.0), "fill_end": 0.26},
	]:
		var w = MvBox.make(view, "", Rect2(), o)
		w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# the compass of her map, and a line drawn from it
	var wind := U.layer(R)
	MvBox.make(wind, "coin", Rect2(-5, -5, 82, 82), {"out_a": Vector2.ZERO, "ring_a": Vector2(2.6, 0.9)})
	U.drawer(wind, Rect2(0, 0, 330, 76), func(ci):
		D_.paint(ci, "compass", Rect2(1, 1, 70, 70))
		D_.pen(ci, Vector2(88, 37), Vector2(206, 36), 1.3, T.a(T.BRASS2, 0.85), 30.0)
		U.star(ci, Vector2(219, 36), 11, T.BRASS2, 0.12)
		D_.pen(ci, Vector2(232, 36), Vector2(318, 37), 1.3, T.a(T.BRASS2, 0.85), 40.0))
	wind.name = "windrose"
	# the name
	name_box = Control.new()
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(name_box)
	nm = U.label(name_box, "", "display", 96, Color("#fff6e0"), 760, 0.09, false, 1.12)
	nm.add_theme_color_override("font_shadow_color", Color(22 / 255.0, 28 / 255.0, 58 / 255.0, 0.42))
	nm.add_theme_constant_override("shadow_offset_x", 0)
	nm.add_theme_constant_override("shadow_offset_y", 3)
	nm.add_theme_constant_override("shadow_outline_size", 9)
	orn = U.drawer(name_box, Rect2(0, 0, 430, 22), func(ci):
		D_.pen(ci, Vector2(0, 11), Vector2(430, 10), 2.0, T.a(T.BRASS2, 0.92), 90.0, 0.8)
		D_.pen(ci, Vector2(12, 15.5), Vector2(300, 15), 0.9, T.a(T.BRASS2, 0.6), 60.0, 0.6))
	tag = U.tlabel(name_box, "ui.title.tagline", {}, "body", 19, T.STAR, 400, 0.12, true, 1.4)
	# the menu
	menu = Control.new()
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(menu)
	items.clear()
	if _has_save:
		var place := _place_of(save_info)
		_add_item("continue", "resume", "ui.title.continue",
			{"place": place, "time": U.fmt_time(float(save_info.get("play_time", save_info.get("playTime", 0.0))))})
	_add_item("new", "brush", "ui.title.new")
	_add_item("settings", "settings", "ui.title.settings")
	_add_item("controls", "journal", "ui.title.controls")
	# foot hint and version
	foot = U.hint_line(null, "ui.title.hint", {"up": "↑", "down": "↓", "ok": ui.input.code_label("Enter")},
		13.0, QUIET, false)
	foot.visible = ui.touch == null
	_halo_all(foot)
	R.add_child(foot)
	ver = U.label(R, "", "display", 13, QUIET, 500, 0.08, true, 1.4)
	# load line
	load_box = Control.new()
	load_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(load_box)
	load_tx = U.label(load_box, "", "body", 18 if ui.touch != null else 16, T.STAR, 500, 0.0, true, 1.36)
	# a pencil line, gone over with ochre as far as the world is ready
	U.drawer(load_box, Rect2(0, 25, 300, 4), func(ci): D_.pen(ci, Vector2(0, 2), Vector2(300, 2), 1.2, T.a(T.STAR, 0.5), 8.0))
	load_fill = U.drawer(load_box, Rect2(0, 25, 300, 4), func(ci): D_.pen(ci, Vector2(0, 2), Vector2(300.0 * load_frac, 2), 3.4, Color("#f3c063"), 8.0))
	_paint_texts()
	R.resized.connect(_layout)
	_layout()


func _picture(name: String) -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture = Stills.texture(name)
	view.add_child(t)
	return t


func _halo_all(box: Node) -> void:
	for c in box.get_children():
		if c is Label:
			U.style_label(c, "body", 13, QUIET, 400, 0.06, true, 1.4)


func _add_item(id: String, ic: String, key: String, info = null) -> void:
	var b := U.button(menu, G.t(key), ic, false, false, 21)
	b.style = "title"
	b.short = SHORT[items.size() % SHORT.size()]
	b.pad = Vector4(36, 10, 18, 34 if info != null else 10)
	b.custom_minimum_size = Vector2(358, 53)
	b._restyle()
	U.bind(b.lab, key)
	var it := {"id": id, "btn": b, "info": null, "info_args": info}
	if info != null:
		it.info = U.tlabel(menu, "ui.title.saveInfo", info, "body", 14, T.INK2, 500, 0.02, false, 1.4)
	var idx := items.size()
	b.hovered.connect(func():
		if sel != idx and not busy:
			_set_sel(idx))
	b.picked.connect(func(): if not busy: _set_sel(idx, true); _pick(id))
	items.append(it)


func _place_of(info: Dictionary) -> String:
	if info.has("place") and str(info.place) != "":
		return str(info.place)
	var p = info.get("player")
	if p is Vector3:
		var id := TravelNotes.place_at(p.x, p.z)
		if G.has_text("world.place." + id):
			return G.t("world.place." + id)
	return G.t("world.name")


func _paint_texts() -> void:
	nm.text = G.t("core.title")
	var web := OS.has_feature("web")
	var number := str(G.params.get("web-version", G.version)) if web else G.version
	var v := G.t("ui.title.version", {"v": number})
	var edition := "web.edition" if web else "client.title.edition"
	if ui.touch != null and not web:
		edition = "android.title"
	if G.has_text(edition):
		v += "　" + G.t(edition)
	_edition_text = v
	ver.text = v
	if Updates.home() != "":
		_refresh_update()
	foot = U.hint_line(foot, "ui.title.hint", {"up": "↑", "down": "↓", "ok": ui.input.code_label("Enter")},
		13.0, QUIET, false)
	foot.visible = ui.touch == null
	_halo_all(foot)


func input_changed() -> void:
	if R:
		_paint_texts()
		_layout()


func relabel() -> void:
	if R:
		_paint_texts()
		for it in items:
			it.btn.set_text(it.btn.lab.text)
		_layout()


func _layout() -> void:
	if R == null:
		return
	var S := R.size
	if pic.texture:
		# cover, anchored 60% 45% (web background-position); the drift goes towards her, right of the middle
		var ts: Vector2 = pic.texture.get_size()
		var k := maxf(S.x / ts.x, S.y / ts.y)
		pic.size = ts * k
		pic.position = Vector2((S.x - ts.x * k) * 0.6, (S.y - ts.y * k) * 0.45)
		pic.pivot_offset = pic.size * Vector2(0.58, 0.5)
	var x := roundf(S.x * LEFT)
	R.get_node("windrose").position = Vector2(x - 4, roundf(S.y * 0.045))
	# name block: its bottom (with 26u padding) at 49% from the bottom
	var nsz := nm.get_minimum_size()
	var tsz := tag.get_minimum_size()
	var h := nsz.y + 8 + 22 + 12 + tsz.y + 26
	name_box.position = Vector2(x, S.y * 0.49 - h)
	name_box.size = Vector2(maxf(nsz.x, 430), h)
	nm.position = Vector2.ZERO
	nm.size = nsz
	orn.position = Vector2(2, nsz.y + 4)
	tag.position = Vector2(4, nsz.y + 8 + 22 + 8)
	tag.size = tsz
	# The save caption sits inside the first item, with a larger continuous hit target.
	menu.position = Vector2(x, roundf(S.y * 0.50))
	var y := 0.0
	for it in items:
		var b: Control = it.btn
		b.position = Vector2(0, y)
		y += b.size.y
		if it.info:
			var l: Label = it.info
			var ls := l.get_minimum_size()
			l.position = Vector2(LINE_X, y - 30)
			l.size = ls
	_slide()
	menu.size = Vector2(358, y)
	# foot, version, load line
	var fs := foot.get_combined_minimum_size()
	foot.position = Vector2(x, S.y * (1.0 - 0.038) - fs.y)
	foot.size = fs
	var vs := ver.get_minimum_size()
	ver.position = Vector2(S.x * 0.96 - vs.x, S.y * (1.0 - 0.038) - vs.y)
	ver.size = vs
	load_box.position = Vector2(x, S.y * (1.0 - 0.082) - 27)
	load_box.size = Vector2(300, 27)
	load_tx.position = Vector2.ZERO
	load_tx.size = Vector2(390, 23)


# ---------------------------------------------------------------------------------------------------------------

## The title screen. Awaitable: "new" | "continue".
func show_title(opts: Dictionary = {}) -> String:
	if open:
		return await _w.done
	open = true
	busy = false
	_entering = false
	_slow_hint = false
	_progress_at = Time.get_ticks_msec()
	queued = ""
	_has_save = bool(opts.get("has_save", false))
	var info = opts.get("save_info", {})
	# boot: the title may open while the world still loads (opts.ready = a Signal, or false until set_ready())
	var r = opts.get("ready", true)
	world_ready = not (r is Signal) and bool(r)
	_build(info if info is Dictionary else {})
	_w = Wait.new()
	visible = true
	if G.mode == "boot":
		G.mode = "title"
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if r is Signal:
		_await_ready(r)
	_paint_ready()
	sel = 0
	_mark(true)
	if world_ready:
		R.modulate.a = 0.0
		var tw := R.create_tween()
		tw.tween_property(R, "modulate:a", 1.0, 0.55)
	else:
		progress({"frac": 0.02, "text": G.t("core.boot.assets")})
	_t = 0.0
	_modal = {"node": R, "update": _update, "relabel": relabel}
	ui.push_modal(_modal)
	var id = await _w.done
	return str(id)


func _await_ready(sig: Signal) -> void:
	await sig
	set_ready()


## The world is ready: continue / new light up; a choice made early is carried out now.
func set_ready() -> void:
	if world_ready:
		return
	world_ready = true
	_paint_ready()
	if queued != "" and open:
		var q := queued
		queued = ""
		_pick(q, true)


func _paint_ready() -> void:
	if world_ready:
		Updates.ready()
	if load_box == null:
		return
	load_box.visible = not world_ready
	_label_progress()
	for it in items:
		if it.id == "new" or it.id == "continue":
			var q: bool = queued == it.id
			it.btn.lab.modulate.a = 1.0 if world_ready or q else 0.62      # the strip stays, its ink is still pale


func _label_progress() -> void:
	if _slow_hint:
		load_tx.text = G.t("client.title.stalled", {"n": roundi(load_frac * 100.0)})
	elif queued.is_empty():
		load_tx.text = _stage_text
	else:
		load_tx.text = G.t("client.title.queued", {"pick": G.t("ui.title." + queued), "stage": _stage_text})


## boot progress: {frac, text, got, total}
func progress(p) -> void:
	if not (p is Dictionary) or load_tx == null:
		return
	var tx := str(p.get("text", ""))
	if tx == "" and p.has("got") and p.has("total"):
		tx = G.t("core.boot.bytes", {"got": "%.1f" % float(p.got), "total": "%.1f" % float(p.total)})
	var frac := clampf(float(p.get("frac", load_frac)), 0.0, 1.0)
	if (not tx.is_empty() and tx != _stage_text) or not is_equal_approx(frac, load_frac):
		_progress_at = Time.get_ticks_msec()
		_slow_hint = false
	if not tx.is_empty():
		_stage_text = tx
	load_frac = frac
	_label_progress()
	load_fill.queue_redraw()


func _set_sel(i: int, quiet := false) -> void:
	i = posmod(i, items.size())
	if i != sel and not quiet:
		_sfx("ui_move", 0.45)
	sel = i
	_mark()


func _mark(_instant := false) -> void:
	for i in items.size():
		items[i].btn.set_sel(i == sel)


func _refresh_update() -> void:
	var status := Updates.status()
	var line := _edition_text if status.is_empty() else status + "　·　" + _edition_text
	if ver.text != line:
		ver.text = line
		_layout()


func _update(rdt: float) -> void:
	_t += rdt
	pic.scale = Vector2.ONE * Stills.drift(_t)
	if load_box and load_box.visible:
		# Alternate with the actual stage. A repeated heartbeat is not progress.
		var idle := Time.get_ticks_msec() - _progress_at
		var slow := idle >= STALL_MS and (idle - STALL_MS) % 10000 < 5000
		if _slow_hint != slow:
			_slow_hint = slow
			_label_progress()
	_update_poll -= rdt
	if _update_poll <= 0.0:
		_update_poll = 1.0
		if Updates.home() != "":
			_refresh_update()
	_slide()
	if not busy:
		var inp = ui.input
		if inp.U:
			_set_sel(sel - 1)
		if inp.D:
			_set_sel(sel + 1)
		if inp.confirm():
			_pick(items[sel].id)
	ui.input.eat()


func _slide() -> void:
	for it in items:
		var x: float = SLIDE * it.btn._k
		if it.btn.position.x != x:
			it.btn.position.x = x
			if it.info:
				it.info.position.x = LINE_X + x


func _pick(id: String, from_queue := false) -> void:
	if busy or (not from_queue and queued == id):
		return
	if not from_queue and not queued.is_empty():
		# Opening a sheet or selecting another action cancels a queued
		# choice. Never enter a save from behind a confirmation modal.
		queued = ""
		_paint_ready()
	if not from_queue:
		_sfx("ui_select")
	if id == "settings" or id == "controls":
		busy = true
		await ui.open_sheet(id)
		busy = false
		return
	if id == "new" and _has_save and not from_queue:
		busy = true
		var ok: bool = await ui.confirm({"title": G.t("ui.title.overwriteTitle"), "text": G.t("ui.title.overwriteText"),
			"yes": G.t("ui.title.overwriteYes"), "no": G.t("ui.title.overwriteNo"), "seal": G.t("ui.seal.done")})
		busy = false
		if not ok:
			return
	if not world_ready and (id == "new" or id == "continue"):
		queued = id
		_paint_ready()
		return
	busy = true
	var sky = G.sys("sky")
	var handheld_or_web := bool(G.quality.get("mobile", false)) or OS.has_feature("web")
	if not handheld_or_web and sky and G.preparing_title() and sky.view:
		load_box.visible = true
		progress({"frac": 0.97, "text": G.t("core.boot.waking")})
		# A queued tap can run before _process. Give the meter a draw before synchronous work.
		await get_tree().process_frame
		await get_tree().process_frame
		sky.prepare_view()
		await get_tree().process_frame
	# Avoid compiling the entire outdoor title camera before the save has placed
	# the player and selected the room. Draw the real scene behind the opaque title.
	if handheld_or_web:
		_entering = true
		load_box.visible = true
		progress({"frac": 0.99, "text": G.t("client.title.entering")})
		await get_tree().process_frame
		await get_tree().process_frame
		_w.done.emit(id)
		ui.title_chosen.emit(id)
		return
	var tw := R.create_tween()
	tw.tween_property(R, "modulate:a", 0.0, 0.55)
	ui.pop_modal(_modal)
	await ui.fade(1.0, 0.55, Color("#07060e"))
	_dispose()
	_w.done.emit(id)
	ui.title_chosen.emit(id)


func journey_ready() -> void:
	if not _entering:
		return
	_entering = false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	ui.pop_modal(_modal)
	_dispose()


func _dispose() -> void:
	R.queue_free()
	R = null
	load_box = null
	load_tx = null
	visible = false
	open = false


func _sfx(name: String, vol := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(name, {"vol": vol})


func gallery(scene: String) -> bool:
	if scene != "title":
		return false
	G.mode = "boot"
	show_title({"has_save": true, "save_info": {"place": G.t("world.place.forest"), "play_time": 5025.0}, "ready": false})
	progress({"frac": 0.46, "got": 38.4, "total": 83.0})
	return true
