extends RefCounted
## city_bodies — the City of Magic's instanced skinned humanoids (web src/world/life/city-flyers-bake.js), shared by the
## city module (flyers, townsfolk, residents) and the hometown folk.
##
## Five bodies from the journey cast GLBs (0 apprentice witch = char_saya, 1 travelling witch = char_exam_witch, 2 older
## witch = char_fran, 3 townswoman = char_innkeeper, 4 townsman = char_elaina_father), baked offline with Vat.bake through
## the shared retargeted clip libraries. On top of Vat:
##  * every surface is sorted into a costume part by its material name (skin, eyes, leather kept; robe, hat, hair, trim,
##    hat trim recoloured per instance from four palette colours); the texture's own light / dark detail is kept as a
##    shade (UV.y = luminance / the surface's mean). UV.x = part.
##  * a broom (and a parcel) on an extra bone: identity in the ride states, collapsed on foot.
##  * three LODs by surface and pose (~16k tris with fine features / ~3.6k / ~1k), each compacted to the
##    vertices it uses: one ArrayMesh per (body, LOD).
## The shared states (STATES) are baked into every body in the same order; a state a body lacks falls back to idle.
##
##   var b := await Bodies.bake(index, host)      # host: a Node in the tree (the model is parented there while baking)
##   var pool := Bodies.Pool.new(root, bodies, tier, cap_scale)
##   pool.begin(cam_pos) · pool.put(agent, lod) · pool.end()     # every frame, no allocation
##   pool.set_palette(id, robe, hat, hair, trim)                  # per agent (rarely); the townswoman's hat slot is her shawl

const People := preload("res://systems/life/people_pack.gd")
const Vat := preload("res://systems/life/vat.gd")
const SHADER := preload("res://systems/life/city_body.gdshader")

const IDS := ["char_saya", "char_exam_witch", "char_fran", "char_innkeeper", "char_elaina_father"]
const FILES := ["res://assets/web/models/journey/saya.glb", "res://assets/web/models/journey/exam_witch.glb",
	"res://assets/web/models/journey/fran.glb", "res://assets/web/models/journey/innkeeper.glb",
	"res://assets/web/models/journey/elaina_father.glb"]

## parts (UV.x): 0 keep, 1 robe, 2 hat, 3 hair, 4 trim, 5 hat trim, 6 broom (kept colour), 7 parcel
const P_KEEP := 0
const P_ROBE := 1
const P_HAT := 2
const P_HAIR := 3
const P_TRIM := 4
const P_HAT_TRIM := 5
const P_BROOM := 6
const P_PARCEL := 7

## states (shared by every body): [name, clip, fps, broom on, looped]
const RIDE := 0
const BOOST := 1
const RWAVE := 2
const MOUNT := 3
const DISMOUNT := 4
const IDLE := 5
const WALK := 6
const JOG := 7
const TALK := 8
const LISTEN := 9
const RAIL := 10
const CALL := 11
const LOOKUP := 12
const WAVE := 13
const CARRY := 14
const STATES := [
	["ride", "Broom_Ride", 12, true, true], ["boost", "Broom_Boost", 20, true, true],
	["rwave", "Wave", 18, true, false], ["mount", "Broom_Mount", 24, true, false],
	["dismount", "Broom_Dismount", 24, true, false], ["idle", "Idle", 10, false, true],
	["walk", "Walk", 24, false, true], ["jog", "Jog_Fwd", 24, false, true], ["talk", "Idle_Talking", 10, false, true],
	["listen", "Idle_FoldArms", 8, false, true], ["rail", "Idle_Rail", 10, false, true],
	["call", "Idle_Rail_Call", 12, false, true], ["lookup", "Idle", 8, false, true], ["wave", "Wave", 18, false, false],
	["carry", "Walk_Carry", 18, false, true],
]
const LOOK_UP := -0.62                 # lookup: neck + head pitched back (web STATES.lookup look)
const LOD_TRIS := [16000, 3600, 1000]   # web meshopt targets
const CAP := [4, 24, 110]              # instances per (body, LOD) pool
const TownPose := preload("res://systems/life/town_pose.gd")
const CourierFold := preload("res://systems/life/courier_fold.gd")
const PostBroom := preload("res://systems/life/post_broom.gd")

