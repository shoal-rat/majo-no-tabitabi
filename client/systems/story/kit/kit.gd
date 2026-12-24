extends Node
## kit — the story kit (EXPANSION §3 K1–K4, K6, K7), a child of the story layer: the runtime of the nine kit step kinds
## (kinds.gd attaches their logic), the fail-forward rule, the props (props.gd, K2 precision.gd), the choice ledger
## (ledger.gd), story time (story_time.gd), the thinking board (board.gd) and the broom companions (companions.gd).
## It follows the tracked quest's current step; a step's progress lives in its quest vars (saved), so a load resumes
## it. Chapters only add data (data/story/<dir>/props.json, ledger.json, boards.json, steps) and text.
## docs/systems/story.md "Story kit".
##
##   var K = G.sys("story").layer.kit
##   K.ledger · K.props · K.time · K.board · K.companions · await K.say(dlg, opts) (ledger vars filled in)
##   K.tol(step, vars) → the tolerance factor now (1, or the step's widen) · K.debug()
## Events: kit:miss {step, kind, n, why} · kit:hint {step} · kit:widen {step} (and the pieces' own).

const Kinds = preload("res://systems/story/kit/kinds.gd")
const Ledger = preload("res://systems/story/kit/ledger.gd")
const Props = preload("res://systems/story/kit/props.gd")
const Trail = preload("res://systems/story/kit/trail.gd")
const Flight = preload("res://systems/story/kit/flight_return.gd")
const STORY_TIME := "res://systems/story/kit/story_time.gd"
const BOARD := "res://systems/story/kit/board.gd"
const COMPANIONS := "res://systems/story/kit/companions.gd"

const CAST_WINDOW := 1.5      # s: a cast of hers that has not hit by then is a miss
const COMBO_WINDOW := 7.0     # s after a cast of one element: the other did not meet it (combo)
const PROP_WINDOW := 2.5      # s: the same for a precision prop (it rattles over about a second)
const LINE_GAP := 6.0         # s between two miss lines
const LISTEN_HOLD := 3.0      # s: an interrupted line starts again after this
const LISTEN_RUN := 5.0       # m/s: running (an interrupt within 2 m of a speaker)
const SHOWN := 3               # marks of a way that are shown ahead of her
const AREA_R := 2.5           # m: an element landing wider than this is an area, not a hit

var S
var ledger: Ledger
var props: Props
var trail: Trail
var time = null          # story_time.gd (K7)
var board = null         # board.gd (K3)
var companions = null    # companions.gd (K4)
var clock := 0.0

var _cur = null          # the step the kit last saw (identity)
var _st = null           # that step when it is a kit kind, else null
var _v = null            # its quest vars
var _kind := ""
var _ses := -1
var _cast_t := -1.0      # clock of a cast waiting to hit (cast_at)
var _lie_at := 0.0       # clock at which what lies on a combo's spot is laid anew
var _cast_reason := "missed"
var _offer = null            # a rewind step's own target (craft rewind.offer), withdrawn when the step ends
var _held = null         # the part on her thread (craft:grab)
var _line_t := -100.0
var _finishing = null    # the step whose `done` line is playing
var _lost := false
var _pts := PackedVector3Array()   # follow_trail / lead: the points, resolved
var _ls: Dictionary = {}           # listen: {lines, i, t, dur, hold, on, ctx}
var _trail_next := -1
var _within := -1                  # follow_trail: the marks she was in the reach of last time, a bit each
var _checkpoint_at := -100.0


func _init(story) -> void:
	S = story
	name = "kit"
	ledger = Ledger.new(story)
	props = Props.new(story, self)
	add_child(props)
	for path in [STORY_TIME, BOARD, COMPANIONS]:
		if ResourceLoader.exists(path):
			var n = load(path).new(story, self)
			add_child(n)
			match path:
				STORY_TIME:
					time = n
				BOARD:
					board = n
				COMPANIONS:
					companions = n
	_wire()


func _wire() -> void:
	var D = S.dialogue if S else null
	if D:
		D.cond("var", func(arg, _ctx): return ledger.test(str(arg)))
		D.cond("gust", func(arg, _ctx): return last_gust_verdict() == str(arg))
		D.hook("set", func(arg, _ctx):
			var a := str(arg)
			var i := a.find("=")
			if i > 0:
				ledger.set_var(a.substr(0, i).strip_edges(), Ledger.parse(a.substr(i + 1))))
		D.hook("add", func(arg, _ctx):
			var a := str(arg)
			var i := a.find("=")
			if i > 0:
				ledger.add(a.substr(0, i).strip_edges(), float(Ledger.parse(a.substr(i + 1))))
			else:
				ledger.add(a.strip_edges(), 1.0))
		D.hook("clue", func(arg, _ctx):
			if board:
				board.give(str(arg)))
	G.on("spell:cast", _on_spell)
	G.on("element:applied", _on_applied)
	G.on("element:combo", _on_combo)
	G.on("craft:grab", _on_grab)
	G.on("craft:release", _on_release)
	G.on("craft:rewind", _on_rewind)
	G.on("craft:restored", _on_restored)
	G.on("prop:rattled", func(p): _on_prop("rattled", p))
	G.on("prop:toppled", func(p): _on_prop("toppled", p))
	G.on("player:dismount", func(_p): _listen_interrupt("land"))
	G.on("kit:bump", _on_bump)
	G.on("save:collect", _save_flight)
	G.on("game:start", _load_flight)


