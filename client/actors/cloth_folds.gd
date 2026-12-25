@tool
extends RefCounted
## The supporting cast's clothes cut fuller, in the rig's bind space: sleeves slim to the elbow and then a soft bell, or gathered into
## a cuff, where the model has straight cones; long uneven folds down coats, skirts and aprons, deeper in colour in the valleys.
## A step depends only on the place, so a garment, its lining and its trims keep their distances.
const Islands := preload("res://actors/cloth_islands.gd")
const Grid := preload("res://actors/cloth_grid.gd")
const Fit := preload("res://actors/garment_fit.gd")
## A sleeve along the arm (m from the middle): half height, half depth, centre height, centre depth; the model's, then ours.
const BELL := [
	[[0.068, 0.0722, 0.0743, 1.2390, 0.0053], [0.126, 0.0844, 0.0845, 1.2302, 0.0054], [0.207, 0.0701, 0.0736, 1.2223, 0.0048],
		[0.316, 0.0851, 0.0768, 1.2155, 0.0046], [0.399, 0.1073, 0.0910, 1.2019, 0.0045], [0.498, 0.1316, 0.1002, 1.1897, 0.0042]],
	[[0.068, 0.0665, 0.0675, 1.2415, 0.0040], [0.126, 0.0735, 0.0720, 1.2345, 0.0035], [0.207, 0.0570, 0.0570, 1.2265, 0.0025],
		[0.316, 0.0560, 0.0545, 1.2205, 0.0025], [0.399, 0.0705, 0.0650, 1.2120, 0.0035], [0.498, 0.0900, 0.0820, 1.2035, 0.0040]]]
const GATHERED := [
	[[0.068, 0.0722, 0.0743, 1.2390, 0.0053], [0.126, 0.0844, 0.0845, 1.2302, 0.0054], [0.207, 0.0701, 0.0736, 1.2223, 0.0048],
		[0.316, 0.0851, 0.0768, 1.2155, 0.0046], [0.399, 0.0607, 0.0556, 1.2155, 0.0039], [0.498, 0.0486, 0.0455, 1.2166, 0.0036]],
	[[0.068, 0.0690, 0.0700, 1.2390, 0.0050], [0.126, 0.0780, 0.0760, 1.2300, 0.0050], [0.207, 0.0640, 0.0660, 1.2240, 0.0045],
		[0.316, 0.0610, 0.0600, 1.2180, 0.0045], [0.399, 0.0640, 0.0600, 1.2110, 0.0040], [0.498, 0.0430, 0.0410, 1.2165, 0.0036]]]
const SHIRT := [
	[[0.076, 0.0596, 0.0570, 1.2250, 0.0050], [0.137, 0.0610, 0.0618, 1.2239, 0.0050], [0.198, 0.0617, 0.0651, 1.2227, 0.0050],
		[0.259, 0.0607, 0.0659, 1.2216, 0.0050], [0.321, 0.0579, 0.0633, 1.2204, 0.0050], [0.382, 0.0531, 0.0574, 1.2193, 0.0050],
		[0.443, 0.0469, 0.0489, 1.2181, 0.0050], [0.504, 0.0397, 0.0390, 1.2170, 0.0050]],
	[[0.076, 0.0470, 0.0450, 1.2250, 0.0050], [0.137, 0.0615, 0.0610, 1.2255, 0.0050], [0.198, 0.0640, 0.0635, 1.2250, 0.0050],
		[0.259, 0.0590, 0.0595, 1.2230, 0.0050], [0.321, 0.0550, 0.0560, 1.2205, 0.0050], [0.382, 0.0540, 0.0550, 1.2170, 0.0050],
		[0.443, 0.0500, 0.0500, 1.2160, 0.0050], [0.504, 0.0370, 0.0365, 1.2170, 0.0050]]]
