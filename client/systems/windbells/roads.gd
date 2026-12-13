extends RefCounted
## One survey for interaction, scenery, map lines, streamed vegetation and the footpath channel.
const ROUTES := [
	{"id": "post", "center": Vector2(910, -72), "radius": Vector2(305, 239), "rest": 6,
	 "path": [Vector2(1130, -164), Vector2(1106, -142), Vector2(1080, -108), Vector2(1054, -84),
		Vector2(1038, -76), Vector2(1024, -66), Vector2(1000, -64), Vector2(972, -52),
		Vector2(930, -50), Vector2(916, -46), Vector2(886, -32), Vector2(858, -4)]},
	{"id": "snow", "center": Vector2(227, -680), "radius": Vector2(333, 290), "rest": 3,
	 "path": [Vector2(214, -530), Vector2(230, -544), Vector2(246, -556), Vector2(278, -586),
		Vector2(294, -604), Vector2(308, -622), Vector2(332, -644), Vector2(352, -644),
		Vector2(366, -658)]},
	{"id": "pass", "center": Vector2(-812, -555), "radius": Vector2(253, 375), "rest": 3,
	 "inner": [Vector2(-842, -538), Vector2(-842, -582), Vector2(-846, -625),
		Vector2(-854, -658), Vector2(-850, -710), Vector2(-848, -754)],
	 "path": [Vector2(-842, -538), Vector2(-858, -568), Vector2(-900, -606), Vector2(-916, -668),
		Vector2(-886, -728), Vector2(-848, -754)]},
	{"id": "south", "center": Vector2(1510, 530), "radius": Vector2(283, 275), "rest": 4,
	 "path": [Vector2(1660, 422), Vector2(1642, 442), Vector2(1640, 460), Vector2(1610, 490),
		Vector2(1582, 518), Vector2(1538, 518), Vector2(1522, 520), Vector2(1504, 532),
		Vector2(1474, 532)]},
	{"id": "sea", "center": Vector2(51, 550), "radius": Vector2(264, 228), "rest": 3,
	 "path": [Vector2(210, 522), Vector2(166, 522), Vector2(132, 538), Vector2(128, 560),
		Vector2(94, 569), Vector2(68, 553), Vector2(36, 552)]},
]

var cells := {}


func stamp(mp, bytes: PackedByteArray, n: int) -> void:
	for route in ROUTES:
		_stamp_line(mp, route.path, 1.65 if route.id == "pass" else 1.08)
		if route.has("inner"):
			_stamp_line(mp, route.inner, 0.62)
	for cell: Vector2i in cells:
		var offset := (cell.y * n + cell.x) * 8 + 2
		bytes.encode_half(offset, minf(bytes.decode_half(offset), maxf(0.0, cells[cell])))


func _stamp_line(mp, line: Array, width: float) -> void:
	for j in range(1, line.size()):
		var a: Vector2 = line[j - 1]
		var b: Vector2 = line[j]
		var lo := Vector2i(((a.min(b) - Vector2.ONE * 9.0 + Vector2.ONE * mp.HALF) / mp.STEP).floor())
		var hi := Vector2i(((a.max(b) + Vector2.ONE * 9.0 + Vector2.ONE * mp.HALF) / mp.STEP).ceil())
		for z in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var cell := Vector2i(x, z)
				var p: Vector2 = (Vector2(cell) + Vector2.ONE * 0.5) * mp.STEP - Vector2.ONE * mp.HALF
				var distance: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				if distance < 7.0:
					cells[cell] = minf(cells.get(cell, INF), distance * 1.4 - width)
		for z in range(lo.y >> 7, (hi.y >> 7) + 1):
			for x in range(lo.x >> 7, (hi.x >> 7) + 1):
				mp.mark_tile(x, z)


func cleared(x: float, z: float) -> bool:
	# Leave the neighbouring trees framing the view of the high bell.
	if z > -770 and z < -522 and absf(x + 845) < 18.0:
		return true
	return cells.get(Vector2i(floori((x + 2560.0) * 0.5), floori((z + 2560.0) * 0.5)), INF) < 2.85
