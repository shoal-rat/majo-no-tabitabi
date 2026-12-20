extends Control
## HUD world markers (web hud.js setMarkers / projectMarkers, .hud-pin): a glass coin with the kind's rim and glow, the
## name above in the serif and the steps below, all on the soft halo; a coin on the compass ribbon for each. Quest, boss
## and `track: true` markers stay on screen (pinned to the edge with an arrow when out of view); others show within
## `range` (70 m default) and only while in view. Hidden under 2.5 m; quest pins hide in a duel. A pin that would print
## over the objective card drops just below it with its name tucked away. Layers: set_markers(list, layer) replaces
## only that layer ("main" quests, "race" rings …).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const Compass = preload("res://ui/screens/hud/compass.gd")

const KIND_ICON := {"quest": "quest", "lantern": "lantern", "npc": "npc", "shop": "shop", "boss": "eye", "save": "brush",
	"race": "flag", "chest": "chest", "great": "greatlantern"}
const KIND_COLOR := {"quest": "#ffe2a0", "lantern": "#ffc27a", "npc": "#f3e9d4", "shop": "#ffe2a0", "boss": "#ff8a6a",
	"save": "#bcd9ff", "race": "#8ee6ab", "chest": "#ffe2a0", "great": "#ffd77c"}
const RAD2DEG := 180.0 / PI

var ui
var compass
var layers := {}          # layer -> Array
var pool := {}            # id -> entry
var count := 0
# Reuse occupied bounds across frames. The compass always keeps the original bearing.
var _slots := PackedVector2Array()
var _used := 0
var _bearings := PackedFloat32Array()
var _bearing_count := 0
var _ordered := []


func setup(u, c) -> void:
	ui = u
	compass = c
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func color_of(m: Dictionary) -> Color:
	var c = m.get("color")
	if c is Color:
		return c
	if c is String and c != "":
		return Color(c)
	return Color(KIND_COLOR.get(str(m.get("kind", "")), "#f3e9d4"))


static func icon_of(m: Dictionary) -> String:
	var ic := str(m.get("icon", ""))
	if ic != "" and (U.MvArt.has_icon(ic) or ic.length() <= 2):
		return ic
	return KIND_ICON.get(str(m.get("kind", "")), "pin")


func set_markers(list: Array, layer: String = "main") -> void:
	layers[layer if layer != "" else "main"] = list if list is Array else []
	for p in pool.values():
		p.seen = false
	for ln in layers:
		var l: Array = layers[ln]
		for j in l.size():
			var m = l[j]
			if not (m is Dictionary) or not (m.get("pos") is Vector3):
				continue
			var id := str(m.id) if m.has("id") and m.id != null else ("m%d" % j if ln == "main" else "%s:%d" % [ln, j])
			var p = pool.get(id)
			if p == null:
				p = _make()
				pool[id] = p
			var gate: bool = m.get("air_gate", false)
			if gate != p.m.get("air_gate", false):
				_flight_label(p.ds, gate)
				p.dist = -1
			p.m = m
			p.seen = true
			var col := color_of(m)
			var ic := icon_of(m)
			if p.col != col or p.icn != ic:
				p.col = col
				p.dist = -1
				p.icn = ic
				Compass.style_mark(p.cm, col, ic)
				p.box.set_param("out_a_c", col)
				p.box.set_param("sh2_c", T.a(col, 0.55))
				p.ic.set_icon(ic, col)
				p.ar.queue_redraw()
			var lb := str(m.get("label", ""))
			if p.lb.text != lb:
				p.lb.text = lb
				var w := HK.text_w(p.lb)
				HK.place(p.lb, -roundf(w * 0.5), -42, 20)
	for id in pool.keys():
		var p: Dictionary = pool[id]
		if not p.seen:
			p.cm.queue_free()
			p.pin.queue_free()
			pool.erase(id)
	count = pool.size()
	_slots.resize(count)
	_bearings.resize(count)
	_ordered.clear()
	for p in pool.values():
		if p.m.get("focus", false) or p.m.get("air_gate", false):
			_ordered.push_front(p)
		elif p.m.get("track", false) or p.m.get("kind") in ["quest", "boss"]:
			_ordered.append(p)
	for p in pool.values():
		if not (p.m.get("focus", false) or p.m.get("air_gate", false) or p.m.get("track", false) or p.m.get("kind") in ["quest", "boss"]):
			_ordered.append(p)


# The height cue can be the only visible guide against bright clouds.
# A pooled chapter pin returns to its ordinary style at the next step.
static func _flight_label(label: Label, gate: bool) -> void:
	var size := 16.0 if gate else 12.5
	U.style_label(label, "display", size, Color("#fff3da"), 600, 0.02, not gate, 1.3)
	if not gate:
		label.remove_theme_stylebox_override("normal")
		return
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("142541e6")
	panel.set_corner_radius_all(6)
	panel.expand_margin_left = 9.0
	panel.expand_margin_right = 9.0
	panel.expand_margin_top = 3.0
	panel.expand_margin_bottom = 3.0
	label.add_theme_stylebox_override("normal", panel)


