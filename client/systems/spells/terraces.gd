extends RefCounted
## A solid, shaped to the gameplay cylinder in normalized coordinates.
## Radius and elevation of the supporting plane are both 1. The seams,
## successive joint shelves and sloped rims are actual geometry. One
## shared draw per platform. UV follows the courses through the bevels.
##
## Bands are (height, average radius, amount of joint relief, light).
## The bottom extends below the physical body to seal the downhill side
## where the spell meets sloping ground. None extends above the tread.
const STONE := [
	[-0.65,0.93,0.70,0.34],
	[0.06,1.00,0.64,0.56], [0.17,1.004,0.73,0.87],
	[0.194,0.992,0.92,0.86], [0.202,0.971,1.0,0.42], [0.209,0.989,1.0,0.99],
	[0.319,1.002,0.65,0.85], [0.353,0.988,0.85,0.84],
	[0.359,0.967,1.0,0.47], [0.365,0.997,0.84,0.96],
	[0.556,1.000,0.80,0.93], [0.563,0.964,1.0,0.34], [0.575,0.995,0.79,1.0],
	[0.74,0.987,0.68,0.89], [0.82,1.002,0.34,0.96], [0.855,0.991,0.23,0.67],
	[0.872,0.978,0.15,0.37], [0.885,1.005,0.09,0.71],
	[0.907,1.008,0.05,0.86], [0.912,0.984,0.08,0.62],
	[0.927,0.984,0.05,0.72], [0.933,1.005,0.05,0.94],
	[0.978,1.006,0.12,0.95], [0.994,0.999,0.02,1.0], [1.0,0.987,0.0,0.94],
]
const ICE := [
	[-1.42,0.91,0.41,0.42],
	[0.06,1.009,0.48,0.69], [0.24,0.987,0.98,0.73],
	[0.44,0.996,0.63,0.91], [0.61,1.00,0.68,0.94],
	[0.632,0.977,0.74,0.54], [0.648,0.994,0.79,0.93],
	[0.83,1.002,0.51,0.87], [0.88,0.986,0.67,0.73],
	[0.909,1.003,0.54,0.92], [0.967,1.001,0.12,1.0], [1.0,0.988,0.0,0.97],
]
# Each hexagonal flute is chipped at one corner and splits into the next.
const U := [0.0,0.043,0.119,0.38,0.657,0.91,0.962]
const LIP := [-0.047,-0.024,-0.001,0.005,0.0,-0.005,-0.027]
const LIGHT := [0.41,0.76,1.0,0.98,0.96,0.88,0.62]
const FLUTES := 12
const N := FLUTES * 7
static var _column: ArrayMesh
static var _shelf: ArrayMesh

var _st := SurfaceTool.new()


static func column() -> ArrayMesh:
	if _column == null:
		_column = new()._bake(false)
	return _column


static func shelf() -> ArrayMesh:
	if _shelf == null:
		_shelf = new()._bake(true)
	return _shelf


static func _angle(i: int) -> float:
	var u := float(U[i % 7])
	var cell := floorf(float(i) / 7.0)
	var a := (cell + u) * TAU / FLUTES
	return a + 0.021 * sin(4.0 * a + 0.3) - 0.017 * sin(3.0 * a)


# Position and stylized occlusion are continuous across the wrap.
static func _corner(i: int, band: Array, ice: bool) -> Vector4:
	var a := _angle(i)
	var h := float(band[0])
	var cut := float(band[2])
	var d := sin(6.0*a + 3.3*h) * 0.010 + cos(11.0*a - h) * 0.008
	var r := float(band[1]) + cut * (float(LIP[i % 7]) + d)
	var weight := clampf((1.0 - h) * (3.4 if ice else 4.5), 0.0, 1.0)
	# Carved stone above the shoulder. Keep the two inlaid rails level
	# while the natural rock beneath them still splits on its bedding.
	if not ice:
		weight *= 1.0 - 0.78 * smoothstep(0.52, 0.9, h)
	var height := 0.058 * sin(3.0*a - h*1.99) + 0.022 * cos(9.0*a + h*4.25) + 0.008 * sin(a*14.0 - h)
	if ice:
		height += 0.064 * sin(7.0*a + 4.7*h + 0.37 * cos(13.0*a-1.6*h))
	var drift := a + weight * (0.024 * sin(2.0*a + h*4.83) + (0.089 if ice else 0.009) * h)
	var v := float(band[3]) * lerpf(1.0, float(LIGHT[i % 7]), cut)
	return Vector4(cos(drift)*r, h + height * weight, sin(drift)*r, v)


func _put(p: Vector4, n: Vector3, id: float, u: float, v: float, cap := false) -> void:
	_st.set_normal(n)
	_st.set_uv(Vector2(u,v))
	_st.set_color(Color(id,p.w,1.0 if cap else 0.0,1.0))
	_st.add_vertex(Vector3(p.x,p.y,p.z))


func _course(a: Vector4,b: Vector4,c: Vector4,d: Vector4,id: float,lo: float,hi: float,u: float,v: float) -> void:
	# Two triangles split at the diagonal to catch crystal edges.
	var across := Vector3(b.x-a.x,b.y-a.y,b.z-a.z)
	var diagonal := Vector3(c.x-a.x,c.y-a.y,c.z-a.z)
	var up := Vector3(d.x-a.x,d.y-a.y,d.z-a.z)
	var n := diagonal.cross(across).normalized()
	_put(a,n,id,u,lo)
	_put(b,n,id,v,lo)
	_put(c,n,id,v,hi)
	n = up.cross(diagonal).normalized()
	_put(a,n,id,u,lo)
	_put(c,n,id,v,hi)
	_put(d,n,id,u,hi)


func _bake(ice: bool) -> ArrayMesh:
	var bands := ICE if ice else STONE
	var lo := PackedVector4Array()
	var hi := PackedVector4Array()
	lo.resize(N)
	hi.resize(N)
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in bands.size():
		for i in N:
			hi[i] = _corner(i,bands[j],ice)
		for i in N:
			var k := (i+1) % N
			var flute := floorf(i / 7.0)
			var u := float(U[i % 7])
			var v := float(U[k % 7]) if k % 7 != 0 else 1.0
			var tone := 0.54 + 0.29 * sin(2.39*flute + 1.5) + 0.11 * cos(3.94*flute + float(bands[j][0])*5.0)
			if j > 0:
				_course(lo[i],lo[k],hi[k],hi[i],tone,bands[j-1][0],bands[j][0],u,v)
			if j == 0:
				_put(Vector4(0,bands[0][0],0,0.28),Vector3.DOWN,tone,0,0)
				_put(hi[k],Vector3.DOWN,tone,v,0)
				_put(hi[i],Vector3.DOWN,tone,u,0)
			if j == bands.size()-1:
				_put(Vector4(0,1,0,1),Vector3.UP,tone,0,1,true)
				_put(hi[i],Vector3.UP,tone,u,1,true)
				_put(hi[k],Vector3.UP,tone,v,1,true)
		var tmp := lo
		lo = hi
		hi = tmp
	_st.index()
	return _st.commit()
