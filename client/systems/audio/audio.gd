extends Node
## Audio — the port of the web G.audio (src/audio/audio.js, names.js, synth.js; the director is director.gd).
## See docs/systems/audio.md.
##
##   Master (settings.master; silent when muted) [Compressor]
##     ├ Music    (settings.music × music duck: menus / dialogue / stingers)
##     ├ Stinger  (music·0.6 + sfx·0.4)            short jingles over the ducked music
##     ├ World    (world duck) [LowPassFilter: menus, under water]
##     │    ├ Sfx (settings.sfx) · Ambience (sfx·0.85) · Voice (settings.sfx)
##     └ UI       (sfx·0.9)                          never filtered
##
## One-shots come from the name table (data/gen/audio.names.json, converted from the web names.js); loops are
## handles; music is crossfading decks that remember where each exploring track stopped. Other systems call
## `G.sys("audio").sfx("splash", {"pos": p, "vol": 0.8})` exactly like the web's `G.audio?.sfx(...)`.

const Synth := preload("res://systems/audio/synth.gd")
const Director := preload("res://systems/audio/director.gd")
const Score := preload("res://systems/audio/score.gd")

const MAX_VOICES := 40          # global one-shot cap (web)
const PEND_MAX := 0.25          # a one-shot whose stream is still loading starts late only within this window (s)
const REF_DIST := 4.0           # full volume within this distance (m)
const RESUME_S := 150.0         # exploring tracks resume where they stopped within this many seconds
const MUSIC_KEEP := 6           # music streams kept loaded (MP3 stays compressed: ~2–4 MB each)
const AUDIO_DIR := "res://assets/web/audio/"
const EXPLORE := Score.EXPLORE
const DEFAULTS := {"master": 0.8, "music": 0.6, "sfx": 0.85}

## The bus layout. default_bus_layout.tres is this table (tests compare them); when the file is missing the buses are
## built from it at setup.
const BUSES: Array = [
	{"name": "Master", "send": ""},
	{"name": "Music", "send": "Master"},
	{"name": "Stinger", "send": "Master"},
	{"name": "World", "send": "Master"},
	{"name": "Sfx", "send": "World"},
	{"name": "Ambience", "send": "World"},
	{"name": "Voice", "send": "World"},
	{"name": "UI", "send": "Master"},
]
## Web DynamicsCompressor: threshold −14 dB, knee 10, ratio 3, attack 6 ms, release 250 ms, plus Chrome's automatic
## makeup gain. Godot's compressor has a hard knee and attack ≤ 2 ms; `gain` stands in for the makeup (measured against
## the web capture of the title, docs/systems/audio.md).
const COMP := {"threshold": -14.0, "ratio": 3.0, "gain": 2.2, "attack_us": 2000.0, "release_ms": 250.0}

## Sounds that the engine plays on events wait one frame and are dropped when the emitting system already voiced
## that moment within 2.5 m and 0.15 s (web evSfx / flushEv).
const DEDUPE_R2 := 2.5 * 2.5
const DEDUPE_T := 0.15
const COMMON: Array[String] = ["step_grass", "step_stone", "step_wood", "step_water", "step_path", "jump", "jump_air", "land",
	"dodge", "wings_open", "ui_move", "ui_select", "ui_open", "ui_close", "ui_page", "ui_error", "splash", "steam", "ignite",
	"freeze", "shatter_ice", "player_hurt", "broom_summon", "broom_dismiss", "player_broom_boost", "broom_boost", "cast_charm",
	"hit_charm", "pickup", "coin", "hit_body", "enemy_hit", "enemy_die", "explosion", "cast_fire", "cast_water", "cast_ice",
	"cast_wind", "cast_thunder", "cast_earth", "cast_sun", "cast_moon", "hit_fire", "hit_water", "hit_ice", "hit_wind",
	"hit_thunder", "hit_earth", "hit_sun", "hit_moon", "thunder", "wood_break", "hit_wood", "hit_stone",
	# client: the stingers and fanfares too, so a busy disk never drops a quest / lantern / victory moment as "late"
	"learn", "levelup", "stinger_quest", "stinger_lantern", "stinger_victory", "festival", "checkpoint", "ui_save"]
const PROP_RULES := [["ice", "shatter_ice"], ["rock|stone|boulder|statue", "shatter_rock"], ["crystal|glass", "shatter_crystal"],
	["jar|pot|vase|urn|ceramic|pottery|bottle", "glass"], ["firework|powder|blast|explosive", "explosion"],
	["pumpkin|apple|melon|fruit", "slime"], ["hay|straw|cloth|banner|paper", "hit_soft"]]
const IMPACT := {"wood": "hit_wood", "paper": "hit_soft", "cloth": "hit_soft", "flesh": "hit_soft", "stone": "hit_stone",
	"ice": "hit_stone", "crystal": "hit_stone", "metal": "hit_metal"}

## Resolved name table: name -> entry (defaults + alias target + own fields; `key` = cooldown identity).
var names: Dictionary = {}
var step_table: Dictionary = {}      # surface -> step name
var music_table: Dictionary = {}     # mood -> track id
var music_loop: Dictionary = {}      # track id -> loop start (s)
var music_layers: Dictionary = {}    # track id -> intensity layer id
var music_trim: Dictionary = {}
var amb_table: Dictionary = {}       # bed -> {id, vol, synth?}
var muted := false
var intensity := 0.0                 # fight intensity 0..1 from the director
var intensity_override = null        # tests: a fixed intensity instead of the director's
var music_target = null              # mood last asked for (director or manual)
var override_set := false            # a manual music() call holds the music (web: A.override !== undefined)
var override_mood = null
var stinger_until := 0.0
var _near_until := 0.0
var _near_gain := 1.0
var _near_bed := 1.0
var _bed_gain := 1.0
var duck := {"music": 1.0, "world": 1.0, "lp": 20000.0}
var stats := {"calls": 0, "played": 0, "cooled": 0, "culled": 0, "stolen": 0, "dropped": 0, "unknown": 0, "late": 0,
	"deduped": 0, "max_voices": 0, "max_per_name": {}}
var director: RefCounted
var settings := DEFAULTS.duplicate()

