class_name SeatLift
extends SkeletonModifier3D
## While she rides, the cloth chains whose root joint sits on the broom shaft (the coat's centre panels: the hips put
## their roots right where the shaft runs under her) are lifted over it, so the coat drapes on the shaft instead of the
## shaft coming through it. Runs after ActorPose and before the springs (player.gd puts it there); the springs then
## hang the rest of each chain from the lifted root. Only roots on the shaft (its band, from just under the
## axis up to the clearance) move, by at most CLEAR - FLOOR (6.4 cm).
##
##   lift.shaft = Transform3D   the broom shaft in skeleton space (+Z along the shaft, +Y up); set each frame
##   lift.w = 0..1              ride weight (0 = off)

const CLEAR := 0.044      # m: shaft radius (0.022) + the cloth's thickness and a margin, axis to root
const BAND := 0.075       # m: roots this far to either side of the shaft are lifted, fading to none at the edge
const FLOOR := -0.02      # m: roots below this (under the shaft already) are left alone
const ZONE := Vector2(-0.7, 0.75)   # along the shaft (z): the part under her

var shaft := Transform3D.IDENTITY
var w := 0.0
var _roots: PackedInt32Array = []
var _ok := false


func _resolve() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_roots.clear()
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		if bn.begins_with("J_Sec_") and bn.ends_with("_01") and (bn.find("Hakama") >= 0 or bn.find("Skirt") >= 0
				or bn.find("Robe") >= 0 or bn.find("SashTail") >= 0):
			_roots.append(i)
	_ok = true


func _process_modification_with_delta(_dt: float) -> void:
	if w <= 0.001:
		return
	if not _ok:
		_resolve()
	var sk := get_skeleton()
	if sk == null:
		return
	var inv := shaft.affine_inverse()
	var up := shaft.basis.y.normalized()
	for r in _roots:
		var g := sk.get_bone_global_pose(r)
		var l := inv * g.origin   # in shaft space
		if l.z < ZONE.x or l.z > ZONE.y:
			continue
		var side := clampf(1.0 - absf(l.x) / BAND, 0.0, 1.0)
		var need := CLEAR - l.y
		if side <= 0.0 or need <= 0.0 or l.y < FLOOR:
			continue
		var d := need * side * side * (3.0 - 2.0 * side) * w
		g.origin += up * d
		sk.set_bone_global_pose(r, g)
