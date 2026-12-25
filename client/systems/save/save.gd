extends Node
## save — the journey's persistent state and the player's settings (web src/core/save.js), plus the boot flow
## (web core/boot.js "title -> start"): title → new or continue → every system's start(loaded) → play.
## docs/systems/save.md.
##
##   var sv = G.sys("save")
##   sv.state                      the web G.state: every field of defaultState() (data/gen core.save), plain JSON
##   sv.flags() · sv.get_value(k) · sv.set_value(k, v) · sv.upgrade(id) · sv.ability(id)
##   sv.setting(k, d) · sv.set_setting(k, v) · sv.write_settings()      the web G.settings (defaultSettings())
##   sv.write(silent) · sv.load_save() · sv.reset() · sv.exists() · sv.peek() · sv.erase() · sv.import_web(path)
##   sv.started                    true once a journey runs (web G.started)
##
## Files (web localStorage keys): user://majo_no_tabitabi_episodes_save_v1.json (the state) and
## user://majo_no_tabitabi_settings_v1.json (the settings, kept apart). Writes go to a .tmp file first, then rename; the
## journey before the last write stays as .bak, and a journey that cannot be read is read from there.
## Headless runs, captures (--offscreen) and --autostart / --nosave never write (web: autostart writes no save) and read
## no settings from disk, so tests and captures never touch the player's files; tests that need a real round trip
## point `dir` at a scratch folder and set `disabled = false`.

const SAVE_KEY := "majo_no_tabitabi_episodes_save_v1"
const SETTINGS_KEY := "majo_no_tabitabi_settings_v1"
const AUTOSAVE := 45.0   # seconds of play between quiet autosaves (web AUTOSAVE_MS)
## What a row of a table must be; anything else in it is left out (_row).
const ROWS := {"quests": TYPE_DICTIONARY, "spells": TYPE_FLOAT, "inventory": TYPE_FLOAT, "upgrades": TYPE_FLOAT,
	"abilities": TYPE_BOOL, "stamps": TYPE_BOOL}
const UNWRITTEN := 300.0  # seconds between two words about a disk that takes no save
## desktop-only settings rows (systems/ui/mv_settings.gd) on top of the web defaultSettings()
const DESKTOP_SETTINGS := {"display": "window", "vsync": true, "adaptive": true, "cap60": true, "vibration": true}

const Flow = preload("res://systems/save/flow.gd")
const DayKeys = preload("res://systems/sky/day_keys.gd")

var state: Dictionary = {}
var settings: Dictionary = {}
## nothing is written while true (tests, captures, --autostart, --nosave)
var disabled := false
## settings are written (false in tests / captures unless a test turns it on)
var settings_disk := true
var dir := "user://"
var started := false
var loaded := false          # the running journey came from a save (game:start {loaded})
var quality_stored := false  # a stored settings file named a quality tier (web qualityStored)
var last_write := -1.0       # seconds (real clock) of the last write
var writes := 0
var older := false           # the journey was read from the copy before the last write
var _whole := false          # the journey's file is one that can be read
var _told := -INF            # when she was last told that nothing can be written
var flow: Flow
var _web

var _clock := 0.0
var _autosave_t := 0.0


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var test_run := DisplayServer.get_name() == "headless" or G.params.has("offscreen")
	if test_run and not G.params.has("save"):
		disabled = true
		settings_disk = false
	if G.params.has("autostart") or G.params.has("nosave"):
		disabled = true
	if G.params.has("save-dir"):
		dir = str(G.params["save-dir"]).trim_suffix("/") + "/"
	if OS.has_feature("web"):
		_web = preload("res://systems/save/web.gd").new(self)
	load_settings()
	if _web:
		_web.configure(settings, quality_stored)
	elif preload("res://systems/save/handheld.gd").enabled():
		preload("res://systems/save/handheld.gd").configure(settings, quality_stored)
	elif quality_stored:
		# Save is first in systems.json. The initial selection precedes loading
		# its settings, so resolve the desktop preference before sky and world.
		G.quality = G._pick_quality()
	state = default_state()
	G.on("save:collect", _collect_player)
	flow = Flow.new(self)
	add_child(flow)
	flow.begin.call_deferred()