func _save_flight(_state) -> void:
	var st = S.current()
	if st is Dictionary and st.get("flight_lesson",false):
		Flight.capture(G.sys("player"),S.vars(),st)


func _load_flight(data) -> void:
	var st = S.current()
	if data is Dictionary and data.get("loaded",false) and st is Dictionary and st.get("flight_lesson",false) \
			and not G.params.has("at"):
		Flight.restore(G.sys("player"),S.vars(),st,_points(st))


## A journey (re)starts: nothing of the last one stays up.
func start(loaded: bool) -> void:
	_end_runtime()
	props.clear()
	_cur = null
	_st = null
	_v = null
	_kind = ""
	_ses = -1
	_held = null
	_finishing = null
	clock = 0.0
	_line_t = -100.0   # the miss-line gap counts on this journey's clock: an old stamp would hold every line
	_cast_t = -1.0
	_lie_at = 0.0
	_lost = false
	if time:
		time.start(loaded)
	if board:
		board.start(loaded)
	if companions:
		companions.start(loaded)


func tick(dt: float) -> void:
	clock += dt
	var st = S.current()
	if S.session != _ses or not is_same(st, _cur):
		_switch(st)
	if companions:
		companions.tick(dt)
	if _st == null or _v == null:
		return
	match _kind:
		"cast_at":
			if _cast_t >= 0.0 and clock - _cast_t > (PROP_WINDOW if _precise_step() else CAST_WINDOW):
				_cast_t = -1.0
				_miss("soft" if _precise_step() and last_gust_verdict() == "soft" else _cast_reason)
		"combo":
			if _st.has("lies") and clock >= _lie_at and not _v.get("ok"):
				_lay()
			if _cast_t >= 0.0 and clock - _cast_t > COMBO_WINDOW:
				_cast_t = -1.0
				_miss("missed")
		"follow_trail":
			_trail_tick()
		"lead":
			_lead_tick()
		"listen":
			_listen_tick(dt)
		"rewind":
			if _offer != null and str(_st.get("npc", "")) != "":
				var p := _offer_pos(_st)
				_offer.x = p.x
				_offer.y = p.y
				_offer.z = p.z


func _switch(st) -> void:
	_end_runtime()
	_ses = S.session
	_cur = st
	var Q = G.sys("quests")
	var q = Q.tracked_id() if Q else null
	var sid := str(st.id) if st is Dictionary else ""
	props.stage(str(q) if q != null else "", sid, st)
	_st = st if Kinds.is_kit(st) else null
	_v = S.vars() if _st != null else null
	if _st != null:
		own(_st, _v)
	_kind = str(_st.kind) if _st != null else ""
	_cast_t = -1.0
	_lie_at = 0.0
	_lost = false
	if _st != null:
		_begin_runtime()


func _begin_runtime() -> void:
	_pts = _points(_st)
	if str(_st.get("prop", "")) != "" and _v.get("wide"):
		props.widen(str(_st.prop), true)
	match _kind:
		"follow_trail":
			if _has_npc(_st) and companions:
				companions.begin_leader(_st, _v, _pts)
			_trail_next = -1
			_within = -1
			_trail_tick()
		"lead":
			if companions:
				companions.begin_follower(_st, _v)
		"listen":
			_listen_begin()
		"deduce":
			if board:
				board.begin_step(_st, _v)
		"rewind":
			_offer_begin()


func _end_runtime() -> void:
	_offer_end()
	if trail:
		trail.clear()
	_trail_next = -1
	_checkpoint_at = -100.0
	if not _ls.is_empty():
		_coach({})
		_ls = {}
	if companions:
		companions.end_step()
	if board:
		board.end_step()


# ---- the quest engine's calls (kinds.gd) ----------------------------------------------------------------------------

## The quest's vars are shared by all its steps: a kit step's counters belong to the step named in vars.kit_step and
## start from nothing when another step takes them over (idempotent: a load or a rebuild keeps them).
const COUNTERS := ["flight_return", "ok", "hits", "miss", "hinted", "wide", "next", "heard", "bumps", "result"]


static func own(st: Dictionary, v) -> void:
	if not (v is Dictionary) or str(v.get("kit_step", "")) == str(st.get("id", "")):
		return
	for k in COUNTERS:
		v.erase(k)
	v["kit_step"] = str(st.get("id", ""))


## A step begins (any quest; c.restore on a load): the calendar card, the season, a board's missing cards.
func enter_step(st: Dictionary, c: Dictionary) -> void:
	if Kinds.is_kit(st):
		own(st, c.get("vars"))
	if time:
		time.enter_step(st, c)
	if board and str(st.get("kind", "")) == "deduce":
		board.give_needed(str(st.get("board", "")))


func exit_step(_st_: Dictionary, _c: Dictionary) -> void:
	pass


## A step is done: its ledger writes and clue cards.
func done_step(st: Dictionary, _c: Dictionary) -> void:
	var s = st.get("set")
	if s is Dictionary:
		for k in s:
			ledger.set_var(str(k), s[k])
	var a = st.get("add")
	if a is Dictionary:
		for k in a:
			ledger.add(str(k), float(a[k]))
	var cl = st.get("clue")
	if board and cl != null:
		for card in (cl if cl is Array else [cl]):
			board.give(str(card))


