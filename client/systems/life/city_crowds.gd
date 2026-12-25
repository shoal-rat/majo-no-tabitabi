extends RefCounted
## city_crowds — townsfolk of the City of Magic (web src/world/life/city-crowds.js) and the gate / market residents
## (web src/world/builders/mage-folk.js), drawn through the same instanced bodies as the flyers.
## Townsfolk: life is up high — most stand on balconies / terraces / bridges / ramparts (rail lean, chats in pairs,
## calling out, waving at a broom or at her, looking up, turning to a witch who lands beside them); few in the dim
## streets: walkers on the exported street lines (never into a blocked cell of the 2 m walk grid; sidestep / stop for
## her; pause to look up at a low broom) and browsers at the shop fronts. Folk far from her or behind the camera move
## to balconies 20-70 m ahead of where she looks / streets / shop fronts near her (one move per 0.5 s, never someone
## the camera can see). Residents: ten people with parts to play near the gate and the market (strollers, a talking
## pair at a shop front, an old witch watching the brooms), drawn within 88 m.

const Bodies := preload("res://systems/life/city_bodies.gd")
## the module's own dice: the global randf() stream stays the game's (seeded tests, combat, spar)
static var rng := RandomNumberGenerator.new()
const Plan := preload("res://systems/life/city_plan.gd")
const Flyers := preload("res://systems/life/city_flyers.gd")

const M_BALCONY := 0
const M_WALK := 1
const M_PAUSE := 2
const M_SHOP := 3
const M_STAND := 4
const MODE_NAMES := ["balcony", "walk", "pause", "shop", "stand"]
const SEAT_CLIPS := [Bodies.RAIL, Bodies.RAIL, Bodies.IDLE, Bodies.CALL]
const SHOP_CLIPS := [Bodies.IDLE, Bodies.TALK, Bodies.LISTEN]
const PAIR_CLIPS := [Bodies.TALK, Bodies.LISTEN]
const RAIL_CLIPS := [Bodies.RAIL, Bodies.RAIL, Bodies.IDLE, Bodies.CALL, Bodies.TALK]
const STAND_CLIPS := [Bodies.IDLE, Bodies.TALK, Bodies.LISTEN, Bodies.IDLE]

const HAIR_HEX := ["#2b2320", "#4a3326", "#7a5232", "#b88a52", "#d9c08a", "#8c3b2a", "#55463c", "#cfcac2"]
const DRESS_HEX := ["#c9b48a", "#a8553f", "#6f7f5a", "#5b6f8f", "#8a5a6e", "#d6c7a6", "#7d6450", "#3e5568"]
const COAT_HEX := ["#5a4636", "#3f4a3c", "#2f3a52", "#6b5a43", "#4a3d48", "#7a6a56"]
const TRIM_HEX := ["#e8dfcc", "#c9a24f", "#9e3b35", "#3d5f8c", "#f0ebe0"]
const ROBE_HEX := ["#1f2130", "#3b2a55", "#2a3d63", "#5a2534", "#2e4a3e", "#e2dccf"]

## mage-folk.js residents. palette slots: [robe (skirt / coat / robe), hat (a townswoman's shawl), hair, trim (sash / ribbon)]
const RES_LOOKS := {
	"traveller": [1, "#2f3f73", "#2a385f", "#7a5232", "#d6b35f"],
	"apprentice": [0, "#23212b", "#23212b", "#4a3326", "#a33a35"],
	"elder": [2, "#3b2a4f", "#33264a", "#e8e4dc", "#d8b866"],
	"marketA": [3, "#a8553f", "#4f6b63", "#7a5232", "#e8dfcc"],
	"marketB": [3, "#5b6f8f", "#d9c08a", "#2b2320", "#c9a24f"],
	"marketC": [3, "#6f7f5a", "#8a5a6e", "#b88a52", "#f0ebe0"],
	"merchant": [4, "#6b5a43", "#6b5a43", "#4a3326", "#9e3b35"],
	"townsman": [4, "#2f3a52", "#2f3a52", "#55463c", "#e8dfcc"],
	"carter": [4, "#3f4a3c", "#3f4a3c", "#8c3b2a", "#c9a24f"],
}
## [x, z (from the city centre CITY), heading, stretch (m, 0 = stands), look, role, hatless], by importance
const RES_PAIR := [16.0, 17.3, 0.0]
const RESIDENTS := [
	[3.0, 19.5, PI / 2, 4.5, "marketA", "stroll", 1],
	[16.0, 17.3, 0.0, 0.0, "merchant", "talk", 1],
	[16.0, 18.55, PI, 0.0, "marketB", "listen", 1],
	[2.0, 62.5, 0.0, 2.2, "traveller", "stroll", 0],
	[4.5, 1.5, -PI / 2, 0.0, "elder", "watch", 0],
	[20.0, -11.3, PI / 2, 3.5, "marketC", "stroll", 1],
	[-26.0, -6.0, 0.105, 3.5, "townsman", "stroll", 1],
	[-40.0, -13.0, -1.62, 4.0, "apprentice", "stroll", 0],
	[-50.0, 18.2, 1.45, 4.0, "carter", "stroll", 1],
	[11.0, -9.3, 0.0, 0.0, "marketA", "idle", 1],
]
const CITY := Vector3(-2160, 30, -520)   # web journey-map CITY
const ROOM := 0.85          # m between two people when one walks past the other
const ROOM_HER := 1.3       # … and past her
const ASIDE := 2.1          # m at most off the street's line


