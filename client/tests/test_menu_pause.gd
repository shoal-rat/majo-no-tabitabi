extends RefCounted
## A page over the game pauses it (core/game.gd `mode`): nothing falls, flies, swims, fights, burns down a story clock or
## moves the sun behind it; the pages themselves, sound, input and saving run on, and every page closes again into play.

const SETTLE := 12

var t
var g
var S
var Q
var P
var W
var C
var ui
var sv


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	W = g.sys("world")
	C = g.sys("combat")
	ui = g.sys("ui")
	sv = g.sys("save")
	sv.disabled = true
	await sv.flow.start_journey("new")
	Q.debug_skip_to("flowers", "woods")
	C.camps_enabled = false
	await t.frames(30)
	await _falling()
	await _riding()
	await _swimming()
	await _fighting()
	await _clocks()
	await _pages()
	await _long_page()
	await _prompt()
	await _talk()
	await _veil()
	await _keys()
	g.mode = "play"
	C.camps_enabled = true


func _esc() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = down
		Input.parse_input_event(e)
		await t.frames(2)


func _open(what: String) -> void:
	await _esc()
	t.eq(g.mode, "menu", "%s: Esc opens the menu" % what)
	t.ok(t.paused, "%s: the world stands still under it" % what)


func _close(what: String) -> void:
	await _esc()
	t.eq(g.mode, "play", "%s: Esc closes it into play" % what)
	t.ok(not t.paused, "%s: the world goes on" % what)


func _put(p: Vector3, broom := false) -> void:
	W.settle(p)
	P.hp = P.max_hp
	if P.on_broom and not broom:
		P.dismount_broom("test")
	P.teleport(p, false)
	if broom and not P.on_broom:
		P.mount_broom()
	await _ticks(6)


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


# ---- she stands still ------------------------------------------------------------------------------------------------

func _falling() -> void:
	await _put(Vector3(2200.0, W.height_at(2200.0, 60.0) + 75.0, 60.0))
	await _ticks(20)
	t.ok(P.vel.y < -1.0, "falling: she falls before the menu")
	await _open("falling")
	var at: Vector3 = P.pos
	var vel: Vector3 = P.vel
	await _ticks(90)
	t.ok(P.pos.is_equal_approx(at) and P.vel.is_equal_approx(vel), "falling: she hangs where she was (%s → %s)" % [at, P.pos])
	await _close("falling")
	await _ticks(20)
	t.ok(P.pos.y < at.y - 1.0, "falling: then the fall goes on")


func _riding() -> void:
	await _put(Vector3(900.0, W.height_at(900.0, 400.0) + 60.0, 400.0), true)
	P.broom.speed = 27.0
	P.vel = Vector3(27, 0, 0)
	await _ticks(10)
	await _open("on the broom")
	var at: Vector3 = P.pos
	await _ticks(90)
	t.ok(P.pos.distance_to(at) < 0.01, "on the broom: it does not fly on (%.2f m)" % P.pos.distance_to(at))
	await _close("on the broom")


func _swimming() -> void:
	await _put(Vector3(2446.0, 0.6, -277.0))
	for i in 240:
		if P.state == "swim":
			break
		await t.physics_frame
	t.eq(P.state, "swim", "in the water: she swims")
	await _open("in the water")
	var breath: float = P.stam.value
	var hp: float = P.hp
	await _ticks(120)
	t.ok(is_equal_approx(P.stam.value, breath) and P.hp == hp, "in the water: her breath holds (%.1f → %.1f)" % [breath, P.stam.value])
	await _close("in the water")


# ---- the fight stands still ------------------------------------------------------------------------------------------

func _fighting() -> void:
	await _put(Vector3(900.0, W.height_at(900.0, 400.0) + 0.1, 400.0))
	var wolf = C.spawn("wolf", P.pos + Vector3(9.0, 0.0, 0.0), {"persistent": true, "no_appear": true})
	wolf.aggro = true
	await _ticks(20)
	# a shot on its way to her, a word over the wolf and a hit-stop, all cut into by the menu
	C._shots.shoot({"origin": P.pos + Vector3(8.0, 1.2, 0.0), "dir": Vector3(-1, 0, 0), "speed": 9.0, "damage": 12.0,
		"team": "enemy", "el": "fire", "size": 0.4, "life": 4.0})
	C.text(wolf.pos + Vector3.UP, "9")
	await _ticks(2)
	C.hitstop(5.0)
	t.ok(Engine.time_scale < 0.1, "a hit-stop holds the fight")
	g.mode = "menu"
	t.eq(Engine.time_scale, 1.0, "a hit-stop does not slow the pages")
	await _ticks(2)
	var foe: Vector3 = wolf.pos
	var shot: Vector3 = C._shots.list[0].pos
	var hp: float = P.hp
	var word: float = C.ctext.time
	await _ticks(90)
	t.ok(wolf.pos.is_equal_approx(foe) and wolf.aggro, "in a fight: the wolf waits, still after her")
	t.ok(C._shots.list.size() == 1 and C._shots.list[0].pos.is_equal_approx(shot) and P.hp == hp, "in a fight: the shot hangs in the air")
	t.eq(C.ctext.time, word, "in a fight: the words over it stand still")
	g.mode = "play"
	await _ticks(10)
	t.ok(not wolf.pos.is_equal_approx(foe), "in a fight: it goes on after the menu")
	t.eq(Engine.time_scale, 1.0, "in a fight: at full speed")
	C._shots.list.clear()
	C.despawn(wolf)
	P.hp = P.max_hp


