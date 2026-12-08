extends Node
## look/seasons — the story season on the land round a chapter's home ground (docs/systems/look.md §Seasons). The story
## kit's season (systems/story/kit/story_time.gd: T.season, event story:season, saved in state.story.kit.season) turns
## the zone round Fran's glade to winter or autumn while chapter one (quest `apprentice`) is active; spring, summer, ""
## (the world's own) and any other chapter, free travel or no quest leave the look as it is (the saved season stays).
## Nothing here adds a draw: the shaders read three globals (render/look.gdshaderinc mv_season, mv_season_rect,
## mv_season_map) and change what they already draw.
##
##   var Z = G.sys("look").seasons
##   Z.season ("" | spring | summer | autumn | winter) · Z.winter / Z.autumn (0..1 now, fading) · Z.zone() → {x, z, r, fade}
##   Z.refresh(fade = true) (the story's season, gated by the chapter) · Z.go(season, fade = true) (the look's, direct)
##   Z.snap() (finish a fade now: a cut, a jump) · Z.weight_at(x, z) → zone weight 0..1
##   Z.snow_at(x, z) → winter × zone weight (systems/weather: rain falls as snow there) · Z.stats()
## Param `-- --season=winter|autumn|off` pins the look's season whatever the story says (captures, timing).
##
## The season map (mv_season_map, 1 m texels over the zone + its fade): r = zone weight, full within `r` of the zone's
## centre and gone `fade` m further, the edge ragged by ±`ragged` m of noise; g = fallen leaves under the broadleaf
## crowns (each tree's crown radius × 1.5 + 1 m); b = the underside of a roof (parts.json room shells: no snow on the
## surfaces under it, i.e. inside the house), coded (y − mv_season.w) / 32.

## Fran's glade (chapter one): the places of the year round her cottage (data/story/ep1/places.json). Centre = their
## box's centre, r = the farthest of them + margin.
const ZONE := {"places": "res://data/story/ep1/places.json", "margin": 16.0, "fade": 45.0, "ragged": 12.0,
	"anchors": ["c_e1_porch", "c_e1_line", "c_e1_table", "c_e1_bath", "c_e1_greens", "c_e1_woodpile", "c_e1_trunk",
		"c_e1_drillFran", "c_e1_sitSpot", "c_e1_springFran", "c_e1_summerFran", "c_e1_ring", "c_e1_autumnFran", "c_e1_leanTo"]}
const TEXEL := 1.0           # m per season-map texel
const FADE_S := 3.0          # s: a season change fades in this long (a step's set_season, not a load)
const ROOF_SPAN := 32.0      # m: the roof code's range above mv_season.w
const SEASONS := {"winter": Vector2(1.0, 0.0), "autumn": Vector2(0.0, 1.0)}
const CHAPTER_QUEST := "apprentice"   # the zone's chapter: the look shows the story's season only while it is active
const REFRESH_ON := ["story:season", "quest:started", "quest:updated", "quest:completed", "quest:skipped", "story:free"]

var season := ""
var winter := 0.0
var autumn := 0.0

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _t := 1.0
var _built := false
var _zone: Dictionary = {}
var _n := 0                       # map texels per side
var _x0 := 0.0
var _z0 := 0.0
var _base := 0.0                  # roof code base (m)
var _bytes := PackedByteArray()   # the map (RGBA8), kept for weight_at / snow_at
var _tex: ImageTexture
var _build_ms := 0.0
var _trees := 0
var _roofs := 0


func _init() -> void:
	name = "seasons"


func setup() -> void:
	set_process(false)
	_push()
	RenderingServer.global_shader_parameter_set("mv_season_rect", Vector4(1e5, 1e5, 1.0, 1.0))
	for ev in REFRESH_ON:
		G.on(ev, _on_change)
	G.on("game:start", _on_start)
	if G.params.has("season"):
		go.call_deferred("", false)   # the pinned season from the first frame (captures without a journey)


## Turn the look to season s: winter and autumn fade in over FADE_S (fade) or at once; the others fade the zone back.
func go(s: String, fade := true) -> void:
	var pin := str(G.params.get("season", ""))
	if pin != "":
		s = "" if pin == "off" else pin
	season = s
	var to: Vector2 = SEASONS.get(s, Vector2.ZERO)
	if to != Vector2.ZERO:
		_build()
	if _n == 0:
		to = Vector2.ZERO
	if fade and to == _to and _t < 1.0:
		return   # already fading there
	_to = to
	if not fade or Vector2(winter, autumn) == to:
		snap()
		return
	_from = Vector2(winter, autumn)
	_t = 0.0
	set_process(true)


## Finish a fade now (a jump cut: a debug skip, a take's setup).
func snap() -> void:
	_t = 1.0
	winter = _to.x
	autumn = _to.y
	_push()
	set_process(false)


func zone() -> Dictionary:
	return _zone


## The zone weight at (x, z), 0 outside (nearest texel).
func weight_at(x: float, z: float) -> float:
	if _n == 0:
		return 0.0
	var i := int(floorf((x - _x0) / TEXEL))
	var j := int(floorf((z - _z0) / TEXEL))
	if i < 0 or j < 0 or i >= _n or j >= _n:
		return 0.0
	return _bytes[(j * _n + i) * 4] / 255.0