func _make() -> Dictionary:
	var pin := Control.new()
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin.visible = false
	add_child(pin)
	var e := {"pin": pin, "cm": compass.add_mark(T.STAR, "pin"), "col": Color(0, 0, 0, 0), "icn": "", "st": "", "dist": -1,
		"near": false, "tuck": false, "seen": true, "m": {}}
	# the edge arrow: a 10×8u triangle on a 48u ring, turned toward the target
	var ar := U.drawer(pin, Rect2(-24, -24, 48, 48), func(ci):
		var col: Color = e.col
		var pts := PackedVector2Array([Vector2(24, -3), Vector2(29, 5), Vector2(19, 5)])
		var sh := PackedVector2Array([Vector2(24, -4.5), Vector2(30.5, 6), Vector2(17.5, 6)])
		ci.draw_colored_polygon(sh, Color(0, 0, 0, 0.45))
		ci.draw_colored_polygon(pts, col))
	ar.pivot_offset = Vector2(24, 24)
	ar.visible = false
	e.ar = ar
	e.box = MvBox.make(pin, "coin", Rect2(-15, -15, 30, 30), {"out_a": Vector2(0, 1.5), "sh2_off": Vector2.ZERO, "sh2_blur": 8.0,
		"sh2_c": T.a(T.STAR, 0.55)})
	var ic := U.icon(pin, "pin", 16, T.STAR)
	ic.position = Vector2(-8, -8)
	e.ic = ic
	e.lb = U.label(pin, "", "display", 16, T.STAR, 600, 0.06, true, 1.25)
	e.ds = U.label(pin, "", "display", 12.5, Color("#fff3da"), 600, 0.02, true, 1.3)
	return e


func relabel() -> void:
	for p in pool.values():
		p.dist = -1


func _hide(p: Dictionary) -> void:
	if p.st != "off":
		p.st = "off"
		p.pin.visible = false


func _reserve_bearing(x: float) -> bool:
	for i in _bearing_count:
		if absf(x - _bearings[i]) < 22:
			return false
	_bearings[_bearing_count] = x
	_bearing_count += 1
	return true


func _occupied(x: float, y: float) -> bool:
	for i in _used:
		if absf(x - _slots[i].x) < 82 and absf(y - _slots[i].y) < 67:
			return true
	return false