var _bus := {}                       # bus name -> index
var _bus_sent := {}                  # bus name -> last linear volume sent
var _lp: AudioEffectLowPassFilter
var _cache := {}                     # asset id -> {state: loading|ok|error, stream, used, kind, path}
var _exists := {}                    # asset id -> bool
var _synth := {}                     # kind -> AudioStreamWAV
var _synth_mutex := Mutex.new()
var _synth_task := -1
var _voices: Array = []              # one-shot voices (Dictionary)
var _poly := {}                      # name -> live voices
var _last := {}                      # cooldown key -> last start (s)
var _last_pick := {}                 # name -> last id index
var _loops: Array = []               # AudioLoop handles (ambience beds included)
var _phrase: AudioStreamPlayer
var _backing := 1.0
var _decks: Array = []               # music decks
var _resume := {}                    # track id -> {offset, at}
var _unknown := {}
var _missing := {}
var _errors: Array = []
var _flat_free: Array = []           # idle AudioStreamPlayer
var _pos_free: Array = []            # idle AudioStreamPlayer3D
var _fading: Array = []              # [player, t_end, from_linear]
var _voice_root: Node3D
var _recent: Array = []              # [x, y, z, t] ring for the event dedupe
var _recent_i := 0
var _evq: Array = []
var _mute_key = null
var _preload_q: Array = []
var _preload_at := 0.0
var _record: AudioEffectRecord
var _record_until := 0.0
var _capture: AudioEffectCapture


# ------------------------------------------------------------------ setup
func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # web: pausable false
	_load_tables()
	_ensure_buses()
	_voice_root = Node3D.new()
	_voice_root.name = "Voices3D"
	add_child(_voice_root)
	for i in MAX_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat_free.append(p)
		var q := AudioStreamPlayer3D.new()
		_setup_3d(q)
		_voice_root.add_child(q)
		_pos_free.append(q)
	for i in 32:
		_recent.append([0.0, 0.0, 0.0, -1e9])
	_synth_task = WorkerThreadPool.add_task(_render_synths, false, "audio synth")
	_read_mute()
	set_volumes()
	_hook_events()
	director = Director.new(self)
	G.mode_changed.connect(func(_m): if director: director.kick())
	_preload_q = _common_ids()
	_preload_at = _now() + 1.5
	if G.params.has("audio-record"):
		_start_record()


func _exit_tree() -> void:
	if _synth_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_synth_task)
		_synth_task = -1
	# never quit with a stream load in flight: a loader thread still running at shutdown can abort the process
	for id in _cache:
		if _cache[id]["state"] == "loading":
			ResourceLoader.load_threaded_get(_cache[id]["path"])   # blocks until that load is done
	# break the director ↔ system and handle cycles so nothing outlives the tree
	director = null
	_loops.clear()
	_decks.clear()
	_voices.clear()
	_cache.clear()
	_synth.clear()
	# stop every player now and give the audio thread one mix to drop their playbacks; otherwise quitting mid-sound
	# reports each live playback (and its stream) as leaked (players only pause when they leave the tree)
	for p in find_children("*", "AudioStreamPlayer", true, false) + find_children("*", "AudioStreamPlayer3D", true, false):
		p.stop()
	OS.delay_msec(250)   # generous: under load the audio thread can be late for its next mix


func _load_tables() -> void:
	var t: Dictionary = G.data("audio.names", {})
	if t.is_empty():
		push_error("[audio] data/gen/audio.names.json missing (tools/convert-data.mjs): no sound names")
	names = resolve_table(t.get("SFX", {}), t.get("D", {}))
	for own: Dictionary in [Synth.ACCENTS, Synth.PLACES]:
		var rendered := resolve_table(own, {"poly": 2, "pitch": 0.0, "pri": 3})
		for id in rendered:
			rendered[id]["synth"] = id
		names.merge(rendered)
	step_table = t.get("STEP", {})
	for mood in Score.EXPLORE + Score.DRAMA:
		var track := "bgm_" + str(mood)
		music_table[mood] = track
		music_loop[track] = 0.0 if mood == "eclipse" else Score.REPEAT
	music_layers = Score.LAYERS
	for track in music_layers.values():
		music_loop[track] = Score.REPEAT
	amb_table = t.get("AMB", {})


## Fill defaults + resolve aliases (the alias target's rules, overridden by the alias's own fields), like the web.
static func resolve_table(table: Dictionary, defaults: Dictionary) -> Dictionary:
	var d := {"vol": 1.0, "pitch": 0.05, "rate": 1.0, "poly": 4, "cd": 0.04, "range": 60.0, "bus": "sfx", "pri": 1}
	d.merge(defaults, true)
	var out := {}
	for k in table:
		_resolve_one(k, table, d, out, 0)
	return out


static func _resolve_one(name: String, table: Dictionary, d: Dictionary, out: Dictionary, depth: int):
	if out.has(name):
		return out[name]
	var e = table.get(name)
	if e == null:
		return null
	var base = _resolve_one(e["alias"], table, d, out, depth + 1) if e.has("alias") and depth < 4 else null
	var m: Dictionary = d.duplicate()
	if base != null:
		m.merge(base, true)
	m.merge(e, true)
	m["name"] = name
	m["key"] = base["key"] if base != null else name
	m.erase("alias")
	m["loop"] = bool(m.get("loop", false))
	for f in ["vol", "pitch", "rate", "cd", "range"]:
		m[f] = float(m[f])
	m["poly"] = int(m["poly"])
	m["pri"] = int(m["pri"])
	out[name] = m
	return m


func _setup_3d(q: AudioStreamPlayer3D) -> void:
	q.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # the web falloff curve is applied to volume_db
	q.max_distance = 0.0
	q.attenuation_filter_db = 0.0
	q.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	q.panning_strength = 1.6   # × project 3d_panning_strength 0.5 → 0.8, the web's widest pan


func _ensure_buses() -> void:
	# default_bus_layout.tres normally provides these; build them when it is missing (e.g. a stripped test project)
	for i in BUSES.size():
		var row: Dictionary = BUSES[i]
		var idx := AudioServer.get_bus_index(row["name"])
		if idx < 0:
			AudioServer.add_bus()
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, row["name"])
			AudioServer.set_bus_send(idx, row["send"])
		_bus[row["name"]] = idx
	if _find_effect("Master", "AudioEffectCompressor") == null:
		var c := AudioEffectCompressor.new()
		for k in COMP:
			c.set(k, COMP[k])
		AudioServer.add_bus_effect(_bus["Master"], c)
	_lp = _find_effect("World", "AudioEffectLowPassFilter")
	if _lp == null:
		_lp = AudioEffectLowPassFilter.new()
		_lp.resonance = 0.5
		AudioServer.add_bus_effect(_bus["World"], _lp)
	_lp.cutoff_hz = _lp_max()


func _find_effect(bus: String, cls: String) -> AudioEffect:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return null
	for i in AudioServer.get_bus_effect_count(idx):
		var e := AudioServer.get_bus_effect(idx, i)
		if e.is_class(cls):
			return e
	return null


