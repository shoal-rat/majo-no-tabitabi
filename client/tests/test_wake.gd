extends RefCounted
## systems/wake: the broom's wake memory (web world/flora/wake-field.js): a low pass lays the meadow along her track
## and fans it outward, strips the flower sprays, foams the water; the fades (laid 18-40 s, petals 70-120 s, foam
## exp(-age / 9 s)); the maps the shaders read (the bytes decode to what the memory holds), the window leaving and
## coming back, slots cleared once faded, nothing from a high pass.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var wk = g.sys("wake")
	t.ok(wk != null, "wake system registered")
	if wk == null:
		return
	var low: bool = str(g.quality.get("name", "high")) == "low"
	t.eq(wk.n, 128 if low else 256, "window texels by tier")
	wk.clear()
	wk.frozen = true
	# an hour into play (the full suite's case): a stamp must read back fresh, not as a slightly negative age
	wk._now = 3600.1   # (stored in 32 bits it rounds up: age -0.0001 s)
	var W = g.sys("world")
	# a meadow spot (the perf kit's meadow view) and the open sea (the sweep's fly_wake)
	# Compare the same physical sample, 0.5 m from the centreline. The
	# coarse grid samples z=150.75 instead of 150.5 on the first row.
	var line := 150.0 + 0.5 * (float(wk.cell) - 1.0)
	var a := Vector2(-475.0, line)
	var b := Vector2(-435.0, line)
	var mid := Vector2(-455.0, 150.0)
	t.ok(wk._is_meadow(mid.x, mid.y), "meadow at the test track (h %.1f)" % W.height_at(mid.x, mid.y))

	# A combat pulse shares the window, without creating a broom, petal
	# or sea trail. Check the same grid at both lattice sizes.
	var centre := Vector3(mid.x + 0.5, W.height_at(mid.x, mid.y), mid.y + 0.5)
	wk.gust(centre + Vector3.UP * 8.0, 2.4, 0.86)
	t.eq(wk.at(centre.x, centre.z).flat, 0.0, "an air fight leaves the meadow alone")
	wk.gust(centre, 2.4, 0.86, Vector3.RIGHT)
	var swath: Dictionary = wk.at(centre.x, centre.z)
	t.ok(swath.flat > 0.64 and swath.x > 0.2, "a charge combs the middle forward")
	t.eq(swath.strip + swath.foam, 0.0, "a charge neither plucks flowers nor foams")
	t.eq(wk.at(centre.x + 4.0, centre.z).flat, 0.0, "a short gust stays local")
	wk._now += 2.6
	t.eq(wk.at(centre.x, centre.z).flat, 0.0, "blades spring back after a fight")
	wk.clear()

	# a cruise 1 m up at 15 m/s along +x (web force ~ 0.37: half-width 2.7 m)
	wk.seed_pass(a, b, 15.0, 1.0, false)
	var c: Dictionary = wk.at(mid.x + 0.5, mid.y + 0.5)
	t.ok(c.flat > 0.4, "laid over on the track (%.2f, force %.2f, W %.2f)" % [c.flat, wk.force, wk.width])
	t.ok(c.x > 0.2 and absf(c.z) < c.x, "combed along the travel (%.2f, %.2f)" % [c.x, c.z])
	t.ok(c.strip > 0.05, "petals stripped on the track (%.2f)" % c.strip)
	var up: Dictionary = wk.at(mid.x + 0.5, mid.y + 2.6)
	var dn: Dictionary = wk.at(mid.x + 0.5, mid.y - 2.4)
	t.ok(up.z > 0.05 and dn.z < -0.05, "fanned outward at the edges (+z %.2f, -z %.2f)" % [up.z, dn.z])
	t.eq(wk.at(mid.x, mid.y + 12.0).flat, 0.0, "nothing 12 m off the track")
	var st: Dictionary = wk.stats()
	t.ok(st.inked > 0 and st.stamped > 100, "slots inked (%d), texels stamped (%d)" % [st.inked, st.stamped])
	t.eq(st.rect.z, wk.n * wk.cell, "the window is read while anything is laid")
	t.ok(_decode_ok(t, wk, mid.x + 0.5, mid.y + 0.5), "the maps decode to the memory on the track")
	await t.frames(2)
	t.ok(wk.stats().uploads > 0, "uploaded")

	# fades: the blades are up again by 40 s, the petals take 70-120 s, then the slots clear
	wk._now += 20.0
	c = wk.at(mid.x + 0.5, mid.y + 0.5)
	t.ok(c.flat > 0.0 and c.flat < 0.4, "rising again after 20 s (%.2f)" % c.flat)
	t.ok(_decode_ok(t, wk, mid.x + 0.5, mid.y + 0.5), "the maps decode to the memory after 20 s")
	wk._now += 21.0
	c = wk.at(mid.x + 0.5, mid.y + 0.5)
	t.eq(c.flat, 0.0, "upright after 41 s")
	t.ok(c.strip > 0.0, "petals still missing after 41 s (%.2f)" % c.strip)
	wk._now += 90.0
	wk._process(0.0)
	st = wk.stats()
	t.eq(st.inked, 0, "every slot cleared once faded")
	t.eq(st.rect.z, 0.0, "nothing to read: the window is off")

	# the window leaves and comes back: the tiles are encoded again
	wk.clear()
	wk.seed_pass(a, b, 22.0, 0.8, false)
	var before: Dictionary = wk.at(mid.x + 0.5, mid.y + 0.5)
	wk.gust(centre, 2.5, 0.95, Vector3.LEFT)
	t.eq(wk.at(centre.x, centre.z), before, "a second, shorter impulse preserves a long broom trace")
	wk._place(mid.x + 600.0, mid.y)
	t.eq(wk.stats().inked, 0, "the track's slots cleared when the window left")
	wk._place(mid.x, mid.y)
	t.ok(wk.stats().inked > 0 and _decode_ok(t, wk, mid.x + 0.5, mid.y + 0.5), "encoded again when it came back")
	t.ok(absf(wk.at(mid.x + 0.5, mid.y + 0.5).flat - before.flat) < 1e-4, "the memory itself unchanged")

	# a high pass (6 m) lays nothing
	wk.clear()
	var s0: int = wk.stamped
	wk.seed_pass(a, b, 20.0, 6.0, false)
	t.eq(wk.stamped, s0, "nothing stamped from 6 m up")

	# water: the trail's foam, strongest under the brush, and the print of the air round it
	wk.clear()
	var sa := Vector2(2410.0, -300.0)
	var sb := Vector2(2450.0, -300.0)
	t.ok(wk._is_water(2430.0, -300.0), "sea at the water track")
	wk.seed_pass(sa, sb, 14.0, 0.95, true)
	# the churned core wanders: the freshest texel along 12 m of the track
	var fp := Vector2(2430.5, -299.5)
	var f0 := 0.0
	for i in 12:
		for zz in [-300.5, -299.5]:
			var q: float = wk.at(2425.5 + i, zz).foam
			if q > f0:
				f0 = q
				fp = Vector2(2425.5 + i, zz)
	var f: Dictionary = wk.at(fp.x, fp.y)
	t.ok(f0 > 0.25 and f.flat > 0.1, "foam and the air's print on the track (%.2f, %.2f, force %.2f)" % [f0, f.flat, wk.force])
	var left: Dictionary = wk.at(2430.5, -302.5)
	var right: Dictionary = wk.at(2430.5, -297.5)
	t.ok(left.z < -0.05 and right.z > 0.05, "the air runs out to both sides (%.2f, %.2f)" % [left.z, right.z])
	t.ok(wk.at(2430.5, -309.5).foam == 0.0, "no foam 10 m off the track")
	t.ok(_decode_ok(t, wk, fp.x, fp.y), "the maps decode to the foam")
	wk._now += 9.0
	f = wk.at(fp.x, fp.y)
	t.ok(absf(f.foam - f0 * exp(-1.0)) < 0.01, "foam x e^-1 after 9 s (%.2f)" % f.foam)
	t.ok(_decode_ok(t, wk, fp.x, fp.y), "the maps decode to the foam after 9 s")
	wk._now += 40.0
	t.eq(wk.at(fp.x, fp.y).foam, 0.0, "foam gone after 49 s")
	wk.clear()
	wk.frozen = false
	await t.settle_crowds()


