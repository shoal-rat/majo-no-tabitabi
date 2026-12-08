extends "res://tools/trailer/shot.gd"
## b51b · bar 51 beat 3 · the chase again, Fran's broom alone (quest `apprentice`, step `c_e1_chaseRun`, morning): the
## second low run of the chase, after Fran comes down out of the high loop and ducks under the branches at
## c_e1_chase18 to thread the trunks at 3–4 m (chase19 … 24). The chase runs untimed with Elaina on Fran's line until
## Fran comes down past c_e1_chase17; in the take the camera rides low right behind Fran's broom and its glints (Elaina
## further back, behind the camera).

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
var _k := -999.0
var _last := Vector3.INF
var _head := 99.0
var _y := 0.0


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "9.5", "god": "1"}


func setup(R) -> void:
	await R.story("apprentice", "c_e1_chaseRun")
	R.weather({"cover": 0.3, "rain": 0.0})
	var f = lib.npc("fran")
	var a: Vector3 = lib.anchor(R, "c_e1_chase1")
	var start: Vector3 = f if f is Vector3 else lib.anchor(R, "c_e1_chaseFran")
	var dir := Vector3(a.x - start.x, 0.0, a.z - start.z).normalized()
	var me := start - dir * 7.0
	await R.place(Vector3(me.x, 0.0, me.z), atan2(dir.x, dir.z))
	await R.mount(10.0)
	var p17: Vector3 = lib.anchor(R, "c_e1_chase17")
	var p18: Vector3 = lib.anchor(R, "c_e1_chase18")
	var seg := Vector2(p18.x - p17.x, p18.z - p17.z)
	var CO = R.story_sys.layer.kit.companions
	lib.fast(R, true)
	for i in 6000:
		lib.shadow(R, "fran", 8.0)
		if lib.talking(R):
			R.ui.input.press("Space")
		await R.frames(1)
		f = lib.npc("fran")
		# Fran on her way down from chase17 to chase18, a third of the way
		if f is Vector3 and int(CO.state("fran").at) >= 17 and Vector2(f.x - p17.x, f.z - p17.z).dot(seg) > 0.2 * seg.length_squared():
			break
	lib.fast(R, false)
	R.note("fran %s at %s, she %s, chase18 %s" % [str(lib.npc("fran")), str(CO.state("fran")), R.P.pos, p18])


func drive(R, t: float) -> void:
	lib.follow(R, "fran", 0.45, 9.0)
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("fran %s she %s" % [str(lib.npc("fran")), R.P.pos])


func camera(R, _t: float):
	var f = lib.npc("fran")
	if not (f is Vector3):
		return null
	var s: Vector3 = f
	if _k != R.t:
		_k = R.t
		var k := 1.0 - exp(-(1.0 / 60.0) / 0.3)
		if _last != Vector3.INF and Vector2(s.x - _last.x, s.z - _last.z).length() > 0.03:
			var h := atan2(s.x - _last.x, s.z - _last.z)
			_head = h if _head > 50.0 else _head + angle_difference(_head, h) * k
		_y = s.y if _last == Vector3.INF else lerpf(_y, s.y, k * 1.5)
		_last = s
	var h0: float = _head if _head < 50.0 else 0.0
	var fwd := Vector3(sin(h0), 0, cos(h0))
	var base := Vector3(s.x, _y, s.z)
	return view(base - fwd * 3.6 + Vector3(0, 0.75, 0) + fwd.cross(Vector3.UP) * 0.4, base + fwd * 9.0 + Vector3(0, 0.6, 0), 62.0)
