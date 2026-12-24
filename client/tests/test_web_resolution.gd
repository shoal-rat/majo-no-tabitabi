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
	_phone(t)
	_android_size(t)
	_desktop(t)


## The desktop's governor against machines of a given strength: cost of a frame = fixed part + share of the pixels, shown
## on a 60 Hz screen.
func _drive(q, seconds: float, base: float, pixels: float) -> int:
	var changes := 0
	var at := 0.0
	while at < seconds:
		var share: float = float(q.resolution().x) * q.resolution().y / (float(q.extent.x) * q.extent.y)
		var cost := maxf(1.0 / 60.0, base + pixels * share)
		at += cost
		if q.sample(cost):
			changes += 1
	return changes


func _desktop(t) -> void:
	var Governor := preload("res://systems/sky/frame_governor.gd")
	var q = Governor.new()
	var hd := Vector2i(1920, 1080)
	t.eq(q.resize(hd), hd, "desktop: 1080p starts at its full size")
	t.eq(_drive(q, 60.0, 0.004, 0.009), 0, "desktop: a fast machine is left alone")
	_drive(q, 20.0, 0.006, 0.016)
	t.ok(q.scale < 0.9 and q.scale > 0.6, "desktop: 22 ms at full size gives up some pixels (%.2f)" % q.scale)
	var share: float = q.scale * q.scale
	t.ok(0.006 + 0.016 * share < 0.0181, "desktop: ... until it keeps 60 frames")
	t.ok(_drive(q, 240.0, 0.006, 0.016) <= 12, "desktop: tries upward ever more rarely")
	_drive(q, 120.0, 0.004, 0.008)
	t.eq(q.resolution(), hd, "desktop: the detail comes back with the room for it")
	var slow = Governor.new()
	slow.resize(hd)
	_drive(slow, 30.0, 0.030, 0.0005)
	t.eq(slow.resolution(), hd, "desktop: where pixels do not matter the picture stays whole")
	t.eq(_drive(slow, 60.0, 0.030, 0.0005), 0, "desktop: ... and quiet")
	var wide = Governor.new()
	var retina: Vector2i = wide.resize(Vector2i(3024, 1964))
	t.ok(retina.x * retina.y < 2750000, "desktop: a large window starts near 1080p's pixels")
	_drive(wide, 90.0, 0.003, 0.010)
	t.eq(wide.resolution(), Vector2i(3024, 1964), "desktop: ... and climbs to its own size on a strong machine")
	_drive(wide, 60.0, 0.004, 0.200)
	t.ok(is_equal_approx(wide.scale, wide.minimum), "desktop: the floor holds")
	var rate := preload("res://systems/ui/mv_settings.gd").steady_rate
	t.eq([60.0, 59.94, 120.0, 75.0, 144.0, 165.0, 240.0, -1.0].map(rate), [60, 60, 60, 75, 72, 83, 60, 60], "desktop: the cap is a whole part of the screen's rate")
	wide.set_adaptive(false)
	t.eq(wide.resolution(), Vector2i(3024, 1964), "desktop: switched off, always the full size")


func _android_size(t) -> void:
	var phone := preload("res://systems/save/handheld.gd")
	var screen := Vector2(2780, 1264)
	for tier in ["low", "med", "high"]:
		var a = Scale.new()
		a.set_cap(30)
		var full: Vector2i = phone.render_size(screen, tier)
		var portrait: Vector2i = a.resize(phone.render_size(Vector2(screen.y, screen.x), tier), true)
		var rotated: Vector2i = a.resize(full, true)
		print("  Android %s portrait %s -> landscape %s / %s" % [tier, portrait, rotated, full])
		t.eq(rotated, full, "a transient portrait surface must not spend the landscape pixel budget")
		a.resize(Vector2i(320, 148), true)
		t.eq(a.resize(full, true), full, "a temporary surface on resume is not a slow-frame measurement")
		_feed(a, 22, 4.7)
		var measured: float = a.scale
		t.ok(measured < 1.0, "the Android tier still reacts to sustained load")
		a.resize(Vector2i(full.x - 20, full.y), true)
		t.ok(is_equal_approx(a.scale, measured), "insets keep the measured Android scale")
		a.resize(full, true)
		t.ok(roundi(a.minimum * full.y) >= {"low": 480, "med": 600, "high": 720}[tier], "tier-specific minimum height")
		a.set_cap(60)
		a.set_cap(30)
		t.eq(a.resolution(), full, "30 Hz forgets compromises made at the higher cap")


func _phone(t) -> void:
	var q = Scale.new()
	q.set_cap(30)
	var limit := Vector2i(1584, 713)
	t.eq(q.resize(limit, true), limit, "use the Android ceiling, not a second browser cap")
	_feed(q, 30, 8)
	q.sample(0.52)
	_feed(q, 30, 5)
	t.eq(q.resolution(), limit, "one resource load cannot force a smaller view")
	var degraded := _feed(q, 21, 4.7)
	t.ok(degraded == 1 and q.scale < 0.99, "a sustained low twenties trace reduces pixel work")
	var initial: float = q.scale
	_feed(q, 25, 4.4)
	t.ok(q.scale < initial and q.scale >= q.minimum, "keep stepping if cheaper draws help")
	var view: Vector2i = q.resolution()
	t.ok(absf(float(view.x) / view.y - float(limit.x) / limit.y) < 0.005, "the world is not stretched")
	q.sample(6.5)
	t.eq(q.resolution(), view, "resume ignores background time")
	_feed(q, 30, 57)
	t.eq(q.resolution(), limit, "native cap can recover after a busy place")
	q.set_cap(60)
	t.ok(_feed(q, 46, 4.8) == 1, "the optional 60 Hz target changes live")
	q.set_cap(30)
	_feed(q, 30, 20)
	t.eq(q.resolution(), limit, "changing to thirty restores headroom")
	var blocked = Scale.new()
	blocked.set_cap(30)
	blocked.resize(limit, true)
	t.ok(_feed(blocked, 22, 14) == 3, "two unsuccessful reductions then a single restoration")
	t.eq(blocked.resolution(), limit, "do not blur a non-pixel bottleneck")
	t.eq(_feed(blocked, 22, 80), 0, "avoid constant reallocation under the same load")
	t.ok(_feed(blocked, 15, 3.6) > 0, "an actual load change permits another measurement")
