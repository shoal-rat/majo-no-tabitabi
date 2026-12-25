extends Node
const Immersion := preload("res://systems/physics/immersion.gd")
## G.sys("elements") — 万物相生 (web src/elements/elements.js): reactors in a spatial hash, the reaction table behind
## the single entry point apply(), ground fire, rain, wind, ice floes, light, ground fields, destruction.
## docs/systems/magic.md has the API. Foes are not registered here: apply() reads combat.enemies and wraps each foe in
## a reactor whose statuses ARE foe.status (combat ticks them); damage to foes goes through combat.hit().

const C := preload("res://systems/elements/consts.gd")
const Reactor := preload("res://systems/elements/reactor.gd")
const GroundFire := preload("res://systems/elements/ground_fire.gd")
const Weather := preload("res://systems/elements/weather.gd")
const Fields := preload("res://systems/elements/fields.gd")
const Floes := preload("res://systems/elements/floes.gd")
const DESTRUCTION := "res://systems/elements/destruction.gd"
const HASH_CELL := 8.0
const ELEMENT_COLORS := {"fire": Color("ff7a2a"), "water": Color("58c6ff"), "ice": Color("bfefff"), "wind": Color("b6f5d0"),
	"thunder": Color("b98cff"), "earth": Color("c49a6c"), "sun": Color("ffd27a"), "moon": Color("b9a8ff"), "charm": Color("fff0c8")}

var time := 0.0
var fire: GroundFire
var weather: Weather
var fields: Fields
var floes: Floes
var destruction: Node = null
var player_r = null                  # her reactor
var notes := {}                      # combo id -> count (state.elementNotes)
var last_chain := {}                 # {links: [[Vector3, Vector3]], reactors, t}
var own_fire_t := -INF               # she cast fire here recently: her own burning hurts 2 dps, not 4
var own_fire_pos := Vector3.ZERO
var burning_count := 0
var stats_n := {"applies": 0, "reactions": 0, "combos": 0}

var _all: Array = []
var _hash := {}                      # cell key -> Array of reactors
var _max_r := 1.0
var _active := {}                    # reactor -> true (carries a status)
var _movers: Array = []
var _lights: Array = []
var _foe_r := {}                     # foe instance id -> wrapper reactor
var _tree_r := {}                    # "x,z" -> reactor of a burning tree (craft owns the tree)
var _heat_t := 0.0
var _mover_t := 0.0
var _foe_spread_t := 0.0
var _foe_gc_t := 0.0
var _local_state := {}
var _active_list: Array = []
var _qa_each: Array = []
var _qa_foes: Array = []
var _active_t := 0.0


func setup() -> void:
	fire = GroundFire.new(self)
	weather = Weather.new(self)
	fields = Fields.new(self)
	floes = Floes.new(self)
	if ResourceLoader.exists(DESTRUCTION):
		destruction = load(DESTRUCTION).new()
		destruction.name = "destruction"
		add_child(destruction)
		if destruction.has_method("setup"):
			destruction.setup()
	G.on("terrain:deformed", _on_deformed)
	G.on("save:collect", _on_save_collect)
	_register_player()
	var st := state()
	if st.get("elementNotes") is Dictionary:
		notes = st.elementNotes
	else:
		st["elementNotes"] = notes


## the save state (web G.state): the save system's `state` dictionary, else a local one
func state() -> Dictionary:
	var s = G.sys("save")
	if s and s.get("state") is Dictionary:
		return s.state
	return _local_state


func _on_deformed(d) -> void:
	if not (d is Dictionary):
		return
	var r := float(d.get("r", 4.0))
	var x := float(d.get("x", 0.0))
	var z := float(d.get("z", 0.0))
	if fire.invalidate(float(d.get("x0", x - r)), float(d.get("x1", x + r)),
			float(d.get("z0", z - r)), float(d.get("z1", z + r))):
		_heat_t = 0.0
	if float(d.get("amount", 0.0)) < 0.0:
		fire.extinguish(x, z, r)


# =================================================================================================================
# registry
# =================================================================================================================

## Register a reactor. o: {kind, material, team, pos, node | get_pos, radius, height, center, flammable, burn_time,
## conductive, freezable, living, immune: [...], on: {name: Callable(r, a, b, c)}, owner, data}
func register(o: Dictionary = {}):
	var r = Reactor.new(o)
	_hash_add(r)
	_all.append(r)
	if r.mover:
		_movers.append(r)
	return r


## Register a node (pos follows its global_position).
func register_node(node: Node3D, kind: String, material: String, o: Dictionary = {}):
	var oo := o.duplicate()
	oo.node = node
	oo.kind = kind
	oo.material = material
	return register(oo)


func unregister(r) -> void:
	if r == null or r.dead:
		return
	if r.burning > 0.0:
		_stop_burn(r)
	r.dead = true
	_hash_remove(r)
	_active.erase(r)
	r.active = false
	_all.erase(r)
	_movers.erase(r)


func _hash_key(x: float, z: float) -> int:
	return (floori(x / HASH_CELL) + 1024) * 2048 + (floori(z / HASH_CELL) + 1024)


func _hash_add(r) -> void:
	if r.radius > _max_r:
		_max_r = minf(r.radius, 24.0)
	var k := _hash_key(r.pos.x, r.pos.z)
	if not _hash.has(k):
		_hash[k] = []
	_hash[k].append(r)
	r.cell = k


func _hash_remove(r) -> void:
	var a = _hash.get(r.cell)
	if a != null:
		a.erase(r)
		if a.is_empty():
			_hash.erase(r.cell)
	r.cell = -1


func _hash_update(r) -> void:
	if r.cell == -1:
		return
	var k := _hash_key(r.pos.x, r.pos.z)
	if k != r.cell:
		_hash_remove(r)
		_hash_add(r)


## registered reactors whose footprint may touch the vertical cylinder (x, z, rad)
func _each(x: float, z: float, rad: float, out: Array = []) -> Array:
	out.clear()
	var reach := rad + _max_r
	for ix in range(floori((x - reach) / HASH_CELL), floori((x + reach) / HASH_CELL) + 1):
		for iz in range(floori((z - reach) / HASH_CELL), floori((z + reach) / HASH_CELL) + 1):
			var a = _hash.get((ix + 1024) * 2048 + (iz + 1024))
			if a != null:
				for r in a:
					if not r.dead:
						out.append(r)
	return out


## foes near (x, z) as reactors (combat.enemies, wrapped)
func _foes(x: float, z: float, rad: float, out: Array = []) -> Array:
	out.clear()
	var cb = G.sys("combat")
	if cb == null:
		return out
	var list = cb.get("enemies")
	if not (list is Array):
		return out
	for foe in list:
		if foe == null or (foe is Object and not is_instance_valid(foe)) or foe.get("dead"):
			continue
		var p = foe.get("pos")
		if not (p is Vector3):
			continue
		var fr := float(foe.get("radius")) if foe.get("radius") != null else 0.6
		if Vector2(p.x - x, p.z - z).length() - fr > rad:
			continue
		out.append(foe_reactor(foe))
	return out


## The reactor wrapping a foe (statuses = foe.status, hits → combat.hit). Cached per foe.
func foe_reactor(foe):
	var id: int = foe.get_instance_id() if foe is Object else hash(foe)
	var r = _foe_r.get(id)
	if r == null:
		var mat := str(foe.get("material")) if foe.get("material") != null else "flesh"
		if not C.MATERIALS.has(mat):
			mat = "flesh"
		var o := {"kind": "creature", "material": mat, "team": str(foe.get("team")) if foe.get("team") != null else "enemy", "living": true}
		var def = foe.get("def")
		if def is Dictionary:
			for k in ["flammable", "conductive"]:
				if def.has(k):
					o[k] = def[k]
			if def.has("burn_time"):
				o.burn_time = def.burn_time
			elif def.has("burnTime"):
				o.burn_time = def.burnTime
			if def.get("immune") is Array:
				o.immune = def.immune
		r = Reactor.new(o)
		r.foe = foe
		r.owner = foe
		_foe_r[id] = r
	r.foe = foe
	r.refresh()
	r.radius = maxf(0.1, float(foe.get("radius")) if foe.get("radius") != null else 0.6)
	r.height = maxf(0.1, float(foe.get("height")) if foe.get("height") != null else 1.6)
	r.dead = bool(foe.get("dead"))
	return r


## every reactor (registered + foes) within rad of pos (body distance)
## Pass `out` (a reused array, cleared first) from per-frame callers: no allocation.
func query_all(pos: Vector3, rad: float, out: Array = []) -> Array:
	out.clear()
	for r in _each(pos.x, pos.z, rad, _qa_each):
		if r.dist_to(pos) <= rad:
			out.append(r)
	for r in _foes(pos.x, pos.z, rad, _qa_foes):
		if r.dist_to(pos) <= rad:
			out.append(r)
	return out


