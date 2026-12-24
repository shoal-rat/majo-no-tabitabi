extends "res://tools/audit/play/lab.gd"
## Every page in every state: in each of her states each page key is pressed, keys are mashed on the page, it is closed by
## Esc, and the game must be as it was: mode, control, pause, time scale, bars, camera, sound; then she must walk.

const KEYS := ["Escape", "KeyM", "KeyJ", "KeyB", "pad:Start", "pad:Back"]
const MASH := ["KeyW", "KeyS", "KeyA", "KeyD", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Enter", "Space", "KeyE", "KeyQ",
	"KeyF", "KeyX", "Equal", "Minus", "PageUp", "PageDown", "KeyG", "KeyZ", "KeyR", "KeyT", "KeyC", "ShiftLeft", "Backspace", "Digit1", "Digit2",
	"Digit3", "Digit4", "Digit5", "F1", "KeyM", "KeyJ", "KeyB"]


func sweep() -> void:
	await rich()
	C.camps_enabled = false
	for row in [
		["stand", _stand], ["run", _run_on], ["jump", _jump], ["fall", _fall], ["glide", _glide], ["broom", _broom], ["boost", _boost],
		["swim", _swim], ["climb", _climb], ["fight", _fight], ["charge", _charge], ["attack", _attack], ["guard", _guard], ["dodge", _dodge],
		["wheel", _wheel], ["summon", _summon], ["ultimate", _ultimate], ["eat", _eat], ["talk", _talk], ["fade", _fade], ["dead", _dead],
		["stagger", _stagger]]:
		if not picked(row[0]):
			continue
		var n0 := findings.size()
		for k in KEYS:
			await _one(row[0], row[1], k)
		await _walks(row[0])
		print("[pages] %s: %d" % [row[0], findings.size() - n0])


func _press(k: String) -> void:
	if k.begins_with("pad:"):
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
	if mode == "play" and not opened and not (name in ["wheel"]):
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
	if ui.is_open or ui._menu_depth > 0:
		found("%s + %s: a page stays (modals %d, depth %d, mode %s)" % [name, k, ui.modals.size(), ui._menu_depth, g.mode])
		ui._discard_modals()
		ui._menu_depth = 0
		g.mode = "play"
	keys_up()
	await until(func(): return g.mode in ["play"] and not ui.talking and not S.busy, 9.0)
	await wait(1.2)
	var b := snapshot()
	var d := differ(a, b, ["wheel"] + (["mode", "control", "talk", "lp"] if name in ["talk", "dead", "fade"] else []))
	if name in ["wheel", "attack", "fight", "ultimate", "summon", "stagger", "charge"]:
		d = differ(a, b, ["wheel", "scale", "lp"])
	if d != "":
		found("%s + %s: %s" % [name, k, d])
	if g.mode != "play" or Engine.time_scale != 1.0 or paused:
		found("%s + %s: afterwards mode %s, time scale %.2f, paused %s" % [name, k, g.mode, Engine.time_scale, paused])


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


# ---- her states -----------------------------------------------------------------------------------------------------------

func _stand() -> void:
	await stand()


func _run_on() -> void:
	await stand()
	key("KeyW", true)
	key("ShiftLeft", true)
	await ticks(30)


func _jump() -> void:
	await stand()
	await tap("Space", 3, 0)
	await ticks(6)


func _fall() -> void:
	await stand(Vector3(MEADOW.x, W.height_at(MEADOW.x, MEADOW.z) + 40.0, MEADOW.z))
	await _air(30.0)


func _air(h: float) -> void:
	P.teleport(Vector3(MEADOW.x, W.height_at(MEADOW.x, MEADOW.z) + h, MEADOW.z), false)
	await ticks(16)


func _glide() -> void:
	await stand()
	await _air(60.0)
	key("Space", true)
	await ticks(40)
	if P.state != "glide":
		print("[pages] glide: she is in state ", P.state)


func _broom() -> void:
	await stand()
	await tap("KeyF")
	key("KeyW", true)
	key("Space", true)
	await ticks(90)
	key("Space", false)
	await ticks(10)
	if not P.on_broom:
		print("[pages] broom: she is in state ", P.state)


func _boost() -> void:
	await _broom()
	key("ShiftLeft", true)
	await ticks(50)


func _swim() -> void:
	await stand(Vector3(2446.0, 0.6, -277.0))
	await until(func(): return P.state == "swim", 4.0)
	key("KeyW", true)
	await ticks(20)
	if P.state != "swim":
		print("[pages] swim: she is in state ", P.state)


func _climb() -> void:
	await stand()
	var o: Vector3 = P.use_arena()
	P.teleport(o + Vector3(23.2, 2, 0))
	P.yaw = PI / 2
	cam.set_behind(PI / 2)
	cam.snap()
	key("KeyW", true)
	await ticks(68)
	if P.state != "climb":
		print("[pages] climb: she is in state ", P.state)


func _wolf():
	C.clear()
	var w = C.spawn("wolf", P.pos + Vector3(5.0, 0.0, 0.0), {"persistent": true, "no_appear": true})
	w.aggro = true
	return w


func _fight() -> void:
	await stand()
	_wolf()
	await ticks(20)
	await tap("KeyT")
	key("Mouse0", true)
	await ticks(12)
	P.hp = P.max_hp


func _charge() -> void:
	await stand()
	await tap("Digit1")
	key("Mouse2", true)
	await ticks(40)


func _attack() -> void:
	await stand()
	key("Mouse0", true)
	await ticks(9)


func _guard() -> void:
	await stand()
	key("KeyR", true)
	await ticks(14)


func _dodge() -> void:
	await stand()
	key("KeyW", true)
	await ticks(5)
	key("KeyQ", true)
	await ticks(4)


func _wheel() -> void:
	await stand()
	key("Tab", true)
	await frames(12)


func _summon() -> void:
	await stand()
	await tap("KeyZ")
	await ticks(8)


func _ultimate() -> void:
	await stand()
	sv.state["gauge"] = 100.0
	await tap("KeyG")
	await ticks(8)


func _eat() -> void:
	await stand()
	P.hp = 30.0
	await tap("KeyX")


func _talk() -> void:
	await stand()
	(func(): await S.dialogue.play([{"who": "narrator", "text": "……"}, {"who": "elaina", "text": "……？"}], {"id": "audit_pages"})).call()
	await until(func(): return ui.talking, 3.0)
	# it reads itself on once the page has gone
	(func():
		for i in 900:
			if not S.dialogue.active:
				return
			if g.mode == "talk" and not ui.is_open and i % 20 == 19 and i > 90:
				ui.input.press("Enter")
			await process_frame).call()


func _fade() -> void:
	await stand()
	(func():
		await ui.fade(1.0, 0.8)
		await ui.fade(0.0, 0.8)).call()
	await frames(16)


func _dead() -> void:
	await stand()
	P.take_damage(9999.0)
	await ticks(12)


func _stagger() -> void:
	await stand()
	P.take_damage(30.0, {"from": P.pos + Vector3(2, 0, 0), "knock": 8.0})
	await ticks(6)
