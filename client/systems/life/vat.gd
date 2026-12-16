extends RefCounted
## vat — instanced skinning: many animated bodies in ONE draw per body (port of web src/world/life/skinned.js).
## At bake time the body's skeleton is played through its clips on the CPU and every bone's matrix (model space, bind
## pose folded in) is written into an RGBA32F texture: one row per frame, three texels per bone. The vertex shader
## (vat.gdshaderinc) blends two rows per instance and skins with four weights. Material colour and texture colour
## (sampled once per vertex on the CPU, linear) are baked into vertex colours, so a body is one ArrayMesh + one
## material, and every instance is a MultiMesh transform + INSTANCE_CUSTOM (row A, row B, mix, packed tint).
##
##   var b := Vat.bake(model, player, {"idle": ["Idle", 15], "walk": ["Walk", 24]})   # rigged model in the tree
##   var b := Vat.bake_procedural(parts, n_bones, pose_fn, {"hop": [0.6, 12]})        # hand-built bodies
##   var pool := Vat.Pool.new(b, cap, "deer")       # MultiMeshInstance3D in pool.node; add it under your root
##   pool.put(xf, Vat.frame(b.clips.walk, t), tint) … pool.commit()                  # every frame, no allocation
##
## Baked dictionary: {mesh: ArrayMesh, tex: ImageTexture, n_bones, rows, clips: {state: {row0, frames, fps, dur}},
## height (m), tris, bones: {name: index}}. Vertex layout: VERTEX, NORMAL, COLOR (linear rgb, a = 1), CUSTOM0 bone
## indices, CUSTOM1 weights (RGBA float), UV.x = part id (opts.part_of; 0 by default).

const SHADER := preload("res://systems/life/vat_toon.gdshader")
const FMT := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV \
	| Mesh.ARRAY_FORMAT_INDEX | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)

static var _img_cache: Dictionary = {}   # texture RID -> Image (decompressed, RGBA8)


## A clip name in an AnimationPlayer: exact, "…/name", "…|name" or the first that contains it (web findClip).
static func find_anim(player: AnimationPlayer, name: String) -> String:
	var list := player.get_animation_list()
	for n in list:
		if n == name:
			return n
	for n in list:
		var s := String(n)
		if s.ends_with("/" + name) or s.ends_with("|" + name):
			return s
	for n in list:
		if String(n).find(name) >= 0:
			return String(n)
	return ""


