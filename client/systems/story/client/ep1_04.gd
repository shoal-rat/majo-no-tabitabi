extends RefCounted
## ep1-04 · 一个月的家务 (docs/story/scripts/ep1-04.md): a month at Fran's in six calendar days. Breakfasts at the yard
## table (each a choice: going along without a word counts in ep1_endured, the other in ep1_protests), the woodpile with
## the star thread, five geckos, the spider in the bath shed, three greens by the sketchbook, the back-pounding evening
## (ep1_back) and the drill at the fallen trunk. Steps c_e1_day1 … c_e1_day29.

const Stage := preload("res://systems/story/client/ep1_stage.gd")
## breakfast scripts: [day, has an "e" line after going along, has a "p" line after protesting]
const DAYS := {"c_e1_day1": [1, false, true], "c_e1_day4": [4, true, true], "c_e1_day9": [9, true, true],
	"c_e1_day15": [15, false, true]}


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	var id := str(step.get("id", ""))
	if DAYS.has(id):
		await _breakfast(B, id, ok)
		return
	match id:
		"c_e1_logs":
			await _logs(B, ok)
		"c_e1_geckos":
			await _geckos(B, ok)
		"c_e1_spider":
			await _spider(B, ok)
		"c_e1_greens":
			await _greens(B, ok)
		"c_e1_day22":
			await _back(B, ok)
		"c_e1_day29":
			await _drill(B, ok)


static func _breakfast(B, id: String, ok: Callable) -> void:
	var row: Array = DAYS[id]
	await B.day(int(row[0]))
	if not ok.call():
		return
	var meal = B.props.breakfast
	var seated: bool = meal.share(B.P())
	if seated:
		meal.serve(id)
	var r: Dictionary = await B.say(id)
	if not ok.call():
		return
	var protest: bool = r.get("choice") != null and int(r.choice) == 1
	if id == "c_e1_day9" and seated and not protest:
		meal.plate.start(B.P().actor, "slide")
	if protest and row[2]:
		await B.say(id + "p")
	elif not protest and row[1]:
		await B.say(id + "e")
	if ok.call():
		await B.say(id + "End")
	if not ok.call():
		return
	# counted once she has got up: a breakfast that was left in the middle is eaten again
	B.ladd("ep1_protests" if protest else "ep1_endured")
	if seated:
		B.P().stage_seat()


static func _logs(B, ok: Callable) -> void:
	var done: bool = await B.logs_task(ok)
	if done and ok.call():
		await B.say("c_e1_logsEnd")


static func _geckos(B, ok: Callable) -> void:
	var done: bool = await B.gecko_task(ok)
	if done and ok.call():
		var table = B.props.breakfast
		var seated: bool = table.share(B.P())
		table.bring_back(B.props.geckos)
		await B.say("c_e1_geckosEnd", {"narration": table.release})
		if ok.call():
			if seated:
				B.P().stage_seat()
			B.S.vars().erase(B.Jar.JAR)
			B.frame_exit(B.place("c_e1_table"), -0.13)


## From the doorway: a gust inside the band, toward the window, lifts the spider out on its thread like a seed.
static func _spider(B, ok: Callable) -> void:
	var P = B.props
	var said := {"strong": false, "weak": false}
	var on := func(kind: String, _misses: int) -> bool:
		match kind:
			"ok":
				B.coach({})
				P.spider_gust("ok", B.last_dir())
				await B.wait(2.8)
				return true
			"strong":
				P.spider_gust("strong", B.last_dir())
				if not said.strong:
					said.strong = true
					await B.say("c_e1_spiderStrong")
				else:
					B.toast(G.t("story.ep1.strong"))
				while P.spider_busy():
					await B.wait(0.2)
				return false
			_:
				P.spider_gust("weak", B.last_dir())
				if not said.weak:
					said.weak = true
					await B.say("c_e1_spiderWeak")
				else:
					B.toast(G.t("story.ep1.weak"))
				return false
	var done: bool = await B.wind_task(ok, {"get": func(): return null if P.spider_busy() else P.at("spider"),
		"a": 1.6, "b": 5.0, "wide": [1.0, 7.5],
		"task": "story.ep1.task.spider", "hint": "c_e1_spiderHint", "on": on})
	if done and ok.call():
		await B.say("c_e1_spiderEnd")


static func _greens(B, ok: Callable) -> void:
	var done: bool = await B.greens_task(ok)
	if done and ok.call():
		await B.say("c_e1_greensEnd")
		if ok.call():
			B.S.vars().erase(B.Forage.PAGE)


## The evening on the porch: Fran hums, she taps out eight beats on Fran's back (any rhythm passes; on the beat is
## remembered in ep1_back).
static func _back(B, ok: Callable) -> void:
	await B.day(22)
	if not ok.call():
		return
	Stage.Song.by_the_seat(B)
	await B.say("c_e1_day22")
	if not ok.call():
		return
	var done: bool = await B.rhythm_task(ok)
	if not done or not ok.call():
		return
	await B.say("c_e1_backGood" if str(B.lget("ep1_back")) == "good" else "c_e1_backOdd")
	if ok.call():
		await B.say("c_e1_day22End")


## The drill: four marked branches cut with wind. After the second, Fran watches from the trees; after the third she
## is gone; after the fourth she is behind her.
static func _drill(B, ok: Callable) -> void:
	if B.props.windfall.count() == 0:
		await B.day(29)
		if not ok.call():
			return
		await B.say("c_e1_day29")
		if not ok.call():
			return
	var C = G.sys("cast")
	var on_cut := func(n: int) -> void:
		if n >= 3:
			B.props.windfall.stop()
		if C == null:
			return
		if n == 2:
			var at: Vector3 = B.place("c_e1_drillFran")
			# The edge of the clearing is beyond the idle turn radius.
			# Keep her facing the pupil even from the far side of the tree.
			C.walk_pose("fran", at, B.face_to(at, B.P().pos))
			B.props.windfall.watch(at)
		elif n == 3:
			var watcher = C.get_npc("fran")
			if watcher:
				watcher.walking = false
			C.air_pose("fran", B.place("franDoor"), 0.0, false)
		elif n == 4:
			var p = B.P()
			var behind: Vector3 = p.pos - Vector3(sin(p.yaw), 0, cos(p.yaw)) * 2.2
			behind.y = B.S.ground(behind.x, behind.z, p.pos.y + 2.0)
			C.air_pose("fran", behind, B.face_to(behind, p.pos), false)
	var done: bool = await B.drill_task(ok, on_cut)
	if done and ok.call():
		await B.say("c_e1_drillEnd")