func query(pos: Vector3, rad: float) -> Array:
	return query_all(pos, rad)


func nearest(pos: Vector3, rad: float, filter := Callable()):
	var best = null
	var bd := INF
	for r in query_all(pos, rad):
		var d: float = r.dist_to(pos)
		if d < bd and (not filter.is_valid() or filter.call(r)):
			bd = d
			best = r
	return best


var reactors: Array:
	get:
		return _all


## reactors other than hers that carry a status (the ui status marks): registered ones + foes with a status.
## Rebuilt every .1 s into one array (no allocation per read).
var active: Array:
	get:
		return _active_list


## burning ground cells (the audio fire bed)
var fire_count: int:
	get:
		return fire.count


func is_burning_at(x: float, z: float) -> bool:
	return fire.is_burning_at(x, z)


## the nearest burning thing within r (a burning reactor's position, else a burning ground cell 2 m grid); null if none
func nearest_burning(pos: Vector3, r: float):
	var best = null
	var bd := r * r
	for q in query_all(pos, r):
		if not q.dead and st(q, "burning") > 0.0:
			var d2: float = Vector2(q.pos.x - pos.x, q.pos.z - pos.z).length_squared()
			if d2 < bd:
				bd = d2
				best = q.pos
	if best != null or fire.count == 0:
		return best
	var step := 2.0
	var n := int(ceil(r / step))
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var x := pos.x + i * step
			var z := pos.z + j * step
			var d2 := (x - pos.x) * (x - pos.x) + (z - pos.z) * (z - pos.z)
			if d2 < bd and fire.is_burning_at(x, z):
				bd = d2
				best = Vector3(x, pos.y, z)
	return best


func _rebuild_active() -> void:
	_active_list.clear()
	for r in _active:
		if r != player_r and not r.dead:
			_active_list.append(r)
	for id in _foe_r:
		var r = _foe_r[id]
		if not r.dead and r.foe != null and is_instance_valid(r.foe):
			var s = r.foe.get("status")
			if s is Dictionary and not s.is_empty():
				_active_list.append(r)


# =================================================================================================================
# statuses (foe wrappers keep theirs in foe.status)
# =================================================================================================================
func st(r, id: String) -> float:
	if r == null:
		return 0.0
	if r is Dictionary:
		return float(r.get("status", {}).get(id, 0.0))
	if r.foe != null:
		var s = r.foe.get("status")
		return float(s.get(id, 0.0)) if s is Dictionary else 0.0
	return float(r.get(id))


func set_st(r, id: String, v: float, power := 1.0) -> void:
	if r == null:
		return
	if r.foe != null:
		var foe = r.foe
		var s = foe.get("status")
		if not (s is Dictionary):
			return
		if id == "lit":
			r.lit = v
			return
		var cur := float(s.get(id, 0.0))
		if v > cur:
			var cb = G.sys("combat")
			if cb and cb.has_method("add_status"):
				cb.add_status(foe, id, v, power)
			else:
				s[id] = v
		elif v <= 0.0:
			s.erase(id)
		else:
			s[id] = v
		return
	r.set(id, v)
	if v > 0.0:
		_activate(r)


func _activate(r) -> void:
	if r.foe == null and not r.active and not r.dead:
		r.active = true
		_active[r] = true


func _immune(r, k: String) -> bool:
	return r.immune.has(k)


func ignite(r, power := 1.0, info: Dictionary = {}) -> bool:
	if r.dead or _immune(r, "burning") or _immune(r, "fire"):
		return false
	if st(r, "burning") > 0.0:
		return true
	if r.charred or r.flammable <= 0.0 or st(r, "frozen") > 0.0:
		return false
	if st(r, "wet") > 0.0:
		set_st(r, "wet", 0.0)
		r.call_on("dry")
		burst("steam", r.top())
		return false
	var t: float = r.burn_time * (0.6 + 0.4 * minf(2.0, power)) if r.living else maxf(0.5, r.fuel)
	set_st(r, "burning", t)
	r.burn_age = 0.0
	r.spread_t = C.SPREAD_EVERY * (0.5 + randf())
	burning_count += 1
	if r.foe == null and r.fx_h == null and r.radius * r.height > 0.6:
		var fx = G.sys("fx")
		if fx and fx.has_method("emitter"):
			r.fx_h = fx.emitter("flames", {"pos": r.top(), "radius": r.radius, "height": r.height})
	r.call_on("ignite", info)
	G.emit("element:ignite", {"reactor": r})
	burst("ignite", r.top())
	sfx("ignite", r.top(), 0.8)
	return true


func _stop_burn(r) -> void:
	set_st(r, "burning", 0.0)
	burning_count = maxi(0, burning_count - 1)
	if r.fx_h != null:
		r.fx_h.stop()
		r.fx_h = null


func extinguish(r, info: Dictionary = {}) -> bool:
	if st(r, "burning") <= 0.0:
		return false
	if not r.living:
		r.fuel = st(r, "burning")
	_stop_burn(r)
	r.call_on("extinguish", info)
	burst("steam", r.top(), {"scale": 0.5})
	return true


func _burnout(r) -> void:
	r.fuel = 0.0
	r.charred = true
	_stop_burn(r)
	r.call_on("burnout")
	G.emit("element:burnout", {"r": r, "reactor": r, "pos": r.pos})
	burst("smoke", r.top())


func soak(r, sec := C.WET) -> bool:
	if r.dead or _immune(r, "wet") or _immune(r, "water"):
		return false
	if st(r, "burning") > 0.0:
		extinguish(r, {"source": "water"})
	var was := st(r, "wet") > 0.0
	set_st(r, "wet", maxf(st(r, "wet"), sec))
	if not was:
		r.call_on("wet")
	return true


func freeze(r, sec := C.FREEZE) -> bool:
	if r.dead or not r.freezable or _immune(r, "frozen") or _immune(r, "ice"):
		return false
	if st(r, "burning") > 0.0:
		extinguish(r, {"source": "ice"})
		return false
	var was := st(r, "frozen") > 0.0
	set_st(r, "frozen", maxf(st(r, "frozen"), sec))
	if not was:
		r.call_on("freeze")
		burst("hit_ice", r.top())
		sfx("freeze", r.top())
	return true


func thaw(r) -> bool:
	if st(r, "frozen") <= 0.0:
		return false
	set_st(r, "frozen", 0.0)
	set_st(r, "wet", maxf(st(r, "wet"), C.THAW_WET))
	r.call_on("thaw")
	return true


func shock(r, power := 1.0, info: Dictionary = {}) -> bool:
	if r.dead or _immune(r, "shocked") or _immune(r, "thunder"):
		return false
	set_st(r, "shocked", maxf(st(r, "shocked"), C.SHOCK), power)
	r.call_on("shock", power, info)
	return true


## give a reactor (or foe) a timed status: muddy | chilled | wet | shocked (keeps the longer)
func add_status(r, id: String, sec: float) -> bool:
	if r != null and not (r is Reactor) and r is Object and r.get("status") is Dictionary:
		r = foe_reactor(r)
	if r == null or r.dead or not (sec > 0.0):
		return false
	if id == "wet":
		return soak(r, sec)
	if id not in ["muddy", "chilled", "shocked"]:
		return false
	if id == "chilled" and st(r, "burning") > 0.0:
		return false
	set_st(r, id, maxf(st(r, id), sec))
	return true


func clear_status(r, id: String) -> void:
	if r != null and not (r is Reactor) and r is Object and r.get("status") is Dictionary:
		r = foe_reactor(r)
	if r != null:
		set_st(r, id, 0.0)


func status(r, id: String) -> float:
	if r != null and not (r is Reactor) and r is Object and r.get("status") is Dictionary:
		return float(r.status.get(id, 0.0))
	return st(r, id)


## active statuses, strongest first: [{id, t}]
func statuses_of(r, out: Array = []) -> Array:
	out.clear()
	if r == null or r.dead:
		return out
	for k in C.STATUS_SHOWN:
		var t := st(r, k)
		if t > 0.0:
			out.append({"id": k, "t": t})
	return out


func speed_mul(r) -> float:
	if r == null:
		return 1.0
	if st(r, "frozen") > 0.0:
		return 0.0
	var k := 1.0
	if st(r, "muddy") > 0.0:
		k = C.MUD_SLOW
	if st(r, "chilled") > 0.0:
		k = minf(k, C.CHILL_SLOW)
	return k


