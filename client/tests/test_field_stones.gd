extends RefCounted
## The stones in the meadows round the trial lake (systems/world/field_stones.gd): companies of several shapes, sunk in the
## turf, off the ways, solid; nothing of the bake's equal slabs is drawn.

const FieldStones := preload("res://systems/world/field_stones.gd")
const HOME := ["16_9", "16_10", "17_9", "17_10"]


func run(t) -> void:
	var W = G.sys("world")
	var S = W.field_stones
	var all := []
	for key: String in HOME:
		var here: Array = S.plan(W, key)
		t.ok(here.size() > 12 and here.size() < 260, "%s: a share of the old places has stones (%d)" % [key, here.size()])
		t.ok(str(here) == str(S.plan(W, key)), key + ": the same stones every time")
		all.append_array(here)
		var solids: Array = S.solids(W, key, 0)
		t.ok(solids.size() >= here.filter(func(s): return s[3]).size() * 0.6, "%s: the large ones are solid (%d)" % [key, solids.size()])
		var plot = W.plots.read(W.plots.NEAR, key, false)
		t.ok(plot.blocks.all(func(b): return not FieldStones.BAKED.has(str(b[0].proto))), key + ": no baked slab is drawn")
		t.ok(plot.blocks.filter(func(b): return str(b[0].proto).begins_with("field_stone_")).size() <= FieldStones.SHAPES.size(), key + ": one draw a shape at most")
	var shapes := {}
	var turns := {}
	var on_way := 0
	var hung := 0
	for s: Array in all:
		shapes[s[0]] = int(shapes.get(s[0], 0)) + 1
		var x: Transform3D = s[1]
		turns[int(fposmod(atan2(x.basis.x.z, x.basis.x.x), TAU) / (TAU / 12.0))] = true
		on_way += int(S.way(x.origin.x, x.origin.z) < 2.5)
		hung += int(x.origin.y > W.height_at(x.origin.x, x.origin.z) + 0.01)
	t.ok(shapes.size() >= 5 and shapes.values().max() < all.size() * 0.35, "at least five shapes, none of them the rule: %s" % shapes)
	t.eq(turns.size(), 12, "turned every way")
	t.eq(on_way, 0, "none on a way")
	t.eq(hung, 0, "none hangs over the ground")
	for k: Array in FieldStones.SHAPES:
		t.ok(k[2] >= 0.33 and k[2] <= 0.5, "a third to a half of it lies in the turf")
