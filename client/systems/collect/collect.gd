extends Node
## collect — pickups, growth levels and eating (web src/gameplay/pickups.js + gameplay.js applyUpgrade / useItem;
## data: data/gen/items.json ITEMS / PICKUPS / UPGRADES). docs/systems/wilds.md "Collect".
##
##   grant_reward(kind, pos, n, quiet) -> bool   bank a one-off find now, animate the receipt separately
##   spawn_pickup(kind, pos, n := 1) -> int    星屑 stardust (n = amount, split into up to 8 pieces), heart, mana /
##       mana_orb, and every food / ingredient item id (n = pieces). They hop out, settle with a bob, magnet to her
##       and go into state.inventory (save.add_item). Returns the pieces spawned. Emits `item:collected` {id, kind, pos}.
##   apply_upgrade(k, n := 1) -> int           hp mana broom charm stamina (UPGRADES max): the new level, 0 if capped
##   use_item(id) -> bool                       eat a food from the items menu (heal / mana)
##   eat() -> bool                              the eat key: use_item(next_food())
##   next_food() -> String                      what the eat key would take now ("" = no food)
##   food {id, n, icon}                         the same for the HUD, kept fresh four times a second
##   icon_of(id) -> String                      the item's own pictogram
##   shop (shop.gd), pedlar (pedlar.gd)         what stardust buys: the counter in the city, the wagon on the road
##   open_shop(id) · add_stock(id, row) · drop_stock(id, key)   for other systems (id "city" | "pedlar")
##   flush()                                    every live pickup straight into the purse (tests, scripted runs)
##   live_count() / stats()
## Foe drops: combat.spawn_pickup falls back to the `combat:drop` event {kind, pos, n}, which lands here.

const WP = preload("res://systems/wilds/props.gd")
const GRAV := 15.0
const CAP := {"star": 160, "heart": 40, "orb": 40}
const FOOD_CAP := 40
const STAR_COLOR := Color("#ffc83d")
const Art := preload("res://ui/theme/mv_art.gd")
const PECKISH := 25.0            # the bite the HUD offers while nothing is missing: right for a light wound
const Shop := preload("res://systems/collect/shop.gd")
const Pedlar := preload("res://systems/collect/pedlar.gd")

var ITEMS: Dictionary = {}
var PICKUPS: Dictionary = {}
var UPGRADES: Dictionary = {}
var live: Array = []              # {kind, def, look, slot, node, pos, vel, t, life, value, settled, spin, magnet, item}
var _mm: Dictionary = {}          # look -> MultiMeshInstance3D
var _free: Dictionary = {"star": [], "heart": [], "orb": []}
var _hi: Dictionary = {"star": 0, "heart": 0, "orb": 0}
var _food_proto: Dictionary = {}  # item -> PackedScene | Mesh
# Cooked variants share one set of overrides per item. Keep them alive
# across deferred deletion of pickups and the renderer's dependency update.
var _food_tints: Dictionary = {}
var _food_n := 0
var _root: Node3D
var _time := 0.0
var _sparkle_t := 0.0
var _x := Transform3D()
var collected := 0               # pieces collected this session (stats)
var _rq := PhysicsRayQueryParameters3D.new()
var food := {"id": "", "n": 0, "icon": "dango"}
var _foods: Array[String] = []
var _food_t := 0.0
var shop
var pedlar


