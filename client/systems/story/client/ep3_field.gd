extends Node
## ep3 field — the flower sea (scripts docs/story/scripts/ep3-02.md, ep3-03.md, ep3-10.md).
##   ep3-02 c_e3_crown   pick one flower from each of the red, blue and yellow bands (low and slow), K5 `bloom` answers
##   ep3-03 c_e3_meet (talk) · c_e3_fav (bring her favourite) · c_e3_lands (talk) · c_e3_wreath (hold the ends) · `girl`
##   ep3-10 c_e3_crunch · c_e3_try (the grey sea; see the second half of this file)
## Picks, tries and the wreath's knot are the player's own inputs; every one fails forward (hint at 3 misses, easier at 5).

const Posy := preload("res://systems/story/kit/posy.gd")
const DAY1 := ["meadow", "c_e3_crown", "c_e3_meet", "c_e3_fav", "c_e3_lands", "c_e3_wreath", "girl", "crown"]
const NEAR_GIRL := ["c_e3_meet", "c_e3_fav", "c_e3_lands", "c_e3_wreath", "girl"]
const TALKS := ["c_e3_meet", "c_e3_lands"]
const CROWN_BANDS := [0, 1, 2]
const BAND_NAME := ["red", "blue", "yellow", "white", "violet"]
const BAND_HEX := [0xc8352e, 0x4f6fd0, 0xf0c43a, 0xf2ead8, 0x9a6ec8]
const DWELL := 0.6
const ALT := 2.4
const SPEED := 5.0

var X       # the stage
var crown: Node3D
var wreath: Node3D
var _crown_rig = null
var _wreath_rig = null
var _wreath_grey := false

# picking (crown, favourite)
var _dwell := 0.0
var _dwell_band := -1
var _miss_t := 0.0
var _have_t := 0.0
var _idea := false
# circling a patch
var _c0 := Vector3.INF
var _ang := 0.0
var _turn := 0.0
# a look at her waist
var _waist_t := 0.0
# the wreath
var w_state := ""             # "" | "wait" | "hold" | "now" | "done"
var w_t := 0.0
var w_call := 3.0
var _again_t := 0.0
var _slip_at := -99.0
var _hot = null               # the wreath's interact hotspot
var _trying := false


func _init(st) -> void:
	X = st
	name = "field"


func owns(id: String) -> bool:
	return id in TALKS or id in OWN2


# ---- lifecycle --------------------------------------------------------------------------------------------------------

func reset(k: String, restore: bool) -> void:
	_dwell = 0.0
	_dwell_band = -1
	_miss_t = 0.0
	_c0 = Vector3.INF
	_turn = 0.0
	_waist_t = 0.0
	_trying = false
	_wreath_hot(false)
	if w_state == "hold":
		var P0 = X.P()
		if P0:
			P0.set_control(true)
	w_state = ""
	_idea = k == "c_e3_crown" and not restore and not X.done("e3_crown")
	if k == "c_e3_wreath" and not X.done("e3_wreath"):
		w_state = "ask" if not restore else "wait"
		w_call = 3.0
	_dress()
	reset2(k, restore)


func tick(dt: float) -> void:
	_dress()
	var k: String = X.key
	if k == "" or G.mode != "play":
		return
	var P = X.P()
	if P == null:
		return
	if X.like(k) in ["meadow", "girl", "crown"] or k == "meadow" or k == "girl":
		_bloom_lines(P, dt)
	match k:
		"c_e3_crown":
			_crown(P, dt)
		"c_e3_fav":
			_fav(P, dt)
		"c_e3_wreath":
			_wreath(P, dt)
	if k in NEAR_GIRL:
		_waist(P, dt)
	tick2(P, dt)


# ---- the props on the girl (and, on day two, the wreath on her brother) ------------------------------------------------

