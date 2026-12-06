extends RefCounted
## small life — the species, the group types and where they live (port of web src/world/life/kinds.js tables + spot
## finders). The land at a spot comes from the Veil as in the web (`landWeights(veilAt)`: sun / dusk / night); in 2.1.0
## the Veil sits far off the journey map, so every spot is sun land (docs/systems/life-small.md lists what occurs).
## Map data comes from assets/world/anchors.json (POI, roads, anchors, mountain, veil) and the baked flora instances
## (lavender for the bees); trees from G.sys("craft").trees_near.

const Brains := preload("res://systems/life/small_brains.gd")
const DIR := "res://assets/world/"
const B := Brains

## web KINDS (colours sRGB hex as in the web; sizes m per unit body)
const SPECIES := {
	"sparrow": {"body": B.BIRD, "size": 0.3, "a": "8a6447", "b": "5b3f2b", "hz": 9.0, "amp": 0.95, "glide": 0.12, "g_amp": 0.12, "speed": 6.5, "legs": 0.14, "neck": 0.0, "beak": 0.65, "scare": 6.5},
	"swallow": {"body": B.BIRD, "size": 0.27, "a": "263252", "b": "182038", "hz": 6.0, "amp": 0.85, "glide": 0.55, "g_amp": 0.06, "speed": 9.0, "legs": 0.0, "neck": 0.0, "beak": 1.0},
	"crow": {"body": B.BIRD, "size": 0.48, "a": "26222e", "b": "17151d", "hz": 4.2, "amp": 0.78, "glide": 0.35, "g_amp": 0.08, "speed": 7.5, "legs": 0.16, "neck": 0.0, "beak": 1.0, "scare": 9.0},
	"goose": {"body": B.BIRD, "size": 0.85, "a": "8a8070", "b": "5d554a", "hz": 2.6, "amp": 0.62, "glide": 0.08, "g_amp": 0.1, "speed": 10.0, "legs": 0.0, "neck": 0.32, "beak": 1.0},
	"gull": {"body": B.BIRD, "size": 0.56, "a": "f4f2ec", "b": "a7b1bc", "hz": 3.1, "amp": 0.6, "glide": 0.65, "g_amp": 0.05, "speed": 7.0, "legs": 0.15, "neck": 0.0, "beak": 0.0, "scare": 8.0},
	"eagle": {"body": B.BIRD, "size": 1.35, "a": "5c4230", "b": "392a20", "hz": 2.2, "amp": 0.5, "glide": 0.92, "g_amp": 0.04, "speed": 9.0, "legs": 0.0, "neck": 0.0, "beak": 0.0},
	"crane": {"body": B.BIRD, "size": 0.95, "a": "f6f3ec", "b": "2c2a32", "hz": 2.0, "amp": 0.7, "glide": 0.4, "g_amp": 0.08, "speed": 6.0, "legs": 0.85, "neck": 1.0, "beak": 0.25, "scare": 12.0},
	"bat": {"body": B.BIRD, "size": 0.3, "a": "2e2438", "b": "40304e", "hz": 9.0, "amp": 1.05, "glide": 0.0, "g_amp": 0.5, "speed": 6.0, "legs": 0.0, "neck": 0.0, "beak": 1.0},
	"finch": {"body": B.BIRD, "size": 0.27, "a": "9b7a50", "b": "5e4a36", "hz": 9.0, "amp": 0.95, "glide": 0.12, "g_amp": 0.12, "speed": 6.5, "legs": 0.14, "neck": 0.0, "beak": 0.65, "scare": 15.0},
	"starling": {"body": B.BIRD, "size": 0.25, "a": "2e2c36", "b": "1d1b23", "hz": 11.0, "amp": 0.95, "glide": 0.25, "g_amp": 0.1, "speed": 11.0, "legs": 0.0, "neck": 0.0, "beak": 1.0},
	"butterfly": {"body": B.INSECT, "size": 0.13, "kind": 0, "a": "2a2420", "wings": ["ffe27a", "fff6e8", "8cc4ff", "ff9d5c", "f6b8d8"], "hz": 6.0, "amp": 0.8, "rest": 0.55, "lag": 0.25, "stretch": 1.0, "glow": 0.0},
	"bee": {"body": B.INSECT, "size": 0.05, "kind": 3, "a": "e8b030", "wings": ["dfe8f0"], "hz": 38.0, "amp": 0.45, "rest": 0.25, "lag": 0.0, "stretch": 1.1, "glow": 0.0},
	"dragonfly": {"body": B.INSECT, "size": 0.13, "kind": 2, "a": "2f9fb2", "wings": ["dff4ff"], "hz": 24.0, "amp": 0.32, "rest": 0.05, "lag": 1.6, "stretch": 2.0, "glow": 0.0},
	"moth": {"body": B.INSECT, "size": 0.16, "kind": 1, "a": "6a5a48", "wings": ["f0dcb0", "e8c890", "fff0d0"], "hz": 13.0, "amp": 0.65, "rest": 0.3, "lag": 0.3, "stretch": 1.0, "glow": 0.0},
	"glowmoth": {"body": B.INSECT, "size": 0.11, "kind": 1, "a": "5a6aa0", "wings": ["9fe8ff", "c9b0ff", "a8ffd8"], "hz": 9.0, "amp": 0.7, "rest": 0.35, "lag": 0.3, "stretch": 1.0, "glow": 2.6},
	"frog": {"body": B.FROG, "size": 0.13, "a": "5f8f3a", "b": "3e6a2a"},
}

