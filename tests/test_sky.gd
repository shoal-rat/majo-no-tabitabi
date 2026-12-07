extends RefCounted
## sky: the cloud palette through the day (day unchanged, dusk warm, night blue-grey under / over the night zenith).


static func _lum(c: Vector3) -> float:
	return c.dot(Vector3(0.2126, 0.7152, 0.0722))


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var sky = g.sys("sky")
	var S = sky.get_script()

	t.eq(S.cloud_v(0.8), 0.0, "cloud palette: noon sun is the sunlit key")
	t.ok(absf(S.cloud_v(0.16) - 0.38) < 0.001, "cloud palette: golden hour is the early dusk key")
	t.ok(absf(S.cloud_v(0.0) - 0.72) < 0.001, "cloud palette: the sun on the horizon is the deep dusk key")
	t.eq(S.cloud_v(-0.6), 0.72, "cloud palette: below the horizon the dusk key holds (night blends by `night`)")
	var prev := -1.0
	var mono := true
	for i in 101:
		var v: float = S.cloud_v(0.5 - i * 0.01)
		mono = mono and v >= prev
		prev = v
	t.ok(mono, "cloud palette: v rises as the sun sinks")

	# by day the clouds are the web's sunlit key, exactly as before
	sky.set_hour(12.0)
	await t.frames(3)
	var lit: Vector3 = sky.sky_mat.get_shader_parameter("cloud_lit")
	var sh: Vector3 = sky.sky_mat.get_shader_parameter("cloud_sh")
	t.ok(lit.is_equal_approx(Vector3(1.25, 1.25, 1.25)), "noon: cloud_lit is the sunlit white (%s)" % lit)
	t.ok(sh.is_equal_approx(S._lin(Color8(0x8f, 0xae, 0xd1))), "noon: cloud_sh is the sunlit shade (%s)" % sh)

	# sunset: a warm cast
	sky.set_hour(18.0)
	await t.frames(3)
	lit = sky.sky_mat.get_shader_parameter("cloud_lit")
	t.ok(lit.x > lit.z * 1.15, "sunset: lit crowns are warm (%s)" % lit)

	# night: blue-grey, the shader's night dim applied; crowns over the night zenith, bellies under it
	sky.set_hour(1.0)
	for i in 10:
		await t.frames(1)
	t.ok(float(sky.weather.get("night", 0.0)) > 0.99, "1 h is deep night")
	lit = Vector3(sky.sky_mat.get_shader_parameter("cloud_lit")) * S.NIGHT_DIM
	sh = Vector3(sky.sky_mat.get_shader_parameter("cloud_sh")) * S.NIGHT_DIM
	var zen: Vector3 = sky.sky_mat.get_shader_parameter("zen_col")
	var old_lit: Vector3 = Vector3(1.25, 1.25, 1.25) * S.NIGHT_DIM
	t.ok(_lum(lit) < _lum(old_lit) * 0.25, "night: crowns are no longer daylit (%.3f vs %.3f)" % [_lum(lit), _lum(old_lit)])
	t.ok(lit.z > lit.x and lit.z < lit.x * 3.0, "night: crowns are blue-grey, not indigo (%s)" % lit)
	t.ok(_lum(lit) > _lum(zen) and _lum(sh) < _lum(zen), "night: moonlit crowns over the zenith, bellies under it (%.3f / %.3f / %.3f)" % [_lum(lit), _lum(zen), _lum(sh)])
	sky.set_hour(12.0)
	await t.frames(3)
