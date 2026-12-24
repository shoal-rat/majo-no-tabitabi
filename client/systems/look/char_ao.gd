extends RefCounted
## Crease shade of the characters (round 19): one occlusion value per vertex, baked once per model from its rest pose on
## the GPU (a local RenderingDevice), then read by render/cel.gdshader through VERTEX_ID (ao_tex, AO_W texels a row) as a
## painted shadow shape: under the collar and the belts, the chin onto the neck, between the legs, in the skirt's deep
## folds, under the hat brim on the shoulders. Like a lightmap's shadow weight, it is a fixed shape, not a light.
## Two passes: every triangle of the model marks the cells it crosses in a bit grid (VOX m cells), then every vertex of
## the skin and cloth parts sends RAYS cosine-weighted rays over its normal's hemisphere through the grid, up to REACH m
## (a near hit shades more than a far one). Face, hair and eyes take no value (their own painted shading stays).
## Authoring path and fallback for new models with no matching bank.
## Shipping figures share actor_light.gd's R8 atlas across renderers.
## The fallback never starts a local device on Low or headless.

const VOX := 0.01
const RAYS := 40
const REACH := 0.2
const AO_W := 512
const MAX_BITS := 1 << 25   # 4 MB of grid at most

static var _rd: RenderingDevice
static var _sh_vox: RID
static var _sh_ray: RID
static var _pl_vox: RID
static var _pl_ray: RID
static var _off := false
static var _cache := {}   # model key -> {"mesh_id:surface": ImageTexture}

const _VOX_SRC := """
#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) readonly buffer Pos { float v[]; } pos;
layout(set = 0, binding = 1, std430) readonly buffer Idx { uint i[]; } idx;
layout(set = 0, binding = 2, std430) buffer Grid { uint b[]; } grid;
layout(push_constant, std430) uniform P { vec4 org; ivec4 dim; } pc;
void mark(vec3 p) {
	ivec3 c = ivec3(floor((p - pc.org.xyz) / pc.org.w));
	if (any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, pc.dim.xyz))) return;
	uint i = uint(c.x + pc.dim.x * (c.y + pc.dim.y * c.z));
	atomicOr(grid.b[i >> 5u], 1u << (i & 31u));
}
vec3 at(uint k) { uint j = idx.i[k] * 3u; return vec3(pos.v[j], pos.v[j + 1u], pos.v[j + 2u]); }
void main() {
	uint t = gl_GlobalInvocationID.x;
	if (t >= uint(pc.dim.w)) return;
	vec3 a = at(t * 3u), b = at(t * 3u + 1u), c = at(t * 3u + 2u);
	float e = max(length(b - a), max(length(c - b), length(a - c)));
	int n = clamp(int(ceil(e / (pc.org.w * 0.5))), 1, 160);
	for (int i = 0; i <= n; i++) {
		for (int j = 0; j <= n - i; j++) {
			mark(a + (b - a) * (float(i) / float(n)) + (c - a) * (float(j) / float(n)));
		}
	}
}
"""

const _RAY_SRC := """
#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) readonly buffer Pts { float v[]; } pts;
layout(set = 0, binding = 1, std430) readonly buffer Grid { uint b[]; } grid;
layout(set = 0, binding = 2, std430) buffer Out { uint o[]; } outb;
layout(push_constant, std430) uniform P { vec4 org; ivec4 dim; vec4 k; } pc;
bool occ(vec3 p) {
	ivec3 c = ivec3(floor((p - pc.org.xyz) / pc.org.w));
	if (any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, pc.dim.xyz))) return false;
	uint i = uint(c.x + pc.dim.x * (c.y + pc.dim.y * c.z));
	return (grid.b[i >> 5u] & (1u << (i & 31u))) != 0u;
}
void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= uint(pc.dim.w)) return;
	uint q = i * 6u;
	vec3 p = vec3(pts.v[q], pts.v[q + 1u], pts.v[q + 2u]);
	vec3 n = vec3(pts.v[q + 3u], pts.v[q + 4u], pts.v[q + 5u]);
	float ao = 1.0;
	if (dot(n, n) > 1e-8) {
		n = normalize(n);
		vec3 t = normalize(abs(n.y) < 0.9 ? cross(n, vec3(0.0, 1.0, 0.0)) : cross(n, vec3(1.0, 0.0, 0.0)));
		vec3 bt = cross(n, t);
		float vs = pc.org.w;
		float reach = pc.k.x;
		int rays = int(pc.k.y);
		vec3 o = p + n * vs * 1.5;
		float acc = 0.0;
		for (int r = 0; r < rays; r++) {
			float u = (float(r) + 0.5) / float(rays);
			float ph = float(r) * 2.39996323;
			float st = sqrt(u);
			vec3 d = t * (cos(ph) * st) + bt * (sin(ph) * st) + n * sqrt(1.0 - u);
			for (float s = vs * 0.5; s < reach; s += vs * 0.7) {
				if (occ(o + d * s)) { acc += 1.0 - s / reach; break; }
			}
		}
		ao = 1.0 - acc / float(rays);
	}
	uint v8 = uint(clamp(ao, 0.0, 1.0) * 255.0 + 0.5);
	atomicOr(outb.o[i >> 2u], v8 << (8u * (i & 3u)));
}
"""