func _process(dt: float) -> void:
	_clock += dt
	if not started:
		return
	if G.mode == "play":
		state["playTime"] = float(state.get("playTime", 0.0)) + dt
		_autosave_t += dt
		if _autosave_t >= AUTOSAVE:
			_autosave_t = 0.0
			if not disabled:
				write(true)


func _notification(what: int) -> void:
	# the window is closing mid-journey: write it down (web: pagehide / lost context)
	var leaving := what == NOTIFICATION_WM_CLOSE_REQUEST or (what == NOTIFICATION_APPLICATION_PAUSED and OS.has_feature("android"))
	if leaving and started and not disabled and (G.mode == "play" or G.mode == "menu"):
		write(true)


# ---------------------------------------------------------------------------------------------------------------
# defaults (web defaultState() / defaultSettings(), converted into data/gen/core.save.json)

static func default_state() -> Dictionary:
	var d = G.data("core.save", {})
	var s = d.get("defaultState") if d is Dictionary else null
	if s is Dictionary and s.size() > 0:
		return s.duplicate(true)
	return _fallback_state()


static func default_settings() -> Dictionary:
	var d = G.data("core.save", {})
	var s = d.get("defaultSettings") if d is Dictionary else null
	var out: Dictionary = s.duplicate(true) if s is Dictionary and s.size() > 0 else {
		"master": 0.8, "music": 0.6, "sfx": 0.85, "sens": 1.0, "invertY": false, "quality": "high", "shake": true,
		"hints": true, "lang": "zh-CN", "postAO": true, "postBloom": true, "postShafts": true, "look": "soft",
		"cinematic": true, "keys": {}, "sprintMode": "hold", "touch": "auto", "touchSize": 1.0, "touchAlpha": 0.8,
		"touchSens": 1.0, "keep1080": false}
	if preload("res://systems/save/handheld.gd").enabled():
		out["android60"] = false
		out["androidAdaptive"] = true
		out["quality"] = "low"
	out.merge(preload("res://systems/input/trackpad.gd").DEFAULTS)
	for k in DESKTOP_SETTINGS:
		if not out.has(k):
			out[k] = DESKTOP_SETTINGS[k]
	return out


## the web defaultState() when data/gen is absent (same 29 fields, the journey's spawn)
static func _fallback_state() -> Dictionary:
	return {
		"version": 1, "playTime": 0.0,
		"player": {"x": 2220.0, "z": 50.0, "y": null, "yaw": PI, "hp": 100.0, "mana": 100.0},
		"checkpoint": {"id": "home", "x": 2220.0, "z": 50.0},
		"upgrades": {"hp": 0.0, "mana": 0.0, "broom": 0.0, "charm": 0.0, "stamina": 0.0},
		"inventory": {"stardust": 0.0, "dango": 2.0, "moontear": 0.0},
		"spells": {}, "selectedSpell": null, "abilities": {}, "gauge": 0.0, "flags": {}, "spellScars": [],
		"destruction": {}, "quests": {}, "lanterns": {}, "greatLanterns": {}, "collected": {}, "discovered": {},
		"stamps": {}, "defeated": {}, "races": {}, "lore": {}, "elementNotes": {},
		"stats": {"kills": 0.0, "deaths": 0.0, "distance": 0.0},
		"combat": {"cleared": {}, "elites": {}, "seen": {}, "trials": {"best": 0.0, "clears": 0.0}},
		"outfit": "apprentice",
		"wilds": {"lm": {}, "stars": {}, "sighted": {}, "puzzles": {}, "rings": {}, "cairns": {}, "perches": {},
			"seen": {}, "steps": 0.0, "pages": {}},
		"errands": {"list": {}, "keep": {}, "seen": {}},
		"craft": {"sites": {}},
	}


# ---------------------------------------------------------------------------------------------------------------
# the web sanitizeMerge: a stored value replaces a default only when it has the same kind (a hand-edited, damaged or
# old save never puts null or a string where the game expects a table or a number); open tables keep well-formed rows

static func _num(v) -> bool:
	return (v is float and is_finite(v)) or v is int


