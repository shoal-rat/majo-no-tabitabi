extends Node
## knots — ten cords for the handle of her broom. Each of them changes how one thing is done, none of them makes anything
## merely bigger. docs/systems/knots.md; the numbers are in rules.gd, the shapes in cords.gd, who gives what in data/knots.json.
##
##   on(id) -> bool         it hangs on the broom now (a cached table: ask as often as you like)
##   has(id) · owned() · loops() · tied() -> Array
##   tie(id) · untie(id)    only the page at a fire or at Toby's counter asks for it (ui/screens/knots.gd): await open()
##   give(id) · source(key) · next()        a knot comes to her; next(): the next one she lacks, "" when she has all
##   stitch() -> bool       craft: {thread} on a light foe ties it to its neighbour
## What works now shows as a small sign beside her crest: sign_id, sign_k (how much of its time is left), crest.gd draws it.
## State: state.knots {own: {id: 1}, on: [ids], from: {source: 1}}, all optional.
## Events: knots:got {id, tied}, knots:changed {}, knots:work {id}.

const Cords := preload("res://systems/knots/cords.gd")
const Rules := preload("res://systems/knots/rules.gd")
const Charms := preload("res://systems/knots/charms.gd")
const Reeds := preload("res://systems/knots/reeds.gd")
const Card := preload("res://ui/screens/knot_card.gd")
const Page := preload("res://ui/screens/knots.gd")
const LENDS := ["fire", "water", "ice", "wind", "thunder", "earth"]
const U := Vector3.UP

var data: Dictionary = {}
var ids: Array = []
var sign_id := ""
var sign_k := 1.0
var time := 0.0

var _on := {}
var _sign_t := 0.0
var _skim := Rules.Skim.new()
var _still := Rules.Still.new()
var _echo := Rules.Echo.new()
var _gust := 0.0               # s the free gust still waits
var _drop := 0.0               # s she still comes down for the slam
var _ice := 0.0                # s since the last floe of the path
var _ice_had := 0.0            # mana at the last step on it
var _again := {}               # the mixture that will sound once more {t, pos, els, mult}
var _tie := {}                 # the two foes on one thread {a, b, t}
var _tie_rest := 0.0
var _sharing := false
var _night := false
var _thread: MeshInstance3D
var _cards: Array = []
var _slow := 0.0
var charms: Charms
var reeds: Reeds

var P:
	get: return G.sys("player")
var S:
	get: return G.sys("spells")


func setup() -> void:
	data = G.data("knots", {})
	ids = data.get("knots", {}).keys()
	charms = Charms.new(self)
	reeds = Reeds.new()
	G.on("region:done", func(e): source("region:" + str(e.id)))
	G.on("combat:elite", func(e): source("named:" + str(e.id)))
	G.on("byway:done", func(e): source("byway:" + str(e.id)))
	G.on("element:discovered", func(e): source("combos:%d" % int(e.total)))
	G.on("enemy:read", _on_read)
	G.on("spell:cast", _on_cast)
	G.on("spell:gesture", _on_gesture)
	G.on("spell:clash", _on_clash)
	G.on("element:combo", _on_combo)
	G.on("enemy:hit", _on_hit)
	G.on("player:dismount", _on_dismount)
	G.on("player:land", _on_land)
	G.on("player:damaged", func(_e): _show_herself())


func start(_loaded = null) -> void:
	shut()
	_cards.clear()
	_untie_foes()
	_skim = Rules.Skim.new()
	_still = Rules.Still.new()
	_echo = Rules.Echo.new()
	_gust = 0.0
	_drop = 0.0
	_again = {}
	sign_id = ""
	_catch_up()
	_refresh()
	var shop = G.sys("collect")
	if shop:
		shop.add_stock("pedlar", {"key": "knot", "knot": true, "n": 1})


func kstate() -> Dictionary:
	var sv = G.sys("save")
	if sv == null or not (sv.state is Dictionary):
		return {}
	if not (sv.state.get("knots") is Dictionary):
		sv.state["knots"] = {}
	var st: Dictionary = sv.state.knots
	for k in ["own", "from"]:
		if not (st.get(k) is Dictionary):
			st[k] = {}
	if not (st.get("on") is Array):
		st["on"] = []
	return st