## Somebody on foot along a line: how far aside of it, where to, when to look again who is in the way.
class Walker:
	extends Bodies.Agent
	var lat := 0.0
	var lat_t := 0.0
	var look_t := 0.0
	var held := 0.0          # s without a way past somebody


class Folk:
	extends Walker
	var kind := "adult"
	var mode := M_BALCONY
	var t := 0.0
	var v := 0.0
	var street := PackedVector2Array()
	var si := 0
	var dir := 1
	var ui := 0.0
	var chk := 0.0
	var partner = null       # Folk
	var perch: Plan.Perch = null
	var home := Vector3.ZERO
	var has_home := false
	var cd := 0.0
	var carry := false
	var reloc_t := -1.0
	var rate := 1.0


class Resident:
	extends Walker
	var i := 0
	var role := "idle"
	var range := 0.0
	var heading := 0.0
	var hx := 0.0
	var hz := 0.0
	var cx := 0.0
	var cz := 0.0
	var look := ""
	var u := 0.0
	var dir := 1.0
	var mode := "stand"
	var t := 0.0
	var yaw_t := 0.0
	var speed := 0.82


var st: Flyers
var plan: Plan
var pool: Bodies.Pool
var world = null
var folk: Array = []
var residents: Array = []
var _balc: Array = []
var _reloc := 0.0
var _stand := PackedVector3Array()    # where people stand about on foot: residents at their posts, browsers, everybody's cast
var _sides := PackedVector2Array()    # who is in a walker's way: (how far to the side, room to leave)
var _hair: Array
var _dress: Array
var _coat: Array
var _trim: Array
var _robe: Array


func setup(p_st: Flyers, dens: float, tier: float) -> void:
	st = p_st
	plan = st.plan
	pool = st.pool
	world = G.sys("world")
	_hair = Flyers._lin_list(HAIR_HEX)
	_dress = Flyers._lin_list(DRESS_HEX)
	_coat = Flyers._lin_list(COAT_HEX)
	_trim = Flyers._lin_list(TRIM_HEX)
	_robe = Flyers._lin_list(ROBE_HEX)
	for p in plan.perches:
		if (p as Plan.Perch).kind != "pad":
			_balc.append(p)
	var counts := folk_counts(dens)
	_spawn_residents(resident_count(tier))
	_see_who_stands()
	_spawn_balconies(counts.balcony)
	_spawn_walkers(counts.walk)
	_spawn_shops(counts.shop)


static func folk_counts(dens: float) -> Dictionary:
	return {"balcony": maxi(1, int(round(50 * dens))), "walk": maxi(1, int(round(16 * dens))), "shop": maxi(1, int(round(14 * dens)))}


## web FOLK_N: low 7, med 8, high (and ultra) all ten.
static func resident_count(tier: float) -> int:
	return 7 if tier < 0.5 else (8 if tier < 0.9 else RESIDENTS.size())


func _gy(x: float, z: float) -> float:
	return world.height_at(x, z) if world else plan.ground


func _agent(kind: String) -> Folk:
	var a := Folk.new()
	a.id = st.new_id()
	a.kind = kind
	a.scale = Flyers.rnd(0.95, 1.04)
	var r := rng.randf()
	var pal: Array
	if kind == "kid":
		a.body = 3 if pool.has_body(3) and r < 0.5 else 0
		a.scale = Flyers.rnd(0.68, 0.76)
		a.flags = 1
		pal = [Flyers.pick(_dress), Flyers.pick(_dress), Flyers.pick(_hair), Flyers.pick(_trim)]
	elif r < 0.34 and pool.has_body(3):
		a.body = 3
		pal = [Flyers.pick(_dress), Flyers.pick(_dress), Flyers.pick(_hair), Flyers.pick(_trim)]
	elif r < 0.62 and pool.has_body(4):
		a.body = 4
		pal = [Flyers.pick(_coat), Flyers.pick(_coat), Flyers.pick(_hair), Flyers.pick(_trim)]
		a.scale = Flyers.rnd(1.0, 1.06)
	else:
		a.body = 1 if pool.has_body(1) and r < 0.8 else (0 if pool.has_body(0) else 2)
		var robe: Color = Flyers.pick(_robe)
		pal = [robe, robe * 0.9, Flyers.pick(_hair), Flyers.pick(_trim)]
		a.flags = 1 if rng.randf() < 0.45 else 0
	if not pool.has_body(a.body):
		for b in 5:
			if pool.has_body(b):
				a.body = b
				break
	pool.set_palette(a.id, pal[0], pal[1], pal[2], pal[3])
	a.clip_t = Flyers.rnd(0.0, 3.0)
	a.t = Flyers.rnd(2.0, 10.0)
	a.chk = Flyers.rnd(0.0, 1.5)
	a.cd = Flyers.rnd(0.0, 6.0)
	folk.append(a)
	return a


