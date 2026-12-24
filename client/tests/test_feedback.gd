extends RefCounted
## Exercise gameplay input and accepted damage. No real motor, speaker,
## save file or desktop is needed. Run headless with --only=test_feedback.
var t
var g
var C
var S
var I
var P
var cam
var marks: Array[String] = []
var shots: Array[String] = []
var hud
var mana_at_commit := 0.0


func _cue(e) -> void:
	marks.append(str(e.kind))
	if e.kind == "windup":
		mana_at_commit = P.mana


func _spell(e) -> void:
	if e.caster is String and e.caster == "player":
		shots.append(e.spell + ":" + e.form)


func ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _reset() -> void:
	I.sim_release_all()
	S.clear()
	S._cd.clear()
	C.feedback.clear()
	P.mana = P.max_mana
	marks.clear()
	shots.clear()


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	S = g.sys("spells")
	I = g.sys("input")
	P = g.sys("player")
	cam = g.sys("camera")
	hud = g.sys("ui").scr("hud").aim.cues
	var mode: String = g.mode
	var no_stop: bool = g.params.has("nohitstop")
	var camps: bool = C.camps_enabled
	var state: Dictionary = S.state()
	var spells: Dictionary = state.spells.duplicate()
	var arts: Dictionary = state.abilities.duplicate()
	var sel = S.selected
	var cooldowns: Dictionary = S._cd.duplicate()
	var mana: float = P.mana
	var hp: float = P.hp
	g.mode = "play"
	C.camps_enabled = false
	S.learn_all()
	S.select("ice")
	var origin: Vector3 = P.use_arena()
	P.teleport(origin + Vector3.UP)
	await ticks(36)
	g.on("combat:cue", _cue)
	g.on("spell:cast", _spell)
	await _buttons()
	await _casts()
	await _pad()
	_reset()
	P.use_world()
	await ticks(6)
	await _contacts()
	await _wheel_time()
	await _defend()
	_labels()
	_lens()
	await _sound()
	_reset()
	C.clear()
	C.camps_enabled = camps
	g.off("combat:cue", _cue)
	g.off("spell:cast", _spell)
	if not no_stop:
		g.params.erase("nohitstop")
	state.spells = spells
	state.abilities = arts
	state.selectedSpell = sel
	S._cd = cooldowns
	S._refresh_rows()
	P.hp = hp
	P.mana = mana
	g.mode = mode


func _tap(action: String) -> void:
	I.sim_down(action)
	I.sim_up(action)


func _buttons() -> void:
	_reset()
	_tap("attack")
	await ticks(2)
	t.eq(shots.count("charm:small"), 1, "a short tap between two ticks is not lost")
	t.ok(marks.has("release") and not marks.has("hit"), "a shot into air has release only")
	await ticks(10)
	_tap("attack")
	await ticks(2)
	t.ok(marks.has("queued") and shots.size() == 1, "early tap waits through the cooldown")
	await ticks(12)
	t.eq(shots.count("charm:small"), 2, "tap is honoured exactly once after release")
	_reset()
	I.sim_down("attack")
	await ticks(55)
	I.sim_up("attack")
	await ticks(10)
	t.eq(shots.size(), 3, "hold retains the 3/s cadence, release adds no shot")
	_reset()
	S._cd["charm:small"] = S.time + 0.27
	_tap("attack")
	await ticks(24)
	t.ok(shots.is_empty() and marks == ["denied"], "out-of-window tap gives one refusal and never fires late")
	_reset()
	I.sim_down("guard")
	await ticks(2)
	I.sim_up("guard")
	await ticks(1)
	I.sim_down("guard")
	await ticks(2)
	t.ok(not S.guarding and S.guard_age == INF and marks.has("queued"), "quick re-guard respects recovery")
	await ticks(7)
	t.ok(S.guarding and S.guard_age < 0.08 and shots.count("guard:small") == 2, "held guard raises once and starts a fresh window")
	I.sim_up("guard")
	await ticks(1)
	I.sim_down("guard")
	await ticks(1)
	I.sim_up("guard")
	await ticks(12)
	t.ok(not S.guarding and shots.count("guard:small") == 2, "releasing early cancels the pending shield")


