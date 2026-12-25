extends Node
## byways — the side quests beside the road: people with something on their mind, told in nodes (what there is to do,
## what decides where it goes, what stays). Data: data/byways/index.json {packs} → data/byways/<pack>.json (the quests),
## people.json, marks.json, mail.json; words data/locales_client/byways*.json. docs/systems/byways.md is the reference.
##
##   var B = G.sys("byways")
##   B.offers() · B.accept(id) · B.leave(id) · B.put_aside(id) · B.take_up(id) · B.follow(id) · B.pinned()
##   B.is_done(id, end = "") · B.rec(id) · B.mark(id) · B.clock() · B.tracker() · B.pins() · B.markers() · B.journal()
##   B.runs[id] (run.gd) · B.people (people.gd) · B.marks (marks.gd) · B.mail (mail.gd) · await B.talk(npc)
## Events: byway:offer {id}, byway:accepted {id}, byway:node {id, node}, byway:done {id, end}, byway:left {id}, byway:mark {id}.
##
## Saved in state.byways: {v, pinned, slept, day?, list: {id: {s: active | aside | done | lapsed, n, nt, o, vars, end, t, runs,
## log}}, marks, seen, rumours}. state.story and state.quests are read, never written. At most three are under way; one
## (or the main quest, or an errand) is followed: `pinned` "" lets the game choose as it always did.

const Cond := preload("res://systems/byways/cond.gd")
const Loader := preload("res://systems/byways/loader.gd")
const Run := preload("res://systems/byways/run.gd")
const Effects := preload("res://systems/byways/effects.gd")
const People := preload("res://systems/byways/people.gd")
const Marks := preload("res://systems/byways/marks.gd")
const Mail := preload("res://systems/byways/mail.gd")
const Sign := preload("res://systems/byways/sign.gd")
const Jobs := preload("res://systems/byways/jobs.gd")
const Places := preload("res://systems/byways/places.gd")
const Lens := preload("res://systems/byways/lens.gd")

const MAX_ACTIVE := 3
const REACH := 220.0           # a run whose places are nearer than this is ticked every frame
const STORY_CLEAR := 70.0      # no new offer this close to where the main story wants her
const GIVER_PIN := 55.0        # an offer's pin and paper sign show from here
const LOSE := 55.0             # a foe left over from a byway gives up when she is this far
const DAY := 1440.0            # s of the clock in one game day
const HELD := 16.2752          # the hour the story's own sun stands at until she has flown over its lake (weather.gd)
const LAKE := Vector3(1725.0, 0.0, -48.0)
const LAKE_NEAR := 380.0
const COLOR := "#cfe6a8"
const COLOR_RAIN := "#8fc4ee"
const EVENTS := ["spell:cast", "element:combo", "craft:restored", "enemy:killed", "enemy:aggro", "player:damaged",
	"element:reaction", "wilds:found", "wilds:solved", "clue:earned", "board:solved", "combat:campCleared", "wind:awake", "player:respawn", "byway:mark"]

var quests: Dictionary = {}
var order: Array = []
var problems: Array = []
var runs: Dictionary = {}      # id → run.gd; change it through _put_run() and _end_run() only
var people
var marks
var mail
var jobs                       # jobs.gd: the day work on the two boards
var paper                      # sign.gd: the slip of paper by somebody with an offer
var root: Node3D
var talking := false
var markers_dirty := true
var time := 0.0
var _open: Dictionary = {}     # quest id → "open" | "soon" (offers() of this second)
var _offer_t := 0.0
var _pin_t := 0.0
var _slow_t := 0.0
var _pin_key := ""
var _queue: Array = []         # say_soon: [{dlg, npc, run}]
var _handles: Array = []
var _hooked := false
var _cue
var _cue_t := 0.0
var _talk_run                  # the run whose words are being spoken (dialogue conditions read its variables)
var _none: Dictionary = {}
var _loose: Array = []         # foes of a byway that is through, still after her: let_go()
var _live: Array = []          # the runs as a list (a new one at every change: a loop over the old one stays whole)
var _cast: Array = []          # forecast() of the last half minute
var _cast_t := -1e9
var _breath := 0                # counts up when words are cut off (say() looks whether it still may)
var _late := false             # the hours are passing that the story's afternoon is away
var _mood := ""                # the music a node has asked for, while it plays
var _asleep := 0               # frames of a journey until it goes on here (start() comes before it is on)


func setup() -> void:
	var got := Loader.load_all()
	quests = got.quests
	order = got.order
	problems = got.problems
	root = Node3D.new()
	root.name = "byways"
	(G.world_root if G.world_root else self).add_child(root)
	people = People.new(self, root)
	marks = Marks.new(self, root)
	mail = Mail.new(self)
	paper = Sign.new(self, root)
	jobs = Jobs.new(self)
	Mail.add_goods()
	_greet()
	for ev in EVENTS:
		G.on(ev, _on_event.bind(ev))