# ---- balconies, terraces, bridges and the rampart walk ------------------------------------------------------------
## A free perch near the focus (20-70 m in front of where she looks first), or anywhere when nothing is free near her.
func _near_perch(lo: float, hi: float) -> Plan.Perch:
	var best: Plan.Perch = null
	var bd := 1e9
	var sy := sin(st.cyaw)
	var cy := cos(st.cyaw)
	for k in 40:
		var p: Plan.Perch = Flyers.pick(_balc)
		if p == null or p.busy > 0 or p.claim > st.time or Plan.in_keep(st.keep, p.x, p.y, p.z, 5.0):
			continue
		var d := Vector2(p.x - st.fx, p.z - st.fz).length()
		if d < lo:
			continue
		var fw := (p.x - st.fx) * sy + (p.z - st.fz) * cy
		var sc := absf(fw - 42.0) + rng.randf() * 40.0 + (150.0 if fw < 0.0 else 0.0) if d < hi else d + 1e4
		if sc < bd:
			bd = sc
			best = p
	return best


func _seat(a: Folk, p: Plan.Perch, k: int, pair: bool) -> void:
	var off := (0.55 if pair else 0.0) if k == 0 else -0.55
	var kk := minf(1.0, p.w / 2.4)
	var x := p.x - sin(p.face) * 0.4 + cos(p.face) * off * kk
	var z := p.z - cos(p.face) * 0.4 - sin(p.face) * off * kk
	a.x = x
	a.y = p.y
	a.z = z
	a.yaw = p.face
	a.perch = p
	p.busy += 1
	p.folk += 1
	a.home = Vector3(x, p.y, z)
	a.has_home = true
	a.t = Flyers.rnd(4.0, 14.0)
	a.set_clip(Bodies.TALK if a.partner != null else Flyers.pick(SEAT_CLIPS))


func _spawn_balconies(n_bal: int) -> void:
	n_bal = mini(n_bal, _balc.size() * 2)
	var i := 0
	while i < n_bal:
		var p := _near_perch(0.0, 160.0)
		if p == null:
			break
		var pair := rng.randf() < 0.45 and i < n_bal - 1
		var a := _agent("kid" if rng.randf() < 0.12 else "adult")
		a.mode = M_BALCONY
		i += 1
		var b: Folk = null
		if pair:
			b = _agent("adult")
			b.mode = M_BALCONY
			a.partner = b
			b.partner = a
			i += 1
		_seat(a, p, 0, pair)
		if b:
			_seat(b, p, 1, true)


## Move balcony folk far behind her (and out of sight) to free balconies near her; one move per tick.
func _relocate(cam: Vector3) -> void:
	var sy := sin(st.cyaw)
	var cy := cos(st.cyaw)
	for f in folk:
		var a: Folk = f
		if a.mode != M_BALCONY or (a.partner != null and (a.partner as Folk).reloc_t == st.time):
			continue
		var dfa := Vector2(a.x - st.fx, a.z - st.fz).length()
		var behind := (a.x - cam.x) * sy + (a.z - cam.z) * cy < -15.0
		if dfa < 190.0 and not (behind and dfa > 45.0):
			continue
		var b: Folk = a.partner
		# never pop someone the camera can see: only those behind it, or far off
		if not behind and (Vector3(a.x, a.y, a.z).distance_to(cam) < 110.0 or (b != null and Vector3(b.x, b.y, b.z).distance_to(cam) < 110.0)):
			continue
		var p := _near_perch(18.0, 110.0)
		if p == null:
			return
		_unseat(a)
		if b != null:
			_unseat(b)
		_seat(a, p, 0, b != null)
		if b != null:
			_seat(b, p, 1, true)
		return


func _unseat(a: Folk) -> void:
	a.perch.busy = maxi(0, a.perch.busy - 1)
	a.perch.folk = maxi(0, a.perch.folk - 1)
	a.s = 0.0
	a.reloc_t = st.time


