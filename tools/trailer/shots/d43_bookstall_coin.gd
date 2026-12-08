extends "res://tools/trailer/shot.gd"
## d43 · bar 43, half a year later (chapter three, quest `flowers` at step `paper`: the bookstall in Eastmoor, afternoon;
## the cut to it, the 「半年后」 banner and the fade play in setup). She steps up to the trestle and pays for the paper:
## the dialogue's `paperCoin` beat (flowers_beats.gd: her "offer" gesture across the counter to the bookseller, the coin
## sound). The camera sits low behind the counter at the bookseller's shoulder, over the books and the paper under its
## stone, as her hand comes across toward it.
## The beat has no coin prop (only the gesture, the sound and a toast), so there is no coin to follow: the shot follows
## her hand instead.

const T_OFFER := 0.35        # s: the paperCoin beat (her offer)

var A := Vector3.ZERO        # the bookstall anchor (the bookseller's place)
var F := Vector3.ZERO        # the stall's facing (toward the customer)
var Rt := Vector3.ZERO       # the stall's right, seen from her side
var FB
var _offered := false


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "14.6", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "paper")
	await R.wait(1.8)             # the fade back from the cut
	FB = R.story_sys.flowers
	A = R.story_sys.anchor("bookstall")
	var f: float = FB._face("bookstall")
	F = Vector3(sin(f), 0, cos(f))
	Rt = Vector3(F.z, 0, -F.x)
	var p: Vector3 = A + F * 3.6 + Rt * 0.25
	await R.place(Vector3(p.x, 0.0, p.z), f + PI)
	R.sky.set_time(R.sky.time)
	var bs = FB._npc_pos("bookseller")
	R.note("bookseller %s, stall %s" % [str(bs), str(A)])


func drive(R, t: float) -> void:
	var p: Vector3 = R.P.pos
	var stand: Vector3 = A + F * 2.05 + Rt * 0.25
	var d := Vector2(stand.x - p.x, stand.z - p.z)
	R.steer(atan2(-F.x, -F.z))
	R.move(0.0, 0.34 * smoothstep(0.05, 0.6, d.length()) if t < T_OFFER else 0.0)
	if t >= T_OFFER and not _offered:
		_offered = true
		var bs = FB._npc_pos("bookseller")
		FB._act("offer", bs if bs is Vector3 else A)
		FB._sfx("coin")
		R.note("offer")


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	var top: float = R.ground(A.x, A.z) + 0.92
	var pos: Vector3 = A + Rt * lerpf(0.75, 0.55, u) + F * lerpf(-0.35, 0.15, u)
	pos.y = top + lerpf(0.42, 0.34, u)
	var hand: Vector3 = R.P.visual_pos + Vector3(0, 1.0, 0)
	var look: Vector3 = (A + F * 1.25 + Vector3(0, 0.0, 0)).lerp(hand, 0.6)
	look.y = lerpf(top + 0.05, hand.y, 0.55)
	return view(pos, look, lerpf(44.0, 40.0, u))