static var RIGHT_ARM := RegEx.create_from_string("J_Bip_R_(Shoulder|UpperArm|LowerArm|Hand|Thumb|Index|Middle|Ring|Little)|J_Bip_C_(Neck|Head)")
static var DETAIL := RegEx.create_from_string("(?i)^Eye|FaceEyelash|FaceMouth|Glint|EyeHighlight")
static var cache: Dictionary = {}       # body index -> baked body (shared by the city and the hometown folk)
static var bake_ms: Dictionary = {}     # body index -> ms spent baking


## web partOf: a material name -> costume part
static func part_of_name(n: String) -> int:
	var l := n.to_lower()
	if l.begins_with("hair_"):
		return P_HAIR
	if l.find("hatribbon") >= 0:
		return P_HAT_TRIM
	if l.find("hatunder") >= 0 or l.find("hatedge") >= 0 or l.ends_with("_hat"):
		return P_HAT
	for k in ["accent", "sash", "gem", "stardust", "collar"]:
		if l.find(k) >= 0:
			return P_TRIM
	if l.ends_with("_edge"):
		return P_TRIM
	for k in ["coat", "skirt", "lining", "cape", "cloak"]:
		if l.find(k) >= 0:
			return P_ROBE
	return P_KEEP


## Prepare body i (0..4) once. Cache across both city and hometown pools.
## Yields between the heavy steps (await it) so a frame never carries more than one of them.
static func bake(i: int, host: Node) -> Dictionary:
	if cache.has(i):
		return cache[i]
	var t0 := Time.get_ticks_msec()
	var out := People.realize(People.read(IDS[i], i, STATES))
	if out.is_empty() and ResourceLoader.exists(FILES[i]):
		var baked := await sample(i, host)
		if not baked.is_empty():
			out = People.realize(prepare(i, baked))
	bake_ms[i] = Time.get_ticks_msec() - t0
	cache[i] = out
	return out


static func sample(i: int, host: Node, combed := false) -> Dictionary:
	var tree := host.get_tree()
	var model: Node3D = (load(FILES[i]) as PackedScene).instantiate()
	preload("res://actors/rest_fit.gd").apply(model, IDS[i])
	_tuck(model.find_child("innkeeper_blouse", true, false))
	if combed:      # both cuts go in, the levels choose (tools/life/people_lod.mjs)
		preload("res://actors/groom.gd").crowd(model, IDS[i])
	model.position = Vector3(0, -5000, 0)   # baked off-stage (Vat.bake skips hidden meshes; the bake is frame-independent)
	host.add_child(model)
	var skel: Skeleton3D = model.find_child("Skeleton3D", true, false)
	if skel == null:
		model.queue_free()
		return {}
	var ap := AnimationPlayer.new()
	model.add_child(ap)
	var lib := ClipLib.attach(IDS[i], skel, ap, Actor.clips())
	await tree.process_frame
	var baked := _sample(model, skel, ap, lib)
	if i < 3 and not baked.is_empty():
		var fold := PackedFloat32Array()
		fold.resize(baked.rows)
		for s in STATES:
			if s[3] and baked.clips.has(s[0]):
				var clip: Dictionary = baked.clips[s[0]]
				for r in clip.frames:
					fold[clip.row0 + r] = TownPose.seated(s[0], float(r) / clip.frames, true)
		CourierFold.bake(baked, skel, fold)
	model.queue_free()
	Vat.clear_cache()
	if baked.is_empty() or not baked.clips.has("idle"):
		return {}
	await tree.process_frame
	return baked


## Few triangles are left of a townswoman's skirt and shawl at a distance, and the blouse under them came through in pale patches at the
## waist and on the shoulder: here it lies closer to her.
static func _tuck(blouse: MeshInstance3D) -> void:
	if not blouse or not blouse.mesh is ArrayMesh or blouse.mesh.get_surface_count() != 1 or blouse.mesh.get_blend_shape_count():
		return
	var a := blouse.mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in p.size():
		var x := absf(p[i].x)
		p[i] -= n[i] * (0.012 * smoothstep(0.060, 0.095, x) * smoothstep(0.34, 0.24, x) * smoothstep(1.08, 1.13, p[i].y))
		var k := lerpf(1.0, 0.82, smoothstep(1.0, 0.965, p[i].y) * smoothstep(0.30, 0.22, x))
		p[i] = Vector3(p[i].x * k, p[i].y, p[i].z * k)
	a[Mesh.ARRAY_VERTEX] = p
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	out.surface_set_name(0, blouse.mesh.surface_get_name(0))
	out.surface_set_material(0, blouse.mesh.surface_get_material(0))
	blouse.mesh = out


