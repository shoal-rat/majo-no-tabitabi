extends Node
## UI gallery (dev only): `-- --ui-gallery=<scene>` opens one screen with sample data over a painted backdrop, so
## tools/shot.sh can capture it without the game. `--ui-gallery=list` prints the scenes.
## Batch (one off-screen run for many screens): `--ui-gallery=a,b,c --ui-shots=<prefix>` (or `--ui-gallery=all`) builds
## the UI fresh for each scene, waits its settle time, saves .tmp/shots/<prefix><scene>.png through the debug system's
## capture() and quits at the end:
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1920x1080 \
##     --ui-gallery=all --ui-shots=gd-1080-
## All player text comes from the locale keys the real callers use; sample numbers are made up.

const T = preload("res://ui/theme/mv_tok.gd")

const Stills := preload("res://ui/theme/mv_stills.gd")
const U_ = preload("res://ui/widgets/mv_ui.gd")

## which screen stages which gallery scene (it may implement gallery(scene); else the default below runs)
const OWNER := {"hud": "hud", "hud-boss": "hud", "hud-duel": "hud", "hud-struggle": "hud", "wheel": "wheel",
	"menu": "menu", "map": "menu", "map-region": "menu", "map-town": "menu", "map-late": "menu", "journal": "menu", "notes": "menu", "wilds": "menu", "spells": "menu", "items": "menu",
	"wardrobe": "menu", "settings": "menu", "foes": "foes", "reactions": "reactions", "learn": "ceremony",
	"ending": "ceremony", "credits": "ceremony", "shop": "shop", "title": "title", "title-day": "title", "title-dusk": "title", "title-night": "title", "loading": "loading",
	"controls": "panels", "sheet-settings": "panels", "rebind": "panels", "confirm": "panels", "coach": "coach"}

## seconds a scene needs to settle before its picture (entrance animations, typewriter, ceremonies)
const SETTLE := {"title": 1.6, "title-day": 1.6, "title-dusk": 1.6, "title-night": 1.6, "loading": 0.6, "toasts": 1.2, "place": 2.2, "foe-banner": 2.4, "learn": 1.8,
	"ending": 2.6, "credits": 3.0, "rebind": 1.4, "wheel": 1.0, "map": 1.6, "map-region": 2.2, "map-town": 2.2, "map-late": 2.2,
	"newspaper": 2.6, "calendar": 1.6, "calendar-long": 1.6}

var ui
var scene := ""
var _t := 0.0
var _step := 0
var _bd: CanvasLayer
var _bd_tex: TextureRect


func _scenes() -> Dictionary:
	return {
		"title": _title.bind(6.8), "title-day": _title.bind(12.0), "title-dusk": _title.bind(18.0), "title-night": _title.bind(23.0),
		"loading": _loading,
		"hud": _hud, "hud-boss": _hud_boss, "hud-duel": _hud_duel, "hud-struggle": _hud_struggle, "wheel": _wheel,
		"dialogue": _dialogue, "dialogue-right": _dialogue_right, "choices": _choices, "narration": _narration,
		"toasts": _toasts, "place": _place, "foe-banner": _foe_banner, "fade": _fade,
		"menu": _menu.bind(""), "map": _menu.bind("map"), "map-region": _menu.bind("map"), "map-town": _menu.bind("map"), "map-late": _menu.bind("map"),
		"journal": _menu.bind("journal"), "spells": _menu.bind("spells"),
		"items": _menu.bind("items"), "notes": _menu.bind("notes"), "wilds": _menu.bind("wilds"), "reactions": _none, "wardrobe": _menu.bind("wardrobe"), "settings": _menu.bind("settings"),
		"controls": _sheet.bind("controls"), "sheet-settings": _sheet.bind("settings"), "rebind": _rebind, "confirm": _confirm,
		"coach": _coach, "learn": _learn, "ending": _ending, "credits": _credits, "shop": _shop, "foes": _foes,
		"shop-empty": _shop, "pot": _pot, "knots": _knots, "board": _board.bind(false), "board-wrong": _board.bind(true), "calendar": _calendar.bind(9, 14), "calendar-long": _calendar.bind(164, 365), "newspaper": _newspaper,
	}


