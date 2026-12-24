extends RefCounted
## Transient search assistance. Sample with the quest UI clock, never advance
## quests, write flags or replace a player's own chart bearing.
const WORD := "client.search."
const COMPASS := ["n", "ne", "e", "se", "s", "sw", "w", "nw"]
const SHOW := 10.0
const REST := 90.0
var goal := ""
var last := Vector3.INF
var start := Vector3.INF
var landmark := Vector3.INF
var best := INF
var effort := 0.0
var walked := 0.0
var blocked := 0.0
var idle := 0.0
var display := 0.0
var cooldown := 0.0
var level := 0
var card := {}
var last_yaw := NAN
var elapsed := 0.0


func reset(_event = null) -> void:
	goal = ""
	last = Vector3.INF
	last_yaw = NAN
	landmark = Vector3.INF
	cooldown = 0.0
	elapsed = 0.0
	_restart()


func _restart() -> void:
	start = last
	best = INF
	walked = 0.0
	blocked = 0.0
	idle = 0.0
	effort = 0.0
	display = 0.0
	level = 0
	card = {}


## Count time spent searching, rather than time since a script step began.
## The best distance survives a loop. The repeated circuit must not look like
## new progress each time the player passes the same doorway.
func observe(dt: float, key: String, p: Vector3, target: Vector3, pushing: bool, looking: bool) -> int:
	var moved := p.distance_to(last)
	last = p
	var dist := p.distance_to(target)
	if key != goal or moved > 32.0 or target.distance_squared_to(landmark) > 400.0:
		goal = key
		landmark = target
		_restart()
		best = dist
		return 0
	display = maxf(0.0, display - dt)
	cooldown = maxf(0.0, cooldown - dt)
	if dist + clampf(best * 0.05, 2.8, 8.0) < best or (dist < 2.4 and best >= 2.4):
		best = dist
		effort = 0.0
		walked = 0.0
		blocked = 0.0
		start = p
		display = 0.0
		return 0
	if not pushing and not looking and moved < 0.18:
		blocked = 0.0
		idle += dt
		if idle > 6.0:
			effort = 0.0
			walked = 0.0
			blocked = 0.0
			start = p
		return 0
	idle = 0.0
	walked += moved
	blocked = blocked + dt if pushing and moved < 0.12 else 0.0
	effort += dt
	var loop := walked > 22.0 and p.distance_to(start) < walked * 0.36
	var close := dist < 52.0
	# A long, purposeful departure from a quest is sightseeing.
	if dist > maxf(58.0, best + 42.0):
		display = 0.0
		effort = minf(6.0, effort)
		return 0
	if cooldown > 0.0 or display > 0.0:
		return 0
	var wait := (17.0 if close else 29.0) if loop else (28.0 if close else 48.0)
	if blocked < 9.0 and (effort < wait or (not close and not loop and walked > 32.0)):
		return 0
	level = mini(level + 1, 2)
	effort = 0.0
	blocked = 0.0
	walked = 0.0
	start = p
	display = SHOW
	cooldown = 26.0 if level == 1 else REST
	return level


static func bearing(delta: Vector3) -> String:
	var horizontal := Vector2(delta.x, delta.z).length()
	var axis := posmod(roundi(atan2(delta.x, -delta.z) * 4.0 / PI), 8)
	var place := G.t(WORD + "here") if horizontal < 4.0 else G.t(WORD + "distance",
		{"dir": G.t(WORD + COMPASS[axis]), "d": roundi(horizontal)})
	if absf(delta.y) >= 5.0:
		place += G.t(WORD + ("above" if delta.y > 0 else "below"), {"d": roundi(absf(delta.y))})
	return place


