extends RefCounted
## Once per map load. Stations are (east, water level, south, half-width).
## All consumers use the same course: terrain, collision, gravel, flora
## and the mesh built later by Landforms on its worker.
const STEP := 2.0
const HALF := 2560.0
var runs: Array[Dictionary] = []
var outlets := {}
var _banks := {}  # field texel -> signed metres from edge
var _pool: Dictionary = {}
var _table_rise := 0.0
var _incision := {}


func build(mp, h: PackedFloat32Array, n: int) -> void:
	for lake: Dictionary in mp.L.get("pools", []):
		if lake.id == "frost_tarn":
			_pool = lake
	for stream: Dictionary in mp.L.get("streams", []):
		var pts: Array = stream.pts
		var r := float(stream.w) * 0.5
		match str(stream.id):
			"tepui_brook":
				_table_rise = float(stream.get("rise", 0.0))
				# Two notches of the same table have different setbacks.
				var fork := Vector4(1411,113.61,-558,2.38)
				_reach("mesa", [Vector4(pts[0][0],114.33,pts[0][1],0.55), Vector4(1298,114.21,-566,1.9),
					Vector4(1321,114.09,-566.1,r), Vector4(1346,114.01,-561,1.14),
					Vector4(pts[1][0],113.91,pts[1][1],r), Vector4(1396,113.76,-557,1.8), fork])
				_reach("mesa", [fork, Vector4(1420,113.5,-559,2.66),Vector4(1432,113.28,-560.5,4.7),
					Vector4(1442,113.09,-560.9,7.1), Vector4(1454.6,112.9,-559.3,9.3)], "tepui_fall0", "fork")
				_reach("mesa", [fork, Vector4(1420,113.42,-555,1.71),Vector4(1430,113.17,-549,2.67),
					Vector4(1436,112.99,-546.8,3.8),Vector4(1444.5,112.75,-545.3,4.5)], "tepui_fall1")
			"cliff_brook":
				_incision = stream.get("incision", {})
				# A crest between the two outlets. Reverse the north fork.
				var spring := Vector4(-1072.6,62.94,476,1.95)
				_reach("chalk", [spring, Vector4(-1076,60.9,468,1.21), Vector4(-1080,59.33,454,r),
					Vector4(-1085,56.9,437,1.81),Vector4(pts[1][0],55.14,pts[1][1],r),
					Vector4(-1091,50.1,400,1.56),Vector4(-1096,45.9,380,1.3),
					Vector4(-1096.5,41.59,356,1.62),Vector4(-1099,39.6,340,1.18),
					Vector4(pts[0][0],36.26,pts[0][1],0.2)])
				_reach("chalk", [spring,Vector4(-1070,62.61,484,r),Vector4(pts[2][0],60.24,pts[2][1],1.18),
					Vector4(-1061,59.29,512,1.57),Vector4(-1060,59.17,524,r),
					Vector4(-1056,56.43,540,1.7),Vector4(-1052,52.4,556,r),
					Vector4(-1049,51.25,564,1.35),Vector4(-1048,51.17,573,1.58),
					Vector4(pts[-1][0],51.12,585,2.5)], "cliff_fall0", "divide")
	if not _pool.is_empty():
		# The ice tongue spills over a bench and then a winding gully.
		var path: Array = []
		var level := INF
		for p: Vector2 in [Vector2(82.5,-709),Vector2(79,-704),Vector2(76,-699),
				Vector2(78,-693),Vector2(80,-689),Vector2(81,-685),Vector2(91,-680),
				Vector2(95,-673),Vector2(94,-665),Vector2(93,-660)]:
			var ij := (p + Vector2.ONE * HALF) / STEP
			var k := floori(ij.y) * n + floori(ij.x)
			var a := ij.x - floorf(ij.x)
			var y := lerpf(lerpf(h[k],h[k+1],a), lerpf(h[k+n],h[k+n+1],a),ij.y-floorf(ij.y))
			level = minf(level, y + 0.1)
			path.append(Vector4(p.x,level,p.y,2.15))
		path[-1].y = float(_pool.level)
		_reach("alpine", path, "", "bench")
	for run in runs:
		_stamp(mp, h, n, run)


