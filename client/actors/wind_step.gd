extends RefCounted
## The dodge: a step on the wind. She drops her weight, turns a shoulder into the way and a gust carries her low over the ground on
## her feet, toes just off the grass, one hand on her hat and the other arm behind her; when it lets go she catches herself on bent
## knees and comes up. The pose lies over the standing clip that the table still calls "Roll" (clip_lib.gd UPRIGHT), after every other
## layer. Her way is taken in her own frame (+z ahead): she is carried ahead, back or to either side with her face where it looked.
## Both legs keep together and her clothes are pressed round them (`press`: lap_drape.gd, voile_drape.gd) until she stands.

const CARRIED := 0.36                  # s in the wind (player.gd DODGE_TIME)
const INTO := 0.055                    # s into the pose
const OUT := Vector2(0.39, 0.66)       # s: out of it again
const TURN := 0.80                     # rad: how far the hips turn a shoulder into the way …
const TWIST := 0.38                    # … how much further the chest …
const LOOK := 1.05                     # … and how far the head turns back to what she looked at
const LOW := 0.120                     # m the hips drop (her hips stand at 0.80 m)
const LEAN := 0.40                     # rad the trunk leans into the way

var w := 0.0                           # how much of the pose lies over the clip
var press := 0.0                       # how close the wind holds her clothes round her legs
var trail := Vector3.ZERO              # m, her frame: where the hem lags behind the legs, and swings out when she stops
var _age := 9.0
var _way := Vector3.BACK
var _lead := 1.0                       # the shoulder that goes first: +1 left, -1 right
var _whip := 0.0                       # rad: where her body still faced when the wind took her
var _hold := 0.0                       # 0: something else took her over
var _bones := PackedInt32Array()


## way: level, in her own frame. whip: how far off her old facing is from the new one.
func begin(way: Vector3, whip := 0.0) -> void:
	_way = Vector3(way.x, 0.0, way.z).normalized() if way.length_squared() > 1e-6 else Vector3.BACK
	_lead = -1.0 if _way.x < -0.707 else 1.0
	_whip = whip
	_age = 0.0
	_hold = 1.0


func advance(state: String, dt: float) -> void:
	_age = minf(_age + dt, 9.0)
	if _age > 1.0:
		w = 0.0
		press = 0.0
		trail = Vector3.ZERO
		return
	_hold = move_toward(_hold, 1.0 if state in ["dodge", "move", "idle", "fall"] else 0.0, dt * 10.0)
	w = smoothstep(0.0, INTO, _age) * (1.0 - smoothstep(OUT.x, OUT.y, _age)) * _hold
	press = smoothstep(0.0, INTO, _age) * (1.0 - smoothstep(CARRIED + 0.05, CARRIED + 0.24, _age)) * _hold
	trail = _way * lerpf(-0.13, 0.10, smoothstep(CARRIED - 0.06, CARRIED + 0.10, _age))


func apply(m, sk: Skeleton3D) -> void:
	if _age > 1.0:
		return
	var b: Dictionary = m._b
	var whip := _whip * _hold * (1.0 - smoothstep(0.0, 0.10, _age))
	if w > 0.001:
		if _bones.is_empty():
			for k in ["hips", "spine", "chest", "upperChest", "neck", "head", "shoulderL", "armL", "foreL", "handL", "shoulderR", "armR", "foreR",
					"handR", "thighL", "kneeL", "footL", "thighR", "kneeR", "footR"]:
				if b[k] >= 0:
					_bones.append(b[k])
		var was: Array[Quaternion] = []
		for bone in _bones:
			was.append(sk.get_bone_pose_rotation(bone))
		var hips := sk.get_bone_pose_position(b.hips)
		_lay(m, sk, b)
		for i in _bones.size():
			sk.set_bone_pose_rotation(_bones[i], was[i].slerp(sk.get_bone_pose_rotation(_bones[i]), w))
		sk.set_bone_pose_position(b.hips, hips.lerp(sk.get_bone_pose_position(b.hips), w))
		m.relax_hand(sk, false, w, 0.62 if m.hat.x > 0.0 else 0.9, 0.3)
	if absf(whip) > 0.001:
		var root := sk.get_bone_global_pose(b.hips)
		root.basis = Basis(Vector3.UP, whip) * root.basis
		sk.set_bone_global_pose(b.hips, root)