func _dress() -> void:
	var k: String = X.key
	var day1: bool = k != "" and (k in DAY1 or X.like(k) in DAY1)
	var crown_on: bool = day1 and k not in ["meadow", "c_e3_crown"] and (k != "c_e3_meet" or bool(X.led("crownGiven", false)))
	var wreath_on: bool = day1 and (k == "c_e3_wreath" or k == "girl" or k == "crown" or X.like(k) == "crown")
	var grey: bool = X.like(k) in ["grey", "field"] and X.led("wreath", false)
	_crown_rig = _put(crown, _crown_rig, "flowerGirl", "head", Vector3(0, 0.13, 0.0), crown_on, "crown")
	if grey != _wreath_grey and wreath:
		wreath.queue_free()
		wreath = null
		_wreath_rig = null
	_wreath_grey = grey
	if grey:
		_wreath_rig = _put(wreath, _wreath_rig, "brother", "head", Vector3(0, 0.14, 0.0), true, "wreath")
	else:
		_wreath_rig = _put(wreath, _wreath_rig, "flowerGirl", "hips", Vector3(0.0, 0.035, 0.175), wreath_on, "wreath")      # in both hands over her lap


## Attach a ring to an npc's bone (again when the npc was respawned); hide it when `on` is false.
func _put(node, rig_had, who: String, bone: String, pos: Vector3, on: bool, kind: String):
	if not on:
		if node and is_instance_valid(node):
			node.visible = false
		return rig_had
	var n = X.npc(who)
	var rig = n.actor if n else null
	if rig == null or rig.skeleton == null:
		return null
	if rig == rig_had and node and is_instance_valid(node) and node.is_inside_tree():
		node.visible = true
		return rig
	# build (or rebuild) and attach
	if node and is_instance_valid(node):
		node.queue_free()
	if kind == "crown":
		crown = Posy.stand(null, Posy.ring("PCBMCPMCB", 0.095, 0.034), "crown")
		node = crown
	else:
		wreath = Posy.stand(null, Posy.ring("PDCMPDCMPDCM", 0.11 if _wreath_grey else 0.13, 0.03, _wreath_grey), "wreath")
		node = wreath
	var bn: String = X.FB.BONE.get(bone, bone)
	if rig.skeleton.find_bone(bn) < 0:
		node.free()
		return null
	rig.attach(node, bn, pos, Vector3.ZERO)
	node.visible = true
	return rig


# ---- picking --------------------------------------------------------------------------------------------------------

## Low and slow over a band for DWELL s → that band; -1 otherwise. Too fast or too high over a wanted band counts a miss
## every 2 s (hint at 3, easier at 5).
func _pick(P, dt: float, want: Array) -> int:
	var p: Vector3 = P.pos
	var sea = X.sea
	if not sea.inside(p):
		_dwell = 0.0
		return -1
	var b: int = sea.band_at(p.x, p.z)
	var easy := int(X.vars().get("e3_miss_" + X.key, 0)) >= 5
	var alt: float = p.y - X.height(p.x, p.z)
	var sp := Vector2(P.vel.x, P.vel.z).length()
	var ok: bool = alt < (ALT * 1.7 if easy else ALT) and sp < (SPEED * 1.6 if easy else SPEED)
	if b < 0:
		_dwell = 0.0
		return -1
	if not ok:
		_dwell = 0.0
		if b in want:
			_miss_t += dt
			if _miss_t > 2.0:
				_miss_t = 0.0
				_miss()
		return -1
	if b != _dwell_band:
		_dwell_band = b
		_dwell = 0.0
	_dwell += dt
	if _dwell < DWELL:
		return -1
	_dwell = -1.2
	if not (b in want):
		if X.key == "c_e3_crown" and _have_t <= 0.0:
			_have_t = 6.0
			X.toast("story.ui.e3_pickHave", "", 2.0)
		return -1
	# the pick: she leans, a stem snaps, a few petals fly
	P.play_action("interact", {"face_aim": false})
	X.fx("petals", Vector3(p.x, X.height(p.x, p.z) + 0.5, p.z), {"color": BAND_HEX[b], "count": 10, "power": 0.4})
	X.sfx("pickup", p)
	return b


func _miss() -> void:
	var v: Dictionary = X.vars()
	var n := int(v.get("e3_miss_" + X.key, 0)) + 1
	v["e3_miss_" + X.key] = n
	if n == 3:
		X.toast("story.ui.e3_pickHint", "", 4.0)
	elif n == 5:
		X.toast("story.ui.e3_pickEasy", "", 3.0)


