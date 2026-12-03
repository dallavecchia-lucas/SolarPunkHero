extends Node3D
const CANDIDATES := [Vector3(0, 90, 0)]
func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(20, 20, 26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(150, 160, 180)
	env.ambient_light_energy = 1.3
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-25, 35, 0); key.light_energy = 2.0
	add_child(key)
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	for i in CANDIDATES.size():
		var s := Sentinel.new()
		add_child(s)
		s.reset(0.0, rng)
		s.position.x = 0.0
		s.step(0.0, 0.0)
		var gun := s.find_child("gun", true, false)
		if gun != null:
			gun.rotation_degrees = CANDIDATES[i]
		for c in s.get_children():
			if c is MeshInstance3D:
				c.visible = false      # hide the cones for this view
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(3.0, 1.15, 0.6), Vector3(0.0, 1.0, 0.1), Vector3.UP)
	for i in 40:
		await get_tree().process_frame
		for c in get_children():
			if c is Sentinel:
				c.step(0.016, 0.0)
	for c in get_children():
		if c is Sentinel:
			print("mount=", c._mount.global_position, " gun=", c._gun.global_position)
	get_viewport().get_texture().get_image().save_png("/tmp/claude-0/unit_view.png")
	get_tree().quit()
