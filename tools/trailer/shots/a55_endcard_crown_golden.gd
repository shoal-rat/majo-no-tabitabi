extends "res://tools/trailer/shot.gd"
## a55 · bars 55-60 (1:48-2:00), the end-card plate: in the low evening sun she flies at cruise over the flower sea
## toward the hilltop country (塔冠之国) on its ridge (chapter three, quest `flowers` at step `crown`: the sea bright).
## The camera hangs high at the sea's south-west edge, over the wood, and drifts slowly after her; she passes under the
## lens, rises into the frame over the flower bands and holds the sea line (above the canopy, so she stays legible as
## she shrinks toward the ridge town). The sea and the bands stay wide (no close flower shots). Text sits over it.

const CAM := Vector3(-1330.0, 64.0, 188.0)
const LOOK := Vector3(-1262.0, 40.0, 420.0)
const CROWN := Vector3(-1250.0, 58.0, 455.0)
const BEHIND := 6.0             # m her start sits behind the camera, on its line to the town
const ALT0 := 57.0              # m (absolute) at her start, 7 m under the lens
const ALT1 := 76.0              # m (absolute) she climbs to: the sea line, over the canopy, clear of the town walls
const DRIFT := 24.0             # m the camera drifts toward the town over the take


func _init() -> void:
	seconds = 12.5
	handles = 0.5
	preroll = 1.5
	dialogue = false
	args = {"quality": "ultra", "hour": "17.7", "god": "1", "outfit": "elaina", "broom": "1", "season": "off"}


func setup(R) -> void:
	await R.story("flowers", "crown")
	R.weather({"cover": 0.45, "rain": 0.0})
	var d := Vector3(CROWN.x - CAM.x, 0.0, CROWN.z - CAM.z).normalized()
	var s0 := Vector3(CAM.x, ALT0, CAM.z) - d * BEHIND
	await R.place(s0, atan2(d.x, d.z))
	await R.mount(15.0)


func drive(R, t: float) -> void:
	R.move(0.0, 1.0)
	var p: Vector3 = R.P.pos
	var alt := lerpf(ALT0 + 5.0, ALT1, smoothstep(-2.0, 6.0, t))
	R.steer(atan2(CROWN.x - p.x, CROWN.z - p.z), clampf((alt - p.y) * 0.08, -0.4, 0.35))


func frame(R, t: float) -> void:
	if int(round(t * 60.0)) % 60 == 0:
		R.note("pos %s speed %.1f" % [str(R.P.pos), R.P.broom.speed])


func camera(R, t: float):
	var u := along(t, -handles, seconds + handles, "linear")
	var fwd := Vector3(LOOK.x - CAM.x, 0.0, LOOK.z - CAM.z).normalized()
	var pos := CAM + fwd * DRIFT * ease01(u, "smooth") + Vector3(0, 3.0 * u, 0)
	return view(pos, LOOK + Vector3(0, 2.0 * u, 0), 46.0)