## Bake a rigged model (an instantiated scene that is INSIDE the scene tree, so its AnimationPlayer resolves paths).
## player: the AnimationPlayer holding the clips (null: the first one under model). clips: {state: [anim, fps]}.
## opts: tint (Color, multiplies the colours), part_of (Callable(material, mesh_instance, surface) -> int, UV.x),
## skip (Callable(mesh_instance, surface, material) -> bool), skip_alpha (bool, default true: no blended /
## cut-out surfaces such as eye highlights, they would draw as solid quads), pose (Callable(skeleton, state, t01):
## a procedural edit after the clip is applied, e.g. a head tilted back). Set intermediate for a second CPU bake.
static func bake(model: Node3D, player: AnimationPlayer, clips: Dictionary, opts := {}) -> Dictionary:
	var found := model.find_children("*", "Skeleton3D", true, false)
	var skel: Skeleton3D = model as Skeleton3D if model is Skeleton3D else (found[0] if found.size() > 0 else null)
	if skel == null:
		return {}
	if player == null:
		var aps := model.find_children("*", "AnimationPlayer", true, false)
		player = aps[0] if aps.size() > 0 else null
	if player == null:
		return {}
	var root_inv := model.global_transform.affine_inverse()
	var tint: Color = opts.get("tint", Color(1, 1, 1))
	var skip_alpha: bool = opts.get("skip_alpha", true)
	var part_of = opts.get("part_of")
	var skip = opts.get("skip")
	var meshes: Array = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null and _shown_under(mi, model):
			meshes.append(mi)
	# pass 1: the canonical bind per skeleton bone, and the frame the skinned meshes are drawn in (web: bindMatrix)
	var bind := {}
	var fx: Transform3D = root_inv * skel.global_transform
	var have_fx := false
	for mv in meshes:
		var mi: MeshInstance3D = mv
		if not _skinned(mi):
			continue
		if not have_fx:
			fx = root_inv * mi.global_transform
			have_fx = true
		for i in mi.skin.get_bind_count():
			var b := _bind_bone(skel, mi.skin, i)
			if not bind.has(b):
				bind[b] = mi.skin.get_bind_pose(i)
	# pass 2: vertices (rigid parts are stored in their bone's matrix frame at the current pose, web boneInverse^-1)
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var Cc := PackedColorArray()
	var UV := PackedVector2Array()
	var BI := PackedFloat32Array()
	var BW := PackedFloat32Array()
	var I := PackedInt32Array()
	for mv in meshes:
		var mi: MeshInstance3D = mv
		var skinned := _skinned(mi)
		var bmap := PackedInt32Array()
		var pre := Transform3D.IDENTITY
		var rigid := 0
		if skinned:
			bmap.resize(mi.skin.get_bind_count())
			for i in bmap.size():
				bmap[i] = _bind_bone(skel, mi.skin, i)
		else:
			var p := mi.get_parent()
			while p != null and p != model and not (p is BoneAttachment3D):
				p = p.get_parent()
			rigid = maxi(skel.find_bone((p as BoneAttachment3D).bone_name), 0) if p is BoneAttachment3D else 0
			var k_rest: Transform3D = fx * skel.get_bone_global_pose(rigid) * (bind[rigid] if bind.has(rigid) else Transform3D.IDENTITY)
			pre = k_rest.affine_inverse() * (root_inv * mi.global_transform)
		var basis_n := pre.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			if skip != null and skip.call(mi, s, mat):
				continue
			if skip_alpha and _is_alpha(mat):
				continue
			if mat != null and String(mat.resource_name).to_lower().find("outline") >= 0:
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nrm = arr[Mesh.ARRAY_NORMAL]
			var col = arr[Mesh.ARRAY_COLOR]
			var uv = arr[Mesh.ARRAY_TEX_UV]
			var idx = arr[Mesh.ARRAY_INDEX]
			var bones = arr[Mesh.ARRAY_BONES]
			var weights = arr[Mesh.ARRAY_WEIGHTS]
			var per := 4
			if skinned and bones != null and pos.size() > 0:
				per = bones.size() / pos.size()
			var base := _albedo(mat).srgb_to_linear()
			var img := _albedo_img(mat)
			var part := float(part_of.call(mat, mi, s)) if part_of != null else 0.0
			var v0 := P.size()
			for i in pos.size():
				P.append(pos[i] if skinned else pre * pos[i])
				var n: Vector3 = nrm[i] if nrm != null and i < nrm.size() else Vector3.UP
				N.append(n if skinned else (basis_n * n).normalized())
				var c := base
				if col != null and i < col.size():
					c *= col[i]
				if img != null and uv != null and i < uv.size():
					c *= _sample(img, uv[i])
				Cc.append(Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, 1.0))
				UV.append(Vector2(part, 0.0))
				if not skinned or bones == null:
					BI.append_array([float(rigid), 0.0, 0.0, 0.0])
					BW.append_array([1.0, 0.0, 0.0, 0.0])
					continue
				# the four strongest influences (8-weight meshes keep their top four), renormalised
				var bi := [0, 0, 0, 0]
				var bw := [0.0, 0.0, 0.0, 0.0]
				for k in per:
					var w: float = weights[i * per + k]
					if w <= bw[3]:
						continue
					var j := 3
					while j > 0 and bw[j - 1] < w:
						bw[j] = bw[j - 1]
						bi[j] = bi[j - 1]
						j -= 1
					bw[j] = w
					var bk: int = bones[i * per + k]
					bi[j] = bmap[bk] if bk < bmap.size() else 0
				var sum: float = bw[0] + bw[1] + bw[2] + bw[3]
				for k in 4:
					BI.append(float(bi[k]))
					BW.append(bw[k] / sum if sum > 0.0 else (1.0 if k == 0 else 0.0))
			if idx != null and idx.size() > 0:
				for k in idx.size():
					I.append(idx[k] + v0)
			else:
				for k in pos.size():
					I.append(v0 + k)
	if P.is_empty():
		return {}
	# frames
	var rows: Array = []
	var info := {}
	var was_active := player.active
	player.active = true
	var pose_fn = opts.get("pose")
	for state in clips:
		var spec: Array = clips[state]
		var an := find_anim(player, str(spec[0]))
		if an == "":
			continue
		var anim := player.get_animation(an)
		var dur: float = maxf(anim.length, 1.0 / 60.0)
		var frames := maxi(2, int(round(dur * float(spec[1]))))
		info[state] = {"row0": rows.size(), "frames": frames, "fps": frames / dur, "dur": dur}
		player.play(an)
		for f in frames:
			# A fit may have moved a joint or changed its local translation.
			# Rotation-only or missing tracks must start from bind pose too.
			if pose_fn != null:
				skel.reset_bone_poses()
			player.seek(float(f) / frames * dur, true)
			if pose_fn != null:
				pose_fn.call(skel, state, float(f) / frames)
			skel.force_update_all_bone_transforms()
			rows.append(_bone_mats(skel, fx, bind))
		player.stop()
	player.active = was_active
	if rows.is_empty():
		return {}
	return _finish(P, N, Cc, UV, BI, BW, I, rows, skel.get_bone_count(), info, skel, opts.get("intermediate", false))


