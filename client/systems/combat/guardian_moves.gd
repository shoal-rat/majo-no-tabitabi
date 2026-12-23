extends RefCounted
## One move of its own for each page guardian, beside the beam and the volley (guardians.gd asks tick() while it is free to
## act). What lasts is kept in CombatTricks.live like the tricks of the wild foes; its kind is the site's id:
##   pg_wind     拨弦   five strings of wind, plucked one after another           stand between two; a guard in time sends the note back
##   pg_thunder  引雷   a crackling ring trails her, then the bolt falls into it   lead it to his own feet
##   pg_fire     烛阵   five candles burn down and go up in pillars                put one out and stand there; all five out leave it dazed
##   pg_earth    起碑   four steles come up under her steps and stay               keep moving; they stop its beam, thunder or stone breaks them
##   pg_water    藏莲   it sinks, three leaves lie on the grass, one breathes      strike that one
##   pg_ice      冰脊   three ridges of ice run at her                             stand between two; fire stops one, its own charge breaks on them

const Stock := preload("res://systems/combat/stock.gd")
const Hearth := preload("res://systems/fx/hearth.gd")
const FIRST := 9.0
const EVERY: Array[float] = [14.0, 18.0]
const COL := {"pg_wind": Color("#b6f5d0"), "pg_thunder": Color("#c79bff"), "pg_fire": Color("#ff9a3a"), "pg_earth": Color("#e0bb80"),
	"pg_water": Color("#6fd0ff"), "pg_ice": Color("#aee9ff")}
const STRINGS := 5
const PLUCK := 0.34
const LANE := 17.0
const FUSE := 5.2
const PILLAR_R := 4.6
const LEAF_SEC := 3.8


## Guardians.update, while its guardian can act. True: it is busy with its own move, nothing else now.
static func tick(s: Dictionary, e: Foe, dt: float) -> bool:
	var h := CombatTricks.find(s.id)
	if not h.is_empty():
		s.moves.volley_t = maxf(s.moves.volley_t, 3.0)
		return h.by == e and e.hidden
	var m: Dictionary = s.moves
	if not m.has("own_t"):
		m["own_t"] = FIRST
	m.own_t -= dt
	if m.own_t > 0.0 or e.atk != null or CombatTricks.C.calm:
		return false
	m.own_t = randf_range(EVERY[0], EVERY[1]) if start(s, e) else 1.0
	return false


static func start(s: Dictionary, e: Foe) -> bool:
	var ok := false
	match str(s.id):
		"pg_wind": ok = _harp(e)
		"pg_thunder": ok = _rod(e)
		"pg_fire": ok = _candles(s, e)
		"pg_earth": ok = _steles(e)
		"pg_water": ok = _leaves(s, e)
		"pg_ice": ok = _ridges(e)
	if ok:
		CombatTricks._say(e, "combat.trick." + s.id, COL[s.id], 1.2)
		CombatTricks.meet(s.id)
	return ok


# ---- kept things (CombatTricks.update, _end, on_element) ----------------------------------------------------------------

static func step(h: Dictionary, dt: float) -> bool:
	var e: Foe = h.by
	if e.dead or e.dormant or not CombatTricks.C.player_alive():
		return false
	match h.kind:
		"pg_wind": return e.atk != null and e.atk.name == "own"
		"pg_thunder": return _rod_step(h, dt)
		"pg_fire": return _candle_step(h)
		"pg_earth": return _stele_step(h, dt)
		"pg_water": return _leaf_step(h, dt)
		"pg_ice": return _ridge_step(h, dt)
	return false


static func finish(h: Dictionary) -> void:
	var C = CombatTricks.C
	match h.kind:
		"pg_wind":
			for b in h.strings:
				C.fx.release(b)
		"pg_thunder":
			C.fx.kill(h.mark)
		"pg_fire":
			for q in h.candles:
				_snuff(q)
				CombatTricks._settle(q.node)
		"pg_earth":
			for q in h.stones:
				CombatTricks._settle(q.node)
			for m in h.marks:
				C.fx.kill(m.mark)
		"pg_water":
			for q in h.leaves:
				if q.em != null:
					q.em.stop()
				if is_instance_valid(q.node):
					q.node.queue_free()
			C.fx.kill(h.mark)
			if not h.by.dead:
				_up(h.by)
		"pg_ice":
			for q in h.spikes:
				CombatTricks._spike_free(q)


