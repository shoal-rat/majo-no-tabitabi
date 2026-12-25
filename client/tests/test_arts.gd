extends RefCounted
## Where the five extra arts come from (systems/spells/sources.gd). A save that has earned one knows it on load, without
## a word. In play the deed is answered once she stands still: a few thoughts with the thing itself among them, the card,
## and the art is hers. A fight, a flight or a talk makes it wait; nothing is lost when the game ends first. The page of
## spells says where the others are to be found and how far she is. The places that ask for the arts: test_tryouts.gd.

const ARTS := ["wings", "shikigami", "sun", "moon", "kinkan"]
const YARD := Vector3(1840, 0, -60)       # quiet grass by the road

var t
var g
var P
var I
var S
var A
var L
var sv
var ui
var story
var heard: Array = []


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	S = g.sys("spells")
	A = S.sources
	L = g.sys("wilds")
	sv = g.sys("save")
	ui = g.sys("ui")
	story = g.sys("story")
	var st0: Dictionary = sv.state.duplicate(true)
	var started0: bool = sv.started
	var disabled0: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	g.on("arts:learned", func(e): heard.append("%s@%s" % [e.id, e.at]))

	_nothing_yet()
	_on_load()
	await _place()
	await _stars()
	await _beacons()
	await _byway()
	await _pages()
	await _not_now()
	await _cut_short()
	_round_trip()
	await _page()

	I.sim_release_all()
	A.clear()
	sv.state = st0
	sv.started = started0
	sv.disabled = disabled0
	A.start(true)
	S._refresh_rows()
	P.recalc_stats()


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## A save that knows none of the five and has done nothing for them.
func _blank() -> void:
	sv.state["arts"] = {}
	sv.state["wilds"] = {}
	sv.state["byways"] = {}
	for id in A.BELLS:
		sv.state.flags.erase("wind_%s_awake" % id)
	var st: Dictionary = S.state()
	for id in ARTS:
		st.spells.erase(id)
		st.abilities.erase(id)
	A.start(false)


func _place() -> void:
	var at := YARD
	at.y = g.sys("world").height_at(at.x, at.z)
	P.teleport(at)
	await g.sys("world").settle(at)
	var c = g.sys("combat")
	c.clear()
	c.camps_enabled = false
	await _ticks(20)


func _knows() -> Array:
	return ARTS.filter(func(id): return A.knows(id))


func _nothing_yet() -> void:
	_blank()
	t.eq(_knows(), [], "a new journal has none of the five")
	t.eq(ARTS.map(func(id): return A.progress(id)), [Vector2i(0, 1), Vector2i(0, 24), Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 3)],
		"one bell, twenty-four stars, two beacons, one moon, three pages")
	for id in ARTS:
		for k in ["hint", "due", "desc", "done", "mark", "tip.line", "tip.task"]:
			t.ok(g.has_text("client.arts.%s.%s" % [id, k]), "%s has words for %s" % [id, k])
		t.ok(g.raw("client.arts.%s.learn" % id) is Array, "%s has its scene" % id)
	# the numbers above can be reached in this world
	t.ok(L.star_total() > 24, "there are more stray stars than that (%d)" % L.star_total())
	var pz := {}
	for r in L.SITES.get("puzzles", []):
		pz[str(r.id)] = true
	for id in A.D.beacons:
		t.ok(pz.has(id), "%s is one of the world's riddles" % id)
	t.ok(g.sys("trials").pages.sites.size() > int(A.D.pages), "and there are more pages than three")
	for id in A.BELLS:
		t.ok(A.D.glides.has(id), "the bell %s has its way down" % id)


