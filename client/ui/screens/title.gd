extends Control
## The title screen (web `src/ui/title.js`): a picture of the game by the hour of the stored journey (ui/theme/mv_stills.gd),
## drifting slowly nearer, under a night-blue wash; the gold-lettered name with its slow sheen, the flourish and tagline, the
## menu (continue with the place and time of the save, new journey, settings, controls), the key hint, the version, and the
## load line while the world still wakes behind it (continue / new are dimmed; a choice made early is kept and carried out
## when ready).
##   var id = await ui.show_title({has_save, save_info: {place | player: Vector3, play_time, hour}, ready: Signal | bool})

const Updates = preload("res://ui/desktop_update.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const TravelNotes = preload("res://systems/travel_notes/travel_notes.gd")
const GRAD := preload("res://ui/theme/mv_grad.gdshader")
const Stills := preload("res://ui/theme/mv_stills.gd")

const LEFT := 0.074
const SOFT := Color(1, 247 / 255.0, 232 / 255.0, 0.86)

class Wait extends RefCounted:
	signal done(v)

var ui
var R: Control
var pic: TextureRect         # the picture of her hour, and the first one under it while it comes up
var under: TextureRect
var name_box: Control
var nm: Label
var nm_shadow: Label
var nm_mat: ShaderMaterial
var orn: TextureRect
var tag: Label
var tag_line: Control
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
	bg.color = Color("#514c45")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# While the world still loads she comes from the loading page: its picture turns into this one.
	var its := Stills.pick(save_info)
	under = null if world_ready or its == Stills.FIRST else _picture(Stills.FIRST)
	pic = _picture(its)
	if under:
		pic.modulate.a = 0.0
		pic.create_tween().tween_property(pic, "modulate:a", 1.0, 0.9)
	# the wash: a dusk pool behind the words, the left side darkened, the foot darkened (.tt-wash)
	for o in [
		{"fill_kind": 2, "fill0": Color(8 / 255.0, 12 / 255.0, 28 / 255.0, 0.42), "fill1": Color(8 / 255.0, 12 / 255.0, 28 / 255.0, 0.0),
			"fill_end": 0.72, "rad_center": Vector2(0.2, 0.5), "rad_size": Vector2(0.46, 0.56)},
		{"fill_kind": 1, "fill_angle": 90.0, "fill0": Color(10 / 255.0, 16 / 255.0, 32 / 255.0, 0.72), "fill1": Color(14 / 255.0, 22 / 255.0, 40 / 255.0, 0.42),
			"fill2": Color(14 / 255.0, 22 / 255.0, 40 / 255.0, 0.0), "fill_mid": 0.32 / 0.62, "fill_end": 0.62},
		{"fill_kind": 1, "fill_angle": 0.0, "fill0": Color(8 / 255.0, 12 / 255.0, 26 / 255.0, 0.7), "fill1": Color(8 / 255.0, 12 / 255.0, 26 / 255.0, 0.0), "fill_end": 0.34},
	]:
		var w = MvBox.make(R, "", Rect2(), o)
		w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Borrow the map's brass wind rose for the title's upper corner.
	var wind := U.drawer(R, Rect2(0, 0, 310, 54), func(ci):
		var mid := Vector2(26, 26)
		ci.draw_arc(mid, 20, 0, TAU, 60, T.BRASS2, 1, true)
		for j in 24:
			var dir := Vector2.UP.rotated(j * TAU / 24)
			var r := 28 if j % 6 == 0 else (24 if j % 3 == 0 else 22)
			ci.draw_line(mid + dir * 19, mid + dir * r, T.BRASS2, 1, true)
		var d := Vector2(9, -17)
		var side := d.orthogonal().normalized() * 4.5
		ci.draw_colored_polygon(PackedVector2Array([mid + d, mid + side, mid - d, mid - side]), T.BRASS2)
		ci.draw_circle(mid, 2, Color("#16253f"))
		U.hgrad(ci, Rect2(62, 26, 193, 1), T.BRASS2, Color.TRANSPARENT)
		U.star(ci, Vector2(139, 26), 9, T.BRASS2))
	wind.name = "windrose"
	# the name
	name_box = Control.new()
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(name_box)
	nm_shadow = U.label(name_box, "", "display", 92, Color(0, 0, 0, 0), 700, 0.1, false, 1.12)
	nm_shadow.add_theme_color_override("font_shadow_color", Color(8 / 255.0, 12 / 255.0, 28 / 255.0, 0.42))
	nm_shadow.add_theme_constant_override("shadow_offset_x", 0)
	nm_shadow.add_theme_constant_override("shadow_offset_y", 3)
	nm_shadow.add_theme_constant_override("shadow_outline_size", 14)
	nm = U.label(name_box, "", "display", 92, Color.WHITE, 700, 0.1, false, 1.12)
	nm_mat = ShaderMaterial.new()
	nm_mat.shader = GRAD
	nm_mat.set_shader_parameter("c0", Color("#fffbf2"))
	nm_mat.set_shader_parameter("c1", Color("#f2dfac"))
	nm_mat.set_shader_parameter("c2", Color("#cfa961"))
	nm_mat.set_shader_parameter("s0", 0.28)
	nm_mat.set_shader_parameter("s1", 0.74)
	nm_mat.set_shader_parameter("s2", 1.0)
	nm.material = nm_mat
	orn = TextureRect.new()
	orn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orn.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	orn.stretch_mode = TextureRect.STRETCH_SCALE
	orn.texture = U.MvArt.orn("flourish", 430)
	var om := ShaderMaterial.new()
	om.shader = GRAD
	om.set_shader_parameter("axis", 0)
	om.set_shader_parameter("c0", T.BRASS2)
	om.set_shader_parameter("c1", Color("#fff3d0"))
	om.set_shader_parameter("c2", T.BRASS2)
	om.set_shader_parameter("span", Vector2(430, 22))
	orn.material = om
	name_box.add_child(orn)
	tag_line = U.drawer(name_box, Rect2(0, 0, 44, 1), func(ci): U.hgrad(ci, Rect2(0, 0, 44, 1), Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0), T.BRASS2))
	tag = U.tlabel(name_box, "ui.title.tagline", {}, "body", 19, Color("#f6e9cc"), 400, 0.16, true, 1.4)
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
		13.0, Color(246 / 255.0, 236 / 255.0, 214 / 255.0, 0.85), false)
	foot.visible = ui.touch == null
	_halo_all(foot)
	R.add_child(foot)
	ver = U.label(R, "", "display", 13, Color(246 / 255.0, 236 / 255.0, 214 / 255.0, 0.85), 400, 0.08, true, 1.4)
	# load line
	load_box = Control.new()
	load_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	R.add_child(load_box)
	load_tx = U.label(load_box, "", "body", 18 if ui.touch != null else 16, Color("#fff1c8"), 500, 0.0, true, 1.36)
	U.drawer(load_box, Rect2(0, 25, 300, 2), func(ci): ci.draw_rect(Rect2(0, 0, 300, 2), Color(1, 247 / 255.0, 232 / 255.0, 0.18)))
	load_fill = U.drawer(load_box, Rect2(0, 25, 300, 2), func(ci):
		var w := 300.0 * load_frac
		if w <= 0.0:
			return
		for i in 4:   # glow 0 0 6u
			var g := 1.5 + i * 1.5
			ci.draw_rect(Rect2(-g * 0.5, -g * 0.5, w + g, 2 + g), Color(236 / 255.0, 217 / 255.0, 164 / 255.0, 0.12))
		U.hgrad(ci, Rect2(0, 0, w, 2), T.BRASS, T.BRASS2))
	_paint_texts()
	R.resized.connect(_layout)
	_layout()


