extends Node
## A return bell lends the wind to someone who knows the walking route back.
## Trail flags live in the current journey, never in the installation's settings.
const Posts = preload("res://systems/windbells/posts.gd")
const ROUTES = preload("res://systems/windbells/roads.gd").ROUTES
const STOPS := ["foot", "rest", "bell", "awake"]
const STAMPS := ["taken", "passed", "awake"]
const REACH := 4.25
const PASS_RADIUS := 13.0
const EDGE := 117.0
const ARCH := Vector3(1724, 12, -42)
const ISLE := Vector3(-120, 11, 866)
const POST := 0
const SNOW := 1
const PASS := 2
const SOUTH := 3
const SEA := 4

var scenery = preload("res://systems/windbells/trails.gd").new()
var _sound_timer := 0.0
var _source := -1
var _beat := 0
var _heard_wind := false
var answer = preload("res://systems/windbells/answer.gd").new()

var routes: Array = []
var _save
var _inside := -1
var _warning := -1
var _cooldown := 0.0
var _art := Posts.new()
const ReturnWind := preload("res://systems/windbells/return_wind.gd")
var _wind: ReturnWind


func setup() -> void:
	_save = G.sys("save")
	_wind = ReturnWind.new()
	G.world_root.add_child(_wind)
	var W = G.sys("world")
	var I = G.sys("interact")
	for def in ROUTES:
		var i := routes.size()
		var path := PackedVector3Array()
		for q: Vector2 in def.path:
			path.append(Vector3(q.x, W.height_at(q.x, q.y) if W else 0.0, q.y))
		var id: String = def.id
		var r := {"id": id, "center": def.center, "radius": def.radius, "path": path,
			"points": [path[0], path[def.rest], path[-1]], "rest": def.rest, "tags": []}
		for stamp in STAMPS:
			r.tags.append("wind_" + id + "_" + stamp)
		if def.has("inner"):
			r.inner = PackedVector3Array()
			for q: Vector2 in def.inner:
				r.inner.append(Vector3(q.x, W.height_at(q.x, q.y), q.y))
		routes.append(r)
		_art.build(G.world_root, r)
		if I:
			for stop in ([0, 2] if i == POST else [2]):
				I.add({"pos": r.points[stop], "radius": REACH, "priority": 2,
					"enabled": _enabled.bind(i, stop), "prompt": G.t("wind.prompt." + STOPS[stop] if i == POST else "wind.prompt.ring"),
					"on_interact": _visit.bind(i, stop)})
	scenery.build(G.world_root, W, routes)
	if scenery.tower:
		answer.setup(scenery.tower, routes[SEA].points[2])
	G.on("game:start", _start)
	_start(null)


func _start(_event) -> void:
	_inside = -1
	_warning = -1
	_cooldown = 0.0
	_heard_wind = false
	_source = -1
	scenery.restore(stage(SEA) == 3, stage(SOUTH) == 3)
	answer.restore(stage(SEA) == 3, _save and _save.flag(answer.FLAG))
	for i in routes.size():
		_art.light(i, stage(i))


func stage(i: int) -> int:
	# Only the post road has stops. Other passes accept a grounded approach from any
	# direction, including old journeys with a letter or a half-stamped envelope.
	if i != POST:
		return 3 if _save and _save.flag(routes[i].tags[2]) else 2
	if _save:
		for n in range(2, -1, -1):
			if _save.flag(routes[i].tags[n]):
				return n + 1
	return 0


func region_at(p: Vector3, margin := 0.0) -> int:
	var point := Vector2(p.x, p.z)
	for i in routes.size():
		var r: Dictionary = routes[i]
		var d: Vector2 = (point - r.center) / (r.radius + Vector2.ONE * margin)
		if d.length_squared() <= 1.0:
			return i
	return -1


## For the score on the stone stair and the crossing beyond the bell.
## Keep the short trip to the light in the same piece, even on a broom.
## 0 elsewhere, 1 on the quiet road, 2 in earshot of both shores.
func coast_at(p: Vector3, margin := 0.0) -> int:
	if routes.size() <= SEA:
		return 0
	var q := Vector2(p.x, p.z)
	var r: Dictionary = routes[SEA]
	var b: Vector3 = r.points[2]
	var a: Vector3 = r.points[0]
	var bell := Vector2(b.x, b.z)
	var step := Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.z), bell)
	var awake := stage(SEA) == 3
	if q.distance_squared_to(step) <= (69.0 + margin) * (69.0 + margin):
		return 2 if awake else 1
	if awake:
		var boat := Geometry2D.get_closest_point_to_segment(q, bell, Vector2(ISLE.x, ISLE.z))
		if q.distance_squared_to(boat) <= (94.0 + margin) * (94.0 + margin):
			return 2
	return 0


