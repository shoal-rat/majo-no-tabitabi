extends Control
## A private viewport above the existing settings sheet. Gameplay remains paused.
const Stage = preload("res://ui/screens/panels/hand_stage.gd")
const Guide = preload("res://ui/widgets/hand_guide.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const T = preload("res://ui/theme/mv_tok.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const STEP := Stage.STEP
const LIMIT := STEP * 4.7
var ui
var inp
var hand
var stage := Stage.new()
var modal := {}
var view := SubViewport.new()
var vista := SubViewport.new()
var score: Label
var message: Label
var guide: Label
var hint: Label
var back
var reset
var card := Guide.new()
var wheel := preload("res://ui/screens/wheel.gd").new()
var cursor := preload("res://ui/widgets/finger_cursor.gd").new()
var lock_target: Node3D
var finger_pick := preload("res://systems/input/finger_pick.gd").new()
var element: Label
var _element := ""
var angle := 0.0
var hits := 0
var total := 0
var chain := 0
var points := 0
var _full := 0.0
var _feedback := 0.0
var _repeat := 0.0
var _manual := false
var _waiting := true
var _pressed_disk: Node3D
var _was_enabled := false
var _shots: Array[Dictionary] = []
var _aim := Vector2.ZERO
var _reticle: Control
var _slips := {}                     # the paper the words stand on: title, score, back, guide
var _closed := false


func open(owner) -> void:
	ui = owner
	inp = G.sys("input")
	hand = inp.hand
	hand.suspend(inp)
	hand.training = true
	hand.pointer.room = self
	_was_enabled = hand.enabled
	name = "HandPractice"
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui.layers.host.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Cache the detailed nebula at display size. Only the stars and passing
	# meteors need to move every frame.
	vista.disable_3d = true
	vista.size = Vector2i(1280,720)
	vista.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vista)
	var sky := ColorRect.new()
	vista.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.material = ShaderMaterial.new()
	sky.material.shader = preload("res://ui/screens/panels/hand_sky.gdshader")
	var stars := TextureRect.new()
	stars.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stars.mouse_filter = MOUSE_FILTER_IGNORE
	stars.texture = vista.get_texture()
	stars.material = ShaderMaterial.new()
	stars.material.shader = preload("res://ui/screens/panels/hand_starlight.gdshader")
	add_child(stars)
	stars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.disable_3d = false
	view.size = Vector2i(1280,720)
	add_child(view)
	view.add_child(stage)
	stage.build()
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.texture = view.get_texture()
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reticle = U.drawer(self, Rect2(), _overlay)
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for k in ["title", "score", "back", "guide"]:
		_slips[k] = MvBox.make(self, "slip" if k == "guide" else "strip")
	var title := U.tlabel(self, "client.range.name", {}, "display", 25, T.INK, 700, 0.14)
	title.position = Vector2(40, 20)
	_slips.title.position = Vector2(16, 14)
	_slips.title.size = title.get_minimum_size() + Vector2(48, 12)
	score = U.label(self, "", "body", 18, T.INK, 600, 0.05)
	U.drawer(_slips.score, Rect2(), _pips).name = "pips"
	message = U.label(self, "", "display", 24, T.STAR, 700, 0.06, true)
	guide = U.label(self, "", "body", 17, T.INK, 500)
	hint = U.label(self, "", "body", 14, T.INK2, 500)
	reset = U.button(self, G.t("client.range.reset"))
	back = U.button(self, G.t("client.range.back"))
	reset.picked.connect(restart)
	back.picked.connect(close)
	for b in [reset, back]:
		b.hovered.connect(func(): b.set_sel(true))
		b.mouse_exited.connect(func(): b.set_sel(false))
	element = U.label(self, "", "display", 18, T.BRASS2, 600, 0.06, true)
	element.position = Vector2(36, 90)
	add_child(wheel)
	wheel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wheel.practice_id = "wind"
	wheel.setup(ui)
	add_child(card)
	cursor.setup(self, card)
	restart()
	resized.connect(_layout)
	_layout()
	modal = {"node":self, "update":_step}
	ui.push_modal(modal)
	ui.input.eat()