## Shown within the model (hidden parts are skipped; the model itself may be hidden or parked while it bakes).
static func _shown_under(n: Node, model: Node) -> bool:
	while n != null and n != model:
		if n is Node3D and not (n as Node3D).visible:
			return false
		n = n.get_parent()
	return true


static func _skinned(mi: MeshInstance3D) -> bool:
	return mi.skin != null and mi.mesh.get_surface_count() > 0 and (mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES) != 0


static func _bind_bone(skel: Skeleton3D, skin: Skin, i: int) -> int:
	var b := skin.get_bind_bone(i)
	if b < 0:
		b = skel.find_bone(skin.get_bind_name(i))
	return maxi(b, 0)


## One row: every bone's matrix in model space, K_b = frame * pose_global_b * bind_b (identity for bones only rigid
## parts hang on).
static func _bone_mats(skel: Skeleton3D, fx: Transform3D, bind: Dictionary) -> PackedFloat32Array:
	var nb := skel.get_bone_count()
	var row := PackedFloat32Array()
	row.resize(nb * 12)
	for b in nb:
		var m: Transform3D = fx * skel.get_bone_global_pose(b)
		if bind.has(b):
			m = m * bind[b]
		var o := b * 12
		row[o] = m.basis.x.x; row[o + 1] = m.basis.y.x; row[o + 2] = m.basis.z.x; row[o + 3] = m.origin.x
		row[o + 4] = m.basis.x.y; row[o + 5] = m.basis.y.y; row[o + 6] = m.basis.z.y; row[o + 7] = m.origin.y
		row[o + 8] = m.basis.x.z; row[o + 9] = m.basis.y.z; row[o + 10] = m.basis.z.z; row[o + 11] = m.origin.z
	return row


static func _is_alpha(mat: Material) -> bool:
	if mat is BaseMaterial3D:
		var m := mat as BaseMaterial3D
		return m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	return false


static func _albedo(mat: Material) -> Color:
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).albedo_color
	if mat is ShaderMaterial:
		var c = (mat as ShaderMaterial).get_shader_parameter("albedo")
		if c is Color:
			return c
	return Color(1, 1, 1)


static func _albedo_img(mat: Material) -> Image:
	var tex: Texture2D = null
	if mat is BaseMaterial3D:
		tex = (mat as BaseMaterial3D).albedo_texture
	elif mat is ShaderMaterial:
		var t = (mat as ShaderMaterial).get_shader_parameter("albedo_tex")
		tex = t if t is Texture2D else null
	if tex == null:
		return null
	var key := tex.get_rid()
	if _img_cache.has(key):
		return _img_cache[key]
	var img := tex.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
	_img_cache[key] = img
	return img


static func _sample(img: Image, uv: Vector2) -> Color:
	var w := img.get_width()
	var h := img.get_height()
	var x := int(fposmod(uv.x, 1.0) * w) % w
	var y := int(fposmod(uv.y, 1.0) * h) % h
	return img.get_pixel(x, y).srgb_to_linear()


## Drop decoded texture images (call after a batch of bakes).
static func clear_cache() -> void:
	_img_cache.clear()


