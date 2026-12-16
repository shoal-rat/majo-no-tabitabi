extends "res://tools/look/battle_take.gd"
## Render-only QA. Bones and attached crests change the reach between clips.
## Sample the deformed vertices rather than the rest AABB, with no such work
## on a gameplay frame. This tests central body clearance, not loose fabric.
const CORE := 0.29
var _bad := 0
var _seen := 0
var _peak := 0
var _closest := INF
var _at := 0


func frame(R, t: float) -> void:
	if t < 0.0 or not mode in ["wolf", "moth", "charge", "stone", "snake"]:
		return
	var idx := roundi(t * 60.0)
	if enemy and is_instance_valid(enemy.body):
		var inside := 0
		var point_count := 0
		for m in enemy.body.find_children("*", "MeshInstance3D", true, false):
			if not m.mesh or not m.is_visible_in_tree():
				continue
			var mesh: Mesh = m.bake_mesh_from_current_skeleton_pose() if m.skin else m.mesh
			if not mesh:
				push_error("Missing posed geometry for " + str(m.name))
				continue
			var to_player: Transform3D = m.global_transform
			to_player.origin -= R.P.pos
			for i in mesh.get_surface_count():
				var verts: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				point_count += verts.size()
				for vertex in verts:
					var v := to_player * vertex
					if v.y < 0.03 or v.y > 1.68:
						continue
					var r2 := v.x * v.x + v.z * v.z
					if r2 < CORE * CORE:
						inside += 1
					if r2 < _closest:
						_closest = r2
						_at = idx
		if point_count > 0:
			_seen += 1
		if inside > 0:
			_bad += 1
			_peak = maxi(_peak, inside)
	if idx == roundi(seconds * 60.0) - 1:
		R.note("melee-fit %s frames %d overlap %d peak %d nearest %.3fm at %d" %
			[mode, _seen, _bad, _peak, sqrt(_closest), _at])
		if _seen == 0 or _bad > 0:
			push_error("Check the melee fit at frame %d" % _at)
