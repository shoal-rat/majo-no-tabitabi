extends RefCounted
## Session-only gesture input. A tracked OPEN -> CLOSED -> OPEN, never disappearance,
## counts as a release. Debounce in camera time, independent of gameplay time scale.
const Source = preload("res://systems/input/hand_source.gd")
const Pose = Source.Pose
const LOSS_MS := 250
const HITCH_MS := 550
const DRAW_HITCH_MS := 850
const VIDEO_CALLBACK_MS := 180
const FIST_CALLBACK_MS := 350
const POLL_MS := 40
const SPLIT_RETURN_MS := 800

var source = Source.new()
var pointer := preload("res://systems/input/hand_pointer.gd").new()
var enabled := false
var live := false
var focused := true
var stage := "waiting"
var training := false
var bearing := 0.0
var _steered := 0.0
var _freeze_to := 0
var _await_frame_to := 0
var _last := -1
var _next := 0
var _since := 0
var _candidate := Source.NONE
var _samples := 0
var _first := 0
var _unclear := -1
var _split_return_to := 0
var _selected_tip := Vector2.ZERO
var _after_selection := false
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
	reset_pose(inp)
	stage = "waiting"


func _fail(inp, reason: String) -> void:
	set_enabled(inp, false)
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t("client.hand." + reason))


func _cancel_action(inp) -> void:
	if _owned != "":
		# sim_up would launch the spell. Cancel only input owned by this controller.
		inp.cancel_touch(_owned)
		if _owned == "cast":
			var spells = G.sys("spells")
			if spells:
				spells.cancel_hand_cast()
		_owned = ""
	_spell = null


func reset_pose(inp) -> void:
	pointer.clear()
	_cancel_action(inp)
	bearing = 0.0
	_steered = 0.0
	_freeze_to = 0
	_await_frame_to = 0
	_candidate = Source.NONE
	_samples = 0
	_unclear = -1
	_split_return_to = 0
	_after_selection = false
	stage = "raise"


func finger_visible() -> bool:
	return _candidate == Pose.UPRIGHT or _candidate == Pose.POINTING


func raise_hint() -> String:
	if _split_return_to > 0:
		return "split"
	match _candidate:
		Pose.PALM:
			return "steady"
		Pose.UPRIGHT:
			return "wheelHold"
		Pose.POINTING:
			return "pointHold"
		Pose.FIST, Pose.SPLIT:
			return "spread"
	return source.hint


func _blocked(inp, spells) -> bool:
	var p = G.sys("player")
	var ui = G.sys("ui")
	var craft = G.sys("craft")
	var combat = G.sys("combat")
	if not p or not spells or not p.control or p.dead or p.state == "climb" or p.dodge_t > 0.0 or p.stun_t > 0.0:
		return true
	if (ui and ((ui.wheel_open and not pointer.owns_wheel()) or not ui.modals.is_empty())) or (craft and craft.busy) or (combat and combat.struggle != null):
		return true
	if inp.held("wheel") or inp.held("lock") or inp.held("guard") or inp.held("dodge") or inp.held("summon") or inp.held("ultimate"):
		return true
	if Input.is_action_pressed("cast") or Input.is_action_pressed("attack") \
			or Input.is_action_just_pressed("cast") or Input.is_action_just_pressed("attack"):
		return true
	if _owned != "cast" and (inp.held("cast") or spells.charging or spells.beaming):
		return true
	return _owned != "attack" and inp.held("attack")


# Palm roll is an absolute offset from the view where the open hand armed.
# Consume its change once. Lowering the hand leaves the final view in place.
func take_turn() -> float:
	var delta := bearing - _steered
	_steered = bearing
	return delta


func _steer(now: int, gap: int) -> void:
	if now < _freeze_to or not is_finite(source.roll):
		return
	var angle: float = source.roll
	var want := deg_to_rad(signf(angle) * minf(48.0, maxf(0.0, absf(angle) - 4.0) * 1.65))
	bearing = lerpf(bearing, want, 1.0 - exp(-0.016 * clampi(gap, 1, 100)))