func start(u, name: String) -> void:
	ui = u
	var all := _scenes()
	if name == "list":
		print("[ui-gallery] ", " ".join(all.keys()))
		return
	var names: Array = all.keys() if name == "all" else Array(name.split(",", false))
	if G.params.has("ui-shots") or names.size() > 1:
		_batch.call_deferred(names, str(G.params.get("ui-shots", "gallery-")))
		return
	_open(name)


func _batch(names: Array, prefix: String) -> void:
	var dbg = G.sys("debug")
	await get_tree().process_frame
	for n in names:
		if not _scenes().has(n):
			push_warning("[ui-gallery] no scene %s" % n)
			continue
		ui.rebuild()
		await get_tree().process_frame
		_open(n)
		await _settle(float(SETTLE.get(n, 1.2)))
		if dbg and dbg.has_method("capture"):
			dbg.capture(prefix + n)
	print("[ui-gallery] batch done: %d scenes" % names.size())
	get_tree().quit()


func _open(name: String) -> void:
	scene = name
	var all := _scenes()
	if not all.has(name):
		push_warning("[ui-gallery] no scene %s (try --ui-gallery=list)" % name)
		return
	ui.model.sample = _sample()
	_backdrop(name in ["credits", "ending"], name.begins_with("title") or name == "loading")
	G.mode = "play"
	# a screen may stage its own sample: `func gallery(scene: String) -> bool` (true = handled)
	var owner = ui.scr(OWNER.get(name, ""))
	if owner and owner.has_method("gallery") and owner.gallery(name):
		return
	all[name].call()


func _process(dt: float) -> void:
	_t += dt


func _backdrop(dark: bool, hidden := false) -> void:
	if _bd == null:
		_bd = CanvasLayer.new()
		_bd.layer = -10
		add_child(_bd)
		_bd_tex = TextureRect.new()
		_bd_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_bd_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_bd_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_bd_tex.texture = Stills.texture()
		_bd.add_child(_bd_tex)
	_bd.visible = not hidden
	_bd_tex.modulate = Color(0.25, 0.27, 0.35) if dark else Color(0.82, 0.84, 0.9)


func _sample() -> Dictionary:
	return {
		"vitals": {"hp": 72.0, "max_hp": 120.0, "mana": 88.0, "max_mana": 140.0},
		"selected": "fire", "gauge": 0.62, "charge": 0.0, "veil": 0.18,
		"stamina": {"frac": 0.58, "show": true, "tired": false, "broom": false},
		"inventory": {"herb": 3, "crystal": 1, "letter": 1},
		"abilities": {"broom": true, "glide": true},
		"spells": [{"id": "fire", "level": 2}, {"id": "water", "level": 1}, {"id": "wind", "level": 1}, {"id": "ice", "level": 1},
			{"id": "thunder", "level": 1}, {"id": "earth", "level": 0}, {"id": "sun", "level": 1}, {"id": "moon", "level": 0}],
		"state": {"stamps": {"hometown": true, "forest": true, "bellcrown": true}, "playTime": 5025.0},
	}


## Let a scene settle before its capture. Off-screen runs keep drawing because systems/debug forces a draw while the
## parked window is occluded, and debug.capture() forces one more, so the image holds the current state.
func _settle(sec: float) -> void:
	await _wait(sec)
	await get_tree().process_frame     # deferred redraws flushed


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _done_typing() -> void:
	await _wait(0.05)
	var d = ui.scr("dialogue")
	if d and d.cur:
		d._complete()


# ---------------------------------------------------------------------------------------------------------------

func _title(hour: float) -> void:
	ui.show_title({"has_save": true, "save_info": {"place": G.t("world.place.forest"), "play_time": 5025.0, "hour": hour}})


