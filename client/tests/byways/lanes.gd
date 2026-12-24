extends RefCounted
## lanes — every byway to every one of its ends, played with real keys (tests/byways/play.gd). The suite plays the rows
## marked `suite` in files side by side, one for each quest and each job (test_byways_play_a … j.gd);
## `-- --byways=all` plays every row of the lane, `-- --byways=<quest>` those of one quest.
##
##   lane · id · hour of the day · before {quest: end} it needs behind it · story [quest, step] where the main story stands
##   (default: the second episode's first step) · errands [those that are done] · plan (see play.gd) · end it must come to

const Play := preload("res://tests/byways/play.gd")
const LOAVES := {"loose_pages": "whole"}

const ROWS := [
	{"lane": "a", "id": "loose_pages", "hour": 10.0, "plan": {}, "end": "whole", "suite": true},
	{"lane": "a", "id": "loose_pages", "hour": 10.0, "plan": {"how": {"knead": "wind", "wait": "rash", "loaves": "early"}, "pick": {"loose_pages_torn": "honey"}}, "end": "torn"},
	{"lane": "a", "id": "loose_pages", "hour": 10.0, "plan": {"how": {"bake": "lose", "loaves": "burn"}, "pick": {"loose_pages_torn": "salt"}}, "end": "torn"},
	{"lane": "a", "id": "loose_pages", "hour": 10.0, "plan": {"how": {"wait": "wind", "bake": "lose"}, "pick": {"loose_pages_torn": "plain"}}, "end": "torn"},
	{"lane": "a", "id": "lantern_load", "hour": 16.5, "before": LOAVES, "plan": {"pick": {"lantern_load_where": "pier"}}, "end": "bright", "suite": true},
	{"lane": "a", "id": "lantern_load", "hour": 16.5, "before": LOAVES, "plan": {"pick": {"lantern_load_where": "slope"}}, "end": "bright"},
	{"lane": "a", "id": "lantern_load", "hour": 16.5, "before": LOAVES, "plan": {"pick": {"lantern_load_where": "both"}}, "end": "bright"},
	{"lane": "a", "id": "lantern_load", "hour": 16.5, "before": LOAVES, "plan": {"how": {"carry": "rush"}, "pick": {"lantern_load_where": "pier"}}, "end": "few"},
	{"lane": "a", "id": "mill_song", "hour": 10.0, "before": LOAVES, "plan": {"pick": {"mill_song_song": "night"}}, "end": "night", "suite": true},
	{"lane": "a", "id": "mill_song", "hour": 10.0, "before": LOAVES, "plan": {"how": {"big": "tear"}, "pick": {"mill_song_song": "day"}}, "end": "day"},
	{"lane": "b", "id": "more_sheep", "hour": 10.0, "before": LOAVES, "plan": {"pick": {"more_sheep_count": ["ten", "keep"]}}, "end": "keep", "suite": true},
	{"lane": "b", "id": "more_sheep", "hour": 10.0, "before": LOAVES, "plan": {"how": {"tally": "nod"}, "pick": {"more_sheep_count": ["eleven", "free"]}}, "end": "free"},
	{"lane": "b", "id": "more_sheep", "hour": 10.0, "before": LOAVES, "plan": {"how": {"herd": "poor"}}, "end": "wet"},
	{"lane": "b", "id": "two_bakers", "hour": 10.0, "before": LOAVES, "plan": {"how": {"over": "fly"}, "pick": {"two_bakers_first": ["brace", "both"]}}, "end": "both", "suite": true},
	{"lane": "b", "id": "two_bakers", "hour": 10.0, "before": LOAVES, "plan": {"pick": {"two_bakers_first": ["brace", "mona"]}}, "end": "mona"},
	{"lane": "b", "id": "two_bakers", "hour": 10.0, "before": LOAVES, "plan": {"pick": {"two_bakers_first": ["brace", "bart"]}}, "end": "bart"},
	{"lane": "b", "id": "two_bakers", "hour": 10.0, "before": LOAVES, "plan": {"pick": {"two_bakers_first": ["go", "bart"]}}, "end": "pudding"},
	{"lane": "c", "id": "fog_post", "hour": 4.0, "before": {"loose_pages": "whole", "two_bakers": "both"}, "plan": {"pick": {"fog_post_offer": "quarry", "fog_post_door": "told"}}, "end": "told", "suite": true},
	{"lane": "c", "id": "fog_post", "hour": 4.0, "before": {"loose_pages": "whole", "two_bakers": "both"}, "plan": {"pick": {"fog_post_offer": "wood", "fog_post_door": "quiet"}}, "end": "quiet"},
	{"lane": "c", "id": "fog_post", "hour": 4.0, "before": {"loose_pages": "whole", "two_bakers": "both"}, "plan": {"how": {"wood": "leave"}, "pick": {"fog_post_offer": "wood", "fog_post_door": "quiet"}}, "end": "quiet"},
	{"lane": "c", "id": "fog_post", "hour": 4.0, "before": {"loose_pages": "whole", "two_bakers": "both"}, "plan": {"how": {"quarry": "caught", "think": "wrong"}, "way": {"sort": "think"}, "pick": {"fog_post_offer": "quarry"}}, "end": ""},
	{"lane": "c", "id": "walking_stones", "hour": 9.0, "before": {"loose_pages": "whole", "two_bakers": "both"}, "plan": {}, "end": "hearth", "suite": true},
	{"lane": "c", "id": "walking_stones", "hour": 9.0, "before": {"loose_pages": "whole", "two_bakers": "both"}, "plan": {"pick": {"walking_stones_tell": "pegs"}}, "end": "pegs"},
	{"lane": "c", "id": "walking_stones", "hour": 9.0, "before": {"loose_pages": "whole", "two_bakers": "both"}, "plan": {"cards": {"goal": "bw_stars"}}, "end": "myth"},
	{"lane": "c", "id": "borrowed_rain", "hour": 9.0, "before": {"loose_pages": "whole", "walking_stones": "hearth"}, "plan": {"how": {"water": "well"}, "pick": {"borrowed_rain_grow": "blue"}}, "end": "bed", "suite": true},
	{"lane": "c", "id": "borrowed_rain", "hour": 9.0, "before": {"loose_pages": "whole", "walking_stones": "hearth"}, "plan": {"how": {"water": "one"}}, "end": "thyme"},
	{"lane": "c", "id": "borrowed_rain", "hour": 9.0, "before": {"loose_pages": "whole", "walking_stones": "hearth"}, "plan": {"how": {"water": "flood"}}, "end": "pool"},
	{"lane": "d", "id": "blue_tail", "story": ["mages", "c_e2_streetTile"], "hour": 9.0, "plan": {"pick": {"blue_tail_nest": "trade"}}, "end": "swapped", "suite": true},
	{"lane": "d", "id": "blue_tail", "story": ["mages", "c_e2_streetTile"], "hour": 9.0, "plan": {"how": {"chase": "lose", "race": "slow"}, "pick": {"blue_tail_nest": "trade"}}, "end": "swapped"},
	{"lane": "d", "id": "blue_tail", "story": ["mages", "c_e2_streetTile"], "hour": 9.0, "plan": {"pick": {"blue_tail_nest": "take"}}, "end": "taken"},
	{"lane": "d", "id": "blue_tail", "story": ["mages", "c_e2_streetTile"], "hour": 9.0, "plan": {"how": {"chase": "lose"}, "pick": {"blue_tail_nest": "leave"}}, "end": "guests"},
	{"lane": "d", "id": "three_sketches", "story": ["flowers", "woods"], "errands": ["er_hat"], "hour": 9.0, "plan": {"pick": {"three_sketches_home": "figure"}}, "end": "figure", "suite": true},
	{"lane": "d", "id": "three_sketches", "story": ["flowers", "woods"], "errands": ["er_hat"], "hour": 21.0, "plan": {"how": {"birds": "early", "leap": "early"}, "pick": {"three_sketches_home": "plain"}}, "end": "plain"},
	{"lane": "e", "id": "shy_boat", "hour": 9.0, "before": {"loose_pages": "whole", "lantern_load": "bright"}, "plan": {"pick": {"shy_boat_moor": "loose"}}, "end": "loose", "suite": true},
	{"lane": "e", "id": "shy_boat", "hour": 9.0, "before": {"loose_pages": "whole", "lantern_load": "bright"}, "plan": {"how": {"over": "ice", "wait": "peek"}, "pick": {"shy_boat_moor": "own"}}, "end": "own"},
	{"lane": "e", "id": "shy_boat", "hour": 9.0, "before": {"loose_pages": "whole", "lantern_load": "bright"}, "plan": {"how": {"over": "raft"}, "pick": {"shy_boat_moor": "own"}}, "end": "own"},
	{"lane": "e", "id": "shy_boat", "hour": 9.0, "before": {"loose_pages": "whole", "lantern_load": "bright"}, "plan": {"how": {"over": "fast"}, "pick": {"shy_boat_moor": "loose"}}, "end": "loose"},
	{"lane": "e", "id": "white_crown", "hour": 9.0, "before": {}, "plan": {"how": {"stag": ""}}, "end": "calm", "suite": true},
	{"lane": "e", "id": "white_crown", "hour": 9.0, "before": {}, "plan": {"how": {"stag": "fell"}}, "end": "felled"},
	{"lane": "e", "id": "white_crown", "hour": 9.0, "before": {}, "plan": {"how": {"stag": "night"}}, "end": "calm"},
	{"lane": "e", "id": "hive_ledger", "story": ["flowers", "woods"], "hour": 9.0, "before": {"white_crown": "calm"}, "plan": {"pick": {"hive_ledger_house": "wild"}}, "end": "wild", "suite": true},
	{"lane": "e", "id": "hive_ledger", "story": ["flowers", "woods"], "hour": 14.5, "before": {"white_crown": "calm"}, "plan": {"how": {"dance": "lost"}, "pick": {"hive_ledger_house": "box"}}, "end": "box"},
	{"lane": "f", "id": "good_night", "story": ["flowers", "woods"], "hour": 20.8, "plan": {"pick": {"good_night_read": ["cold", "oil"], "good_night_back": "truth"}}, "end": "truth", "suite": true},
	{"lane": "f", "id": "good_night", "story": ["flowers", "woods"], "hour": 21.0, "plan": {"how": {"first": "wrong"}, "pick": {"good_night_read": "oil", "good_night_back": "same"}}, "end": "same"},
	{"lane": "f", "id": "yesterday_fish", "hour": 8.0, "plan": {"pick": {"yesterday_fish_offer": ["what", "yes"], "yesterday_fish_word": "come"}}, "end": "come", "suite": true},
	{"lane": "f", "id": "yesterday_fish", "hour": 12.0, "plan": {"how": {"line": "clumsy"}, "pick": {"yesterday_fish_word": "keep"}}, "end": "keep"},
	{"lane": "g", "id": "crossroad_soup", "hour": 9.0, "plan": {"how": {"forage": "wrong"}, "pick": {"crossroad_soup_offer": ["why", "yes"], "crossroad_soup_fork": "leave"}}, "end": "leave", "suite": true},
	{"lane": "g", "id": "crossroad_soup", "hour": 14.0, "plan": {"how": {"cook": "boil"}, "pick": {"crossroad_soup_fork": "stay", "last": true}}, "end": "stay"},
	{"lane": "g", "id": "unseen_dog", "hour": 10.0, "plan": {"pick": {"unseen_dog_offer": ["hurt", "yes"], "unseen_dog_home": "seen"}}, "end": "seen", "suite": true},
	{"lane": "g", "id": "unseen_dog", "hour": 15.0, "plan": {"pick": {"unseen_dog_home": "bell"}}, "end": "bell"},
	{"lane": "h", "id": "tide_choir", "hour": 14.0, "story": ["flowers", "woods"], "plan": {"how": {"first": "deaf"}, "pick": {"tide_choir_offer": ["five", "yes"], "tide_choir_told": "first"}}, "end": "first", "suite": true},
	{"lane": "h", "id": "tide_choir", "hour": 10.0, "story": ["flowers", "woods"], "plan": {"pick": {"tide_choir_told": "near"}}, "end": "near"},
	{"lane": "h", "id": "borrowed_sun", "hour": 10.0, "story": ["flowers", "woods"], "plan": {"how": {"yard": "bench"}}, "end": "bench", "suite": true},
	{"lane": "h", "id": "borrowed_sun", "hour": 12.0, "story": ["flowers", "woods"], "plan": {"how": {"yard": "window"}}, "end": "window"},
	{"lane": "j", "id": "job_trays", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "near"}, "end": "done", "suite": true},
	{"lane": "j", "id": "job_trays", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "low", "how": {"low": "rough"}}, "end": "done"},
	{"lane": "j", "id": "job_trays", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "high"}, "end": "done"},
	{"lane": "j", "id": "job_roofs", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "round"}, "end": "first", "suite": true},
	{"lane": "j", "id": "job_roofs", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "canyon"}, "end": "first"},
	{"lane": "j", "id": "job_roofs", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "bell", "how": {"bell": "slow"}}, "end": "second"},
	{"lane": "j", "id": "job_stones", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "amber", "how": {"amber": "wrong"}}, "end": "done", "suite": true},
	{"lane": "j", "id": "job_stones", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "bolt"}, "end": "done"},
	{"lane": "j", "id": "job_stones", "hour": 9.0, "story": ["flowers", "woods"], "plan": {"today": "crystal"}, "end": "done"},
	{"lane": "j", "id": "job_geckos", "hour": 9.0, "plan": {"today": "noon", "how": {"noon": "rush"}}, "end": "done", "suite": true},
	{"lane": "j", "id": "job_geckos", "hour": 9.0, "plan": {"today": "wall"}, "end": "done"},
	{"lane": "j", "id": "job_geckos", "hour": 20.5, "plan": {"today": "dark"}, "end": "done"},
	{"lane": "j", "id": "job_lunch", "hour": 9.0, "plan": {"today": "caps"}, "end": "done", "suite": true},
	{"lane": "j", "id": "job_lunch", "hour": 9.0, "plan": {"today": "bells"}, "end": "done"},
	{"lane": "j", "id": "job_lunch", "hour": 9.0, "plan": {"today": "coals"}, "end": "done"},
]