func _casts() -> void:
	_reset()
	S.select("ice")
	S._cd["ice:small"] = S.time + 0.115
	_tap("cast")
	await ticks(2)
	t.ok(marks.has("queued") and P.mana == P.max_mana, "a buffered spell reserves no mana")
	await ticks(7)
	t.ok(marks.has("windup") and shots.is_empty() and is_equal_approx(mana_at_commit, P.max_mana - 12.0), "paid once on acceptance")
	await ticks(8)
	t.eq(shots.count("ice:small"), 1, "quick release once at the crop")
	_reset()
	S._cd["ice:small"] = S.time + 0.115
	_tap("cast")
	await ticks(2)
	S.select("fire")
	await ticks(16)
	t.ok(shots.is_empty() and P.mana == P.max_mana, "element switch cancels the queued release")
	S._cd["fire:small"] = S.time + 0.115
	_tap("cast")
	await ticks(2)
	g.mode = "talk"
	g.mode = "play"
	await ticks(17)
	t.ok(shots.is_empty() and P.mana == P.max_mana, "conversation flushes a queued release")
	_reset()
	I.sim_move(0, -0.65)
	I.sim_down("cast")
	await ticks(44)
	var d: Vector3 = S.aim.dir
	var front := Vector3(sin(P.yaw), 0.0, cos(P.yaw))
	t.ok(front.dot(Vector3(d.x, 0, d.z).normalized()) > 0.94 and front.dot(P.vel) < -0.5,
		"backpedal keeps her facing the aim even beyond the first 550 ms")
	t.ok(S.charging and marks.has("draw") and not marks.has("ready"), "draw precedes a full charge")
	await ticks(16)
	t.ok(marks.count("ready") == 1 and shots.is_empty(), "one full cue while held")
	I.sim_up("cast")
	I.sim_move(0, 0)
	await ticks(9)
	t.ok(shots.is_empty() and marks.has("windup"), "the release still follows the wand gesture")
	await ticks(5)
	t.ok(shots == ["fire:big"] and marks.count("release") == 1, "charged spell leaves within 200 ms of acceptance")
	_reset()
	P.mana = 0.0
	_tap("cast")
	await ticks(10)
	t.ok(marks.has("denied") and not marks.has("release") and S.cooldown("fire") == 0.0, "empty mana has no snap or cooldown")
	_reset()
	S.select("sun")
	I.sim_down("cast")
	await ticks(60)
	t.ok(S.beaming and shots == ["sun:big"], "full sun auto-starts one beam")
	I.sim_up("cast")
	await ticks(3)
	t.ok(not S.beaming and shots.size() == 1, "releasing a beam never queues a quick spell")
	_reset()
	S.cast("charm", "small", {"team": "enemy", "caster": {"pos": P.pos}, "dir": Vector3.UP})
	t.ok(marks.is_empty(), "scripted hostile spells never give local release cues")


func _axis(axis: int, amount: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.device = 0
	motion.axis = axis
	motion.axis_value = amount
	Input.parse_input_event(motion)
	Input.flush_buffered_events()


func _pad() -> void:
	_reset()
	S.select("ice")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.19)
	await ticks(2)
	t.ok(not S.charging, "trigger travel below the dead zone does not start a charge")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.91)
	await ticks(7)
	t.ok(S.charging and I.held("cast"), "left trigger down starts a charge")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await ticks(10)
	t.ok(not S.charging and shots == ["ice:small"], "trigger release fires a single spell")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await ticks(3)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await ticks(6)
	t.eq(shots.count("charm:small"), 1, "right trigger attacks once on a short squeeze")
	t.ok(I._motor_until == 0, "headless tests do not touch any motor")


# Contact sounds and the HUD are coalesced by Feedback._process, once per draw.
# Even a pair of physics ticks can share a frame when the world is loading.
func _contact_frame() -> void:
	await t.process_frame
	await t.physics_frame


