extends RefCounted
## The Glass Flats (systems/regions/places/glass_flats.gd): level pans under a hand of water, boards from the scarp to the
## Tree Below, a tree the main view and the water's picture each show their own way; and at night three figures of stars to
## be walked in one stroke, every line once.

const Walk := preload("res://systems/regions/star_walk.gd")
const Mirror := preload("res://systems/water/mirror.gd")
const Silver := preload("res://systems/regions/silver_tree.gd")


func run(t) -> void:
	_rules(t)
	_twigs(t)
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)
	var p = R.place("glass_flats")
	t.ok(p != null, "the flats are there")
	if p:
		var W = g.sys("world")
		var c := Vector3(p.TREE.x, 2.0, p.TREE.y)
		R.settle(c + Vector3(2600, 0, 0))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(c)
		t.ok(p.near_state == 2 and p.awake, "they are built")
		t.ok(seen.x <= 6 and seen.y < 60000, "from afar they cost little (%d draws, %d triangles)" % [seen.x, seen.y])
		t.ok(p.tris < 190000 and p.draws < 30, "and near them (%d draws, %d triangles)" % [p.draws, p.tris])
		var kept: Dictionary = p.state().duplicate()
		p.state().clear()
		p.begin()
		_ground(t, g, W, p)
		await _boards(t, W, p)
		_layers(t, p)
		await _night(t, g, W, p)
		_hut(t, g, p)
		p.state().clear()
		p.state().merge(kept)
		p.begin()
	R.set_process(true)


## The Tree Below's finest twigs grow on its wood: the foot of each on the last piece of the twig that bears it.
func _twigs(t) -> void:
	var tree = Silver.new()
	tree.grow(19, 150)
	var off := 0.0
	var many := 0
	var i := 0
	while i < tree.p.size():
		if tree.c[i].g > 0.0:                    # (a limb: only the spikes have no girth)
			i += 1
			continue
		var knee: Vector3 = (tree.p[i - 10] + tree.p[i - 9] + tree.p[i - 8] + tree.p[i - 7]) * 0.25
		var end: Vector3 = (tree.p[i - 5] + tree.p[i - 4] + tree.p[i - 3] + tree.p[i - 2]) * 0.25
		for k in 5:
			var foot: Vector3 = (tree.p[i + k * 4] + tree.p[i + k * 4 + 1] + tree.p[i + k * 4 + 2]) / 3.0
			off = maxf(off, foot.distance_to(Geometry3D.get_closest_point_to_segment(foot, knee, end)))
			many += 1
		i += 20
	t.ok(many == 750 and off < 0.03, "%d twigs of the tree stand on its wood (%.2f m off)" % [many, off])


## Every figure can be drawn in one stroke from each star the hint shows, and from no other.
func _rules(t) -> void:
	for f in Walk.FIGURES.size():
		var w = Walk.new()
		w.begin(f)
		var heads: int = w.heads()
		var ends := 0
		for s in w.stars.size():
			var way: PackedInt32Array = Walk.solve(f, s)
			w.again()
			for q in way:
				w.step(q)
			var good: bool = (heads >> s) & 1 == 1
			ends += 1 if good else 0
			t.ok(w.whole() == good, "%s: from star %d it %s" % [Walk.FIGURES[f].id, s, "closes" if good else "cannot be finished"])
		t.ok(ends == 2, "%s has two stars to begin at" % Walk.FIGURES[f].id)
		for l: Array in w.lines:
			var a := Vector2(w.stars[l[0]][0], w.stars[l[0]][1])
			var b := Vector2(w.stars[l[1]][0], w.stars[l[1]][1])
			t.ok(a.distance_to(b) > 9.0 and a.distance_to(b) < 40.0, "a line a few steps long (%.0f m)" % a.distance_to(b))
			for s in w.stars.size():             # nobody steps on a third star on the way
				if s != l[0] and s != l[1]:
					var q := Vector2(w.stars[s][0], w.stars[s][1])
					t.ok(Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) > 3.2, "%s: star %d lies clear of line %s" % [Walk.FIGURES[f].id, s, l])
	var w = Walk.new()
	w.begin(0)
	t.eq(w.step(1), "start", "the first star")
	t.eq(w.step(1), "same", "standing on it")
	t.eq(w.step(3), "line", "a line")
	t.eq(w.step(0), "none", "no line leads there")
	t.eq(w.step(1), "twice", "that one has been walked")
	t.eq(w.step(2), "line", "on")
	t.eq(w.step(1), "line", "and round")
	t.ok(not w.stuck() and not w.whole(), "one line is left")
	t.eq(w.step(0), "line", "the last")
	t.ok(w.whole(), "the broom is whole")