func _reach(site: String, path: Array, outlet := "", stop := "") -> void:
	if site == "mesa":
		for k in path.size():
			path[k].y += _table_rise
	elif site == "chalk" and not _incision.is_empty():
		for k in path.size():
			path[k].y -= float(_incision.depth) * smoothstep(_incision.start, _incision.end, path[k].z)
	var samples := PackedVector4Array()
	for i in path.size()-1:
		var a: Vector4 = path[i]
		var b: Vector4 = path[i+1]
		var before: Vector4 = path[maxi(0,i-1)]
		var after: Vector4 = path[mini(path.size()-1,i+2)]
		var count := ceili((b-a).length() / 0.61)
		for j in count:
			var t := float(j) / count
			var p := a.lerp(b, t)
			# Smooth the plan only. Cubic height interpolation can flow uphill.
			p.x = cubic_interpolate(a.x,b.x,before.x,after.x,t)
			p.z = cubic_interpolate(a.z,b.z,before.z,after.z,t)
			p.w *= 1.0 + 0.09 * sin(t*PI) * sin(p.x*0.41+p.z*0.46)
			samples.append(p)
	var end: Vector4 = path[-1]
	samples.append(end)
	runs.append({"site":site, "samples":samples, "stop":stop, "outlet":outlet})
	if not outlet.is_empty():
		outlets[outlet] = Vector3(end.x,end.y,end.z)


func _stamp(mp, h: PackedFloat32Array, n: int, run: Dictionary) -> void:
	var points: PackedVector4Array = run.samples
	var lo := Vector2i(n,n)
	var hi := Vector2i.ZERO
	var bed := {}
	for p in points:
		var mid := Vector2(p.x,p.z)
		var grid := (mid + Vector2.ONE * HALF) / STEP
		var a := Vector2i((grid - Vector2.ONE * (p.w+8.0)/STEP).floor())
		var b := Vector2i((grid + Vector2.ONE * (p.w+8.0)/STEP).ceil())
		lo = lo.min(a)
		hi = hi.max(b)
		for z in range(a.y,b.y+1):
			for x in range(a.x,b.x+1):
				var cell := Vector2i(x,z)
				var offset := Vector2(cell)*STEP - Vector2.ONE*HALF - mid
				var edge := (offset + Vector2.ONE).length() - p.w
				if edge < 7.0 and edge < float(_banks.get(cell,INF)):
					_banks[cell] = edge
				if run.site == "alpine":
					continue  # keep the ice bench and its steep spillway intact
				var d := offset.length() - p.w
				if d < 2.7 and (not bed.has(cell) or d < bed[cell].x):
					bed[cell] = Vector2(d,p.y)
	if bed.is_empty():
		return
	var size := hi-lo+Vector2i.ONE
	var delta := PackedFloat32Array()
	delta.resize(size.x * size.y)
	for cell: Vector2i in bed:
		var k := cell.x+cell.y*n
		var profile: Vector2 = bed[cell]
		var wet := 1.0 - smoothstep(-0.2,2.7,profile.x)
		# A shallow cut. Never fill in air beyond the cliff edge.
		var dy := clampf(profile.y-0.42-h[k],-2.65,0.0) * wet
		h[k] += dy
		delta[(cell.y-lo.y)*size.x+cell.x-lo.x] = dy
	mp.register_region("brook_"+str(run.site),lo.x,lo.y,size.x,size.y,delta,true)


func paint(bytes: PackedByteArray, dn: int) -> void:
	# B already drives bank gravel, damp turf and grass exclusion. Map the
	# narrower streams to that field's 8 m gravel threshold, with room for
	# bilinear filtering on the 2 m grid. No extra per-blade shader loops.
	for cell: Vector2i in _banks:
		_gravel(bytes,dn,cell,float(_banks[cell]))
	if _pool.is_empty():
		return
	# A shallow crescent on the south beach. Clear a wet margin for
	# the frogs while leaving tall cover on both flanks of the inlet.
	var south := Vector2(_pool.x,_pool.z + _pool.r)
	var origin := Vector2i(((south+Vector2.ONE*HALF)/STEP).floor())
	for z in range(-4,4):
		for x in range(-5,5):
			var cell := origin + Vector2i(x,z)
			var q := (Vector2(cell)+Vector2.ONE*0.5)*STEP - Vector2.ONE*HALF - south
			var edge := q.y - 0.62 + 0.046*q.x*q.x + sin(q.x*0.95)*0.21
			_gravel(bytes,dn,cell,maxf(edge,absf(q.x)-5.9))


func _gravel(bytes: PackedByteArray, dn: int, cell: Vector2i, edge: float) -> void:
	var offset := (cell.y*dn+cell.x)*8+4
	var width := maxf(0.0,5.3+2.25*edge)
	bytes.encode_half(offset,minf(width,bytes.decode_half(offset)))


func submerged(x: float, z: float) -> bool:
	if not _pool.is_empty() and Vector2(x-_pool.x,z-_pool.z).length_squared() < pow(float(_pool.r)+0.4,2):
		return true
	var cell := Vector2i(floori((x+HALF)/STEP),floori((z+HALF)/STEP))
	return float(_banks.get(cell,INF)) < 1.5
