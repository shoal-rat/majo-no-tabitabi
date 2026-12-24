extends RefCounted
## The map page (docs/systems/ui.md "Map"): the explored map opens cells around her and keeps them in the journey as
## one base64 field, set through the save system; the save's merge and a write / load round trip keep it; a journey
## saved without it is seeded from what it has seen, a new one starts closed; open sea is never veiled. The baked base
## (when assets/map/ is there) loads, picks finer levels as the view zooms in, and the page opens on it with region
## names carrying their explored share; names come and go with the zoom. The bake shows round 20's landforms.
## Everything written goes under user://test_map/ (never the player's save).

const MapFog = preload("res://ui/screens/menu/map_fog.gd")
const MapBake = preload("res://ui/screens/menu/map_bake.gd")
const Names := preload("res://ui/screens/menu/chart_names.gd")
const SaveSys = preload("res://systems/save/save.gd")
const TEST_DIR := "user://test_map/"
const N := 80

var t
var g


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	_cells()
	_seeding()
	await _save()
	_bake()
	await _page()
	_restore()


func _bytes(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(N * N)
	b.fill(v)
	return b


func _open_count() -> int:
	return MapFog.seen.count(1)


## A test land: every cell may be veiled, all of it the first region.
func _test_land() -> void:
	MapFog.set_land({"n": N, "veil": Marshalls.raw_to_base64(_bytes(1)), "region": Marshalls.raw_to_base64(_bytes(1)),
		"regions": MapFog.REGIONS})


func _cells() -> void:
	_test_land()
	t.ok(MapFog.has_land(), "the land cells come from the bake's manifest")
	var st := {}
	MapFog.bind(st, false)
	t.eq(_open_count(), 0, "a new journey starts with every cell closed")
	t.ok(not MapFog.explored(0, 0), "closed at the centre")
	t.eq(MapFog.progress(MapFog.REGIONS[0]), 0.0, "region share 0")
	t.ok(MapFog.reveal(0, 0, MapFog.REVEAL), "passing by opens cells")
	t.ok(MapFog.explored(0, 0) and MapFog.explored(150, 0) and MapFog.explored(0, -150), "around her")
	t.ok(not MapFog.explored(400, 0), "not 400 m away")
	var n := _open_count()
	t.ok(n >= 20 and n <= 40, "a 190 m reach opens a few dozen 64 m cells (got %d)" % n)
	t.ok(st.get("mapFog") is String and str(st.mapFog).length() == 1068, "kept in the journey: 800 bytes in base64")
	t.ok(not MapFog.reveal(0, 0, MapFog.REVEAL), "the same place again opens nothing")
	var share := MapFog.progress(MapFog.REGIONS[0])
	t.ok(absf(share - float(n) / float(N * N)) < 1e-6, "the region's share counts its opened cells (%.4f)" % share)
	t.eq(MapFog.progress("nowhere"), -1.0, "not a region: -1")
	t.ok(MapFog.explored(9000, 0), "outside the grid counts as explored")
	# the mask: closed cells 255, opened 0
	MapFog.texture()
	var c := MapFog.cell_of(0, 0)
	var far := MapFog.cell_of(1500, 900)
	t.ok(MapFog._img.get_pixel(c.x, c.y).r < 0.01 and MapFog._img.get_pixel(far.x, far.y).r > 0.99, "veil mask follows the cells")
	MapFog.reveal(1500, 900, 60.0)
	MapFog.texture()
	t.ok(MapFog._img.get_pixel(far.x, far.y).r < 0.01, "and updates as cells open")
	# decode
	var saved: String = st.mapFog
	var n2 := _open_count()
	var st2 := {"mapFog": saved, "player": {"x": -2000.0, "z": 0.0}}
	MapFog.bind(st2, true)
	t.eq(_open_count(), n2, "decoded: as many cells open")
	t.ok(MapFog.explored(0, 0) and MapFog.explored(1500, 900), "a saved journey decodes to the same cells")
	t.ok(not MapFog.explored(-2000, 0), "and is not seeded again")
	t.eq(st2.mapFog, saved, "unchanged by the bind")
	MapFog.bind({"mapFog": "AAAA"}, true)
	t.eq(_open_count(), 0, "a field of the wrong length reads as all closed")
	# open sea: never veiled
	MapFog.set_land({"n": N, "veil": Marshalls.raw_to_base64(_bytes(0)), "region": "", "regions": MapFog.REGIONS})
	MapFog.bind({}, false)
	t.ok(MapFog.explored(0, 0), "cells off the land are never veiled")
	MapFog.texture()
	t.ok(MapFog._img.get_pixel(40, 40).r < 0.01, "no veil over them")


func _seeding() -> void:
	_test_land()
	var wd: Dictionary = g.data("world", {})
	var home: Dictionary = wd.get("POI", {}).get("hometown", {"x": 0.0, "z": 0.0})
	var old := {"player": {"x": 1000.0, "z": -300.0}, "discovered": {}, "stamps": {}}
	MapFog.bind(old, true)
	t.ok(MapFog.explored(1000, -300), "a journey saved before the veil opens around where she stands")
	t.ok(MapFog.explored(float(home.x), float(home.z)), "and home")
	t.ok(old.get("mapFog") is String, "and gets the field")
	t.ok(not MapFog.explored(-2300, 900), "the far west stays closed")
	var fresh := {"player": {"x": 1000.0, "z": -300.0}}
	MapFog.bind(fresh, false)
	t.ok(not MapFog.explored(1000, -300) and not fresh.has("mapFog"), "a new journey is not seeded")
	var stamped := {"stamps": {}, "discovered": {}}
	var cs: Array = g.data("episodes", {}).get("COUNTRIES", [])
	var anchor = null
	for co in cs:
		anchor = MapFog.anchor_at(str(co.get("anchor", "")))
		if anchor != null:
			stamped.stamps[co.id] = true
			break
	if anchor != null:
		MapFog.bind(stamped, true)
		t.ok(MapFog.explored(anchor.x, anchor.y), "a stamped country opens round its anchor")


func _save() -> void:
	var sv = g.sys("save")
	t.ok(sv != null, "save system")
	if sv == null:
		return
	var st0: Dictionary = sv.state
	var dir0: String = sv.dir
	var dis0: bool = sv.disabled
	var started0: bool = sv.started
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	sv.reset()
	sv.started = true
	_test_land()
	MapFog.bind(sv.state, false)
	MapFog.reveal(300, 200, MapFog.REVEAL)
	var b = sv.get_value("mapFog")
	t.ok(b is String and str(b).length() == 1068, "set through the save system")
	var n := _open_count()
	t.ok(sv.write(true), "write")
	sv.reset()
	t.ok(sv.get_value("mapFog") == null, "reset clears it")
	t.ok(sv.load_save(), "load")
	t.eq(sv.get_value("mapFog"), b, "the field comes back as written")
	MapFog.bind(sv.state, true)
	t.eq(_open_count(), n, "the same cells open after the round trip")
	t.ok(MapFog.explored(300, 200), "where she was")
	var merged := SaveSys.sanitize_merge(SaveSys.default_state(), JSON.parse_string(JSON.stringify(SaveSys.default_state())))
	t.ok(not merged.has("mapFog"), "a save from before the veil loads as it was (seeded at bind)")
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = dir0
	sv.disabled = dis0
	sv.started = started0
	sv.state = st0
	await t.frames(1)


func _bake() -> void:
	if not MapBake.ok():
		t.ok(true, "no bake in assets/map/: the page paints its relief map (skipped)")
		return
	var lv: Array = MapBake.levels
	t.ok(lv.size() >= 2 and int(lv[0].px) == 2048, "levels from 2048 px up (%d)" % lv.size())
	t.ok(int(lv[-1].px) >= 4096, "the finest at least 4096 px over the square")
	var l_far := MapBake.level_for(0.2)
	var l_near := MapBake.level_for(4.0)
	t.eq(l_far, 0, "level 0 from afar")
	t.eq(l_near, lv.size() - 1, "the finest close up")
	MapBake.load_now()
	t.ok(MapBake.ready_now() and MapBake.base.get_size() == Vector2(2048, 2048), "level 0 loads (2048²)")
	var fog: Dictionary = MapBake.man.get("fog", {})
	t.eq(int(fog.get("n", 0)), N, "the manifest carries the explored-map grid")
	t.ok(int(fog.get("land_cells", 0)) > 1000, "and its land cells (%d)" % int(fog.get("land_cells", 0)))
	# round 20's landforms (docs/systems/map-design.md): the bake painted the game's ground, not the bare world bake
	var w = g.sys("world")
	if w and w._mp:
		var lf: Dictionary = MapBake.man.get("landforms", {})
		var sm: Array = lf.get("summit", [])
		t.ok(sm.size() == 4 and absf(float(sm[2]) - w.height_at(float(sm[0]), float(sm[1]))) < 1.5 and absf(float(sm[2]) - float(sm[3])) > 50.0,
			"the bake painted the height patch: Frostwatch summit %s m as the game has it, not the world bake's %s m (else re-run tools/map/bake.sh)"
			% [sm[2] if sm.size() == 4 else "?", sm[3] if sm.size() == 4 else "?"])
		t.eq(str(lf.get("patch_md5", "")), FileAccess.get_md5("res://data/map/patch.bin"), "the bake is of the current patch (data/map/patch.bin)")


func _page() -> void:
	var ui = g.sys("ui")
	if ui == null or ui.scr("menu") == null:
		t.ok(true, "menu screen absent (skipped)")
		return
	var sv = g.sys("save")
	var started0: bool = sv.started
	sv.started = false
	if MapBake.ok():
		MapFog.set_land(MapBake.man.fog)
	MapFog._state = null
	g.mode = "play"
	ui.open_menu("map")
	await t.frames(3)
	var page = ui.screens.menu.panes.map
	t.ok(ui.menu_open and page.is_visible_in_tree(), "the map tab opens")
	if not MapBake.ok():
		page.idle_paint(20000.0)          # the relief painter finishes in slices while playing; here at once
	t.ok(page.ready_now(), "on a finished map")
	t.ok(page.places.size() >= 4, "names on it (%d)" % page.places.size())
	if MapBake.ok():
		MapFog.reveal(0, 0, 600.0)
		page._build()
		var region = null
		for pl in page.places:
			if pl.tier == 0 and pl.sub != null:
				region = pl
		t.ok(region != null and region.sub.text.contains("%"), "a region name with its explored share")
	page.view.zoom = 1.0
	page._dirty = true
	await t.frames(2)
	var tiers := _shown(page)
	t.ok(tiers[0] > 0 and tiers[2] == 0, "from afar: regions, no districts %s" % str(tiers))
	page.view.cx = -2150.0
	page.view.cz = -560.0
	page.view.zoom = 7.5
	page._dirty = true
	await t.frames(2)
	tiers = _shown(page)
	t.ok(tiers[0] == 0 and tiers[2] > 0, "close up: districts, no regions %s" % str(tiers))
	if MapBake.ok():
		await _country(page)
	ui.close_menu()
	await t.frames(30)
	sv.started = started0
	g.mode = "play"


## The open country's names and footpaths: nothing under the veil; what she has seen is named, small places once she has
## been there; at both zooms no name lies over another, over a badge or over the edge.
func _country(page) -> void:
	var R = g.sys("regions")
	var kept: Dictionary = {}
	for row in R.sites + R.rows:
		kept[row.id] = bool(R.state(row.id).get("seen", false))
		R.state(row.id)["seen"] = false
	MapFog.set_all(false)
	t.ok(Names.list().is_empty() and Names.ways().is_empty(), "under the veil the open country has no names and no paths")
	MapFog.reveal(-330.0, -1215.0, 70.0)
	t.eq(Names.list().map(func(n): return n.id), ["ice_hut"], "passing a hut names it")
	MapFog.set_all(true)
	var rows: Array = Names.list()
	var of := func(tier: int): return rows.filter(func(n): return n.tier == tier).size()
	t.eq([of.call(0), of.call(Names.LAND), of.call(Names.SITE)], [R.rows.size(), Names.LANDS.size(), Names.HUTS.size()], "everything open: nine shaped lands, the older lands, the huts")
	var named := 0
	for row in R.sites:
		if row.get("named", false):
			R.state(row.id)["seen"] = true
			named += 1
	t.eq(Names.list().size(), rows.size() + named, "a small place has its name once she has been there")
	var len := 0.0
	for way in Names.ways():
		for i in range(1, way.size()):
			len += way[i].distance_to(way[i - 1])
	t.ok(len > 20000.0, "and all the footpaths are there (%.0f m)" % len)
	page._build()
	for at in [[0.0, 0.0, 1.0, 14], [0.0, 0.0, 1.5, 8], [-1500.0, -1100.0, 2.4, 6], [1500.0, 100.0, 2.4, 6], [-700.0, 200.0, 2.4, 6]]:
		page.view.cx = at[0]
		page.view.cz = at[1]
		page.view.zoom = at[2]
		page._dirty = true
		await t.frames(2)
		var boxes: Array = []
		var badges: Array = []
		for mk in page.marks:
			if mk.visible:
				badges.append(mk.badge_rect())
		var clash := []
		for pl in page.places:
			if not pl.visible:
				continue
			var r := Rect2(pl.position, pl.size)
			for q in boxes:
				if r.intersects(q[0]):
					clash.append([pl.lab.text, q[1]])
			for q in badges:
				if r.intersects(q):
					clash.append(pl.lab.text)
			boxes.append([r, pl.lab.text])
		var inside: int = boxes.filter(func(b): return Rect2(Vector2.ZERO, page.vw.size).intersects(b[0])).size()
		t.ok(clash.is_empty(), "zoom %.1f: no name lies on another %s" % [at[2], str(clash)])
		t.ok(inside >= at[3], "zoom %.1f: %d names to read" % [at[2], inside])
	var some: PackedVector2Array = Names.dots(page.vw.size, page.to_screen(0.0, 0.0), page._scale, 5.6, 1.7)
	t.ok(some.size() > 100 and some.size() % 2 == 0, "dots along the paths in view (%d)" % (some.size() / 2))
	for id in kept:
		R.state(id)["seen"] = kept[id]


func _shown(page) -> Array:
	var n := [0, 0, 0, 0, 0]
	for pl in page.places:
		if pl.visible:
			n[pl.tier] += 1
	return n


## Leave the explored map as the game would have it: the bake's land, bound again to the journey at the next tick.
func _restore() -> void:
	if MapBake.ok():
		MapFog.set_land(MapBake.man.get("fog", {}))
	else:
		MapFog.land = PackedByteArray()
	MapFog._state = null
	MapFog.seen.fill(0)
	MapFog.bits.fill(0)
	MapFog._full = true
