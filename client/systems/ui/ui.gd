extends Node
## ui — the whole interface as Godot Controls in the grimoire look (web `src/ui/ui.js`; docs/systems/ui.md).
## Other systems call `G.sys("ui")`: toast / banner / prompt / say (awaitable) / show_title (awaitable) / open_menu …
## Every screen lives in ui/screens/; this file builds the layers, owns the modal stack, the menu mode, the hotkeys and
## the key input the screens read (mv_input.gd), and forwards the API.
##
## Units: the canvas is stretched from a 1280×720 reference (web design units `u`), so 1 unit = 1.5 px at 1080p,
## 2 px at 1440p and 3 px at 4K, with text rasterised at the window's resolution.

signal title_chosen(id: String)

const MvInput = preload("res://systems/ui/mv_input.gd")
const MvSettings = preload("res://systems/ui/mv_settings.gd")
const MvModel = preload("res://systems/ui/mv_model.gd")
const MvArt = preload("res://ui/theme/mv_art.gd")
const MvTheme = preload("res://ui/theme/mv_theme.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")

const SCREENS := {
	"stage": "res://ui/screens/stage.gd",
	"hud": "res://ui/screens/hud.gd",
	"foes": "res://ui/screens/foes.gd",
	"reactions": "res://ui/screens/reactions.gd",
	"coach": "res://ui/screens/coach.gd",
	"stamina": "res://ui/screens/stamina.gd",
	"goal": "res://ui/screens/goal.gd",
	"dialogue": "res://ui/screens/dialogue.gd",
	"wheel": "res://ui/screens/wheel.gd",
	"title": "res://ui/screens/title.gd",
	"menu": "res://ui/screens/menu.gd",
	"panels": "res://ui/screens/panels.gd",
	"shop": "res://ui/screens/shop.gd",
	"ceremony": "res://ui/screens/ceremony.gd",
	"loading": "res://ui/screens/loading.gd",
}

var touch: Control
var input: MvInput
var settings: MvSettings
var model: MvModel
## other systems assign these (web G.ui.providers): journal, map_markers, items, lore, spells, outfits — Callables
## returning the formats in docs/systems/ui.md; null = the screen reads the save state or shows its empty page.
var providers: Dictionary = {"journal": null, "map_markers": null, "items": null, "lore": null, "spells": null, "outfits": null}

var root: Control           # full-screen root under G.ui_root
var layers: Dictionary = {} # vig, hud, stage, dlg, wheel, host, fade
var screens: Dictionary = {}
var modals: Array = []      # top = last; each {node, update: Callable, relabel: Callable}
var _menu_depth := 0
var _prev_mode := ""
var _scale := 1.0
var real_time := 0.0        # seconds on the real clock (the UI keeps time while the world is paused)
var frame := 0
var _pad_hints := false


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000     # after the player and camera moved: pins and lock-on project this frame's view (web late())
	settings = MvSettings.new(G)
	model = MvModel.new(G)
	input = MvInput.new()
	input.settings = settings
	Input.joy_connection_changed.connect(_joy_changed)
	input.label_fn = func(k, a): return G.t(k, a)
	input.on_rebound = func(): G.emit("input:rebound", null); relabel()
	# a method Callable, not a lambda: a lambda kept in a static var is freed after the engine's teardown and aborts
	# the process on exit (libc++abi recursive_mutex lock failed, exit 134)
	U.tr_fn = G.t
	_stretch()
	input.ensure_actions()
	input.apply_bindings()
	_build()
	get_tree().root.size_changed.connect(_on_resize)
	_on_resize()
	G.on("country:enter", _on_country)
	G.on("save:done", func(_p): if G.mode == "play" and screens.has("stage"): screens.stage.saved())
	G.on("game:start", _journey_ready)
	G.on("boot:progress", func(p): boot_progress(p))
	if G.params.has("ui-gallery"):
		var gal = load("res://ui/gallery/gallery.gd").new()
		add_child(gal)
		gal.start(self, str(G.params["ui-gallery"]))