## The bands she still lacks glow faintly near her once she has missed 5 times.
func _glow(want: Array) -> void:
	if int(X.vars().get("e3_miss_" + X.key, 0)) >= 5 and not want.is_empty():
		X.sea.hint(int(want[0]), 1.0)
	else:
		X.sea.hint(-1, 0.0)


# ---- ep3-02 the crown -------------------------------------------------------------------------------------------------

func _crown(P, dt: float) -> void:
	if X.done("e3_crown"):
		return
	if _idea and not X.S.busy:
		_idea = false
		X.say("c_e3_crownIdea")
		return
	_have_t -= dt
	var v: Dictionary = X.vars()
	var have: Dictionary = v.get("e3_picks") if v.get("e3_picks") is Dictionary else {}
	var want: Array = []
	for b in CROWN_BANDS:
		if not have.has(str(b)):
			want.append(b)
	_glow(want)
	if X.S.busy:
		return
	if want.is_empty():        # all three in her hand: the journey was left in the middle of the last words
		_crown_done()
		return
	var b := _pick(P, dt, want)
	if b < 0:
		return
	have[str(b)] = true
	v["e3_picks"] = have
	X.toast("story.ui.e3_pick.%d" % b, "item", 2.4, {"n": have.size()})
	X.S.save()
	if have.size() >= 3:
		X.sea.hint(-1, 0.0)
		_crown_done()


func _crown_done() -> void:
	if not await X.say("c_e3_crownDone"):
		return
	X.finish("e3_crown")


# ---- ep3-03 the girl ----------------------------------------------------------------------------------------------------

func play(step: Dictionary, ok: Callable) -> void:
	var id := str(step.get("id", ""))
	if id in OWN2:
		await play2(step, ok)
		return
	await X.S.dialogue.play(id, {"npc": "flowerGirl"})


func hook_crown(_a, _ctx) -> void:
	X.set_led("crownGiven", true)
	_dress()


## The favourite: any flower, brought to her (the try plays within 3.2 m of her).
func _fav(P, dt: float) -> void:
	if X.done("e3_fav") or X.S.busy or _trying:
		return
	var v: Dictionary = X.vars()
	var holding := int(v.get("e3_holding", -1))
	var g: Vector3 = X.npc_pos("flowerGirl")
	if holding >= 0 and X.flat(P.pos, g) < 3.2 and P.pos.y - g.y < 4.0:
		_try(holding)
		return
	# holding one already: another only when she stops for it (walking back through the bands keeps the one in hand)
	if X.flat(P.pos, g) < 6.0 or (holding >= 0 and Vector2(P.vel.x, P.vel.z).length() > 0.5):
		_dwell = 0.0
		return
	var b := _pick(P, dt, [0, 1, 2, 3, 4])
	if b >= 0 and b != holding:
		v["e3_holding"] = b
		X.toast("story.ui.e3_favPicked", "item", 2.6, {"colour": G.t("story.ui.e3_colour.%d" % b)})
		X.S.save()


func _try(band: int) -> void:
	_trying = true
	var v: Dictionary = X.vars()
	X.set_led("favTry", BAND_NAME[band])
	if not v.get("e3_asked", false):         # one flower, one guess, though the journey was left in the middle of her answer
		v["e3_asked"] = true
		X.set_led("favTries", int(X.led("favTries", 0)) + 1)
	var P = X.P()
	if P and P.on_broom:
		P.dismount_broom("ground")
	if not await X.say("c_e3_favTry", {"npc": "flowerGirl", "still": true}):
		return
	_trying = false
	hook_favAgain(null, null)
	if str(X.led("fav", "")) != "":
		X.finish("e3_fav")


func hook_favRight(_a, _ctx) -> void:
	X.set_led("fav", "first" if int(X.led("favTries", 1)) <= 1 else "second")


func hook_favTold(_a, _ctx) -> void:
	X.set_led("fav", "told")


func hook_favAgain(_a, _ctx) -> void:
	X.vars()["e3_holding"] = -1
	X.vars().erase("e3_asked")


## The wreath: an interact hotspot at the girl (above every other: priority 20); press and hold while she ties, let go
## when she says.
func _wreath_hot(on: bool) -> void:
	var I = G.sys("interact")
	if on and _hot == null and I:
		_hot = I.add({"get_pos": func(_o): return X.npc_pos("flowerGirl"), "radius": 3.4, "priority": 20,
			"prompt": func(): return G.t("story.ui.e3_wreathVerb"),
			"enabled": func(): return w_state == "wait" and not X.S.busy,
			"on_interact": func(): _wreath_start()})
	elif not on and _hot != null:
		_hot.remove()
		_hot = null


