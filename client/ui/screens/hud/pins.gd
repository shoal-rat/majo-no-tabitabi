extends Control
## HUD world markers (web hud.js setMarkers / projectMarkers, .hud-pin): a round of paper with the kind's rim and
## sign in ink (a boss: painted over in crimson, the sign left pale), the name above and the steps below, all on the soft halo; a coin on the compass strip for each. Quest, boss
## and `track: true` markers stay on screen (pinned to the edge with an arrow when out of view); others show within
## `range` (70 m default) and only while in view. Hidden under 2.5 m; quest pins hide in a duel. A pin that would print
## over the objective card drops just below it with its name tucked away. Layers: set_markers(list, layer) replaces
## only that layer ("main" quests, "race" rings …).

const T = preload("res://ui/theme/mv_tok.gd")
const U = preload("res://ui/widgets/mv_ui.gd")
const MvBox = preload("res://ui/widgets/mv_box.gd")
const HK = preload("res://ui/screens/hud/hk.gd")
const D_ = preload("res://ui/widgets/mv_draw.gd")
const Compass = preload("res://ui/screens/hud/compass.gd")

const KIND_ICON := {"quest": "quest", "lantern": "lantern", "npc": "npc", "shop": "shop", "boss": "eye", "save": "brush",
	"race": "flag", "chest": "chest", "great": "greatlantern"}
const KIND_COLOR := {"quest": "#98262f", "lantern": "#b8661f", "npc": "#64493a", "shop": "#8c5a26", "boss": "#c22f26",
	"save": "#3a63b4", "race": "#2f8257", "chest": "#8c5a26", "great": "#b07818"}
const RAD2DEG := 180.0 / PI

var ui
var compass
var layers := {}          # layer -> Array
var pool := {}            # id -> entry
var count := 0
# Reuse occupied bounds across frames. The compass always keeps the original bearing.
var _slots := PackedVector2Array()
var _used := 0
var _edges: Array[Dictionary] = []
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
		return HK.on_paper(c)
	if c is String and c != "":
		return HK.on_paper(Color(c))
	return Color(KIND_COLOR.get(str(m.get("kind", "")), "#64493a"))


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
			var foe: bool = m.get("kind") == "boss"
			if p.col != col or p.icn != ic or p.foe != foe:
				p.col = col
				p.foe = foe
				p.dist = -1
				p.icn = ic
				Compass.style_mark(p.cm, col, ic, foe)
				Compass.paint_coin(p.box, col, foe)
				p.ic.set_icon(ic, T.PARCH if foe else col)
				p.ar.queue_redraw()
			var lb := str(m.get("label", ""))
			if p.lb.text != lb:
				p.lb.text = lb
				var w := HK.text_w(p.lb)
				p.name_w = w + 2.0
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
	_edges.clear()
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
	U.style_label(label, "display", size, T.INK if gate else T.STAR, 600, 0.02, not gate, 1.3)
	if not gate:
		label.remove_theme_stylebox_override("normal")
		return
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#faf0dbf2")
	panel.set_corner_radius_all(3)
	panel.border_color = T.a(T.INK2, 0.55)
	panel.set_border_width_all(1)
	panel.shadow_color = T.a(T.INK, 0.3)
	panel.shadow_size = 3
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
	var e := {"pin": pin, "cm": compass.add_mark(T.STAR, "pin"), "col": Color(0, 0, 0, 0), "foe": false, "icn": "", "st": "", "dist": -1,
		"name_w": 0.0, "distance_w": 0.0, "near": false, "tuck": false, "seen": true, "m": {}}
	# the edge arrow: a triangle cut out of paper on a 48u ring, turned toward the target
	var ar := U.drawer(pin, Rect2(-24, -24, 48, 48), func(ci):
		var col: Color = e.col
		ci.draw_colored_polygon(PackedVector2Array([Vector2(24, -6.4), Vector2(32, 6.6), Vector2(16, 6.6)]), T.a(T.INK, 0.42))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(24, -5.4), Vector2(31, 5.8), Vector2(17, 5.8)]), Color("#fdf7e9"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(24, -2.6), Vector2(28.4, 4.2), Vector2(19.6, 4.2)]), col))
	ar.pivot_offset = Vector2(24, 24)
	ar.visible = false
	e.ar = ar
	e.box = MvBox.make(pin, "coin", Rect2(-15, -15, 30, 30), {"out_a": Vector2(0, 1.7), "sh_off": Vector2(0, 2), "sh_blur": 6.0})
	var ic := U.icon(pin, "pin", 17, T.INK2)
	ic.position = Vector2(-8.5, -8.5)
	e.ic = ic
	e.sight = U.drawer(pin, Rect2(-20,-20,40,40), func(ci):
		var c := Vector2(20,20)
		for i in 4:
			var d := Vector2.UP.rotated(i*PI*0.5)
			var side := d.orthogonal()
			var arc := PackedVector2Array([c + d*10.0 - side*5.0,c + d*15.0,c + d*10.0 + side*5.0])
			D_.stroke(ci,arc,5.6,T.a(T.INK,0.8),2.0,2.0)
			D_.stroke(ci,arc,2.9,T.STAR,3.0,3.0))
	e.sight.hide()
	e.lb = U.label(pin, "", "display", 16, T.STAR, 600, 0.06, true, 1.25)
	e.ds = U.label(pin, "", "display", 12.5, T.STAR, 600, 0.02, true, 1.3)
	for label: Label in [e.lb, e.ds]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return e


