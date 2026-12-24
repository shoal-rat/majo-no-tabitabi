class_name CombatTricks
## What makes a band of foes more than their single blows.
##   turns   at most two strike at arm's length and two from afar at the same time (data/foe_roles.json TURNS); whoever
##           has no turn steps back and circles.
##   tricks  one move per kind that lives on the others or on the ground, never two within GAP seconds. Each is announced
##           by a shape, a sound and a light, and each has an answer she can find; a line of advice comes the second time.
##     paper   纸墙  three pages line up and stop light bolts, then rush her   fire · wind · guard at the last moment · walk round
##     blob    泥弹  a lobbed pool of mud: it drags and it conducts            step off the mark · turn it back · fire bakes it
##     wolf    长嚎  the pack quickens, the next leap comes from behind         wind or a heavy blow breaks the howl
##     moth    洒粉  a dusted ally sheds light bolts                            fire blows the dust up, with everyone near
##     wisp    借火  a fire ward of 120 on an ally                              put the light out, or water on the ward
##     golem   立盾  slabs before the weakest                                   go round; thunder, earth or a heavy blow
##     caster  牵线  a thread that takes three quarters of an ally's harm       turn a bolt back at him, hurt him, block the thread
##     raider  飞钩  pulls her six metres                                       step aside; a perfect guard pulls him off the broom
##     stag    冰栅  five spikes behind her, then the charge                    fire, a heavy blow, or his own antlers
##     snake   钻地  comes up under her                                         leave the ring; water or ice on the smoke
## Only wild foes use them: never the story's waves, spars, trials, guardians. The five named ones add a move of their
## own (named.gd). `live` holds what outlasts one attack (a wall, a thread, a fence); a foe that is busy with one has its
## id in data.part. combat.gd calls update(), soften() (what a blow loses), on_hurt() and on_element().

const PaperWall := preload("res://systems/combat/paper_wall.gd")
const Stock := preload("res://systems/combat/stock.gd")
const Own := preload("res://systems/combat/guardian_moves.gd")
const GAP := 2.2
const CLOSE: Array[String] = ["slap", "hop", "lunge", "dive", "slam", "charge", "stomp", "bite", "ring", "swoop"]
const HELP: Array[String] = ["howl", "dust", "lend", "brace", "link", "burst", "fence"]   # no blow: takes no turn
const COL := {
	"wall": Color("#ffe9b8"), "sling": Color("#e8a45a"), "howl": Color("#ffb46a"), "dust": Color("#f0b4ff"),
	"lend": Color("#ffa04a"), "brace": Color("#e2d2a8"), "link": Color("#cbb2ff"), "hook": Color("#ff8a5a"),
	"fence": Color("#8fe4ff"), "burrow": Color("#ff9a4a"),
}
const SLAB_HP := 90.0
const HOLD := 5.2                 # s behind the slabs before they are thrown
const HOOK_PULL := 6.0
const HEAPS := 18

static var C
static var roles: Dictionary = {}
static var named: Dictionary = {}
static var close_cap := 2
static var far_cap := 2
static var crowd := 4
static var _weight := 1.0
static var _press := 0.0         # 0 a lone foe, 1 a band of `crowd` and more
static var _press_at := -9.0
static var live: Array[Dictionary] = []
static var _n := 0
static var _last := -9.0


static func install(c) -> void:
	C = c
	live.clear()
	_last = -9.0
	var d = G.data("foe_roles")
	if not (d is Dictionary):
		d = {}
	roles = d.get("ROLES", {})
	named = d.get("NAMED", {})
	var t: Dictionary = d.get("TURNS", {})
	close_cap = int(t.get("close", 2))
	far_cap = int(t.get("far", 2))
	_weight = float(t.get("weight", 1.0))
	crowd = maxi(int(t.get("crowd", 4)), 2)
	_press_at = -9.0
	CombatNamed.install(c)


static func clear() -> void:
	while not live.is_empty():
		_end(live.back())
	_last = -9.0
	_press_at = -9.0


## Wild foes only: the story's waves, lessons and guardians fight as they were written.
static func fair(e: Foe) -> bool:
	return not (e.boss or e.persistent or e.wave != null or e.stardust_wolf or e.type == "thief" or C.trials.active or C.spar.active)


# ---- turns -----------------------------------------------------------------------------------------------------------

## They strike one after the other instead of all at once, so each single blow weighs more, the more of them stand round
## her: a lone foe's as much as it always did, `weight` times that in a band of `crowd`.
static func weight(e: Foe) -> float:
	return lerpf(1.0, _weight, _press) if fair(e) else 1.0


static func _count() -> void:
	_press_at = C.time + 0.25
	var n := 0
	for o: Foe in C.enemies:
		if not (o.dead or o.dormant) and fair(o):
			n += 1
	_press = clampf(float(n - 1) / float(crowd - 1), 0.0, 1.0)


## Foe.attack asks here first. A refused foe keeps its blow ready and gives way for a moment.
static func may(e: Foe, blow: String) -> bool:
	if C == null or HELP.has(blow) or not fair(e):
		return true
	var near := CLOSE.has(blow)
	if striking(near, e) < (close_cap if near else far_cap):
		return true
	e.data["waits"] = C.time + 1.1
	e.cd = minf(e.cd, 0.12)
	for k in ["cd", "big_cd" if blow == "big" else "", "swoop_cd" if blow == "swoop" else ""]:
		if e.data.has(k):
			e.data[k] = minf(float(e.data[k]), 0.12)
	return false


## How many others are striking now, close by or from afar.
static func striking(near: bool, but: Foe = null) -> int:
	var n := 0
	for o: Foe in C.enemies:
		if o == but or o.dead or o.dormant:
			continue
		if o.rush() != "" or float(o.data.get("bite", 0.0)) > 0.0 or o.hidden and o.type == "embersnake":
			n += 1 if near else 0
		elif o.atk != null and not o.atk.fired and not HELP.has(o.atk.name) and CLOSE.has(o.atk.name) == near:
			n += 1
	return n


## No turn: a foe that would stand in her face steps back and circles until there is room.
static func _wait(e: Foe, dt: float) -> bool:
	if e.fly or C.time > float(e.data.get("waits", -1.0)) or CombatTypes.dist_p(e) > 5.4:
		return false
	CombatTypes.circle(e, 6.8, CombatTypes.speed_of(e), dt, 1.0 if e.id % 2 else -1.0)
	CombatTypes.anim(e, true)
	return true


static func heads_up(e: Foe) -> void:
	if e.atk != null and not HELP.has(e.atk.name):
		threat(e, float(e.atk.windup))


## A blow that begins outside the picture is announced at the rim of the crosshair, on the side it comes from.
static func threat(e: Foe, sec: float) -> void:
	var cam: Camera3D = G.camera
	if C == null or cam == null or C.player == null or G.mode != "play" or not cam.is_inside_tree():
		return
	var at := e.center()
	if cam.is_position_in_frustum(at) or at.distance_to(C.player.pos) > 30.0:
		return
	var d: Vector3 = at - C.player.pos
	d.y = 0.0
	G.emit("combat:cue", {"kind": "threat", "color": Color("#ffb04a"), "strength": clampf(sec, 0.35, 1.4),
		"direction": d.normalized() if d.length_squared() > 1e-4 else Vector3.BACK})
	C.sfx("charge", {"pos": e.pos, "vol": 0.55, "pitch": 1.35})


# ---- choosing a trick ------------------------------------------------------------------------------------------------