## Saves from before: what was earned is simply there.
func _on_load() -> void:
	_blank()
	sv.state.flags["wind_snow_awake"] = true
	var stars := []
	for i in 24:
		stars.append("s%d" % i)
	sv.state.wilds = {"stars": stars, "puzzles": {"pz_lighthouse": "solved", "pz_beacon_keep": "open"},
		"pages": {"pg_fire": "won", "pg_ice": "read", "pg_wind": "seen", "pg_water": "read"}}
	sv.state.byways = {"list": {"walking_stones": {"s": "done"}}}
	heard.clear()
	A.start(true)
	t.eq(_knows(), ARTS, "a save that has done it all knows all five on load")
	t.ok(A.due.is_empty() and not story.dialogue.active and heard.is_empty(), "without a word")
	t.eq([A.state().wings.at, A.state().kinkan.at], ["snow", "pg_fire"], "and remembers where: the way down starts at that bell, the seals stand by that page")
	t.ok(not A.tried("wings"), "the places that ask for them still wait")
	t.eq(S.level("sun"), 2, "sun magic comes with its beam")
	_blank()
	sv.state.wilds = {"stars": stars.slice(0, 23), "puzzles": {"pz_lighthouse": "solved"}, "pages": {"pg_fire": "won", "pg_ice": "open", "pg_water": "read"}}
	sv.state.byways = {"list": {"walking_stones": {"s": "active"}}}
	A.start(true)
	t.eq(_knows(), [], "one star, one beacon, one page short is short")
	t.eq([A.progress("shikigami").x, A.progress("sun").x, A.progress("kinkan").x], [23, 1, 2], "and the journal knows by how much")
	# from before the arts had a place in the save
	_blank()
	sv.state.erase("arts")
	sv.state.erase("wilds")
	sv.state.erase("byways")
	A.start(true)
	t.eq(_knows(), [], "a save without any of these fields loads")
	t.ok(A.state().spots is Dictionary, "and gets them")


## She stands still until it begins, reads it through, and puts the card away. What there was to be seen comes back.
func _scene(id: String) -> Dictionary:
	var seen := {"lines": 0, "wings": false, "birds": 0, "things": 0, "card": "", "free": false}
	for n in 200:
		if story.dialogue.active:
			break
		await t.physics_frame
	if not story.dialogue.active:
		return seen
	var box = ui.screens.dialogue
	for n in 12:
		if not story.dialogue.active:
			break
		for k in 60:
			if box.cur != null:
				break
			await t.frames(1)
		if box.cur == null:
			break
		seen.lines += 1
		await _ticks(16)
		seen.wings = seen.wings or P._wings.visible
		seen.birds = maxi(seen.birds, S.arts.cranes.list.size() if S.arts.cranes != null else 0)
		seen.things = maxi(seen.things, A.moments._things.size())
		box._complete()
		box._finish(-1)
		await t.frames(4)
	var card = ui.screens.ceremony
	for n in 120:
		if card.L != null:
			break
		await t.frames(1)
	if card.L != null:
		seen.card = str(card.L.get("name", card.L.get("title", "card")))
		var low: float = card.L.tx.position.y + card.L.desc.position.y + card.L.desc.size.y
		t.ok(low < card.L.go.position.y - 8.0, "%s: the text of the card ends above its key (%.0f, %.0f)" % [id, low, card.L.go.position.y])
		card._finish_reveal(card.L)
	for n in 60:
		if not A.busy:
			break
		await t.frames(1)
	await _ticks(20)
	seen.free = not A.busy and g.mode == "play" and P.control and not P._wings.lent and A.moments._things.is_empty()
	return seen