# ---- streets and shop fronts ------------------------------------------------------------------------------------
## A spot on a street line (not blocked, not in a zone, inside the walls); near > 0: 25..near m from the focus.
func _street_spot(near := 0.0) -> Array:
	for k in (40 if near > 0.0 else 20):
		var s: PackedVector2Array = Flyers.pick(plan.streets) if plan.streets.size() > 0 else PackedVector2Array()
		if s.size() < 2:
			return []
		var i := rng.randi() % (s.size() - 1)
		var f := rng.randf()
		var x := s[i].x + (s[i + 1].x - s[i].x) * f
		var z := s[i].y + (s[i + 1].y - s[i].y) * f
		if plan.blocked(x, z) or Plan.in_keep(st.keep, x, 0.0, z, 3.0) or not plan.in_city(x, z) or _taken(x, z):
			continue
		if near > 0.0:
			var d := Vector2(x - st.fx, z - st.fz).length()
			if d < 25.0 or d > near:
				continue
		return [s, i, f, x, z]
	return []


func _spawn_walkers(n: int) -> void:
	for k in n:
		if plan.streets.is_empty():
			break
		var sp := _street_spot(260.0)
		if sp.is_empty():
			sp = _street_spot()
		if sp.is_empty():
			break
		var a := _agent("kid" if rng.randf() < 0.18 else "adult")
		a.x = sp[3]
		a.z = sp[4]
		a.y = _gy(a.x, a.z)
		a.mode = M_WALK
		a.street = sp[0]
		a.si = sp[1]
		a.ui = sp[2]
		a.dir = 1 if rng.randf() < 0.5 else -1
		a.v = Flyers.rnd(1.9, 2.4) if a.kind == "kid" else Flyers.rnd(0.85, 1.25)
		a.lat = Flyers.rnd(-1.3, 1.3)
		a.lat_t = a.lat
		a.carry = a.kind != "kid" and rng.randf() < 0.2
		a.set_clip(Bodies.JOG if a.kind == "kid" else (Bodies.CARRY if a.carry else Bodies.WALK))


func _spawn_shops(n: int) -> void:
	for k in n:
		var x: float
		var z: float
		var face: float
		if plan.shops.size() > 0:
			var s: Vector3 = Flyers.pick(plan.shops)
			face = s.z
			var out_ := Flyers.rnd(1.4, 2.4)
			var side := Flyers.rnd(-1.5, 1.5)
			x = s.x + sin(face) * out_ + cos(face) * side
			z = s.y + cos(face) * out_ - sin(face) * side
		else:
			var sp := _street_spot()
			if sp.is_empty():
				break
			x = sp[3]
			z = sp[4]
			face = Flyers.rnd(0.0, TAU)
		if plan.blocked(x, z) or Plan.in_keep(st.keep, x, 0.0, z, 3.0) or _taken(x, z):
			continue
		var a := _agent("adult")
		a.x = x
		a.z = z
		a.y = _gy(x, z)
		a.yaw = face + PI
		a.mode = M_SHOP
		a.home = Vector3(x, a.y, z)
		a.has_home = true
		a.set_clip(Flyers.pick(SHOP_CLIPS))


func _relocate_walker(cam: Vector3) -> void:
	var sy := sin(st.cyaw)
	var cy := cos(st.cyaw)
	for f in folk:
		var a: Folk = f
		var behind := (a.x - cam.x) * sy + (a.z - cam.z) * cy < -15.0
		if a.mode == M_SHOP and plan.shops.size() > 0 and (Vector2(a.x - st.fx, a.z - st.fz).length() > 200.0 or behind) and Vector2(a.x - cam.x, a.z - cam.z).length() > 30.0:
			for k in 40:
				var sh: Vector3 = Flyers.pick(plan.shops)
				var d := Vector2(sh.x - st.fx, sh.y - st.fz).length()
				var fw := (sh.x - st.fx) * sy + (sh.y - st.fz) * cy
				if d < 15.0 or d > 110.0 or fw < 8.0:
					continue
				var o1 := Flyers.rnd(1.4, 2.4)
				var o2 := Flyers.rnd(1.4, 2.4)
				var x := sh.x + sin(sh.z) * o1
				var z := sh.y + cos(sh.z) * o2
				if plan.blocked(x, z) or Plan.in_keep(st.keep, x, 0.0, z, 3.0) or _taken(x, z):
					continue
				a.x = x
				a.z = z
				a.y = _gy(x, z)
				a.yaw = sh.z + PI
				a.home = Vector3(x, a.y, z)
				a.s = 0.0
				return
		if a.mode != M_WALK and a.mode != M_PAUSE:
			continue
		if Vector2(a.x - st.fx, a.z - st.fz).length() < 200.0 or Vector2(a.x - cam.x, a.z - cam.z).length() < 90.0:
			continue
		var sp := _street_spot(160.0)
		if sp.is_empty():
			return
		a.street = sp[0]
		a.si = sp[1]
		a.ui = sp[2]
		a.x = sp[3]
		a.z = sp[4]
		a.y = _gy(a.x, a.z)
		a.s = 0.0
		a.dir = 1 if rng.randf() < 0.5 else -1
		return


