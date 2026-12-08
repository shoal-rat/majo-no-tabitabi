extends "res://tools/trailer/shot.gd"
## c21b · bar 21 beat 3 (0:41) · a flame on the flowers (quest `flowers`, step c_e3_crown, the sea `bloom`): she throws
## a small fire onto the yellow band; the heads within ~4 m curl away from it and close, smaller, and never burn, then
## open again. The camera pushes in past her shoulder toward the patch at flower height.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const CAST_T := 0.15
var patch := Vector3.ZERO
var her := Vector3.ZERO
var n := Vector3.ZERO          # her line of throw


func _init() -> void:
	seconds = 3.0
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
	var cr: Dictionary = lib.crossing(R, sea, [1, 2, 0], 6.0, gp, 14.0)
	var d: Vector3 = cr.dir
	var y: Array = cr.marks[1]
	# the patch: the middle of the yellow band; she stands 6.5 m off it along the band
	patch = cr.p + d * ((float(y[0]) + float(y[1])) * 0.5)
	patch.y = R.ground(patch.x, patch.z)
	n = Vector3(-d.z, 0, d.x)
	# she stands on whichever side along the band keeps her and the camera in full flowers (not grass with strays)
	var k0: float = lib.full_k(sea, patch - n * 6.5, 2.5) + lib.full_k(sea, patch - n * 8.5, 2.5)
	var k1: float = lib.full_k(sea, patch + n * 6.5, 2.5) + lib.full_k(sea, patch + n * 8.5, 2.5)
	if k1 > k0:
		n = -n
	R.note("full: patch %.2f, her side %.2f / %.2f" % [lib.full_k(sea, patch, 4.0), k0, k1])
	her = patch - n * 6.5
	her.y = R.ground(her.x, her.z)
	await R.place(Vector3(her.x, 0.0, her.z), atan2(patch.x - her.x, patch.z - her.z))
	R.note("crossing %s patch %s band %d she %s" % [cr, patch, sea.band_at(patch.x, patch.z), R.P.pos])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "fire", patch + Vector3(0, 0.3, 0))
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0 and t > 0.0:
		R.note("fire responses %s" % [lib.X(R).sea.responses])


func camera(R, t: float):
	var side := Vector3(-n.z, 0, n.x)
	var u := along(t, -handles - preroll, seconds + handles, "smooth")
	var p := her - n * lerpf(2.6, -1.2, u) + side * lerpf(1.3, 1.0, u)
	var look := patch - n * 0.8
	# 2 m and over: lower, the meadow grass hides the heads
	return view(Vector3(p.x, R.ground(p.x, p.z) + lerpf(2.3, 1.9, u), p.z), Vector3(look.x, R.ground(look.x, look.z) + 0.3, look.z), 50.0)
