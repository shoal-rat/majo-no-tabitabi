extends RefCounted
## What goes through her head at a fire: campfire.think.<set>.<n>, a set for every kind of place, land, weather and hour, and
## one for all of them. What she has just thought does not come again for a long while.

const KEEP := 48                # lines she remembers having thought
const WEIGHT := {"any": 2.0, "place": 3.0, "land": 4.0, "weather": 4.0, "hour": 3.0}

static var _count := {}


static func many(set_: String) -> int:
	if not _count.has(set_):
		var n := 0
		while G.has_text("campfire.%s.%d" % [set_, n]):
			n += 1
		_count[set_] = n
	return _count[set_]


## The land round p: shore, wet, snow, high, woods or field.
static func land(p: Vector3) -> String:
	var W = G.sys("world")
	var C = G.sys("craft")
	if W == null:
		return "field"
	var look = G.sys("look")
	if look and look.get("seasons") and look.seasons.snow_at(p.x, p.z) > 0.4:
		return "snow"
	var sea := 0
	var water := 0
	for i in 12:
		var d := Vector2.from_angle(TAU * i / 12.0)
		sea += int(W.height_at(p.x + d.x * 90.0, p.z + d.y * 90.0) < -0.5)
		water += int(W.water_level_at(p.x + d.x * 22.0, p.z + d.y * 22.0) > W.height_at(p.x + d.x * 22.0, p.z + d.y * 22.0) + 0.05)
	if sea >= 3:
		return "shore"
	if water >= 2:
		return "wet"
	if p.y > 75.0:
		return "high"
	return "woods" if C and C.trees_near(p, 26.0).size() >= 7 else "field"


## The sets that fit this place and hour: [[set, weight], …].
static func sets(o: Dictionary) -> Array:
	var out := [["think.any", WEIGHT.any], ["think." + str(o.get("kind", "own")), WEIGHT.place], ["think." + land(o.pos), WEIGHT.land]]
	var sky = G.sys("sky")
	var E = G.sys("elements")
	if sky:
		var h: float = sky.hour()
		out.append(["think." + ("dawn" if h >= 4.5 and h < 8.0 else "noon" if h >= 10.5 and h < 14.5 else "dusk" if h >= 16.5 and h < 19.5 else "night" if h >= 20.0 or h < 4.5 else "any"), WEIGHT.hour])
		var night := float(sky.weather.get("night", 0.0))
		if E and E.is_raining_at(o.pos.x, o.pos.z) or float(sky.weather.get("rain", 0.0)) > 0.3:
			out.append(["think.rain", WEIGHT.weather * 2.0])
		elif night > 0.7 and float(sky.weather.get("cloud", 1.0)) < 0.45:
			out.append(["think.stars", WEIGHT.weather])
	return out


static func one(st: Dictionary, o: Dictionary, rng: RandomNumberGenerator) -> String:
	return _pick(st, sets(o), rng)


static func woke(st: Dictionary, hour: String, rng: RandomNumberGenerator) -> String:
	return _pick(st, [["woke." + hour, 1.0]], rng)


static func _pick(st: Dictionary, from: Array, rng: RandomNumberGenerator) -> String:
	var said: Array = st.get_or_add("said", [])
	var fresh := []
	var sum := 0.0
	for s in from:
		var left := range(many(s[0])).map(func(n): return "%s.%d" % [s[0], n]).filter(func(k): return not said.has(k))
		if not left.is_empty():
			fresh.append([left, s[1]])
			sum += s[1]
	var key := ""
	if fresh.is_empty():                       # all of them thought already: the one longest ago
		for k in said:
			if from.any(func(s): return str(k).begins_with(s[0] + ".")):
				key = k
				break
		said.erase(key)
	else:
		var at := rng.randf() * sum
		for f in fresh:
			at -= f[1]
			if at <= 0.0 or f == fresh[-1]:
				key = f[0][rng.randi() % f[0].size()]
				break
	if key == "":
		return ""
	said.append(key)
	while said.size() > KEEP:
		said.pop_front()
	return G.t("campfire." + key)