# ---- room for one another -------------------------------------------------------------------------------------------
func _see_who_stands() -> void:
	_stand.clear()
	for r: Resident in residents:
		if r.role != "stroll":
			_stand.append(Vector3(r.x, r.y, r.z))
	for a: Folk in folk:
		if a.mode == M_SHOP or a.mode == M_STAND:
			_stand.append(Vector3(a.x, a.y, a.z))
	var cast = G.sys("cast")
	var byways = G.sys("byways")
	var errands = G.sys("errands")
	for list in [cast.list if cast else null, byways.people.npcs.list if byways and byways.people else null,
			errands.travellers.list if errands and errands.travellers else null]:
		if list == null:
			continue
		for n in list:
			if n.actor != null and absf(n.pos.x - CITY.x) < 400.0 and absf(n.pos.z - CITY.z) < 400.0:
				_stand.append(n.pos)


func _taken(x: float, z: float) -> bool:
	for p in _stand:
		if absf(p.x - x) < 1.0 and absf(p.z - z) < 1.0:
			return true
	for a: Folk in folk:
		if a.mode != M_BALCONY and absf(a.x - x) < 1.0 and absf(a.z - z) < 1.0:
			return true
	return false


## a walks at v along (fx, fz); (nx, nz) is the line's side. Whoever stands or comes along within a few steps is given room, on
## the side that is nearer (the right one when it is all the same, so that two who meet part) and not walled in. -> her
## pace: v, or 0 while there is no way past.
func _pass(a: Walker, fx: float, fz: float, nx: float, nz: float, v: float, dt: float) -> float:
	a.look_t -= dt
	if a.look_t > 0.0:
		return v if a.held == 0.0 else 0.0
	a.look_t = 0.2
	var far := 1.3 + v * 1.5
	_sides.clear()
	for p in _stand:
		_meet(a, p.x, p.y, p.z, fx, fz, nx, nz, far, ROOM, v)
	for o: Folk in folk:
		if o != a and (o.mode == M_WALK or o.mode == M_PAUSE):
			_meet(a, o.x, o.y, o.z, fx, fz, nx, nz, far, ROOM, v - (o.vx * fx + o.vz * fz) if o.mode == M_WALK else v)
	for o: Resident in residents:
		if o != a and o.role == "stroll":
			_meet(a, o.x, o.y, o.z, fx, fz, nx, nz, far, ROOM, v)
	if not st.hbroom:
		_meet(a, st.hx, st.hy, st.hz, fx, fz, nx, nz, far, ROOM_HER, v)
	if _sides.is_empty():
		a.held = 0.0
		a.lat_t = clampf(a.lat_t, -1.3, 1.3)
		return v
	if _clear(a, a.lat_t, fx, fz, nx, nz):
		a.held = 0.0
		return v
	var best := INF
	var right := 1.0 if fz * nx - fx * nz < 0.0 else -1.0
	for i in _sides.size():
		for hand: float in [-1.0, 1.0]:
			var to := _sides[i].x + hand * (_sides[i].y + 0.05)
			var cost := absf(to - a.lat) - (0.1 if hand == right else 0.0)
			if cost < best and _clear(a, to, fx, fz, nx, nz):
				best = cost
				a.lat_t = to
	if best < INF:
		a.held = 0.0
		return v
	a.held += 0.2
	return 0.0


## Is (x, y, z) in a's way? closing: how fast the two come nearer; whoever walks ahead no slower is let be.
func _meet(a: Walker, x: float, y: float, z: float, fx: float, fz: float, nx: float, nz: float, far: float, room: float, closing: float) -> void:
	var rx := x - a.x
	var rz := z - a.z
	if absf(rx) > far or absf(rz) > far or absf(y - a.y) > 1.6:
		return
	var ahead := rx * fx + rz * fz
	if ahead < -0.25 or ahead > far or (closing < 0.1 and ahead > 0.5):
		return
	var side := rx * nx + rz * nz
	if absf(side) < 2.0 * ROOM + ASIDE:
		_sides.append(Vector2(a.lat + side, room))


## Nobody of _sides within reach of the line at lat, and no wall.
func _clear(a: Walker, lat: float, fx: float, fz: float, nx: float, nz: float) -> bool:
	if absf(lat) > ASIDE:
		return false
	for s in _sides:
		if absf(s.x - lat) < s.y:
			return false
	var to := lat - a.lat
	return not plan.blocked(a.x + nx * to + fx * 0.6, a.z + nz * to + fz * 0.6)


