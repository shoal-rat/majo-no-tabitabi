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
	feet.update(player.visual_pos + Vector3.UP * 4, player, g.sys("cast"), 0, Hearths.ROOMS)
	t.ok(feet.batch.visible_instance_count >= 1, "at least one supported actor")
	g.mode = "menu"
	feet.update(player.visual_pos, player, null, 0, Hearths.ROOMS)
	t.eq(feet.batch.visible_instance_count, 0, "nothing on a covered screen")
	g.mode = original
	feet.node.queue_free()
