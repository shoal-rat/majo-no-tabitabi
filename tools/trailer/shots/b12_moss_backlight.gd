extends "res://tools/trailer/shot.gd"
## b12 · bar 12 · the night search on the crash roof (quest `mages`, step `c_e2_mossPatch`, c_e2_crashSite, night): she
## turns the afternoon back with 溯光 (the back-light) on the spot where the tiles fell: a pale ring of tick marks turns
## the wrong way, motes are drawn back in, then the tiles' slide shows in faint lines over the eave and a clean patch in
## the moss beside the spot. The 溯光 runs as her own (craft rewind: scan + start on the site, as her aim + {attack}
## would). The camera cranes down over the moonlit roofs onto the site.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const REWIND_T := 0.35
var at := Vector3.ZERO
var her := Vector3.ZERO
var rw


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "22.5", "god": "1"}


func _armed(_R) -> bool:
	var craft = G.sys("craft")
	if craft == null or craft.rewind == null:
		return false
	for s in craft.rewind.sites:
		if str(s.get("site", "")) == "c_e2_moss":
			return true
	return false


func setup(R) -> void:
	await R.story("mages", "c_e2_mossPatch")
	R.weather({"cover": 0.45, "rain": 0.0})
	at = lib.anchor(R, "c_e2_crashSite")
	await lib.start(R, func(): return not lib.talking(R) and _armed(R), Vector3(0.0, 0.0, 1.6))
	var craft = G.sys("craft")
	rw = craft.rewind if craft else null
	her = R.P.pos
	R.P.yaw = atan2(at.x - her.x, at.z - her.z)
	R.note("site %s, she %s, armed %s, knows rewind %s" % [at, her, _armed(R), craft.knows("rewind") if craft else false])


func drive(R, t: float) -> void:
	if absf(t - REWIND_T) < 0.5 / 60.0 and rw:
		var ok: bool = rw.scan(at)
		var go: bool = ok and rw._start()
		R.note("rewind scan %s start %s" % [ok, go])
	if absf(t - 3.0) < 0.5 / 60.0:
		R.note("step now %s" % R.story_sys.current_id())


func camera(R, t: float):
	var u := along(t, -handles - preroll, 2.4, "smoother")
	# from high over the roofs south-east of the site, down to a low three-quarter on it (her on the left)
	var a := at + Vector3(9.0, 13.0, -11.0)
	var b := at + Vector3(2.6, 1.7, -3.0)
	var look := at.lerp(her, 0.25) + Vector3(0, lerpf(-1.0, 0.25, u), 0)
	var pos := spline([a, a.lerp(b, 0.55) + Vector3(0, 1.5, 0), b], u)
	return view(pos, look, lerpf(48.0, 44.0, u))
