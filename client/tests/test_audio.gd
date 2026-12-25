extends RefCounted
## systems/audio: buses, the name table and its files, loop points, one-shots, music decks and layers, loops, the
## ambience director, settings, mute, ducking and the event hooks. Audio runs in real time (the headless dummy driver
## mixes like a sound card), so the waits below are real seconds.

var t
var g
var A


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	A = g.sys("audio")
	t.ok(A != null, "audio system registered")
	if A == null:
		return
	check_buses()
	check_table()
	check_loop_points()
	await check_sfx()
	await check_loops()
	await check_music()
	await check_ambience()
	await check_settings_and_duck()
	await check_events()
	await check_phrase()


func wait(s: float) -> void:
	await t.create_timer(s).timeout


## Wait until cond() holds, at most `limit` real seconds. Other Godot runs may load the machine, so frames can be long
## and fixed waits would assume more progress than happened.
## Gives up after `limit` seconds of the game and of the clock: neither keeps step with the other at a fixed frame rate.
func until(cond: Callable, limit: float = 4.0) -> bool:
	var t0 := Time.get_ticks_msec()
	var spent := 0.0
	while not cond.call():
		if spent > limit and Time.get_ticks_msec() - t0 > limit * 1000.0:
			return false
		await t.frames(1)
		spent += t.root.get_process_delta_time()
	return true


## A stand-in system: a Node with the given member lines (the director reads properties by name).
func fake(src: String) -> Node:
	var s := GDScript.new()
	s.source_code = "extends Node\n" + src
	s.reload()
	return s.new()


## Swap a stand-in into G's registry; returns the system it replaced so `unstub` can put it back. The later test
## files run in the same booted game and need the real sky / player.
func stub(name: String, node: Node) -> Node:
	var old: Node = g._systems.get(name)
	g._systems[name] = node
	return old


func unstub(name: String, node: Node, old: Node) -> void:
	if old != null:
		g._systems[name] = old
	else:
		g._systems.erase(name)
	node.free()


## Load these names' streams and wait for them. A first load can take longer than PEND_MAX (0.25 s) while the world
## loads and the common preload share the loader, and the voice is then dropped as late (on purpose, as on the web).
func loaded(list: Array, limit: float = 5.0) -> bool:
	A.preload_names(list)
	return await until(_none_loading.bind(list), limit)


func _none_loading(list: Array) -> bool:
	for n in list:
		for id in A.names[n].get("ids", []):
			if A._cache.get(id, {}).get("state") == "loading":
				return false
	return true


func check_buses() -> void:
	var layout = load("res://default_bus_layout.tres")
	t.ok(layout is AudioBusLayout, "default_bus_layout.tres loads")
	for row in A.BUSES:
		var i := AudioServer.get_bus_index(row["name"])
		t.ok(i >= 0, "bus %s exists" % row["name"])
		if i > 0:
			t.eq(str(AudioServer.get_bus_send(i)), row["send"], "bus %s sends to %s" % [row["name"], row["send"]])
	var comp: AudioEffectCompressor = A._find_effect("Master", "AudioEffectCompressor")
	t.ok(comp != null, "master compressor")
	if comp:
		for k in A.COMP:
			t.ok(absf(float(comp.get(k)) - A.COMP[k]) < 0.001, "compressor %s = %s" % [k, A.COMP[k]])
	t.ok(A._find_effect("World", "AudioEffectLowPassFilter") != null, "world low-pass")
	t.eq(AudioServer.get_mix_rate(), 48000.0, "mixes at 48 kHz (the files' rate)")