func _layout() -> void:
	if not is_inside_tree() or size.x < 1 or size.y < 1:
		return
	var px := size*get_global_transform_with_canvas().get_scale()
	var cap := 1440.0 if _touch() else 1920.0
	view.size = Vector2i(px * minf(1.0, cap / maxf(px.x,px.y)))
	if vista.size != view.size:
		vista.size = view.size
		vista.render_target_update_mode = SubViewport.UPDATE_ONCE
	stage.camera.fov = maxf(55, rad_to_deg(2.0 * atan(0.82 * size.y/size.x)))
	back.position = Vector2(size.x - back.size.x - (77 if OS.has_feature("web") else 26), 16)
	reset.position = Vector2(back.position.x - reset.size.x - 15, 16)
	_slips.back.position = reset.position - Vector2(12, 2)
	_slips.back.size = Vector2(back.position.x + back.size.x + 10, 16 + back.size.y + 4) - _slips.back.position
	for lb in [score, message]:
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.size.x = size.x
	score.position.y = 25
	message.position.y = 97
	guide.position = Vector2(32, size.y-73)
	hint.position = Vector2(32, size.y-42)
	_lay_slips()


# the score and the help change their words: their paper is cut to them
func _lay_slips() -> void:
	var w: float = score.get_minimum_size().x + 64.0
	_slips.score.position = Vector2((size.x - w) * 0.5, 14)
	_slips.score.size = Vector2(w, 62)
	var pips: Control = _slips.score.get_node("pips")
	pips.size = _slips.score.size
	pips.queue_redraw()
	_slips.guide.position = Vector2(14, size.y - 84)
	_slips.guide.size = Vector2(maxf(guide.get_minimum_size().x, hint.get_minimum_size().x) + 40.0, 68)


# five stars of a chain, inked in one by one
func _pips(ci: Control) -> void:
	for i in 5:
		var lit: bool = chain%5 > i or (chain > 0 and chain%5 == 0)
		U.star(ci, Vector2(ci.size.x*.5 + (i-2)*17, 48), 13 if lit else 9, T.WINE if lit else T.a(T.INK2, 0.45))


func _overlay(ci: Control) -> void:
	if wheel.open or hand.pointer.mode == "point":
		return
	var c := _aim
	if lock_target:
		ci.draw_arc(c, 34, 0, TAU, 56, Color("#10223c9c"), 6, true)
		for j in 4:
			ci.draw_arc(c, 34, j*PI/2 - 0.56, j*PI/2 + 0.56, 20, Color("#8dffe1"), 3, true)
	if not stage.active(_nearest()) and _full <= 0.0:
		ci.draw_arc(c,9,0,TAU,32,Color("#ffdea6a6"),1.1,true)
		U.star(ci,c,7,T.STAR)
		return
	var radius := 20.0+4*_full
	var col := T.BRASS2 if _full < 1.0 else Color("#81ffdd")
	ci.draw_arc(c,radius,0,TAU,48,Color("#103655a0"),5,true)
	ci.draw_arc(c,radius,0,TAU,48,T.STAR,1.6,true)
	if _full>0:
		ci.draw_arc(c,radius+4,-PI*0.5,_full*TAU-PI*0.5,50,col,3,true)
	for j in 4:
		var dir := Vector2.RIGHT.rotated(j*PI/2)
		ci.draw_line(c+dir*(radius-4),c+dir*(radius+8),col,2.4,true)
	U.star(ci,c,10,col)


func _update_score() -> void:
	score.text = G.t("client.range.score", {"hit":hits, "total":total, "chain":chain, "points":points})
	_lay_slips()


func restart() -> void:
	hits = 0
	total = 0
	chain = 0
	points = 0
	_feedback = 0
	_repeat = 0
	angle = 0
	lock_target = null
	_manual = false
	_waiting = true
	hand.reset_pose(inp)
	_end_draw()
	_pressed_disk = null
	_shots.clear()
	for orb in stage.orbs:
		orb.visible = false
	stage.reset_targets()
	message.text = ""
	_update_score()
	_sync_element()
	_help()


func _sync_element() -> void:
	if _element == wheel.practice_id:
		return
	_element = wheel.practice_id
	element.text = G.t("client.range.element", {"name":G.t("core.element." + _element)})
	var color: Color = T.EL_COLOR[_element]
	element.add_theme_color_override("font_color", color.lightened(0.25))
	stage.tint_magic(color)


