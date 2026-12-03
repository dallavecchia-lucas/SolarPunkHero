extends Node
const OUT := "/tmp/claude-0/cap3"
func _ready() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 120:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT + "/hall.png")
	get_tree().quit()
