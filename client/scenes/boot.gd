extends Node3D
## The main scene: owns the world root and the UI layer, then hands them to G, which starts every system.

@onready var world: Node3D = $World
@onready var ui: CanvasLayer = $UI


func _ready() -> void:
	if G.preparing_title() and not OS.has_feature("web"):
		# Draw the existing loading artwork once before synchronous script
		# imports. Web keeps its own transfer view until the game is ready.
		var sheet := preload("res://ui/screens/loading.gd").new()
		ui.add_child(sheet)
		sheet.first_paint()
		G.on("boot:progress", sheet.progress)
		await get_tree().process_frame
		await get_tree().process_frame
		await G.start(world, ui)
		G.off("boot:progress", sheet.progress)
		sheet.queue_free()
		return
	G.start(world, ui)
