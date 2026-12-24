extends RefCounted
## Exercise the same screen events that the Android platform sends. No game save is used.
const Handheld = preload("res://systems/save/handheld.gd")
var t
var g
var ui
var pad
var inp


func _at(local: Vector2) -> Vector2:
	return pad.get_global_transform_with_canvas() * local


func _finger(i: int, local: Vector2, down: bool, cancel := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = _at(local)
	e.pressed = down
	e.canceled = cancel
	t.root.push_input(e, true)


func _drag(i: int, local: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = _at(local)
	t.root.push_input(e, true)


func _tap(local: Vector2) -> void:
	_finger(2, local, true)
	_finger(2, local, false)


func _center(c: Control) -> Vector2:
	return pad.get_global_transform_with_canvas().affine_inverse() * (c.get_global_transform_with_canvas() * (c.size * 0.5))


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	ui = g.sys("ui")
	inp = g.sys("input")
	pad = ui.touch
	t.eq(Handheld.render_size(Vector2(2400,1080), "low"), Vector2i(1584,713), "phone caps 3D pixels and preserves aspect")
	t.eq(Handheld.render_size(Vector2(1280,640), "high"), Vector2i(1280,640), "never upscale small render targets")
	if not Handheld.enabled():
		t.ok(pad == null and not inp.touch, "desktop keeps its original controls")
		return
	t.ok(inp.touch and pad != null, "Android input attached")
	t.eq(inp.element_hint(4), G.t("ui.touch.key.wheel"), "spell lessons use the touchscreen switch")
	t.ok(g.quality.mobile and g.quality.name == "low" and not g.quality.fsr, "first boot uses phone budgets")
	var sun = g.sys("sky").sun
	var w = g.sys("world")
	t.ok(g.quality.compact_world and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL
		and sun.directional_shadow_max_distance == 46.0, "one close shadow pass on the phone preset")
	t.ok(w.R.lod[0] >= w.R.collider and w.R.tree == 450 and w.grove.count().near == 0 and w._distance_mesh.compact,
		"compact foliage with the same collision surface and tree horizon")
	var patch = w._grass.get_node("Flowers0_0").multimesh.mesh
	var full := preload("res://systems/look/look.gd").flower_patch(false)
	t.ok(patch.surface_get_array_index_len(0) < full.surface_get_array_index_len(0) * 0.63
		and patch.surface_get_array_len(0) > 500, "keep real cups and leaves under a smaller vertex budget")
	var adaptive = g.sys("sky")._frame_size
	t.ok(adaptive and adaptive._cap == 30, "adaptive Android view starts on the battery-friendly target")
	t.ok(g.sys("save").disabled and g.params.has("nolock"), "test cannot overwrite real saves or grab the pointer")
	g.mode = "play"
	var p = g.sys("player")
	var o: Vector3 = p.use_arena()
	p.teleport(o + Vector3.UP)
	var spells = g.sys("spells")
	spells.learn("wind", 2, true)
	spells.learn("water", 1, true)
	spells.select("wind")
	g.sys("save").state.abilities["broom"] = true
	await t.frames(30)
	ui.settings.set_value("android60", true)
	t.ok(ui.settings.all().get("android60", false), "Android frame cap survives the UI settings snapshot")
	t.eq(adaptive._cap, 60, "the active scene sees sixty")
	ui.settings.set_value("android60", false)
	t.eq(adaptive._cap, 30, "the scene responds when the switch is reset")
	await _lesson_card()
	await _help_rows()
	await _prompt()
	_flight_cue()
	var sky = g.sys("sky")
	var layout: Vector2 = _at(pad.buttons.attack)
	var surface: Vector2i = sky.view.size
	var extent: Vector2i = adaptive.extent
	adaptive.resize(Vector2i(1280, 720), true)
	adaptive.scale = 1.0
	adaptive.reset()
	for i in 107:
		sky._measure_draw(1.0 / 22.0)
	t.ok(sky.view.size.x < 1280 and sky.view.size == adaptive.resolution(), "the actual 3D viewport steps down")
	t.eq(_at(pad.buttons.attack), layout, "the touch control keeps its window coordinates")
	t.ok(ui.settings.all().get("androidAdaptive", false), "automatic resolution enabled on a fresh install")
	ui.settings.set_value("androidAdaptive", false)
	t.eq(sky.view.size, Vector2i(1280, 720), "pinning the tier immediately restores its ceiling")
	for i in 170:
		sky._measure_draw(1.0 / 22.0)
	t.eq(sky.view.size, Vector2i(1280, 720), "a manual resolution choice survives slow frames")
	ui.settings.set_value("androidAdaptive", true)
	for i in 107:
		sky._measure_draw(1.0 / 22.0)
	t.ok(sky.view.size.x < 1280, "dynamic resolution can be re-enabled without restarting")
	adaptive.resize(extent, true)
	adaptive.scale = float(surface.x) / extent.x
	adaptive.reset()
	sky.view.size = surface
	t.ok(pad.buttons.has("attack") and pad.buttons.has("swap") and pad.buttons.has("cast"), "known spells have touch targets")
	if not pad.buttons.has("swap"):
		t.fail("wheel unavailable")
		return
	var stick := Vector2(170, 510)
	var view := Vector2(790, 204)
	_finger(0, stick, true)
	_drag(0, stick + Vector2(0, -43))
	_finger(1, view, true)
	_drag(1, view + Vector2(24, -9))
	_finger(3, pad.buttons.attack, true)
	t.ok(inp.held("attack") and inp.take_look().x > 1.0, "move, look and attack can coexist")
	await t.frames(3)
	t.ok(inp.move_y > 0.25 and inp.move_y < 0.9, "analog movement")
	_drag(1, view + Vector2(212, 20))
	t.ok(g.sys("onboarding").s.look_acc > 180, "camera motion completes the touch lesson")
	_finger(1, view, false)
	t.ok(inp.held("attack"), "lifting a separate finger does not interrupt attacks")
	_drag(3, pad.buttons.attack + Vector2(36,0))
	t.ok(inp.take_look().x > 1.0, "drag on attack also aims")
	_finger(3, pad.buttons.attack, false)
	_finger(0, stick, false, true)
	await t.frames(2)
	t.ok(not inp.held("attack") and inp.move_y == 0, "finger cancellation resets only owned controls")
	_tap(pad.buttons.jump)
	t.ok(inp.held("jump"), "a brief tap gets the normal jump")
	await t.frames(16)
	t.ok(not inp.held("jump"), "jump releases")
	_tap(pad.buttons.sprint)
	t.ok(inp.held("sprint"), "sprint latch")
	_tap(pad.buttons.sprint)
	t.ok(not inp.held("sprint"), "sprint unlatches")
	_tap(pad.buttons.swap)
	t.eq(spells.selected, "water", "tap cycles known elements")
	_finger(7, pad.buttons.swap, true)
	await t.frames(20)
	_finger(7, pad.buttons.swap, false)
	_tap(Vector2(28, 26))
	t.ok(not ui.wheel_open and spells.selected == "water", "tapping outside the wheel cancels selection")
	_finger(7, pad.buttons.swap, true)
	await t.frames(20)
	t.ok(ui.wheel_open, "hold opens the wheel")
	_finger(7, pad.buttons.swap, false)
	t.ok(ui.wheel_open, "wheel remains open for a direct selection")
	var wh = ui.scr("wheel")
	var slot: int = -1
	for i in wh.slots.size():
		if wh.slots[i].id == "wind":
			slot = i
	_tap(pad.size * 0.5 + Vector2.UP.rotated(PI * 0.25 * slot) * 182)
	t.ok(not ui.wheel_open and spells.selected == "wind", "tap a learned slot and resume")
	await t.frames(3)
	_finger(7, pad.buttons.swap, true)
	_drag(7, pad.buttons.swap + Vector2(0,-65))
	t.ok(ui.wheel_open, "flick opens wheel immediately")
	pad.back()
	t.ok(not ui.wheel_open and pad.fingers.is_empty(), "back cancels a wheel and releases fingers")
	await t.frames(3)
	_finger(5, pad.buttons.cast, true)
	await t.frames(5)
	t.ok(spells.charging, "holding cast channels a learned level 2 spell")
	_finger(5, pad.buttons.cast, false, true)
	t.ok(not spells.charging and not inp.held("cast"), "cancelled cast stops before the release tick")
	_tap(pad.buttons.broom)
	await t.frames(5)
	t.ok(p.on_broom and pad.buttons.has("descend") and not pad.buttons.has("dodge"), "flight swaps dodge for descent")
	if pad.buttons.has("descend"):
		_finger(4, pad.buttons.descend, true)
		t.ok(inp.held("descend"), "hold to descend")
		_finger(4, pad.buttons.descend, false)
	p.dismount_broom()
	await t.frames(10)
	_finger(0, pad.buttons.cast, true)
	_finger(1, stick, true)
	_drag(1, stick + Vector2(10,-96))
	_tap(pad.buttons.map)
	await t.frames(8)
	t.ok(g.mode == "menu" and ui.menu_open and ui.screens.menu.tab == "map", "map opens")
	t.ok(not inp.held("cast") and inp.move_y == 0 and pad.fingers.is_empty(), "opening menu cancels spell and movement")
	pad.back()
	await t.frames(30)
	t.ok(g.mode == "play" and not ui.menu_open, "Android back returns to play")
	_tap(pad.buttons.map)
	await t.frames(25)
	var chart = ui.screens.menu.panes.map
	var at := _center(chart.vw)
	var start_zoom: float = chart.view.zoom
	_finger(1, at - Vector2(35,0), true)
	_finger(2, at + Vector2(35,0), true)
	_drag(2, at + Vector2(85,0))
	_finger(1, at - Vector2(35,0), false)
	_finger(2, at + Vector2(85,0), false)
	await t.frames(3)
	t.ok(chart.view.zoom > start_zoom and not chart._target.is_finite(), "pinch zoom never drops a marker")
	_tap(at)
	t.ok(chart._target.is_finite(), "single tap pins a destination")
	_tap(_center(chart.foot.get_child(1)))
	t.ok(not chart._target.is_finite(), "clear destination by touch")
	_tap(_center(chart.foot.get_child(0)))
	t.ok(chart.view.zoom >= 1.6, "recenter button")
	pad.back()
	await t.frames(22)
	var result := {"picked": -1}
	var prompt := func(): result.picked = await ui.line({"name": "x", "text": "?", "choices": ["a","b"]})
	prompt.call()
	await t.frames(30)
	var dlg = ui.screens.dialogue
	_tap(Vector2(18, 100))
	await t.frames(3)
	t.ok(dlg.choosing, "blank area cannot select a dialogue choice")
	if dlg.choosing:
		_tap(_center(dlg.choice_nodes[1].node))
		await t.frames(6)
		t.eq(result.picked,1,"pointer selects only the tapped choice")
	else:
		dlg.cancel()
	g.mode = "play"
	await t.frames(4)
	_finger(0, pad.buttons.attack, true)
	pad.suspend()
	t.ok(not inp.held("attack") and ui.menu_open, "leaving the app pauses play and releases inputs")
	ui.close_menu()
	await t.frames(26)
	p.use_world()
	ui.open_menu("settings")
	await t.frames(20)
	var page = ui.scr("menu")._settings_view
	var picture: int = page.index_of("quality")
	t.ok(picture >= 0 and page.index_of("androidAdaptive") == picture + 1, "resolution control stays beside the tier")
	if picture >= 0:
		var quality = page.defs[picture]
		t.eq(quality.vals, ["low", "med", "high"], "three distinct Android tiers")
		t.eq(quality.opt_nodes[2].get_node("l").text, g.t("android.tier.high"), "high quality is distinct from vivid colour")
		var active_size: Vector2i = sky.view.size
		t.eq(page._note.text, g.t("android.resolution", {"w": active_size.x, "h": active_size.y}), "reports live scene pixels")
		# Headless window textures can start at the renderer's minimum size.
		var enlarged := active_size + Vector2i(88, 42)
		sky.view.size = enlarged
		await t.frames(2)
		t.eq(sky.view.size, enlarged, "the test surface really changed size")
		t.eq(page._note.text, g.t("android.resolution", {"w": enlarged.x, "h": enlarged.y}), "surface changes update the open picture sheet")
		sky.view.size = active_size
	var practice: int = page.index_of("_range")
	t.ok(practice >= 0 and page.index_of("_hand") < 0, "mobile practice has no camera switch")
	if practice >= 0:
		page._action(page.defs[practice])
		await t.frames(18)
		var room = ui.top_modal().node
		var goal: Vector2 = room.stage.camera.unproject_position(room.stage.targets[4].position)
		var xy: Vector2 = pad.get_global_transform_with_canvas().affine_inverse() * (room.get_global_transform_with_canvas() * (goal * room.size / Vector2(room.view.size)))
		_finger(1, xy, true)
		await t.frames(6)
		t.ok(room._full > 0, "touching a star charges a practice cast")
		_finger(1, xy, false, true)
		await t.frames(4)
		t.ok(room._full == 0 and room._shots.is_empty(), "a cancelled touch does not fire")
		_tap(xy)
		await t.frames(35)
		t.ok(room.hits == 1 and not room.stage.targets[4].visible, "tap breaks the selected star")
		_tap(_center(room.back))
		await t.frames(5)
		t.ok(not inp.hand.training, "touch can leave practice")
	ui.close_menu()
	await t.frames(26)
	var stage = ui.screens.stage
	var fade_done := {"value": false}
	var transition := func():
		await ui.fade(1.0, 0.55)
		fade_done.value = true
	transition.call()
	stage.fade_alpha = 1.0
	await t.frames(45)
	t.ok(fade_done.value, "a rounded fade opacity cannot strand the next scene")
	await ui.fade(0.0, 0.0)
	g.mode = "boot"
	t.ok(not ui.screens.menu.visible, "instant close before the fade cannot intercept title touches")
	var r := {"id": ""}
	var f := func(): r.id = await ui.show_title({"has_save": false, "ready": false})
	f.call()
	await t.frames(38)
	var btn = ui.screens.title.items[0].btn
	ui.boot_progress({"frac": 0.56, "text": g.t("core.boot.structures")})
	_tap(_center(btn))
	_tap(_center(btn))
	await t.frames(3)
	var title = ui.screens.title
	t.eq(r.id, "", "early double tap cannot start before the scene is ready")
	t.ok(title.queued == "new" and title.load_box.visible and title.load_tx.text.contains(g.t("ui.title.new")),
		"show the queued choice alongside the current loading phase")
	title._progress_at -= title.STALL_MS
	ui.boot_progress({"frac": 0.56, "text": g.t("core.boot.structures")})
	await t.frames(2)
	t.ok(title.load_tx.text.contains("56%"), "a stalled phase has advice even if unchanged progress is repeated")
	ui.boot_progress({"frac": 0.91, "text": g.t("core.boot.player")})
	t.ok(title.load_tx.text.contains(g.t("core.boot.player")) and title.load_tx.text.contains(g.t("ui.title.new")),
		"next stage keeps the selected trip visible")
	title.set_ready()
	title.set_ready()
	await t.frames(70)
	t.eq(r.id, "new", "the queued tap starts one journey after loading")
	t.ok(title.visible and title.busy and title.load_box.visible and ui.screens.stage.fade_alpha == 0.0,
		"keep a visible loading stage instead of a black overlay during the handoff")
	ui._journey_ready({})
	t.ok(not title.visible and ui.top_modal() == null, "the first game frame releases the busy title and its input")


## An unflown ring behind the camera must keep a separate, readable cue even
## after the objective card's idle delay. Use screen projections, not route data.
func _flight_cue() -> void:
	var cam := Camera3D.new()
	t.root.add_child(cam)
	var hud = ui.screens.hud
	var pins = hud.pins
	var gate := {"id": "test_gate", "pos": Vector3(9, 43, 83), "kind": "quest", "air_gate": true}
	pins.set_markers([gate], "flight_test")
	var p: Dictionary = pins.pool.test_gate
	var bounds := Vector2(1600.0, 720.0)
	pins.update(cam, bounds, Vector3.ZERO, true, 0.0, Rect2(), false, 1.0, true)
	var up: String = g.t("story.ep2.lesson.up", {"n": 43})
	t.ok(p.pin.visible and p.cm.visible and p.ar.visible, "the high lane stays on the HUD when behind the camera")
	t.eq(p.ds.text, g.t("story.ep2.lesson.right", {"where": up}), "the turn and altitude appear together")
	t.ok(p.pin.position.y > 70.0 and p.pin.position.y < 145.0 and p.ds.has_theme_stylebox_override("normal"),
		"the altitude's backdrop is below the compass and above touch actions")
	gate.pos = Vector3(0, -3, 0)
	pins.update(cam, bounds, Vector3.ZERO, true, 0.0, Rect2(), false, 1.0)
	t.eq(p.ds.text, g.t("story.ep2.lesson.down", {"n": 3}), "the last few metres above a landing still request descent")
	pins.set_markers([{"id": "test_gate", "pos": Vector3(0, 0, -25), "kind": "quest"}], "flight_test")
	pins.update(cam, bounds, Vector3.ZERO, true, 0.0, Rect2(), false, 1.0)
	t.ok(not p.ds.has_theme_stylebox_override("normal") and p.ds.text == g.t("ui.hud.dist", {"n": 25}),
		"the next quest recovers its own pin style and distance")
	pins.set_markers([], "flight_test")
	cam.free()


## The help sheet: every sentence has the height its lines take, and the next one begins below it.
func _help_rows() -> void:
	var view = preload("res://ui/screens/panels/controls_view.gd").new(ui)
	ui.layers.host.add_child(view)
	for w in [760.0, 620.0]:
		view.size = Vector2(w, 480)
		await t.frames(3)
		for b in view._blocks:
			for r in b.rows:
				var need: float = r.ds.get_minimum_size().y
				t.ok(need <= r.ds.size.y and r.ds.position.y + r.ds.size.y <= r.node.size.y,
					"%s fits its row (%.1f in %.1f, row %.1f)" % [r.ds.text.left(12), need, r.ds.size.y, r.node.size.y])
	view.free()


## The interact prompt sits in the middle, but a long one gives way to the thumb buttons beside it.
func _prompt() -> void:
	var hud = ui.screens.hud
	var before: Dictionary = pad.buttons.duplicate()
	pad.buttons["rewind"] = Vector2(pad.size.x - 559.0, pad.size.y - 180.0)     # the button nearest to the middle
	pad.prompt_band = pad._band(192.0, 142.0)
	for text in ["读一读", "坐下来等到傍晚再说", "把帽子挂回稻草人头上去吧"]:
		hud.prompt("E  " + text)
		hud._layout_prompt()
		var box := Rect2(hud.prompt_n.position, hud.prompt_n.size)
		var free: bool = box.position.x >= 156.0 + pad.STICK * pad._scale
		for id in pad.buttons:
			var r: float = pad._radius(id)
			free = free and not box.intersects(Rect2(pad.buttons[id] - Vector2.ONE * r, Vector2.ONE * r * 2.0))
		t.ok(free, "a prompt of %d characters lies clear of the thumb buttons" % text.length())
	hud.prompt("")
	pad.buttons = before
	pad.prompt_band = pad._band(192.0, 142.0)
	await t.frames(2)


## At the end of the overheard talk there is a long two-line caption.
## It must still be legible beside the healing button and the left stick.
func _lesson_card() -> void:
	var raw: Array = g.raw("story.ep1.gossip")
	var last: Dictionary = raw.back()
	var original: float = ui.settings.get_value("touchSize", 1.0)
	var panel = ui.screens.coach
	ui.coach({"who": last.who, "line": last.text, "subtitle": true})
	for k in [0.8, 1.0, 1.15]:
		ui.settings.set_value("touchSize", k)
		await t.frames(5)
		var box: Rect2 = panel.card.get_rect()
		var open: bool = box.position.x > 156.0 + pad.STICK * k
		for id in pad.buttons:
			var r: float = pad._radius(id)
			var centre: Vector2 = pad.buttons[id]
			open = open and not box.intersects(Rect2(centre - Vector2.ONE * r, Vector2.ONE * r * 2.0))
		t.ok(open, "long caption between the controls at scale %.2f" % k)
		t.ok(panel.ln.get_content_height() <= panel.ln.size.y + 1 and panel.ln.position.y + panel.ln.size.y < box.size.y,
			"the full line inside the parchment at scale %.2f" % k)
	ui.coach({})
	ui.settings.set_value("touchSize", original)
	await t.frames(4)
