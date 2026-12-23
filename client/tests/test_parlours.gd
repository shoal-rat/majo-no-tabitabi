extends RefCounted

const Portal := preload("res://systems/world/room_portal.gd")
const Hearths := preload("res://systems/world/hearths.gd")
const Contacts := preload("res://systems/world/foot_contacts.gd")
const Page := preload("res://systems/world/illuminated_page.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	for i in Hearths.ROOMS.size():
		var r: Array = Hearths.ROOMS[i]
		var floor_pos := Vector3(r[0], r[2], r[1])
		t.ok(Contacts.floor_offset(floor_pos, r) > 0.076, "rug above floorboards")
		t.ok(Contacts.floor_offset(floor_pos + Vector3.RIGHT * 5.2, r) < 0.051, "floor beside rug")
		t.eq(Contacts.floor_offset(floor_pos + Vector3.UP, r), 0.0, "upper level is independent")
		var inside := Transform3D(Basis.IDENTITY, floor_pos + Vector3.UP * 1.65)
		t.ok(Portal.enclosed(inside, 0.6, 1.06, r, Portal.HALF[i]), "walls cover the outside")
		var threshold := Transform3D(Basis(Vector3.RIGHT, -0.18), floor_pos + Vector3(0, 2.08, Portal.HALF[i].z - 1))
		t.ok(Portal.enclosed(threshold, 0.578, 1.026, r, Portal.HALF[i]), "looking back into the room from the sill")
		inside.basis = Basis(Vector3.UP, PI)
		t.ok(not Portal.enclosed(inside, 0.6, 1.06, r, Portal.HALF[i]), "open doorway never culled")
		inside.basis = Basis(Vector3.UP, PI - 0.92)
		t.ok(not Portal.enclosed(inside, 0.6, 1.06, r, Portal.HALF[i]), "visible edge of the opening")
		inside.origin.y += 15.0
		inside.basis = Basis.IDENTITY
		t.ok(not Portal.enclosed(inside, 0.6, 1.06, r, Portal.HALF[i]), "clear in flight")
		var book = w.root.get_node("Folio%d" % i)
		t.ok(book.global_position.is_equal_approx(floor_pos + Hearths.BOOKS[mini(i, 2)]), "local page placement")
		t.eq(book.mesh.get_surface_count(), 1, "one draw for ink and book")
		t.eq(w.root.get_node("Interior%d" % i).mesh.get_surface_count(), 1, "one surface for woodwork and textile")
		t.eq(w.root.get_node("Daylight%d" % i).mesh.get_surface_count(), 1, "one pool batch")
		if i < 2:
			t.eq(book.get_node("Bridge").text, g.t("story.ep1.atlas"), "localised bridge note")
	t.ok(g.t("story.ep1.atlas") != "story.ep1.atlas", "the entry is present")
	t.eq(w.root.get_node("Interior2").mesh, w.root.get_node("Interior3").mesh, "inn furniture shared")
	var normal := Vector3(-0.4, 0.86, 0.3).normalized()
	var basis := Contacts.frame_at(normal, 0.77)
	t.ok(absf(basis.determinant() - 1.0) < 0.001 and basis.y.dot(normal) > 0.999, "contact conforms to slope")
	var card := Page.new().certificate()
	t.eq(card.get_surface_count(), 1, "single surface certificate")
	var feet := Contacts.new()
	feet.setup(w.root)
	var player = g.sys("player")
	var original: String = g.mode
	g.mode = "play"
	w.settle(player.pos)
	await t.frames(3)
	_check_rooms(t, w, player)
	_check_furniture(t, w, player)
	feet.update(player.visual_pos + Vector3.UP * 4, player, g.sys("cast"), 0, Hearths.ROOMS)
	t.ok(feet.batch.visible_instance_count >= 1, "at least one supported actor")
	g.mode = "menu"
	feet.update(player.visual_pos, player, null, 0, Hearths.ROOMS)
	t.eq(feet.batch.visible_instance_count, 0, "nothing on a covered screen")
	g.mode = original
	feet.node.queue_free()


func _check_rooms(t, w, player) -> void:
	for i in 2:
		var body: StaticBody3D = w.root.get_node("RoomSolids%d" % i)
		t.ok(not body.get_meta("climb") and body.get_child_count() >= 7, "the room has furniture, no automatic climbing")
		var at := body.global_position
		var exit := at + Vector3.BACK*(Portal.HALF[i] as Vector3).z
		t.eq(w.room_exit(at), exit, "flight under the roof uses the correct sill")
		t.eq(w.room_exit(exit + Vector3.BACK*1.35), exit, "the tail is under the doorway")
		t.eq(w.room_exit(exit + Vector3.BACK*2.0), Vector3.INF, "clear of the beam")
		t.eq(w.room_exit(at+Vector3.UP*(Portal.HALF[i] as Vector3).y), Vector3.INF, "open air above the roof")
		var beam := exit + Vector3.UP*3.67
		t.eq(player.ray(beam+Vector3.FORWARD,beam+Vector3.BACK).get("collider"), body, "the oak beam stops the broom and camera")
		var open := exit + Vector3.UP*3.50
		t.ok(player.ray(open+Vector3.FORWARD,open+Vector3.BACK).is_empty(), "the doorway below it is open")
		var desk: Vector3 = at + [Vector3(0.2,0.02,-3.4), Vector3(0,0.02,0.6)][i]
		var out: Vector3 = w.clear_room_spawn(player, desk)
		t.ok(out.distance_to(desk) > 0.9 and absf(out.y - at.y) < 0.1, "an old save in the desk comes out on its own floor")
		t.eq(w.clear_room_spawn(player, out), out, "the new place is stable on the next load")
		t.eq(w.clear_room_spawn(player, desk + Vector3.UP), desk + Vector3.UP, "clear saves on the tabletop are untouched")
		var door := at + Vector3(0,0.02,6.8)
		t.eq(w.clear_room_spawn(player, door), door, "walking through the entrance never displaces a save")
		if i == 1:
			continue
		var shelf := at + Vector3(-4.75,1.1,-7.39)
		var hit: Dictionary = player.ray(shelf + Vector3.BACK * 1.5, shelf, true)
		t.ok(hit.get("collider") == body, "the player and lens hit the front of the shelves")
		var corner := shelf + Vector3(0.95,-1.06,0.31)
		var clear: Vector3 = w.clear_room_spawn(player, corner)
		t.ok(clear.z > shelf.z + 0.93 or absf(clear.x - shelf.x) > 1.72, "a save from inside the books stays inside the room")


## What stands in the four rooms stops her: a level look from the free side meets it (from, to, how far away it is).
func _check_furniture(t, w, player) -> void:
	var inn := [["plant", Vector3(-5.0, 0.9, 7.3), Vector3(-6.7, 0.9, 7.3), 1.3], ["laid table", Vector3(-4.5, 0.5, 5.6), Vector3(-4.5, 0.5, 2.7), 2.2],
		["bed", Vector3(4.4, 0.3, -3.2), Vector3(4.4, 0.3, -7.0), 2.36]]
	var things := [
		[["plant", Vector3(4.9, 0.9, -5.9), Vector3(6.65, 0.9, -5.9), 1.35], ["other plant", Vector3(-4.9, 0.9, -5.9), Vector3(-6.65, 0.9, -5.9), 1.35],
			["stack of books", Vector3(2.95, 0.3, -4.0), Vector3(2.95, 0.3, -5.6), 1.4]],
		[["potted tree", Vector3(6.3, 1.5, -4.0), Vector3(6.3, 1.5, -5.8), 1.38], ["standing lamp", Vector3(2.0, 1.5, -2.2), Vector3(2.0, 1.5, -3.4), 1.02]],
		inn, inn]
	for i in 4:
		var r: Array = Hearths.ROOMS[i]
		var at := Vector3(r[0], r[2], r[1])
		w.settle(at)
		for q: Array in things[i]:
			var hit: Dictionary = player.ray(at + q[1], at + q[2])
			t.ok(not hit.is_empty() and absf((at + q[1]).distance_to(hit.position) - q[3]) < 0.16, "the %s of room %d is solid" % [q[0], i])
