extends Control
## Native, multi-pointer input. Every finger has exactly one owner until up/cancel.
## Gameplay sends named actions to the existing fixed-tick input source. A modal
## instead gets one local pointer, so pressing a menu never fires a spell.
## They look like rounds of paper with a sign in ink, thin enough to see the picture through until they are pressed.

const Art = preload("res://ui/theme/mv_art.gd")
const Fonts = preload("res://ui/theme/mv_fonts.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const INK := T.INK
const PAPER := Color("#fbf3e0")
const OCHRE := Color("#e2a23a")
const RED := Color("#c23630")
const STICK := 76.0
const HOLD_WHEEL := 0.26
const HOLD_SKIP := 0.75
const Split := preload("res://systems/input/split.gd")
# Distance from right/bottom edges, radius, glyph. Modes sharing a site
# (jump / climb, dodge / sink, craft / battle) never overlap. The thread and
# the time light carry the birds and the pillar of light as a second art:
# hold the button, as with the keys; a small medal on the rim shows it.
const KEYS := {
	"attack": [114, 109, 61, "star"],
	"cast": [253, 90, 52, "charm"],
	"jump": [218, 213, 46, "up"],
	"dodge": [88, 251, 42, "dodge"],
	"descend": [88, 251, 42, "down"],
	"swap": [340, 199, 38, "spells"],
	"guard": [375, 80, 40, "guard"],
	"broom": [87, 365, 40, "broom"],
	"sprint": [208, 326, 37, "run"],
	"lock": [453, 182, 33, "eye"],
	"heal": [484, 74, 34, "dango"],
	"interact": [346, 312, 43, "check"],
	"summon": [587, 74, 35, "shikigami"],
	"ultimate": [559, 180, 38, "kinkan"],
	"thread": [587, 74, 35, "thread"],
	"rewind": [559, 180, 38, "rewind"],
	"craftTurn": [559, 180, 34, "arrow"],
	"craftTilt": [659, 180, 34, "pin"],
	"craftNear": [659, 281, 34, "down"],
	"craftFar": [559, 281, 34, "up"],
	"menu": [61, -59, 32, "pause"],
	"map": [61, -148, 32, "map"],
	"skip": [163, -62, 42, "resume"],
}
const LOOK_ACTIONS := ["look", "attack", "cast"]
const CRAFT := ["craftTurn", "craftTilt", "craftNear", "craftFar"]

var ui
var inp
var fingers := {}
var buttons := {}           # visible id -> centre
# Left and right limits for the bottom caption and for the interact prompt,
# updated only when thumb controls change. In the same canvas units as the HUD.
var caption_band := Vector2.ZERO
var prompt_band := Vector2.ZERO
var owners := {}            # id -> pointer index
var captions := {}
var _stick_origin := Vector2.ZERO
var _stick_value := Vector2.ZERO
var _scale := 1.0
var _opacity := 0.8
var _sens := 1.0
var _jump_until := 0.0
var _sprint := false
var _clock := 0.0
var _riding := false
var _cool := 0.0
var _charge := 0.0
var _gauge := 0.0
var _bread := 0
var _food := "dango"        # the picture of the next bite
var _element := ""
var _tint := T.INK2
var _verb := ""
var _mask := -1
var _skip := 0.0
var _hold := 0.0            # 0..1: a finger resting on a shared button is calling its second art
var _birds := 0             # 1 out, 2 resting, 4 known
var _mouse := -1
var _pinch := -1
var _mouse_at := Vector2.ZERO
var _other_at := Vector2.ZERO
var _pinching := false
var _modal := false
var _layout_dirty := true


func setup(owner_ui) -> void:
	ui = owner_ui
	inp = G.sys("input")
	name = "ThumbControls"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for id in KEYS:
		captions[id] = G.t("ui.touch.btn." + id)
	_settings()
	G.on("settings:changed", _settings)
	G.mode_changed.connect(_reset_mode)
	resized.connect(_resize)


func _settings(_all = null) -> void:
	_scale = clampf(float(ui.settings.get_value("touchSize", 1.0)), 0.8, 1.15)
	_opacity = clampf(float(ui.settings.get_value("touchAlpha", 0.8)), 0.35, 1.0)
	_sens = clampf(float(ui.settings.get_value("touchSens", 1.0)), 0.3, 3.0)
	_sens *= 1.52 / maxf(0.2, float(ui.settings.get_value("sens", 1.0)))
	_resize()


func _resize() -> void:
	_layout_dirty = true
	if not fingers.is_empty():
		release_all()


func _reset_mode(_mode: String) -> void:
	release_all()
	_mask = -1


func _exit_tree() -> void:
	G.off("settings:changed", _settings)
	if is_instance_valid(inp):
		release_all()


func release_all() -> void:
	if owners.has("cast") and G.has_sys("spells") and is_instance_valid(G.sys("spells")):
		G.sys("spells").cancel_charge()
	for id in owners:
		inp.cancel_touch(id)
	for id in ["jump", "sprint"]:
		inp.cancel_touch(id)
	inp.sim_move(0.0, 0.0)
	inp.take_look()
	_jump_until = 0.0
	_sprint = false
	_skip = 0.0
	_stick_value = Vector2.ZERO
	fingers.clear()
	owners.clear()
	if ui and ui.screens.has("wheel") and is_instance_valid(ui.screens.wheel) and ui.screens.wheel.open:
		ui.screens.wheel.close_wheel(false)
	queue_redraw()


func back() -> void:
	if ui.wheel_open:
		release_all()
	elif not ui.modals.is_empty():
		ui.input.press("Escape")
	elif G.mode in ["play", "talk"]:
		ui.open_menu()


func suspend() -> void:
	release_all()
	if _mouse >= 0:
		_pointer(_mouse_at, false, true)
	_mouse = -1
	_pinch = -1
	_pinching = false
	if G.mode == "play" and ui.modals.is_empty():
		ui.open_menu()


func _allow(id: String, known: int, held: bool, fight: bool) -> bool:
	var p = G.sys("player")
	var craft = G.sys("craft")
	match id:
		"attack", "jump", "sprint", "menu", "map": return true
		"dodge": return not _riding
		"descend": return _riding
		"heal": return not _riding and _bread > 0
		"cast": return known > 0 or held
		"swap": return known > 1
		"interact": return _verb != ""
		"broom": return _riding or (p and p.ability("broom"))
		"guard": return ui.model.ability("guard") or held
		"lock": return fight
		"thread": return not _riding and craft and craft.knows("thread")
		"rewind": return not _riding and not held and craft and craft.knows("rewind")
		"summon": return ui.model.ability("shikigami") and not held and (_riding or not craft.knows("thread"))
		"ultimate": return ui.model.ability("kinkan") and not held and (_riding or not craft.knows("rewind"))
	return held and id in CRAFT


func _skippable() -> bool:
	var s = G.sys("story")
	return s != null and ((s.finale != null and s.finale.active) or (s.dialogue != null and s.dialogue.cur != null and s.dialogue.cur.opts.get("skippable", false)))


func update(dt: float) -> void:
	_clock += dt
	var modal: bool = not ui.modals.is_empty()
	if modal and not _modal:
		release_all()
	_modal = modal
	if _jump_until > 0.0 and _clock >= _jump_until:
		_jump_until = 0.0
		inp.sim_up("jump")
	if owners.has("swap") and not ui.wheel_open:
		var r: Dictionary = fingers[owners.swap]
		if _clock - r.time >= HOLD_WHEEL:
			_wheel(r.pos - r.start)
	if owners.has("skip"):
		_skip = minf(1.0, (_clock - float(fingers[owners.skip].time)) / HOLD_SKIP)
		queue_redraw()
		if _skip >= 1.0 and _skippable():
			var s = G.sys("story")
			if s.finale != null and s.finale.active:
				ui.input.press("Enter")
			else:
				s.dialogue.skip()
			release_all()
	_hold = 0.0
	for tap: String in Split.PAIRS:
		if owners.has(tap) and fingers[owners[tap]].get("wait", false):
			var f: Dictionary = fingers[owners[tap]]
			_hold = minf(1.0, (_clock - float(f.time)) / Split.TIME)
			queue_redraw()
			if _hold >= 1.0:
				f.wait = false
				inp.sim_tap(Split.PAIRS[tap])
	visible = not modal and not ui.wheel_open and G.mode in ["play", "talk", "cutscene"]
	if not visible:
		return
	var play: bool = G.mode == "play"
	var known := 0
	var held := false
	var fight := false
	if play:
		var hud = ui.screens.hud
		var p = G.sys("player")
		_riding = p != null and p.on_broom
		var craft = G.sys("craft")
		held = craft != null and is_instance_valid(craft.holding)
		fight = ui.model.in_combat()
		var selected: String = ui.model.selected_id()
		var cd := 0.0
		for slot in hud.dial.slots:
			if slot.level > 0:
				known += 1
				if slot.id == selected:
					cd = ui.model.cooldown_left(slot)
					_tint = T.EL_WASH.get(slot.id, T.INK2)
		var charge: float = ui.model.charge()
		var gauge: float = ui.model.gauge()
		var bite: Dictionary = ui.model.food()
		var bread: int = bite.n
		var verb: String = hud.pr_tx.text if hud.pr_on else ""
		var bd: Dictionary = ui.model.birds()
		var birds := (1 if bd.out > 0.0 else 0) + (2 if bd.wait > 0.0 else 0) + (4 if bd.known else 0)
		if selected != _element or cd != _cool or charge != _charge or gauge != _gauge or bread != _bread or bite.icon != _food or verb != _verb or birds != _birds:
			_birds = birds
			_element = selected
			_cool = cd
			_charge = charge
			_gauge = gauge
			_bread = bread
			_food = bite.icon
			_verb = verb
			queue_redraw()
	var mask := 0
	var bit := 1
	var skip := not play and _skippable()
	for id in KEYS:
		if (_allow(id, known, held, fight) if play else ((id == "menu" and G.mode == "talk") or (id == "skip" and skip))):
			mask |= bit
		bit <<= 1
	if mask == _mask and not _layout_dirty:
		return
	_layout_dirty = false
	_mask = mask
	buttons.clear()
	bit = 1
	for id in KEYS:
		if mask & bit:
			var site: Array = KEYS[id]
			var k := _scale if site[1] > 0 else 1.0
			buttons[id] = Vector2(size.x - site[0] * k, size.y - site[1] * k if site[1] > 0 else -site[1])
		elif owners.has(id):
			_finish(owners[id], true)
		bit <<= 1
	caption_band = _band(176.0, 0.0)
	prompt_band = _band(192.0, 142.0)
	queue_redraw()


## What the stick and the thumb buttons leave free, left to right, of the strip from `top` to `low` above the bottom edge.
func _band(top: float, low: float) -> Vector2:
	var b := Vector2(156.0 + STICK * _scale + 24.0, size.x - 26.0)
	for id in buttons:
		var r := _radius(id)
		var p: Vector2 = buttons[id]
		if p.y + r >= size.y - top and p.y - r <= size.y - low:
			b.y = minf(b.y, p.x - r - 18.0)
	return b


func _radius(id: String) -> float:
	var site: Array = KEYS[id]
	return float(site[2]) * (_scale if site[1] > 0 else 1.0)


func _hit(at: Vector2) -> String:
	for id in buttons:
		if at.distance_to(buttons[id]) <= _radius(id) + 9.0:
			return id
	return ""


func feed(e: InputEvent) -> void:
	var index: int = e.index
	var at: Vector2 = get_global_transform_with_canvas().affine_inverse() * e.position
	var drag := e is InputEventScreenDrag
	if index == _mouse or index == _pinch:
		_menu_event(e)
		return
	if not drag and e.pressed:
		if not ui.modals.is_empty() or G.mode in ["boot", "title", "menu", "ending"]:
			_menu_event(e)
			return
		var id := "wheel" if ui.wheel_open else _hit(at)
		# A tap on the objective opens the journal. Keep drags available for the camera.
		if id == "" and G.mode == "play" and ui.screens.hud.tr_rect.has_point(at):
			id = "journal"
		if id == "wheel" and at.distance_to(size * 0.5) > 254.0:
			ui.screens.wheel.close_wheel(false)
			return
		if id == "" and G.mode != "play":
			var dlg = ui.screens.dialogue
			if dlg.cur != null:
				if dlg.cur.done and not dlg.cur.choices.is_empty():
					_menu_event(e)
				else:
					ui.input.press("Enter")
			return
		if id == "":
			id = "move" if at.x < size.x * 0.5 else "look"
		if owners.has(id) or fingers.has(index):
			return
		fingers[index] = {"id": id, "index": index, "start": at, "pos": at, "time": _clock}
		owners[id] = index
		_begin(id, at)
	elif fingers.has(index):
		var f: Dictionary = fingers[index]
		var delta: Vector2 = at - f.pos
		f.pos = at
		if drag:
			_drag(f, at - f.start, delta)
		else:
			_finish(index, e.canceled)
	queue_redraw()


func _begin(id: String, at: Vector2) -> void:
	match id:
		"menu", "map":
			release_all()
			ui.open_menu("map" if id == "map" else "")
		"move":
			_stick_origin = at
			_stick_value = Vector2.ZERO
		"sprint":
			_sprint = not _sprint
			if inp.sprint_mode == "toggle":
				inp.sim_tap("sprint")
			elif _sprint:
				inp.sim_down("sprint")
			else:
				inp.sim_up("sprint")
		"look", "swap", "skip", "journal": pass
		"wheel": ui.screens.wheel.touch_point(at - size * 0.5)
		_:
			if id == "jump":
				_jump_until = 0.0
			if Split.PAIRS.has(id) and inp.split.shared(id):
				fingers[owners[id]].wait = true
				return
			inp.sim_down(id)


func _drag(f: Dictionary, displacement: Vector2, delta: Vector2) -> void:
	var id: String = f.id
	if id == "journal" and displacement.length() > 14.0:
		owners.erase("journal")
		if not owners.has("look"):
			id = "look"
			f.id = id
			owners.look = f.index
		else:
			f.id = "ignore"
	if id == "wheel":
		ui.screens.wheel.touch_point(f.pos - size * 0.5)
	elif id == "swap" and (ui.wheel_open or displacement.length() >= 44.0):
		_wheel(displacement)
	elif id == "move":
		var radius := STICK * _scale
		_stick_value = (displacement / radius).limit_length(1.0)
		var len := _stick_value.length()
		var strength := maxf(0.0, (len - 0.09) / 0.91)
		var v := _stick_value.normalized() * strength
		inp.sim_move(v.x, -v.y)
	elif id in LOOK_ACTIONS and not ui.wheel_open:
		inp.sim_look(delta.x * _sens, delta.y * _sens)
		var coach = G.sys("onboarding")
		if coach:
			coach.touch_look(delta)


func _wheel(v: Vector2) -> void:
	if not ui.wheel_open:
		ui.screens.wheel.open_wheel(true)
	ui.screens.wheel.touch_point(v)


func _finish(index: int, cancelled: bool) -> void:
	var f: Dictionary = fingers[index]
	var id: String = f.id
	owners.erase(id)
	fingers.erase(index)
	match id:
		"move":
			_stick_value = Vector2.ZERO
			inp.sim_move(0.0, 0.0)
		"look", "sprint", "ignore": pass
		"journal":
			if not cancelled and _clock - f.time < 0.5 and f.start.distance_to(f.pos) <= 14.0 and ui.screens.hud.tr_rect.has_point(f.pos):
				release_all()
				ui.open_menu("journal")
		"skip": _skip = 0.0
		"wheel":
			ui.screens.wheel.touch_point(f.pos - size * 0.5)
			ui.screens.wheel.close_wheel(not cancelled)
		"swap":
			if ui.wheel_open:
				if cancelled or f.pos.distance_to(f.start) >= 34.0:
					ui.screens.wheel.close_wheel(not cancelled)
			elif not cancelled:
				G.sys("spells").cycle(1)
		_:
			if f.has("wait"):
				if f.wait and not cancelled:
					inp.sim_tap(id)
			elif cancelled:
				inp.cancel_touch(id)
				if id == "cast" and G.has_sys("spells"):
					G.sys("spells").cancel_charge()
			elif id == "jump" and not _riding and _clock - f.time < 0.18:
				_jump_until = f.time + 0.18
			else:
				inp.sim_up(id)
	queue_redraw()


## Only the first contact is a UI pointer. Two contacts on the chart zoom
## around their midpoint and cancel the pending tap-to-pin.
func _menu_event(e: InputEvent) -> void:
	var at: Vector2 = e.position
	if e is InputEventScreenTouch:
		if e.pressed:
			if _mouse == -1:
				_mouse = e.index
				_mouse_at = at
				_motion(at, Vector2.ZERO, false)
				_pointer(at, true)
			elif _pinch < 0 and ui.screens.menu.is_open and ui.screens.menu.tab == "map":
				_pinch = e.index
				_other_at = at
				_pinching = true
				_pointer(_mouse_at, false, true)
		elif e.index == _pinch:
			_pinch = -1
		elif e.index == _mouse:
			_mouse = -1
			if not _pinching:
				_pointer(at, false, e.canceled)
			_pinch = -1
			_pinching = false
		return
	if _pinching:
		if _pinch == -1:
			return
		var before := _mouse_at.distance_to(_other_at)
		if e.index == _mouse:
			_mouse_at = at
		else:
			_other_at = at
		if before > 12.0:
			var gesture := InputEventMagnifyGesture.new()
			gesture.position = (_mouse_at + _other_at) * 0.5
			gesture.factor = clampf(_mouse_at.distance_to(_other_at) / before, 0.65, 1.5)
			get_viewport().push_input(gesture, true)
	elif e.index == _mouse:
		_motion(at, at - _mouse_at, true)
		_mouse_at = at


func _pointer(at: Vector2, down: bool, cancelled := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = at
	ev.global_position = at
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.canceled = cancelled
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	get_viewport().push_input(ev, true)


func _motion(at: Vector2, delta: Vector2, held: bool) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	ev.relative = delta
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	get_viewport().push_input(ev, true)


func _draw() -> void:
	if G.mode == "play":
		var held := owners.has("move")
		var origin := _stick_origin if held else Vector2(156, size.y - 148)
		var rr := STICK * _scale
		var fade := (0.94 if held else 0.62) * _opacity
		draw_circle(origin, rr, Color(PAPER, 0.34 * fade), true, -1.0, true)
		draw_arc(origin, rr, 0, TAU, 72, Color(PAPER, 0.75 * fade), 4.0, true)
		draw_arc(origin, rr, 0, TAU, 72, Color(INK, 0.85 * fade), 1.5, true)
		for i in 4:
			var axis := Vector2.RIGHT.rotated(i * PI * 0.5)
			HK.flick(self, origin + axis * rr * 0.97, origin + axis * rr * 0.78, 4.0, Color(INK, fade))
		_paper(origin + _stick_value * rr, rr * 0.42, fade)
	for id in buttons:
		_disc(id, buttons[id])


## A round of paper: its shadow, the sheet, a stain on it, the ink line round it.
func _paper(c: Vector2, r: float, a: float, line := 1.5) -> void:
	draw_circle(c + Vector2(0.5, 2.5), r + 1.5, Color(INK, 0.30 * a), true, -1.0, true)
	draw_circle(c, r, Color(PAPER, 0.94 * a), true, -1.0, true)
	D_.dab(self, c, r * 2.08, Color(0.79, 0.62, 0.38, 0.26 * a), int(r) % 3, r)
	draw_arc(c, r - 2.6, 0, TAU, 60, Color(INK, 0.82 * a), line, true)


## What a button is about, as a wash on its paper; the rest stay plain.
func _wash(id: String) -> Color:
	match id:
		"attack": return RED
		"cast": return _tint
		"interact", "ultimate": return OCHRE
		"sprint": return OCHRE if _sprint else Color.TRANSPARENT
	return Color.TRANSPARENT


func _disc(id: String, center: Vector2) -> void:
	var r := _radius(id)
	var active := owners.has(id) or (id == "sprint" and _sprint)
	var alpha := 1.0 if active else _opacity
	var big := id in ["cast", "attack"]
	if active:
		draw_circle(center, r + 7.0, Color(PAPER, 0.35), true, -1.0, true)
		r *= 0.94
	_paper(center, r, alpha, 1.9 if big else 1.4)
	var wash := _wash(id)
	if active and wash.a == 0.0:
		wash = OCHRE
	if wash.a > 0.0:
		var k := (0.9 if active else (0.62 if big else 0.5)) * alpha
		if id == "cast" and _element != "":
			var cooling := _cool > 0.0
			var tex := Art.painting("blot_" + _element)
			draw_texture_rect(tex, Rect2(center - Vector2.ONE * (r - 3.0), Vector2.ONE * (r - 3.0) * 2.0), false, Color(1, 1, 1, alpha * (0.3 if cooling else 1.0)))
			if cooling:                      # a pencil line runs round while the wash dries
				draw_arc(center, r - 7.0, -PI * 0.5, TAU * (1.0 - _cool) - PI * 0.5, 44, Color(_tint, alpha), 4.5, true)
		else:
			D_.dab(self, center, (r - 3.0) * 2.0, Color(wash, k), 1)
	var second: String = {"thread": "shikigami", "rewind": "kinkan"}.get(id, "")
	if second != "" and not ui.model.ability(second):
		second = ""
	var arc := _charge if id == "cast" else (_gauge if id == "ultimate" or second == "kinkan" else (_skip if id == "skip" else 0.0))
	if second != "" and active and _hold > 0.0:
		arc = _hold
	if arc > 0.0:
		draw_arc(center, r + 4.0, -PI * 0.5, arc * TAU - PI * 0.5, 44, Color(INK, 0.6 * alpha), 7.0, true)
		draw_arc(center, r + 4.0, -PI * 0.5, arc * TAU - PI * 0.5, 44, Color("#ffc44d"), 4.2, true)
	var glyph: String = KEYS[id][3]
	if id == "cast" and _element != "":
		glyph = _element
	elif id == "heal":
		glyph = _food
	var caption := id
	if _riding:
		match id:
			"jump": caption = "climb"
			"broom": caption = "dismount"
			"sprint": caption = "boost"
	var label: String = captions[id] if id == caption else G.t("ui.touch.btn." + caption)
	if id == "interact" and _verb.length() <= 6:
		label = _verb
	elif id == "heal":
		label += " " + str(_bread)
	elif id == "skip":
		label = G.t("android.hold")
	var tagged := id not in ["menu", "map"]
	var c := center - Vector2(0.0, 6.0 if tagged else 0.0)
	var w := r * (0.98 if not tagged else 0.89)
	var col := Color(INK, minf(1.0, alpha + 0.12))
	if glyph == "pause":
		for i in [-1, 1]:
			draw_line(c + Vector2(i * 5, -10), c + Vector2(i * 5, 10), col, 4.5, true)
	elif glyph in ["up", "down", "run"]:
		var dir := -1.0 if glyph == "down" else 1.0
		var p := c if glyph != "run" else c + Vector2(0, 5)
		for i in (2 if glyph == "run" else 1):
			draw_line(p + Vector2(-w * 0.31, w * 0.11 * dir), p + Vector2(0, -w * 0.2 * dir), col, 3.6, true)
			draw_line(p + Vector2(w * 0.31, w * 0.11 * dir), p + Vector2(0, -w * 0.2 * dir), col, 3.6, true)
			p.y -= 9.0
	else:
		draw_texture_rect(Art.icon(glyph, w, Color.WHITE), Rect2(c - Vector2.ONE * w * 0.5, Vector2.ONE * w), false, Color(1, 1, 1, alpha) if Art.painted(glyph) else col)
	if second != "":
		var ready := _gauge >= 0.999 if second == "kinkan" else _birds == 4
		var at := center + Vector2(0.78, -0.78) * _radius(id)
		_paper(at, 14.0, alpha, 1.2)
		if ready:
			D_.dab(self, at, 24.0, Color(OCHRE, alpha))
		draw_texture_rect(Art.icon(second, 17, Color.WHITE), Rect2(at - Vector2(8.5, 8.5), Vector2(17, 17)), false, Color(INK, alpha * (1.0 if ready else 0.45)))
	if tagged:
		var f := Fonts.display(600)
		var fs := roundi(clampf(r * 0.41, 15, 19))
		var base := center + Vector2(-80, r * 0.74)
		draw_string_outline(f, base, label, HORIZONTAL_ALIGNMENT_CENTER, 160, fs, 6, Color(PAPER, 0.9 * alpha))
		draw_string(f, base, label, HORIZONTAL_ALIGNMENT_CENTER, 160, fs, col)