enum { F_ANY, F_MEADOW, F_PATH, F_FLOWERS, F_BEES, F_BEACH, F_SEA, F_SHALLOWS, F_WATER, F_BANK, F_EDGE, F_LANTERN, F_PEAK, F_TREE, F_OPEN }

## a group type (web GROUPS row): lands = (sun, dusk, night) weights, max groups at once on 'high', spawn ring
## near…far (m), keep (recycle distance, m), spacing (m between groups of a type), follows (leaves on a land change),
## interval (s rest after a spawn), low_floor (min tier factor; web default 0.34), find, behaviour + its numbers
class Def:
	var id := ""
	var lands := Vector3.ZERO
	var max_n := 1
	var low_floor := 0.34
	var near := 0.0
	var far := 0.0
	var keep := 0.0
	var spacing := 0.0
	var follows := false
	var interval := 0.0
	var find := 0
	var beh := 0
	var sp := ""
	var n0 := 0.0
	var n1 := 0.0
	var r0 := 0.0
	var r1 := 0.0
	var h0 := 0.0
	var h1 := 0.0
	var how := 0
	var light := false


## web GROUPS (the five hero groups and `moths` are not here: their places are not in 2.1.0, see the doc)
const GROUPS := [
	# 曦光原 (sun land)
	{"id": "songbirds", "lands": [1, 0.15, 0], "max": 3, "near": 24, "far": 70, "keep": 120, "spacing": 22, "find": F_PATH, "beh": B.B_PERCH, "sp": "sparrow", "n": [5, 9]},
	{"id": "swallows", "lands": [1, 0.2, 0], "max": 1, "near": 10, "far": 30, "keep": 200, "spacing": 40, "follows": true, "find": F_MEADOW, "beh": B.B_SWOOP, "sp": "swallow", "n": [4, 6], "h": [1.2, 6]},
	{"id": "butterflies", "lands": [1, 0.25, 0], "max": 4, "near": 10, "far": 40, "keep": 60, "spacing": 12, "find": F_FLOWERS, "beh": B.B_INSECT, "sp": "butterfly", "n": [4, 7], "how": B.H_WANDER},
	{"id": "bees", "lands": [1, 0, 0], "max": 2, "near": 8, "far": 40, "keep": 55, "spacing": 10, "find": F_BEES, "beh": B.B_INSECT, "sp": "bee", "n": [6, 10], "how": B.H_BEE},
	{"id": "leapers", "lands": [1, 1, 0], "max": 2, "near": 10, "far": 70, "keep": 110, "spacing": 25, "find": F_WATER, "beh": B.B_LEAP, "sp": ""},
	{"id": "treebirds", "lands": [1, 0.4, 0], "max": 3, "near": 18, "far": 80, "keep": 140, "spacing": 30, "find": F_TREE, "beh": B.B_PERCH, "sp": "finch", "n": [5, 9]},
	{"id": "starlings", "lands": [1, 0.3, 0], "max": 1, "low_floor": 1.0, "near": 60, "far": 180, "keep": 360, "spacing": 200, "interval": 25, "find": F_OPEN, "beh": B.B_MURMUR, "sp": "starling"},
	{"id": "dragonflies", "lands": [1, 0.8, 0], "max": 2, "near": 8, "far": 40, "keep": 60, "spacing": 12, "find": F_EDGE, "beh": B.B_INSECT, "sp": "dragonfly", "n": [2, 4], "how": B.H_DART},
	{"id": "fish", "lands": [1, 1, 0], "max": 3, "near": 10, "far": 45, "keep": 70, "spacing": 14, "find": F_WATER, "beh": B.B_FISH, "sp": ""},
	# coast and peaks
	{"id": "gulls", "lands": [0.8, 0.6, 0], "max": 2, "near": 25, "far": 80, "keep": 140, "spacing": 30, "find": F_BEACH, "beh": B.B_PERCH, "sp": "gull", "n": [3, 6]},
	{"id": "gullsky", "lands": [0.8, 0.6, 0], "max": 2, "near": 25, "far": 90, "keep": 160, "spacing": 40, "find": F_SEA, "beh": B.B_CIRCLE, "sp": "gull", "n": [2, 4], "r": [12, 22], "h": [8, 16]},
	{"id": "eagles", "lands": [1, 1, 0.3], "max": 1, "near": 40, "far": 160, "keep": 320, "spacing": 80, "find": F_PEAK, "beh": B.B_CIRCLE, "sp": "eagle", "n": [1, 2], "r": [24, 40], "h": [38, 60]},
	# 薄暮林 (dusk land)
	{"id": "crows", "lands": [0, 1, 0.1], "max": 2, "near": 24, "far": 70, "keep": 120, "spacing": 25, "find": F_MEADOW, "beh": B.B_PERCH, "sp": "crow", "n": [4, 7]},
	{"id": "crowsky", "lands": [0.76, 1, 0], "max": 1, "low_floor": 0.72, "near": 30, "far": 90, "keep": 180, "spacing": 60, "find": F_ANY, "beh": B.B_CIRCLE, "sp": "crow", "n": [3, 5], "r": [16, 26], "h": [18, 28]},
	{"id": "geese", "lands": [1, 1, 0], "max": 1, "low_floor": 1.0, "interval": 40, "near": 0, "far": 1, "keep": 1e9, "spacing": 0, "follows": true, "find": F_ANY, "beh": B.B_SKEIN, "sp": "goose"},
	{"id": "frogs", "lands": [0.8, 1, 0.3], "max": 2, "near": 10, "far": 40, "keep": 60, "spacing": 10, "find": F_BANK, "beh": B.B_FROG, "sp": "frog"},
	{"id": "cranes", "lands": [0.82, 1, 0], "max": 1, "near": 25, "far": 80, "keep": 140, "spacing": 30, "find": F_SHALLOWS, "beh": B.B_PERCH, "sp": "crane", "n": [2, 4]},
	# 常夜原 (night land)
	{"id": "glowmoths", "lands": [0, 0.2, 1], "max": 3, "near": 8, "far": 40, "keep": 60, "spacing": 12, "find": F_FLOWERS, "beh": B.B_INSECT, "sp": "glowmoth", "n": [5, 8], "how": B.H_WANDER},
	{"id": "lightfish", "lands": [0, 0.2, 1], "max": 3, "near": 10, "far": 45, "keep": 70, "spacing": 14, "find": F_WATER, "beh": B.B_FISH, "sp": "", "light": true},
	{"id": "bats", "lands": [0, 0.1, 1], "max": 1, "near": 10, "far": 30, "keep": 200, "spacing": 40, "follows": true, "find": F_ANY, "beh": B.B_SWOOP, "sp": "bat", "n": [4, 6], "h": [2.5, 8]},
	{"id": "jellies", "lands": [0, 0, 1], "max": 2, "near": 20, "far": 70, "keep": 110, "spacing": 25, "find": F_EDGE, "beh": B.B_JELLY, "sp": ""},
]
## instance caps per body on 'high' (web CAPS; leaper drawn by the frog body)
const CAPS := {"bird": 150, "insect": 110, "frog": 10, "fish": 24, "jelly": 12, "leaper": 6}
## the web's landmarks the bees visit (src/data/landmarks.js: flower_valley, bee_garden)
const BEE_PLACES := [[-450.0, 330.0, 95.0], [-1700.0, -180.0, 11.0]]
## web bellPaving's bounding box (the City of Magic paving; BELL box) and journeyIndoor's two rooms
const BELL_BOX := [-2157.0, -609.0, 234.0, 157.0]
const INDOOR := [[2220.0, 48.0, 10.0, 9.0], [2055.0, -35.0, 10.0, 10.0]]