func finger_target(uv: Vector2, previous = null, velocity := Vector2.ZERO):
	if size.y < 1 or size.x < 1 or view.size.y < 1 or view.size.x < 1:
		return null
	finger_pick.begin(size, uv, velocity)
	var best = null
	var at := uv * size
	var scale_uv := size / Vector2(view.size)
	for i in Stage.COUNT:
		if not stage.active(i):
			continue
		var target := stage.targets[i]
		var pos := stage.camera.unproject_position(target.position) * scale_uv
		if not Rect2(Vector2.ZERO, size).has_point(pos):
			continue
		var rim := stage.camera.unproject_position(target.position + Vector3.UP*target.scale.x) * scale_uv
		var radius := pos.distance_to(rim)
		var gap := at.distance_to(pos)
		var keep := is_same(target, previous)
		# Include the outer sigil for assistance only. The physical disk
		# still sets ranking, direct lock and deliberate unlock distance.
		if finger_pick.near(gap, radius * Stage.SIGIL_RADIUS, keep) and finger_pick.offer(pos, gap, radius, keep):
			best = target
	return best


func finger_lock(target) -> bool:
	if not stage.active(stage.targets.find(target)):
		return false
	lock_target = null if target == lock_target else target
	if lock_target:
		angle = Stage.azimuth(stage.targets.find(target))
	_sfx("ui_select" if lock_target else "ui_cancel_soft")
	return lock_target != null


func _touch() -> bool:
	return ui.touch != null or G.quality.get("web_touch", false)


# Touchscreen menus already forward a single, cancellable mouse contact.
# Only a press that started on an active glyph can become a cast.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _closed or not hand.focused or hand.enabled or _manual:
		return
	if event.pressed:
		if event.position.y <= 70:
			return
		_pressed_disk = finger_target(event.position/size)
		if _pressed_disk:
			lock_target = _pressed_disk
			angle = Stage.azimuth(stage.targets.find(_pressed_disk))
	elif _pressed_disk:
		if not event.canceled and stage.active(stage.targets.find(_pressed_disk)) and Rect2(Vector2.ZERO,size).has_point(event.position):
			fire()
		else:
			_end_draw()
		lock_target = null
		_pressed_disk = null


func _help() -> void:
	guide.text = G.t("client.range.touch" if _touch() else ("client.range.guide" if hand.enabled else "client.range.manual"))
	if hand.enabled:
		hint.text = G.t("client.range.finger")
	else:
		hint.text = G.t("client.range.noCam" if _was_enabled else "client.range.safe")
	_lay_slips()


func _end_draw() -> void:
	if _full > 0 and stage.actor:
		stage.actor.stop("upper", 0.12, "cast_channel")
	_full = 0.0


func _charge(dt: float) -> void:
	if _full == 0 and stage.actor:
		stage.actor.play("cast_channel")
	_full = minf(1.0, _full + dt / 0.9)
	message.text = G.t("client.range.full" if _full >= 1.0 else "client.range.charge")
	_feedback = 0.12


func _sfx(id: String) -> void:
	var audio = G.sys("audio")
	if audio:
		audio.sfx(id, {"vol":0.44})


func _nearest() -> int:
	return clampi(roundi(angle/STEP)+4, 0, Stage.COUNT-1)


# The range assists elevation only. The released bearing stays fixed in flight.
func _aim_point(i: int) -> Vector3:
	var t := stage.targets[i].position
	var d := Vector2(t.x,t.z).length() / cos(angle - Stage.azimuth(i))
	return Stage.direction(angle)*d + Vector3.UP*t.y


func fire(repeating := false) -> void:
	var orb: Node3D
	for ball in stage.orbs:
		if not ball.visible:
			orb = ball
			break
	if not orb:
		return
	var charged := _full >= 1.0
	var i := _nearest()
	if repeating:
		if not stage.active(i):
			return
		for inflight in _shots:
			if inflight.index == i:
				return
	var start := Vector3(0,1.19,0) + Stage.direction(angle)*0.7
	if stage.actor:
		var at = stage.actor.bone_pos("handR")
		if at is Vector3:
			start = at
		var clip := "cast_" + _element + ("" if charged else "_q")
		if not stage.actor.has(clip):
			clip = "cast_wind" if charged else "cast_wind_q"
		stage.actor.play("charm_a" if repeating else clip, {"restart":true})
	var end := _aim_point(i)
	orb.position = start
	orb.visible = true
	orb.scale = Vector3.ONE * (1.85 if charged else 1.0)
	orb.look_at(end)
	_shots.append({"orb":orb, "from":start, "to":end, "t":0.0, "dur":start.distance_to(end)/39.0, "index":i, "generation":stage.generation(i), "big":charged})
	_sfx("ui_confirm" if charged else "ui_select")
	_full = 0
	if not repeating:
		_feedback = 0
		message.text = ""


