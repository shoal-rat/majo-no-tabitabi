extends Node3D
## Fran's finale of the evaluation (web src/story/fran-meteor.js): once the spar has a result and she stands within
## 38 m of the trial ground, Fran gathers light at her wand, the camera pulls wide, a stone falls on the valley to the
## west and the trial lake is made (world.set_flooded(true), flag majo_trial_lake, event "journey:trial-impact"). Enter
## skips after 0.55 s (the impact still happens). A cutscene: G.mode "cutscene", her control off.
##   active · time · tick(dt) · reset()

const DESCENT := preload("res://assets/story/ep1/falling_star.ogg")
const WATER := preload("res://assets/story/ep1/first_water.ogg")
const THROW_T := 1.54
const WIDE_T := 1.85
const IMPACT_T := 4.8
const END_T := 9.1
const TRIAL_LAKE := Vector2(1725, -48)

var S
var source: AudioStreamPlayer
var shot = null
var fx: Node3D
var focus: Node3D
var fall: Node3D
var target: Node3D
var wave: Node3D
var art := preload("res://systems/story/client/trial_comet.gd").new()
var _lake := TRIAL_LAKE


func _init(story) -> void:
	S = story
	name = "finale"


var active: bool:
	get: return shot != null
var time: float:
	get: return float(shot.time) if shot else 0.0


func _ready() -> void:
	# Catch the held tip after the actor's final hand and cloth pass.
	process_priority = 150
	set_process(false)
	var raw = null
	if FileAccess.file_exists("res://assets/world/water.json"):
		raw = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/water.json"))
	if raw is Dictionary and raw.get("trialLake") is Dictionary:
		_lake = Vector2(float(raw.trialLake.x), float(raw.trialLake.z))


func _build() -> void:
	fx = Node3D.new()
	fx.name = "trial_meteor"
	(G.world_root if G.world_root else self).add_child(fx)
	focus = Node3D.new()
	fall = Node3D.new()
	wave = Node3D.new()
	target = Node3D.new()
	for n in [focus, fall, wave, target]:
		fx.add_child(n)
	art.build(focus, fall, target, wave)
	fx.visible = false
	source = AudioStreamPlayer.new()
	source.bus = &"Sfx"
	add_child(source)


## Start the water on contact, independent of the duration of a slow
## frame. A skip discards the fall, even if the device has no mixer.
func _sound(track: AudioStream) -> void:
	source.stream = track
	source.volume_db = -2.0
	source.play()


func _cam(pos: Vector3, look: Vector3, dur: float, ease_type := "inOut") -> void:
	var cam = G.sys("camera")
	if cam and cam.has_method("cinematic"):
		cam.cinematic(pos, look, dur, ease_type)


func _fran_pos() -> Vector3:
	var C = G.sys("cast")
	var n = C.get_npc("fran") if C else null
	return n.pos if n else S.anchor("franTrial")


func _process(_dt: float) -> void:
	if not shot or shot.wide:
		return
	var n = shot.teacher
	if n and is_instance_valid(n.wand) and n.wand.is_inside_tree() and n.wand.visible:
		focus.global_position = n.wand.to_global(Vector3(0.009, 0.275, -0.003))
	else:
		focus.global_position = _fran_pos() + Vector3.UP * 1.48


