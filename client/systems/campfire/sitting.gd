extends RefCounted
## What happens while she sits at a fire (campfire.gd sit()). A short dark and she is down on the mat, the kettle steaming, the
## land before her; something goes through her head; then she lets the hours go by, cooks, changes a knot or gets up. The
## hours pass before her eyes (byways.rest() with _hours()): the light walks round, at night the stars draw threads.
## Her body stays where she stood; only what is drawn of her sits (player.stage_seat). Everything here is undone by _up().

const Props := preload("res://systems/campfire/props.gd")
const Brews := preload("res://systems/campfire/brews.gd")
const Thoughts := preload("res://systems/campfire/thoughts.gd")
const Guest := preload("res://systems/campfire/guest.gd")
const Threads := preload("res://systems/campfire/star_threads.gd")
const Dial := preload("res://systems/campfire/dial.gd")
const Steam := preload("res://systems/regions/steam.gd")
const Pot := preload("res://ui/screens/pot.gd")
const U := Vector3.UP
const HOUR_SEC := 0.62         # s an hour takes to go by ..
const LAPSE := Vector2(3.6, 7.5)      # .. and all of them at least and at most
const EYE := Vector3(-1.25, 1.14, -4.45)      # the camera, in the fire's frame
const LEFT := 0.245            # rad it looks to her side of the view
const ROOF := 0.9              # m above or below her seat: she came in over the roof beside the fire and gets up on the ground

var F
var o: Dictionary
var P
var W
var ui
var cam
var alive := true
var b := Basis()               # +z the view over the fire
var seat := Vector3.ZERO
var _side := 1.0               # -1: she sits on the other side of it
var guest
var _sat := false
var rng := RandomNumberGenerator.new()
var _mat: MeshInstance3D
var _steam: MultiMeshInstance3D
var _threads: Threads
var _eye := [Vector3.ZERO, Vector3.ZERO]      # beside her, and lower down with more sky
var _aim := [Vector3.ZERO, Vector3.ZERO]
var _sky := 0.0                # 0 at the fire .. 1 up at the sky
var _sky_to := 0.0
var _t := 0.0


func _init(f, spot: Dictionary) -> void:
	F = f
	o = spot
	P = G.sys("player")
	W = G.sys("world")
	ui = G.sys("ui")
	cam = G.sys("camera")
	rng.randomize()


func run() -> void:
	var au = G.sys("audio")
	if au:
		au.sfx("cloth_rustle", {"pos": P.pos, "vol": 0.6})
	G.mode = "cutscene"
	await ui.fade(1.0, 0.28)
	if not alive:
		return
	if not _down():
		await _up()
		return
	await _wait(0.12)
	if au:
		au.sfx("bubble", {"pos": o.pos, "vol": 0.35, "pitch": 0.8, "delay": 0.3})
	await ui.fade(0.0, 0.7)
	var said := _greet()
	while alive:
		var ways := [["cook", G.t("campfire.do.cook")]]
		var B = G.sys("byways")
		if B and not B.sun_stands():
			ways.push_front(["rest", G.t("campfire.do.rest")])
		var K = G.sys("knots")
		if K and K.owned() > 0:
			ways.append(["knots", G.t("campfire.do.knots")])
		ways.append(["up", G.t("campfire.do.up")])
		var i: int = await ui.line({"name": "", "text": said, "choices": ways.map(func(w): return w[1])})
		if not alive:
			return
		match ways[i][0] if i >= 0 else "up":
			"rest":
				said = await _rest(said)
			"cook":
				said = await _cook(said)
			"knots":
				await K.open()
			_:
				break
	if alive:
		await _up()


## The save is being left or the fire taken away: everything back at once.
func abort() -> void:
	if not alive:
		return
	alive = false
	Pot.shut()
	var K = G.sys("knots")
	if K:
		K.shut()
	ui.cancel_dialogue()
	ui.fade(0.0, 0.0)
	_undo()


func update(dt: float) -> void:
	_t += dt
	_sky = lerpf(_sky, _sky_to, 1.0 - exp(-dt * 1.3))
	if guest:
		guest.update(dt)
		if guest.node == null:
			guest = null


# ---- down and up -------------------------------------------------------------------------------------------------------

func _down() -> bool:
	_choose()
	if not P.stage_seat(seat, _facing(), true):
		return false
	_sat = true
	if not o.get("mat", false):
		_mat = MeshInstance3D.new()
		_mat.mesh = Props.piece("mat")
		_mat.material_override = W.details.material()
		G.world_root.add_child(_mat)
		_mat.global_transform = Transform3D(b, seat)
	var spout: Vector3 = o.get("spout", o.pos + U * 0.7)
	_steam = Steam.plumes([[spout, 1.0, 9]], Steam.material(0.95, Vector2(0.020, 0.15), 0.34, 0.30, 0.34), 7)
	G.world_root.add_child(_steam)
	cam.rig = _pose
	if ui:
		ui.letterbox(true)
	var land := Thoughts.land(o.pos)
	var kind := Guest.pick(land, _night() > 0.4, rng)
	if kind != "" and rng.randf() < 0.75:
		guest = Guest.come(kind, o.pos, Basis(b.x * _side, U, b.z))
	return true


