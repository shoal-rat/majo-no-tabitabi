extends RefCounted

const Soil := preload("res://systems/world/yard_ground.gd")


func run(t) -> void:
	var probe := PackedByteArray()
	probe.resize(256 * 256 * 8)
	var i := 8 * (128 * 256 + 128)
	probe.encode_half(i, 2.5)
	probe.encode_half(i + 2, 30)
	probe.encode_half(i + 4, 17)
	probe.encode_half(i + 6, 0.4)
	var sample := [{"kind":"well", "x":10, "z":10, "angle":0.0}]
	var soil := Soil.new()
	var old := probe.duplicate()
	soil.stamp(probe, 256, sample)
	t.ok(probe.decode_half(i + 2) > 0.0 and probe.decode_half(i + 2) < 0.45, "earthen ground at the well")
	probe.encode_half(i + 2, 30)
	t.ok(old == probe, "height, water, shade and outlying texels untouched")
	probe.encode_half(i + 2, -1.5)
	soil.stamp(probe, 256, sample)
	t.eq(probe.decode_half(i + 2), -1.5, "old stone paving wins")
	await t.boot()
	var w = t.root.get_node("G").sys("world")
	for p in [Vector2(1150,250), Vector2(1165,250), Vector2(880,-215), Vector2(-1380,-520),
			Vector2(2355,-15), Vector2(-1275,210), Vector2(-740,-580), Vector2(450,-660)]:
		t.ok(_field(w, p) < 0.88, "clear place to stand at " + str(p))
	t.ok(_field(w, Vector2(893,-221)) > 2.0, "trees and grass return outside the timber stacks")   # east of the moor's footpath


func _field(w, p: Vector2) -> float:
	var a := Vector2i(((p + Vector2(2560, 2560)) * 0.5).floor())
	var k := a.x / 128 + (a.y / 128) * 20
	var raw: PackedByteArray = w.understory._fields[k].decompress(128 * 128 * 8, FileAccess.COMPRESSION_FASTLZ)
	return raw.decode_half(((a.y % 128) * 128 + a.x % 128) * 8 + 2)
