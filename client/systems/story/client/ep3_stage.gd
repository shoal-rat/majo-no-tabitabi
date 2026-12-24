extends Node
## ep3 stage — chapter three 「如花般的少女」 grown into playable scenes (docs/story/EXPANSION.md §6, scripts
## docs/story/scripts/ep3-01.md … ep3-12.md). The layer's chapter module (layer.gd hook A: built once, reset on every step
## change, ticked; S.layer.module("ep3")); flowers_beats.gd asks it like() / bouquet_holder() / stays(). It owns the
## client steps `c_e3_*` (data/story/ep3/steps.json) and everything they put in the world. The web steps stay the trial's
## (flowers_beats.gd); a client step borrows a web step's state (the field's fade, the grey grade, the petal wake, the
## bouquet's hands) through like().
##
## Parts (each a Node child with reset(key, restore) · tick(dt) · on_element(el, pos, r, info) · on_cast(spell, pos, dir)
## · play(step, ok) for its talk / object steps):
##   sea    K5 the flower sea's states (ep3_flowersea.gd)
##   wood   ep3-01 the wood with no sky · ep3-09 the grey lane (ep3_wood.gd)
##   field  ep3-02 the flower sea · ep3-03 the girl · ep3-10 the grey sea (ep3_field.gd)
##   town   ep3-04 … ep3-08 the gate, the country, the lamps, the inn, the dawn (ep3_town.gd)
##   plaza  ep3-05 the well overheard, the belfry's view, the herb box · ep3-08 the well at dawn (ep3_plaza.gd)
##   road   ep3-11 the walker · ep3-12 the paper (ep3_road.gd)
## Steps end on save flags `e3_*` (layer kind "flag") or by interact (kinds talk / object, scene "ep3_scene").
## Choices go to the K6 ledger (vars ep3_*): led(k, default) / set_led(k, v), or `do: "set:ep3_k=v"` in a script.
##
##   var X = G.sys("story").layer.module("ep3")
##   X.like(id) · X.key · X.led(k, d) · X.set_led(k, v) · X.done(flag) · X.finish(flag) · await X.say(id, opts)
##   X.sea · X.wood · X.field · X.town · X.plaza · X.road · X.props (ep3_props.gd builders)

const Sea = preload("res://systems/story/client/ep3_flowersea.gd")
const Props = preload("res://systems/story/client/ep3_props.gd")

## the web step whose state each client step shares (flowers_beats.gd GREY, GREY_TINT, BRIGHT_PETALS, BOUQUET_STEPS)
const LIKE := {
	"c_e3_fork": "snag", "c_e3_moss": "snag", "c_e3_gust": "snag",
	"c_e3_crown": "meadow", "c_e3_meet": "meadow", "c_e3_fav": "meadow", "c_e3_lands": "meadow", "c_e3_wreath": "meadow",
	"c_e3_queue": "crown", "c_e3_wand": "stopped",
	"c_e3_stall": "tour", "c_e3_notice": "tour", "c_e3_well": "tour", "c_e3_belfry": "tour",
	"c_e3_dusk": "tour", "c_e3_lamps": "tour", "c_e3_south": "tour",
	"c_e3_volume": "inn", "c_e3_board": "inn",
	"c_e3_sill": "dawnGate", "c_e3_dawnWell": "dawnGate", "c_e3_ash": "dawnGate", "c_e3_helmet": "dawnGate",
	"c_e3_prints": "grey", "c_e3_vines": "grey", "c_e3_crunch": "field", "c_e3_try": "field",
	"c_e3_flyon": "rain",
}

## the board's cards, earned as the scenes that show them end
const FINISH_CLUE := {"e3_gust": "e3_wood", "e3_crown": "e3_heads", "e3_wreath": "e3_girl", "e3_queue": "e3_farmer"}

