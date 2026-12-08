extends "res://tools/trailer/shot.gd"
## b49b · bar 49 beat 3 · the jeweller's three stones (quest `mages`, step `c_e2_stones`, the tray at c_e2_stoneTray,
## morning): heat, then cold water. She sends a small fire at the middle stone on the velvet (it glows), then dips the
## hot stone in the bowl of well water beside the tray ({interact}: up off the velvet, over the bowl, in): steam, and the
## glass cracks. Macro on the tray and the bowl.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const FIRE_T := 0.15
const DIP_T := 1.0
var top := Vector3.ZERO
var stone := Vector3.ZERO
var bowl := Vector3.ZERO
var zs := 1.0               # her side of the tray (z)


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "10.0", "god": "1"}


func setup(R) -> void:
	await R.story("mages", "c_e2_stones")
	R.weather({"cover": 0.3, "rain": 0.0})
	var at: Vector3 = lib.anchor(R, "c_e2_stoneTray")
	top = at + Vector3(0, 1.02, 0)
	stone = top + Vector3(0, 0.05, 0)
	bowl = top + Vector3(0.68, 0.0, 0.06)
	await lib.start(R, func(): return not lib.talking(R))
	await R.frames(20)
	R.P.yaw = atan2(stone.x - R.P.pos.x, stone.z - R.P.pos.z)
	zs = 1.0 if R.P.pos.z >= stone.z else -1.0
	R.note("tray %s, she %s, interact %s" % [top, R.P.pos, str(G.sys("interact").current)])


func drive(R, t: float) -> void:
	lib.tick(R)
	if absf(t - FIRE_T) < 0.5 / 60.0:
		lib.cast(R, "fire", stone)
	if absf(t - DIP_T) < 0.5 / 60.0:
		var cur = G.sys("interact").current
		R.note("dip: interact %s" % [str(cur.get("prompt", cur)) if cur is Dictionary else str(cur)])
		R.tap("interact")


func camera(_R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	# low over the velvet on her side of the tray, off to the left of her line: the bowl to the right
	var side := Vector3(0.0, 0.0, zs)
	var a := stone + Vector3(-0.34, 0.2, 0.0) + side * 0.62
	var b := stone + Vector3(-0.2, 0.15, 0.0) + side * 0.46
	var look := stone.lerp(bowl, 0.42) + Vector3(0, -0.01, 0)
	return view(a.lerp(b, u), look, 38.0)