## → true when every row was played (a script error on the way ends it without a word).
static func run(t, lane: String) -> bool:
	await t.boot()
	var g = t.root.get_node("G")
	var B = g.sys("byways")
	t.ok(B != null, "the byways are there")
	if B == null:
		return false
	var want := str(g.params.get("byways", ""))
	var H = Play.new(t)
	await H.begin()
	var tale: Array = []
	for row in ROWS:
		if row.lane != lane or not (want == "all" or want == row.id or want == "" and row.get("suite", false)):
			continue
		if row.get("story", tale) != tale:          # a row that names no step takes the story as it stands
			tale = row.story
			H.R.Q.debug_skip_to(tale[0], tale[1])
			await H.R.wait(2.0)          # the step sets its own hour first
			t.eq(H.R.Q.step_id(tale[0]), tale[1], "the main story stands at %s" % [tale])
		var before := {}
		for id in row.get("before", {}):
			before[id] = {"s": "done", "end": row.before[id], "n": "", "t": 0.0, "runs": 1, "vars": {}, "log": []}
		g.sys("save").state["byways"] = {"list": before}
		H.errands(row.get("errands", []))
		B.start()
		await H.set_hour(row.hour)
		var got: Dictionary = await H.play(row.id, row.plan)
		var what := "%s %s" % [row.id, JSON.stringify(row.plan)]
		t.ok(got.end == row.end if row.end != "" else B.is_done(row.id), "%s ends in %s (%s, %s)" % [what, row.end, got.end, got.nodes])
		t.ok(got.minutes >= (0.5 if B.quests[row.id].has("job") else 2.0) and got.minutes < 15.0, "%s: %.1f minutes" % [what, got.minutes])
		t.ok(B.runs.is_empty() and not B.bstate().list[row.id].has("made"), "%s: it is over" % what)
		await H.R.until(func(): return not B.marks.held and B._queue.is_empty() and not B.talking, 20.0)
		g.sys("save").state["byways"] = {}
		B.start()
		await H.R.f(4)
		await H.R.until(func(): return Play.strays(B).is_empty(), 1.0)      # the slip of paper over a pot fades out
		t.eq(Play.strays(B), [], "%s: nothing left standing" % what)
		print("  byways: %s → %s, %.1f min (doing %d s, on the way %d s, reading %d characters), %d m on foot or by broom, by way of %s; %s" % [
			row.id, got.end, got.minutes, got.sec, got.far, got.chars, got.metres, ", ".join(got.nodes), ", ".join(got.kinds)])
	await H.finish()
	return true