func check_table() -> void:
	var raw: Dictionary = g.data("audio.names", {})
	t.ok(raw.has("SFX"), "data/gen/audio.names.json present")
	t.eq(A.names.size(), raw.get("SFX", {}).size() + A.Synth.ACCENTS.size() + A.Synth.PLACES.size(), "web names, local accents and the voices of places resolve without overlap")
	for id: String in A.Synth.PLACES:
		var pcm: AudioStreamWAV = A.Synth.render(id, 24000)
		var data: PackedByteArray = pcm.data
		t.ok(pcm.get_length() > 0.5 and pcm.get_length() < 10.0, "%s lasts %.1f s" % [id, pcm.get_length()])
		t.ok(absi(data.decode_s16(0)) < 40 and absi(data.decode_s16(data.size() - 2)) < 40, id + " begins and ends in silence")
	for n in raw.get("SFX", {}):
		t.ok(A.has(n), "web sound still resolves " + n)
	t.ok(A.names.size() >= 200, "name table has the web's ~217 names (got %d)" % A.names.size())
	t.eq(A.names["ui_confirm"]["key"], "ui_select", "an alias shares its target's cooldown key")
	t.eq(A.names["spark"]["vol"], 0.3, "an alias keeps its own overrides")
	t.eq(A.names["spark"]["ids"], A.names["zap"]["ids"], "an alias plays its target's files")
	var used := {}
	var missing: Array = []
	for n in A.names:
		var e: Dictionary = A.names[n]
		if e.get("ids", []).is_empty():
			t.ok(A.Synth.KINDS.has(e.get("synth", "")), "%s: no files, synth %s exists" % [n, e.get("synth", "?")])
		for id in e.get("ids", []):
			used[id] = true
			if not A.has_asset(id):
				missing.append(id)
		for a in e.get("also", []):
			t.ok(A.names.has(a["name"]), "%s: layer %s exists" % [n, a["name"]])
	for mood in A.music_table:
		used[A.music_table[mood]] = true
	for id in A.music_layers:
		used[A.music_layers[id]] = true
	for b in A.amb_table:
		used[A.amb_table[b]["id"]] = true
	for id in used:
		if not A.has_asset(id) and not missing.has(id):
			missing.append(id)
	t.eq(missing, [], "every asset id in the table has its file under assets/web/audio")
	var unused: Array = []
	for folder in ["music", "ambience", "sfx"]:
		var d := DirAccess.open(A.AUDIO_DIR + folder)
		t.ok(d != null, "assets/web/audio/%s exists (tools/sync-web-assets.sh)" % folder)
		if d == null:
			continue
		for f in d.get_files():
			if f.ends_with(".mp3") and not used.has(f.get_basename()):
				unused.append(f)
	t.eq(unused, [], "every synced audio file is used by a name, mood, layer or bed")
	t.eq(A.step_table.get("crystal"), "step_ice", "surface table carried over")


func check_loop_points() -> void:
	for mood in A.music_table:
		var id: String = A.music_table[mood]
		for track in [id, A.music_layers.get(id, "")]:
			if track == "":
				continue
			var s = load(A.path_of(track))
			if track == "bgm_eclipse":
				t.ok(s is AudioStreamMP3 and not s.loop and absf(s.get_length() - 36.0) < 0.001,
					"the eclipse plays once for exactly the 36 seconds of story time")
				continue
			t.ok(s is AudioStreamMP3 and s.loop, "%s loops" % track)
			if s is AudioStreamMP3:
				t.ok(absf(s.loop_offset - float(A.music_loop.get(id, 0.0))) < 0.001, "%s loops from %s s (score)" % [track, A.music_loop.get(id, 0.0)])
	for b in A.amb_table:
		var id: String = A.amb_table[b]["id"]
		if id.begins_with("amb_"):
			var s = load(A.path_of(id))
			t.ok(s is AudioStreamMP3 and s.loop and s.loop_offset == 0.0, "%s loops from 0" % id)
	for id in A.music_layers:
		var a = load(A.path_of(id))
		var b = load(A.path_of(A.music_layers[id]))
		t.ok(absf(a.get_length() - b.get_length()) < 0.02, "%s and its layer have the same length" % id)
	t.ok(absf(A._wrap_head("bgm_title", 150.0, 145.0) - (float(A.music_loop["bgm_title"]) + 5.0)) < 0.001, "a playhead past the end wraps into the loop region")


