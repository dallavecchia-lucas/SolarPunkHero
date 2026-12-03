extends Node3D
## Solar Punk Hero — Godot vertical slice.
##
## Scope: empty hallway + one working intersection. The phase machine, speed
## tuning and exit rules are ported from the canvas build at
## ../SolarPunkHero.html, which stays the design reference. Still to come:
## CLIMB / FALL shafts, balcony walking, audio.

enum Phase { DIVE, APPROACH, HUB, COMMIT, CRASH }

const APPROACH_Z := 18.0      ## where the chamber first appears ahead
const COMMIT_PUSH := 3.8      ## how far past the cube wall the grapple throws you
const HUB_EYE_DRIFT := 0.66
const CRASH_DUR := 1.15

var phase: int = Phase.DIVE
var distance := 0.0
var speed := Tuning.BASE_SPEED
var variant := 0
var next_gate := 0.0

var player_x := 0.0
var camera_x := 0.0
var boost_t := 0.0
var boost_cd := 0.0
var grid_boost := 0.0

var approach_z := 0.0
var hub_timer := 0.0
var yaw := 0.0
var pitch := 0.0
var commit_t := 0.0
var chosen_exit := 0
var crash_t := 0.0
var shake := 0.0

var _camera: Camera3D
var _corridor: Corridor
var _player: Player
var _hub: Hub
var _hud: Hud
var _env: Environment


func _ready() -> void:
	randomize()

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 6.0
	_env.fog_depth_end = 55.0
	_env.fog_depth_curve = 1.4
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.05
	_camera.far = 200.0
	_camera.position = Vector3(0, Tuning.CAM_Y, 0)
	add_child(_camera)

	_corridor = Corridor.new()
	add_child(_corridor)

	_player = Player.new()
	_player.position = Vector3(0, 0, -Player.AHEAD)
	add_child(_player)

	_hub = Hub.new()
	_hub.visible = false
	add_child(_hub)

	_hud = Hud.new()
	add_child(_hud)

	_apply_variant(0)
	next_gate = randf_range(Tuning.GATE_FIRST_MIN, Tuning.GATE_FIRST_MAX)


func _apply_variant(index: int) -> void:
	variant = index % Tuning.VARIANTS.size()
	_corridor.set_variant(variant)
	var v: Dictionary = Tuning.VARIANTS[variant]
	_env.background_color = v["dark"]
	_env.fog_light_color = v["dark"]


func _unhandled_input(event: InputEvent) -> void:
	# Drag to look, as in the canvas build. Pointer lock is deliberately NOT
	# used: browsers reject it without a user gesture, and the web build is the
	# shipping target.
	if event is InputEventMouseMotion and phase == Phase.HUB \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x * 0.005
		pitch = clampf(pitch - event.relative.y * 0.005, -PI * 0.5, PI * 0.5)
	elif event.is_action_pressed("boost"):
		if phase == Phase.HUB:
			_try_commit()
		elif phase == Phase.DIVE or phase == Phase.APPROACH:
			_try_boost()


func _process(delta: float) -> void:
	match phase:
		Phase.DIVE, Phase.APPROACH:
			_run(delta)
		Phase.HUB:
			_update_hub(delta)
		Phase.COMMIT:
			_update_commit(delta)
		Phase.CRASH:
			_update_crash(delta)

	shake *= pow(0.02, delta)
	_update_hud()


# ---- running the hallway ----------------------------------------------------
func _run(delta: float) -> void:
	boost_t = maxf(0.0, boost_t - delta)
	boost_cd = maxf(0.0, boost_cd - delta)
	var gliding := Input.is_action_pressed("glide")
	var boosting := boost_t > 0.0

	var target := Tuning.BASE_SPEED
	if boosting:
		target *= Tuning.BOOST_MULT
	elif gliding:
		target *= Tuning.GLIDE_MULT
	speed = lerpf(speed, target, clampf(delta * 3.0, 0.0, 1.0))
	grid_boost = lerpf(grid_boost, 1.0 if boosting else 0.0, clampf(delta * 6.0, 0.0, 1.0))

	var steer := Input.get_axis("steer_left", "steer_right")
	player_x = clampf(player_x + steer * Tuning.STEER_SPEED * delta,
		-Tuning.STEER_LIMIT, Tuning.STEER_LIMIT)
	camera_x = lerpf(camera_x, player_x, clampf(delta * 6.0, 0.0, 1.0))

	var advanced := speed * delta
	distance += advanced
	_corridor.advance(advanced, grid_boost)
	_player.step(delta, steer, speed, gliding)
	_player.position.x = player_x

	_camera.position = Vector3(camera_x, Tuning.CAM_Y, 0) + _shake_offset()
	_camera.rotation = Vector3(0, 0, -(player_x - camera_x) * 0.08)
	_camera.fov = lerpf(_camera.fov, 82.0 if boosting else 70.0, clampf(delta * 6.0, 0.0, 1.0))

	if phase == Phase.DIVE and distance >= next_gate:
		phase = Phase.APPROACH
		approach_z = APPROACH_Z
		_hub.roll()
		_hub.visible = true
	elif phase == Phase.APPROACH:
		approach_z -= advanced
		_hub.position = Vector3(0, Tuning.CAM_Y, -approach_z)
		if approach_z <= 0.0:
			_enter_hub()


