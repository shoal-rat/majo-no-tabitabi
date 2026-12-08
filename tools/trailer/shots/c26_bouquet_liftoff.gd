extends "res://tools/trailer/shot.gd"
## c26 · bar 26 (0:50) · the bouquet and the road on (quest `flowers`, step `crown`: the girl has given Elaina her
## bouquet, wrapped in her shawl; the girl wears the crown and the wreath). Elaina, the bouquet in her arms, mounts the
## broom beside the girl and climbs away toward the hilltop country on its green ridge; the girl
## waves after her (the cast's own wave gesture). The camera starts low behind the girl and cranes up and away after
## Elaina until the country stands over the wood.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const MOUNT_T := 0.0
const WAVES := [0.35, 1.9, 3.3]
var gp := Vector3.ZERO
var f := Vector3.ZERO
var her := Vector3.ZERO
var to := Vector3.ZERO         # the way to the country (flat)
var crown := Vector3.ZERO
var mounted := false
var _look := Vector3.INF


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await R.story("flowers", "crown")
	var S = R.story_sys
	await lib.read(R, func(): return not S.busy and not lib.talking(R), 80)
	lib.quiet(R, ["sea_wind", "sea_water", "sea_fire", "sea_ice", "sea_ice2", "seaTurn", "waist"])
	var g = lib.npc("flowerGirl")
	gp = g if g is Vector3 else lib.anchor(R, "flowerGirl")
	var fa: float = S.flowers._face("flowerGirl")
	f = Vector3(sin(fa), 0, cos(fa))
	var cr: Dictionary = S.flowers.CROWN
	crown = Vector3(float(cr.x), float(cr.y), float(cr.z))
	to = Vector3(crown.x - gp.x, 0, crown.z - gp.z).normalized()
	# beside the girl, on the country's side of her, facing it
	her = gp + f * 1.6 + to * 1.4
	await R.place(Vector3(her.x, 0.0, her.z), atan2(to.x, to.z))
	await R.frames(6)
	R.note("bouquet %s girl %s she %s crown %s step %s" % [S.flowers.bouquet(), gp, R.P.pos, crown, S.current_id()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	var P = R.P
	if absf(t - MOUNT_T) < 0.5 / 60.0:
		R.tap("broom")
	if t > MOUNT_T + 0.1 and P.on_broom:
		mounted = true
		# up and away toward the country: a steady climbing line over the sea and the wood (no jump held: a held
		# jump at a standstill is the broom's straight-up launch, a white column that fills the frame)
		var k := clampf((t - MOUNT_T) / 4.5, 0.0, 1.0)
		var aim := gp + to * 70.0 + Vector3(0, lerpf(6.0, 30.0, k), 0)
		lib.fly_to(R, aim, 11.0, 2.0)
	for w in WAVES:
		if absf(t - w) < 0.5 / 60.0:
			G.sys("cast").gesture("flowerGirl", "wave")
			R.note("t=%.2f wave; she %s on broom %s" % [t, P.pos, P.on_broom])


func camera(R, t: float):
	# low behind the girl (she waves in the foreground, Elaina lifts off past her) → a crane up to 30 m and back,
	# the look handing from Elaina to the country's green ridge over the wood (she a small figure flying to it)
	var back := -to
	var side := Vector3(-to.z, 0, to.x)
	var u := along(t, -handles, seconds + handles, "smooth")
	var v := along(t, 0.6, seconds + handles, "inOut")
	var pos := (gp + back * 3.4 + side * 1.2).lerp(gp + back * 14.0 + side * 4.0, u)
	var h := lerpf(1.2, 30.0, v)
	var hv: Vector3 = R.P.visual_pos + Vector3(0, 0.5, 0)
	if _look == Vector3.INF:
		_look = hv
	_look = _look.lerp(hv, 1.0 - exp(-(1.0 / 60.0) / 0.3))
	var look := _look.lerp(crown + Vector3(0, 12.0, 0), 0.7 * along(t, 1.2, seconds, "smooth"))
	return view(Vector3(pos.x, R.ground(pos.x, pos.z) + h, pos.z), look, lerpf(50.0, 46.0, v))