func _ground(t, g, W, p) -> void:
	var ws = g.sys("water")
	var least := INF
	var most := -INF
	for i in 3:
		for s in Walk.FIGURES[i].stars.size():
			var q: Vector3 = p.star_at(i, s)
			var y: float = W.height_at(q.x, q.z)
			least = minf(least, y)
			most = maxf(most, y)
		for l: Array in Walk.FIGURES[i].lines:
			for k in 9:
				var q: Vector3 = p.star_at(i, l[0]).lerp(p.star_at(i, l[1]), k / 8.0)
				most = maxf(most, W.height_at(q.x, q.z))
				least = minf(least, W.height_at(q.x, q.z))
	t.ok(most < -0.04 and least > -0.75, "the stars and the ways between them lie under a hand of water (%.2f .. %.2f m)" % [least, most])
	t.ok(absf(ws.level_at(p.TREE.x + 30.0, p.TREE.y)) < 0.001 and ws.calm_at(p.TREE.x, p.TREE.y) > 0.9, "the sea lies still here")
	for i in 3:
		t.ok(ws.calm_at(p.PANS[i].x, p.PANS[i].y) > 0.9, "pan %d too" % i)


func _boards(t, W, p) -> void:
	var steep := 0.0
	var low := INF
	for i in range(1, p.boards.size()):
		var a: Vector3 = p.boards[i - 1]
		var b: Vector3 = p.boards[i]
		steep = maxf(steep, absf(b.y - a.y) / Vector2(b.x - a.x, b.z - a.z).length())
		low = minf(low, b.y - maxf(0.0, W.height_at(b.x, b.z)))
	t.ok(p.boards.size() > 50 and steep < 0.30, "the boards run on without a step (%d points, %.2f at most)" % [p.boards.size(), steep])
	t.ok(low > 0.08, "clear of the water and the turf (%.2f m)" % low)
	t.ok(absf(p.boards[0].y - W.height_at(p.boards[0].x, p.boards[0].z)) < 0.5, "she can step up on them")
	for i in 4:
		await t.physics_frame
		p.settle_shape()
	var space = W.root.get_world_3d().direct_space_state
	var gaps := 0
	for i in p.boards.size() - 1:
		var at: Vector3 = p.boards[i].lerp(p.boards[i + 1], 0.5)
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at - Vector3.UP * 0.6))
		if hit.is_empty() or absf(hit.position.y - at.y) > 0.12:
			gaps += 1
	t.ok(gaps == 0, "they carry her (%d gaps)" % gaps)
	var trunk := PhysicsRayQueryParameters3D.create(Vector3(p.TREE.x - 14.0, 6.0, p.TREE.y), Vector3(p.TREE.x, 6.0, p.TREE.y))
	for i in 30:
		if not space.intersect_ray(trunk).is_empty():
			break
		await t.physics_frame
		p.settle_shape()
	t.ok(not space.intersect_ray(trunk).is_empty(), "nobody walks through the trunk")


func _layers(t, p) -> void:
	var tree: VisualInstance3D = p.root.get_node("tree")
	t.ok(tree.layers == Mirror.SKIP_LAYER, "the water does not show the bare tree")
	for n in ["tree below", "leaves below", "lamps below"]:
		var it: GeometryInstance3D = p.root.get_node(n)
		t.ok(it.layers == Mirror.BELOW_LAYER and it.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "only the water shows the %s" % n)
	t.ok(not p.root.get_node("leaves of light").visible, "no leaf on the bare tree yet")


func _walk(t, p, stars: PackedInt32Array, i: int) -> void:
	for s in stars:
		var q: Vector3 = p.star_at(i, s)
		p.tick(0.016, q + Vector3(6.0, 0, 0))
		p.tick(0.016, q)


