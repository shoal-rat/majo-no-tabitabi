extends RefCounted
## ui: the screens open and close, the dialogue box types, advances and returns choices, key rebinding swaps, the
## settings form captures a key, the title resolves a pick, and every API call copes with absent systems.

const MvInput = preload("res://systems/ui/mv_input.gd")
const Stills = preload("res://ui/theme/mv_stills.gd")

var t
var ui
var g


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	ui = g.sys("ui")
	t.ok(ui != null, "ui system registered")
	if ui == null:
		return
	_basics()
	_letters()
	_coverage()
	var updates := preload("res://ui/desktop_update.gd")
	if updates.home() != "" and updates.home().contains("/.tmp/"):
		var enabled := updates.enabled()
		ui.settings.set_value("desktopUpdates", false)
		t.ok(not ui.settings.get_value("desktopUpdates"), "disable updates separately from the save")
		t.eq(updates.status(), g.t("client.update.disabled"), "title uses the disabled label")
		ui.settings.set_value("desktopUpdates", true)
		t.ok(ui.settings.get_value("desktopUpdates"), "resume automatic updates")
		ui.settings.set_value("desktopUpdates", enabled)
	_codes()
	await _keycaps()
	_combat_readability()
	await _api_smoke()
	await _dialogue()
	await _choices()
	_rebind()
	await _settings_capture()
	await _sheet_and_confirm()
	await _menu()
	await _title()


func _wait(sec: float) -> void:
	await t.create_timer(sec).timeout


## pretend a key was pressed; the ui reads it on its next frame
func _press(code: String) -> void:
	ui.input.press(code)
	await t.frames(2)


## The letters of a heading are equally heavy. Headings are in her hand now, pressed harder (the interface is a
## sketchbook); the printed serif, which lacks the last three, is kept for what is printed in the story.
func _letters() -> void:
	var F := preload("res://ui/theme/mv_fonts.gd")
	var lent := 0
	for ch in "落雁结蓝尾巴的贼燚喆堃":
		lent += int(not F.base("print").has_char(ch.unicode_at(0)))
		var k := _ink(F.display(700), ch) / _ink(F.body(), ch)
		t.ok(k > 1.25 and k < 1.8, "%s in a heading: %.2f times the ink of the text face" % [ch, k])
	t.eq(lent, 3, "letters the printed serif has to borrow")


## No word of the game is written in two hands: the serif and the kai face have every character of its text.
## Red after new text: cut the serif again (tools/fonts/serif.py).
func _coverage() -> void:
	var F := preload("res://ui/theme/mv_fonts.gd")
	var used := {}
	for key in g._text:
		for ch in str(g._text[key]):
			if ch.unicode_at(0) >= 0x80 and not used.has(ch):
				used[ch] = key
	t.ok(used.size() > 2000, "the text of the game was read: %d characters" % used.size())
	for role in ["print", "body"]:
		var lack := PackedStringArray()
		for ch in used:
			if not F.base(role).has_char(ch.unicode_at(0)):
				lack.append("%s (%s)" % [ch, used[ch]])
		t.eq(", ".join(lack.slice(0, 20)), "", "characters the %s face lacks" % role)


## How much of a letter's square is black.
static func _ink(f: Font, ch: String) -> float:
	var line := TextLine.new()
	line.add_string(ch, f, 48)
	var TS := TextServerManager.get_primary_interface()
	var sz := Vector2i(48, 0)
	var sum := 0.0
	for q in TS.shaped_text_get_glyphs(line.get_rid()):
		TS.font_render_glyph(q.font_rid, sz, q.index)
		var page: Image = TS.font_get_texture_image(q.font_rid, sz, TS.font_get_glyph_texture_idx(q.font_rid, sz, q.index))
		var r := Rect2i(TS.font_get_glyph_uv_rect(q.font_rid, sz, q.index))
		for y in r.size.y:
			for x in r.size.x:
				sum += page.get_pixel(r.position.x + x, r.position.y + y).a
	return sum / (48.0 * 48.0)