static func sanitize_merge(base: Dictionary, extra: Dictionary, table := "") -> Dictionary:
	for k in extra:
		var v = extra[k]
		if not base.has(k):
			v = _row(table, v)
			if v != null or table == "":
				base[k] = v   # fields a system added itself (state.story …) are kept as stored
			continue
		var d = base[k]
		if d is Dictionary:
			if v is Dictionary:
				if d.size() > 0:
					sanitize_merge(d, v, str(k))
				else:
					for q in v:
						var row = _row(str(k), v[q])
						if row != null:
							d[q] = row
		elif d is float or d is int:
			if _num(v):
				base[k] = float(v)
		elif d is bool:
			if v is bool:
				base[k] = v
		elif d is String:
			if v is String:
				base[k] = v
		elif d is Array:
			if v is Array:
				base[k] = v
		elif typeof(d) == TYPE_NIL:
			if typeof(v) == TYPE_NIL or v is String or _num(v):
				base[k] = v   # nullable fields (player.y, selectedSpell)
		else:
			base[k] = v
	return base


## A row of `table` as the game can read it, or null.
static func _row(table: String, v):
	match ROWS.get(table, TYPE_NIL):
		TYPE_FLOAT:
			return v if _num(v) else null
		TYPE_BOOL:
			return v if v is bool else v != 0 if _num(v) else null
		TYPE_DICTIONARY:        # a quest: {state, step, vars}
			if not (v is Dictionary and v.get("state") is String):
				return null
			if not _num(v.get("step")):
				v["step"] = 0.0
			if not v.get("vars") is Dictionary:
				v["vars"] = {}
	return v


# ---------------------------------------------------------------------------------------------------------------
# files

func save_path() -> String:
	return dir + SAVE_KEY + ".json"


func settings_path() -> String:
	return dir + SETTINGS_KEY + ".json"


func _read_json(path: String):
	if _web and _web.storage():
		var value = _web.host.read(path.get_file().get_basename())
		return JSON.parse_string(value) if value is String and not value.is_empty() else null
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	return json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null


func _write_text(path: String, txt: String) -> bool:
	if _web and _web.storage():
		return bool(_web.host.write(path.get_file().get_basename(), txt))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("[save] cannot write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	var bytes := txt.to_utf8_buffer()
	var err := OK if f.store_buffer(bytes) else ERR_FILE_CANT_WRITE
	f.close()
	if FileAccess.get_size(tmp) != bytes.size():
		err = ERR_FILE_CANT_WRITE     # a full disk: what stands there stays
	if err == OK:
		if path == save_path() and FileAccess.file_exists(path):
			_move(path, path + (".bak" if _whole else ".broken"))
		err = _move(tmp, path)
	if err != OK:
		push_warning("[save] %s is not written (%s)" % [path, error_string(err)])
	return err == OK


static func _move(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


# ---------------------------------------------------------------------------------------------------------------
# the journey (web G.save)

func exists() -> bool:
	return peek() != null


## The draft used a different wardrobe key. Read either field without unlocking a story outfit.
static func _migrate_outfit(v: Dictionary) -> void:
	if str(v.get("outfit")) == "nightgown":
		v["outfit"] = "voile"
	var story = v.get("story")
	if story is Dictionary and str(story.get("ownOutfit")) == "nightgown":
		story["ownOutfit"] = "voile"


## The stored save without loading it (the title screen). null if none / unreadable. The machine may have stopped in the
## middle of a write: then it is the file that was to follow, or the one before.
func peek():
	var v = _read_json(save_path())
	_whole = v is Dictionary and not v.is_empty()
	older = false
	for spare in [] if _whole or _web else [".tmp", ".bak"]:
		v = _read_json(save_path() + spare)
		older = v is Dictionary and not v.is_empty()
		if older:
			break
	if not (_whole or older):
		return null
	_migrate_outfit(v)
	return v


## A fresh journey in `state`. It knows nothing else than the land as it is: no page about what is new (addenda.gd).
func reset() -> Dictionary:
	state = default_state()
	state.flags["addenda"] = -1
	_world_trial_lake(false)
	return state


## Load the stored save into `state`. false when there is none or it is corrupt (state is left alone then).
func load_save() -> bool:
	var raw = peek()
	if not (raw is Dictionary):
		return false
	state = sanitize_merge(default_state(), raw)
	_world_trial_lake(bool(flags().get("majo_trial_lake", false)))
	return true


## Write `state` now. Emits "save:collect" first so systems stash their live values (her position …).
## silent: no "saved" mark on screen (autosaves, quest steps).
func write(silent: bool = false) -> bool:
	if state.is_empty():
		return false
	G.emit("save:collect", state)
	if disabled:
		return false
	var ok := _write_text(save_path(), JSON.stringify(state, "", false))
	if ok:
		_whole = true
		last_write = _clock
		writes += 1
		_autosave_t = 0.0
		if not silent:
			G.emit("save:done", null)
	elif _clock - _told > UNWRITTEN:
		_told = _clock
		_say("client.save.unwritten", 6.0)
	return ok


func _say(key: String, sec: float) -> void:
	var ui = G.sys("ui")
	if ui and ui.has_method("toast"):
		ui.toast(G.t(key), {"dur": sec})


func erase() -> void:
	_whole = false
	if _web and _web.storage():
		_web.host.erase(SAVE_KEY)
		return
	for spare in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(save_path() + spare):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path() + spare))