var FB      # flowers_beats.gd
var S       # the story system
var key := ""
var restored := false
var sea
var props
var wood
var field
var town
var road
var plaza
var parts: Array = []
var _told := {}


var driven := false   # the layer drives this module (hook A): reset / tick come from layer.gd only


func _init(story) -> void:
	S = story
	FB = story.get("flowers") if story else null
	name = "ep3_stage"
	props = Props.new(self)
	sea = Sea.new(self)
	add_child(sea)
	sea.setup_from(FB)
	for n in ["wood", "field", "town", "plaza", "road"]:
		var path := "res://systems/story/client/ep3_%s.gd" % n
		if ResourceLoader.exists(path):
			var p = load(path).new(self)
			add_child(p)
			set(n, p)
			parts.append(p)
	G.on("element:applied", _on_applied)
	G.on("spell:cast", _on_cast)
	var d = S.dialogue if S else null
	if d:
		d.hook("e3", _hook)
		d.cond("e3", _cond)
		_wire_clue()


# ---- flowers_beats asks -----------------------------------------------------------------------------------------------

func like(id: String) -> String:
	return str(LIKE.get(id, id))


## Who holds the bouquet in this step (flowers_beats default `who`); kept at the gate → hidden under her cloak (null) from
## the tour on, in her arms again in the grey field until she lays it down.
func bouquet_holder(k: String, who):
	if k == "c_e3_wand" and not done("e3_wand"):
		return "youngGuard"
	if not led("kept", false):
		return who
	if k in ["c_e3_crunch", "c_e3_try", "field"] and not led("laid", false):
		return "elaina"
	if like(k) in ["tour", "inn", "dawnGate", "grey", "field", "rain", "paper"] or k == "contraband":
		return null
	return who


## The web step's own ending is replaced by the chapter's: "contraband" (she may keep the bouquet). "field" keeps the
## trial's ending (she takes to the broom after the look); ep3-10's c_e3_try follows, and she may land again to try.
func stays(id: String) -> bool:
	if id == "contraband":
		return led("kept", false)
	return false


# ---- lifecycle --------------------------------------------------------------------------------------------------------

func reset(k: String, restore: bool) -> void:
	if FB == null or not FB._active():
		k = ""     # the layer resets every chapter's module on every step: only the flowers quest is ours
	key = k
	restored = restore
	_told.clear()
	_wire_clue()
	var l := like(k) if k != "" else ""
	var want := ""
	if k != "":
		if l in ["meadow", "girl", "crown", "snag", "canopy"]:
			want = "bloom"
		elif l in ["grey", "field"]:
			want = "grey"
	sea.set_state(want)
	for p in parts:
		p.reset(k, restore)


func tick(dt: float) -> void:
	sea.tick(dt)
	for p in parts:
		p.tick(dt)


func _on_applied(e) -> void:
	if key == "" or not (e is Dictionary) or str(e.get("team", "player")) != "player":
		return
	var el := str(e.get("element", ""))
	var pos = e.get("pos")
	if not (pos is Vector3):
		return
	for p in parts:
		p.on_element(el, pos, float(e.get("radius", 1.0)), e)


func _on_cast(e) -> void:
	if key == "" or not (e is Dictionary) or str(e.get("caster", "")) != "player":
		return
	var pos = e.get("pos")
	var dir = e.get("dir")
	if not (pos is Vector3) or not (dir is Vector3):
		return
	for p in parts:
		p.on_cast(str(e.get("spell", "")), pos, dir, str(e.get("form", "small")))


## Talk / object steps of the chapter (layer scene "ep3_scene" → ep3_scene.gd → here).
func play(step: Dictionary, ok: Callable) -> void:
	var id := str(step.get("id", ""))
	for p in parts:
		if p.has_method("owns") and p.owns(id):
			await p.play(step, ok)
			return
	await S.dialogue.play(str(step.get("dlg", id)), {"npc": str(step.get("npc", ""))})


