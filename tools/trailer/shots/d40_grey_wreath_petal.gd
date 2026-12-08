extends "res://tools/trailer/shot.gd"
## d40 · bar 40, the grey wreath (chapter three, quest `flowers` at step `c_e3_try`, morning under the lead sky): the
## wreath they made on day one, gone grey, on the brother's head (ep3_field.gd _dress: day two moves it from the girl's
## hips to his head). She reaches up and touches it, and a petal breaks off: the talk's choice "碰一碰他头上的花冠" fires
## the dialogue hook e3:field.wreathPetal (three grey petals, the paper sound); here her reach (the interact gesture,
## as at any talk) and the hook play without the talk's lines. Close and slow on his head.

const T_TOUCH := 0.2         # s: her reach
const T_PETAL := 0.75        # s: the petal breaks off

var X
var B := Vector3.ZERO        # the brother (ground)
var HEAD := Vector3.ZERO     # his head
var TO := Vector3.ZERO       # from her to him (flat, unit)
var SD := Vector3.ZERO
var _touch := false
var _petal := false


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "7.9", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_try")
	X = R.story_sys.flowers.ext
	for k in ["greyRewind", "greyWind", "greyWater", "greyFire", "greyThread"]:
		X.once(k)
	if not X.led("wreath", false):
		R.note("ledger: wreath not made on day one in this jump; set as after c_e3_wreath")
		X.set_led("wreath", true)
	await R.frames(4)
	B = X.npc_pos("brother")
	B.y = X.height(B.x, B.z)
	HEAD = B + Vector3(0, 1.75, 0)
	var g: Vector3 = X.anchor("flowerGirl")
	# she stands on the side of him away from the girl, an arm's length off
	var away := Vector3(B.x - g.x, 0, B.z - g.z)
	away = away.normalized() if away.length() > 0.2 else Vector3(1, 0, 0)
	SD = Vector3(-away.z, 0, away.x)
	var her: Vector3 = B + away * 0.8 + SD * 0.45
	TO = Vector3(B.x - her.x, 0, B.z - her.z).normalized()
	await R.place(Vector3(her.x, 0.0, her.z), atan2(TO.x, TO.z))
	R.sky.set_time(R.sky.time)
	await R.frames(20)
	# he sits by the bloom: frame his head bone (the wreath rides 14 cm over it) rather than a standing height
	var a = G.sys("cast").actor("brother")      # streamed in once she stands near him
	var sk = a.skeleton if a else null
	R.note("brother actor %s, skeleton %s" % [str(a != null), str(sk != null)])
	if sk:
		var bi: int = sk.find_bone(X.FB.BONE.get("head", "head"))
		if bi >= 0:
			HEAD = sk.global_transform * sk.get_bone_global_pose(bi).origin + Vector3(0, 0.08, 0)
	R.note("brother %s, head %s, wreath on %s" % [str(B), str(HEAD), str(X.field.wreath.visible) if X.field.wreath else "none"])
	await R.frames(2)


func drive(R, t: float) -> void:
	R.move(0.0, 0.0)
	if t >= T_TOUCH and not _touch:
		_touch = true
		R.P.play_action("interact", {"face": HEAD})
		R.note("reach")
	if t >= T_PETAL and not _petal:
		_petal = true
		X.field.hook_wreathPetal(null, null)
		R.note("petal")


func camera(R, t: float):
	# in front of his face, three-quarter on the side away from her (she stays out of frame but for her reaching hand),
	# a little below the wreath, slowly round toward full face (his face looks ~240° round from her side)
	var u := along(t, -1.5, seconds + handles, "smooth")
	var a := lerpf(3.49, 3.05, u)
	var dir: Vector3 = (-TO).rotated(Vector3.UP, a + PI * 0.5)
	var pos: Vector3 = HEAD + dir * lerpf(1.55, 1.35, u) + Vector3(0, lerpf(-0.12, -0.05, u), 0)
	return view(pos, HEAD + Vector3(0, 0.08, 0), lerpf(31.0, 28.0, u))   # long lens: her skirt falls outside the frame
