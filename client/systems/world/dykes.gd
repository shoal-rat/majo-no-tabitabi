extends "res://systems/world/crags.gd"
## The dykes of the fire mountain (docs/systems/map-design.md §7), after those that run out from Shiprock (New Mexico): once
## its flanks split like the spokes of a wheel and lava filled the splits; ash washes away, lava does not, so its walls stand
## out of the slope now, a few metres thick, broken into blocks, breached here and there. Every way and place lies in a breach.

const DYKES := {"id": "dykes", "at": Vector2(-1665, -1290), "dip": Vector2.ZERO, "step": 0.0, "rise": 18.0, "wet": false, "seed": 211}
## The mountain's middle, its eastern horn, and where a notch stands open beside its summit. In the height grid the rim has two
## equal horns, and the mountain looks like a cat's head.
const CONE := Vector2(-1665, -1290)
const HORN := Vector2(-1528, -1290)
const NOTCH := Vector2(-1742, -1146)
const RAYS := 15
const DARK := 0.56          # basalt, darker and colder than the cinder it stands in (the paint's shade, v_col.a)


static var _worn := PackedInt32Array()     # the ground that has fallen in: nothing the plan has set stands on it


## The crater's rim as it stands now: the eastern horn has fallen in to a long low shoulder with a few teeth.
static func wear_rim(mp, h: PackedFloat32Array, n: int) -> void:
	_worn = PackedInt32Array()
	for spot: Vector2 in [HORN, NOTCH]:
		var reach := 112 if spot == HORN else 44
		var side := reach + 1          # (2 m a cell, both ways)
		var i0 := int((spot.x + 2560.0) * 0.5) - reach / 2
		var j0 := int((spot.y + 2560.0) * 0.5) - reach / 2
		var out := (spot - CONE).normalized()
		var d := PackedFloat32Array()
		d.resize(side * side)
		for j in side:
			for i in side:
				var k := (j0 + j) * n + i0 + i
				var p := Vector2((i0 + i) * 2.0 - 2560.0, (j0 + j) * 2.0 - 2560.0)
				var by := 0.0
				if spot == HORN:
					var cap := 203.0 + 5.0 * sin(p.x * 0.09 + p.y * 0.052) + 3.0 * sin(p.y * 0.19)
					by = minf(0.0, (cap - h[k]) * 0.9)
				else:
					var q := p - spot
					var along := q.dot(out.orthogonal()) / 10.0
					by = -23.0 * exp(-along * along) * (1.0 - smoothstep(10.0, 38.0, absf(q.dot(out))))
				if p.distance_to(spot) > reach - 2.0 or by > -0.02:
					continue
				d[j * side + i] = by
				h[k] += by
				if by < -0.5:
					_worn.append(int((p.y + 2560.0) / CELL) * int(5120.0 / CELL) + int((p.x + 2560.0) / CELL))
		mp.register_region("crater", i0, j0, side, side, d)


## The flanks are cut into gullies that run straight down, fifteen of them (the paint draws them: render/terrain_body.gdshaderinc):
## 1 on the floor of one, -1 on the rib between two.
static func gully(p: Vector2) -> float:
	var q := p - CONE
	var a := q.angle()
	return cos(15.0 * a + 1.7 * sin(q.length() / 90.0) + 2.1 * sin(2.0 * a + 0.7))


## What the plan has planted on the steep ribs is gone: trees hold in the gullies and on the gentle ground below.
func _strip() -> void:
	var near := {}
	for k in _ways:
		for q: Vector4 in _ways[k]:
			if Vector2(q.x, q.z).distance_to(CONE) < 560.0:
				var e := ceili((q.w + 5.0) / 8.0)
				for j in range(-e, e + 1):
					for i in range(-e, e + 1):
						near[Vector2i(floori(q.x / 8.0) + i, floori(q.z / 8.0) + j)] = true
	for j in range(-128, 129):
		for i in range(-128, 129):
			var q := CONE + Vector2(i, j) * CELL + Vector2(1.5, 1.5)
			var d := q.distance_to(CONE)
			if d < 125.0 or d > 510.0 or gully(q) > 0.45 or near.has(Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))):
				continue
			if W.height_at(q.x, q.y) > 14.0 and _lie(q).length() > 0.6:
				_cover(q)
	cells.append_array(_worn)


func _init(world, falls: Array, ways: Dictionary) -> void:
	super(world, 0, falls, ways)
	wall = DYKES
	_fine = 1.0


func build() -> void:
	var t0 := Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(wall.seed)
	var c: Vector2 = wall.at
	for k in RAYS:
		var d := Vector2.from_angle((k + rng.randf_range(-0.38, 0.38)) * TAU / RAYS)
		var rim := 100.0
		for r in range(100, 250, 6):
			if W.height_at(c.x + d.x * r, c.y + d.y * r) > W.height_at(c.x + d.x * rim, c.y + d.y * rim):
				rim = r
		var q := c + d * (rim + rng.randf_range(10.0, 80.0))
		_run(q, d, rng.randf_range(70.0, 240.0), rng.randf_range(3.4, 6.5), rng.randf_range(9.0, 21.0), rng)
	for b: Array in blocks:
		_stone(b[0], b[1], rng)
	_strip()
	ms = Time.get_ticks_msec() - t0


