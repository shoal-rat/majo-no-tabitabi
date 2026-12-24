extends "res://tools/audit/play/lab.gd"
## What she can be doing, for the sweeps that try something in every moment of it: states() = rows of
## [name, how she gets there, how it is ended (or null)].

func states() -> Array:
	return [["stand", _stand], ["run", _run_on], ["jump", _jump], ["fall", _fall], ["glide", _glide], ["broom", _broom], ["boost", _boost],
		["swim", _swim], ["climb", _climb], ["fight", _fight, _peace], ["charge", _charge], ["attack", _attack], ["guard", _guard], ["dodge", _dodge],
		["wheel", _wheel], ["summon", _summon], ["ultimate", _ultimate], ["eat", _eat], ["talk", _talk], ["fade", _fade], ["dead", _dead],
		["stagger", _stagger], ["wind", _wind], ["race", _race, _race_off], ["trial", _trial, _trial_off], ["byway", _byway, _byway_off], ["hold", _hold, _hold_off],
		["shop", _shop], ["learn", _learn], ["paper", _paper], ["card", _card], ["ferry", _ferry],
		["fire", _fire, _fire_off], ["pot", _pot, _fire_off], ["knots", _knots, _fire_off], ["hours", _rest, _fire_off],
		["sledge", _sledge, _sledge_off], ["boat", _boat, _boat_off],
		["rod", _rod, _lens_off], ["choir", _choir, _lens_off], ["comb", _comb, _lens_off]]

var _hearth                 # the fire she sits at
var _mark := ""             # what she is bent over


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
	_read_on()


## Somebody reads on, page after page, once nothing lies over the talk.
func _read_on() -> void:
	for i in 1500:
		if not ui.talking and i > 60:
			return
		if g.mode == "talk" and not ui.is_open and i % 20 == 19 and i > 90:
			ui.input.press("Enter")
		await process_frame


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


## Circling in the warm air over home.
func _wind() -> void:
	var W1 = g.sys("winds")
	var s = W1.spots[0]
	await stand(Vector3(s.at.x, 0.0, s.at.z))
	P.teleport(Vector3(s.at.x + 8.0, W.height_at(s.at.x, s.at.z) + 60.0, s.at.z), false)
	P.mount_broom()
	key("KeyW", true)
	key("KeyA", true)
	await ticks(50)


func _race() -> void:
	var c: Dictionary = g.sys("trials").rings.courses[0]
	await stand(c.rings[0].pos)
	P.teleport(c.rings[0].pos, false)
	P.mount_broom()
	await ticks(6)
	g.sys("trials").rings.begin(c)
	key("KeyW", true)
	await ticks(30)


func _race_off() -> void:
	var R = g.sys("trials").rings
	if R.running() != "":
		R.finish(false)


func _trial() -> void:
	await stand()
	C.trials.start({"pos": P.pos + Vector3(0, 0, 8)})
	await ticks(100)
	P.hp = P.max_hp


func _trial_off() -> void:
	C.trials.abort()
	_peace()


## A byway has just been taken up: its first objective stands.
func _byway() -> void:
	var B = g.sys("byways")
	var id := "loose_pages"
	await stand(B.people.home_of(str(B.quests[id].giver)) + Vector3(1.4, 0, 1.2))
	if not B.runs.has(id):
		B.bstate().get("list", {}).erase(id)
		B.accept(id)
	await ticks(30)


func _byway_off() -> void:
	if g.sys("byways").runs.has("loose_pages"):
		g.sys("byways").leave("loose_pages")


## A log hangs on her star thread.
func _hold() -> void:
	await stand()
	var K = g.sys("craft")
	var log = K.spawn("log", P.pos + Vector3(0, 0.8, 4.0), {})
	await ticks(20)
	K.grab(log)
	key("KeyZ", true)
	await ticks(20)


func _hold_off() -> void:
	var K = g.sys("craft")
	K.drop()
	for p in K.parts.duplicate():
		if p.global_position.distance_to(MEADOW) < 60.0:
			K.remove_part(p)


func _shop() -> void:
	await stand()
	g.sys("collect").shop.open("city")
	await until(func(): return ui.is_open, 2.0)


func _learn() -> void:
	await stand()
	ui.learn_spell({"id": "fire", "level": 2, "name": g.t("ui.menu.spells"), "element": "fire"})
	await until(func(): return ui.ceremony_active, 2.0)


func _paper() -> void:
	await stand()
	ui.show_newspaper()
	await frames(10)


