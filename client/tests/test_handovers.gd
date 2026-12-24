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
## Caught by the wings, a long fall is not charged when she touches the grass.
## Over a wall: the camera keeps its side, and the jump in the air is hers again.