## Throw every screen away and build them fresh (the gallery's batch captures; a locale switch could use it too).
## Waiting say() / show_title() calls of the old screens never return.
func rebuild() -> void:
	_discard_modals()
	_menu_depth = 0
	if root:
		root.get_parent().remove_child(root)
		root.queue_free()
		root = null
	screens.clear()
	layers.clear()
	_build()
	_on_resize()
	_redraw_all(root)


## canvas_items stretch from the 1280×720 reference, expanding the short side (the web's --u rule)
## Off-screen capture runs (G `--offscreen --size=WxH`, tools/shot.sh) keep the debug harness's viewport mode, which
## renders at --size into a 1×1 window; the same unit scale then comes from content_scale_factor.
func _stretch() -> void:
	var w := get_tree().root
	if G.params.has("offscreen"):
		return     # the UI layer is scaled instead (_fit_offscreen)
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_size = T.REF


## the size in real pixels the UI is drawn at (the window, or the off-screen render size)
func _pixels() -> Vector2:
	var w := get_tree().root
	if G.params.has("offscreen"):
		return Vector2(w.content_scale_size)
	return Vector2(w.size)


## Off-screen: the viewport renders at --size with no stretch, so the UI layer carries the unit scale itself and the
## root is sized in units (the same layout the canvas_items stretch gives a real window of that size).
func _fit_offscreen() -> void:
	if not G.params.has("offscreen") or root == null:
		return
	var px := _pixels()
	var k := minf(px.x / T.REF.x, px.y / T.REF.y)
	var layer = root.get_parent()
	if layer is CanvasLayer:
		layer.scale = Vector2(k, k)
	root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.position = Vector2.ZERO
	root.size = px / k


func _on_resize() -> void:
	_fit_offscreen()
	if touch != null and OS.has_feature("android"):
		var safe := DisplayServer.get_display_safe_area()
		var full := DisplayServer.screen_get_size()
		if safe.has_area() and full == get_window().size and not G.params.has("offscreen"):
			var unit := minf(float(full.x) / T.REF.x, float(full.y) / T.REF.y)
			root.offset_left = safe.position.x / unit
			root.offset_right = (safe.end.x - full.x) / unit
			root.offset_top = safe.position.y / unit
			root.offset_bottom = (safe.end.y - full.y) / unit
	var s := _pixels()
	var k := maxf(0.6, minf(s.x / T.REF.x, s.y / T.REF.y))
	if absf(k - _scale) > 0.01:
		_scale = k
		MvArt.k = k
		MvArt.flush()
		if root:
			_redraw_all(root)


func _redraw_all(n: Node) -> void:
	if n is CanvasItem:
		n.queue_redraw()
	for c in n.get_children():
		_redraw_all(c)


func _build() -> void:
	root = Control.new()
	root.name = "MvUI"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = MvTheme.build()
	if G.ui_root:
		G.ui_root.add_child(root)
	else:
		add_child(root)
	for n in ["vig", "hud", "stage", "dlg", "wheel", "host", "fade"]:
		layers[n] = U.layer(root, n)
	if preload("res://systems/save/handheld.gd").enabled():
		touch = preload("res://ui/screens/touch.gd").new()
		layers.stage.add_child(touch)
		touch.setup(self)
	_add("stage", layers.stage)
	_add("hud", layers.hud)
	_add("foes", layers.hud)
	_add("reactions", layers.hud)
	_add("coach", layers.hud)
	_add("stamina", layers.hud)
	_add("goal", layers.hud)
	_add("dialogue", layers.dlg)
	_add("wheel", layers.wheel)
	_add("panels", layers.host)
	_add("title", layers.host)
	_add("menu", layers.host)
	_add("shop", layers.host)
	_add("ceremony", layers.host)
	_add("loading", layers.host)


func _add(name: String, parent: Control) -> void:
	var path: String = SCREENS[name]
	if not ResourceLoader.exists(path):
		return
	var s = load(path).new()
	s.name = name
	if s is Control:
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(s)
	screens[name] = s
	if s.has_method("setup"):
		s.setup(self)


func scr(name: String):
	return screens.get(name)


