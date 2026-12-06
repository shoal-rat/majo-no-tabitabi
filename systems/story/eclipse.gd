extends Node
## The eclipse over the trial lake (web src/world/journey-weather.js beginEclipse / update). The weather system
## (systems/weather) runs it; this copy is the story's fallback when no weather system is loaded (_own()).
## Begins when she flies over the lake during the step "lake" (within 266 m of the lake's centre on the broom, or the
## quest check at the crossing); its age runs 0 → 36 s in flags.journey_eclipse_age (saved, so a reload resumes it);
## the peak at 14 s sets journey_eclipse_peak (the step's goal); at 36 s it ends: journey_eclipse_seen, and the sun is
## moved on (flags.journey_sun_offset, as the web). The sky draws it: sky.set_eclipse(age) / set_eclipse(null).

const TRIAL_LAKE := Vector2(1725, -48)
const PEAK := 14.0
const END := 36.0

var S
var _drawn = -1.0   # the age last sent to the sky (null = none)


func _init(story) -> void:
	S = story
	name = "eclipse"


func _own() -> bool:
	var w = G.sys("weather")
	return w == null or not w.has_method("begin_eclipse")


func begin() -> bool:
	var sv = G.sys("save")
	if sv == null:
		return false
	var f: Dictionary = sv.flags()
	if not f.get("majo_trial_lake", false) or f.get("journey_eclipse_seen", false) or f.get("journey_eclipse_running", false):
		return false
	f["journey_eclipse_running"] = true
	f["journey_eclipse_age"] = 0.0
	if sv.started and not sv.disabled:
		sv.write(true)
	return true


func start() -> void:
	_drawn = -1.0


func tick(dt: float) -> void:
	if not _own():
		return
	var sv = G.sys("save")
	var P = G.sys("player")
	if sv == null or P == null:
		return
	var f: Dictionary = sv.flags()
	if S.current_id() == "lake" and P.on_broom and Vector2(P.pos.x - TRIAL_LAKE.x, P.pos.z - TRIAL_LAKE.y).length() < 266.0:
		begin()
	var age = null
	if f.get("journey_eclipse_running", false):
		age = minf(END, float(f.get("journey_eclipse_age", 0.0)) + dt)
		f["journey_eclipse_age"] = age
		if age >= PEAK and not f.get("journey_eclipse_peak", false):
			sv.set_flag("journey_eclipse_peak", true)
			S.save()
		if age >= END:
			f["journey_eclipse_running"] = false
			sv.set_flag("journey_eclipse_seen", true)
			var play_time := float(sv.state.get("playTime", 0.0))
			f["journey_sun_offset"] = (2.69 - 0.85) * 1440.0 / (2.0 * PI) - play_time
			S.save()
			age = null
	_draw(age)


func _draw(age) -> void:
	if (age == null and _drawn == null) or (age != null and _drawn != null and absf(float(age) - float(_drawn)) < 0.02):
		return
	_drawn = age
	var sky = G.sys("sky")
	if sky and sky.has_method("set_eclipse"):
		sky.set_eclipse(age)