# ---- per frame ----------------------------------------------------------------------------------------------------
func _flyer_above(x: float, y: float, z: float) -> bool:
	for f in st.flyers:
		var a: Flyers.Flyer = f
		if a.s < 0.5 or a.mode != Flyers.M_FLY:
			continue
		var dy := a.y - y
		if dy > 5.0 and dy < 45.0 and absf(a.x - x) < 28.0 and absf(a.z - z) < 28.0 and Vector2(a.x - x, a.z - z).length() < 28.0:
			return true
	return false


func _step_walker(a: Folk, dt: float) -> void:
	var s := a.street
	if s.size() < 2:
		return
	var dh := Vector2(a.x - st.hx, a.z - st.hz).length()
	# pauses: look up at a broom, browse, chat
	if a.mode == M_PAUSE:
		a.t -= dt
		if dh < 3.0 and not st.hbroom:
			a.yaw += Flyers.ang_diff(a.yaw, atan2(st.hx - a.x, st.hz - a.z)) * minf(1.0, dt * 3.0)
		if a.t <= 0.0:
			a.mode = M_WALK
			a.set_clip(Bodies.JOG if a.kind == "kid" else (Bodies.CARRY if a.carry else Bodies.WALK))
		return
	a.chk -= dt
	if a.chk <= 0.0:
		a.chk = Flyers.rnd(1.2, 2.0)
		a.cd -= 2.0
		if a.cd <= 0.0 and _flyer_above(a.x, a.y, a.z):
			a.mode = M_PAUSE
			a.t = Flyers.rnd(2.2, 4.0)
			a.set_clip(Bodies.LOOKUP)
			a.cd = Flyers.rnd(14.0, 28.0)
			return
		if a.cd <= 0.0 and rng.randf() < 0.06:
			a.mode = M_PAUSE
			a.t = Flyers.rnd(3.0, 7.0)
			a.set_clip(Bodies.IDLE)
			a.cd = Flyers.rnd(10.0, 20.0)
			return
	# along the polyline
	var p0 := s[a.si]
	var p1 := s[a.si + 1]
	var L := p0.distance_to(p1)
	if L == 0.0:
		L = 1.0
	var ux := (p1.x - p0.x) / L
	var uz := (p1.y - p0.y) / L
	var nx := -uz
	var nz := ux
	var ffx := ux * a.dir
	var ffz := uz * a.dir
	var v := _pass(a, ffx, ffz, nx, nz, a.v, dt)
	# the heroine: slow when she is ahead within a few metres, stop if she is right there
	if not st.hbroom or st.hy - a.y < 3.0:
		if dh < 3.2 and (st.hx - a.x) * ffx + (st.hz - a.z) * ffz > -0.5:
			v *= 0.0 if dh < 0.8 else 0.5
	if a.held > 2.5:                     # no way past: back again
		a.held = 0.0
		a.dir *= -1
		return
	a.lat += (a.lat_t - a.lat) * minf(1.0, dt * 1.5)
	a.ui += v * dt * a.dir / L
	if a.ui > 1.0 or a.ui < 0.0:
		# next segment, or turn back at the end of the street
		var next_i := a.si + (1 if a.ui > 1.0 else -1)
		if next_i >= 0 and next_i < s.size() - 1:
			a.si = next_i
			a.ui = 0.0 if a.ui > 1.0 else 1.0
		else:
			a.dir *= -1
			a.ui = clampf(a.ui, 0.0, 1.0)
			a.lat_t = Flyers.rnd(-1.3, 1.3)
			if rng.randf() < 0.4:
				a.mode = M_PAUSE
				a.t = Flyers.rnd(2.0, 5.0)
				a.set_clip(Bodies.IDLE)
		p0 = s[a.si]
		p1 = s[a.si + 1]
	var bx := p0.x + (p1.x - p0.x) * a.ui + nx * a.lat
	var bz := p0.y + (p1.y - p0.y) * a.ui + nz * a.lat
	if plan.blocked(bx, bz):
		# never into a wall: pull to the centre line, turn round if even that is blocked
		a.lat_t = 0.0
		a.lat *= 0.5
		var ccx := p0.x + (p1.x - p0.x) * a.ui
		var ccz := p0.y + (p1.y - p0.y) * a.ui
		if plan.blocked(ccx, ccz):
			a.dir *= -1
			a.ui = clampf(a.ui - v * dt * a.dir * 2.0 / L, 0.0, 1.0)
			return
	else:
		a.x = bx
		a.z = bz
	a.yaw += Flyers.ang_diff(a.yaw, atan2(ffx, ffz)) * minf(1.0, dt * 4.0)
	a.y += (_gy(a.x, a.z) - a.y) * minf(1.0, dt * 10.0)
	var want := Bodies.IDLE if v < 0.05 else (Bodies.JOG if a.kind == "kid" else (Bodies.CARRY if a.carry else Bodies.WALK))
	a.set_clip(want)
	a.rate = v / 0.83 if want == Bodies.WALK else (v / 3.2 if want == Bodies.JOG else (v / 0.8 if want == Bodies.CARRY else 1.0))