func check_sfx() -> void:
	await wait(0.6)   # synth renders on a worker; common sounds preload after 1.5 s
	await loaded(["splash"])   # (the booted world shares the loader: a cold first load can outlast PEND_MAX)
	var v = A.sfx("splash")
	t.ok(v != null and v["name"] == "splash", "sfx('splash') returns a voice")
	t.eq(A.sfx("splash"), null, "the same name inside its cooldown is skipped")
	t.eq(A.sfx("no_such_sound"), null, "unknown names return null")
	t.ok(A.debug()["missing_names"].has("no_such_sound"), "unknown names are listed in debug().missing_names")
	A._unknown.clear()
	await until(func(): return v != null and v["launched"], 3.0)
	t.ok(v["launched"] and v["player"] != null, "the voice started once its stream loaded")
	var tick = A.sfx("ui_text")
	t.ok(tick != null and tick["stream"] is AudioStreamWAV, "ui_text plays the synth tick")
	t.eq(tick["bus"] if tick else "", "UI", "ui names go to the UI bus")
	var vo = A.sfx("voice_effort")
	t.eq(vo["bus"] if vo else "", "Voice", "voice_* names go to the Voice bus")
	A.sfx("stamp")
	t.ok(A.debug()["voices"].has("taiko"), "a name's layers play with it (stamp + taiko)")
	var before: int = A.stats["stolen"]
	# the cap is under test, not the cooldown or how long a voice lasts: six calls in one frame with the cooldown off
	# (calls 0.04 s apart raced the 0.04 s cooldown, and short voices could end before the cap was reached)
	var cd: float = A.names["hit_body"]["cd"]
	A.names["hit_body"]["cd"] = 0.0
	for i in 6:
		A.sfx("hit_body")
	A.names["hit_body"]["cd"] = cd
	t.ok(A._poly.get("hit_body", 0) <= 4, "per-name voice cap (hit_body poly 4)")
	t.ok(A.stats["stolen"] > before, "the oldest voice of a name is stolen at its cap")
	# positional: falloff from the listener, culled beyond the entry's range
	var cam := Camera3D.new()
	g.world_root.add_child(cam)
	cam.make_current()
	await t.frames(2)
	t.ok(A.atten(Vector3(0, 0, -2), 60.0) == 1.0, "full volume within 4 m")
	t.ok(absf(A.atten(Vector3(0, 0, -32), 60.0) - 0.16875) < 0.005, "falloff k²(0.35+0.65k) at mid range (k 0.5 → 0.169)")
	t.eq(A.sfx("explosion", {"pos": Vector3(0, 0, -200)}), null, "out-of-range sounds are culled")
	await loaded(["explosion"])
	var near = A.sfx("explosion", {"pos": Vector3(3, 0, -10)})
	await until(func(): return near != null and near["launched"], 3.0)
	t.ok(near != null and near["player"] is AudioStreamPlayer3D, "positional sounds play on the 3D pool")
	cam.queue_free()
	await t.frames(2)
	A.stop_all()
	await wait(0.1)
	t.eq(A._voices.size(), 0, "stop_all cuts every one-shot")


func check_loops() -> void:
	var h = A.loop("fire_loop", {"vol": 0.5})
	var w = A.loop("swirl_loop")   # a one-shot file looped (sfx_broom_whoosh_loop)
	var d = A.loop("no_such_loop")
	t.ok(d.dummy and not d.playing, "unknown loop names give a dummy handle")
	A._unknown.clear()
	await until(func(): return h.playing and h.cur > 0.3 and w.playing, 4.0)
	t.ok(h.playing and h.cur > 0.3, "loop('fire_loop') plays and glides to its level (%.2f)" % h.cur)
	t.ok(w.playing and w.player.stream.loop, "a one-shot file used as a loop is set to loop")
	h.stop(0.1)
	w.stop(0.1)
	await until(func(): return not A._loops.has(h) and not A._loops.has(w), 3.0)
	t.ok(not A._loops.has(h) and not h.playing, "a stopped loop fades out and is freed")


