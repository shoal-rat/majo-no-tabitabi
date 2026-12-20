extends RefCounted
## Heard from the street, without taking camera or movement away. A
## disturbance produces one greeting. Merely standing in the gap between
## the two thresholds can never start another one.
const BAKER := "c_e1_baker"
const GARDENER := "c_e1_gardener"
const NEAR := 3.0
const STAND_BACK := 3.12
const EARSHOT := 7.0
const QUIET := 3.0

var on := false
var i := 0
var t := 0.0
var stop := 0.0
var stops := 0
var cast_t := -9.0
var greeting := false
var lines: Array = []
var hint := ""
var _showing := false
var _stress := -1.0
var _centre := Vector3.ZERO


## The bakery hides the listeners from the side of the clock. The
## turning point is guidance only. It never advances the quest or
## gates interaction from another street, including on an old save.
func approach(here: Vector3, pool: Vector3, spot: Vector3) -> Vector3:
	var d := here - pool
	if d.x > 6.13 and d.z < -1.5 and d.z > -29.0:
		return pool + Vector3(4.32, 0, -6.03)
	return spot


## Cut out of the last line with enough space for the next broom
## summon. A player can listen from anywhere around the pool, including
## directly against the flat side of the shop. Test alternative bearings
## once on the cut. Never steer or move the player after control returns.
func departure(cam, feet: Vector3, clearing: Vector3) -> Vector3:
	var rear := (feet - clearing).slide(Vector3.UP).normalized()
	if cam == null or rear.is_zero_approx():
		return clearing
	var chest := feet + Vector3.UP * 1.16
	var best := clearing
	var room := 0.0
	for offset: float in [0.0, -0.23, 0.23, -0.46, 0.46, -0.68, 0.68, -0.91, 0.91, -1.14, 1.14]:
		var dir := rear.rotated(Vector3.UP, offset)
		var eye := chest + dir * 4.7 + Vector3.UP.cross(dir) * 0.28 + Vector3.UP * 0.46
		var arm: float = cam.dialogue_eye(chest, eye).distance_to(chest)
		if arm >= 2.45:
			return feet - dir * 14.0
		if arm > room:
			room = arm
			best = feet - dir * 14.0
	return best


func begin(b) -> void:
	lines.clear()
	var raw = G.raw("story.ep1.gossip")
	var spilled := int(b.lget("ep1_jars")) > 0
	for ln in (raw if raw is Array else []):
		if not ln is Dictionary:
			continue
		var cond := str(ln.get("if", ""))
		if cond == "" or (cond == "c_e1_jarBroken" and spilled):
			lines.append(ln)
	_centre = b.props.fountain.global_position
	i = 0
	t = 0.0
	stop = 0.0
	stops = 0
	cast_t = -9.0
	greeting = false
	hint = ""
	on = true
	_showing = false


func finish(b) -> void:
	_quiet(b)
	greeting = false
	on = false
	hint = ""


func _quiet(b) -> void:
	if _showing:
		b.S.dialogue.leave_pair(BAKER, GARDENER)
		_showing = false
	_stress = -1.0
	t = 0.0


func _hint(b, key: String) -> void:
	if hint != key:
		hint = key
		b.task_card(key)


func _disturb(b) -> void:
	_quiet(b)
	i = 0
	stop = QUIET
	stops += 1
	greeting = true
	hint = ""
	b.coach({})


func tick(b, dt: float) -> void:
	if not on or greeting or G.mode != "play" or b.S.dialogue.active:
		return
	var p = b.P()
	if p == null:
		return
	var here: Vector3 = p.pos - _centre
	var d := Vector2(here.x, here.z).length()
	var hurry: bool = b.hurrying()
	var loud: bool = b._clock - cast_t < 0.2
	var far := d > EARSHOT or absf(here.y) > 2.5
	if _showing and (d < NEAR or (d < 9.0 and hurry) or (d < 12.0 and loud)):
		_disturb(b)
		return
	if far or (not _showing and (d < STAND_BACK or hurry or loud)):
		# Losing earshot pauses at the start of this sentence. Redraw it
		# on return, even if the player left halfway through the caption.
		_quiet(b)
		if p.on_broom or here.y > 2.5:
			_hint(b, "story.ep1.task.listenLand")
		elif far:
			_hint(b, "story.ep1.task.listenNear")
		elif d < STAND_BACK:
			_hint(b, "story.ep1.task.listenBack")
		else:
			_hint(b, "story.ep1.task.listenSoft")
		return
	if stop > 0.0:
		_hint(b, "story.ep1.task.listenWait")
		stop = maxf(0.0, stop - dt)
		return
	if i >= lines.size():
		finish(b)
		return
	var line: Dictionary = lines[i]
	var text: String = line.text
	if t <= 0.0:
		var who: String = line.who
		hint = ""
		b.S.dialogue.overhear(who, GARDENER if who == BAKER else BAKER, text)
		var beat: int = b.S.dialogue.accent_at(text)
		_stress = 0.1 * beat if beat > 0 and i % 2 == 0 else -1.0
		_showing = true
		b.coach({"who": who, "line": text, "subtitle": true})
	t += dt
	if _stress > 0.0 and t >= _stress:
		_stress = -1.0
		b.S.dialogue.stress(line.who, "talk_b" if i % 4 == 0 else "talk")
	if t >= 1.8 + text.length() * 0.1:
		i += 1
		t = 0.0
		if i >= lines.size():
			finish(b)