## Called by types.front once a foe is free to fight. True: the trick or the waiting owns it this tick.
static func think(e: Foe, dt: float) -> bool:
	if not fair(e):
		return false
	var D := e.data
	var h := part_of(e)
	if not h.is_empty():
		return _busy(e, h, dt)
	if e.named != null and CombatNamed.think(e, dt):
		_last = C.time
		return true
	var r = roles.get(e.type)
	if r is Dictionary:
		if not D.has("trick_t"):
			D["trick_t"] = _span(r.first)
		D.trick_t -= CombatTypes.haste_dt(e, dt)
		if D.trick_t <= 0.0 and e.atk == null:
			if C.time - _last > GAP and start(e, str(r.trick)):
				_last = C.time
				D.trick_t = _span(r.every)
				return true
			D.trick_t = 0.3
	return _wait(e, dt)


static func _span(a: Array) -> float:
	return randf_range(float(a[0]), float(a[1]))


## Start trick `id` now if its conditions hold (also the tests' and the films' way in).
static func start(e: Foe, id: String) -> bool:
	var ok := false
	match id:
		"wall": ok = _wall(e)
		"sling": ok = _sling(e)
		"howl": ok = _howl(e)
		"dust": ok = _dust(e)
		"lend": ok = _lend(e)
		"brace": ok = _brace(e)
		"link": ok = _link(e)
		"hook": ok = _hook(e)
		"fence": ok = _fence(e)
		"burrow": ok = _burrow(e)
	if ok:
		_say(e, "combat.trick." + id, COL[id], 1.25)
		meet(id)
	return ok


static func _say(e: Foe, key: String, col: Color, size := 1.0) -> void:
	C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.75, e.pos.z), G.t(key), {"kind": "word", "target": e, "color": col,
		"size": size, "dur": 1.4})


## The second time she meets a trick without having answered it, one line of advice.
static func meet(id: String) -> void:
	var seen: Dictionary = C.encounters.state.seen
	var n := int(seen.get("trick_" + id, 0)) + 1
	if n <= 3:
		seen["trick_" + id] = n
	if n == 2 and G._text.has("combat.advice." + id):
		C.toast(advice(id), {"dur": 6.5, "icon": "bang"})


static func advice(id: String) -> String:
	var inp = G.sys("input")
	return G.t("combat.advice." + id, {"guard": inp.key_label("guard") if inp else "?"})


## She found the answer: say so, and never explain it again.
static func solved(id: String, at: Vector3, key := "") -> void:
	C.encounters.state.seen["trick_" + id] = 9
	C.ctext.text(at, G.t("combat.answer." + (key if key != "" else id)), {"kind": "call", "color": Color("#fff0c0"), "size": 1.2, "dur": 1.3})
	G.emit("combat:answer", {"trick": id, "how": key if key != "" else id, "pos": at})


# ---- what outlasts one attack ------------------------------------------------------------------------------------------

static func _begin(kind: String, o: Dictionary, parts: Array = []) -> Dictionary:
	_n += 1
	var h := {"id": _n, "kind": kind, "t": 0.0}
	h.merge(o, true)
	live.append(h)
	for e in parts:
		e.data["part"] = _n
	return h


static func part_of(e: Foe) -> Dictionary:
	var id := int(e.data.get("part", 0))
	if id > 0:
		for h in live:
			if h.id == id:
				return h
		e.data.erase("part")
	return {}


static func find(kind: String) -> Dictionary:
	for h in live:
		if h.kind == kind:
			return h
	return {}


static func _gone(e) -> bool:
	return e == null or e.dead or e.dormant


static func update(dt: float) -> void:
	if C.calm:                # somebody talks: the fight is over, and so is all of this
		clear()
		return
	if C.time >= _press_at:
		_count()
	for i in range(live.size() - 1, -1, -1):
		if i >= live.size():
			continue
		var h := live[i]
		h.t += dt
		var on := false
		match h.kind:
			"wall": on = _wall_step(h, dt)
			"dust": on = _dust_step(h)
			"lend": on = _lend_step(h)
			"brace": on = _brace_step(h, dt)
			"link": on = _link_step(h)
			"hook": on = _hook_step(h)
			"pull": on = _pull_step(h)
			"fence": on = _fence_step(h, dt)
			"burrow": on = _burrow_step(h)
			_: on = Own.step(h, dt) if h.kind.begins_with("pg_") else CombatNamed.step(h, dt)
		if not on:
			_end(h)


static func _end(h: Dictionary) -> void:
	live.erase(h)
	match h.kind:
		"wall":
			for e in h.band:
				e.data.erase("part")
			if is_instance_valid(h.wall):
				h.wall.queue_free()
		"dust":
			if is_instance_valid(h.coat):
				h.coat.queue_free()
			h.to.data.erase("dusted")
		"lend":
			C.fx.release(h.beam)
			h.by.data.erase("part")
			if h.own and not h.to.dead and h.to.ward != null:
				C.fx.burst("extinguish", h.to.center(), {"scale": 1.0})
				CombatWards.remove_ward(C, h.to)
		"brace":
			h.by.data.erase("part")
			h.by.data.erase("slabs")
			for mi in h.slabs:
				if is_instance_valid(mi):
					mi.queue_free()
		"link":
			C.fx.release(h.beam)
			h.by.data.erase("part")
			h.to.data.erase("linked")
		"hook":
			C.fx.release(h.beam)
		"fence":
			for s in h.spikes:
				_spike_free(s)
		"burrow":
			h.by.data.erase("part")
			h.by.hidden = false
			h.by.sink = 0.0
			for mi in h.heaps:          # the furrow lies a moment longer
				_settle(mi)
		_:
			if h.kind.begins_with("pg_"):
				Own.finish(h)
			else:
				CombatNamed.finish(h)


## What a busy foe does while its trick lasts.
static func _busy(e: Foe, h: Dictionary, dt: float) -> bool:
	var pp: Vector3 = C.player_pos()
	match h.kind:
		"wall":
			var at: Vector3 = h.wall.post(maxi(0, h.band.find(e)), h.band.size())
			CombatTypes.go_toward(e, at.x, at.z, 9.0, dt, 0.25)
			e.face(pp.x, pp.z, dt, 9.0)
			return true
		"lend":
			var to: Foe = h.to
			var a: float = C.time * 1.3 + e.id
			CombatTypes.go_toward(e, to.pos.x + cos(a) * (to.radius + 1.3), to.pos.z + sin(a) * (to.radius + 1.3), 5.5, dt, 0.3)
			e.data["dy"] = clampf(to.pos.y + to.height * 0.5 - C.land_at(e.pos.x, e.pos.z), 0.0, 8.0)
			return true
		"brace":
			_guard_walk(e, h, dt)
			return true
		"link":
			e.move = Vector3.ZERO
			e.face(h.to.pos.x, h.to.pos.z, dt, 9.0)
			CombatRogues._locomote(e)
			return true
		"burrow":
			_dig(e, h, dt)
			return true
	return CombatNamed.busy(e, h, dt)


# ---- hooks from combat.gd -----------------------------------------------------------------------------------------------

static func _breaks(info: Dictionary) -> bool:
	var el = info.get("element")
	return el == "thunder" or el == "earth" or info.get("heavy", false) or info.get("shatter", false) or info.get("reflected", false)


