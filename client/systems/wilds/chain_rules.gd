extends RefCounted
## The rule of the cords beside the way (docs/systems/wilds.md, "Chains"): several things have to happen one after the
## other. What comes at the wrong time undoes the last step and nothing else. No world in here (tests/test_chains.gd).

class Chain:
	var steps: Array = []        # [{on, at?, within?}]: what has to happen, at which of its marks, how soon after the step before
	var i := 0                   # steps that hold
	var t := 0.0                 # s since the last of them

	func _init(s: Array) -> void:
		steps = s

	func done() -> bool:
		return i >= steps.size()

	## Something happened at a mark: 1 the next step holds, -1 the last one falls back, 0 it has no part in this now.
	func hear(on: String, at := 0) -> int:
		if done():
			return 0
		for k in i:                                     # what holds already may happen again
			if _is(steps[k], on, at):
				return 0
		if _is(steps[i], on, at):
			i += 1
			t = 0.0
			return 1
		if i > 0 and steps.any(func(s): return s.on == on):
			return _back()
		return 0

	## 1 while nothing is lost, -1 when the next step has come too late.
	func tick(dt: float) -> int:
		if i == 0 or done():
			return 1
		t += dt
		return _back() if steps[i].has("within") and t > float(steps[i].within) else 1

	func _back() -> int:
		i -= 1
		t = 0.0
		return -1

	static func _is(s: Dictionary, on: String, at: int) -> bool:
		return s.on == on and int(s.get("at", at)) == at


## Where a stream of wind goes that enters at `from` and meets the boards standing in its way. m: the way a board looks, in
## eighths of a circle; the wind leaves it as light leaves a mirror, and passes a board that stands edge on.
## boards: [{pos: Vector2, m: int}] in the order it should meet them, wheel: where it is wanted.
## Returns [the points of its way, how many boards sent it on rightly, whether it reached the wheel].
static func stream(from: Vector2, dir: Vector2, boards: Array, wheel: Vector2, reach := 9.0) -> Array:
	var way := PackedVector2Array([from])
	var at := from
	var d := dir.normalized()
	var good := 0
	for hop in boards.size() * 2 + 2:
		var hit := -1
		var near := 40.0
		for j in boards.size() + 1:
			var to: Vector2 = (wheel if j == boards.size() else boards[j].pos) - at
			var along := to.dot(d)
			if along > 0.5 and along < near and absf(to.cross(d)) < 1.1:
				near = along
				hit = j
		if hit < 0:
			break
		at = wheel if hit == boards.size() else boards[hit].pos
		way.append(at)
		good = maxi(good, hit)
		if hit == boards.size():
			return [way, good, true]
		var n := Vector2.from_angle(int(boards[hit].m) * PI / 4.0)
		if absf(n.dot(d)) > 0.1:
			d = (d - n * 2.0 * d.dot(n)).normalized()
	way.append(at + d * reach)
	return [way, good, false]


## Out of the wind: something stands to windward of a fire, nearer than `far` and no more than `wide` beside its line.
static func in_lee(fire: Vector2, wind: Vector2, thing: Vector2, wide := 0.8, far := 3.4) -> bool:
	var to := thing - fire
	var up := -wind.normalized()
	var along := to.dot(up)
	return along > 0.25 and along < far and absf(to.cross(up)) < wide
