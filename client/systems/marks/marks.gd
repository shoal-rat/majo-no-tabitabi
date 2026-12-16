extends Node
## systems/marks — magic's marks on the land (docs/systems/marks.md). Ports the web's scorch layer (src/world/terrain/
## textures.js ScorchLayer, painted on 'terrain:scorch' in world/terrain.js), the grass's blast rings (world/flora/
## grass.js gBlast) and the air / frost shapes of the casts (fx/air-frost.js frostBloom, windWake).
##
## The mark map: RGBA8, 2 m texels on the web's grid (R burn, G wet, B frost, A bare earth), N x N texels in a window that
## follows the camera, addressed toroidally (texel = world texel mod N, sampled with repeat): moving the window only
## clears and repaints the texels that enter it. Marks fade linearly like the web (burn 360 s, wet 45 s, frost 75 s),
## one pass a second over the 16 x 16 tiles that hold anything. Every paint is also kept as a disc (capped), so a mark
## the window left is repainted, faded by its age, when the window comes back over it. Uploaded (one ImageTexture
## update) only on a frame where something changed. Shaders read it through render/marks.gdshaderinc:
##   mv_marks (the map) · mv_marks_rect (window x0, z0 m, size m, game time s) · mv_blast_a / mv_blast_b (8 blasts:
##   x, z, birth s, strength; age > 3 s = off)
## Grass: no blades on a burn until it fades below 0.58 (the web's ~2.5 min), wet darkens and cools, frost whitens the
## blades; blasts bend the field outward (a shock ring at 16 m/s, then a flattened disc that rises over ~3 s). Terrain:
## char, a wet / muddy sheen, white frost. A: the bare earth of magic's craters and thrown soil (web terrain/shader.js
## "craters": trDefo), read from the world's deform grid where a terrain:deformed says it changed: no fade, the terrain
## browns it and a burn only half chars it. Look only: no gameplay reads the map (elements / destruction keep their own).
##
## API: paint(x, z, r, kind = "burn", s = 1) · erase(x, z, r, kind = "burn", level = 0) (kind "all": every channel) ·
## at(x, z, kind) → 0..1 · recentre(pos) · blast(x, z, k) · frost_bloom(pos, r, h, dur) · wind_wake(pos, dir, len, r, dur)
## · stats() · clear(). Events in: terrain:scorch (burn | wet | frost paint, restore erases), terrain:deformed (a fresh spell crater
## leaves a burnt rim; every deform refreshes the bare earth), element:applied (blast bend; ice: the crystal cluster), spell:cast (wind / ice: the cast's air
## sheets / frost bloom at the wand), fx:blast (a pressure wave).

const AirFrost := preload("res://systems/marks/air_frost.gd")
const Stains := preload("res://systems/marks/stains.gd")

const CELL := 2.0                 # m per texel (web DATA_CELL)
const N := 256                    # texels per side: a 512 m window round the camera
const TILE := 16                  # fade bookkeeping tiles (web TILE)
const TN := N / TILE
const WEB_I0 := 1280              # web texel index of world x = 0 (DATA_HALF / DATA_CELL)
const RECENTRE := N / 4           # texels the camera may drift from the window centre before it moves
const FADE := [360.0, 45.0, 75.0] # s for a full mark to fade (web FADE burn, wet, frost)
const CH := {"burn": 0, "wet": 1, "frost": 2}
const DISC_CAP := 1536            # paints remembered for repainting (oldest dropped first)
const BLASTS := 8
const BLAST_LIFE := 3.0           # s (web gBend: age > 3 = off)
const DEFORM_CAP := 256           # deformed rectangles remembered for the window's bare earth

var paints := 0
var uploads := 0
var fade_passes := 0
var repaints := 0

var _bytes := PackedByteArray()
var _img: Image
var _tex: ImageTexture
var _ox := 0                      # world texel index of the window's low corner
var _oz := 0
var _placed := false
var _dirty := false
var _active := {}                 # storage tile index → true (holds non-zero texels)
var _acc := [0.0, 0.0, 0.0]
var _timer := 0.0
var _now := 0.0
var _discs := PackedFloat32Array()   # x, z, r, channel, strength, birth (stride 6)
var _blast := []                  # Vector4 x, z, birth, k
var _blast_i := 0
var _blast_live := false
var _rect_sent := Vector4.INF
var _deforms := PackedFloat32Array()   # x0, z0, x1, z1 (m) of the ground magic reshaped (stride 4)
var _earth_n := 0                 # texels with bare earth in the window
var air                           # AirFrost (the frost bloom / wind wake shapes)
var stains                        # Stains (the fx kit's eroding ground marks)


func _init() -> void:
	name = "marks"


func setup() -> void:
	_bytes.resize(N * N * 4)
	_bytes.fill(0)
	_img = Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, _bytes)
	_tex = ImageTexture.create_from_image(_img)
	RenderingServer.global_shader_parameter_set("mv_marks", _tex)
	for i in BLASTS:
		_blast.append(Vector4.ZERO)
	_send_blasts()
	_send_rect()
	air = AirFrost.new()
	air.setup(G.world_root if G.world_root else self)
	stains = Stains.new()
	stains.setup(G.world_root if G.world_root else self)
	G.on("terrain:scorch", _on_scorch)
	G.on("terrain:deformed", _on_deformed)
	G.on("element:applied", _on_applied)
	G.on("spell:cast", _on_cast)
	G.on("fx:blast", _on_fx_blast)


func _exit_tree() -> void:
	G.off("terrain:scorch", _on_scorch)
	G.off("terrain:deformed", _on_deformed)
	G.off("element:applied", _on_applied)
	G.off("spell:cast", _on_cast)
	G.off("fx:blast", _on_fx_blast)
	if air:
		air.clear()
	if stains:
		stains.clear()


func _process(dt: float) -> void:
	if _bytes.is_empty():
		return
	_now += maxf(dt, 0.0)
	_follow()
	if not _active.is_empty():
		_timer += dt
		if _timer >= 1.0:
			_fade(_timer)
			_timer = 0.0
	if _dirty:
		_dirty = false
		_img.set_data(N, N, false, Image.FORMAT_RGBA8, _bytes)
		_tex.update(_img)
		uploads += 1
	if _blast_live:
		_blast_live = false
		for b in _blast:
			if b.w > 0.0 and _now - b.z <= BLAST_LIFE:
				_blast_live = true
		if not _blast_live:
			for i in BLASTS:
				_blast[i] = Vector4.ZERO
			_send_blasts()
	_send_rect()
	if air:
		air.update(_now)
	if stains:
		stains.update(_now)


# ---- the window ---------------------------------------------------------------------------------------------------

func _focus() -> Vector3:
	var c: Camera3D = G.camera if G.camera and is_instance_valid(G.camera) else get_viewport().get_camera_3d()
	if c:
		return c.global_position
	var P = G.sys("player")
	if P and P.get("pos") is Vector3:
		return P.pos
	return Vector3.ZERO


## Keep the window round the camera: texels that enter it are cleared and the remembered paints redrawn into them.
func _follow() -> void:
	recentre(_focus(), false)


## Move the window over `f` (force: even when it is still near the centre).
func recentre(f: Vector3, force := true) -> void:
	var ci := floori(f.x / CELL)
	var cj := floori(f.z / CELL)
	if _placed and not force and absi(ci - (_ox + N / 2)) <= RECENTRE and absi(cj - (_oz + N / 2)) <= RECENTRE:
		return
	var nx := ci - N / 2
	var nz := cj - N / 2
	if not _placed or absi(nx - _ox) >= N or absi(nz - _oz) >= N:
		_ox = nx
		_oz = nz
		_placed = true
		_bytes.fill(0)
		_active.clear()
		_earth_n = 0
		_repaint([nx, nz, nx + N - 1, nz + N - 1])
		_earth_from_deforms([nx, nz, nx + N - 1, nz + N - 1])
	else:
		var strips := []
		if nx > _ox:
			strips.append([maxi(_ox + N, nx), nz, nx + N - 1, nz + N - 1])
		elif nx < _ox:
			strips.append([nx, nz, mini(_ox - 1, nx + N - 1), nz + N - 1])
		if nz > _oz:
			strips.append([nx, maxi(_oz + N, nz), nx + N - 1, nz + N - 1])
		elif nz < _oz:
			strips.append([nx, nz, nx + N - 1, mini(_oz - 1, nz + N - 1)])
		_ox = nx
		_oz = nz
		for s in strips:
			_clear_rect(s)
		for s in strips:
			_repaint(s)
			_earth_from_deforms(s)
	_dirty = true


func _clear_rect(r: Array) -> void:
	for gj in range(r[1], r[3] + 1):
		var row := posmod(gj, N) * N
		for gi in range(r[0], r[2] + 1):
			var o := (row + posmod(gi, N)) * 4
			_bytes[o] = 0
			_bytes[o + 1] = 0
			_bytes[o + 2] = 0
			if _bytes[o + 3]:
				_bytes[o + 3] = 0
				_earth_n -= 1


func _repaint(clip: Array) -> void:
	var cx0: float = clip[0] * CELL
	var cz0: float = clip[1] * CELL
	var cx1: float = (clip[2] + 1) * CELL
	var cz1: float = (clip[3] + 1) * CELL
	for k in range(0, _discs.size(), 6):
		var x := _discs[k]
		var z := _discs[k + 1]
		var r := _discs[k + 2]
		var rr := r * 1.25 + CELL
		if x + rr < cx0 or x - rr > cx1 or z + rr < cz0 or z - rr > cz1:
			continue
		var ch := int(_discs[k + 3])
		var s: float = _discs[k + 4] - (_now - _discs[k + 5]) / FADE[ch]
		if s > 0.004:
			_paint(x, z, r, ch, s, clip, false)
			repaints += 1


# ---- painting -----------------------------------------------------------------------------------------------------

## Paint a soft round mark (web ScorchLayer.paint): kind burn | wet | frost, strength 0..1. Ragged edge: each texel's
## reach wobbles by its hash; full inside 0.75 r, gone at 1.25 r. Water washes frost away, frost takes the wet sheen.
func paint(x: float, z: float, r: float, kind := "burn", s := 1.0) -> void:
	var ch: int = CH.get(kind, -1)
	if ch < 0 or not (r > 0.0) or not (is_finite(x) and is_finite(z)) or not (s > 0.0):
		return
	s = minf(s, 1.0)
	if _discs.size() >= DISC_CAP * 6:
		_drop_discs()
	_discs.append_array(PackedFloat32Array([x, z, r, ch, s, _now]))
	if not _placed:
		_follow()
	if _paint(x, z, r, ch, s, [], true):
		paints += 1


func _paint(x: float, z: float, r: float, ch: int, s: float, clip: Array, mix_ch: bool) -> bool:
	var rr := r * 1.25 + CELL
	var i0 := maxi(_ox, floori((x - rr) / CELL))
	var i1 := mini(_ox + N - 1, ceili((x + rr) / CELL))
	var j0 := maxi(_oz, floori((z - rr) / CELL))
	var j1 := mini(_oz + N - 1, ceili((z + rr) / CELL))
	if not clip.is_empty():
		i0 = maxi(i0, clip[0])
		j0 = maxi(j0, clip[1])
		i1 = mini(i1, clip[2])
		j1 = mini(j1, clip[3])
	if i0 > i1 or j0 > j1:
		return false
	var any := false
	for gj in range(j0, j1 + 1):
		var tz := (gj + 0.5) * CELL - z
		var row := posmod(gj, N) * N
		for gi in range(i0, i1 + 1):
			var tx := (gi + 0.5) * CELL - x
			var wob := 0.82 + 0.36 * _hash(gi + WEB_I0, gj + WEB_I0, 3)
			var dd := sqrt(tx * tx + tz * tz) / (r * wob)
			if dd >= 1.25:
				continue
			var k := 1.0 if dd < 0.75 else 1.0 - (dd - 0.75) / 0.5
			var v := roundi(255.0 * s * k)
			var base := (row + posmod(gi, N)) * 4
			if v > _bytes[base + ch]:
				_bytes[base + ch] = v
				any = true
				if mix_ch:
					if ch == 1 and _bytes[base + 2] > 0:
						_bytes[base + 2] = maxi(0, _bytes[base + 2] - v)
					elif ch == 2 and _bytes[base + 1] > 0:
						_bytes[base + 1] = maxi(0, _bytes[base + 1] - (v >> 1))
	if not any:
		return false
	for tj in range(floori(float(j0) / TILE), floori(float(j1) / TILE) + 1):
		for ti in range(floori(float(i0) / TILE), floori(float(i1) / TILE) + 1):
			_active[posmod(tj, TN) * TN + posmod(ti, TN)] = true
	_dirty = true
	return true


## Pull marks of `kind` (or "all") within r of (x, z) down to at most `level` (web ScorchLayer.erase: restoration).
func erase(x: float, z: float, r: float, kind := "burn", level := 0.0) -> void:
	if not (r > 0.0) or not (is_finite(x) and is_finite(z)):
		return
	var chs: Array = [0, 1, 2] if kind == "all" else [CH.get(kind, -1)]
	if chs[0] < 0:
		return
	var cap := roundi(255.0 * clampf(level, 0.0, 1.0))
	var rr := r * 1.25 + CELL
	var any := false
	for gj in range(maxi(_oz, floori((z - rr) / CELL)), mini(_oz + N - 1, ceili((z + rr) / CELL)) + 1):
		var row := posmod(gj, N) * N
		for gi in range(maxi(_ox, floori((x - rr) / CELL)), mini(_ox + N - 1, ceili((x + rr) / CELL)) + 1):
			var tx := (gi + 0.5) * CELL - x
			var tz := (gj + 0.5) * CELL - z
			if tx * tx + tz * tz > rr * rr:
				continue
			var base := (row + posmod(gi, N)) * 4
			for c in chs:
				if _bytes[base + c] > cap:
					_bytes[base + c] = cap
					any = true
	# remembered paints inside the circle keep at most that strength
	for k in range(0, _discs.size(), 6):
		var ch := int(_discs[k + 3])
		if not chs.has(ch) or Vector2(_discs[k] - x, _discs[k + 1] - z).length() > rr:
			continue
		var left: float = _discs[k + 4] - (_now - _discs[k + 5]) / FADE[ch]
		if left > level:
			_discs[k + 4] -= left - level
	if any:
		_dirty = true


## Mark strength 0..1 at (x, z) for kind (tests; 0 outside the window). Kind "earth": the bare-earth code (A).
func at(x: float, z: float, kind := "burn") -> float:
	var ch: int = 3 if kind == "earth" else CH.get(kind, -1)
	var gi := floori(x / CELL)
	var gj := floori(z / CELL)
	if ch < 0 or _bytes.is_empty() or gi < _ox or gj < _oz or gi >= _ox + N or gj >= _oz + N:
		return 0.0
	return _bytes[(posmod(gj, N) * N + posmod(gi, N)) * 4 + ch] / 255.0


## Fade every live tile by the time passed (web ScorchLayer.tick, once a second).
func _fade(step: float) -> void:
	var dec := [0, 0, 0]
	for c in 3:
		_acc[c] += 255.0 / FADE[c] * step
		dec[c] = int(floor(_acc[c]))
		_acc[c] -= dec[c]
	if dec[0] == 0 and dec[1] == 0 and dec[2] == 0:
		return
	var d0: int = dec[0]
	var d1: int = dec[1]
	var d2: int = dec[2]
	for t in _active.keys():
		var ti: int = t % TN
		var tj: int = t / TN
		var live := false
		for j in range(tj * TILE, tj * TILE + TILE):
			var o := (j * N + ti * TILE) * 4
			for i in TILE:
				var v0 := _bytes[o]
				var v1 := _bytes[o + 1]
				var v2 := _bytes[o + 2]
				if v0 or v1 or v2:
					v0 = v0 - d0 if v0 > d0 else 0
					v1 = v1 - d1 if v1 > d1 else 0
					v2 = v2 - d2 if v2 > d2 else 0
					_bytes[o] = v0
					_bytes[o + 1] = v1
					_bytes[o + 2] = v2
					if v0 or v1 or v2:
						live = true
				o += 4
		if not live:
			_active.erase(t)
	_dirty = true
	fade_passes += 1
	if _discs.size() > 0 and fade_passes % 8 == 0:
		_drop_discs()


## Forget faded paints; past the cap, the oldest too.
func _drop_discs() -> void:
	var keep := PackedFloat32Array()
	var n := _discs.size() / 6
	var skip := maxi(0, n - DISC_CAP * 3 / 4) if n >= DISC_CAP else 0
	for k in range(0, _discs.size(), 6):
		if k / 6 < skip:
			continue
		var ch := int(_discs[k + 3])
		if _discs[k + 4] - (_now - _discs[k + 5]) / FADE[ch] > 0.004:
			keep.append_array(_discs.slice(k, k + 6))
	_discs = keep


## web textures.js hashI(x, y, s): 0..1
static func _hash(x: int, y: int, s: int) -> float:
	var h := (x * 374761393 + y * 668265263 + s * 2147483647) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float(h ^ (h >> 16)) / 4294967296.0


# ---- bare earth (A) ------------------------------------------------------------------------------------------------

## Remember a reshaped rectangle (m) and draw its bare earth into the window.
func _note_deform(x0: float, z0: float, x1: float, z1: float) -> void:
	for k in range(0, _deforms.size(), 4):   # one already covering it
		if _deforms[k] <= x0 and _deforms[k + 1] <= z0 and _deforms[k + 2] >= x1 and _deforms[k + 3] >= z1:
			_earth_rect(x0, z0, x1, z1)
			return
	if _deforms.size() >= DEFORM_CAP * 4:   # full: fold the oldest two into one
		_deforms[4] = minf(_deforms[0], _deforms[4])
		_deforms[5] = minf(_deforms[1], _deforms[5])
		_deforms[6] = maxf(_deforms[2], _deforms[6])
		_deforms[7] = maxf(_deforms[3], _deforms[7])
		_deforms = _deforms.slice(4)
	_deforms.append_array(PackedFloat32Array([x0, z0, x1, z1]))
	_earth_rect(x0, z0, x1, z1)


## The window texels in `clip` (texel rectangle) that remembered deforms touch: their bare earth again.
func _earth_from_deforms(clip: Array) -> void:
	var cx0: float = clip[0] * CELL
	var cz0: float = clip[1] * CELL
	var cx1: float = (clip[2] + 1) * CELL
	var cz1: float = (clip[3] + 1) * CELL
	for k in range(0, _deforms.size(), 4):
		var x0 := maxf(_deforms[k], cx0)
		var z0 := maxf(_deforms[k + 1], cz0)
		var x1 := minf(_deforms[k + 2], cx1 - 0.01)
		var z1 := minf(_deforms[k + 3], cz1 - 0.01)
		if x0 <= x1 and z0 <= z1:
			_earth_rect(x0, z0, x1, z1)


## Bare earth of the texels over [x0, x1] x [z0, z1] m (inside the window) from the world's deform grid (web
## terrain/shader.js: soil where the bowl is deeper than ~0.1-0.6 m, thrown soil on a 0.12-0.42 m heap that turns to
## rock above ~1.7 m; darker as a pit deepens past 1 m). A = 0.6 x soil + 0.4 x depth (smoothstep 1..6 m).
func _earth_rect(x0: float, z0: float, x1: float, z1: float) -> void:
	var W = G.sys("world")
	if W == null or not W.has_method("deform_read") or not _placed:
		return
	var i0 := maxi(_ox, floori(x0 / CELL))
	var i1 := mini(_ox + N - 1, floori(x1 / CELL))
	var j0 := maxi(_oz, floori(z0 / CELL))
	var j1 := mini(_oz + N - 1, floori(z1 / CELL))
	if i0 > i1 or j0 > j1:
		return
	# texel gi spans x 2 gi .. 2 gi + 2, between the world's height cells gi + WEB_I0 and the next
	var w := i1 - i0 + 2
	var h := j1 - j0 + 2
	var d: PackedFloat32Array = W.deform_read(i0 + WEB_I0, j0 + WEB_I0, w, h)
	if d.size() < w * h:
		return
	var any := false
	for b in h - 1:
		var row := posmod(j0 + b, N) * N
		var k0 := b * w
		for a in w - 1:
			var k := k0 + a
			# the strongest of the four cells (the web reads the cells themselves: no extra 2 m blur off a crater's floor)
			var lo := minf(minf(d[k], d[k + 1]), minf(d[k + w], d[k + w + 1]))
			var hi := maxf(maxf(d[k], d[k + 1]), maxf(d[k + w], d[k + w + 1]))
			var off := lo if -lo > hi else hi
			var v := 0
			if off < -0.1:
				v = roundi(255.0 * (0.6 * smoothstep(0.1, 0.62, -off) + 0.4 * smoothstep(1.0, 6.0, -off)))
			elif off > 0.12:
				v = roundi(255.0 * 0.6 * smoothstep(0.12, 0.42, off) * (1.0 - smoothstep(0.85, 1.7, off)))
			var o := (row + posmod(i0 + a, N)) * 4 + 3
			var was := _bytes[o]
			if v != was:
				_bytes[o] = v
				_earth_n += (1 if v else 0) - (1 if was else 0)
				any = true
	if any:
		_dirty = true


# ---- blasts (the grass's gBlast) ----------------------------------------------------------------------------------

## A blast that bends the grass outward from (x, z): a ring running out at 16 m/s, a flattened disc of 3k..6k m.
func blast(x: float, z: float, k: float) -> void:
	if not (k > 0.0) or not (is_finite(x) and is_finite(z)):
		return
	_blast[_blast_i] = Vector4(x, z, _now, minf(3.0, k))
	_blast_i = (_blast_i + 1) % BLASTS
	_blast_live = true
	_send_blasts()


func _send_blasts() -> void:
	RenderingServer.global_shader_parameter_set("mv_blast_a", Projection(_blast[0], _blast[1], _blast[2], _blast[3]))
	RenderingServer.global_shader_parameter_set("mv_blast_b", Projection(_blast[4], _blast[5], _blast[6], _blast[7]))


func _send_rect() -> void:
	# size 0 while no texel holds a mark: the shaders then skip the texture read
	var r := Vector4(_ox * CELL, _oz * CELL, N * CELL if _placed and (not _active.is_empty() or _earth_n > 0) else 0.0, _now)
	# the clock only matters to the blasts: send it while one runs (and when the window moves or empties)
	if r.x != _rect_sent.x or r.y != _rect_sent.y or r.z != _rect_sent.z or _blast_live or absf(r.w - _rect_sent.w) > 60.0:
		_rect_sent = r
		RenderingServer.global_shader_parameter_set("mv_marks_rect", r)


# ---- the shapes (systems/marks/air_frost.gd) ----------------------------------------------------------------------

## The crystal cluster of an ice hit (web kit.frostBloom): prisms round pos, r m out, h m tall, for dur s.
func frost_bloom(pos: Vector3, r: float, h: float, dur := 1.05) -> void:
	if air:
		air.frost_bloom(pos, r, h, dur, _now)


## The air sheets of a gust (web kit.windWake): ribbons twisting down dir, len m long, r m wide, for dur s.
func wind_wake(pos: Vector3, dir: Vector3, length: float, r: float, dur := 0.7) -> void:
	if air:
		air.wind_wake(pos, dir, length, r, dur, _now)


## The fx kit's ground mark (web kit.mark): a scorch | frost | wet | crack disc r m wide at (x, z) on the ground plane
## there, eaten away over dur s (systems/marks/stains.gd). y: the blast's height. false = not drawn here: char, mud, a
## mark that never fades, or a deck / bridge / roof under the blast (fx keeps its decal, which drapes over them).
func stain(x: float, z: float, y: float, r: float, kind: String, dur: float) -> bool:
	return stains != null and stains.lay(x, z, y, r, kind, dur, _now)


# ---- events -------------------------------------------------------------------------------------------------------

func _on_scorch(e) -> void:
	if not (e is Dictionary) or e.get("x") == null or e.get("z") == null:
		return
	var kind := str(e.get("kind", "burn"))
	var x := float(e.x)
	var z := float(e.z)
	var r := float(e.get("r", 2.0))
	if kind == "restore":   # restoration (craft 溯光) drains the scorch
		erase(x, z, r, "burn", float(e.get("s", 0.0)))
	elif CH.has(kind) and e.get("source") != "destruction":   # destruction paints its own stars (paint, per ray)
		paint(x, z, r, kind, float(e.get("s", e.get("strength", 1.0))))


## web terrain.js: a freshly dug spell crater leaves a scorched, broken rim; every reshape refreshes the bare earth
func _on_deformed(e) -> void:
	if not (e is Dictionary):
		return
	if stains:
		var radius := float(e.get("r", 2.0))
		var cx := float(e.get("x", 0.0))
		var cz := float(e.get("z", 0.0))
		stains.reshape(float(e.get("x0", cx-radius)), float(e.get("z0", cz-radius)),
			float(e.get("x1", cx+radius)), float(e.get("z1", cz+radius)), _now)
	if e.get("x") == null:
		return
	var kind := str(e.get("kind", ""))
	if kind == "spell" and float(e.get("amount", 0.0)) < 0.0:
		paint(float(e.x), float(e.z), float(e.get("r", 2.0)) * 0.85, "burn", minf(0.85, 0.6 - float(e.amount) * 0.06))
	if kind == "reset":   # every crater and heap gone (world.deform_clear)
		_clear_earth()
		return
	var r := float(e.get("r", 2.0))
	var x := float(e.x)
	var z := float(e.z)
	# the written block (world.deform_write) or else the event's circle; a texel reads the cells round its centre
	_note_deform(float(e.get("x0", x - r * 1.5)) - CELL, float(e.get("z0", z - r * 1.5)) - CELL,
		float(e.get("x1", x + r * 1.5)) + CELL, float(e.get("z1", z + r * 1.5)) + CELL)