# ---- what she has ------------------------------------------------------------------------------------------------------

func on(id: String) -> bool:
	return _on.has(id)


func has(id: String) -> bool:
	return kstate().get("own", {}).has(id)


func owned() -> int:
	return kstate().get("own", {}).size()


func tied() -> Array:
	return kstate().get("on", [])


## Loops on the handle: one when she has her name, one when the second story is over, one for two pages of guardians.
func loops() -> int:
	var sv = G.sys("save")
	if sv == null:
		return 0
	var w = sv.state.get("wilds")
	return Rules.loops(data.get("slots", []), sv.flags(), (w.get("pages", {}) if w is Dictionary else {}).size())


func tint(id: String) -> Color:
	return Color(str(data.knots[id].tint)) if data.get("knots", {}).has(id) else Color.WHITE


func tie(id: String) -> bool:
	var st := kstate()
	if not has(id) or st.on.has(id) or st.on.size() >= loops():
		return false
	st.on.append(id)
	_refresh()
	return true


func untie(id: String) -> bool:
	var st := kstate()
	if not st.get("on", []).has(id):
		return false
	st.on.erase(id)
	_refresh()
	return true


func _refresh() -> void:
	var st := kstate()
	if st.is_empty():
		return
	st.on = st.on.filter(func(id): return st.own.has(id) and ids.has(id)).slice(0, loops())
	_on.clear()
	for id in st.on:
		_on[id] = true
	var C = G.sys("combat")
	if P:
		P.recalc_gifts()
		P.broom.thrift = 1.0
	if S:
		S.charm_k = 1.0
		S.free_gust = S.free_gust and on("return_wind")
		if not on("borrowed_flame"):
			S.lent_n = 0
	if C and not on("heron"):
		C.veiled = false
		_still.hidden = false
		reeds.sink()
	charms.dress(st.on)
	G.emit("knots:changed", {})


## Changing them: a page over the fire. Awaitable.
func open() -> void:
	await Page.open(G.sys("ui"), self)


## The page away at once, if it is open.
func shut() -> void:
	Page.shut()


# ---- where they come from ----------------------------------------------------------------------------------------------

func next() -> String:
	return Rules.gift(data.get("knots", {}), kstate().get("own", {}), "")


## What was done before there were knots, or before this save knew of them, counts: she finds them in her satchel.
func _catch_up() -> void:
	var st := kstate()
	if st.is_empty():
		return
	var found := 0
	for id: String in ids:
		for key: String in data.knots[id].get("from", []):
			if not st.from.has(key) and _was_done(key):
				st.from[key] = 1
				var got := Rules.gift(data.knots, st.own, key)
				if got != "":
					st.own[got] = 1
					found += 1
	if found > 0:
		var ui = G.sys("ui")
		if ui:
			ui.toast(G.t("knots.found", {"n": found}), {"dur": 4.2})


func _was_done(key: String) -> bool:
	var sv = G.sys("save")
	var what := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	var st: Dictionary = sv.state
	match what:
		"region":
			var r = st.get("regions", {}).get(id) if st.get("regions") is Dictionary else null
			return r is Dictionary and bool(r.get("done", false))
		"named":
			var c = st.get("combat")
			return c is Dictionary and c.get("elites") is Dictionary and c.elites.has(id)
		"byway":
			var B = G.sys("byways")
			return B != null and str(B.rec(id).get("s", "")) == "done"
		"combos":
			var n = st.get("elementNotes")
			return n is Dictionary and n.size() >= int(id)
	return false


func source(key: String) -> void:
	var st := kstate()
	if st.is_empty() or st.from.has(key) or not Rules.is_source(data.knots, key):
		return
	st.from[key] = 1
	give(Rules.gift(data.knots, st.own, key))