## heading: camera bearing (deg); cam may be null (then pins hide; compass coins still follow `fp` when has_fp)
func update(cam: Camera3D, s: Vector2, fp: Vector3, has_fp: bool, heading: float, tr_rect: Rect2, in_duel: bool, yield_a: float, focused := false) -> void:
	var frame: int = ui.frame
	var inv := cam.global_transform.affine_inverse() if cam else Transform3D.IDENTITY
	var vs := cam.get_viewport().get_visible_rect().size if cam else s
	_used = 0
	_bearing_count = 0
	for p in _ordered:
		var m: Dictionary = p.m
		var mp: Vector3 = m.pos
		var dx := mp.x - fp.x
		var dz := mp.z - fp.z
		var gate: bool = m.get("air_gate", false)
		var dy := mp.y - fp.y if gate else 0.0
		var dist := sqrt(dx * dx + dz * dz + dy * dy)
		# compass coin
		if has_fp:
			var diff := atan2(dx, -dz) * RAD2DEG - heading
			diff = fposmod(diff + 540.0, 360.0) - 180.0
			compass.place_mark(p.cm, diff)
			p.cm.visible = _reserve_bearing(p.cm.position.x)
		else:
			p.cm.visible = false
		if cam == null:
			_hide(p)
			continue
		var kind := str(m.get("kind", ""))
		var tracked: bool = kind == "quest" or kind == "boss" or m.get("track", false) == true
		var rng := float(m.get("range", INF if tracked else 70.0))
		var focus: bool = m.get("focus", false)
		if dist > rng or (dist < 2.5 and (not focus or absf(mp.y - fp.y) < 4.0)) or (in_duel and (kind == "quest" or m.get("id") == "wind_bearing")):
			_hide(p)
			continue
		var wp := Vector3(mp.x, mp.y + float(m.get("lift", 2.4)), mp.z)
		var vv := inv * wp
		var nx := 0.0
		var ny := 0.0
		var on := false
		if vv.z < -0.2:
			var sp := cam.unproject_position(wp)
			nx = sp.x / vs.x * 2.0 - 1.0
			ny = 1.0 - sp.y / vs.y * 2.0
			on = absf(nx) < 0.9 and ny < 0.82 and ny > -0.72
		else:
			var l := sqrt(vv.x * vv.x + vv.y * vv.y)
			if l < 1e-4:
				nx = 0.0
				ny = -4.0
			else:
				nx = vv.x / l * 4.0
				ny = vv.y / l * 4.0 - 0.6
		if not on:
			if not tracked:
				_hide(p)
				continue
			var k := maxf(maxf(absf(nx) / 0.9, ny / 0.82 if ny > 0.0 else -ny / 0.72), 1e-6)
			nx /= k
			ny /= k
		var sx := roundf((nx * 0.5 + 0.5) * s.x)
		var sy := roundf((-ny * 0.5 + 0.5) * s.y)
		# A steep turn can put the hoop behind the camera, under the thumb or behind the map button.
		# Move only its cue into the clear strip under the compass. Keep the true bearing.
		var steer := 0
		if gate:
			var touch: bool = ui.touch != null or G.quality.get("web_touch", false)
			if on and touch and (sx > s.x * 0.68 or (sx < s.x * 0.24 and sy > s.y * 0.51)):
				on = false
			if on:
				sy = maxf(94.0, sy - 54.0)
			else:
				if dx * dx + dz * dz > 49.0 and (vv.z >= 0.0 or absf(nx) > 0.45):
					steer = 1 if vv.x >= 0.0 else -1
					if vv.z >= 0.0:
						nx = float(steer)
						ny = clampf(ny, -0.5, 0.5)
				sx = roundf(s.x * 0.5 + steer * 85.0)
				sy = 100.0
		# a pin over the objective card drops just below it, its name tucked away
		var tuck := tr_rect.size.x > 0.0 and sx > tr_rect.position.x - 80.0 and sy - 44.0 < tr_rect.end.y and sy > tr_rect.position.y - 40.0
		if tuck:
			sy = roundf(tr_rect.end.y + 22.0)
		# Split coincident arrows along their edge. Never move a world pin off its actual landmark.
		if not on and _occupied(sx, sy):
			var side := absf(nx) > 0.895
			for i in 6:
				var step := (1.0 if i % 2 == 0 else -1.0) * (1 + floorf(float(i) / 2.0))
				var x := sx if side else sx + step * 88
				var y := sy + step * 71 if side else sy
				if x < 54 or x > s.x - 54 or y < 62 or y > s.y - 78:
					continue
				if tr_rect.has_area() and tr_rect.grow(34).has_point(Vector2(x, y)):
					continue
				if not _occupied(x, y):
					sx = x
					sy = y
					break
		if _occupied(sx, sy):
			_hide(p)
			continue
		_slots[_used] = Vector2(sx, sy)
		_used += 1
		var st := "on" if on else "edge"
		if p.st != st:
			p.st = st
			p.pin.visible = true
			p.ar.visible = not on
		var near := on and absf(sx - s.x * 0.5) < 46.0 and absf(sy - s.y * 0.5) < 46.0
		var alpha := 0.4 if near and not gate else 1.0
		if focus:
			alpha = 0.89 + 0.11 * sin(ui.real_time * 4.0)
		if focused and on and kind != "race" and not gate:
			# Keep the compass coin and edge arrows. Fade only the world
			# pin when it crosses the centre of a fight or a charge.
			var radial := Vector2(nx * s.x / maxf(s.y, 1.0), ny).length()
			alpha *= smoothstep(0.37, 0.63, radial)
		p.pin.modulate.a = alpha
		p.pin.position = Vector2(sx, sy)
		if focus:
			p.pin.position.y += 3.0 * sin(ui.real_time * 4.0)
		# A chapter title across the object itself hides a perched insect,
		# a bottle or a small clue. The chapter stays in the tracker.
		p.lb.visible = on and not tuck and (kind != "quest" or dist > 21.0 or focus)
		p.lb.modulate.a = yield_a
		if not on:
			p.ar.rotation = atan2(nx * s.x, ny * s.y)
		if gate or (frame & 7) == 0 or p.dist < 0:
			var dn := int(roundf(dist)) if dist < 100.0 else int(roundf(dist / 10.0)) * 10
			var vertical := absf(dy) > 5.0 or (absf(dy) >= 2.5 and dx * dx + dz * dz < 49.0)
			var altitude := roundi(dy) if vertical else 0
			if p.dist != dn or p.get("altitude", 0) != altitude or p.get("steer", 0) != steer:
				p.dist = dn
				p.altitude = altitude
				if altitude != 0:
					p.ds.text = U.t("story.ep2.lesson.up" if altitude > 0 else "story.ep2.lesson.down", {"n": absi(altitude)})
				else:
					p.ds.text = U.t("client.search.meters" if focus or gate else "ui.hud.dist", {"n": dn})
				p.steer = steer
				if steer:
					p.ds.text = U.t("story.ep2.lesson.right" if steer > 0 else "story.ep2.lesson.left", {"where": p.ds.text})
				var w := HK.text_w(p.ds)
				HK.place(p.ds, -roundf(w * 0.5), 32 if gate else 18, 21.0 if gate else 16.25)
