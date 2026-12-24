extends RefCounted
## What the chart writes on the open country beside the journey's own places (map.gd puts them there and keeps them apart),
## and the footpaths it dots in. Everything waits for her: a land, a shaped land and a hut until the veil has opened over
## it, a smaller place until she has stood in it, a path as far as she has seen it.

const MapFog := preload("res://ui/screens/menu/map_fog.gd")
## Tiers of a name on the chart (map.gd Place): 0 a country, 1 a place, 2 a district of the city, and of the open country:
const LAND := 3
const SITE := 4
## Where the name of an older land stands (data/map/lands.json "at"). Home, the heather, the pass and the deep wood carry
## the names of the countries they lie in.
const LANDS := {"hay": [[830, 150], [900, 330]], "steppe": [[330, -130], [20, -80]], "lakeside": [[-60, 500], [330, 560]],
	"alpine": [[60, -760], [700, -640], [-420, -640]], "birch": [[-900, -480], [-520, -330], [-1750, -760]],
	"avenue": [[-1790, -250], [-1700, 40]], "vale": [[-770, 480], [-440, 420], [-1100, 420]]}
## Huts that belong to a shaped land: its row in data/map/regions.json and the spot in it.
const HUTS := {"ice_hut": "calf_water", "stilt_hut": "glass_flats", "raft": "lampwick_fen", "sluice_house": "sky_stair"}

static var _ways: Array[PackedVector2Array] = []
static var _ways_at := -1


## [{id, name, x, z, tier}]
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var R = G.sys("regions")
	if R:
		for row: Dictionary in R.rows:
			var c: Array = row.centre
			if bool(R.state(row.id).get("seen", false)) or MapFog.seen_at(c[0], c[1]):
				_add(out, row.id, "regions.name.", c[0], c[1], 0)
			for spot: Dictionary in row.get("spots", []):
				if HUTS.get(spot.id) == row.id and MapFog.seen_at(spot.x, spot.z):
					_add(out, spot.id, "chart.hut.", spot.x, spot.z, SITE)
		for row: Dictionary in R.sites:
			if row.get("named", false) and bool(R.state(row.id).get("seen", false)):
				_add(out, row.id, "regions.name.", row.site[0], row.site[1], SITE)
	for id: String in LANDS:
		for p: Array in LANDS[id]:
			if MapFog.seen_at(p[0], p[1]):
				_add(out, id, "chart.land.", p[0], p[1], LAND)
				break
	return out


static func _add(out: Array[Dictionary], id: String, key: String, x: float, z: float, tier: int) -> void:
	if G.has_text(key + id):
		out.append({"id": id, "name": G.t(key + id), "x": x, "z": z, "tier": tier})


## The footpaths as far as she has seen them, in pieces.
static func ways() -> Array[PackedVector2Array]:
	if _ways_at == MapFog.version:
		return _ways
	_ways_at = MapFog.version
	_ways = []
	var W = G.sys("world")
	var T = W._mp.trails if W and W._mp else null
	for line: Dictionary in (T.lines if T else []):
		var run := PackedVector2Array()
		for p: Vector2 in line.pts:
			if MapFog.seen_at(p.x, p.y):
				run.append(p)
				continue
			if run.size() > 1:
				_ways.append(run)
			run = PackedVector2Array()
		if run.size() > 1:
			_ways.append(run)
	return _ways


## The dots of all ways in a window of `size` for draw_multiline: one every `gap` px along each way, `dot` px long.
static func dots(size: Vector2, shift: Vector2, scale: float, gap: float, dot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var view := Rect2(Vector2.ZERO, size).grow(8.0)
	for way in ways():
		var a := way[0] * scale + shift
		var left := gap * 0.5            # px to the next dot
		for i in range(1, way.size()):
			var b := way[i] * scale + shift
			var len := a.distance_to(b)
			if len > 0.001:
				if view.intersects(Rect2(a, b - a).abs().grow(1.0)):
					var u := (b - a) / len
					var s := left
					while s < len:
						var at := a + u * s
						out.append(at)
						out.append(at + u * dot)
						s += gap
					left = s - len
				else:
					left = gap - fposmod(len - left, gap)
			a = b
	return out