## Coarse cloth has a vertex every few centimetres: one closed corner among open ones painted a square patch with a hard edge
## on a back or a sleeve. The authoring bake lets each value take half of what its neighbours along the edges hold, EVEN times
## over; corners at one place that look the same way count as one. Dense parts keep their shape.
const EVEN := 3

static func even(values: PackedByteArray, arr: Array) -> PackedByteArray:
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx = arr[Mesh.ARRAY_INDEX]
	if not idx is PackedInt32Array or values.size() != pos.size() or nrm.size() != pos.size():
		return values
	var one := PackedInt32Array()     # the shared corner of each vertex
	one.resize(pos.size())
	var at := {}
	for i in pos.size():
		var key := Vector3i((pos[i] * 5000.0).round())
		var here: PackedInt32Array = at.get(key, PackedInt32Array())
		one[i] = i
		for j in here:
			if nrm[j].dot(nrm[i]) > 0.3:
				one[i] = j
				break
		if one[i] == i:
			here.append(i)
			at[key] = here
	var now := PackedFloat32Array()
	var share := PackedFloat32Array()
	now.resize(pos.size())
	share.resize(pos.size())
	for i in pos.size():
		now[one[i]] += values[i]
		share[one[i]] += 1.0
	for i in pos.size():
		if share[i] > 0.0:
			now[i] /= share[i]
	var links := {}
	for t in range(0, idx.size(), 3):
		for k in 3:
			var a := one[idx[t + k]]
			var b := one[idx[t + (k + 1) % 3]]
			if a != b:
				links[Vector2i(mini(a, b), maxi(a, b))] = true
	for pass_ in EVEN:
		var sum := PackedFloat32Array()
		sum.resize(now.size())
		share.fill(0.0)
		for e: Vector2i in links:
			sum[e.x] += now[e.y]
			sum[e.y] += now[e.x]
			share[e.x] += 1.0
			share[e.y] += 1.0
		for i in now.size():
			if share[i] > 0.0:
				now[i] = lerpf(now[i], sum[i] / share[i], 0.5)
	var out := values.duplicate()
	for i in pos.size():
		out[i] = clampi(roundi(now[one[i]]), 0, 255)
	return out


## Each bake has submitted, synced and copied its output to ImageTextures.
## The two reusable pipelines and the local device outlive individual models.
static func release() -> void:
	_cache.clear()
	if not _rd:
		return
	for rid: RID in [_pl_ray, _pl_vox, _sh_ray, _sh_vox]:
		if rid.is_valid():
			_rd.free_rid(rid)
	_pl_ray = RID()
	_pl_vox = RID()
	_sh_ray = RID()
	_sh_vox = RID()
	_rd.free()
	_rd = null


static func _ready_rd() -> bool:
	if _off:
		return false
	if _rd:
		return true
	_off = true
	if DisplayServer.get_name() == "headless":
		return false
	_rd = RenderingServer.create_local_rendering_device()
	if _rd == null:
		return false
	for pair in [[_VOX_SRC, "vox"], [_RAY_SRC, "ray"]]:
		var src := RDShaderSource.new()
		src.source_compute = pair[0]
		var spirv := _rd.shader_compile_spirv_from_source(src)
		if spirv.compile_error_compute != "":
			push_warning("char_ao: " + spirv.compile_error_compute)
			release()
			return false
		var sh := _rd.shader_create_from_spirv(spirv)
		if pair[1] == "vox":
			_sh_vox = sh
			_pl_vox = _rd.compute_pipeline_create(sh)
		else:
			_sh_ray = sh
			_pl_ray = _rd.compute_pipeline_create(sh)
	_off = false
	return true