## role: its sleeve, how deep the sleeve's folds are (m), whether they open at the hem; the skirt's top and hem (m), how deep its folds
## are there, how many go round, how far it stands out below the waist, how deep its gathers are at the band
const CUTS := {
	"fran": [BELL, 0.0070, true, 1.02, 0.10, 0.040, 9.0, 0.0, 0.0],
	"exam": [BELL, 0.0070, true, 1.02, 0.10, 0.040, 9.0, 0.0, 0.0],
	"saya": [BELL, 0.0065, true, 1.00, 0.55, 0.022, 9.0, 0.0, 0.0],
	"mother": [GATHERED, 0.0050, false, 1.02, 0.24, 0.034, 11.0, 0.020, 0.0045],
	"innkeeper": [GATHERED, 0.0050, false, 1.02, 0.24, 0.034, 11.0, 0.020, 0.0045],
	"father": [SHIRT, 0.0040, false, 0.0, 0.0, 0.0, 9.0, 0.0, 0.0],
}
const PARTS := ["coat", "lining", "edge", "hatEdge", "skirt", "accent", "metal", "blouse", "collar", "sash"]
const CLOTH := ["coat", "lining", "skirt", "blouse", "sash"]           # these carry the valleys' colour
## how much finer a garment is woven for every tier but low: down its rows, round it; and a sleeve
const FINER := {"coat": Vector2i(1, 2), "skirt": Vector2i(2, 2), "sash": Vector2i(2, 2), "lining": Vector2i(1, 2)}
const FINER_SLEEVE := Vector2i(3, 1)
const LIFT := 0.003                    # m, how far a band or a stitched star lies out on the cloth
const SKIRT_IN := 0.032                # m, how much closer a skirt hangs under a long coat, behind
const APRON_OFF := 0.010               # m, how far an apron stands off the skirt under it
const VALLEY := Color("9a87ac")


static func takes(piece: String) -> bool:
	return CUTS.has(piece.get_slice("_", 0)) and PARTS.has(piece.get_slice("_", 1))


## Does this garment hang from the waist on the cloth chains (actor.gd _drape_long_cloth)?
static func hangs(piece: String) -> bool:
	return takes(piece) and CUTS[piece.get_slice("_", 0)][5] > 0.0


## Every regular panel of a garment woven finer; the arrays come back unshaped.
static func finer(piece: String, a: Array) -> Array:
	var part := piece.get_slice("_", 1)
	var band := part == "edge"
	if piece == "saya_sash" or (not part in CLOTH and not band and piece != "saya_collar"):
		return a
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var sheets := []
	var keep := PackedInt32Array()
	for panel: Array in Islands.panels(a):
		var span := _span(p, panel)
		var by := FINER_SLEEVE if span.x > 0.4 else Vector2i(FINER.get(part, Vector2i.ONE))
		if piece == "saya_collar":            # the two lapels
			by = Vector2i(3, 2) if panel.size() == 49 else Vector2i.ONE
		if band:            # only the band along a skirt's hem goes with its finer cloth
			by = Vector2i(1, 2) if panel.size() == 98 and span.y < 0.5 else Vector2i.ONE
		var rows := Grid.read(a[Mesh.ARRAY_TEX_UV], panel) if by != Vector2i.ONE and not piece in ["father_coat", "father_skirt"] else []
		if rows.size() < (2 if band else 3):
			keep.append_array(PackedInt32Array(panel))
		else:
			sheets.append(Grid.weave(a, rows, by.x, by.y))
	return Grid.surface(sheets, a, keep) if sheets else a


## Saya's trims with a thin cord down both front edges of her jacket, where the lapels turn.
static func piped(a: Array, collar: MeshInstance3D) -> Array:
	var from := collar.mesh.surface_get_arrays(0) if collar and collar.mesh else []
	var cords := []
	for panel: Array in Islands.panels(from) if from else []:
		var rows := Grid.read(from[Mesh.ARRAY_TEX_UV], panel) if panel.size() == 49 else []
		if rows.size() == 7:
			var lapel := Grid.weave(from, rows, 3)
			cords.append(Grid.cord(lapel, 0 if absf(lapel.p[0].x) < absf(lapel.p[lapel.cols - 1].x) else lapel.cols - 1, 0.0023))
	return Grid.surface(cords, a, PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size()))) if cords else a


