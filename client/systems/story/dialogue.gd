extends Node
## The dialogue runtime (web src/story/dialogue.js; G.sys("story").dialogue). Scripts are DATA in the locale files:
## arrays of {who, text, expr?, act?, choices?: [{text, do?, goto?}], do?: String | [String], if?: String, goto?, label?}
## played line by line through ui.line(), with a two-shot / over-the-shoulder camera (camera.cinematic), speaker
## expressions and gestures, and hooks by id ("result:duel", "flag:x" …) that other systems register.
##
##   var r = await S.dialogue.play(id | lines, {npc, vars, cam (false = no framing), keep_cam, skippable, skip_all})
##   r = {id, result, choice, skipped}
##   S.dialogue.hook("give", func(arg, ctx): …)   # do: "give:stardust:50"
##   S.dialogue.cond("met", func(arg, ctx) -> bool: …)   # if: "met:fran" (prefix ! negates, & joins)
## Calls queue one after another. Events "dialogue:start" {id}, "dialogue:end" {id, result}.

## {placeholders} that become key labels (web KEY_ACTIONS)
const KEY_ACTIONS := ["interact", "attack", "cast", "guard", "broom", "jump", "descend", "sprint", "dodge", "heal", "summon",
	"ultimate", "map", "journal", "spellbook", "forward", "back", "left", "right", "el1", "el2", "el3", "el4", "el5", "el6",
	"el7", "el8", "wheel", "lock", "pause", "thread", "rewind"]
const EXPRS := ["joy", "fun", "angry", "sorrow", "surprised"]
const DLG_NS := ["story.dlg.main.", "story.dlg.side.", "story.dlg.flowers.", "story.dlg.client.", ""]
## an acting tag implies a face when the line gives none
const ACT_EXPR := {"laugh": "joy", "cheer": "joy", "wave": "joy", "huff": "angry", "surprised": "surprised", "shy": "fun", "shake_head": "sorrow"}

signal _freed

var S
var hooks: Dictionary = {}
var conds: Dictionary = {}
var cur = null           # the running ctx, else null
var _busy := false
var _closing := false
var _side := 1.0


func _init(story) -> void:
	S = story
	name = "dialogue"
	hook("result", _hook_result)
	hook("flag", _hook_flag)
	cond("flag", _cond_flag)
	cond("spell", _cond_spell)


func _hook_result(arg, ctx: Dictionary) -> void:
	ctx["result"] = arg


func _hook_flag(arg, _ctx) -> void:
	var sv = G.sys("save")
	if sv:
		sv.set_flag(str(arg), true)


func _cond_flag(arg, _ctx) -> bool:
	return _flags().get(arg, false) == true


func _cond_spell(arg, _ctx) -> bool:
	var sv = G.sys("save")
	var st: Dictionary = sv.state if sv else {}
	return int(st.get("spells", {}).get(arg, 0)) > 0 or bool(st.get("abilities", {}).get(arg, false))


var active: bool:
	get: return cur != null


func hook(id: String, fn: Callable) -> void:
	hooks[id] = fn


func cond(id: String, fn: Callable) -> void:
	conds[id] = fn


## Skip the rest of a skippable script (hooks still run).
func skip() -> void:
	if cur and cur.opts.get("skippable", false):
		cur["skip_requested"] = true
		cur["skipped"] = true


## A new start(): a waiting box is dropped (its play() returns), the queue is let go.
func reset() -> void:
	if cur:
		cur["aborted"] = true
		_release(cur)
		var ui = G.sys("ui")
		if ui and ui.has_method("cancel_dialogue"):
			ui.cancel_dialogue()


## Unlike a load, a teardown must not start a pending line on the next
## waiter once the last live choice returns.
func shutdown() -> void:
	_closing = true
	reset()


static func _flags() -> Dictionary:
	var sv = G.sys("save")
	return sv.flags() if sv else {}


## {key} placeholders → key labels; {name} etc → vars.
static func fill(text, v = null) -> String:
	var s := str(text) if text != null else ""
	if s.find("{") < 0:
		return s
	var re := RegEx.create_from_string("\\{(\\w+)\\}")
	var out := ""
	var at := 0
	for m in re.search_all(s):
		out += s.substr(at, m.get_start() - at)
		var k := m.get_string(1)
		if v is Dictionary and v.has(k):
			out += str(v[k])
		elif KEY_ACTIONS.has(k):
			var inp = G.sys("input")
			out += str(inp.key_label(k)) if inp and inp.has_method("key_label") else k
		else:
			out += m.get_string()
		at = m.get_end()
	return out + s.substr(at)