func tick(inp, now: int, in_range := false) -> void:
	if not enabled or not focused or training != in_range or (not in_range and G.mode != "play"):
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
	var held_fist: bool = stage == "draw" and _candidate == Pose.FIST and _samples >= 3 and _spell != "sun"
	var draw_hitch := now < _await_frame_to
	if now >= _next:
		var late := now - _next
		# Physics can poll once between a fresh frame and the render stall.
		# Repeated misses before the stall do not qualify for recovery.
		var recent := _next - POLL_MS - _last < 120
		if late > 120 and recent and held_fist:
			draw_hitch = true
		_next = now + POLL_MS
		pose = source.read()
		# Physics can run several times before the next video callback.
		# Bound the wait in real time, including the stall itself.
		if pose != Source.NONE:
			_await_frame_to = 0
		elif draw_hitch and _await_frame_to == 0:
			_await_frame_to = mini(now + VIDEO_CALLBACK_MS, _last + DRAW_HITCH_MS)
		if pose >= Pose.DENIED and pose <= Pose.STOPPED:
			_fail(inp, "denied" if pose == Pose.DENIED else "unavailable")
			return
	var gap := now - _last
	if _last >= 0 and gap > LOSS_MS:
		# A confirmed palm may wait for a late close only when the camera
		# checks the new fist against its last centre and scale. The fresh
		# close starts a new dwell. A release must never cross a gap.
		var open_hand := stage == "ready" and _candidate == Pose.PALM and _samples >= 3
		var close: bool = open_hand and pose == Pose.FIST and source.late_close and gap <= FIST_CALLBACK_MS
		var pending := (held_fist or open_hand) and _await_frame_to == 0 and gap < FIST_CALLBACK_MS
		var waiting := pose == Source.NONE and (pending or now < _await_frame_to)
		var limit := DRAW_HITCH_MS if draw_hitch else HITCH_MS
		if gap > limit or (not waiting and not close and (pose == Source.NONE or pose != _candidate)):
			reset_pose(inp)
		elif pointer.mode != "":
			# The hand can keep pointing after a hitch, but time spent off camera
			# must never confirm a selection or change the current target.
			pointer.interrupt()
		elif _candidate == Pose.UPRIGHT or _candidate == Pose.POINTING:
			reset_pose(inp)
	if pose != Source.NONE:
		_last = now
	if not training and (_blocked(inp, spells) or (stage == "draw" and _spell != spells.selected)):
		reset_pose(inp)
		stage = "blocked"
		return
	if pointer.mode == "choose" and not pointer.owns_wheel():
		reset_pose(inp)
	if pose == Source.NONE:
		return
	if pose == Pose.PREPARING:
		reset_pose(inp)
		stage = "prepare"
		return
	if stage == "waiting" or stage == "prepare" or stage == "blocked":
		stage = "raise"
	# Closing the two fingers ends repeat immediately. An observed pair
	# can reopen into a *new* V dwell, never into a charge or target lock.
	if pose == Pose.JOINED:
		if stage == "repeat" and gap <= LOSS_MS:
			reset_pose(inp)
			_split_return_to = now + SPLIT_RETURN_MS
		elif _candidate != Source.NONE or now > _split_return_to or gap > LOSS_MS:
			reset_pose(inp)
		return
	if _split_return_to > 0 and (pose != Pose.SPLIT or gap > LOSS_MS \
			or (now > _split_return_to and _candidate != Pose.SPLIT)):
		_split_return_to = 0
	if pose == Pose.ABSENT or pose == Pose.UNCERTAIN:
		pointer.interrupt()
		_samples = 0
		_after_selection = false
		_candidate = Source.NONE
		if _unclear < 0:
			_unclear = now
		if pose == Pose.ABSENT or now - _unclear >= LOSS_MS:
			reset_pose(inp)
		elif stage == "repeat":
			# Stop immediately on ambiguity. A steady V can requalify in
			# the same armed session without a second open palm.
			_cancel_action(inp)
			stage = "ready"
		return
	_unclear = -1
	var index := pose == Pose.UPRIGHT or pose == Pose.POINTING
	if pointer.mode != "":
		if index and source.tip.is_finite():
			_candidate = pose
			# After choosing an element the player can reach out to a
			# different part of the guide. Never reuse the sector dwell.
			if pointer.mode == "selected":
				if pose != Pose.POINTING or source.tip.distance_to(_selected_tip) < 0.16 or gap > LOSS_MS:
					_samples = 0
					return
				if _samples == 0:
					_since = now
				_samples += 1
				if _samples >= 3 and now - _since >= 225:
					pointer.begin(false, source.tip, now, source.palm_radius, source.eyes)
					stage = pointer.mode if pointer.mode != "" else "raise"
				return
			pointer.step(source.tip, now, source.eyes)
			if pointer.mode == "selected":
				_selected_tip = source.tip
				_samples = 0
			stage = pointer.mode if pointer.mode != "" else "raise"
			return
		# A folded finger cannot double as the beginning of a cast.
		var confirmed := pointer.has_selection()
		reset_pose(inp)
		if pose != Pose.PALM:
			return
		_after_selection = confirmed and gap <= LOSS_MS
	if index:
		_after_selection = false
		if stage == "repeat" or not source.tip.is_finite():
			reset_pose(inp)
			return
		if stage == "draw":
			# The index may appear a frame before the other fingers unfold.
			# A sustained pointer cancels the hold without firing it.
			if _candidate == Pose.UPRIGHT or _candidate == Pose.POINTING or _spell == "sun":
				reset_pose(inp)
			else:
				_candidate = pose
			return
		if pose != _candidate:
			_candidate = pose
			_samples = 1
			_since = now
			return
		_samples += 1
		# Let a close fingertip settle before using its height as the
		# horizon. The mirror still follows the very first observation.
		var settle := 165 if source.palm_radius > 0.12 else 105
		if _samples >= 3 and now - _since >= (225 if pose == Pose.UPRIGHT else settle):
			pointer.begin(pose == Pose.UPRIGHT, source.tip, now, source.palm_radius, source.eyes)
			stage = pointer.mode if pointer.mode != "" else "raise"
		return
	# Count a measured close at the end of the palm hold, regardless of
	# how many extra palm frames fit before it. A confirmed element or
	# active lock permits a shorter palm. Never shorten the fist or release.
	if stage == "raise" and pose == Pose.FIST and _candidate == Pose.PALM and _samples >= 2:
		var age := now - _since
		var held := age >= 165 and age - gap >= 75 and gap <= 125
		var follow := _after_selection and age >= 110 and age - gap >= 50 and gap <= 90
		if age <= LOSS_MS and (held or follow):
			stage = "ready"
	if pose != Pose.PALM:
		_after_selection = false
	# Closing the hand or spreading it for release must not jerk aim off the target.
	if (stage == "ready" and pose == Pose.PALM) or (stage == "repeat" and pose == Pose.SPLIT):
		_steer(now, gap)
	if _candidate != pose:
		_candidate = pose
		_since = now
		_samples = 1
		if stage == "repeat":
			reset_pose(inp)
		return
	_samples += 1
	# A V must be a deliberate hold, not two fingers momentarily raised while closing.
	var delay := 270 if pose == Pose.SPLIT else (165 if stage == "raise" else 85)
	if _samples < 3 or now - _since < delay:
		return
	if pose == Pose.SPLIT and (stage == "ready" or stage == "draw" or _split_return_to > 0):
		_split_return_to = 0
		# Opening two fingers from a closed hand is a natural way to make
		# a V. Cancel the charge without an up edge before starting attack.
		_cancel_action(inp)
		if not training:
			_owned = "attack"
			inp.sim_down(_owned)
		stage = "repeat"
		return
	match stage:
		"raise":
			if pose == Pose.PALM:
				stage = "ready"
				_steer(now, gap)
		"ready":
			if pose == Pose.FIST:
				stage = "draw"
				if training:
					return
				_spell = spells.selected
				# Level one and a held object fire on press. Defer that press until
				# the hand opens so lowering a closed fist always cancels safely.
				if _spell != null and spells.level(_spell) >= 2 and spells.holding == null:
					_owned = "cast"
					inp.sim_down(_owned)
		"draw":
			if pose == Pose.PALM:
				stage = "ready"
				_freeze_to = now + (90 if training else 380)
				if training:
					return
				if _owned != "":
					inp.sim_up(_owned)
					_owned = ""
				else:
					var action := "attack" if _spell == null else "cast"
					inp.sim_down(action)
					inp.sim_up(action)
				_spell = null