func _step_still(a: Folk, dt: float) -> void:
	a.t -= dt
	a.chk -= dt
	a.cd -= dt
	var dh := Vector2(a.x - st.hx, a.z - st.hz).length()
	var dy := absf(a.y - st.hy)
	var p := a.perch
	# make room on a balcony the heroine is landing on / standing on: step along the rail away from her
	if p and a.has_home:
		var hx := a.home.x
		var hz := a.home.z
		if dh < 2.2 and dy < 3.0:
			var tx := cos(p.face)
			var tz := -sin(p.face)
			var sd := (a.home.x - st.hx) * tx + (a.home.z - st.hz) * tz
			var push := minf(p.w / 2.0, 2.2 - dh) * (1.0 if sd >= 0.0 else -1.0)
			hx += tx * push
			hz += tz * push
		a.x += (hx - a.x) * minf(1.0, dt * 2.0)
		a.z += (hz - a.z) * minf(1.0, dt * 2.0)
	var face := p.face if p else a.yaw
	var w: Flyers.Flyer = p.last_witch if p else null
	var witch_here := w != null and w.perch == p and w.mode == Flyers.M_PERCH
	if a.partner != null and (a.partner as Folk).s > 0.5:
		face = atan2((a.partner as Folk).x - a.x, (a.partner as Folk).z - a.z)
	elif witch_here:
		face = atan2(w.x - a.x, w.z - a.z)
	if dh < 6.0 and dy < 4.0:
		face = atan2(st.hx - a.x, st.hz - a.z)
	a.yaw += Flyers.ang_diff(a.yaw, face) * minf(1.0, dt * 2.0)
	if a.clip == Bodies.WAVE and a.clip_t < 1.65:
		return
	if a.chk <= 0.0:
		a.chk = Flyers.rnd(1.0, 1.8)
		# wave at the heroine going past, or a witch on a broom close by
		var near := dh < 16.0 and dy < 10.0 and st.play
		if a.cd <= 0.0 and near:
			a.set_clip(Bodies.WAVE)
			a.cd = Flyers.rnd(18.0, 30.0)
			return
		if a.cd <= 0.0 and _flyer_above(a.x, a.y, a.z):
			a.set_clip(Bodies.WAVE if a.mode == M_BALCONY and rng.randf() < 0.5 else Bodies.LOOKUP)
			a.cd = Flyers.rnd(10.0, 22.0)
			a.t = Flyers.rnd(2.5, 4.0)
			return
	if a.t <= 0.0 or a.clip == Bodies.WAVE or (a.clip == Bodies.LOOKUP and a.clip_t > 3.5):
		a.t = Flyers.rnd(5.0, 14.0)
		if a.partner != null:
			a.set_clip(Bodies.LISTEN if a.clip == Bodies.TALK else Bodies.TALK)
		elif witch_here:
			a.set_clip(Flyers.pick(PAIR_CLIPS))
		elif a.mode == M_BALCONY:
			a.set_clip(Flyers.pick(RAIL_CLIPS))
		else:
			a.set_clip(Flyers.pick(STAND_CLIPS))


func update(dt: float, cam: Vector3) -> void:
	_reloc -= dt
	if _reloc <= 0.0:
		_reloc = 0.5
		_see_who_stands()
		_relocate(cam)
		_relocate_walker(cam)
	for f in folk:
		var a: Folk = f
		# away from her: out of sight step every 4th frame, far in sight every 2nd (staggered); drawn in between at
		# x + v * acc
		a.acc += dt
		if a.dist > 30.0:
			var every := 1 if a.vis and a.dist < 60.0 else (2 if a.vis else 4)
			if ((st.frame + a.id) & (every - 1)) != 0:
				continue
		var sdt := a.acc
		a.acc = 0.0
		a.rate = 1.0
		var px := a.x
		var pz := a.z
		if a.mode == M_WALK or a.mode == M_PAUSE:
			_step_walker(a, sdt)
			if sdt > 0.0:
				a.vx = clampf((a.x - px) / sdt, -8.0, 8.0)
				a.vz = clampf((a.z - pz) / sdt, -8.0, 8.0)
		else:
			_step_still(a, sdt)
			a.vx = 0.0
			a.vz = 0.0
		a.dist = Vector3(a.x - st.hx, a.y - st.hy, a.z - st.hz).length()
		a.s_t = 0.0 if Plan.in_keep(st.keep, a.x, a.y, a.z, 1.0) else 1.0
		a.s += signf(a.s_t - a.s) * minf(absf(a.s_t - a.s), sdt * 1.5)
		a.clip_t += sdt * a.rate
		a.prev_t += sdt
		if a.fade < 1.0:
			a.fade = minf(1.0, a.fade + sdt * 4.0)
		if a.clip == Bodies.WAVE:
			a.clip_t = minf(a.clip_t, (pool.bodies[a.body].dur as PackedFloat32Array)[a.clip] - 0.01)
	_update_residents(dt, cam)