static func on_element(ev: Dictionary, h: Dictionary, el: String) -> void:
	match h.kind:
		"pg_fire":
			if el in ["water", "ice", "wind"]:
				for q in h.candles:
					if not q.out and CombatTricks.reaches(ev, q.at + Vector3.UP * 1.2, 1.1):
						_put_out(h, q)
		"pg_earth":
			if CombatTricks._breaks(ev.get("info", {}).merged({"element": el})):
				for q in h.stones.duplicate():
					if CombatTricks.reaches(ev, q.at + Vector3.UP, 1.1):
						_break(h, q)
		"pg_water":
			for q in h.leaves.duplicate():
				if CombatTricks.reaches(ev, q.at + Vector3.UP * 0.3, 1.5):
					_strike_leaf(h, q)
					return
		"pg_ice":
			if el == "fire":
				_melt_ridge(h, ev)


static func _dazed(e: Foe, id: String, sec: float, at := Vector3.INF) -> void:
	CombatTricks.solved(id, at if at.is_finite() else e.head_pos(1.4))
	e.stun(sec)
	CombatRogues.opening(e, sec + 1.4)


# ---- 拨弦 strings ----------------------------------------------------------------------------------------------------------

static func _harp(e: Foe) -> bool:
	var C = CombatTricks.C
	var P = C.player
	var d := CombatTypes.dist_p(e)
	if d < 3.0 or d > 20.0:
		return false
	var to := CombatAttacks.flat_dir(e.pos, P.pos)
	var dirs: Array[Vector3] = []
	for i in STRINGS:
		dirs.append(to.rotated(Vector3.UP, (i - (STRINGS - 1) * 0.5) * 0.31))
	var from := Vector3(e.pos.x, C.ground_at(e.pos.x, e.pos.z, e.pos.y + 1.0) + 1.0, e.pos.z)
	var h := CombatTricks._begin("pg_wind", {"by": e, "from": from, "dirs": dirs, "strings": [], "n": 0, "back": randf() < 0.5})
	e.attack("own", 1.3, PLUCK * STRINGS + 0.5, func(_en, _a): pass, {
		"tell": func(en):
			for v in dirs:
				C.fx.accents.tells.route(C, en, v, LANE, 0.8, COL.pg_wind)
				h.strings.append(C.fx.beam(from, _far(from, v), 0.03, COL.pg_wind))
			C.sfx("koto_stinger", {"pos": from, "vol": 0.7})
			C.sfx("gust", {"pos": from, "vol": 0.6}),
		"during": func(en, a, _dt):
			while h.n < STRINGS and a.t >= 1.3 + PLUCK * h.n:
				_pluck(en, h, STRINGS - 1 - h.n if h.back else h.n)
				h.n += 1
			for i: int in h.strings.size():      # a string trembles until it has sounded
				C.fx.set_beam(h.strings[i], from, _far(from, dirs[i]), 0.028 + 0.012 * sin(a.t * 60.0 + i * 1.7))})
	if e.atk == null:
		CombatTricks._end(h)
	return e.atk != null


## The far end of a string, laid along the land.
static func _far(from: Vector3, v: Vector3) -> Vector3:
	var p := from + v * LANE
	p.y = CombatTricks.C.land_at(p.x, p.z) + 1.0
	return p


static func _pluck(e: Foe, h: Dictionary, i: int) -> void:
	var C = CombatTricks.C
	var from: Vector3 = h.from
	var v: Vector3 = h.dirs[i]
	var far := _far(from, v)
	C.fx.beam(from, far, 0.42, COL.pg_wind, 0.22)
	C.sfx("koto", {"pos": from.lerp(far, 0.3), "pitch": 0.72 + 0.17 * h.n, "vol": 1.0})
	for k in 4:
		C.fx.burst("hit_wind" if k % 2 else "leaves", from.lerp(far, 0.2 + 0.24 * k), {"scale": 0.9})
	var P = C.player
	var to: Vector3 = P.pos - from
	var along := to.x * v.x + to.z * v.z
	if along < 0.3 or along > LANE or absf(to.x * v.z - to.z * v.x) > 0.85 or absf(P.pos.y - C.ground_at(P.pos.x, P.pos.z, P.pos.y + 0.6)) > 2.2:
		return
	if P.guarding and C.guard_age() < CombatPacing.PERFECT_GUARD:
		C.fx.accents.shield(P.pos + Vector3.UP * 1.1 - v * 0.6, -v, Color("#ffc34f"))
		C.fx.beam(P.pos + Vector3.UP, e.center(), 0.30, Color("#ffe6a6"), 0.25)
		C.sfx("koto", {"pos": e.pos, "pitch": 1.7})
		C.hitstop(0.07)
		_dazed(e, "pg_wind", 1.8)
		return
	CombatAttacks.hurt_player(C, e, 12.0, {"knock": 5.0, "element": "wind", "from": P.pos - v})


