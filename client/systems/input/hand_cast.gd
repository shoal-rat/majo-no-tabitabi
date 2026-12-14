extends RefCounted
## Session-only gesture input. A tracked OPEN -> CLOSED -> OPEN, never disappearance,
## counts as a release. Debounce in camera time, independent of gameplay time scale.
const Source = preload("res://systems/input/hand_source.gd")
const Pose = Source.Pose
const LOSS_MS := 250
const HITCH_MS := 550
const POLL_MS := 40

var source = Source.new()
var enabled := false
var live := false
var focused := true
var stage := "waiting"
var _last := -1
var _next := 0
var _since := 0
var _candidate := Source.NONE
var _samples := 0
var _first := 0
var _unclear := -1
var _owned := ""
var _spell = null


func set_enabled(inp, on: bool) -> void:
	enabled = on and source.available()
	if not enabled:
		suspend(inp)


func suspend(inp) -> void:
	if live:
		source.stop()
		live = false
	_cancel(inp)
	stage = "waiting"


func _fail(inp, reason: String) -> void:
	set_enabled(inp, false)
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t("client.hand." + reason))


func _cancel(inp) -> void:
	if _owned != "":
		# sim_up would launch the spell. Cancel only input owned by this controller.
		inp.cancel_touch(_owned)
		if _owned == "cast":
			var spells = G.sys("spells")
			if spells:
				spells.cancel_hand_cast()
		_owned = ""
	_spell = null
	_candidate = Source.NONE
	_samples = 0
	_unclear = -1
	stage = "raise"


func _blocked(inp, spells) -> bool:
	var p = G.sys("player")
	var ui = G.sys("ui")
	var craft = G.sys("craft")
	var combat = G.sys("combat")
	if not p or not spells or not p.control or p.dead or p.state == "climb" or p.dodge_t > 0.0 or p.stun_t > 0.0:
		return true
	if (ui and (ui.wheel_open or not ui.modals.is_empty())) or (craft and craft.busy) or (combat and combat.struggle != null):
		return true
	if inp.held("wheel") or inp.held("guard") or inp.held("dodge") or inp.held("summon") or inp.held("ultimate"):
		return true
	if Input.is_action_pressed("cast") or Input.is_action_pressed("attack") \
			or Input.is_action_just_pressed("cast") or Input.is_action_just_pressed("attack"):
		return true
	if _owned != "cast" and (inp.held("cast") or spells.charging or spells.beaming):
		return true
	return _owned != "attack" and inp.held("attack")


func tick(inp, now: int) -> void:
	if not enabled or not focused or G.mode != "play":
		return
	if not live:
		_first = now
		_last = -1
		_next = now
		stage = "waiting"
		live = true
		if not source.start():
			_fail(inp, "unavailable")
			return
	var spells = G.sys("spells")
	if now - (_last if _last >= 0 else _first) > (2600 if _last >= 0 else 30000):
		_fail(inp, "unavailable")
		return
	var pose := Source.NONE
	if now >= _next:
		_next = now + POLL_MS
		pose = source.read()
		if pose >= Pose.DENIED:
			_fail(inp, "denied" if pose == Pose.DENIED else "unavailable")
			return
	var gap := now - _last
	if _last >= 0 and gap > LOSS_MS:
		# A first spell can stall the renderer while its shaders compile. Only a
		# fresh, identical pose may bridge that hitch. Never accept a release
		# across a gap, and never extend a hold if the camera itself stopped.
		if gap > HITCH_MS or pose == Source.NONE or pose != _candidate:
			_cancel(inp)
	if pose != Source.NONE:
		_last = now
	if _blocked(inp, spells) or (stage == "draw" and _spell != spells.selected):
		_cancel(inp)
		stage = "blocked"
		return
	if pose == Source.NONE:
		return
	if pose == Pose.PREPARING:
		_cancel(inp)
		stage = "prepare"
		return
	if stage == "waiting" or stage == "prepare" or stage == "blocked":
		stage = "raise"
	if pose == Pose.ABSENT or pose == Pose.UNCERTAIN:
		_candidate = Source.NONE
		if _unclear < 0:
			_unclear = now
		if pose == Pose.ABSENT or now - _unclear >= LOSS_MS or stage == "repeat":
			_cancel(inp)
		return
	_unclear = -1
	if _candidate != pose:
		_candidate = pose
		_since = now
		_samples = 1
		if stage == "repeat":
			_cancel(inp)
		return
	_samples += 1
	# A V must be a deliberate hold, not two fingers momentarily raised while closing.
	var delay := 270 if pose == Pose.SPLIT else (165 if stage == "raise" else 85)
	if _samples < 3 or now - _since < delay:
		return
	match stage:
		"raise":
			if pose == Pose.PALM:
				stage = "ready"
		"ready":
			if pose == Pose.SPLIT:
				_owned = "attack"
				inp.sim_down(_owned)
				stage = "repeat"
			elif pose == Pose.FIST:
				_spell = spells.selected
				stage = "draw"
				# Level one and a held object fire on press. Defer that press until
				# the hand opens so lowering a closed fist always cancels safely.
				if _spell != null and spells.level(_spell) >= 2 and spells.holding == null:
					_owned = "cast"
					inp.sim_down(_owned)
		"draw":
			if pose == Pose.PALM:
				if _owned != "":
					inp.sim_up(_owned)
					_owned = ""
				else:
					var action := "attack" if _spell == null else "cast"
					inp.sim_down(action)
					inp.sim_up(action)
				_spell = null
				stage = "ready"
			elif pose == Pose.SPLIT:
				_cancel(inp)