## A panel's reach: its farthest x, its top, its farthest from the middle axis.
static func _span(p: PackedVector3Array, panel: Array) -> Vector3:
	var out := Vector3(0.0, -1.0, 0.0)
	for i: int in panel:
		out = out.max(Vector3(absf(p[i].x), p[i].y, Vector2(p[i].x, p[i].z).length()))
	return out


## Shape the garment's points and tint its valleys. Normals are the caller's.
static func lay(piece: String, a: Array) -> void:
	var cut: Array = CUTS[piece.get_slice("_", 0)]
	var part := piece.get_slice("_", 1)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var tone := PackedColorArray()
	if part in CLOTH:
		if a[Mesh.ARRAY_COLOR] != null:
			tone = a[Mesh.ARRAY_COLOR]
		else:
			tone.resize(p.size())
			tone.fill(Color.WHITE)
	var valley := VALLEY.srgb_to_linear()
	for panel: Array in Islands.panels(a):
		var span := _span(p, panel)
		if span.x <= 0.4 and (cut[5] <= 0.0 or (span.y < 0.3 and span.z < 0.12)):      # no skirt; a boot's welts
			continue
		if panel.size() == 22 and span.y < 0.75:
			_stitch(p, panel)
		var on := piece.get_slice("_", 0) + "_skirt" if part == "edge" and span.y < 0.5 and span.x > 0.25 else piece      # the band round a skirt's hem
		for i: int in panel:
			var q := _sleeve(cut, p[i], part) if span.x > 0.4 else _skirt(cut, p[i], on)
			if span.x <= 0.4 and part in ["edge", "hatEdge", "metal"]:
				var out := Vector2(p[i].x, p[i].z).normalized() * (LIFT * smoothstep(1.14, 1.08, p[i].y))
				if piece == "saya_edge" and span.y < 1.06:      # the cords of her belt lie on it already
					out *= 0.3
				q += Vector4(out.x, 0.0, out.y, 0.0)
			p[i] = Vector3(q.x, q.y, q.z)
			if not tone.is_empty():
				tone[i] *= Color.WHITE.lerp(valley, q.w)
	a[Mesh.ARRAY_VERTEX] = p
	if not tone.is_empty():
		a[Mesh.ARRAY_COLOR] = tone


## The little stars down the front edges of a witch's coat hung in the air 5 cm before it: turn each one round her onto the cloth.
static func _stitch(p: PackedVector3Array, star: Array) -> void:
	var c := Vector3.ZERO
	for i: int in star:
		c += p[i] / star.size()
	var way := atan2(c.x, c.z) + (0.24 if c.x > 0.0 else -0.30)
	const FLARE := 0.278                 # how fast the coat widens towards its hem
	for i: int in star:
		var d := p[i] - c
		p[i] = Vector3(sin(way), 0.0, cos(way)) * (0.191 + FLARE * (0.70 - p[i].y) + d.z) + Vector3(cos(way) * d.x, p[i].y, -sin(way) * d.x)


## A point of the model's sleeve on ours; w is how deep in a fold it lies, 0..1.
static func _sleeve(cut: Array, p: Vector3, part: String) -> Vector4:
	var x := absf(p.x)
	var side := signf(p.x)
	var old := Fit._cut_at(cut[0][0], x)
	var own := _section(cut[0][1], x)
	var y := (p.y - old[2]) / old[0]
	var z := (p.z - old[3]) / old[1]
	var a := atan2(y, z)
	var off := (Vector2(y, z).length() - 1.0) * (old[0] + old[1]) * 0.5
	if part in ["coat", "blouse"]:
		off *= 1.0 - smoothstep(0.12, 0.20, x)      # this is the cloth itself
	elif part == "lining":
		off = minf(off, -0.0022)
	else:
		off = maxf(off, 0.0024)                     # a trim lies on it all the way round
	var fold := 0.62 * cos(7.0 * a + 0.9 * sin(a + 0.4) + 1.2 - 5.0 * (x - 0.4) * side) + 0.38 * cos(4.0 * a - 0.7 + 3.0 * (x - 0.4))
	var k := smoothstep(0.26, 0.50, x)
	var hem := 0.0
	if cut[2]:
		hem = smoothstep(0.40, 0.50, x) * (0.002 - 0.011 * sin(a)) * side
	else:
		k = 0.45 * smoothstep(0.16, 0.24, x) * (1.0 - smoothstep(0.24, 0.30, x)) + smoothstep(0.28, 0.42, x) * (1.0 - 0.75 * smoothstep(0.43, 0.47, x))
	var r: float = off + cut[1] * k * fold
	return Vector4(p.x + hem, own[2] + sin(a) * (own[0] + r), own[3] + cos(a) * (own[1] + r), k * clampf(-0.75 * fold, 0.0, 1.0))


