extends RefCounted
## What grows and stands in a 256 m chunk: the bake's instance blocks, read from disk and set down on the island's
## ground (world.fix_block). That takes 20 ms a chunk and up to 170, so worker threads do it; the world asks for the
## chunks it comes near to and hangs up what is ready, a few blocks per frame (world._hang).
##
##   ask(kind, key, wet)           a worker starts. kind: NEAR the chunk's blocks, FAR its crowns on the skyline
##   busy(kind, key) -> bool       it is being read, or lies ready and unclaimed
##   take() -> Plot                one that is ready, or null
##   read(kind, key, wet) -> Plot  the same at once, on the calling thread
##   stand(key, wet) -> Stand      the chunk's trees by 32 m squares (felling, birds, the wind in the crowns)
##   keep(plot) / forget(key)      a chunk goes up / comes down: its trees stay at hand as long
##   join()                        wait for the workers (settle, leaving the game)

const TreeKit := preload("res://systems/world/tree_kit.gd")
const Lands := preload("res://systems/world/lands.gd")
const FieldStones := preload("res://systems/world/field_stones.gd")
const NEAR := 0
const FAR := 1
const SQUARE := 32.0
const ROW := 1000000           # a square lists its trees as block slot * ROW + row
const SPARE := 12              # stands kept of chunks that are not up


class Plot:
	var kind := NEAR
	var key := ""
	var wet := false
	var file := ""
	var blocks: Array = []        # [row of instances.json, buffer, ids, the grove's beds or null]
	var far := PackedFloat32Array()
	var stand: Stand
	var next := 0                 # the block that goes up next


class Stand:                      # the trees of a chunk
	var rows: Array = []          # [index of the block, prototype, buffer, ids, count in the bake]
	var squares := {}             # Vector2i -> [slot * ROW + row, ...]


var W: Node
var _mutex := Mutex.new()
var _tasks := {}                  # kind:key -> worker task (-1: joined, its plot is in _ready)
var _ready: Array[Plot] = []
var _stands := {}                 # key (with "~" when flooded) -> Stand of a chunk that is up
var _spare := {}                  # the same for the last few asked about beyond


func setup(world: Node) -> void:
	W = world
	# what the workers read must not be made by two of them at once
	TreeKit.leaf("oak", 0.0, 0.0, Vector3.ONE)
	if W._look_cls and W._look_cls.has_method("site_tree_tint"):
		W._look_cls.site_tree_tint(W._look_cls.SITE_CITY.x, W._look_cls.SITE_CITY.y)


func count() -> int:
	return _tasks.size()


func busy(kind: int, key: String) -> bool:
	return _tasks.has("%d:%s" % [kind, key])


func ask(kind: int, key: String, wet: bool) -> void:
	var id := "%d:%s" % [kind, key]
	if not _tasks.has(id):
		_tasks[id] = WorkerThreadPool.add_task(_work.bind(kind, key, wet))


func _work(kind: int, key: String, wet: bool) -> void:
	var plot := read(kind, key, wet)
	_mutex.lock()
	_ready.append(plot)
	_mutex.unlock()


func take() -> Plot:
	if _tasks.is_empty():
		return null
	_mutex.lock()
	var plot: Plot = _ready.pop_front() if not _ready.is_empty() else null
	_mutex.unlock()
	if plot:
		var id := "%d:%s" % [plot.kind, plot.key]
		if int(_tasks[id]) >= 0:
			WorkerThreadPool.wait_for_task_completion(_tasks[id])
		_tasks.erase(id)
	return plot


func join() -> void:
	for id: String in _tasks:
		if int(_tasks[id]) >= 0:
			WorkerThreadPool.wait_for_task_completion(_tasks[id])
			_tasks[id] = -1          # waited for: a task's number is good for one wait


func _row(key: String, wet: bool) -> Dictionary:
	return W._fl_inst[key] if wet else W._inst.get(key, {})


