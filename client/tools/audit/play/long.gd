extends "res://tools/audit/play/mash.gd"
## A long session: --min=<game minutes> (30) of playing at random all over the map (mash.gd's places and keys), and every ROUND
## minutes back on the same grass, hands off and quiet, where everything is counted: nodes by script and class, orphans, objects,
## resources, memory, tweens, sounds. Whatever stands higher at every one of the last countings than at the one before is a line
## that climbs. Run it with --fixed-fps 30: twice the game time in the same hour.

const ROUND := 5.0

var counts: Array[Dictionary] = []


func sweep() -> void:
	by = "keys"
	await rich()
	var rows := _places()
	var end: float = ui.real_time + float(opts.get("min", "30")) * 60.0
	await _count()
	var n := 0
	while ui.real_time < end:
		var next: float = ui.real_time + ROUND * 60.0
		while ui.real_time < next:
			var row: Array = rows[n % rows.size()]
			n += 7                            # all over the map, not one after another
			await stand(row[1])
			if row.size() > 2:
				await row[2].call()
			await _mash(12.0)
			await _hands_off(row[0])
			if rng.randf() < 0.3:
				sv.flags()["journey_sun_offset"] = float(sv.flags().get("journey_sun_offset", 0.0)) + 180.0
				g.sys("sky").clock_offset = sv.flags().journey_sun_offset
		await _count()
	_climbs()


func _count() -> void:
	await stand()
	C.camps_enabled = false
	await wait(20.0)
	var c := {"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"MB": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "bodies": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		"tweens": get_processed_tweens().size(), "timers": C.timer_count()}
	var todo: Array = [root]
	while todo.size():
		var n: Node = todo.pop_back()
		var s: Script = n.get_script()
		var k: String = s.resource_path.get_file() if s and s.resource_path != "" else n.get_class()
		c[k] = c.get(k, 0) + 1
		todo.append_array(n.get_children())
	for name in g._order:
		var sys: Node = g.sys(name)
		for p in sys.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type in [TYPE_ARRAY, TYPE_DICTIONARY]:
				c["%s.%s" % [name, p.name]] = sys.get(p.name).size()
	for f in g._listeners:
		c["on " + str(f)] = g._listeners[f].size()
	counts.append(c)
	print("[long] %.0f min: nodes %d, orphans %d, objects %d, resources %d, %.0f MB, tweens %d" % [ui.real_time / 60.0, c.nodes, c.orphans, c.objects, c.resources, c.MB, c.tweens])


func _climbs() -> void:
	var a := counts.slice(1)              # the first one has not seen the map yet
	if a.size() < 3:
		return
	for k in a.back():
		var up := true
		for i in range(1, a.size()):
			up = up and float(a[i].get(k, 0)) > float(a[i - 1].get(k, 0))
		if up and float(a.back()[k]) > float(a[0].get(k, 0)) * 1.02:
			found("%s climbs: %s" % [k, a.map(func(c): return roundi(c.get(k, 0)))])
	print("[long] first and last:")
	for k in a.back():
		if float(a.back()[k]) > float(a[0].get(k, 0)) * 1.15 + 3.0:
			print("[long]   %s: %s" % [k, a.map(func(c): return roundi(c.get(k, 0)))])
