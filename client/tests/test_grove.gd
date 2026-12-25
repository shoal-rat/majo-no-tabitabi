extends RefCounted
## The trees and shrubs of the tree kit (systems/world/grove.gd, tree_kit.gd): what the streamed blocks bring is what
## stands there, a tree keeps its saved number through felling and rewinding, each tier draws only what its distance
## needs, and the frame's triangle budget holds in the densest wood.

const Grove := preload("res://systems/world/grove.gd")
const TreeKit := preload("res://systems/world/tree_kit.gd")
const Look := preload("res://systems/look/look.gd")
const PROTO := "flora_broad3"


func _block(n: int, step: float, at := Vector2.ZERO) -> PackedFloat32Array:
	var raw := PackedFloat32Array()
	var w := ceili(sqrt(n))
	for i in n:
		raw.append_array([1.0, 0, 0, at.x + (i % w) * step, 0, 1.0, 0, 0.001 * (i % 97), 0, 0, 1.0, at.y + (i / w) * step, 0.2, 0.4, 0.1, 1, 1, 1, 1, 0])
	return raw


func _grove(t, tier := "high") -> Object:
	var root := Node3D.new()
	t.root.add_child(root)
	var g := Grove.new()
	g.setup(root, Look, tier, {"tree": 900.0, "plant": 300.0, "shade": 170.0})
	g.set_meta("root", root)
	return g


func _kit(t) -> void:
	var bad := []
	var heavy := []
	for id in TreeKit._rows():
		if id == "":
			continue
		for tier in ["near", "mid", "far", "speck", "wood", "trunk"]:
			if not TreeKit.has_tier(id, tier):
				continue
			var m := TreeKit.mesh(id, tier)
			if m == null or m.get_surface_count() != 1 or not m.get_aabb().has_volume():
				bad.append(id + "/" + tier)
				continue
			var tris := m.surface_get_array_index_len(0) / 3
			if tris > {"near": 2600, "mid": 1100, "far": 260, "speck": 60, "wood": 3400, "trunk": 420}[tier]:
				heavy.append("%s/%s %d" % [id, tier, tris])
	t.ok(bad.is_empty(), "every body of the kit loads (%s)" % ", ".join(bad))
	t.ok(heavy.is_empty(), "each tier keeps its triangle budget (%s)" % ", ".join(heavy))
	var bare := []
	for id in TreeKit._rows():
		if id != "" and TreeKit.has_tier(id, "trunk") and not TreeKit.wood(id, Look, false).get_shader_parameter("crown_in") is Vector2 \
				and not Array(TreeKit._arrays(id, "trunk")[Mesh.ARRAY_TEX_UV2]).any(func(uv: Vector2) -> bool: return uv.y > 0.6):
			bare.append(id)
	t.ok(bare.is_empty(), "a plain stem stands in the dusk of its crown, by its own rings or by its height (%s)" % ", ".join(bare))
	t.ok(TreeKit.species_of("flora_oak") == "oak" and TreeKit.species_of("im_siteTree_birch_8") == "birch"
		and TreeKit.species_of("flora_birch_detail") == "" and TreeKit.species_of("flora_ancient") == "" and TreeKit.species_of("flora_fern1") == "",
		"the bake's names lead to the kit's species, unknown ones stay with the world")
	var a := TreeKit.leaf("oak", 100.0, 100.0, Vector3(0.9, 0.0, 0.9))
	var b := TreeKit.leaf("oak", 100.0, 100.0, Vector3(0.0, 0.9, 0.0))
	t.ok(absf(a.x - b.x) < 0.2 and b.y > b.x and a.y > a.z, "a drawn tint only colours the species' own green")
	# the cards are cut to their leaves: smaller figures on the same cards, nothing painted outside of them (the outermost
	# pixels of a tile lie outside every card), and those of the far shades cover as much as the leaves do
	var img := TreeKit.atlas().get_image()
	var cut: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TreeKit.CUT))
	var lost := 0
	var unseen := 0
	var unlike := []
	for tile in 16:
		var figures := {}
		for name in ["eye", "leaves", "solid"]:
			figures[name] = PackedVector2Array()
			for i in range(0, cut[name][tile].size(), 2):
				figures[name].append(Vector2(cut[name][tile][i], cut[name][tile][i + 1]) * 128.0)
		var painted := 0
		var solid := 0
		for y in range(1, 127):
			for x in range(1, 127):
				var at := Vector2(x + 0.5, y + 0.5)
				var a_leaf := img.get_pixel((tile % 4) * 512 + x * 4 + 2, (tile / 4) * 512 + y * 4 + 2).a
				if a_leaf >= 0.15:   # (what lies below shows nowhere: render/crown_body.gdshaderinc, cut)
					unseen += int(not Geometry2D.is_point_in_polygon(at, figures.eye))
					if cut.bend[tile]:
						var h := at.y / 64.0
						var row := int(h) * 2
						unseen += int(at.x < lerpf(cut.bend[tile][row], cut.bend[tile][row + 2], h - int(h)) * 128.0 or at.x > lerpf(cut.bend[tile][row + 1], cut.bend[tile][row + 3], h - int(h)) * 128.0)
				if a_leaf >= 0.42:
					painted += 1
					lost += int(not Geometry2D.is_point_in_polygon(at, figures.leaves))
				solid += int(Geometry2D.is_point_in_polygon(at, figures.solid))
		if absf(solid - painted) > painted * 0.06:
			unlike.append("%d: %d for %d" % [tile, solid, painted])
	t.eq([unseen, lost], [0, 0], "no leaf is painted outside its card's figure, for the eye and for the sun")
	t.ok(unlike.is_empty(), "a far shade lets as much light through as the leaves (%s)" % ", ".join(unlike))
	var wrong := []
	for id: String in TreeKit._rows():
		for tier: String in ["mid", "far", "speck", "shade", "shade_far"]:
			if id == "" or not TreeKit.has_tier(id, tier):
				continue
			var whole := {}
			var part := {}
			var all := _cards(TreeKit._arrays(id, tier, false), whole)
			var less := _cards(TreeKit.mesh(id, tier).surface_get_arrays(0), part) / all
			if less > {"shade": 0.88, "shade_far": 0.62}.get(tier, 1.001) or less < {"shade": 0.42, "shade_far": 0.24}.get(tier, 0.47) \
					or part.keys().any(func(k: int) -> bool: return not (whole.has(k) or whole.has(k - 1) or whole.has(k + 1))):
				wrong.append("%s %s %.2f" % [id, tier, less])
	t.ok(wrong.is_empty(), "every card farther off is cut, and as large as before (%s)" % ", ".join(wrong))
	# another thread may make the bodies ready
	var known: Dictionary = TreeKit._meshes.duplicate()
	for tier: String in ["mid", "shade_far"]:
		TreeKit._meshes.erase("pine2/" + tier)
	TreeKit._made.erase("pine2")
	WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(TreeKit.prepare.bind("pine2")))
	t.eq(TreeKit._made.pine2.keys(), ["mid", "shade_far"], "what is there already is not made again")
	t.ok(["mid", "shade_far"].all(func(tier: String) -> bool: return TreeKit.mesh("pine2", tier).surface_get_arrays(0) == known["pine2/" + tier].surface_get_arrays(0))
		and TreeKit._made.pine2.is_empty(), "a body made ready elsewhere is the same, and handed over once")