# =================================================================================================================
# spreading
# =================================================================================================================
func _spread_from(r, bonus := 1.0) -> void:
	var bw := weather.breeze_at(r.top())
	var ws := Vector2(bw.x, bw.z).length()
	var ux := bw.x / ws if ws > 0.01 else 0.0
	var uz := bw.z / ws if ws > 0.01 else 0.0
	var lean := minf(2.5, ws * 0.4) * bonus
	var W = G.sys("world")
	var gy: float = W.height_at(r.pos.x, r.pos.z) if W else 0.0
	if r.self_spread and r.y0() - gy < 1.6:
		fire.ignite(r.pos.x + ux * lean, r.pos.z + uz * lean, minf(r.radius + 0.6, 3.0), 0.55 * bonus)
	var reach := 2.4 + lean
	if not r.self_spread:
		return
	var cx: float = r.pos.x + ux * lean * 0.5
	var cz: float = r.pos.z + uz * lean * 0.5
	var near := _each(cx, cz, r.radius + reach)
	near.append_array(_foes(cx, cz, r.radius + reach))
	for o in near:
		if o == r or st(o, "burning") > 0.0 or o.charred or o.flammable <= 0.0 or st(o, "frozen") > 0.0:
			continue
		var gap: float = Vector2(o.pos.x - r.pos.x, o.pos.z - r.pos.z).length() - o.radius - r.radius
		if gap > reach:
			continue
		if o.y0() > r.y0() + r.height + 1.5 or r.y0() > o.y0() + o.height + 1.5:
			continue
		var dx: float = o.pos.x - r.pos.x
		var dz: float = o.pos.z - r.pos.z
		var dl := Vector2(dx, dz).length()
		if dl < 1e-6:
			dl = 1.0
		var align := (dx * ux + dz * uz) / dl
		var p: float = o.flammable * 0.42 * bonus * clampf(1.0 + align * ws * 0.25, 0.25, 2.5) * (1.0 - maxf(0.0, gap) / (reach + 0.01) * 0.6)
		if randf() < p:
			ignite(o, 0.6, {"source": "spread", "from": r})
	# standing trees (craft) catch too
	_trees_catch(cx, cz, r.radius + reach, 0.8 * 0.42 * bonus)


## the fire automaton lit a ground cell: things standing in it may catch
func on_cell_ignite(c: Dictionary) -> void:
	var near := _each(c.x, c.z, 1.4)
	near.append_array(_foes(c.x, c.z, 1.4))
	for o in near:
		if st(o, "burning") > 0.0 or o.charred or o.flammable <= 0.0 or st(o, "frozen") > 0.0 or st(o, "wet") > 0.0:
			continue
		if o.y0() - c.y > 1.2:
			continue
		if Vector2(o.pos.x - c.x, o.pos.z - c.z).length() - o.radius > 1.4:
			continue
		if randf() < o.flammable * 0.5:
			ignite(o, 0.5, {"source": "ground"})


## a rain zone ticks (every .5 s): soak and put out everything under it
func rain_soak(zone: Dictionary) -> void:
	var out := 0
	var near := _each(zone.x, zone.z, zone.r)
	near.append_array(_foes(zone.x, zone.z, zone.r))
	for o in near:
		if Vector2(o.pos.x - zone.x, o.pos.z - zone.z).length() > zone.r:
			continue
		if st(o, "burning") > 0.0 and extinguish(o, {"source": "rain"}):
			out += 1
			burst("steam", o.top())
		if o.kind == "lantern":
			continue
		soak(o, 4.0)
	if out:
		G.emit("element:reaction", {"type": "extinguish", "pos": Vector3(zone.x, zone.gy, zone.z), "power": 1.0, "count": out, "source": "rain"})


# =================================================================================================================
# the reaction table
# =================================================================================================================
func _hinfo(info: Dictionary, element: String, power: float, extra: Dictionary) -> Dictionary:
	var h := info.duplicate()
	h.element = element
	h.power = power
	h.mult = 1.0
	h.merge(extra, true)
	return h


## on.hit for one reactor (foe → combat.hit; her → take_damage; props → their Callable)
func hit_reactor(r, element: String, power: float, info: Dictionary, extra: Dictionary = {}) -> void:
	_hit(r, element, power, _hinfo(info, element, power, extra))


func _source_node(src):
	if src is String and src == "player":
		return G.sys("player")
	return src


func _hit(r, element: String, power: float, h: Dictionary) -> void:
	if r.foe != null:
		var foe = r.foe
		if foe.get("dead") or h.get("team", "") == "enemy":
			return
		var base := float(h.damage) if h.get("damage") != null else 8.0 * power
		if not (base > 0.0):
			return
		var mult := float(h.get("mult", 1.0))
		var cb = G.sys("combat")
		if cb and cb.has_method("hit"):
			var o := {"amount": base * mult, "mult": mult, "element": element, "source": _source_node(h.get("source")),
				"kind": h.get("kind", "spell"), "power": power}
			for k in ["reaction", "fusion", "dir", "heavy", "shatter", "purify", "pos", "dot"]:
				var hv = h.get(k)
				if hv != null and not (hv is bool and hv == false):   # dir / pos are Vector3: never compare them with a bool
					o[k] = hv
			cb.hit(foe, o)
		return
	r.call_on("hit", element, power, h)


