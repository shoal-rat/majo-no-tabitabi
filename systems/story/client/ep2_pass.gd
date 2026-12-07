extends RefCounted
## ep2-02 · 山口的风 — the western pass (docs/story/scripts/ep2-02.md).
##   c_e2_waymark  the scratched waymark at the gorge's mouth (its advice: fly low, hide behind the stacks); the gorge's
##                 crosswind runs while the next step does (ep2_stage._wind: harder the higher she flies)
##   c_e2_pool     the still pool at the top: she admires the witch in the water (admit it, or not: ep2_admit)
##   c_e2_ridge    the lookout spur: the first sight of the City of Magic, a camera beat she triggers on the top

const X = preload("res://systems/story/client/ep2_lib.gd")

## the city as seen from the pass: the middle of its towers
const CITY := Vector3(-2165.0, 70.0, -560.0)


static func play(S, step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("gorge")
	match str(step.get("id", "")):
		"c_e2_waymark":
			await X.say("c_e2_waymark_a")
			if ok.call():
				X.coach("coach.gorge", {}, 7.0)
		"c_e2_pool":
			await _pool(S, ok)
		"c_e2_ridge":
			await _ridge(S, ok)


static func _pool(S, ok: Callable) -> void:
	await X.say("c_e2_gorge_end")
	if not ok.call():
		return
	# the view leans over the water: her reflection
	var pc: Vector3 = S.anchor("c_e2_pool")
	var P = X.player()
	var cam = G.sys("camera")
	if cam and P:
		var side: Vector3 = (P.pos - pc)
		side.y = 0.0
		side = side.normalized() if side.length() > 0.1 else Vector3(1, 0, 0)
		cam.cinematic(P.pos + side * 1.2 + Vector3(0, 2.1, 0), pc + Vector3(0, 0.1, 0) - side * 0.6, 1.6)
	var ctx = await X.say("c_e2_pool_a")
	if not ok.call():
		if cam:
			cam.release()
		return
	var me := X.choice(ctx) != 1
	X.lset("admit", "me" if me else "fairy")
	await X.say("c_e2_pool_me" if me else "c_e2_pool_fairy")
	if ok.call():
		await X.say("c_e2_pool_end")
	if cam:
		cam.release()


static func _ridge(S, ok: Callable) -> void:
	var lo: Vector3 = S.anchor("c_e2_lookout")
	var cam = G.sys("camera")
	if cam:
		var to := (CITY - lo)
		to.y = 0.0
		to = to.normalized()
		cam.cinematic(lo + Vector3(0, 2.4, 0) - to * 3.5, CITY, 2.6, "inOut")
	await X.wait(ok, 2.4)
	if ok.call():
		await X.say("c_e2_ridge_a")
	if cam:
		cam.release()