## How much of a blow of n points e takes: a dusted hide, a held thread, raised slabs. (combat.damage)
static func soften(e: Foe, n: float, info: Dictionary) -> float:
	var D := e.data
	if D.has("dusted") and CombatPacing.is_charm(C, info) and not info.get("reflected", false):
		_shrug(e, "combat.slip", COL.dust)
		return 0.0
	var k := CombatNamed.soften(e, info) if e.named != null else 1.0
	if k <= 0.0:
		return 0.0
	if D.has("linked"):
		k *= 0.25
		if not info.get("dot", false):
			_shrug(e, "", COL.link)
	if D.has("slabs") and not info.get("dot", false):
		var h := part_of(e)
		var d: Vector3 = C._push_dir(e, info, info.get("source"))
		if h.get("kind") == "brace" and h.up > 0.5 and -d.dot(Vector3(sin(e.yaw), 0, cos(e.yaw))) > 0.52:
			h.hp -= n * (3.0 if _breaks(info) else 0.5)
			h.shake = 1.0
			if h.hp <= 0.0:
				_shatter_slabs(h)
				return k
			_shrug(e, "", COL.brace)
			C.sfx("hit_stone", {"pos": e.pos, "vol": 0.7})
			k *= 0.1
	return k


static func _shrug(e: Foe, key: String, col: Color) -> void:
	if C.time - float(e.data.get("_shrug_t", -9.0)) < 0.5:
		return
	e.data["_shrug_t"] = C.time
	C.fx.burst("spark", e.center(), {"scale": 0.8, "color": col})
	if key != "":
		_say(e, key, col, 0.85)


static func on_hurt(e: Foe, n: float, info: Dictionary) -> void:
	if e.data.has("dusted") and info.get("element") == "fire":
		_flare(e)
	if e.dead:
		return
	if e.atk != null and e.atk.name == "howl" and not e.atk.fired \
			and (info.get("element") == "wind" or info.get("heavy", false) or info.get("reflected", false) or n >= 30.0):
		e.stun(1.5)
		CombatRogues.opening(e, 2.4)
		solved("howl", e.head_pos(1.5))
	if e.named != null:
		CombatNamed.on_hurt(e, info)
	var h := part_of(e)
	if h.get("kind") == "link" and not info.get("dot", false):
		h.hurt += n
		if info.get("reflected", false) or h.hurt >= e.max_hp * 0.16:
			_cut(h)


## Does a spell that just landed reach a thing of radius r at `at`? A gust is a cone from her hand.
static func reaches(ev: Dictionary, at: Vector3, r: float) -> bool:
	var to: Vector3 = at - ev.pos
	var d := to.length()
	if d > float(ev.get("radius", 1.0)) + r:
		return false
	var info = ev.get("info")
	if info is Dictionary and info.get("dir") is Vector3 and info.has("half_angle") and d > r:
		var dir: Vector3 = info.dir
		return to.angle_to(dir) < float(info.half_angle) + atan2(r, d)
	return true


static func on_element(ev: Dictionary) -> void:
	if ev.get("team") != "player" or not (ev.get("pos") is Vector3):
		return
	var el := str(ev.get("element"))
	if el == "fire":
		_bake(ev)
	for i in range(live.size() - 1, -1, -1):
		if i >= live.size():
			continue
		var h := live[i]
		match h.kind:
			"wall":
				if (el == "fire" or el == "wind") and not h.wall.ended():
					for k in 3:
						var at: Vector3 = h.wall.to_global(Vector3((k - 1) * h.wall.half * 0.72, 1.4, 0))
						if reaches(ev, at, 1.5):
							_break_wall(h, el, ev.pos)
							break
			"dust":
				if el == "fire" and reaches(ev, h.to.center(), h.to.radius):
					_flare(h.to)
			"fence":
				_fence_hit(h, ev, el)
			"burrow":
				if (el == "water" or el == "ice") and h.stage == "run" and reaches(ev, h.by.pos, 2.4):
					_flush_out(h)
			_:
				if h.kind.begins_with("pg_"):
					Own.on_element(ev, h, el)
				else:
					CombatNamed.on_element(ev, h, el)


# ---- 纸墙 a wall of pages --------------------------------------------------------------------------------------------------

static func _wall(e: Foe) -> bool:
	var band: Array[Foe] = []
	var friends := 0
	for o: Foe in C.enemies:
		if _gone(o) or not o.aggro or o.pos.distance_squared_to(e.pos) > 220.0:
			continue
		if o.type != "paper":
			friends += 1
		elif o.atk == null and o.stun_t <= 0.0 and not o.data.has("part"):
			band.append(o)
	var d := CombatTypes.dist_p(e)
	if band.size() < (2 if friends > 0 else 3) or d < 3.0 or d > 18.0:
		return false
	var pp: Vector3 = C.player_pos()
	var mid := Vector3.ZERO
	for o in band:
		mid += o.pos / band.size()
	var away := CombatAttacks.flat_dir(pp, mid)
	var at := pp + away * clampf(Vector2(mid.x - pp.x, mid.z - pp.z).length(), 5.0, 8.5)
	at.y = C.ground_at(at.x, at.z, mid.y + 1.5)
	var w := PaperWall.new()
	w.setup(band.size(), FoeBody._page_texture())
	C.world.add_child(w)
	w.global_transform = Transform3D(Basis(Vector3.UP, atan2(-away.x, -away.z)), at)
	w.drape(C.land_at)
	var side: Vector3 = w.global_basis.x
	band.sort_custom(func(a, b): return a.pos.dot(side) < b.pos.dot(side))
	_begin("wall", {"band": band, "wall": w, "stage": "up", "hit": false, "land_t": 0.0}, band)
	C.sfx("paper", {"pos": at, "vol": 1.0, "pitch": 0.8})
	C.sfx("feathers", {"pos": at, "vol": 0.7})
	return true


static func _wall_step(h: Dictionary, dt: float) -> bool:
	var w: Node3D = h.wall
	var band: Array = h.band
	for i in range(band.size() - 1, -1, -1):
		var o: Foe = band[i]
		if _gone(o) or o.stun_t > 0.0 or not o.aggro:
			band.remove_at(i)
			o.data.erase("part")
	if not w.ended() and band.size() < 2:
		w.finish("fold")
	var lean := 0.0
	if not w.ended():
		var pp: Vector3 = C.player_pos()
		if h.t < 5.4:
			# it turns after her, slower than she can run round it
			var want := atan2(pp.x - w.global_position.x, pp.z - w.global_position.z)
			w.rotation.y += clampf(angle_difference(w.rotation.y, want), -0.45 * dt, 0.45 * dt)
			h.land_t += dt
			if h.land_t > 0.6:
				h.land_t = 0.0
				w.drape(C.land_at)
		elif h.t < 6.2:
			if h.stage != "lean":
				h.stage = "lean"
				C.sfx("paper", {"pos": w.global_position, "vol": 1.0, "pitch": 0.65})
				C.sfx("whoosh", {"pos": w.global_position, "vol": 0.6, "pitch": 0.7})
				CombatAttacks.warn_at(C, w.to_global(Vector3(0, 0, 4.5)), w.half * 0.8, 0.8, COL.wall)
			lean = clampf((h.t - 5.4) / 0.6, 0.0, 1.0)
		else:
			lean = 1.0
			if h.stage != "rush":
				h.stage = "rush"
				w.speed = w.PACE
				C.sfx("gust", {"pos": w.global_position, "vol": 0.8, "pitch": 1.2})
			if not w.ended():              # downhill and uphill it keeps to the ground
				var o := w.global_position
				w.global_position.y = move_toward(o.y, C.ground_at(o.x, o.z, o.y + 1.5), 9.0 * dt)
				h.land_t += dt
				if h.land_t > 0.1:
					h.land_t = 0.0
					w.drape(C.land_at)
			var her: Vector3 = w.to_local(pp)
			if not h.hit and absf(her.z) < 0.7 and absf(her.x) < w.half + 0.2 and her.y > -1.0 and her.y < w.TALL and not band.is_empty():
				h.hit = true
				var age: float = C.guard_age()
				var got := CombatAttacks.hurt_player(C, band[0], 9.0, {"knock": 5.0, "element": "wind", "from": pp - w.global_basis.z})
				if got <= 0.0 and age < CombatPacing.PERFECT_GUARD:
					_break_wall(h, "guard", pp)
				elif got > 0.0:
					C.fx.burst("pages", pp + Vector3.UP, {"scale": 0.9})
			if her.z < -2.6 or h.t > 8.2:      # past her
				w.finish("fold")
		_stop_bolts(w)
	return not w.step(dt, lean)


