extends Node
## Dev harness: drive the game through specific states and dump frames.
##
## Not part of the game — excluded from exports. Run it with:
##   godot --path godot res://tools/capture.tscn
## Frames land in OUT_DIR as 320x180 PNGs (one per rendered frame while
## recording), which the shell pipeline upscales with nearest-neighbour.

const OUT_DIR := "/tmp/claude-0/cap"

var main: Node3D
var _recording := ""
var _frame := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _settle(120)

	# --- hallway ---------------------------------------------------------
	await _wait(60)
	_shot("hallway")

	# --- hallway -> CLIMB, recorded ---------------------------------------
	await _to_hub()
	_shot("hub")
	await _record("tunnel_to_climb", 1)   # exit index 1 = UP
	_shot("climb")
	await _wait(150)
	_shot("climb_settled")

	# --- back to the hallway, then -> FALL --------------------------------
	main.mode = main.Mode.FLAT
	main._finish_commit()
	await _wait(90)
	await _to_hub()
	await _record("tunnel_to_fall", 2)    # exit index 2 = DOWN
	_shot("fall")
	await _wait(150)
	_shot("fall_settled")

	get_tree().quit()


## Run the game up to the next intersection and let the entry glide finish.
func _to_hub() -> void:
	main.distance = main.next_gate - 2.0
	while main.phase != main.Phase.HUB:
		await get_tree().process_frame
	await _wait(70)


## Aim at `exit_index`, fire the grapple, and record the whole transition.
func _record(name: String, exit_index: int) -> void:
	var dir: Vector3 = Tuning.EXITS[exit_index]["dir"]
	main.pitch = asin(dir.y)
	main.yaw = 0.0
	await _wait(20)                      # a beat on the locked exit
	_recording = name
	_frame = 0
	await _wait(25)
	main._try_commit()
	await _wait(150)                     # through the grapple and into the tube
	_recording = ""


func _process(_delta: float) -> void:
	if _recording != "":
		_grab("%s/%s_%04d.png" % [OUT_DIR, _recording, _frame])
		_frame += 1


func _shot(name: String) -> void:
	_grab("%s/shot_%s.png" % [OUT_DIR, name])


func _grab(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)


func _settle(n: int) -> void:
	await _wait(n)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame
