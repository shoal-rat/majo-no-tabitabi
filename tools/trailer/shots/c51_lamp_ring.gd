extends "res://tools/trailer/shot.gd"
## c51 · bar 51 beats 1–2 · the lit ring of wall lamps from above (quest `flowers`, step `c_e3_south`, night): all ten
## lamps burn (the circuit and the gate lamp shown lit), the brazier glows outside the north gate. The camera starts
## over the roofs looking straight down on the ring and pulls up and away, rising and tilting toward the north gate.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const C := Vector3(-1250.0, 50.0, 455.0)


func _init() -> void:
	seconds = 2.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func setup(R) -> void:
	await lib.jump(R, "c_e3_south")
	var T = lib.X().town
	for i in T.lamps.size():
		T._lamp_show(i, 1)        # shown lit (the gate lamp's state stays off: its scene does not start)
	await R.place(Vector3(C.x + 4.0, 0.0, C.z + 30.0), PI)
	R.settle(C)
	R.note("hour %.2f, lamps %d, brazier %s" % [R.sky.hour(), T.lamps.size(), T.fire_fx != null])
	lib.fast(R, false)


func camera(_R, t: float):
	var u := along(t, -0.5, seconds + handles, "linear")
	var pos := C + Vector3(lerpf(0.0, 5.0, u), lerpf(60.0, 82.0, u), lerpf(4.0, 36.0, u))
	var look := C + Vector3(0, 0, lerpf(2.0, -6.0, u))
	return view(pos, look, lerpf(64.0, 56.0, u), deg_to_rad(lerpf(0.0, 6.0, u)))