# ------------------------------------------------------------------------------------------------------------------
# frame

func _joy_changed(device: int, connected: bool) -> void:
	input.connection_changed(device, connected)
	if not connected and screens.has("wheel") and not input.action_held("wheel") and not screens.wheel.hold:
		screens.wheel.close_wheel(false)


func _notification(what: int) -> void:
	if input and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		input.release_all()
		if screens.has("wheel"):
			screens.wheel.close_wheel(false)
	if not is_instance_valid(touch) or not is_inside_tree():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		touch.back()
	elif OS.has_feature("android") and (what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT):
		touch.suspend()


func _trackpad(e: InputEventGesture) -> bool:
	var play_input = G.sys("input")
	if not play_input or not play_input.trackpad.enabled:
		return false
	input.using_pad = false
	var now := Time.get_ticks_msec()
	if G.mode == "play" and modals.is_empty():
		play_input.trackpad_play(e, now)
		return true
	var menu = screens.get("menu")
	if menu and menu.is_open and top_modal() == menu.modal and menu.trackpad_input(e, play_input.trackpad, now):
		return true
	# A fling on a list must not turn into a spell change after closing it.
	play_input.trackpad.block(now)
	if e is InputEventPanGesture and e.delta.is_finite():
		return _scroll_list(get_viewport().gui_get_hovered_control(), e.position, e.delta.y * play_input.trackpad.POINTS)
	return false


## A keycap or slider can stop GUI propagation before its list gets the pan.
## Find only the hovered control's nearest scrollable parent.
func _scroll_list(from: Control, at: Vector2, delta: float) -> bool:
	var node := from
	while node:
		if node is ScrollContainer and node.get_v_scroll_bar().visible:
			var local := node.get_global_transform_with_canvas().affine_inverse() * at
			if not Rect2(Vector2.ZERO, node.size).has_point(local):
				return false
			node.scroll_vertical += roundi(delta)
			return true
		node = node.get_parent_control()
	return false


func _input(e: InputEvent) -> void:
	if e is InputEventGesture and _trackpad(e):
		get_viewport().set_input_as_handled()
		return
	if touch != null and (e is InputEventScreenTouch or e is InputEventScreenDrag):
		touch.feed(e)
		get_viewport().set_input_as_handled()
		return
	input.feed(e)


const UPDATE_ORDER := ["wheel", "dialogue", "hud", "foes", "reactions", "coach", "stamina", "goal", "stage", "loading"]


func _process(sdt: float) -> void:
	# the UI runs on real time: world slow-mo (the wheel's .12 time scale) must not slow menus, toasts or the HUD
	var dt := sdt / maxf(Engine.time_scale, 0.0001)
	real_time += dt
	frame += 1
	input.tick(dt)
	if _pad_hints != input.using_pad:
		_pad_hints = input.using_pad
		var play_input = G.sys("input")
		if play_input and play_input.has_method("set_pad_hints"):
			play_input.set_pad_hints(MvInput.PAD_LABEL if _pad_hints else {})
		# Refresh keycaps without rebuilding pages or resetting selection.
		for screen in screens.values():
			if screen.has_method("input_changed"):
				screen.input_changed()
	var top = top_modal()
	if top:
		if top.has("update") and top.update.is_valid():
			top.update.call(dt)
	else:
		_hotkeys()
		# web map.js: the map base paints in idle time while playing, so the pause scroll opens on a finished map
		if G.mode == "play" and screens.has("menu"):
			screens.menu.idle_paint(9.0)
	for n in UPDATE_ORDER:
		var s = screens.get(n)
		if s and s.has_method("update"):
			s.update(dt)
	input.end_frame()
	if touch != null:
		touch.update(dt)


func _hotkeys() -> void:
	var mode: String = G.mode
	if mode != "play" and mode != "talk":
		return
	var wh = screens.get("wheel")
	if wh and wh.get("open"):
		return
	var tab = null
	if input.action_pressed("pause"):
		tab = ""
	elif input.action_pressed("map"):
		tab = "map"
	elif input.action_pressed("journal"):
		tab = "journal"
	elif input.action_pressed("spellbook"):
		tab = "spells"
	if tab == null:
		return
	if mode == "talk" and tab != "":   # in a conversation only Esc opens the scroll
		return
	open_menu(tab)
	input.eat()


