extends Node3D
## The main scene: owns the world root and the UI layer, then hands them to G, which starts every system.

@onready var world: Node3D = $World
@onready var ui: CanvasLayer = $UI


func _ready() -> void:
	G.start(world, ui)
