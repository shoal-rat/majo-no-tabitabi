extends RefCounted
const Scale = preload("res://systems/sky/web_resolution.gd")


func _feed(q, fps: float, seconds: float) -> int:
	var changes := 0
	for i in roundi(fps * seconds):
		if q.sample(1.0 / fps):
			changes += 1
	return changes


func run(t) -> void:
	var q = Scale.new()
	var full := Vector2i(2560, 1440)
	var first: Vector2i = q.resize(full, false)
	t.ok(abs(first.x * first.y - 2100000) < 2800, "safe initial desktop area")
	t.eq(_feed(q, 60, 2), 0, "no startup resizes")
	_feed(q, 60, 24)
	t.eq(q.resolution(), full, "headroom restores the full display")
	t.eq(_feed(q, 60, 8), 0, "stable at full resolution")
	q.sample(0.4)
	_feed(q, 60, 2)
	t.eq(q.resolution(), full, "no change on an isolated long frame")
	t.ok(_feed(q, 21, 8) >= 2, "sustained load steps down")
	_feed(q, 10, 25)
	t.ok(is_equal_approx(q.scale, q.minimum), "floor enforced")
	var hold: float = q.scale
	q.sample(9.2)
	t.eq(q.scale, hold, "a suspended tab is not a slow frame")
	_feed(q, 60, 50)
	t.eq(q.resolution(), full, "recovers after leaving the city")
	var capped = Scale.new()
	capped.resize(full, false)
	_feed(capped, 30, 40)
	t.eq(capped.resolution(), full, "stable 30 Hz can climb")
	var trial = Scale.new()
	trial.resize(full, false)
	var old: float = trial.scale
	_feed(trial, 60, 5.7)
	t.ok(trial.scale > old, "tries a higher level")
	_feed(trial, 24, 2.2)
	t.eq(trial.scale, old, "costly trial rolled back")
	t.eq(_feed(trial, 60, 11), 0, "failed upgrade does not oscillate")
	var phone = Scale.new()
	var initial: Vector2i = phone.resize(Vector2i(1780, 810), true)
	t.ok(abs(initial.x * initial.y - 950000) < 2000, "conservative mobile start")
	t.eq(phone.resize(Vector2i(810, 1780), true), Vector2i(initial.y, initial.x), "rotation keeps measured work")
	t.eq(phone.resize(Vector2i(640, 360), true), Vector2i(640, 360), "small screens stay native")
	t.eq(_feed(phone, 15, 20), 0, "no redundant resizes at the floor")
	t.eq(phone.resize(Vector2i.ZERO, true), Vector2i.ONE, "minimized canvas never empty")