## A script id → its lines (locale arrays), or the lines themselves.
func lines(id) -> Variant:
	if id is Array:
		return id
	for ns in DLG_NS:
		var v = G.raw(ns + str(id))
		if v is Array:
			return v
	return null


func _eval_if(expr, ctx: Dictionary) -> bool:
	if expr == null or str(expr) == "":
		return true
	for part in str(expr).split("&"):
		var p := part.strip_edges()
		var neg := p.begins_with("!")
		if neg:
			p = p.substr(1)
		var i := p.find(":")
		var k := p if i < 0 else p.substr(0, i)
		var arg := "" if i < 0 else p.substr(i + 1)
		var fn = conds.get(k)
		var v: bool = bool(fn.call(arg, ctx)) if fn is Callable else _flags().get(p, false) == true
		if v == neg:
			return false
	return true


func _run_do(d, ctx: Dictionary) -> void:
	if d == null:
		return
	for one in (d if d is Array else [d]):
		var s := str(one)
		var i := s.find(":")
		var k := s if i < 0 else s.substr(0, i)
		var arg := "" if i < 0 else s.substr(i + 1)
		var fn = hooks.get(k)
		if fn is Callable:
			fn.call(arg, ctx)
		else:
			push_warning("[dialogue] unknown hook " + k)


# ---- who → actor / position -------------------------------------------------------------------------------------------

func _actor_of(who: String):
	if who == "elaina":
		var P = G.sys("player")
		return P.actor if P else null
	var C = G.sys("cast")
	return C.actor(who) if C else null


func _pos_of(who: String):
	if who == "elaina":
		var P = G.sys("player")
		return P.talk_mark() if P is PlayerSystem else (P.pos if P else null)
	var C = G.sys("cast")
	return C.pos_of(who) if C else null


func _set_expr(who: String, expr, act) -> void:
	var a = _actor_of(who)
	if a == null or not a.has_method("set_expression"):
		return
	var x = expr if expr != null else ACT_EXPR.get(str(act) if act != null else "")
	for e in EXPRS:
		a.set_expression(e, (1.0 if expr != null else 0.7) if e == x else 0.0, 6.0)


## Pick one accent in an explanatory clause, never an automatic wave for
## a short answer. Character counts match the dialogue box, pauses included.
static func accent_at(text: String) -> int:
	if text.length() < 12:
		return -1
	for i in range(3, text.length() - 4):
		if "，,。；;：:——「“".contains(text[i]):
			return i + 2
	if text.ends_with("！") or text.ends_with("？") or text.ends_with("!") or text.ends_with("?"):
		return floori(text.length() * 0.58)
	return -1


func _gesture(who: String, act, ctx: Dictionary, text: String) -> void:
	ctx["accent"] = -1
	if who == "narrator":
		return
	var a = _actor_of(who)
	var perform = ctx.get("opts", {}).get("perform")
	if perform is Callable and perform.is_valid() and perform.call(who, act, a):
		return
	var automatic := act == null or str(act) == ""
	var at := accent_at(text)
	if automatic:
		# The resting arms bear weight on the ground. Keep the
		# eyeline and expression instead of driving a hand through a knee.
		if a and a.current == "sit_ground":
			return
		if a == null or at < 0 or a.upper_state not in ["", "listen"] or a.busy:
			return
		ctx.talk_n += 1
		if ctx.talk_n % 2 == 0:
			return
		act = "talk_b" if ctx.talk_n % 4 == 1 else "talk"
	if a and str(act) in SPEECH and a.has(str(act)):
		if act in ["talk", "talk_b"] and a.get("pose"):
			ctx["accent"] = at if at > 0 else maxi(1, floori(text.length() * 0.35))
			ctx["hand"] = str(act)
			if automatic:
				return
		a.play(str(act), {"layer": "upper", "restart": true, "fade": 0.16})
		return
	if who == "elaina":
		var P = G.sys("player")
		if P:
			P.play_action(str(act), {"face_aim": false})
		return
	var C = G.sys("cast")
	if C:
		C.gesture(who, str(act))


## Called by the active text reveal only. No timer can leak a gesture
## into the next line, a skipped scene or a replacement actor.
func _accent(who: String, hand: String) -> void:
	if not cur or cur.aborted or cur.skipped:
		return
	stress(who, hand)


