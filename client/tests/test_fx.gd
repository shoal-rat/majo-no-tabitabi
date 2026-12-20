extends RefCounted
## systems/fx: every named burst spawns particle nodes and frees them after its life, unknown names fall back quietly,
## emitter / flames / decal / sigil / shape / beam / trail / light handles work and are safe after removal, marks
## merge and cap, stats count, colours parse, shake drives the camera hook and decays.

const Specs := preload("res://systems/fx/specs.gd")
const BURSTS := ["damp", "wash", "hit_charm", "explosion", "explosion_big", "hit_fire", "hit_water", "hit_ice", "hit_wind", "hit_thunder", "hit_earth",
	"hit_sun", "hit_moon", "hit_dark", "splash", "crown", "steam", "shatter_ice", "shatter_rock", "charge_done", "summon", "broom_call",
	"clash", "clash_big", "dust", "spark", "leaves", "purify", "ignite", "embers", "crater", "wood_break", "magic_circle",
	"feathers", "debris", "smoke", "snow", "sparkle_hang"]
const EMITTERS := ["charge", "flames", "smoke", "steam", "rain", "hail", "sparks", "drips", "frost", "tornado",
	"meteor_trail", "motes", "bubble", "embers"]


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var fx = g.sys("fx")
	t.ok(fx != null, "fx system registered")
	if fx == null:
		return
	fx.clear()
	await t.frames(4)
	var cam: Camera3D = g.camera
	t.ok(cam != null, "a camera to measure distance from")
	var at: Vector3 = cam.global_position - cam.global_transform.basis.z * 8.0 if cam else Vector3(0, 20, 0)
	var w = g.sys("world")
	if w and w.has_method("height_at"):
		at.y = w.height_at(at.x, at.z)

	# every burst name exists and spawns particles in front of the camera
	var R = load("res://systems/fx/recipes.gd")
	var missing := []
	for n in BURSTS:
		if not R.BURSTS.has(n):
			missing.append(n)
	t.eq(missing, [], "every burst name has a recipe")
	var silent := []
	for n in BURSTS:
		var before: int = fx.stats().particle_fires
		# explosion in a non-fire colour (the blast + kit layers: fireball, dome); explosion_big stays thermal
		fx.burst(n, at, {"dir": Vector3(0, 0, -1), "color": 0xffd27a if n in ["magic_circle", "explosion"] else null})
		if fx.stats().particle_fires <= before:
			silent.append(n)
	t.eq(silent, [], "every burst starts particle nodes")
	var st: Dictionary = fx.stats()
	t.eq(st.bursts, BURSTS.size(), "stats counts the live bursts")
	t.ok(st.particles_live > 100, "particles live after the bursts (%d)" % st.particles_live)
	t.ok(st.lights > 0 and st.lights <= 4, "flash lights pooled (%d live, cap 4 as the web)" % st.lights)
	t.ok(st.shapes > 0, "explosion fireball / dome shapes (%d)" % st.shapes)
	t.ok(st.segments > 0, "thunder arcs drew segments (%d)" % st.segments)
	t.ok(st.marks > 0, "bursts on the ground left marks (%d)" % st.marks)
	t.ok(st.sigils > 0, "summon / magic circle sigils (%d)" % st.sigils)
	var nodes: int = st.particle_nodes
	# again: pooled nodes are reused, the count stays bounded
	for n in BURSTS:
		fx.burst(n, at, {})
	t.ok(fx.stats().particle_nodes <= nodes * 2, "pools reuse nodes (%d -> %d)" % [nodes, fx.stats().particle_nodes])
	# unknown name: a puff, no error
	fx.burst("no_such_burst", at, {})
	t.ok(fx.stats().bursts > 0, "unknown burst still makes a small puff")
	# time runs on: everything ends and frees
	for i in 40:
		fx.step(0.1)
	st = fx.stats()
	t.eq(st.bursts, 0, "bursts end after their life")
	t.eq(st.particle_busy, 0, "particle nodes freed (idle) after their life")
	t.eq(st.lights, 0, "flashes faded")
	t.eq(st.shapes, 0, "burst shapes gone")
	t.eq(st.segments, 0, "bolt segments faded")

	# emitters: handle fields, pos follows, stop lets particles finish, remove is now
	var hs := []
	for n in EMITTERS:
		var e = fx.emitter(n, {"pos": at, "radius": 2.0, "height": 6.0, "color": Color(0.7, 1.0, 0.8), "el": "fire"})
		hs.append(e)
		t.ok(e != null and e.get("pos") is Vector3 and e.active, "emitter %s handle" % n)
	t.eq(fx.stats().emitters, EMITTERS.size(), "emitters counted")
	t.ok(fx.stats().particle_held >= EMITTERS.size(), "emitters hold continuous nodes (%d)" % fx.stats().particle_held)
	hs[0].pos = at + Vector3(1, 0, 0)
	hs[0].rate = 2.0
	fx.step(0.016)
	t.ok(hs[0]._layers[0][0].node.global_position.distance_to(at + Vector3(1, 0, 0)) < 0.001, "emitter nodes follow pos")
	hs[0].stop()
	hs[1].remove()
	t.eq(fx.stats().emitters, EMITTERS.size() - 2, "stop / remove take emitters off the list")
	hs[0].stop()
	hs[1].remove()
	hs[1].pos = at
	var bad = fx.emitter("no_such_emitter", {})
	t.ok(bad != null and bad.removed, "unknown emitter: an inert handle")
	bad.stop()
	for e in hs:
		e.remove()
	t.eq(fx.stats().emitters, 0, "all emitters removed")

	# flames: cells, count, hide by strength 0
	var fh0: int = fx.stats().flames
	var fl = fx.flames(420)
	t.ok(fl != null, "flames handle")
	for i in 30:
		fl.set_cell(i, at + Vector3(i * 0.5, 0, 0), 1.2, 0.8)
	t.eq(fl.count, 30, "flames count follows the cells set")
	fl.set_cell(5, at, 1.2, 0.0)
	fl.set_cell(6, at, 0.7, 0.9, 0, 1.8)
	t.eq(fl._last2[6], Vector2(0, 1.8), "a web tongue keeps its layer and height / width")
	fl.set_loop(7, 11, at, 3.5, 0.4, Vector3(2.4, 8.0, 2.3), Vector3(1.0, 0.0, 0.25))
	t.eq(int(fl._last2[7].x), 11, "a smoke loop rides the flames' draw, marked by its kind (web smokeLoop)")
	fl.count = 10
	t.eq(fl.count, 10, "flames count settable")
	t.eq(fx.stats().flames, fh0 + 1, "flames counted")
	fl.remove()
	fl.remove()
	fl.set_cell(1, at, 1.0, 1.0)
	t.eq(fx.stats().flames, fh0, "flames removed")

	# hearths (systems/fx/hearth.gd): placed story fires on one shared flames handle, burning while visible in the tree
	var Hearth = load("res://systems/fx/hearth.gd")
	var Flm = load("res://systems/fx/flames.gd")
	var prop := Node3D.new()
	t.root.add_child(prop)
	prop.global_position = at
	var hf = Hearth.new({"size": 0.7})
	prop.add_child(hf)
	var hc = Hearth.new({"kind": "candle", "size": 0.06})
	hc.position = Vector3(1.0, 0.8, 0.0)
	prop.add_child(hc)
	await t.frames(3)
	var hh = Hearth._h
	t.ok(hh != null and hf._blk >= 0 and hc._blk >= 0 and hf._blk != hc._blk, "two hearths, a block each of one handle")
	t.eq(fx.stats().flames, fh0 + 1, "every hearth shares one flames draw")
	var i0: int = hf._blk * Hearth.BLOCK
	t.ok(hh._last[i0 + 4].w > 0.5 and hh._last[i0 + 6].w > 0.5, "a burning hearth stands its middle and front tongues")
	t.eq(int(hh._last2[i0 + 2].x), Flm.GLOW, "its firelight card on the ground")
	t.eq(int(hh._last2[i0].x), Flm.SMOKE, "its smoke column, drawn first")
	t.ok(hh._last[i0 + 8].w > 0.0, "its embers")
	t.ok(hf._light != null and hf._light.visible and hf._light.light_energy > 0.0, "its light burns")
	var c0: int = hc._blk * Hearth.BLOCK
	t.ok(hh._last[c0 + 6].w > 0.5 and hh._last[c0 + 4].w > 0.5 and hh._last[c0 + 3].w == 0.0 and hh._last[c0].w == 0.0,
		"a candle is two tongues on its wick, no smoke")
	var mid: float = hh._last[i0 + 4].x
	hf.heat = 0.35
	await t.frames(2)
	t.ok(hh._last[i0 + 4].x < mid and hh._last[i0 + 3].w == 0.0, "embers-only heat: smaller tongues, no back tongue")
	prop.visible = false
	await t.frames(2)
	t.ok(hf._blk == -1 and hc._blk == -1 and hh._last[i0 + 4].w == 0.0, "hidden: out, its slots freed")
	t.ok(not hf._light.visible, "hidden: its light off")
	t.eq(hh.count, 0, "no hearth burning: nothing drawn")
	prop.visible = true
	await t.frames(2)
	t.ok(hf._blk >= 0 and hh._last[hf._blk * Hearth.BLOCK + 4].w > 0.0, "shown again: burning")
	fx.clear()
	await t.frames(2)
	t.ok(Hearth._h != null and Hearth._h != hh and not Hearth._h.removed and hf._blk >= 0, "after fx.clear() a new handle")
	prop.queue_free()
	await t.frames(2)
	t.eq(Hearth._h.count, 0, "freed hearths give their blocks back")
	fx.clear()
	await t.frames(1)

	# decals: every style, settable fields, remove with fade
	var styles := ["puddle", "charged", "icesheet", "frost", "mud", "lava", "steam", "scorch", "char", "disc"]
	var ds := []
	for s in styles:
		var d = fx.decal({"pos": at, "radius": 2.5, "style": s, "alpha": 0.9})
		ds.append(d)
		t.ok(d != null and not d.removed, "decal %s" % s)
	t.eq(fx.stats().decals, styles.size(), "decals counted")
	var d0 = ds[0]
	d0.pos = at + Vector3(2, 0, 0)
	d0.radius = 4.0
	d0.alpha = 0.5
	d0.color = Color(0.5, 0.8, 1.0)
	t.ok(absf(d0._it.node.size.x - 8.0) < 0.01, "decal radius sets the Decal size")
	t.ok(d0._it.node.modulate.is_equal_approx(Color(0.5, 0.8, 1.0)), "decal colour sets modulate")
	var fx_layer := 1 << 19
	var pnode: GPUParticles3D = fx.parts._pools.values()[0][0].node
	var surface: Node3D = d0._it.node
	var separate: bool = (surface.cull_mask & fx_layer) == 0 if surface is Decal else (surface.layers & fx_layer) != 0
	t.ok(separate and (pnode.layers & fx_layer) != 0, "decals skip the fx layer (no tinted particle quads)")
	if surface is Decal:
		t.ok((surface.cull_mask & PlayerSystem.RIDER_LAYER) == 0, "ice and lava never project onto her dress")
	# Exercise the GL surface even on a headless desktop run. Uniforms
	# must be private to the pooled node, while all share one mesh.
	var projector := preload("res://systems/fx/ground_projector.gd")
	var a = projector.new()
	var b = projector.new()
	a.texture_albedo = surface.texture_albedo
	a.texture_emission = surface.texture_emission
	a.size = Vector3(8.0, 3.0, 8.0)
	a.modulate = Color.AQUA
	a.albedo_mix = 0.56
	a.emission_energy = 1.8
	t.ok(a.mesh == b.mesh and a.material_override != b.material_override, "one volume with independent inks")
	t.eq(a.scale, a.size, "the projector covers the field diameter")
	t.eq(a.material_override.get_shader_parameter("paint"), surface.texture_albedo, "compatibility uses the original artwork")
	t.eq(a.material_override.get_shader_parameter("dye"), Color.AQUA, "field colour reaches the shader")
	t.ok(is_equal_approx(a.material_override.get_shader_parameter("opacity"), 0.56), "field alpha propagates")
	a.texture_emission = null
	t.eq(a.material_override.get_shader_parameter("light_map"), null, "pooling removes the earlier glow texture")
	a.free()
	b.free()
	for i in 10:
		fx.step(0.05)
	t.ok(absf(d0._it.node.albedo_mix - 0.5) < 0.05, "decal alpha reaches its target (%.2f)" % d0._it.node.albedo_mix)
	d0.remove(0.2)
	for i in 6:
		fx.step(0.05)
	t.ok(d0.removed, "decal removed after its fade")
	d0.remove()
	d0.radius = 3.0
	for d in ds:
		d.remove(0.0)
	t.eq(fx.stats().decals, 0, "all decals removed")
	var retired := weakref(d0) as WeakRef
	ds.clear()
	d0 = null
	t.ok(retired.get_ref() == null, "a released field does not retain its handle")
	var short_sigil = fx.ground.sigil(at, 2.0, Color.WHITE, 0.12, 1.0)
	var old_sigil := weakref(short_sigil) as WeakRef
	short_sigil = null
	t.ok(old_sigil.get_ref() == null, "running decal layers do not retain the sigil handle")
	fx.step(0.2)
	t.eq(fx.ground.counts().sigils, 0, "the unowned sigil still completes its fade")

	# marks: merge near, cap, unmark
	fx.clear()
	fx.mark(at.x, at.z, 2.0, "scorch", 1.0)
	fx.mark(at.x + 0.3, at.z, 2.0, "scorch", 0.8)
	t.eq(fx.stats().marks, 1, "close marks of a kind merge")
	fx.mark(at.x, at.z, 2.0, "frost", 1.0)
	t.eq(fx.stats().marks, 2, "another kind is its own mark")
	for i in 300:
		fx.mark(at.x + i * 3.0, at.z, 1.0, "char", 1.0)
	t.ok(fx.stats().marks <= 128, "marks capped (%d)" % fx.stats().marks)
	fx.unmark(at.x, at.z, 1.0)
	for i in 10:
		fx.step(0.05)
	t.ok(fx.stats().marks < 128, "unmark fades marks away")

	# sigil, ring, shape, beam, trail, bolt, lights
	var sg = fx.sigil(at, {"radius": 2.0, "dur": 0.0, "el": "moon"})
	t.ok(sg != null, "sigil handle")
	sg.pos = at + Vector3(0, 0, 1)
	fx.ring(at, {"radius": 5.0, "color": 0xffa040, "dur": 0.5})
	t.ok(fx.stats().rings > 0, "ring live")
	var wide_ink: Texture2D = fx.ground._all.back().node.texture_albedo
	var stair := at + Vector3.UP * 4.0
	fx.ring(stair, {"radius": 4.0, "width": 0.075, "on_surface": true})
	var crest = fx.ground._all.back().node
	t.ok(crest.global_position.is_equal_approx(stair), "a ripple can sit on a raised landing")
	t.ok(crest.texture_albedo != wide_ink, "fine ripples do not reuse the broad shock stamp")
	var sh = fx.shape({"kind": "dome", "pos": at, "radius": 3.0, "color": "sun", "alpha": 0.8, "life": 0.0})
	t.ok(sh != null and sh.node is Node3D, "shape handle with a node")
	sh.radius = 4.0
	sh.height = 2.0
	sh.alpha = 0.5
	sh.color = Color.RED
	sh.pos = at + Vector3.UP
	t.ok(sh.node.scale.x > 3.9, "shape radius scales its node")
	for k in ["sphere", "cone", "column", "ring", "disc"]:
		var s2 = fx.shape({"kind": k, "pos": at, "radius": 1.0, "height": 4.0, "life": 0.5, "grow": 1.5})
		t.ok(s2 != null and not s2.removed, "shape %s" % k)
	var bm = fx.beam({"from": at, "to": at + Vector3(0, 0, -20), "width": 1.2, "el": "sun"})
	bm.set_ends(at, at + Vector3(5, 0, -20))
	bm.width = 2.0
	bm.color = Color.ORANGE
	t.eq(fx.stats().beams, 1, "beam live")
	var tr = fx.trail({"color": 0xb98cff, "width": 0.3, "life": 0.25})
	for i in 10:
		tr.push(at + Vector3(i * 0.3, 0, 0))
	t.ok(fx.stats().segments >= 9, "trail pushed segments")
	tr.stop()
	tr.push(at)
	tr.remove()
	fx.bolt(at + Vector3(0, 12, 0), at, {"color": 0xb98cff, "branches": 3, "ground_radius": 3.0})
	t.ok(fx.stats().segments > 20, "bolt drew a jagged channel with branches (%d)" % fx.stats().segments)
	fx.flash(at, Color.WHITE, 4.0, 0.25, 12.0)
	# the web's flash budget (fx/lights.js budgetCandela + reach cap): 220 cd -> ~80, 35 m; decay 2; energy cd / PI
	var Lt = load("res://systems/fx/lights.gd")
	t.ok(absf(Lt.budget_cd(20.0) - 20.0) < 1e-4, "flash budget linear to 30 cd")
	t.ok(absf(Lt.budget_cd(220.0) - 79.8) < 0.1, "flash budget 220 cd -> 79.8")
	t.ok(absf(Lt.budget_cd(500.0) - 100.4) < 0.2, "flash budget 500 cd -> ~100")
	t.ok(absf(Lt.flash_reach(Lt.budget_cd(220.0), 40.0) - 34.6) < 0.1, "flash reach 6 + 3.2 sqrt(cd)")
	t.ok(absf(Lt.flash_reach(16.0, 8.0) - 8.0) < 1e-4, "flash reach never past the asked range")
	fx.lights.clear()
	fx.flash_cd(at, Color.WHITE, 220.0, 0.5, 40.0)
	var fn: OmniLight3D = fx.lights._flash[0].node
	t.ok(absf(fn.light_energy - 79.8 / PI) < 0.05, "flash_cd energy = budget / PI (%.2f)" % fn.light_energy)
	t.ok(absf(fn.omni_range - 34.6) < 0.1, "flash_cd range capped (%.1f m)" % fn.omni_range)
	t.ok(absf(fn.omni_attenuation - 2.0) < 1e-4, "flash_cd falloff decay 2 (three)")
	for i in 5:
		fx.flash_cd(at, Color.WHITE, 30.0, 0.5, 12.0)
	t.eq(fx.lights.counts(), 4, "four flashes at most; a new one takes the dimmest")
	var eye := at + Vector3.BACK * 5.0
	fx.lights.expose(eye, 0.6)
	var pile := 0.0
	for f in fx.lights._flash:
		pile += f.node.light_energy
	t.ok(pile > 6.0 and pile < 7.31, "stacked lights retain a hot centre without bleaching the floor (%.2f)" % pile)
	var initial: float = fn.light_energy
	fx.lights.expose(eye, 0.6)
	t.ok(is_equal_approx(initial, fn.light_energy), "extra mirror draw does not re-compress the previous result")
	fx.lights.expose(at + Vector3.BACK * 40.0, 0.6)
	t.ok(fn.light_energy > initial * 4.0, "far strikes remain distinct")
	fx.lights.clear()
	fx.flash(at, Color.AQUA, 0.8, 0.5, 6.0)
	fx.flash_cd(at + Vector3.RIGHT * 18.0, Color.WHITE, 500.0, 0.4, 33.0)
	fx.lights.expose(eye, 0.6)
	t.ok(is_equal_approx(fx.lights._flash[0].node.light_energy, 0.8), "a distant blast cannot dim a small local spark")
	fx.lights.update(fx.lights.now + 0.25)
	fx.lights.expose(eye, 0.6)
	t.ok(is_equal_approx(fx.lights._flash[0].node.light_energy, 0.2), "isolated glints keep their natural decay")
	fx.lights.clear()
	fx.lights.update(fx.now)
	# a fire-coloured big blast is thermal: no fireball / dome shapes (web thermalBlast); another colour keeps them
	var sh0: int = fx.stats().shapes
	var sg0: int = fx.ribbons.counts().segments
	fx.burst("explosion_big", at, {"color": Color("ff7a2a")})
	t.eq(fx.stats().shapes, sh0 + 1, "thermal explosion_big draws no fireball or dome, only its shock ring (web K.shock)")
	var shk = fx.shapes._live[fx.shapes._live.size() - 1]
	t.ok(shk.node.basis.y.normalized().is_equal_approx(Vector3.UP) and absf(shk.radius - 5.0) < 0.01, "the shock faces the blast normal, 2.4 x 2.1 scale")
	t.ok(fx.ribbons.counts().segments - sg0 >= 12, "it throws 12 ballistic impact trails (web fireVolumes impactTrails)")
	# timed, closed tongues (web flames.js burst): 3 fat tongues + 8 licking ones, gone after ~1.1 s
	var bl0: int = fx.flames_mod.bloom_count()
	t.ok(bl0 >= 11, "thermal explosion_big blooms flame tongues (%d)" % bl0)
	fx.step(0.3)
	t.ok(fx.flames_mod.bloom_count() == bl0, "bloom tongues still up at .3 s")
	var flames = fx.flames_mod
	var active = flames._bl
	var idx: int = flames.PUFF_MAX
	t.ok(active.thermal and not active.grass and active._seeds.size() == active._max,
		"blast and domestic hearths use independent flame treatments")
	# The dummy renderer keeps no MultiMesh data. Read the actual GPU tags
	# in both offscreen renderers and check slot ownership in all drivers.
	if DisplayServer.get_name() != "headless":
		t.ok(active._mm.get_instance_custom_data(idx).b < -0.5, "burst tagged for the thermal shader")
	var peak: float = flames._phase[flames._bn - 1]
	var last_life: float = flames._bd[flames._bn - 1]
	var before_swap: int = flames._bn
	flames._bd[0] = 0.02
	fx.step(0.001)
	t.eq(flames._bn, before_swap - 1, "only the expired tongue leaves the pool")
	t.ok(is_equal_approx(flames._bd[0],last_life) and is_equal_approx(flames._phase[0],peak)
		and is_equal_approx(active._seeds[idx],peak), "a swapped tongue keeps its bend and heating phase")
	t.eq(fx.flames_mod.puff_count(), 4, "a big bloom rolls 4 smoke cards off its top (web burst: timed smoke)")
	fx.step(1.0)
	t.eq(fx.flames_mod.bloom_count(), 0, "bloom tongues gone by 1.3 s")
	t.ok(fx.flames_mod.puff_count() > 0, "its smoke still rising at 1.3 s")
	fx.step(3.0)
	t.eq(fx.flames_mod.puff_count(), 0, "the bloom's smoke gone within 4.3 s (2.2-3.1 s from .32 s)")
	sh0 = fx.stats().shapes
	fx.burst("explosion_big", at, {"color": 0x8a3cff})
	t.ok(fx.stats().shapes > sh0, "a dark explosion_big keeps its fireball and dome")
	var li = fx.light(at, 0xff8a3a, 3.0, 10.0)
	li.pos = at + Vector3.UP
	li.energy = 5.0
	t.ok(fx.stats().lights >= 2, "flash + sustained light")
	var l2 = fx.light(at, 0xff8a3a, 3.0, 22.0, 2.0)
	t.eq(l2.node.omni_attenuation if l2.node else -1.0, 2.0, "a sustained light can take the web's decay 2 (fire lights)")
	l2.remove()
	# particle fade: the web's fadeOut is where the fade starts (smoke 0.35, chunks 0.8), emitters converted to it
	t.eq(Specs.SPECS.dust.fade, [0.12, 0.35], "dust keeps the web's smoke fade (fade-out from 35 % of its life)")
	t.ok(float(Specs.SPECS.e_rain.fade[1]) > 0.9, "rain keeps its drops until the last 5 % of their life")
	li.remove()
	li.remove()
	t.eq(fx.element_color("thunder"), Color("#b98cff"), "element colour table")
	t.eq(fx.element_color("kinkan"), Color("#ffd060"), "kinkan colour")
	t.eq(fx._col(0xff7a2a, Color.BLACK), Color("#ff7a2a"), "int hex colours")
	t.eq(fx._col("water", Color.BLACK), Color("#58c6ff"), "element-name colours")
	bm.remove()
	sg.remove()
	sh.remove(0.1)
	for i in 20:
		fx.step(0.05)
	st = fx.stats()
	t.eq(st.beams, 0, "beam faded and freed")
	t.eq(st.sigils, 0, "sigil folded away")
	t.eq(st.shapes, 0, "shapes ended")
	t.eq(st.rings, 0, "ring ended")

	# rune circles (web circles.js): a timed one ends by itself, a held one follows and folds away when released;
	# a cast draws its own (web magic.js): one small at the wand, or a barrel of three and a ground circle for a big cast
	var n0: int = fx.stats().circles
	t.ok(fx.circle(at + Vector3(0, 1, 0), {"normal": Vector3(1, 0, 0), "radius": 0.5, "dur": 0.4, "color": "fire"}) == true, "a timed circle")
	var ch = fx.circle(at, {"ground": true, "radius": 1.3, "handle": true, "charge": 0.0, "color": 0xb98cff})
	t.ok(ch != null and ch.alive, "a held circle handle")
	t.eq(fx.stats().circles, n0 + 2, "two circles live")
	ch.radius = 2.0
	ch.charge = 0.6
	fx.step(0.5)
	t.eq(fx.stats().circles, n0 + 1, "the timed one ended, the held one stays")
	ch.release("fade", 0.3)
	fx.step(0.35)
	t.ok(not ch.alive and fx.stats().circles == n0, "released: folded away")
	var gh: float = fx.circles._jhash(11, 1)
	t.ok(gh >= 0.0 and gh <= 1.0 and gh != fx.circles._jhash(18, 1), "the glyph hash: 0..1, differs per glyph (%.4f)" % gh)
	var cp: Vector3 = g.sys("player").pos if g.sys("player") else at
	var sp0: int = fx.stats().circles_spawned
	g.emit("spell:cast", {"caster": "player", "spell": "ice", "form": "small", "pos": cp + Vector3(0, 1.2, 0), "dir": Vector3(0, 0, 1), "team": "player"})
	t.eq(fx.stats().circles_spawned - sp0, 1, "a small cast: one circle at the wand")
	sp0 = fx.stats().circles_spawned
	g.emit("spell:cast", {"caster": "player", "spell": "fire", "form": "big", "pos": cp + Vector3(0, 1.2, 0), "dir": Vector3(0, 0, 1), "team": "player"})
	t.eq(fx.stats().circles_spawned - sp0, 4, "a big cast: a barrel of three and the circle at her feet")
	sp0 = fx.stats().circles_spawned
	g.emit("spell:cast", {"caster": "player", "spell": "charm", "form": "small", "pos": cp + Vector3(0, 1.2, 0), "dir": Vector3(0, 0, 1), "team": "player"})
	t.eq(fx.stats().circles_spawned, sp0, "a charm keeps its own look")
	for i in 40:
		fx.step(0.05)
	t.eq(fx.stats().circles, 0, "every circle ended")

	# round 15 (web magic.js): the charge's held circles grow at the wand and under her, linger .45 s, and a cast
	# flares them; the release at the wand (a shock ring, a flash), a big cast's gust and hanging sparkle
	fx.clear()
	var P = g.sys("player")
	var pp: Vector3 = P.pos if P else at
	var em = fx.emitter("charge", {"pos": pp + Vector3(0, 1.2, 0.3), "color": Color("ff7a2a")})
	fx.step(0.05)
	var nc: int = fx.stats().circles
	t.ok(nc >= 1, "a charge holds a circle at the wand (and one under her on foot): %d" % nc)
	t.ok(fx.gust_n >= 1 and fx.gust_at(pp + Vector3(0, 1.3, 0)).y > 0.0, "the charge's updraft lifts at her head")
	for i in 20:
		fx.step(0.05)
	var hv = em.circles[0] if em.circles.size() > 0 else null
	t.ok(hv != null and hv.charge > 1.0 and hv.radius > 0.85, "at full charge the wand circle is drawn on and grown (%.2f, %.2f m)" % [hv.charge if hv else -1.0, hv.radius if hv else -1.0])
	em.remove()
	fx.step(0.01)
	t.eq(fx.gust_n, 0, "the updraft ends with the charge")
	t.eq(fx.stats().circles, nc, "the charge circles linger for the cast")
	var sp1: int = fx.stats().circles_spawned
	g.emit("spell:cast", {"caster": "player", "spell": "fire", "form": "big", "pos": pp + Vector3(0, 1.2, 0.3), "dir": Vector3(0, 0, 1), "team": "player"})
	t.eq(fx.stats().circles_spawned, sp1, "the cast flares the lingering circles instead of new ones")
	t.ok(fx.gust_n == 1, "a big release: the rush of air under her")
	t.ok(fx.stats().shapes >= 2, "the wand's shock ring and the column of light (%d)" % fx.stats().shapes)
	for i in 30:
		fx.step(0.05)
	t.eq(fx.stats().circles, 0, "flared out")
	var em2 = fx.emitter("charge", {"pos": pp + Vector3(0, 1.2, 0.3)})
	fx.step(0.1)
	em2.stop()
	for i in 15:
		fx.step(0.05)
	t.eq(fx.stats().circles, 0, "no cast: the lingering circles fold away after .45 s")

	# projectile bodies (web magic.js projStart): a fireball trails flight mantles, an ice lance flies as a frost prism;
	# they follow it and fade out .06 s after it is gone
	var S = g.sys("spells")
	if S and S.get("proj"):
		var pf = S.proj.spawn({"el": "fire", "shape": "orb", "pos": at + Vector3(0, 2, 0), "vel": Vector3(0, 0, -20), "size": 0.38, "life": 3.0})
		var pi = S.proj.spawn({"el": "ice", "shape": "lance", "pos": at + Vector3(2, 2, 0), "vel": Vector3(0, 0, -40), "size": 0.55, "life": 3.0})
		fx.step(0.016)
		var nb: int = fx.stats().bodies
		t.ok(nb == (4 if fx.q < 0.6 else 9), "a fireball's mantles and a lance's prism (%d bodies)" % nb)
		t.ok(fx.bodies._node.visible and fx.bodies._mm.visible_instance_count == nb, "one MultiMesh draws them")
		S.proj.release(pf, "test")
		S.proj.release(pi, "test")
		for i in 6:
			fx.step(0.02)
		t.eq(fx.stats().bodies, 0, "bodies gone after their projectile")
	# the web's sigil is the layered circle (fx.js circleOpts): it draws on, turns and fades
	var sg2 = fx.sigil(at, {"radius": 3.0, "dur": 0.0})
	t.ok(sg2 != null and sg2.alive and fx.stats().sigils == 1, "a held sigil is a circle handle")
	sg2.remove()
	fx.step(0.35)
	fx.burst("summon", at, {})
	t.eq(fx.stats().sigils, 1, "a recipe's sigil step draws a circle")
	for i in 40:
		fx.step(0.05)
	t.eq(fx.stats().sigils, 0, "sigils folded away")
	# idle fx draws nothing: every fx mesh hidden once its effects are over (the last smoke cards of a bloom: 3 s)
	for i in 60:
		fx.step(0.05)
	var drawn := []
	for c in fx.root.get_children():
		if c is GeometryInstance3D and c.visible:
			drawn.append(c.name)
	t.eq(drawn, [], "idle fx: no visible mesh (no draw)")

	# shake drives the camera hook and decays; sky flash is safe
	var cs = g.sys("camera")
	fx.shake(0.8, 0.3)
	fx.step(0.016)
	if cs:
		t.ok(cs.shake.length() > 0.0, "shake offsets the camera (%.3f m)" % cs.shake.length())
	for i in 40:
		fx.step(0.05)
	if cs:
		t.eq(cs.shake, Vector3.ZERO, "shake decays to rest")
	fx.sky_flash(Color("#b98cff"), 0.2)
	fx.step(0.05)
	fx.clear()
	st = fx.stats()
	t.ok(st.bursts == 0 and st.emitters == 0 and st.decals == 0 and st.particle_busy == 0, "clear drops everything")
