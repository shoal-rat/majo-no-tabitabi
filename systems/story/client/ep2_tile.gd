extends RefCounted
## ep2-05 · 手帕 — the last tile and the handkerchief (docs/story/scripts/ep2-05.md).
##   c_e2_streetTile  the girl from the crash wants to fetch the last tile herself, her handkerchief red through ("it's
##                    sweat"); Elaina sits her down (two ways to say it, twice), flies down and turns the shards in the
##                    street back into the tile with 溯光: it arcs up into the gap. Up on the ridge the girl is nodding off
##                    against the chimney: the web's heal comes next. Ledger ep2_sat (1 | 2), ep2_handkerchief (bool:
##                    true when she lends the girl her own; chapter three reads it).
## K1's `rewind` kind can take the restore over when the kit lands (same site).

const X = preload("res://systems/story/client/ep2_lib.gd")

const SITE := "c_e2_tile"
## the gap at the eave of the crash roof, over the street
const GAP := Vector3(-2175.5, 40.05, -480.4)


static func play(S, _step: Dictionary, ok: Callable) -> void:
	var ctx = await X.say("c_e2_streetTile_a", {"npc": "saya"})
	if not ok.call():
		return
	var sat := 2 if X.choice(ctx) == 1 else 1
	X.lset("sat", sat)
	await X.say("c_e2_streetTile_sit%d" % sat, {"npc": "saya"})
	if not ok.call():
		return
	# her own handkerchief: lent (chapter three remembers it), or not
	var cloth = await X.say("c_e2_streetTile_cloth", {"npc": "saya"})
	if not ok.call():
		return
	var given := X.choice(cloth) != 1
	X.lset("handkerchief", given)
	await X.say("c_e2_streetTile_given" if given else "c_e2_streetTile_kept", {"npc": "saya"})
	if not ok.call():
		return
	await X.say("c_e2_streetTile_b", {"npc": "saya"})
	if not ok.call():
		return
	await X.say("c_e2_streetTile_c", {"npc": "saya"})
	if not ok.call():
		return
	# the shards in the street, remembered as broken so 溯光 can take them back
	var at: Vector3 = S.anchor("c_e2_tileShards")
	at.y = S.ground(at.x, at.z, at.y + 2.0)
	var root := X.root()
	var shards := Node3D.new()
	shards.position = at
	root.add_child(shards)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2205
	for k in 7:
		var b := X.box(Vector3(rng.randf_range(0.08, 0.18), 0.025, rng.randf_range(0.07, 0.16)), "tile",
			Vector3(rng.randf_range(-0.5, 0.5), 0.015, rng.randf_range(-0.4, 0.4)), shards)
		b.rotation.y = rng.randf() * TAU
	X.coach("coach.tile")
	await X.rewind_site(ok, SITE, "plank", at, "coach.tileHint", "c_e2_shards")
	var rw = G.sys("craft").get("rewind") if G.sys("craft") else null
	shards.queue_free()
	if not ok.call():
		return
	var tile := X.box(Vector3(0.42, 0.04, 0.3), "tile", at + Vector3(0, 0.1, 0), root)
	var t := 0.0
	var dur := 1.3
	while t < dur and ok.call():
		t += G.get_process_delta_time()
		var k := clampf(t / dur, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		var p := at.lerp(GAP, e) + Vector3(0, sin(e * PI) * 4.0, 0)
		tile.position = p
		tile.rotation = Vector3(e * TAU * 1.5, e * 2.0, 0.0)
		await G.get_tree().process_frame
	tile.position = GAP
	tile.rotation = Vector3(0.0, 0.0, 0.0)
	tile.queue_free()
	if rw and rw.has_method("sparkle"):
		rw.sparkle(GAP, Color(0.62, 0.78, 1.0), 0.8)
	if not ok.call():
		return
	await X.say("c_e2_streetTile_back", {"npc": "saya"})