func _picture(name: String) -> TextureRect:
	var t := TextureRect.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture = Stills.texture(name)
	R.add_child(t)
	return t


func _halo_all(box: Node) -> void:
	for c in box.get_children():
		if c is Label:
			U.style_label(c, "body", 13, Color(246 / 255.0, 236 / 255.0, 214 / 255.0, 0.85), 400, 0.06, true, 1.4)


func _add_item(id: String, ic: String, key: String, info = null) -> void:
	var b := U.button(menu, G.t(key), ic, true, false, 21)
	b.style = "title"
	b.halo = true
	b.pad = Vector4(36, 10, 18, 34 if info != null else 10)
	b.custom_minimum_size = Vector2(358, 53)
	b._restyle()
	U.bind(b.lab, key)
	var it := {"id": id, "btn": b, "info": null, "info_args": info}
	if info != null:
		it.info = U.tlabel(menu, "ui.title.saveInfo", info, "body", 13.5, Color(246 / 255.0, 233 / 255.0, 204 / 255.0, 0.82), 400, 0.0, true, 1.4)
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
	nm_shadow.text = nm.text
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
		13.0, Color(246 / 255.0, 236 / 255.0, 214 / 255.0, 0.85), false)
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
	for still in [under, pic]:
		if still == null or still.texture == null:
			continue
		# cover, anchored 60% 45% (web background-position); the drift goes towards her, right of the middle
		var ts: Vector2 = still.texture.get_size()
		var k := maxf(S.x / ts.x, S.y / ts.y)
		still.size = ts * k
		still.position = Vector2((S.x - ts.x * k) * 0.6, (S.y - ts.y * k) * 0.45)
		still.pivot_offset = still.size * Vector2(0.58, 0.5)
	var x := roundf(S.x * LEFT)
	R.get_node("windrose").position = Vector2(x, roundf(S.y * 0.06))
	# name block: its bottom (with 26u padding) at 49% from the bottom
	var nsz := nm.get_minimum_size()
	var tsz := tag.get_minimum_size()
	var h := nsz.y + 8 + 22 + 12 + tsz.y + 26
	name_box.position = Vector2(x, S.y * 0.49 - h)
	name_box.size = Vector2(maxf(nsz.x, 430), h)
	nm.position = Vector2.ZERO
	nm.size = nsz
	nm_shadow.position = nm.position
	nm_shadow.size = nsz
	nm_mat.set_shader_parameter("span", nsz)
	orn.position = Vector2(-4, nsz.y + 8)
	orn.size = Vector2(430, 22)
	tag_line.position = Vector2(0, nsz.y + 8 + 22 + 12 + tsz.y * 0.5)
	tag.position = Vector2(44 + 14, nsz.y + 8 + 22 + 12)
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
			l.position = Vector2(62, y - 28)
			l.size = ls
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
			it.btn.modulate.a = 1.0 if world_ready else (0.96 if q else 0.85)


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
	_sheen()
	if not busy:
		var inp = ui.input
		if inp.U:
			_set_sel(sel - 1)
		if inp.D:
			_set_sel(sel + 1)
		if inp.confirm():
			_pick(items[sel].id)
	ui.input.eat()


## web mv-sheen: 9 s cycle after 1.2 s; the band sweeps right to left during the first 60 % (ease-in-out)
func _sheen() -> void:
	var c := _t - 1.2
	var x := -10.0
	if c > 0.0:
		var tc := fmod(c, 9.0)
		if tc < 5.4:
			var u := tc / 5.4
			u = u * u * (3.0 - 2.0 * u)
			var p := -1.5 + 4.0 * u
			x = 1.3 - 1.6 * p
	nm_mat.set_shader_parameter("sheen", x)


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