## Winter × the zone weight: where rain falls as snow and the ground stays dry under it.
func snow_at(x: float, z: float) -> float:
	return winter * weight_at(x, z) if winter > 0.0 else 0.0


func stats() -> Dictionary:
	return {"season": season, "winter": snappedf(winter, 0.01), "autumn": snappedf(autumn, 0.01), "map": _n,
		"trees": _trees, "roofs": _roofs, "build_ms": snappedf(_build_ms, 0.1), "zone": _zone}


func _process(dt: float) -> void:
	_t = minf(1.0, _t + dt / FADE_S)
	var u := smoothstep(0.0, 1.0, _t)
	winter = lerpf(_from.x, _to.x, u)
	autumn = lerpf(_from.y, _to.y, u)
	_push()
	if _t >= 1.0:
		set_process(false)


func _push() -> void:
	RenderingServer.global_shader_parameter_set("mv_season", Vector4(winter, autumn, 0.0, _base))


## The story's season on the land, only while the zone's chapter is active; fade = a change in play.
func refresh(fade := true) -> void:
	var Q = G.sys("quests")
	go(_story_season() if Q != null and Q.is_active(CHAPTER_QUEST) else "", fade)


## A season set, a quest step, a chapter or free travel begins: fade to what the story now wants.
func _on_change(_d) -> void:
	refresh(true)


## A journey starts or loads: the saved story season, at once.
func _on_start(_d) -> void:
	refresh(false)


func _story_season() -> String:
	var S = G.sys("story")
	var L = S.get("layer") if S else null
	var K = L.get("kit") if L else null
	var T = K.get("time") if K else null
	return str(T.season) if T else ""


# ---- the season map ------------------------------------------------------------------------------------------------

func _build() -> void:
	if _built:
		return
	_built = true
	var t0 := Time.get_ticks_usec()
	_zone = _zone_from_places()
	if _zone.is_empty():
		return
	var ext: float = float(_zone.r) + float(_zone.fade) + float(_zone.ragged) + 4.0
	_x0 = floorf(float(_zone.x) - ext)
	_z0 = floorf(float(_zone.z) - ext)
	_n = int(ceil(2.0 * ext / TEXEL)) + 1
	_bytes.resize(_n * _n * 4)
	_bytes.fill(0)
	var noise := FastNoiseLite.new()
	noise.seed = 1729
	noise.frequency = 1.0 / 26.0
	noise.fractal_octaves = 2
	var cx := float(_zone.x)
	var cz := float(_zone.z)
	var r := float(_zone.r)
	var fade := float(_zone.fade)
	var rag := float(_zone.ragged)
	for j in range(1, _n - 1):   # the border texels stay empty: outside the map is outside the zone
		var pz := _z0 + (j + 0.5) * TEXEL
		for i in range(1, _n - 1):
			var px := _x0 + (i + 0.5) * TEXEL
			var d := Vector2(px - cx, pz - cz).length() + noise.get_noise_2d(px, pz) * rag
			var o := (j * _n + i) * 4
			_bytes[o] = int(255.0 * (1.0 - smoothstep(r, r + fade, d)) + 0.5)
			_bytes[o + 3] = 255
	_splat_litter()
	_mark_roofs()
	var img := Image.create_from_data(_n, _n, false, Image.FORMAT_RGBA8, _bytes)
	_tex = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set("mv_season_map", _tex)
	RenderingServer.global_shader_parameter_set("mv_season_rect", Vector4(_x0, _z0, 1.0 / (_n * TEXEL), 1.0 / (_n * TEXEL)))
	_push()
	_build_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _zone_from_places() -> Dictionary:
	var v = _json(str(ZONE.places))
	if not (v is Dictionary):
		return {}
	var box := Rect2()
	var pts: Array[Vector2] = []
	for id in ZONE.anchors:
		var p = v.get(id)
		if p is Dictionary and p.has("x") and p.has("z"):
			var q := Vector2(float(p.x), float(p.z))
			box = Rect2(q, Vector2.ZERO) if pts.is_empty() else box.expand(q)
			pts.append(q)
	if pts.is_empty():
		return {}
	var c := box.get_center()
	var far := 0.0
	for q in pts:
		far = maxf(far, q.distance_to(c))
	return {"x": c.x, "z": c.y, "r": far + float(ZONE.margin), "fade": float(ZONE.fade), "ragged": float(ZONE.ragged)}