## Also used by conversations in earshot. Those never own the camera or
## input, and keep their own short-lived cue instead of a dialogue timer.
func stress(who: String, hand: String) -> void:
	var actor = _actor_of(who)
	if actor and actor.get("pose") and actor.pose.speaking and actor.upper_state in ["", "listen", "talk", "talk_b"]:
		if actor.upper_state != hand:
			actor.play(hand, {"layer": "upper", "restart": true, "fade": 0.12})
		actor.pose.accent()


## Keep the lower-body loop (including a seat or a broom) and hand over the upper
## body at the start of the next line, even when the previous clip is mid-gesture.
const SPEECH := ["talk", "talk_b", "listen", "nod", "point", "wave", "shake_head", "shy", "laugh", "surprised"]


func _turn(ctx: Dictionary, who: String) -> void:
	if who != "narrator" and who != "elaina" and _pos_of(who) is Vector3:
		ctx.partner = who
	if not ctx.voices.has(who) and who != "narrator":
		ctx.voices.append(who)
	for id in ctx.voices:
		var actor = _actor_of(id)
		if actor == null:
			continue
		var speaking: bool = id == who
		var listener := str(ctx.partner) if id == "elaina" else "elaina"
		var focused := listener if speaking or who == "narrator" else who
		_address(actor, id, focused, speaking, ctx.get("opts", {}).get("quiet_hands", false))


func _address(actor, id: String, focused: String, speaking: bool, quiet := false) -> void:
	var target = _pos_of(focused)
	var at = _pos_of(id)
	if actor.get("pose"):
		var look := Vector3.INF
		if target is Vector3 and at is Vector3 and at.distance_squared_to(target) < 225.0:
			look = Lens.eyes(_actor_of(focused), target)
		actor.pose.attend(look, speaking)
	if actor.upper_state in SPEECH and (speaking or actor.upper_state != "listen"):
		actor.stop("upper", 0.15)
	if not speaking and not quiet and actor.upper_state == "" and actor.has("listen") and actor.current != "sit_ground":
		actor.play("listen", {"layer": "upper", "fade": 0.18})


## A local exchange heard in play mode. Both residents are free to
## turn toward one another rather than toward the player walking by.
func overhear(speaker: String, other: String, text: String) -> void:
	var voice = _actor_of(speaker)
	var listener = _actor_of(other)
	if listener:
		_address(listener, other, speaker, false)
		if listener.has_method("end_reading"):
			listener.end_reading()
	if voice:
		_address(voice, speaker, other, true)
		if voice.has_method("begin_reading"):
			voice.begin_reading(text)


func leave_pair(a: String, b: String) -> void:
	for id in [a, b]:
		if cur and id in cur.get("voices", []):
			continue
		_relax(id)


func _release(ctx: Dictionary) -> void:
	for id in ctx.get("voices", []):
		_relax(id)
		_set_expr(id, null, null)


func _relax(id: String) -> void:
	var actor = _actor_of(id)
	if not actor:
		return
	if actor.has_method("end_reading"):
		actor.end_reading()
	if actor.get("pose"):
		actor.pose.end_line()
	if actor.upper_state in SPEECH:
		actor.stop("upper", 0.18)


# ---- camera -------------------------------------------------------------------------------------------------------------

const Lens := preload("res://systems/camera/conversation.gd")