# Static lambdas retain their script. Holding them in a suspended static
# coroutine could keep that coroutine, the animation library and its tracks
# alive if the player quit on this frame. Keep them local to the sample.
static func _sample(model: Node3D, skel: Skeleton3D, ap: AnimationPlayer, lib: AnimationLibrary) -> Dictionary:
	# rwave: the ride on every bone but the right arm, neck and head, which wave (web STATES.rwave upper: 'Wave')
	var ride: Animation = lib.get_animation(Vat.find_anim(ap, "Broom_Ride")) if Vat.find_anim(ap, "Broom_Ride") != "" else null
	var wave_len := 1.7
	if Vat.find_anim(ap, "Wave") != "":
		wave_len = lib.get_animation(Vat.find_anim(ap, "Wave")).length
	var ride_tracks: Array = []      # [track, bone, is_position]
	var reset_bones: Array = []      # non-arm bones to put back at rest before the ride pose
	if ride:
		for t in ride.get_track_count():
			var path := str(ride.track_get_path(t))
			var bone := skel.find_bone(path.get_slice(":", 1))
			if bone < 0 or RIGHT_ARM.search(skel.get_bone_name(bone)) != null:
				continue
			ride_tracks.append([t, bone, ride.track_get_type(t) == Animation.TYPE_POSITION_3D])
	for b in skel.get_bone_count():
		if RIGHT_ARM.search(skel.get_bone_name(b)) == null:
			reset_bones.append(b)
	var neck := skel.find_bone("J_Bip_C_Neck")
	var head := skel.find_bone("J_Bip_C_Head")
	var grips := ActorPose.new()
	grips.bind_rig(skel)
	var fit := preload("res://actors/ride_pose.gd").new()
	var pose := func(sk: Skeleton3D, state: String, t01: float) -> void:
		if state == "rwave" and ride:
			for b in reset_bones:
				sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion())
			var tr := fposmod(t01 * wave_len, maxf(ride.length, 0.001))
			for rt in ride_tracks:
				if rt[2]:
					sk.set_bone_pose_position(rt[1], ride.position_track_interpolate(rt[0], tr) * sk.motion_scale)
				else:
					sk.set_bone_pose_rotation(rt[1], ride.rotation_track_interpolate(rt[0], tr))
		elif state == "lookup" and neck >= 0 and head >= 0:
			sk.set_bone_pose_rotation(neck, sk.get_bone_pose_rotation(neck) * Quaternion(Vector3.RIGHT, LOOK_UP * 0.45))
			sk.set_bone_pose_rotation(head, sk.get_bone_pose_rotation(head) * Quaternion(Vector3.RIGHT, LOOK_UP * 0.55))
		TownPose.apply(grips, fit, sk, state, t01)
	# surfaces: part + 8 · detail + 16 · surface (unpacked below)
	var names := PackedStringArray()
	var part_fn := func(mat: Material, _mi: MeshInstance3D, _s: int) -> int:
		var n: String = String(mat.resource_name) if mat else ""
		var code: int = part_of_name(n) + (8 if DETAIL.search(n) != null else 0) + 16 * names.size()
		names.append(n)
		return code
	var skip_fn := func(_mi: MeshInstance3D, _s: int, mat: Material) -> bool:
		var n: String = String(mat.resource_name) if mat else ""
		return n.find("EyeHighlight") >= 0
	var clips := {}
	for s in STATES:
		clips[s[0]] = [s[1], s[2]]
	var b := Vat.bake(model, ap, clips, {"part_of": part_fn, "skip": skip_fn, "skip_alpha": false, "pose": pose, "intermediate": true})
	grips.free()
	if not b.is_empty():
		b.names = names
	return b


