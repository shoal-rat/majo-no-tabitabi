extends "res://tools/trailer/shot.gd"
## c28 · bar 28 · the north gate (quest `flowers`, step `stopped`, afternoon): the trial's scene plays as in the game, the
## lines read with the box hidden. In the take: "给我。" is acknowledged and the young guard snatches the bouquet from
## her (the scene's `snatch`: the bouquet to his hands, his pointing gesture); the next lines are pressed through fast
## up to the narrator's wand line, which is acknowledged at WAND_T: she draws her wand (the scene's `wand`: cast_raise
## at him). The camera stands to the side on his shoulder, on the guard and the bouquet, then whip-pans onto her face
## (3/4 front) as the wand comes up.

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const SNATCH_T := 0.12       # the press that acknowledges "给我。"
const RUSH_T := 0.34         # from here the lines are pressed through up to the wand line
const WAND_T := 0.98         # the press that acknowledges the wand line (the hook fires)
const WHIP0 := 0.80
const WHIP1 := 1.02
var her := Vector3.ZERO
var gd := Vector3.ZERO
var _rush := false
var _k := -1
var _wand_t := -99.0
var _snatch_seen := false
var _reraised := false


func _init() -> void:
	seconds = 2.2
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func _dlg(R):
	return R.ui.screens.get("dialogue") if R.ui and R.ui.get("screens") is Dictionary else null


func _text(R) -> String:
	var d = _dlg(R)
	return str(d.text.text) if d and d.cur != null else ""


func setup(R) -> void:
	lib.fast(R, true)
	await R.story("flowers", "stopped")
	await R.frames(110)
	await lib.interact(R, Vector3(0.2, 0.0, -1.7))
	R.note("step %s talking %s she %s guard %s" % [R.story_sys.current_id(), lib.talking(R), R.P.pos, str(lib.npc("youngGuard"))])
	# through the lines up to "给我。", fully shown, not yet acknowledged
	for k in 120:
		var d = _dlg(R)
		if d and d.cur != null and _text(R).begins_with("给我") and bool(d.cur.done):
			break
		R.ui.input.press("Space")
		await R.frames(3)
	await R.frames(20)
	her = R.P.pos
	gd = lib.npc("youngGuard")
	R.note("at '%s': she %s (yaw %.2f) guard %s bouquet %s" % [_text(R), her, R.P.yaw, gd, str(lib.X().FB.bouquet())])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	var k := roundi(t * 60.0)
	if k == _k:
		return
	_k = k
	if absf(t - SNATCH_T) < 0.5 / 60.0:
		R.ui.input.press("Space")
	var d = _dlg(R)
	var at_wand: bool = d != null and d.cur != null and _text(R).begins_with("伊蕾娜从袖口") and bool(d.cur.done)
	if t >= RUSH_T and _wand_t < -50.0 and lib.talking(R) and k % 2 == 0 and not at_wand:
		R.ui.input.press("Space")
	if at_wand and t >= WAND_T and k % 2 == 0:
		R.ui.input.press("Space")
	if _wand_t < -50.0 and t > SNATCH_T and not lib.talking(R):
		_wand_t = t
		R.note("scene over (wand) at t=%.3f frame %d" % [t, roundi((t + handles) * 60.0)])
	# the hook's cast_raise is dropped when the scene closes in the same moment (v3: wand drawn, held at the hip):
	# the shot plays the hook's own action again once the scene is over
	if _wand_t > -50.0 and not _reraised and t >= _wand_t + 2.0 / 60.0:
		_reraised = true
		var ok: bool = R.P.play_action("cast_raise", {"face": lib.npc("youngGuard")})
		R.note("cast_raise again at t=%.3f frame %d: %s" % [t, roundi((t + handles) * 60.0), ok])


func frame(R, t: float) -> void:
	var tx := _text(R)
	if not _snatch_seen and t > SNATCH_T and not tx.begins_with("给我"):
		_snatch_seen = true
		R.note("snatch at t=%.3f frame %d, now '%s', bouquet %s" % [t, roundi((t + handles) * 60.0), tx.left(12), str(lib.X().FB.bouquet())])


func camera(_R, t: float):
	var a := Vector3(gd.x - her.x, 0, gd.z - her.z).normalized()   # her → him
	var side := Vector3(a.z, 0, -a.x)
	var mid := (her + gd) * 0.5
	var push := along(t, -0.5, seconds + handles, "linear")
	# to the side and on his half: him side-on, her 3/4 front (~40° between them)
	var pos := mid + side * lerpf(2.3, 2.0, push) + a * 0.85 + Vector3(0, 1.5, 0)
	var on_g := gd + Vector3(0, 1.15, 0) - a * 0.3
	var on_h := her + Vector3(0, 1.3, 0) + a * 0.15
	var w := along(t, WHIP0, WHIP1, "inOut")
	var look := on_g.lerp(on_h, w) + Vector3(0, sin(w * PI) * 0.25, 0)
	return view(pos, look, lerpf(44.0, 36.0, along(t, WHIP1, seconds + handles, "out")), sin(w * PI) * deg_to_rad(-5.0))