## Her bolts against the leaves: light glances off, fire and wind end the wall, the rest goes through.
static func _stop_bolts(w: Node3D) -> void:
	var S = G.sys("spells")
	if S == null or S.get("proj") == null:
		return
	var list: Array = S.proj.list
	for i in range(list.size() - 1, -1, -1):
		var p = list[i]
		if not p.alive or p.team != "player" or p.owner is Foe:
			continue
		var at: Vector3 = w.meets(p.prev, p.pos + p.vel * 0.017)
		if not at.is_finite():
			continue
		if p.spell == "charm" or p.el == "sun":
			C.fx.burst("spark", at, {"color": COL.wall, "scale": 0.8})
			C.fx.accents.hit(at, -p.vel, 0.6, COL.wall, 0.2)
			if C.time - float(w.get_meta("rap", -9.0)) > 0.16:
				w.set_meta("rap", C.time)
				C.sfx("paper", {"pos": at, "vol": 0.7, "pitch": 1.5})
			S.proj.release(p, "wall")
		elif p.el == "fire" or p.el == "wind":
			for h in live:
				if h.kind == "wall" and h.wall == w:
					_break_wall(h, p.el, at)
					return


static func _break_wall(h: Dictionary, how: String, at: Vector3) -> void:
	var w: Node3D = h.wall
	if w.ended():
		return
	var pp: Vector3 = C.player_pos()
	var band: Array = h.band.duplicate()
	w.finish("fire" if how == "fire" else "wind", at, -1.0 if w.to_local(pp).z > 0.0 else 1.0)
	var top := w.to_global(Vector3(0, 2.6, 0))
	solved("wall", top, {"fire": "wall", "wind": "wall_wind"}.get(how, "wall_guard"))
	C.sfx("ignite" if how == "fire" else "gust", {"pos": top, "vol": 1.0})
	C.hitstop(0.05)
	if how == "fire":
		C.fx.flash(top, Color("#ff8a3a"), 6.0, 0.5, 14.0)
	for o: Foe in band:
		if o.dead:
			continue
		CombatRogues.opening(o, 2.0)
		o.stun(1.1)
		if how == "fire":
			C.add_status(o, "burning", 2.4)
			C.damage(o, 16.0, {"element": "fire", "source": C.player, "kind": "field", "silent_text": false})
		else:
			o.vel += CombatAttacks.flat_dir(pp, o.pos) * 8.0


# ---- 泥弹 a pool of mud ---------------------------------------------------------------------------------------------------

static func _sling(e: Foe) -> bool:
	var d := CombatTypes.dist_p(e)
	if e.type != "blob" or not e.grounded or float(e.data.get("baked_t", 0.0)) > 0.0 or d < 5.0 or d > 18.0 or C.player.on_broom:
		return false
	var P = C.player
	var lead := Vector3(P.vel.x, 0, P.vel.z).limit_length(6.0) * 0.45
	var at := Vector3(P.pos.x + lead.x, 0, P.pos.z + lead.z)
	at.y = C.ground_at(at.x, at.z, P.pos.y + 1.5)
	e.attack("sling", 1.0, 0.55, func(en, _a): _lob(en, at), {
		"tell": func(en):
			C.fx.accents.tells.disc(C, en, at, 2.4, Color("#e2a04a"))
			C.fx.burst("damp", en.center(), {"scale": 0.9})
			C.sfx("slime", {"pos": en.pos, "pitch": 0.6, "vol": 0.9}),
		"during": func(en, a, ddt):
			if not a.fired:
				en.face(at.x, at.z, ddt, 8.0)})
	return e.atk != null


static func _lob(e: Foe, at: Vector3) -> void:
	var from := e.head_pos(1.1)
	var flat := Vector2(at.x - from.x, at.z - from.z)
	var T := clampf(flat.length() / 15.0, 0.62, 1.1)
	var g := 17.0
	var v := Vector3(flat.x / T, (at.y - from.y) / T + 0.5 * g * T, flat.y / T)
	var by: WeakRef = weakref(e)
	C._shots.bolt(CombatTypes.ctx(e), from, v.normalized(), {"el": "earth", "speed": v.length(), "gravity": g, "size": 0.5,
		"damage": 10.0, "power": 0.8, "splash": 1.9, "life": 3.0, "color": Color("#b98a55"), "body": Stock.mudball(), "skin": Stock.mud_mat(),
		"data": {"on_impact": func(p, hit): _mud(p, hit, by.get_ref())}})
	C.sfx("slime", {"pos": from, "pitch": 1.3})
	C.sfx("throw", {"pos": from, "vol": 0.7})


static func _mud(p: Dictionary, at: Vector3, by) -> void:
	var E = G.sys("elements")
	var team := str(p.team)
	if E and E.has_method("add_field"):
		var f = E.add_field("mud", Vector3(at.x, C.ground_at(at.x, at.z, at.y + 1.0), at.z), 2.4, {"life": 8.0, "team": team, "source": by})
		if f is Dictionary:
			f["thrown"] = true
	C.fx.burst("splash", at, {"scale": 1.3, "color": Color("#a37a4e")})
	C.fx.burst("dust", at, {"scale": 0.8, "color": Color("#7d5a3a")})
	C.sfx("slime", {"pos": at, "pitch": 0.8, "vol": 1.0})
	if p.reflected:
		solved("sling", at + Vector3.UP * 1.6)


## Fire on a thrown pool bakes it to dust.
static func _bake(ev: Dictionary) -> void:
	var E = G.sys("elements")
	if E == null or E.get("fields") == null:
		return
	for f in E.fields.list.duplicate():
		if f.kind == "mud" and f.get("thrown", false) and not f.dead and Vector2(f.x - ev.pos.x, f.z - ev.pos.z).length() < f.r + float(ev.get("radius", 1.0)):
			E.remove_field(f)
			C.fx.burst("steam", Vector3(f.x, f.y + 0.4, f.z), {"scale": 1.4})
			C.sfx("steam_sizzle", {"pos": Vector3(f.x, f.y, f.z), "vol": 0.8})
			solved("sling", Vector3(f.x, f.y + 1.5, f.z), "sling_bake")


# ---- 长嚎 the howl --------------------------------------------------------------------------------------------------------

static func _howl(e: Foe) -> bool:
	var pack: Array[Foe] = []
	for o: Foe in C.enemies:
		if not _gone(o) and o.type == "wolf" and o.aggro and CombatBeasts._pack_of(o) == CombatBeasts._pack_of(e):
			pack.append(o)
	var d := CombatTypes.dist_p(e)
	if pack.size() < 2 or d < 4.5 or d > 24.0 or e.fear_t > 0.0:
		return false
	var beat := {"n": 0}
	e.attack("howl", 1.2, 0.5, func(en, _a):
		for o in pack:
			if o.dead:
				continue
			o.data["quick"] = C.time + 7.5
			o.cd = minf(o.cd, 0.7)
			C.fx.burst("charge_done", o.head_pos(0.9), {"color": COL.howl, "scale": 0.7})
			if o != en:
				C.after(0.25 + randf() * 0.4, func(): C.sfx("howl", {"pos": o.pos, "vol": 0.5, "pitch": 1.15 + randf() * 0.1}), o), {
		"tell": func(en):
			C.sfx("howl", {"pos": en.pos, "vol": 1.0}),
		"during": func(en, a, ddt):
			en.face(C.player.pos.x, C.player.pos.z, ddt, 3.0)
			if not a.fired and a.t > beat.n * 0.28:
				beat.n += 1
				C.fx.ring(en.head_pos(0.95), 2.4 + beat.n * 1.3, 0.7, COL.howl, 0.13)
				C.fx.ring(en.pos + Vector3.UP * 0.15, 3.0 + beat.n * 1.6, 0.8, COL.howl, 0.08)})
	return e.atk != null


