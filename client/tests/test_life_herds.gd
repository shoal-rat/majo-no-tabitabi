extends RefCounted
## Life, herds (web src/world/life/herds.js): deer + stag, foxes, rabbits, sheep at the web's countryside sites.
##   bodies     every species baked (deer / stag / fox / sheep from their rigs, the rabbit by hand) with its clips
##   caps       per tier: cap = max(4, round(cap × max(0.45, tier))), groups = max(1, round(max × tier))
##   draws      one MultiMesh draw per species under life.root; shadows only while one is within 75 m
##   streaming  herds start at free sites 55–260 m from her, past 330 m they fade out and free the site
##   bolting    from her on foot (sooner when she runs), from a low broom pass (not a high one), from a life threat;
##              the whole herd flees away from the source
##   clear      clear() fades every herd out
## The life system's own update is paused (life.enabled = false) and herds.update is driven by hand with a made-up
## player_info, so the test does not depend on the player or streaming.

const DT := 1.0 / 30.0

var t
var g
var L
var H
var W
var _saved := {}


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	L = g.sys("life")
	t.ok(L != null, "life system registered")
	if L == null:
		return
	H = L.modules.get("herds")
	t.ok(H != null, "herds module loaded")
	if H == null:
		return
	W = g.sys("world")
	var was: bool = L.enabled
	L.enabled = false
	_saved = L.player_info.duplicate()
	_bodies()
	_caps()
	_draws_and_sites()
	_stream()
	var deer: Array = H.sites.deer
	H.sites.deer = _roomy_first(deer)
	_bolt_her()
	H.sites.deer = deer
	_bolt_broom()
	_bolt_threat()
	_shadows()
	_clear()
	L.threats.clear()
	L.player_info.merge(_saved, true)
	H._spawn_t = 0.0
	L.enabled = was


func _her(x: float, z: float, fast := false, broom := false, alt := 0.0) -> void:
	var p: Dictionary = L.player_info
	p.x = x
	p.z = z
	p.y = W.height_at(x, z) + alt
	p.fast = fast
	p.broom = broom
	p.speed = 8.0 if fast else 1.5
	p.valid = true


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		H.update(DT)


func _bodies() -> void:
	for k in ["deer", "stag", "fox", "rabbit", "sheep"]:
		var K = H.kinds.get(k)
		t.ok(K != null, "%s baked" % k)
		if K == null:
			continue
		t.ok(int(K.baked.tris) > 100, "%s has a body (%d tris)" % [k, int(K.baked.tris)])
		var want := ["idle", "eat", "hop", "alert"] if k == "rabbit" else ["idle", "walk", "run", "eat"]
		for c in want:
			t.ok(K.baked.clips.has(c), "%s clip %s" % [k, c])
	t.eq(H.stats().kinds, 5, "five species")


func _caps() -> void:
	var caps := {0.3: [10, 4, 4, 18, 15], 0.65: [14, 4, 5, 26, 22], 1.0: [22, 6, 8, 40, 34], 1.3: [29, 8, 10, 52, 44]}
	var wants := {0.3: [1, 1, 2, 1], 0.65: [3, 2, 4, 2], 1.0: [4, 3, 6, 3], 1.3: [5, 4, 8, 4]}
	var names := ["deer", "stag", "fox", "rabbit", "sheep"]
	for tr in caps:
		for i in names.size():
			t.eq(H.cap_for(names[i], tr), caps[tr][i], "cap %s at tier %s" % [names[i], tr])
	for tr in wants:
		var j := 0
		for k in ["deer", "fox", "rabbit", "sheep"]:
			t.eq(H.want_for(k, tr), wants[tr][j], "groups %s at tier %s" % [k, tr])
			j += 1
	var low := 0
	var high := 0
	for k in names:
		low += H.cap_for(k, 0.3)
		high += H.cap_for(k, 1.0)
	t.ok(absf(float(low) / high - 0.45) < 0.04, "low tier ~45 %% of high (%d / %d)" % [low, high])
	for k in H.kinds:
		t.eq(H.kinds[k].cap, H.cap_for(k, L.tier), "%s pool cap follows the tier %s" % [k, L.tier])


func _draws_and_sites() -> void:
	var n := 0
	for c in L.root.get_children():
		if c is MultiMeshInstance3D and String(c.name).begins_with("herd_"):
			n += 1
	t.eq(n, 5, "one MultiMesh draw per species under life.root")
	for k in H.kinds:
		var node: MultiMeshInstance3D = H.kinds[k].pool.node
		t.eq(node.multimesh.instance_count, H.kinds[k].cap, "%s pool holds its cap" % k)
	var s: Dictionary = H.stats().sites
	t.ok(s.get("deer", 0) > 150 and s.get("fox", 0) > 60 and s.get("rabbit", 0) > 80 and s.get("sheep", 0) >= 8,
		"web sites loaded (%s)" % str(s))