func check_music() -> void:
	A.music("battle", {"fade": 0.2})
	await until(func(): return _deck("bgm_battle") != null and _deck("bgm_battle").player != null and _deck("bgm_battle").level > 0.99, 4.0)
	var dk = _deck("bgm_battle")
	t.ok(dk != null and dk.player != null and dk.player.playing, "music('battle') plays bgm_battle")
	t.ok(dk != null and dk.sync != null, "a fight track plays with its intensity layer in sync")
	t.eq(A.debug()["music"]["current"], "battle", "debug().music.current")
	A.set_intensity(1.0)
	await until(func(): return dk != null and dk.l_level > 0.99, 6.0)
	t.ok(dk != null and dk.l_level > 0.99, "the layer swells in over ~2 s (%.2f)" % (dk.l_level if dk else -1.0))
	var l0: float = dk.l_level if dk else 0.0
	A.set_intensity(0.0)
	var spent := 0.0   # s of the game
	while dk != null and dk.l_level >= 0.95 and spent < 4.0:
		await t.frames(1)
		spent += t.root.get_process_delta_time()
	var rate: float = (l0 - (dk.l_level if dk else l0)) / maxf(0.001, spent)
	t.ok(dk != null and dk.l_level < 0.95 and rate < 0.2, "the layer ebbs at ≤ 1/6 per second (%.3f/s)" % rate)
	A.set_intensity(null)
	# Hold the incoming stem over an entire crossfade, without blocking
	# the audio driver or relying on a slow machine. No loader tick runs
	# until the real cache entries are restored.
	var saved := {}
	for id in ["bgm_sun", "bgm_sun_steps"]:
		saved[id] = A._cache.get(id)
		A._cache[id] = {"state": "loading"}
	A.music("sun", {"fade": 0.2})
	for i in 4:
		A._update_music(0.1)
	var incoming = _deck("bgm_sun")
	t.ok(dk != null and not dk.dead and dk.level > 0.99, "a cold stream cannot fade out the live deck")
	t.ok(incoming != null and incoming.level == 0.0, "fade starts on audio readiness")
	A._cache["bgm_sun"] = {"state": "ok", "stream": load(A.path_of("bgm_sun"))}
	A._update_music(0.1)
	t.ok(incoming != null and incoming.waiting and incoming.level == 0.0, "wait for the partner stem as well")
	for id in saved:
		if saved[id] == null:
			A._cache.erase(id)
		else:
			A._cache[id] = saved[id]
		A._ensure(id)
	await until(func(): return _deck("bgm_battle") == null and _deck("bgm_sun") != null and _deck("bgm_sun").level > 0.99, 4.0)
	t.ok(_deck("bgm_sun") != null and _deck("bgm_sun").level > 0.99, "crossfade brings sun in")
	t.eq(_deck("bgm_battle"), null, "the old track is gone once faded")
	t.ok(A._resume.has("bgm_battle"), "the stopped track's playhead is remembered")
	# the playhead runs on the sound clock; a quick headless machine puts a second of game time into a sixth of a real one
	await until(func(): return _deck("bgm_sun").player.get_playback_position() > 0.5, 60.0)
	A.music("dusk", {"fade": 0.2})
	await until(func(): return _deck("bgm_sun") == null, 4.0)
	var stored: float = A._resume.get("bgm_sun", {}).get("offset", -1.0)
	A.music("sun", {"fade": 0.2})
	await until(func(): return _deck("bgm_sun") != null and _deck("bgm_sun").player != null, 4.0)
	var sun = _deck("bgm_sun")
	t.ok(stored > 0.3 and sun != null and absf(sun.offset - stored) < 0.01, "an exploring track resumes where it stopped (%.2f s, stored %.2f)" % [sun.offset if sun else -1.0, stored])
	A.music(null, {"fade": 0.2})
	await until(func(): return A._decks.is_empty(), 4.0)
	t.eq(A._decks.size(), 0, "music(null) fades to silence")
	A.music("auto")
	await until(func(): return A.debug()["music"]["current"] == "title", 4.0)
	t.eq(A.debug()["music"]["current"], "title", "music('auto') hands back to the director (title at boot)")