## Parts / shade, broom + parcel on the extra bone, the bone texture with that bone, the three LODs.
static func prepare(i: int, baked: Dictionary, levels: Array = []) -> Dictionary:
	var arr: Array = baked.arrays
	var P: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var N: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var C: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var UV: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var BI: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM0]
	var BW: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM1]
	var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nv := P.size()
	var lining := PackedInt32Array()
	var skirt: int = baked.names.find("cloth_saya_skirt")
	# per-surface shade: luminance over the surface's mean (0.35..1.7), web PS.y
	var sum := {}
	var cnt := {}
	var detail := PackedByteArray()
	detail.resize(nv)
	var part := PackedByteArray()
	part.resize(nv)
	for v in nv:
		var code := int(UV[v].x + 0.5)
		var sid := code >> 4
		if sid == skirt:
			lining.append(v)
		var c := C[v]
		sum[sid] = float(sum.get(sid, 0.0)) + 0.3 * c.r + 0.59 * c.g + 0.11 * c.b
		cnt[sid] = int(cnt.get(sid, 0)) + 1
		part[v] = code & 7
		detail[v] = 1 if (code & 8) != 0 else 0
	for v in nv:
		var sid := int(UV[v].x + 0.5) >> 4
		var mean := maxf(0.02, float(sum[sid]) / maxf(1.0, float(cnt[sid])))
		var c := C[v]
		UV[v] = Vector2(float(part[v]), clampf((0.3 * c.r + 0.59 * c.g + 0.11 * c.b) / mean, 0.35, 1.7))
	if levels.is_empty():
		levels = _live_levels(P, N, UV, I, detail)
	if not lining.is_empty():
		CourierFold.line(lining, levels, P, N, C, UV, BI, BW)
	var nb: int = baked.n_bones
	# broom / parcel at two detail levels, bound to the extra bone nb
	var extra := [PackedInt32Array(), PackedInt32Array()]
	if i < 3:
		for d in 2:
			_bind_prop(PostBroom.branch(d == 0), P_BROOM, P, N, C, UV, BI, BW, extra[d], nb)
			_bind_prop(PostBroom.satchel(d == 0), P_PARCEL, P, N, C, UV, BI, BW, extra[d], nb)
	# the bone texture with the broom bone: identity in flight, collapsed on foot
	var rows: int = baked.rows
	var w0 := nb * 3
	var src: PackedFloat32Array = baked.matrices
	var w1 := (nb + 1) * 3
	var dst := PackedFloat32Array()
	dst.resize(w1 * rows * 4)
	var broom_rows := PackedFloat32Array()
	broom_rows.resize(rows)
	for s in STATES:
		if baked.clips.has(s[0]) and s[3]:
			var ci: Dictionary = baked.clips[s[0]]
			for r in ci.frames:
				var phase := float(r) / float(ci.frames)
				var scale := 1.0
				if s[0] == "mount":
					scale = smoothstep(0.54, 0.74, phase)
				elif s[0] == "dismount":
					scale = 1.0 - smoothstep(0.0, 0.18, phase)
				broom_rows[ci.row0 + r] = scale
	for y in rows:
		for k in w0 * 4:
			dst[y * w1 * 4 + k] = src[y * w0 * 4 + k]
		var o := y * w1 * 4 + w0 * 4
		var on := float(broom_rows[y])
		# Scale about the seat. Scaling from the balcony beneath her feet
		# sends the brush through both boots before the shaft reaches her.
		for d in 3:
			dst[o + 5 * d] = on
			dst[o + 4 * d + 3] = Broom.SEAT[d] * (1.0 - on)
	var lods: Array = []
	var tris := PackedInt32Array()
	for l in 3:
		var idx: PackedInt32Array = levels[l]
		idx.append_array(extra[0 if l == 0 else 1])
		lods.append(_compact(P, N, C, UV, BI, BW, idx))
		tris.append(idx.size() / 3)
	# clips as flat arrays by state index (missing -> idle)
	var row0 := PackedInt32Array()
	var frames := PackedInt32Array()
	var fps := PackedFloat32Array()
	var dur := PackedFloat32Array()
	var idle: Dictionary = baked.clips.idle
	for s in STATES:
		var ci: Dictionary = baked.clips.get(s[0], idle)
		row0.append(ci.row0)
		frames.append(ci.frames)
		fps.append(ci.fps)
		dur.append(ci.dur)
	return {"id": IDS[i], "index": i, "layers": lods, "poses": dst.to_byte_array(), "n_bones": nb + 1,
		"rev": People.REV, "clips": STATES, "rows": rows, "row0": row0,
		"frames": frames, "fps": fps, "dur": dur, "tris": tris, "height": baked.height, "src_tris": I.size() / 3,
		"states": baked.clips.keys()}