func _lp_max() -> float:
	return minf(20000.0, AudioServer.get_mix_rate() * 0.45)


# ------------------------------------------------------------------ settings / mute
func _read_mute() -> void:
	var m = G.params.get("mute")
	_mute_key = m
	muted = m != null and m != "0" and m != "false"


## Re-read master / music / sfx from the save settings (web defaults 0.8 / 0.6 / 0.85) and the mute flag.
## `over` replaces values (tests, or a settings screen previewing a slider before it saves).
func set_volumes(over: Dictionary = {}) -> void:
	var save = G.sys("save")
	for k in DEFAULTS:
		var v = DEFAULTS[k]
		if over.has(k):
			v = over[k]
		elif save != null and save.has_method("setting"):
			v = save.setting(k, DEFAULTS[k])
		settings[k] = clampf(float(v) if (v is float or v is int) else DEFAULTS[k], 0.0, 1.0)
	_read_mute()
	_apply_bus_volumes()


func _apply_bus_volumes() -> void:
	var s := settings
	_set_bus("Master", 0.0 if muted else s["master"])
	_set_bus("Music", s["music"] * duck["music"])
	_set_bus("Stinger", s["music"] * 0.6 + s["sfx"] * 0.4)
	_set_bus("World", duck["world"])
	_set_bus("Sfx", s["sfx"])
	_set_bus("Ambience", s["sfx"] * 0.85 * _bed_gain)
	_set_bus("Voice", s["sfx"])
	_set_bus("UI", s["sfx"] * 0.9)


func _set_bus(name: String, lin: float) -> void:
	if absf(lin - _bus_sent.get(name, -1.0)) < 0.002:
		return
	_bus_sent[name] = lin
	AudioServer.set_bus_volume_db(_bus[name], _db(lin))


static func _db(lin: float) -> float:
	return -80.0 if lin <= 0.0001 else linear_to_db(lin)


# ------------------------------------------------------------------ streams
func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


static func kind_of(id: String) -> String:
	return "music" if id.begins_with("bgm_") else "amb" if id.begins_with("amb_") else "sfx"


## Music and musical punctuation are owned by the client, independent of web asset sync.
static func path_of(id: String) -> String:
	if id.begins_with("bgm_") or Score.CHIMES.has(id):
		return Score.DIR + id + ".mp3"
	var folder := "ambience" if kind_of(id) == "amb" else "sfx"
	return AUDIO_DIR + folder + "/" + id + ".mp3"


func has_asset(id: String) -> bool:
	if not _exists.has(id):
		_exists[id] = ResourceLoader.exists(path_of(id))
	return _exists[id]


## The stream of an asset id if loaded (touches its use time), else null.
func _stream(id: String) -> AudioStream:
	var c = _cache.get(id)
	if c != null and c["state"] == "ok":
		c["used"] = _now()
		return c["stream"]
	return null


## Start loading an id on a worker thread (no-op when loaded / loading). Returns its state.
func _ensure(id: String) -> String:
	var c = _cache.get(id)
	if c != null:
		return c["state"]
	if not has_asset(id):
		_missing[id] = true
		_cache[id] = {"state": "error", "stream": null, "used": _now(), "kind": kind_of(id)}
		return "error"
	var path := path_of(id)
	var err := ResourceLoader.load_threaded_request(path, "AudioStream")
	if err != OK:
		_cache[id] = {"state": "error", "stream": null, "used": _now(), "kind": kind_of(id)}
		_errors.append({"id": id, "message": "load request %d" % err})
		return "error"
	_cache[id] = {"state": "loading", "stream": null, "used": _now(), "kind": kind_of(id), "path": path}
	return "loading"


func _poll_loads() -> void:
	var trim := false
	for id in _cache:
		var c: Dictionary = _cache[id]
		if c["state"] != "loading":
			continue
		var st := ResourceLoader.load_threaded_get_status(c["path"])
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			c["stream"] = ResourceLoader.load_threaded_get(c["path"])
			c["state"] = "ok" if c["stream"] is AudioStream else "error"
			c["used"] = _now()
			if c["state"] == "error":
				_errors.append({"id": id, "message": "not an AudioStream"})
			elif c["kind"] == "music":
				trim = true
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			c["state"] = "error"
			_errors.append({"id": id, "message": "load failed"})

	if trim:
		_evict_music()


func _evict_music() -> void:
	var live := {}
	for d in _decks:
		live[d.id] = true
		if d.layer_id != "":
			live[d.layer_id] = true
	var list: Array = []
	for id in _cache:
		if _cache[id]["kind"] == "music" and _cache[id]["state"] == "ok" and not live.has(id):
			list.append(id)
	if list.size() + live.size() <= MUSIC_KEEP:
		return
	list.sort_custom(func(a, b): return _cache[a]["used"] < _cache[b]["used"])
	while list.size() > 0 and list.size() + live.size() > MUSIC_KEEP:
		_cache.erase(list.pop_front())


func _render_synths() -> void:
	for k in Synth.KINDS:
		var w := Synth.render(k, 48000)
		_synth_mutex.lock()
		_synth[k] = w
		_synth_mutex.unlock()


func _synth_stream(kind: String) -> AudioStream:
	_synth_mutex.lock()
	var w = _synth.get(kind if Synth.KINDS.has(kind) else "thud")
	_synth_mutex.unlock()
	return w


func _common_ids() -> Array:
	var ids: Array = []
	for n in COMMON:
		var e = names.get(n)
		if e == null:
			continue
		var all: Array = e.get("ids", []).duplicate()
		for a in e.get("also", []):
			all.append_array(names.get(a["name"], {}).get("ids", []))
		for id in all:
			if not ids.has(id):
				ids.append(id)
	return ids


# ------------------------------------------------------------------ listener / positional
func _cam() -> Camera3D:
	return get_viewport().get_camera_3d() if is_inside_tree() else null


## Distance gain 0..1 of a sound at `pos` audible to `range` m: full within 4 m, gentle near, steep tail (web spatial()).
func atten(pos, range: float) -> float:
	if pos == null:
		return 1.0
	var cam := _cam()
	if cam == null:
		return 1.0
	var d := cam.global_position.distance_to(pos)
	if d >= range:
		return 0.0
	var k := 1.0 if d <= REF_DIST else 1.0 - (d - REF_DIST) / (range - REF_DIST)
	return k * k * (0.35 + 0.65 * k)


## A position from a payload value: Vector3, {x, y, z} or a Node3D. null when absent or not finite.
static func vec(p):
	var v = null
	if p is Vector3:
		v = p
	elif p is Node3D:
		v = (p as Node3D).global_position
	elif p is Dictionary and p.has("x") and p.has("z"):
		v = Vector3(float(p["x"]), float(p.get("y", 0.0)), float(p["z"]))
	if v == null or not (v as Vector3).is_finite():
		return null
	return v