func setup() -> void:
	var d: Dictionary = G.data("items", {})
	# copies: byways and shops add goods of their own, and the converted table stays as it is
	ITEMS = d.get("ITEMS", {}).duplicate()
	PICKUPS = d.get("PICKUPS", {}).duplicate()
	UPGRADES = d.get("UPGRADES", {})
	if PICKUPS.is_empty():
		PICKUPS = {"stardust": {"look": "star", "item": "stardust"}, "heart": {"look": "heart", "heal": 20}, "mana": {"look": "orb", "mana": 25}}
	for id in ITEMS:
		var k := str(ITEMS[id].get("kind", ""))
		if (k == "food" or k == "ingredient") and not PICKUPS.has(id):
			PICKUPS[id] = {"look": "food", "item": id}
		if k == "food":
			_foods.append(str(id))
	if not PICKUPS.has("mana_orb") and PICKUPS.has("mana"):
		PICKUPS["mana_orb"] = PICKUPS.mana
	_root = Node3D.new()
	_root.name = "collect"
	if G.world_root:
		G.world_root.add_child(_root)
	else:
		add_child(_root)
	_rq.collision_mask = 1
	_build_pools()
	G.on("combat:drop", _on_drop)
	shop = Shop.new(self)
	G.booted.connect(_open_shops, CONNECT_ONE_SHOT)


## The journey is over: a worker may still be laying out the wagon.
func _exit_tree() -> void:
	if pedlar:
		pedlar.dispose()


## With every system up: the counter needs the story's places, the wagon the cast and the map.
func _open_shops() -> void:
	shop.place()
	if G.sys("world"):
		pedlar = Pedlar.new(self)
	var sp = G.sys("spells")
	if sp:
		sp.arts.birds.keepers.append(self)


func open_shop(id: String) -> void:
	await shop.open(id)


func add_stock(id: String, row: Dictionary) -> String:
	return shop.add_stock(id, row)


func drop_stock(id: String, key: String) -> void:
	shop.drop_stock(id, key)


func start(_loaded := false) -> void:
	clear()
	shop.settled = false
	if pedlar:
		pedlar.start()


func _state() -> Dictionary:
	var sv = G.sys("save")
	return sv.state if sv and sv.state is Dictionary else {}


# ---- looks ------------------------------------------------------------------------------------------------------------