## A spot with free sites of deer, fox and rabbit 55–260 m away.
func _hub() -> Vector2:
	for s in H.sites.deer:
		var p := Vector2(s.x + 120.0, s.z)
		var ok := true
		for k in ["deer", "fox", "rabbit"]:
			var c := 0
			for q in H.sites[k]:
				var d := Vector2(q.x - p.x, q.z - p.y).length()
				if d >= 70.0 and d <= 240.0 and H.fits(q):
					c += 1
			ok = ok and c >= 2
		if ok and W.height_at(p.x, p.y) > 1.0:
			return p
	return Vector2(H.sites.deer[0].x, H.sites.deer[0].z)


func _clean() -> void:
	H._spawn_t = 1e9
	if not L.player_info.valid:
		_her(0.0, 0.0)
	H.clear()
	_step(1.5)
	t.eq(H.groups.size(), 0, "herds gone after clear (setup)")


func _stream() -> void:
	_clean()
	var p := _hub()
	_her(p.x, p.y)
	H._spawn_t = 0.0
	_step(4.0)
	var st: Dictionary = H.stats()
	t.ok(st.groups >= 3, "herds started round her (%s)" % str(st.by))
	var bad := 0
	var per := {}
	for gr in H.groups:
		var d := Vector2(gr.site.x - p.x, gr.site.z - p.y).length()
		if d < 55.0 or d > 260.0:
			bad += 1
		if not gr.leaving:
			per[gr.k] = int(per.get(gr.k, 0)) + 1
		t.ok(gr.site.active, "a herd's site is marked in use")
	t.eq(bad, 0, "every herd started 55–260 m from her")
	for k in per:
		t.ok(per[k] <= H.want_for(k, L.tier), "%s herds within the tier's count (%d)" % [k, per[k]])
	var drawn := 0
	for k in st.drawn:
		drawn += int(st.drawn[k])
	t.ok(drawn > 0, "herds drawn (%s, %d draws)" % [str(st.drawn), st.draws])
	t.ok(st.draws <= 5, "at most one draw per species")
	print("  herds round her: %s" % JSON.stringify(st))
	var old: Array = H.groups.duplicate()
	var old_sites: Array = []
	for gr in old:
		old_sites.append(gr.site)
	# she moves 1.2 km: the old herds fade out (> 330 m) and new ones start round her
	var q := Vector2(p.x + 1200.0 if p.x < 0 else p.x - 1200.0, p.y)
	_her(q.x, q.y)
	_step(0.6)
	var leaving := 0
	for gr in old:
		if H.groups.has(gr) and gr.leaving:
			leaving += 1
	t.ok(leaving > 0, "far herds are leaving")
	_step(2.0)
	var still := 0
	for gr in old:
		if H.groups.has(gr) and gr.site in old_sites:
			still += 1
	t.eq(still, 0, "far herds faded out and were recycled")
	var freed := 0
	for s in old_sites:
		if s != null and not s.active:
			freed += 1
	t.eq(freed, old_sites.size(), "their sites are free again")
	for gr in H.groups:
		t.ok(Vector2(gr.x - q.x, gr.z - q.y).length() < 330.0, "every herd within 330 m of her")
	_clean()


## The nth site of a kind a herd can stand on (some of the old ones lie on cliffs or under water now).
func _fit(k: String, n: int):
	for s in H.sites[k]:
		if H.fits(s):
			if n == 0:
				return s
			n -= 1
	return H.sites[k][0]


## A herd of k at (x, z), every member on the spot, fully faded in, calm.
func _herd(k: String, x: float, z: float):
	var gr = H.spawn_at(k, x, z)
	for a in gr.agents:
		a.x = x
		a.z = z
		a.gx = x
		a.gz = z
		a.s = 1.0
		a.mode = 2   # eat
		a.t = 30.0
		a.speed = 0.0
	return gr


func _fled(gr) -> int:
	var n := 0
	for a in gr.agents:
		if a.mode == 3:
			n += 1
	return n


func _mean_dist(gr, x: float, z: float) -> float:
	var s := 0.0
	for a in gr.agents:
		s += Vector2(a.x - x, a.z - z).length()
	return s / maxf(1.0, gr.agents.size())


## These places in their order, but for one with room to run from somebody south of it, which comes first: 18 m of gentle
## ground (they go round a steep bank).
func _roomy_first(sites: Array) -> Array:
	for site in sites:
		var room := absf(W.height_at(site.x + 4.0, site.z) - W.height_at(site.x - 4.0, site.z)) < 3.0
		for i in range(-3, 12):
			for side in [-4.0, 0.0, 4.0]:
				var ahead: float = W.height_at(site.x + side, site.z - 1.5 * (i + 1))
				room = room and ahead > 0.8 and absf(ahead - W.height_at(site.x + side, site.z - 1.5 * i)) < 0.7
		if room:
			return [site] + sites.filter(func(q): return q != site)
	return sites