# ---- 引雷 the ring that trails her ---------------------------------------------------------------------------------------------

const ROD_SEC := 2.9
const ROD_R := 2.7

static func _rod(e: Foe) -> bool:
	var C = CombatTricks.C
	var P = C.player
	if CombatTypes.dist_p(e) > 26.0:
		return false
	e.attack("own", ROD_SEC, 0.7, func(_en, _a): pass, {
		"tell": func(en):
			CombatRogues._gesture(en, "cast_raise")
			C.sfx("charge", {"pos": en.pos, "vol": 0.8, "pitch": 0.7}),
		"during": func(en, a, ddt):
			en.face(P.pos.x, P.pos.z, ddt, 6.0)
			if a.t < ROD_SEC and fmod(a.t, 0.45) < ddt:
				C.fx.burst("spark", en.head_pos(1.15), {"color": COL.pg_thunder, "scale": 0.9})})
	if e.atk == null:
		return false
	var at: Vector3 = P.pos
	CombatTricks._begin("pg_thunder", {"by": e, "at": at, "next": 0.0, "mark": C.fx.warn(at, ROD_R, ROD_SEC, COL.pg_thunder, C.ground_at(at.x, at.z, at.y + 1.0))})
	return true


static func _rod_step(h: Dictionary, dt: float) -> bool:
	var C = CombatTricks.C
	var e: Foe = h.by
	if e.stun_t > 0.0:
		return false
	var pp: Vector3 = C.player_pos()
	if h.t < ROD_SEC - 0.42:                 # it trails her by half a step, then it is fixed
		var to := Vector3(pp.x - h.at.x, 0, pp.z - h.at.z)
		h.at += to.limit_length(8.2 * dt)
		h.at.y = C.ground_at(h.at.x, h.at.z, pp.y + 1.5)
		if h.mark.get("alive", false):
			h.mark.mi.global_position = h.at + Vector3.UP * 0.092
	if h.t > h.next:
		h.next = h.t + maxf(0.09, 0.32 - 0.08 * h.t)
		var a := randf() * TAU
		C.fx.burst("spark", h.at + Vector3(sin(a) * ROD_R, 0.3, cos(a) * ROD_R), {"color": COL.pg_thunder, "scale": 0.8})
		C.sfx("zap", {"pos": h.at, "vol": 0.35 + 0.15 * h.t, "pitch": 0.9 + 0.2 * h.t})
	if h.t < ROD_SEC:
		return true
	C.fx.lightning(h.at + Vector3(1.5, 26.0, 0.8), h.at, COL.pg_thunder, 0.32, 0.30)
	C.fx.lightning(h.at + Vector3(-2.0, 24.0, -1.0), h.at, "thunder", 0.24, 0.16)
	C.fx.flash(h.at + Vector3.UP, COL.pg_thunder, 9.0, 0.3, 18.0)
	C.sfx("thunder", {"pos": h.at, "vol": 1.0})
	CombatAttacks.shockwave(C, e, h.at, ROD_R, 19.0, {"burst": "thunder", "color": COL.pg_thunder, "element": "thunder", "power": 1.2, "jumpable": false, "shake": 0.5, "knock": 6.0})
	if Vector2(e.pos.x - h.at.x, e.pos.z - h.at.z).length() < ROD_R + e.radius + 0.6:
		e.stop_attack()
		_dazed(e, "pg_thunder", 2.8)
		C.damage(e, e.max_hp * 0.06, {"element": "thunder", "source": C.player, "force": true, "kind": "reflect"})
	return false


# ---- 烛阵 candles ----------------------------------------------------------------------------------------------------------------