# ---- clocks ----------------------------------------------------------------------------------------------------------

func _clocks() -> void:
	var beat := {"n": 0, "timer": false}
	var loop := func():
		while beat.n >= 0:
			await g.frame
			beat.n += 1
	loop.call()
	await t.frames(3)
	t.ok(beat.n >= 2, "clocks: a story loop runs in play")
	await _open("clocks")
	var sky = g.sys("sky")
	var play: float = sv.state.playTime
	var day: float = sky.time
	var active: float = S.clock.seconds("flowers")
	var n: int = beat.n
	var lp: float = g.sys("audio").duck.lp
	await t.frames(90)
	t.eq(sv.state.playTime, play, "clocks: the play time stops")
	t.eq(sky.time, day, "clocks: the day stops")
	t.eq(S.clock.seconds("flowers"), active, "clocks: the chapter's time stops")
	t.eq(beat.n, n, "clocks: a story loop waits")
	t.ok(g.sys("audio").duck.lp < lp * 0.5, "clocks: the sound still sinks behind the page (%.0f → %.0f Hz)" % [lp, g.sys("audio").duck.lp])
	await _close("clocks")
	await t.frames(5)
	t.ok(beat.n > n and sv.state.playTime > play, "clocks: all go on")
	beat.n = -100


# ---- every page opens and closes over the paused world ---------------------------------------------------------------

func _pages() -> void:
	await _put(Vector3(2220.0, W.height_at(2220.0, 60.0) + 0.05, 60.0))
	for tab in ["map", "journal", "notes", "wilds", "spells", "items", "wardrobe", "settings"]:
		ui.open_menu(tab)
		await t.frames(SETTLE)
		t.ok(t.paused and ui.screens.menu.is_open, "page %s: open over the paused world" % tab)
	ui.close_menu()
	await t.frames(2)
	t.eq(g.mode, "play", "the menu's pages close into play")
	await _page("the newspaper", func(): await ui.show_newspaper(), "Enter")
	await _page("the calendar card", func(): await S.layer.kit.time.card({"day": 3, "of": 30}), "Enter")
	await _page("the board", func(): await S.layer.kit.board.open(_a_board()), "Escape")
	await _page("a stall", func(): await ui.open_shop({"items": [], "currency": func(): return 5}), "Escape")
	await _page("a new spell", func(): await ui.learn_spell({"id": "fire", "name": "火", "element": "fire"}), "Enter")
	await _page("the credits", func(): await ui.roll_credits({}), "Escape")
	# the settings sheet and a question over it, as on the title
	ui.open_menu("settings")
	await t.frames(SETTLE)
	var answer := {"v": null}
	(func(): answer.v = await ui.confirm({"title": "?", "text": "?", "yes": "是", "no": "否"})).call()
	await t.frames(40)
	ui.input.press("Escape")
	await _until(func(): return answer.v != null, 4.0)
	t.eq(answer.v, false, "a question over the menu is answered in the pause")
	ui.close_menu()
	await t.frames(2)
	t.eq(g.mode, "play", "and the menu closes")


func _a_board() -> String:
	S.layer.kit.board.give("x")
	return "__test"


func _page(what: String, open: Callable, key: String) -> void:
	var boards: Dictionary = S.layer._data("boards")
	boards["__test"] = {"slots": [{"id": "a", "card": "x"}]}
	var closed := {"v": false}
	(func():
		await open.call()
		closed.v = true).call()
	await t.frames(3)
	t.ok(g.mode == "menu" and t.paused, "%s pauses the world" % what)
	var ok: bool = await _until(func():
		if ui.real_time > closed.get("next", 0.0):
			closed["next"] = ui.real_time + 0.5
			ui.input.press(key)
		return closed.v, 12.0)
	t.ok(ok, "%s goes away in the pause" % what)
	await t.frames(3)
	t.ok(g.mode == "play" and not t.paused, "%s gives the world back" % what)
	boards.erase("__test")