## A wolf that heard the howl runs quicker and takes the way round her back.
static func quick(e: Foe) -> bool:
	return C.time < float(e.data.get("quick", -1.0))


# ---- 洒粉 dust from the wings -------------------------------------------------------------------------------------------------

static func _dust(e: Foe) -> bool:
	var to: Foe = null
	for o: Foe in C.enemies:
		if o == e or _gone(o) or not o.aggro or o.hidden or o.data.has("dusted") or o.pos.distance_squared_to(e.pos) > 256.0 or o.type == "wisp":
			continue
		if to == null or (o.type != "moth") and (to.type == "moth" or o.hp > to.hp):
			to = o
	if to == null:
		return false
	var beat := {"n": 0}
	e.attack("dust", 0.9, 0.35, func(en, _a):
		if _gone(to):
			return
		to.data["dusted"] = true
		var coat := MeshInstance3D.new()
		coat.mesh = Stock.scales()
		coat.material_override = Stock.scales_mat()
		coat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var r: float = to.radius * 1.15
		coat.scale = Vector3(r, to.height, r * (1.7 if to.type in ["wolf", "froststag"] else 1.0))
		to.node.add_child(coat)
		MvDrawParam.put(coat, "on", 0.0)
		coat.create_tween().tween_method(func(v: float): MvDrawParam.put(coat, "on", v), 0.0, 1.0, 0.4)
		_begin("dust", {"to": to, "coat": coat})
		C.fx.burst("sparkle_hang", to.center(), {"color": COL.dust, "scale": 1.3})
		C.sfx("sparkle", {"pos": to.pos, "vol": 0.8, "pitch": 0.8})
		_say(to, "combat.dusted", COL.dust, 0.9), {
		"lock": false,
		"tell": func(en):
			C.fx.accents.tells.disc(C, en, to.pos, to.radius + 0.7, COL.dust)
			C.sfx("wing_flap", {"pos": en.pos, "pitch": 0.8}),
		"during": func(en, a, ddt):
			if a.fired or _gone(to):
				en.move = Vector3.ZERO
				return
			CombatTypes.go_toward(en, to.pos.x, to.pos.z, 11.0, ddt, 0.8)
			if a.t > beat.n * 0.11:
				beat.n += 1
				C.fx.burst("moon_motes", en.center().lerp(to.center(), fmod(beat.n * 0.37, 1.0)), {"color": COL.dust, "scale": 0.45})})
	return e.atk != null


static func _dust_step(h: Dictionary) -> bool:
	return not _gone(h.to) and h.t <= 5.0


static func _flare(e: Foe) -> void:
	var h := {}
	for x in live:
		if x.kind == "dust" and x.to == e:
			h = x
	e.data.erase("dusted")
	if h.is_empty():
		return
	_end(h)
	var at := e.center()
	C.fx.burst("explosion", at, {"color": Color("#ff9ad8"), "scale": 0.9})
	C.fx.ring(e.pos, 3.4, 0.4, COL.dust)
	C.fx.flash(at, Color("#ffb0e8"), 7.0, 0.25, 12.0)
	C.sfx("explosion_small", {"pos": at})
	C.fx.shake(0.2, 0.25)
	solved("dust", at + Vector3.UP * 1.6)
	for o: Foe in C.within(e.pos, 3.4):
		C.damage(o, 34.0, {"element": "fire", "heavy": true, "source": C.player, "kind": "field", "dir": CombatAttacks.flat_dir(e.pos, o.pos)})


# ---- 借火 a lent ward ------------------------------------------------------------------------------------------------------

static func _lend(e: Foe) -> bool:
	var to: Foe = null
	for o: Foe in C.enemies:
		if o == e or _gone(o) or not o.aggro or o.hidden or o.type == "wisp" or o.type == "paper" or o.pos.distance_squared_to(e.pos) > 200.0:
			continue
		if o.ward != null and (o.ward.el != "fire" or o.ward.hp > o.ward.max * 0.4):
			continue
		if to == null or o.hp > to.hp:
			to = o
	if to == null:
		return false
	e.attack("lend", 1.0, 0.1, func(en, _a):
		if _gone(to) or en.dead:
			return
		var own: bool = to.ward == null
		if own:
			CombatWards.add_ward(C, to, "fire", 120.0, {"regen": 999.0})
		else:
			to.ward.hp = minf(to.ward.max, to.ward.hp + 120.0)
			to.ward.down_t = 0.0
			to.ward.fill = 0.01
		_begin("lend", {"by": en, "to": to, "own": own, "beam": C.fx.beam(en.center(), to.center(), 0.035, COL.lend)}, [en])
		C.fx.burst("ignite", to.center(), {"scale": 1.1})
		C.sfx("ignite", {"pos": to.pos}), {
		"lock": false,
		"tell": func(en):
			C.fx.accents.tells.disc(C, en, to.pos, to.radius + 0.8, COL.lend)
			C.fx.burst("charge_done", en.center(), {"color": COL.lend, "scale": 0.9})
			C.sfx("charge", {"pos": en.pos, "vol": 0.6, "pitch": 1.4}),
		"during": func(en, _a, ddt):
			if not _gone(to):
				CombatTypes.go_toward(en, to.pos.x, to.pos.z, 5.0, ddt, 2.2)})
	return e.atk != null


static func _lend_step(h: Dictionary) -> bool:
	var by: Foe = h.by
	var to: Foe = h.to
	if _gone(by) or _gone(to) or by.stun_t > 0.0 or to.ward == null or to.ward.hp <= 0.0:
		if not _gone(to) and to.ward != null and to.ward.hp > 0.0 and (by.dead or by.stun_t > 0.0) and C.mine(by.hit_by):
			solved("lend", to.head_pos(1.5))
			CombatRogues.opening(to, 2.0)
		return false
	C.fx.set_beam(h.beam, by.center(), to.center(), 0.03 + 0.012 * sin(h.t * 9.0))
	return true


# ---- 立盾 slabs before the weakest --------------------------------------------------------------------------------------------

static func _brace(e: Foe) -> bool:
	var d := CombatTypes.dist_p(e)
	if e.fly or d < 4.5 or d > 24.0:
		return false
	e.attack("brace", 0.9, 0.05, func(en, _a): _raise(en), {
		"tell": func(en):
			C.fx.accents.tells.sector(C, en, en.yaw, 2.9, 0.96, COL.brace)
			C.sfx("rumble", {"pos": en.pos, "vol": 0.8})
			C.fx.burst("dust_ring", en.pos, {"scale": 0.8}),
		"during": func(en, a, ddt):
			if not a.fired:
				en.face(C.player.pos.x, C.player.pos.z, ddt, 4.0)})
	return e.atk != null