func _bus_for(e: Dictionary) -> String:
	match e.get("bus", "sfx"):
		"ui": return "UI"
		"stinger": return "Stinger"
		"amb": return "Ambience"
	return "Voice" if String(e["name"]).begins_with("voice_") else "Sfx"


# ------------------------------------------------------------------ one-shots
## ★ Play a one-shot by logical name. opts: pos (Vector3 | {x,y,z} | Node3D), vol = 1, pitch = 1 (multiplies the entry's
## rate; jitter is added), delay = 0 (s). Returns the voice (a Dictionary) or null when unknown, cooling down, culled
## (out of range / near silent) or dropped by the voice cap.
func sfx(name: String, opts: Dictionary = {}):
	return _play(name, opts, 0)


func has(name: String) -> bool:
	return names.has(name)


func _warn_unknown(name: String) -> void:
	stats["unknown"] += 1
	if _unknown.has(name):
		return
	_unknown[name] = true
	push_warning("[audio] unknown sound name " + name)


func _pick_id(e: Dictionary):
	var ids: Array = e.get("ids", [])
	if ids.is_empty():
		return null
	if ids.size() == 1:
		return ids[0]
	var i := randi() % ids.size()
	if i == _last_pick.get(e["name"], -1):
		i = (i + 1) % ids.size()
	_last_pick[e["name"]] = i
	return ids[i]


func _play(name: String, o: Dictionary, depth: int):
	stats["calls"] += 1
	var e = names.get(name)
	if e == null:
		_warn_unknown(name)
		return null
	var t := _now()
	var key: String = e["key"]
	if _last.has(key) and t - _last[key] < e["cd"]:
		stats["cooled"] += 1
		return null
	var pos = vec(o.get("pos"))
	var vmul := float(o.get("vol", 1.0))
	var base: float = e["vol"] * vmul
	var att := atten(pos, e["range"])
	if base * att <= 0.004:
		stats["culled"] += 1
		return null
	_last[key] = t
	if pos != null and depth == 0 and not o.get("_ev", false) and not _no_dedupe(name):
		_note_recent(pos, t)
	if e.has("also") and depth < 2:
		for a in e["also"]:
			if randf() < float(a.get("chance", 1.0)):
				_play(a["name"], {"pos": pos, "vol": vmul * float(a.get("vol", 1.0)), "pitch": o.get("pitch", 1.0),
					"delay": float(o.get("delay", 0.0)) + float(a.get("delay", 0.0))}, depth + 1)
	# per-name polyphony: steal the oldest voice of this name
	var count: int = _poly.get(name, 0)
	if count >= e["poly"]:
		var oldest = null
		for v in _voices:
			if v["name"] == name and (oldest == null or v["t0"] < oldest["t0"]):
				oldest = v
		if oldest != null:
			_stop_voice(oldest)
			stats["stolen"] += 1
			count -= 1
	# global cap: steal the oldest voice of equal or lower priority
	if _voices.size() >= MAX_VOICES:
		var victim = null
		for v in _voices:
			var vp: int = v["e"]["pri"]
			if vp <= e["pri"] and (victim == null or vp < victim["e"]["pri"] or (vp == victim["e"]["pri"] and v["t0"] < victim["t0"])):
				victim = v
		if victim == null:
			stats["dropped"] += 1
			return null
		_stop_voice(victim)
		stats["stolen"] += 1
	var id = _pick_id(e)
	var rate: float = e["rate"] * float(o.get("pitch", 1.0))
	if e["pitch"] > 0.0:
		rate *= 1.0 + (randf() * 2.0 - 1.0) * e["pitch"]
	var v := {"name": name, "e": e, "id": id, "vol": base, "rate": rate, "pos": pos, "bus": _bus_for(e), "t0": t,
		"delay": maxf(0.0, float(o.get("delay", 0.0))), "stream": null, "player": null, "launched": false, "end": t + 2.0,
		"dead": false}
	_voices.append(v)
	_poly[name] = count + 1
	stats["max_voices"] = maxi(stats["max_voices"], _voices.size())
	stats["max_per_name"][name] = maxi(stats["max_per_name"].get(name, 0), count + 1)
	stats["played"] += 1
	if id == null:
		v["stream"] = _synth_stream(e.get("synth", "thud"))
		if v["stream"] == null:
			_remove_voice(v)
	else:
		v["stream"] = _stream(id)
		if v["stream"] == null and _ensure(id) == "error":
			v["stream"] = _synth_stream(e.get("synth", "thud"))
	if v["stream"] != null and v["delay"] <= 0.0:
		_launch(v)
	return v


func _launch(v: Dictionary) -> void:
	var stream: AudioStream = v["stream"]
	var p = null
	if v["pos"] != null and _cam() != null and not _pos_free.is_empty():
		p = _pos_free.pop_back()
		(p as AudioStreamPlayer3D).global_position = v["pos"]
		v["att"] = atten(v["pos"], v["e"]["range"])
	elif not _flat_free.is_empty():
		p = _flat_free.pop_back()
		v["att"] = atten(v["pos"], v["e"]["range"])
	if p == null:
		_remove_voice(v)
		return
	p.stream = stream
	p.bus = v["bus"]
	p.pitch_scale = clampf(v["rate"], 0.05, 16.0)
	p.volume_db = _db(v["vol"] * v["att"])
	p.play()
	v["player"] = p
	v["launched"] = true
	v["end"] = _now() + stream.get_length() / maxf(0.05, v["rate"])
	if v["e"].get("bus") == "stinger":
		stinger_until = maxf(stinger_until, v["end"] - 0.4)


func _remove_voice(v: Dictionary) -> void:
	if v["dead"]:
		return
	v["dead"] = true
	_voices.erase(v)
	_poly[v["name"]] = maxi(0, _poly.get(v["name"], 1) - 1)
	var p = v["player"]
	if p != null:
		v["player"] = null
		if p.playing:
			p.stop()
		_free_player(p)


func _free_player(p) -> void:
	p.stream = null
	if p is AudioStreamPlayer3D:
		_pos_free.append(p)
	else:
		_flat_free.append(p)


## Cut a voice with a short fade (30 ms) so stealing does not click.
func _stop_voice(v: Dictionary) -> void:
	if v["dead"]:
		return
	var p = v["player"]
	v["player"] = null
	if p != null and p.playing:
		_fading.append([p, _now() + 0.03, db_to_linear(p.volume_db)])
	elif p != null:
		_free_player(p)
	_remove_voice(v)