## A choose step's script ended (layer.play): the choice taken writes `values[choice]` to `var`.
func chose(st: Dictionary, r) -> void:
	var name_ := str(st.get("var", ""))
	var vals = st.get("values")
	if name_ == "" or not (vals is Array) or not (r is Dictionary) or r.get("choice") == null:
		return
	var k := int(r.choice)
	if k >= 0 and k < vals.size():
		ledger.set_var(name_, vals[k])


func check(st: Dictionary, c: Dictionary) -> bool:
	var v: Dictionary = c.vars
	own(st, v)
	if v.get("ok"):
		return not S.busy and not is_same(_finishing, st) and not (time and time.showing)
	match str(st.kind):
		"carry_to":
			if _carried(st, v):
				_succeed(st, v)
		"tie":
			if _tied(st):
				_succeed(st, v)
		"deduce":
			# solved (a load, or a board solved before its step): done; while the page is open its own close finishes
			if board and board.solved(str(st.get("board", ""))) and not board.busy():
				_succeed(st, v)
	return v.get("ok", false) and not S.busy and not is_same(_finishing, st) and not (time and time.showing)


func progress(st: Dictionary, c: Dictionary):
	var v: Dictionary = c.vars
	own(st, v)
	match str(st.kind):
		"cast_at":
			var n := int(st.get("times", 1))
			return [int(v.get("hits", 0)), n] if n > 1 else null
		"follow_trail", "lead":
			if st.get("walk_together", false):
				return null
			var pts = st.get("points")
			var n2: int = pts.size() if pts is Array else 0
			var at := int(v.get("next", 0))
			return [mini(at, n2), n2] if n2 > 1 else null
		"listen":
			var L = S.dialogue.lines(str(st.get("dlg", st.id))) if S.dialogue else null
			return [int(v.get("heard", 0)), L.size()] if L is Array and L.size() > 1 else null
		"deduce":
			return board.progress(str(st.get("board", ""))) if board else null
	return null


func targets(st: Dictionary, c: Dictionary) -> Array:
	var v: Dictionary = c.vars
	var out: Array = []
	match str(st.kind):
		"carry_to":
			out = [props.pos(str(st.get("prop", ""))), S.anchor(str(st.get("anchor", "")))]
		"tie":
			for p in st.get("props", []):
				out.append(props.pos(str(p)))
		"follow_trail", "lead":
			var pts := _points(st)
			var at := int(v.get("next", 0))
			if at < pts.size():
				out = [pts[at]]
			elif st.has("meet_at"):
				out = [S.anchor(str(st.meet_at))]
			elif str(st.get("anchor", "")) != "":
				out = [S.anchor(str(st.anchor))]
		"listen":
			out = [_listen_pos(st)]
		"deduce":
			if str(st.get("anchor", "")) != "":
				out = [S.anchor(str(st.anchor))]
		"rewind":
			out = [_target_pos(st) if str(st.get("prop", "")) != "" else _offer_pos(st)]
		_:
			out = [_target_pos(st)]
	return out.filter(func(p): return p is Vector3 and p != Vector3.INF)


# ---- tolerance, misses, hints, lines --------------------------------------------------------------------------------

func tol(st, v) -> float:
	return float(st.get("widen", 1.6)) if v is Dictionary and v.get("wide") else 1.0


func _miss(why: String) -> void:
	if _st == null or _v == null or _v.get("ok"):
		return
	var st: Dictionary = _st
	var v: Dictionary = _v
	var n := int(v.get("miss", 0)) + 1
	v["miss"] = n
	G.emit("kit:miss", {"step": str(st.id), "kind": _kind, "n": n, "why": why})
	var hinted := false
	if n >= int(st.get("hint_after", 3)) and not v.get("hinted"):
		v["hinted"] = 1
		hinted = true
		_hint(st)
		G.emit("kit:hint", {"step": str(st.id)})
	if n >= int(st.get("widen_after", 5)) and not v.get("wide"):
		v["wide"] = 1
		if str(st.get("prop", "")) != "":
			props.widen(str(st.prop), true)
		if trail and _kind == "follow_trail":
			_trail_next = -1
		G.emit("kit:widen", {"step": str(st.id)})
	if st.get("sight",false) and why in ["blocked","aim"]:
		_coach({"line":G.t("story.kit.cast." + why),"dur":3.4})
	elif not hinted and _kind != "listen":
		_line(st, why if _line_id(st, why) != "" else "miss")
	var Q = G.sys("quests")
	if Q:
		Q.refresh()


func _hint(st: Dictionary) -> void:
	if str(st.get("kind", "")) == "deduce" and board and board.busy():
		return   # the page shows the slot hints
	var id := str(st.get("hint", ""))
	if id == "" and S.dialogue and S.dialogue.lines(str(st.id) + "_hint") is Array:
		id = str(st.id) + "_hint"
	if id != "" and S.dialogue and not S.dialogue.active:
		say(id)
		return
	_coach({"who": "elaina", "line": G.t("story.kit.hint." + str(st.get("hint_card", st.kind))), "dur": 7.0})


func _line_id(st, ev: String) -> String:
	var L = st.get("lines") if st is Dictionary else null
	return str(L.get(ev, "")) if L is Dictionary else ""