func _contacts() -> void:
	g.params["nohitstop"] = true
	var wolf: Foe = C.spawn("wolf", P.pos + Vector3.RIGHT * 7.0, {"hp": 500})
	var stag: Foe = C.spawn("froststag", P.pos + Vector3.RIGHT * 10.0)
	wolf.held = true
	stag.held = true
	_reset()
	wolf.iframes = 0.4
	t.eq(C.damage(wolf, 9, {"source": P}), 0.0, "immune hit pays nothing")
	wolf.iframes = 0.0
	C.damage(wolf, 5, {"source": P, "dot": true})
	C.damage(wolf, 5, {"source": P, "silent_hit": true})
	C.damage(wolf, 5, {"source": P, "kind": "field"})
	C.damage(wolf, 4, {"source": stag})
	await _contact_frame()
	t.ok(marks.is_empty(), "no confirmations for immunity, ticks, silent hits, fields or another foe")
	C.damage(stag, 14, {"source": P, "element": "wind"})
	await _contact_frame()
	t.ok(marks == ["ward"] and hud.hit == "ward", "a standing ward rings without a critical mark")
	marks.clear()
	C.damage(wolf, 12.0, {"source": "player", "kind": "charm", "element": "sun"})
	C.damage(wolf, 35.0, {"source": P})
	C.damage(stag, 100.0, {"source": P, "element": "fire"})
	C.damage(wolf, 9.0, {"source": P})
	await _contact_frame()
	t.ok(marks == ["break"] and hud.hit == "break" and hud.hit_t < 1.0, "strongest result wins in either order")
	t.ok(stag.ward.hp <= 0.0 and not C._stopped, "nohitstop prevents time changes, not feedback")
	C.damage(wolf, 12, {"source": P})
	await _contact_frame()
	t.eq(marks.size(), 1, "a nearby weaker hit cannot erase the break")
	await ticks(7)
	C.damage(stag, 12, {"source": P})
	await _contact_frame()
	t.eq(marks.back(), "weak", "exposed weak point distinct from ward chip")
	await ticks(7)
	C.damage(wolf, 38, {"source": P})
	await _contact_frame()
	t.eq(marks.back(), "heavy", "heavy impact")
	await ticks(6)
	# The first wolf may be staggered and exposed following the heavy blow.
	var other: Foe = C.spawn("wolf", P.pos + Vector3.LEFT * 5.0)
	other.held = true
	C.damage(other, 8, {"source": P, "kind": "beam"})
	await ticks(6)
	C.damage(other, 8, {"source": P, "kind": "beam"})
	await _contact_frame()
	t.eq(marks.count("hit"), 1, "the sustained beam has a separate cadence")
	C.damage(wolf, 900, {"source": P, "force": true})
	await _contact_frame()
	t.eq(marks.back(), "finish", "lethal hit can replace a beam pulse")
	await ticks(22)
	t.ok(hud.hit_t == 1.0, "mark fades in real frame time")
	C.clear()
	g.params.erase("nohitstop")
	var foe: Foe = C.spawn("wolf", P.pos + Vector3.RIGHT * 6.0, {"hp": 150})
	foe.held = true
	C.damage(foe, 12, {"source": P, "element": "sun", "kind": "charm"})
	t.ok(C._stopped and Engine.time_scale < 0.1, "confirmed light shot has a brief beat")
	await ticks(5)
	t.ok(not C._stopped and Engine.time_scale == 1.0, "light beat releases")
	C.clear()


## The wheel opened in a hit-stop or in the breath after a near miss has its own slow time, and the world its pace after it.
func _wheel_time() -> void:
	var wheel = g.sys("ui").scr("wheel")
	g.params.erase("nohitstop")
	var beats := {"a hit-stop": func(): C.hitstop(0.1), "a near miss": func(): C.guardians.dodge_beat(true)}
	for beat in beats:
		beats[beat].call()
		for i in 6:
			await t.process_frame
		t.ok(Engine.time_scale < 0.9, "%s holds time up (%.2f)" % [beat, Engine.time_scale])
		wheel.open_wheel(true)
		for i in 40:
			await t.process_frame
		t.ok(absf(Engine.time_scale - 0.12) < 0.001, "%s: the wheel has its own slow time (%.2f)" % [beat, Engine.time_scale])
		wheel.close_wheel(false)
		for i in 40:
			await t.process_frame
		t.eq(Engine.time_scale, 1.0, "%s: after the wheel time runs on" % beat)