## Stop every one-shot (e.g. on a hard cut).
func stop_all() -> void:
	end_phrase()
	for v in _voices.duplicate():
		_stop_voice(v)


func _update_voices() -> void:
	var t := _now()
	for i in range(_fading.size() - 1, -1, -1):
		var f: Array = _fading[i]
		var k: float = (f[1] - t) / 0.03
		if k <= 0.0:
			f[0].stop()
			_free_player(f[0])
			_fading.remove_at(i)
		else:
			f[0].volume_db = _db(f[2] * k)
	for i in range(_voices.size() - 1, -1, -1):
		var v: Dictionary = _voices[i]
		if not v["launched"]:
			if v["stream"] == null and v["id"] != null:
				v["stream"] = _stream(v["id"])
				if v["stream"] == null and _cache.get(v["id"], {}).get("state") == "error":
					v["stream"] = _synth_stream(v["e"].get("synth", "thud"))
			if v["stream"] != null and t >= v["t0"] + v["delay"]:
				if t - v["t0"] > PEND_MAX + v["delay"]:
					stats["late"] += 1
					_remove_voice(v)
				else:
					_launch(v)
			elif t - v["t0"] > PEND_MAX + v["delay"] + 0.5:
				_remove_voice(v)
			continue
		var p = v["player"]
		if p == null or (not p.playing and t > v["end"] - 0.05) or t > v["end"] + 1.5:
			_remove_voice(v)
		elif v["pos"] != null:
			# positional voices follow the listener (the web set pan and level once at the start)
			var a := atten(v["pos"], v["e"]["range"])
			if absf(a - v["att"]) > 0.01:
				v["att"] = a
				p.volume_db = _db(v["vol"] * a)


# ---- event dedupe (web evSfx / flushEv)
static func _no_dedupe(name: String) -> bool:
	return name.begins_with("step_") or name.begins_with("ui_") or name.begins_with("voice_") or name.begins_with("land") or name.begins_with("jump")


func _note_recent(p: Vector3, t: float) -> void:
	var r: Array = _recent[_recent_i]
	_recent_i = (_recent_i + 1) % _recent.size()
	r[0] = p.x; r[1] = p.y; r[2] = p.z; r[3] = t


func _heard_near(p: Vector3, since: float) -> bool:
	for r in _recent:
		if r[3] >= since and Vector3(r[0], r[1], r[2]).distance_squared_to(p) < DEDUPE_R2:
			return true
	return false


## Event-driven sound: played next frame unless another system already voiced this moment here.
func ev_sfx(name: String, o: Dictionary) -> void:
	var pos = vec(o.get("pos"))
	if pos == null:
		sfx(name, o)
		return
	if _evq.size() > 64:
		_evq.pop_front()
	var q := o.duplicate()
	q["pos"] = pos
	q["_ev"] = true
	_evq.append([name, q, _now()])


func _flush_ev() -> void:
	if _evq.is_empty():
		return
	var t := _now()
	var keep: Array = []
	for q in _evq:
		if t - q[2] < 0.012:
			keep.append(q)   # same frame: wait for the emitter's own sound
		elif _heard_near(q[1]["pos"], q[2] - DEDUPE_T):
			stats["deduped"] += 1
		else:
			sfx(q[0], q[1])
	_evq = keep


# ------------------------------------------------------------------ loops
## A looping sound: an ambience bed, a fire, a beam hum. setVol / setPos / stop like the web handle.
class AudioLoop:
	extends RefCounted
	var name := ""
	var def: Dictionary
	var id = null
	var vol := 1.0
	var pos = null
	var cur := 0.0
	var target := 0.0
	var smooth := 6.0
	var bus := "Sfx"
	var player = null
	var stopping := false
	var fade := 0.4
	var dead := false
	var is_bed := false
	var idle_t := 0.0
	var retry_at := 0.0
	var sent := -1.0
	var dummy := false
	var playing: bool:
		get:
			return player != null and is_instance_valid(player) and player.playing

	func set_vol(x: float) -> AudioLoop:
		if is_finite(x):
			vol = maxf(0.0, x)
		return self

	func set_pos(p) -> AudioLoop:
		pos = p if p is Vector3 and (p as Vector3).is_finite() else null
		return self

	func stop(f: float = 0.4) -> AudioLoop:
		stopping = true
		fade = maxf(0.01, f)
		return self


## ★ loop(name, {vol, pos}) -> AudioLoop. name is a loop entry of the table or a raw audio asset id ("amb_fire").
## Unknown names return a harmless dummy handle. The level glides to vol × entry vol × distance falloff.
func loop(name: String, o: Dictionary = {}) -> AudioLoop:
	var e = names.get(name)
	if e == null and has_asset(name):
		e = {"name": name, "ids": [name], "vol": 1.0, "range": 60.0}
	if e == null:
		_warn_unknown(name)
		var d := AudioLoop.new()
		d.dummy = true
		d.dead = true
		return d
	return make_loop(e, o)


func make_loop(def: Dictionary, o: Dictionary = {}) -> AudioLoop:
	var h := AudioLoop.new()
	h.def = def
	var ids: Array = def.get("ids", [])
	h.id = ids[0] if ids.size() > 0 else null
	h.name = def.get("name", h.id if h.id != null else def.get("synth", "loop"))
	h.vol = float(o.get("vol", 1.0))
	h.smooth = float(o.get("smooth", 6.0))
	var b: String = o.get("bus", def.get("bus", "sfx"))
	h.bus = "Ambience" if b == "amb" else "UI" if b == "ui" else "Sfx"
	h.set_pos(vec(o.get("pos")))
	if h.id != null:
		_ensure(h.id)
	_loops.append(h)
	return h


func _attach_loop(h: AudioLoop) -> void:
	var stream: AudioStream = null
	if h.id == null:
		stream = _synth_stream(h.def.get("synth", "hum"))
	else:
		stream = _stream(h.id)
		if stream == null and _cache.get(h.id, {}).get("state") == "error" and h.def.has("synth"):
			stream = _synth_stream(h.def["synth"])
	if stream == null:
		return
	if stream is AudioStreamMP3 and not stream.loop:
		stream = stream.duplicate()   # a one-shot file used as a loop (broom rush, steam)
		stream.loop = true
	var p = null
	if h.pos != null and _cam() != null:
		p = AudioStreamPlayer3D.new()
		_setup_3d(p)
		_voice_root.add_child(p)
		p.global_position = h.pos
	else:
		p = AudioStreamPlayer.new()
		add_child(p)
	p.stream = stream
	p.bus = h.bus
	p.pitch_scale = float(h.def.get("rate", 1.0))
	p.volume_db = -80.0
	p.play(randf() * stream.get_length() * 0.9)   # the web starts loops at a random point
	h.player = p
	h.sent = 0.0