var defs: Array = []              # [Def]
var by_id: Dictionary = {}        # id -> Def
var species: Dictionary = {}      # name -> Brains.Sp
var brains
var poi: Dictionary = {}
var anchors: Array = []           # [Vector2]
var mountain := Vector4(-20, -540, 250, 165)
var veil := Vector4(1e5, 1e5, 300, 620)   # x, z, inner, outer
var _rgrid: Dictionary = {}       # Vector2i cell (RG m) -> PackedFloat32Array of road segments (ax, az, bx, bz) within RG
const RG := 32.0
var _lav: Dictionary = {}         # chunk key -> {cell key: true} (4 m cells holding lavender)
var _inst_rows: Dictionary = {}


func _init(b) -> void:
	brains = b
	for k in SPECIES:
		species[k] = _species(k, SPECIES[k])
	for row in GROUPS:
		var d := Def.new()
		d.id = row.id
		d.lands = Vector3(row.lands[0], row.lands[1], row.lands[2])
		d.max_n = int(row.max)
		d.low_floor = float(row.get("low_floor", 0.34))
		d.near = float(row.near)
		d.far = float(row.far)
		d.keep = float(row.keep)
		d.spacing = float(row.spacing)
		d.follows = bool(row.get("follows", false))
		d.interval = float(row.get("interval", 0.0))
		d.find = int(row.find)
		d.beh = int(row.beh)
		d.sp = str(row.sp)
		var n: Array = row.get("n", [0, 0])
		var r: Array = row.get("r", [0, 0])
		var h: Array = row.get("h", [0, 0])
		d.n0 = n[0]; d.n1 = n[1]; d.r0 = r[0]; d.r1 = r[1]; d.h0 = h[0]; d.h1 = h[1]
		d.how = int(row.get("how", 0))
		d.light = bool(row.get("light", false))
		defs.append(d)
		by_id[d.id] = d
	_load_map()