# ------------------------------------------------------------------------------------------------------------------
# modal stack and menu mode (web dom.js)

func _exit_tree() -> void:
	_discard_modals()


## Rebuilding or quitting bypasses the normal close functions. Break the callback
## cycles without firing any abandoned dialog's confirm or cancel action.
func _discard_modals() -> void:
	for m in modals:
		m.clear()
	modals.clear()


func push_modal(m: Dictionary) -> void:
	modals.append(m)


func pop_modal(m: Dictionary) -> void:
	modals.erase(m)


func top_modal():
	return modals.back() if modals.size() else null


## Pause the world and free the pointer while any full-screen layer is open.
func enter_menu_mode() -> void:
	_menu_depth += 1
	if _menu_depth > 1:
		return
	_prev_mode = G.mode
	if G.mode != "title" and G.mode != "ending" and G.mode != "boot":
		G.mode = "menu"
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func leave_menu_mode() -> void:
	if _menu_depth == 0:
		return
	_menu_depth -= 1
	if _menu_depth > 0:
		return
	if G.mode == "menu":
		G.mode = _prev_mode if _prev_mode != "" and _prev_mode != "menu" else "play"
	# Web pointer lock requires a fresh canvas gesture. Input captures the next click.
	if G.mode == "play" and G.has_sys("player"):
		var play_input = G.sys("input")
		if play_input:
			play_input.capture_pointer()


func relabel() -> void:
	if root == null:
		return
	U.relabel(root)
	for s in screens.values():
		if s.has_method("relabel"):
			s.relabel()
	for m in modals:
		if m.has("relabel") and m.relabel.is_valid():
			m.relabel.call()


func _journey_ready(_event) -> void:
	if screens.has("title"):
		screens.title.journey_ready()
	if screens.has("stage") and screens.stage.fade_alpha > 0.0:
		fade(0.0, 1.2)


## A country she has come to for the first time (systems/travel_notes): its name, the episode over it, its stamp beside it.
func _on_country(c: Dictionary) -> void:
	var ep := ""
	for e: Dictionary in G.data("episodes", {}).get("EPISODES", []):
		if e.id == c.episode:
			ep = G.t(e.title)
	banner(G.t(c.name), G.t(c.sub) if c.get("sub") else "", {"country": c, "episode": ep})


# ------------------------------------------------------------------------------------------------------------------
# public API (docs/systems/ui.md). Web names in brackets.

## [toast] A parchment slip on the left edge. opts: {icon, color, dur = 3}.
func toast(text: String, opts: Dictionary = {}) -> void:
	if screens.has("stage"):
		screens.stage.toast(text, opts)


## [banner] The place-name card; opts.foe = the foe banner ({foe: true, epithet}); opts.seal / episode / country (its row in
## data/gen/episodes.json).
## banner("") takes it down.
func banner(title: String, sub: String = "", opts: Dictionary = {}) -> void:
	if screens.has("stage"):
		screens.stage.banner(title, sub, opts)


## [prompt] The interact pill: "E  调查" (key, two spaces, verb) or a plain text; "" hides it.
func prompt(text: String = "") -> void:
	if screens.has("hud"):
		screens.hud.prompt(text)


## [prompt with a live key] action name + verb key: prompt_action("interact", "ui.verb.talk") shows the bound key.
func prompt_action(action: String, verb_key: String, args: Dictionary = {}) -> void:
	prompt("%s  %s" % [input.key_label(action), G.t(verb_key, args)])


## [setTracker] {title, objective, progress: "a/b" | 0..1 | {n, max}} or {} to hide.
func set_tracker(d: Dictionary = {}) -> void:
	if screens.has("hud"):
		screens.hud.set_tracker(d)


## [setMarkers] [{id, pos: Vector3, kind, label, icon, color, range, track, lift}], per layer ("main", "race" …).
func set_markers(list: Array, layer: String = "main") -> void:
	if screens.has("hud"):
		screens.hud.set_markers(list, layer)


