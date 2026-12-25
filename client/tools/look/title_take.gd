extends "res://tools/audit/sweep/probe.gd"
## The title page's stills (assets/title/*.webp, ui/theme/mv_stills.gd): the views of tools/look/title.json one after the
## other, her in the picture, no words. tools/look/title.sh runs it and packs them.
## A view: hour, weather {cover, rain}, story [quest, _, step], wtime (the water's clock), fov, cam and look [x, y, z]
##   (rel: y over the ground there), swing (degrees the lens turns to the right of that), aurora (0..1, over the Calf Water
##   by night), and
##   her {u, v, d}      where she is: on the picture (0..1 from the top left) and metres from the lens
##       ride           m/s on the broom, 0 = she stands (then on the ground under that point, or on `at` [x, z])
##       turn           degrees her heading lies to the right of the view (0 = straight into the picture)
##       bend, climb    degrees a second she turns to the right, m/s she climbs, during the last seconds before the frame
##       secs           seconds of that flight (default 2.6)
##       outfit
##   lamp [r, u, t, e]  a small cool lamp that goes with her: metres to the right, up and toward the lens from her head,
##                      and its energy (by night she is dark cloth over dark water)
##   clear [m]          no other rider that near to the lens (default 25)
##   more [n, …]        more frames, n sixtieths after the first (the same flight goes on)

var _glow := 0.0         # how strong the northern lights stand in this view
var _clear := 25.0
var _lamp: OmniLight3D
var _lamp_at := Vector3.ZERO


func _init() -> void:
	super()
	args.merge({"outfit": "elaina", "broom": "1", "season": "off"}, true)


func setup(R) -> void:
	_R = R
	var dir := str(G.params.get("take-out", ProjectSettings.globalize_path("res://.tmp/title")))
	DirAccess.make_dir_recursive_absolute(dir)
	var rows = JSON.parse_string(FileAccess.get_file_as_string(str(G.params.get("title-views", "res://tools/look/title.json"))))
	var only := str(G.params.get("only", "")).split(",", false)
	var pre := str(G.params.get("prefix", ""))
	R.cam.rig = _pose_probe
	for row: Dictionary in rows:
		if only.is_empty() or only.has(str(row.name)):
			await _still(R, row, "%s/%s%s" % [dir, pre, row.name])
	R.get_tree().quit()