## The shader's decode (render/wake.gdshaderinc mv_wake_read, nearest on both maps) of the texel at (x, z) against the
## memory (at()): laid within 0.03, lean within 0.03, strip / foam within 0.03.
func _decode_ok(t, wk, x: float, z: float) -> bool:
	var cell: float = wk.cell
	var n: int = wk.n
	var ix := floori(x / cell)
	var iz := floori(z / cell)
	var o := (posmod(iz, n) * n + posmod(ix, n)) * 4
	var b1: PackedByteArray = wk._b1
	var b2: PackedByteArray = wk._b2
	var now := fmod(float(wk._now), 128.0)
	var la := fposmod(now - b2[o] * 0.5, 128.0)
	var ld := b2[o + 1] * 0.25
	var e := 1.0 - smoothstep(0.12 * ld, ld, la) if la < ld else 0.0
	var aa := fposmod(now - b2[o + 2] * 0.5, 128.0)
	var ad := b2[o + 3] * 0.5
	var k := (1.0 - smoothstep(0.2 * ad, ad, aa) if aa < ad else 0.0) if ad > 0.0 else (exp(-aa / 9.0) if aa <= 45.0 else 0.0)
	var m: Dictionary = wk.at(x, z)
	var got := Vector4((b1[o] - 128) / 127.0 * e, (b1[o + 1] - 128) / 127.0 * e, b1[o + 2] / 255.0 * e, b1[o + 3] / 255.0 * k)
	var want := Vector4(m.x, m.z, m.flat, maxf(m.strip, m.foam))
	var dv := (got - want).abs()
	var good := maxf(maxf(dv.x, dv.y), maxf(dv.z, dv.w)) < 0.03
	if not good:
		print("  decode at (%.1f, %.1f): maps %s memory %s" % [x, z, got, want])
	return good