func give(id: String) -> bool:
	if id == "" or has(id) or not ids.has(id):
		return false
	kstate().own[id] = 1
	var at_once := tie(id)               # with a loop free she ties it on where she stands
	_cards.append([id, at_once])
	G.emit("knots:got", {"id": id, "tied": at_once})
	return true


## Toby has one she lacks, another one every day, as soon as there is a loop to hang it in.
func for_sale(day: int) -> String:
	if loops() == 0:
		return ""
	var own: Dictionary = kstate().get("own", {})
	var left := ids.filter(func(id): return not own.has(id))
	return left[posmod(day, left.size())] if not left.is_empty() else ""


func price() -> int:
	return int(data.get("price", 90))


## A talk, a rest or a scene has the lower third of the picture.
func _scene() -> bool:
	var ui = G.sys("ui")
	var stage = ui.scr("stage") if ui else null
	return G.mode == "talk" or G.mode == "cutscene" or (stage != null and stage.letterboxed)


func _quiet() -> bool:
	var ui = G.sys("ui")
	var C = G.sys("combat")
	var B = G.sys("byways")
	return ui != null and ui.modals.is_empty() and G.mode == "play" and not _scene() and not (C and C.in_combat) and (B == null or B.can_talk()) \
		and not ui.scr("coach").speaks()


## The card of a new one is up.
func showing() -> bool:
	return Card.is_up()


# ---- what they do ------------------------------------------------------------------------------------------------------

## A knot works: its sign beside the crest, its own sound, and the cord on the broom gives a jerk.
func work(id: String, sound := "", o := {}, k := 1.0, sec := 1.8) -> void:
	sign_id = id
	sign_k = k
	_sign_t = sec
	charms.tug(id)
	var au = G.sys("audio")
	if sound != "" and au:
		au.sfx(sound, o)
	G.emit("knots:work", {"id": id})


## The sign stays while the knot is at work, without another sound.
func _keep(id: String, k: float) -> void:
	if sign_id == id or _sign_t <= 0.0:
		sign_id = id
		sign_k = k
		_sign_t = 0.25


func _process(dt: float) -> void:
	if dt <= 0.0:
		return
	time += dt
	if _sign_t > 0.0:
		_sign_t -= dt
		if _sign_t <= 0.0:
			sign_id = ""
	if Card.is_up() and _scene():
		var again := Card.aside()
		if not again.is_empty():
			_cards.push_front(again)
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.5
		if not _cards.is_empty() and not Card.is_up() and _quiet():
			var c: Array = _cards.pop_front()
			Card.show(G.sys("ui"), self, c[0], c[1])
	reeds.update(dt)
	if _on.is_empty():
		return
	var p = P
	if p == null or p.dead or G.mode != "play":
		return
	if _on.has("skimmer"):
		_skimming(dt, p)
	if _on.has("heron"):
		_stand(dt, p)
	if _on.has("empty_purse"):
		_purse(p)
	if _on.has("thin_ice"):
		_path(dt, p)
	if _on.has("long_night"):
		_dusk(p)
	if _gust > 0.0:
		_gust -= dt
		_keep("return_wind", _gust / Rules.GUST_KEEP)
		if _gust <= 0.0 and S:
			S.free_gust = false
	if S and S.lent_n > 0:
		_keep("borrowed_flame", float(S.lent_n) / Rules.CHARMS)
	if _drop > 0.0:
		_drop -= dt
		if p.state == "air" and not p.on_broom:
			p.vel.y = clampf(p.vel.y, -23.0, -Rules.DROP_FALL)
		elif p.state != "ground":
			_drop = 0.0
	if not _again.is_empty():
		_again.t -= dt
		if _again.t <= 0.0:
			_sound_again()
	if not _tie.is_empty():
		_pull(dt)
	charms.update(dt, p)


func _fx():
	return G.sys("fx")