func _build_pools() -> void:
	# 星屑: a faceted gold gem star (lit facets) inside a soft glowing halo shell, a white core (web pickups.js)
	var star := WP.gem_star_mesh([
		[0.2, 0.085, 0.075, Look.toon(STAR_COLOR, {"emission": Color("#8a5208"), "emission_k": 1.0, "surface": "none",
			"look": {"spec": 0.9, "specPower": 64.0, "rim": 0.9, "wrap": 0.6}})],
		[0.25, 0.12, 0.1, WP.glow(Color("#ffd76a"), 1.5, {"back": true})],
		[0.09, 0.05, 0.085, WP.glow(Color("#fff4c8"), 2.4)]])
	var heart := WP.heart_mesh(0.2, 0.09, Look.toon(Color("#ff5a7a"), {"emission": Color("#7a1428"), "surface": "none",
		"look": {"spec": 0.7, "specPower": 48.0, "rim": 0.8, "wrap": 0.6}}), WP.glow(Color("#ff7a96"), 1.3, {"back": true}))
	var orb := ArrayMesh.new()
	WP.add_sphere(orb, 0.13, WP.glow(Color("#bfe8ff"), 1.8))
	WP.add_sphere(orb, 0.22, WP.glow(Color("#5aa8ff"), 0.8, {"alpha": 0.45}))
	for look in ["star", "heart", "orb"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = {"star": star, "heart": heart, "orb": orb}[look]
		mm.instance_count = CAP[look]
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.name = "pickup_" + look
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384.0
		_root.add_child(mi)
		_mm[look] = mi
		var fl: Array = _free[look]
		for i in range(CAP[look] - 1, -1, -1):
			fl.append(i)


## A food item's look: its web model (normalised to 0.38 m) or a small procedural one (web foodModel).
func _food_node(item: String) -> Node3D:
	var def: Dictionary = ITEMS.get(item, {})
	var n: Node3D = null
	var model := str(def.get("model", ""))
	if model != "":
		var path := "res://assets/web/models/props/%s.glb" % model
		if not _food_proto.has(item) and ResourceLoader.exists(path):
			_food_proto[item] = load(path)
		var ps = _food_proto.get(item)
		if ps is PackedScene:
			var inst: Node3D = ps.instantiate()
			Look.apply(inst, model)
			var w := Node3D.new()
			w.add_child(inst)
			var bb := WP.node_aabb(inst)
			var k := 0.38 / maxf(0.01, maxf(bb.size.x, maxf(bb.size.y, bb.size.z)))
			inst.scale = Vector3.ONE * k
			inst.position = -bb.get_center() * k
			if def.has("tint"):
				if not _food_tints.has(item):
					_food_tints[item] = {}
				WP.tint(inst, Color.hex((int(def.tint) << 8) | 0xff), _food_tints[item])
			n = w
	if n == null:
		n = WP.procedural_food(item)
	return n


# ---- spawn ------------------------------------------------------------------------------------------------------------

func _alloc(look: String):
	if look == "food":
		if _food_n >= FOOD_CAP:
			for p in live:
				if p.look == "food":
					_release(p)
					break
		return -1
	var fl: Array = _free[look]
	if fl.is_empty():
		for p in live:
			if p.look == look:
				_release(p)
				break
	if fl.is_empty():
		return null
	return fl.pop_back()


func _set_hi(look: String, n: int) -> void:
	_hi[look] = n
	(_mm[look] as MultiMeshInstance3D).multimesh.visible_instance_count = n


func _release(p: Dictionary) -> void:
	p["gone"] = true
	live.erase(p)
	if p.look == "food":
		if p.node and is_instance_valid(p.node):
			p.node.queue_free()
		_food_n -= 1
		return
	var mm: MultiMesh = (_mm[p.look] as MultiMeshInstance3D).multimesh
	mm.set_instance_transform(p.slot, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	(_free[p.look] as Array).append(p.slot)
	if p.slot + 1 >= int(_hi[p.look]):
		var n := 0
		for q in live:
			if q.look == p.look and q.slot + 1 > n:
				n = q.slot + 1
		_set_hi(p.look, n)


## ★ spawn_pickup(kind, pos, n): stardust n = amount (up to 8 pieces); every other kind n = pieces (≤ 24).
func spawn_pickup(kind: String, pos: Vector3, n := 1) -> int:
	return _spawn(kind, pos, n, false)


## A reward marked as found in the save must outlive a fast flyby, a scene cut or a full pool.
## Credit once. The short flight of the visible pieces is cosmetic and never crowds out enemy drops.
func grant_reward(kind: String, pos: Vector3, n: int, quiet := false) -> bool:
	var def: Dictionary = PICKUPS.get(kind, {})
	var item := str(def.get("item", ""))
	var sv = G.sys("save")
	if n <= 0 or item.is_empty() or sv == null:
		return false
	sv.add_item(item, n)
	if not quiet:
		var P = _player()
		var at: Vector3 = P.pos + Vector3.UP * 0.94 if P else pos
		_receipt(kind, at, n, str(def.look), 0.39)
		if P and at.distance_squared_to(pos) < 36.0:
			_spawn(kind, pos, mini(3 if kind == "stardust" else 1, n), true)
	return true


func _spawn(kind: String, pos: Vector3, n: int, paid: bool) -> int:
	var def: Dictionary = PICKUPS.get(kind, {})
	if def.is_empty():
		push_warning("[collect] unknown pickup kind " + kind)
		return 0
	n = maxi(1, n)
	var pieces := n
	var value := 1.0
	if kind == "stardust":
		pieces = mini(8, n)
		value = float(n) / pieces
	pieces = mini(pieces, 24)
	var look := str(def.get("look", "food"))
	var made := 0
	for i in pieces:
		if paid and (_food_n >= FOOD_CAP if look == "food" else (_free[look] as Array).is_empty()):
			break
		var slot = _alloc(look)
		if slot == null:
			break
		var a := randf() * TAU
		var sp := (1.6 if pieces > 1 else 0.8) + randf() * 1.6
		var v := 1
		if kind == "stardust":
			v = n - int(floor(value)) * (pieces - 1) if i == pieces - 1 else int(floor(value))
		var p := {"kind": kind, "def": def, "look": look, "slot": int(slot), "node": null,
			"pos": Vector3(pos.x, pos.y + 0.3, pos.z), "vel": Vector3(cos(a) * sp, 4.8 + randf() * 2.2, sin(a) * sp),
			"t": 0.0, "life": 150.0 if look == "food" else 60.0, "value": v, "settled": false, "spin": randf() * 6.0,
			"magnet": false, "item": str(def.get("item", "")), "fx": pos.x, "fz": pos.z, "fy": _floor(pos + Vector3(0, 0.6, 0))}
		if paid:
			p.reward_from = pos
			p.pos = pos
			p.life = 0.52 + 0.048 * i
		if look == "food":
			p.node = _food_node(p.item)
			_root.add_child(p.node)
			_food_n += 1
		elif int(slot) + 1 > int(_hi[look]):
			_set_hi(look, int(slot) + 1)
		live.append(p)
		_place(p)
		made += 1
	return made


func _on_drop(e) -> void:
	if e is Dictionary and e.get("pos") is Vector3:
		spawn_pickup(str(e.get("kind", "stardust")), e.pos, int(e.get("n", 1)))


# ---- what the paper birds bring (a keeper of systems/spells/paper_birds.gd) ----------------------------------------------

## The nearest pickup she can use that is out of her own reach; it waits for the bird from now on.
func bird_seek(from: Vector3, reach: float):
	var best = null
	var bd := reach * reach
	for p in live:
		if p.magnet or p.t < 0.6 or p.has("bird") or p.has("reward_from") or not _wants(p):
			continue
		var d2: float = p.pos.distance_squared_to(from)
		if d2 < bd:
			bd = d2
			best = p
	if best != null:
		best["bird"] = true
		best.life = maxf(best.life, best.t + 6.0)
	return best


func bird_carry(p: Dictionary, pos: Vector3) -> void:
	p["held"] = true
	p.pos = pos
	p.vel = Vector3.ZERO
	p.settled = false


## Let go of: beside her, or on the way there when the bird is called off.
func bird_give(p: Dictionary) -> void:
	p.erase("bird")
	p["held"] = false
	p.magnet = _wants(p) and _player() != null and p.pos.distance_squared_to(_player().pos) < 100.0
	p.fx = INF                       # its floor is somewhere else now


# ---- update -----------------------------------------------------------------------------------------------------------

func _place(p: Dictionary, eye := Vector3.INF) -> void:
	var bob := 0.25 + sin(_time * 2.6 + p.spin) * 0.08 if p.settled else 0.0
	var blink := (1.0 if sin(p.t * 18.0) > 0.0 else 0.0001) if not p.has("reward_from") and p.life - p.t < 5.0 else 1.0
	var pop := minf(1.0, maxf(0.0001, p.t * 6.0))
	var at: Vector3 = p.pos + Vector3(0, bob, 0)
	var s := pop * blink * (1.1 if p.look == "star" else 1.0)
	if p.has("reward_from"):
		s *= (0.32 if p.look == "star" else 0.83) * smoothstep(0.0, 0.18, p.life - p.t)
	# Geometry between a tight follow camera and its subject must never fill the frame.
	var d2 := at.distance_squared_to(eye)
	if d2 < 9.0:
		s *= maxf(0.0001, smoothstep(0.36, 3.0, sqrt(d2)))
	_x.basis = Basis(Vector3.UP, _time * 2.2 + p.spin).scaled(Vector3(s, s, s))
	_x.origin = at
	if p.look == "food":
		if p.node and is_instance_valid(p.node):
			p.node.transform = _x
	else:
		(_mm[p.look] as MultiMeshInstance3D).multimesh.set_instance_transform(p.slot, _x)


func _player():
	var P = G.sys("player")
	return P if P and "pos" in P and not P.dead else null


func _wants(p: Dictionary) -> bool:
	var P = _player()
	if P == null:
		return false
	if p.kind == "heart":
		return P.hp < P.max_hp
	if p.def.has("mana"):
		return P.mana < P.max_mana
	return true


func _receipt(kind: String, at: Vector3, value: int, look: String, scale: float) -> void:
	var fx = G.sys("fx")
	if look == "food" and fx and fx.has_method("text"):
		var item := str(PICKUPS[kind].get("item", kind))
		fx.text(at + Vector3(0, 0.8, 0), G.t("gameplay.item.%s.name" % item), {"color": Color("#fff1c9"), "size": 0.8, "dur": 0.9})
	_burst("pickup", at, {"scale": scale})
	collected += 1
	G.emit("item:collected", {"id": kind, "kind": kind, "pos": at, "value": value})


func _collect(p: Dictionary) -> void:
	var d: Dictionary = p.def
	var P = _player()
	if p.item != "":
		var sv = G.sys("save")
		if sv:
			sv.add_item(p.item, int(p.value))
	if P and d.has("heal"):
		P.heal(float(d.heal))
	if P and d.has("mana"):
		P.add_mana(float(d.mana))
	_receipt(p.kind, p.pos, int(p.value), p.look, 0.6 if p.look == "star" else 0.9)
	_release(p)


func _physics_process(dt: float) -> void:
	if pedlar:
		pedlar.update(dt)


func _process(dt: float) -> void:
	if not shop.settled:           # weather ran before this and has put the sky at this game's hour
		var sv = G.sys("save")
		shop.settled = sv == null or sv.started
	_time += dt
	_food_t -= dt
	if _food_t <= 0.0:
		_food_t = 0.25
		_offer()
	if live.is_empty():
		return
	var P = _player()
	var chest: Vector3 = (P.pos + Vector3(0, 0.9, 0)) if P else Vector3.INF
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := camera.global_position if camera else Vector3.INF
	var i := live.size() - 1
	while i >= 0:
		if i >= live.size():
			i -= 1
			continue
		var p: Dictionary = live[i]
		i -= 1
		p.t += dt
		if p.t > p.life:
			_release(p)
			continue
		if p.get("held", false):          # a paper bird has it
			_place(p, eye)
			continue
		if p.has("reward_from"):
			if not P or p.reward_from.distance_squared_to(chest) > 1024.0:
				_release(p)
				continue
			var u: float = p.t / p.life
			var bow := 4.0 * u * (1.0 - u)
			p.pos = (p.reward_from as Vector3).lerp(chest, 1.0 - (1.0 - u) * (1.0 - u)) + p.vel * (bow * 0.094)
			_place(p, eye)
			continue
		var d2: float = p.pos.distance_squared_to(chest) if P else INF
		if not p.magnet and p.t > 0.45 and d2 < (30.0 if p.kind == "stardust" else 16.0) and _wants(p):
			p.magnet = true
		if p.magnet:
			if not _wants(p):
				p.magnet = false
				p.settled = false
				continue
			var to: Vector3 = chest - p.pos
			var d := maxf(0.001, to.length())
			if d < 0.75:
				_collect(p)
				continue
			var speed := minf(26.0, 6.0 + p.t * 3.0 + 12.0 / d)
			p.vel = (p.vel as Vector3).lerp(to * (speed / d), minf(1.0, dt * 9.0))
			p.pos += p.vel * dt
			p.settled = false
		elif not p.settled:
			p.vel.y -= GRAV * dt
			p.pos += p.vel * dt
			if absf(p.pos.x - p.fx) + absf(p.pos.z - p.fz) > 0.5:
				p.fx = p.pos.x
				p.fz = p.pos.z
				p.fy = _floor(p.pos)
			var floor_y: float = p.fy
			if p.pos.y <= floor_y + 0.12:
				p.pos.y = floor_y + 0.12
				if p.vel.y < -2.2:
					p.vel = Vector3(p.vel.x * 0.6, -p.vel.y * 0.35, p.vel.z * 0.6)
				else:
					p.vel = Vector3.ZERO
					p.settled = true
		_place(p, eye)
	_sparkle_t -= dt
	if _sparkle_t <= 0.0 and not live.is_empty() and P:
		_sparkle_t = 0.35
		var q: Dictionary = live[randi() % live.size()]
		if not q.has("reward_from") and q.look != "food" and q.pos.distance_squared_to(P.pos) < 900.0:
			_burst("spark", q.pos + Vector3(0, 0.3, 0), {"scale": 0.25, "count": 0.3})


## The ground a pickup lands on: the first collider under it (roofs, platforms, the chest it came from), else the
## terrain; water keeps it afloat just over the surface. Cached per pickup and re-cast only after it moved 0.5 m.
func _floor(at: Vector3) -> float:
	var W = G.sys("world")
	var g: float = W.height_at(at.x, at.z) if W else 0.0
	if _root and _root.is_inside_tree():
		_rq.from = Vector3(at.x, at.y + 0.5, at.z)
		_rq.to = Vector3(at.x, at.y - 60.0, at.z)
		var hit := _root.get_world_3d().direct_space_state.intersect_ray(_rq)
		if not hit.is_empty():
			g = maxf(g, (hit.position as Vector3).y)
	if W and W.has_method("water_level_at"):
		var wl: float = W.water_level_at(at.x, at.z)
		if wl > g:
			g = wl + 0.03
	return g


# ---- growth levels and food ---------------------------------------------------------------------------------------

## Raise an upgrade by n (capped by UPGRADES max). The new level, or 0 when nothing changed (web applyUpgrade).
func apply_upgrade(k: String, n := 1) -> int:
	var def: Dictionary = UPGRADES.get(k, {})
	var st := _state()
	if def.is_empty() or st.is_empty():
		return 0
	if not (st.get("upgrades") is Dictionary):
		st["upgrades"] = {}
	var before := int(st.upgrades.get(k, 0))
	var lv := mini(int(def.get("max", 5)), before + n)
	if lv == before:
		return 0
	st.upgrades[k] = lv
	var P = G.sys("player")
	if P:
		if P.has_method("recalc_stats"):
			P.recalc_stats()
		if k == "hp" and P.has_method("heal"):
			P.heal(9999.0)
		if k == "mana" and P.has_method("add_mana"):
			P.add_mana(9999.0)
	_burst("levelup", (P.pos + Vector3(0, 1, 0)) if P and "pos" in P else Vector3.ZERO, {})
	_sfx("levelup", {})
	G.emit("upgrade", {"id": k, "level": lv})
	return lv


func level(k: String) -> int:
	var st := _state()
	return int(st.get("upgrades", {}).get(k, 0)) if st.get("upgrades") is Dictionary else 0


## What the eat key takes from her bag: with health missing the smallest food that covers it, else the one that gives the
## most; with health whole and magic missing, the same by magic. A bite of `idle` size while she needs nothing.
func next_food(idle := 0.0) -> String:
	var inv = _state().get("inventory")
	var P = _player()
	if not (inv is Dictionary) or P == null:
		return ""
	var hp_gap: float = P.max_hp - P.hp
	var mp_gap: float = P.max_mana - P.mana
	var key := "heal"
	var gap := hp_gap
	if hp_gap < 1.0:
		gap = mp_gap
		key = "mana"
		if mp_gap < 1.0 or not _gives(inv, "mana"):
			if idle <= 0.0:
				return ""
			gap = idle
			key = "heal"
	var best := ""
	var least := INF
	for id in _foods:
		if int(inv.get(id, 0)) <= 0:
			continue
		var def: Dictionary = ITEMS[id]
		var give := float(def.get(key, 0.0))
		if give <= 0.0:
			continue
		# short of the gap: any food that covers it is better; what a bite restores for nothing counts half
		var cost := give - gap if give >= gap else 1000.0 + gap - give
		var other := float(def.get("mana" if key == "heal" else "heal", 0.0))
		cost += 0.5 * maxf(0.0, other - (mp_gap if key == "heal" else hp_gap))
		if cost < least:
			least = cost
			best = id
	return best


func _gives(inv: Dictionary, key: String) -> bool:
	for id in _foods:
		if int(inv.get(id, 0)) > 0 and ITEMS[id].has(key):
			return true
	return false


func _offer() -> void:
	var id := next_food(PECKISH)
	food.id = id
	food.n = int(_state().inventory.get(id, 0)) if id != "" else 0
	food.icon = icon_of(id) if id != "" else "dango"


func icon_of(id: String) -> String:
	return id if Art.has_icon(id) else str(ITEMS.get(id, {}).get("icon", "items"))


## The eat key. False when nothing was eaten (the reason is on a toast).
func eat() -> bool:
	var id := next_food()
	if id != "":
		return use_item(id)
	var ui = G.sys("ui")
	if ui:
		var inv = _state().get("inventory", {})
		var some := false
		for f in _foods:
			some = some or int(inv.get(f, 0)) > 0
		ui.toast(G.t("gameplay.toast.full" if some else "gameplay.toast.noFood"), {"dur": 1.8})
	return false


## Eat / use an inventory item (web useItem): food only; needs the hp or mana it restores.
func use_item(id: String) -> bool:
	var def: Dictionary = ITEMS.get(id, {})
	var P = _player()
	var ui = G.sys("ui")
	var sv = G.sys("save")
	if def.is_empty() or str(def.get("kind", "")) != "food" or P == null or sv == null:
		if ui:
			ui.toast(G.t("gameplay.toast.cantEat"), {"dur": 1.6})
		return false
	if sv.item_count(id) <= 0:
		return false
	var need_hp: bool = def.has("heal") and P.hp < P.max_hp
	var need_mp: bool = def.has("mana") and P.mana < P.max_mana
	if not need_hp and not need_mp:
		if ui:
			ui.toast(G.t("gameplay.toast.full"), {"dur": 1.6})
		return false
	sv.add_item(id, -1)
	if def.has("heal"):
		P.heal(float(def.heal))
	if def.has("mana"):
		P.add_mana(float(def.mana))
	if P.has_method("play_action"):
		P.play_action("consume", {"once": true})
	if ui:
		ui.toast(G.t("gameplay.toast.ate", {"name": G.t("gameplay.item.%s.name" % id)}), {"icon": icon_of(id), "dur": 1.8})
	_burst("heal", P.pos + Vector3(0, 1.1, 0), {"scale": 0.5})
	_sfx("cloth_rustle", {"vol": 0.5})
	_offer()
	G.emit("item:used", {"id": id})
	return true


# ---- helpers ----------------------------------------------------------------------------------------------------------

## Every live pickup into the purse / inventory at once (tests and scripted runs; hearts and orbs heal as usual).
func flush() -> int:
	var n := 0
	while not live.is_empty():
		var p: Dictionary = live[live.size() - 1]
		if not p.has("reward_from") and p.item != "":
			var sv = G.sys("save")
			if sv and sv.has_method("add_item"):
				sv.add_item(p.item, int(p.value))
		n += 1
		_release(p)
	return n


func clear() -> void:
	while not live.is_empty():
		_release(live[live.size() - 1])


func live_count() -> int:
	return live.size()


func stats() -> Dictionary:
	return {"live": live.size(), "food": _food_n, "collected": collected}


func _burst(name: String, at: Vector3, o: Dictionary) -> void:
	var fx = G.sys("fx")
	if fx and fx.has_method("burst"):
		fx.burst(name, at, o)


func _sfx(id: String, o: Dictionary) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(id, o)