## ★ apply(element, pos, radius, power, info) — the single entry point. info: {team, damage, source, kind, dir,
## half_angle, impulse, heavy, no_ground, fusion, field, quiet, friendly_fire}. -> {hits, reactions, combos}
func apply(element: String, pos: Vector3, radius := 1.0, power := 1.0, info: Dictionary = {}) -> Dictionary:
	var res := {"hits": [], "reactions": [], "combos": []}
	if element not in C.ELEMENTS:
		return res
	stats_n.applies += 1
	var team: String = str(info.get("team", "neutral"))
	G.emit("element:applied", {"element": element, "pos": pos, "radius": radius, "power": power, "team": team,
		"source": info.get("source"), "info": info})
	if team == "player" and str(info.get("kind", "")) != "field":
		var SP = G.sys("spells")
		if SP and SP.get("spar_on") == true:   # Fran in the story's stand-in spar (no combat bout yet)
			SP.spar_hit(pos, radius, element, power, float(info.get("damage", 0.0)), bool(info.get("reflected", false)))
	var rx := {}        # reaction -> {n, pos, extra}
	var cx := {}        # combo id -> {n, pos, mult}
	var react := func(type: String, p: Vector3, extra) -> void:
		var e = rx.get(type)
		if e == null:
			e = {"n": 0, "pos": p, "extra": null}
			rx[type] = e
		e.n += 1
		if extra != null:
			e.extra = extra
	var combo := func(id: String, r, mult: float) -> void:
		if not r.living and r.kind != "creature":
			return
		var e = cx.get(id)
		if e == null:
			e = {"n": 0, "pos": Vector3(r.pos.x, r.y0() + r.height + 2.0, r.pos.z), "mult": 1.0}
			cx[id] = e
		e.n += 1
		e.mult = maxf(e.mult, mult)
	# no friendly fire: a team's own fire / ice / thunder / earth / moon / wind never touches its members
	var spare: bool = team != "neutral" and not info.get("friendly_fire", false) and element != "water" and element != "sun"
	var out: Array = []
	for r in query_all(pos, radius):
		if r.immune.has(element):
			continue
		if spare and r.team == team:
			continue
		if r.dead:
			continue
		out.append(r)
	if element == "thunder":
		_thunder(pos, radius, power, info, out, react, combo)
	else:
		for r in out:
			var at: Vector3 = r.top()
			var ex := {}
			match element:
				"fire":
					if r.kind == "lantern":
						var lres = r.call_on("ignite", info) if r.has_on("ignite") else r.call_on("light", power, info)
						if not (lres is bool and lres == false):
							react.call("ignite", at, null)
					elif st(r, "frozen") > 0.0:
						thaw(r)
						react.call("melt", at, null)
						ex.reaction = "melt"
						ex.mult = C.MULT.melt
						combo.call("melt", r, C.MULT.melt)
						burst("steam", at)
					elif r.material == "ice":
						react.call("melt", at, null)
						ex.reaction = "melt"
						ex.melt = true
						burst("splash", at)
					elif st(r, "wet") > 0.0 and (r.flammable > 0.0 or r.living):
						set_st(r, "wet", 0.0)
						r.call_on("dry")
						react.call("steam", at, null)
						ex.reaction = "steam"
						burst("steam", at)
						sfx("steam", at)
						if r.living:
							ex.mult = C.MULT.steam
							combo.call("steam", r, C.MULT.steam)
					elif st(r, "wet") > 0.0:
						set_st(r, "wet", maxf(0.0, st(r, "wet") - 6.0 * power))
						if st(r, "wet") <= 0.0:
							r.call_on("dry")
						burst("steam", at)
					elif st(r, "burning") <= 0.0 and r.flammable > 0.0 and not r.charred and randf() < minf(1.0, r.flammable * (0.6 + 0.6 * power)):
						if ignite(r, power, info):
							react.call("ignite", at, null)
							ex.reaction = "ignite"
					if r.material == "shade":
						ex.mult = float(ex.get("mult", 1.0)) * 1.5
				"water":
					if st(r, "burning") > 0.0:
						extinguish(r, info)
						react.call("steam", at, null)
						ex.reaction = "steam"
						burst("steam", at)
						sfx("steam", at)
						if r.living:
							ex.mult = C.MULT.steam
							combo.call("steam", r, C.MULT.steam)
					if r.kind == "lantern":
						var lres = r.call_on("extinguish", info)
						if not (lres is bool and lres == false) and r.has_on("extinguish"):
							react.call("extinguish", at, null)
						_hit(r, element, power, _hinfo(info, element, power, ex))
						continue
					var dry := st(r, "wet") <= 0.0
					var affected := soak(r, C.WET * clampf(power, 1.0, 2.0))
					# One crown at the missile's point of contact. The caster
					# can still get wet. Extra bodies need only a few drops,
					# and only on the dry -> wet transition.
					if dry and affected:
						if info.get("spell") != "water" and r.dist_to(pos) < 0.55:
							burst("hit_water", at)
						elif r.team != team and r.dist_to(pos) >= 0.55:
							burst("damp", at, {"scale": clampf(r.radius, 0.4, 0.84)})
				"ice":
					if st(r, "burning") > 0.0:
						extinguish(r, info)
						react.call("extinguish", at, null)
						ex.reaction = "extinguish"
						burst("steam", at)
					elif st(r, "wet") > 0.0 or r.material == "water" or st(r, "chilled") > 0.0:
						if st(r, "frozen") <= 0.0 and freeze(r, C.FREEZE * clampf(power, 0.6, 1.6)):
							react.call("freeze", at, null)
							ex.reaction = "freeze"
							combo.call("freeze", r, 1.0)
					elif power >= 2.0 and freeze(r, C.FREEZE_DRY):
						react.call("freeze", at, null)
						ex.reaction = "freeze"
				"wind":
					if r.kind == "lantern":
						if power >= 0.8 and r.has_on("extinguish"):
							var lres = r.call_on("extinguish", info)
							if not (lres is bool and lres == false):
								react.call("extinguish", at, null)
						_hit(r, element, power, _hinfo(info, element, power, ex))
						continue
					if st(r, "burning") > 0.0:
						if r.radius * r.height < 1.2 and randf() < 0.6 * power:
							extinguish(r, info)
							react.call("extinguish", at, null)
						else:
							_spread_from(r, 1.0 + power)
							react.call("fan", at, null)
							ex.reaction = "fan"
							combo.call("fan", r, 1.0)
				"earth":
					if st(r, "frozen") > 0.0 or r.material == "ice":
						if st(r, "frozen") > 0.0:
							set_st(r, "frozen", 0.0)
							set_st(r, "wet", maxf(st(r, "wet"), 2.0))
						ex.mult = C.MULT.shatter
						ex.shatter = true
						ex.reaction = "shatter"
						react.call("shatter", at, null)
						combo.call("shatter", r, C.MULT.shatter)
						r.call_on("shatter", info)
						burst("shatter_ice", at)
						sfx("shatter_ice", at)
					elif st(r, "wet") > 0.0 and r.living:
						var was := st(r, "muddy") > 0.0
						set_st(r, "muddy", maxf(st(r, "muddy"), C.MUDDY))
						ex.reaction = "mire"
						if not was:
							react.call("mire", at, null)
							combo.call("mire", r, 1.0)
				"sun":
					if r.material == "shade":
						ex.mult = 2.0
						ex.purify = true
						ex.reaction = "purify"
						react.call("purify", at, null)
						burst("purify", at)
					if r.kind == "lantern":
						var lres = r.call_on("light", power, info)
						if not (lres is bool and lres == false):
							react.call("light", at, null)
					elif r.material == "crystal":
						r.call_on("light", power, info)
						react.call("resonate", at, null)
						ex.reaction = "resonate"
					else:
						r.call_on("light", power, info)
					if st(r, "frozen") > 0.0:
						set_st(r, "frozen", maxf(0.01, st(r, "frozen") - 3.0 * power))
						if st(r, "frozen") <= 0.01:
							thaw(r)
							react.call("thaw", at, null)
					set_st(r, "lit", maxf(st(r, "lit"), C.LIT))
				"moon":
					if r.material == "shade":
						ex.empower = true
			if info.get("heavy", false) and st(r, "frozen") > 0.0 and element != "earth":
				set_st(r, "frozen", 0.0)
				ex.mult = C.MULT.shatter
				ex.shatter = true
				react.call("shatter", at, null)
				combo.call("shatter", r, C.MULT.shatter)
				r.call_on("shatter", info)
				burst("shatter_ice", at)
			_hit(r, element, power, _hinfo(info, element, power, ex))
	res.hits = out
	_trees(element, pos, radius, power, info, react)
	if not info.get("no_ground", false):
		_ground(element, pos, radius, power, info, react)
	for type in rx:
		var e: Dictionary = rx[type]
		var ev := {"type": type, "pos": e.pos, "power": power, "count": e.n, "element": element, "team": team,
			"fusion": bool(info.get("fusion", false) or info.get("field", false))}
		if e.extra is Dictionary:
			ev.merge(e.extra, true)
		G.emit("element:reaction", ev)
		res.reactions.append(type)
		stats_n.reactions += 1
	for id in cx:
		var e: Dictionary = cx[id]
		combo_emit(id, e.pos, {"team": team, "count": e.n, "mult": e.mult})
		res.combos.append(id)
	return res


func combo(id: String, pos: Vector3, o: Dictionary = {}) -> void:
	combo_emit(id, pos, o)


func _on_water_y(x: float, z: float) -> float:
	var W = G.sys("world")
	if W == null:
		return -INF
	var wl: float = Immersion.level(x, z)
	if wl == -INF and destruction and destruction.has_method("pond_at"):
		var p: Dictionary = destruction.pond_at(x, z)
		if not p.is_empty() and not p.get("frozen", false):
			wl = float(p.level)
	return wl


## is (x, z) open water deeper than .3 m? (pos.y ignored)
func on_water(pos: Vector3) -> bool:
	var W = G.sys("world")
	if W == null:
		return false
	var wl := _on_water_y(pos.x, pos.z)
	return wl != -INF and W.height_at(pos.x, pos.z) < wl - 0.3


func water_y(x: float, z: float) -> float:
	return _on_water_y(x, z)


func _in_water(r) -> bool:
	var W = G.sys("world")
	if W == null:
		return false
	var wl := _on_water_y(r.pos.x, r.pos.z)
	return wl != -INF and W.height_at(r.pos.x, r.pos.z) < wl - 0.6 and r.y0() < wl + 0.4


func _conducts(r) -> bool:
	return r.conductive or st(r, "wet") > 0.0 or r.material == "water" or _in_water(r)


func _ground(element: String, pos: Vector3, radius: float, power: float, info: Dictionary, react: Callable) -> void:
	var W = G.sys("world")
	if W == null:
		return
	var gy: float = W.height_at(pos.x, pos.z)
	var near_ground := pos.y - gy < radius + 1.5
	var wl := _on_water_y(pos.x, pos.z)
	var water := wl != -INF and gy < wl - 0.3 and absf(pos.y - wl) < radius + 2.0
	match element:
		"fire":
			if floes.melt_near(pos.x, pos.z, radius, 6.0 * power):
				react.call("melt", pos, null)
			if near_ground and not water:
				if fire.ignite(pos.x, pos.z, minf(radius, 9.0), power):
					react.call("ignite", pos, null)
		"water":
			var n := fire.extinguish(pos.x, pos.z, radius + 0.5)
			if near_ground or water:
				fire.wet(pos.x, pos.z, radius)
			if n:
				react.call("extinguish", pos, null)
				burst("steam", pos)
				sfx("steam", pos)
			if near_ground and not water:
				G.emit("terrain:scorch", {"x": pos.x, "z": pos.z, "r": radius, "kind": "wet", "s": 1.0})
		"ice":
			if fire.extinguish(pos.x, pos.z, radius):
				react.call("extinguish", pos, null)
			if water:
				if floes.freeze(pos.x, pos.z, clampf(radius, 2.5, 8.0), 30.0) != null:
					react.call("floe", pos, null)
			elif near_ground:
				G.emit("terrain:scorch", {"x": pos.x, "z": pos.z, "r": radius, "kind": "frost", "s": 1.0})
		"wind":
			if near_ground:
				var d = info.get("dir")
				var dv: Vector3 = d if d is Vector3 else weather.breeze_at(pos)
				var fr := fire.fan(pos.x, pos.z, radius, dv.x, dv.z, power)
				if fr.fanned:
					react.call("fan", pos, null)
				if fr.out:
					react.call("extinguish", pos, null)
		"thunder":
			if near_ground and not water and power >= 1.0 and randf() < 0.6:
				if fire.ignite(pos.x, pos.z, 1.2, 0.5):
					react.call("ignite", pos, null)
	if near_ground:
		fields.on_apply(element, pos, radius, power, info)
	if element == "wind":
		var d = info.get("dir")
		if d is Vector3:
			push_cone(pos, d, radius, float(info.get("half_angle", 0.6)), float(info.get("impulse", 7.0)) * power, str(info.get("team", "neutral")))
		else:
			push(pos, radius, float(info.get("impulse", 6.0)) * power, 0.5, str(info.get("team", "neutral")))