static func _species(name: String, row: Dictionary) -> Object:
	var s := Brains.Sp.new()
	s.name = name
	s.body = int(row.body)
	s.size = float(row.size)
	s.a = Color(str(row.a))
	s.b = Color(str(row.get("b", row.a)))
	for k in ["hz", "amp", "glide", "g_amp", "speed", "legs", "neck", "beak", "scare", "rest", "lag", "stretch", "glow"]:
		if row.has(k):
			s.set(k, float(row[k]))
	s.kind = int(row.get("kind", 0))
	for w in row.get("wings", []):
		s.wings.append(Color(str(w)))
	return s


func _load_map() -> void:
	var f := FileAccess.get_file_as_string(DIR + "anchors.json")
	var j = JSON.parse_string(f) if f != "" else null
	if not (j is Dictionary):
		return
	poi = j.get("poi", {})
	for a in j.get("anchors", {}).values():
		anchors.append(Vector2(float(a.x), float(a.z)))
	var m: Dictionary = j.get("mountain", {})
	if not m.is_empty():
		mountain = Vector4(float(m.x), float(m.z), float(m.rx), float(m.rz))
	var v: Dictionary = j.get("veil", {})
	if not v.is_empty():
		veil = Vector4(float(v.x), float(v.z), float(v.inner), float(v.outer))
	for rd in j.get("roads", []):
		var pts: Array = rd.pts
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var lo := a.min(b) - Vector2(RG, RG)
			var hi := a.max(b) + Vector2(RG, RG)
			for ci in range(floori(lo.x / RG), floori(hi.x / RG) + 1):
				for cj in range(floori(lo.y / RG), floori(hi.y / RG) + 1):
					var k := Vector2i(ci, cj)
					if not _rgrid.has(k):
						_rgrid[k] = PackedFloat32Array()
					var seg: PackedFloat32Array = _rgrid[k]
					seg.append_array([a.x, a.y, b.x, b.y])
					_rgrid[k] = seg
	var ij = JSON.parse_string(FileAccess.get_file_as_string(DIR + "instances.json"))
	if ij is Dictionary:
		for row in ij.get("chunks", []):
			_inst_rows[row.key] = row


# ---- land --------------------------------------------------------------------------------------------------------------
## web veilAt (src/world/veil.js): 1 inside the Veil, 0 far away
func veil_at(x: float, z: float) -> float:
	var d := Vector2(x - veil.x, z - veil.y).length()
	return 1.0 - Brains.ss(veil.z, veil.w, d)


