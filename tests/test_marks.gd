extends RefCounted
## systems/marks: the land's mark map (paint / fade / erase / window move and repaint), the events that feed it
## (terrain:scorch, terrain:deformed, element:applied, spell:cast), destruction and elements painting through it, the
## blasts and the air / frost shapes, and the globals the grass and terrain shaders read.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var mk = g.sys("marks")
	t.ok(mk != null, "marks system registered")
	if mk == null:
		return
	mk.clear()
	await t.frames(2)
	var cam: Camera3D = g.camera
	var c: Vector3 = cam.global_position if cam else Vector3.ZERO
	mk.recentre(c)
	var x := snappedf(c.x, 2.0) + 1.0
	var z := snappedf(c.z, 2.0) + 1.0

	# a soft ragged disc: full at the heart, nothing past 1.25 r x the widest wobble
	mk.paint(x, z, 3.0, "frost", 1.0)
	t.ok(mk.at(x, z, "frost") > 0.99, "frost full at the heart (%.2f)" % mk.at(x, z, "frost"))
	t.eq(mk.at(x + 6.0, z, "frost"), 0.0, "nothing 6 m out of a 3 m mark")
	t.eq(mk.at(x, z, "burn"), 0.0, "other channels untouched")
	var rect0: Vector4 = mk.stats().rect
	await t.frames(1)
	var st: Dictionary = mk.stats()
	t.ok(st.uploads > 0 and st.active_tiles > 0, "uploaded, live tiles (%d)" % st.active_tiles)
	var rect: Vector4 = st.rect   # the mv_marks_rect global as last sent (the headless renderer keeps no globals)
	t.eq(rect.z, 512.0, "the window is 512 m while marks live (was %.0f)" % rect0.z)
	t.ok(x >= rect.x and x < rect.x + rect.z and z >= rect.y and z < rect.y + rect.z, "the mark lies in the window")

	# water washes frost away, frost takes the wet sheen
	mk.paint(x, z, 3.0, "wet", 1.0)
	t.ok(mk.at(x, z, "wet") > 0.99 and mk.at(x, z, "frost") < 0.01, "water washed the frost off")
	mk.paint(x, z, 3.0, "frost", 1.0)
	t.ok(mk.at(x, z, "wet") < 0.6, "frost took half the wet sheen (%.2f)" % mk.at(x, z, "wet"))

	# fading: web FADE burn 360 s, wet 45 s, frost 75 s
	mk.paint(x, z, 3.0, "burn", 1.0)
	mk._fade(30.0)
	var b: float = mk.at(x, z, "burn")
	t.ok(absf(b - (1.0 - 30.0 / 360.0)) < 0.02, "burn faded by 30 / 360 (%.3f)" % b)
	t.ok(absf(mk.at(x, z, "frost") - (1.0 - 30.0 / 75.0)) < 0.02, "frost faded by 30 / 75")
	mk._fade(60.0)
	t.eq(mk.at(x, z, "frost"), 0.0, "frost gone after 90 s")
	t.ok(mk.at(x, z, "burn") > 0.7, "burn still there after 90 s")

	# restoration drains the burn to a level, then away
	mk.erase(x, z, 4.0, "burn", 0.25)
	t.ok(mk.at(x, z, "burn") <= 0.251, "erase pulls the burn down to the level")
	g.emit("terrain:scorch", {"x": x, "z": z, "r": 4.0, "kind": "restore", "s": 0.0, "source": "destruction"})
	t.eq(mk.at(x, z, "burn"), 0.0, "restore drains it")

	# the window leaves and comes back: the remembered paint is drawn again
	mk.clear()
	mk.recentre(c)
	mk.paint(x, z, 2.5, "frost", 1.0)
	var far := Vector3(c.x + 3000.0, 0.0, c.z)
	mk.recentre(far)
	t.eq(mk.at(x, z, "frost"), 0.0, "outside the window: nothing")
	mk.recentre(Vector3(c.x + 300.0, 0.0, c.z))
	mk.recentre(c)
	t.ok(mk.at(x, z, "frost") > 0.95, "back over it: repainted (%.2f)" % mk.at(x, z, "frost"))
	t.ok(mk.stats().repaints > 0, "repaints counted")

	# events: elements' frost / wet, a source-less burn (craft's stand-in), destruction's own events skipped
	mk.clear()
	mk.recentre(c)
	g.emit("terrain:scorch", {"x": x, "z": z, "r": 2.4, "kind": "frost", "s": 1.0})
	t.ok(mk.at(x, z, "frost") > 0.99, "terrain:scorch frost paints")
	g.emit("terrain:scorch", {"x": x + 20.0, "z": z, "r": 3.0, "kind": "burn", "s": 1.0, "source": "destruction"})
	t.eq(mk.at(x + 20.0, z, "burn"), 0.0, "destruction's summary event is not painted twice")
	g.emit("terrain:deformed", {"kind": "spell", "x": x - 20.0, "z": z, "r": 4.0, "amount": -2.0})
	t.ok(absf(mk.at(x - 20.0, z, "burn") - 0.72) < 0.02, "a fresh spell crater leaves a burnt rim (%.2f)" % mk.at(x - 20.0, z, "burn"))

	# destruction paints its scorch stars into the map (web G.terrain.scorch), elements' scorch draws no decal
	var E = g.sys("elements")
	var D = E.get("destruction") if E else null
	if D and D.has_method("scorch_star"):
		D.scorch_star(x, z + 30.0, 2.0, 4.0, 5, 1.0)
		t.ok(mk.at(x, z + 30.0, "burn") > 0.9, "a scorch star is in the map")
	var fx = g.sys("fx")
	if E and E.has_method("scorch") and fx:
		var m0: int = fx.stats().marks
		E.scorch(x, z - 30.0, 2.0, "burn", 1.0)
		t.ok(mk.at(x, z - 30.0, "burn") > 0.9, "elements.scorch reaches the map")
		t.eq(fx.stats().marks, m0, "and leaves no decal on top")

	# bare earth (A): a crater magic digs browns the ground, stays when the window leaves and comes back, and goes with
	# the land's reset; untouched ground has none
	if D and D.has_method("deform") and D.has_method("clear"):
		mk.clear()
		var ec := Vector3(-436.0, 0.0, 150.0)   # open meadow west of the village (the parity kit's vfx_fire)
		mk.recentre(ec)
		var ex := ec.x
		var ez := ec.z
		var ev: Dictionary = D.deform(ex, ez, 3.0, -1.5, {"rim": 0.3})
		if ev.is_empty():
			t.ok(true, "(ground guarded here: bare earth not checked)")
		else:
			t.ok(mk.at(ex, ez, "earth") > 0.55, "a dug crater is bare earth (%.2f)" % mk.at(ex, ez, "earth"))
			t.eq(mk.at(ex + 30.0, ez, "earth"), 0.0, "untouched ground is not")
			mk._send_rect()
			t.eq(mk.stats().rect.z, 512.0, "the shaders read the map while earth lies in it")
			mk.recentre(Vector3(c.x + 3000.0, 0.0, c.z))
			t.eq(mk.at(ex, ez, "earth"), 0.0, "outside the window: nothing")
			mk.recentre(ec)
			t.ok(mk.at(ex, ez, "earth") > 0.55, "back over it: the earth is read again")
			D.clear()
			t.eq(mk.at(ex, ez, "earth"), 0.0, "the land's reset takes it away")
			t.eq(mk.stats().earth, 0, "no earth texels left")

	# blasts and shapes: an ice hit on the ground grows a crystal cluster, a gust its air sheets
	var gy: float = g.sys("world").height_at(x, z) if g.sys("world") else c.y
	var s0: int = mk.stats().shapes
	g.emit("element:applied", {"element": "ice", "pos": Vector3(x, gy, z), "radius": 2.4, "power": 1.0, "team": "player", "info": {}})
	t.ok(mk.stats().shapes >= s0 + 4, "ice hit: a cluster of prisms (%d)" % (mk.stats().shapes - s0))
	t.ok(mk.stats().blast_live, "and a blast bends the grass")
	var k: float = mk.stats().blast_k
	t.ok(absf(k - 1.44) < 0.01, "blast strength 2.4 x 0.6 (%.2f)" % k)
	s0 = mk.stats().shapes
	g.emit("spell:cast", {"caster": "player", "spell": "wind", "form": "small", "pos": Vector3(x, gy + 1.2, z), "dir": Vector3(1, 0, 0), "team": "player"})
	t.ok(mk.stats().shapes >= s0 + 4, "a gust: air sheets at the wand and down the cone (%d)" % (mk.stats().shapes - s0))
	var s1: int = mk.stats().shapes
	g.emit("element:applied", {"element": "ice", "pos": Vector3(x, gy, z), "radius": 2.4, "power": 1.0, "team": "player", "info": {"kind": "field"}})
	t.eq(mk.stats().shapes, s1, "fields' ticks grow no crystals")
	# blasts end after 3 s of game time
	mk._process(3.5)
	t.ok(not mk.stats().blast_live, "the blasts end")

	# the fx kit's ground marks (web kit.mark): an eroding disc on the land's plane, gone after its life; char and
	# marks that never fade stay fx decals; a blast's recipe mark lands here, not in fx's decals
	t.ok(mk.stain(x, z, gy + 0.6, 2.2, "scorch", 9.0), "a scorch stain is laid")
	t.ok(not mk.stain(x, z, gy, 2.0, "char", 9.0) and not mk.stain(x, z, gy, 2.0, "scorch", 0.0), "char / no life: not a stain")
	t.eq(mk.stats().stains, 1, "one stain lives")
	var p: Vector4 = mk.stains._bed(x, z, 2.2, gy)
	t.ok(p.y > 0.5 and absf(p.w - gy) < 1.5, "its plane lies on the land (up %.2f, %.2f m from the ground)" % [p.y, p.w - gy])
	mk._process(9.5)
	t.eq(mk.stats().stains, 0, "eaten away after its life")
	var fxs = g.sys("fx")
	if fxs:
		var m0: int = fxs.stats().marks
		fxs.burst("explosion_big", Vector3(x, gy + 0.95, z), {"color": Color("ff6a14"), "scale": 1.0, "power": 1.5})
		t.eq(mk.stats().stains, 1, "a fire blast 0.95 m over the ground leaves its scorch (web near(): within 1.6 m)")
		t.eq(fxs.stats().marks, m0, "as a stain, no decal")

	mk.clear()
	await t.frames(2)
	t.eq(mk.stats().active_tiles, 0, "clear empties the map")