## On WebGL, a MultiMesh's per-instance colour can contaminate vertex COLOR
## even when the pool uses only custom animation data. The unused second UV
## carries red and green. Blue uses UV.y only where there is no palette shade.
static func vertex_colours(arr: Array, palette: bool) -> void:
	if not MvDrawParam.local:
		return
	var colours: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var rg := PackedVector2Array()
	rg.resize(colours.size())
	for i in colours.size():
		rg[i] = Vector2(colours[i].r, colours[i].g)
		if not palette or uv[i].x < 0.5 or uv[i].x >= 5.5:
			uv[i].y = colours[i].b
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = rg


static func _finish(P, N, Cc, UV, BI, BW, I, rows: Array, nb: int, info: Dictionary, skel, intermediate := false) -> Dictionary:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = Cc
	arr[Mesh.ARRAY_TEX_UV] = UV
	arr[Mesh.ARRAY_CUSTOM0] = BI
	arr[Mesh.ARRAY_CUSTOM1] = BW
	arr[Mesh.ARRAY_INDEX] = I
	var w := nb * 3
	var data := PackedFloat32Array()
	data.resize(w * rows.size() * 4)
	for y in rows.size():
		var r: PackedFloat32Array = rows[y]
		for k in r.size():
			data[y * w * 4 + k] = r[k]
	var lo := INF
	var hi := -INF
	for p in P:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var height := hi - minf(0.0, lo)
	# The city adds one bone, a palette and multiple LODs. Hand it the source
	# arrays directly, avoiding a transient upload and lossy WebGL readback.
	if intermediate:
		return {"arrays": arr, "matrices": data, "height": height, "n_bones": nb, "rows": rows.size(), "clips": info}
	var mesh := ArrayMesh.new()
	vertex_colours(arr, false)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, FMT)
	var img := Image.create_from_data(w, rows.size(), false, Image.FORMAT_RGBAF, data.to_byte_array())
	var tex := ImageTexture.create_from_image(img)
	var bones := {}
	if skel != null:
		for b in nb:
			bones[skel.get_bone_name(b)] = b
	return {"mesh": mesh, "tex": tex, "n_bones": nb, "rows": rows.size(), "clips": info, "height": height,
		"tris": I.size() / 3, "bones": bones}


## Hand-built body. parts: [{mesh: Mesh (surface 0 = rest pose geometry), bone: int, color: Color or
## Callable(Vector3) -> Color (linear)}]; pose: Callable(state, t01) -> Array of Transform3D per bone (model space,
## applied to the rest geometry); clips: {state: [dur s, frames]}.
static func bake_procedural(parts: Array, n_bones: int, pose: Callable, clips: Dictionary) -> Dictionary:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var Cc := PackedColorArray()
	var UV := PackedVector2Array()
	var BI := PackedFloat32Array()
	var BW := PackedFloat32Array()
	var I := PackedInt32Array()
	for part in parts:
		var arr: Array = (part.mesh as Mesh).surface_get_arrays(0)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm = arr[Mesh.ARRAY_NORMAL]
		var idx = arr[Mesh.ARRAY_INDEX]
		var v0 := P.size()
		for i in pos.size():
			P.append(pos[i])
			N.append(nrm[i] if nrm != null and i < nrm.size() else Vector3.UP)
			var c = part.color
			Cc.append(c.call(pos[i]) if c is Callable else c)
			UV.append(Vector2(float(part.get("part", 0)), 0.0))
			BI.append_array([float(part.bone), 0.0, 0.0, 0.0])
			BW.append_array([1.0, 0.0, 0.0, 0.0])
		if idx != null and idx.size() > 0:
			for k in idx.size():
				I.append(idx[k] + v0)
		else:
			for k in pos.size():
				I.append(v0 + k)
	var rows: Array = []
	var info := {}
	for state in clips:
		var dur := float(clips[state][0])
		var frames := int(clips[state][1])
		info[state] = {"row0": rows.size(), "frames": frames, "fps": frames / dur, "dur": dur}
		for f in frames:
			var mats: Array = pose.call(state, float(f) / frames)
			var row := PackedFloat32Array()
			row.resize(n_bones * 12)
			for b in n_bones:
				var m: Transform3D = mats[b]
				var o := b * 12
				row[o] = m.basis.x.x; row[o + 1] = m.basis.y.x; row[o + 2] = m.basis.z.x; row[o + 3] = m.origin.x
				row[o + 4] = m.basis.x.y; row[o + 5] = m.basis.y.y; row[o + 6] = m.basis.z.y; row[o + 7] = m.origin.y
				row[o + 8] = m.basis.x.z; row[o + 9] = m.basis.y.z; row[o + 10] = m.basis.z.z; row[o + 11] = m.origin.z
			rows.append(row)
	return _finish(P, N, Cc, UV, BI, BW, I, rows, n_bones, info, null)


