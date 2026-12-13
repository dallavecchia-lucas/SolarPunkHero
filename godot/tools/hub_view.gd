extends Node3D
## Dev harness: render the chamber from the hover point, fast.
## godot --path godot --fixed-fps 30 res://tools/hub_view.tscn
const OUT := "/tmp/claude-0/hubview"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Tuning.VARIANTS[0]["dark"]
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 45.0
	env.fog_depth_end = 115.0
	env.fog_depth_curve = 1.4
	env.fog_light_color = (Tuning.VARIANTS[0]["dark"] as Color).lerp(
		Tuning.VARIANTS[0]["strip"], 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(96, 112, 140)
	env.ambient_light_energy = 0.46
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62, 24, 0); key.light_energy = 1.15
	add_child(key)

	var hub := Hub.new()
	add_child(hub)
	hub.roll(1, 0)
	if OS.get_environment("TAG") == "1":
		hub._mats["wall"].albedo_color = Color(1, 0, 0)
		hub._mats["plate"].albedo_color = Color(0, 1, 0)
		hub._mats["struct"].albedo_color = Color(0, 0, 1)
		hub._mats["walk"].albedo_color = Color(1, 0, 1)
		for i in hub._stub_mats:
			hub._stub_mats[i].albedo_color = Color(1, 1, 0)

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 320.0
	add_child(cam)
	var eye := Vector3(0, Hub.HOVER_Y, 0)
	# eye position and look direction per view. The last two stand in the
	# doorway and halfway down the apron — what the player sees on the way in,
	# which is the stretch the lane dressing is for.
	var views = {
		"fwd": [eye, Vector3(0, -0.1, -1)],
		"corner": [eye, Vector3(-1, -0.15, -1)],
		"side": [eye, Vector3(1, 0.05, -0.2)],
		"doorway": [Vector3(0, Tuning.CAM_Y, Hub.HALF - 1.0), Vector3(0, -0.05, -1)],
		"apron": [Vector3(0, Tuning.CAM_Y, 24.0), Vector3(0, -0.02, -1)],
	}
	for name in views:
		var spot: Vector3 = views[name][0]
		var dir: Vector3 = views[name][1]
		cam.look_at_from_position(spot, spot + dir.normalized() * 10.0, Vector3.UP)
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	get_tree().quit()