func _deck(id: String):
	for d in A._decks:
		if d.id == id and not d.dead:
			return d
	return null


func _bed(name: String) -> Dictionary:
	for b in A.debug()["ambience"]:
		if b["name"] == name:
			return b
	return {}


func check_ambience() -> void:
	await until(func(): return absf(float(_bed("meadow").get("target", 0.0)) - 0.8) < 0.01, 3.0)
	t.ok(absf(float(_bed("meadow").get("target", 0.0)) - 0.8) < 0.01, "title: the meadow bed at 0.8 (web)")
	var sky := fake("var night := 1.0\nvar weather := {'night': 1.0, 'eclipse': 0.0, 'rain': 0.0}\nvar info := {}\nvar time := 0.0\nvar clock_offset := 0.0\nfunc hour(): return 0.0")
	# the weather system drives the real sky every frame; it pauses while the fake one stands in
	var wx = g._systems.get("weather")
	if wx != null:
		wx.enabled = false
	var sky0 := stub("sky", sky)
	await until(func(): return float(_bed("night").get("target", 0.0)) > 0.79 and float(_bed("meadow").get("target", 0.0)) < 0.01, 3.0)
	t.ok(float(_bed("night").get("target", 0.0)) > 0.79, "a night sky brings the night bed")
	t.ok(float(_bed("meadow").get("target", 0.0)) < 0.01, "and drops the meadow")
	unstub("sky", sky, sky0)
	if wx != null:
		wx.enabled = true
	var pl := fake("var pos := Vector3(0, 0, 0)\nvar yaw := 0.0\nvar dead := false\nvar hp := 100.0\nvar max_hp := 100.0\nvar mana := 100.0\nvar max_mana := 100.0\nvar on_broom := true\nvar speed := 20.0\nvar velocity := Vector3(20, 0, 0)")
	var pl0 := stub("player", pl)
	await until(func(): return float(_bed("broom").get("target", 0.0)) > 0.6, 3.0)
	var broom: float = _bed("broom").get("target", 0.0)
	t.ok(broom > 0.6 and broom < 0.8, "the broom rush follows speed (%.2f at 20 m/s)" % broom)
	t.ok(float(_bed("wind").get("target", 0.0)) > 0.15, "wind rises with broom speed")
	unstub("player", pl, pl0)


func check_settings_and_duck() -> void:
	t.eq(A.settings, {"master": 0.8, "music": 0.6, "sfx": 0.85}, "web default volumes 0.8 / 0.6 / 0.85")
	A.set_volumes({"master": 0.5, "music": 0.25})
	await t.frames(2)
	t.ok(absf(AudioServer.get_bus_volume_db(A._bus["Master"]) - linear_to_db(0.5)) < 0.05, "master follows the setting")
	t.ok(absf(AudioServer.get_bus_volume_db(A._bus["Music"]) - linear_to_db(0.25)) < 0.3, "music follows the setting")
	A.set_volumes()
	await until(func(): return AudioServer.get_bus_peak_volume_left_db(0, 0) > -60.0, 3.0)
	t.ok(AudioServer.get_bus_peak_volume_left_db(0, 0) > -60.0, "sound reaches the master output (%.1f dB)" % AudioServer.get_bus_peak_volume_left_db(0, 0))
	g.params["mute"] = "1"
	await t.frames(3)
	t.ok(A.muted and AudioServer.get_bus_volume_db(A._bus["Master"]) <= -79.0, "mute silences the master")
	g.params.erase("mute")
	await t.frames(3)
	t.ok(not A.muted, "unmute")
	var mode0: String = g.mode
	g.mode = "menu"
	await until(func(): return A.duck["music"] < 0.5 and A.duck["world"] < 0.5 and A.duck["lp"] < 1200, 5.0)
	t.ok(A.duck["music"] < 0.5 and A.duck["world"] < 0.5 and A.duck["lp"] < 1200, "menus duck music and world and close the low-pass (%s)" % str(A.debug()["duck"]))
	g.mode = mode0
	await until(func(): return A.duck["music"] > 0.98, 5.0)
	var sv = A.sfx("stinger_quest")
	await until(func(): return sv != null and sv["launched"] and A.duck["music"] < 0.6, 4.0)
	t.ok(sv != null and sv["launched"], "the stinger plays (preloaded at start; late drops %d)" % A.stats["late"])
	t.ok(A.stinger_until > A._now() and A.duck["music"] < 0.6, "a stinger ducks the music (%.2f)" % A.duck["music"])