## Row A, row B, mix for a clip at time t (s). loop false: holds the last frame.
static func frame(clip: Dictionary, t: float, loop := true) -> Vector3:
	var frames: int = clip.frames
	var f: float = t * float(clip.fps)
	if loop:
		f = fposmod(f, float(frames))
	else:
		f = clampf(f, 0.0, float(frames - 1))
	var a := int(f)
	var b := (a + 1) % frames if loop else mini(a + 1, frames - 1)
	return Vector3(float(clip.row0 + a), float(clip.row0 + b), f - float(a))


## Packed tint (vat_tint): each channel 0..~2, 1 = unchanged.
static func pack_tint(c: Color) -> float:
	if MvDrawParam.local:
		# This renderer keeps INSTANCE_CUSTOM as half floats. The herd's
		# subtle coats (0.85..1.08) fit an exact 11 x 11 x 11 index.
		var qr := clampi(roundi((c.r - 1.0) * 25.0) + 5, 0, 10)
		var qg := clampi(roundi((c.g - 1.0) * 25.0) + 5, 0, 10)
		var qb := clampi(roundi((c.b - 1.0) * 25.0) + 5, 0, 10)
		return float(1 + qr + 11 * qg + 121 * qb)
	var r := clampi(int(round(c.r * 128.0)), 1, 255)
	var g := clampi(int(round(c.g * 128.0)), 0, 255)
	var b := clampi(int(round(c.b * 128.0)), 0, 255)
	return float(r + g * 256 + b * 65536)


## The material for a baked body (look knobs as the web herd material).
static func material(baked: Dictionary, look := Vector4(0.5, 0.0, 0.5, 0.8)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("vat_bones", baked.tex)
	m.set_shader_parameter("look_a", look)
	m.set_shader_parameter("look_noise", Look.noise())
	return m


## One MultiMesh draw of a baked body: put() instances every frame, then commit() (no allocation per frame).
class Pool:
	var node: MultiMeshInstance3D
	var mm: MultiMesh
	var cap := 0
	var n := 0
	var buf := PackedFloat32Array()

	func _init(baked: Dictionary, capacity: int, pool_name := "vat", mat: Material = null, shadows := true) -> void:
		cap = maxi(1, capacity)
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = baked.mesh
		mm.instance_count = cap
		mm.visible_instance_count = 0
		node = MultiMeshInstance3D.new()
		node.name = pool_name
		node.multimesh = mm
		if mat == null:
			var m := ShaderMaterial.new()
			m.shader = SHADER
			m.set_shader_parameter("vat_bones", baked.tex)
			m.set_shader_parameter("look_a", Vector4(0.5, 0.0, 0.5, 0.8))
			m.set_shader_parameter("look_noise", Look.noise())
			mat = m
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))   # web frustumCulled = false
		buf.resize(cap * 16)

	## Start a frame's list.
	func begin() -> void:
		n = 0

	## One instance: model transform, the clip frame (Vat.frame), packed tint (Vat.pack_tint; 0 = untinted).
	func put(xf: Transform3D, anim: Vector3, tint := 0.0) -> void:
		if n >= cap:
			return
		var o := n * 16
		buf[o] = xf.basis.x.x; buf[o + 1] = xf.basis.y.x; buf[o + 2] = xf.basis.z.x; buf[o + 3] = xf.origin.x
		buf[o + 4] = xf.basis.x.y; buf[o + 5] = xf.basis.y.y; buf[o + 6] = xf.basis.z.y; buf[o + 7] = xf.origin.y
		buf[o + 8] = xf.basis.x.z; buf[o + 9] = xf.basis.y.z; buf[o + 10] = xf.basis.z.z; buf[o + 11] = xf.origin.z
		buf[o + 12] = anim.x; buf[o + 13] = anim.y; buf[o + 14] = anim.z; buf[o + 15] = tint
		n += 1

	## Send the list to the GPU (one buffer upload) and draw n instances.
	func commit() -> void:
		RenderingServer.multimesh_set_buffer(mm.get_rid(), buf)
		mm.visible_instance_count = n
