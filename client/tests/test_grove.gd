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
	t.ok(TreeKit.species_of("flora_oak") == "oak" and TreeKit.species_of("im_siteTree_birch_8") == "birch"
		and TreeKit.species_of("flora_birch_detail") == "" and TreeKit.species_of("flora_ancient") == "" and TreeKit.species_of("flora_fern1") == "",
		"the bake's names lead to the kit's species, unknown ones stay with the world")
	var a := TreeKit.leaf("oak", 100.0, 100.0, Vector3(0.9, 0.0, 0.9))
	var b := TreeKit.leaf("oak", 100.0, 100.0, Vector3(0.0, 0.9, 0.0))
	t.ok(absf(a.x - b.x) < 0.2 and b.y > b.x and a.y > a.z, "a drawn tint only colours the species' own green")
	# the shorter common crowns lack only cards that render/crown.gdshader has shrunk to nothing from their distance on
	var thin := Vector2(62, 180)
	var early := []
	var share := [0, 0, 0]
	for id: String in TreeKit._rows():
		if id == "" or not TreeKit.has_tier(id, "mid"):
			continue
		var whole := _ranks(TreeKit.mesh(id, "mid"))
		for i in 2:
			var cut: float = Grove.SHED[Grove.MID2 + i]
			var l := smoothstep(thin.x, thin.y, TreeKit.shed_from(cut, thin))
			var kept := _ranks(TreeKit.mesh(id, "mid", cut))
			var stays := whole.filter(func(r): return 1.0 - smoothstep(r * 0.9, r * 0.9 + 0.1, l) > 1e-4)
			if stays.any(func(r): return not kept.has(r)) or stays.size() > kept.size():
				early.append("%s %.2f" % [id, cut])
			share[1 + i] += kept.size()
		share[0] += whole.size()
	t.ok(early.is_empty(), "a crown loses no card before the shader has (%s)" % ", ".join(early))
	t.ok(share[1] < share[0] * 0.8 and share[2] < share[0] * 0.5, "far crowns carry fewer corners (%s)" % [share])


## The rank of each triangle of a crown.
func _ranks(m: ArrayMesh) -> Array:
	var a := m.surface_get_arrays(0)
	var c0: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := []
	for i in range(0, idx.size(), 3):
		out.append(c0[idx[i] * 4 + 3] / 255.0)
	return out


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
	t.ok(n.mid + n.far + n.speck <= 4096, "no tree stands in two of the outer lists")
	t.ok(n.shade > 0 and n.shade < n.far, "shadows end at their reach (%d)" % n.shade)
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
	t.ok(half.shade > 0 and half.shade < n.shade, "trees behind her send a shadow only when it reaches the view (%d of %d)" % [half.shade, n.shade])
	g.get_meta("root").queue_free()
	var low = _grove(t, "low")
	low.add("a", PROTO, _block(400, 24.0, Vector2(-240, -240)))
	low.follow(Vector3.ZERO)
	t.ok(low.count().near == 0 and low.count().mid > 0, "the low tier has no close bodies")
	low.get_meta("root").queue_free()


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
	t.ok(n.near > 0 and n.mid > 60 and n.far + n.speck > 1500, "the deep wood stands (%s)" % n)
	var tris := 0
	for k in w.grove._kinds.values():
		for tier in k.tiers:
			if tier.view and tier.view.visible:
				tris += tier.n * tier.mm.mesh.surface_get_array_index_len(0) / 3
	t.ok(tris < 7000000, "all around, not only in view, it stays below 7 M triangles (%.2f M)" % (tris * 1e-6))
	print("  grove %s, %.2f M triangles all around, gathered in %.1f ms" % [n, tris * 1e-6, w.grove.stats.us_all / 1000.0])


func run(t) -> void:
	_kit(t)
	_rows(t)
	_tiers(t)
	await _world(t)
