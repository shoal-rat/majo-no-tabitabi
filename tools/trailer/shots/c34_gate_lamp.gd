extends "res://tools/trailer/shot.gd"
## c34 · bar 34 beat 1 · the last lamp, over the north gate (quest `flowers`, step `c_e3_south`, night): the nine wall
## lamps of the circuit already burn (the circuit's own lamp state, set as the step before leaves it); her fire lands on
## the gate's lamp (it stands in the gate passage, under the wall walk) on the downbeat and it flares. The camera holds
## on the gate from the street inside, over her shoulder: the houses either side, the lamp under the arch and the night
## slope beyond it, with the slightest drift in; her fire streaks down the street into the arch.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const HIT_T := 0.0
var lp := Vector3.ZERO
var her := Vector3.ZERO
var cast_t := -0.3
var _lit := false


func _init() -> void:
	seconds = 2.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func setup(R) -> void:
	await lib.jump(R, "c_e3_south")
	var T = lib.X().town
	for i in range(1, T.lamps.size()):
		T._lamp_set(i, 1)
	lp = T.lamps[0].pos
	var E = G.sys("elements")
	if E:
		E.wet_ground(lp, 4.0, 600.0)         # the fire stays in the lamp, not in the grass by the gate
	her = Vector3(lp.x + 1.6, 0.0, lp.z + 9.5)
	await R.place(her, atan2(lp.x - her.x, lp.z - her.z))
	her = R.P.pos
	await R.frames(20)
	cast_t = HIT_T - lib.delay_of("fire") - (her + Vector3(0, 1.3, 0)).distance_to(lp) / 38.0
	R.note("lamp0 %s, she %s, brother %s, hour %.2f, cast at t=%.3f" % [lp, her, str(lib.npc("brother")), R.sky.hour(), cast_t])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - cast_t) < 0.5 / 60.0:
		lib.cast(R, "fire", lp + Vector3(0, 0.05, 0))


func frame(R, t: float) -> void:
	if not _lit and lib.X().town._lamp_state(0) > 0:
		_lit = true
		R.note("gate lamp caught at t=%.3f (frame %d)" % [t, roundi((t + handles) * 60.0)])


func camera(_R, t: float):
	var u := along(t, -0.5, seconds + handles, "linear")
	# over her right shoulder, eye height (she stands at lp + (1.6, 9.5)): her in the lower right, the lamp centre
	var pos := lp + Vector3(lerpf(2.35, 2.2, u), lerpf(0.25, 0.22, u), lerpf(12.1, 11.6, u))
	return view(pos, lp + Vector3(0.0, 0.6, 0.0), lerpf(44.0, 40.0, u))