## A tree is left out of a picture by one ball round it (render/botanical_lod.gdshaderinc): none of its corners may reach
## beyond, its cards grown as far as the shader lets them (render/crown_place.gdshaderinc).
func _ball(t) -> void:
	var beyond := []
	for id: String in TreeKit._rows():
		for tier: String in ["near", "mid", "far", "speck", "wood", "trunk", "shade", "shade_far"]:
			if id == "" or not TreeKit.has_tier(id, tier):
				continue
			var ball := TreeKit.ball(TreeKit.mesh(id, tier))
			var a := TreeKit._arrays(id, tier)
			var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var off: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
			var root: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
			var most := 0.0
			for i in at.size():
				var w := root[i * 4 + 3]
				var bough := w > 3.5
				var grown := maxf(1.0, w - 4.0 if bough else absf(w)) if tier == "mid" else 1.0
				var p := at[i]
				if bough:
					p = Vector3(root[i * 4], root[i * 4 + 1], root[i * 4 + 2]).lerp(p, minf(grown, 1.12))
				most = maxf(most, p.distance_to(Vector3(ball.x, ball.y, ball.z)) + (0.0 if tier in ["wood", "trunk"] else off[i].length() * grown))
			if most > ball.w:
				beyond.append("%s/%s %.2f of %.2f" % [id, tier, most, ball.w])
	t.ok(beyond.is_empty(), "no tree is larger than what is asked for in the picture (%s)" % ", ".join(beyond))