func _kill_loop(h: AudioLoop) -> void:
	h.dead = true
	if h.player != null and is_instance_valid(h.player):
		h.player.queue_free()
	h.player = null
	_loops.erase(h)


func _update_loops(rdt: float) -> void:
	var t := _now()
	for i in range(_loops.size() - 1, -1, -1):
		var h: AudioLoop = _loops[i]
		var att := 1.0
		if h.pos != null:
			att = atten(h.pos, float(h.def.get("range", 60.0)))
		h.target = 0.0 if h.stopping else h.vol * float(h.def.get("vol", 1.0)) * att
		if h.stopping:
			h.cur = maxf(0.0, h.cur - rdt / h.fade)
		else:
			h.cur += (h.target - h.cur) * (1.0 - exp(-h.smooth * rdt))
		if h.stopping and h.cur <= 0.0:
			_kill_loop(h)
			continue
		if h.player == null and t >= h.retry_at:
			_attach_loop(h)
			if h.player == null:
				h.retry_at = t + 0.1
		if h.player != null:
			if absf(h.cur - h.sent) > 0.002:
				h.sent = h.cur
				h.player.volume_db = _db(h.cur)
			if h.pos != null and h.player is AudioStreamPlayer3D:
				h.player.global_position = h.pos


# ------------------------------------------------------------------ music decks
class Deck:
	extends RefCounted
	var mood = null
	var id := ""
	var layer_id := ""
	var level := 0.0
	var target := 1.0
	var rate := 0.5
	var player: AudioStreamPlayer
	var sync: AudioStreamSynchronized   # track + layer when the track has one
	var offset := 0.0
	var waiting := true
	var dead := false
	var trim := 1.0
	var l_level := 0.0
	var l_sent := -1.0
	var sent := -1.0
	var born := 0.0


## music(mood | null, {fade = 2}). See Score.EXPLORE and Score.DRAMA, or pass a "bgm_*" id.
## Any manual call overrides the director; null fades to silence; music("auto") hands control
## back to the director. Crossfades are equal-power; a track fading out comes back without restarting.
func music(mood = null, o: Dictionary = {}) -> void:
	var fade := float(o.get("fade", 2.0))
	if mood == "auto":
		override_set = false
		override_mood = null
		if director:
			director.kick()
		return
	override_set = true
	override_mood = mood
	set_music(mood, fade)
	if director:
		director.adopt(mood)   # the director takes this as its current track (it would re-issue it with its own fade)


func set_music(mood, fade: float = 2.0) -> void:
	var id := ""
	if mood != null:
		id = music_table.get(mood, "")
		if id == "" and String(mood).begins_with("bgm_") and has_asset(mood):
			id = mood
		if id == "":
			_warn_unknown("music:" + str(mood))
			return
	music_target = mood
	var rate := 1.0 / maxf(0.05, fade)
	var found: Deck = null
	for d: Deck in _decks:
		if d.id == id and found == null:
			found = d
			d.target = 1.0
			d.rate = rate
			d.mood = mood
		else:
			d.target = 0.0
			d.rate = rate
	if id == "" or found != null:
		return
	var d := Deck.new()
	d.mood = mood
	d.id = id
	d.rate = rate
	d.trim = float(music_trim.get(id, 1.0))
	d.born = _now()
	d.layer_id = music_layers.get(id, "")
	if d.layer_id != "" and not has_asset(d.layer_id):
		d.layer_id = ""
	_ensure(id)
	if d.layer_id != "":
		_ensure(d.layer_id)
	_decks.append(d)


func _wrap_head(id: String, pos: float, dur: float) -> float:
	if pos < dur:
		return pos
	var ls := float(music_loop.get(id, 0.0))
	var n := dur - ls
	return ls + fmod(pos - ls, n) if n > 1.0 else fmod(pos, dur)


func _attach_deck(d: Deck) -> void:
	# the track and its layer start together (one AudioStreamSynchronized: same mix tick, same offset), or the layer
	# is left out when it failed to load or its length differs
	var s := _stream(d.id)
	var ls: AudioStream = _stream(d.layer_id) if d.layer_id != "" else null
	if s == null:
		if _cache.get(d.id, {}).get("state") == "error":
			d.waiting = false   # never plays; the deck fades away like any other
			d.target = 0.0
		return
	if d.layer_id != "" and ls == null and _cache.get(d.layer_id, {}).get("state") == "loading":
		return
	d.waiting = false
	var stream: AudioStream = s
	if ls != null and absf(ls.get_length() - s.get_length()) < 0.02:
		d.sync = AudioStreamSynchronized.new()
		d.sync.stream_count = 2
		d.sync.set_sync_stream(0, s)
		d.sync.set_sync_stream(1, ls)
		d.sync.set_sync_stream_volume(1, -80.0)
		d.l_level = 0.0
		d.l_sent = 0.0
		stream = d.sync
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	var r = _resume.get(d.id)
	d.offset = 0.0
	if EXPLORE.has(str(d.mood)) and r != null and _now() - r["at"] < RESUME_S:
		d.offset = _wrap_head(d.id, r["offset"], s.get_length())
	if d.id == "bgm_eclipse" and not override_set:
		d.offset = clampf(director.eclipse_age(), 0.0, 35.99)
	p.play(d.offset)
	d.player = p
	d.sent = 0.0


## Short, picture-led music plays once over the region. Leave the two
## decks running in time and soften only their output. Both the line and
## the backing still obey the player's Music control and dialogue mix.
func phrase(stream: AudioStream) -> void:
	if override_set or not stream:
		return
	if not _phrase:
		_phrase = AudioStreamPlayer.new()
		_phrase.bus = &"Music"
		add_child(_phrase)
	_phrase.stream = stream
	_phrase.stream_paused = false
	_phrase.play()


func end_phrase(stream: AudioStream = null) -> void:
	if _phrase and (not stream or _phrase.stream == stream):
		_phrase.stop()
		_phrase.stream_paused = false
		_phrase.stream = null


func _mix_phrase(dt: float) -> void:
	if _phrase and _phrase.stream:
		if override_set or G.mode == "boot" or G.mode == "title" or (not _phrase.playing and not _phrase.stream_paused):
			end_phrase()
		else:
			var hold := G.mode != "play" and G.mode != "talk" and G.mode != "cutscene"
			if hold != _phrase.stream_paused:
				_phrase.stream_paused = hold
	var target := 0.075 if _phrase and _phrase.stream and not _phrase.stream_paused else 1.0
	if _backing != target:
		var rate := 15.0 if _backing > target else 2.45
		_backing = lerpf(_backing, target, 1.0 - exp(-dt * rate))
		if absf(_backing - target) < 0.001:
			_backing = target


