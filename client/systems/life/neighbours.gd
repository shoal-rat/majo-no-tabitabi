extends RefCounted
## Households of the six outlying districts. The town plan owns the lanes and
## counters. Sample journeys by time so a return trip doesn't restart the town.
const Bodies := preload("res://systems/life/city_bodies.gd")
const Plan := preload("res://systems/life/city_plan.gd")
const DYES := ["335575", "a14232", "438075", "713954", "c1823e", "3b5262", "674684", "486344"]
const HAIR := ["5a3525", "43353c", "8b5a29", "b37948", "dac395", "79503b", "51414b"]
const TRIM := ["e9d699", "ffe6c4", "d6a442", "8dd9da"]
const REACH := 158.0

class Resident extends Bodies.Agent:
	var offset := 0.0
	var rate := 1.0
	var lane := 0.0
	var carrying := false
	var night := false
	var at_counter := false
	var customer := false
	var base_yaw := 0.0
	var initial := true
	var flying := false


class Street:
	var points: PackedVector3Array
	var run := PackedFloat32Array([0])
	var length := 0.0
	var area: AABB
	var people: Array[Resident] = []

	func _init(path: PackedVector3Array) -> void:
		points = path
		area = AABB(path[0], Vector3.ZERO)
		for i in range(1, path.size()):
			area = area.expand(path[i])
			length += path[i].distance_to(path[i - 1])
			run.append(length)
		area = area.grow(REACH + 4)

	func at(d: float) -> Vector3:
		var i := clampi(run.bsearch(d), 1, run.size() - 1)
		return points[i - 1].lerp(points[i], clampf((d - run[i - 1]) / (run[i] - run[i - 1]), 0, 1))


var streets: Array[Street] = []
var count := 0
var visible := 0
var time := 0.0
var _first := 0
var _town := false


func setup(pool: Bodies.Pool, first: int, tier: float, small: bool) -> void:
	var w = G.sys("world")
	if not w or not w.districts.active:
		return
	_town = small
	_first = first
	for route in w.districts.routes:
		if (route.city == "Home") != small:
			continue
		var street := Street.new(route.points)
		streets.append(street)
		var n := maxi(2, roundi(2 * route.pairs * tier))
		for i in n:
			var a := _make(pool, street)
			a.offset = (i + 0.31) / n
			a.rate = (1.07 if route.service else 0.91) + 0.05 * (a.id % 6)
			a.lane = 0.61 + 0.22 * (a.id % 4)
			a.night = i == 0 or (not route.service and i % 5 == 1)
			a.carrying = route.service and i % 3 != 0
			if a.carrying and a.body <= 2:
				a.flags |= 2
	if not small:
		_airmail(pool, w.districts, tier)
	for counter in w.districts.counters:
		if (counter.city == "Home") != small:
			continue
		var f: Vector3 = counter.front
		var p: Vector3 = counter.p
		var booth := Street.new(PackedVector3Array([p - f * 1.19, p + f * 1.73]))
		streets.append(booth)
		var buyer: bool = counter.open and tier >= 0.5
		for j in (2 if buyer else 1):
			var a := _make(pool, booth)
			a.at_counter = true
			a.customer = j == 1
			var spot: Vector3 = booth.points[j]
			a.x = spot.x
			a.y = spot.y
			a.z = spot.z
			a.base_yaw = atan2(f.x, f.z) + j * PI
			a.offset = fposmod(p.x + p.z * 3.1, 8.0)


## A closed postal circuit above the market. Compute a height envelope
## once in both directions so riders climb before reaching each ridge.
func _airmail(pool: Bodies.Pool, d, tier: float) -> void:
	if not pool.has_body(1):
		return
	var path := PackedVector3Array()
	var heights := PackedFloat32Array()
	var n := 240
	for i in n:
		var a := TAU * i / n
		var x := -2160 + 396 + 36 * sin(a)
		var z := -520 - 87 + 85 * cos(a)
		path.append(Vector3(x, 0, z))
		var y := 41.0
		for t in range(-1, 2):
			y = maxf(y, d.roof(x + t * 1.5, z) + 3.0)
			y = maxf(y, d.roof(x, z + t * 1.5) + 3.0)
		heights.append(y)
	for i in n:
		var p := path[i]
		for j in n:
			p.y = maxf(p.y, heights[j] - minf(absf(i - j), n - absf(i - j)) * 0.47)
		path[i] = p
	path.append(path[0])
	var street := Street.new(path)
	streets.append(street)
	var total := maxi(2, roundi(6 * tier))
	for j in total:
		var a := _make(pool, street)
		a.body = 1
		a.flying = true
		a.flags = 2
		a.clip = Bodies.RIDE
		a.offset = float(j) / total
		a.rate = 11.8
		a.night = j == 0


func _fly(a: Resident, street: Street) -> void:
	var d := fposmod(time * a.rate + a.offset * street.length, street.length)
	var p := street.at(d)
	var v := street.at(fposmod(d + 2, street.length)) - street.at(fposmod(d - 2, street.length))
	var next := street.at(fposmod(d + 5, street.length)) - p
	a.x = p.x
	a.y = p.y + 0.36 * sin(time * 1.32 + a.id)
	a.z = p.z
	a.pitch = -asin(clampf(v.normalized().y, -0.42, 0.42))
	a.yaw = atan2(v.x, v.z)
	a.bank = clampf(-2 * angle_difference(a.yaw, atan2(next.x, next.z)), -0.35, 0.35)
	a.flutter = 0.8