static func _candles(s: Dictionary, e: Foe) -> bool:
	var C = CombatTricks.C
	var list: Array = []
	var a0 := randf() * TAU
	for i in 5:
		var a := a0 + TAU * i / 5.0
		var at := Vector3(s.center.x + sin(a) * 9.0, 0, s.center.z + cos(a) * 9.0)
		at.y = C.ground_at(at.x, at.z, s.center.y + 4.0)
		if C.is_water(at.x, at.z):
			continue
		var n := Node3D.new()
		C.world.add_child(n)
		n.global_position = at
		n.rotation.y = i * 1.3
		var mi := MeshInstance3D.new()
		mi.mesh = Stock.candle()
		mi.material_override = Stock.candle_mat()
		n.add_child(mi)
		var fire := Hearth.new({"kind": "candle", "size": 1.25, "light": 0.25, "range": 7.0})
		n.add_child(fire)
		fire.position.y = 1.86
		list.append({"at": at, "node": n, "mi": mi, "out": false, "mark": CombatAttacks.warn_at(C, at, PILLAR_R, FUSE, COL.pg_fire), "fire": fire})
		C.fx.burst("ignite", at + Vector3.UP * 1.9, {"scale": 0.8})
	if list.size() < 3:
		return false
	CombatTricks._begin("pg_fire", {"by": e, "candles": list, "next": 0.0})
	C.sfx("greatlantern", {"pos": e.pos, "vol": 0.9})
	return true


static func _candle_step(h: Dictionary) -> bool:
	var C = CombatTricks.C
	var e: Foe = h.by
	for q in h.candles:
		if not q.out:
			var k: float = 1.0 - 0.55 * h.t / FUSE
			q.mi.scale.y = k
			q.fire.position.y = 1.86 * k
	if h.t > h.next:
		h.next = h.t + 1.0
		C.sfx("taiko" if h.t > FUSE - 1.6 else "switch", {"vol": 0.5, "pitch": 0.9 + 0.08 * h.t})
	if h.t < FUSE:
		return true
	for q in h.candles:
		if q.out:
			continue
		_pillar(q.at)
		CombatAttacks.shockwave(C, e, q.at, PILLAR_R, 17.0, {"burst": "ignite", "color": COL.pg_fire, "element": "fire", "power": 1.0, "jumpable": false, "shake": 0.3, "knock": 7.0})
	C.sfx("explosion_big", {"pos": e.pos, "vol": 0.9})
	return false


## The last of a candle: fire shoots up out of the ground, stands for a breath and is eaten away from its foot.
static func _pillar(at: Vector3) -> void:
	var C = CombatTricks.C
	var mi := MeshInstance3D.new()
	mi.mesh = Stock.drum(24)
	mi.material_override = Stock.pillar_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1.5, 7.5, 1.5)
	mi.custom_aabb = AABB(Vector3(-2, 0, -2), Vector3(4, 1.1, 4))
	C.world.add_child(mi)
	mi.global_position = at + Vector3.DOWN * 0.15
	MvDrawParam.put(mi, "seed", randf() * 7.0)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): MvDrawParam.put(mi, "up", v), 0.0, 1.0, 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.30)
	tw.tween_method(func(v: float): MvDrawParam.put(mi, "gone", v), 0.0, 1.0, 0.65).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	C.fx.flash(at + Vector3.UP * 2.0, COL.pg_fire, 7.0, 0.8, 15.0)
	C.fx.burst("embers", at + Vector3.UP * 2.6, {"scale": 1.8})


static func _snuff(q: Dictionary) -> void:
	q.fire.visible = false
	CombatTricks.C.fx.kill(q.mark)


static func _put_out(h: Dictionary, q: Dictionary) -> void:
	var C = CombatTricks.C
	q.out = true
	_snuff(q)
	C.fx.burst("smoke", q.at + Vector3.UP * 1.8, {"scale": 0.9})
	C.fx.burst("steam", q.at + Vector3.UP * 1.4, {"scale": 0.8})
	C.sfx("lantern_out", {"pos": q.at})
	var left := 0
	for c in h.candles:
		left += int(not c.out)
	if left > 0:
		C.ctext.text(q.at + Vector3.UP * 2.4, "%d / %d" % [h.candles.size() - left, h.candles.size()], {"kind": "call", "color": COL.pg_fire, "size": 0.95, "dur": 1.1})
		return
	CombatTricks._end(h)
	_dazed(h.by, "pg_fire", 3.0)


# ---- 起碑 steles ------------------------------------------------------------------------------------------------------------------

