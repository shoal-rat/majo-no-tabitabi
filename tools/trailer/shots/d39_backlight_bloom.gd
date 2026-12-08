extends "res://tools/trailer/shot.gd"
## d39 · bar 39, 「溯光」 on the girl's bloom (chapter three, quest `flowers` at step `c_e3_try`, morning under the lead sky,
## the grey sea). She stands a few steps from the girl and turns the back-light on her (the {rewind} key: the aim out,
## the aim on the girl, {attack}): the stage's own target (ep3_field.gd, craft rewind.offer "grey_girl") plays the usual
## run (silver-blue motes, the tick ring turning the wrong way, the ripple), and on craft:restored the fallen red petals
## rise back onto the bloom round her waist. Slow push-in past Elaina's shoulder onto the bloom.

const T_AIM := -0.4          # s: {rewind}: the back-light's aim out
const T_RUN := 0.15          # s: {attack}: history runs (1.8 s), then the petals rise (1.6 s)

var G0 := Vector3.ZERO       # the girl (ground)
var FD := Vector3.ZERO       # the way the girl faces
var SD := Vector3.ZERO       # her right
var HER := Vector3.ZERO      # where Elaina stands
var cr
var _aim := false
var _run := false


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "7.9", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_try")
	var X = R.story_sys.flowers.ext
	for k in ["greyRewind", "greyWind", "greyWater", "greyFire", "greyThread"]:
		X.once(k)
	G0 = X.anchor("flowerGirl")
	G0.y = X.height(G0.x, G0.z)
	var f: float = X.face("flowerGirl")
	FD = Vector3(sin(f), 0, cos(f))
	SD = Vector3(-FD.z, 0, FD.x)
	HER = G0 + FD * 3.4 - SD * 0.9
	await R.place(Vector3(HER.x, 0.0, HER.z), atan2(G0.x - HER.x, G0.z - HER.z))
	HER = R.P.pos
	R.sky.set_time(R.sky.time)
	cr = G.sys("craft")
	R.note("rewind known %s; brother %s" % [cr.knows("rewind") if cr else false, str(X.npc_pos("brother"))])
	await R.frames(2)


func drive(R, t: float) -> void:
	R.move(0.0, 0.0)
	if t >= T_AIM and not _aim:
		_aim = true
		R.tap("rewind")
		R.note("back-light out")
	if cr and _aim:
		cr.set_aim(G0 + Vector3(0, 0.7, 0))
	if t >= T_RUN and not _run:
		_run = true
		R.tap("attack")
		R.note("back-light runs")


func frame(R, t: float) -> void:
	if cr and cr.rewind and _run and not cr.rewind.run.is_empty() and int(round(t * 60.0)) % 30 == 0:
		R.note("run t %.2f" % float(cr.rewind.run.t))


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	var waist: Vector3 = G0 + Vector3(0, 0.55, 0)
	# beside her rather than over her shoulder: she holds the frame's right edge, the bloom and the rising petals the rest
	var start: Vector3 = HER + (HER - G0).normalized() * 1.6 + SD * 1.9 + Vector3(0, 1.5, 0)
	var end: Vector3 = HER - (HER - G0).normalized() * 0.4 + SD * 1.7 + Vector3(0, 1.25, 0)
	return view(start.lerp(end, u), waist, lerpf(42.0, 36.0, u))