## Slide only the text inside the safe area, leaving the coin on its world position.
## Keep the natural widths so resizing a narrow window restores the entire line.
static func _keep_inside(label: Label, natural: float, x: float, screen: float, pad: float) -> void:
	var w := minf(natural, maxf(1.0, screen - 2.0 * pad))
	if label.size.x != w:
		label.size.x = w
	var left := clampf(-roundf(w * 0.5), pad - x, screen - pad - x - w)
	if label.position.x != left:
		label.position.x = left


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
	_edges.clear()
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
		var precision := bool(m.get("aim_pin",false)) and dist < 23.0 and not focus
		if dist > rng or (dist < 2.5 and not precision and (not focus or absf(mp.y - fp.y) < 4.0)) or (in_duel and (kind == "quest" or m.get("id") == "wind_bearing")):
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
				sy = maxf(94.0,sy - (81.0 if m.get("guide",false) else 54.0))
			else:
				if dx * dx + dz * dz > 49.0 and (vv.z >= 0.0 or absf(nx) > 0.45):
					steer = 1 if vv.x >= 0.0 else -1
					if vv.z >= 0.0:
						nx = float(steer)
						ny = clampf(ny, -0.5, 0.5)
				sx = roundf(s.x * 0.5 + steer * 85.0)
				sy = 100.0
		elif on and m.get("above_speaker",false) and not precision:
			# Stay clear of hats and hair at conversation distance, including
			# on a low approach. The compass still shows the true bearing.
			var head := mp+Vector3.UP*2.08
			if not cam.is_position_behind(head):
				var top := cam.unproject_position(head).y / vs.y * s.y
				sy = maxf(86.0,minf(sy,roundf(top)-49.0))
		# a pin over the objective card drops just below it, its name tucked away
		var tuck := tr_rect.size.x > 0.0 and sx > tr_rect.position.x - 80.0 and sy - 44.0 < tr_rect.end.y and sy > tr_rect.position.y - 40.0
		# A hollow sight is fixed to the true spell target. A card may
		# obscure it, but never let the card push it off the target.
		var sight := precision and on
		if sight and tuck:
			_hide(p)
			continue
		if tuck:
			sy = roundf(tr_rect.end.y + 22.0)
		# A visible landmark cannot slide. Fit ordinary off-screen bearings around
		# those fixed anchors after projection, even for an older quest layer.
		if not on and not (gate or focus):
			p.side = absf(nx) > 0.895
			_edges.append(p)
		elif _occupied(sx, sy):
			_hide(p)
			continue
		else:
			_slots[_used] = Vector2(sx, sy)
			_used += 1
		var st := "aim" if sight else ("on" if on else "edge")
		if p.st != st:
			p.st = st
			p.pin.visible = true
			p.ar.visible = not on
			p.sight.visible = sight
			p.ic.visible = not sight
			p.box.visible = not sight
			p.ds.visible = not sight
		var near := on and absf(sx - s.x * 0.5) < 46.0 and absf(sy - s.y * 0.5) < 46.0
		var alpha := 0.4 if near and not gate else 1.0
		if sight:
			alpha = 0.23 if near else 0.93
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
		p.lb.visible = on and not sight and not tuck and (kind != "quest" or dist > 21.0 or focus)
		p.lb.modulate.a = yield_a
		if p.lb.visible:
			_keep_inside(p.lb, p.name_w, sx, s.x, 12.0)
		if not on:
			p.ar.rotation = atan2(nx * s.x, ny * s.y)
		if gate or (frame & 7) == 0 or p.dist < 0:
			var dn := int(roundf(dist)) if dist < 100.0 else int(roundf(dist / 10.0)) * 10
			var vertical := absf(dy) > 5.0 or (absf(dy) >= 2.5 and dx * dx + dz * dz < 49.0)
			var altitude := roundi(dy) if vertical else 0
			# One short read for a distant change of height. Near a vertical
			# approach the only useful figure is the remaining climb.
			var along := roundi(sqrt(dx*dx+dz*dz)) if altitude and m.get("guide", false) and dx*dx+dz*dz >= 100.0 else 0
			if p.dist != dn or p.get("altitude",0) != altitude or p.get("steer",0) != steer or p.get("along",0) != along:
				p.dist = dn
				p.altitude = altitude
				p.along = along
				if altitude != 0:
					p.ds.text = U.t("story.ep2.lesson.up" if altitude > 0 else "story.ep2.lesson.down", {"n": absi(altitude)})
				else:
					p.ds.text = U.t("client.search.meters" if focus or gate else "ui.hud.dist", {"n": dn})
				if along:
					p.ds.text = U.t("story.ep1.lesson.approach",{"n":along,"height":p.ds.text})
				p.steer = steer
				if steer:
					p.ds.text = U.t("story.ep2.lesson.right" if steer > 0 else "story.ep2.lesson.left", {"where": p.ds.text})
				var w := HK.text_w(p.ds)
				p.distance_w = w + 2.0
				HK.place(p.ds, -roundf(w * 0.5), 32 if gate else 18, 21.0 if gate else 16.25)
		_keep_inside(p.ds, p.distance_w, sx, s.x, 20.0 if gate else 12.0)
	for p in _edges:
		_place_arrow(p, s, tr_rect)


func _place_arrow(p: Dictionary, s: Vector2, tr_rect: Rect2) -> void:
	var point: Vector2 = p.pin.position
	if _occupied(point.x, point.y):
		var side: bool = p.side
		for i in 6:
			var step := (1.0 if i % 2 == 0 else -1.0) * (1 + floorf(float(i) / 2.0))
			var x := point.x if side else point.x + step * 88.0
			var y := point.y + step * 71.0 if side else point.y
			# The fixed axis can be only 16 px from the edge on a small phone.
			if (side and (y < 62 or y > s.y - 78)) or (not side and (x < 54 or x > s.x - 54)):
				continue
			if tr_rect.has_area() and tr_rect.grow(34).has_point(Vector2(x, y)):
				continue
			if not _occupied(x, y):
				point = Vector2(x, y)
				p.pin.position = point
				_keep_inside(p.ds, p.distance_w, x, s.x, 12.0)
				break
		if _occupied(point.x, point.y):
			_hide(p)
			return
	_slots[_used] = point
	_used += 1
