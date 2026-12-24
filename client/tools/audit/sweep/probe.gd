extends "res://tools/trailer/shot.gd"
## r8 sweep probe: the matched web setups (tools/audit/sweep/setups.json, absolute cams from the web run; frames → .tmp/sweep/img) as stills, then quit.
## Run: tools/audit/sweep/probe.sh <prefix> [--shared] [--probe-only=a,b] [--probe-variants=pre:spec;pre:spec]
## (probe.sh gives every setup its own process; within one process each row still starts clean: _clean)
## NPC rows also write <prefix><setup>.json: the tracked face box (_face_box), which measure.py uses over the fixed rect.
## Setup fields (see web/capture_body.js): story [q, webStep, clientStep], weather 'story'|{cover,rain}, hero, npc, cast, lake,
## fly.end [x, z] (the web's end of flight: her last steps land there), wtime (s: the web frame's water clock wTime, which web/shoot.sh logs; the row holds the client's water clock there, so
## the near water compares the same moment of the waves; rows without it keep the clock running, or --water-clock=S),
## fell [x, z, deg] (client only: fell the tree nearest x, z toward deg, 0 = +z; its logs settle before the shot),
## parts [[type, x, z, yaw deg], …] (client only: craft parts dropped on the ground), wait (extra frames before the shot),
## rel (cam and look y are metres over the baked ground at their own x, z),
## her {at [x, z], yaw, sun, view, d, h, lh, outfit} (client only: she stands at x, z facing yaw (rad, 0 = +z; with sun: yaw
## from the sun's bearing, 0 = facing the sun), in that outfit, her idle from its first frame; the camera sits d m
## from her at view rad round from her facing (0 = in front, PI/2 = her left side), h m up, looking at lh m up; the row
## writes her face box like an NPC row).

var _cur := {}
var _camnode: Camera3D
var _wx = null
var _ssao0 := []
var _cast0 := {}   # casters a variant turned off (instance id -> setting), restored by the next variant
var _veil_layers0 := -1   # the weather's cloud veil (deck + light shafts) render layers before a noveil variant
var _wclock0 := -2.0   # the water's clock hold before any row's wtime (-1 = running, or --water-clock=S)
var _R = null


func _init() -> void:
	seconds = 1.0 / 60.0
	handles = 0.0
	preroll = 0.0
	hud = false
	dialogue = false
	args = {"quality": "high", "god": "1"}
	for a in OS.get_cmdline_user_args():   # a tier named on the command line wins
		if a.begins_with("--quality="):
			args.quality = a.get_slice("=", 1)


func _pose_probe(c: Camera3D, _rdt: float) -> bool:
	if _cur.is_empty():
		return false
	_camnode = c
	c.global_position = _cur.cam
	c.look_at(_cur.look, Vector3.UP)
	c.fov = _cur.fov
	return true


func _sun(R, h: float) -> void:
	var sv = G.sys("save")
	var a := (h - 6.0) / 12.0 * PI
	if sv:
		sv.state["playTime"] = 10000.0
		sv.flags()["journey_sun_offset"] = (a - 0.85) * 1440.0 / TAU - 10000.0
	# hold the sky's own clock too (sky._hold_h, the --hour capture hold): a story beat's hour (mages_beats _apply_hour)
	# writes sky.clock_offset straight, and the weather re-reads the flag only when it changes, so with the flag alone
	# the beat's hour stayed (r12: city_night shot alone drew 14.59 h). set_hour snaps the sun, as the web capture
	# waits until its sun has settled.
	if "_hold_h" in R.sky:
		R.sky._hold_h = h
	R.sky.set_hour(h)
	if _wx is String:
		return
	var w: Dictionary = _wx if _wx is Dictionary else {"cover": 0.3, "rain": 0.0}
	R.sky.set_weather({"rain": float(w.rain), "cloud": float(w.cover)})


func _tick(R, h: float, n: int) -> void:
	for i in n:
		_sun(R, h)
		await R.frames(1)


