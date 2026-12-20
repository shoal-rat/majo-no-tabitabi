extends RefCounted
## A single surface for the grounded wash, measured rim and twelve
## standing flecks. UV encodes the dial or a point on a vertical fleck.
const N := 48
const ROWS := 4
const WEIGHT := 0.985


static func mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(Vector3.ZERO)
	for row in ROWS:
		var r := (float(row) + 1.0) / ROWS
		for i in N:
			var a := TAU * i / N
			var axis := Vector3(cos(a), 0, sin(a))
			st.set_uv(Vector2(axis.x,axis.z) * r * 0.5 + Vector2(0.5,0.5))
			st.add_vertex(axis * r)
			var j := row * N + 1 + i
			var k := row * N + 1 + (i + 1) % N
			st.add_index(j)
			st.add_index(k)
			st.add_index(0 if row == 0 else j - N)
			if row:
				st.add_index(j - N)
				st.add_index(k)
				st.add_index(k - N)
	for i in 12:
		var a := TAU * i / 12
		var axis := Vector3(cos(a), 0, sin(a))
		var across := Vector3(-axis.z,0,axis.x)
		var base := N * ROWS + 1 + i * 4
		for v: Vector2 in [Vector2(0,0), Vector2(-1,0.38), Vector2(0,1), Vector2(1,0.38)]:
			st.set_uv(Vector2(v.x,v.y+2.0))
			var h := (0.32 if i % 3 == 0 else 0.22) * v.y
			st.add_vertex(axis*WEIGHT + across*v.x*0.042 + Vector3.UP*h)
		for j: int in [0,1,2,0,2,3]:
			st.add_index(base+j)
	return st.commit()


## Edge heights in 45 degree increments. Discard outliers from other
## floors rather than wrapping onto a high roof or the bottom of a cliff.
static func slope(combat, origin: Vector3, radius: float, shift: float) -> Vector4:
	if not combat:
		return Vector4.ZERO
	var changes := Vector4.ZERO
	var above := clampf(radius * 0.63, 0.36, 1.70)
	for i in 4:
		var a := shift + PI * 0.5 * i
		var y: float = combat.ground_at(origin.x+radius*cos(a),origin.z+radius*sin(a),origin.y+above)
		var rise := (y-origin.y) / radius
		if absf(rise) < 0.83:
			changes[i] = rise
	return changes
