extends "res://tools/trailer/shot.gd"
## a04 · bar 4 (0:06, the seal 「魔女之旅」 on the downbeat), the open meadow between Fran's forest and the hometown at
## dawn: she comes out over the forest edge high, swoops down at the lens, low over the grass, and rips past a few metres
## to its side. The camera stands low in the meadow looking west at the forest edge (the low sun behind it lights her
## face) and whips a little after her.

const CAM := Vector3(2178.0, 1.5, 12.0)
const FROM := Vector3(2080.0, 0.0, -6.0)
const PASS := Vector3(2178.0, 2.4, 8.5)   # where she goes by the lens (3.5 m to its side, a little above it)


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 0.8
	dialogue = false
	args = {"quality": "ultra", "hour": "6.3", "god": "1", "outfit": "elaina", "broom": "1", "season": "off"}


func setup(R) -> void:
	R.weather({"cover": 0.45, "rain": 0.0})
	var gy: float = R.ground(FROM.x, FROM.z)
	await R.place(Vector3(FROM.x, gy + 15.0, FROM.z), atan2(PASS.x - FROM.x, PASS.z - FROM.z))
	await R.mount(20.0)


func drive(R, t: float) -> void:
	R.P.mana = R.P.max_mana
	R.hold("sprint")
	R.move(0.0, 1.0)
	var p: Vector3 = R.P.pos
	var d := Vector2(PASS.x - p.x, PASS.z - p.z)
	var dist := d.length()
	var before := p.x < PASS.x - 2.0
	var hd := atan2(d.x, d.y) if before else atan2(1.0, 0.15)
	var want_h := lerpf(PASS.y, 15.0, smoothstep(18.0, 95.0, dist)) if before else PASS.y + 1.5
	# a direct pitch (not broom_pitch, whose 6 m/s sink is too slow for a swoop): dive hard toward the wanted height
	var gy: float = R.ground(p.x, p.z)
	R.steer(hd, -0.2 + clampf((gy + want_h - p.y) * 0.09, -0.7, 0.35))


func frame(R, t: float) -> void:
	if int(round(t * 60.0)) % 15 == 0:
		R.note("pos %s d %.1f" % [str(R.P.pos), R.P.pos.distance_to(Vector3(CAM.x, R.ground(CAM.x, CAM.z) + CAM.y, CAM.z))])


func camera(R, t: float):
	var gy: float = R.ground(CAM.x, CAM.z)
	var pos := Vector3(CAM.x, gy + CAM.y, CAM.z)
	var her: Vector3 = R.P.visual_pos
	# a fixed look west, swinging after her as she nears (at most 70° off; the pan is a whip as she goes by)
	var base := Vector3(-30.0, 2.0, -4.0)
	var yb := atan2(base.x, base.z)
	var to := her + Vector3(0, 0.3, 0) - pos
	var yh := atan2(to.x, to.z)
	var k := clampf(1.0 - (to.length() - 5.0) / 45.0, 0.0, 1.0)
	var dy := clampf(angle_difference(yb, yh), -1.22, 1.22) * (0.3 + 0.7 * ease01(k, "smooth"))
	var yaw := yb + dy
	var flat := Vector2(to.x, to.z).length()
	var pitch := lerpf(atan2(base.y, Vector2(base.x, base.z).length()), atan2(to.y, maxf(flat, 1.0)), 0.3 + 0.6 * ease01(k, "smooth"))
	pitch = clampf(pitch, -0.3, 0.45)
	var look := pos + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * 10.0
	return view(pos, look, 50.0)
