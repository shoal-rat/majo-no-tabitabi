extends "res://tools/trailer/shot.gd"
## c34b · bar 34 beat 3 · the lantern on the road to the forest (quest `flowers`, step `c_e3_south`, night): the wall
## lamps burn; the gate lamp's state is set lit in setup (the take c34 shows her fire catching it), which starts the
## step's scene as in play: the young guard, out of uniform, walks out of the gate and down the slope toward the wood
## with a lantern. She stands in the gate's outer mouth watching him go; the camera, just over her hat, pushes slowly
## past her shoulder toward the small warm light going away down the slope into the dark.
## Workaround (game issue): ep3_town.tick8 moves the lantern with him only in play mode, so while the scene's lines are up
## (exactly when it is shown) the lantern stays at the gate while he walks on; here frame() puts it in his hand each
## frame with tick8's own offset.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const WALK := 12.0           # s he has walked when the take's t = 0 comes (he reaches the road bend at ~24 s and stops)
var her := Vector3.ZERO
var road := Vector3.ZERO


func _init() -> void:
	seconds = 2.5
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func _lant(_R) -> Vector3:
	var b = lib.X().npc("brother")
	if b == null:
		return road
	return b.pos + Vector3(-0.32, 0.85, 0.12).rotated(Vector3.UP, b.yaw)


## tick8's lantern follow, run while the scene's lines hold the mode at "talk"
func _carry(R) -> void:
	var T = lib.X().town
	if T.lantern and T.lantern.visible:
		T.lantern.global_position = _lant(R)


func frame(R, _t: float) -> void:
	_carry(R)


func setup(R) -> void:
	await lib.jump(R, "c_e3_south")
	var T = lib.X().town
	for i in range(1, T.lamps.size()):
		T._lamp_set(i, 1)
	road = R.story_sys.anchor("c_e3_road2")
	# on foot just outside the gate (the arch z 413–417), right of his path out (x ≈ -1250.2 here), facing down the road
	her = Vector3(-1248.6, 0.0, 410.5)
	await R.place(her, atan2(road.x - her.x, road.z - her.z))
	her = R.P.pos
	await R.frames(10)
	# the gate lamp lit: the step's scene starts (he walks out with the lantern, she is held still)
	T._lamp_set(0, 1)
	await R.frames(10)
	R.note("gate lamp %d, south on %s, brother %s" % [T._lamp_state(0), T._south_on, str(lib.npc("brother"))])
	for k in roundi((WALK - preroll - handles) * 60.0):
		await R.frames(1)
		_carry(R)
	her = R.P.pos
	R.settle(_lant(R))
	R.note("she %s (broom %s), brother %s, lantern %s, hour %.2f" % [her, R.P.on_broom, str(lib.npc("brother")), _lant(R), R.sky.hour()])
	lib.fast(R, false)


func camera(R, t: float):
	var u := along(t, -0.5, seconds + handles, "linear")
	var lant: Vector3 = _lant(R)
	var d := Vector3(lant.x - her.x, 0, lant.z - her.z).normalized()
	var right := Vector3(-d.z, 0, d.x)
	# just over her hat, off her right shoulder: the hat brim low left, the light centre, the slope and the wood above it;
	# the push carries the lens past her shoulder
	var pos := her - d * lerpf(1.7, 0.8, u) + right * lerpf(0.45, 0.85, u) + Vector3(0, lerpf(1.95, 1.85, u), 0)
	return view(pos, lant + Vector3(0, 2.2, 0), lerpf(38.0, 30.0, u))
