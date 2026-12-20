extends RefCounted
## A short, interruptible lesson. Her hum, the ink on the card and the
## judgement window use the same downbeat. A late tap still counts.
const Hum := preload("res://assets/story/ep1/porch_hum.ogg")
const Tap := preload("res://assets/story/ep1/porch_tap.ogg")
const PERIOD := 0.72
const WINDOW := 0.16
const VOICE_DB := -2.0
const REST_AT := Vector3(0, 0, -0.674)
const COUNT := 8

var stage
var centre := Vector3.ZERO
var n := 0
var good := 0
var last_beat := -1
var mask := 0
var elapsed := 0.0
var hit_time := 10.0
var playing := false
var _voices: AudioStreamPlayer
var _tap: AudioStreamPlayer
var _latency := 0.0
var _head := 0.0
var _lock := false
var _span := 0.0
var _heard := 0.0
var _glanced := false
var _hands := preload("res://systems/story/client/porch_gesture.gd").new()


## The calendar is a scene cut. Check the real capsule beside the seat
## before blocking the two actors there. Never move a rider or an absent
## player. Nothing latches controls, even during the last beat.
static func by_the_seat(b) -> bool:
	var p = b.P()
	if not (p is PlayerSystem) or not p.grounded or p.dead or p.on_broom or not p.body:
		return false
	var at: Vector3 = b.place("c_e1_porch")
	if p.pos.distance_squared_to(at) > 11.6:
		return false
	var mark := at + REST_AT
	var floor_y: float = p.ground_y_at(mark.x, mark.z, mark.y + 0.26)
	if absf(floor_y - mark.y) > 0.075:
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = p.radius
	shape.height = p.height
	q.shape = shape
	q.transform.origin = Vector3(mark.x, floor_y + p.height * 0.5 + 0.024, mark.z)
	q.collision_mask = p.body.collision_mask
	q.exclude = [p.body.get_rid()]
	if not p.body.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		return false
	p.teleport(mark)
	p.yaw = 0.0
	return true


func _source(stream: AudioStream, bus: StringName) -> AudioStreamPlayer:
	var source := AudioStreamPlayer.new()
	source.stream = stream
	source.bus = bus
	stage.add_child(source)
	return source


func start(b) -> void:
	stage = b
	centre = b.place("c_e1_porch")
	playing = true
	_voices = _source(Hum, &"Voice")
	_voices.volume_db = VOICE_DB
	_tap = _source(Tap, &"Sfx")
	_tap.max_polyphony = 3
	_latency = clampf(AudioServer.get_output_latency(), 0.0, 0.23)
	_voices.play()
	_card()
	_hands.start(b, centre)


func _card() -> void:
	stage.coach({"task": G.t("story.ep1.task.hum"), "n": n, "of": COUNT, "rhythm": self})


func phase() -> float:
	return fposmod(elapsed, PERIOD) / PERIOD


func pulse() -> float:
	var u := phase()
	return maxf(0.0, 1.0 - minf(u, 1.0 - u) * 5.0)


func judge() -> bool:
	if not playing or n >= COUNT:
		return false
	var beat := roundi(elapsed / PERIOD)
	# Count all eight inputs. One beat can earn a single accent.
	var matched := absf(elapsed - beat * PERIOD) < WINDOW and beat > last_beat
	if matched:
		last_beat = beat
		good += 1
		mask |= 1 << n
	n += 1
	hit_time = 0.0
	return matched


func tap() -> void:
	if not playing or n >= COUNT:
		return
	var matched := judge()
	_tap.pitch_scale = (1.055 if n % 2 == 1 else 0.957) * (1.029 if matched else 1.0)
	_tap.volume_db = -2.0 if matched else -4.1
	_tap.play()
	_hands.tap(n, matched)
	_card()


## Use the audible playhead when the backend exposes it. Unwrap the
## loop before subtracting output latency. The menu pauses both clocks.
## With no moving cursor (e.g. suspended Web Audio) keep a silent pulse.
func _advance(dt: float, cursor: float, after_mix: float) -> void:
	var duration := PERIOD * 16.0
	var change := wrapf(cursor - _head, -duration * 0.5, duration * 0.5)
	_head = cursor
	_span += dt
	_heard += change
	if _span >= 0.23:
		_lock = _heard > _span * 0.63 and _heard < _span * 1.65
		_heard = 0.0
		_span = 0.0
	if not _lock:
		elapsed += dt
		return
	var audible := cursor + clampf(after_mix, 0.0, 0.045) - _latency
	# A mixer may hold one buffer or catch up several at once. The
	# marker can hold too, but must never reverse or skip a full bar.
	var step := wrapf(audible - elapsed, -duration * 0.5, duration * 0.5)
	elapsed += clampf(step, 0.0, maxf(0.06, dt * 1.65))


func tick(dt: float) -> void:
	if not playing:
		return
	var paused := G.mode != "play"
	if _voices.stream_paused != paused:
		_voices.stream_paused = paused
		_tap.stream_paused = paused
	if paused:
		return
	_advance(dt, _voices.get_playback_position(), AudioServer.get_time_since_last_mix())
	hit_time += dt
	var p = stage.P()
	var distance: float = centre.distance_to(p.pos) if p else INF
	var near := 1.0 - smoothstep(3.0, 10.0, distance)
	var audio = G.sys("audio")
	if audio and near > 0.05 and audio.settings.sfx > 0.001:
		audio.give_room(near)
	var gain := minf(1.0, near + 0.0001)
	if n == COUNT:
		gain *= 1.0 - smoothstep(0.04, 0.27, hit_time)
	_voices.volume_db = VOICE_DB + linear_to_db(maxf(gain, 0.0001))
	_hands.tick(dt, pulse())
	if not _glanced and elapsed >= 0.034:
		_glanced = true
		_hands.frame()


func stop() -> void:
	if not playing:
		return
	playing = false
	_hands.clear()
	if _glanced and is_instance_valid(G.sys("camera")):
		G.sys("camera").end_glance()
	for source in [_voices, _tap]:
		if is_instance_valid(source):
			source.stop()
			source.queue_free()