func _wreath_start() -> void:
	var P = X.P()
	if P == null or w_state != "wait":
		return
	w_state = "hold"
	w_t = 0.0
	w_call = 0.7 if int(X.vars().get("e3_miss_c_e3_wreath", 0)) >= 5 else randf_range(2.2, 3.4)
	P.set_control(false)
	P.play_action("offer", {"face": X.npc_pos("flowerGirl")})


func _wreath(P, dt: float) -> void:
	if X.done("e3_wreath"):
		return
	if w_state == "ask":
		if X.S.busy:
			return
		w_state = "asking"
		if await X.say("c_e3_wreathAsk", {"npc": "flowerGirl"}) and X.key == "c_e3_wreath":
			w_state = "wait"
			X.toast("story.ui.e3_wreathHold", "", 4.0)
		return
	if w_state == "asking" or w_state == "done":
		return
	_wreath_hot(true)
	var I = G.sys("input")
	var held: bool = I != null and I.held("interact")
	var v: Dictionary = X.vars()
	match w_state:
		"hold":
			w_t += dt
			if not held:
				P.set_control(true)
				w_state = "wait"
				var miss := int(v.get("e3_miss_c_e3_wreath", 0)) + 1
				v["e3_miss_c_e3_wreath"] = miss
				if miss == 3:
					X.toast("story.ui.e3_wreathHint", "", 3.5)
				var now := Time.get_ticks_msec() / 1000.0
				if now - _slip_at > 6.0:
					_slip_at = now
					X.say("c_e3_wreathSlip", {"npc": "flowerGirl"})
				return
			if w_t >= w_call:
				w_state = "now"
				w_t = 0.0
				_again_t = 0.0
				X.toast("story.ui.e3_wreathNow", "", 1.6)
		"now":
			w_t += dt
			if not held:
				P.set_control(true)
				w_state = "done"
				_wreath_hot(false)
				X.set_led("wreath", true)
				_dress()
				if await X.say("c_e3_wreathDone", {"npc": "flowerGirl"}):
					X.finish("e3_wreath")
				return
			_again_t += dt
			if _again_t > 2.5:
				_again_t = 0.0
				X.toast("story.ui.e3_wreathAgain", "", 1.6)


## A look at her waist from close by, on foot: her line, once.
func _waist(P, dt: float) -> void:
	if X.S.busy or P.on_broom or X.led("waist", false) or w_state in ["hold", "now", "asking"]:
		return
	var g: Vector3 = X.npc_pos("flowerGirl")
	if X.flat(P.pos, g) > 2.8:
		_waist_t = 0.0
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := g + Vector3(0, 0.45, 0)
	var f := -cam.global_transform.basis.z
	if f.dot((at - cam.global_position).normalized()) > 0.97:
		_waist_t += dt
		if _waist_t > 1.1:
			X.set_led("waist", true)
			X.say("c_e3_waist")
	else:
		_waist_t = 0.0


# ---- the sea answers (bloom: once each) -------------------------------------------------------------------------------

const ICE_SEE := 1.0   # s after the ice: the frost is on, the thaw (rim 1.6 s → middle 4.4 s) not begun
const ICE_SAY := 4.6   # s after the second: the middle has drunk it too, the heads turned to her