func _frame(ctx: Dictionary, who: String, line_index: int) -> void:
	var cam = G.sys("camera")
	var P = G.sys("player")
	if not ctx.opts.get("cam", true) or not cam or not P or not cam.cam:
		return
	# The prop belongs on the line referring to it. On a blocked lens use the
	# normal shot, without changing the player's preferred orbit.
	var inset: Dictionary = ctx.opts.get("insert", {})
	var narration = ctx.opts.get("narration")
	var aside: bool = who == "narrator" and narration is Callable and narration.is_valid()
	if aside:
		inset = narration.call()
	var detail: bool = line_index == int(ctx.opts.insert_line) if ctx.opts.has("insert_line") else ctx.shots == 0
	var inserts: Dictionary = ctx.opts.get("inserts", {})
	if not aside and inserts.has(line_index):
		detail = true
		inset = inserts[line_index]
	if (detail or aside) and not inset.is_empty():
		var view: Vector3 = inset.eye
		var focus: Vector3 = inset.aim
		var head := Lens.eyes(P.actor, _pos_of("elaina"))
		var beam := Geometry3D.get_closest_point_to_segment(head, view, focus)
		var prop_only := bool(inset.get("object_only", false))
		# A portrait deliberately keeps the speaker's face behind her
		# hand. An object insert removes her from the shot entirely.
		var portrait := bool(inset.get("portrait", false)) and who == "elaina"
		# A deliberately composed rear view may include the pupil
		# along the lens axis on a narrow phone. Check both sightlines.
		var shoulder: bool = aside and bool(inset.get("shoulder",false)) and not cam.dialogue_blocked(head,view)
		if (prop_only or portrait or shoulder or head.distance_squared_to(beam) > 0.36) and not cam.dialogue_blocked(focus, view):
			cam.conversation(inset)
			ctx.framed = ""
			ctx.shots += 1
			return
	if who == "narrator":
		# The first line describes the open pages. Look from above the
		# desk, to the right of the candle, before cutting to the reader.
		if ctx.id == "book" and ctx.shots == 0 and P.pos.distance_squared_to(Vector3(2220, 19, 44.66)) < 16.0:
			var book := Vector3(2220.1, 20.02, 44.66)
			var eye := book + Vector3(0.52, 1.06, 0.90)
			if not cam.dialogue_blocked(book, eye):
				cam.conversation({eye = eye, aim = book + Vector3(0, 0, 0.09), fov = 39.0})
				ctx.shots += 1
		return
	var a := Lens.eyes(P.actor, _pos_of("elaina"))
	var b := Vector3.INF
	var partner = _pos_of(ctx.partner) if ctx.partner != "" else null
	if partner is Vector3:
		b = Lens.eyes(_actor_of(ctx.partner), partner)
	# Hold the shot for a thought that spans several lines.
	var gone: Vector3 = cam.shot_drift()
	if ctx.get("framed", "") == who and ctx.get("partner_shot") == ctx.partner:
		var a_was: Vector3 = ctx.mark_a + (gone if who == "elaina" else Vector3.ZERO)
		var b_was: Vector3 = ctx.mark_b + (gone if who != "elaina" and b.is_finite() else Vector3.ZERO)
		if a.distance_squared_to(a_was) < 0.09 and (b == b_was or b.distance_squared_to(b_was) < 0.09):
			return
	var others: Array[Vector3] = []
	var cast = G.sys("cast")
	for id in ctx.voices:
		if id == "elaina" or id == ctx.partner:
			continue
		var at = _pos_of(id)
		if at is Vector3:
			others.append(Lens.eyes(_actor_of(id), at))
			# whoever hangs in the air on a broom has skirts and boots before the lens as well
			var n = cast.get_npc(id) if cast else null
			if n and n.air:
				others.append(others[-1] + Vector3.DOWN * 0.55)
				others.append(others[-2] + Vector3.DOWN * 1.0)
	if cast:
		for n in cast.bystanders(ctx.voices, a, b):
			others.append(Lens.eyes(n.actor, n.holder.global_position))
	# Set pieces like the results board must not occupy the lens even
	# though they intentionally have no physical collider.
	for prop: Node3D in cam.cam.get_tree().get_nodes_in_group(&"dialogue_foreground"):
		if prop.is_visible_in_tree() and prop.global_position.distance_squared_to(a) < 225.0:
			others.append(prop.global_position)
	# At the far end of an errand there may be no viable two-shot. A
	# reply then needs its own eyeline, particularly when the speaker is
	# seated facing away from the visitor. Only cut to a live actor.
	var actor = _actor_of(who) if who != "elaina" and b.is_finite() else null
	var shot: Dictionary
	var in_grass: bool = actor is Node3D and actor.get("current") == "sit_ground"
	var speaker = P.actor if who == "elaina" else actor
	var brim: bool = speaker and speaker.pose and speaker.pose.hat.x > 0.26
	# A rider cannot turn her seat and broom to face the listener.
	# Compose the reverse from the actual heading instead of filming
	# the back of her head when she has just flown past the speaker.
	if who == "elaina" and P.on_broom and b.is_finite():
		others.append(b)
		var heading := Vector3(sin(P.yaw),0,cos(P.yaw))
		shot = Lens.seated(cam, a, heading, b, _side, others)
		if shot.is_empty():
			shot = Lens.compose(cam,a,Vector3.INF,heading,true,true,_side,others,false,brim)
	elif actor is Node3D and (_separate(actor, a, b) or (in_grass and ctx.shots > 0 and actor.is_visible_in_tree())):
		others.append(a)
		var front := _heading(actor, who, a, b)
		if actor.get("current") in ["sit", "sit_ground"]:
			# beside somebody on the ground her coat and skirt are as near the lens as her face
			var feet = _pos_of("elaina")
			if feet is Vector3 and not P.on_broom and a.y - b.y > 0.3:
				others.append(feet + Vector3.UP * 0.35)
				others.append(feet + Vector3.UP * 0.9)
			shot = Lens.seated(cam, b, front, a, _side, others)
		if shot.is_empty():
			shot = Lens.compose(cam, b, Vector3.INF, front, true, true, _side, others, false, brim)
	else:
		shot = Lens.compose(cam, a, b, Vector3(sin(P.yaw), 0, cos(P.yaw)),
			who == "elaina", ctx.shots == 0, _side, others, in_grass, brim)
	if not shot.is_empty():
		shot["with"] = _middle.bind(ctx.partner) if shot.wide else _stance.bind(who)
	cam.conversation(shot)
	if shot.is_empty():
		return
	_side = shot.side
	ctx.shots += 1
	ctx.framed = "" if shot.wide else who
	ctx.partner_shot = ctx.partner
	ctx.mark_a = a
	ctx.mark_b = b