func _thunder(pos: Vector3, radius: float, power: float, info: Dictionary, hits: Array, react: Callable, combo: Callable) -> void:
	var hit_set := {}
	for r in hits:
		hit_set[r] = true
	var links: Array = []
	var chained: Array = []
	var seeds: Array = []
	var W = G.sys("world")
	var wl := _on_water_y(pos.x, pos.z)
	var water: bool = not info.get("no_ground", false) and W != null and wl != -INF and W.height_at(pos.x, pos.z) < wl - 0.3 and pos.y < wl + radius + 3.0
	var over: Array = []
	for r in hits:
		var at: Vector3 = r.top()
		var ex := {}
		var burning: bool = st(r, "burning") > 0.0 and r.living
		if _conducts(r):
			seeds.append(r)
			shock(r, power, info)
			ex.reaction = "conduct"
			if st(r, "wet") > 0.0 or _in_water(r):
				ex.mult = C.MULT.conduct
				combo.call("conduct", r, C.MULT.conduct)
		elif r.material == "wood" and st(r, "wet") <= 0.0:
			shock(r, power, info)
			if r.kind == "tree" or r.kind == "structure" or power >= 1.0:
				ex.split = true
				ex.reaction = "split"
				react.call("split", at, null)
			if ignite(r, power, info):
				react.call("ignite", at, null)
		elif r.material == "stone" or r.material == "crystal":
			ex.shatter = true
			ex.reaction = "shatter"
			react.call("shatter", at, null)
			burst("shatter_rock", at)
			r.call_on("shatter", info)
		else:
			shock(r, power, info)
		if st(r, "frozen") > 0.0 and r.material != "stone":
			set_st(r, "frozen", 0.0)
			ex.mult = C.MULT.shatter
			ex.shatter = true
			react.call("shatter", at, null)
			combo.call("shatter", r, C.MULT.shatter)
			r.call_on("shatter", info)
		elif burning:
			ex.mult = maxf(float(ex.get("mult", 1.0)), C.MULT.overload)
			ex.reaction = "overload"
			combo.call("overload", r, C.MULT.overload)
			over.append(r)
		_hit(r, "thunder", power, _hinfo(info, "thunder", power, ex))
	# 爆燃: lightning through something burning bursts it
	for r in over:
		_overload(r, power, info)
	# a strike on open water runs through everything standing in it nearby
	if water:
		var near := _each(pos.x, pos.z, C.CHAIN_RANGE + 2.0)
		near.append_array(_foes(pos.x, pos.z, C.CHAIN_RANGE + 2.0))
		for o in near:
			if hit_set.has(o) or o.immune.has("thunder") or not _in_water(o):
				continue
			if Vector2(o.pos.x - pos.x, o.pos.z - pos.z).length() - o.radius > C.CHAIN_RANGE:
				continue
			hit_set[o] = true
			seeds.append(o)
			chained.append(o)
			links.append([pos, o.top()])
			shock(o, power * 0.8, info)
			if o.living:
				combo.call("conduct", o, C.MULT.conduct)
			_hit(o, "thunder", power * 0.8, _hinfo(info, "thunder", power * 0.8, {"reaction": "conduct", "chain": 1, "mult": C.MULT.conduct}))
	# conduction: hop between conductors within CHAIN_RANGE
	var queue: Array = []
	for r in seeds:
		queue.append([r, 0])
	var qi := 0
	while qi < queue.size() and chained.size() < C.CHAIN_MAX:
		var a = queue[qi][0]
		var depth: int = queue[qi][1]
		qi += 1
		var near := _each(a.pos.x, a.pos.z, C.CHAIN_RANGE)
		near.append_array(_foes(a.pos.x, a.pos.z, C.CHAIN_RANGE))
		for b in near:
			if hit_set.has(b) or b.immune.has("thunder") or not _conducts(b) or chained.size() >= C.CHAIN_MAX:
				continue
			var d: float = a.top().distance_to(b.top()) - a.radius - b.radius
			if d > C.CHAIN_RANGE:
				continue
			hit_set[b] = true
			chained.append(b)
			queue.append([b, depth + 1])
			links.append([a.top(), b.top()])
			var p := power * maxf(0.4, 0.85 - depth * 0.08)
			var soaked := st(b, "wet") > 0.0 or _in_water(b)
			shock(b, p, info)
			if soaked:
				combo.call("conduct", b, C.MULT.conduct)
			_hit(b, "thunder", p, _hinfo(info, "thunder", p, {"reaction": "conduct", "chain": depth + 1, "mult": C.MULT.conduct if soaked else 1.0}))
	hits.append_array(chained)
	var fx = G.sys("fx")
	if fx and fx.has_method("bolt"):
		for l in links:
			fx.bolt(l[0], l[1], {"color": Color("aee4ff"), "branches": 1, "dur": 0.35})
	if not links.is_empty():
		var flat := []
		for l in links:
			flat.append([l[0].x, l[0].y, l[0].z, l[1].x, l[1].y, l[1].z])
		react.call("conduct", pos, {"links": flat, "chain": chained.size()})
		sfx("thunder_chain", pos)
	last_chain = {"links": links, "reactors": chained, "t": time}


## a burning thing struck by lightning bursts: fire leaps to hostile living things within 3.6 m
func _overload(r, power: float, info: Dictionary) -> void:
	var at: Vector3 = r.top()
	var team: String = str(info.get("team", "neutral"))
	var near := _each(r.pos.x, r.pos.z, 4.0)
	near.append_array(_foes(r.pos.x, r.pos.z, 4.0))
	for o in near:
		if o == r or o.dead or st(o, "burning") > 0.0 or not o.living or (team != "neutral" and o.team == team):
			continue
		if Vector2(o.pos.x - r.pos.x, o.pos.z - r.pos.z).length() - o.radius > 3.6:
			continue
		if st(o, "wet") > 0.0:
			set_st(o, "wet", 0.0)
			o.call_on("dry")
			burst("steam", o.top())
			continue
		ignite(o, 0.9, {"source": info.get("source"), "team": team, "overload": true})
	burst("explosion", at, {"color": color_of("fire"), "scale": 0.55, "power": 0.8})
	var fx = G.sys("fx")
	if fx and fx.has_method("bolt"):
		fx.bolt(at, at + Vector3(randf_range(-1.5, 1.5), 1.5, randf_range(-1.5, 1.5)), {"color": Color("ffb070"), "branches": 2, "dur": 0.25, "width": 0.12})
	push(at, 3.6, 5.0 * power, 0.5, team)
	sfx("explosion_small", at, 0.7)


## A raw blast (steam explosion, tidal splash …): every hostile living reactor within R gets o.damage × o.mult.
## o: {element, team, source, damage, mult, reaction, impulse, soak, up, power} -> count
func blast(pos: Vector3, R: float, o: Dictionary = {}) -> int:
	var team: String = str(o.get("team", "neutral"))
	var n := 0
	var el: String = str(o.get("element", "fire"))
	var power := float(o.get("power", 1.0))
	for r in query_all(pos, R):
		if r.dead or not (r.living or r.kind == "creature") or (team != "neutral" and r.team == team):
			continue
		if o.get("soak", false):
			soak(r, 3.0)
		n += 1
		_hit(r, el, power, _hinfo({"source": o.get("source"), "team": team, "damage": float(o.get("damage", 20.0)), "fusion": true,
			"kind": "fusion"}, el, power, {"mult": float(o.get("mult", 1.0)), "reaction": o.get("reaction")}))
	if o.get("impulse"):
		push(pos, R + 1.0, float(o.impulse), float(o.get("up", 0.6)), team)
	return n


