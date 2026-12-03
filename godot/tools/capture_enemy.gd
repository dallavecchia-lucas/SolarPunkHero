extends Node
## Dev harness: stage a sentinel encounter and record it.
## Run with: godot --path godot --fixed-fps 30 res://tools/capture_enemy.tscn

const OUT_DIR := "/tmp/claude-0/cap2"

var main: Node3D
var _recording := ""
var _frame := 0
var _hold_sweep := true


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	# stage before the stock patrol gets a look at us
	await _wait(2)

	# --- walk straight into a cone ---------------------------------------
	# the runner sits a little wide of the sentinel: still inside the cone, but
	# not standing in front of the thing the clip is meant to show
	_stage(0.0)
	await _wait(30)
	_shot("approach")
	_recording = "spotted"
	_frame = 0
	await _wait(170)
	_recording = ""

	# --- and again, steering around it ------------------------------------
	main.phase = main.Phase.DIVE
	main.spotted = false
	_stage(0.0)
	await _wait(20)
	_recording = "evade"
	_frame = 0
	await _wait(18)
	main.player_x = -2.6            # slide wide of the cone before it fills
	await _wait(130)
	_recording = ""
	_shot("evaded")

	# --- a clear look at the unit itself ----------------------------------
	main.phase = main.Phase.DIVE
	main.spotted = false
	_stage(-1.6)
	main._patrol._units[0].position.x = 2.0
	await _wait(62)
	_shot("unit")
	get_tree().quit()


## Put one sweeper directly ahead and push the rest out of the way.
func _stage(player_x: float) -> void:
	var patrol = main._patrol
	patrol.detection = 0.0
	patrol.spotted = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in patrol._units.size():
		var unit = patrol._units[i]
		unit.reset(-600.0 - i * 40.0, rng)
	var lead = patrol._units[0]
	lead.reset(-30.0, rng)
	lead.kind = 0                   # Sentinel.Kind.SWEEPER
	lead.position.x = 0.7
	main.player_x = player_x
	main.camera_x = player_x


func _process(_delta: float) -> void:
	# hold the lead unit's sweep still, so the demo is the same every run
	if _hold_sweep and main != null:
		main._patrol._units[0]._sweep_phase = 0.0
	if _recording != "":
		_grab("%s/%s_%04d.png" % [OUT_DIR, _recording, _frame])
		if _frame % 5 == 0:
			print("%s f=%d det=%.2f lead_z=%.1f" % [_recording, _frame,
				main._patrol.detection, main._patrol._units[0].position.z])
		_frame += 1


func _shot(name: String) -> void:
	_grab("%s/shot_%s.png" % [OUT_DIR, name])


func _grab(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame
