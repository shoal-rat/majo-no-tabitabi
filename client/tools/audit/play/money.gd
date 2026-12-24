extends "res://tools/audit/play/lab.gd"
## Ten days of a journey that is after money: whatever is paid again and again is asked for as often as it can be asked for,
## with a save and a load in the middle of the day, over midnight, with a night slept through and with the sun set back.
## A day has one purse for day work and one for what crosses the sky, a shelf has its portions, the horse eats once.

const DAYS := 10

var B
var E


func sweep() -> void:
	sv.dir = "user://sweep_money/"
	await rich()
	B = g.sys("byways")
	E = g.sys("collect").shop
	sv.state.inventory["stardust"] = 100000.0
	var before: float = sv.item_count("stardust")
	for d in DAYS:
		var today: int = B.jobs.day()
		var shelf: int = E.day()
		var got := {"work": 0, "sky": 0}
		var bought := {}
		for part in 4:
			if part == 1:
				await _reload()
			elif part == 2:
				await _hours(fposmod(23.5 - B.hour(), 24.0))      # up to midnight …
			elif part == 3:
				await _hours(1.5)                                    # … and over it
			if B.jobs.day() != today:
				found("day %d, part %d: the day's work turned at %.1f h" % [d, part, B.hour()])
			_work(got)
			_shop(bought)
			await ticks(3)
		if got.work > B.jobs.DAY_MAX:
			found("day %d: day work paid %d" % [d, got.work])
		if got.sky > g.sys("winds").sky.PURSE:
			found("day %d: the sky paid %d" % [d, got.sky])
		for k in bought:
			if bought[k][0] > bought[k][1]:
				found("day %d: %s sold %d times, %d on the shelf" % [d, k, bought[k][0], bought[k][1]])
		# the sun set back past this morning (the story does that), and on again
		var h: float = B.hour()
		B._set_offset(float(sv.flags().get("journey_sun_offset", 0.0)) - 10.0 * 60.0)
		await ticks(4)
		var again := {"work": 0, "sky": 0}
		_work(again)
		var second := {}
		_shop(second)
		if again.work + again.sky > 0:
			found("day %d: with the sun set back it pays again (%s)" % [d, again])
		for k in second:
			if second[k][0] > 0 and bought.get(k, [0, 0])[0] >= bought.get(k, [0, 0])[1]:
				found("day %d: with the sun set back %s is on the shelf again" % [d, k])
		B._set_offset(float(sv.flags().get("journey_sun_offset", 0.0)) + 10.0 * 60.0)
		await ticks(4)
		print("[money] day %d (work %d, shelf %d): work %d, sky %d, bought %s, purse %d" % [d, today, shelf, got.work, got.sky,
			bought.values().map(func(v): return v[0]), sv.item_count("stardust")])
		await _hours(fposmod(5.6 - h, 24.0))                             # the night, to the next dawn
		if B.jobs.day() != today + 1:
			found("day %d: after the dawn it is day %d" % [d, B.jobs.day()])
	print("[money] purse %d → %d" % [before, sv.item_count("stardust")])
	sv.disabled = true
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.dir))


func _hours(h: float) -> void:
	await B.rest(h)
	await until(func(): return g.mode == "play" and P.control, 12.0)
	await ticks(4)


func _reload() -> void:
	sv.disabled = false
	sv.write(true)
	sv.disabled = true
	await sv.flow.start_journey("continue")
	await until(func(): return g.mode == "play" and P.control and not S.busy, 12.0)
	await frames(12)


func _work(got: Dictionary) -> void:
	for id in B.order:
		if B.quests[id].has("job"):
			got.work += B.jobs.pay("%s:%s" % [id, B.jobs.way(id)], 25)
	for c in g.sys("trials").rings.courses:
		got.work += B.jobs.pay("ring_%s_night" % c.def.id, 0, false, true)
	for i in 6:
		got.sky += g.sys("winds").sky.pay(18, P.pos)


func _shop(bought: Dictionary) -> void:
	for shop in ["city", "pedlar"]:
		for r in E.rows(shop):
			var key: String = str(r.get("id", r.get("key", "")))
			var n = E.stock(shop).filter(func(s): return str(s.get("key", "")) == key.get_slice(".", key.get_slice_count(".") - 1))
			for i in 8:
				if not E.buy(shop, key):
					break
				if n.size() and n[0].has("n") or r.has("left"):
					var k: String = shop + "." + key
					if not bought.has(k):
						bought[k] = [0, int(n[0].n) if n.size() and n[0].has("n") else int(r.left)]
					bought[k][0] += 1