# return wind: a blow read in time leaves her the next gust for nothing
func _on_read(ev) -> void:
	if not on("return_wind") or ev.get("parry", false) or S == null or not S.knows("wind"):
		return
	S.free_gust = true
	_gust = Rules.GUST_KEEP
	work("return_wind", "wind_chime", {"vol": 0.5, "pitch": 1.15})
	var f = _fx()
	if f:
		f.burst("leaves", P.pos + U * 0.7, {"scale": 0.7})
		f.ring(P.pos + U * 0.08, {"color": tint("return_wind"), "radius": 1.9, "dur": 0.5})


func _on_cast(ev) -> void:
	if not (ev.get("caster") is String and ev.caster == "player"):
		return
	_show_herself()
	if _gust > 0.0 and ev.get("spell") == "wind" and S and not S.free_gust:
		_gust = 0.0
		work("return_wind", "gust", {"vol": 0.5, "pitch": 1.2})
		var f = _fx()
		if f:
			f.burst("leaves", ev.pos, {"scale": 1.1, "dir": ev.dir})


func _on_gesture(ev) -> void:
	if ev.get("phase") in ["draw", "windup"]:
		_show_herself()


# heron: who stands still long enough is not there. It ends with a spell, a blow, or a few steps
func _stand(dt: float, p) -> void:
	var C = G.sys("combat")
	if C == null:
		return
	var was: bool = _still.hidden
	var free: bool = p.state == "ground" and not p.guarding and p.control and not C.spar.active and C.trial == null
	C.veiled = _still.step(dt, p.speed < 0.25, free)
	if C.veiled and not was:
		work("heron", "cloth_rustle", {"vol": 0.5, "pitch": 0.8})
		reeds.grow(p.pos)
	elif was and not C.veiled:
		reeds.sink()
	if C.veiled:
		_keep("heron", 1.0 - _still.walk / Rules.AFTER)


func _show_herself() -> void:
	if not _on.has("heron"):
		return
	_still.t = 0.0
	if _still.hidden:
		_still.hidden = false
		reeds.sink()
	var C = G.sys("combat")
	if C:
		C.veiled = false


# borrowed flame: a bolt sent back leaves its element on her next three charms
func _on_clash(ev) -> void:
	if not on("borrowed_flame") or ev.get("result") != "reflect" or S == null or not (ev.get("b") in LENDS):
		return
	var who = ev.get("defender")
	if not (who is String and who == "player") and not is_same(who, P):
		return
	S.lent = ev.b
	S.lent_n = Rules.CHARMS
	work("borrowed_flame", "ignite", {"vol": 0.4, "pitch": 1.3})


# skimmer: low over water or grass for three seconds, then a boost at half price
func _skimming(dt: float, p) -> void:
	var b = p.broom
	var was: float = _skim.left
	b.thrift = _skim.step(dt, p.on_broom and b.skim > 0.42, p.on_broom and b.boosting)
	if _skim.left > 0.0 and was <= 0.0:
		work("skimmer", "chime", {"vol": 0.45, "pitch": 1.2})
		var f = _fx()
		if f:
			f.ring(p.pos + U * 0.1, {"color": tint("skimmer"), "radius": 2.6, "dur": 0.6})
	elif _skim.left > 0.0:
		_keep("skimmer", _skim.left / Rules.CHEAP)
	elif _skim.low > 0.8:
		_keep("skimmer", _skim.low / Rules.LOW)


# landing goose: off the broom at speed and close to the ground, feet first
func _on_dismount(ev) -> void:
	if not on("goose") or ev.get("reason") != "manual":
		return
	var p = P
	var v := Vector2(p.vel.x, p.vel.z).length() / 0.55       # (the broom keeps 45 % of it)
	var hit: Dictionary = p.ray(p.pos + U * 0.1, p.pos - U * Rules.DROP_H.y)
	if v < Rules.DROP_SPEED or hit.is_empty() or p.pos.y - hit.position.y < Rules.DROP_H.x or p.world_is_water(p.pos.x, p.pos.z):
		return
	if not p.spend_mana(Rules.DROP_MANA):
		return
	_drop = 2.2
	work("goose", "whoosh", {"vol": 0.7, "pitch": 0.8})
	var f = _fx()
	if f:
		f.burst("feathers", p.pos + U * 0.8, {"scale": 0.8})


