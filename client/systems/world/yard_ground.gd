extends RefCounted
## Foot traffic follows the actual doors, plinths and equipment of the
## rural sites. Draw once into the existing green (trail distance) channel.
## No new render pass, material, texture or grass-zone slot.
## Beside the hand-measured yards every house outside the city stands on trodden earth: tools/world/wall_frames.py lists the
## cells within a step of a wall. In the crown country the earth lies between the paving and the fronts, and people have
## worn a way to its gate.
const HALF := 2560.0
const FEET := "res://data/wall_frames.json"
const WORN := [[-1250.0, 455.0, 4.8, 43.5], [-1250.0, 456.5, 10.8, 10.8]]      # x, z, half sizes
const GATE := [Vector3(-1250.0, 414.0, 3.3), Vector3(-1249.2, 402.0, 3.0), Vector3(-1251.6, 390.0, 2.2), Vector3(-1250.6, 379.0, 1.3)]   # x, z, half width
var _bytes: PackedByteArray
var _n: int
var _cell: float
var _site: Vector2
var _angle: float


func stamp(bytes: PackedByteArray, n: int, landmarks: Array) -> void:
	_bytes = bytes
	_n = n
	_cell = 2.0 * HALF / n
	_feet()
	for row in landmarks:
		_site = Vector2(row.x, row.z)
		_angle = row.angle
		match str(row.kind):
			"farmstead":
				_farm()
			"charcoalCamp":
				_earth(0, 0, 3.78)
				_earth(-3, 5.86, 2.48, 1.94)
				_earth(-1.68, 3.42, 0.81, 2.35, -0.5)
				_earth(5.5, -2, 1.94, 1.49, 0.3)
				_earth(6.2, 2.5, 1.85, 1.48, -0.2)
				_earth(-6, 1.2, 1.92, 1.36, 1.4)
				_earth(2.5, 4.77, 1.18)
			"shepherdHut":
				_earth(0, 0, 3.07)
				_earth(0, 3.45, 1.35, 1.36)
			"hermitCottage":
				_earth(0, 0, 3.12, 2.58)
				_earth(-0.88, 2.9, 1.08)
			"windmills":
				_earth(0, 0, 4.06)
				_earth(-17, 9, 3.4)
				_earth(14, 13, 3.36)
				_earth(-4, 17, 3.64, 2.87, 0.5)
				_earth(3, 18, 1.88, 1.47, 0.4)
				_earth(-6.64, -7.5, 6.56, 1.93)
			"aqueduct":
				var bays := floori(float(row.len) / 9.2)
				for i in bays:
					if i == floori(bays * 0.36) + 1:
						continue
					_earth(0, -0.5 * float(row.len) + 9.2 * i, 1.65, 1.62)
			"watchtower":
				_earth(0, 0, 4.63)
			"lighthouse":
				_earth(0, 0, 4.22)
				_earth(0, 4, 1.24)
			"pier":
				_angle = 5.0 * PI / 16.0
				_earth(0, 10.1, 1.72, 10.98)
			"boathouse":
				_earth(0, 0, 2.94, 4.0)
			"well":
				_earth(0, 0, 2.02)
			"chapelRuin":
				# Leave the nave open to meadow flowers along its edges.
				for side in [-1, 1]:
					_earth(side * 3.56, 0, 0.85, 7.15)
				_earth(0, -6.5, 3.94, 0.89)
			"quarry":
				_earth(4, 10, 2.1, 2.15)
				_earth(-4.5, 12, 2.23, 0.87)
			"beaconKeep":
				for i in 18:
					if i in [4, 5, 12]:
						continue
					var a := i * TAU / 18.0
					_earth(20.0 * sin(a), 20.0 * cos(a), 3.72, 1.07, a + PI * 0.5)
				for side in [-1, 1]:
					_earth(side * 5.2, 0.0, 0.86, 5.5)
					_earth(0.0, side * 5.2, 5.5, 0.86)
	_bytes = PackedByteArray()


func _feet() -> void:
	if _n != 2560:      # the listed cells are those of the world's own grid
		return
	var doc = JSON.parse_string(FileAccess.get_file_as_string(FEET)) if FileAccess.file_exists(FEET) else null
	if not (doc is Dictionary):
		return
	for row: Array in doc.get("feet", {}).values():
		for k in range(0, row.size(), 3):
			var at := (int(row[k + 1]) * _n + int(row[k])) * 8 + 2
			_bytes.encode_half(at, minf(_bytes.decode_half(at), 0.2 + 0.055 * row[k + 2]))
	_site = Vector2.ZERO
	_angle = 0.0
	for r: Array in WORN:
		_earth(r[0], r[1], r[2], r[3])
	for k in GATE.size() - 1:
		for t in 8:
			var p: Vector3 = GATE[k].lerp(GATE[k + 1], t / 8.0)
			_earth(p.x, p.y, p.z)


func _farm() -> void:
	_earth(0, 0, 5.03, 3.46)
	_earth(14, -6, 4.48, 6.51)
	_earth(-10, -8, 2.86, 2.26)
	_earth(-5.5, -5, 1.71, 1.45, 0.1)
	_earth(23.8, 7.5, 5.42, 2.14)
	_earth(8, 4, 1.4, 2.35, 0.4)
	_earth(-4, 7, 1.67)
	# A softer trodden line between the well, the front step and cart.
	_earth(-2.66, 4.76, 0.64, 2.58, -0.49)
	_earth(3.1, 4.45, 4.66, 0.56, -0.04)


## Positive trail distances stay earthen. Merge by minimum so an existing
## road or flagstone court always retains its surface through the overlap.
func _earth(x: float, z: float, rx: float, rz := -1.0, yaw := 0.0) -> void:
	var centre := _site + Vector2(x, z).rotated(-_angle)
	var length := (rx if rz < 0.0 else Vector2(rx, rz).length()) + 4.0
	var low := Vector2i(((centre + Vector2.ONE * (HALF - length)) / _cell).floor())
	var high := Vector2i(((centre + Vector2.ONE * (HALF + length)) / _cell).ceil())
	var across := Vector2.from_angle(-_angle - yaw)
	var along := across.orthogonal()
	for j in range(maxi(0, low.y), mini(_n, high.y)):
		for i in range(maxi(0, low.x), mini(_n, high.x)):
			var d := Vector2((i + 0.5) * _cell - HALF, (j + 0.5) * _cell - HALF) - centre
			var edge := d.length() - rx
			if rz >= 0.0:
				var q := Vector2(absf(d.dot(across)) - rx, absf(d.dot(along)) - rz)
				edge = q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0)
			if edge > 3.56:
				continue
			var idx := (j * _n + i) * 8 + 2
			var soil := maxf(0.12, 0.21 + 1.23 * edge)
			_bytes.encode_half(idx, minf(_bytes.decode_half(idx), soil))
