class_name Stamina
extends RefCounted
## 气力 — her stamina (web src/player/stamina.js): one pool for sprinting, climbing, fast swimming and gliding. The
## broom never uses it (it runs on mana). At zero she is winded: the pool must refill completely before anything that
## costs stamina works again.

const BASE := 100.0
const PER_LEVEL := 20.0
const REGEN := 32.0            # per second, after REGEN_DELAY s of rest on firm ground / the broom
const REGEN_DELAY := 0.6
const SPRINT := 7.0            # per second sprinting on foot
const CLIMB := 9.0             # per second moving on a wall
const CLIMB_HOLD := 1.5        # per second holding still on a wall
const CLIMB_JUMP := 20.0       # one leap up a wall
const RAIN := 1.5              # climbing rock in a shower costs this much more
const SWIM := 2.0
const SWIM_FAST := 11.0
const STROKE := 16.0
const GLIDE := 4.0

var value := BASE
var max := BASE
var winded := false
var rest := 0.0
var used := false
## smoothed "is being used" (0..1) for the ring
var draining := 0.0
## ?god=1: nothing is used
var god := false


func recalc(level: int) -> void:
	var k := value / max if max > 0.0 else 1.0
	max = BASE + PER_LEVEL * level
	value = minf(max, k * max)


func can() -> bool:
	return not winded and value > 0.01


## Use `rate` per second for dt. Returns false (and uses nothing) when winded.
func drain(rate: float, dt: float) -> bool:
	if winded or not (rate > 0.0) or not (dt > 0.0):
		return not winded
	used = true
	if god:
		return true
	value -= rate * dt
	if value <= 0.0:
		_wind()
	return true


## Spend a lump (a climb jump, a stroke). Allowed with any stamina left; it may run the pool dry.
func spend(n: float) -> bool:
	if not can():
		return false
	used = true
	if not god:
		value -= n
		if value <= 0.0:
			_wind()
	return true


func fill() -> void:
	value = max
	winded = false
	rest = 0.0


## Per tick: refill while she rests on firm ground / the broom, track whether it is in use.
func tick(dt: float, resting: bool) -> void:
	draining += ((1.0 if used else 0.0) - draining) * minf(1.0, dt * 6.0)
	if used or not resting:
		rest = 0.0
	else:
		rest += dt
		if rest >= REGEN_DELAY and value < max:
			value = minf(max, value + REGEN * dt)
			if winded and value >= max - 1e-3:
				winded = false
				G.emit("player:stamina", {"winded": false})
	used = false


func _wind() -> void:
	value = 0.0
	if winded:
		return
	winded = true
	G.emit("player:stamina", {"winded": true})