## Everybody can be spoken to.
func _greet() -> void:
	for h in _handles:
		h.remove()
	_handles.clear()
	var I = G.sys("interact")
	if I == null:
		return
	for id: String in people.defs:
		_handles.append(I.add({"get_pos": _talk_pos.bind(id), "radius": 2.8, "priority": 3, "broom": true,
			"enabled": _talk_enabled.bind(id), "prompt": func(): return tt("prompt.talk", {"name": name_of(id)}),
			"on_interact": func(): talk(id)}))


func _exit_tree() -> void:
	_set_mood("")
	for r in _live:
		r.dispose()
		r.objs.clear()          # each points back at its run
	runs.clear()
	_live = []
	if people:
		people.dispose()


func start(_loaded = null) -> void:
	for r in _live:
		r.dispose()
	runs.clear()
	_live = []
	_queue.clear()
	hush()
	talking = false
	_set_mood("")
	_open.clear()
	_offer_t = 0.0
	_pin_key = ""
	var S = G.sys("story")
	if S and S.get("dialogue") and not _hooked:
		_hooked = true
		S.dialogue.cond("bw", func(arg, _c): return _talk_run != null and Cond.compare(str(arg), _talk_run.vars))
		S.dialogue.cond("bwdone", func(arg, _c): return is_done(str(arg).get_slice(".", 0), str(arg).get_slice(".", 1) if str(arg).contains(".") else ""))
		S.dialogue.cond("bwis", func(arg, _c): return Cond.test({str(arg): true}))   # "bwis:rain", "bwis:night"
		S.dialogue.cond("bwhour", func(arg, _c): return Cond.test({"hour": [float(str(arg).get_slice("-", 0)), float(str(arg).get_slice("-", 1))]}))
		S.dialogue.hook("bw", _set_var)
	let_go(_loose)
	_loose = []
	marks.reset()
	people.reset()
	var st := bstate()
	var W = G.sys("weather")
	if W and "day_runs" in W:
		W.day_runs = false
	_run_day(st.list.values().any(func(r): return str(r.get("s")) == "active"))
	# flow.gd starts every system before the journey is on. Only then has the sky the saved hour (weather.gd, a frame
	# later at most), and only then is anybody about
	_asleep = 0 if has_journey() else 2
	if _asleep == 0:
		_go_on()
	dirty()


## Everybody takes their place, then what is under way goes on where it stood.
func _go_on() -> void:
	var list: Dictionary = bstate().list
	for id in list:
		var r: Dictionary = list[id]
		if str(r.get("s")) == "active":
			if quests.has(id) and quests[id].nodes.has(str(r.get("n", ""))):
				_put_run(id, r).node = str(r.n)      # people ask how far their story is before it is set up again
			else:
				r["s"] = "lapsed"   # its data is gone: the offer may come again
	people.settle()
	for r in _live:
		r.enter(r.node, true)
	dirty()


## do: "bw:name=value" in a script writes the speaking run's variable.
func _set_var(arg, _ctx) -> void:
	if _talk_run and str(arg).contains("="):
		var v := str(arg).get_slice("=", 1)
		_talk_run.vars[str(arg).get_slice("=", 0)] = v.to_float() if v.is_valid_float() else v


# ---- the save --------------------------------------------------------------------------------------------------------

func bstate() -> Dictionary:
	var sv = G.sys("save")
	if sv == null or not (sv.state is Dictionary):
		return _fill(_none)
	if not (sv.state.get("byways") is Dictionary):
		sv.state["byways"] = {}
	return _fill(sv.state.byways)


static func _fill(b: Dictionary) -> Dictionary:
	for k in ["list", "marks", "seen", "rumours"]:
		if not (b.get(k) is Dictionary):
			b[k] = {}
	if not b.has("v"):
		b["v"] = 1
	if not (b.get("pinned") is String):
		b["pinned"] = ""
	if not (b.get("slept") is float or b.get("slept") is int):
		b["slept"] = 0.0
	return b


func has_journey() -> bool:
	var sv = G.sys("save")
	return sv != null and sv.started


func rec(id: String) -> Dictionary:
	var r = bstate().list.get(id)
	return r if r is Dictionary else {}


func is_done(id: String, end := "") -> bool:
	var r := rec(id)
	return str(r.get("end", "")) != "" and (end == "" or str(r.end) == end)


func mark(id: String):
	return marks.rec(id) if marks else null


## Seconds on the byways' own clock: play time and what she slept through. 60 s = one game hour.
func clock() -> float:
	var sv = G.sys("save")
	return (float(sv.state.get("playTime", 0.0)) if sv else 0.0) + float(bstate().slept)


func save_quiet() -> void:
	var sv = G.sys("save")
	if sv and sv.started and not sv.disabled:
		sv.write(true)


func dirty() -> void:
	markers_dirty = true
	_pin_t = 0.0
	var Q = G.sys("quests")
	if Q:
		Q.markers_dirty = true


# ---- offers ----------------------------------------------------------------------------------------------------------