func _bloom_lines(P, dt: float) -> void:
	if X.sea.state != "bloom" or X.S.busy:
		return
	var r: Dictionary = X.sea.responses
	for k in ["wind", "water", "fire"]:
		if int(r.get(k, 0)) > 0 and not X.led("sea_" + k, false):
			X.set_led("sea_" + k, true)
			X.say("c_e3_sea" + k.capitalize())
			return
	# ice: she speaks while the frost is on, and the thaw runs under her lines; after a second cast she speaks once the
	# heads that drank it have turned to her. The camera stays on the sea (the change is the thing to see).
	var ice := int(r.get("ice", 0))
	if ice > 0 and not X.led("sea_ice", false) and X.sea.ice_age > ICE_SEE:
		X.set_led("sea_ice", true)
		X.say("c_e3_seaIce", {"cam": false})
		return
	if ice > 1 and not X.led("sea_ice2", false) and X.sea.ice_age > ICE_SAY:
		X.set_led("sea_ice2", true)
		X.say("c_e3_seaIce2", {"cam": false})
		return
	# circling a patch: a full turn round the same few heads, on foot or low
	var p: Vector3 = P.pos
	if X.led("seaTurn", false) or not X.sea.inside(p) or p.y - X.height(p.x, p.z) > 3.0:
		return
	if _c0 == Vector3.INF or X.flat(p, _c0) > 9.0:
		_c0 = p + Vector3(sin(P.yaw), 0, cos(P.yaw)) * 3.0
		_ang = atan2(p.x - _c0.x, p.z - _c0.z)
		_turn = 0.0
		return
	if X.flat(p, _c0) < 1.5:
		return
	var a := atan2(p.x - _c0.x, p.z - _c0.z)
	_turn += wrapf(a - _ang, -PI, PI)
	_ang = a
	if absf(_turn) > TAU * 0.9:
		X.set_led("seaTurn", true)
		X.say("c_e3_seaTurn")


# ---- hooks the stage routes -------------------------------------------------------------------------------------------

func on_element(el: String, pos: Vector3, _r: float, _e) -> void:
	var sea = X.sea
	if sea.state == "" or not sea.inside(pos):
		return
	match el:
		"wind":
			var P = X.P()
			var d: Vector3 = pos - P.pos if P else Vector3.FORWARD
			sea.wind(pos, d, 1.0)
		"water":
			sea.water(pos)
		"fire":
			sea.fire(pos)
		"ice":
			sea.ice(pos)
	on_element2(el, pos)


func on_cast(spell: String, pos: Vector3, dir: Vector3, _form: String) -> void:
	var sea = X.sea
	if spell.contains("wind") and sea.state != "":
		var at := pos + Vector3(dir.x, 0.0, dir.z).normalized() * 6.0
		if sea.inside(at):
			at.y = X.height(at.x, at.z)
			sea.wind(at, dir, 1.0)
	on_cast2(spell, pos, dir)


# =====================================================================================================================
# ep3-10 the grey sea: she walks in (c_e3_crunch: every step crunches, every head turned to the siblings), the trial's
# look (field, she stays on foot), then what a witch can try (c_e3_try): every attempt optional, none the answer, and
# the step ends only when she flies away (promise one, in her mother's voice). Lines once each per visit.
#
# 「溯光」 at the girl: the stage offers the back-light a target of its own at her (craft rewind.offer, kind
# "grey_girl", withdrawn when the step ends): the run plays out as on anything (motes, ring, bell), the world is left as
# it is, and on its craft:restored the fallen petals rise back onto the bloom. The star thread:
# her aim at the vines on his legs with the thread up and the cast pressed: it slides off.

const OWN2: Array = ["c_e3_crunch", "c_e3_try"]
const PICK := 3.0
const LEAVE_R := 30.0

var _him_hot = null
var _lay_hot = null
var _land_told := false
var _bunch: Node3D           # the bouquet she laid down
var _petals: CPUParticles3D  # the fallen petals the back-light lifts
var _leaving := false
var _crunch0 := 0           # the sea's step count when c_e3_crunch began
var _near_t := 0.0
var _offer = null            # the back-light's target at the girl (craft rewind.offer) while c_e3_try runs


func reset2(k: String, restore: bool) -> void:
	var grey: bool = X.like(k) in ["grey", "field"]
	var sea = X.sea
	if grey:
		sea.look_at(X.anchor("flowerGirl") + Vector3(0, 0.6, 0), 1.0)
	else:
		sea.clear_look()
	_land_told = false
	_leaving = false
	_crunch0 = int(sea.responses.get("step", 0))
	_near_t = 0.0
	_try_hots(k == "c_e3_try" and not X.done("e3_try"))
	if grey and X.led("laid", false):
		_lay_bunch()
	elif _bunch:
		_bunch.visible = false
	if k == "c_e3_try" and not restore and not X.done("e3_try"):
		X.toast("story.ui.e3_tryHint", "", 5.0)
	G.off("craft:restored", _on_restored)
	_withdraw()
	if k == "c_e3_try":
		G.on("craft:restored", _on_restored)
		var C = G.sys("craft")
		var rw = C.get("rewind") if C else null
		if rw and rw.has_method("offer") and not X.done("e3_try"):
			var g: Vector3 = X.anchor("flowerGirl")
			g.y = X.height(g.x, g.z)
			_offer = rw.offer("grey_girl", g, 0.8, 1.7)