func locked_at(p: Vector3) -> int:
	var i := region_at(p)
	return i if i >= 0 and stage(i) < 3 else -1


func _name(i: int) -> String:
	return G.t("wind." + routes[i].id + ".name")


func _toast(message: String, dur := 4.5, refusal := false) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(message, {"icon": "journal", "dur": dur, "urgent": refusal})


func allow_mount(p: Vector3, why := "wind.block") -> bool:
	var i := locked_at(p)
	if i < 0:
		return true
	if _cooldown <= 0.0:
		_toast(G.t(why, {"place": _name(i), "goal": _goal(i, stage(i))}), 4.5, true)     # one slip, however often she asks
		_cooldown = 3.0
	return false


## Called before input dispatch as well as on the tick a flight crosses the boundary, on the broom or on her own wings.
func catch_broom(P) -> void:
	if not P.on_broom and (not P.gliding or P.wind_landing):
		return
	var i := locked_at(P.pos)
	if i < 0:
		return
	P.land_on_wind(_shelter(P.pos, i))
	_wind.catch_rider(P)


## Most approaches land vertically. Sample once on crossing over water or a scree
## face, never per frame. Stay within this same pass, clear of the cliff edge.
func _shelter(p: Vector3, i: int) -> Vector3:
	var w = G.sys("world")
	if not w or (w.height_at(p.x, p.z) > 1.4 and w.ground_normal(p.x, p.z).y > 0.75):
		return Vector3.INF
	var inward: Vector2 = (routes[i].center - Vector2(p.x, p.z)).normalized()
	for radius in range(6, 133, 6):
		for j in 16:
			var dir := inward.rotated(floorf((j + 1) * 0.5) * TAU / 16.0 * (1 if j % 2 else -1))
			var q := p + Vector3(dir.x, 0, dir.y) * radius
			if region_at(q) != i:
				continue
			q.y = w.height_at(q.x, q.z)
			if q.y > 2.0 and q.y < p.y + 6.0 and w.ground_normal(q.x, q.z).y > 0.85:
				return q
	return Vector3.INF


func _physics_process(dt: float) -> void:
	if not _save or (G.mode != "play" and G.mode != "talk"):
		return
	var P = G.sys("player")
	if not P or P.dead or not P.body:
		return
	if answer.active:
		answer.tick(dt, P.pos)
		var t: float = answer.flash()
		if t > 0.0:
			_art.answer(SEA, t)
	if G.mode == "talk":
		scenery.reveal(dt, P.pos)
		return
	_cooldown = maxf(0.0, _cooldown - dt)
	var i := locked_at(P.pos)
	var flies: bool = P.gliding or P.on_broom and not (P.broom and P.broom.reins.is_valid())      # (a sand sledge stays on the ground)
	var near := region_at(P.pos, EDGE) if i < 0 and flies else -1
	if i >= 0:
		_warning = -1
	var w = G.sys("world")
	var lake: bool = w and w.flooded and _near(P.pos, ARCH, 230.0, 180.0)
	if lake and not _save.flag("wind_arch_seen") and _near(P.pos, ARCH, 99.0, 145.0):
		_save.set_flag("wind_arch_seen")
		_toast(G.t("wind.arch.found"))
		_refresh()
	scenery.tick(dt, P.pos, i)
	_sound(dt, P.pos, i if i >= 0 else near, lake)
	if i != _inside:
		_inside = i
		_refresh()
		if i >= 0:
			var first: bool = not _save.flag("wind_" + routes[i].id + "_seen")
			_save.set_flag("wind_" + routes[i].id + "_seen")
			if _cooldown <= 0.0 or first:
				_toast(G.t("wind.enter" if P.wind_landing else "wind.walk",
					{"place": _name(i), "goal": _goal(i, stage(i))}), 5.5)
				_cooldown = 3.0
	if i < 0:
		if near != _warning:
			_warning = near
			if near >= 0 and stage(near) < 3 and _cooldown <= 0.0:
				_toast(G.t("wind.warning.post" if near == POST else "wind.warning"), 4.0)
		return
	if i == POST and P.grounded and stage(i) == 1 and _near(P.pos, routes[i].points[1], PASS_RADIUS, 9.0):
		_visit(i, 1)


static func _near(p: Vector3, q: Vector3, distance: float, dy: float) -> bool:
	return absf(p.y - q.y) <= dy and Vector2(p.x - q.x, p.z - q.z).length_squared() <= distance * distance


func _enabled(i: int, step: int) -> bool:
	var P = G.sys("player")
	var S = G.sys("story")
	if not P or P.dead or not P.grounded or G.mode != "play" or (S and (S.busy or S.dialogue.active)):
		return false
	if not _save or step != stage(i):
		return false
	return _near(P.pos, routes[i].points[step], PASS_RADIUS if step == 1 else REACH, 9.0 if step == 1 else 3.2)