func _try_boost() -> void:
	if boost_cd > 0.0 or boost_t > 0.0:
		return
	boost_t = Tuning.BOOST_DUR
	boost_cd = Tuning.BOOST_CD
	shake = 4.0


func _shake_offset() -> Vector3:
	if shake <= 0.01:
		return Vector3.ZERO
	var s := shake * 0.012
	return Vector3(randf_range(-s, s), randf_range(-s, s), 0)


# ---- the intersection -------------------------------------------------------
func _enter_hub() -> void:
	phase = Phase.HUB
	hub_timer = Tuning.HUB_TIMER
	yaw = 0.0
	pitch = 0.0
	player_x = 0.0
	camera_x = 0.0
	_hub.position = Vector3(0, Tuning.CAM_Y, 0)
	_player.visible = false
	# the chamber replaces the tunnel outright, as it does in the canvas build
	_corridor.visible = false


func _look_dir() -> Vector3:
	return Vector3(
		-sin(yaw) * cos(pitch),
		sin(pitch),
		-cos(yaw) * cos(pitch)
	)


func _update_hub(delta: float) -> void:
	var rs := Tuning.HUB_LOOK_SPEED * delta
	yaw -= Input.get_axis("steer_left", "steer_right") * rs
	pitch = clampf(pitch + Input.get_axis("look_down", "look_up") * rs, -PI * 0.5, PI * 0.5)

	var look := _look_dir()
	_hub.aim(look)

	_camera.position = Vector3(0, Tuning.CAM_Y, 0) + look * HUB_EYE_DRIFT + _shake_offset()
	_camera.rotation = Vector3(pitch, yaw, 0)
	_camera.fov = lerpf(_camera.fov, 80.0, clampf(delta * 5.0, 0.0, 1.0))

	hub_timer -= delta
	if hub_timer <= 0.0:
		_start_crash()


func _try_commit() -> void:
	if _hub.locked < 0:
		return
	phase = Phase.COMMIT
	chosen_exit = _hub.locked
	commit_t = 0.0
	# the world BECOMES the chosen tube right now, so the launch lands on the
	# corridor it previewed (same handoff as the canvas build)
	_apply_variant(_hub.exit_variants[chosen_exit])


func _update_commit(delta: float) -> void:
	commit_t += delta
	var t := clampf(commit_t / Tuning.COMMIT_DUR, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)

	var dir: Vector3 = Tuning.EXITS[chosen_exit]["dir"]
	var off := eased * (Tuning.GATE_CHAMBER_R + COMMIT_PUSH)
	_camera.position = Vector3(0, Tuning.CAM_Y, 0) + dir * off
	_camera.rotation = Vector3(lerpf(pitch, 0.0, eased), lerpf(yaw, 0.0, eased), 0)

	if t >= 1.0:
		_finish_commit()


func _finish_commit() -> void:
	phase = Phase.DIVE
	_hub.visible = false
	_player.visible = true
	_corridor.visible = true
	_camera.position = Vector3(0, Tuning.CAM_Y, 0)
	_camera.rotation = Vector3.ZERO
	next_gate = distance + randf_range(Tuning.GATE_NEXT_MIN, Tuning.GATE_NEXT_MAX)


# ---- failure ----------------------------------------------------------------
func _start_crash() -> void:
	phase = Phase.CRASH
	crash_t = 0.0
	shake = 9.0


func _update_crash(delta: float) -> void:
	crash_t += delta
	_camera.position = Vector3(0, Tuning.CAM_Y, 0) + _shake_offset()
	if crash_t > CRASH_DUR:
		_restart()


func _restart() -> void:
	distance = 0.0
	speed = Tuning.BASE_SPEED
	player_x = 0.0
	camera_x = 0.0
	boost_t = 0.0
	boost_cd = 0.0
	next_gate = randf_range(Tuning.GATE_FIRST_MIN, Tuning.GATE_FIRST_MAX)
	_apply_variant(0)
	_finish_commit()


func _update_hud() -> void:
	var mode := "BASE"
	match phase:
		Phase.HUB:
			mode = "HUB"
		Phase.COMMIT:
			mode = "GRAPPLE"
		Phase.CRASH:
			mode = "CRASH"
		_:
			if boost_t > 0.0:
				mode = "BOOST"
			elif Input.is_action_pressed("glide"):
				mode = "GLIDE"
	_hud.update(distance, mode, Tuning.VARIANTS[variant]["name"], hub_timer, _hub.locked_label())