func check_phrase() -> void:
	var mode0: String = g.mode
	g.mode = "talk"
	var air := preload("res://assets/story/ep1/over_the_hill.ogg")
	A.phrase(air)
	t.ok(await until(func():return A._backing < 0.1,1.3),"a short phrase takes the foreground")
	var solo: AudioStreamPlayer = A._phrase
	t.ok(solo and solo.bus == &"Music" and solo.playing,"the cue uses the music setting")
	if solo == null:
		g.mode = mode0
		return
	A.set_volumes({"music":0.0})
	await t.frames(3)
	t.ok(AudioServer.get_bus_volume_db(A._bus["Music"]) < -74.0, "music off mutes the foreground and region together")
	A.set_volumes()
	g.mode = "menu"
	await t.frames(4)
	var pos := solo.get_playback_position()
	await wait(0.25)
	t.ok(solo.stream_paused and absf(solo.get_playback_position()-pos)<0.05, "menu waits for the picture")
	g.mode = "talk"
	t.ok(await until(func():return solo.get_playback_position() > pos + 0.06,2.0),"the phrase resumes")
	A.end_phrase(air)
	t.ok(await until(func():return A._backing>0.97,3.0),"the region returns without a seek")
	A.phrase(air)
	g.mode = "title"
	await t.frames(3)
	t.ok(solo.stream==null and not solo.playing, "returning to title closes the cue")
	g.mode = mode0


func check_events() -> void:
	A.stop_all()
	# the listener at the origin, as in check_sfx (the game camera stands at the player's spawn)
	var cam := Camera3D.new()
	g.world_root.add_child(cam)
	cam.make_current()
	await t.frames(2)
	var pl := fake("var pos := Vector3(1, 0, 1)\nvar yaw := 0.0\nvar dead := false\nvar hp := 100.0\nvar max_hp := 100.0\nvar mana := 100.0\nvar max_mana := 100.0\nvar on_broom := false\nvar speed := 0.0\nvar state := 'idle'")
	var pl0 := stub("player", pl)
	g.emit("player:step", {"surface": "stone", "speed": 5.0})
	t.ok(A.debug()["voices"].has("step_stone"), "player:step plays the surface's step")
	var deduped: int = A.stats["deduped"]
	A.sfx("glass", {"pos": Vector3(5, 0, 5)})
	g.emit("prop:broken", {"type": "Pottery", "pos": Vector3(5.5, 0, 5)})
	g.emit("prop:broken", {"type": "ice_block", "pos": Vector3(30, 0, 30)})
	await until(func(): return A.stats["deduped"] > deduped and A.stats["max_per_name"].has("shatter_ice"), 3.0)
	t.eq(A.stats["deduped"], deduped + 1, "an event sound is dropped when its emitter already voiced that spot")
	t.ok(A.stats["max_per_name"].has("shatter_ice"), "prop:broken picks the sound by the prop's type")
	unstub("player", pl, pl0)
	cam.queue_free()
	await t.frames(2)
	t.eq(A.debug()["missing_ids"], [], "no missing files were asked for")
	t.eq(A.debug()["errors"], [], "no load errors")