# ---- the ledger (K6: the kit's K.ledger, docs/systems/story.md; vars `ep3_<name>`, defaults data/story/ep3/ledger.json,
# saved in state.story.ledger; dialogue `do: "set:v=x" | "add:v"` · `if: "var:v=x"` are the kit's) ----------------------

func _kit_ledger():
	var L = S.get("layer") if S else null
	var k = L.get("kit") if L else null
	return k.get("ledger") if k else null


## A chapter var by its short name: led("kept") reads ep3_kept (d when the kit has no value).
func led(k: String, d = null):
	var kl = _kit_ledger()
	var v = kl.get_var("ep3_" + k) if kl else null
	return d if v == null else v


func set_led(k: String, val) -> void:
	var kl = _kit_ledger()
	if kl:
		kl.set_var("ep3_" + k, val)
	S.save()


## Clue cards: the kit's board when it is in the build (K3); without it, while chapter three runs, the K0 save field
## below (the kit's own hook drops a card while it has no board, and the chapter's board step needs them). Re-wired at
## each step, as the kit may wire its hooks after the stage.
var _clue_fn := Callable()
var _clue_prev = null


func _wire_clue() -> void:
	var d = S.dialogue if S else null
	if d == null:
		return
	if not _clue_fn.is_valid():
		_clue_fn = func(arg, ctx):
			var b = _kit_board()
			if b and b.has_method("give"):
				b.give(str(arg))
			elif key != "":
				_do_clue(arg, ctx)
			elif _clue_prev is Callable:
				_clue_prev.call(arg, ctx)
	var cur = d.hooks.get("clue")
	if cur != _clue_fn:
		_clue_prev = cur
		d.hook("clue", _clue_fn)


## K3 clue cards until the kit's board serves them: state.story.kit.clues {card: 1} (the K0 save field).
func _do_clue(arg, _ctx) -> void:
	var st = S.story_state() if S else null
	if not (st is Dictionary):
		return
	if not (st.get("kit") is Dictionary):
		st["kit"] = {}
	if not (st.kit.get("clues") is Dictionary):
		st.kit["clues"] = {}
	st.kit.clues[str(arg)] = 1
	G.emit("clue:earned", {"card": str(arg)})
	S.save()


## Give a clue card through whoever serves `clue:` (the kit, or the stand-in above).
func clue(card: String) -> void:
	var d = S.dialogue if S else null
	var fn = d.hooks.get("clue") if d else null
	if fn is Callable:
		fn.call(card, {})


func _kit_board():
	var L = S.get("layer") if S else null
	var kit = L.get("kit") if L else null
	return kit.get("board") if kit else null


func has_clue(card: String) -> bool:
	var b = _kit_board()
	if b and b.has_method("has"):
		return b.has(card)
	var st = S.story_state() if S else null
	return st is Dictionary and st.get("kit") is Dictionary and st.kit.get("clues") is Dictionary and st.kit.clues.has(card)


## do: "e3:<part>.<fn>=arg" (a part's hook)
func _hook(arg, ctx) -> void:
	var a := str(arg)
	var dot := a.find(".")
	if dot > 0:
		var part = get(a.substr(0, dot))
		var fn := a.substr(dot + 1)
		var arg2 := ""
		var c := fn.find("=")
		if c > 0:
			arg2 = fn.substr(c + 1)
			fn = fn.substr(0, c)
		if part and part.has_method("hook_" + fn):
			part.call("hook_" + fn, arg2, ctx)


## if: "e3:<part>.<fn>=arg" (a part's question)
func _cond(arg, ctx) -> bool:
	var a := str(arg)
	var dot := a.find(".")
	if dot > 0:
		var part = get(a.substr(0, dot))
		var fn := a.substr(dot + 1)
		var arg2 := ""
		var c := fn.find("=")
		if c > 0:
			arg2 = fn.substr(c + 1)
			fn = fn.substr(0, c)
		if part and part.has_method("if_" + fn):
			return bool(part.call("if_" + fn, arg2, ctx))
	var kl = _kit_ledger()     # "e3:kept" = the kit's "var:ep3_kept"
	return kl != null and kl.test("ep3_" + a)


