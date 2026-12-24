class_name ErrandFord
extends RefCounted
## er_ford's ford below the broken bridge (web errands.js `ford`): a point on the east brook (FORD x, z) a little
## downstream of the fallen arch. The crossing line runs square to the brook through its deepest point; the water's two
## edges are found from the terrain. Ice on the water (an elements reactor, material water) lays an ice sheet with a
## walkable slab for FORD.iceT s; the carter then pushes his pumpkin cart across (walk_to, clip push) and the step moves
## on. The ice melts again (held while he is on it). Not saved: a reload puts him on the bank the step says.

var E
var F: Dictionary = {}
var c := Vector3.ZERO      # the ford's deepest point (y = sea level)
var n := Vector3.ZERO      # across the brook
var u := Vector3.ZERO      # along the brook
var a := 6.0               # water edge distances on either side of c along n
var b := 6.0
var ok := false
var frozen := 0.0
var crossing := false
var across := false
var mid := Vector3.ZERO
var yaw := 0.0
var start := Vector3.ZERO
var end := Vector3.ZERO
var ice: Node3D
var plat: StaticBody3D
var cart: Node3D
var reactor


func _init(errands, ford_data: Dictionary) -> void:
	E = errands
	F = ford_data


func init(root: Node3D) -> void:
	var W = G.sys("world")
	var river = null
	for r in _rivers():
		if str(r.get("id", "")) == str(F.get("river", "eastbrook")):
			river = r
	if river == null or W == null:
		return
	var fx := float(F.get("x", 0))
	var fz := float(F.get("z", 0))
	# the closest river segment: its direction, the square crossing line, the water's two edges
	var best := {}
	var bd := INF
	var pts: Array = river.get("pts", [])
	for k in pts.size() - 1:
		var x0 := float(pts[k][0])
		var z0 := float(pts[k][1])
		var dx := float(pts[k + 1][0]) - x0
		var dz := float(pts[k + 1][1]) - z0
		var l2 := dx * dx + dz * dz
		var kk := clampf(((fx - x0) * dx + (fz - z0) * dz) / l2, 0.0, 1.0)
		var px := x0 + dx * kk
		var pz := z0 + dz * kk
		var d := Vector2(fx - px, fz - pz).length()
		if d < bd:
			bd = d
			best = {"px": px, "pz": pz, "dx": dx, "dz": dz, "l": sqrt(l2)}
	u = Vector3(best.dx / best.l, 0, best.dz / best.l)
	n = Vector3(-u.z, 0, u.x)
	# the deepest point near the centreline is the ford's middle
	var cx: float = best.px
	var cz: float = best.pz
	var lo := INF
	for s in range(-12, 13):
		var x: float = best.px + n.x * s
		var z: float = best.pz + n.z * s
		var h: float = W.height_at(x, z)
		if h < lo:
			lo = h
			cx = x
			cz = z
	var sea := 0.0
	a = _edge(W, cx, cz, -1.0, sea)
	b = _edge(W, cx, cz, 1.0, sea)
	c = Vector3(cx, sea, cz)
	ok = lo < sea
	var length := a + b + 3.0
	var m := (b - a) / 2.0
	mid = Vector3(cx + n.x * m, sea, cz + n.z * m)
	yaw = atan2(n.x, n.z)
	ice = ErrandProps.ice_sheet(length, 4.6)
	ice.visible = false
	root.add_child(ice)
	ice.global_position = Vector3(mid.x, sea + 0.02, mid.z)
	ice.rotation.y = yaw
	# the near bank (where he waits) and the far bank (where he ends)
	start = _on(W, -a - 4.5)
	end = _on(W, b + 4.5)
	cart = ErrandProps.cart()
	root.add_child(cart)
	var el = G.sys("elements")
	if el:
		reactor = el.register({"owner": self, "kind": "prop", "material": "water", "pos": Vector3(mid.x, sea - 1.4, mid.z),
			"center": false, "radius": maxf(a, b) + 1.5, "height": 2.2, "flammable": 0.0,
			"on": {"freeze": freeze, "hit": _on_hit}})


func _on_hit(_r, elem, _p, _h) -> void:
	if str(elem) == "ice":
		freeze()