## emit element:combo and note it in her 元素笔记 when she caused it
func combo_emit(id: String, pos: Vector3, o: Dictionary = {}) -> void:
	var c = C.COMBOS.get(id)
	if c == null:
		return
	var team: String = str(o.get("team", "neutral"))
	stats_n.combos += 1
	G.emit("element:combo", {"id": id, "kind": c.kind, "els": c.els, "pos": pos, "team": team, "mult": float(o.get("mult", c.get("mult", 1.0))),
		"count": int(o.get("count", 1)), "big": bool(o.get("big", c.get("big", false))), "quiet": bool(o.get("quiet", false))})
	if team == "player":
		_discover(id, pos)


func _discover(id: String, pos: Vector3) -> void:
	var first := not notes.has(id)
	notes[id] = mini(99999, int(notes.get(id, 0)) + 1)
	if first:
		var total := 0
		for k in C.COMBOS:
			if notes.has(k):
				total += 1
		G.emit("element:discovered", {"id": id, "pos": pos, "total": total, "of": C.COMBOS.size()})


# =================================================================================================================
# trees (craft owns them): blows go to craft.tree_hit, fire catches them as short-lived reactors
# =================================================================================================================
const TREE_CAP := 40


func _trees(element: String, pos: Vector3, radius: float, power: float, info: Dictionary, react: Callable) -> void:
	var cr = G.sys("craft")
	if cr == null or not cr.has_method("trees_near") or element == "moon":
		return
	var list = cr.trees_near(pos, radius)
	if not (list is Array) or list.is_empty():
		return
	for t in list:
		var tp: Vector3 = t.get("pos", pos)
		var o := {"team": info.get("team", "neutral"), "split": element == "thunder", "heavy": info.get("heavy", false), "blast": pos}
		if info.get("dir") is Vector3:
			o.dir = info.dir
		if cr.has_method("tree_hit"):
			cr.tree_hit(tp, element, power, o)
		if element == "thunder":
			react.call("split", tp + Vector3(0, 2, 0), null)
		if element == "fire" or (element == "thunder" and power >= 1.0):
			if randf() < minf(1.0, 0.8 * (0.6 + 0.6 * power)):
				_tree_ignite(t, power)
		elif element == "water" or element == "ice":
			var r = _tree_r.get(_tree_key(tp))
			if r != null:
				extinguish(r, info)


func _tree_key(p: Vector3) -> String:
	return "%d,%d" % [roundi(p.x * 2.0), roundi(p.z * 2.0)]


func _tree_ignite(t: Dictionary, power: float) -> void:
	var tp: Vector3 = t.get("pos", Vector3.ZERO)
	var k := _tree_key(tp)
	var r = _tree_r.get(k)
	if r == null:
		if _tree_r.size() >= TREE_CAP and not _forget_tree():
			return
		var h := float(t.get("height", 8.0))
		r = register({"kind": "tree", "material": "wood", "pos": tp, "radius": maxf(0.6, float(t.get("trunk_r", 0.4)) * 3.0),
			"height": h, "center": false, "on": {"burnout": _tree_burnt}})
		r.data = {"tree": t}
		_tree_r[k] = r
	ignite(r, power)


## Room for one more: the oldest that was put out, or was too wet to catch, is only a tree again. False when all of them burn.
func _forget_tree() -> bool:
	for k in _tree_r:
		var r = _tree_r[k]
		if st(r, "burning") <= 0.0:
			_tree_r.erase(k)
			unregister.call_deferred(r)
			return true
	return false


## Every burning tree within r of pos goes out.
func quench_trees(pos: Vector3, r: float) -> void:
	for t in _tree_r.values():
		if Vector2(t.pos.x - pos.x, t.pos.z - pos.z).length() < r:
			extinguish(t)


func _tree_burnt(r) -> void:
	var cr = G.sys("craft")
	if cr and cr.has_method("char_tree"):
		cr.char_tree(r.pos)
	_tree_r.erase(_tree_key(r.pos))
	unregister.call_deferred(r)


func _trees_catch(x: float, z: float, reach: float, p: float) -> void:
	var cr = G.sys("craft")
	if cr == null or not cr.has_method("trees_near"):
		return
	var list = cr.trees_near(Vector3(x, 0, z), reach)
	if not (list is Array):
		return
	for t in list:
		if _tree_r.has(_tree_key(t.get("pos", Vector3.ZERO))):
			continue
		if randf() < p:
			_tree_ignite(t, 0.6)


# =================================================================================================================
# wind and blasts on bodies (web G.physics.pushCone / explode)
# =================================================================================================================
var _sphere := SphereShape3D.new()
var _q := PhysicsShapeQueryParameters3D.new()


func _bodies_near(pos: Vector3, r: float) -> Array:
	var out := []
	var root: Node3D = G.world_root
	if root == null or not root.is_inside_tree():
		return out
	_sphere.radius = r
	_q.shape = _sphere
	_q.transform = Transform3D(Basis(), pos)
	_q.collide_with_areas = false
	_q.collision_mask = 0xFFFFFFFF & ~4   # not the debris layer (systems/physics pieces have no node and would crowd out props)
	for h in root.get_world_3d().direct_space_state.intersect_shape(_q, 64):
		var b = h.get("collider")
		if b is RigidBody3D and not out.has(b):
			out.append(b)
	return out


## radial push: bodies (mass-scaled), her (when not her own team). The impulse lands on the body's face toward the blast,
## above its centre of mass (systems/physics impulse): crates topple, barrels spin away; loose debris flies too.
func push(pos: Vector3, r: float, impulse: float, up := 0.5, team := "neutral") -> void:
	if not (impulse > 0.0):
		return
	var ph = G.sys("physics")
	for b in _bodies_near(pos, r):
		var d: Vector3 = b.global_position - pos
		var l := d.length()
		var k := 1.0 - minf(1.0, l / r)
		if k <= 0.0:
			continue
		var dir := (d / l if l > 1e-3 else Vector3.UP) + Vector3(0, up, 0)
		var J: Vector3 = dir.normalized() * impulse * k * minf(b.mass, 40.0)
		if ph and ph.has_method("impulse"):
			ph.impulse(b, J, pos)
		else:
			b.apply_central_impulse(J)
	if ph and ph.has_method("blast"):
		ph.blast(pos, r, impulse, up)
	if team != "player":
		var P = G.sys("player")
		if P and P.get("pos") is Vector3 and not P.get("dead"):
			var d: Vector3 = P.pos - pos
			var l := d.length()
			if l < r:
				var k := 1.0 - l / r
				var dir := (Vector3(d.x, 0, d.z).normalized() if l > 1e-3 else Vector3.ZERO) + Vector3(0, up, 0)
				P.vel += dir * impulse * k * 0.6


## cone push along dir (wind)
func push_cone(pos: Vector3, dir: Vector3, r: float, half_angle: float, impulse: float, team := "neutral") -> void:
	if not (impulse > 0.0):
		return
	var dn := dir.normalized()
	var ca := cos(half_angle)
	var ph = G.sys("physics")
	for b in _bodies_near(pos, r):
		var d: Vector3 = b.global_position - pos
		var l := d.length()
		if l > 1e-3 and d.dot(dn) / l < ca and l > 1.5:
			continue
		var k := 1.0 - minf(1.0, l / r)
		var J: Vector3 = (dn + Vector3(0, 0.25, 0)).normalized() * impulse * k * minf(b.mass, 40.0)
		if ph and ph.has_method("impulse"):
			ph.impulse(b, J, b.global_position - dn * 2.0)
		else:
			b.apply_central_impulse(J)
	if ph and ph.has_method("blast"):
		ph.blast(pos, r, impulse, 0.25, dn, ca)
	if team != "player":
		var P = G.sys("player")
		if P and P.get("pos") is Vector3 and not P.get("dead"):
			var d: Vector3 = P.pos + Vector3(0, 0.8, 0) - pos
			var l := d.length()
			if l < r and (l < 1.5 or d.dot(dn) / l >= ca):
				P.vel += dn * impulse * (1.0 - l / r) * 0.6


# =================================================================================================================
# light
# =================================================================================================================
## a light that counts for light_at (shade, lanterns); o: {pos, radius, intensity, duration, color, show}
func add_light(o: Dictionary = {}) -> Dictionary:
	var l := {"pos": o.get("pos", Vector3.ZERO), "radius": float(o.get("radius", 10.0)), "intensity": float(o.get("intensity", 1.0)),
		"duration": float(o.get("duration", INF)), "t": 0.0, "dead": false, "fade": 1.0, "h": null}
	if o.get("show", false):
		var fx = G.sys("fx")
		if fx and fx.has_method("light"):
			l.h = fx.light(l.pos, o.get("color", Color(1, 0.8, 0.5)), 2.0 * l.intensity, l.radius)
	_lights.append(l)
	return l


func remove_light(l) -> void:
	if l == null:
		return
	l.dead = true
	if l.h != null:
		l.h.remove()
		l.h = null
	_lights.erase(l)