# ---- helpers the parts share ------------------------------------------------------------------------------------------

func P():
	return G.sys("player")


func height(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W else 0.0


func anchor(id: String) -> Vector3:
	return S.anchor(id)


## A place's facing (rad) from the chapter's places.json, else the web anchor's (flowers_beats), else 0.
func face(id: String) -> float:
	var pl = preload("res://systems/story/layer.gd")._data("places")
	if pl is Dictionary and pl.get(id) is Dictionary and pl[id].has("face"):
		return float(pl[id].face)
	return FB._face(id)


func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func done(f: String) -> bool:
	var sv = G.sys("save")
	return sv != null and sv.flag(f)


## End a flag step: the save flag, a quest refresh, a save.
func finish(f: String) -> void:
	var sv = G.sys("save")
	if sv == null or sv.flag(f):
		return
	sv.set_flag(f, true)
	if FINISH_CLUE.has(f):
		clue(FINISH_CLUE[f])
	var Q = G.sys("quests")
	if Q:
		Q.refresh()
	S.save()


func toast(k: String, icon := "", dur := 3.0, args := {}) -> void:
	var ui = G.sys("ui")
	if ui == null:
		return
	var o := {"dur": dur}
	if icon != "":
		o["icon"] = icon
	ui.toast(S.fill(G.t(k), args), o)


## The interact pill with the bound keys filled in; "" hides it.
func prompt(k: String) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.prompt(S.fill(G.t(k)) if k != "" else "")


## The current step's saved vars (quest vars, saved with the journey).
func vars() -> Dictionary:
	var v = S.vars() if S else null
	return v if v is Dictionary else {}


func npc(id: String):
	var C = G.sys("cast")
	return C.get_npc(id) if C else null


func npc_pos(id: String) -> Vector3:
	var n = npc(id)
	if n and n.anchor != null:
		return n.pos
	return anchor(id)


func once(k: String) -> bool:
	if _told.has(k):
		return false
	_told[k] = true
	return true


func sfx(id: String, at = null) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(id, {"pos": at} if at is Vector3 else {})


func fx(name_s: String, at: Vector3, o := {}) -> void:
	var F = G.sys("fx")
	if F and F.has_method("burst"):
		F.burst(name_s, at, o)


func fade(alpha: float, dur: float) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.fade(alpha, dur, Color.BLACK)


## A short beat. → false when the journey changed under it (a load, a skip): whoever waited has nothing more to do.
func wait(sec: float) -> bool:
	var ses: int = S.session
	await get_tree().create_timer(sec, false).timeout
	return ses == S.session


## A beat that takes the controls: lines (and an optional camera), then play again. Returns false when the journey changed
## under it (a load, a skip). `still`: she stands, `opens`: a scene's first words; both find the story's hour (beats.relight).
func say(id: String, o := {}) -> bool:
	var ses: int = S.session
	var was_busy: bool = S.busy
	S.busy = true
	var p = P()
	if p and o.get("still", false):
		p.set_control(false)
		if p.on_broom and p.broom:
			p.broom.speed = 0.0
			p.broom.vy = maxf(p.broom.vy, 0.0)
	if o.get("still", false) or o.get("opens", false):
		await S.beats.relight()
		if ses != S.session:
			return false
	await S.dialogue.play(id, {"npc": str(o.get("npc", "")), "cam": o.get("cam", true), "keep_cam": o.get("keep_cam", false)})
	if ses != S.session:
		return false
	if not was_busy:
		S.busy = false
	if p and o.get("still", false):
		p.set_control(true)
	return true


func step_is(ids) -> bool:
	return key in ids if ids is Array else key == str(ids)