## A short script for a kit event of the step (lines.<ev>); miss lines at most once per LINE_GAP.
func _line(st, ev: String) -> void:
	var id := _line_id(st, ev)
	if id == "" or S.dialogue == null or S.dialogue.active:
		return
	if ev != "done" and clock - _line_t < LINE_GAP:
		return
	_line_t = clock
	if _kind == "deduce" and board and board.busy():
		return
	say(id)


## The step succeeded: its `done` line (if any) plays first, then the quest engine's check passes.
func _succeed(st: Dictionary, v: Dictionary, shot: Dictionary = {}) -> void:
	if v.get("ok") or is_same(_finishing, st):
		return
	var id := _line_id(st, "done")
	if id != "" and S.dialogue:
		_finishing = st
		var ses: int = S.session
		await say(id, {"insert":shot} if shot else {})
		if ses != S.session:
			return
		_finishing = null
	v["ok"] = 1
	var Q = G.sys("quests")
	if Q:
		Q.refresh()


## A dialogue with the ledger's vars for its {placeholders}.
func say(id, opts: Dictionary = {}) -> Dictionary:
	var o := opts.duplicate()
	var vars := ledger.all()
	var given = opts.get("vars")
	if given is Dictionary:
		vars.merge(given, true)
	o["vars"] = vars
	return await S.dialogue.play(id, o)


func _coach(o: Dictionary) -> void:
	var ui = G.sys("ui")
	if ui and ui.has_method("coach"):
		ui.coach(o)


# ---- targets and points ---------------------------------------------------------------------------------------------

func _target_pos(st) -> Vector3:
	if not (st is Dictionary):
		return Vector3.INF
	var pr := str(st.get("prop", ""))
	if pr != "":
		return props.center(pr)
	return S.anchor(str(st.get("anchor", "")))


## The step's points (anchors or {at}) as positions; INF where a place is unknown.
func _points(st) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not (st is Dictionary) or not (st.get("points") is Array):
		return out
	for p in st.points:
		var a := str(p.get("at", "")) if p is Dictionary else str(p)
		var at: Vector3 = S.anchor(a)
		if p is Dictionary and p.has("y") and at != Vector3.INF:
			at.y += float(p.y)
		out.append(at)
	return out


func _has_npc(st) -> bool:
	var n = st.get("npc") if st is Dictionary else null
	return (n is String and n != "") or (n is Array and n.size() > 0)


func _precise_step() -> bool:
	return _st != null and str(_st.get("prop", "")) != "" and props.precise(str(_st.prop)) != null


func last_gust_verdict() -> String:
	var st = _st if _st != null else S.current()
	var pr := str(st.get("prop", "")) if st is Dictionary else ""
	var g := props.gusts(pr) if pr != "" else []
	return str(g[g.size() - 1].verdict) if g.size() else ""


static func _is_her(who) -> bool:
	return (who is String and who == "player") or (who != null and who is Object and who == G.sys("player"))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---- cast_at --------------------------------------------------------------------------------------------------------

func _elements(st) -> Array:
	var e = st.get("element")
	if e is String and e != "":
		return [e]
	return e if e is Array else []


## A stage can use the same test before releasing a spell to decide
## whether to animate a small interaction in place of a combat effect.
func aims_at_mark(element: String, from: Vector3, direction: Vector3, reticle := false) -> bool:
	return aimed_at_prop(from,direction,reticle) and _right_element(element)


## A wand and an over-shoulder camera see a near object along different
## lines. Only accept the screen ray for a player gesture with no explicit
## direction, and never reach through a wall or behind the caster.
func aimed_at_prop(from: Vector3, direction: Vector3, reticle := false) -> bool:
	if _kind != "cast_at" or _v == null or _v.get("ok") or _precise_step() or not is_same(S.current(), _st):
		return false
	var mark := _target_pos(_st)
	var delta := mark - from
	if not delta.is_finite() or delta.length() > float(_st.get("range",40.0)) or direction.is_zero_approx():
		return false
	if _within_mark(delta,direction.normalized()):
		return true
	var cam: Camera3D = G.camera
	if not reticle or not cam or not _st.get("sight",false):
		return false
	var aim := -cam.global_basis.z
	if delta.dot(aim) < -0.02:
		return false
	var eye := cam.global_position
	var rig = G.sys("camera")
	if rig and rig.get("lens_offset") is Vector3:
		eye -= rig.lens_offset
	var p = G.sys("player")
	return p != null and _within_mark(mark-eye,aim) and p.ray(eye,mark,true).is_empty()


func _right_element(element: String) -> bool:
	var els := _elements(_st)
	return els.is_empty() or els.has(element)


func _within_mark(delta: Vector3, direction: Vector3) -> bool:
	var along := delta.dot(direction)
	return along >= 0.0 and (delta - direction*along).length() <= float(_st.get("r",1.5))*tol(_st,_v)