func tick2(P, dt: float) -> void:
	var k: String = X.key
	if not (k in OWN2):
		return
	var g: Vector3 = X.anchor("flowerGirl")
	var d: float = X.flat(P.pos, g)
	match k:
		"c_e3_crunch":
			if X.done("e3_crunch") or X.S.busy:
				return
			if X.sea.inside(P.pos) and not P.on_broom and X.once("crunch"):
				X.say("c_e3_crunch")
			if P.on_broom and d < 26.0 and not _land_told:
				_land_told = true
				X.toast("story.ui.e3_landHint", "", 3.5)
			# walked in: a few crunching steps near them (landing beside them, a short walk or a moment's stand)
			if d < 9.0 and not P.on_broom:
				_near_t += dt
				if int(X.sea.responses.get("step", 0)) - _crunch0 >= 8 or _near_t > 6.0:
					X.finish("e3_crunch")
		"c_e3_try":
			if X.done("e3_try") or X.S.busy:
				return
			_thread(P)
			if P.on_broom and d > LEAVE_R and not _leaving:
				_leave()


func _leave() -> void:
	_leaving = true
	_try_hots(false)
	if await X.say("c_e3_leave", {"still": true}):
		X.finish("e3_try")


func on_element2(el: String, pos: Vector3) -> void:
	if not (X.key in OWN2) or X.flat(pos, X.anchor("flowerGirl")) > 40.0:
		return
	match el:
		"wind":
			if X.once("greyWind"):
				X.say("c_e3_greyWind")
		"water":
			if X.once("greyWater"):
				X.say("c_e3_greyWater")
		"fire":
			if X.once("greyFire"):
				X.say("c_e3_greyFire")


func on_cast2(_spell: String, _pos: Vector3, _dir: Vector3) -> void:
	pass


func play2(_step: Dictionary, _ok: Callable) -> void:
	pass


# ---- the hotspots: him, and the bouquet if she kept it -----------------------------------------------------------------

func _try_hots(on: bool) -> void:
	var I = G.sys("interact")
	if on and _him_hot == null and I:
		_him_hot = I.add({"get_pos": func(_o): return X.npc_pos("brother"), "radius": 3.0, "priority": 20,
			"prompt": func(): return G.t("story.ui.e3_himVerb"),
			"enabled": func(): return X.key == "c_e3_try" and not X.S.busy,
			"on_interact": func(): X.say("c_e3_him", {"npc": "brother"})})
		_lay_hot = I.add({"get_pos": func(_o): return _lay_spot(), "radius": 2.6, "priority": 21,
			"prompt": func(): return G.t("story.ui.e3_layVerb"),
			"enabled": func(): return X.key == "c_e3_try" and not X.S.busy and X.led("kept", false) and not X.led("laid", false),
			"on_interact": func(): _lay()})
	elif not on:
		for h in [_him_hot, _lay_hot]:
			if h != null:
				h.remove()
		_him_hot = null
		_lay_hot = null


func _lay_spot() -> Vector3:
	var g: Vector3 = X.anchor("flowerGirl")
	var f: float = X.face("flowerGirl")
	var p := g + Vector3(sin(f), 0, cos(f)) * 1.6
	p.y = X.height(p.x, p.z)
	return p


func _lay() -> void:
	var P = X.P()
	if P:
		P.play_action("interact", {"face": X.anchor("flowerGirl")})
	if await X.say("c_e3_lay") and X.led("laid", false):
		_lay_bunch()
		X.FB._hold(null)
		X.S.save()