func _basics() -> void:
	var w: Window = t.root
	t.eq(w.content_scale_size, Vector2i(1280, 720), "canvas stretched from the 1280×720 reference")
	t.eq(w.content_scale_mode, Window.CONTENT_SCALE_MODE_CANVAS_ITEMS, "canvas_items stretch")
	for n in ["stage", "dialogue", "panels", "title", "coach", "loading"]:
		t.ok(ui.scr(n) != null, "screen %s built" % n)
	t.ok(InputMap.has_action("interact") and InputMap.has_action("wheel"), "web actions in the InputMap")
	t.eq(ui.speaker_name("fran"), g.t("story.name.fran"), "speaker name from story.name.*")
	t.ok(ui.portrait_of("fran").ends_with("ui_portrait_fran.webp"), "painted portrait path")
	# a name is written in one hand, whatever its characters are
	var U = load("res://ui/widgets/mv_ui.gd")
	var F = load("res://ui/theme/mv_fonts.gd")
	var l: Label = U.label(null, "", "display", 20, Color.WHITE, 600, 0.1)
	for text: String in ["魔法使", "魔法使\u9f98", "Elaina 12"]:
		U.write(l, text)
		t.eq([l.get_theme_font("font").base_font, l.text], [F.base("body"), text], "a name in her hand: %s" % text)
	t.ok(is_equal_approx(l.get_theme_font("font").variation_embolden, 200.0 / 700.0), "and pressed harder than the text")
	# measured before it is shown, a label has the size it is drawn with (names and boxes are laid out from it)
	var before := l.get_minimum_size()
	t.root.add_child(l)
	t.eq(l.get_minimum_size(), before, "a label's size before it is shown")
	t.root.remove_child(l)
	l.free()


func _codes() -> void:
	for c in ["KeyW", "Digit1", "Space", "ShiftLeft", "ArrowUp", "Mouse0", "Mouse2", "Escape"]:
		t.eq(MvInput.event_code(MvInput.code_to_event(c)), c, "web code round trip " + c)


## A word stands in the middle of its key and inside it, long or short.
func _keycaps() -> void:
	const U = preload("res://ui/widgets/mv_ui.gd")
	for word in ["E", "Shift", "滚轮选法术"]:
		var cap = U.keycap(ui.layers.host, word, true)
		await t.frames(2)
		t.eq(cap.lab.get_rect(), Rect2(Vector2.ZERO, cap.size), "%s: its box is the key" % word)
		t.ok(cap.lab.get_minimum_size().x <= cap.size.x, "%s: the key is wide enough" % word)
		cap.queue_free()


func _combat_readability() -> void:
	var stage = ui.scr("stage")
	var tags = ui.scr("reactions")
	var combat = g.sys("combat")
	var previous = g.mode
	var was_hot: bool = combat.in_combat
	g.mode = "play"
	combat.in_combat = true
	stage._clear_toasts()
	var options := {"reading":true,"dur":5.0}
	stage.toast("a lesson",options)
	stage.toast("another lesson",options)
	stage.toast("a lesson",options)
	stage._update_toasts(0.9)
	t.eq(stage.live.size(),0,"lessons wait during a fight")
	t.eq(stage.reading.size(),2,"ordered, distinct lessons are retained")
	for j in 9:
		stage.toast("cannot cast",{"urgent":true,"dur":0.8})
	t.eq(stage.live.size(),1,"holding a failed spell does not flood the screen")
	stage.toast("try again",{"urgent":true, "reading":true, "dur":0.8})
	stage._update_toasts(0.1)
	t.ok(stage.live.size()==1 and stage.live[0].node.visible and stage.live[0].text=="try again",
		"a current refusal replaces stale feedback, even if marked for reading")
	stage._update_toasts(1.0)
	stage._update_toasts(0.4)
	combat.in_combat = false
	stage._update_toasts(0.41)
	t.ok(stage.live.is_empty(), "short aggro gaps do not open a lesson")
	stage._update_toasts(0.53)
	t.ok(stage.live.size()==1 and stage.live[0].text=="a lesson","read one slip in original order")
	if stage.live.size():
		var card = stage.live[0]
		var left: float = card.left
		combat.in_combat = true
		stage._update_toasts(8.0)
		t.ok(not card.node.visible and card.left == left,"an interruption pauses reading time")
		combat.in_combat = false
		stage._update_toasts(0.7)
		t.ok(card.node.visible and card.left < left, "reading resumes after the threat")
	stage._clear_toasts()
	t.ok(stage.reading.is_empty() and stage.live.is_empty(),"no lessons cross into another journey")
	var centre: Vector2 = tags.size * 0.5
	tags._hero = Rect2(centre - Vector2(70,87),Vector2(140,224))
	tags._used = 0
	var a := {"w":135.0,"h":37.0,"big":false,"lane":-1}
	var b := a.duplicate()
	tags._place(a,centre+Vector2(117,0))
	tags._place(b,centre+Vector2(116,4))
	t.ok(not tags._hero.intersects(tags._labels[0]) and not tags._hero.intersects(tags._labels[1]),
		"reaction text avoids the player")
	t.ok(not tags._labels[0].intersects(tags._labels[1]), "two reactions share a target without overlap")
	var slot: int = a.lane
	tags._used = 0
	tags._place(a,centre+Vector2(115,1))
	t.eq(a.lane,slot,"small motion holds the previous side")
	tags._used = 0
	combat.in_combat = was_hot
	g.mode = previous