func _on_spell(p) -> void:
	if not (p is Dictionary) or not _is_her(p.get("caster")):
		return
	props.gust_cast(p)
	if _st == null or _v == null:
		return
	if _kind == "listen":
		_listen_interrupt("cast", p.get("pos"))
		return
	if _kind == "combo":
		_combo_cast(p)
		return
	if _kind != "cast_at" or _v.get("ok") or p.get("failed",false):
		return
	var tgt := _target_pos(_st)
	if tgt == Vector3.INF or not (p.get("pos") is Vector3) or not (p.get("dir") is Vector3):
		return
	var from: Vector3 = p.pos
	var dir: Vector3 = (p.dir as Vector3).normalized()
	var c := tgt - from
	if c.length() > float(_st.get("range", 40.0)):
		return
	_cast_reason = "missed"
	if _precise_step():
		_cast_t = clock   # the prop decides (prop:rattled / prop:toppled)
		return
	var correct := _right_element(str(p.get("spell","")))
	if _st.get("sight",false):
		if p.get("prop_miss",false):
			_cast_t = -1.0
			_miss("wrong")
			return
		if correct:
			_cast_reason = "aim"
	if _st.get("sight", false) and not p.has("prop_shot"):
		var player = G.sys("player")
		if player and not player.ray(from, tgt, true).is_empty():
			_cast_t = -1.0
			_miss("blocked")
			return
		# A homing projectile aimed at another actor has to actually land here.
		if p.get("tracking", false):
			_cast_t = clock
			return
	# A staged shot was already tested against the uncut gameplay
	# camera in prop_cast. A targeting bracket never takes this path.
	if correct and (_within_mark(c,dir) or (_st.get("sight",false) and p.has("prop_shot"))):
		_hit(p.get("prop_shot", {}))
		return
	_cast_t = clock   # a bolt may still land near it (element:applied)


func _on_applied(p) -> void:
	if not (p is Dictionary) or str(p.get("team", "")) != "player":
		return
	var info = p.get("info")
	if info is Dictionary and str(info.get("kind", "")) == "field":
		return
	props.gust_applied(p)
	# a bolt landing counts; an area (the wind's 6.5 m push, a blast) is judged by the cast's line instead
	if float(p.get("radius", 0.0)) > AREA_R:
		return
	if _st == null or _kind != "cast_at" or _v == null or _v.get("ok") or _cast_t < 0.0 or _precise_step():
		return
	var els := _elements(_st)
	if els.size() and not els.has(str(p.get("element", ""))):
		return
	var tgt := _target_pos(_st)
	var at = p.get("pos")
	if tgt != Vector3.INF and at is Vector3 and (at as Vector3).distance_to(tgt) <= float(_st.get("r", 1.5)) * tol(_st, _v) + float(p.get("radius", 0.0)):
		_hit()


func _on_prop(ev: String, p) -> void:
	if not (p is Dictionary) or _st == null or _v == null:
		return
	if str(_st.get("prop", "")) != str(p.get("id", "")):
		return
	_line(_st, ev)
	if _kind != "cast_at" or _v.get("ok"):
		return
	var want := str(_st.get("want", "rattled"))
	_cast_t = -1.0
	if ev == want:
		_hit()
	else:
		_miss(ev)


func _hit(shot: Dictionary = {}) -> void:
	if is_same(_finishing,_st):
		return
	_cast_t = -1.0
	var v: Dictionary = _v
	v["hits"] = int(v.get("hits", 0)) + 1
	var Q = G.sys("quests")
	if Q:
		Q.refresh()
	if int(v.hits) >= int(_st.get("times", 1)):
		_succeed(_st, v, shot)


# ---- combo ----------------------------------------------------------------------------------------------------------

## One of the step's elements, sent toward its spot: the next has COMBO_WINDOW s to meet it there. After five misses it is
## enough that she sends one of them.
func _combo_cast(p: Dictionary) -> void:
	if _v.get("ok") or p.get("failed", false) or not (p.get("pos") is Vector3):
		return
	var to := _target_pos(_st) - (p.pos as Vector3)
	if to.length() > float(_st.get("range", 40.0)):
		return
	if not _right_element(str(p.get("spell", ""))):
		if p.get("dir") is Vector3 and _within_mark(to, (p.dir as Vector3).normalized()):
			_miss("wrong")
		return
	_cast_t = clock
	if _v.get("wide"):
		_hit()


## One half is there already (lies: [field, r]: the ice winter left behind), as long as nothing has met it.
func _lay() -> void:
	_lie_at = clock + 4.0
	var E = G.sys("elements")
	var P = G.sys("player")
	var at := _target_pos(_st)
	if E and P and at != Vector3.INF and _flat(P.pos, at) < 70.0:
		E.add_field(str(_st.lies[0]), at, float(_st.lies[1]), {"life": 9.0})


## Two elements have met: is it one of `ids` (the element notes' names), hers, and within `r` m of the spot?
func _on_combo(p) -> void:
	if _kind != "combo" or _v == null or _v.get("ok") or not (p is Dictionary) or not (p.get("pos") is Vector3) or str(p.get("team", "")) == "enemy":
		return
	if (_st.get("ids", []) as Array).has(str(p.get("id", ""))) and _flat(p.pos, _target_pos(_st)) <= float(_st.get("r", 8.0)):
		_hit()


# ---- carry_to / tie / rewind (the star thread, knots, 溯光) -------------------------------------------------------------

func _on_grab(p) -> void:
	_held = p.get("body") if p is Dictionary else null


