extends RefCounted
## Lanterns in the journey (PARITY "Lanterns in the journey"): the beacon baskets and sky lanterns are puzzles
## (tests/test_wilds_puzzles.gd); this file mends the three broken lantern posts on the roads (web craft SITES
## mend_lake_road / mend_moor_road / mend_wilds_road) with her back-light, the way the journey does: near the site
## the broken post is remembered, the rewind stands it up again, fixed, and the site pays a stamina level and 40
## stardust, once. Real frames (the rewind runs on the craft system's own clock).

var t
var g
var C
var P
var W
var sv


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("craft")
	P = g.sys("player")
	W = g.sys("world")
	sv = g.sys("save")
	t.ok(C != null, "craft system")
	if C == null or P == null or W == null or sv == null:
		return
	await sv.flow.start_journey("new")
	g.mode = "play"
	C.learn("rewind", true)
	var sites := []
	for s in CraftData.SITES:
		if str(s.get("kind", "")) == "mend" and str(s.get("type", "")) == "lantern_post":
			sites.append(s)
	t.eq(sites.size(), 3, "three broken lantern posts on the roads (web SITES)")
	var got := []
	g.on("craft:site", func(e): got.append(str(e.id)))
	var st0: int = sv.upgrade("stamina")
	var sd0: int = sv.item_count("stardust")
	for s in sites:
		await _mend(s)
	t.eq(got.size(), 3, "craft:site for each post")
	t.eq(sv.upgrade("stamina"), mini(5, st0 + 3), "three stamina levels")
	t.eq(sv.item_count("stardust") - sd0, 120, "and 3 × 40 stardust")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _mend(site: Dictionary) -> void:
	var id := str(site.id)
	var at := Vector3(float(site.x) + 6.0, 0, float(site.z))
	W.settle(at)
	at.y = W.height_at(at.x, at.z)
	P.teleport(at + Vector3(0, 0.1, 0))
	await _ticks(90)
	var rec = null
	for r in C.rewind.sites:
		if r.get("site") == id:
			rec = r
	t.ok(rec != null, "%s: the broken post is remembered when she comes near" % id)
	if rec == null:
		return
	P.mana = P.max_mana
	var spot := Vector3(rec.x, rec.y, rec.z)
	t.ok(C.rewind.restore_at(spot), "%s: the back-light takes the broken post" % id)
	await _ticks(int(float(CraftData.REWIND.DUR) * 60.0) + 30)
	var post = null
	for p in C.parts_near(spot, 2.0):
		if p.type == "lantern_post":
			post = p
	t.ok(post != null and post.group == "fixed", "%s: the lantern post stands again, fixed" % id)
	t.ok(C.lessons.state().sites.has(id), "%s: the site is marked mended (saved)" % id)
	await _ticks(60)
	var again := false
	for r in C.rewind.sites:
		if r.get("site") == id:
			again = true
	t.ok(not again, "%s: a mended post is not broken again" % id)