## What this quest's giver has to say now: open (ask), soon (at another hour or in other weather), active, aside, done,
## later (she left it: it comes back after a day) or "" (nothing yet).
func offer_state(id: String) -> String:
	var q: Dictionary = quests.get(id, {})
	var r := rec(id)
	if q.has("job"):
		return str(r.s) if str(r.get("s", "")) in ["active", "aside"] else ("open" if jobs.open(id) else "done")
	match str(r.get("s", "")):
		"active", "aside":
			return str(r.s)
		"done":
			if q.get("repeat") == null or clock() - float(r.get("t", 0.0)) < float(q.repeat) * 60.0:
				return "done"
		"lapsed":
			if clock() - float(r.get("t", 0.0)) < DAY:
				return "later"
	var when: Dictionary = q.get("offer", {}).get("when", {})
	var soft := {}
	for k in when:
		if k in ["hour", "night", "rain", "dry", "cover", "front_h", "wind"]:
			soft[k] = when[k]
		elif not Cond.test({k: when[k]}):
			return ""
	return "open" if Cond.test(soft) else "soon"


func offers() -> Array:
	return order.filter(func(id): return _open.get(id, "") == "open")


## Not now: the story, a race, a lesson, foes close by, the eclipse or a sleeping wind bell come first.
func quiet_at(p: Vector3) -> bool:
	if not can_talk():
		return false
	var bells = G.sys("windbells")
	if bells and bells.has_method("locked_at") and int(bells.locked_at(p)) >= 0:
		return false
	var W = G.sys("weather")
	if W and W.state.get("eclipse_age") != null:
		return false
	var C = G.sys("combat")
	if C and C.nearest(p, 25.0) != null:
		return false
	var E = G.sys("errands")
	var tg = E.story_target() if E else null
	return not (tg is Vector3) or Places.flat(tg, p) > STORY_CLEAR


func _survey_offers() -> void:
	var before := _open.duplicate()
	_open.clear()
	for id in order:
		if quests[id].has("job"):
			continue      # nobody calls out for it: the papers on the board do
		var s := offer_state(id)
		if s != "open" and s != "soon":
			continue
		var at = people.pos_of(str(quests[id].giver))
		if at is Vector3 and (s == "soon" or quiet_at(at)):
			_open[id] = s
			if s == "open" and before.get(id, "") != "open":
				G.emit("byway:offer", {"id": id})
	if _open != before:
		dirty()


func _put_run(id: String, r: Dictionary):
	runs[id] = Run.new(self, quests[id], r)
	_live = runs.values()
	return runs[id]


func _end_run(id: String) -> void:
	runs.erase(id)
	_live = runs.values()


## It goes on no further, and only then are its words cut off (whoever waits for them finds it closed).
func _stop(id: String, how := "left") -> void:
	var run = runs[id]
	_end_run(id)
	run.dispose(how)
	_silence(run)


## `how`: what she answered, when the offer has more than one way to begin (offer.starts {answer: node}).
func accept(id: String, how := "yes") -> bool:
	if not quests.has(id) or runs.has(id):
		return false
	var st := bstate()
	var old := rec(id)
	var r := {"s": "active", "n": "", "nt": 0.0, "o": {}, "vars": quests[id].get("vars", {}).duplicate(true), "end": str(old.get("end", "")),
		"t": clock(), "runs": int(old.get("runs", 0)) + 1, "log": []}
	st.list[id] = r
	st.rumours.erase(id)
	_open.erase(id)
	if how != "yes":
		r.vars["way"] = how
	if quests[id].has("job"):
		r.vars["wins"] = jobs.wins(id)
		r.vars["wind"] = 1 + jobs.wins(id) if jobs.wins(id) < 4 else 5
	_put_run(id, r)
	_run_day()
	st.pinned = id
	toast_text(tt("toast.accepted", {"title": title(id)}), {"icon": "side", "dur": 3.2})
	sfx("ui_page", {"vol": 0.6})
	runs[id].enter(str(quests[id].offer.get("starts", {}).get(how, quests[id].offer.start)))
	G.emit("byway:accepted", {"id": id})
	save_quiet()
	return true


## Set aside: it keeps its node and everything done there; take_up() goes on from it.
func put_aside(id: String) -> void:
	if runs.has(id):
		_stop(id, "aside")
		rec(id)["s"] = "aside"
		_unpin(id)
		save_quiet()


func take_up(id: String) -> bool:
	var r := rec(id)
	if str(r.get("s", "")) != "aside" or not quests.has(id) or runs.size() >= MAX_ACTIVE:
		return false
	r["s"] = "active"
	_put_run(id, r)
	_run_day()
	runs[id].enter(str(r.n), true)
	bstate().pinned = id
	dirty()
	save_quiet()
	return true


## Give it up. The people forget nothing, but they ask again after a day.
func leave(id: String) -> void:
	var r := rec(id)
	if runs.has(id):
		_stop(id)
	if not r.is_empty() and str(r.get("s", "")) != "done":
		var back := str(r.get("end", "")) != ""
		r["s"] = "done" if back else "lapsed"
		r["t"] = clock()
		r["o"] = {}
		for m in r.get("made", []):
			marks.drop(str(m))
		r.erase("made")
	_unpin(id)
	toast_text(tt("toast.left", {"title": title(id)}), {"icon": "side", "dur": 3.0})
	G.emit("byway:left", {"id": id})
	save_quiet()