static func _raise(e: Foe) -> void:
	var slabs: Array[MeshInstance3D] = []
	for i in 5:
		var mi := MeshInstance3D.new()
		mi.mesh = Stock.slab(i + e.id)
		mi.material_override = Stock.slab_mat()
		e.node.add_child(mi)
		slabs.append(mi)
	e.data["slabs"] = true
	var h := _begin("brace", {"by": e, "slabs": slabs, "hp": SLAB_HP, "up": 0.0, "shake": 0.0, "ward": null, "look_t": 0.0, "loose": false}, [e])
	_set_slabs(h)
	C.fx.burst("shatter_rock", e.head_pos(0.2), {"scale": 1.0})
	C.sfx("rock_crumble", {"pos": e.pos})
	C.sfx("quake", {"pos": e.pos, "vol": 0.6})


static func _set_slabs(h: Dictionary) -> void:
	var by: Foe = h.by
	for i: int in h.slabs.size():
		var mi: MeshInstance3D = h.slabs[i]
		var a := (i - 2) * 0.46
		var r: float = by.radius + 1.05
		var k := clampf(h.up * 1.7 - 0.16 * absf(i - 2), 0.0, 1.0)
		var jolt: float = h.shake * 0.05 * sin(h.t * 70.0 + i)
		mi.position = Vector3(sin(a) * r, -2.6 * (1.0 - k) + 0.04 * sin(h.t * 2.0 + i), cos(a) * r + jolt)
		mi.rotation = Vector3(-0.10 + 0.05 * sin(i * 2.0), a, 0.05 * sin(i * 3.0))


static func _brace_step(h: Dictionary, dt: float) -> bool:
	var by: Foe = h.by
	if _gone(by) or by.stun_t > 0.0 or not by.aggro:
		return false
	h.up = minf(1.0, h.up + dt * 2.4)
	h.shake = maxf(0.0, h.shake - dt * 5.0)
	if h.t > HOLD:
		# not broken in time: they rattle, and then they come flying
		if not h.loose:
			h.loose = true
			C.fx.burst("charge_done", by.head_pos(1.0), {"color": COL.brace, "scale": 1.2})
			C.sfx("rumble", {"pos": by.pos})
			threat(by, 1.3)
		h.shake = 1.0
		if h.t > HOLD + 0.8:
			C._shots.rock_barrage(CombatTypes.ctx(by), C.player, {"n": 5, "rise": 0.55, "speed": 21.0, "damage": 10.0, "ring": by.radius + 1.05,
				"things": range(5).map(func(i): return Stock.slab_piece(i + by.id)), "skin": Stock.slab_mat()})
			by.play("attack", {"once": true, "speed": 0.8})
			by.cd = maxf(by.cd, 3.4)
			return false
	_set_slabs(h)
	return true


## Between her and the weakest; alone it walks on behind its slabs.
static func _guard_walk(e: Foe, h: Dictionary, dt: float) -> void:
	h.look_t -= dt
	if h.look_t <= 0.0:
		h.look_t = 0.5
		h.ward = null
		for o: Foe in C.enemies:
			if o != e and not _gone(o) and o.aggro and o.pos.distance_squared_to(e.pos) < 324.0 and (h.ward == null or o.hp < h.ward.hp):
				h.ward = o
	var pp: Vector3 = C.player_pos()
	var o = h.ward
	if o != null and not o.dead:
		var dir := CombatAttacks.flat_dir(o.pos, pp)
		CombatTypes.go_toward(e, o.pos.x + dir.x * 2.8, o.pos.z + dir.z * 2.8, 4.2, dt, 0.5)
	else:
		CombatTypes.go_toward(e, pp.x, pp.z, 2.3, dt, 4.2)
	CombatTypes.anim(e, e.move.length_squared() > 0.2)
	e.face(pp.x, pp.z, dt, 5.0)


static func _shatter_slabs(h: Dictionary) -> void:
	var by: Foe = h.by
	_end(h)
	var at := by.head_pos(0.7)
	C.fx.burst("shatter_rock", at, {"scale": 1.8})
	C.fx.accents.hit(at, by.pos - C.player_pos(), 1.9, Color("#ffc878"), 0.5)
	C.sfx("shatter_rock", {"pos": at})
	C.hitstop(0.06)
	C.fx.shake(0.25, 0.3)
	solved("brace", by.head_pos(1.35))
	by.stun(1.6)
	CombatRogues.opening(by, 2.6)


# ---- 牵线 a thread ------------------------------------------------------------------------------------------------------------

static func _link(e: Foe) -> bool:
	if e.data.get("mounted", false) or e.data.get("guard") != null:
		return false
	var to: Foe = null
	for o: Foe in C.enemies:
		if o == e or _gone(o) or not o.aggro or o.hidden or o.data.has("linked") or o.data.has("part") or o.pos.distance_squared_to(e.pos) > 225.0:
			continue
		if (to == null or o.hp > to.hp) and C.clear_segment(e.center(), o.center()):
			to = o
	if to == null:
		return false
	e.attack("link", 0.8, 0.05, func(en, _a):
		if _gone(to):
			return
		to.data["linked"] = true
		_begin("link", {"by": en, "to": to, "hurt": 0.0, "blind": 0.0, "see_t": 0.0, "next": 0.0,
			"beam": C.fx.beam(CombatRogues.hand(en), to.center(), 0.07, COL.link)}, [en])
		C.sfx("bell_small", {"pos": en.pos, "pitch": 0.8}), {
		"tell": func(en):
			CombatRogues._gesture(en, "cast_raise")
			CombatRogues._tell_at(en, str(en.data.get("el", "sun")), 0.8)
			C.fx.accents.tells.disc(C, en, to.pos, to.radius + 0.7, COL.link),
		"during": func(en, _a, ddt): en.face(to.pos.x, to.pos.z, ddt, 9.0)})
	return e.atk != null


static func _link_step(h: Dictionary) -> bool:
	var by: Foe = h.by
	var to: Foe = h.to
	if _gone(by) or by.stun_t > 0.0:
		if not _gone(to):
			solved("link", to.head_pos(1.5))
			CombatRogues.opening(to, 1.8)
		return false
	if _gone(to) or h.t > 8.0 or not by.aggro:
		return false
	var a := CombatRogues.hand(by)
	var b := to.center()
	h.see_t -= 1.0
	if h.see_t <= 0.0:
		h.see_t = 8.0        # ticks between two looks
		h.blind = h.blind + 1.0 if not C.clear_segment(a, b) else 0.0
		if h.blind >= 3.0:
			_cut(h)
			return false
	C.fx.set_beam(h.beam, a, b, 0.075 + 0.02 * sin(h.t * 11.0))
	if h.t > h.next:
		h.next = h.t + 0.22
		C.fx.burst("spark", a.lerp(b, fmod(h.t * 0.83, 1.0)), {"color": COL.link, "scale": 0.85})
		CombatRogues._anim(by, "cast_channel", {"layer": "upper"})
	return true


static func _cut(h: Dictionary) -> void:
	if not live.has(h):
		return
	var by: Foe = h.by
	var to: Foe = h.to
	var mid := (by.center() + to.center()) * 0.5
	_end(h)
	C.fx.burst("clash", mid, {"color": COL.link, "scale": 1.2})
	C.sfx("glass", {"pos": mid, "vol": 0.8})
	solved("link", by.head_pos(1.6))
	by.stun(1.2)
	CombatRogues.opening(by, 2.4)


# ---- 飞钩 the grapnel -----------------------------------------------------------------------------------------------------------