func _update_music(rdt: float) -> void:
	_mix_phrase(rdt)
	# Loading can outlast the fade, particularly on a cold Web export.
	# Start the two gain ramps together on the first playable frame.
	# A cancelled request has zero level and can still be removed here.
	var elapsed := rdt
	for next: Deck in _decks:
		if next.waiting and next.target > 0.0:
			_attach_deck(next)
			if next.waiting:
				elapsed = 0.0
			break
	for i in range(_decks.size() - 1, -1, -1):
		var d: Deck = _decks[i]
		if d.level < d.target:
			d.level = minf(d.target, d.level + d.rate * elapsed)
		elif d.level > d.target:
			d.level = maxf(d.target, d.level - d.rate * elapsed)
		if d.target == 0.0 and d.level <= 0.0:
			if d.player != null:
				_resume[d.id] = {"offset": d.player.get_playback_position(), "at": _now()}
				d.player.stop()
				d.player.queue_free()
				d.player = null
			d.dead = true
			_decks.remove_at(i)
			continue
		if d.player == null:
			continue
		if d.id == "bgm_eclipse" and d.target > 0.0 and not override_set:
			# Weather advances only in these modes. A pause over the lake should not finish the piece.
			var held := G.mode != "play" and G.mode != "talk" and G.mode != "cutscene"
			if held != d.player.stream_paused:
				d.player.stream_paused = held
		var gv := sin(d.level * PI / 2.0) * d.trim * _backing
		if director and not override_set:
			gv *= director.music_gain
		if absf(gv - d.sent) > 0.002:
			d.sent = gv
			d.player.volume_db = _db(gv)
		if d.sync != null:
			var want := Score.layer(d.id, director.env, intensity)
			if intensity_override != null:
				want = intensity_override
			var air := d.id == "bgm_flight"
			var walking := d.id == "bgm_sun"
			var door := d.id == "bgm_home"
			if want > d.l_level:
				d.l_level = minf(want, d.l_level + rdt / (0.85 if air else 2.0))
			else:
				var release := 1.35 if door else 2.7 if air or walking else 6.0
				d.l_level = maxf(want, d.l_level - rdt / release)
			var lv := sin(d.l_level * PI / 2.0)
			if absf(lv - d.l_sent) > 0.002:
				d.l_sent = lv
				d.sync.set_sync_stream_volume(1, _db(lv))


## Tests: hold the fight intensity (0..1) that fades in a track's layer; null hands it back to the director.
func set_intensity(x) -> void:
	intensity_override = null if x == null else clampf(float(x), 0.0, 1.0)


# ------------------------------------------------------------------ ducking
## A voice or instrument in the world needs a little space in the mix.
## Refresh while audible. The lease lapses even if its owner unloads.
func give_room(strength: float, ambience := 0.0) -> void:
	_near_bed = 1.0-0.91*clampf(ambience, 0.0, 1.0)
	_near_until = _now() + 0.16
	_near_gain = lerpf(1.0, 0.18, clampf(strength, 0.0, 1.0))


func _update_duck(rdt: float) -> void:
	var m := G.mode
	var mus := 0.45 if m == "menu" else 0.72 if m == "talk" else 1.0
	if _now() < _near_until:
		mus *= _near_gain
	if _now() < stinger_until:
		mus *= 0.3
	var world := 0.45 if m == "menu" else 0.85 if m == "talk" else 1.0
	var lp := 900.0 if m == "menu" else 20000.0
	var cam := _cam()
	var W = G.sys("world")
	if cam != null and W != null and W.has_method("is_water"):
		var c := cam.global_position
		var sea := float(_pget(W, "sea_level", _pget(W, "SEA", 0.0)))
		if c.y < sea - 0.05 and W.is_water(c.x, c.z):
			lp = minf(lp, 550.0)
			world *= 0.8
	var k := 1.0 - exp(-5.0 * rdt)
	var bed := _near_bed if _now() < _near_until else 1.0
	_bed_gain = lerpf(_bed_gain, bed, k)
	duck["music"] += (mus - duck["music"]) * k
	duck["world"] += (world - duck["world"]) * k
	duck["lp"] = exp(log(duck["lp"]) + (log(lp) - log(duck["lp"])) * k)
	var cut := minf(duck["lp"], _lp_max())
	if absf(cut - _lp.cutoff_hz) > _lp.cutoff_hz * 0.01:
		_lp.cutoff_hz = cut


## Optional property of a system or payload: Object property or Dictionary key, `def` when absent.
static func _pget(o, key: String, def = null):
	if o == null:
		return def
	if o is Dictionary:
		return o.get(key, def)
	if o is Object:
		var v = (o as Object).get(key)
		return def if v == null else v
	return def


# ------------------------------------------------------------------ world event hooks
func _hook_events() -> void:
	G.on("settings:changed", func(_p): set_volumes())
	G.on("game:start", func(_p): end_phrase())
	G.on("player:step", func(p):
		var P = G.sys("player")
		var pos = vec(_pget(P, "pos", _pget(P, "global_position")))
		if pos == null:
			return
		var surf := str(_pget(p, "surface", "grass"))
		sfx(step_table.get(surf, "step_grass"), {"pos": pos, "vol": clampf(0.55 + float(_pget(p, "speed", 4.0)) / 16.0, 0.5, 1.1)}))
	G.on("player:healed", func(p):
		if float(_pget(p, "amount", 0.0)) > 0.0:
			sfx("heal", {"pos": _player_pos()}))
	G.on("player:died", func(_p): sfx("player_die", {"pos": _player_pos()}))
	G.on("player:respawn", func(_p): sfx("revive", {"pos": _player_pos(), "vol": 0.7}))
	G.on("item:collected", func(p):
		var k: String = str(_pget(p, "kind", _pget(p, "id", "")))
		var n := "pickup"
		if RegEx.create_from_string("coin|star|dust|money|sen").search(k):
			n = "coin"
		elif k.contains("tear"):
			n = "tear"
		elif RegEx.create_from_string("gem|crystal").search(k):
			n = "pickup_gem"
		ev_sfx(n, {"pos": _pget(p, "pos", _player_pos())}))
	G.on("enemy:killed", func(p): ev_sfx("enemy_die", {"pos": _pget(p, "pos", _pget(_pget(p, "enemy"), "pos"))}))
	G.on("spell:clash", func(p):
		var big: bool = _pget(p, "result") == "big" or bool(_pget(p, "big", false))
		sfx("clash_big" if big else "clash", {"pos": _pget(p, "pos")}))
	G.on("physics:impact", func(p):
		var body = _pget(p, "body")
		var n = IMPACT.get(str(_pget(p, "material", _pget(body, "material", ""))))
		if n == null or _pget(p, "pos") == null:
			return
		var sp := float(_pget(p, "rel_speed", _pget(p, "relSpeed", _pget(p, "speed", 4.0))))
		ev_sfx(n, {"pos": _pget(p, "pos"), "vol": clampf((sp - 3.0) / 10.0, 0.15, 1.0),
			"pitch": clampf(1.3 - float(_pget(body, "mass", 25.0)) / 120.0, 0.75, 1.25)}))
	G.on("prop:broken", func(p):
		var ty := str(_pget(p, "type", "")).to_lower()
		var n := "wood_break"
		for r in PROP_RULES:
			if RegEx.create_from_string(r[0]).search(ty):
				n = r[1]
				break
		ev_sfx(n, {"pos": _pget(p, "pos")}))
	G.on("race:start", func(_p): sfx("taiko_roll", {"vol": 0.8}))
	G.on("race:finish", func(p):
		if not bool(_pget(p, "aborted", false)):   # an abandoned ring course is no fanfare
			sfx("festival", {"vol": 0.8}))
	G.on("checkpoint", func(_p): sfx("checkpoint", {"vol": 0.8}))


