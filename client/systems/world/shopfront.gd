extends RefCounted
## The glass, projecting awning and street goods of one shop share a
## coordinate frame. The origin is at pavement height under the glass.
## Keep the shop entrance and the passage beneath an arcade clear.
const Display := preload("res://systems/world/shop_display.gd")
const Trade := Display.Trade
var _windows := {}
var _waiting := {}
var _jobs: Array[int] = []
var _builder: Display
var _bay := 0


static func _box(body: StaticBody3D, base: Transform3D, at: Vector3, size: Vector3, pitch := 0.0) -> void:
	var owner := body.create_shape_owner(body)
	var shape := BoxShape3D.new()
	shape.size = size
	body.shape_owner_set_transform(owner, base * Transform3D(Basis(Vector3.RIGHT, pitch), at))
	body.shape_owner_add_shape(owner, shape)


static func _goods(body: StaticBody3D, base: Transform3D, w: float, kind: int) -> void:
	var x := -w * 0.5 + 0.3
	match kind:
		Trade.BAKER:
			_box(body, base, Vector3(x + 0.20, 0.337, 0.365), Vector3(0.90, 0.675, 0.458))
		Trade.HERBS, Trade.FLOWERS:
			_box(body, base, Vector3(x + 0.45, 0.301, 0.365), Vector3(1.22, 0.603, 0.431))
		Trade.TAILOR:
			_box(body, base, Vector3(x + 0.10, 0.788, 0.365), Vector3(0.372, 1.577, 0.372))
			_box(body, base, Vector3(x + 0.70, 0.261, 0.38), Vector3(0.79, 0.523, 0.26))
		# The broom shafts stay against the window. The book cart has
		# its own contact at the wheel axles, extracted from the books.


## A shop is one draw. The first two bays are reused to form the three,
## four and five-bay variants without rebuilding their merchandise.
## Attaching a tile can reveal all six trades at once. Fit out one
## bay per frame on the approach. A deliberate settle drains the queue.
func prepare(all := false) -> void:
	while not _jobs.is_empty():
		var kind := _jobs.front() as int
		if _bay == 0:
			_builder = Display.new()
		_builder.add_bay(kind, _bay)
		_bay += 1
		if _bay >= 2:
			var key := kind * 10 + _bay
			var shelf := _builder.build()
			_windows[key] = shelf
			if _waiting.has(key):
				for view in _waiting[key]:
					if is_instance_valid(view):
						view.mesh = shelf
				_waiting.erase(key)
		if _bay >= 5:
			_jobs.pop_front()
			_builder = null
			_bay = 0
		if not all:
			return


func _display(parent: Node3D, base: Transform3D, w: float, kind: int, relief: Material) -> void:
	var bays := clampi(roundi(w / Display.BAY), 2, 5)
	var view := MeshInstance3D.new()
	var key := kind * 10 + bays
	if _windows.has(key):
		view.mesh = _windows[key]
	else:
		if not _waiting.has(key):
			_waiting[key] = []
		_waiting[key].append(view)
		if not _jobs.has(kind):
			_jobs.append(kind)
	view.material_override = relief
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = 23.0 if G.quality.get("name") == "low" else 54.0
	view.visibility_range_end_margin = 3.0
	var scale_x := w / (bays * Display.BAY)
	view.transform = base * Transform3D(Basis.from_scale(Vector3(scale_x, 1, 1)), Vector3(-0.5 * w, 0, 0))
	parent.add_child(view)


func attach(parent: Node3D, rows: Array, relief: Material) -> void:
	var body := StaticBody3D.new()
	body.name = "ShopFronts"
	body.collision_mask = 0
	body.set_meta("climb", false)
	for row in rows:
		var base := Transform3D(Basis(Vector3.UP, row[3]), Vector3(row[0], row[1], row[2]))
		var w: float = row[4]
		var full: bool = row[6]
		if relief:
			_display(body, base, w, int(row[5]), relief)
		_box(body, base, Vector3(0, 1.416, 0.07), Vector3(w + 0.202, 2.833, 0.341))
		# The short fall in the canvas and its rolled, hanging tail.
		# No thin wall across the lane below the roof.
		_box(body, base, Vector3(0, 3.062, 0.56), Vector3(w + 0.70, 0.119, 1.384), atan2(0.55, 1.25))
		if full:
			_box(body, base, Vector3(0, 2.749, 1.166), Vector3(w + 0.694, 0.21, 0.068))
			_goods(body, base, w, int(row[5]))
	parent.add_child(body)