## How much of the atlas a crown's leaf cards cover (tiles); sizes = how large the cards are on the tree, in steps of 2 %, with
## the side they turn to the eye as the sign (the shader's light goes by it).
func _cards(a: Array, sizes: Dictionary) -> float:
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var off: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var tiles := 0.0
	for i in range(0, idx.size(), 3):
		if uv[idx[i]].x < -0.5:
			continue
		var on := absf((uv[idx[i + 1]] - uv[idx[i]]).cross(uv[idx[i + 2]] - uv[idx[i]])) * 8.0
		if on > 0.01:
			tiles += on
			var face := (off[idx[i + 1]] - off[idx[i]]).cross(off[idx[i + 2]] - off[idx[i]])
			sizes[roundi(log(absf(face) * 0.5 / on) * 50.0) + (100000 if face > 0.0 else 0)] = true
	return tiles


func _rows(t) -> void:
	var g = _grove(t)
	var raw := _block(321, 9.0, Vector2(-70, -40))
	var ids := PackedInt32Array()
	for i in 321:
		ids.append(i * 2 + 5)   # sparse, as after a road or a building was cut out
	var box: AABB = g.add("a", PROTO, raw, ids)
	var ok := box.has_point(Vector3(raw[3], raw[7], raw[11]))
	for i in 321:
		var row: Dictionary = g.tree("a", PROTO, ids[i])
		ok = ok and not row.is_empty() and row.xf.origin.is_equal_approx(Vector3(raw[i * 20 + 3], raw[i * 20 + 7], raw[i * 20 + 11]))
	t.ok(ok, "every tree is found by its number in the stream")
	t.ok(g.tree("a", PROTO, 6).is_empty() and g.tree("b", PROTO, 5).is_empty(), "a number that was cut out finds nothing")
	var own: Dictionary = g.tree("a", PROTO, 105)
	t.ok(g.change("a", PROTO, 105, Transform3D(Basis().scaled(Vector3.ONE * 1e-4), own.xf.origin)), "a felled tree's row is reached")
	t.ok(g.tree("a", PROTO, 105).xf.basis.y.length() < 0.01 and g.tree("a", PROTO, 103).xf.basis.y.length() > 0.9, "only that tree is gone")
	g.change("a", PROTO, 105, own.xf, own.tint, own.land)
	var back: Dictionary = g.tree("a", PROTO, 105)
	t.ok(back.xf.is_equal_approx(own.xf) and back.tint.is_equal_approx(own.tint), "and it comes back as it was")
	g.drop("a")
	t.ok(g.tree("a", PROTO, 105).is_empty(), "a chunk that leaves takes its trees along")
	g.get_meta("root").queue_free()


func _tiers(t) -> void:
	var g = _grove(t)
	g.add("a", PROTO, _block(4096, 24.0, Vector2(-768, -768)))
	g.follow(Vector3(0, 2, 0))
	var n: Dictionary = g.count()
	t.ok(n.near > 3 and n.near < 60 and n.wood == n.near, "fine crowns and limbs only around her (%d)" % n.near)
	t.ok(n.mid > n.near and n.trunk == n.mid and n.far > n.mid and n.speck > 0, "then the common, the far and the smallest bodies (%s)" % n)
	t.ok(n.mid + n.far <= 4096 and n.far + n.speck < 4096 * 1.3, "only where the far body gives way to the smallest a tree stands in two of the outer lists")
	t.ok(n.shade > 0 and n.shade_far > n.shade and n.shade + n.shade_far < n.far, "shadows end at their reach (%d and %d)" % [n.shade, n.shade_far])
	var before: int = g.stats.gathers
	g.follow(Vector3(0.5, 2, 0.5))
	t.eq(g.stats.gathers, before, "nothing is gathered again for a step on the spot")
	g.follow(Vector3(9, 2, 0))
	t.eq(g.stats.gathers, before + 1, "a few metres on, the lists are renewed")
	# looking north (-z) with a 90 deg view: what stands behind her is not sent, its shadow may be
	var p := Vector3(9, 2, 0)
	var s := sqrt(0.5)
	var planes := Projection(Vector4(s, 0, -s, -s * p.x + s * p.z), Vector4(-s, 0, -s, s * p.x + s * p.z),
		Vector4(0, -s, -s, s * p.y + s * p.z), Vector4(0, s, -s, -s * p.y + s * p.z))
	g.follow(p, planes, Vector3(0.0, 0.5, 0.86))
	var half: Dictionary = g.count()
	t.ok(half.far < n.far * 0.5 and half.mid < n.mid and half.far > n.far * 0.15, "a view takes its share of the wood (%d of %d far trees)" % [half.far, n.far])
	t.ok(half.shade > 0 and half.shade + half.shade_far < n.shade + n.shade_far, "trees behind her send a shadow only when it reaches the view (%d of %d)" % [half.shade + half.shade_far, n.shade + n.shade_far])
	g.get_meta("root").queue_free()
	# past the end of the sun's shadow maps the same trees wear the crown that is lit at its corners
	var wide = _grove(t)
	wide._ranges.lit = 260.0
	wide.add("a", PROTO, _block(4096, 24.0, Vector2(-768, -768)))
	wide.follow(Vector3(0, 2, 0))
	var o: Dictionary = wide.count()
	t.ok(o.far > 0 and o.far_out > 0 and o.far + o.far_out == n.far and o.speck == n.speck and o.mid == n.mid,
		"a wood farther off than its shadows is the same wood (%s)" % o)
	var k = wide._kinds.values()[0]
	t.ok(k.tiers[wide.FAR_OUT].mm.mesh == k.tiers[wide.FAR].mm.mesh and k.tiers[wide.FAR_OUT].view.material_override.shader != k.tiers[wide.FAR].view.material_override.shader, "the same body, another light")
	wide.get_meta("root").queue_free()
	var low = _grove(t, "low")
	low.add("a", PROTO, _block(400, 24.0, Vector2(-240, -240)))
	low.follow(Vector3.ZERO)
	t.ok(low.count().near == 0 and low.count().mid > 0, "the low tier has no close bodies")
	low.get_meta("root").queue_free()


