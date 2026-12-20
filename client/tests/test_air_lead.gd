extends RefCounted
## Flight lesson bearing, turn anticipation, gap and authored pause.
const Lead := preload("res://systems/story/kit/air_lead.gd")


func run(t) -> void:
	for fps in [20, 60, 120]:
		_course(t, fps)


func _course(t, fps: int) -> void:
	var dt := 1.0 / fps
	var f := Lead.new()
	var turns := PackedVector3Array([Vector3(0,0,23), Vector3(14,-6,23), Vector3(14,-4,40)])
	var c := {"pts":turns, "i":0, "pos":Vector3.ZERO, "yaw":0.0, "wait":22.0,
		"stops":[0.0,1.5,0.0], "speeds":[14.0,14.0,14.0], "v":{"next":0},
		"speed":0.0, "waiting":false, "stop_t":0.0, "done":false, "moving":false}
	var p := {"pos":Vector3.ZERO,"on_broom":false,"broom":{"flight_t":0.0}}
	f.mount(c,Vector3.ZERO,0.0)
	for i in fps:
		f.fly(c,p,dt,0.0)
	t.ok(c.waiting and not c.moving and c.pos == Vector3.ZERO,"teacher hovers until take-off")
	p.on_broom = true
	p.broom.flight_t = 0.1
	f.fly(c,p,dt,0.0)
	t.ok(c.waiting and c.pos == Vector3.ZERO,"allow time to settle on the saddle")
	p.broom.flight_t = 0.5
	var gaze := -1
	var roll := -1
	var lean := 0.0
	var slowing := 0.0
	var rest := 0
	var distance := 0.0
	for i in fps*10:
		var old: Vector3 = c.pos
		p.pos = old
		f.fly(c,p,dt,float(i)*dt)
		if f.gaze > 0.12 and gaze < 0:
			gaze = i
		if f.bank < -0.12 and roll < 0:
			roll = i
		lean = maxf(lean,f.dip)
		if c.i == 1:
			slowing = maxf(slowing,f.stop)
		if c.i == 2 and c.pos == turns[1]:
			rest += 1
		distance = maxf(distance,old.distance_to(c.pos))
		if c.done:
			break
	t.ok(roll > gaze and gaze >= 0,"look into the bend before the bank")
	t.ok(lean > 0.83 and slowing > 0.55,"dive and brake in advance")
	t.ok(absf(float(rest)*dt-1.5) <= dt*2.1,"keep the stop between the trunks")
	t.ok(distance <= 14.0*dt+0.0021 and c.done and c.pos == turns[2],"continuous motion up to the last point")

	c.pos = Vector3.ZERO
	c.i = 0
	c.done = false
	p.pos = Vector3.ZERO
	f = Lead.new()
	f.mount(c,Vector3.ZERO,0.0)
	for i in fps*4:
		f.fly(c,p,dt,0.0)
	t.ok(c.waiting and c.i == 0 and absf(c.pos.z-22.0) < 0.9 and absf(f.bank) < 0.03,
		"level out at the leash and look back")
	p.pos = turns[2]
	c.v.next = 2
	for i in fps*3:
		f.fly(c,p,dt,0.0)
	t.ok(c.i == 2,"an overtaken guide advances to the last turn without a backtrack")