func _defend() -> void:
	_reset()
	g.params["nohitstop"] = true
	P.invuln = 0.0
	P.iframes = 0.0
	P.hp = P.max_hp
	P.yaw = 0.0
	P.guarding = true
	P.take_damage(12.0, {"from": P.pos + Vector3.BACK})
	t.ok(marks == ["block"] and hud.defense == "block", "front guard answers with a shield cue")
	P.iframes = 0.0
	P.invuln = 0.0
	P.take_damage(12.0, {"from": P.pos + Vector3.FORWARD})
	t.ok(marks.back() == "hurt" and hud.incoming.dot(Vector3.FORWARD) > 0.99, "rear hit through guard points back to the source")
	P.guarding = false
	marks.clear()
	P.take_damage(6.0, {"from": P.pos + Vector3.RIGHT, "dot": true})
	t.ok(marks.is_empty(), "burning never claims a direction")
	g.emit("enemy:read", {"parry": true})
	t.eq(hud.defense, "parry", "melee parry cue")
	g.emit("enemy:read", {})
	t.eq(hud.defense, "dodge", "perfect dodge has its own signal")
	g.emit("spell:clash", {"a": "guard", "result": "reflect"})
	t.eq(hud.defense, "parry", "reflect also gets a perfect cue")
	g.mode = "talk"
	t.ok(hud.defense_t == 1.0 and hud.hurt_t == 1.0, "old alerts never reappear after dialogue")
	g.mode = "play"


func _labels() -> void:
	var text = C.ctext
	text.clear()
	var camera: Camera3D = g.camera
	var at := camera.global_position - camera.global_basis.z * 8.0
	var vs := camera.get_viewport().get_visible_rect().size
	text.text(at, "42", {"kind": "dmg", "n": 42.0, "el": "fire", "big": true})
	text.step(0.05)
	var label: Dictionary = text._live.back()
	var xf: Transform2D = label.root.get_global_transform_with_canvas()
	print("[feedback] damage number ", xf.origin, " scale ", xf.y.length(), " viewport ", vs, " control ", text.size)
	t.ok(xf.y.length() > 0.1 and absf(xf.origin.x - vs.x * 0.5) < 1.5 and absf(xf.origin.y - vs.y * 0.5) < vs.y * 0.18,
		"real damage text has a nonzero transform at the aimed point")
	t.ok(label.glyph.position.x + label.glyph.size.x <= label.front.position.x, "element icon clears the number")
	text.clear()
	var foe := Foe.new("wolf", {}, at - Vector3.UP * 1.45, {})
	text.text(at, "51", {"kind": "dmg", "target": foe, "n": 51.0, "el": "ice", "big": true})
	text.text(at, "break", {"kind": "word", "target": foe})
	text.step(0.08)
	var num: Vector2 = text._live[0].root.get_global_transform_with_canvas().origin
	var word: Vector2 = text._live[1].root.get_global_transform_with_canvas().origin
	t.ok(num.x > vs.x * 0.55 and word.x < vs.x * 0.45, "the status and damage flank the nameplate")
	for i in 8:
		text.text(at, str(70 + i), {"kind": "dmg", "target": foe, "n": 70 + i, "big": true})
		text.step(0.04)
	var mask := 0
	var clear := true
	for e in text._live:
		for j in e.lanes:
			var bit: int = 1 << (e.lane + j)
			clear = clear and (mask & bit) == 0
			mask |= bit
	t.ok(clear and text._live.back().text == "77", "saturated crits keep the latest number and never share a row")
	text.clear()
	var stage = g.sys("ui").scr("stage")
	var prev: bool = C.in_combat
	C.in_combat = true
	t.eq(stage._toast_limit(), 2, "combat reserves the lower flank for the incoming attack")
	C.in_combat = false
	t.eq(stage._toast_limit(), 4, "normal toast capacity returns outside combat")
	C.in_combat = prev