func _bolt_her() -> void:
	_clean()
	var site = _fit("deer", 0)
	var sx: float = site.x
	var sz: float = site.z
	_her(sx, sz + 22.0)
	var gr = _herd("deer", sx, sz)
	_step(0.5)
	t.eq(_fled(gr), 0, "deer stay calm with her walking 22 m away")
	_her(sx, sz + 22.0, true)
	_step(0.1)
	t.eq(_fled(gr), gr.agents.size(), "running 22 m away: the whole herd bolts (%d)" % gr.agents.size())
	t.ok(gr.alarm > 4.0, "alarm lasts 4.5–6.5 s")
	var d0 := _mean_dist(gr, sx, sz + 22.0)
	_step(1.5)
	var d1 := _mean_dist(gr, sx, sz + 22.0)
	t.ok(d1 > d0 + 4.0, "they run away from her (%.1f -> %.1f m)" % [d0, d1])
	var sp := 0.0
	for a in gr.agents:
		sp = maxf(sp, a.speed)
	t.ok(sp > 5.0, "at a gallop (%.1f m/s)" % sp)
	t.ok(H.alarms >= 1, "alarm counted")
	# walking right up to a calm herd also sends it off
	_clean()
	var gr2 = _herd("fox", sx, sz)
	_her(sx + 6.0, sz, false)
	_step(0.1)
	t.eq(_fled(gr2), gr2.agents.size(), "a fox bolts from her walking 6 m away")
	_clean()


func _bolt_broom() -> void:
	_clean()
	var site = _fit("deer", 1)
	var sx: float = site.x
	var sz: float = site.z
	_her(sx + 25.0, sz, true, true, 60.0)
	var gr = _herd("deer", sx, sz)
	_step(0.5)
	t.eq(_fled(gr), 0, "a broom 60 m up does not scare the deer")
	_her(sx + 25.0, sz, true, true, 10.0)
	_step(0.1)
	t.eq(_fled(gr), gr.agents.size(), "a low broom pass (10 m up, 25 m off) does")
	_clean()


func _bolt_threat() -> void:
	_clean()
	var site = _fit("rabbit", 0)
	var sx: float = site.x
	var sz: float = site.z
	_her(sx, sz + 80.0)
	var gr = _herd("sheep", sx, sz)
	L.threats.clear()
	L.add_threat(Vector3(sx + 30.0, W.height_at(sx, sz), sz), 4.0, 1.0)
	_step(0.3)
	t.eq(_fled(gr), 0, "a blast 30 m off leaves the flock grazing")
	L.threats.clear()
	L.add_threat(Vector3(sx + 4.0, W.height_at(sx, sz), sz), 4.0, 1.0)
	_step(0.1)
	t.eq(_fled(gr), gr.agents.size(), "a blast 4 m off sends the whole flock off")
	L.threats.clear()
	_step(1.5)
	var mx := 0.0
	for a in gr.agents:
		mx += a.x
	mx /= maxf(1.0, gr.agents.size())
	t.ok(mx < sx - 1.0, "away from the blast (mean x %.1f vs %.1f)" % [mx - sx, 0.0])
	_clean()


func _shadows() -> void:
	_clean()
	var site = _fit("fox", 0)
	_her(site.x + 30.0, site.z)
	_herd("fox", site.x, site.z)
	_step(0.1)
	var K = H.kinds.fox
	t.ok(K.shadow and K.pool.node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "a fox 30 m off casts a shadow")
	t.ok(H.kinds.deer.pool.node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no deer near: no deer shadow pass")
	_her(site.x + 120.0, site.z)
	_step(0.1)
	t.ok(not K.shadow and K.pool.node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "at 120 m its shadow is off")
	t.ok(K.pool.node.visible and K.pool.n > 0, "still drawn at 120 m")
	_clean()


func _clear() -> void:
	var p := _hub()
	_her(p.x, p.y)
	H._spawn_t = 0.0
	_step(2.0)
	t.ok(H.groups.size() > 0, "herds back after the bolt tests")
	H._spawn_t = 1e9
	H.clear()
	_step(1.5)
	t.eq(H.groups.size(), 0, "clear() fades every herd out")
	var active := 0
	for k in H.sites:
		for s in H.sites[k]:
			if s.active:
				active += 1
	t.eq(active, 0, "every site free")
	var vis := 0
	for k in H.kinds:
		if H.kinds[k].pool.node.visible:
			vis += 1
	t.eq(vis, 0, "no herd draw left")
	t.eq(H.spawn_at("stag", 0.0, 0.0), null, "spawn_at only takes site kinds")
	var st: Dictionary = H.stats()
	for k in ["groups", "by", "drawn", "tris", "alarms", "sites", "draws", "shadows"]:
		t.ok(st.has(k), "stats has " + k)