static func _steles(e: Foe) -> bool:
	var C = CombatTricks.C
	if C.player.on_broom or CombatTypes.dist_p(e) > 24.0:
		return false
	e.attack("own", 0.8, 0.5, func(_en, _a): pass, {"tell": func(en):
		en.play("attack", {"once": true, "speed": 0.7})
		C.fx.burst("dust_ring", en.pos, {"scale": 1.1})
		C.sfx("quake", {"pos": en.pos, "vol": 0.9})})
	if e.atk == null:
		return false
	CombatTricks._begin("pg_earth", {"by": e, "stones": [], "marks": [], "n": 0, "next": 0.35})
	return true


static func _stele_step(h: Dictionary, dt: float) -> bool:
	var C = CombatTricks.C
	var P = C.player
	if h.n < 4 and h.t > h.next:
		h.n += 1
		h.next = h.t + 0.72
		var at: Vector3 = P.pos + Vector3(P.vel.x, 0, P.vel.z).limit_length(7.0) * 0.32
		at.y = C.ground_at(at.x, at.z, P.pos.y + 1.5)
		h.marks.append({"at": at, "due": h.t + 0.66, "mark": C.fx.warn(at, 1.7, 0.66, COL.pg_earth, at.y)})
		C.sfx("rumble", {"pos": at, "vol": 0.7, "pitch": 1.2})
	for i in range(h.marks.size() - 1, -1, -1):
		if h.t >= h.marks[i].due:
			_stele(h, h.marks[i].at)
			h.marks.remove_at(i)
	for q in h.stones:
		if q.up < 1.0:
			q.up = minf(1.0, q.up + dt * 7.0)
			q.mi.position.y = -3.4 * (1.0 - q.up)
	return h.t < 13.0 and (h.n < 4 or not h.stones.is_empty() or not h.marks.is_empty())


static func _stele(h: Dictionary, at: Vector3) -> void:
	var C = CombatTricks.C
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 3.4, 0.5)
	cs.shape = box
	cs.position.y = 1.7
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Stock.slab(h.n + 1)
	mi.material_override = Stock.slab_mat()
	mi.scale = Vector3(1.55, 1.5, 1.7)
	mi.position.y = -3.4
	b.add_child(mi)
	C.world.add_child(b)
	b.global_position = at
	b.rotation.y = atan2(h.by.pos.x - at.x, h.by.pos.z - at.z)
	h.stones.append({"at": at, "node": b, "mi": mi, "up": 0.0})
	_clear_of(b, at)
	CombatAttacks.shockwave(C, h.by, at, 1.7, 14.0, {"burst": "shatter_rock", "color": COL.pg_earth, "element": "earth", "power": 0.8, "jumpable": false, "shake": 0.25, "knock": 8.0})
	C.sfx("rock_crumble", {"pos": at})


## Whoever stands there is thrown clear, never shut inside: out of its footprint at once, on the side where she is.
static func _clear_of(b: Node3D, at: Vector3) -> void:
	var C = CombatTricks.C
	var P = C.player
	var x := b.global_basis.x
	var z := b.global_basis.z
	var off: Vector3 = P.pos - at
	off.y = 0.0
	if off.length() > 1.7:
		return
	var side := 1.0 if off.dot(z) >= 0.0 else -1.0
	if absf(off.dot(z)) < 0.70 and absf(off.dot(x)) < 1.2:
		var W = G.sys("world")
		for s: float in [side, -side]:
			var to: Vector3 = at + x * off.dot(x) + z * s * 0.72
			to.y = maxf(C.ground_at(to.x, to.z, P.pos.y + 1.0), P.pos.y)
			if W == null or not W.has_method("fit") or W.fit(to, 0.32, 1.5):
				P.body.global_position = to
				side = s
				break
	P.vel += (z * side + x * signf(off.dot(x)) * 0.3).normalized() * 7.0


static func _break(h: Dictionary, q: Dictionary) -> void:
	var C = CombatTricks.C
	C.fx.burst("shatter_rock", q.at + Vector3.UP * 1.4, {"scale": 1.7})
	C.sfx("shatter_rock", {"pos": q.at})
	h.stones.erase(q)
	q.node.queue_free()
	# the shards fly on: a guardian close behind its own stone is hit by them
	if h.by.pos.distance_to(q.at) < 4.5 + h.by.radius:
		_dazed(h.by, "pg_earth", 1.6)
	else:
		CombatTricks.solved("pg_earth", q.at + Vector3.UP * 2.6)


