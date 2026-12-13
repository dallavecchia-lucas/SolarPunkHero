extends Node
## Dev harness: the approach into a crossing, sampled at set distances from the
## middle. Cheap — it renders the real scene but only saves a handful of
## frames, so it is the one to reach for when tuning the apron or the vault.
## godot --path godot --fixed-fps 30 res://tools/lane_view.tscn

const OUT := "/tmp/claude-0/lane"
const MARKS := [34.0, 28.0, 22.0, 16.0, 11.0, 7.0, 4.0, 2.0]

var main: Node3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 40:
		await get_tree().process_frame

	main.next_gate = main.distance + 20.0
	while main.phase != main.Phase.APPROACH:
		await get_tree().process_frame

	var left := MARKS.duplicate()
	while main.phase == main.Phase.APPROACH and not left.is_empty():
		var d: float = main._distance_to_hub()
		if d <= left[0]:
			var name := "d%02d" % int(round(left[0]))
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
			print("saved %s at %.1f m" % [name, d])
			left.pop_front()
		await get_tree().process_frame

	for i in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s/settled.png" % OUT)

	# and back out again: aim at a side doorway the way a player would drag
	# the view, throw the grapple, and sample the dive frame by frame
	var target := -1
	for i in Hub.FACES.size():
		if i != main._hub.entry_face and absf((Hub.FACES[i]["dir"] as Vector3).y) < 0.5:
			target = i
			break
	var dir: Vector3 = Hub.FACES[target]["dir"]
	for i in 48:
		main.aim_at(dir, 0.08)
		await get_tree().process_frame
	main._try_commit()
	for i in 44:
		if i % 3 == 0:
			get_viewport().get_texture().get_image().save_png(
				"%s/out%02d.png" % [OUT, i / 3])
		await get_tree().process_frame
	get_tree().quit()