## The last dive can end on either side of the pupil, behind the tall
## stones, even still on the broom. Choose a clear reverse on that spot.
func _raise(n, point: Vector3) -> void:
	var at := _fran_pos()
	var mark := at + Vector3.UP * 1.26
	var face := Vector3(point.x - at.x, 0.0, point.z - at.z).normalized()
	var az := atan2(face.x, face.z)
	if n:
		# Release the last landing loop, or the actor returns to the
		# airborne fall cycle after its one-shot landing finishes.
		n.yaw = az
		n.walking = true
		n.flight = null   # coast level when the final answer came from the air
		if not n.air:
			n.posed = "idle"
			if n.actor:
				n.actor.play("idle", {"fade": 0.19})
		if n.actor:
			if n.actor.pose and n.actor.pose.stage_wand:
				n.actor.pose.stage_wand.raise_time = 0.0
			n.actor.play("cast_raise", {"layer": "upper", "speed": 0.34, "restart": true})
	var camera = G.sys("camera")
	if not camera:
		return
	var pupil = G.sys("player")
	var best := mark + face * 2.8
	var score := -INF
	for angle in [0.31, 0.48, 0.69, -0.12, -0.38, -0.61, 0.93, -0.98, 1.27, -1.32]:
		var dir := face.rotated(Vector3.UP, angle)
		var eye: Vector3 = camera.dialogue_eye(mark, mark + dir * 2.51 - Vector3.UP * 0.44)
		var weight := mark.distance_to(eye) - absf(angle - 0.27) * 1.88
		for edge in [-1.29, -0.65, 0.65, 1.29]:
			var side: Vector3 = dir.cross(Vector3.UP) * edge
			if camera.dialogue_blocked(mark + side, eye) or camera.dialogue_blocked(mark + side - Vector3.UP * 0.51, eye):
				weight -= 0.27
		if pupil:
			var chest: Vector3 = pupil.pos + Vector3.UP * 1.29
			if chest.distance_squared_to(Geometry3D.get_closest_point_to_segment(chest, eye, mark)) < 0.72:
				weight -= 3.2
		if weight > score:
			score = weight
			best = eye
	camera.conversation({"eye": best, "aim": mark, "fov": 43.0, "pan": mark + Vector3.UP * 0.26, "pan_time": 1.13})


func _put_back() -> void:
	if shot.get("returned", false):
		return
	shot["returned"] = true
	var n = shot.teacher
	if not n:
		return
	var cast = G.sys("cast")
	n.walking = false
	if n.actor and n.actor.pose and n.actor.pose.stage_wand:
		n.actor.pose.stage_wand.raise_time = -1.0
	if n.actor and n.actor.upper_state in ["cast_end", "cast_raise"]:
		n.actor.stop("upper", 0.12)
	if cast and n.anchor == "franTrial":
		cast.air_pose("fran", cast.stand_point("fran", "franTrial"), 0.0, false)


func _start() -> void:
	if fx == null:
		_build()
	var w = G.sys("world")
	var point := Vector3(_lake.x, w.height_at(_lake.x, _lake.y) if w and w.has_method("height_at") else 0.0, _lake.y)
	shot = {"time": 0.0, "point": point, "wide": false, "impact": false, "settle": false, "following": false}
	fx.visible = true
	focus.visible = true
	fall.visible = false
	target.visible = false
	wave.visible = false
	target.global_position = point + Vector3(0, 1.42, 0)
	art.gather(0.0, THROW_T)
	G.mode = "cutscene"
	var P = G.sys("player")
	if P:
		P.set_control(false)
	var C = G.sys("cast")
	shot["teacher"] = C.get_npc("fran") if C else null
	shot["thrown"] = false
	var teacher := _fran_pos()
	var combat = G.sys("combat")
	if combat and combat.ctext:
		combat.ctext.clear()
	_raise(shot.teacher, point)
	_process(0.0)
	set_process(true)
	var ui = G.sys("ui")
	if ui:
		ui.letterbox(true)
		var inp = G.sys("input")
		var touch: bool = inp != null and inp.get("touch") == true
		ui.toast(G.t("story.spar.valley", {"skip": G.t("story.spar.skipTouch" if touch else "story.spar.skipKey")}), {"dur": 3.3, "icon": "earth"})
	var A = G.sys("audio")
	if A:
		A.sfx("cast_earth", {"pos": teacher, "vol": 0.7})


func _hit() -> void:
	if shot == null or shot.impact:
		return
	shot.impact = true
	var sv = G.sys("save")
	if sv and not sv.flag("majo_trial_lake"):
		var w = G.sys("world")
		if w and w.has_method("set_flooded"):
			w.set_flooded(true)
		sv.set_flag("majo_trial_lake", true)
		G.emit("journey:trial-impact", {"x": shot.point.x, "z": shot.point.z})
		S.save()
	fall.visible = false
	target.visible = false
	wave.global_position = Vector3(shot.point.x, 0.29, shot.point.z)
	wave.visible = true
	S.scenes.shake(0.38, 0.72)
	var A = G.sys("audio")
	if A:
		A.sfx("shatter_rock", {"vol": 0.69})
		A.sfx("quake", {"vol": 0.54})
	if shot.time >= IMPACT_T:
		_sound(WATER)