static func _rivers() -> Array:
	var W = G.sys("world")
	var wj = W.get("_water") if W else null
	if wj is Dictionary and wj.get("rivers") is Array:
		return wj.rivers
	var f := FileAccess.open("res://assets/world/water.json", FileAccess.READ)
	if f == null:
		return []
	var d = JSON.parse_string(f.get_as_text())
	return d.get("rivers", []) if d is Dictionary else []


func _edge(W, cx: float, cz: float, sgn: float, sea: float) -> float:
	var s := 0.0
	while s < 40.0:
		if W.height_at(cx + n.x * s * sgn, cz + n.z * s * sgn) > sea + 0.25:
			return s
		s += 0.5
	return 12.0


func _on(W, s: float) -> Vector3:
	var x := c.x + n.x * s
	var z := c.z + n.z * s
	return Vector3(x, W.height_at(x, z), z)


## The traveller's home before the first restore (the near bank).
func place_at():
	return start if ok else null


func restore() -> void:
	if not ok:
		return
	var s = E.step_of("er_ford")
	across = E.is_done("er_ford") or s == "across"
	crossing = false
	var at := end if across else start
	if E.travellers:
		E.travellers.place("tomas", at, yaw)
		E.travellers.set_face("tomas", yaw + PI if across else yaw)
	place_cart(at)
	if frozen > 0.0:
		thaw()


## the cart stands ahead of him on the crossing line, handles toward him
func place_cart(at: Vector3) -> void:
	if cart == null:
		return
	var W = G.sys("world")
	var x := at.x + n.x * 1.6
	var z := at.z + n.z * 1.6
	cart.global_position = Vector3(x, maxf(W.height_at(x, z) if W else at.y, mid.y + 0.34), z)
	cart.rotation.y = yaw + PI


func freeze() -> bool:
	if not ok:
		return false
	var was := frozen > 0.0
	frozen = maxf(frozen, float(F.get("iceT", 45)))
	if not was:
		ice.visible = true
		if plat == null:
			_platform()
		E.burst("shatter_ice", mid)
		E.sfx("freeze", {"vol": 0.7})
	if E.step_of("er_ford") == "freeze" and not crossing:      # also when the ice has lain there since before he asked
		cross()
	return true


## the walkable slab under the ice sheet: top 0.34 m over the water line, 0.6 m thick
func _platform() -> void:
	plat = StaticBody3D.new()
	plat.name = "errand_ford_ice"
	plat.collision_layer = 1
	plat.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(4.6, 0.6, a + b + 3.0)
	cs.shape = bx
	plat.add_child(cs)
	E.root.add_child(plat)
	plat.global_position = Vector3(mid.x, mid.y + 0.34 - 0.3, mid.z)
	plat.rotation.y = yaw


func thaw() -> void:
	frozen = 0.0
	if ice:
		ice.visible = false
	if plat and is_instance_valid(plat):
		plat.queue_free()
	plat = null
	E.burst("splash", mid)


func cross() -> void:
	var T = E.travellers
	if T == null or T.get_npc("tomas") == null:
		return
	crossing = true
	E.toast(E.tt("toast.fordFrozen"), {"icon": "ice", "dur": 3.5})
	var W = G.sys("world")
	var pts: Array = []
	var s := -a - 4.5
	while s <= b + 4.5:
		var x := c.x + n.x * s
		var z := c.z + n.z * s
		pts.append(Vector3(x, maxf(W.height_at(x, z) if W else 0.0, mid.y + 0.34), z))
		s += 2.0
	pts.append(end)
	T.walk_to("tomas", pts, 1.4, _crossed, "push")


func _crossed() -> void:
	crossing = false
	across = true
	E.toast(E.tt("toast.fordAcross"), {"icon": "side", "dur": 3})
	if E.step_of("er_ford") == "freeze":
		E.advance("er_ford")
	if E.travellers:
		E.travellers.set_face("tomas", yaw + PI)
	place_cart(end)


func update(dt: float) -> void:
	if not ok:
		return
	if frozen > 0.0:
		frozen -= dt
		if crossing:
			frozen = maxf(frozen, 3.0)
		if frozen <= 0.0:
			thaw()
			if E.step_of("er_ford") == "freeze":
				E.toast(E.tt("toast.fordMelt"), {"icon": "ice", "dur": 3})
	if crossing and E.travellers:
		var t = E.travellers.get_npc("tomas")
		if t:
			place_cart(t.pos)   # the cart rolls ahead of him on the crossing line