func _on_land(_ev) -> void:
	if _drop <= 0.0:
		return
	_drop = 0.0
	var at: Vector3 = P.pos
	var E = G.sys("elements")
	if E:
		# (no_heave: the ground would rise a metre under her feet, and she would fall through it)
		E.apply("earth", at, Rules.DROP_R, 0.9, {"source": P, "team": "player", "damage": Rules.DROP_DMG, "kind": "slam", "heavy": true, "no_heave": true})
		E.push(at, Rules.DROP_R + 1.0, 8.0, 0.7, "player")
	var f = _fx()
	if f:
		f.burst("land", at + U * 0.15, {"scale": 1.7})
		f.burst("feathers", at + U * 0.5, {"scale": 1.2})
		f.ring(at + U * 0.06, {"color": tint("goose"), "radius": Rules.DROP_R, "dur": 0.45})
		f.shake(0.3, 0.3)
	work("goose", "quake", {"pos": at, "vol": 0.55, "pitch": 1.3})


# thin ice: the water under her next step freezes, and thaws behind her
func _path(dt: float, p) -> void:
	_ice += dt
	if p.state != "ground" or p.on_broom or p.speed < 0.4 or p.mana < Rules.ICE_FLOOR:
		return
	var way := Vector3(p.vel.x, 0.0, p.vel.z)
	if way.length_squared() < 0.16:
		return
	way = way.normalized()
	var E = G.sys("elements")
	var a: Vector3 = p.pos + way * Rules.ICE_AHEAD
	var here: Dictionary = E.floes.at(p.pos.x, p.pos.z)
	if not here.is_empty() and here.has("path"):
		var back: float = p.mana - _ice_had
		p.mana = maxf(0.0, (_ice_had if back > 0.0 and back < 0.5 else p.mana) - Rules.ICE_MANA * dt)      # nothing comes back out here but what she drinks
		_ice_had = p.mana
		_keep("thin_ice", p.mana / p.max_mana)
	else:
		_ice_had = p.mana
	if _ice < 0.12 or not p.world_is_water(a.x, a.z) or not E.floes.reach(a.x, a.z).is_empty():
		return
	var c := a + way * (Rules.ICE_R * 0.62)
	var f = E.floes.freeze(c.x, c.z, Rules.ICE_R, Rules.ICE_LIFE, true)
	if f == null:
		f = E.floes.freeze(a.x, a.z, Rules.ICE_R, Rules.ICE_LIFE, true)
	if f != null:
		_ice = 0.0
		f["path"] = true
		if here.is_empty() or not here.has("path"):
			work("thin_ice")
		var au = G.sys("audio")
		if au:
			au.sfx("step_ice", {"pos": c, "vol": 0.8, "pitch": 0.8})


# long night: dusk says that it holds
func _dusk(p) -> void:
	var sky = G.sys("sky")
	var night: bool = sky != null and float(sky.weather.get("night", 0.0)) > 0.5
	if night and not _night and p.state in ["ground", "broom"]:
		work("long_night", "chime", {"vol": 0.4, "pitch": 0.6}, 1.0, 2.6)
	_night = night


# empty purse: with almost nothing left the charms come twice as fast
func _purse(p) -> void:
	var s = S
	if s == null:
		return
	if s.charm_k == 1.0 and p.mana < Rules.PURSE.x:
		s.charm_k = 0.5
		work("empty_purse", "coin", {"vol": 0.6, "pitch": 0.8})
	elif s.charm_k < 1.0:
		if p.mana > Rules.PURSE.y:
			s.charm_k = 1.0
		else:
			_keep("empty_purse", p.mana / Rules.PURSE.y)


# echo: a second, different mixture soon after the first sounds once more
func _on_combo(ev) -> void:
	if not on("echo") or ev.get("team") != "player" or ev.get("quiet", false) or not (ev.get("pos") is Vector3):
		return
	if _echo.heard(str(ev.id), time):
		_again = {"t": Rules.ECHO_AFTER, "pos": ev.pos, "els": ev.els, "mult": float(ev.get("mult", 1.0))}