func _loading() -> void:
	ui.show_loading(true)
	ui.boot_progress({"frac": 0.46, "text": G.t("core.boot.bytes", {"got": "38.4", "total": "83.0"}), "got": 38.4, "total": 83.0})


func _hud() -> void:
	ui.set_tracker({"title": G.t("world.place.forest"), "objective": G.t("world.sub.forest"), "progress": "2/5"})
	ui.prompt_action("interact", "ui.hud.broom")
	ui.toast(G.t("ui.hud.saved"))


func _hud_boss() -> void:
	ui.boss_bar({"name": G.t("combat.boss.oboroga"), "sub": G.t("combat.boss.sub.oboroga") if G.has_text("combat.boss.sub.oboroga") else "",
		"hp": 640.0, "max": 1000.0, "kind": "boss"})


func _hud_duel() -> void:
	ui.duel_bars({"enemy": {"name": G.t("story.name.fran"), "hp": 380.0, "max": 600.0, "element": "sun"}})


func _hud_struggle() -> void:
	ui.boss_bar({"name": G.t("combat.boss.oboroyo"), "hp": 720.0, "max": 1000.0, "kind": "boss"})
	ui.struggle({"value": 0.58})


func _wheel() -> void:
	var w = ui.scr("wheel")
	if w and w.has_method("open_wheel"):
		w.open_wheel()


func _line(key: String, i: int) -> Dictionary:
	var arr = G.raw(key)
	return arr[i] if arr is Array and i < arr.size() and arr[i] is Dictionary else {"who": "", "text": key}


func _say_entry(e: Dictionary, opts: Dictionary = {}) -> void:
	var who := str(e.get("who", ""))
	if who == "narrator":
		who = ""
	var o := opts.duplicate()
	if e.has("choices"):
		var ch := []
		for c in e.choices:
			ch.append(str(c.get("text", "")) if c is Dictionary else str(c))
		o["choices"] = ch
	ui.say(who, str(e.get("text", "")), o)
	_done_typing()


func _dialogue() -> void:
	_say_entry(_line("story.dlg.main.book", 1))


func _dialogue_right() -> void:
	_say_entry({"who": "fran", "text": _line("story.dlg.main.teach", 0).get("text", "")}, {"side": "right"})


func _choices() -> void:
	_say_entry(_line("story.dlg.main.honest", 1))


func _narration() -> void:
	_say_entry(_line("story.dlg.main.book", 0))


func _toasts() -> void:
	ui.toast(G.t("ui.hud.saved"))
	await _wait(0.15)
	ui.toast(G.t("world.place.forest"), {"icon": "map"})
	await _wait(0.15)
	ui.toast(G.t("core.element.fire"), {"icon": "fire", "color": T.el_color("fire")})


func _place() -> void:
	G.emit("country:enter", G.data("episodes", {}).COUNTRIES[1])


func _foe_banner() -> void:
	ui.banner(G.t("combat.boss.oboroga"), G.t("combat.boss.sub.oboroga") if G.has_text("combat.boss.sub.oboroga") else "", {"foe": true})


func _fade() -> void:
	ui.letterbox(true)
	ui.fade(0.55, 0.3)


func _menu(tab: String) -> void:
	ui.open_menu(tab)


func _sheet(kind: String) -> void:
	ui.open_sheet(kind)


func _rebind() -> void:
	ui.open_sheet("controls")
	await _wait(0.3)
	var p = ui.scr("panels")
	if p and p.has_method("gallery_rebind"):
		p.gallery_rebind()


func _confirm() -> void:
	ui.confirm({"title": G.t("ui.title.overwriteTitle") if G.has_text("ui.title.overwriteTitle") else "",
		"text": G.t("ui.title.overwriteText") if G.has_text("ui.title.overwriteText") else ""})