## The ui menu calls this before quitting to the title (web resume.clear(): phones only; nothing to clear here).
func clear_resume() -> void:
	pass


## Import a web save: the localStorage value of the web key (the JSON of G.state), or a dump {key: "json string"}
## holding it. Sanitised exactly like a load, then it becomes the client's save (when writing is on). Returns true
## when the file held a journey.
func import_web(path: String) -> bool:
	var v = _read_json(path)
	if v is Dictionary and v.has(SAVE_KEY):
		v = v[SAVE_KEY]
		if v is String:
			v = JSON.parse_string(v)
	if not (v is Dictionary) or not v.has("quests") and not v.has("flags") and not v.has("player"):
		push_warning("[save] %s holds no web journey" % path)
		return false
	_migrate_outfit(v)
	state = sanitize_merge(default_state(), v)
	_world_trial_lake(bool(flags().get("majo_trial_lake", false)))
	if not disabled:
		_whole = _read_json(save_path()) is Dictionary
		_write_text(save_path(), JSON.stringify(state, "", false))
	return true


func _world_trial_lake(on: bool) -> void:
	var w = G.sys("world")
	if w and w.has_method("set_flooded"):
		w.set_flooded(on)


## save:collect — her place, yaw, vitals and clothes (web player.js; the player system has no collector of its own)
func _collect_player(st) -> void:
	var P = G.sys("player")
	if P == null or not (st is Dictionary) or not ("pos" in P):
		return
	var sp: Dictionary = st.get("player", {}) if st.get("player") is Dictionary else {}
	st["player"] = sp
	var p: Vector3 = P.rest_place()
	sp["x"] = snappedf(p.x, 0.01)
	sp["z"] = snappedf(p.z, 0.01)
	sp["y"] = snappedf(p.y, 0.01)
	sp["yaw"] = snappedf(float(P.yaw), 0.001)
	# a journey left on the ground of a lost fight goes on as she would have got up from it (player.gd revive)
	sp["hp"] = snappedf(float(P.max_hp if P.dead else P.hp), 0.1)
	sp["mana"] = snappedf(maxf(P.mana, P.max_mana * 0.6) if P.dead else float(P.mana), 0.1)
	# the bank the water puts her back on, for a save made afloat
	sp["safe"] = [snappedf(P.safe.x, 0.01), snappedf(P.safe.y, 0.01), snappedf(P.safe.z, 0.01)]
	var o = P.get("outfit")
	if o is String and o != "":
		st["outfit"] = o


## The journey begins (flow.gd, before every other system's start): her place, vitals, the autosave clock.
func start(_loaded: bool) -> void:
	_autosave_t = 0.0
	restore_player()