static func _uniform(binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = binding
	u.add_id(rid)
	return u


## Bake one model. meshes: all its MeshInstance3D (every one occludes); targets: [MeshInstance3D, surface index] pairs
## that take a value (skin and cloth parts). Returns {"mesh_id:surface": ImageTexture} (empty when there is no bake).
static func bake(meshes: Array, targets: Array) -> Dictionary:
	if targets.is_empty() or meshes.is_empty():
		return {}
	var key := ""
	for mi: MeshInstance3D in meshes:
		key += "%d," % mi.mesh.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	_cache[key] = {}
	if not _ready_rd():
		return {}
	var t0 := Time.get_ticks_usec()
	# every triangle of the model occludes (the meshes sit at the skeleton's origin: rest pose = the mesh data)
	var parts := []   # [positions, indices] per triangle surface
	var box := AABB()
	for mi: MeshInstance3D in meshes:
		box = mi.mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mi.mesh.get_aabb())
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			if not (idx is PackedInt32Array) or (idx as PackedInt32Array).is_empty():
				idx = PackedInt32Array(range(pos.size()))
			if pos.size() >= 3:
				parts.append([pos, idx])
	# metres expected: a figure 0.4 .. 3.5 m tall
	if parts.is_empty() or box.size.y < 0.4 or box.size.y > 3.5:
		return {}
	var pad := Vector3.ONE * (REACH + VOX * 2.0)
	var lo := box.position - pad
	var size := box.size + pad * 2.0
	var vox := VOX
	var dim := Vector3i((size / vox).ceil())
	while dim.x * dim.y * dim.z > MAX_BITS:
		vox *= 1.25
		dim = Vector3i((size / vox).ceil())
	var grid_words := (dim.x * dim.y * dim.z + 31) / 32
	var gbytes := PackedByteArray()
	gbytes.resize(grid_words * 4)
	var b_grid := _rd.storage_buffer_create(gbytes.size(), gbytes)
	var n_tri := 0
	var tmp := []
	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_vox)
	for pt: Array in parts:
		var ia: PackedInt32Array = pt[1]
		var nt := ia.size() / 3
		var b_pos := _rd.storage_buffer_create((pt[0] as PackedVector3Array).size() * 12, (pt[0] as PackedVector3Array).to_byte_array())
		var b_idx := _rd.storage_buffer_create(ia.size() * 4, ia.to_byte_array())
		var us := _rd.uniform_set_create([_uniform(0, b_pos), _uniform(1, b_idx), _uniform(2, b_grid)], _sh_vox, 0)
		tmp.append_array([us, b_pos, b_idx])
		var pc := PackedFloat32Array([lo.x, lo.y, lo.z, vox]).to_byte_array()
		pc.append_array(PackedInt32Array([dim.x, dim.y, dim.z, nt]).to_byte_array())
		_rd.compute_list_bind_uniform_set(cl, us, 0)
		_rd.compute_list_set_push_constant(cl, pc, pc.size())
		_rd.compute_list_dispatch(cl, (nt + 63) / 64, 1, 1)
		_rd.compute_list_add_barrier(cl)
		n_tri += nt
	_rd.compute_list_end()
	# the target vertices: position + normal, surface after surface
	var pts := PackedFloat32Array()
	var spans := []   # [mesh id, surface, first, count]
	var n_pts := 0
	for tg: Array in targets:
		var mi: MeshInstance3D = tg[0]
		var s: int = tg[1]
		var arr := mi.mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm = arr[Mesh.ARRAY_NORMAL]
		if not (nrm is PackedVector3Array) or (nrm as PackedVector3Array).size() != pos.size():
			continue
		var blk := PackedFloat32Array()
		blk.resize(pos.size() * 6)
		var na: PackedVector3Array = nrm
		for j in pos.size():
			var p := pos[j]
			var q := na[j]
			var o := j * 6
			blk[o] = p.x; blk[o + 1] = p.y; blk[o + 2] = p.z
			blk[o + 3] = q.x; blk[o + 4] = q.y; blk[o + 5] = q.z
		pts.append_array(blk)
		spans.append([mi.mesh.get_instance_id(), s, n_pts, pos.size()])
		n_pts += pos.size()
	var out := {}
	if n_pts > 0:
		var obytes := PackedByteArray()
		obytes.resize(((n_pts + 3) / 4) * 4)
		var b_pts := _rd.storage_buffer_create(pts.size() * 4, pts.to_byte_array())
		var b_out := _rd.storage_buffer_create(obytes.size(), obytes)
		var pc2 := PackedFloat32Array([lo.x, lo.y, lo.z, vox]).to_byte_array()
		pc2.append_array(PackedInt32Array([dim.x, dim.y, dim.z, n_pts]).to_byte_array())
		pc2.append_array(PackedFloat32Array([REACH, float(RAYS), 0.0, 0.0]).to_byte_array())
		var us_ray := _rd.uniform_set_create([_uniform(0, b_pts), _uniform(1, b_grid), _uniform(2, b_out)], _sh_ray, 0)
		cl = _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(cl, _pl_ray)
		_rd.compute_list_bind_uniform_set(cl, us_ray, 0)
		_rd.compute_list_set_push_constant(cl, pc2, pc2.size())
		_rd.compute_list_dispatch(cl, (n_pts + 63) / 64, 1, 1)
		_rd.compute_list_end()
		_rd.submit()
		_rd.sync()
		var res := _rd.buffer_get_data(b_out)
		for sp: Array in spans:
			var cnt: int = sp[3]
			var rows := (cnt + AO_W - 1) / AO_W
			var px := res.slice(sp[2], sp[2] + cnt)
			px.resize(rows * AO_W)
			var img := Image.create_from_data(AO_W, rows, false, Image.FORMAT_R8, px)
			out["%d:%d" % [sp[0], sp[1]]] = ImageTexture.create_from_image(img)
		_rd.free_rid(us_ray)
		_rd.free_rid(b_pts)
		_rd.free_rid(b_out)
	else:
		_rd.submit()
		_rd.sync()
	for r: RID in tmp:
		_rd.free_rid(r)
	_rd.free_rid(b_grid)
	_cache[key] = out
	print("[look] char_ao ", n_tri, " tris, ", n_pts, " vertices, grid ", dim, " in ", (Time.get_ticks_usec() - t0) / 1000, " ms")
	return out