func _card() -> void:
	await stand()
	g.sys("story").layer.kit.time.card({"season": "autumn"})
	await frames(10)


## The shore where the lamp is adrift, Nera speaking.
func _ferry() -> void:
	var f = g.sys("errands").ferry
	await stand(f.home + Vector3.LEFT)
	await until(func(): return g.sys("errands").travellers.is_present("nera"), 8.0)
	g.sys("errands").talk("nera")
	await until(func(): return ui.talking, 2.0)
	_read_on()


## At a fire of her own, asked what she wants to do.
func _fire() -> void:
	await stand()
	_fire_off()
	var F = g.sys("campfire")
	var at: Vector3 = P.pos + Vector3(0, 0, 2.2)
	_hearth = F.add({"id": "sweep", "kind": "camp", "pos": Vector3(at.x, W.height_at(at.x, at.z), at.z)})
	F.sit(_hearth.spot)
	await until(func(): return ui.screens.dialogue.choosing, 6.0)
	_get_up()


## She gets up again once nothing lies over the fire: the last of the things to do.
func _get_up() -> void:
	var F = g.sys("campfire")
	for i in 2400:
		if F.sitting.is_empty():
			return
		if i > 90 and i % 24 == 0 and not ui.is_open and ui.screens.dialogue.choosing:
			ui.input.press("Digit%d" % (4 if g.sys("knots").owned() > 0 else 3))
		await process_frame


func _choose(n: int) -> void:
	ui.input.press("Digit%d" % n)
	await frames(24)


func _pot() -> void:
	for id in ["mushroom", "berry", "fish", "apple"]:
		sv.state.inventory[id] = 4.0
	await _fire()
	await _choose(2)


func _knots() -> void:
	g.sys("knots").give("goose")
	await _fire()
	await _choose(3)


func _rest() -> void:
	await _fire()
	await _choose(1)
	await _choose(1)
	await frames(40)


func _fire_off() -> void:
	if _hearth:
		_hearth.remove()
		_hearth = null


func _peace() -> void:
	C.clear()


## Over the dunes on the sand sledge.
func _sledge() -> void:
	var p = g.sys("regions").place("white_combs")
	var from: Vector2 = p.COURSES[0].from
	await stand(Vector3(from.x, 0.0, from.y))
	await until(func(): return p.sail != null, 12.0)
	if p.sail == null:
		print("[states] sledge: it is not there")
		return
	p._board(0)
	key("KeyW", true)
	await ticks(50)


func _sledge_off() -> void:
	var p = g.sys("regions").place("white_combs")
	if p.sail:
		p.sail.stop("ground")


## In the boat that takes its own way along the coast.
func _boat() -> void:
	var M = g.sys("byways").marks
	M.put("shy_boat", 1, "loose")
	await stand(Vector3(-1190.0, 0.0, 591.4))
	await until(func(): return M.piece("shy_boat", "boat") != null, 12.0)
	var b = M.piece("shy_boat", "boat")
	if b == null:
		print("[states] boat: it is not there")
		return
	b._board()
	await ticks(90)


func _boat_off() -> void:
	var M = g.sys("byways").marks
	var b = M.piece("shy_boat", "boat")
	if b:
		b._leave(false)
	M.drop("shy_boat")


## A piece of the byways' standing things, built, with her in front of it.
func _piece(id: String, k: String, at: Vector3):
	var M = g.sys("byways").marks
	_mark = id
	M.put(id)
	await stand(at)
	await until(func(): return M.piece(id, k) != null, 12.0)
	if M.piece(id, k) == null:
		print("[states] %s: it is not there" % id)
	return M.piece(id, k)


## With the rod over the edge of the cloud, the camera beside her.
func _rod() -> void:
	var p = await _piece("yesterday_rod", "angle", Vector3(675.6, 0.0, -1009.9))
	if p:
		p._start()
		await wait(1.6)


## On the shore, listening to the seals.
func _choir() -> void:
	var p = await _piece("evening_choir", "choir", Vector3(-138.0, 0.0, 736.0))
	if p:
		p._listen()
		await wait(2.0)


## Bent over the glass of the hive.
func _comb() -> void:
	var p = await _piece("bee_pane", "comb", Vector3(-1698.6, 0.0, -172.0))
	if p:
		p._look()
		await wait(1.6)


func _lens_off() -> void:
	load("res://systems/byways/lens.gd").off()
	g.sys("byways").marks.drop(_mark)
