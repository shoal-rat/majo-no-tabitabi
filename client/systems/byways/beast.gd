extends Node3D
## beast — an animal that belongs to a byway: a body from the creature models with its own clips, that stands, grazes,
## walks over the ground to where it is told (go), and turns its head to nobody. Beast.make(kind) · play(clip, speed) ·
## go(p, v, clip) · face(p) · tick(dt). One hidden step at a time: no brain, whoever owns it says what it does.

const Places := preload("res://systems/byways/places.gd")
const DIR := "res://assets/web/models/"
const KINDS := {
	"stag": {"file": "sculpt/stag_frost.glb", "look": "sculpt_froststag", "k": 1.05, "stride": 1.5,
		"clips": {"idle": "Idle", "low": "Idle_Headlow", "eat": "Eating", "walk": "Walk", "run": "Gallop", "leap": "Gallop_Jump", "shake": "Idle_HitReact_Left"}},
	"dog": {"file": "refined/ani_dog.glb", "look": "ani_dog", "k": 1.1, "stride": 1.4,
		"clips": {"idle": "Idle", "low": "Idle_2_HeadLow", "sit": "Idle_2", "eat": "Eating", "walk": "Walk", "run": "Gallop", "leap": "Gallop_Jump", "bark": "Attack"}},
}

var kind := ""
var body: Node3D
var yaw := 0.0
var speed := 0.0
var moving := false
var _ap: AnimationPlayer
var _clips: Dictionary = {}
var _now := ""
var _goal := Vector3.INF
var _v := 1.2
var _gait := "walk"
var _look := Vector3.INF


static func make(which: String) -> Node3D:
	var b = load("res://systems/byways/beast.gd").new()
	b._body(which)
	return b


func _body(which: String) -> void:
	kind = which
	name = "Beast_" + which
	var K: Dictionary = KINDS[which]
	body = (load(DIR + str(K.file)) as PackedScene).instantiate()
	Look.apply(body, str(K.look), {"creature": true})
	body.scale = Vector3.ONE * float(K.k)
	add_child(body)
	_ap = body.find_child("AnimationPlayer", true, false)
	for st in K.clips:
		for n in _ap.get_animation_list():
			if n == K.clips[st] or n.ends_with("|" + K.clips[st]):
				_clips[st] = n
				break
	play("idle")


## What hangs on a bone (a scarf, a thorn), given in the model's own space at rest.
func wear(n: Node3D, bone: String, at: Transform3D) -> Node3D:
	return hang(body, n, bone, at)


static func hang(model: Node3D, n: Node3D, bone: String, at: Transform3D) -> Node3D:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var i := sk.find_bone(bone)
	var hook := BoneAttachment3D.new()
	sk.add_child(hook)
	hook.bone_idx = maxi(i, 0)
	hook.add_child(n)
	n.transform = sk.get_bone_global_rest(maxi(i, 0)).affine_inverse() * at
	return hook


func play(clip: String, k := 1.0, once := false) -> void:
	if _ap == null or not _clips.has(clip):
		return
	_ap.speed_scale = k
	if _now == clip and not once:
		return
	_now = clip
	_ap.get_animation(_clips[clip]).loop_mode = Animation.LOOP_NONE if once else Animation.LOOP_LINEAR
	_ap.play(_clips[clip], 0.25)
	if once:
		_ap.seek(0.0)


func put(p: Vector3, y: float) -> void:
	global_position = p
	yaw = y
	rotation.y = y
	_goal = Vector3.INF
	moving = false


func go(p: Vector3, v := 1.2, gait := "walk") -> void:
	_goal = p
	_v = v
	_gait = gait
	moving = true


func face(p: Vector3) -> void:
	_look = p


func halt(clip := "idle") -> void:
	_goal = Vector3.INF
	moving = false
	play(clip)


## One step. `ground` false: it floats or swims, whoever owns it says at what height.
func tick(dt: float, ground := true) -> void:
	var p := global_position
	var want := 0.0
	if _goal != Vector3.INF:
		var gap := Vector2(_goal.x - p.x, _goal.z - p.z)
		if gap.length() < maxf(0.25, speed * 0.12):
			_goal = Vector3.INF
			moving = false
			play("idle")
		else:
			want = _v
			var way := atan2(gap.x, gap.y)
			yaw = rotate_toward(yaw, way, dt * (2.4 + _v * 0.35))
			play(_gait, _v / float(KINDS[kind].stride) if _gait == "walk" else clampf(_v / 7.0, 0.6, 1.3))
			want *= maxf(0.15, cos(angle_difference(yaw, way)))
	elif _look != Vector3.INF:
		var to := atan2(_look.x - p.x, _look.z - p.z)
		if absf(angle_difference(yaw, to)) > 0.35:
			yaw = rotate_toward(yaw, to, dt * 1.6)
	speed = lerpf(speed, want, 1.0 - exp(-dt * 5.0))
	if speed > 0.02:
		p += Vector3(sin(yaw), 0, cos(yaw)) * speed * dt
	if ground:
		var W = G.sys("world")
		var h: float = W.height_at(p.x, p.z) if W else p.y
		p.y = h if absf(p.y - h) > 3.0 else lerpf(p.y, h, 1.0 - exp(-dt * 12.0))
	global_position = p
	rotation.y = yaw
