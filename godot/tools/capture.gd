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
	# turn the view the way a player would drag it, over about a second.
	# Snapping yaw/pitch in one frame was a capture artefact that made the
	# footage look like the game was cutting between angles.
	var dir: Vector3 = Hub.FACES[target]["dir"]
	for i in 48:
		main.aim_at(dir, 0.08)
		await get_tree().process_frame
	await _wait(25)
	_shot("%s_aimed" % name)
	main._try_commit()
	await _wait(200)
	_shot("%s_out" % name)
	_recording = ""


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