## A sleeve's section between the given ones, without a corner at any.
static func _section(table: Array, x: float) -> PackedFloat32Array:
	var k := 0
	while k < table.size() - 2 and x > table[k + 1][0]:
		k += 1
	var a: Array = table[k]
	var b: Array = table[k + 1]
	var before: Array = table[maxi(k - 1, 0)]
	var after: Array = table[mini(k + 2, table.size() - 1)]
	var dx: float = b[0] - a[0]
	var t := clampf((x - a[0]) / dx, 0.0, 1.0)
	var out := PackedFloat32Array()
	for j in range(1, 5):
		var ma: float = (b[j] - before[j]) / (b[0] - before[0]) * dx
		var mb: float = (after[j] - a[j]) / (after[0] - a[0]) * dx
		out.append((2.0 * t * t * t - 3.0 * t * t + 1.0) * a[j] + (t * t * t - 2.0 * t * t + t) * ma
			+ (3.0 * t * t - 2.0 * t * t * t) * b[j] + (t * t * t - t * t) * mb)
	return out


## The same for a skirt, an apron or the long part of a coat.
static func _skirt(cut: Array, p: Vector3, piece: String) -> Vector4:
	var top: float = cut[3]
	var low: float = cut[4]
	var deep: float = cut[5]
	var n: float = cut[6]
	var th := atan2(p.x, p.z)
	var turn := th + 0.20 * sin(2.0 * th + 0.6) + 0.06 * sin(5.0 * th)
	var k := smoothstep(top, low, p.y)
	var crest := cos(n * turn + 0.4)
	var out := deep * k * (pow(0.5 + 0.5 * crest, 1.25) - 0.30)
	out += float(cut[7]) * smoothstep(top, top - 0.14, p.y) * (1.0 - smoothstep(top - 0.18, low, p.y))
	var gather := smoothstep(top, top - 0.05, p.y) * (1.0 - smoothstep(top - 0.10, low, p.y))
	var pleat := cos((2.0 * n - 1.0) * turn + 1.0)
	out += float(cut[8]) * gather * pleat
	if piece == "saya_skirt":
		out -= 0.06 * Vector2(p.x, p.z).length() * smoothstep(0.99, 0.94, p.y)
	elif piece.begins_with("saya_") and p.y < 1.0:
		# her jacket's tails hang over the skirt
		out += smoothstep(1.0, 0.87, p.y) * (0.016 + 0.014 * smoothstep(0.35, 1.05, absf(th)))
	elif piece in ["fran_skirt", "exam_skirt"]:
		# behind her it hangs closer to her legs: its hem came out through the long coat's in a stride, the examiner's already beside her
		out -= SKIRT_IN * (smoothstep(1.7, 2.5, absf(th)) if piece == "fran_skirt" else smoothstep(1.2, 2.0, absf(th))) * smoothstep(0.85, 0.30, p.y)
	elif piece.ends_with("_sash") and p.y < 0.85:
		out += APRON_OFF * smoothstep(0.85, 0.60, p.y)      # over a knee the skirt's folds came through it
	return Vector4(p.x + sin(th) * out, p.y + 0.22 * deep * k * crest * smoothstep(low + 0.25, low, p.y), p.z + cos(th) * out,
		clampf(smoothstep(top, lerpf(top, low, 0.6), p.y) * smoothstep(0.35, -0.85, crest)
			+ (0.6 * gather * smoothstep(0.2, -0.9, pleat) if cut[8] else 0.0), 0.0, 1.0))