## Turned to the fire, a little out to the view.
func _facing() -> float:
	var to_fire := atan2(o.pos.x - seat.x, o.pos.z - seat.z)
	return to_fire + angle_difference(to_fire, b.get_euler().y) * 0.2


func _up() -> void:
	if guest:
		guest.leave()
	await ui.fade(1.0, 0.25)
	if not alive:
		return
	_undo()
	if _sat and absf(P.pos.y - seat.y) > ROOF:
		P.put(seat + U * 0.05)
	await _wait(0.08)
	await ui.fade(0.0, 0.45)


func _undo() -> void:
	P.stage_seat()
	cam.rig = null
	if o.pos.distance_to(P.pos) > 0.3:
		cam.set_behind(b.get_euler().y)
	cam.snap()
	ui.letterbox(false)
	for n in [_mat, _steam, _threads]:
		if n and is_instance_valid(n):
			n.queue_free()
	if guest:
		guest.free_now()
		guest = null
	if G.mode in ["cutscene", "talk"]:
		G.mode = "play"


## Where the view goes and on which side of the fire she sits: the way the place says, else the widest there is.
func _choose() -> void:
	var yaw: float = o.out if o.has("out") else widest(o.pos)
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, PI]:
		for s: float in ([float(o.side)] if o.has("side") else [1.0, -1.0]):
			b = Basis(U, yaw + turn)
			_side = s
			seat = _at(Props.SEAT, 0.0)
			if absf(seat.y - o.pos.y) > 0.5 or not W.fit(seat, 0.35, 1.3):
				continue
			for eye: Vector3 in [_at(EYE, 0.5), _at(EYE * Vector3(0.85, 1.0, 0.78), 0.5)]:
				if not cam.dialogue_blocked(seat + U * 0.9, eye):
					_look(eye)
					return
	b = Basis(U, yaw)
	_side = 1.0
	seat = _at(Props.SEAT, 0.0)
	_look(_at(EYE * Vector3(0.6, 1.2, 0.6), 0.5))


## v in the fire's frame (x turned over when she sits on its other side), at least `low` above the ground; low 0: on it.
func _at(v: Vector3, low: float) -> Vector3:
	var p: Vector3 = o.pos + b * Vector3(v.x * _side, v.y, v.z)
	var h: float = W.height_at(p.x, p.z)
	p.y = maxf(p.y, h + low) if low > 0.0 else h
	return p


## Beside her: she on the left, the fire in the middle, room for what she may choose on the right. While the hours go by lower
## down and up at the sky.
func _look(eye: Vector3) -> void:
	_eye[0] = eye
	_eye[1] = eye + b * Vector3(0.0, 0.0, -0.25)
	_eye[1].y = maxf(W.height_at(_eye[1].x, _eye[1].z) + 0.42, eye.y - 0.34)
	_aim[0] = eye + _way(LEFT, -0.085) * 10.0
	_aim[1] = _eye[1] + _way(LEFT * 0.8, 0.155) * 10.0


## Out over the fire, `left` rad to her side of it and `up` rad.
func _way(left: float, up: float) -> Vector3:
	return b * Vector3(sin(left) * _side * cos(up), sin(up), cos(left) * cos(up))


## The direction in which one sees furthest from p, the sun or the moon in it if that costs little.
static func widest(p: Vector3) -> float:
	var W = G.sys("world")
	var sky = G.sys("sky")
	var best := 0.0
	var top := -INF
	var sun := Vector3.ZERO
	if sky:
		sun = sky.sun_dir if sky.sun_dir.y > -0.05 else sky.moon_dir
	var from := p + U * 1.2
	var q := PhysicsRayQueryParameters3D.create(from, from, 1)
	var space: PhysicsDirectSpaceState3D = G.sys("player").body.get_world_3d().direct_space_state
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(sin(a), 0, cos(a))
		var rise := -0.2
		for r: float in [8.0, 20.0, 45.0, 100.0, 220.0, 500.0]:
			rise = maxf(rise, (W.height_at(p.x + d.x * r, p.z + d.z * r) - from.y) / r)
		q.to = from + d * 30.0
		var hit := space.intersect_ray(q)
		var score := -rise * 2.0 - (1.2 * (1.0 - from.distance_to(hit.position) / 30.0) if hit else 0.0) + 0.16 * maxf(0.0, d.dot(sun))
		if score > top:
			top = score
			best = a
	return best


func _pose(c: Camera3D, _dt: float) -> bool:
	var k := _sky * _sky * (3.0 - 2.0 * _sky)
	var drift := Vector3(0.05 * sin(_t * 0.23), 0.03 * sin(_t * 0.31), 0.0)
	c.global_position = (_eye[0] as Vector3).lerp(_eye[1], k) + b * drift + b * Vector3(0.0, 0.0, 0.22 * (1.0 - exp(-_t * 0.08)))
	c.look_at((_aim[0] as Vector3).lerp(_aim[1], k), U)
	c.fov = lerpf(43.0, 60.0, k)
	return true


