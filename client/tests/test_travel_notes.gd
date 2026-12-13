extends RefCounted
## travel_notes (web src/gameplay/travel-notes.js): nine wayside notes; the interact prompt records one (flag
## journey_<id>, toast, journal), once — westFold heals her every time; within 32 m the place is discovered (map pin);
## a wind spell aimed at the mill's sails from close by records the mill.

var t
var g
var TN
var P
var sv


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	TN = g.sys("travel_notes")
	P = g.sys("player")
	sv = g.sys("save")
	t.ok(TN != null and TN.ready_ok, "travel_notes system ready")
	if TN == null or P == null or sv == null:
		return
	var st0: Dictionary = sv.state.duplicate(true)
	var pos0: Vector3 = P.pos
	var started0: bool = sv.started
	var dis0: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	for p in TN.points:
		sv.state.flags.erase(TN.key(p.id))
		sv.state.discovered.erase(TN.key(p.id))
	t.eq(TN.points.size(), 9, "nine waysides")
	var mill: Dictionary = TN.by_id.mill
	t.ok(Vector2(mill.pos.x - 1818, mill.pos.z + 77).length() > 3.0, "the mill's spot is 3.75 m off its centre")
	var W = g.sys("world")
	t.ok(absf(mill.pos.y - W.height_at(mill.pos.x, mill.pos.z)) < 0.01, "on the ground")
	t.ok(TN._enabled("standingStones"), "the prompt is offered before")
	t.ok(TN.record("standingStones"), "record a note")
	t.ok(sv.state.flags.get("journey_standingStones", false), "flag journey_standingStones")
	t.ok(not TN._enabled("standingStones") and not TN.record("standingStones"), "once")
	var j: Array = TN.journal()
	t.ok(j.size() == 1 and j[0].id == "journey_standingStones" and j[0].text == g.t("gameplay.travelNotes.standingStones.text"),
		"the journal keeps it")
	P.hp = 1.0
	t.ok(TN.record("westFold") and P.hp == P.max_hp, "westFold: a rest heals her")
	P.hp = 1.0
	t.ok(TN._enabled("westFold") and TN.record("westFold") and P.hp == P.max_hp, "every time")
	# discovered within 32 m: a map pin
	t.ok(TN.markers().is_empty(), "no pin before she has been there")
	var ps: Dictionary = TN.by_id.pass
	P.teleport(ps.pos + Vector3(20, 0, 0))
	await t.physics_frame
	for i in 3:
		await t.process_frame
	var m: Array = TN.markers()
	t.ok(m.size() == 1 and m[0].label == g.t("gameplay.travelNotes.pass.title"), "within 32 m: the pass is on the map")
	# the mill: a wind spell aimed at its sails from close by
	var from: Vector3 = mill.pos + Vector3(-20, 5, 0)
	g.emit("spell:cast", {"caster": "player", "spell": "wind", "pos": from, "dir": Vector3(-1, 0, 0)})
	t.ok(not sv.state.flags.get("journey_mill", false), "wind aimed away: nothing")
	g.emit("spell:cast", {"caster": "player", "spell": "fire", "pos": from, "dir": Vector3(1, 0, 0)})
	t.ok(not sv.state.flags.get("journey_mill", false), "fire: nothing")
	g.emit("spell:cast", {"caster": "player", "spell": "wind", "pos": from, "dir": Vector3(1, 0, 0)})
	t.ok(sv.state.flags.get("journey_mill", false), "wind at the sails: the mill turns (recorded)")
	P.teleport(pos0)
	P.vel = Vector3.ZERO
	sv.state = st0
	sv.started = started0
	sv.disabled = dis0
	await t.settle_crowds()
