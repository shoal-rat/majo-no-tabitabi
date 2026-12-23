extends "res://systems/byways/objective.gd"
## scene — something to stand still for: {at, r = 9 (it begins once she is this near and free), shots: [{eye, look, s, dur = 1.2,
## to? (the camera drifts on to there)}, …], cues?: [{t, sfx?, p?, vol?, pitch?, burst?, toast?}, …], things?: [{fn, arg?, at, face}, …] (there
## as long as it lasts; fn "ghost": the unseen dog as it sits), dlg? (words after it), npc?}. A key or a step cuts it short.

const Lens := preload("res://systems/byways/lens.gd")
const Ghost := preload("res://systems/byways/ghost.gd")

var _on := false
var _i := 0
var _t := 0.0
var _all := 0.0
var _cue := 0
var _late := false             # the words are being said


func enter(_restore: bool) -> void:
	for t in d.get("things", []):
		var n: Node3D = Ghost.make(str(t.arg)) if str(t.fn) == "ghost" else Props.make(str(t.fn), t.get("arg"))
		holder().add_child(n)
		n.global_position = Places.at(t.at, run)
		n.rotation.y = float(t.get("face", 0.0))
		if str(t.fn) == "ghost":
			n.put(n.global_position, float(t.get("face", 0.0)))
			n.play("sit")


func tick(dt: float, near: bool) -> int:
	if _late:
		return 0
	if not _on:
		if near and B.can_talk() and flat_to(place("at")) < num("r", 9.0) and not pl().on_broom:
			_on = Lens.on(Places.at(d.shots[0].eye, run), Places.at(d.shots[0].look, run), pl().pos, float(d.shots[0].get("dur", 1.2)))
		return 0
	_t += dt
	_all += dt
	var cues: Array = d.get("cues", [])
	while _cue < cues.size() and _all >= float(cues[_cue].t):
		_play(cues[_cue])
		_cue += 1
	var s: Dictionary = d.shots[_i]
	if s.has("to"):
		var k := smoothstep(0.0, 1.0, clampf(_t / float(s.s), 0.0, 1.0))
		Lens.along(Places.at(s.eye, run).lerp(Places.at(s.to, run), k), Places.at(s.look, run))
	var cut: bool = Lens.asked(dt) or not Lens.open()
	if _t < float(s.s) and not cut:
		return 0
	_t = 0.0
	_i += 1
	if _i < d.shots.size() and not cut:
		var cam = G.sys("camera")
		cam.cinematic(Places.at(d.shots[_i].eye, run), Places.at(d.shots[_i].look, run), float(d.shots[_i].get("dur", 1.2)))
		return 0
	Lens.off()
	if not d.has("dlg"):
		return 1
	_late = true
	_words()
	return 0


func _play(c: Dictionary) -> void:
	var p := Places.at(c.p, run) if c.has("p") else here()
	if c.has("sfx"):
		B.sfx(str(c.sfx), {"pos": p, "vol": float(c.get("vol", 0.8)), "pitch": float(c.get("pitch", 1.0))})
	if c.has("burst"):
		B.burst(str(c.burst), p, {"scale": 1.0})
	if c.has("toast"):
		B.toast(str(c.toast), run)


func _words() -> void:
	await B.get_tree().process_frame
	await B.say(str(d.dlg), str(d.get("npc", "")), run)
	if not over and not run.closed:
		run.settle(self)


func exit(how: String) -> void:
	if _on and Lens.open():
		Lens.off()
	if _late and how != "done":
		B.hush()


func targets() -> Array:
	return [place("at")]