## A run reached an end (run.gd finish()).
func close(run, end: String) -> void:
	var id: String = run.id
	var e: Dictionary = quests[id].ends[end]
	var r := rec(id)
	r["s"] = "done"
	r["end"] = end
	r["t"] = clock()
	r["o"] = {}
	marks.held = e.has("rest")       # what is built overnight is built in the dark
	Effects.do(e.get("effects"), run)
	r.erase("made")
	_end_run(id)
	var things: Array = run.things.duplicate() if e.has("rest") else []
	if e.has("rest"):
		run.things.clear()
	run.dispose("done")
	_unpin(id)
	var P = G.sys("player")
	var w = G.sys("wilds")
	if quests[id].has("job"):
		r["day"] = jobs.day()
		var extra := int(e.get("extra", 0)) * int(r.get("vars", {}).get("kept", 0))
		r.vars["paid"] = jobs.pay("%s:%s" % [id, r.get("vars", {}).get("way", "")], extra, e.get("first", false), e.get("clear", true))
	elif w and P and e.get("reward") is Dictionary:
		w.grant(e.reward, P.pos + Vector3(0, 0.4, 0))
	for next in e.get("unlock", []):
		if quests.has(next) and rec(next).is_empty():
			rumour(next, people.home_of(str(quests[next].giver)), float(quests[next].get("rumour_r", 90.0)))
	sfx("stinger_quest", {"vol": 0.55})
	toast_text(tt("toast.done", {"title": title(id)}), {"icon": "side", "dur": 3.6})
	if quests[id].has("job") and int(r.vars.paid) == 0:
		toast_text(tt("board.full"), {"icon": "side", "dur": 5.0})
	elif G.has_text("byways.%s.keep.%s" % [id, end]):
		get_tree().create_timer(2.2, false).timeout.connect(func(): toast_text(fill(G.t("byways.%s.keep.%s" % [id, end]), r.get("vars", {})), {"icon": "journal", "dur": 5.5}))
	G.emit("byway:done", {"id": id, "end": end})
	save_quiet()
	if e.has("rest"):
		rest(float(e.rest), _clear_away.bind(things))


# ---- following -------------------------------------------------------------------------------------------------------

func pinned() -> String:
	return str(bstate().pinned)


## Follow a byway, an errand ("er_…"), the main quest ("main"), or "" to let the game choose.
func follow(id: String) -> void:
	bstate().pinned = id
	dirty()
	save_quiet()


func _unpin(id: String) -> void:
	if pinned() == id:
		bstate().pinned = ""
	dirty()


## The run that speaks on the tracker, or null.
func followed():
	return runs.get(pinned())


# ---- talking ---------------------------------------------------------------------------------------------------------

## Her hands are free: nobody talks, nobody is about to, and she is not bent over something that needs the same key.
func can_talk() -> bool:
	return _queue.is_empty() and _quiet()


func _quiet() -> bool:
	if talking or Lens.open() or not has_journey():
		return false
	var E = G.sys("errands")
	return E.can_talk() if E else G.mode == "play"


func _talk_pos(_out, id: String):
	var n = people.npcs.get_npc(id)
	return n.pos + Vector3(0, 0.9, 0) if people.npcs.is_present(id) else null


func _talk_enabled(id: String) -> bool:
	return people.at_work != id and people.npcs.is_present(id) and can_talk() and people.npcs.get_npc(id).walk == null


## Speak a script of the byways ("loose_pages_offer"); run: whose variables the words may ask about.
func say(script, npc := "", run = null, o := {}) -> Dictionary:
	var S = G.sys("story")
	if S == null or S.get("dialogue") == null:
		return {"result": "yes", "choice": 0}
	var mine := _breath
	while S.dialogue.active:
		await get_tree().process_frame
		if mine != _breath:
			return {"aborted": true}
	_talk_run = run
	var opts := {"npc": npc, "vars": _words(run)}
	opts.merge(o, true)
	var r = await S.dialogue.play("byways.dlg." + script if script is String else script, opts)
	_talk_run = null
	return r if r is Dictionary else {}


## The byways' own words stop there, those being spoken and those that wait for somebody else to finish.
func hush() -> void:
	_breath += 1
	var S = G.sys("story")
	if is_instance_valid(S) and S.get("dialogue") and S.dialogue.cur and str(S.dialogue.cur.id).begins_with("byways."):
		S.dialogue.reset()


func has_script(script: String) -> bool:
	return G.has_text("byways.dlg." + script)


## Everything she can say to somebody, in order: what a run waits for, the offer, how things stand, small talk.
func talk(who: String) -> void:
	if not can_talk():
		return
	talking = true
	bstate().seen[who] = 1       # from now on the map knows where to find this one
	await _talk(who)
	talking = false
	dirty()


## Has somebody who lives with the errands a word about a byway for her just now? (errands.talk asks before it speaks)
func speaks_for(who: String) -> bool:
	if people == null or not people.guests.has(who):
		return false
	for r in _live:
		if r.talk_for(who):
			return true
	for id in order:
		if str(quests[id].giver) == who and offer_state(id) in ["open", "soon", "active", "aside"]:
			return true
	return people.chat_of(who).any(func(row): return Cond.test(row.get("when", {})))