## Interface seconds, so a fixed frame step and a slow machine both do.
func _until(cond: Callable, sec: float) -> bool:
	var end: float = ui.real_time + sec
	while not cond.call():
		if ui.real_time > end:
			return false
		await t.process_frame
	return true


## A page longer than its paper is read to its last line with the keys its foot names.
func _long_page() -> void:
	ui.open_menu("journal")
	await t.frames(SETTLE)
	var menu = ui.screens.menu
	var pane = menu.panes.journal
	var steps := []
	for i in 30:
		steps.append({"text": "step %d" % i, "done": i > 0})
	pane.data = [{"id": "x", "title": "x", "desc": "x", "state": "active", "main": true, "objectives": steps}]
	pane._detail(0)
	await t.frames(6)
	var page = pane.K.long_page(pane.sp.det)
	var last: Array = pane.sp.det.find_children("*", "", true, false).filter(func(n): return "text" in n and n.text == "step 29")
	t.ok(page != null and last.size() == 1, "a long page: more than its paper holds")
	if page and last.size() == 1:
		var seen := func(): return page.get_global_rect().grow(1.0).encloses(last[0].get_global_rect())
		t.ok(not seen.call(), "a long page: its last line is past the foot")
		t.ok(menu._long and menu.foot_hint.get_child_count() > 0, "a long page: the foot of the menu names the keys")
		t.ok(page.get_v_scroll_bar().size.x >= 4.0, "a long page: its bar can be seen (%s)" % page.get_v_scroll_bar().size)
		for i in 6:
			ui.input.press("PageDown")
			await t.frames(2)
		t.ok(seen.call(), "a long page: PgDn brings its last line up")
		ui.input.press("PageUp")
		await t.frames(2)
		t.ok(not seen.call(), "a long page: PgUp goes back")
	ui.close_menu()
	await t.frames(2)


# ---- what a pause used to hide -----------------------------------------------------------------------------------------

## The page clears the prompt; the spot she still stands on is offered again.
func _prompt() -> void:
	var spot = g.sys("interact").add({"pos": P.pos, "radius": 3.0, "priority": 99, "prompt": "试", "on_interact": func(): pass})
	await _ticks(3)
	await t.frames(2)
	t.ok(ui.screens.hud.pr_on, "prompt: offered where she stands")
	ui.open_menu("map")
	await t.frames(3)
	t.ok(not ui.screens.hud.pr_on, "prompt: not over the page")
	ui.close_menu()
	await _ticks(3)
	await t.frames(2)
	t.ok(ui.screens.hud.pr_on, "prompt: back after it")
	spot.remove()


## A talk that something asks for under a page waits for it, and gives her control back at its end.
func _talk() -> void:
	ui.open_menu("journal")
	await t.frames(3)
	var done := {"v": false}
	(func():
		await S.dialogue.play([{"who": "narrator", "text": "……"}], {"id": "test_menu_pause"})
		done.v = true).call()
	await t.frames(10)
	t.ok(not S.dialogue.active, "a talk: not under the page")
	ui.close_menu()
	await t.frames(3)
	t.eq(g.mode, "talk", "a talk: it begins once the page is closed")
	t.ok(await _until(func():
		ui.input.press("Enter")
		return done.v, 8.0), "a talk: read to its end")
	await t.frames(4)
	t.ok(g.mode == "play" and P.control, "a talk: she has her control back")


## A story cut to black, caught halfway: the page stays readable, the cut goes on after it.
func _veil() -> void:
	var stage = ui.screens.stage
	var done := {"v": false}
	(func():
		await ui.fade(1.0, 1.0)
		done.v = true).call()
	await t.frames(12)
	var a: float = stage.fade_alpha
	t.ok(a > 0.0 and a < 1.0, "a cut: under way")
	ui.open_menu("map")
	await t.frames(90)
	t.ok(not stage.fade_rect.visible, "a cut: its black does not cover the page")
	t.ok(not done.v and is_equal_approx(stage.fade_alpha, a), "a cut: it waits with the world")
	ui.close_menu()
	t.ok(await _until(func(): return done.v, 4.0), "a cut: it ends after the page")
	t.ok(stage.fade_rect.visible and stage.fade_alpha == 1.0, "a cut: in black")
	await ui.fade(0.0, 0.0)
	t.ok(not stage.fade_rect.visible, "a cut: and back")


## The click that grabs the pointer, let go under a page, must not mute her attack afterwards.
func _keys() -> void:
	var inp = g.sys("input")
	inp._grab_button = MOUSE_BUTTON_LEFT
	ui.open_menu("map")
	await t.frames(3)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	Input.parse_input_event(up)
	await t.frames(3)
	t.eq(inp._grab_button, MOUSE_BUTTON_NONE, "a button let go under a page is let go")
	ui.close_menu()
	await t.frames(3)