func light_at(pos: Vector3) -> float:
	var L := 0.0
	var sky = G.sys("sky")
	if sky and sky.has_method("daylight_at"):
		L = float(sky.daylight_at(pos.x, pos.z))
	elif sky and sky.has_method("hour"):
		var h: float = sky.hour()
		L = clampf(1.0 - absf(h - 13.0) / 7.0, 0.0, 1.0)
	for l in _lights:
		var d: float = l.pos.distance_to(pos)
		if d >= l.radius:
			continue
		var k: float = 1.0 - d / l.radius
		k = k * k * (3.0 - 2.0 * k) * l.intensity * l.fade
		L = 1.0 - (1.0 - L) * (1.0 - minf(1.0, k))
	var heat := 0.0
	var H := C.HEAT_CELL
	var cx := floori(pos.x / H)
	var cz := floori(pos.z / H)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var h := fire.heat_at((cx + dx + 0.5) * H, (cz + dz + 0.5) * H)
			if h > 0.0:
				heat += h * (0.35 if (dx != 0 or dz != 0) else 1.0)
	if heat > 0.0:
		L = 1.0 - (1.0 - L) * (1.0 - minf(0.85, heat * 0.22))
	return clampf(L, 0.0, 1.0)


func heat_at(pos: Vector3) -> float:
	return fire.heat_at(pos.x, pos.z)


# =================================================================================================================
# her reactor (web player.js registerReactor)
# =================================================================================================================
var _burn_acc := 0.0


func _register_player() -> void:
	var P = G.sys("player")
	if P == null:
		return
	player_r = register({"kind": "creature", "material": "flesh", "team": "player", "living": true, "radius": 0.45, "height": 1.6,
		"get_pos": func(): return P.pos, "owner": P, "on": {
			"burn_tick": _player_burn,
			"freeze": func(r): P.set("stun_t", maxf(float(P.get("stun_t")), st(r, "frozen"))),
			"thaw": func(r): burst("shatter_ice", P.pos + Vector3(0, 1, 0), {"scale": 0.6}),
			"shock": _player_shock,
			"hit": _player_hit,
		}})
	player_r.self_spread = false


func _player_burn(r, dt) -> void:
	var P = G.sys("player")
	var own := time - own_fire_t < 14.0 and Vector2(P.pos.x - own_fire_pos.x, P.pos.z - own_fire_pos.z).length() < 16.0
	_burn_acc += (2.0 if own else 4.0) * float(dt)
	if _burn_acc >= 2.0:
		var d := _burn_acc
		_burn_acc = 0.0
		P.take_damage(d, {"element": "fire", "source": "burn", "dot": true})


func _player_shock(r, power, info) -> void:
	if info is Dictionary and info.get("team", "") == "player":
		return
	var P = G.sys("player")
	P.set("stun_t", maxf(float(P.get("stun_t")), 0.45))
	burst("spark", P.pos + Vector3(0, 1, 0), {"color": color_of("thunder")})


func _player_hit(r, element, power, h) -> void:
	if not (h is Dictionary) or h.get("team", "") == "player":
		return
	var P = G.sys("player")
	var base := float(h.damage) if h.get("damage") != null else 8.0 * float(power)
	var src = h.get("source")
	var from = null
	if src is Object and src.get("pos") is Vector3:
		from = src.pos
	elif h.get("pos") is Vector3:
		from = h.pos
	var knock := 7.0 * float(power) if element == "wind" else (5.0 * float(power) if element == "earth" else 0.0)
	P.take_damage(base * float(h.get("mult", 1.0)), {"element": element, "from": from, "knock": knock, "source": src})


## spells call this when she casts fire (her own burning then hurts 2 dps)
func note_own_fire(pos: Vector3) -> void:
	own_fire_t = time
	own_fire_pos = pos


# =================================================================================================================
# per frame
# =================================================================================================================
func _process(dt: float) -> void:
	if dt <= 0.0:
		return
	time += dt
	weather.update(dt)
	fire.update(dt)
	_update_reactors(dt)
	_update_lights(dt)
	floes.update(dt)
	fields.update(dt)
	_heat_t -= dt
	if _heat_t <= 0.0:
		_heat_t = 0.2
		_rebuild_heat()
	_active_t -= dt
	if _active_t <= 0.0:
		_active_t = 0.1
		_rebuild_active()


func _update_reactors(dt: float) -> void:
	for r in _movers:
		r.refresh()
		_hash_update(r)
	# creatures standing in burning grass
	_mover_t -= dt
	if _mover_t <= 0.0:
		_mover_t = 0.5
		if fire.count:
			for r in _movers:
				if st(r, "burning") > 0.0 or r.flammable <= 0.0 or st(r, "wet") > 0.0 or st(r, "frozen") > 0.0:
					continue
				if not fire.is_burning_at(r.pos.x, r.pos.z):
					continue
				var W = G.sys("world")
				if W and r.y0() - W.height_at(r.pos.x, r.pos.z) > 1.0:
					continue
				if randf() < r.flammable * 0.6:
					ignite(r, 0.5, {"source": "ground"})
			_foes_in_fire()
	# burning foes spread (combat ticks their timers and damage)
	_foe_spread_t -= dt
	if _foe_spread_t <= 0.0:
		_foe_spread_t = C.SPREAD_EVERY
		for r in _foe_r.values():
			if not r.dead and r.foe != null and is_instance_valid(r.foe) and not r.foe.get("dead") and st(r, "burning") > 0.0:
				r.refresh()
				_spread_from(r)
	_foe_gc_t -= dt
	if _foe_gc_t <= 0.0:
		_foe_gc_t = 5.0
		for k in _foe_r.keys():
			var r = _foe_r[k]
			if r.foe == null or not is_instance_valid(r.foe) or r.foe.get("dead"):
				_foe_r.erase(k)
	var done: Array = []
	for r in _active:
		if r.dead:
			done.append(r)
			continue
		if r.burning > 0.0:
			r.burn_age += dt
			if r.wet > 0.0 or weather.is_raining_at(r.pos.x, r.pos.z) or (_in_water(r) and r.y0() + r.height * 0.5 < _on_water_y(r.pos.x, r.pos.z)):
				extinguish(r, {"source": "water"})
				burst("steam", r.top())
			else:
				r.call_on("burn_tick", dt)
				r.burning -= dt
				if not r.living:
					r.fuel = r.burning
				if r.fx_h != null:
					r.fx_h.pos = r.top() + Vector3(0, r.height * 0.3, 0)
				if r.burning <= 0.0:
					if r.living:
						_stop_burn(r)
						r.call_on("extinguish", {"natural": true})
					else:
						_burnout(r)
				else:
					r.spread_t -= dt
					if r.spread_t <= 0.0:
						r.spread_t = C.SPREAD_EVERY
						_spread_from(r)
		if r.wet > 0.0:
			if weather.is_raining_at(r.pos.x, r.pos.z):
				r.wet = maxf(r.wet, 3.0)
			else:
				r.wet -= dt
				if r.wet <= 0.0:
					r.wet = 0.0
					r.call_on("dry")
		if r.frozen > 0.0:
			var hot: bool = r.burning > 0.0 or fire.heat_at(r.pos.x, r.pos.z) > 0.0
			r.frozen -= dt * (3.0 if hot else 1.0)
			if r.frozen <= 0.0:
				r.frozen = 0.001
				thaw(r)
		if r.shocked > 0.0:
			r.shocked = maxf(0.0, r.shocked - dt)
		if r.lit > 0.0:
			r.lit = maxf(0.0, r.lit - dt)
		if r.muddy > 0.0:
			r.muddy = maxf(0.0, r.muddy - dt)
		if r.chilled > 0.0:
			r.chilled = 0.0 if r.burning > 0.0 else maxf(0.0, r.chilled - dt)
		if r.burning <= 0.0 and r.wet <= 0.0 and r.frozen <= 0.0 and r.shocked <= 0.0 and r.lit <= 0.0 and r.muddy <= 0.0 and r.chilled <= 0.0:
			done.append(r)
	for r in done:
		_active.erase(r)
		r.active = false


## foes standing in burning grass catch (web: every mover reactor)
func _foes_in_fire() -> void:
	var cb = G.sys("combat")
	if cb == null or not (cb.get("enemies") is Array):
		return
	for foe in cb.enemies:
		if foe == null or not is_instance_valid(foe) or foe.get("dead"):
			continue
		var p = foe.get("pos")
		if not (p is Vector3) or not fire.is_burning_at(p.x, p.z):
			continue
		var r = foe_reactor(foe)
		if st(r, "burning") > 0.0 or r.flammable <= 0.0 or st(r, "wet") > 0.0 or st(r, "frozen") > 0.0:
			continue
		var W = G.sys("world")
		if W and r.y0() - W.height_at(p.x, p.z) > 1.0:
			continue
		if randf() < r.flammable * 0.6:
			ignite(r, 0.5, {"source": "ground"})