func _still(R, row: Dictionary, path: String) -> void:
	var h := float(row.get("hour", 10.0))
	_cur = {}
	_clean(R)
	_hold_water(float(row.get("wtime", 11.2)))
	_glow = float(row.get("aurora", 0.0))
	_clear = float(row.get("clear", 25.0))
	if row.has("story"):
		await R.story(str(row.story[0]), str(row.story[2]))
		await _tick(R, h, 240)
	_wx = row.get("weather", {"cover": 0.3, "rain": 0.0})
	R.weather(_wx)
	var ac := _abs_cam(row)
	var cam: Vector3 = ac.cam
	var look: Vector3 = ac.look
	if row.get("rel", false):
		cam.y += R.ground(cam.x, cam.z)
		look.y += R.ground(look.x, look.z)
	look = cam + (look - cam).rotated(Vector3.UP, -deg_to_rad(float(row.get("swing", 0.0))))
	var fov := float(row.get("fov", 45.0))
	var her: Dictionary = row.her
	if R.P.on_broom:
		R.P.dismount_broom("take")
	if her.has("outfit"):
		await R.P.set_outfit(str(her.outfit), true)
	# her place on the picture → in the world
	var b := Basis.looking_at(look - cam)
	var size: Vector2 = R.get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(fov) * 0.5)
	var at: Vector3 = cam + (-b.z + b.x * (float(her.u) - 0.5) * 2.0 * half * size.x / size.y + b.y * (0.5 - float(her.v)) * 2.0 * half).normalized() * float(her.d)
	var yaw := atan2(-b.z.x, -b.z.z) - deg_to_rad(float(her.get("turn", 0.0)))
	var pace := float(her.get("ride", 0.0))
	var ha = R.P.actor
	if ha and "blink_enabled" in ha:
		ha.blink_enabled = false
		ha.fidgets = false
		ha.set_expression("blink", 0.0)
	if pace <= 0.0:
		if her.has("at"):
			at = Vector3(float(her.at[0]), 0.0, float(her.at[1]))
		at.y = R.ground(at.x, at.z)
		await R.place(at, yaw)
	else:
		await R.place(at, yaw)
	_cur = {"cam": cam, "look": look, "fov": fov}
	R.settle(cam)
	var places = G.sys("regions")
	if places:
		places.settle(R.P.pos)
	await _tick(R, h, 110)
	R.settle(cam)
	if row.has("lamp"):
		var l: Array = row.lamp
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color(0.80, 0.90, 1.0)
		_lamp.light_energy = float(l[3])
		_lamp.omni_range = 7.0
		_lamp.shadow_enabled = false
		G.world_root.add_child(_lamp)
		_lamp_at = b.x * float(l[0]) + Vector3.UP * (1.2 + float(l[1])) + b.z * float(l[2])
	var more: Array = row.get("more", [])
	var last := 0
	for m in more:
		last = maxi(last, int(m))
	if pace > 0.0:
		var n := roundi(float(her.get("secs", 2.6)) * 60.0)
		# the flight backwards from the frame: she comes to `at` with that heading
		var track: Array = []
		var p := at
		var a := yaw
		var bend := -deg_to_rad(float(her.get("bend", 0.0))) / 60.0
		var climb := float(her.get("climb", 0.0)) / 60.0
		for i in n:
			track.append([p, a])
			p -= Vector3(sin(a), 0.0, cos(a)) * pace / 60.0 + Vector3.UP * climb
			a -= bend
		track.reverse()
		p = at
		a = yaw
		for i in last:
			a += bend
			p += Vector3(sin(a), 0.0, cos(a)) * pace / 60.0 + Vector3.UP * climb
			track.append([p, a])
		R.P.teleport(track[0][0], false)
		R.P.yaw = track[0][1]
		await R.mount(pace)
		for i in track.size():
			var B = R.P.broom
			B.speed = pace
			B.heading = track[i][1]
			B.course = track[i][1]
			B.vy = climb * 60.0
			R.P.yaw = track[i][1]
			R.move(0.0, 1.0)
			R.steer(track[i][1], -0.2)
			R.P.body.global_position = track[i][0]
			_sun(R, h)
			_tidy(cam)
			if _lamp:
				_lamp.global_position = track[i][0] + _lamp_at
			await R.frames(1)
			if i == n - 1:
				_shoot(R, path)
			elif more.has(float(i - n + 1)):
				_shoot(R, "%s_%d" % [path, i - n + 1])
		R.move(0.0, 0.0)
		if _lamp:
			_lamp.queue_free()
			_lamp = null
		# her eyes are 1.2 m over her place when she rides: the lens stands level with them or higher
		print("[title] %s: she is at %s, wanted %s; on the broom %s; the lens %.2f m over her eyes" % [row.name, R.P.visual_pos, at,
			R.P.on_broom, cam.y - R.P.visual_pos.y - 1.2])
	else:
		await _tick(R, h, 60)
		_shoot(R, path)
		for i in last:
			_sun(R, h)
			await R.frames(1)
			if more.has(float(i + 1)):
				_shoot(R, "%s_%d" % [path, i + 1])


## With the hour the lights over the ice hold too (the place lets them fade on two nights of three).
func _sun(R, h: float) -> void:
	super(R, h)
	var w = G.sys("regions").place("calf_water") if _glow > 0.0 and G.sys("regions") else null
	if w:
		w._show = _glow


## Nothing between the lens and the view: no strokes of the wind columns, no other rider within `clear` metres of it.
func _tidy(cam: Vector3) -> void:
	var W = G.sys("winds")
	if W and W.signs:
		W.signs.root.visible = false
	var life = G.sys("life")
	var city = life.modules.get("city") if life else null
	if city and city.flyers:
		for f in city.flyers.flyers:
			if Vector3(f.x, f.y, f.z).distance_to(cam) < _clear:
				f.s = 0.0


func _shoot(R, path: String) -> void:
	RenderingServer.force_draw(false, 0.0)
	R.get_viewport().get_texture().get_image().save_png(path + ".png")
	print("[title] ", path.get_file())