func _stars() -> void:
	_blank()
	heard.clear()
	var w: Dictionary = L.wstate()
	for i in 23:
		w.stars[L.star_list[i].id] = 1
	t.ok(not A.met("shikigami") and A.due.is_empty(), "twenty-three stars: nothing stirs")
	L.collect_star(L.star_list[23].id, {"silent": true})
	t.eq(A.due.size(), 1, "the twenty-fourth")
	t.ok(not A.knows("shikigami"), "it waits for a quiet moment")
	var seen := await _scene("shikigami")
	t.eq(seen.lines, 3, "three thoughts")
	t.eq(seen.birds, 2, "two birds fold themselves in the middle of them")
	t.ok(seen.card != "" and A.knows("shikigami"), "the card, and they are hers")
	t.ok(seen.free and S.arts.cranes == null, "the birds go back into the bag, and she has her hands back")
	t.eq(heard, ["shikigami@"], "arts:learned is told once")
	t.ok(A.fresh.has("shikigami") and not A.tried("shikigami"), "and a first use is suggested")
	L.collect_star(L.star_list[24].id, {"silent": true})
	t.ok(A.due.is_empty(), "the next star changes nothing")


func _beacons() -> void:
	_blank()
	heard.clear()
	L.wstate().puzzles["pz_beacon_keep"] = "solved"
	g.emit("wilds:solved", {"id": "pz_beacon_keep", "kind": "beacon", "lm": "beacon_keep"})
	t.ok(A.due.is_empty() and A.progress("sun").x == 1, "one fire alone is a fire")
	L.wstate().puzzles["pz_lighthouse"] = "open"
	g.emit("wilds:solved", {"id": "pz_lighthouse", "kind": "beacon", "lm": "cape_lighthouse"})
	var seen := await _scene("sun")
	t.ok(seen.lines == 3 and seen.things > 0, "a spark comes down into her hands")
	t.ok(A.knows("sun") and S.level("sun") == 2 and seen.card != "" and seen.free, "sun magic, both forms")


## The byway of the walking stones is the other way to the moon.
func _byway() -> void:
	_blank()
	heard.clear()
	g.emit("byway:done", {"id": "some_other", "end": "x"})
	t.ok(A.due.is_empty(), "another byway teaches nothing")
	sv.state.byways = {"list": {"walking_stones": {"s": "done", "end": "hearth"}}}
	g.emit("byway:done", {"id": "walking_stones", "end": "hearth"})
	var seen := await _scene("moon")
	t.eq(seen.lines, 2, "the stones have a scene of their own")
	t.ok(A.knows("moon") and seen.things > 0 and seen.free, "what carried them is in her hand now")
	t.eq(heard, ["moon@stones"], "and she knows where it came from")


func _pages() -> void:
	_blank()
	heard.clear()
	var pg: Dictionary = L.wstate().pages
	pg["pg_fire"] = "read"
	pg["pg_ice"] = "won"
	g.emit("wilds:pageWon", {"id": "pg_ice"})
	t.ok(A.due.is_empty(), "two pages are two pages")
	pg["pg_water"] = "won"
	g.emit("wilds:pageWon", {"id": "pg_water"})
	S.gauge = 0.0
	var seen := await _scene("kinkan")
	t.ok(seen.lines == 3 and seen.things >= 3, "three pages meet over her hands")
	t.ok(A.knows("kinkan") and seen.card != "" and seen.free, "the gathered light")
	t.eq(heard, ["kinkan@pg_water"], "learned at the third stone")


## Not in the air, not in a fight, not in a talk; and a game that ends before it comes grants it on the next load.
func _not_now() -> void:
	_blank()
	heard.clear()
	var stage = ui.screens.stage
	stage._clear_toasts()
	sv.state.flags["wind_south_awake"] = true
	P.teleport(P.pos + Vector3.UP * 60.0, false)
	await _ticks(2)
	g.emit("wind:awake", {"id": "south"})
	await _ticks(70)
	t.ok(not story.dialogue.active and not A.knows("wings"), "nothing in the air")
	var told := false
	for n in stage.live:
		told = told or str(n.text).contains(g.t("client.arts.wings.due"))
	t.ok(told, "but something tugs at her")
	await _place()
	var C = g.sys("combat")
	var foe = C.spawn("wolf", P.pos + Vector3(0, 0, 4.0), {"snap": false})
	foe.aggro = true
	g.params["god"] = true
	for n in 60:
		if C.in_combat:
			break
		await t.physics_frame
	t.ok(C.in_combat, "a wolf")
	await _ticks(80)
	t.ok(not A.busy and not story.dialogue.active, "nothing in a fight")
	C.clear()
	g.params.erase("god")
	A.start(true)                 # the game was closed here
	t.ok(A.knows("wings") and A.due.is_empty() and heard.is_empty(), "closed before it came: hers on the next load")
	stage._clear_toasts()


