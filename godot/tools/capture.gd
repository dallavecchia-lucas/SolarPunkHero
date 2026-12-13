extends Node
## Dev harness: showcase a whole crossing — run, fly in, choose, fly out, run.
## godot --path godot --fixed-fps 30 res://tools/capture.tscn

const OUT_DIR := "/tmp/claude-0/cap"

var main: Node3D
var _recording := ""
var _frame := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(40)

	await _crossing("hall_to_hall", 2)     # WEST: a side doorway
	await _crossing("hall_to_fall", 5)     # DOWN: into the well
	await _crossing("shaft_to_hall", -1)   # back out of the shaft, any hall
	get_tree().quit()


## Run up to a crossing, aim at `face`, fire, and keep filming into the exit.
func _crossing(name: String, face: int) -> void:
	main.next_gate = main.distance + 30.0
	while main.phase != main.Phase.APPROACH:
		await get_tree().process_frame
	_recording = name
	_frame = 0
	while main.phase != main.Phase.HUB:
		await get_tree().process_frame
	_shot("%s_arrive" % name)
	await _wait(45)

	var target := face
	if target < 0:
		for i in Hub.FACES.size():
			if i != main._hub.entry_face and absf((Hub.FACES[i]["dir"] as Vector3).y) < 0.5:
				target = i
				break
	# turn the view the way a player would drag it
	await _steer_to(target)
	await _wait(25)
	_shot("%s_aimed" % name)
	main._try_commit()
	await _wait(200)
	_shot("%s_out" % name)
	_recording = ""


## Push the stick the way a hand would: lean on it while the doorway is well
## off to the side, let go as it comes round, and let the momentum carry the
## last few degrees. It does not land exactly on the axis, which is the point
## — the harness used to slerp the camera straight onto the exit vector and
## the footage looked like a menu being swiped rather than someone looking
## around a room.
func _steer_to(face: int) -> void:
	var dir: Vector3 = Hub.FACES[face]["dir"]
	main.look_override_on = true
	for i in 180:
		var err: Vector2 = main.look_error(dir)
		var push := 0.0
		if absf(err.x) > 0.26:                      # coast the last 15 degrees
			push = clampf(err.x * 1.3, -1.0, 1.0)
		main.look_override = Vector2(push, clampf(err.y * 1.6, -1.0, 1.0))
		await get_tree().process_frame
		if push == 0.0 and main.look_vel.length() < 0.05:
			break
	main.look_override = Vector2.ZERO
	await _wait(14)
	main.look_override_on = false


func _process(_delta: float) -> void:
	if _recording != "":
		_grab("%s/%s_%04d.png" % [OUT_DIR, _recording, _frame])
		_frame += 1


func _shot(name: String) -> void:
	_grab("%s/shot_%s.png" % [OUT_DIR, name])


func _grab(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame
