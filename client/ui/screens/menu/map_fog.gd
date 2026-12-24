extends RefCounted
## The explored map (docs/systems/ui.md "Map"): a 64 m grid over the baked square, 80 × 80 cells. A cell opens when
## she passes within REVEAL m of it; the map page draws night clouds (map_veil.gdshader) over the cells still closed.
## Only cells on land or near it can be closed: the open sea stays clear.
## Save: `state.mapFog` = base64 of the 6400-bit bitset (800 bytes, 1068 characters), set through the save system
## (set_value) whenever a cell opens, so every save carries it (a field the save's merge keeps as stored). A journey loaded
## without it (a save from before the veil) opens around what it has already seen: home, her position, the places it
## discovered, the countries it stamped.
## Regions: every closed-able cell belongs to the nearest of REGIONS; progress(id) is the share of its cells opened
## (the region names' "explored" line).

const CELL := 64.0
const HALF := 2560.0
const N := 80
const REVEAL := 190.0
const KEY := "mapFog"
const REGIONS := ["hometown", "eastmoor", "wilds", "deepwood", "highpass", "bellcrown"]

static var seen := PackedByteArray()     # N*N: 1 = opened
static var bits := PackedByteArray()     # the saved form: N*N bits
static var land := PackedByteArray()     # N*N: 1 = may be veiled
static var region := PackedByteArray()   # N*N: index into REGIONS + 1, 0 = none
static var _total := PackedInt32Array()
static var _open := PackedInt32Array()
static var _state = null                 # the journey dictionary the bits belong to
static var _img: Image
static var tex: ImageTexture
static var noise: NoiseTexture2D
static var _full := true                 # the veil mask needs a full rebuild
static var _changed: Array[int] = []      # cells opened since the mask was last drawn
static var _last := Vector2i(-9999, -9999)
static var _tick_at := 0
static var version := 0


static func _ensure() -> void:
	if seen.size() == N * N:
		return
	seen.resize(N * N)
	bits.resize(N * N / 8)
	region.resize(N * N)
	_total.resize(REGIONS.size())
	_open.resize(REGIONS.size())


## The cells that can be veiled (land and two cells around it) and the region of each, from the bake (map.json
## fog: base64 bytes, one per cell; tools/map/bake.gd works them out). Without a bake nothing is veiled.
static func set_land(fog: Dictionary) -> void:
	_ensure()
	if int(fog.get("n", 0)) != N or not (fog.get("veil") is String):
		return
	var v := Marshalls.base64_to_raw(str(fog.veil))
	var r := Marshalls.base64_to_raw(str(fog.get("region", ""))) if fog.get("regions", []) == REGIONS else PackedByteArray()
	if v.size() != N * N:
		return
	land = v
	region = r if r.size() == N * N else PackedByteArray()
	if region.is_empty():
		region.resize(N * N)
	_total.fill(0)
	for k in N * N:
		if region[k] > 0 and region[k] <= REGIONS.size():
			_total[region[k] - 1] += 1
	_recount()
	_full = true


static func has_land() -> bool:
	return land.size() == N * N


static func _recount() -> void:
	_open.fill(0)
	if region.size() != N * N:
		return
	for k in N * N:
		if seen[k] == 1 and region[k] > 0 and region[k] <= REGIONS.size():
			_open[region[k] - 1] += 1


## Share (0..1) of a region's cells opened; -1 when it is not a region.
static func progress(id: String) -> float:
	var r := REGIONS.find(id)
	if r < 0 or _total.size() <= r or _total[r] == 0:
		return -1.0
	return float(_open[r]) / float(_total[r])


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x + HALF) / CELL), floori((z + HALF) / CELL))


static func explored(x: float, z: float) -> bool:
	_ensure()
	var c := cell_of(x, z)
	if c.x < 0 or c.y < 0 or c.x >= N or c.y >= N:
		return true
	return seen[c.y * N + c.x] == 1 or land.size() != N * N or land[c.y * N + c.x] == 0


## Her eyes have been there: the same, but the open sea and what lies off the map do not count by themselves.
static func seen_at(x: float, z: float) -> bool:
	_ensure()
	var c := cell_of(x, z)
	return c.x >= 0 and c.y >= 0 and c.x < N and c.y < N and seen[c.y * N + c.x] == 1


## Open the cells within r m of (x, z). True when one opened.
static func reveal(x: float, z: float, r: float) -> bool:
	_ensure()
	var c := cell_of(x, z)
	var k := int(ceil(r / CELL)) + 1
	var any := false
	var rr := (r + CELL * 0.5) * (r + CELL * 0.5)
	for j in range(maxi(c.y - k, 0), mini(c.y + k, N - 1) + 1):
		for i in range(maxi(c.x - k, 0), mini(c.x + k, N - 1) + 1):
			var q := j * N + i
			if seen[q] == 1:
				continue
			var cx := -HALF + (i + 0.5) * CELL - x
			var cz := -HALF + (j + 0.5) * CELL - z
			if cx * cx + cz * cz > rr:
				continue
			seen[q] = 1
			bits[q >> 3] |= 1 << (q & 7)
			if region.size() == N * N and region[q] > 0 and region[q] <= REGIONS.size():
				_open[region[q] - 1] += 1
			_changed.append(q)
			any = true
	if any:
		version += 1
		_store()
	return any