func _on_release(_p) -> void:
	var held = _held
	_held = null
	if _st == null or _v == null or _v.get("ok") or held == null or not is_instance_valid(held):
		return
	var C = G.sys("craft")
	if C == null:
		return
	match _kind:
		"carry_to":
			var part = props.node(str(_st.get("prop", "")))
			if part == null or not C.assembly_of(held).has(part):
				return
			var dest: Vector3 = S.anchor(str(_st.get("anchor", "")))
			if dest != Vector3.INF and _flat(part.global_position, dest) > float(_st.get("r", 2.0)) * tol(_st, _v):
				_miss("dropped")
		"tie":
			var ab: Array = _st.get("props", [])
			if ab.size() < 2:
				return
			var a = props.node(str(ab[0]))
			var b = props.node(str(ab[1]))
			if a == null or b == null:
				return
			var asm: Array = C.assembly_of(held)
			if not (asm.has(a) or asm.has(b)):
				return
			if C.assembly_of(a).has(b):
				return
			if _v.get("wide") and a.global_position.distance_to(b.global_position) <= 1.5 * tol(_st, _v):
				C.tie(a, b)
				return
			_miss("untied")


func _carried(st: Dictionary, v: Dictionary) -> bool:
	var part = props.node(str(st.get("prop", "")))
	var dest: Vector3 = S.anchor(str(st.get("anchor", "")))
	if part == null or dest == Vector3.INF or part.get("held"):
		return false
	var p: Vector3 = part.global_position
	return _flat(p, dest) <= float(st.get("r", 2.0)) * tol(st, v) and absf(p.y - dest.y) <= 2.5 \
		and (part as RigidBody3D).linear_velocity.length() < 0.5


func _tied(st: Dictionary) -> bool:
	var ab: Array = st.get("props", [])
	var C = G.sys("craft")
	if ab.size() < 2 or C == null:
		return false
	var a = props.node(str(ab[0]))
	var b = props.node(str(ab[1]))
	return a != null and b != null and C.assembly_of(a).has(b)


func _on_rewind(p) -> void:
	if _st == null or _kind != "rewind" or _v == null or _v.get("ok") or not (p is Dictionary):
		return
	var at = p.get("pos")
	var tgt := _rewind_target(_st)
	if at is Vector3 and tgt != Vector3.INF and _flat(at, tgt) > float(_st.get("r", 3.0)) * tol(_st, _v):
		_miss("elsewhere")


func _on_restored(p) -> void:
	if not (p is Dictionary) or not (p.get("pos") is Vector3):
		return
	props.rebind(p.pos)
	if _st == null or _kind != "rewind" or _v == null or _v.get("ok"):
		return
	if _offer != null:
		if is_same(p.get("rec"), _offer):
			_succeed(_st, _v)
		return
	var tgt := _rewind_target(_st)
	if tgt != Vector3.INF and _flat(p.pos, tgt) <= float(_st.get("r", 3.0)) * tol(_st, _v):
		_succeed(_st, _v)


## Where a rewind step's target is: its offered rec, the broken prop's place, else its anchor.
func _rewind_target(st) -> Vector3:
	if _offer != null:
		return Vector3(float(_offer.x), float(_offer.y), float(_offer.z))
	if str(st.get("prop", "")) != "":
		return _prop_base(str(st.prop))
	return _target_pos(st)


## A rewind step with `offer` (true | a kind) or no prop: its own target for the back-light (a person, a memory),
## offered on enter (a load too) and withdrawn when the step ends; only that target's rewind finishes the step.
func _offer_begin() -> void:
	_offer_end()
	var st = _st
	if st == null or not (st.get("offer", false) or str(st.get("prop", "")) == ""):
		return
	var C = G.sys("craft")
	var rw = C.get("rewind") if C else null
	if rw == null or not rw.has_method("offer"):
		return
	var o = st.get("offer")
	var kind := str(o) if o is String and o != "" else "story"
	_offer = rw.offer(kind, _offer_pos(st), float(st.get("offer_r", 0.8)), float(st.get("offer_h", 1.7)))


func _offer_end() -> void:
	if _offer == null:
		return
	var C = G.sys("craft")
	var rw = C.get("rewind") if C else null
	if rw:
		rw.withdraw(_offer)
	_offer = null


## An offered target stands at the step's npc (when the cast has her out), else at its anchor.
func _offer_pos(st) -> Vector3:
	var n := str(st.get("npc", "")) if st is Dictionary else ""
	var C = G.sys("cast")
	if n != "" and C:
		var p = C.pos_of(n)
		if p is Vector3:
			return p
	return S.anchor(str(st.get("anchor", ""))) if st is Dictionary else Vector3.INF


func _prop_base(id: String) -> Vector3:
	var u = props.up.get(id)
	return u.base if u is Dictionary else Vector3.INF


# ---- follow_trail without an npc: the marks ---------------------------------------------------------------------------