func _file(row: Dictionary, wet: bool) -> String:
	return W.DIR + ("flooded/" if wet else "") + "instances/" + str(row.file)


static func _block(bytes: PackedByteArray, b: Dictionary) -> PackedFloat32Array:
	var off := int(b.offset)
	return bytes.slice(off, off + int(b.count) * int(b.stride) * 4).to_float32_array()


func read(kind: int, key: String, wet: bool) -> Plot:
	var plot := Plot.new()
	plot.kind = kind
	plot.key = key
	plot.wet = wet
	var row := _row(key, wet)
	if row.is_empty():
		return plot
	plot.file = _file(row, wet)
	if kind == FAR:
		plot.far = W.skyline.pack(W, key, row, plot.file)
		return plot
	var bytes := FileAccess.get_file_as_bytes(plot.file)
	if bytes.is_empty():
		return plot
	plot.stand = Stand.new()
	for bi in row.blocks.size():
		var b: Dictionary = row.blocks[bi]
		var proto := str(b.proto)
		if FieldStones.BAKED.has(proto):
			if proto == FieldStones.BAKED[0]:
				plot.blocks.append_array(W.field_stones.blocks(W, key))
			continue
		var stride := int(b.stride)
		var ids := PackedInt32Array()
		var buf: PackedFloat32Array = W.fix_block(key, proto, _block(bytes, b), stride, ids)
		if buf.is_empty():
			continue
		# the places' site trees: their leaf tints, which the bake drops (Look.site_tree_tints -> instance custom)
		if proto.begins_with("im_siteTree_") and W._look_cls and W._look_cls.has_method("site_tree_tints"):
			buf = W._look_cls.site_tree_tints(buf, stride)
		elif proto.begins_with("flora_flower"):
			buf = Lands.gather(buf, stride)                  # the lands' drifts and petal colours
		var beds = null
		if stride == 20 and W.grove.takes(proto):
			if W.grove.mute(W._protos.get(proto, {})):
				continue
			beds = W.grove.pack(proto, buf, ids)
		plot.blocks.append([b, buf, ids, beds])
		if W._is_tree(proto):
			_plant(plot.stand, bi, proto, buf, ids, int(b.count), stride)
	return plot


static func _plant(stand: Stand, block: int, proto: String, buf: PackedFloat32Array, ids: PackedInt32Array, count: int, stride: int) -> void:
	var slot := stand.rows.size() * ROW
	stand.rows.append([block, proto, buf, ids, count])
	for i in buf.size() / stride:
		var at := Vector2i(floori(buf[i * stride + 3] / SQUARE), floori(buf[i * stride + 11] / SQUARE))
		var list = stand.squares.get(at)
		if list == null:
			list = []
			stand.squares[at] = list
		list.append(slot + i)


## The trees of a chunk. One that is up has them at hand; for any other its tree blocks are read now.
func stand(key: String, wet: bool) -> Stand:
	var id := key + "~" if wet else key
	if _stands.has(id):
		return _stands[id]
	if _spare.has(id):
		return _spare[id]
	var out := Stand.new()
	var row := _row(key, wet)
	var bytes := FileAccess.get_file_as_bytes(_file(row, wet)) if not row.is_empty() else PackedByteArray()
	if not bytes.is_empty():
		for bi in row.blocks.size():
			var b: Dictionary = row.blocks[bi]
			if W._is_tree(str(b.proto)):
				var ids := PackedInt32Array()
				var buf: PackedFloat32Array = W.fix_block(key, str(b.proto), _block(bytes, b), int(b.stride), ids)
				if not buf.is_empty():
					_plant(out, bi, str(b.proto), buf, ids, int(b.count), int(b.stride))
	if _spare.size() >= SPARE:
		_spare.erase(_spare.keys()[0])
	_spare[id] = out
	return out


func keep(plot: Plot) -> void:
	if plot.stand:
		_stands[plot.key + "~" if plot.wet else plot.key] = plot.stand


func forget(key: String) -> void:
	_stands.erase(key)
	_stands.erase(key + "~")