## Write the bits into the journey: through the save system (set_value) when it is the journey in play.
static func _store() -> void:
	if not (_state is Dictionary):
		return
	var b := Marshalls.raw_to_base64(bits)
	var sv = G.sys("save")
	if sv and is_same(sv.get("state"), _state):
		sv.set_value(KEY, b)
	else:
		_state[KEY] = b


## Every frame while playing (the map page's idle hook): a look at where she is every quarter second.
static func tick() -> void:
	var now := Time.get_ticks_msec()
	if now - _tick_at < 250:
		return
	_tick_at = now
	var sv = G.sys("save")
	if sv == null or not sv.get("started") or not (sv.get("state") is Dictionary):
		return
	if not is_same(sv.state, _state):
		bind(sv.state, bool(sv.get("loaded")))
	var P = G.sys("player")
	if P == null or not ("pos" in P):
		return
	var p: Vector3 = P.pos
	var c := cell_of(p.x, p.z)
	if c == _last:
		return
	_last = c
	reveal(p.x, p.z, REVEAL)


## Take the journey's bits (or seed them for a journey saved before the veil).
static func bind(st: Dictionary, loaded: bool) -> void:
	_ensure()
	_state = st
	_last = Vector2i(-9999, -9999)
	seen.fill(0)
	bits.fill(0)
	var s = st.get(KEY)
	if s is String and s != "":
		var raw := Marshalls.base64_to_raw(s)
		if raw.size() == bits.size():
			bits = raw
			for q in N * N:
				seen[q] = (bits[q >> 3] >> (q & 7)) & 1
	elif loaded:
		_seed(st)
	_recount()
	_full = true
	version += 1


static func _seed(st: Dictionary) -> void:
	var poi: Dictionary = G.data("world", {}).get("POI", {})
	for id in ["hometown", "forest", "trial", "farewell"]:
		var p = poi.get(id)
		if p is Dictionary:
			reveal(float(p.x), float(p.z), float(p.get("r", 60.0)) + 220.0)
	var pl = st.get("player")
	if pl is Dictionary and pl.has("x") and pl.has("z"):
		reveal(float(pl.x), float(pl.z), REVEAL + 60.0)
	var disc = st.get("discovered")
	if disc is Dictionary:
		for k in disc:
			if disc[k] and poi.get(k) is Dictionary:
				var p: Dictionary = poi[k]
				reveal(float(p.x), float(p.z), maxf(float(p.get("r", 60.0)), 80.0) + 200.0)
		var tn = G.sys("travel_notes")
		if tn and tn.get("points") is Array:
			for p in tn.points:
				if disc.get("journey_" + str(p.get("id", "")), false):
					reveal(float(p.x), float(p.z), REVEAL)
	var got = st.get("stamps")
	if got is Dictionary:
		var cs: Array = G.data("episodes", {}).get("COUNTRIES", [])
		for c in cs:
			if got.get(c.get("id", ""), false):
				var a = anchor_at(str(c.get("anchor", "")))
				if a != null:
					reveal(a.x, a.y, maxf(a.z, 90.0) + 220.0)
	_store()


## World position (+ radius) of a map anchor: journey places first, then the world's, then story anchors.
static func anchor_at(id: String):
	if id == "":
		return null
	var jm = G.data("journey-map", {})
	var wd = G.data("world", {})
	var p = null
	if jm is Dictionary and jm.get("JOURNEY_POI", {}).has(id):
		p = jm.JOURNEY_POI[id]
	elif wd is Dictionary and wd.get("POI", {}).has(id):
		p = wd.POI[id]
	elif jm is Dictionary and jm.get("JOURNEY_ANCHORS", {}).has(id):
		p = jm.JOURNEY_ANCHORS[id]
	if not (p is Dictionary) or not p.has("x") or not p.has("z"):
		return null
	var r := float(p.get("r", 90.0))
	return Vector3(float(p.x), float(p.z), r if r > 0.0 else 90.0)


## The veil's mask: 255 where a cell is still closed (on or near land), 0 where she has been or it is open sea.
static func texture() -> Texture2D:
	_ensure()
	if noise == null:
		noise = NoiseTexture2D.new()
		noise.width = 256
		noise.height = 256
		noise.seamless = true
		noise.generate_mipmaps = true
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.012
		fn.fractal_octaves = 4
		fn.seed = 23
		noise.noise = fn
	if _full or _img == null:
		_full = false
		_changed.clear()
		var px := PackedByteArray()
		px.resize(N * N)
		var lm := land.size() == N * N
		for q in N * N:
			px[q] = 255 if lm and land[q] == 1 and seen[q] == 0 else 0
		if _img == null:
			_img = Image.create_from_data(N, N, false, Image.FORMAT_L8, px)
			tex = ImageTexture.create_from_image(_img)
		else:
			_img.set_data(N, N, false, Image.FORMAT_L8, px)
			tex.update(_img)
	elif not _changed.is_empty():
		for q in _changed:
			_img.set_pixel(q % N, q / N, Color(0, 0, 0))
		_changed.clear()
		tex.update(_img)
	return tex


## Debug / tests: everything open, or everything closed again.
static func set_all(on: bool) -> void:
	_ensure()
	seen.fill(1 if on else 0)
	bits.fill(255 if on else 0)
	_recount()
	_full = true
	version += 1
	_store()