func _front(radius: float) -> void:
	var world = G.sys("world")
	if world and world.has_method("lake_front"):
		world.lake_front(_lake, radius)


func _release() -> void:
	if shot == null:
		return
	_put_back()
	set_process(false)
	source.stop()
	if shot.impact:
		_front(-1.0)
	shot = null
	var ui = G.sys("ui")
	if ui:
		ui.letterbox(false)
	if fx:
		fx.visible = false
	var cam = G.sys("camera")
	if cam and cam.has_method("release"):
		cam.release(true)
	if G.mode == "cutscene":
		G.mode = "play"
		var P = G.sys("player")
		if P:
			P.set_control(true)


func reset() -> void:
	_release()


func _skip_pressed() -> bool:
	var ui = G.sys("ui")
	if ui and ui.get("input") and ui.input.has_method("code_pressed") and ui.input.code_pressed("Enter"):
		return true
	return Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)


func tick(dt: float) -> void:
	var sv = G.sys("save")
	var v = S.vars()
	if shot == null and G.mode == "play" and S.current_id() == "duel" and v is Dictionary and str(v.get("franResult", "")) != "" \
			and sv and not sv.flag("majo_trial_lake") and S.near(S.anchor("franTrial"), 38.0):
		var cast = G.sys("cast")
		if cast and cast.preparing("fran"):
			return
		_start()
	if shot == null:
		return
	var d: Dictionary = shot
	var p: Vector3 = d.point
	d.time += dt
	if d.time > 0.55 and _skip_pressed():
		_hit()
		_release()
		return
	var music = G.sys("audio")
	if music and music.settings.sfx > 0.001:
		var room := smoothstep(THROW_T-0.1, WIDE_T+0.37, d.time)
		room *= 1.0-smoothstep(IMPACT_T+2.03, END_T-0.13, d.time)
		# The camera is well above the valley now. Leave the nearby
		# birds and the wind in the leaves on the trial ground.
		music.give_room(0.61*room, 0.94*room)
	if not d.wide:
		if d.time >= THROW_T and not d.thrown:
			d.thrown = true
			if d.teacher and d.teacher.actor:
				d.teacher.actor.play("cast_end", {"layer": "upper", "restart": true})
		if d.teacher and d.teacher.actor and d.teacher.actor.pose and d.teacher.actor.pose.stage_wand:
			d.teacher.actor.pose.stage_wand.raise_time = d.time
		art.gather(d.time, THROW_T)
		if d.time >= WIDE_T:
			d.wide = true
			_sound(DESCENT)
			focus.visible = false
			set_process(false)
			target.visible = true
			_cam(p + Vector3(111, 77, 117), p + Vector3(33, 85, -24), 0.0)
			_put_back()
	elif not d.following:
		d.following = true
		_cam(p + Vector3(66, 43, 79), p + Vector3(3, 11, -1), IMPACT_T - WIDE_T, "in")
	if d.wide and not d.impact:
		fall.visible = true
		var u := clampf((d.time - WIDE_T) / (IMPACT_T - WIDE_T), 0.0, 1.0)
		art.descend(fall, p, u)
		if d.time >= IMPACT_T:
			_hit()
	if d.impact:
		var age := maxf(0.0, d.time - IMPACT_T)
		if not d.get("filled", false):
			d["filled"] = age > 2.2
			_front(-1.0 if d.filled else 3.0+146.0*age)
		art.collapse(fall, p, age)
		art.break_water(age, p.y-wave.global_position.y)
		if not d.settle:
			d.settle = true
			_cam(p + Vector3(113, 101, 135), p - Vector3.UP*2.7, 3.64, "out")
	if d.time >= END_T:
		_release()