func _make(pool: Bodies.Pool, street: Street) -> Resident:
	var a := Resident.new()
	a.id = count + _first
	count += 1
	assert(a.id < pool.pal_img.get_height())
	var i := a.id
	a.body = (3 + i % 2) if _town or i % 4 < 2 else (i % 3)
	if not pool.has_body(a.body):
		for k in pool.bodies.size():
			if pool.has_body(k):
				a.body = k
				break
	a.flags = 1 if a.body >= 3 or i % 5 == 0 else 0
	a.scale = 0.92 + (i % 9) * 0.018
	a.clip_t = i * 0.35
	var coat := Color(DYES[(i * 3) % 8]).srgb_to_linear()
	var over := Color(DYES[(i * 3 + 3) % 8]).srgb_to_linear() if a.body == 3 else coat.darkened(0.13)      # her shawl | the hat
	pool.set_palette(i, coat, over,
		Color(HAIR[(i * 5) % 7]).srgb_to_linear(), Color(TRIM[i % 4]).srgb_to_linear())
	street.people.append(a)
	return a


static func working(a: Resident, h: float) -> bool:
	if a.at_counter:
		return h >= 6.45 and h < 20.25
	return a.night or (h >= 5.8 + a.id % 5 * 0.42 and h < 18.4 + a.id % 7 * 0.58)


func _journey(a: Resident, street: Street, player: Vector3, dt: float) -> void:
	var duration := street.length / a.rate
	var leg := duration + 3.8
	var t := fposmod(time + a.offset * leg * 2.0, leg * 2.0)
	var forward := t < leg
	t = fmod(t, leg)
	var d := minf(t * a.rate, street.length)
	if not forward:
		d = street.length - d
	var dir := (street.at(d + 1.1) - street.at(d - 1.1)).normalized() * (1.0 if forward else -1.0)
	var p := street.at(d)
	var cross := dir.cross(Vector3.UP)
	var offset := a.lane * smoothstep(0.0, 1.8, minf(d, street.length - d))
	var separation := player - p - cross * offset
	if absf(separation.y) < 2.2:
		var avoid := 1.0 - smoothstep(0.34, 2.8, separation.length())
		offset += avoid * (0.86 if separation.dot(cross) < 0 else -0.86)
	p += cross * offset
	a.x = p.x
	a.y = p.y
	a.z = p.z
	var pause := t > duration
	if pause:
		dir = dir.rotated(Vector3.UP, -0.85 * smoothstep(0.0, 1.4, t - duration))
	var heading := atan2(dir.x, dir.z)
	a.yaw = heading if a.initial else rotate_toward(a.yaw, heading, dt * 4.2)
	a.set_clip(Bodies.LISTEN if pause else (Bodies.CARRY if a.carrying else Bodies.WALK))


func _vendor(a: Resident, player: Vector3, dt: float) -> void:
	var diff := player - Vector3(a.x, a.y, a.z)
	var greet := not a.customer and diff.length_squared() < 23 and fmod(time + a.offset, 9.0) < 1.6
	var talk := fmod(time + a.offset, 8.0) < 3.94
	var heading := a.base_yaw
	if greet:
		heading += clampf(angle_difference(heading, atan2(diff.x, diff.z)), -1.3, 1.3)
	a.yaw = heading if a.initial else rotate_toward(a.yaw, heading, dt * 4.2)
	a.set_clip(Bodies.WAVE if greet else (Bodies.TALK if talk != a.customer else Bodies.LISTEN))


func draw(pool: Bodies.Pool, cam: Vector3, info: Dictionary, dt: float, city = null) -> void:
	time += dt
	visible = 0
	var sky = G.sys("sky")
	var hour: float = sky.hour() if sky else 12.0
	var player := Vector3(info.x, info.y, info.z)
	for street in streets:
		if not street.area.has_point(cam):
			continue
		for a in street.people:
			if a.flying:
				_fly(a, street)
			elif a.at_counter:
				_vendor(a, player, dt)
			else:
				_journey(a, street, player, dt)
			var p := Vector3(a.x, a.y, a.z)
			var d := p.distance_to(cam)
			var show := working(a, hour) and d < REACH
			if show and city and Plan.in_keep(city.flyers.keep, a.x, a.y, a.z, 0.0):
				show = false
			a.s_t = 1.0 if show else 0.0
			a.s = a.s_t if a.initial else move_toward(a.s, a.s_t, dt * 2.5)
			a.initial = false
			a.clip_t += dt * (a.rate if a.clip == Bodies.WALK or a.clip == Bodies.CARRY else 1.0)
			a.prev_t += dt
			a.fade = minf(a.fade + dt * 4.0, 1.0)
			if a.s < 0.002 or (city and d > 20 and not city.in_view(p + Vector3.UP, 1.7)):
				continue
			if pool.put(a, city._lod(d) if city else pool.lod_of(d)):
				visible += 1