## Like a rigid surface but bound to the extra visibility track.
static func _bind_prop(a: Array, part: int, P, N, C, UV, BI, BW, idx: PackedInt32Array, nb: int) -> void:
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var base: int = P.size()
	for v in pos:
		P.append(TownPose.HOLDER * v)
		UV.append(Vector2(float(part), 1.0))
		BI.append_array([float(nb), 0.0, 0.0, 0.0])
		BW.append_array([1.0, 0.0, 0.0, 0.0])
	N.append_array(a[Mesh.ARRAY_NORMAL])
	C.append_array(a[Mesh.ARRAY_COLOR])
	for j in a[Mesh.ARRAY_INDEX]:
		idx.append(base + j)


## Source-tree fallback if an offline bundle has not been supplied.
static func _live_levels(P: PackedVector3Array, N: PackedVector3Array, UV: PackedVector2Array, I: PackedInt32Array, detail: PackedByteArray) -> Array:
	var i_lod := PackedInt32Array()
	for k in range(0, I.size(), 3):
		if detail[I[k]] == 0 and detail[I[k + 1]] == 0 and detail[I[k + 2]] == 0:
			i_lod.append(I[k])
			i_lod.append(I[k + 1])
			i_lod.append(I[k + 2])
	var weld := _weld(P, UV, P.size())
	var full := _chain(P, N, UV, I, weld)
	var simple := _chain(P, N, UV, i_lod, weld)
	return [_pick(P, full, LOD_TRIS[0]), _pick(P, simple, LOD_TRIS[1]), _pick(P, simple, LOD_TRIS[2])]


## Each vertex -> the first vertex with the same position (1 mm) and part: seams of the source mesh closed for the
## simplifier, part borders kept.
static func _weld(P: PackedVector3Array, UV: PackedVector2Array, n: int) -> PackedInt32Array:
	var rep := PackedInt32Array()
	rep.resize(n)
	var seen := {}
	for v in n:
		var p := P[v]
		var key := Vector4i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0), int(UV[v].x))
		var r = seen.get(key)
		if r == null:
			seen[key] = v
			rep[v] = v
		else:
			rep[v] = r
	return rep