func _pick(q, p: Vector3, detour: Dictionary, errand: String, pins: Array) -> Dictionary:
	if detour.has("pin"):
		var pin: Dictionary = detour.pin
		return {"id": pin.id, "pos": pin.pos - Vector3.UP * 2.25, "marker": pin, "text": detour.card.objective}
	# a followed byway speaks for itself; where it asks her to look around, nothing is given away (its circle closes in)
	var byways = G.sys("byways")
	if byways and byways.followed():
		return byways.search_goal()
	var er = G.sys("errands")
	var ferry = er.ferry if er else null
	if ferry and not ferry.done and ferry.stage() != "" and p.distance_to(ferry.home) < 52.0 and ferry.route == "":
		return {"id": "lamp_" + ferry.stage(), "pos": ferry.home if ferry.carrying else ferry.LOST,
			"text": G.t(WORD + ("return" if ferry.carrying else "lamp"))}
	var wilds = G.sys("wilds")
	if wilds and wilds.roads and wilds.roads.target.is_finite():
		var at: Vector2 = wilds.roads.target
		var world = G.sys("world")
		return {"id": "custom", "pos": Vector3(at.x, maxf(0.0, world.height_at(at.x, at.y)) if world else 0.0, at.y),
			"text": G.t(WORD + "custom"), "external": true}
	if er and not errand.is_empty():
		var location = er.target(errand)
		if location is Vector3 and location.is_finite():
			# The errands layer already owns the compass coin.
			return {"id": errand + "_" + str(er.step_of(errand)), "pos": location, "text": er.objective(errand), "external": true}
		if errand == "er_stars" and er.step_of(errand) == "stars" and wilds:
			var star := nearest_star(wilds.star_list, p)
			if not star.is_empty():
				return {"id": "star_" + star.id, "pos": star.pos, "text": G.t(WORD + "star")}
	if wilds and wilds.puzzles:
		var reward: Vector3 = wilds.puzzles.nearby_reward(p)
		if reward.is_finite():
			return {"id": "reward", "pos": reward, "text": G.t(WORD + "chest")}
	var id = q.tracked_id()
	if id == null:
		return {}
	var step := str(q.step_id(id))
	var bells = G.sys("windbells")
	if bells and id == "mages" and step == "lake" and not bells.story_goal(step).is_empty():
		return {"id": "arch", "pos": bells.ARCH, "text": G.t(WORD + "arch"), "bearing_only": true}
	var near := INF
	var marker: Dictionary = {}
	var prefix := "q_" + str(id) + "_"
	for pin in pins:
		if not str(pin.id).begins_with(prefix) or not pin.pos.is_finite():
			continue
		var d := p.distance_squared_to(pin.pos)
		if goal.begins_with(str(id) + "_" + step + "_") and landmark.distance_squared_to(pin.pos) < 0.5:
			d *= 0.70
		if d < near:
			near = d
			marker = pin
	if marker.is_empty():
		return {}
	var tr: Dictionary = q.tracker()
	var line := WORD + "step." + step
	return {"id": str(id) + "_" + step + "_" + str(tr.get("progress","")), "pos": marker.pos,
		"text": G.t(line) if G.has_text(line) else tr.get("objective", ""), "marker": marker}


static func nearest_star(stars: Array, p: Vector3) -> Dictionary:
	# No world-wide spoilers while a collection errand is open.
	var limit := 105.0 * 105.0
	var result := {}
	for star: Dictionary in stars:
		if star.got:
			continue
		var distance := p.distance_squared_to(star.pos)
		if distance < limit:
			result = star
			limit = distance
	return result


func _silenced() -> bool:
	var sv = G.sys("save")
	if not sv or not sv.started or not sv.setting("hints", true) or str(G.params.get("lessons", "")) == "0":
		return true
	var tutorials = G.sys("onboarding")
	var combat = G.sys("combat")
	var trials = G.sys("trials")
	var ui = G.sys("ui")
	var story = G.sys("story")
	return G.mode != "play" or (combat and combat.in_combat) or (story and story.busy) \
		or (trials and not str(trials.race_running).is_empty()) or (tutorials and tutorials.s.cur != null) \
		or (ui and (ui.talking or ui.is_open or (ui.screens.has("coach") and ui.screens.coach.vis)))


func suggest(q, detour: Dictionary, errand: String, pins: Array) -> Dictionary:
	var dt := minf(0.8, elapsed)
	elapsed = 0.0
	var player = G.sys("player")
	if not player or player.dead or player.wind_landing or _silenced():
		if not goal.is_empty():
			reset()
		return {}
	var p: Vector3 = player.pos
	var choice := _pick(q, p, detour, errand, pins)
	if choice.is_empty() or not choice.pos.is_finite():
		if not goal.is_empty():
			reset()
		return {}
	var inp = G.sys("input")
	var cam = G.sys("camera")
	var yaw: float = cam.yaw if cam else player.yaw
	var looking := is_finite(last_yaw) and absf(angle_difference(last_yaw, yaw)) > 0.09
	last_yaw = yaw
	var push: bool = inp != null and absf(inp.move_x) + absf(inp.move_y) > 0.15
	var pulse := observe(dt, choice.id, p, choice.pos, push, looking)
	var hidden: bool = choice.get("bearing_only", false)
	if pulse > 0:
		var delta: Vector3 = choice.pos - p
		var progress := bearing(delta)
		if hidden:
			progress = G.t(WORD + "horizon")
		elif pulse == 1 and absf(delta.y) < 5.0:
			var index := posmod(roundi(atan2(delta.x, -delta.z) * 4.0 / PI), 8)
			if Vector2(delta.x, delta.z).length() >= 4.0:
				progress = G.t(WORD + "look", {"dir": G.t(WORD + COMPASS[index])})
		card = {"title": G.t(WORD + ("title" if pulse == 1 else "closer")), "objective": choice.text, "progress": progress}
	if display <= 0.0:
		return {}
	if level >= 2 and not hidden and not choice.get("external", false):
		var focus: Dictionary = choice.get("marker", {})
		if focus.is_empty():
			focus = {"id": "search_help", "kind": "quest", "pos": choice.pos, "label": G.t(WORD + "closer")}
			pins.append(focus)
		focus["icon"] = "eye"
		focus["color"] = "#9effec"
		focus["lift"] = 1.15
		focus["focus"] = true
	return card