## Which way a speaker filmed on her own will be facing: on her feet or her broom, and in earshot, she turns to the
## listener as she talks (cast.tick, the riders' stages); on a seat she keeps her heading.
func _heading(actor: Node3D, who: String, a: Vector3, b: Vector3) -> Vector3:
	var C = G.sys("cast")
	var n = C.get_npc(who) if C else null
	var to := (a - b).slide(Vector3.UP)
	if n and not n.walking and not n.still and n.pose != "sit" and n.pose != "sit_ground" \
			and to.length_squared() > 0.01 and a.distance_squared_to(b) < 225.0:
		return to.normalized()
	return actor.get_parent().global_transform.basis.z.normalized()


## Where somebody is with her whole body: a nod or a bow leaves it alone; sitting down, getting off a broom and riding one
## on the wind do not. The shot goes along with it (camera.conversation `with`).
func _stance(who: String) -> Variant:
	var at = _pos_of(who)
	var actor = _actor_of(who) if at is Vector3 else null
	var hips = actor.bone_pos("hips") if actor and actor.has_method("bone_pos") else null
	return hips if hips is Vector3 and hips.distance_squared_to(at) < 8.0 else at


func _middle(who: String) -> Variant:
	var a = _stance("elaina")
	var b = _stance(who) if who != "" else null
	return (a + b) * 0.5 if a is Vector3 and b is Vector3 else a


static func _separate(actor: Node3D, a: Vector3, b: Vector3) -> bool:
	if not actor.is_visible_in_tree() or not (actor.get_parent() is Node3D):
		return false
	var d := a - b
	d.y = 0.0
	if d.length_squared() >= 144.0:
		return true
	if actor.get("current") in ["sit", "sit_ground"]:
		var front: Vector3 = actor.get_parent().global_transform.basis.z.normalized()
		return d.normalized().dot(front) < 0.68
	return false


# ---- run --------------------------------------------------------------------------------------------------------------

## ★ Play a script (locale id or inline lines). Calls queue one after another.
func play(id, opts: Dictionary = {}) -> Dictionary:
	# nor under a page: the mode would be the menu's, not this talk's to take and give back with her control
	while (_busy or G.mode == "menu") and not _closing:
		if _busy:
			await _freed
		else:
			await G.mode_changed
	if _closing:
		return {"id": id, "aborted": true, "skipped": false, "choice": null, "result": null}
	_busy = true
	var ctx: Dictionary = await _run(id, opts)
	_busy = false
	_freed.emit()
	return ctx