# ---- 藏莲 which leaf breathes --------------------------------------------------------------------------------------------------------

static func _leaves(s: Dictionary, e: Foe) -> bool:
	var C = CombatTricks.C
	var P = C.player
	if P.on_broom or CombatTypes.dist_p(e) > 22.0:
		return false
	var list: Array = []
	var a0 := randf() * TAU
	var W = G.sys("world")
	for i in 12:
		var a := a0 + i * 2.2
		var r := 5.2 + 0.5 * (i % 3)
		var at := Vector3(P.pos.x + sin(a) * r, 0, P.pos.z + cos(a) * r)
		at.y = C.ground_at(at.x, at.z, P.pos.y + 2.0)
		if absf(at.y - P.pos.y) > 2.2 or Vector2(at.x - s.center.x, at.z - s.center.z).length() > float(s.arena) or W and W.has_method("fit") and not W.fit(at, 0.8, 1.2):
			continue
		if list.any(func(q): return q.at.distance_to(at) < 4.0):
			continue
		list.append({"at": at, "node": null, "true": false, "em": null})
		if list.size() == 3:
			break
	if list.size() < 3:
		return false
	list[randi() % 3]["true"] = true
	var F = G.sys("fx")
	for i in 3:
		var q: Dictionary = list[i]
		var mi := MeshInstance3D.new()
		mi.mesh = Stock.lily(i)
		mi.material_override = Stock.wax_mat()
		mi.layers = 1 << 19                         # the fx layer: the pool under it does not colour it
		C.world.add_child(mi)
		mi.global_position = q.at + Vector3.UP * 0.10
		mi.rotation.y = i * 2.0
		mi.scale = Vector3.ONE * 0.05
		mi.create_tween().tween_property(mi, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		q.node = mi
		var es = G.sys("elements")
		if es and es.has_method("add_field"):       # each lies on its own little pool
			es.add_field("puddle", q.at, 1.7, {"life": LEAF_SEC + 4.0})
		if q["true"] and F and F.has_method("emitter"):
			q.em = F.emitter("bubble", {"pos": q.at + Vector3.UP * 0.25, "radius": 0.9, "rate": 3.4, "scale": 1.8})
		C.fx.burst("splash", q.at + Vector3.UP * 0.2, {"scale": 0.8})
	C.fx.burst("splash", e.pos + Vector3.UP * 0.4, {"scale": 2.0})
	C.sfx("splash_big", {"pos": e.pos})
	e.stop_attack()
	e.hidden = true
	e.sink = e.height * 1.2
	e.data["leaving"] = true               # its brain rests while it is under
	CombatTricks._begin("pg_water", {"by": e, "leaves": list, "next": 0.0, "mark": null})
	return true


static func _leaf_step(h: Dictionary, _dt: float) -> bool:
	var C = CombatTricks.C
	var e: Foe = h.by
	e.iframes = 0.1
	e.move = Vector3.ZERO
	var q := _breathing(h)
	if is_instance_valid(q.node):         # it lifts the leaf with every breath
		q.node.position.y = q.at.y + 0.10 + 0.13 * maxf(0.0, sin(h.t * TAU / 1.1))
	if h.t > h.next:
		h.next = h.t + 0.55
		C.fx.ring(q.at + Vector3.UP * 0.12, 1.7, 0.7, COL.pg_water, 0.05)
		C.sfx("bubble", {"pos": q.at, "vol": 0.9, "pitch": 0.8 + 0.3 * randf()})
	if h.mark == null and h.t > LEAF_SEC - 0.95:
		h.mark = CombatAttacks.warn_at(C, q.at, 4.4, 0.95, COL.pg_water)
	if h.t < LEAF_SEC:
		return true
	e.pos = Vector3(q.at.x, q.at.y, q.at.z)
	_up(e)
	e.vel.y = 6.0
	CombatAttacks.shockwave(C, e, q.at, 4.4, 17.0, {"burst": "splash", "color": COL.pg_water, "element": "water", "power": 1.4, "shake": 0.4, "knock": 8.0})
	C.sfx("splash_big", {"pos": q.at})
	return false


static func _breathing(h: Dictionary) -> Dictionary:
	for q in h.leaves:
		if q["true"]:
			return q
	return h.leaves[0]


static func _up(e: Foe) -> void:
	e.hidden = false
	e.sink = 0.0
	e.iframes = 0.0
	e.data.erase("leaving")
	e.cd = maxf(e.cd, 0.8)


static func _strike_leaf(h: Dictionary, q: Dictionary) -> void:
	var C = CombatTricks.C
	C.fx.burst("splash", q.at + Vector3.UP * 0.3, {"scale": 1.4})
	C.sfx("splash", {"pos": q.at})
	if not q["true"]:
		h.leaves.erase(q)
		q.node.queue_free()
		return
	var e: Foe = h.by
	e.pos = q.at
	CombatTricks._end(h)
	e.vel.y = 7.0
	_dazed(e, "pg_water", 2.6)


# ---- 冰脊 ridges ----------------------------------------------------------------------------------------------------------------------

static func _ridges(e: Foe) -> bool:
	var C = CombatTricks.C
	var P = C.player
	var d := CombatTypes.dist_p(e)
	if d < 4.0 or d > 20.0 or P.on_broom:
		return false
	var to := CombatAttacks.flat_dir(e.pos, P.pos)
	var lanes: Array = []
	for i in 3:
		lanes.append({"dir": to.rotated(Vector3.UP, (i - 1) * 0.40), "d": 1.6 + e.radius, "stop": false, "hit": false})
	var from := e.pos
	e.attack("own", 1.0, 0.8, func(en, _a):
		CombatTricks._begin("pg_ice", {"by": en, "from": from, "lanes": lanes, "spikes": []})
		C.sfx("ice_shatter", {"pos": from}), {
		"tell": func(en):
			for q in lanes:
				C.fx.accents.tells.route(C, en, q.dir, LANE, 1.0, COL.pg_ice)
			en.play("attack", {"once": true, "speed": 0.6})
			C.sfx("crystal", {"pos": from, "pitch": 0.6})
			C.sfx("freeze", {"pos": from, "vol": 0.8})})
	return e.atk != null


static func _ridge_step(h: Dictionary, dt: float) -> bool:
	var C = CombatTricks.C
	var P = C.player
	var W = G.sys("world")
	var runs := false
	for i: int in h.lanes.size():
		var q: Dictionary = h.lanes[i]
		if q.stop or q.d > LANE:
			continue
		runs = true
		var was: float = q.d
		q.d += 15.0 * dt
		if int(q.d / 1.15) == int(was / 1.15):
			continue
		var at: Vector3 = h.from + q.dir * q.d
		at.y = C.ground_at(at.x, at.z, h.from.y + 2.5)
		if W and W.has_method("fit") and not W.fit(at, 0.35, 1.4):
			q.stop = true
			continue
		var s := CombatTricks._spike(at, int(q.d) + i * 3, 0.62 + 0.34 * sin(q.d * 1.9 + i))
		s["lane"] = i
		h.spikes.append(s)
		C.fx.burst("shatter_ice", at + Vector3.UP * 0.3, {"scale": 0.5})
		if not q.hit and Vector2(P.pos.x - at.x, P.pos.z - at.z).length() < 1.15 and absf(P.pos.y - at.y) < 1.5:
			q.hit = true
			CombatAttacks.hurt_player(C, h.by, 13.0, {"knock": 5.0, "element": "ice", "from": at - q.dir})
	CombatTricks._spikes_step(h, dt, 6.0)
	return runs or not h.spikes.is_empty()


static func _melt_ridge(h: Dictionary, ev: Dictionary) -> void:
	var C = CombatTricks.C
	for i: int in h.lanes.size():
		var hot := false
		for s in h.spikes:
			if s.lane == i and s.melt < 0.0 and CombatTricks.reaches(ev, s.at + Vector3.UP * 0.8, 1.0):
				hot = true
		if hot:
			var fresh: bool = not h.lanes[i].stop and h.lanes[i].d < LANE
			h.lanes[i].stop = true
			for s in h.spikes:
				if s.lane == i:
					s.melt = maxf(s.melt, 0.0)
					C.fx.burst("steam", s.at + Vector3.UP * 0.7, {"scale": 0.6})
			C.sfx("melt", {"pos": ev.pos, "vol": 0.8})
			CombatTricks.solved("pg_ice", ev.pos + Vector3.UP * 2.0)
			if fresh:
				h.by.exposed_t = maxf(h.by.exposed_t, 1.6)