func _trail_tick() -> void:
	var P = G.sys("player")
	if P == null or _pts.is_empty() or _v.get("ok"):
		return
	var st: Dictionary = _st
	var r := float(st.get("r", 4.0)) * tol(st, _v)
	var air := bool(st.get("broom", false))
	var at := int(_v.get("next", 0))
	var pp: Vector3 = P.pos
	var reached := at
	var lesson := bool(st.get("flight_lesson",false))
	var mounted: bool = not lesson or P.on_broom
	# A mark further on counts the ones before it: as far as the marks are shown or whoever leads her has come (in a race
	# all the way), and only when she comes to it. Where a way leads back over a place, being there once is not twice.
	var last := _pts.size()
	if not st.get("race", false):
		last = mini(maxi(at + SHOWN, (companions.ahead() if companions else -1) + 1), last)
	var on := true
	for j in range(at, last if mounted else at):
		var q: Vector3 = _pts[j]
		var d := pp.distance_to(q) if air else _flat(pp, q)
		if d <= r and (air or absf(pp.y - q.y) < 3.5):
			if on or reached == at and not (_within & 1 << j):
				reached = j + 1
			_within |= 1 << j
		else:
			on = false
			_within &= ~(1 << j)
	if reached != at:
		var prior := at
		at = reached
		_v["next"] = at
		# Durable turns of the lesson or hill path. A shortcut may skip a marker.
		var milestone: bool = lesson and (at == 1 or at % 4 == 0)
		if st.get("walk_together", false):
			milestone = (prior < 4 and at >= 4) or (prior < 8 and at >= 8)
		if milestone and at < _pts.size() and clock-_checkpoint_at > 3.0:
			_checkpoint_at = clock
			S.save()
		var Q = G.sys("quests")
		if Q:
			Q.refresh()
	if at >= _pts.size():
		if st.has("meet_at") and companions and companions.arriving(str(st.npc)):
			return
		if trail:
			trail.clear()
		if st.get("race", false) and _has_npc(st):
			_race_result(st, _v)
		_succeed(st, _v)
		return
	if lesson and mounted and pp.distance_squared_to(_pts[at]) < 16.0*16.0:
		# A release here is a deliberate brake. Keeping forward held
		# still permits a fast pass or a shortcut to a later glint.
		var turn := at+1 == _pts.size()
		if not turn and at > 0:
			var into := (_pts[at]-_pts[at-1]).normalized()
			var away := (_pts[at+1]-_pts[at]).normalized()
			turn = into.dot(away) < 0.9
		var point = st.points[at]
		if turn or (point is Dictionary and float(point.get("stop",0.0)) > 0.0):
			P.broom.offer_tight_turn()
	# lost: too far from the stretch she is on (counted once per excursion)
	if at > 0:
		var a: Vector3 = _pts[at - 1]
		var b: Vector3 = _pts[at]
		var ab := b - a
		var k := clampf((pp - a).dot(ab) / maxf(ab.length_squared(), 1e-4), 0.0, 1.0)
		var off := pp.distance_to(a + ab * k)
		var lost := float(st.get("lost", 30.0)) * tol(st, _v)
		if off > lost and not _lost:
			_lost = true
			_miss("lost")
		elif off < lost * 0.8:
			_lost = false
	if at != _trail_next and str(st.get("trail", "none" if _has_npc(st) else "steps")) != "none":
		_trail_next = at
		if trail == null:
			trail = Trail.new(S)
			var parent: Node = G.world_root if G.world_root else self
			parent.add_child(trail)
		var ahead := PackedVector3Array()
		for j in range(at, mini(at + SHOWN, _pts.size())):
			ahead.append(_pts[j])
		var kind := "glints" if air or str(st.get("trail", "none" if _has_npc(st) else "steps")) == "glints" else "steps"
		trail.show_path(ahead, _pts[at - 1] if at > 0 else pp, kind)


## The thinking board (K3): a wrong card under a slot is a miss; the board solved finishes the deduce step after the
## board's `done` line.
func wrong_card(st: Dictionary) -> void:
	if not is_same(st, _st):
		return
	_miss("wrong")


func board_solved(st: Dictionary) -> void:
	if not is_same(st, _st) or _v == null or _v.get("ok"):
		return
	var v: Dictionary = _v
	var d = board.def(str(st.get("board", ""))) if board else null
	var dl := str(d.get("done", "")) if d is Dictionary else ""
	if dl != "" and S.dialogue:
		_finishing = st
		var ses: int = S.session
		await say(dl)
		if ses != S.session:
			return
		_finishing = null
	_succeed(st, v)


## A race: "won" when she reaches the last point before every npc, else "lost" → v.result and the step's `var`.
func _race_result(st: Dictionary, v: Dictionary) -> void:
	if v.has("result"):
		return
	var lost := false
	if companions:
		for id in companions.npcs(st):
			if companions.state(id).done:
				lost = true
	v["result"] = "lost" if lost else "won"
	if str(st.get("var", "")) != "":
		ledger.set_var(str(st["var"]), v.result)


# ---- lead (K4 follower) -----------------------------------------------------------------------------------------------

## She passes each point in order (r), then she and the npc stand within r of `anchor`.
func _lead_tick() -> void:
	var P = G.sys("player")
	if P == null or _v.get("ok"):
		return
	var st: Dictionary = _st
	var r := float(st.get("r", 6.0))
	var air := bool(st.get("broom", false))
	var at := int(_v.get("next", 0))
	var pp: Vector3 = P.pos
	if at < _pts.size():
		var q: Vector3 = _pts[at]
		var d := pp.distance_to(q) if air else _flat(pp, q)
		if d <= r:
			_v["next"] = at + 1
			var Q = G.sys("quests")
			if Q:
				Q.refresh()
		return
	var dest: Vector3 = S.anchor(str(st.get("anchor", "")))
	if dest == Vector3.INF or _flat(pp, dest) > r:
		return
	var C = G.sys("cast")
	if C and companions:
		for id in companions.npcs(st):
			var np = C.pos_of(id)
			if np is Vector3 and _flat(np, dest) > r:
				return
	_succeed(st, _v)


