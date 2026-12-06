extends RefCounted
## Crater ponds (web world/destruction-ponds.js), owned by systems/elements/destruction.gd.
##  * seep ponds: a crater dug near the lake, a river or the low shore (or any bowl deep enough) reaches the water
##    table; water stands in it up to just below its lowest lip. Derived from the terrain (surveyed after each crater).
##  * water magic raining into a bowl fills it (it soaks away at SOAK m/s, down to the seep level).
##  * ice magic freezes a pond into a walkable sheet (a platform) that thaws after THAW s, or at once under fire / sun.
## Water draws through G.sys("water").add_body (a round body) when that system exists, else a plain disc; ice is a
## disc of its own over a cylinder collider. Ponds below sea level are left to the sea.

const MAX := 24
const RAYS := 16
const THAW := 95.0          # seconds a frozen pond stays frozen
const SOAK := 1.0 / 240.0   # metres per second a filled pond loses down to its seep level
const WATER_COL := Color(61 / 255.0, 122 / 255.0, 134 / 255.0) # web 0x3d7a86
const ICE_COL := Color(210 / 255.0, 233 / 255.0, 244 / 255.0)   # web 0xd2e9f4
const TRIAL_LAKE := Vector3(1725.0, -48.0, 155.0) # web POI.trialLake x, z, r (assets/world/anchors.json poi)

var list: Array = []        # {x, z, R, level, seep, r, top, frozen, soak_t, node, ice, plat, shown_level, shown_r}
var host                    # destruction.gd (world, river distance, fx)
var _pending: Array = []    # [x, z, R] bowls to survey, two per update
var _dirty := false
var _disc: CylinderMesh     # unit disc for the fallback water and the ice
var _water_mat: StandardMaterial3D
var _ice_mat: StandardMaterial3D


func _init(h) -> void:
	host = h


func _w():
	return host.world()


func _sea() -> float:
	var w = _w()
	var s = w.get("sea_level") if w else null
	return 0.0 if s == null else float(s)


func near_water(x: float, z: float) -> bool:
	if host.river_dist(x, z, 50.0) < 50.0:
		return true
	if Vector2(x - TRIAL_LAKE.x, z - TRIAL_LAKE.y).length() < TRIAL_LAKE.z + 110.0:
		return true
	return _w().base_height_at(x, z) < 4.5


## Lowest lip around (x, z) within reach R (the highest ground along each ray, then the lowest of those).
func lip(x: float, z: float, R: float) -> float:
	var w = _w()
	var low := INF
	for k in RAYS:
		var a := float(k) / RAYS * TAU
		var cx := cos(a)
		var cz := sin(a)
		var hi := -INF
		var d := 1.0
		while d <= R:
			hi = maxf(hi, w.height_at(x + cx * d, z + cz * d))
			d += 1.0
		low = minf(low, hi)
	return low


## Radius of the disc that covers everything below `level` around (x, z).
func extent(x: float, z: float, level: float, R: float) -> float:
	var w = _w()
	var far := 0.5
	for k in RAYS:
		var a := float(k) / RAYS * TAU
		var cx := cos(a)
		var cz := sin(a)
		var d := 0.5
		while d < R and w.height_at(x + cx * d, z + cz * d) < level:
			d += 0.5
		far = maxf(far, d)
	return far + 0.4


func find(x: float, z: float, r := 2.5) -> Dictionary:
	for p in list:
		if Vector2(p.x - x, p.z - z).length() < maxf(r, p.r * 0.6):
			return p
	return {}


func remove(p: Dictionary) -> void:
	list.erase(p)
	_hide(p)


## Survey the bowl at (x, z): seep level, lip, extent. Creates / updates / removes the pond there.
func survey(x: float, z: float, R: float, extra := 0.0) -> Dictionary:
	var w = _w()
	if w == null:
		return {}
	var bottom: float = w.height_at(x, z)
	var p := find(x, z)
	if bottom < _sea() + 0.25: # the sea / lake covers it
		if not p.is_empty():
			remove(p)
		return {}
	var base: float = w.base_height_at(x, z)
	var table := base - (2.1 if near_water(x, z) else 6.5)
	var top := lip(x, z, R) - 0.22
	var seep := minf(table, top)
	var want := minf(top, maxf(maxf(seep, float(p.level) if not p.is_empty() else -INF), bottom + extra))
	if not (want > bottom + 0.15):
		if not p.is_empty():
			remove(p)
		return {}
	if p.is_empty():
		if list.size() >= MAX:
			return {}
		p = {"x": x, "z": z, "R": R, "level": want, "seep": seep, "r": 1.0, "top": top, "frozen": 0.0, "soak_t": 0.0,
			"node": null, "ice": null, "plat": RID(), "shown_level": INF, "shown_r": 0.0}
		list.append(p)
	p.R = maxf(p.R, R)
	p.seep = seep if seep > bottom + 0.15 else -INF
	p.level = want
	p.top = top
	p.r = extent(p.x, p.z, p.level, p.R + 2.0)
	_dirty = true
	return p