func _visit(i: int, step: int) -> void:
	if not _enabled(i, step):
		return
	var r: Dictionary = routes[i]
	_save.set_flag(r.tags[step])
	_art.light(i, step + 1)
	_refresh()
	var P = G.sys("player")
	var final := step == 2 and complete()
	if step == 2:
		_art.ring(i)
		scenery.awaken(r.id)
		if i == SEA:
			answer.open = true
		P.fx("feathers", r.points[2] + Vector3.UP * 2.5, {"scale": 1.6, "color": Color("ffdf86")})
		P.sfx("charge_done", 1.0, 0.86 + 0.075 * i)
		if r.id == "pass":
			# A second stroke answers the valley echo.
			create_tween().tween_callback(P.sfx.bind("charge_done", 0.83, 1.01)).set_delay(0.73)
	else:
		P.sfx("chime", 0.85)
	if _save.started and not _save.disabled:
		_save.write(true)
	if step == 1:
		_toast(G.t("wind." + r.id + ".rest") + "　" + G.t("wind.goal.bell"), 5.0)
		return
	var S = G.sys("story")
	if S and S.dialogue:
		var sid: String = "wind_" + r.id + "_" + STOPS[step]
		var script = S.dialogue.lines(sid)
		# Travellers who missed the camp (including older saves) hear the origin here.
		if step == 0 and not _save.flag("wind_law"):
			script = [{"who": "narrator", "text": G.t("wind.law"), "do": "flag:wind_law"}] + script
		# The dialogue owns release, including a skip on the first frame.
		var camera = G.sys("camera")
		if camera and i == SEA:
			# Cut across the roof instead of trucking through its posts.
			# Hold the clearing just above the dialogue box. The next
			# forward input should carry her into that same stretch of sea.
			var out: Vector3 = ISLE - P.pos
			camera.yaw = atan2(-out.x, -out.z)
			camera.pitch = -0.37
			camera.conversation({"eye": r.points[2] + Vector3(1.7, 5.1, 5.7),
				"aim": ISLE + Vector3.DOWN * 16.0, "fov": 24.0, "wide": true})
		elif camera and i == SOUTH:
			camera.cinematic(r.points[2] + Vector3(3, 5.2, -1), Vector3(1580, 68, 506), 1.4)
		var result: Dictionary = await S.dialogue.play(script, {"id": sid, "cam": false, "skippable": true})
		if result.get("aborted", false) or not is_inside_tree():
			return
		if final:
			await S.dialogue.play("wind_home", {"cam": false, "skippable": true})
	if step == 2 and is_inside_tree():
		var ui = G.sys("ui")
		if i == SEA:
			# A slip in the margin leaves the distant light in sight.
			_toast(G.t("wind.awake", {"place": _name(i)}) + "　" + G.t("wind.returned"))
		elif ui:
			ui.banner(G.t("wind.awake", {"place": _name(i)}), G.t("wind.returned"))
		G.emit("wind:awake", {"id": r.id, "all": final})


func complete() -> bool:
	for i in routes.size():
		if stage(i) != 3:
			return false
	return not routes.is_empty()


func _refresh() -> void:
	var Q = G.sys("quests")
	if Q:
		Q.refresh()


func _goal(i: int, step: int) -> String:
	if i != POST and step != 3:
		return G.t("wind." + routes[i].id + ".hint")
	return G.t("wind.goal." + STOPS[step], {"place": _name(i)})


## Temporarily lead the player to the next stop. Never write the tracked quest or its step.
func guidance() -> Dictionary:
	var P = G.sys("player")
	if not P:
		return {}
	var i := locked_at(P.pos)
	if i < 0:
		return {}
	var n := stage(i)
	var target: Vector3 = routes[i].points[n]
	var label := _goal(i, n)
	var progress := G.t("wind.distance", {"n": n, "d": ceili(P.pos.distance_to(target))})
	if i != POST:
		progress = G.t("wind.optional", {"d": ceili(P.pos.distance_to(target))})
		if _near(P.pos, target, 8.0, 5.0):
			label = G.t("wind.prompt.ring")
		elif i == SOUTH and not scenery.pointing and P.pos.distance_squared_to(scenery.shepherd) < 112.0 * 112.0 \
				and P.pos.distance_squared_to(target) > scenery.shepherd.distance_squared_to(target) * 0.63:
			target = scenery.shepherd
		elif i == SNOW or i == SEA or i == SOUTH:
			target = _uphill(routes[i].path, P.pos)
		else:
			target.y += Posts.TOWER
	return {"card": {"title": G.t("wind.title", {"place": _name(i)}), "objective": label,
		"progress": progress},
		"pin": {"id": "wind_" + routes[i].id + STOPS[n], "pos": target + Vector3.UP * 2.25,
			"icon": "main", "kind": "quest", "label": label, "color": "#ffe294"}}


