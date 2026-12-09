extends Node3D
const OUT := "/tmp/claude-0/vaultview"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(26, 26, 32)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(150, 160, 180)
	env.ambient_light_energy = 1.1
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 25, 0); key.light_energy = 1.8
	add_child(key)
	var r := Runner.new()
	add_child(r)
	var cam := Camera3D.new()
	add_child(cam)
	# the chase view: the only angle the player ever sees the vault from
	cam.look_at_from_position(Vector3(0, 1.9, -4.6), Vector3(0, 1.6, 0), Vector3.UP)
	await get_tree().process_frame
	r.vault(Runner.Pose.ASCEND)
	var n := 24
	for i in n:
		for k in 2:
			r.step(1.0 / 30.0, Tuning.BASE_SPEED)
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/v%02d.png" % [OUT, i])
	get_tree().quit()
