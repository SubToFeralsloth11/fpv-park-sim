extends SceneTree
## Headless timing of world generation: godot --headless --path . -s res://tools/time_build.gd
func _init() -> void:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	await process_frame
	quit()