func _on_bump(p) -> void:
	if _st == null or _kind != "lead" or not (p is Dictionary) or _v.get("ok"):
		return
	if not companions or not companions.npcs(_st).has(str(p.get("npc", ""))):
		return
	_v["bumps"] = int(_v.get("bumps", 0)) + 1
	_line(_st, "bump")
	_miss("bump")


# ---- listen ---------------------------------------------------------------------------------------------------------

func _listen_pos(st) -> Vector3:
	var C = G.sys("cast")
	var ids = st.get("npcs") if st is Dictionary else null
	if ids is Array and ids.size() and C:
		var sum := Vector3.ZERO
		var n := 0
		for id in ids:
			var p = C.pos_of(str(id))
			if p is Vector3:
				sum += p
				n += 1
		if n:
			return sum / float(n)
	return S.anchor(str(st.get("anchor", ""))) if st is Dictionary else Vector3.INF


func _listen_begin() -> void:
	var L = S.dialogue.lines(str(_st.get("dlg", _st.id))) if S.dialogue else null
	_ls = {"lines": L if L is Array else [], "i": int(_v.get("heard", 0)), "t": 0.0, "dur": 0.0, "hold": 0.0,
		"on": false, "ctx": {"id": "listen", "vars": ledger.all(), "opts": {}, "partner": ""}}


func _listen_tick(dt: float) -> void:
	if _ls.is_empty() or _v.get("ok"):
		return
	var L: Array = _ls.lines
	if int(_ls.i) >= L.size():
		_coach({})
		_succeed(_st, _v)
		return
	if float(_ls.hold) > 0.0:
		_ls.hold = float(_ls.hold) - dt
		return
	var P = G.sys("player")
	if P == null:
		return
	var at := _listen_pos(_st)
	var r := float(_st.get("r", 7.0)) * tol(_st, _v)
	var pp: Vector3 = P.pos
	var near: bool = at != Vector3.INF and not P.on_broom and _flat(pp, at) <= r and absf(pp.y - at.y) < 4.0
	if not near:
		if _ls.on:
			_coach({})
			_ls.on = false
		return
	if P.speed > LISTEN_RUN and _near_speaker(pp, 2.0):
		_listen_interrupt("ran")
		return
	var ln = L[int(_ls.i)]
	if not _ls.on:
		if not (ln is Dictionary) or not S.dialogue._eval_if(ln.get("if"), _ls.ctx):
			_ls.i = int(_ls.i) + 1
			_v["heard"] = _ls.i
			return
		var text: String = S.dialogue.fill(ln.get("text", ""), _ls.ctx.vars)
		_coach({"who": str(ln.get("who", "")) if str(ln.get("who", "")) != "narrator" else "", "line": text, "dur": 0.0})
		_ls.on = true
		_ls.t = 0.0
		_ls.dur = 2.4 + 0.12 * text.length()
	_ls.t = float(_ls.t) + dt
	if float(_ls.t) >= float(_ls.dur):
		S.dialogue._run_do(ln.get("do"), _ls.ctx)
		_ls.i = int(_ls.i) + 1
		_v["heard"] = _ls.i
		_ls.on = false
		var Q = G.sys("quests")
		if Q:
			Q.refresh()


func _near_speaker(pp: Vector3, r: float) -> bool:
	var C = G.sys("cast")
	var ids = _st.get("npcs")
	if ids is Array and C:
		for id in ids:
			var p = C.pos_of(str(id))
			if p is Vector3 and _flat(pp, p) <= r:
				return true
		return false
	var a: Vector3 = S.anchor(str(_st.get("anchor", "")))
	return a != Vector3.INF and _flat(pp, a) <= r


## A cast, landing the broom or running at them: they stop and glance; the line starts again (a miss). Widened: only
## a short pause.
func _listen_interrupt(why: String, at = null) -> void:
	if _st == null or _kind != "listen" or _ls.is_empty() or _v.get("ok") or float(_ls.hold) > 0.0:
		return
	var P = G.sys("player")
	var c := _listen_pos(_st)
	var pp: Vector3 = at if at is Vector3 else (P.pos if P else Vector3.INF)
	if c == Vector3.INF or pp == Vector3.INF or _flat(pp, c) > float(_st.get("r", 7.0)) * tol(_st, _v) * 1.5:
		return
	_ls.on = false
	if _v.get("wide"):
		_ls.hold = 1.5
		_coach({})
		return
	_ls.hold = LISTEN_HOLD
	var id := _line_id(_st, "interrupt")
	var L = S.dialogue.lines(id) if id != "" and S.dialogue else null
	if L is Array and L.size() and L[0] is Dictionary:
		var who := str(L[0].get("who", ""))
		_coach({"who": who if who != "narrator" else "", "line": S.dialogue.fill(L[0].get("text", ""), _ls.ctx.vars), "dur": LISTEN_HOLD})
	else:
		_coach({"who": "", "line": G.t("story.kit.listen.interrupt"), "dur": LISTEN_HOLD})
	_miss(why)


func debug() -> Dictionary:
	return {"step": str(_st.id) if _st != null else "", "kind": _kind, "vars": _v.duplicate() if _v is Dictionary else {},
		"props": props.up.keys(), "ledger": ledger.all()}