# ---- what she does ------------------------------------------------------------------------------------------------------

func _greet() -> String:
	if o.get("hint", "") != "":
		var read: Array = F.cstate().get_or_add("read", [])
		if not read.has(o.hint):
			read.append(o.hint)
			return G.t("campfire.lid", {"text": G.t("campfire.hint." + o.hint)})
	if F.cup():
		_warm()
		return G.t("campfire.cup.%d" % (rng.randi() % 4))
	return Thoughts.one(F.cstate(), o, rng)


func _warm() -> void:
	var fx = G.sys("fx")
	if fx:
		fx.burst("steam", o.get("spout", o.pos + U * 0.7), {"scale": 0.5})
	var au = G.sys("audio")
	if au:
		au.sfx("heal", {"pos": seat, "vol": 0.45})


func _rest(said: String) -> String:
	var B = G.sys("byways")
	var list := Brews.rests(B.hour())
	var names := list.map(func(r): return G.t("campfire.until." + r[0]))
	var i: int = await ui.line({"name": "", "text": G.t("campfire.until.ask"), "choices": names + [G.t("campfire.until.not")]})
	if not alive or i < 0 or i >= list.size():
		return said
	var hours: float = list[i][1]
	await B.rest(hours, Callable(), _hours.bind(hours))
	if not alive:
		return ""
	P.heal(P.max_hp)
	P.add_mana(P.max_mana)
	G.emit("campfire:rest", {"hours": hours})
	return Thoughts.woke(F.cstate(), str(list[i][0]), rng)


## The hours go by before her eyes; any key and they are gone in a blink. to: the clock's hand, 0 .. 1.
func _hours(to: Callable, hours: float) -> void:
	var sec := clampf(hours * HOUR_SEC, LAPSE.x, LAPSE.y)
	var dial := Dial.new(ui, G.sys("byways").hour(), hours)
	ui.push_modal(dial.modal)
	_threads = Threads.new()
	G.world_root.add_child(_threads)
	_threads.point(_way(0.02, 0.44))
	_sky_to = 1.0
	await _wait(0.5)
	var t := 0.0
	var k := 0.0
	var turned := 0.0
	while alive and t < sec and not dial.skip:
		await F.get_tree().process_frame
		var dt: float = F.get_process_delta_time()
		t += dt
		var x := clampf(t / sec, 0.0, 1.0)
		var was := k
		k = x * x * (3.0 - 2.0 * x)
		to.call(k)
		dial.k = k
		turned += (k - was) * hours * TAU / 24.0
		if guest and guest.there == false and x > 0.35:
			guest.settle()
		_threads.show_at(cam.cam.global_position, turned, _night() * (1.0 - 0.6 * _clouds()) * smoothstep(0.0, 0.12, x) * (1.0 - smoothstep(0.90, 1.0, x)) * 0.9)
	if alive and dial.skip and t < sec:
		await ui.fade(1.0, 0.18)
		to.call(1.0)
		dial.k = 1.0
		if guest:
			guest.settle()
		await ui.fade(0.0, 0.4)
	_sky_to = 0.0
	ui.pop_modal(dial.modal)
	dial.close()
	if _threads:
		_threads.queue_free()
		_threads = null
	if alive:
		await _wait(0.7)


func _cook(said: String) -> String:
	if F.larder().size() == 0 or F.larder().size() == 1 and F.larder()[0].n < 2:
		return G.t("campfire.nothing")
	var pair: Array = await Pot.open(ui, F, _pot_colour)
	if not alive or pair.size() < 2:
		return said
	var had: String = F._brew
	var r: Dictionary = F.cook(pair[0], pair[1])
	if r.is_empty():
		return said
	_warm()
	var au = G.sys("audio")
	if au:
		au.sfx("bubble", {"pos": o.pos, "vol": 0.6})
		au.sfx("chime", {"pos": o.pos, "vol": 0.4, "delay": 0.5})
	var text := G.t("campfire.brew.%s.drunk" % r.id)
	if had != "" and had != r.id and r.id != "plain":
		text += G.t("campfire.instead", {"was": G.t("campfire.brew.%s.name" % had)})
	return text


func _pot_colour(c: Color) -> void:
	if _steam:
		for i in _steam.multimesh.instance_count:
			_steam.multimesh.set_instance_color(i, c)


# ---- small things --------------------------------------------------------------------------------------------------------

func _night() -> float:
	var sky = G.sys("sky")
	return float(sky.weather.get("night", 0.0)) if sky else 0.0


func _clouds() -> float:
	var sky = G.sys("sky")
	return clampf(float(sky.weather.get("cloud", 0.0)) * 1.1, 0.0, 1.0) if sky else 0.0


func _wait(sec: float) -> void:
	await F.get_tree().create_timer(sec, false).timeout