## [bossBar] {name, sub, hp, max, kind: boss|duel|shade, color|element} or {} to hide.
func boss_bar(d: Dictionary = {}) -> void:
	if screens.has("hud"):
		screens.hud.boss_bar(d)


## [duelBars] the rival's bar (kind duel).
func duel_bars(d: Dictionary = {}) -> void:
	if d.is_empty():
		boss_bar({})
		return
	var o: Dictionary = d.get("enemy", d.get("foe", d)).duplicate()
	o["kind"] = "duel"
	boss_bar(o)


## [struggle] the 对波 bar: {value: 0..1 (her share)} or {} to hide.
func struggle(d: Dictionary = {}) -> void:
	if screens.has("hud"):
		screens.hud.struggle(d)


## [fade] Fade the picture to alpha (1 = covered) over dur seconds. Awaitable.
func fade(alpha: float, dur: float = 0.5, color = null) -> void:
	if is_instance_valid(screens.get("stage")):
		await screens.stage.fade(alpha, dur, color)


## [dip] Dark while she is carried back to firm ground (0.35 s in, 0.6 s out). Leaves the story's fades alone.
func dip(on: bool) -> void:
	if is_instance_valid(screens.get("stage")):
		screens.stage.dip(on)


func letterbox(on: bool) -> void:
	if screens.has("stage"):
		screens.stage.letterbox(on)


## [hurt] a red flash at the edges (0..1)
func hurt(k: float = 0.6) -> void:
	if screens.has("stage"):
		screens.stage.hurt(k)


func saved() -> void:
	if screens.has("stage"):
		screens.stage.saved()


## [coach] {who, line, task, n, of, dur} | {done: true} | {} to hide.
func coach(o: Dictionary = {}, channel: StringName = &"") -> void:
	if screens.has("coach"):
		screens.coach.set_card(o, channel)


## [say] One line in the dialogue box. Awaitable: returns the chosen index, or -1 for a plain line.
##   say("fran", "story.lines.x", {choices: [...keys or texts], side: "right", args: {...}})
##   who: a speaker id (name from `story.name.<who>`, portrait ui_portrait_<who>), "" = narration.
func say(who: String, text_key: String, opts: Dictionary = {}) -> int:
	var o := opts.duplicate()
	o["who"] = who
	o["text"] = G.t(text_key, opts.get("args", {})) if G.has_text(text_key) else text_key
	if not o.has("name"):
		o["name"] = speaker_name(who)
	if not o.has("portrait"):
		o["portrait"] = portrait_of(who) if who != "" else ""
	var ch = o.get("choices", [])
	if ch is Array and ch.size():
		var out := []
		for c in ch:
			out.append(G.t(c) if c is String and G.has_text(c) else str(c))
		o["choices"] = out
	return await line(o)


## [say] with the web's option bag: {name, text, portrait (path | "" | glyph), choices: [texts], side}.
func line(o: Dictionary) -> int:
	if not screens.has("dialogue"):
		return -1
	return await screens.dialogue.say(o)


## Drop the dialogue box at once (scene change); a waiting say() returns -1.
func cancel_dialogue() -> void:
	if screens.has("dialogue"):
		screens.dialogue.cancel()


func speaker_name(who: String) -> String:
	if who == "":
		return ""
	for k in ["story.name." + who, "story.names." + who, "story.who." + who]:
		if G.has_text(k):
			return G.t(k)
	return who


## [portraitOf] the painted portrait of a story speaker (res path) or "". Elaina's follows her outfit.
func portrait_of(who: String) -> String:
	if who == "":
		return ""
	var ids := [who]
	if who == "elaina":
		var outfit := str(model.prop(G.sys("player"), ["outfit"], ""))
		ids = ["elaina_" + outfit, "elaina_elaina"] if outfit != "" else ["elaina_elaina"]
	for id in ids:
		var p := "res://assets/web/textures/ui/ui_portrait_%s.webp" % id
		if ResourceLoader.exists(p) or FileAccess.file_exists(p):
			return p
	# client speakers: each chapter ships its own (assets/story/<dir>/ui_portrait_<id>.webp, or .png)
	if DirAccess.dir_exists_absolute("res://assets/story"):
		for dir in DirAccess.get_directories_at("res://assets/story"):
			for ext in ["webp", "png"]:
				var q := "res://assets/story/%s/ui_portrait_%s.%s" % [dir, who, ext]
				if ResourceLoader.exists(q) or FileAccess.file_exists(q):
					return q
	return ""


