extends "res://tools/trailer/shot.gd"
## c31 · bar 31 · the brazier at the north gate (quest `flowers`, step `c_e3_dusk`, dusk): the senior guard's talk is
## played through first (she walks up, he asks for a light, the first answer 点火), then in the take her fire lands in
## the brazier on the downbeat: the burst, then the flames and the smoke standing up off the day's flowers against the
## dusk. Low angle (just over the grass), pushing in toward the bowl, the gate's tower behind. The grass round the brazier
## is marked watered first (elements.wet_ground, what a water cast leaves on the ground, without its splash), so the fire
## stays in the bowl instead of running through the grass round it.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const HIT_T := 0.0
var b := Vector3.ZERO        # the bowl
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
	await lib.jump(R, "c_e3_dusk")
	var X = lib.X()
	var a: Vector3 = R.story_sys.anchor("c_e3_brazier")
	b = Vector3(a.x, R.ground(a.x, a.z) + 1.05, a.z)
	# walk up to the brazier on foot: the senior's talk, the first answer (light it)
	await R.place(Vector3(a.x + 1.0, 0.0, a.z - 4.0), atan2(-1.0, 4.0))
	for k in 12:
		await R.frames(10)
		await lib.read(R, func(): return not lib.talking(R), 80)
		if str(X.town.d_state) == "light":
			break
	R.note("dusk talk: d_state %s, step %s, hour %.2f" % [X.town.d_state, R.story_sys.current_id(), R.sky.hour()])
	var E = G.sys("elements")
	if E:
		E.wet_ground(Vector3(a.x, 0, a.z), 5.0, 600.0)
	her = Vector3(a.x + 0.9, 0.0, a.z - 4.6)
	await R.place(her, atan2(a.x - her.x, a.z - her.z))
	her = R.P.pos
	await R.frames(20)
	cast_t = HIT_T - lib.delay_of("fire") - (her + Vector3(0, 1.3, 0)).distance_to(b) / 38.0
	R.note("she %s, bowl %s, guard %s, cast at t=%.3f" % [her, b, str(lib.npc("seniorGuard")), cast_t])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - cast_t) < 0.5 / 60.0:
		lib.cast(R, "fire", b + Vector3(0, 0.05, 0))


func frame(R, t: float) -> void:
	var X = lib.X()
	if not _lit and X and X.town.fire_fx != null:
		_lit = true
		R.note("brazier lit at t=%.3f (frame %d)" % [t, roundi((t + handles) * 60.0)])


func camera(_R, t: float):
	var u := along(t, -0.5, seconds + handles, "inOut")
	var g := b.y - 1.05
	var a := Vector3(b.x + 5.6, g + 1.25, b.z - 5.5)
	var c := Vector3(b.x + 2.9, g + 1.1, b.z - 2.9)
	var look := b + Vector3(-0.3, lerpf(0.9, 1.6, u), 0.5)
	return view(a.lerp(c, u), look, lerpf(50.0, 46.0, u))