func _sound_again() -> void:
	var a := _again
	_again = {}
	var el := str(a.els[-1])
	var E = G.sys("elements")
	if E:
		E.blast(a.pos, 3.6, {"element": el, "team": "player", "source": P, "damage": 26.0 * Rules.ECHO_K, "power": Rules.ECHO_K, "mult": maxf(1.0, a.mult)})
	var f = _fx()
	if f:
		f.flourish("cross", a.pos + U * 0.5, U, 1.3, 0.8, str(a.els[0]), el)
		f.ring(a.pos + U * 0.1, {"color": tint("echo"), "radius": 3.6, "dur": 0.7})
	work("echo", "bell_small", {"pos": a.pos, "vol": 0.6, "pitch": 0.7})


# stitch: the star thread runs from one light foe to the next, and what the one feels the other feels too
func stitch() -> bool:
	var s = S
	if not on("stitch") or not _tie.is_empty() or time < _tie_rest or s == null:
		return false
	var a = s.aim.target
	var C = G.sys("combat")
	if not (a is Foe) or not s.arts.liftable(a) or a.pos.distance_to(P.pos) > Rules.TIE_REACH:
		return false
	var b = null
	for e: Foe in C.enemies:
		if e != a and s.arts.liftable(e) and e.pos.distance_to(a.pos) < Rules.TIE_SPAN and (b == null or e.pos.distance_to(a.pos) < b.pos.distance_to(a.pos)):
			b = e
	if b == null:
		return false
	if not P.spend_mana(Rules.TIE_MANA):
		return false
	_tie = {"a": a, "b": b, "t": Rules.TIE_SEC}
	a.stun(0.5)
	b.stun(0.5)
	P.play_action("cast_throw", {"face_aim": true})
	if _thread == null:
		var craft = G.sys("craft")
		_thread = craft.thread_mesh()
		G.world_root.add_child(_thread)
	_thread.visible = true
	work("stitch", "bell_small", {"pos": a.pos, "vol": 0.6, "pitch": 1.7})
	var f = _fx()
	if f:
		for e in [a, b]:
			f.burst("pickup", e.center(), {"color": tint("stitch"), "scale": 0.6})
	return true


func _pull(dt: float) -> void:
	_tie.t -= dt
	var a = _tie.a
	var b = _tie.b
	if _tie.t <= 0.0 or not is_instance_valid(a) or not is_instance_valid(b) or a.dead or b.dead:
		_untie_foes()
		return
	var from: Vector3 = a.center()
	var to: Vector3 = b.center()
	var d := to - from
	var l := d.length()
	if l > 0.05:
		var y := d / l
		if l > Rules.TIE_ROPE:
			var pull := minf(26.0, (l - Rules.TIE_ROPE) * 16.0) * dt
			a.vel += Vector3(y.x, 0.0, y.z) * pull
			b.vel -= Vector3(y.x, 0.0, y.z) * pull
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		_thread.global_transform = Transform3D(Basis(x, y * l, x.cross(y)), (from + to) * 0.5)
		var m: ShaderMaterial = _thread.material_override
		m.set_shader_parameter("len", l)
		m.set_shader_parameter("phase", fmod(time, 50.0))
	_keep("stitch", _tie.t / Rules.TIE_SEC)


func _untie_foes() -> void:
	if not _tie.is_empty():
		_tie = {}
		_tie_rest = time + Rules.TIE_REST
	if _thread:
		_thread.visible = false


func _on_hit(ev) -> void:
	if _tie.is_empty() or _sharing or ev.get("dot", false):
		return
	var other = _tie.b if is_same(ev.enemy, _tie.a) else (_tie.a if is_same(ev.enemy, _tie.b) else null)
	if other == null or not is_instance_valid(other) or other.dead:
		return
	_sharing = true
	G.sys("combat").damage(other, float(ev.amount) * Rules.TIE_SHARE, {"element": ev.get("element"), "source": P, "kind": "thread", "silent_hit": true})
	_sharing = false