func _run(id, opts: Dictionary) -> Dictionary:
	var L = lines(id)
	var sid: String = str(id) if id is String else str(opts.get("id", "inline"))
	var ctx := {"id": sid, "opts": opts, "result": null, "choice": null, "skipped": bool(opts.get("skip_all", false)),
		"vars": (opts.get("vars", {}) as Dictionary).duplicate(), "shots": 0, "partner": str(opts.get("npc", "")),
		"talk_n": 0, "aborted": false}
	if not (L is Array):
		push_warning("[dialogue] no script " + sid)
		return ctx
	var C = G.sys("cast")
	if ctx.partner == "":
		# the first speaker that is a present NPC
		for ln in L:
			var w := fill(ln.get("who", ""), ctx.vars) if ln is Dictionary else ""
			if w != "" and w != "elaina" and w != "narrator" and C and C.is_present(w):
				ctx.partner = w
				break
	ctx.voices = ["elaina"]
	if ctx.partner != "" and ctx.partner != "elaina":
		ctx.voices.append(ctx.partner)
	for ln in L:
		if ln is Dictionary:
			var id_in_line := fill(ln.get("who", ""), ctx.vars)
			if id_in_line not in ["", "narrator"] and not ctx.voices.has(id_in_line) and C and C.is_present(id_in_line):
				ctx.voices.append(id_in_line)
	cur = ctx
	G.emit("dialogue:start", {"id": sid})
	var own_mode := G.mode == "play"
	if own_mode:
		G.mode = "talk"
	var P = G.sys("player")
	if P:
		P.set_control(false)
	var labels := {}
	for k in L.size():
		if L[k] is Dictionary and L[k].has("label"):
			labels[L[k].label] = k
	var ui = G.sys("ui")
	var i := 0
	var guard := 0
	while i < L.size() and guard < 400 and not ctx.aborted:
		guard += 1
		var ln = L[i]
		if not (ln is Dictionary) or not _eval_if(ln.get("if"), ctx):
			i += 1
			continue
		if ctx.skipped or ui == null:
			_run_do(ln.get("do"), ctx)
			if ln.get("choices") is Array and ln.choices.size():
				_run_do(ln.choices[0].get("do"), ctx)
			if ln.get("goto") == "end":
				break
			i = labels.get(ln.get("goto"), i + 1) if ln.get("goto") != null else i + 1
			continue
		var who := fill(ln.get("who", "narrator"), ctx.vars)
		var text := fill(ln.get("text", ""), ctx.vars)
		_set_expr(who, ln.get("expr"), ln.get("act"))
		_turn(ctx, who)
		_gesture(who, ln.get("act"), ctx, text)
		_frame(ctx, who, i)
		var nm := ""
		if who != "narrator":
			var other = C.name_of(who) if C and C.has_method("name_of") else null
			nm = fill(other if other != null else G.t("story.name." + who), ctx.vars)
		var choices = null
		if ln.get("choices") is Array:
			choices = []
			for c in ln.choices:
				choices.append(fill(c.get("text", ""), ctx.vars))
		var o := {"who": who if who != "narrator" else "", "name": nm, "text": text,
			"portrait": "" if who == "narrator" else ui.portrait_of(who), "side": "left" if who == "elaina" else "right"}
		if choices != null:
			o["choices"] = choices
		elif ctx.opts.has("leaf"):
			o["leaf"] = ctx.opts.leaf
		if ctx.accent > 0:
			o["accent_at"] = ctx.accent
			o["accent"] = _accent.bind(who, ctx.hand)
		var reader = _actor_of(who) if who != "narrator" else null
		if reader and reader.has_method("begin_reading"):
			reader.begin_reading(text)
			o["end_reading"] = reader.end_reading
		var r: int = await ui.line(o)
		if is_instance_valid(reader) and reader.has_method("end_reading"):
			reader.end_reading()
		if ctx.aborted:
			break
		if opts.get("skippable", false) and ctx.get("skip_requested", false):
			ctx.skipped = true
		_run_do(ln.get("do"), ctx)
		var nxt = ln.get("goto")
		if choices != null:
			var k := r if r >= 0 and r < ln.choices.size() else 0
			ctx.choice = k
			_run_do(ln.choices[k].get("do"), ctx)
			if ln.choices[k].get("goto") != null:
				nxt = ln.choices[k].goto
		if nxt == "end":
			break
		i = labels.get(nxt, i + 1) if nxt != null else i + 1
	# ---- finally
	if _closing:
		cur = null
		return ctx
	_release(ctx)
	var cam = G.sys("camera")
	if not opts.get("keep_cam", false) and G.mode != "cutscene" and cam and cam.has_method("release"):
		cam.release()
	if own_mode and (G.mode == "talk" or G.mode == "play"):
		G.mode = "play"
	if own_mode and P:
		P.set_control(true)
	cur = null
	G.emit("dialogue:end", {"id": sid, "result": ctx.result})
	return ctx
