extends RefCounted
## Speech must never hold a conversation open, change an authored target,
## or leave the listening actor moving their mouth.
const Reading := preload("res://actors/line_reading.gd")


func _eyes(t) -> void:
	for fps in [20, 30, 60, 120]:
		var full := 0
		for i in range(1, fps):
			var value := Actor.eyelid(float(i) / float(fps))
			if value > 0.999:
				full += 1
		t.ok(full > 0 and full < fps * 0.09, "brief complete closure at %d Hz" % fps)
	t.ok(Actor.eyelid(0.0) == 0.0 and Actor.eyelid(0.046) > Actor.eyelid(Actor.BLINK_END - 0.046)
		and Actor.eyelid(0.35) == 0.0, "eyelids open more slowly than they shut")
	var hold := ActorPose.fixation(0.66, 1.75, true)
	t.ok(hold == ActorPose.fixation(1.13, 1.75, true) and hold.y > ActorPose.fixation(0.95, 4.0, true).y,
		"hold still on a partner's eye and scale the jump with distance")
	t.ok(ActorPose.fixation(1.87, 0.9, true).x > 0.0 and ActorPose.fixation(1.87, 0.9, false).x == 0.0
		and ActorPose.fixation(4.0, 0.9, true) == Vector2.ZERO, "the listener checks the mouth once, then settles")


func run(t) -> void:
	_eyes(t)
	var line := "你愿意和我一起去吗？……那就走吧。"
	var a := Reading.new(line)
	var b := Reading.new(line)
	t.ok(Reading._phones.size() > 1600 and Reading._phones.get("妈", -1) == 8, "shipped labial and vowel table")
	var same := true
	var breaths := 0
	var voiced := 0
	for j in 94:
		a.advance(0.05)
		for _sub in 3:
			b.advance(1.0 / 60.0)
		var total := 0.0
		for i in 5:
			same = same and absf(a.weights[i] - b.weights[i]) < 0.0001
			total += a.weights[i]
		if total > 0.1:
			voiced += 1
		if a.breath:
			breaths += 1
			t.ok(total == 0.0, "a breath closes the mouth")
		same = same and total >= 0.0 and total <= 0.55
	t.ok(same and voiced >= 20, "bounded articulation, same pose at 20 and 60 fps")
	t.eq(breaths, 1, "adjacent punctuation makes one thought break")
	t.ok(not a.advance(4.0) and not Reading.new("……").advance(0.0), "idle after a hitch or a silent line")
	a = Reading.new("妈妈")
	a.advance(0.082)
	t.eq(a.weights[0], 0.0, "closed at m onset")
	# At the crest, before closing for the next m.
	a.advance(0.065)
	t.ok(a.weights[0] > 0.48, "opens into the vowel")
	await t.boot()
	var g = t.root.get_node("G")
	var p = g.sys("player")
	var story = g.sys("story").dialogue
	var d = g.sys("ui").scr("dialogue")
	g.mode = "play"
	await p.set_outfit("apprentice", true)
	await t.frames(3)
	var actor = p.actor
	# A previous scene may leave an authored frown, a smile or a wink
	# easing out. Begin the isolated lid test with neutral expressions.
	actor.clear_expressions()
	for key in ["joy","fun","angry","sorrow","blink_l","blink_r"]:
		actor._face_w[key] = 0.0
	actor._blink_ph = 0.074
	actor._blink_t = 3.0
	actor._face_w.joy = 1.0
	t.eq(actor._auto_blink(0.01), 0.0, "full smile closes its own lids")
	actor._face_w.joy = 0.0
	actor._face_w.blink_l = 1.0
	t.eq(actor._auto_blink(0.01), 0.0, "no double closure over an authored wink")
	actor._face_w.blink_l = 0.0
	t.eq(actor._auto_blink(0.01), 1.0, "the unoccupied lid still closes")
	actor._auto_blink(0.4)
	t.eq(actor._blink_ph, -1.0, "a hitch cannot leave a blink stuck")
	var done := {"v": false}
	var perform := func():
		await story.play([{who = "elaina", text = line}, {who = "narrator", text = line},
			{who = "elaina", text = "妈妈", choices = [{text = "好"}]}], {cam = false})
		done.v = true
	perform.call()
	await t.frames(8)
	t.ok(actor.pose.speaking and actor._reading != null and not done.v, "live speaker")
	var high := 0.0
	for j in 12:
		await t.frames()
		for key in Reading.MOUTHS:
			high = maxf(high, actor._face_mesh.get_blend_shape_value(actor._face_idx[key]))
	t.ok(high > 0.24, "the rendered face moves")
	d._advance()
	t.ok(actor._reading == null and d.cur != null and d.cur.done, "tap to reveal closes immediately")
	d._advance()
	await t.frames(2)
	t.ok(actor._reading == null and not actor.pose.speaking, "narration is silent")
	d._advance()
	if not actor.pose.speaking:
		d._advance()
	await t.frames(11)
	t.ok(actor._reading == null and d.cur != null and d.cur.done and not done.v, "wait quietly for the player")
	story.reset()
	await t.frames(2)
	t.ok(done.v and actor._reading == null and not actor.pose.speaking, "reset releases the actor")
	actor.set_expression("o", 0.72, 60.0)
	await t.frames(8)
	actor.begin_reading(line)
	await t.frames(9)
	t.ok(absf(actor._face_mesh.get_blend_shape_value(actor._face_idx.o) - 0.72) < 0.01 and
		actor._face_mesh.get_blend_shape_value(actor._face_idx.i) < 0.001, "authored vowel wins")
	actor.end_reading()
	actor.clear_expressions()
	perform.call()
	await t.frames(4)
	story.reset()
	await t.frames(3)
	t.ok(actor._reading == null and not actor.pose.speaking, "an abort mid-syllable drops the track")
	await t.settle_crowds()
