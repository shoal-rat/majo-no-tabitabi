extends "res://tools/audit/play/states.gd"
## Every page in every state: in each of her states each page key is pressed, keys are mashed on the page, it is closed by
## Esc, and the game must be as it was: mode, control, pause, time scale, bars, camera, sound; then she must walk.

const KEYS := ["Escape", "KeyM", "KeyJ", "KeyB", "pad:Start", "pad:Back"]
const MASH := ["KeyW", "KeyS", "KeyA", "KeyD", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Enter", "Space", "KeyE", "KeyQ",
	"KeyF", "KeyX", "Equal", "Minus", "PageUp", "PageDown", "KeyG", "KeyZ", "KeyR", "KeyT", "KeyC", "ShiftLeft", "Backspace", "Digit1", "Digit2",
	"Digit3", "Digit4", "Digit5", "F1", "KeyM", "KeyJ", "KeyB"]

const ENDS := ["talk", "dead", "fade", "wheel", "shop", "learn", "paper", "card", "ferry", "fire", "pot", "knots", "hours"]     # over once the page is shut


func sweep() -> void:
	await rich()
	C.camps_enabled = false
	for row in states():
		if not picked(row[0]):
			continue
		var n0 := findings.size()
		for k in KEYS + ["focus"]:
			await _one(row[0], row[1], k)
			keys_up()
			if row.size() > 2:
				row[2].call()
		await _walks(row[0])
		print("[pages] %s: %d" % [row[0], findings.size() - n0])


func _press(k: String) -> void:
	if k == "focus":              # another window for a moment
		root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		await frames(4)
		root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	elif k.begins_with("pad:"):
		await pad_tap(JOY_BUTTON_START if k == "pad:Start" else JOY_BUTTON_BACK, 0)
	else:
		await tap(k, 2, 0)


func _one(name: String, state: Callable, k: String) -> void:
	await state.call()
	var a := snapshot()
	var mode: String = g.mode
	await _press(k)
	await frames(6)
	var opened: bool = ui.menu_open
	if mode == "play" and not opened and k != "focus" and not (name in ["wheel", "learn"]):
		found("%s + %s: no page opens (mode %s)" % [name, k, g.mode])
	if opened:
		var before := {"set": sv.settings.duplicate(true), "state": sv.state.duplicate(true)}
		for i in 14:
			await tap(MASH[rng.randi() % MASH.size()], 1 + rng.randi() % 3, 1 + rng.randi() % 5)
			if not ui.is_open:
				break
		await _shut()
		# what the mashing may have bought, worn or set goes back
		sv.settings = before.set
		g.emit("settings:changed", sv.settings)
	elif name in ENDS:
		await _shut()
	await until(func(): return not ui.is_open and ui._menu_depth == 0, 3.0)
	if ui.is_open or ui._menu_depth > 0:
		found("%s + %s: a page stays (modals %d, depth %d, mode %s)" % [name, k, ui.modals.size(), ui._menu_depth, g.mode])
		ui._discard_modals()
		ui._menu_depth = 0
		g.mode = "play"
	keys_up()
	await until(func(): return g.mode in ["play"] and not ui.talking and not S.busy, 9.0)
	await wait(1.2)
	var b := snapshot()
	var d := differ(a, b, ["wheel"] + (["mode", "control", "talk", "modals", "depth", "paused", "scale", "muffled", "cine", "letterbox"] if name in ENDS else []))
	if d != "":
		found("%s + %s: %s" % [name, k, d])
	if g.mode != "play" or Engine.time_scale != 1.0 or paused or b.muffled or b.cine and not a.cine or b.letterbox:
		found("%s + %s: afterwards mode %s, time scale %.2f, paused %s, %s" % [name, k, g.mode, Engine.time_scale, paused, b])


## Esc until every page is gone (a key capture, a sheet and a question each take one).
func _shut() -> void:
	keys_up()
	for i in 8:
		if not ui.is_open:
			return
		await tap("Escape", 2, 14)


## After it all she walks: forward for a second.
func _walks(name: String) -> void:
	await stand()
	await wait(0.4)
	var a: Vector3 = P.pos
	key("KeyW", true)
	await ticks(60)
	key("KeyW", false)
	if P.pos.distance_to(a) < 3.0:
		found("%s: afterwards she does not walk (%.1f m, control %s, mode %s, state %s, lock %.2f)" % [name, P.pos.distance_to(a), P.control, g.mode, P.state, P.lock_t])
	await ticks(20)
