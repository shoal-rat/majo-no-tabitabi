extends RefCounted
## ep2-07 · 前台的少女 — the empty front desk (docs/story/scripts/ep2-07.md).
##   c_e2_deskBell  a lit candle beside a brass bell (if chapter one showed the scorch mark at home, it reminds her of
##                  it: ep1_scorch); she rings, nobody comes; she rings again, something under the counter bumps its
##                  head and a black cloak's corner withdraws; what she says to it (ledger ep2_calm: 1 | 2 | 3). The
##                  web's lodge follows: the girl comes out from under the counter and turns into the clerk.

const X = preload("res://systems/story/client/ep2_lib.gd")


static func play(S, _step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("inn")
	var bell: Vector3 = S.anchor("c_e2_bell")
	await X.say("c_e2_deskBell_a")
	if not ok.call():
		return
	await X.say("c_e2_deskBell_scorch" if bool(X.ep1("scorch", false)) else "c_e2_deskBell_plain")
	if not ok.call():
		return
	# she rings it herself, twice
	if not await X.press(ok, bell, "c_e2_bell", {"radius": 2.4, "priority": 12}):
		return
	X.sfx("bell_small", bell, 0.8, 1.6)
	await X.say("c_e2_deskBell_ring1")
	if not ok.call():
		return
	if not await X.press(ok, bell, "c_e2_bellAgain", {"radius": 2.4, "priority": 12}):
		return
	X.sfx("bell_small", bell, 0.8, 1.6)
	if not await X.wait(ok, 0.25):
		return
	X.sfx("bell_small", bell, 0.8, 1.7)
	var ctx = await X.say("c_e2_deskBell_ring2")
	if not ok.call():
		return
	var k := clampi(X.choice(ctx), 0, 2) + 1
	X.lset("calm", k)
	await X.say("c_e2_deskBell_calm%d" % k)