## One dyke from q down the flank: how long, how thick, how high at its best.
func _run(q: Vector2, dir: Vector2, length: float, thick: float, high: float, rng: RandomNumberGenerator) -> void:
	var gone := 0.0
	var beat := rng.randf() * TAU
	while gone < length:
		var y: float = W.height_at(q.x, q.y)
		var g := _lie(q)
		var steep := g.length()
		if y < 7.0 or steep < 0.28 or steep > 1.7:
			return
		dir = (dir * 0.94 - g / steep * 0.06).normalized()       # (they run out from the middle, whichever way the slope turns)
		var long := rng.randf_range(4.0, 15.0)
		# (it swells and sinks along its way, and tapers off at both ends)
		var h := high * minf(1.0, 0.25 + 0.05 * minf(gone, length - gone)) * (0.62 + 0.38 * sin(beat + gone * 0.085)) * rng.randf_range(0.5, 1.15)
		var at := Vector3(q.x, y, q.y)
		var free := h > 1.8 and _open(q.x, q.y) and _open(q.x + dir.x * long * 0.6, q.y + dir.y * long * 0.6) \
			and not _in_the_way(at, dir, thick * 0.5 + 1.0, long * 0.5 + 1.0) and not _in_the_way(at, -dir, thick * 0.5 + 1.0, long * 0.5 + 1.0)
		if free and rng.randf() < 0.93:
			_block(at, dir, long * 1.3, thick * rng.randf_range(0.76, 1.2), h, minf(steep, 1.05), rng)
		elif free:      # fallen
			for i in rng.randi_range(2, 4):
				var p := q + dir * rng.randf_range(-4.0, 9.0) + dir.orthogonal() * rng.randf_range(-1.6, 1.6) * thick
				if _open(p.x, p.y):
					blocks.append([Vector3(p.x, W.height_at(p.x, p.y), p.y), rng.randf_range(0.8, 2.6)])
		q += dir * long * 0.84
		gone += long * 0.84


## One block of it: eight uneven sides, a break half way up, a head that falls with the slope.
func _block(at: Vector3, dir: Vector2, long: float, thick: float, high: float, steep: float, rng: RandomNumberGenerator) -> void:
	const PLAN := [[-0.5, -0.24], [-0.33, -0.5], [0.3, -0.5], [0.5, -0.27], [0.5, 0.22], [0.32, 0.5], [-0.35, 0.5], [-0.5, 0.29]]
	var side := Vector2(-dir.y, dir.x)
	var plan := PackedVector2Array()
	for p: Array in PLAN:
		plan.append(Vector2(p[0] * long * rng.randf_range(0.9, 1.06), p[1] * thick * rng.randf_range(0.82, 1.14)))
	var lean := side * rng.randf_range(-0.12, 0.12) * high
	var tip := side * rng.randf_range(-0.35, 0.35)
	var mid := rng.randf_range(0.36, 0.7)
	var rings: Array = []
	for level: Array in [[0.0, 1.16, 0.7], [mid, 1.0, 1.0], [0.93, 0.88, 1.0], [1.0, 0.7, 1.0], [1.0, 0.0, 1.0]]:
		var pts := PackedVector3Array()
		var tone := PackedFloat32Array()
		var up: float = level[0]
		for k in plan.size():
			var o: Vector2 = plan[k] * float(level[1]) * (rng.randf_range(0.93, 1.07) if up > 0.0 and level[1] > 0.0 else 1.0)
			var p := Vector2(at.x, at.z) + dir * o.x + side * o.y + lean * up
			var y := at.y - steep * o.x * lerpf(1.0, 0.9, up) + high * up      # (its crest falls with the slope: a fin, no flight of stairs)
			if up == 0.0:
				y = minf(W.height_at(p.x, p.y), y) - 2.0
			else:
				y += (tip.x * side.x + tip.y * side.y) * o.y * up + (rng.randf_range(-0.05, 0.05) * high if level[1] > 0.0 else 0.0)
			pts.append(Vector3(p.x, y, p.y))
			tone.append(DARK * float(level[2]))
		pts.append(pts[0])
		tone.append(tone[0])
		rings.append([pts, tone, 0.35 if up > 0.9 else 0.0, up == mid])
	var grp := _group(Vector2(at.x, at.z))
	_skin(grp.near, rings, grp)
	_skin(grp.far, rings.filter(func(r: Array) -> bool: return not r[3]), {})
	pillars += 1
	var u := -long * 0.5
	while u <= long * 0.5:
		for v: float in [-0.5, 0.0, 0.5]:
			_cover(Vector2(at.x, at.z) + dir * u + side * v * thick)
		u += 3.0
