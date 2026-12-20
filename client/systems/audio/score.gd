extends RefCounted
## The island's own score. Keep IDs stable for manual playback, saves, and event aliases.
const DIR := "res://assets/score/"
const REPEAT := 7.5
const EXPLORE: Array[String] = ["home", "forest", "sun", "dawn", "dusk", "night", "rain",
	"wood", "flowers", "ash", "lake", "ridge", "town", "crown", "flight", "pages", "tide"]
const DRAMA := ["title", "ending", "eclipse", "battle", "duel", "boss", "final"]
const LAYERS := {
	"bgm_battle": "bgm_battle_hot", "bgm_duel": "bgm_duel_hot",
	"bgm_boss": "bgm_boss_hot", "bgm_final": "bgm_final_hot",
	"bgm_flight": "bgm_flight_sail", "bgm_sun": "bgm_sun_steps",
	"bgm_forest": "bgm_forest_birds", "bgm_town": "bgm_town_square",
	"bgm_home": "bgm_home_lane", "bgm_tide": "bgm_tide_reply",
}
const CHIMES := ["sfx_koto_stinger_1", "sfx_koto_stinger_2", "sfx_learn_fanfare",
	"sfx_jingle_festival", "sfx_levelup", "sfx_levelup_chime"]
const CITY := ["town", "bellcrown", "bellkeep", "gate", "roof", "practice", "inn", "lookout"]
const OUTPOSTS := ["hometown", "farewell", "village", "foxvillage"]
# Smaller destinations win where their radii overlap, notably the flower field in the deep wood.
const PLACES := ["flowersea", "crown", "hometown", "farewell", "trial", "forest", "practice",
	"bellcrown", "trialLake", "highpass", "deepwood", "glowwood", "village", "foxvillage",
	"windshrine", "lake", "town", "eastshore", "southcape", "shrine", "crystal", "palace"]
const WATERS := ["lake", "trialLake", "eastshore", "southcape"]
const PEAKS := ["highpass", "windshrine", "frostpeak"]

var places: Dictionary
var terraces: Array = []
var mountain: Dictionary


func _init() -> void:
	var world: Dictionary = G.data("world", {})
	places = world.get("POI", {})
	mountain = world.get("MOUNTAIN", {})


func region(p: Vector2, districts) -> String:
	if districts != null and districts.active:
		# Use the exact expansion footprints. Convert each polygon once per session.
		if terraces.is_empty():
			for outline in [districts.EAST, districts.WEST, districts.NORTH]:
				terraces.append([districts.CAPITAL, PackedVector2Array(outline), "bellcrown"])
			for outline in [districts.HILL, districts.HARBOUR, districts.BELLS]:
				terraces.append([districts.HOME, PackedVector2Array(outline), "hometown"])
			for outline in [districts.VINE, districts.ROSE]:
				terraces.append([districts.CROWN, PackedVector2Array(outline), "crown"])
		for t: Array in terraces:
			if Geometry2D.is_point_in_polygon(p - t[0], t[1]):
				return t[2]
	for id in PLACES:
		var zone = places.get(id)
		if zone != null:
			var r := float(zone.r) + (14.0 if id != "deepwood" else 27.0)
			if p.distance_squared_to(Vector2(zone.x, zone.z)) < r * r:
				return id
	return ""


func altitude(x: float, z: float, ground: float, place: String) -> float:
	if PEAKS.has(place):
		return 1.0
	var high := smoothstep(94.0, 150.0, ground)
	if not mountain.is_empty():
		var d := Vector2((x - float(mountain.x)) / float(mountain.rx), (z - float(mountain.z)) / float(mountain.rz))
		high = maxf(high, 1.0 - smoothstep(0.65, 1.2, d.length()))
	return high


static func travel(e: Dictionary, current, flying: bool, page: bool) -> String:
	var place: String = e.region
	if not e.racing and not page and e.get("coast", 0) > 0 and e.alt < (97.0 if current == "tide" else 71.0):
		return "tide"
	# Keep the district audible under the eaves. High passes and ring races take the sky theme.
	if e.racing or (flying and (e.alt > 16.0 or not CITY.has(place) and place != "deepwood" and place != "crown")):
		return "flight"
	if page:
		return "pages"
	if CITY.has(place):
		return "town"
	if place == "crown":
		return "crown"
	if place == "flowersea":
		return "ash" if e.faded else "flowers"
	if place == "deepwood":
		return "wood"
	if e.snow > 0.52:
		return "ridge"
	if e.shower >= (0.24 if current == "rain" else 0.46):
		return "rain"
	if place == "forest" or place == "trial" or place == "glowwood":
		return "forest"
	if OUTPOSTS.has(place):
		return "night" if e.veil > 0.82 else "home"
	if place == "shrine" or place == "crystal" or place == "palace":
		return "pages"
	if e.mount > (0.39 if current == "ridge" else 0.65):
		return "ridge"
	if WATERS.has(place) or e.wet >= (0.17 if current == "lake" else 0.32) or e.river > 0.66:
		return "lake"
	if e.veil > 0.82:
		return "night"
	if e.veil > 0.1:
		return "dawn" if e.hour >= 0 and e.hour < 12 else "dusk"
	return "sun"


static func layer(id: String, e: Dictionary, fight: float) -> float:
	# Each live deck has its own gain, including during a fight → exploration crossfade.
	if e.is_empty():
		return 0.0
	match id:
		"bgm_tide":
			return 1.0 if e.get("coast", 0) == 2 else 0.0
		"bgm_home":
			if e.get("room", -1) >= 0:
				return 0.0
			return (1.0 - smoothstep(0.18, 0.76, e.veil)) * (1.0 - 0.82 * e.shower)
		"bgm_sun":
			return smoothstep(0.65, 5.5, e.pace) * (1.0 - 0.7 * e.shower)
		"bgm_town":
			return (1.0 - smoothstep(0.12, 0.82, e.veil)) * (1.0 - 0.68 * e.shower)
		"bgm_forest":
			return (1.0 - smoothstep(0.06, 0.65, e.veil)) * (1.0 - e.shower)
		"bgm_flight":
			if e.racing or e.boost:
				return 1.0
			return maxf(smoothstep(14.0, 27.0, e.speed), smoothstep(23.0, 96.0, e.alt) * 0.79)
	return fight