## The whole pose, whatever the clip did.
func _lay(m, sk: Skeleton3D, b: Dictionary) -> void:
	var stop := smoothstep(CARRIED - 0.07, CARRIED + 0.05, _age)
	var rest := sk.get_bone_global_rest(b.hips).origin
	var tall := rest.y / 0.80
	for bone in _bones:
		sk.set_bone_pose_rotation(bone, Quaternion.IDENTITY)
	# a shoulder into the way, the trunk over it; on the stop she straightens against it
	var full := wrapf(atan2(_way.x, _way.z) - _lead * PI * 0.5, -PI, PI)
	var turn := clampf(full, -TURN, TURN)
	var twist := clampf(full - turn, -TWIST, TWIST) * (1.0 - 0.6 * stop)
	turn *= 1.0 - 0.45 * stop
	var ahead := 0.5 + 0.5 * _way.z
	var over := Vector3.UP.cross(_way)
	var lean := LEAN * lerpf(0.42, 1.0, ahead) * (1.0 - 1.15 * stop)
	var hips := Transform3D(Basis(over, lean * 0.36) * Basis(Vector3.UP, turn), rest)
	hips.origin += (_way * lerpf(0.075, -0.045, stop) - Vector3.UP * LOW * (1.0 - 0.12 * stop)) * tall
	sk.set_bone_global_pose(b.hips, hips)
	for part: Array in [[b.spine, 0.34, 0.5], [b.chest, 0.30, 0.5]]:
		m._rot_global(sk, part[0], Quaternion(over, lean * part[1]) * Quaternion(Vector3.UP, twist * part[2]))
	var chest := sk.get_bone_global_pose(b.chest).basis.orthonormalized()
	var facing := turn + twist
	var face := Basis(Vector3.UP, facing + clampf(-facing, -LOOK, LOOK)) * Basis.from_euler(Vector3(0.05, 0.0, -0.10 * _lead * (1.0 - stop)))
	for part: Array in [[b.neck, 0.45], [b.head, 1.0]]:
		var g := sk.get_bone_global_pose(part[0])
		g.basis = chest.slerp(face, part[1])
		sk.set_bone_global_pose(part[0], g)
	# the legs close together, the first one nearly under her, the other drawn after
	var boot: float = m.motion.steps.boot if m.motion and m.motion.steps else sk.get_bone_global_rest(b.footL).origin.y
	for s: float in [1.0, -1.0]:
		var first := s == _lead
		var side := "L" if s > 0.0 else "R"
		var root := sk.get_bone_global_pose(b["thigh" + side]).origin
		var aside := (root - hips.origin).slide(_way)
		var along := lerpf(0.015, 0.170, stop) if first else lerpf(-0.330, -0.130, stop)
		var up := lerpf(0.030, 0.0, stop) if first else lerpf(0.088, 0.034, stop)
		var ankle := Vector3(hips.origin.x, boot + up * tall, hips.origin.z) + (_way * along + Vector3(aside.x, 0.0, aside.z) * 0.62) * tall
		m._leg_two_bone(sk, b["thigh" + side], b["knee" + side], b["foot" + side], ankle, hips.basis.z + _way * 0.25, 1.0, 0.3)
		var foot := sk.get_bone_global_pose(b["foot" + side])
		var toe := lerpf(-0.10 if first else 0.72 * clampf(0.35 + _way.z, -0.25, 1.0), 0.0 if first else 0.30 * maxf(_way.z, 0.0), stop)
		foot.basis = Basis(Vector3.UP, turn * (0.45 if first else 0.8) + 0.06 * s) * Basis(Vector3.RIGHT, toe)
		sk.set_bone_global_pose(b["foot" + side], foot)
	_left_arm(m, sk, b, chest)
	_right_arm(m, sk, b, chest, stop)


## On the brim, before it flies; bareheaded, on her breast.
func _left_arm(m, sk: Skeleton3D, b: Dictionary, chest: Basis) -> void:
	m._rot_global(sk, b.shoulderL, Quaternion(chest.z, 0.16))
	var head := sk.get_bone_global_pose(b.head)
	var hand := Transform3D.IDENTITY
	if m.hat.x > 0.0:
		var out := head.basis * Vector3(0.80, 0.0, 0.60)
		var up := head.basis.y
		hand.origin = head.origin + out * (m.hat.x + 0.030) + up * (m.hat.y + 0.030)
		hand.basis = _hand(-out - up * 0.10, up + out * 0.35, 1.0)
	else:
		var at := sk.get_bone_global_pose(b.upperChest if b.upperChest >= 0 else b.chest)
		hand.origin = at * Vector3(0.060, 0.015, 0.175)
		hand.basis = _hand(at.basis * Vector3(-1.0, 0.25, 0.10), at.basis * Vector3(0.15, 0.10, 1.0), 1.0)
	m.arm_toward(sk, b.armL, b.foreL, b.handL, hand.origin, chest * Vector3(0.9, -0.75, -0.10), 1.0)
	hand.origin = sk.get_bone_global_pose(b.handL).origin
	sk.set_bone_global_pose(b.handL, hand)


## Behind her in the wind, clear of the coat; the wand stays in the fist.
func _right_arm(m, sk: Skeleton3D, b: Dictionary, chest: Basis, stop: float) -> void:
	var from := sk.get_bone_global_pose(b.armR).origin
	var out := -chest.x
	out = Vector3(out.x, 0.0, out.z).normalized()
	var to := -_way * lerpf(0.80, 0.25, stop) + out * 0.42 + Vector3.DOWN * 0.80
	var clear := to.dot(out)
	if clear < 0.40:
		to += out * (0.40 - clear)
	m.arm_toward(sk, b.armR, b.foreR, b.handR, from + to.normalized() * 0.375, out * 0.5 - chest.z + Vector3.DOWN * 0.2, 1.0)
	var fore := sk.get_bone_global_pose(b.foreR).basis.orthonormalized()
	var hand := sk.get_bone_global_pose(b.handR)
	hand.basis = fore * Basis(Vector3.BACK, 0.12)
	sk.set_bone_global_pose(b.handR, hand)


## fingers: where they point; back: where the back of the hand looks. side: +1 left, -1 right.
static func _hand(fingers: Vector3, back: Vector3, side: float) -> Basis:
	var x := fingers.normalized() * side
	var y := back.slide(x).normalized()
	return Basis(x, y, x.cross(y))
