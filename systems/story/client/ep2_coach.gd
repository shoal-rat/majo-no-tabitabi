extends RefCounted
## ep2-12 · 不倒的瓶子 — Fran's lesson passed on (docs/story/scripts/ep2-12.md).
##   c_e2_coach  after the web wrists: she steps back and coaches three more tries by what she tells Saya before each.
##               Each try has one fault (over the bottle, too soft, wide of it) and one right word for it; Saya's gust
##               follows the word: the right one rattles the bottle (it never falls), any other repeats the fault.
##               Ledger ep2_coach: how many rattled (0..3).

const X = preload("res://systems/story/client/ep2_lib.gd")

## per try: the fault before the word, and what each of the three words makes of it (the first is right)
const TRIES := [
	{"dlg": "c_e2_coach_r1", "fault": "over", "after": ["good", "over", "over"]},
	{"dlg": "c_e2_coach_r2", "fault": "weak", "after": ["good", "weak", "weak"]},
	{"dlg": "c_e2_coach_r3", "fault": "wide", "after": ["good", "wide", "wide"]},
]


static func play(S, _step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	await X.say("c_e2_coach_a", {"npc": "saya"})
	if not ok.call():
		return
	var good := 0
	for i in TRIES.size():
		var tr: Dictionary = TRIES[i]
		X.coach("coach.round", {"n": i + 1}, 2.5)
		var r := await X.say(str(tr.dlg), {"npc": "saya"})
		if not ok.call():
			return
		var ch := clampi(X.choice(r), 0, 2)
		var out: String = tr.after[ch]
		await _gust(S, ok, stg, out)
		if not ok.call():
			return
		X.coach("coach." + ("rattle" if out == "good" else out), {}, 3.0)
		if out == "good":
			good += 1
		await X.say("c_e2_coach_good" if out == "good" else "c_e2_coach_bad", {"npc": "saya"})
		if not ok.call():
			return
	X.lset("coach", good)
	await X.say("c_e2_coach_end", {"npc": "saya"})


## Saya's gust from her wand toward the bottle: puffs along the line, bent by the fault; a good one rattles the bottle.
static func _gust(S, ok: Callable, stg, out: String) -> void:
	var C = G.sys("cast")
	var fx = G.sys("fx")
	var beats = S.get("beats") if S else null
	var bottle = beats.bottle() if beats and beats.has_method("bottle") else null
	var target: Vector3 = (bottle as Node3D).global_position + Vector3(0, 0.18, 0) if bottle else S.anchor("bottle") + Vector3(0.4, 3.3, 0)
	var from: Vector3 = S.anchor("c_e2_coachSaya") + Vector3(0, 1.3, 0)
	var sp = C.pos_of("saya") if C else null
	if sp is Vector3:
		from = sp + Vector3(0, 1.3, 0)
	if C and C.has_method("gesture"):
		C.gesture("saya", "cast_throw")
	var end := target
	var reach := 1.0
	match out:
		"over":
			end = target + Vector3(0, 3.2, 0) + (target - from).normalized() * 3.0
		"weak":
			reach = 0.55
		"wide":
			var side := (target - from).cross(Vector3.UP).normalized()
			end = target + side * 2.6
	var n := 6
	for k in n:
		if not ok.call():
			return
		var t := float(k + 1) / float(n) * reach
		var p := from.lerp(end, t)
		if fx:
			fx.burst("hit_wind", p, {"scale": 0.35 + 0.25 * t * (0.4 if out == "weak" else 1.0)})
		await G.get_tree().create_timer(0.09).timeout
	if out == "good" and bottle:
		# the rattle: a fast wobble that settles; it never falls
		var t := 0.0
		while t < 1.4 and ok.call():
			t += G.get_process_delta_time()
			(bottle as Node3D).rotation.z = sin(t * 26.0) * 0.16 * (1.0 - t / 1.4)
			await G.get_tree().process_frame
		(bottle as Node3D).rotation.z = 0.0
		X.sfx("glass", target, 0.5, 1.5)
	await X.wait(ok, 0.5)