## Put her where the state says (web player start()): place, yaw, vitals; the camera behind her.
func restore_player() -> void:
	var P = G.sys("player")
	if P == null or not P.has_method("teleport"):
		return
	var sp: Dictionary = state.get("player", {}) if state.get("player") is Dictionary else {}
	if P.has_method("recalc_stats"):
		P.recalc_stats()
	P.hp = clampf(float(sp.hp), 1.0, P.max_hp) if _num(sp.get("hp")) else P.max_hp
	P.mana = clampf(float(sp.mana), 0.0, P.max_mana) if _num(sp.get("mana")) else P.max_mana
	P.dead = false
	if P.on_broom:
		P.dismount_broom("start")
	if G.params.has("at"):
		return   # a developer / capture position wins over the save
	var w = G.sys("world")
	var x := float(sp.x) if _num(sp.get("x")) else 2220.0
	var z := float(sp.z) if _num(sp.get("z")) else 50.0
	var land: float = w.height_at(x, z) if w else P.height_at(x, z)
	var at := Vector3(x, float(sp.y) if _num(sp.get("y")) else land, z)
	if w:
		w.reach(at)
		if not _num(sp.get("y")):
			at.y = maxf(land, P.ground_y_at(x, z, land + 1.25))
		at = w.clear_room_spawn(P, at)
	P.put(at)
	P.yaw = float(sp.yaw) if _num(sp.get("yaw")) else 0.0
	var bank = sp.get("safe")
	if P.state == "swim" and bank is Array and bank.size() == 3 and bank.all(_num):
		P.safe = Vector3(float(bank[0]), float(bank[1]), float(bank[2]))
	var cam = G.sys("camera")
	if cam:
		if cam.has_method("set_behind"):
			cam.set_behind(P.yaw)
		if cam.has_method("snap"):
			cam.snap()


# ---------------------------------------------------------------------------------------------------------------
# state helpers (the player, wardrobe, ui and camera call these)

func flags() -> Dictionary:
	if not (state.get("flags") is Dictionary):
		state["flags"] = {}
	return state.flags


func flag(k: String) -> bool:
	return bool(flags().get(k, false))


## web setFlag(): emits "flag:set" {name, value}
func set_flag(k: String, v = true) -> void:
	var cur = flags().get(k)
	if typeof(cur) == typeof(v) and cur == v:
		return
	flags()[k] = v
	G.emit("flag:set", {"name": k, "value": v})


func get_value(k: String, fallback = null):
	return state.get(k, fallback)


func set_value(k: String, v) -> void:
	state[k] = v


func upgrade(id: String) -> int:
	var u = state.get("upgrades", {})
	return int(u.get(id, 0)) if u is Dictionary else 0


func ability(id: String) -> bool:
	var a = state.get("abilities", {})
	return a is Dictionary and bool(a.get(id, false))


## web addItem(): add (or remove) inventory items; emits "inventory:changed" {id, count, delta}
func add_item(id: String, n: int = 1) -> int:
	var inv: Dictionary = state.get("inventory", {})
	state["inventory"] = inv
	inv[id] = maxf(0.0, float(inv.get(id, 0)) + n)
	G.emit("inventory:changed", {"id": id, "count": int(inv[id]), "delta": n})
	return int(inv[id])


func item_count(id: String) -> int:
	return int(state.get("inventory", {}).get(id, 0))


# ---------------------------------------------------------------------------------------------------------------
# settings (web G.settings)

func load_settings() -> Dictionary:
	settings = default_settings()
	quality_stored = false
	if settings_disk:
		var stored = _read_json(settings_path())
		if stored is Dictionary:
			sanitize_merge(settings, stored)
			quality_stored = stored.has("quality")
	return settings


func setting(k: String, fallback = null):
	var v = settings.get(k)
	return fallback if v == null else v


func set_setting(k: String, v) -> void:
	settings[k] = v


## Persist the settings and tell everyone ("settings:changed").
func write_settings() -> void:
	if settings_disk:
		_write_text(settings_path(), JSON.stringify(settings, "", false))
	G.emit("settings:changed", settings)


## What the title shows of the stored save: {player: Vector3, play_time, hour (0..24, of her journey's day)}
func save_info() -> Dictionary:
	var s = peek()
	if not (s is Dictionary):
		return {}
	var sp = s.get("player", {})
	var out := {"play_time": float(s.get("playTime", 0.0)) if _num(s.get("playTime")) else 0.0}
	var fl = s.get("flags")
	var off = fl.get("journey_sun_offset", 0.0) if fl is Dictionary else 0.0
	out["hour"] = DayKeys.hour_at(out.play_time + (float(off) if _num(off) else 0.0))
	if sp is Dictionary and _num(sp.get("x")) and _num(sp.get("z")):
		out["player"] = Vector3(float(sp.x), float(sp.y) if _num(sp.get("y")) else 0.0, float(sp.z))
	return out