func _talk(who: String) -> void:
	for r in _live:
		var o = r.talk_for(who)
		if o:
			await o.speak()
			return
	for id in order:
		if str(quests[id].giver) != who:
			continue
		match offer_state(id):
			"open":
				await _offer(id, who)
				return
			"soon":
				if has_script(id + "_soon"):
					var res := await say(id + "_soon", who)
					if str(res.get("result", "")) == "rest":
						await rest_until(float(quests[id].offer.when.hour[0]) + 0.05)
					return
			"active":
				var run = runs.get(id)
				var node := "%s_on_%s" % [id, run.node if run else ""]
				if run:
					run.vars["due"] = float(run.waiting == "")
				if has_script(node) or has_script(id + "_on"):
					var res := await say(node if has_script(node) else id + "_on", who, run)
					if str(res.get("result", "")) == "rest" and run and not run.closed:
						await rest(run.hours_to_go())
					return
			"aside":
				var res := await say(id + "_aside", who)
				if str(res.get("result", "")) == "yes" and await _make_room():
					take_up(id)
				return
			"later":
				if has_script(id + "_later"):
					await say(id + "_later", who)
					return
	for row in people.chat_of(who):
		if Cond.test(row.get("when", {})):
			# what became of it may be in the words: they read the finished byway's variables
			var past = row.get("when", {}).get("byway")
			await say(str(row.dlg), who, {"vars": rec(str(past.id if past is Dictionary else past)).get("vars", {})} if past else null)
			return


func _offer(id: String, who: String) -> void:
	var res := await say(str(quests[id].offer.get("dlg", id + "_offer")), who)
	var how := str(res.get("result", ""))
	if (how == "yes" or quests[id].offer.get("starts", {}).has(how)) and offer_state(id) == "open" and await _make_room():
		accept(id, how)


## Three at a time. A fourth asks which to set aside.
func _make_room() -> bool:
	if runs.size() < MAX_ACTIVE:
		return true
	var ui = G.sys("ui")
	for id in runs.keys():
		if ui and ui.has_method("confirm") and await ui.confirm({"title": tt("ui.fullTitle"),
				"text": tt("ui.full", {"title": title(id)}), "yes": tt("ui.fullOk"), "no": tt("ui.fullNext"), "seal": G.t("ui.seal.side")}):
			put_aside(id)
			return true
	return false


## Whatever this run still had to say is not said any more.
func _silence(run) -> void:
	_queue = _queue.filter(func(q): return not is_same(q.run, run))
	if is_same(_talk_run, run):
		hush()


## Words for later: spoken when she stands still for it.
func say_soon(script: String, npc := "", run = null) -> void:
	_queue.append({"dlg": script, "npc": npc, "run": run})


func _speak_queue() -> void:
	if _queue.is_empty() or not _quiet():
		return
	var row: Dictionary = _queue.pop_front()
	talking = true
	await say(row.dlg, row.npc, row.run)
	talking = false


# ---- time ------------------------------------------------------------------------------------------------------------

func _clear_away(things: Array) -> void:
	var C = G.sys("craft")
	for p in things:
		if C and is_instance_valid(p):
			C.remove_part(p)


## Game hours pass while she waits: the dark screen, the sun's place, the byways' clock. The clouds stay as they were.
## `meanwhile` is done in the dark; she stands (or hovers) and nothing gets at her until it is light again.
## `seen`: instead of the dark the hours go by before her eyes; awaited, called with what sets the sky's clock (0 .. 1).
func rest(hours: float, meanwhile := Callable(), seen := Callable()) -> void:
	var sv = G.sys("save")
	if sv == null or hours <= 0.0:
		return
	_run_day(true)
	var ui = G.sys("ui")
	var dark: bool = ui != null and ui.has_method("fade") and DisplayServer.get_name() != "headless"
	var still := dark and G.mode == "play"
	if still:
		G.mode = "cutscene"
	var from := float(sv.flags().get("journey_sun_offset", 0.0))
	if seen.is_valid():
		dark = false
		await seen.call(func(k: float): _set_offset(from + hours * 60.0 * k))
	elif dark:
		await ui.fade(1.0, 0.7)
	if meanwhile.is_valid():
		meanwhile.call()
	marks.wake()
	_set_offset(from + hours * 60.0)
	bstate().slept = float(bstate().slept) + hours * 60.0
	people.reset_spots()
	_offer_t = 0.0
	if dark:
		await get_tree().create_timer(0.5, false).timeout
		if still and G.mode == "cutscene":
			G.mode = "play"
		await ui.fade(0.0, 1.0)
	dirty()
	save_quiet()


func rest_until(h: float) -> void:
	await rest(fposmod(h - hour(), 24.0))


## The hour the sky shows.
func hour() -> float:
	var sky = G.sys("sky")
	if sky == null:
		return 12.0
	return HELD if sky.lake_scene else sky.hour()


## By its lake the story keeps the late afternoon until she has flown over it: no hours go by there.
func sun_stands() -> bool:
	var S = G.sys("story")
	return S != null and S.current_id() == "lake" and Places.flat(G.sys("player").pos, LAKE) <= LAKE_NEAR