## A/B toggles: tokens joined by "+": nossao, novfog, noglow, nograde, nofog (the environment's fog only: the look
## shaders write their own FOG), noveil (the weather's cloud veil: deck + light shafts), nolod, noshadow, nocastmm,
## nocastfar=M, nocastname=P (name prefix), nogate, msaa=N, aniso=N, ssao=I, ssaop=P, ssaor=R
func _variant(R, spec: String) -> void:
	var sk = R.sky
	var q: Dictionary = G.quality
	for id in _cast0:
		var o = instance_from_id(id)
		if o:
			o.cast_shadow = _cast0[id]
	_cast0.clear()
	if _ssao0.is_empty():
		_ssao0 = [sk.env.ssao_intensity, sk.env.ssao_power, sk.env.ssao_radius]
	sk.env.ssao_intensity = _ssao0[0]
	sk.env.ssao_power = _ssao0[1]
	sk.env.ssao_radius = _ssao0[2]
	sk.env.ssao_enabled = bool(q.get("ssao", false)) and not spec.contains("nossao")
	sk.env.volumetric_fog_enabled = (bool(q.get("volumetric_fog", false)) or spec.contains("+vfog")) and not spec.contains("novfog")
	sk.env.glow_enabled = bool(q.get("bloom", true)) and not spec.contains("noglow")
	sk.env.fog_enabled = not spec.contains("nofog")
	sk.post_mat.set_shader_parameter("grade_on", 0.0 if spec.contains("nograde") else 1.0)
	var wsy = G.sys("weather")
	var vmi = wsy.get("_veil_mi") if wsy else null
	if vmi is VisualInstance3D:   # weather sets its visibility every frame, not its layers
		if _veil_layers0 < 0:
			_veil_layers0 = vmi.layers
		vmi.layers = 0 if spec.contains("noveil") else _veil_layers0
	sk.view.mesh_lod_threshold = 0.0 if spec.contains("nolod") else float(q.get("lod_threshold", 1.0))
	var W = G.sys("world")
	if W and "cast_gate" in W and W.cast_gate == spec.contains("nogate"):
		W.cast_gate = not spec.contains("nogate")   # nogate: the flora casting before round 11 (systems/world cast_gate)
	# casters off (systems/sky re-enables the sun's shadow each frame): noshadow = all, nocastmm = multimesh ones only,
	# nocastfar=M = those whose bounds centre is more than M m from the camera
	if spec.contains("noshadow") or spec.contains("nocast"):
		var far := -1.0
		var pre := ""
		for tk in spec.split("+"):
			if tk.begins_with("nocastfar="):
				far = float(tk.substr(10))
			if tk.begins_with("nocastname="):
				pre = tk.substr(11)
		var cam: Camera3D = R.get_viewport().get_camera_3d()
		var n_off := 0
		var stack0: Array = [R.get_tree().root]
		while not stack0.is_empty():
			var nd0: Node = stack0.pop_back()
			if nd0 is GeometryInstance3D:
				var gi := nd0 as GeometryInstance3D
				var hit := spec.contains("noshadow") or (spec.contains("nocastmm") and gi is MultiMeshInstance3D)
				if far > 0.0 and cam:
					hit = (gi.global_transform * gi.get_aabb().get_center()).distance_to(cam.global_position) > far
				if pre != "":
					hit = String(gi.name).begins_with(pre)
				if hit and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					_cast0[gi.get_instance_id()] = gi.cast_shadow
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					n_off += 1
			stack0.append_array(nd0.get_children())
		print("[probe] ", spec, ": ", n_off, " casters off")
	if spec.contains("castall"):
		var n_off := 0
		var stack: Array = [R.get_tree().root]
		while not stack.is_empty():
			var nd: Node = stack.pop_back()
			if nd is GeometryInstance3D and (nd as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and nd is MeshInstance3D:
				(nd as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				n_off += 1
			stack.append_array(nd.get_children())
		print("[probe] castall: turned on ", n_off, " mesh casters")
	for tok in spec.split("+"):
		if tok.begins_with("msaa="):
			sk.view.msaa_3d = int(tok.substr(5))
		if tok.begins_with("scale="):
			sk.view.scaling_3d_scale = float(tok.substr(6))
		if tok.begins_with("ssao="):
			sk.env.ssao_intensity = float(tok.substr(5))
		if tok.begins_with("ssaop="):
			sk.env.ssao_power = float(tok.substr(6))
		if tok.begins_with("ssaor="):
			sk.env.ssao_radius = float(tok.substr(6))


## Every row starts from a clean state (r12: a row's numbers depended on the rows before it): normal time, no
## elements, fx or spells left from a cast, the weather pinned again (weather.force snaps it), the variant toggles off.
func _clean(R) -> void:
	Engine.time_scale = 1.0
	for sn in ["elements", "fx"]:
		var sy = G.sys(sn)
		if sy and sy.has_method("clear"):
			sy.clear()
	_variant(R, "")


## A row's wtime (s) holds the water's clock (systems/water _wtime_hold) for the whole row; < 0: back to the clock the
## run started with (running, or --water-clock=S).
func _hold_water(t: float) -> void:
	var W = G.sys("water")
	if W == null or not ("_wtime_hold" in W):
		return
	if _wclock0 < -1.5:
		_wclock0 = float(W._wtime_hold)
	W._wtime_hold = t if t >= 0.0 else _wclock0


## The tracked face box (r10 K2: a fixed rect lands on hat or hair once the framing shifts): the eyes' midpoint (VRM
## J_Adj_L/R_FaceEye) lowered 4.5 cm to the cheeks, w = 1.0 and h = 0.5 times the eyes' projected spacing. The web side
## (web/capture_body.js faceBox) does the same with its bones and its view camera. [] when the actor has no eye joints.
func _face_box(id: String, cam: Camera3D, img: Vector2) -> Array:
	var C = G.sys("cast")
	var a = (_R.P.actor if _R else null) if id == "her" else C.actor(id) if C else null
	var sk: Skeleton3D = a.get("skeleton") if a else null
	if sk == null or cam == null:
		return []
	var eyes: Array[Vector3] = []
	for bn in ["J_Adj_L_FaceEye", "J_Adj_R_FaceEye"]:
		var b := sk.find_bone(bn)
		if b < 0:
			return []
		eyes.append(sk.global_transform * sk.get_bone_global_pose(b).origin)
	var k: Vector2 = img / cam.get_viewport().get_visible_rect().size
	var pl := cam.unproject_position(eyes[0]) * k
	var pr := cam.unproject_position(eyes[1]) * k
	var c := cam.unproject_position((eyes[0] + eyes[1]) * 0.5 - Vector3(0, 0.045, 0)) * k
	var sp := pl.distance_to(pr)
	var w := maxf(4.0, sp * 1.0)
	var h := maxf(3.0, sp * 0.5)
	return [roundi(c.x - w * 0.5), roundi(c.y - h * 0.5), roundi(w), roundi(h)]


## The eyes' height over the NPC's stand point (cast.pos_of), m: the web side logs the same (an NPC drawn taller or
## lower than the web's moves every fixed rect of its row).
func _eye_height(id: String) -> float:
	var C = G.sys("cast")
	var a = C.actor(id) if C else null
	var sk: Skeleton3D = a.get("skeleton") if a else null
	var p = C.pos_of(id) if C else null
	var b := sk.find_bone("J_Adj_L_FaceEye") if sk else -1
	if b < 0 or not (p is Vector3):
		return -1.0
	return snappedf((sk.global_transform * sk.get_bone_global_pose(b).origin).y - p.y, 0.001)


func _abs_cam(row: Dictionary) -> Dictionary:
	return {"cam": Vector3(row.cam[0], row.cam[1], row.cam[2]), "look": Vector3(row.look[0], row.look[1], row.look[2])}


func setup(R) -> void:
	var dir := ProjectSettings.globalize_path("res://.tmp/sweep/img")
	DirAccess.make_dir_recursive_absolute(dir)
	var rows = JSON.parse_string(FileAccess.get_file_as_string(str(G.params.get("probe-setups", "res://tools/audit/sweep/setups.json"))))
	var prefix := str(G.params.get("probe-prefix", "cli_"))
	_R = R
	var only := str(G.params.get("probe-only", "")).split(",", false)
	R.cam.rig = _pose_probe
	var last_story := ""
	var C = G.sys("cast")
	for row in rows:
		if only.size() > 0 and not only.has(str(row.name)):
			continue
		_cur = {}
		_clean(R)
		_hold_water(float(row.wtime) if row.has("wtime") else -1.0)
		if row.has("story"):
			var key := "%s/%s" % [row.story[0], row.story[2]]
			if key != last_story:
				var ok: bool = await R.story(str(row.story[0]), str(row.story[2]))
				print("[probe] story ", key, " ", ok)
				await _tick(R, float(row.hour), 240)   # the first hour after a jump lags (a beat's hour fade lands late)
				last_story = key
		if row.get("lake", false):
			var sv = G.sys("save")
			if sv:
				sv.flags()["majo_trial_lake"] = true
			if R.world and R.world.has_method("set_flooded"):
				R.world.set_flooded(true)
		_wx = row.get("weather", null)
		if _wx is String:
			R.weather(null)
			R.sky.set_weather({"rain": 0.0, "cloud": null})
		elif _wx is Dictionary:
			R.weather({"cover": float(_wx.cover), "rain": float(_wx.rain)})
		else:
			R.weather({"cover": 0.3, "rain": 0.0})
		var cam: Vector3
		var look: Vector3
		if row.has("npc"):
			var n: Dictionary = row.npc
			await _tick(R, float(row.hour), 20)
			var p = C.pos_of(str(n.id)) if C else null
			if p == null:
				print("[probe] ", row.name, " npc ", n.id, " absent")
				continue
			var f := float(n.face)
			var d := Vector3(sin(f), 0, cos(f))
			var s := Vector3(d.z, 0, -d.x)
			await R.place(Vector3(p.x + d.x * 5.0, 0.0, p.z + d.z * 5.0), f + PI)
			await _tick(R, float(row.hour), 90)
			var q: Vector3 = C.pos_of(str(n.id))
			cam = q + d * float(n.get("d", 1.9)) + s * float(n.get("side", 0.0)) + Vector3(0, float(n.get("h", 1.5)), 0)
			look = q + Vector3(0, float(n.get("lh", 1.35)), 0)
			var nn = C.get_npc(str(n.id))
			print("[probe] ", row.name, " npc ", n.id, " pos ", q, " yaw ", nn.cur_yaw if nn else "?")
		elif row.has("her"):
			var hr: Dictionary = row.her
			await _tick(R, float(row.hour), 20)
			var sd: Vector3 = R.sky.sun_dir
			var hy := float(hr.get("yaw", 0.0)) + (atan2(sd.x, sd.z) if hr.has("sun") else 0.0)
			if hr.has("outfit"):   # her wardrobe follows the story's flags; a row may name it (shared runs carry them)
				await R.P.set_outfit(str(hr.outfit), true)
				await _tick(R, float(row.hour), 10)
			await R.place(Vector3(float(hr.at[0]), 0.0, float(hr.at[1])), hy)
			var ha = R.P.actor
			if ha and "blink_enabled" in ha:   # the same face in every run (a blink or a fidget lands at random)
				ha.blink_enabled = false
				ha.fidgets = false
				ha.set_expression("blink", 0.0)
			if ha and "current" in ha and ha.current != "":   # and the same pose: her idle from its first frame
				ha.play(ha.current, {"restart": true, "fade": 0.0})
				await _tick(R, float(row.hour), 1)
				if ha.springs:
					ha.springs.reset()
			await _tick(R, float(row.hour), 30)
			var hq: Vector3 = R.P.pos
			var va := hy + float(hr.get("view", 0.0))
			cam = hq + Vector3(sin(va), 0, cos(va)) * float(hr.get("d", 3.0)) + Vector3(0, float(hr.get("h", 1.2)), 0)
			look = hq + Vector3(0, float(hr.get("lh", 0.9)), 0)
			print("[probe] ", row.name, " her pos ", hq, " yaw ", snappedf(hy, 0.01), " sun ", sd)
		else:
			var ac := _abs_cam(row)
			cam = ac.cam
			look = ac.look
			if row.get("rel", false):   # cam / look y = metres over the baked ground at their x, z
				cam.y += R.ground(cam.x, cam.z)
				look.y += R.ground(look.x, look.z)
			if row.has("hero"):
				R.P.teleport(Vector3(row.hero[0], row.hero[1], row.hero[2]), true)
				R.settle(R.P.pos)
				await R.frames(3)
			elif row.has("fly"):
				var f: Dictionary = row.fly
				await R.place(Vector3(f.start[0], float(f.alt) + 2.5, f.start[1]), float(f.yaw))
			elif row.has("cast"):
				await R.place(Vector3(row.cast.hero[0], 0.0, row.cast.hero[1]), float(row.cast.yaw))
				_clean(R)   # a clean ground per cast (repeat rows: no burnt cells or scorch left over)
			else:
				var dd := Vector2(look.x - cam.x, look.z - cam.z).normalized()
				var pp := Vector2(cam.x, cam.z) - dd * 7.0
				await R.place(Vector3(pp.x, 0.0, pp.y), atan2(dd.x, dd.y))
		_cur = {"cam": cam, "look": look, "fov": float(row.get("fov", 50.0))}
		var craft = G.sys("craft") if G.has_sys("craft") else null
		if craft and row.has("fell") and craft.trees:
			var f: Array = row.fell
			var tr: Dictionary = craft.trees.find(Vector3(float(f[0]), 0.0, float(f[1])), 10.0)
			var a := deg_to_rad(float(f[2]))
			print("[probe] fell ", tr.get("id", "none"), " ", (not tr.is_empty()) and craft.trees.fell(tr, Vector3(sin(a), 0.0, cos(a))))
		if craft and row.has("parts"):
			for q: Array in row.parts:
				var gy: float = R.world.height_at(float(q[1]), float(q[2])) if R.world else 0.0
				craft.spawn(str(q[0]), Vector3(float(q[1]), gy + 0.8, float(q[2])), {"yaw": deg_to_rad(float(q[3]))})
		if row.has("wait"):
			await _tick(R, float(row.hour), int(row.wait))
		R.settle(cam)
		await _tick(R, float(row.hour), 150)
		R.settle(cam)
		await _tick(R, float(row.hour), 20)
		if row.has("fly"):
			var f: Dictionary = row.fly
			var yaw := float(f.yaw)
			var fw := Vector3(sin(yaw), 0, cos(yaw))
			var sd := Vector3(fw.z, 0, -fw.x)
			R.P.yaw = yaw
			await R.mount(float(f.speed))
			var nfr := int(float(f.t) * 60.0)
			var prev: Vector3 = R.P.body.global_position
			for i in nfr:
				R.P.broom.speed = float(f.speed)
				R.P.broom.heading = yaw
				R.P.broom.course = yaw
				R.P.broom.vy = 0.0
				R.P.yaw = yaw
				R.steer(yaw, -0.2)
				R.P.body.global_position.y = float(f.alt)
				var hp: Vector3 = R.P.body.global_position
				# fly.end [x, z] (the web frame's end of flight, web/shoot.sh log): two frames before the shot she is set
				# back by two of her steps from it, so the shot frames the same patch of water as the web's
				if i == nfr - 2 and f.has("end"):
					var st := hp - prev
					R.P.body.global_position = Vector3(float(f.end[0]) - st.x * 2.0, float(f.alt), float(f.end[1]) - st.z * 2.0)
					hp = R.P.body.global_position
				prev = hp
				_cur = {"cam": hp - fw * float(f.back) + sd * float(f.side) + Vector3(0, float(f.up), 0), "look": hp + fw * 3.0 + Vector3(0, 0.5, 0), "fov": 50.0}
				_sun(R, float(row.hour))
				await R.frames(1)
			print("[probe] ", row.name, " fly pos ", R.P.body.global_position, " broom ", R.P.on_broom, " cam ", _cur.cam)
			RenderingServer.force_draw(false, 0.0)
			R.get_viewport().get_texture().get_image().save_png("%s/%s%s.png" % [dir, prefix, row.name])
		elif row.has("cast"):
			var c: Dictionary = row.cast
			var yaw := float(c.yaw)
			R.P.yaw = yaw
			var hp: Vector3 = R.P.pos
			var pt := Vector3(hp.x + sin(yaw) * float(c.ahead), 0.0, hp.z + cos(yaw) * float(c.ahead))
			pt.y = R.ground(pt.x, pt.z) + float(c.get("up", 0.3))
			var sp = G.sys("spells")
			# the web capture's aim: from her chest (1.2 m) at the point (web/capture_body.js)
			var aim := (pt - (hp + Vector3(0, 1.2, 0))).normalized()
			var co := {"caster": "player", "team": "player", "point": pt, "dir": aim}
			if c.has("drop"):   # fall straight onto the point (web/capture_body.js: the same impact on both sides)
				co.origin = pt + Vector3(0, float(c.drop), 0)
				co.dir = Vector3.DOWN
			var h = sp.cast(str(c.el), str(c.get("form", "small")), co) if sp else {}
			print("[probe] ", row.name, " cast ", c.el, " ", not h.is_empty(), " at ", pt)
			var pj = h.get("projectile") if h is Dictionary else null
			var last = null
			var t := 0.0   # game time, as the web's G.time.t: a hitstop (Engine.time_scale 0.03 for ~0.07 real s) doesn't count
			for at in c.at:
				while t < float(at) - 0.5 / 60.0:
					_sun(R, float(row.hour))
					await R.frames(1)
					t += R.get_process_delta_time()
					var pp = (pj.get("pos") if pj is Dictionary else pj.get("pos")) if pj != null else null
					if pp is Vector3:
						last = pp
				var el = G.sys("elements")
				print("[probe] ", row.name, " t ", snappedf(t, 0.01), " projectile last ", last, " fire cells ", el.fire.count if el and el.get("fire") else -1)
				RenderingServer.force_draw(false, 0.0)
				var img0: Image = R.get_viewport().get_texture().get_image()
				img0.save_png("%s/%s%s_%d.png" % [dir, prefix, row.name, int(round(float(at) * 100.0))])
		else:
			var variants := str(G.params.get("probe-variants", "")).split(";", false)
			if variants.is_empty():
				variants = PackedStringArray([":"])
			for v in variants:
				var vp := v.split(":")
				var vpre: String = vp[0] if vp[0] != "" else prefix
				_variant(R, vp[1] if vp.size() > 1 else "")
				for i in (40 if vp.size() > 1 and vp[1] != "" else 0):
					_sun(R, float(row.hour))
					await R.frames(1)
				RenderingServer.force_draw(false, 0.0)
				var img: Image = R.get_viewport().get_texture().get_image()
				img.save_png("%s/%s%s.png" % [dir, vpre, row.name])
				if row.has("npc") or row.has("her"):
					var fid := "her" if row.has("her") else str(row.npc.id)
					var box := _face_box(fid, _camnode, Vector2(img.get_size()))
					var fb := FileAccess.open("%s/%s%s.json" % [dir, vpre, row.name], FileAccess.WRITE)
					var eh := _eye_height(fid) if row.has("npc") else -1.0
					if fb:
						fb.store_string(JSON.stringify({"face": box, "eye_h": eh} if box.size() == 4 else {}))
						fb.close()
					print("[probe] ", vpre, row.name, " face box ", box, " eye height ", eh)
				var vr: RID = R.sky.view.get_viewport_rid()
				print("[probe] vstats ", vpre, row.name, " prims ", RenderingServer.viewport_get_render_info(vr, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), " shadow_prims ", RenderingServer.viewport_get_render_info(vr, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
			_variant(R, "")
		var vp_rid: RID = R.get_viewport().get_viewport_rid()
		var sv_rid: RID = R.sky.view.get_viewport_rid() if R.sky.get("view") else vp_rid
		print("[probe] stats ", row.name, " prims ", RenderingServer.viewport_get_render_info(sv_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), " draws ", RenderingServer.viewport_get_render_info(sv_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		var Wt = G.sys("water")
		print("[probe] ", prefix, row.name, " hour ", snappedf(R.sky.hour(), 0.01), " cover ", R.sky.info.get("cover"), " exposure ", R.sky.info.get("exposure"), " cam ", cam, " wtime ", snappedf(float(Wt._wtime), 0.001) if Wt and "_wtime" in Wt else -1.0)
	R.get_tree().quit()