static func _hook(e: Foe) -> bool:
	var P = C.player
	var d := CombatTypes.dist_p(e)
	if e.data.get("down", 0) == 1 or d < 8.5 or d > 25.0 or not C.clear_segment(CombatRogues.hand(e), P.pos + Vector3.UP):
		return false
	var aim := {"at": P.pos + Vector3.UP}
	e.attack("hook", 0.9, 0.7, func(en, _a): _throw(en, aim.at), {
		"tell": func(en):
			_begin("hook", {"by": en, "beam": C.fx.beam(CombatRogues.hand(en), aim.at, 0.02, COL.hook), "aim": aim, "p": null})
			CombatRogues._gesture(en, "cast_raise")
			C.sfx("charge", {"pos": en.pos, "vol": 0.7, "pitch": 0.8}),
		"during": func(en, a, ddt):
			en.face(P.pos.x, P.pos.z, ddt, 10.0)
			if a.t < a.windup - 0.24:       # the last quarter second he no longer follows her
				aim.at = P.pos + Vector3(P.vel.x, 0, P.vel.z).limit_length(9.0) * 0.12 + Vector3.UP})
	return e.atk != null


static func _throw(e: Foe, at: Vector3) -> void:
	var from := CombatRogues.hand(e)
	var by: WeakRef = weakref(e)
	var p: Dictionary = C._shots.bolt(CombatRogues._ctx(e), from, (at - from).normalized(), {"el": "earth", "speed": 34.0, "size": 0.56,
		"radius": 0.55, "damage": 6.0, "power": 1.0, "splash": 0.2, "life": 0.85, "color": COL.hook, "body": Stock.grapnel(), "aimed": true,
		"skin": G.sys("world").details.material() if G.sys("world") and G.sys("world").get("details") else null,
		"data": {"on_impact": func(q, _at): _hooked(q, by.get_ref())}})
	CombatRogues._gesture(e, "cast_throw")
	C.sfx("throw", {"pos": from})
	C.sfx("whoosh", {"pos": from, "pitch": 1.4, "vol": 0.7})
	for h in live:
		if h.kind == "hook" and h.by == e:
			h.p = p


static func _hook_step(h: Dictionary) -> bool:
	var by: Foe = h.by
	if _gone(by):
		return false
	if h.p == null:
		if by.atk == null or by.atk.name != "hook" or by.atk.fired:
			return false
		var hot: float = clampf(by.atk.t / by.atk.windup, 0.0, 1.0)
		C.fx.set_beam(h.beam, CombatRogues.hand(by), h.aim.at, 0.022 + 0.055 * hot * hot)
		return true
	if not h.p.alive:
		return h.t < 0.0
	C.fx.set_beam(h.beam, CombatRogues.hand(by), h.p.pos, 0.045)
	return true


static func _hooked(p: Dictionary, by) -> void:
	if by == null or by.dead:
		return
	if p.reflected:
		# her guard caught it at the last moment: the rope still runs to his own hand
		solved("hook", by.head_pos(1.6))
		CombatRogues.knock_off(by)
		by.vel += CombatAttacks.flat_dir(by.pos, C.player_pos()) * 9.0
		return
	if not p.get("struck", false):
		return
	var P = C.player
	_begin("pull", {"by": by, "left": HOOK_PULL, "beam": null})
	C.sfx("cloth_rustle", {"pos": P.pos})
	C.fx.accents.hit(P.pos + Vector3.UP, by.pos - P.pos, 1.0, COL.hook, 0.35)


## Six metres towards him in less than half a second; a wall or the ground stops it like any step of hers.
static func _pull_step(h: Dictionary) -> bool:
	var P = C.player
	if _gone(h.by) or P == null or P.dead or h.t > 0.46 or P.iframes > 0.0:
		return false
	var d := CombatAttacks.flat_dir(P.pos, h.by.pos)
	if CombatTypes.dist_p(h.by) < 3.2:
		return false
	P.vel.x = d.x * h.left / 0.46
	P.vel.z = d.z * h.left / 0.46
	return true


# ---- 冰栅 the fence --------------------------------------------------------------------------------------------------------------

static func _fence(e: Foe) -> bool:
	var P = C.player
	var d := CombatTypes.dist_p(e)
	if d < 6.0 or d > 20.0 or P.on_broom:
		return false
	var behind := CombatAttacks.flat_dir(e.pos, P.pos)
	var a0 := atan2(behind.x, behind.z)
	var spots: Array[Vector3] = []
	var W = G.sys("world")
	for i in 5:
		var a := a0 + (i - 2) * 0.56
		var at := Vector3(P.pos.x + sin(a) * 5.4, 0, P.pos.z + cos(a) * 5.4)
		at.y = C.ground_at(at.x, at.z, P.pos.y + 2.0)
		if absf(at.y - P.pos.y) < 2.4 and not C.is_water(at.x, at.z) and (W == null or not W.has_method("fit") or W.fit(at, 0.4, 1.8)):
			spots.append(at)
	if spots.size() < 3:
		return false
	e.attack("fence", 1.0, 0.35, func(en, _a):
		_grow(en, spots)
		en.data["charge_next"] = true
		en.cd = 0.55, {
		"tell": func(en):
			for at in spots:
				C.fx.accents.tells.disc(C, en, at, 0.95, COL.fence)
			en.play("attack", {"once": true, "speed": 0.65})
			C.sfx("crystal", {"pos": en.pos, "pitch": 0.7})
			C.sfx("freeze", {"pos": spots[spots.size() / 2], "vol": 0.7}),
		"during": func(en, _a, ddt): en.face(P.pos.x, P.pos.z, ddt, 6.0)})
	return e.atk != null


static func _grow(e: Foe, spots: Array[Vector3]) -> void:
	var spikes := []
	for i in spots.size():
		var at := spots[i]
		spikes.append(_spike(at, i + e.id, 1.0))
		C.fx.burst("shatter_ice", at + Vector3.UP * 0.3, {"scale": 0.6})
		if C.player_alive() and Vector2(C.player.pos.x - at.x, C.player.pos.z - at.z).length() < 1.1 and absf(C.player.pos.y - at.y) < 1.6:
			CombatAttacks.hurt_player(C, e, 11.0, {"knock": 5.0, "element": "ice", "from": at})
	_begin("fence", {"spikes": spikes, "by": e})
	C.sfx("ice_shatter", {"pos": spots[0]})
	C.fx.shake(0.12, 0.2)


## One spike of ice that grows out of the ground, k times as tall as a tall one.
static func _spike(at: Vector3, n: int, k: float) -> Dictionary:
	var root := StaticBody3D.new()
	root.collision_layer = 1
	root.collision_mask = 0
	root.name = "frost_spike"
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42 * k
	cyl.height = 2.4 * k
	cs.shape = cyl
	cs.position.y = 1.2 * k
	root.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Stock.spike(n)
	mi.material_override = Stock.spike_mat()
	mi.rotation.y = n * 1.9
	mi.scale = Vector3.ONE * k
	root.add_child(mi)
	C.world.add_child(root)
	root.global_position = at
	MvDrawParam.put(mi, "rise", 0.0)
	return {"node": root, "mi": mi, "at": at, "melt": -1.0, "rise": 0.0, "t": 0.0}


static func _fence_step(h: Dictionary, dt: float) -> bool:
	_spikes_step(h, dt, 8.0)
	return not h.spikes.is_empty()


## They shoot up, stand for `stay` seconds and melt.
static func _spikes_step(h: Dictionary, dt: float, stay: float) -> void:
	for i in range(h.spikes.size() - 1, -1, -1):
		var s: Dictionary = h.spikes[i]
		if not is_instance_valid(s.node):
			h.spikes.remove_at(i)
			continue
		s.t += dt
		if s.rise < 1.0:
			s.rise = minf(1.0, s.rise + dt * 6.5)
			MvDrawParam.put(s.mi, "rise", s.rise)
		if s.t > stay and s.melt < 0.0:
			s.melt = 0.0
		if s.melt >= 0.0:
			s.melt += dt / 0.8
			MvDrawParam.put(s.mi, "melt", minf(1.0, s.melt))
			if s.melt > 0.5 and s.node.collision_layer != 0:
				s.node.collision_layer = 0
			if s.melt >= 1.0:
				_spike_free(s)
				h.spikes.remove_at(i)