func _clear_earth() -> void:
	_deforms = PackedFloat32Array()
	if _earth_n == 0:
		return
	for o in range(3, _bytes.size(), 4):
		_bytes[o] = 0
	_earth_n = 0
	_dirty = true


func _ground(x: float, z: float, y: float) -> float:
	var w = G.sys("world")
	if w and w.has_method("height_at"):
		return float(w.height_at(x, z))
	return y


func _on_applied(e) -> void:
	if not (e is Dictionary) or not (e.get("pos") is Vector3):
		return
	var p: Vector3 = e.pos
	var el := str(e.get("element", ""))
	var radius := float(e.get("radius", 2.0))
	blast(p.x, p.z, minf(3.0, radius * (1.6 if el == "wind" else 1.0) * 0.6))
	if el != "ice":
		return
	var info: Dictionary = e.get("info", {}) if e.get("info") is Dictionary else {}
	if str(info.get("kind", "")) == "field" or info.get("quiet", false):
		return
	# web shatter_ice (a hit on the ground: frostBloom 1.08 / 1.9 x scale) and hit_ice (a hit on a body: 0.6 / 1.12 x 1.1)
	var gy := _ground(p.x, p.z, p.y)
	var near := absf(p.y - gy) < 1.6 * maxf(1.0, radius / 3.4)
	if info.get("no_ground", false):
		frost_bloom(Vector3(p.x, gy + 0.05, p.z) if near else p, 0.66, 1.23, 1.06)
	else:
		var sc := clampf(radius / 3.4, 0.5, 2.6)
		frost_bloom(Vector3(p.x, gy + 0.05, p.z) if near else p, 1.08 * sc, 1.9 * sc, 1.14)


## web fx/magic.js onCast + spells/forms.js wind.small: the air sheets down the gust, the frost bloom at the wand
func _on_cast(e) -> void:
	if not (e is Dictionary) or not (e.get("pos") is Vector3):
		return
	var p: Vector3 = e.pos
	var d: Vector3 = e.dir if e.get("dir") is Vector3 and (e.dir as Vector3).length_squared() > 1e-6 else Vector3.FORWARD
	var big := str(e.get("form", "")) == "big"
	match str(e.get("spell", "")):
		"wind":
			wind_wake(p, d, 2.6 if big else 1.45, 0.8 if big else 0.46, 0.32)
			if not big:
				var f := Vector3(d.x, clampf(d.y, -0.35, 0.5), d.z).normalized()
				wind_wake(p, f, 12.2, 2.36, 0.7)
		"ice":
			frost_bloom(p, 0.2, 0.6 if big else 0.35, 0.43)


func _on_fx_blast(e) -> void:
	if e is Dictionary and e.get("pos") is Vector3:
		var p: Vector3 = e.pos
		blast(p.x, p.z, minf(3.0, float(e.get("radius", 5.0)) * 0.5))


func stats() -> Dictionary:
	return {"size": N, "cell": CELL, "window_m": N * CELL, "paints": paints, "uploads": uploads, "fade_passes": fade_passes,
		"active_tiles": _active.size(), "discs": _discs.size() / 6, "repaints": repaints, "blast_live": _blast_live,
		"origin": Vector2(_ox * CELL, _oz * CELL), "shapes": air.count() if air else 0, "stains": stains.live(_now) if stains else 0, "rect": _rect_sent,
		"blast_k": _blast.reduce(func(m, b): return maxf(m, b.w), 0.0), "earth": _earth_n, "deforms": _deforms.size() / 4}


func clear() -> void:
	_bytes.fill(0)
	_active.clear()
	_discs = PackedFloat32Array()
	_deforms = PackedFloat32Array()
	_earth_n = 0
	for i in BLASTS:
		_blast[i] = Vector4.ZERO
	_blast_live = false
	_send_blasts()
	_dirty = true
	if air:
		air.clear()
	if stains:
		stains.clear()