func _player_pos():
	var P = G.sys("player")
	return vec(_pget(P, "pos", _pget(P, "global_position")))


# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	if G.params.get("mute") != _mute_key:
		set_volumes()
	var r := minf(0.1, delta)
	_poll_loads()
	_flush_ev()
	# A visible title can precede the element grid and terrain samplers.
	if director and G.booted_ok:
		director.update(r)
	_update_music(r)
	_update_loops(r)
	_update_duck(r)
	_apply_bus_volumes()
	_update_voices()
	_step_preload()
	if _record != null and _now() >= _record_until:
		_finish_record()


func _step_preload() -> void:
	if _preload_q.is_empty() or _now() < _preload_at:
		return
	var loading := 0
	for id in _cache:
		if _cache[id]["state"] == "loading":
			loading += 1
	while loading < 4 and not _preload_q.is_empty():
		var id: String = _preload_q.pop_front()
		if _ensure(id) == "loading":
			loading += 1


## Load these names' (or ids') streams now (e.g. before a boss).
func preload_names(list: Array) -> void:
	for n in list:
		if names.has(n):
			for id in names[n].get("ids", []):
				_ensure(id)
		elif has_asset(n):
			_ensure(n)


# ------------------------------------------------------------------ capture (title render, probes)
## `-- --audio-record=name [--audio-record-s=20]`: record the master output (after the compressor) and save
## .tmp/audio/<name>.wav, then quit. Works headless (the dummy driver mixes in real time).
func _start_record() -> void:
	_record = AudioEffectRecord.new()
	_record.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(_bus["Master"], _record)
	_record.set_recording_active(true)
	_record_until = _now() + float(G.params.get("audio-record-s", "20"))
	print("[audio] recording master → .tmp/audio/%s.wav" % G.params["audio-record"])


func _finish_record() -> void:
	_record.set_recording_active(false)
	var w := _record.get_recording()
	var dir := ProjectSettings.globalize_path("res://.tmp/audio")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.wav" % [dir, G.params["audio-record"]]
	if w:
		w.save_to_wav(path)
	print("[audio] saved %s (%.1f s) %s" % [path, w.get_length() if w else 0.0, JSON.stringify(debug())])
	_record = null
	get_tree().quit()


## RMS / peak of what leaves the master bus (after the compressor), from a lazily added capture effect.
func meter() -> Dictionary:
	if _capture == null:
		_capture = AudioEffectCapture.new()
		_capture.buffer_length = 0.2
		AudioServer.add_bus_effect(_bus["Master"], _capture)
		return {"rms": 0.0, "peak": 0.0}
	var n := _capture.get_frames_available()
	var buf := _capture.get_buffer(n)
	var s := 0.0
	var pk := 0.0
	for f in buf:
		s += f.x * f.x + f.y * f.y
		pk = maxf(pk, maxf(absf(f.x), absf(f.y)))
	return {"rms": sqrt(s / maxf(1.0, n * 2.0)), "peak": pk}


# ------------------------------------------------------------------ debug / instrumentation
func debug(o: Dictionary = {}) -> Dictionary:
	var loaded: Array = []
	var loading := 0
	for id in _cache:
		if _cache[id]["state"] == "ok":
			loaded.append(id)
		elif _cache[id]["state"] == "loading":
			loading += 1
	var loud: Deck = null
	for d: Deck in _decks:
		if loud == null or d.level > loud.level:
			loud = d
	var ds: Dictionary = director.state() if director else {}
	var decks: Array = []
	for d: Deck in _decks:
		decks.append({"mood": d.mood, "id": d.id, "level": snappedf(d.level, 0.001), "target": d.target,
			"playing": d.player != null and d.player.playing, "from": snappedf(d.offset, 0.1),
			"layer": snappedf(d.l_level, 0.01) if d.sync != null else null,
			"at": snappedf(d.player.get_playback_position(), 0.01) if d.player != null else null})
	var loops: Array = []
	for h: AudioLoop in _loops:
		if not h.is_bed:
			loops.append({"name": h.name, "vol": snappedf(h.cur, 0.001), "playing": h.playing})
	var voices: Array = []
	for v in _voices:
		voices.append(v["name"])
	var cur = null
	if loud != null:
		cur = loud.mood if loud.level > 0.001 or loud.target > 0.0 else null
	var out := {
		"muted": muted, "mix_rate": AudioServer.get_mix_rate(), "settings": settings.duplicate(),
		"music": {"current": cur, "target": music_target, "override": override_mood if override_set else "auto",
			"wanted": ds.get("want"), "pending": ds.get("pending"),
			"intensity": snappedf(intensity_override if intensity_override != null else intensity, 0.01), "decks": decks},
		"ambience": ds.get("beds", []), "loops": loops, "playing": _voices.size(), "voices": voices,
		"loaded": loaded.size(), "loading": loading, "loaded_ids": loaded, "errors": _errors.duplicate(),
		"missing_ids": _missing.keys(), "missing_names": _unknown.keys(), "stats": stats.duplicate(true),
		"duck": {"music": snappedf(duck["music"], 0.001), "world": snappedf(duck["world"], 0.001), "lp": roundi(duck["lp"])},
		"env": ds.get("env", {}),
	}
	if o.get("meter", false):
		out["meter"] = meter()
	return out