func _night(t, g, W, p) -> void:
	var P = g.sys("player")
	var sky = g.sys("sky")
	var hour: float = sky.hour()
	var home: Vector3 = P.pos
	sky.set_hour(12.0)
	for i in 5:
		p.tick(0.5, Vector3(p.PANS[0].x, 0, p.PANS[0].y))
	t.ok(p._on < 0 and p._show == 0.0, "no star lies in the water by day")
	sky.set_hour(22.0)
	var c := Vector3(p.PANS[0].x, 0, p.PANS[0].y)
	P.teleport(Vector3(c.x, W.height_at(c.x, c.z) + 0.1, c.z))
	for i in 40:
		await t.physics_frame
		if P.grounded:
			break
	t.ok(P.grounded and not P.on_broom, "she stands in the pan")
	for k in 30:
		sky._process(0.1)
	t.ok(float(sky.weather.get("night", 0.0)) > 0.8, "it is night")
	for i in 12:
		p.tick(0.5, c + Vector3(3, 0, 1))
	t.ok(p._on == 0 and p._show > 0.95, "at night the stars are there, and she is among them")
	# a way that comes to nothing: from a star with an even count
	_walk(t, p, PackedInt32Array([2, 1, 0]), 0)
	t.ok(p._fails[0] == 1 and p._undo.size() == 2, "a dead end")
	for i in 80:
		p.tick(0.05, c + Vector3(3, 0, 1))
	t.ok(p.walk.walked == 0 and p.walk.at < 0 and p._undo.is_empty(), "the thread is let go")
	_walk(t, p, PackedInt32Array([2, 1, 0]), 0)
	for i in 80:
		p.tick(0.05, c + Vector3(3, 0, 1))
	t.ok(p._hint > 0.9, "after two of them the stars to begin at show themselves")
	# from the air nothing happens
	P.on_broom = true
	_walk(t, p, PackedInt32Array([0, 1]), 0)
	P.on_broom = false
	t.ok(p.walk.at < 0, "from the broom she wakes nothing")
	# she walks off half way
	_walk(t, p, PackedInt32Array([0, 1]), 0)
	p.tick(0.016, p.star_at(0, 1) + Vector3(5, 0, 2))
	t.ok(p.walk.walked != 0 and p._thread.visible, "a line, and a loose thread to her feet")
	p.tick(0.016, c + Vector3(90, 0, 0))
	t.ok(p._on < 0 and p.walk.walked == 0, "who walks away lets go of it")
	for i in 3:
		var q := Vector3(p.PANS[i].x, 0, p.PANS[i].y)
		p.tick(0.016, q + Vector3(1, 0, 1))
		t.ok(p._on == i, "figure %d" % i)
		_walk(t, p, Walk.solve(i, [0, 5, 0][i]), i)
		t.ok(p.drawn(i) and p._lift == i, "figure %d is whole and lifts off" % i)
		t.ok(not bool(p.state().get("done", false)), "not all of it yet")
		for k in 100:
			p.tick(0.1, q)
			p.drift(0.1)
		t.ok(p._lift < 0 and p._skies[i].position.distance_to(p.SKIES[i]) < 0.1 and p._skies[i].visible, "it has its place in the sky (%s)" % p._skies[i].position)
		t.ok(not p._figures[i].visible, "and has left the water")
	t.ok(bool(p.state().get("done", false)), "three of them: the flats are done")
	for k in 120:
		p.drift(0.1)
	t.ok(p._leaves.visible and p._open == 1.0 and p._lit > 0.99, "the tree wears its light")
	sky.set_hour(12.0)
	for k in 60:
		sky._process(0.1)
		p.drift(0.1)
	t.ok(not p._leaves.visible, "by day it is bare again (night %.2f)" % sky.weather.get("night", 0.0))
	p.begin()
	t.ok(p._open == 1.0 and p.count() == 3, "a save remembers it")
	sky.set_hour(hour)
	P.teleport(home)


func _hut(t, g, p) -> void:
	for id in ["log", "scope", "wait", "log_0", "log_4", "log_her", "log_last", "gone_0", "gone_2", "scope_gone", "scope_full", "tree", "tree_bare", "stars", "on_foot", "twice", "stuck", "hint", "drawn_0", "drawn_2", "up_1", "done", "waited"]:
		t.ok(g.has_text("regions.glass_flats.%s" % id), "text %s" % id)
	t.ok(p._hot.size() == 3, "three things to do at the hut")
	var sky = g.sys("sky")
	var hour: float = sky.hour()
	var flags: Dictionary = g.sys("save").flags()
	sky.set_hour(15.0)
	flags["journey_sun_offset"] = float(sky.clock_offset)
	p._sit()                                                 # the one way of waiting (byways.rest_until); at once without a screen
	t.ok(not p._waiting and p._dark(), "she sits and it gets dark (%.1f h)" % sky.hour())
	sky.set_hour(hour)
	flags["journey_sun_offset"] = float(sky.clock_offset)