## snap: the sun and the light are there at once (in the dark); else they glide over in a few seconds.
func _set_offset(off: float, snap := true) -> void:
	G.sys("save").flags()["journey_sun_offset"] = off
	var sky = G.sys("sky")
	if sky:
		sky.clock_offset = off
		if snap:
			sky.set_time(sky.time)


## The story keeps the sun in the late afternoon until she has flown over its lake, and nobody could wait for an evening
## that way. Once a byway is under way (or she sleeps: `now`) the day goes on from that hour; by the lake the story has
## its afternoon back.
func _run_day(now := false) -> void:
	var W = G.sys("weather")
	var S = G.sys("story")
	var P = G.sys("player")
	if W == null or S == null or P == null or not ("day_runs" in W):
		return
	var b := bstate()
	if S.current_id() != "lake":
		W.day_runs = false
		b.erase("day")
		return
	var far := Places.flat(P.pos, LAKE) > LAKE_NEAR
	if not W.day_runs and far and (now or b.get("day", false) or not runs.is_empty()):
		if not b.get("day", false):
			b["day"] = true
			_set_offset((HELD - 6.0) * 60.0 - 0.85 * DAY / TAU - float(G.sys("save").state.get("playTime", 0.0)), false)
		_hold_sun(W, false)
	elif W.day_runs and not far and not _late:
		_late = true
		var still := fposmod(HELD - hour(), 24.0)
		if still > 0.5 and still < 23.5:
			await rest(still, _hold_sun.bind(W, true))
		_hold_sun(W, true)
		b.erase("day")
		_late = false


func _hold_sun(W, on: bool) -> void:
	W.day_runs = not on
	var sky = G.sys("sky")
	if sky and W.state.eclipse_age == null:
		sky.lake_scene = on


## Where the shepherd says it will rain within the next two game hours: [Vector3(x, z, radius)], at most four places.
func forecast() -> Array:
	var W = G.sys("weather")
	if W == null:
		return []
	var now: float = W._clock()
	if absf(now - _cast_t) < 30.0:
		return _cast
	_cast_t = now
	_cast = []
	var cells: Array = []
	for gz in range(-4, 4):
		for gx in range(-9, 10):
			var x := gx * 260.0
			var z := gz * 260.0
			var k := 0.0
			for m in [40.0, 80.0, 120.0]:
				k = maxf(k, W.natural_rain(x, z, now + m))
			if k > 0.4:
				cells.append([k, x, z])
	cells.sort_custom(func(a, b): return a[0] > b[0])
	for c in cells:
		if _cast.size() < 4 and not _cast.any(func(o): return Vector2(o.x - c[1], o.y - c[2]).length() < 700.0):
			_cast.append(Vector3(c[1], c[2], 190.0 + 120.0 * c[0]))
	return _cast


# ---- update ----------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	var mode := G.mode
	var P = G.sys("player")
	if mode == "title" or mode == "ending":
		_set_mood("")
	if mode == "title" or P == null or P.dead or Lens.strayed(P.pos):
		Lens.off()
	if people == null or not has_journey():
		return
	if _asleep > 0:
		_asleep -= 1
		if _asleep > 0:
			return
		_go_on()
	time += dt
	if mode != "play" and mode != "talk" and mode != "cutscene":
		return
	people.update(dt)
	marks.update(dt)
	paper.update(dt, time)
	if mode != "play" or P == null or P.dead:
		return
	dt = minf(dt, 0.1)
	_slow_t += dt
	var slow := _slow_t >= 2.0
	var list := _live
	for r in list:
		r.far_t -= dt
		if r.far_t <= 0.0:
			r.far_t = 0.4
			r.far = r.distance(P.pos)
		var near: bool = r.far < REACH or r.id == pinned()
		if near:
			r.tick(dt, true)
		elif slow:
			r.tick(_slow_t, false)
	if slow:
		_slow_t = 0.0
	_offer_t -= dt
	if _offer_t <= 0.0:
		_offer_t = 1.0
		_run_day()
		_survey_offers()
		_shake_off(P)
	_pin_t -= dt
	if _pin_t <= 0.0:
		_pin_t = 0.5
		_push_pins(P)
		_tune()
	if _cue != null:
		_cue_t -= dt
		if _cue_t <= 0.0:
			end_cue()
	_speak_queue()


func _on_event(e, name: String) -> void:
	if name == "player:damaged":
		Lens.off()              # whoever is hit looks up from what she was bent over
	var list := _live
	for r in list:
		r.on_event(name, e if e is Dictionary else {})


# ---- what the interface asks -----------------------------------------------------------------------------------------

func title(id: String) -> String:
	return G.t("byways.%s.title" % id)


## The tracker card of the followed byway ({} when none is followed).
func tracker() -> Dictionary:
	var r = followed()
	if r == null:
		return {}
	return {"source_id": "byway_" + r.id, "title": title(r.id), "objective": r.objective_text(), "progress": r.progress()}


