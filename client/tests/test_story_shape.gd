extends RefCounted
## The shape of the main story: in no chapter does she talk or look more than three times in a row without doing
## something in between. A step is done by hand when its kind is (the kit's kinds, or a web step with a check of its own), or
## when its scene opens a task: those are named in PLAYED with the script and the call that opens it, and the call has to
## be there. The way to a step is neither: it does not count, and it does not break a row.
## Also: every step that asks for two elements has its place, its words, a combo those elements really make, and she has
## been taught each of them by then.

const Combos := preload("res://systems/elements/consts.gd")
const MOST := 3
const TALK := ["talk", "object", "choose"]
const WAY := ["reach", "visit"]
const LIES := {"icesheet": "ice"}      # what a thing that already lies there brings along
const DIR := "res://systems/story/client/"
## step: [script, what opens its task there]
const PLAYED := {
	"c_e1_pinwheel": ["ep1_01", "B.wind_task("], "c_e1_room": ["ep1_01", "B.wind_task("],
	"c_e1_herbs": ["ep1_02", "B.wind_task("], "c_e1_vane": ["ep1_02", "B.vane_task("], "c_e1_gossip": ["ep1_02", "B.listen_task("],
	"c_e1_butterflies": ["ep1_03", "B.trail_task("], "request": ["ep1_03", "bundle.take("], "chores": ["ep1_03", "bundle.lower("],
	"c_e1_logs": ["ep1_04", "B.logs_task("], "c_e1_geckos": ["ep1_04", "B.gecko_task("], "c_e1_spider": ["ep1_04", "B.wind_task("],
	"c_e1_greens": ["ep1_04", "B.greens_task("], "c_e1_day22": ["ep1_04", "B.rhythm_task("], "c_e1_day29": ["ep1_04", "B.drill_task("],
	"c_e1_clap": ["ep1_05", "Y.ice_task("], "c_e1_cook": ["ep1_05", "B.year.cook_task("], "c_e1_spring": ["ep1_06", "Y.bottle_task("],
	"c_e1_summer": ["ep1_06", "Y.rain_task("], "c_e1_autumn": ["ep1_06", "Y.autumn.play("], "c_e1_eave": ["ep1_06", "Y.roof.play("],
	"c_e1_glade": ["ep1_07", "Y.goodbye.lift("], "c_e1_mirror": ["ep1_08", "Y.mirror_task("], "c_e1_roadPin": ["ep1_08", "B.wind_task("],
	"c_e1_nightSky": ["ep1_09", "B.night.sky_task("],
	"c_e2_campFire": ["ep2_camp", "X.on(\"spell:cast\""], "c_e2_campSupper": ["ep2_camp", "coach.toast"],
	"c_e2_applicant": ["ep2_gate", "X.on(\"spell:cast\""], "c_e2_streetTile": ["ep2_tile", "X.rewind_site("],
	"c_e2_scale": ["ep2_snubs", "Hands.weigh("], "c_e2_innHatch": ["ep2_snubs", "Hands.pane("], "c_e2_deskBell": ["ep2_desk", "X.press("],
	"c_e2_mossPatch": ["ep2_search", "X.rewind_site("], "c_e2_yard": ["ep2_search", "X.on(\"craft:release\""],
	"c_e2_dinner": ["ep2_dinner", "heard.size()"], "c_e2_lesson": ["ep2_lesson", "X.on(\"kit:bump\""],
	"c_e2_tray1": ["ep2_trays", "X.press("], "c_e2_tray2": ["ep2_trays", "X.press("], "c_e2_tray3": ["ep2_trays", "X.press("],
	"c_e2_mender": ["ep2_ask", "Hands.tiles("], "c_e2_conjure": ["ep2_night", "X.on(\"spell:cast\""],
	"c_e2_stones": ["ep2_stones", "X.on(\"spell:cast\""], "c_e2_mock": ["ep2_mock", "X.on(\"spell:cast\""],
}

var t
var g


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	var Q = g.sys("quests")
	var S = g.sys("story")
	if Q == null or S == null or S.layer == null:
		t.fail("the story is missing")
		return
	var seen := {}
	var taught := {}
	var asked := 0
	for q in ["apprentice", "mages", "flowers"]:
		var row: Array = []
		var longest: Array = []
		for st in Q.defs[q].steps:
			var id := str(st.id)
			seen[id] = true
			var kind := str(st.get("kind", st.get("action", "")))
			if kind == "combo":
				asked += 1
				_combo(S, q, st, taught)
			if st.get("grant") is Dictionary:
				taught.merge(st.grant.get("spells", {}))
			if kind in WAY:
				continue
			if PLAYED.has(id) or not (kind in TALK or str(st.get("action", "")) in TALK):
				row = []
				continue
			row.append(id)
			if row.size() > longest.size():
				longest = row.duplicate()
		t.ok(longest.size() <= MOST, "%s: at most %d talks in a row (%s)" % [q, MOST, " ".join(longest)])
	t.ok(asked >= 4, "each season of the year ends with two elements that have to meet (%d)" % asked)
	for id in PLAYED:
		var src := FileAccess.get_file_as_string(DIR + PLAYED[id][0] + ".gd")
		t.ok(seen.has(id), "%s is a step of the story" % id)
		t.ok(src.contains(PLAYED[id][1]), "%s: %s.gd opens its task with %s" % [id, PLAYED[id][0], PLAYED[id][1]])


func _combo(S, q: String, st: Dictionary, taught: Dictionary) -> void:
	var id := str(st.id)
	var at: Vector3 = S.anchor(str(st.anchor))
	t.ok(at != Vector3.INF, "%s has a place" % id)
	t.ok(g.has_text("story.quests.%s.steps.%s" % [q, id]), "%s says what is wanted" % id)
	var have: Array = st.element + ([LIES.get(str(st.lies[0]), "")] if st.has("lies") else [])
	t.ok(have.size() >= 2, "%s brings two elements together (%s)" % [id, have])
	for el in st.element:
		t.ok(taught.has(el), "%s: she can cast %s by then" % [id, el])
	for c in st.ids:
		var els: Array = Combos.COMBOS.get(c, {}).get("els", [])
		t.ok(not els.is_empty() and els.all(func(e): return e in have), "%s: %s is made of %s" % [id, c, have])
	var W = g.sys("world")
	t.ok(at.y > W.water_level_at(at.x, at.z), "%s: on dry land" % id)