func _lens() -> void:
	var old: float = cam._motion
	cam._settings({"shake": false})
	cam.kick(Vector3.RIGHT, 0.3)
	cam.punch(1.0)
	cam._fx_step(0.06)
	t.ok(cam._kick == Vector3.ZERO and cam._punch == 0.0, "camera shake switch disables displacement and FOV punch")
	cam._settings({"shake": true})
	for i in 24:
		cam.kick(Vector3.RIGHT, 0.2)
	cam._fx_step(0.06)
	var single: Vector3 = cam._kick
	t.ok(single.x > 0.03 and single.length() < 0.16, "a crowd cannot stack the camera past its travel cap")
	cam._settings({"shake": false})
	cam._settings({"shake": true})
	for i in 24:
		cam.kick(Vector3.RIGHT, 0.2)
	for i in 6:
		cam._fx_step(0.01)
	t.ok(cam._kick.distance_to(single) < 0.0001, "same impulse at 100 Hz and across a slow frame")
	cam._fx_step(0.25)
	t.ok(cam._kick.length() < 0.012, "a hitch does not explode the spring")
	cam._settings({"shake": old})


func _sound() -> void:
	var audio = g.sys("audio")
	for name in audio.Synth.ACCENTS:
		var pcm = audio._synth_stream(name)
		if name == "martin":
			t.ok(pcm is AudioStreamWAV and not pcm.stereo and absf(pcm.get_length() - 0.348) < 0.001,
				"the two-part bird call comes from one spot on the street")
			if pcm is AudioStreamWAV:
				var samples: PackedByteArray = pcm.data
				t.ok(samples.decode_s16(0) == 0 and samples.decode_s16(samples.size() - 2) == 0, "quiet boundaries on a call")
				for at in [0.014, 0.093, 0.244]:
					var first := int(at * pcm.mix_rate) * 2
					t.ok(samples.slice(first, first + 300).count(0) < 100, "all three strokes in the chirrup")
		elif name == "canopy":
			# A spatial pass has to last long enough to cross the stereo field.
			t.ok(pcm is AudioStreamWAV and not pcm.stereo and absf(pcm.get_length() - 0.48) < 0.001
				and pcm.data.size() == roundi(0.48 * pcm.mix_rate) * 2, "full mono canopy pass at the device rate")
		else:
			if name == "star_clasp":
				t.ok(pcm is AudioStreamWAV and absf(pcm.get_length() - 0.504) < 0.001
					and pcm.data.size() == int(0.504 * pcm.mix_rate) * 4, "glass hangs over the click of the pin")
			elif name == "rose_chime":
				# A sustained note, not a short impact. Preserve the decay of
				# both reeds at the native rate, including on phone speakers.
				t.ok(pcm is AudioStreamWAV and absf(pcm.get_length() - 0.825) < 0.001
					and pcm.data.size() == int(0.825 * pcm.mix_rate) * 4, "full stereo wind rose chime")
			else:
				t.ok(pcm is AudioStreamWAV and pcm.get_length() < 0.34 and pcm.data.size() > 1000, "short baked voice " + name)
			if not pcm is AudioStreamWAV:
				continue
			t.ok(pcm.stereo, "local reflections are ready for " + name)
			var data: PackedByteArray = pcm.data
			var mono := 0.0
			var side := 0.0
			var peak := 0.0
			var tail := 0.0
			for i in range(0, data.size(), 4):
				var l := float(data.decode_s16(i))
				var r := float(data.decode_s16(i + 2))
				if i > data.size() * 0.7:
					tail = maxf(tail, absf(l + r))
				mono += (l + r) * (l + r)
				side += (l - r) * (l - r)
				peak = maxf(peak, maxf(absf(l), absf(r)))
			if name in ["rose_chime", "star_clasp"]:
				t.ok(tail > 100.0 and tail < peak * 0.22, "a quiet, audible release after the strike")
			t.ok(side > 0.0 and mono > 4.0 * side, "distinct stereo field survives a mono phone " + name)
			t.ok(peak >= 26000 and peak < 26300, "consistent rendered headroom " + name)
			t.ok(data.decode_u32(0) == 0 and data.decode_u32(data.size() - 4) == 0, "no edge discontinuity " + name)
	await ticks(2)