## Where the search card may help: {id, pos, text}; {} while she has to look for herself.
func search_goal() -> Dictionary:
	var r = followed()
	var t: Array = r.targets() if r else []
	return {"id": "byway_%s_%s" % [r.id, r.node], "pos": t[0], "text": r.objective_text()} if t.size() else {}


## The compass: places of the followed byway (the others only close by), and somebody near with a word for her. Places
## close together share one name.
func pins() -> Array:
	var out: Array = []
	var P = G.sys("player")
	for r in _live:
		var main: bool = r.id == pinned()
		var all: Array = r.targets()
		for i in all.size():
			var t: Vector3 = all[i]
			if main or (P and Places.flat(t, P.pos) < 120.0):
				var named := false
				for j in i:
					named = named or Places.flat(all[j], t) < 25.0
				out.append({"id": "byway_%s_%d" % [r.id, i], "pos": t + Vector3(0, 1.6, 0), "icon": "side", "kind": "quest" if main else "npc",
					"label": "" if named else title(r.id), "color": COLOR if main else COLOR + "b0", "range": 120.0})
	for id in _open:
		var at = people.pos_of(str(quests[id].giver))
		if _open[id] == "open" and at is Vector3 and P and Places.flat(at, P.pos) < GIVER_PIN:
			out.append({"id": "byway_giver_" + id, "pos": at + Vector3(0, 2.15, 0), "icon": "side", "kind": "npc",
				"label": name_of(str(quests[id].giver)), "color": COLOR + "c0", "range": GIVER_PIN})
	return out


func _push_pins(P) -> void:
	var ui = G.sys("ui")
	if ui == null or not ui.has_method("set_markers"):
		return
	var list := pins()
	var key := ""
	for m in list:
		key += "%s%d,%d,%d;" % [m.id, roundi(m.pos.x * 2.0), roundi(m.pos.y), roundi(m.pos.z * 2.0)]
	if key != _pin_key or markers_dirty:
		_pin_key = key
		ui.set_markers(list, "byway")
	markers_dirty = false


## The map: pins where a byway names a place, circles where it only says "somewhere about here", what people told her.
func markers() -> Array:
	var out: Array = []
	for r in _live:
		var label := title(r.id)
		for t in r.targets():
			out.append({"x": t.x, "z": t.z, "icon": "side", "label": label, "kind": "quest", "color": COLOR})
		for a in r.areas():
			out.append({"x": a.p.x, "z": a.p.z, "icon": "side", "label": label, "kind": "quest", "color": COLOR, "area": float(a.r)})
	for id in _open:
		var who := str(quests[id].giver)
		var at = people.pos_of(who)
		if at is Vector3 and bstate().seen.has(who):
			out.append({"x": at.x, "z": at.z, "icon": "side", "label": name_of(who), "kind": "quest", "color": COLOR})
	for b in people.boards:
		if bstate().seen.has(b) and jobs.on_board(b).any(func(id): return jobs.open(id)):
			var at := Places.at(people.boards[b].board)
			out.append({"x": at.x, "z": at.z, "icon": "side", "label": name_of(b), "kind": "quest", "color": COLOR})
	var rm: Dictionary = bstate().rumours
	for id in rm:
		if not quests.has(id) or not bstate().seen.has(str(quests[id].giver)):
			out.append({"x": float(rm[id][0]), "z": float(rm[id][1]), "icon": "side", "kind": "quest", "color": "#e8dcc0",
				"label": G.t("byways.%s.rumour" % id) if G.has_text("byways.%s.rumour" % id) else "", "area": float(rm[id][2])})
	if bstate().seen.has("forecast"):
		for c in forecast():
			out.append({"x": c.x, "z": c.y, "icon": "", "label": tt("map.rain"), "kind": "quest", "color": COLOR_RAIN, "area": c.z, "quiet": true})
	return out


## The journal's rows: one per byway that was ever taken up, in the quests' own shape, with who asked and in what words.
func journal() -> Array:
	var out: Array = []
	for id in order:
		var r := rec(id)
		if r.is_empty() or str(r.get("s", "")) == "lapsed" or quests[id].has("job") and str(r.s) == "done":
			continue
		var s := str(r.s)
		var run = runs.get(id)
		var node := str(r.get("n", ""))
		var said := "byways.%s.said.%s" % [id, node]
		var rows: Array = []
		for n in r.get("log", []):
			if quests[id].nodes.has(n):
				var open: bool = n == node and s != "done"
				rows.append({"text": run.objective_text() if open and run else fill(G.t("byways.%s.n.%s" % [id, n]), r.get("vars", {})), "done": not open})
		out.append({"id": "byway:" + id, "byway": id, "title": title(id), "desc": G.t("byways.%s.desc" % id), "state": "done" if s == "done" else "active",
			"main": false, "aside": s == "aside", "giver": name_of(str(quests[id].giver)), "place": G.t("byways.%s.place" % id),
			"said": G.t(said if G.has_text(said) else "byways.%s.said" % id), "objectives": rows,
			"end": fill(G.t("byways.%s.end.%s" % [id, r.end]), r.get("vars", {})) if str(r.get("end", "")) != "" else "",
			"keep": fill(G.t("byways.%s.keep.%s" % [id, r.end]), r.get("vars", {})) if G.has_text("byways.%s.keep.%s" % [id, r.get("end", "")]) else ""})
	out.sort_custom(func(a, b): return int(a.state == "done") < int(b.state == "done"))
	return out


