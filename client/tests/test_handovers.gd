extends RefCounted
## What one state of hers leaves to the next: the slow beats to the wheel, a dodge and a fall to the wings, a vault to the
## ground and to the camera (systems/player, systems/camera, systems/combat, ui/screens/wheel.gd).

const Climb := preload("res://systems/player/climb.gd")

var t
var g
var C
var P
var I
var base := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	I = g.sys("input")
	var before := [g.mode, C.camps_enabled, P.pos]
	g.mode = "play"
	C.camps_enabled = false
	C.clear()
	g.params["wings"] = true
	base = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)      # open grass
	P.teleport(base)
	await g.sys("world").settle(base)
	await _ticks(4)
	await _wheel()
	await _dodge()
	await _fall()
	await _vault()
	I.sim_release_all()
	g.params.erase("wings")
	P.hp = P.max_hp
	g.mode = before[0]
	C.camps_enabled = before[1]
	P.teleport(before[2])


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## The world runs at her pace again when the wheel closes, whatever it cut into.
func _wheel() -> void:
	var wheel = g.sys("ui").scr("wheel")
	t.ok(C.guardians.dodge_beat(true), "a narrow dodge slows the world")
	await t.frames(5)
	t.ok(Engine.time_scale < 0.9, "it is slow (%.2f)" % Engine.time_scale)
	wheel.open_wheel(true)
	await t.frames(4)
	t.ok(wheel.open and Engine.time_scale <= 0.1201, "the wheel slows it further")
	wheel.close_wheel(false)
	await t.frames(4)
	t.eq(Engine.time_scale, 1.0, "closed, the wheel leaves no slow motion behind")
	Engine.time_scale = 1.0
	C.hitstop(0.05)
	await t.frames(1)
	t.ok(Engine.time_scale < 0.05, "a blow stops the world")
	wheel.open_wheel(true)
	await t.frames(20)
	t.ok(wheel.open and Engine.time_scale <= 0.1201, "the end of a hit-stop does not hurry the world under the wheel (%.2f)" % Engine.time_scale)
	wheel.close_wheel(false)
	await t.frames(2)
	t.eq(Engine.time_scale, 1.0, "and it runs again afterwards")
	Engine.time_scale = 1.0


func _up(h: float) -> void:
	I.sim_release_all()
	P.teleport(base + Vector3.UP * h, false)
	P.vel = Vector3.ZERO
	P.stam.fill()
	P.hp = P.max_hp
	await _ticks(2)


## A dodge cut short by the wings is over: magic and walls are hers again.
func _dodge() -> void:
	await _up(60.0)
	P.dodge_cd = 0.0
	P.air_dodge = true
	t.ok(P._start_dodge(P._zero_input()) and P.dodge_t > 0.3, "she dodges in the air")
	I.sim_down("jump")
	P._start_glide()
	t.eq(P.state, "glide", "and opens her wings")
	await _ticks(60)
	t.ok(P.state == "glide" and P.dodge_t <= 0.0, "a second later the dodge is behind her (%.2f s left)" % P.dodge_t)


## Caught by the wings, a long fall is not charged when she touches the grass.
func _fall() -> void:
	await _up(90.0)
	for i in 60 * 4:
		await t.physics_frame
		if P.vel.y < -27.0:
			break
	t.ok(P.vel.y < -24.5, "she falls hard (%.1f m/s)" % P.vel.y)
	I.sim_down("jump")
	P._start_glide()
	await _ticks(90)
	t.ok(P.state == "glide" and P.vel.y > -8.0, "the wings hold her (%.1f m/s)" % P.vel.y)
	P.body.global_position.y = P.ground_y_at(P.pos.x, P.pos.z, P.pos.y) + 1.2
	P.vel = Vector3(0, -1.0, 0)
	P.set_state("air")                                       # she lets the wings go a step above the ground
	var hard := [0.0]
	var cb := func(ev): hard[0] = float(ev.speed)
	g.on("player:land", cb)
	var hp: float = P.hp
	for i in 60:
		await t.physics_frame
		if P.state == "ground":
			break
	g.off("player:land", cb)
	t.eq(P.state, "ground", "she is down")
	t.ok(P.hp >= hp and hard[0] < 9.0, "a step down is a step down (hp %.0f of %.0f, %.1f m/s)" % [P.hp, hp, hard[0]])


## Over a wall: the camera keeps its side, and the jump in the air is hers again.
func _vault() -> void:
	I.sim_release_all()
	P.teleport(base)
	await _ticks(10)
	var cam = g.sys("camera")
	P.climb.nx = 0.0
	P.climb.nz = 1.0                                         # the last wall she held faced south
	cam.yaw = PI
	await t.frames(4)
	var yaw: float = cam.yaw
	P.air_jumps = 0
	P.air_dodge = false
	Climb.ledge = base + Vector3(1.2, 0.0, 0.0)
	Climb.ledge.y = P.ground_y_at(Climb.ledge.x, Climb.ledge.z, base.y + 2.0) + 0.02
	Climb.lip = Climb.ledge
	Climb.start_mantle(P, "ground")
	t.ok(P.state == "climb" and P.climb.kind == "mantle", "she vaults")
	var turned := 0.0
	for i in 90:
		await t.physics_frame
		turned = maxf(turned, absf(angle_difference(yaw, cam.yaw)))
		if P.state == "ground":
			break
	t.eq(P.state, "ground", "and stands behind it")
	t.ok(turned < 0.2, "the camera did not swing round (%.2f rad)" % turned)
	t.ok(P.air_jumps == 1 and P.air_dodge, "the second jump and the air dodge are back")
	P.teleport(base)
	await _ticks(4)
