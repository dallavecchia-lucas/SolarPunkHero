extends Node3D
## Dev harness: hold the runner in one authored pose and look at it from three
## sides. Reasoning about Mixamo bone axes from the chase camera alone is
## guesswork — a side view settles what a table actually does.
## POSE=DIVE|LAND|TUCK godot --path godot --fixed-fps 30 res://tools/pose_view.tscn
const OUT := "/tmp/claude-0/poseview"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(24, 26, 32)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(170, 180, 200)
	env.ambient_light_energy = 1.3
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-34, 28, 0); key.light_energy = 1.7
	add_child(key)

	var r := Runner.new()
	add_child(r)
	await get_tree().process_frame
	# the run cycle is playing by default and would overwrite every bone
	r._anim.stop()
	r._stowed.visible = true
	r._wings.visible = false

	var want := OS.get_environment("POSE")
	var table: Dictionary = Runner.POSE_DIVE
	if want == "LAND":
		table = Runner.POSE_LAND
	elif want == "TUCK":
		table = Runner.POSE_TUCK
	# ARM="x,y,z" overrides both shoulders, mirrored on z. Mixamo deltas are
	# applied in the bone's own space, so which euler does what is not
	# guessable — sweep it here instead of in the game.
	var arm := OS.get_environment("ARM")
	if arm != "":
		var p := arm.split(",")
		var e := Vector3(float(p[0]), float(p[1]), float(p[2]))
		table = table.duplicate()
		table["mixamorig_LeftArm"] = Vector3(e.x, e.y, -e.z)
		table["mixamorig_RightArm"] = Vector3(e.x, e.y, e.z)
	r._apply_pose(table, 1.0)

	var cam := Camera3D.new()
	add_child(cam)
	var views = {"behind": Vector3(0, 1.1, -3.4), "side": Vector3(3.4, 1.1, 0),
		"front": Vector3(0, 1.1, 3.4)}
	for name in views:
		cam.look_at_from_position(views[name], Vector3(0, 0.95, 0), Vector3.UP)
		for i in 3:
			r._apply_pose(table, 1.0)
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	get_tree().quit()