## The welded index set and its simplified chain (meshoptimizer through ImporterMesh.generate_lods: each about half
## the one before).
static func _chain(P: PackedVector3Array, N: PackedVector3Array, UV: PackedVector2Array, idx: PackedInt32Array, weld: PackedInt32Array) -> Array:
	var wi := PackedInt32Array()
	wi.resize(idx.size())
	for k in idx.size():
		wi[k] = weld[idx[k]]
	var out: Array = [wi]
	if wi.size() < 3000:
		return out
	var im := ImporterMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = P
	# Missing normals make the importer synthesize them per corner and then
	# look them up by vertex. Keep the actual normals and the clothing seams.
	a[Mesh.ARRAY_NORMAL] = N
	a[Mesh.ARRAY_TEX_UV] = UV
	a[Mesh.ARRAY_INDEX] = wi
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(25.0, 60.0, [])
	if (im.get_surface_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() != P.size():
		return out   # the vertices were rearranged: the indices would not match ours
	for l in im.get_surface_lod_count(0):
		out.append(im.get_surface_lod_indices(0, l))
	return out


## The largest chain entry within 1.15x `tris` triangles (web: meshopt simplify to a target), else the smallest; when
## even that has more than 1.6x the target, cluster it on a grid until it fits (web: simplifySloppy).
static func _pick(P: PackedVector3Array, chain: Array, tris: int) -> PackedInt32Array:
	var best: PackedInt32Array = chain[chain.size() - 1]
	for c in chain:
		var n := (c as PackedInt32Array).size() / 3
		if n <= tris * 1.15 and n > best.size() / 3:
			best = c
	# A pruned chain can jump straight from a usable silhouette to a
	# handful of disconnected scraps. Prefer the next finer level then.
	if best.size() < tris * 3 * 0.5:
		for c in chain:
			if (c as PackedInt32Array).size() >= tris * 3 * 0.5:
				best = c
	if best.size() > tris * 3 * 1.6:
		best = _cluster(P, best, tris)
	return best.duplicate()


static func _cluster(P: PackedVector3Array, idx: PackedInt32Array, tris: int) -> PackedInt32Array:
	var cell := 0.015
	var out := idx
	for it in 10:
		var rep := {}
		var res := PackedInt32Array()
		for k in range(0, idx.size(), 3):
			var t := [0, 0, 0]
			for j in 3:
				var v := idx[k + j]
				var p := P[v]
				var key := Vector3i(floori(p.x / cell), floori(p.y / cell), floori(p.z / cell))
				var r = rep.get(key)
				if r == null:
					rep[key] = v
					r = v
				t[j] = r
			if t[0] != t[1] and t[1] != t[2] and t[0] != t[2]:
				res.append_array(t)
		out = res
		if res.size() <= tris * 3 * 1.25:
			break
		cell *= 1.45
	return out


## Share the same palette on GL and Metal. Vertex COLOR is unreliable on
## WebGL MultiMesh. For palette parts only the shade (uv.y) is needed.
static func _compact(P, N, C, UV, BI, BW, idx: PackedInt32Array) -> Array:
	var remap := {}
	var p2 := PackedVector3Array()
	var n2 := PackedVector3Array()
	var rg := PackedVector2Array()
	var u2 := PackedVector2Array()
	var bi2 := PackedFloat32Array()
	var bw2 := PackedFloat32Array()
	var i2 := PackedInt32Array()
	i2.resize(idx.size())
	for k in idx.size():
		var v := idx[k]
		var r = remap.get(v)
		if r == null:
			r = p2.size()
			remap[v] = r
			p2.append(P[v])
			n2.append(N[v])
			var part: Vector2 = UV[v]
			if part.x < 0.5 or part.x >= 5.5:
				var col: Color = C[v]
				rg.append(Vector2(col.r, col.g))
				part.y = col.b
			else:
				rg.append(Vector2.ZERO)
			u2.append(part)
			for j in 4:
				bi2.append(BI[v * 4 + j])
				bw2.append(BW[v * 4 + j])
		i2[k] = r
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p2
	a[Mesh.ARRAY_NORMAL] = n2
	a[Mesh.ARRAY_TEX_UV2] = rg
	a[Mesh.ARRAY_TEX_UV] = u2
	a[Mesh.ARRAY_CUSTOM0] = bi2
	a[Mesh.ARRAY_CUSTOM1] = bw2
	a[Mesh.ARRAY_INDEX] = i2
	return a


## An agent drawn through a Pool (flyers, townsfolk, residents, hometown folk extend it).
class Agent:
	extends RefCounted
	var id := 0            # palette row
	var body := 0
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var yaw := 0.0
	var pitch := 0.0
	var bank := 0.0
	var scale := 1.0
	var s := 0.0           # fade in / out (scale)
	var s_t := 1.0
	var boost := 1.0       # far readability scale (flyers)
	var clip := IDLE
	var clip_t := 0.0
	var prev := -1
	var prev_t := 0.0
	var fade := 1.0
	var flags := 0         # 1 hatless, 2 parcel
	var flutter := 0.0
	var dist := 1e9
	var vis := false       # drawn last frame (agents out of sight step every 4th frame, far ones every 2nd)
	var acc := 0.0         # time not yet stepped
	var vx := 0.0          # velocity over the last step: drawn at x + vx * acc between steps
	var vy := 0.0
	var vz := 0.0

	func set_clip(c: int) -> void:
		if clip == c:
			return
		prev = clip
		prev_t = clip_t
		clip = c
		clip_t = 0.0
		fade = 0.0


## One MultiMesh of one body at one LOD; writes its own buffer in place.
class Bucket:
	extends RefCounted
	var node: MultiMeshInstance3D
	var mm: MultiMesh
	var buf := PackedFloat32Array()
	var cap := 0
	var n := 0
	var tris := 0
	var shown := false
	var row0: PackedInt32Array
	var frames: PackedInt32Array
	var fps: PackedFloat32Array

	func write(a: Agent) -> void:
		var i := n
		n += 1
		var k := a.scale * a.s * a.boost
		var bs := Basis.from_euler(Vector3(a.pitch, a.yaw, a.bank)) * k
		var o := i * 16
		buf[o] = bs.x.x; buf[o + 1] = bs.y.x; buf[o + 2] = bs.z.x; buf[o + 3] = a.x + a.vx * a.acc
		buf[o + 4] = bs.x.y; buf[o + 5] = bs.y.y; buf[o + 6] = bs.z.y; buf[o + 7] = a.y + a.vy * a.acc
		buf[o + 8] = bs.x.z; buf[o + 9] = bs.y.z; buf[o + 10] = bs.z.z; buf[o + 11] = a.z + a.vz * a.acc
		# frame rows: the old clip's frame and the new one's during a cross-fade, else two frames of the clip
		var cur := a.clip
		var fc := frames[cur]
		var looped: bool = STATES[cur][4]
		var t := a.clip_t * fps[cur]
		var f := fposmod(t, float(fc)) if looped else clampf(t, 0.0, float(fc - 1))
		var fi := int(f)
		if a.fade < 1.0 and a.prev >= 0:
			var last := frames[a.prev]
			var old := a.prev_t * fps[a.prev]
			var pf := int(fposmod(old, float(last))) if STATES[a.prev][4] else clampi(int(old), 0, last - 1)
			buf[o + 12] = float(row0[a.prev] + pf)
			buf[o + 13] = float(row0[cur] + fi)
			buf[o + 14] = a.fade
		else:
			buf[o + 12] = float(row0[cur] + fi)
			buf[o + 13] = float(row0[cur] + ((fi + 1) % fc if looped else mini(fi + 1, fc - 1)))
			buf[o + 14] = f - float(fi)
		if MvDrawParam.local:
			# Preserve the exact palette row. Half floats lose it when high
			# bits also carry flags. Interleave flags and flutter with the mix.
			var flutter := clampi(roundi(a.flutter * 7.0), 0, 7)
			buf[o + 14] += float(2 * (a.flags & 3) + 8 * flutter)
			buf[o + 15] = float(a.id)
			return
		var fq := clampi(int(a.flutter * 31.0 + 0.5), 0, 31)
		buf[o + 15] = float(a.id + 1024 * ((a.flags & 3) + 4 * fq))

	## Send the list (one buffer upload) -> 1 when it draws.
	func commit() -> int:
		if n > 0:
			RenderingServer.multimesh_set_buffer(mm.get_rid(), buf)
			mm.visible_instance_count = n
		if (n > 0) != shown:
			shown = n > 0
			node.visible = shown
			if not shown:
				mm.visible_instance_count = 0
		return 1 if n > 0 else 0


## The writer every agent draws through: one MultiMesh per (body, LOD), LOD by camera distance with whole-town budgets
## for the two near LODs (the distances adapt), overflow demoted one LOD (web createBodyPool).
class Pool:
	extends RefCounted
	var bodies: Array = []
	var buckets: Array = []      # body * 3 + lod -> Bucket | null
	var budget := PackedInt32Array([4, 24])
	var used := PackedInt32Array([0, 0])
	var asked := PackedInt32Array([0, 0])
	var lod0 := 14.0
	var lod1 := 55.0
	var draws := 0
	var tris := 0
	var pal_img: Image
	var pal_tex: ImageTexture
	var pal_dirty := false
	## While two people talk (or the words are the narrator's) the lens is theirs: nobody of the crowd stands this near to
	## it (m), nor in her back.
	const CLEAR := 2.8
	const ROOM := 2.4
	var _lens := Vector3.INF
	var _she := Vector3.INF

	func _init(root: Node3D, baked: Array, tier: float, n_agents := 512, cap_scale := 1.0, pool_name := "city") -> void:
		bodies = baked
		budget = PackedInt32Array([2, 12]) if tier < 0.5 else PackedInt32Array([4, 24])
		pal_img = Image.create(4, maxi(1, n_agents), false, Image.FORMAT_RGBAH)
		pal_img.fill(Color(0.5, 0.5, 0.5))
		pal_tex = ImageTexture.create_from_image(pal_img)
		for bi in baked.size():
			var b: Dictionary = baked[bi] if baked[bi] is Dictionary else {}
			if b.is_empty():
				buckets.append_array([null, null, null])
				continue
			var mat := Pool.material(b, pal_tex)
			for l in 3:
				var bk := Bucket.new()
				# far LOD grows with the tier (ultra: 1.3x the people)
				bk.cap = maxi(2, int(ceil(CAP[l] * cap_scale * (maxf(1.0, tier) if l == 2 else 1.0))))
				bk.mm = MultiMesh.new()
				bk.mm.transform_format = MultiMesh.TRANSFORM_3D
				bk.mm.use_custom_data = true
				bk.mm.mesh = b.meshes[l]
				bk.mm.instance_count = bk.cap
				bk.mm.visible_instance_count = 0
				bk.node = MultiMeshInstance3D.new()
				bk.node.name = "%s_%s_%d" % [pool_name, b.id, l]
				bk.node.multimesh = bk.mm
				bk.node.material_override = mat
				bk.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bk.node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))   # culled per agent on the CPU
				bk.node.visible = false
				root.add_child(bk.node)
				bk.buf.resize(bk.cap * 16)
				bk.row0 = b.row0
				bk.frames = b.frames
				bk.fps = b.fps
				bk.tris = (b.tris as PackedInt32Array)[l]
				buckets.append(bk)

	## One material per body (look knobs as the web: rim .5, wrap .5, shadowTint .8).
	static func material(b: Dictionary, pal: Texture2D) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("vat_bones", b.tex)
		m.set_shader_parameter("pal_tex", pal)
		m.set_shader_parameter("look_a", Vector4(0.5, 0.0, 0.5, 0.8))
		m.set_shader_parameter("look_noise", Look.noise())
		m.set_shader_parameter("shawled", b.id == "char_innkeeper")
		return m

	func set_palette(id: int, robe: Color, hat: Color, hair: Color, trim: Color) -> void:
		if id < 0 or id >= pal_img.get_height():
			return
		pal_img.set_pixel(0, id, robe)
		pal_img.set_pixel(1, id, hat)
		pal_img.set_pixel(2, id, hair)
		pal_img.set_pixel(3, id, trim)
		pal_dirty = true

	func has_body(i: int) -> bool:
		return i >= 0 and i * 3 < buckets.size() and buckets[i * 3] != null

	func lod_of(d: float) -> int:
		return 0 if d < lod0 else (1 if d < lod1 else 2)

	func begin() -> void:
		var c = G.sys("camera")
		var talk: bool = c != null and (G.mode == "talk" or c.get("in_conversation"))
		var P = G.sys("player") if talk else null
		_lens = c.cam.global_position if talk else Vector3.INF
		_she = P.pos if P else Vector3.INF
		tris = 0
		for bk in buckets:
			if bk:
				bk.n = 0
		used[0] = 0
		used[1] = 0
		asked[0] = 0
		asked[1] = 0

	## Draw agent a at LOD lod this frame. false when its pools are full.
	func put(a: Agent, lod: int) -> bool:
		var base := a.body * 3
		if base < 0 or base >= buckets.size() or buckets[base] == null \
				or _lens.distance_squared_to(Vector3(a.x, a.y + 1.0, a.z)) < CLEAR * CLEAR \
				or _she.distance_squared_to(Vector3(a.x, a.y, a.z)) < ROOM * ROOM:
			return false
		if lod < 2:
			asked[lod] += 1
		while lod < 2 and ((buckets[base + lod] as Bucket).n >= (buckets[base + lod] as Bucket).cap or used[lod] >= budget[lod]):
			lod += 1
		var bk: Bucket = buckets[base + lod]
		if bk.n >= bk.cap:
			return false
		if lod < 2:
			used[lod] += 1
		bk.write(a)
		tris += bk.tris
		return true

	## Upload this frame's lists (one buffer per pool in use) and adapt the near-LOD distances.
	func end() -> void:
		draws = 0
		for bk in buckets:
			if bk:
				draws += bk.commit()
		if pal_dirty:
			pal_dirty = false
			pal_tex.update(pal_img)
		# adapt: shrink a near-LOD radius while more agents ask for it than the budget, regrow slowly
		if asked[0] > budget[0]:
			lod0 = maxf(5.0, lod0 * 0.93)
		elif asked[0] < budget[0] * 0.6:
			lod0 = minf(14.0, lod0 * 1.02)
		if asked[1] > budget[1]:
			lod1 = maxf(lod0 + 5.0, lod1 * 0.95)
		elif asked[1] < budget[1] * 0.6:
			lod1 = minf(55.0, lod1 * 1.02)

	func hide() -> void:
		for bk in buckets:
			if bk:
				bk.n = 0
				bk.commit()
		draws = 0
		tris = 0

	func free_nodes() -> void:
		for bk in buckets:
			if bk:
				bk.node.queue_free()
		buckets.clear()