# ---- small helpers ---------------------------------------------------------------------------------------------------

func npc(id: String):
	return people.voice(id) if people else null


func name_of(id: String):
	if people and people.guests.has(id):
		return G.sys("errands").name_of(id)
	return G.t("byways.name." + id) if G.has_text("byways.name." + id) else null


func tt(k: String, args: Dictionary = {}) -> String:
	return fill(G.t("byways." + k), args)


## {key} labels and a run's numbers in a line.
static func fill(text: String, v: Dictionary = {}) -> String:
	var S = G.sys("story")
	return S.dialogue.fill(text, _whole(v)) if S and S.get("dialogue") else text


static func _whole(v: Dictionary) -> Dictionary:
	var o := {}
	for k in v:
		o[k] = int(v[k]) if v[k] is float and v[k] == floorf(v[k]) else v[k]
	return o


func _words(run) -> Dictionary:
	return _whole(run.vars) if run else {}


func rumour(id: String, at: Vector3, r: float) -> void:
	if at != Vector3.INF:
		bstate().rumours[id] = [snappedf(at.x, 1.0), snappedf(at.z, 1.0), r]
		dirty()


func toast(key: String, run = null) -> void:
	toast_text(fill(G.t(key), run.vars if run else {}), {"icon": "side", "dur": 4.5})


func note(key: String, run = null) -> void:
	toast_text(fill(G.t(key), run.vars if run else {}), {"icon": "journal", "dur": 6.0})


func banner(key: String, run = null) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.banner(fill(G.t(key), run.vars if run else {}))


func toast_text(text: String, o := {}) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(text, o)


func sfx(name: String, o := {}) -> void:
	var a = G.sys("audio")
	if a:
		a.sfx(name, o)


func burst(name: String, at: Vector3, o := {}) -> void:
	var fx = G.sys("fx")
	if fx:
		var x := {}
		for k in ["scale", "color"]:
			if o.has(k):
				x[k] = o[k]
		fx.burst(name, at, x)


## The node of the followed quest may have a tune of its own (`music`, a mood of systems/audio/score.gd). It plays while
## she is about it; a fight and the story go before it, and afterwards the country has its own music again.
func _tune() -> void:
	var r = followed()
	var C = G.sys("combat")
	var S = G.sys("story")
	var here: bool = r != null and r.waiting == "" and r.far < 90.0 and not (C and C.in_combat) and not (S and S.busy)
	_set_mood(str(r.def.get("music", "")) if here else "")


func _set_mood(mood: String) -> void:
	if mood == _mood:
		return
	_mood = mood
	var a = G.sys("audio")
	if a and a.has_method("music"):
		a.music("auto" if mood == "" else mood, {"fade": 3.0})


## The sky for a while (never over a cue of the story's own).
func sky_cue(c: Dictionary, at: Vector3) -> void:
	var sky = G.sys("sky")
	var S = G.sys("story")
	if sky == null or at == Vector3.INF or (S and S.busy) or sky._cue != null:
		return
	sky.set_cue(c.fields, at.x, at.z, float(c.get("r", 200.0)))
	_cue = sky._cue
	_cue_t = float(c.get("s", 60.0))


func end_cue() -> void:
	var sky = G.sys("sky")
	if sky and _cue != null and is_same(sky._cue, _cue):
		sky.clear_cue()
	_cue = null


## Foes of a byway: {t, n, r, hp?} round a place. → [Foe]
func spawn(o: Dictionary, at: Vector3) -> Array:
	var C = G.sys("combat")
	var W = G.sys("world")
	var out: Array = []
	if C == null or at == Vector3.INF:
		return out
	var n := int(o.get("n", 1))
	for i in n:
		var a := TAU * i / n + float(o.get("a", 0.0))
		var r := float(o.get("r", 3.0))
		var p := at + Vector3(sin(a) * r, 0.0, cos(a) * r)
		p.y = W.height_at(p.x, p.z) if W else at.y
		var e = C.spawn(str(o.t), p, {"camp": {"id": "byway", "x": at.x, "z": at.z, "r": float(o.get("roam", 6.0)), "alive": []},
			"aggro": bool(o.get("aggro", false)), "persistent": bool(o.get("persistent", true)), "hp_mul": float(o.get("hp", 1.0))})
		if e:
			out.append(e)
	return out


## A byway is through with its foes. They go; those who are still after her (`chase`) when they have lost her or she has
## left them behind.
func let_go(foes: Array, chase := false) -> void:
	var C = G.sys("combat")
	for e in foes:
		if C == null or e.dead:
			continue
		if chase and e.aggro:
			_loose.append(e)
		else:
			C.despawn(e)


func _shake_off(P) -> void:
	for i in range(_loose.size() - 1, -1, -1):
		var e = _loose[i]
		if not e.dead and e.aggro and e.pos.distance_to(P.pos) < LOSE:
			continue
		_loose.remove_at(i)
		if not e.dead:
			G.sys("combat").despawn(e)
