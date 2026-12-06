extends SceneTree
## Contact sheet (tools/godot.sh --headless --path . -s res://tools/look/contact-sheet.gd -- out.jpg …): out.jpg rowA_left.png rowA_right.png rowB_left.png … (missing files leave a grey cell).
## Left column = web, right = Godot; a thin orange (web) / blue (Godot) bar marks each cell's top.
const W := 800
const H := 450
const GAP := 8
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	var cells := a.slice(1)
	var rows := int(ceil(cells.size() / 2.0))
	var sheet := Image.create(W * 2 + GAP * 3, rows * (H + GAP) + GAP, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.12, 0.12, 0.14))
	for i in cells.size():
		var x := GAP + (i % 2) * (W + GAP)
		var y := GAP + (i / 2) * (H + GAP)
		var img := Image.load_from_file(cells[i]) if FileAccess.file_exists(cells[i]) else null
		if img == null:
			sheet.fill_rect(Rect2i(x, y, W, H), Color(0.3, 0.3, 0.3))
			continue
		img.convert(Image.FORMAT_RGB8)
		img.resize(W, H, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(x, y))
		var web := cells[i].contains("/play/")
		sheet.fill_rect(Rect2i(x, y, W, 4), Color(1.0, 0.55, 0.1) if web else Color(0.2, 0.55, 1.0))
	sheet.save_jpg(out, 0.88)
	print("sheet ", out, " ", sheet.get_size())
	quit(0)