func markers() -> Array:
	var out: Array = []
	for i in routes.size():
		var n := stage(i)
		if not discovered(i):
			continue
		var p: Vector3 = routes[i].points[mini(n, 2)]
		var text := _name(i) + " · " + G.t("wind.map." + STOPS[n])
		out.append({"x": p.x, "z": p.z, "icon": "journal", "label": text, "kind": "windbell",
			"color": "#589d92" if n == 3 else "#cc693f"})
	if _save and _save.flag("wind_arch_seen"):
		out.append({"x": ARCH.x, "z": ARCH.z, "icon": "journal", "label": G.t("wind.arch.name"), "kind": "windbell"})
	if stage(SEA) == 3:
		out.append({"x": ISLE.x, "z": ISLE.z, "icon": "journal", "label": G.t("wind.isle"), "kind": "windbell"})
	return out


## An unnamed edge on approach lets the player route around it on the map.
func approaching() -> int:
	return _warning if _warning >= 0 and stage(_warning) < 3 else -1


func discovered(i: int) -> bool:
	var r: Dictionary = routes[i]
	return _save != null and (_save.flag("wind_" + r.id + "_seen") or _save.flag(r.tags[0])
		or _save.flag(r.tags[1]) or _save.flag(r.tags[2]))


func journal() -> Array:
	var out: Array = []
	for i in routes.size():
		var id: String = routes[i].id
		var n := stage(i)
		if not discovered(i):
			continue
		var body := ""
		if i == POST and n < 3:
			body = G.t("wind.law" if n == 0 else "wind.post.letter")
		else:
			body = G.t("wind." + id + (".entry" if n == 3 else ".note"))
		if i == SEA and n == 3 and _save.flag(answer.FLAG):
			body += "\n\n" + G.t("wind.lamp.entry")
		body += "\n\n" + _goal(i, n)
		out.append({"id": "wind_" + id, "title": G.t("wind.title", {"place": _name(i)}), "text": body})
	if complete():
		out.append({"id": "wind_home", "title": G.t("wind.home.title"), "text": G.t("wind.home.text")})
	return out


## Rejoin from either side. The nearest segment determines the next clue, never a saved index.
static func _uphill(path: PackedVector3Array, p: Vector3) -> Vector3:
	var d := INF
	var next := 1
	for j in range(1, path.size()):
		var foot := Geometry3D.get_closest_point_to_segment(p, path[j - 1], path[j])
		var dd := foot.distance_squared_to(p)
		if dd < d:
			d = dd
			next = j
	if p.distance_squared_to(path[next]) < 36.0:
		next = mini(next + 1, path.size() - 1)
	return path[next]


func story_goal(step: String) -> String:
	if step == "wilds" and stage(POST) < 3:
		return _goal(POST, stage(POST))
	if step == "lake" and not _save.flag("wind_arch_seen"):
		return G.t("wind.arch.bearing")
	return ""


func story_targets(step: String) -> Array:
	if step == "wilds" and stage(POST) < 3:
		return [routes[POST].points[stage(POST)] + Vector3.UP * 2.0]
	return []


func _sound(dt: float, p: Vector3, i: int, lake: bool) -> void:
	var a = G.sys("audio")
	if not a:
		return
	if lake and not _heard_wind and _near(p, ARCH, 148.0, 80.0):
		_heard_wind = true
		a.sfx("gust", {"pos": p.move_toward(ARCH, 8.0), "vol": 0.52, "pitch": 0.84})
	if i != _source:
		_beat = 0
		_sound_timer = 1.7 if i == SEA else 0.5
		_source = i
	if (i != SEA and i != SNOW) or stage(i) == 3:
		return
	_sound_timer -= dt
	if _sound_timer > 0.0:
		return
	var q: Vector3 = routes[i].points[2]
	var distance := p.distance_to(q)
	if i == SNOW and distance > 18.0:
		q = _uphill(routes[i].path, p)
	# Play within the mixer's falloff while preserving the bearing of distant chimes.
	a.sfx("bell_small", {"pos": p.move_toward(q + Vector3.UP * 2.0, 10.0),
		"vol": lerpf(0.82, 0.31, smoothstep(25.0, 355.0, distance)), "pitch": 1.12 if _beat == 1 else 0.93})
	_beat = (_beat + 1) % 3
	_sound_timer = [5.2, 0.72, 2.6][_beat] if i == SEA else [3.8, 1.25, 2.4][_beat]