func _rebuild_heat() -> void:
	fire.rebuild_heat()
	for r in _active:
		if r.burning <= 0.0 or r.dead:
			continue
		fire.add_heat(r.pos.x, r.y0() + r.height * 0.4, r.pos.z, minf(5.0, 0.6 + r.radius * r.height * 0.35))


func _update_lights(dt: float) -> void:
	for i in range(_lights.size() - 1, -1, -1):
		var l: Dictionary = _lights[i]
		l.t += dt
		if l.duration != INF:
			var left: float = l.duration - l.t
			l.fade = minf(1.0, left / 1.2)
			if l.h != null:
				l.h.energy = 2.0 * l.intensity * maxf(0.0, l.fade)
			if left <= 0.0:
				remove_light(l)


# =================================================================================================================
# wind / weather / fields pass-throughs (docs/systems/magic.md)
# =================================================================================================================
func wind_at(pos: Vector3) -> Vector3:
	return weather.wind_at(pos)


func visual_wind_at(pos: Vector3) -> Vector3:
	return weather.visual_wind_at(pos)


func breeze() -> Vector3:
	return weather.breeze


func add_wind(o: Dictionary) -> Dictionary:
	return weather.add_wind(o)


func add_rain(x: float, z: float, r := 18.0, duration := 20.0, o: Dictionary = {}) -> Dictionary:
	var zone := weather.rain(x, z, r, duration)
	if o.has("mood"):
		zone.mood = o.mood
	return zone


func rain_at(x: float, z: float) -> Dictionary:
	return weather.zone_at(x, z)


func is_raining_at(x: float, z: float) -> bool:
	return weather.is_raining_at(x, z)


func field_at(pos: Vector3, kind := "") -> Dictionary:
	return fields.at(pos, kind)


func fields_near(pos: Vector3, r: float) -> Array:
	return fields.near(pos, r)


func add_field(kind: String, pos: Vector3, r: float, o: Dictionary = {}):
	return fields.add(kind, pos.x, pos.z, r, o)


func remove_field(f) -> void:
	fields.remove(f)


func concealed_at(pos: Vector3) -> bool:
	return fields.concealed_at(pos)


## let an element touch the ground without the rest of apply() (a rising rock pillar)
func touch_ground(element: String, pos: Vector3, radius := 2.0, power := 1.0, info: Dictionary = {}) -> int:
	return fields.on_apply(element, pos, radius, power, info)


func ignite_ground(pos: Vector3, r := 1.0, power := 1.0) -> int:
	return fire.ignite(pos.x, pos.z, r, power)


func extinguish_ground(pos: Vector3, r := 1.0) -> int:
	return fire.extinguish(pos.x, pos.z, r)


func wet_ground(pos: Vector3, r: float, sec := C.FIRE_WET_GROUND) -> void:
	fire.wet(pos.x, pos.z, r, sec)


func burning_at(pos: Vector3) -> bool:
	return fire.is_burning_at(pos.x, pos.z)


func can_burn_at(pos: Vector3) -> bool:
	return fire.eligible(pos.x, pos.z)


func add_floe(pos: Vector3, r := 4.0, life := 30.0):
	return floes.freeze(pos.x, pos.z, r, life)


func freeze_water(pos: Vector3, r := 4.0, life := 30.0):
	return floes.freeze(pos.x, pos.z, r, life)


func floe_at(pos: Vector3) -> Dictionary:
	return floes.at(pos.x, pos.z)


# ---- destruction (systems/elements/destruction.gd) -----------------------------------------------------------------
func deform(x: float, z: float, r: float, amount: float, o: Dictionary = {}) -> Dictionary:
	if destruction and destruction.has_method("deform"):
		return destruction.deform(x, z, r, amount, o)
	return {}


func carve(x: float, z: float, r: float, amount: float, rim: float, cap: float) -> Dictionary:
	if destruction and destruction.has_method("carve"):
		return destruction.carve(x, z, r, amount, rim, cap)
	return {}


func scars() -> Array:
	return destruction.scars() if destruction and destruction.has_method("scars") else []


func uncarve(x: float, z: float, r: float, k: float) -> int:
	return destruction.uncarve(x, z, r, k) if destruction and destruction.has_method("uncarve") else 0


var burns: Array:
	get:
		return destruction.burns if destruction and "burns" in destruction else []


func unburn(x: float, z: float, r: float, level := 0.0) -> int:
	var n: int = destruction.unburn(x, z, r, level) if destruction and destruction.has_method("unburn") else 0
	var fx = G.sys("fx")
	if fx and fx.has_method("unmark") and level <= 0.0:
		fx.unmark(x, z, r)
	return n


var ponds: Array:
	get:
		return destruction.ponds if destruction and "ponds" in destruction else []


## scorched ground: the event (systems/marks paints the land's mark map from it, destruction notes the burns list for
## the rewind); without a mark map an fx ground decal stands in
func scorch(x: float, z: float, r: float, kind := "burn", s := 1.0) -> void:
	var mk = G.sys("marks")
	var fx = G.sys("fx")
	if not (mk and mk.has_method("paint")) and fx and fx.has_method("mark"):
		fx.mark(x, z, r, kind, s)
	G.emit("terrain:scorch", {"x": x, "z": z, "r": r, "kind": kind, "s": s, "source": "elements"})   # destruction notes burns from this


## craters, heaps, ponds and burns for the save (the save system calls these; stamps live in destruction's own dict)
func save_state() -> Dictionary:
	return destruction.save_state() if destruction and destruction.has_method("save_state") else {}


func load_state(d: Dictionary) -> void:
	if destruction and destruction.has_method("load_state"):
		destruction.load_state(d)


## the save system writes: craters, heaps, ponds and burns go into state.magicTerrain (the web keeps its own
## spellScars / destruction fields in another shape, so the client uses a key of its own)
func _on_save_collect(st) -> void:
	if st is Dictionary and destruction:
		st["magicTerrain"] = save_state()


## the journey begins (systems/save/flow.gd): a loaded journey gets its craters back, a new one starts unscarred;
## the combo notes follow the (possibly fresh) save state
func start(loaded: bool) -> void:
	var st := state()
	if st.get("elementNotes") is Dictionary:
		notes = st.elementNotes
	else:
		notes = {}
		st["elementNotes"] = notes
	if destruction == null or not destruction.has_method("scars"):
		return
	var d = st.get("magicTerrain") if loaded else null
	if d is Dictionary:
		load_state(d)
	elif not destruction.scars().is_empty() or not destruction.burns.is_empty():
		load_state({})


# ---- small helpers used by every magic file ------------------------------------------------------------------------
func color_of(el: String) -> Color:
	return ELEMENT_COLORS.get(el, Color.WHITE)


func burst(name: String, pos: Vector3, o: Dictionary = {}) -> void:
	var fx = G.sys("fx")
	if fx and fx.has_method("burst"):
		fx.burst(name, pos, o)


func flash(pos: Vector3, color: Color, energy := 4.0, dur := 0.25, rng := 12.0) -> void:
	var fx = G.sys("fx")
	if fx and fx.has_method("flash"):
		fx.flash(pos, color, energy, dur, rng)


func sfx(name: String, pos: Vector3, vol := 1.0, pitch := 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx") and a.has_method("has") and a.has(name):
		a.sfx(name, {"pos": pos, "vol": vol, "pitch": pitch})


func hitstop(sec: float) -> void:
	var cb = G.sys("combat")
	if cb and cb.has_method("hitstop"):
		cb.hitstop(sec)


func clear() -> void:
	for r in _active.keys():
		if r.burning > 0.0:
			_stop_burn(r)
		r.burning = 0.0
		r.wet = 0.0
		r.frozen = 0.0
		r.shocked = 0.0
		r.lit = 0.0
		r.muddy = 0.0
		r.chilled = 0.0
		r.active = false
	_active.clear()
	_active_list.clear()
	burning_count = 0
	fire.clear()
	weather.clear()
	floes.clear()
	fields.clear()
	for l in _lights.duplicate():
		remove_light(l)
	if destruction and destruction.has_method("clear"):
		destruction.clear()


func stats() -> Dictionary:
	return {"reactors": _all.size(), "active": _active.size(), "burning": burning_count, "cells": fire.count,
		"rain": weather.zones.size(), "wind": weather.fields.size(), "floes": floes.floes.size(), "lights": _lights.size(),
		"fields": fields.list.size(), "foes": _foe_r.size(), "applies": stats_n.applies, "reactions": stats_n.reactions, "combos": stats_n.combos}