## Esc opens the scroll in a talk, and from there another save can be loaded in the middle of a scene.
func _cut_short() -> void:
	_blank()
	await _place()
	heard.clear()
	sv.state.flags["wind_sea_awake"] = true
	g.emit("wind:awake", {"id": "sea"})
	for n in 200:
		if story.dialogue.active:
			break
		await t.physics_frame
	t.ok(story.dialogue.active and A.busy, "the wings are about to open")
	_blank()                      # the other save: it has woken no bell
	story.dialogue.reset()
	await t.frames(30)
	t.ok(not A.knows("wings") and heard.is_empty(), "a save loaded in the middle has not learned them")
	t.ok(not A.busy and not P._wings.lent and ui.screens.ceremony.L == null, "and nothing of the scene is left")
	g.mode = "play"
	P.set_control(true)
	await _ticks(20)
	sv.state.flags["wind_sea_awake"] = true
	A.start(true)
	t.ok(A.knows("wings") and heard.is_empty(), "the save that woke the bell has them on its next load")


## state.arts goes through the file as it is.
func _round_trip() -> void:
	A.state()["wings"] = {"at": "south", "tried": true}
	A.state().spots["feathers"] = true
	A.state()["caught"] = true
	var back = JSON.parse_string(JSON.stringify(sv.state.arts))
	sv.state["arts"] = back
	A.start(true)
	t.ok(A.knows("wings") and A.tried("wings") and A.spot_done("feathers"), "what she has learned and tried is in the save")
	t.ok(A.knows("moon"), "a moon that was caught too")


## The page of spells: what she has, and where to look for the rest.
func _page() -> void:
	_blank()
	var w: Dictionary = L.wstate()
	for i in 9:
		w.stars[L.star_list[i].id] = 1
	S.learn("moon", 2, true)
	ui.open_menu("spells")
	await t.frames(20)
	var page = ui.screens.menu.panes.spells
	t.eq(page.data.filter(func(r): return r.kind == "art").size(), 9, "nine arts on the page")
	var said := func(id: String) -> String:
		for i in page.data.size():
			if page.data[i].id == id:
				page._set_sel(i, false, true)
		var out := ""
		for l in page.sp.det.find_children("*", "Label", true, false):
			if not l.is_queued_for_deletion():
				out += l.text + "\n"
		for l in page.sp.det.find_children("*", "RichTextLabel", true, false):
			if not l.is_queued_for_deletion():
				out += l.get_parsed_text() + "\n"
		return out
	var birds: String = said.call("shikigami")
	t.ok(birds.contains(g.t("client.arts.shikigami.hint")), "the birds she does not have: where to look")
	t.ok(birds.contains(g.t("client.arts.shikigami.count", {"n": 9, "left": 15})), "and that fifteen stars are missing")
	var sun: String = said.call("sun")
	t.ok(sun.contains(g.t("client.arts.sun.hint")) and not sun.contains(g.t("ui.spells.lockedDesc")), "an element with a place of its own says so as well")
	var moon: String = said.call("moon")
	t.ok(not moon.contains(g.t("client.arts.moon.hint")) and not moon.contains("{"), "the moon she has: its keys, not a riddle")
	t.ok(moon.contains(A.words(g.t("client.arts.moon.tip.task"))), "and where it is wanted")
	ui.close_menu()
	await t.frames(20)
	t.eq(g.mode, "play", "and she closes the book")
