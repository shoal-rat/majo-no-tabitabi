extends RefCounted
## life module `ambient` (systems/life/ambient.gd): spots from data/life_city.json, instance counts per tier, the
## 420 m group test and the 2600 m mist test, warm windows off by day and on at night, the mist count.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var L = g.sys("life")
	t.ok(L != null, "life system registered")
	if L == null:
		return
	var A = L.modules.get("ambient")
	t.ok(A != null, "ambient module loaded")
	if A == null:
		return
	t.ok(A.ok, "ambient read data/life_city.json")
	var LC: Dictionary = g.data("life_city", {})
	var D: Dictionary = LC.get("dress", {})
	var M: Array = LC.get("mist", [])

	# spots, as exported from the web build
	for k in ["smoke", "lanterns", "pigeons", "cats", "glints"]:
		t.eq(A.spots[k].size(), D.get(k, []).size(), "spots " + k)
		t.ok(A.spots[k].size() > 0, "some " + k + " spots")
	t.eq(A.spots.windows.size(), int(D.get("windows_n", -1)), "windows decoded")
	t.eq(A.spots.mist.size(), M.size(), "mist puffs")
	var w0: Array = A.spots.windows[0]
	t.ok(absf(w0[1] - 33.0) < 40.0 and w0[4] > 0.3 and w0[4] < 1.5, "a window sits in the town with a sane width (%s)" % str(w0))
	var squares: Array = LC.get("plan", {}).get("squares", [])
	for p in A.spots.pigeons:
		var on_square := false
		for q in squares:
			on_square = on_square or (is_equal_approx(float(p[0]), float(q.x)) and is_equal_approx(float(p[2]), float(q.z)))
		t.ok(on_square, "pigeon fountain on a square centre (%s)" % str(p))

	# tiers: life tier → web tier
	t.eq(A.tier_of(0.3), 0, "low → T0")
	t.eq(A.tier_of(0.65), 1, "med → T1")
	t.eq(A.tier_of(1.0), 2, "high → T2")
	t.eq(A.tier_of(1.3), 2, "ultra → T2")

	# instance counts per tier (web build())
	var ns: int = D.smoke.size()
	var np: int = D.pigeons.size()
	var nb: int = D.get("books", []).size()
	var nw: int = int(D.windows_n)
	var want := {
		0: {"smoke": ceili(ns / 3.0) * 3, "lanterns": 0, "pigeons": np * 6, "cats": 0, "glints": 0, "books": 0, "windows": 0, "mist": 35, "meshes": 3},
		1: {"smoke": ns * 4, "lanterns": D.lanterns.size(), "pigeons": np * 12, "cats": D.cats.size(), "glints": D.glints.size() * 5, "books": nb, "windows": nw, "mist": 53, "meshes": 7 + (1 if nb > 0 else 0)},
		2: {"smoke": ns * 6, "lanterns": D.lanterns.size(), "pigeons": np * 18, "cats": D.cats.size(), "glints": D.glints.size() * 5, "books": nb, "windows": nw, "mist": 70, "meshes": 7 + (1 if nb > 0 else 0)},
	}
	for tier in [0, 1, 2]:
		A.build(tier)
		var st: Dictionary = A.stats()
		for k in ["smoke", "lanterns", "pigeons", "cats", "glints", "books", "windows"]:
			t.eq(int(st.counts.get(k, 0)), want[tier][k], "T%d %s instances" % [tier, k])
		t.eq(st.mist, want[tier].mist, "T%d mist puffs" % tier)
		t.eq(st.meshes, want[tier].meshes, "T%d MultiMesh draws (+ mist)" % tier)
	for k in ["pigeons", "cats", "lanterns"]:
		t.ok(int(A.tris.get(k, 0)) > 10, k + " mesh built (%d tris)" % int(A.tris.get(k, 0)))

	# near / far: the group within 420 m of (BELL.x - 2, BELL.z - 90), the mist within 2600 m of the BELL box
	var inside := Vector3(-2160.0, 40.0, -560.0)
	A.apply_view(inside, 1.0, 0.0, 0.0)
	t.ok(A.near and A._group.visible, "group shown in the town")
	t.ok(A.mist_on and A._mist.visible, "mist shown in the town")
	t.ok(A.draws() >= 6, "draws in the town at T2 by day (%d)" % A.draws())
	A.apply_view(Vector3(-2162.0 + 500.0, 60.0, -610.0), 1.0, 0.0, 0.0)
	t.ok(not A.near and not A._group.visible, "group hidden 500 m out")
	t.ok(A.mist_on, "mist still shown 500 m out")
	A.apply_view(Vector3(-2157.0 + 3000.0, 60.0, -609.0), 1.0, 0.0, 0.0)
	t.ok(not A.mist_on and not A._mist.visible, "mist hidden 3000 m out")
	t.eq(A.draws(), 0, "no draws far away")

	# warm windows follow the sky's daylight (web k = (0.72 - light) / 0.4)
	A.apply_view(inside, 1.0, 0.0, 0.0)
	t.ok(A.windows_k == 0.0 and not A._win.visible, "windows off in full daylight")
	A.apply_view(inside, 0.52, 0.0, 0.0)
	t.ok(absf(A.windows_k - 0.5) < 0.001 and A._win.visible, "windows half on at light 0.52 (%s)" % A.windows_k)
	A.apply_view(inside, 0.0, 1.0, 0.0)
	t.ok(A.windows_k == 1.0 and A._win.visible, "windows on at night")
	var sky = g.sys("sky")
	if sky:
		sky.set_hour(12.0)
		await t.frames(3)
		A.apply_view(inside, float(sky.weather.sunlight), float(sky.weather.night), 0.0)
		t.ok(not A._win.visible, "noon: windows off (sunlight %.2f)" % float(sky.weather.sunlight))
		sky.set_hour(23.0)
		await t.frames(3)
		A.apply_view(inside, float(sky.weather.sunlight), float(sky.weather.night), 0.0)
		t.ok(A._win.visible and A.windows_k > 0.9, "23:00: windows on (sunlight %.2f, k %.2f)" % [float(sky.weather.sunlight), A.windows_k])
		var a_night: float = A._mist_mat.get_shader_parameter("u_alpha")
		sky.set_hour(12.0)
		await t.frames(3)
		A.apply_view(inside, float(sky.weather.sunlight), float(sky.weather.night), 0.0)
		var a_day: float = A._mist_mat.get_shader_parameter("u_alpha")
		t.ok(a_night < a_day, "mist thinner at night (%.3f < %.3f)" % [a_night, a_day])
		A.apply_view(inside, 1.0, 0.0, 1.0)
		t.ok(float(A._mist_mat.get_shader_parameter("u_alpha")) < a_day, "mist thinner in rain")

	# the frame update runs from the real camera and sky, and the time uniform moves
	var t0: float = A.time
	A.update(0.25)
	t.ok(absf(A.time - t0 - 0.25) < 1e-4, "time uniform advances")
	t.eq(float(A._smoke_mat.get_shader_parameter("u_time")), A.time, "u_time reaches the shaders")

	# clear frees everything; the next update builds again
	A.clear()
	t.eq(A.stats().meshes, 0, "clear frees the meshes")
	A.update(0.016)
	t.ok(A.stats().meshes > 0, "update rebuilds after clear")
	A.build(A.tier_of(float(L.tier)))
	t.ok(A.stats().ok, "no errors")
