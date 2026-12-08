extends RefCounted
## story ep3: episode three 「如花般的少女」 start to finish (port of the web acceptance tools/acceptance/journey-story.mjs,
## episode-three part). A new journey in her own clothes jumps to the start of episode three (debug_skip_to), then the
## route (tests/story/route_ep3.gd) plays all 15 steps through the real interact, dialogue, broom and input paths, with
## three save points continued from the title. Checked: the story's robe through the episode and her own clothes back after
## it; the soft ceiling; the snag; the bouquet's hands; the flower sea bright on the first visit and faded from the return
## on (and after the episode, as the web keeps it); the grey grade near the field and gone after; the girl dressed and still;
## the paper shown; the credits once, then free travel. Saves go to user://test_story_ep3/ only.

const TEST_DIR := "user://test_story_ep3/"
const Route = preload("res://tests/story/route.gd")
const Ep3 = preload("res://tests/story/route_ep3.gd")
const OWN := "swim_a"

var t
var g
var S
var Q
var P
var sv
var W
var sky
var _old_dir := ""
var _was_flooded := false
var _home := Vector3.ZERO
var _outfit0 := ""


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	P = g.sys("player")
	sv = g.sys("save")
	W = g.sys("world")
	sky = g.sys("sky")
	t.ok(S != null and Q != null and sv != null and P != null and S.flowers != null, "story systems registered")
	if S == null or Q == null or sv == null or P == null:
		return
	_old_dir = sv.dir
	_was_flooded = W != null and W.flooded
	_home = P.pos
	_outfit0 = P.outfit
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	await _journey()
	await _quiet()
	await t.frames(3)


func _journey() -> void:
	await sv.flow.start_journey("new")
	await t.frames(10)
	t.ok(Q.debug_skip_to("flowers", "woods"), "skip to episode three")
	await t.frames(5)
	var R = Route.new(t)
	t.eq(R.step(), "woods", "episode three starts at the wood")
	# her own clothes (episode two is over: the wardrobe is hers), saved and continued: episode three keeps them aside in
	# the save while it puts her in the robe, and gives them back after
	await P.set_outfit(OWN, true)
	t.eq(str(sv.state.get("outfit", "")), OWN, "her own outfit is in the save")
	S.save()
	await sv.flow.start_journey("continue")
	await t.frames(10)
	t.eq(R.step(), "woods", "continued at the wood")
	t.eq(str(S.story_state().get("ownOutfit", "")), OWN, "her own outfit waits in the save (state.story.ownOutfit)")
	t.eq(S.story_outfit(), "elaina", "the story puts her in the robe while episode three runs")
	# chapter three's own scenes (c_e3_*) run through tests/test_story_x_ep3.gd's route_step; what they saw is in its seen
	var XT = load("res://tests/test_story_x_ep3.gd") if ResourceLoader.exists("res://tests/test_story_x_ep3.gd") else null
	if XT:
		XT.seen.clear()
	var E = Ep3.new()
	await E.play(R)
	var xs: Dictionary = XT.seen if XT else {}
	var seen: Dictionary = E.seen
	# through the episode
	var robe := true
	for id in seen.outfits:
		robe = robe and seen.outfits[id] == "elaina"
	t.ok(robe and seen.outfits.size() >= 15, "the robe at every step (%s)" % seen.outfits)
	t.eq(seen.bouquet.get("girl"), "elaina", "the girl's bouquet goes to Elaina")
	t.eq(xs.get("wand_back", seen.bouquet.get("stopped")), "elaina", "the guard hands it back (after c_e3_wand when chapter three runs)")
	t.eq(seen.bouquet.get("contraband"), null, "and she gives it up at the gate")
	t.ok(seen.get("leaving", false) or xs.get("guard_left", false), "the young guard walks off at the end of his scene")
	t.eq(seen.fade_first, 0.0, "the flower sea is bright on the first visit")
	t.ok(seen.wake > 0.0, "petals rise behind the broom over the bright sea (%.0f /s)" % seen.wake)
	t.eq(seen.fade_grey, 1.0, "faded on the return")
	if seen.sea_first is Array and seen.sea_grey is Array:
		t.ok(seen.sea_first[0] == 0.0 and seen.sea_grey[0] == 1.0, "the world fades the sea's loaded chunks (%s → %s)" % [seen.sea_first[0], seen.sea_grey[0]])
		if seen.sea_first[1] is Color and seen.sea_grey[1] is Color:
			t.ok(seen.sea_grey[1].s < seen.sea_first[1].s * 0.6, "the sea's colours drain (%s → %s)" % [seen.sea_first[1], seen.sea_grey[1]])
	else:
		t.fail("the flower sea's chunks were loaded at the meadow and on the return (%s, %s)" % [seen.sea_first, seen.sea_grey])
	t.ok(seen.grey_k > 0.5, "the grey grade comes in near the field (%.2f)" % seen.grey_k)
	t.ok(seen.dressed and seen.stilled, "the girl in the grey field is dressed for it and stops moving (%s, %s)" % [seen.dressed, seen.stilled])
	t.eq(seen.paper, 1, "the paper is shown once")
	var cps: int = xs.keys().filter(func(k): return str(k).begins_with("cp_")).size()
	t.eq(R.checkpoints.size(), 3 + cps, "save points continued from the title: the route's three + chapter three's scene boundaries (%d)" % cps)
	t.ok(R.checkpoints.size() >= 3, "at least three save points")
	# the end
	t.ok(Q.is_done("flowers"), "episode three is done")
	t.ok(sv.flag("majo_bouquet") and sv.flag("majo_crown") and sv.flag("majo_paper"), "flags: bouquet, crown, paper")
	t.ok(seen.credits and sv.flag("story_free"), "the credits, then free travel (story_free)")
	await R.until(func(): return P.outfit == OWN, 8.0)
	t.eq(P.outfit, OWN, "her own outfit is back after the episode")
	t.ok(not S.story_state().has("ownOutfit"), "and the save no longer keeps it aside")
	await R.until(func(): return S.flowers.grey == 0.0 and (sky == null or sky.custom_k == 0.0), 12.0)
	t.ok(S.flowers.grey == 0.0 and (sky == null or sky.custom_k == 0.0), "the grey grade is handed back to the sky")
	t.eq(S.flowers.fade, 1.0, "the field stays faded after the episode (web: ever after)")
	if W and W.has_method("fade_of"):
		t.eq(W.fade_of("flowerSea:heads"), 1.0, "the world's flower sea carries the fade")
	for l in R.log_lines:
		print("  [route] " + l)


## Leave the game quiet for the files that follow: no save, no story, the world and the light as they were.
func _quiet() -> void:
	var inp = g.sys("input")
	if inp:
		inp.sim_release_all()
	var cam = g.sys("camera")
	if cam:
		cam.release()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"
	if W and W.has_method("set_fade"):
		W.set_fade("flowerSea:heads", 0.0)
		W.set_fade("flowerSea:stems", 0.0)
	if sky and sky.has_method("set_custom_grade"):
		sky.set_custom_grade({}, 0.0)
	if W and W.flooded != _was_flooded:
		W.set_flooded(_was_flooded)
	if _outfit0 != "" and P.outfit != _outfit0:
		await P.set_outfit(_outfit0, true)
	P.teleport(_home, true)
	if cam:
		cam.snap()