## web landWeights: (sun, dusk, night) from a veil value
static func land_weights(v: float) -> Vector3:
	var sun := 1.0 - Brains.ss(0.05, 0.18, v)
	var night := Brains.ss(0.74, 0.9, v)
	return Vector3(sun, maxf(0.0, 1.0 - sun - night), night)


static func land_match(d: Def, w: Vector3) -> float:
	return d.lands.dot(w)


# ---- map queries (web G.world) ------------------------------------------------------------------------------------------
## distance to the nearest road (web roadDist); INF beyond RG (every caller asks about less than 24 m)
func road_dist(x: float, z: float) -> float:
	var segs = _rgrid.get(Vector2i(floori(x / RG), floori(z / RG)))
	if segs == null:
		return INF
	var p: PackedFloat32Array = segs
	var best := INF
	for i in range(0, p.size(), 4):
		var ax := p[i]
		var az := p[i + 1]
		var bx := p[i + 2] - ax
		var bz := p[i + 3] - az
		var l2 := bx * bx + bz * bz
		var t := clampf(((x - ax) * bx + (z - az) * bz) / l2, 0.0, 1.0) if l2 > 0.0 else 0.0
		var dx := x - (ax + bx * t)
		var dz := z - (az + bz * t)
		best = minf(best, dx * dx + dz * dz)
	return sqrt(best)


## web isReserved: settlements, the city paving, rooms, roads, journey spots
func reserved(x: float, z: float, pad := 0.0) -> bool:
	var bp := 2.0 + pad
	if absf(x - BELL_BOX[0]) < BELL_BOX[2] + bp and absf(z - BELL_BOX[1]) < BELL_BOX[3] + bp:
		return true
	for r in INDOOR:
		if absf(x - r[0]) < r[2] + bp and absf(z - r[1]) < r[3] + bp:
			return true
	if road_dist(x, z) < 3.2 + pad:
		return true
	for k in RESERVED_POI:
		var p = poi.get(k)
		if p and Vector2(x - float(p.x), z - float(p.z)).length() < float(p.r) + pad:
			return true
	for a in anchors:
		if Vector2(x - a.x, z - a.y).length() < 4.0 + pad:
			return true
	return false


func slope(x: float, z: float) -> float:
	var W = brains.W
	return acos(clampf(W.ground_normal(x, z).y, -1.0, 1.0)) if W else 0.0


## web isWater: deep under the sea plane
func is_water(x: float, z: float) -> bool:
	return brains.ground(x, z) < -0.9


func depth(x: float, z: float) -> float:
	return brains.surface(x, z) - brains.ground(x, z)


func dry(x: float, z: float) -> bool:
	return brains.ground(x, z) > 0.3 and not is_water(x, z)


## angle toward water within r (8 directions), or NAN
func near_water(x: float, z: float, r: float) -> float:
	for i in 8:
		var a := i * TAU / 8.0
		if brains.ground(x + sin(a) * r, z + cos(a) * r) < -0.2:
			return a
	return NAN


func land_within(x: float, z: float, r: float) -> bool:
	for i in 8:
		var a := i * TAU / 8.0
		if brains.ground(x + sin(a) * r, z + cos(a) * r) > 0.5:
			return true
	return false


## lavender in the baked flora near (x, z) (the web's lavender fields; 4 m cells per chunk, read once per chunk)
func lavender_at(x: float, z: float) -> bool:
	var W = brains.W
	if W == null:
		return false
	var key: String = W.chunk_key(x, z)
	if not _lav.has(key):
		var cells := {}
		_lav[key] = cells
		var row = _inst_rows.get(key)
		if row is Dictionary:
			for b in row.get("blocks", []):
				if str(b.proto).find("lavender") < 0:
					continue
				var bytes := FileAccess.get_file_as_bytes(DIR + "instances/" + str(row.file))
				var o := int(b.offset)
				var n := int(b.count)
				var st := int(b.stride)
				if bytes.size() < o + n * st * 4:
					continue
				var f := bytes.slice(o, o + n * st * 4).to_float32_array()
				for i in n:
					cells[Vector2i(floori(f[i * st + 3] / 4.0), floori(f[i * st + 11] / 4.0))] = true
	var c: Dictionary = _lav[key]
	return c.has(Vector2i(floori(x / 4.0), floori(z / 4.0)))