# ---- residents (mage-folk.js) ---------------------------------------------------------------------------------------
func _spawn_residents(n: int) -> void:
	for i in mini(n, RESIDENTS.size()):
		var e: Array = RESIDENTS[i]
		var L: Array = RES_LOOKS[e[4]]
		var a := Resident.new()
		a.id = st.new_id()
		a.i = i
		a.role = e[5]
		a.range = e[3]
		a.heading = e[2]
		a.hx = sin(a.heading)
		a.hz = cos(a.heading)
		a.cx = CITY.x + e[0]
		a.cz = CITY.z + e[1]
		a.look = e[4]
		a.body = L[0] if pool.has_body(L[0]) else 3
		pool.set_palette(a.id, Flyers.lin(L[1]), Flyers.lin(L[2]), Flyers.lin(L[3]), Flyers.lin(L[4]))
		a.flags = int(e[6])
		a.scale = 0.97 + ((i * 37) % 7) * 0.012
		a.x = a.cx
		a.z = a.cz
		a.y = _gy(a.x, a.z)
		a.yaw = a.heading
		a.yaw_t = a.heading
		a.clip = {"talk": Bodies.TALK, "listen": Bodies.LISTEN, "watch": Bodies.LOOKUP}.get(a.role, Bodies.IDLE)
		a.clip_t = i * 1.7
		a.u = fmod(i * 0.37, 1.0) * 2.0 - 1.0
		a.dir = 1.0 if i % 2 else -1.0
		a.mode = "walk" if a.role == "stroll" else "stand"
		a.speed = 0.62 if a.look == "elder" else (0.9 if a.look == "carter" else 0.82)
		residents.append(a)


func _update_residents(dt: float, cam: Vector3) -> void:
	for r in residents:
		var a: Resident = r
		if a.role == "stroll":
			if a.mode == "walk":
				a.u += a.dir * _pass(a, a.hx * a.dir, a.hz * a.dir, -a.hz, a.hx, a.speed, dt) * dt / maxf(0.5, a.range)
				if a.u > 1.0 or a.u < -1.0:
					a.u = clampf(a.u, -1.0, 1.0)
					a.mode = "pause"
					a.t = 2.5 + fmod(a.i * 1.3 + a.clip_t, 3.5)
					a.set_clip(Bodies.LOOKUP if a.i % 3 == 1 else Bodies.IDLE)
				else:
					a.set_clip(Bodies.IDLE if a.held > 0.0 else (Bodies.CARRY if a.flags & 2 else Bodies.WALK))
				a.yaw_t = a.heading + (PI if a.dir < 0.0 else 0.0)
				a.lat += (a.lat_t - a.lat) * minf(1.0, dt * 1.5)
				if a.held > 2.5:
					a.held = 0.0
					a.dir = -a.dir
			else:
				a.t -= dt
				if a.t <= 0.0:
					a.dir = -a.dir
					a.mode = "walk"
			a.x = a.cx + a.hx * a.u * a.range - a.hz * a.lat
			a.z = a.cz + a.hz * a.u * a.range + a.hx * a.lat
			a.y += (_gy(a.x, a.z) - a.y) * minf(1.0, dt * 8.0)
		else:
			# standing: small weight shifts of the heading
			a.yaw_t = a.heading + 0.08 * sin(a.clip_t * 0.4 + a.i)
		a.yaw += Flyers.ang_diff(a.yaw, a.yaw_t) * minf(1.0, dt * (4.0 if a.mode == "walk" else 2.5))
		var rate := a.speed / 0.83 if a.clip == Bodies.WALK else (a.speed / 0.8 if a.clip == Bodies.CARRY else 1.0)
		a.clip_t += dt * rate
		a.prev_t += dt
		if a.fade < 1.0:
			a.fade = minf(1.0, a.fade + dt * 3.0)
		a.dist = Vector3(a.x, a.y, a.z).distance_to(cam)
		var s_t := 1.0 if a.dist < 88.0 else 0.0
		if s_t > 0.0 and Plan.in_keep(st.keep, a.x, a.y, a.z, 2.0):
			s_t = 0.0
		a.s += signf(s_t - a.s) * minf(absf(s_t - a.s), dt * 1.6)


func stats() -> Dictionary:
	var by := {}
	for f in folk:
		var m: String = MODE_NAMES[(f as Folk).mode]
		by[m] = int(by.get(m, 0)) + 1
	var rv := 0
	for r in residents:
		if (r as Resident).s > 0.01:
			rv += 1
	return {"n": folk.size(), "by": by, "residents": residents.size(), "residents_visible": rv}