static func _spike_free(s: Dictionary) -> void:
	if is_instance_valid(s.node):
		s.node.queue_free()


static func _fence_hit(h: Dictionary, ev: Dictionary, el: String) -> void:
	var info = ev.get("info")
	var big: bool = info is Dictionary and (info.get("heavy", false) or str(info.get("kind", "")) == "big") or float(ev.get("power", 1.0)) >= 1.6
	for i in range(h.spikes.size() - 1, -1, -1):
		var s: Dictionary = h.spikes[i]
		if s.melt >= 0.0 or not reaches(ev, s.at + Vector3.UP, 0.9):
			continue
		if el == "fire":
			s.melt = 0.0
			C.fx.burst("steam", s.at + Vector3.UP, {"scale": 0.9})
			C.sfx("melt", {"pos": s.at, "vol": 0.7})
			solved("fence", s.at + Vector3.UP * 2.4)
		elif el == "earth" or el == "thunder" or big:
			_smash(h, s)
			solved("fence", s.at + Vector3.UP * 2.4, "fence_smash")


static func _smash(h: Dictionary, s: Dictionary) -> void:
	C.fx.burst("shatter_ice", s.at + Vector3.UP, {"scale": 1.4})
	C.sfx("ice_shatter", {"pos": s.at})
	_spike_free(s)
	h.spikes.erase(s)


## A stag that ran into its own fence (Foe.step, def.on_crash).
static func crashed(e: Foe) -> void:
	for h in live:
		if h.kind != "fence" and h.kind != "pg_ice":
			continue
		for s in h.spikes.duplicate():
			if Vector2(s.at.x - e.pos.x, s.at.z - e.pos.z).length() < e.radius + 1.5:
				_smash(h, s)
				e.stun(1.5)
				CombatRogues.opening(e, 2.6)
				solved("fence", e.head_pos(1.4), "fence_crash")
				return


# ---- 钻地 under the ground ---------------------------------------------------------------------------------------------------------

static func _burrow(e: Foe) -> bool:
	var P = C.player
	var d := CombatTypes.dist_p(e)
	if d < 4.0 or d > 22.0 or P.on_broom or C.is_water(e.pos.x, e.pos.z) or absf(P.pos.y - e.pos.y) > 3.0:
		return false
	e.attack("dig", 0.5, 0.0, func(en, _a):
		en.hidden = true
		_begin("burrow", {"by": en, "stage": "run", "next": 0.0, "at": en.pos, "due": 0.0, "mark": null, "heaps": [], "last": en.pos}, [en])
		C.fx.burst("debris", en.pos, {"scale": 1.0})
		C.sfx("rock_crumble", {"pos": en.pos}), {
		"tell": func(en):
			en.play("leap", {"once": true, "speed": 1.2})
			C.fx.burst("smoke", en.pos, {"scale": 1.0})
			C.sfx("steam", {"pos": en.pos, "pitch": 0.8}),
		"during": func(en, a, _ddt): en.sink = en.height * 1.15 * smoothstep(0.15, 0.5, a.t),
		"cancel": func(en): en.sink = 0.0})
	return e.atk != null


static func _dig(e: Foe, h: Dictionary, dt: float) -> void:
	e.iframes = 0.1
	e.sink = e.height * 1.15
	var pp: Vector3 = C.player_pos()
	if e.pos.distance_squared_to(h.last) > 0.30:
		_heave(e, h)
	if h.stage == "run":
		CombatTypes.go_toward(e, pp.x, pp.z, 8.5, dt, 0.2)
		if h.t > h.next:
			h.next = h.t + 0.13
			C.fx.burst("smoke", e.pos + Vector3.UP * 0.1, {"scale": 0.55})
			C.fx.burst("embers", e.pos + Vector3.UP * 0.1, {"scale": 0.5})
			C.fx.burst("dust", e.pos, {"scale": 0.5, "color": Color("#6a4a35")})
			C.sfx("rumble", {"pos": e.pos, "vol": 0.35, "pitch": 1.5})
		if h.t > 0.5 and (CombatTypes.dist_p(e) < 1.3 or h.t > 2.4):
			h.stage = "mark"
			h.due = h.t + 0.68
			h.at = pp if CombatTypes.dist_p(e) < 2.6 else e.pos
			h.mark = CombatAttacks.warn_at(C, h.at, 2.2, 0.68, Color("#ff6a2a"))
			C.sfx("rumble", {"pos": h.at, "vol": 1.0})
	else:
		CombatTypes.go_toward(e, h.at.x, h.at.z, 9.0, dt, 0.1)


## The earth it throws up on its way: a furrow of clods that settles behind it.
static func _heave(e: Foe, h: Dictionary) -> void:
	h.last = e.pos
	var mi: MeshInstance3D
	if h.heaps.size() < HEAPS:
		mi = MeshInstance3D.new()
		mi.mesh = Stock.clods(h.heaps.size() % 3)
		mi.material_override = Stock.clod_mat()
		C.world.add_child(mi)
	else:
		mi = h.heaps.pop_front()
	h.heaps.append(mi)
	mi.global_position = Vector3(e.pos.x, C.land_at(e.pos.x, e.pos.z) - 0.04, e.pos.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3.ONE * (0.85 + 0.35 * randf())


static func _burrow_step(h: Dictionary) -> bool:
	var e: Foe = h.by
	for i: int in h.heaps.size():
		var heap: MeshInstance3D = h.heaps[i]
		heap.position.y -= 0.0022 * (h.heaps.size() - i) / HEAPS
	if e.dead or e.dormant or not e.aggro:
		C.fx.kill(h.mark)
		return false
	if h.stage != "mark" or h.t < h.due:
		return h.t < 5.0
	e.pos.x = h.at.x
	e.pos.z = h.at.z
	_surface(e, h)
	e.vel.y = 5.0
	CombatAttacks.shockwave(C, e, h.at, 2.4, 15.0, {"burst": "hit_fire", "color": Color("#ff8a3a"), "element": "fire", "power": 0.7, "knock": 7.0,
		"jumpable": false, "shake": 0.3})
	C.fx.burst("debris", h.at, {"scale": 1.4})
	C.sfx("explosion_small", {"pos": h.at})
	CombatRogues.opening(e, 1.4)      # half out of the ground: her moment, if she stepped aside
	return false


static func _settle(mi: Node3D) -> void:
	if not is_instance_valid(mi):
		return
	var tw := mi.create_tween()
	tw.tween_interval(1.6 + randf())
	tw.tween_property(mi, "position:y", mi.position.y - 0.6, 1.2).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


static func _surface(e: Foe, h: Dictionary) -> void:
	h.stage = "out"
	e.hidden = false
	e.sink = 0.0
	e.iframes = 0.0
	e.cd = 1.5
	e.play("leap", {"once": true, "speed": 1.5, "restart": true})


static func _flush_out(h: Dictionary) -> void:
	var e: Foe = h.by
	_surface(e, h)
	_end(h)
	e.vel.y = 6.0
	C.fx.burst("steam", e.center(), {"scale": 1.8})
	C.sfx("steam_sizzle", {"pos": e.pos})
	solved("burrow", e.head_pos(1.4))
	e.stun(2.0)
	CombatRogues.opening(e, 3.0)