## Fallen leaves (g): every broadleaf tree in the map (instances.json blocks of flora trees drawn as blobs far off, and
## the instanced site trees' crowns) drops them round its crown.
func _splat_litter() -> void:
	var protos = _json("res://assets/world/protos.json")
	var inst = _json("res://assets/world/instances.json")
	if not (protos is Dictionary) or not (inst is Dictionary):
		return
	var crown_r := {}   # proto id -> crown radius (m, unscaled)
	for row in protos.get("protos", []):
		var id := str(row.get("id", ""))
		var def = row.get("def")
		if str(row.get("kind", "")) == "flora" and def is Dictionary and str(def.get("kind", "")) == "tree" \
				and str(def.get("far", "")) == "blob":
			var cr = row.get("crown", {})
			crown_r[id] = maxf(float(cr.get("rx", 2.0)), float(cr.get("rz", 2.0))) if cr is Dictionary else 2.0
		elif id.begins_with("im_siteTree_") and not id.contains("birch") and _has_card(row):
			crown_r[id] = 2.4
		elif id.begins_with("im_siteTree_") and _has_card(row):
			crown_r[id] = 1.8
	var x1 := _x0 + _n * TEXEL
	var z1 := _z0 + _n * TEXEL
	for c in inst.get("chunks", []):
		var cx0 := -2560.0 + int(c.i) * 256.0
		var cz0 := -2560.0 + int(c.j) * 256.0
		if cx0 > x1 or cx0 + 256.0 < _x0 or cz0 > z1 or cz0 + 256.0 < _z0:
			continue
		var bytes := FileAccess.get_file_as_bytes("res://assets/world/instances/" + str(c.file))
		if bytes.is_empty():
			continue
		for b in c.get("blocks", []):
			var pid := str(b.proto)
			if not crown_r.has(pid):
				continue
			var stride := int(b.stride)
			var f := bytes.slice(int(b.offset), int(b.offset) + int(b.count) * stride * 4).to_float32_array()
			for k in int(b.count):
				var o := k * stride
				var s := Vector3(f[o], f[o + 4], f[o + 8]).length()
				_litter_disc(f[o + 3], f[o + 11], float(crown_r[pid]) * s * 1.5 + 1.0)


func _has_card(row: Dictionary) -> bool:
	for p in row.get("parts", []):
		if bool(p.get("card", false)):
			return true
	return false


func _litter_disc(x: float, z: float, rr: float) -> void:
	var i0 := maxi(1, int(floorf((x - rr - _x0) / TEXEL)))
	var i1 := mini(_n - 2, int(ceilf((x + rr - _x0) / TEXEL)))
	var j0 := maxi(1, int(floorf((z - rr - _z0) / TEXEL)))
	var j1 := mini(_n - 2, int(ceilf((z + rr - _z0) / TEXEL)))
	if i0 > i1 or j0 > j1:
		return
	_trees += 1
	for j in range(j0, j1 + 1):
		var pz := _z0 + (j + 0.5) * TEXEL
		for i in range(i0, i1 + 1):
			var d := Vector2(_x0 + (i + 0.5) * TEXEL - x, pz - z).length()
			if d >= rr:
				continue
			var v := 1.0 - smoothstep(rr * 0.3, rr, d)
			var o := (j * _n + i) * 4 + 1
			var g := _bytes[o] / 255.0
			_bytes[o] = int(255.0 * (1.0 - (1.0 - g) * (1.0 - v)) + 0.5)


## Roofs (b): parts.json room shells grouped by their transform (like World._room_floors); the group's box in xz is
## under its roof, whose underside is the highest box bottom of the group (the roof shell; the walls start lower).
func _mark_roofs() -> void:
	var v = _json("res://assets/world/parts.json")
	if not (v is Dictionary):
		return
	var groups := {}
	for row in v.get("parts", []):
		if str(row.get("cat", "")) != "shell" or not (row.get("box") is Array) or not (row.get("transform") is Array):
			continue
		var t: Array = row.transform
		var id := "%.2f,%.2f" % [float(t[9]), float(t[11])]
		var b := Rect2(Vector2(float(row.box[0][0]), float(row.box[0][2])), Vector2.ZERO)
		b = b.expand(Vector2(float(row.box[1][0]), float(row.box[1][2])))
		var y := float(row.box[0][1])
		if groups.has(id):
			groups[id] = [(groups[id][0] as Rect2).merge(b), maxf(float(groups[id][1]), y)]
		else:
			groups[id] = [b, y]
	var map := Rect2(_x0, _z0, _n * TEXEL, _n * TEXEL)
	var rows: Array = []
	for id in groups:
		var b: Rect2 = groups[id][0]
		if b.size.x >= 4.0 and b.size.y >= 4.0 and map.intersects(b):
			rows.append(groups[id])
	if rows.is_empty():
		return
	var low := INF
	for g in rows:
		low = minf(low, float(g[1]))
	_base = low - ROOF_SPAN * 0.5
	for g in rows:
		var b: Rect2 = g[0]
		var code := int(clampf((float(g[1]) - _base) / ROOF_SPAN, 0.02, 1.0) * 255.0 + 0.5)
		_roofs += 1
		for j in range(maxi(1, int(floorf((b.position.y - _z0) / TEXEL))), mini(_n - 1, int(ceilf((b.end.y - _z0) / TEXEL)))):
			for i in range(maxi(1, int(floorf((b.position.x - _x0) / TEXEL))), mini(_n - 1, int(ceilf((b.end.x - _x0) / TEXEL)))):
				_bytes[(j * _n + i) * 4 + 2] = code


func _json(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))
