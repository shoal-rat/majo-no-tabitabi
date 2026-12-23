extends RefCounted
## city_plan — where the witches of the City of Magic fly, perch and walk (web src/world/life/city-flyers-plan.js).
## The web builds the plan from the built city; the client reads the plan that tools/life/export-city.mjs exported from
## the running web build (data/life_city.json): grids, perches, spires, towers, streets, squares, shop fronts, lanes
## (derived rings / chords included, already lifted over the roofs), gate, practice field, keep-out zones.
##   sky_at(x, z)     flight clearance surface (highest solid top + 2.5 m pad, 4 m cells)
##   raw_top(x, z)    exact highest top (4 m cells)
##   blocked(x, z)    a wall / stall / fountain at street level (2 m cells)
##   in_city(x, z)    inside the walls (4 m cells)
##   clearance(a, b, f0, f1)   worst sky height above a straight segment
##   refresh_keep(step, out)   the active keep-out zones for a story step (web activeKeepOut)
##   in_keep(list, x, y, z, pad) -> the zone or null

var ok := false
var cx := 0.0
var cz := 0.0
var R := 315.0
var ground := 30.0
var x0 := 0.0
var z0 := 0.0
var n := 0
var nw := 0
var perches: Array = []     # Perch
var spires: Array = []      # Vector4(x, z, top, r)
var towers: Array = []
var streets: Array = []     # PackedVector2Array (x, z)
var squares: Array = []     # Vector3(x, z, r)
var shops: Array = []       # Vector3(x, z, face)
var lanes: Array = []       # Lane
var gate := {"x": -2160.0, "z": -459.0, "y": 30.0, "face": 0.0, "w": 13.0, "h": 22.5, "depth": 16.0}
var practice := {"x": -2202.0, "z": -405.0, "r": 26.0, "y": 17.0}
var keep_always: Array = []  # Zone
var poi_roof := Vector2(-2174, -483)
var poi_inn := Vector3(-2119, -514, 16)    # x, z, r

var _sky := PackedByteArray()
var _top := PackedByteArray()
var _walk := PackedByteArray()
var _inside := PackedByteArray()
var _world = null
var _zones: Dictionary = {}  # id -> Zone (staged zones, reused)


class Perch:
	extends RefCounted
	var id := 0
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var face := 0.0
	var w := 2.4
	var kind := "balcony"
	var busy := 0
	var claim := 0.0
	var folk := 0
	var last_witch = null


class Lane:
	extends RefCounted
	var pts := PackedVector3Array()
	var width := 10.0
	var trusted := false
	var gate := false
	var closed := false


class Zone:
	extends RefCounted
	var id := ""
	var x := 0.0
	var z := 0.0
	var r := 12.0
	var y0 := -1e9
	var y1 := 1e9

	func _init(i := "", px := 0.0, pz := 0.0, pr := 12.0, a := -1e9, b := 1e9) -> void:
		id = i
		x = px
		z = pz
		r = pr
		y0 = a
		y1 = b


## Read the exported layout. false when data/life_city.json is missing.
func load_from(d: Dictionary) -> bool:
	_world = G.sys("world")
	var p = d.get("plan")
	if not (p is Dictionary):
		return false
	cx = float(p.cx)
	cz = float(p.cz)
	R = float(p.R)
	ground = float(p.ground)
	x0 = float(p.x0)
	z0 = float(p.z0)
	n = int(p.n)
	nw = int(p.nw)
	_sky = Marshalls.base64_to_raw(str(p.sky))
	_top = Marshalls.base64_to_raw(str(p.top))
	_walk = Marshalls.base64_to_raw(str(p.walk))
	_inside = Marshalls.base64_to_raw(str(p.inside))
	var homes = _world.trim.fronts.parts if _world else null
	for q in p.get("perches", []):
		if homes and homes.lived_in(Vector3(float(q.x), float(q.y), float(q.z))):
			continue                      # washing, a tea table or a cauldron take the floor
		var pc := Perch.new()
		pc.id = perches.size()
		pc.x = float(q.x)
		pc.y = float(q.y)
		pc.z = float(q.z)
		pc.face = float(q.face)
		pc.w = float(q.get("w", 2.4))
		pc.kind = str(q.get("kind", "balcony"))
		perches.append(pc)
	for s in p.get("spires", []):
		spires.append(Vector4(float(s.x), float(s.z), float(s.top), float(s.get("r", 4.0))))
	for s in p.get("towers", []):
		towers.append(Vector4(float(s.x), float(s.z), float(s.top), float(s.get("r", 6.0))))
	for l in p.get("streets", []):
		var pts := PackedVector2Array()
		for q in l:
			pts.append(Vector2(float(q[0]), float(q[1])))
		if pts.size() > 1:
			streets.append(pts)
	for s in p.get("squares", []):
		squares.append(Vector3(float(s.x), float(s.z), float(s.get("r", 12.0))))
	for s in p.get("shops", []):
		shops.append(Vector3(float(s.x), float(s.z), float(s.get("face", 0.0))))
	for l in p.get("lanes", []):
		var ln := Lane.new()
		for q in l.pts:
			ln.pts.append(Vector3(float(q[0]), float(q[1]), float(q[2])))
		if ln.pts.size() < 2:
			continue
		ln.width = float(l.get("width", 10.0))
		ln.trusted = bool(l.get("trusted", false))
		ln.gate = bool(l.get("gate", false))
		var a := ln.pts[0]
		var b := ln.pts[ln.pts.size() - 1]
		ln.closed = ln.pts.size() > 3 and Vector2(a.x - b.x, a.z - b.z).length() < 1.0
		lanes.append(ln)
	var g = p.get("gate")
	if g is Dictionary:
		gate = {"x": float(g.x), "z": float(g.z), "y": float(g.get("y", ground)), "face": float(g.get("face", 0.0)),
			"w": float(g.get("w", 8.0)), "h": float(g.get("h", 11.0)), "depth": float(g.get("depth", 10.0))}
	var pr = p.get("practice")
	if pr is Dictionary:
		practice = {"x": float(pr.x), "z": float(pr.z), "r": float(pr.get("r", 28.0)), "y": float(pr.get("y", ground))}
	for k in p.get("keepOut", []):
		keep_always.append(Zone.new(str(k.get("id", "zone")), float(k.x), float(k.z), float(k.get("r", 12.0)),
			float(k.get("y0", -1e9)), float(k.get("y1", 1e9))))
	# story POIs (web JOURNEY_POI roof / inn)
	var anchors = _anchors_json()
	var poi = anchors.get("poi", {}) if anchors is Dictionary else {}
	if poi is Dictionary:
		if poi.get("roof") is Dictionary:
			poi_roof = Vector2(float(poi.roof.x), float(poi.roof.z))
		if poi.get("inn") is Dictionary:
			poi_inn = Vector3(float(poi.inn.x), float(poi.inn.z), float(poi.inn.get("r", 16.0)))
	for id in ["roof", "inn", "practice", "gate"]:
		_zones[id] = Zone.new(id)
	ok = n > 0 and _sky.size() >= n * n * 2
	return ok