## [showTitle] The title screen. Awaitable: "new" | "continue". opts: {has_save, save_info: {place, play_time}, ready: Signal}.
func show_title(opts: Dictionary = {}) -> String:
	if not screens.has("title"):
		return "new"
	return await screens.title.show_title(opts)


## [openMenu] the pause scroll on a tab: map | journal | spells | items | wardrobe | settings.
func open_menu(tab: String = "") -> void:
	if screens.has("menu"):
		screens.menu.open(tab)


func close_menu() -> void:
	if screens.has("menu"):
		screens.menu.close()


## [openShop] {title, items: [{id, name, desc, price, icon, owned, max}], currency: Callable, on_buy: Callable(id) -> bool}
func open_shop(o: Dictionary) -> void:
	if screens.has("shop"):
		await screens.shop.open_shop(o)


## [learnSpell] {id, name, desc, element, icon}. Awaitable, queued.
func learn_spell(o: Dictionary) -> void:
	if screens.has("ceremony"):
		await screens.ceremony.learn_spell(o)


## [showEnding] {lines | text, title, stats, credits, vertical}. Awaitable; leaves G.mode = "ending".
func show_ending(d: Dictionary = {}) -> void:
	if screens.has("ceremony"):
		await screens.ceremony.show_ending(d)


## [rollCredits] {at, hold}: the credits roll on its own (the ending runs it itself). Awaitable.
func roll_credits(o: Dictionary = {}) -> void:
	if screens.has("ceremony"):
		await screens.ceremony.roll_credits(o)


## [showNewspaper] The 魔法统合协会 monthly paper over the paused world (episode three; ui/screens/newspaper.gd, built on
## first use). Awaitable: returns when the reader puts it down.
func show_newspaper() -> void:
	if not screens.has("newspaper") and layers.has("host") and ResourceLoader.exists("res://ui/screens/newspaper.gd"):
		var s = load("res://ui/screens/newspaper.gd").new()
		s.name = "newspaper"
		s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layers.host.add_child(s)
		screens["newspaper"] = s
		s.setup(self)
	if screens.has("newspaper"):
		await screens.newspaper.show_paper()


## The loading / boot screen: boot_progress({frac, text, got, total}) — bytes in MB fill core.boot.bytes.
func boot_progress(p) -> void:
	if screens.has("loading"):
		screens.loading.progress(p)
	if screens.has("title"):
		screens.title.progress(p)


func show_loading(on: bool = true) -> void:
	if screens.has("loading"):
		screens.loading.set_on(on)


## The settings / controls sheets on their own (the title uses them).
func open_sheet(kind: String) -> void:
	if screens.has("panels"):
		await screens.panels.open_sheet(kind)


## A small confirm slip. Awaitable: true / false.
func confirm(o: Dictionary) -> bool:
	if not screens.has("panels"):
		return false
	return await screens.panels.confirm_box(o)


var is_open: bool:
	get: return modals.size() > 0
var card_on: bool:             # a place's or a foe's name is on the screen
	get: return screens.has("stage") and (screens.stage.ban.visible or screens.stage.foe.visible)
var talking: bool:
	get: return screens.has("dialogue") and screens.dialogue.active
var menu_open: bool:
	get: return screens.has("menu") and screens.menu.is_open
var wheel_open: bool:
	get: return screens.has("wheel") and screens.wheel.open
var ceremony_active: bool:     # a spell is being learned on screen (web G.ui.ceremonyActive)
	get: return screens.has("ceremony") and screens.ceremony.ceremony_active > 0