func _api_smoke() -> void:
	ui.toast("probe")
	ui.banner(g.t("world.place.forest"), g.t("world.sub.forest"))
	ui.prompt_action("interact", "ui.hud.broom")
	ui.set_tracker({"title": "a", "objective": "b", "progress": "1/2"})
	ui.boss_bar({"name": "x", "hp": 5.0, "max": 10.0, "kind": "boss"})
	ui.struggle({"value": 0.5})
	ui.coach({"task": "tip"}, &"onboarding")
	ui.coach({"who": "fran", "line": "l", "task": "k", "n": 1, "of": 2})
	ui.coach({"done": true}, &"onboarding")
	ui.coach({}, &"onboarding")
	var card = ui.screens.coach
	t.ok(card.vis and not card.done and card.tk.text == "k", "ending a tip cannot hide the first lesson prompt")
	ui.coach({"task": "new"}, &"onboarding")
	ui.coach({}, &"onboarding")
	t.ok(not card.vis, "an owned tip still dismisses")
	ui.hurt(0.5)
	ui.saved()
	await t.frames(3)
	ui.boss_bar({})
	ui.struggle({})
	ui.set_tracker({})
	ui.prompt("")
	ui.coach({})
	ui.banner("")
	t.ok(true, "API calls ran with the world systems absent")


func _dialogue() -> void:
	g.mode = "play"
	var res := {"v": 99, "done": false}
	var f := func():
		res.v = await ui.say("elaina", "story.dlg.main.book")
		res.done = true
	f.call()
	await t.frames(2)
	t.ok(ui.talking, "say() opens the box")
	t.eq(g.mode, "talk", "a conversation sets mode talk")
	var d = ui.scr("dialogue")
	t.ok(d.text.visible_characters >= 0 and d.text.visible_characters < d.text.text.length(), "the line types out")
	await _wait(0.2)
	await _press("Space")
	t.ok(d.cur != null and d.cur.done and not res.done, "first press completes the line")
	await _press("Space")
	await t.frames(4)
	t.ok(res.done and res.v == -1, "second press advances (-1 for a plain line)")
	t.ok(not ui.talking, "box closed")
	t.eq(g.mode, "play", "mode back to play")


func _choices() -> void:
	g.mode = "play"
	var res := {"v": 99, "done": false}
	var f := func():
		res.v = await ui.line({"name": "x", "text": "?", "choices": ["a", "b", "c"]})
		res.done = true
	f.call()
	await _wait(0.2)
	var d = ui.scr("dialogue")
	if not d.choosing:
		await _press("Space")   # completes the line → choices up
	t.ok(d.choosing, "choices shown")
	await _press("ArrowDown")
	await _press("Enter")
	await t.frames(3)
	t.ok(res.done and res.v == 1, "↓ then Enter picks the second choice (got %s)" % str(res.v))
	f = func():
		res.v = await ui.line({"name": "x", "text": "?", "choices": ["a", "b", "c"]})
		res.done = true
	res.done = false
	f.call()
	await _wait(0.2)
	if not d.choosing:
		await _press("Space")
	await _press("Digit3")
	await t.frames(3)
	t.ok(res.done and res.v == 2, "digit 3 picks the third choice")
	await t.frames(4)


func _rebind() -> void:
	var inp = ui.input
	inp.reset_keys()
	t.eq(inp.bindings("jump")[0], "Space", "jump starts on Space")
	var other: String = inp.rebind("jump", "KeyE")
	t.eq(other, "interact", "taking E from interact reports the swap")
	t.eq(inp.bindings("jump")[0], "KeyE", "jump now on E")
	t.eq(inp.bindings("interact")[0], "Space", "interact got jump's old key")
	t.eq(inp.key_label("jump"), "E", "key label follows the binding")
	t.eq(inp.rebind("jump", "KeyE"), "same", "rebinding to the same key changes nothing")
	var keys = ui.settings.get_value("keys", {})
	t.ok(keys is Dictionary and keys.get("jump") == "KeyE" and keys.get("interact") == "Space", "keys setting holds the changes")
	inp.reset_keys()
	t.eq(inp.bindings("interact")[0], "KeyE", "reset restores interact")
	t.eq(inp.bindings("jump")[0], "Space", "reset restores jump")