## Trees of every size side by side: at any distance one of the outer bodies shows whole (the shader's own steps, few).
func _between(t) -> void:
	for tier in ["low", "med", "high"]:
		var g = _grove(t, tier)
		var raw := _block(4096, 24.0, Vector2(-768, -768))
		for i in 4096:
			for j in [0, 5, 10]:
				raw[i * 20 + j] = 0.6 + 0.4 * (i % 5)
		g.add("a", PROTO, raw)
		var eye := Vector3(0, 2, 0)
		g.follow(eye)
		var k = g._kinds.values()[0]
		var shown := {}
		for body: int in [g.MID, g.FAR, g.FAR_OUT, g.SPECK]:
			var list = k.tiers[body]
			for bed in list.beds.slice(0, list.whole):
				for i in bed.n:
					var at := Vector3(bed.data[i * 20 + 3], bed.data[i * 20 + 7], bed.data[i * 20 + 11])
					var l := smoothstep(k.few.x, k.few.y, at.distance_to(eye) / clampf(bed.data[i * 20 + 5], 0.75, 2.2))
					var share := 1.0 if body == g.MID else smoothstep(0.0, 0.45, l) if body == g.SPECK else 1.0 - smoothstep(0.55, 1.0, l)
					shown[at] = maxf(shown.get(at, 0.0), share)
		var gone := 0
		var near := 0
		for i in 4096:
			var at := Vector3(raw[i * 20 + 3], raw[i * 20 + 7], raw[i * 20 + 11])
			if at.distance_to(eye) < 700.0:
				near += 1
				gone += int(shown.get(at, 0.0) < 0.99)
		t.ok(near > 2000 and gone == 0, "no tree is gone between two bodies (%s: %d of %d)" % [tier, gone, near])
		g.get_meta("root").queue_free()


func _world(t) -> void:
	await t.boot()
	var w = t.root.get_node("G").sys("world")
	var p := Vector3(-1510, 29, 196)
	w.settle(p)
	var strays := []
	for holder in w._instances.values():
		for m in holder.get_children():
			if m is MultiMeshInstance3D and w.grove.takes(w._block_id(m)):
				strays.append(w._block_id(m))
	t.ok(strays.is_empty(), "no tree of the kit is drawn a second time by the stream (%s)" % ", ".join(strays.slice(0, 4)))
	w.grove.follow(p + Vector3(0, 2, 0))
	var n: Dictionary = w.grove.count()
	t.ok((n.near > 0 or w.grove._tier == 1) and n.mid > 60 and n.far + n.speck + n.far_out > 1500, "the deep wood stands (%s)" % n)
	var tris := 0
	for k in w.grove._kinds.values():
		for tier in k.tiers:
			if tier.view and tier.view.visible:
				tris += tier.n * tier.mm.mesh.surface_get_array_index_len(0) / 3
	t.ok(tris < 7000000, "all around, not only in view, it stays below 7 M triangles (%.2f M)" % (tris * 1e-6))
	print("  grove %s, %.2f M triangles all around, gathered in %.1f ms" % [n, tris * 1e-6, w.grove.stats.us_all / 1000.0])


func run(t) -> void:
	_kit(t)
	_ball(t)
	_rows(t)
	_tiers(t)
	_between(t)
	await _world(t)