func _coach() -> void:
	var line := _line("story.dlg.main.teach", 0)
	ui.coach({"who": "fran", "line": str(line.get("text", "")), "task": G.t("ui.hud.struggleHint", {"key": ui.input.key_label("cast")}), "n": 1, "of": 3})


func _learn() -> void:
	ui.learn_spell({"id": "fire", "name": G.t("core.element.fire"), "element": "fire"})


func _ending() -> void:
	ui.show_ending({})


func _credits() -> void:
	var c = ui.scr("ceremony")
	if c and c.has_method("roll_credits"):
		c.roll_credits({"at": 0.42})


func _shop() -> void:
	ui.open_shop({"items": []})


func _foes() -> void:
	var f = ui.scr("foes")
	if f and f.has_method("gallery"):
		f.gallery()


func _none() -> void:
	pass


# ---- the pages of the fire, the counter and the story: opened with a stand-in for the system that owns them ----

class Larder:
	var data: Dictionary = G.data("brews", {})

	func larder() -> Array:
		var out := []
		var n := 0
		for id in ["dango", "grilled_fish", "apple", "berry", "carrot", "fish", "glowshroom", "herb", "mushroom", "pumpkin", "rice", "sunseed"]:
			if G.has_text("gameplay.item.%s.name" % id):
				n += 1
				out.append({"id": id, "n": 1 + n * 5 % 7, "icon": id if U_.MvArt.has_icon(id) else "items", "name": G.t("gameplay.item.%s.name" % id)})
		return out

	func knows(id: String) -> bool:
		return id in ["lamp", "warm"]

	func heard(id: String) -> bool:
		return id in ["lamp", "warm", "road"]


class Knots:
	var data: Dictionary = G.data("knots", {})
	var ids: Array = data.get("knots", {}).keys()
	var worn: Array = [ids[0], ids[3]]

	func has(id: String) -> bool:
		return ids.find(id) < 7

	func on(id: String) -> bool:
		return worn.has(id)

	func owned() -> int:
		return 7

	func tied() -> Array:
		return worn

	func loops() -> int:
		return 3

	func tint(id: String) -> Color:
		return Color(str(data.knots[id].tint))

	func tie(id: String) -> bool:
		worn.append(id)
		return true

	func untie(id: String) -> void:
		worn.erase(id)


class Clues:
	var slots: Array = G.data("story/ep3/boards", {}).get("e3_lure", {}).get("slots", [])
	var set_: Dictionary = {}

	func def(_board: String) -> Dictionary:
		return {"slots": slots}

	func cards() -> Array:
		return ["e3_wood", "e3_heads", "e3_farmer", "e3_girl"]

	func placed(_board: String) -> Dictionary:
		return set_

	func solved(_board: String) -> bool:
		return set_.size() >= slots.size()

	func place(_board: String, slot: String, card: String) -> bool:
		for s in slots:
			if s.id == slot and s.card == card:
				set_[slot] = card
				return true
		return false

	func doubt(_board: String, _slot: String) -> String:
		return ""


func _page(file: String) -> Control:
	var s = load("res://ui/screens/%s.gd" % file).new()
	ui.layers.host.add_child(s)
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.setup(ui)
	return s


func _pot() -> void:
	var P := load("res://ui/screens/pot.gd")
	P.open(ui, Larder.new(), Callable())
	P.up._put(6)
	P.up._put(5)


func _knots() -> void:
	var K := load("res://ui/screens/knots.gd")
	K.open(ui, Knots.new())
	K.up._go(5)


func _board(wrong: bool) -> void:
	var b := _page("board")
	b.show_board("e3_lure", Clues.new())
	b.put()
	b.cur_card = 2
	b.put()
	if wrong:
		b._flash["follow"] = 60.0        # the crossing-out, held for the picture


func _calendar(day: int, of: int) -> void:
	_page("calendar").show_card({"day": day, "of": of, "season": "spring" if of < 100 else "autumn", "text": "story.ep1.night.card"})


func _newspaper() -> void:
	ui.show_newspaper()