func _settings_capture() -> void:
	var host := Control.new()
	host.size = Vector2(900, 500)
	ui.root.add_child(host)
	var v = ui.scr("panels").embed_settings(host)
	await t.frames(2)
	var i: int = v.index_of("dodge")
	t.ok(i >= 0, "settings lists the key rows")
	v.set_sel(i, true)
	await _wait(0.45)    # (the click that ended a mouse capture is ignored for .4 s)
	ui.input.press("Enter")
	t.eq(ui.scr("panels").settings_input(), "capture", "Enter on a key row starts the capture (the caller skips its hotkeys)")
	t.ok(ui.scr("panels").settings_capturing, "capturing")
	await _wait(0.25)
	ui.input.press("KeyK")
	t.eq(ui.scr("panels").settings_input(), "capture", "capture swallows the key")
	t.ok(not ui.scr("panels").settings_capturing, "capture ended")
	t.eq(ui.input.bindings("dodge")[0], "KeyK", "dodge rebound to K from the form")
	# a slider follows ← →
	var vi: int = v.index_of("music")
	v.set_sel(vi, true)
	var before: float = ui.settings.get_value("music")
	ui.input.R = true
	v.keys()
	ui.input.R = false
	t.ok(absf(float(ui.settings.get_value("music")) - (before + 0.05)) < 0.001, "→ raises the music slider by one step")
	ui.input.reset_keys()
	ui.settings.set_value("music", before)
	host.queue_free()
	await t.frames(2)


func _sheet_and_confirm() -> void:
	var res := {"done": false}
	var f := func():
		await ui.open_sheet("controls")
		res.done = true
	f.call()
	await t.frames(3)
	t.ok(ui.is_open, "controls sheet open (modal)")
	await _press("Escape")
	await t.frames(2)
	t.ok(res.done and not ui.is_open, "Esc closes the sheet")
	var c := {"v": null}
	var fc := func(): c.v = await ui.confirm({"title": "a", "text": "b"})
	fc.call()
	await t.frames(2)
	await _press("Enter")
	await t.frames(2)
	t.eq(c.v, false, "the safe answer is preselected")
	fc.call()
	await t.frames(2)
	await _press("ArrowLeft")
	await _press("Enter")
	await t.frames(2)
	t.eq(c.v, true, "← then Enter says yes")
	await _wait(0.3)


func _menu() -> void:
	if ui.scr("menu") == null:
		t.ok(true, "menu screen absent (skipped)")
		return
	g.mode = "play"
	ui.open_menu("map")
	await t.frames(3)
	t.ok(ui.menu_open, "pause scroll opens on a tab")
	t.eq(g.mode, "menu", "menu mode pauses the world")
	ui.close_menu()
	await _wait(0.5)
	t.ok(not ui.menu_open, "pause scroll closes")
	t.eq(g.mode, "play", "mode back to play")


func _title() -> void:
	t.eq([{}, {"hour": 7.0}, {"hour": 12.0}, {"hour": 18.0}, {"hour": 23.0}, {"hour": 2.0}].map(Stills.pick),
		["dawn", "dawn", "day", "dusk", "night", "night"], "the title's picture goes by the hour of the stored journey")
	for row in Stills.DAY:
		t.ok(Stills.texture(row[1]) != null, "there is a picture for the %s" % row[1])
	g.mode = "boot"
	var res := {"v": ""}
	var f := func(): res.v = await ui.show_title({"has_save": false})
	f.call()
	await t.frames(3)
	t.ok(ui.scr("title").open and ui.is_open, "title screen up")
	t.eq(ui.scr("title").pic.texture, Stills.texture("dawn"), "with no journey stored: the valley at sunrise")
	t.eq(g.mode, "title", "mode title")
	await _press("Enter")       # first item without a save: new journey
	t.ok(ui.scr("title").busy, "the pick starts the fade out")
	await _wait(1.0)
	t.eq(res.v, "new", "Enter on the first item resolves 'new'")
	t.ok(not ui.scr("title").open, "title closed")
	g.mode = "play"
	ui.fade(0.0, 0.01)