func _impact(shot: Dictionary) -> void:
	var i: int = shot.index
	var target := stage.targets[i]
	var error := target.position.distance_to(shot.to) / target.scale.x
	total += 1
	if shot.generation >= 0 and stage.generation(i) == shot.generation and error <= (1.25 if shot.big else 1.0):
		hits += 1
		chain += 1
		var bull := error <= 0.34
		var add := (100 if bull else 50) + (40 if shot.big else 0) + mini(chain-1, 10)*5
		points += add
		if lock_target == target:
			lock_target = null
		if hand.pointer.candidate == target:
			hand.pointer.interrupt()
		stage.shatter(i, shot.big)
		message.text = G.t("client.range.center" if bull else "client.range.hit", {"points":add})
		_sfx("bell_small" if bull else "ui_confirm")
		if chain%5 == 0:
			_sfx("ui_open")
	else:
		chain = 0
		message.text = G.t("client.range.miss")
	_feedback = 0.85
	_update_score()


func _step(dt: float) -> void:
	var keys = ui.input
	if keys.cancel():
		if wheel.open:
			hand.reset_pose(inp)
			keys.eat()
			return
		close()
		return
	if keys.code_pressed("KeyR"):
		restart()
	var was: String = hand.stage
	var active: bool = hand.enabled
	hand.tick(inp, Time.get_ticks_msec(), true)
	wheel.update(dt)
	_sync_element()
	if active != hand.enabled:
		_help()
	var pose: String = hand.stage
	var aiming: bool = hand.live and (pose == "ready" or pose == "draw" or pose == "repeat")
	if not hand.focused:
		if _pressed_disk:
			lock_target = null
			_pressed_disk = null
		_manual = false
		_waiting = true
		_end_draw()
	elif _pressed_disk != null:
		if stage.active(stage.targets.find(_pressed_disk)):
			_charge(dt)
		else:
			_pressed_disk = null
			_end_draw()
	elif hand.pointer.mode != "":
		_manual = false
		_waiting = true
		_repeat = 0
		_end_draw()
	elif aiming:
		if _manual:
			_end_draw()
			_manual = false
		_waiting = true
		if pose != "repeat":
			_repeat = 0.0
		if not lock_target:
			angle = clampf(hand.bearing,-LIMIT,LIMIT)
		if pose == "draw":
			_charge(dt)
		elif was == "draw" and pose == "ready":
			fire()
		elif pose == "repeat":
			if was == "draw":
				_end_draw()
			_repeat -= dt
			if _repeat <= 0.0:
				fire(true)
				_repeat = 0.34
	else:
		_repeat = 0.0
		if not _manual:
			_end_draw()
		var turn := float(keys.action_held("uiRight"))-float(keys.action_held("uiLeft"))
		if turn != 0.0:
			lock_target = null
		angle = clampf(angle + turn*minf(dt,0.06)*0.78,-LIMIT,LIMIT)
		if not keys.code_held("Space"):
			_waiting = false
			if _manual:
				fire()
				_manual = false
		elif not _waiting:
			_manual = true
			_charge(dt)
	if lock_target:
		angle = Stage.azimuth(stage.targets.find(lock_target))
	stage.animate(dt, angle, _full)
	for i in range(_shots.size()-1,-1,-1):
		var shot: Dictionary = _shots[i]
		shot.t += dt
		shot.orb.position = shot.from.lerp(shot.to,minf(1.0,shot.t/shot.dur))
		if shot.t >= shot.dur:
			shot.orb.visible = false
			_impact(shot)
			_shots.remove_at(i)
	_feedback -= dt
	if _feedback <= 0 and message.text != "":
		message.text = ""
	_aim = stage.camera.unproject_position(_aim_point(_nearest())) * size / Vector2(view.size)
	_reticle.queue_redraw()
	card.refresh(hand,size,size.y-279)
	cursor.refresh(hand)
	keys.eat()


func _suspend() -> void:
	if hand and hand.training:
		hand.suspend(inp)
		hand.pointer.room = null
		hand.training = false


func close() -> void:
	if _closed:
		return
	_closed = true
	_suspend()
	ui.input.eat()
	ui.pop_modal(modal)
	modal.clear()
	queue_free()


func _exit_tree() -> void:
	_suspend()