# ---- spot finders (web find* functions): true when (x, z) suits the type; the spot goes to spot_* -----------------
var spot_x := 0.0
var spot_z := 0.0
var spot_y := 0.0
var has_y := false
var wa := 0.0
var has_wa := false
var crown_r := 0.0
var crown_top := 0.0
var has_crown := false
const NO_PATH_POI := ["village", "foxvillage", "town", "shrine"]
const RESERVED_POI := ["hometown", "trial", "practice"]


func _ok(x: float, z: float) -> bool:
	spot_x = x
	spot_z = z
	return true


func find(d: Def, x: float, z: float) -> bool:
	has_y = false
	has_wa = false
	has_crown = false
	match d.find:
		F_ANY:
			return _ok(x, z)
		F_MEADOW:
			return dry(x, z) and slope(x, z) < 0.35 and not reserved(x, z, 2.0) and _ok(x, z)
		F_PATH:   # songbirds peck on paths and bare ground: the meadow grass would hide a 25 cm bird
			if not dry(x, z) or slope(x, z) >= 0.3 or road_dist(x, z) > 2.2:
				return false
			for id in NO_PATH_POI:
				var p = poi.get(id)
				if p and Vector2(x - float(p.x), z - float(p.z)).length() < float(p.r) * 0.8:
					return false
			return _ok(x, z)
		F_FLOWERS:
			return dry(x, z) and slope(x, z) < 0.4 and not reserved(x, z, 1.0) and road_dist(x, z) >= 3.0 and _ok(x, z)
		F_BEES:   # lavender fields (baked flora), the bee garden, the flower valley
			if not dry(x, z):
				return false
			if lavender_at(x, z):
				return _ok(x, z)
			for l in BEE_PLACES:
				if Vector2(x - l[0], z - l[1]).length() < l[2] + 12.0:
					return _ok(x, z)
			return false
		F_BEACH:
			var h: float = brains.ground(x, z)
			if h < 0.15 or h > 4.0 or reserved(x, z, 1.0) or slope(x, z) >= 0.35:
				return false
			for i in 8:
				var a := i * TAU / 8.0
				if is_water(x + sin(a) * 14.0, z + cos(a) * 14.0) and depth(x + sin(a) * 30.0, z + cos(a) * 30.0) > 3.0:
					return _ok(x, z)
			return false
		F_SEA:
			if depth(x, z) < 2.0 or is_nan(near_water(x, z, 1.0)) or not land_within(x, z, 45.0):
				return false
			spot_y = 0.0
			has_y = true
			return _ok(x, z)
		F_SHALLOWS:
			var h: float = brains.ground(x, z)
			if h > -0.15 or h < -0.65:
				return false
			spot_y = h
			has_y = true
			return _ok(x, z)
		F_WATER:
			if brains.ground(x, z) > -1.0:
				return false
			spot_y = 0.0
			has_y = true
			return _ok(x, z)
		F_BANK:
			var h: float = brains.ground(x, z)
			if h < 0.04 or h > 1.6 or reserved(x, z, 0.5):
				return false
			wa = near_water(x, z, 2.5)
			has_wa = not is_nan(wa)
			return has_wa and _ok(x, z)
		F_EDGE:
			var h: float = brains.ground(x, z)
			if h > 1.5 or is_nan(near_water(x, z, 4.0)):
				return false
			spot_y = maxf(h, 0.0)
			has_y = true
			return _ok(x, z)
		F_PEAK:
			return Vector2((x - mountain.x) / mountain.z, (z - mountain.y) / mountain.w).length() <= 1.25 and _ok(x, z)
		F_TREE:   # a tall tree near (x, z): its crown top is the perch
			var C = G.sys("craft")
			if C == null or not C.has_method("trees_near"):
				return false
			for t in C.trees_near(Vector3(x, 0.0, z), 24.0):
				if float(t.height) < 6.0:
					continue
				var p: Vector3 = t.pos
				crown_r = maxf(2.6, minf(4.5, float(t.get("radius", 2.0)) * 0.55))
				crown_top = p.y + float(t.height) * 0.9
				spot_y = crown_top
				has_y = true
				has_crown = true
				return _ok(p.x, p.z)
			return false
		F_OPEN:   # open ground over the countryside for the murmuration
			return brains.ground(x, z) >= 1.0 and not reserved(x, z, 20.0) and _ok(x, z)
	return false
