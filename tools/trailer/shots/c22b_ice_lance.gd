extends "res://tools/trailer/shot.gd"
## c22b · bar 22 alt (0:42) · the small ice lance into the flowers (quest `flowers`, step c_e3_crown, the sea `bloom`): she throws ice onto a
## seam of the red and blue bands; a 5 m patch frosts white at once and bows; from 1.6 s the frost withdraws from the
## rim to the middle (gone by ~4 s) and every head it leaves comes back brighter than before (they drank it). The camera
## looks down ~60° from 11 m over her shoulder and descends slowly to 6 m, turning a little, she at the patch's edge.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const CAST_T := 0.1
var patch := Vector3.ZERO
var her := Vector3.ZERO


func _init() -> void:
	seconds = 5.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await lib.sea_setup(R)
	var sea = lib.X(R).sea
	var girl = lib.npc("flowerGirl")
	var gp: Vector3 = girl if girl is Vector3 else lib.anchor(R, "flowerGirl")
	var cr: Dictionary = lib.crossing(R, sea, [0, 1, 2, 0], 6.0, gp, 14.0)
	var d: Vector3 = cr.dir
	var b: Array = cr.marks[2]
	# the patch on the blue band's middle (red and yellow either side); she stands 6.5 m off it along the band
	patch = cr.p + d * ((float(b[0]) + float(b[1])) * 0.5)
	patch.y = R.ground(patch.x, patch.z)
	var n := Vector3(-d.z, 0, d.x)
	# her side along the band: the one in full flowers (not grass with strays)
	if lib.full_k(sea, patch + n * 6.5, 3.0) > lib.full_k(sea, patch - n * 6.5, 3.0):
		n = -n
	R.note("full: patch %.2f (r 9), her %.2f" % [lib.full_k(sea, patch, 9.0), lib.full_k(sea, patch - n * 6.5, 3.0)])
	her = patch - n * 6.5
	her.y = R.ground(her.x, her.z)
	await R.place(Vector3(her.x, 0.0, her.z), atan2(patch.x - her.x, patch.z - her.z))
	R.note("crossing %s patch %s band %d she %s" % [cr, patch, sea.band_at(patch.x, patch.z), R.P.pos])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - CAST_T) < 0.5 / 60.0:
		# the small lance aimed 1.6 m into the ground at the patch (aimed at the heads it flies flat over them and
		# expires without touching anything): it strikes the patch, a 2.4 m frost burst; the sea's own frost (5 m) then
		# withdraws from the rim (c22 is the big form: sigil, whiteout, ice slab, no withdrawal in the take)
		lib.cast(R, "ice", patch - Vector3(0, 1.6, 0))
	if absf(fmod(t + 10.0, 1.0)) < 0.5 / 60.0 and t > 0.0:
		R.note("ice age %.2f responses %s" % [lib.X(R).sea.ice_age, lib.X(R).sea.responses])


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smooth")
	# over her shoulder and up, looking down ~60° on the patch (straight down the heads read as flat discs), descending
	# from 11 m to 6 m with a slow turn; she in the lower frame, the frost and its withdrawal filling the middle
	var c := her.lerp(patch, 0.6)
	var h := lerpf(11.0, 6.0, u)
	var to := (patch - her).normalized().rotated(Vector3.UP, lerpf(-0.3, 0.3, u))
	var pos := c - to * (h * 0.6) + Vector3(0, h, 0)
	return view(pos, c + Vector3(0, 0.3, 0), 54.0)