## terrain:deformed hook: craters are surveyed next update, and so is every pond the change reaches (a crater dug
## through a pond's lip lowers it to the new lip).
func on_deform(e: Dictionary) -> void:
	var ex := float(e.get("x", 0.0))
	var ez := float(e.get("z", 0.0))
	var er := float(e.get("r", 0.0))
	if float(e.get("amount", 0.0)) < -0.4 and _pending.size() < 32:
		_pending.append([ex, ez, er])
	for p in list:
		if absf(p.x - ex) < er + p.r and absf(p.z - ez) < er + p.r:
			_pending.append([p.x, p.z, p.R])


## A patch of ground replayed from its stamps: the ponds in it go (craters left there are surveyed again).
func on_reset(x0: float, x1: float, z0: float, z1: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		var p: Dictionary = list[i]
		if p.x > x0 - 2.0 and p.x < x1 + 2.0 and p.z > z0 - 2.0 and p.z < z1 + 2.0:
			remove(p)


func queue_survey(x: float, z: float, R: float) -> void:
	if _pending.size() < 32:
		_pending.append([x, z, R])


## Water magic: fills the bowl it lands in (if it is one).
func fill(x: float, z: float, r: float, power := 1.0) -> bool:
	var p := find(x, z, r + 2.0)
	if not p.is_empty():
		if p.frozen > 0.0:
			return false
		p.level = minf(p.top, p.level + 0.32 * clampf(power, 0.5, 2.0))
		p.r = extent(p.x, p.z, p.level, p.R + 2.0)
		_dirty = true
		return true
	# a bowl without water yet: the deepest scar under the splash
	var st: Array = host.stamp_list()
	var best: Array = []
	var i := st.size() - 1
	while i >= 0 and i > st.size() - 400:
		var s: Array = st[i]
		i -= 1
		if s[3] > -0.6:
			continue
		var d := Vector2(s[0] - x, s[1] - z).length()
		if d < s[2] + r * 0.5 and (best.is_empty() or s[3] < best[3]):
			best = s
	if best.is_empty():
		return false
	return not survey(best[0], best[1], best[2] * 1.45, 0.3 * clampf(power, 0.5, 2.0)).is_empty()


## Ice magic: freezes the ponds it touches (a walkable sheet). Returns how many.
func freeze(x: float, z: float, r: float) -> int:
	var n := 0
	for p in list:
		if Vector2(p.x - x, p.z - z).length() > r + p.r:
			continue
		if p.frozen <= 0.0:
			# anyone wading in it is lifted onto the sheet (never frozen into it)
			var pl = G.sys("player")
			if pl and pl.has_method("set_pos"):
				var pp: Vector3 = pl.pos
				if Vector2(pp.x - p.x, pp.z - p.z).length() < p.r * 0.9 and pp.y < p.level + 0.05 and pp.y > p.level - 2.5:
					pl.set_pos(Vector3(pp.x, p.level + 0.05, pp.z))
					if pl.get("vel") is Vector3 and pl.vel.y < 0.0:
						pl.vel.y = 0.0
			host.fx_burst("shatter_ice", Vector3(p.x, p.level + 0.2, p.z), {"scale": 0.8})
			_dirty = true
		p.frozen = THAW
		n += 1
		if p.plat == RID(): # placed now: she can stand on it this frame
			_place(p)
	return n


## Fire / sun: melt the frozen ponds in reach.
func thaw(x: float, z: float, r: float) -> void:
	for p in list:
		if p.frozen > 0.0 and Vector2(p.x - x, p.z - z).length() < r + p.r:
			p.frozen = 0.01


func update(dt: float) -> void:
	var k := 0
	while k < 2 and not _pending.is_empty():
		var c: Array = _pending.pop_front()
		survey(c[0], c[1], c[2])
		k += 1
	if dt > 0.0:
		for i in range(list.size() - 1, -1, -1):
			var p: Dictionary = list[i]
			if p.frozen > 0.0:
				p.frozen -= dt
				if p.frozen <= 0.0:
					p.frozen = 0.0
					host.fx_burst("splash", Vector3(p.x, p.level + 0.1, p.z), {"scale": 0.8})
					_dirty = true
				continue
			if p.level > p.seep + 0.01:
				p.level -= SOAK * dt
				if p.level <= _w().height_at(p.x, p.z) + 0.15:
					remove(p)
					continue
				p.soak_t += dt
				if p.soak_t > 2.0:
					p.soak_t = 0.0
					p.r = extent(p.x, p.z, p.level, p.R + 2.0)
					_dirty = true
	if _dirty:
		_dirty = false
		for p in list:
			_place(p)


func clear() -> void:
	for i in range(list.size() - 1, -1, -1):
		remove(list[i])
	_pending.clear()


func stats() -> Dictionary:
	var fr := 0
	var lv := []
	for p in list:
		fr += 1 if p.frozen > 0.0 else 0
		lv.append(snappedf(p.level, 0.01))
	return {"ponds": list.size(), "frozen": fr, "levels": lv}


# ---- drawing ------------------------------------------------------------------------------------------------------

func _place(p: Dictionary) -> void:
	var frozen: bool = p.frozen > 0.0
	if frozen:
		_drop_water(p)
		if p.ice == null:
			p.ice = _disc_node(_ice())
		var ice: MeshInstance3D = p.ice
		ice.position = Vector3(p.x, p.level + 0.03, p.z)
		ice.scale = Vector3(p.r, 1.0, p.r)
		_platform(p)
		p.node = ice
		return
	if p.ice != null:
		p.ice.queue_free()
		p.ice = null
	_free_plat(p)
	if p.node != null and absf(p.shown_level - p.level) < 0.01 and absf(p.shown_r - p.r) < 0.05:
		return
	_drop_water(p)
	var water = G.sys("water")
	if water and water.has_method("add_body"):
		p.node = water.add_body(p.x, p.z, p.level, p.r * 2.0, p.r * 2.0, 1.0, true)
	else:
		var mi := _disc_node(_water())
		mi.position = Vector3(p.x, p.level, p.z)
		mi.scale = Vector3(p.r, 1.0, p.r)
		p.node = mi
	p.shown_level = p.level
	p.shown_r = p.r


func _hide(p: Dictionary) -> void:
	_drop_water(p)
	if p.ice != null:
		p.ice.queue_free()
		p.ice = null
	_free_plat(p)
	p.node = null


func _drop_water(p: Dictionary) -> void:
	var n = p.node
	p.node = null
	p.shown_level = INF
	if n == null or n == p.ice or not is_instance_valid(n):
		return
	var water = G.sys("water")
	if water and water.has_method("remove_body") and n.get_parent() != null and n.get_meta("pond_disc", false) == false:
		water.remove_body(n)
	else:
		n.queue_free()


func _disc_node(mat: Material) -> MeshInstance3D:
	if _disc == null:
		_disc = CylinderMesh.new()
		_disc.top_radius = 1.0
		_disc.bottom_radius = 1.0
		_disc.height = 0.06
		_disc.rings = 1
		_disc.radial_segments = 40
	var mi := MeshInstance3D.new()
	mi.mesh = _disc
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("pond_disc", true)
	var root: Node = G.world_root if G.world_root else host
	root.add_child(mi)
	return mi


func _water() -> StandardMaterial3D:
	if _water_mat == null:
		_water_mat = StandardMaterial3D.new()
		_water_mat.albedo_color = Color(WATER_COL, 0.84)
		_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_water_mat.roughness = 0.15
	return _water_mat


func _ice() -> StandardMaterial3D:
	if _ice_mat == null:
		_ice_mat = StandardMaterial3D.new()
		_ice_mat.albedo_color = Color(ICE_COL, 0.92)
		_ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ice_mat.roughness = 0.2
	return _ice_mat


## The ice sheet she can stand on (web addPlatform {r: 0.85 r, top: level + 0.04, thick: 0.6}).
func _platform(p: Dictionary) -> void:
	var top: float = p.level + 0.04
	var rr: float = p.r * 0.85
	if p.plat == RID():
		var w = _w()
		var space: RID = w.root.get_world_3d().space if w and w.root else RID()
		if space == RID():
			return
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(body, PhysicsServer3D.cylinder_shape_create())
		PhysicsServer3D.body_set_space(body, space)
		p.plat = body
	var shape := PhysicsServer3D.body_get_shape(p.plat, 0)
	PhysicsServer3D.shape_set_data(shape, {"radius": rr, "height": 0.6})
	PhysicsServer3D.body_set_state(p.plat, PhysicsServer3D.BODY_STATE_TRANSFORM,
		Transform3D(Basis(), Vector3(p.x, top - 0.3, p.z)))


func _free_plat(p: Dictionary) -> void:
	if p.plat == RID():
		return
	var shape := PhysicsServer3D.body_get_shape(p.plat, 0)
	PhysicsServer3D.free_rid(p.plat)
	PhysicsServer3D.free_rid(shape)
	p.plat = RID()