static func _anchors_json():
	var txt := FileAccess.get_file_as_string("res://assets/world/anchors.json")
	return JSON.parse_string(txt) if txt != "" else {}


func _h(x: float, z: float) -> float:
	return _world.height_at(x, z) if _world else ground


func sky_at(x: float, z: float) -> float:
	var i := floori((x - x0) / 4.0)
	var j := floori((z - z0) / 4.0)
	if i < 0 or j < 0 or i >= n or j >= n:
		return maxf(_h(x, z), _world.districts.roof(x, z)) if _world else ground
	var y := _sky.decode_s16((j * n + i) * 2) * 0.1
	return maxf(y, _world.districts.roof(x, z)) if _world else y


func raw_top(x: float, z: float) -> float:
	var i := floori((x - x0) / 4.0)
	var j := floori((z - z0) / 4.0)
	if i < 0 or j < 0 or i >= n or j >= n:
		return maxf(_h(x, z), _world.districts.roof(x, z)) if _world else ground
	var y := _top.decode_s16((j * n + i) * 2) * 0.1
	return maxf(y, _world.districts.roof(x, z)) if _world else y


func blocked(x: float, z: float) -> bool:
	var i := floori((x - x0) / 2.0)
	var j := floori((z - z0) / 2.0)
	if i < 0 or j < 0 or i >= nw or j >= nw:
		return true
	return _walk[j * nw + i] == 1


func in_city(x: float, z: float) -> bool:
	var i := floori((x - x0) / 4.0)
	var j := floori((z - z0) / 4.0)
	if i < 0 or j < 0 or i >= n or j >= n:
		return false
	return _inside[j * n + i] == 1


## Worst (sky height - segment height) along a straight segment (every ~3 m), from fraction f0..f1 of the way.
func clearance(ax: float, ay: float, az: float, bx: float, by: float, bz: float, f0 := 0.0, f1 := 1.0) -> float:
	var d := Vector2(bx - ax, bz - az).length()
	var k := maxi(2, ceili(d / 3.0))
	var worst := -1e9
	for i in k + 1:
		var f := f0 + (f1 - f0) * (float(i) / k)
		var y := ay + (by - ay) * f
		var m := sky_at(ax + (bx - ax) * f, az + (bz - az) * f) - y
		if m > worst:
			worst = m
	return worst


## Story-staged zones active at quest step `step` (web activeKeepOut). Fills `out` (reused) with Zone objects.
func refresh_keep(step: String, out: Array) -> Array:
	out.clear()
	out.append_array(keep_always)
	# the accident: the crash roof and the path Saya and the heroine take into it
	var roof: Zone = _zones.roof
	roof.x = poi_roof.x
	roof.z = poi_roof.y
	roof.r = 34.0 if step == "collision" or step == "repair" else 12.0
	out.append(roof)
	# the inn (its interior is a story room)
	var inn: Zone = _zones.inn
	inn.x = poi_inn.x
	inn.z = poi_inn.y
	inn.r = poi_inn.z + 2.0
	inn.y1 = ground + 24.0
	out.append(inn)
	# the practice field during the lesson and the ring course
	if step == "teach" or step == "course" or step == "praise":
		var pz: Zone = _zones.practice
		pz.x = practice.x
		pz.z = practice.z
		pz.r = practice.r + 45.0
		pz.y1 = practice.y + 70.0
		out.append(pz)
	# the gate fly-through (and the parting there)
	if step == "gate" or step == "depart":
		var gz: Zone = _zones.gate
		gz.x = gate.x
		gz.z = gate.z
		gz.r = 42.0
		gz.y1 = gate.y + maxf(40.0, gate.h + 25.0)
		out.append(gz)
	return out


static func in_keep(list: Array, x: float, y: float, z: float, pad := 0.0) -> Zone:
	for k in list:
		var zn: Zone = k
		if y < zn.y0 - pad or y > zn.y1 + pad:
			continue
		var dx := x - zn.x
		var dz := z - zn.z
		var rr := zn.r + pad
		if dx * dx + dz * dz < rr * rr:
			return zn
	return null


static func has_zone(list: Array, id: String) -> bool:
	for k in list:
		if (k as Zone).id == id:
			return true
	return false