func _lay_bunch() -> void:
	if _bunch == null:
		_bunch = Posy.stand(X.props.ensure(), Posy.bouquet(), "laid_bouquet")
	# on its side, stems and hem on the ground, the open side of the shawl up
	_bunch.global_transform = Transform3D(Basis(Vector3.UP, X.face("flowerGirl")) * Basis(Vector3.RIGHT, PI * 0.5 - 0.45) * Basis(Vector3.UP, PI),
			_lay_spot() + Vector3(0, 0.11, 0))
	_bunch.visible = true


func hook_wreathPetal(_a, _ctx) -> void:
	var b = X.npc("brother")
	var at: Vector3 = (b.pos if b else X.anchor("flowerGirl")) + Vector3(0, 1.75, 0)
	X.fx("petals", at, {"color": Color(0.66, 0.65, 0.6), "count": 3, "power": 0.25})
	X.sfx("paper", at)


# ---- 「溯光」 and the star thread ---------------------------------------------------------------------------------------

func _withdraw() -> void:
	if _offer == null:
		return
	var C = G.sys("craft")
	var rw = C.get("rewind") if C else null
	if rw and rw.has_method("withdraw"):
		rw.withdraw(_offer)
	_offer = null


func _on_restored(e) -> void:
	if X.key != "c_e3_try" or not (e is Dictionary) or _offer == null or not is_same(e.get("rec"), _offer):
		return
	var g: Vector3 = X.anchor("flowerGirl")
	_petals_rise(g)
	if X.once("greyRewind"):
		X.say("c_e3_greyRewind")


func _petals_rise(g: Vector3) -> void:
	if _petals == null:
		_petals = CPUParticles3D.new()
		_petals.one_shot = true
		_petals.emitting = false
		_petals.amount = 24
		_petals.lifetime = 1.6
		_petals.explosiveness = 0.6
		_petals.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		_petals.emission_ring_radius = 1.2
		_petals.emission_ring_inner_radius = 0.6
		_petals.emission_ring_height = 0.05
		_petals.emission_ring_axis = Vector3.UP
		_petals.direction = Vector3.UP
		_petals.spread = 8.0
		_petals.gravity = Vector3.ZERO
		_petals.initial_velocity_min = 0.5
		_petals.initial_velocity_max = 0.8
		_petals.radial_accel_min = -0.9
		_petals.radial_accel_max = -0.6
		_petals.scale_amount_min = 0.6
		_petals.scale_amount_max = 1.0
		var q := QuadMesh.new()
		q.size = Vector2(0.06, 0.04)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("c8352e")
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = m
		_petals.mesh = q
		X.props.ensure().add_child(_petals)
	_petals.amount = maxi(8, int(24 * X.sea._q()))
	_petals.global_position = Vector3(g.x, X.height(g.x, g.z) + 0.05, g.z)
	_petals.restart()


## The thread at the vines on his legs: no part there to take, so it slides off (her aim near his knees, the thread up,
## the cast pressed); he asks her kindly to stop.
func _thread(P) -> void:
	var C = G.sys("craft")
	if C == null or C.mode != "aim" or not _attack_now():
		return
	var b = X.npc("brother")
	if b == null:
		return
	var a: Vector3 = C.aim.point
	if a == Vector3.INF or (a.distance_to(b.pos + Vector3(0, 0.5, 0)) > 1.4 and not _aim_passes(C, b.pos + Vector3(0, 0.9, 0), 0.9)):
		return
	X.fx("spark", b.pos + Vector3(0, 0.9, 0), {"count": 6, "power": 0.3})
	if X.once("greyThread"):
		X.say("c_e3_greyThread", {"npc": "brother"})


## Her aim ray (eye to the point it hits) passes within r of p: a person is thin, the ray often lands on the ground behind.
func _aim_passes(C, p: Vector3, r: float) -> bool:
	var o: Vector3 = C.aim.origin
	var ab: Vector3 = C.aim.point - o
	var l2: float = ab.length_squared()
	if l2 < 1e-4:
		return false
	var u: float = clampf((p - o).dot(ab) / l2, 0.0, 1.0)
	return (o + ab * u).distance_to(p) < r


## The cast press this frame, though the thread took it first (a key, or the route's simulated tap).
func _attack_now() -> bool:
	if Input.is_action_just_pressed("attack"):
		return true
	var inp = G.sys("input")
	var vp = inp.get("_vpressed") if inp else null
	return vp is Dictionary and vp.has("attack")
