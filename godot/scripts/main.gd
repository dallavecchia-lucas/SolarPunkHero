extends Node3D
## Solar Punk Hero — Godot port.
##
## Phase machine and tuning ported from the canvas build at
## ../SolarPunkHero.html, which stays the design reference.
##
## Two axes of state, as in the original:
##   phase — where you are in the run (hallway, entering a crossing, aiming, ...)
##   mode  — how you are moving (flat hallway, climbing a shaft, falling one)
## The hallway and the shaft are different worlds; the intersection is the
## airlock between them, and it always re-frames to its own canonical heading
## so the five exits stay in fixed screen directions.

enum Phase { DIVE, APPROACH, HUB, COMMIT, CRASH }
enum Mode { FLAT, CLIMB, FALL }

const APPROACH_Z := 18.0
const COMMIT_PUSH := 3.8
const HUB_EYE_DRIFT := 0.66
const CRASH_DUR := 1.15
const MODE_KEYS := {Mode.FLAT: "flat", Mode.CLIMB: "climb", Mode.FALL: "fall"}

var phase: int = Phase.DIVE
var mode: int = Mode.FLAT
var distance := 0.0
var speed := Tuning.BASE_SPEED
var variant := 0
var next_gate := 0.0

var player_x := 0.0               ## hallway: position across the floor
var camera_x := 0.0
var cross := Vector2.ZERO         ## shaft: position in the tube's cross-section
var cam_cross := Vector2.ZERO
var boost_t := 0.0
var boost_cd := 0.0
var grid_boost := 0.0

var approach_z := 0.0
var hub_timer := 0.0
var entry_t := 0.0
var entry_rot := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var commit_t := 0.0
var commit_from := Vector3.ZERO
var chosen_exit := 0
var crash_t := 0.0
var shake := 0.0
var spotted := false

var _camera: Camera3D
var _corridor: Corridor
var _shaft: Shaft
var _runner: Runner
var _hub: Hub
var _patrol: Patrol
var _hud: Hud
var _env: Environment


func _ready() -> void:
	randomize()

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 10.0
	_env.fog_depth_end = 72.0
	_env.fog_depth_curve = 1.4
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	# the model is lit, unlike the shader-painted world, so give it one key light
	var key := DirectionalLight3D.new()
	# steep and weak: the hall is lit by its own lamps and the roof glazing,
	# not by a sun. The key is only there to put edges on the structure.
	key.rotation_degrees = Vector3(-62, 24, 0)
	key.light_energy = 1.15
	add_child(key)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color8(96, 112, 140)
	_env.ambient_light_energy = 0.46

	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.05
	_camera.far = 200.0
	add_child(_camera)

	_corridor = Corridor.new()
	add_child(_corridor)

	_shaft = Shaft.new()
	_shaft.position = Vector3(0, Tuning.CAM_Y, 0)
	_shaft.visible = false
	add_child(_shaft)

	_runner = Runner.new()
	add_child(_runner)

	_patrol = Patrol.new()
	add_child(_patrol)

	_hub = Hub.new()
	_hub.visible = false
	add_child(_hub)

	# the dither pass sits between the world and the HUD: everything 3D goes
	# through the console's 15-bit framebuffer, the text does not
	var post := CanvasLayer.new()
	post.layer = 0
	var screen := ColorRect.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post_mat := ShaderMaterial.new()
	post_mat.shader = load("res://shaders/ps1_post.gdshader")
	screen.material = post_mat
	post.add_child(screen)
	add_child(post)

	_hud = Hud.new()
	_hud.layer = 2
	add_child(_hud)

	_apply_variant(0)
	next_gate = randf_range(Tuning.GATE_FIRST_MIN, Tuning.GATE_FIRST_MAX)
	_place_world()


func _apply_variant(index: int) -> void:
	variant = index % Tuning.VARIANTS.size()
	_corridor.set_variant(variant)
	_shaft.set_variant(variant)
	var v: Dictionary = Tuning.VARIANTS[variant]
	_env.background_color = v["dark"]
	# haze, not blackness: the far end of the hall should fade into lit dust
	_env.fog_light_color = (v["dark"] as Color).lerp(v["strip"], 0.30)


# ---- orientation ------------------------------------------------------------
## Which way the world streams past, in world space.
func travel_dir() -> Vector3:
	match mode:
		Mode.CLIMB:
			return Vector3.UP
		Mode.FALL:
			return Vector3.DOWN
		_:
			return Vector3.FORWARD


## The camera's resting heading for the current mode: level down the hallway,
## craned up the shaft you are climbing, down the one you are falling.
func mode_rotation() -> Vector3:
	match mode:
		Mode.CLIMB:
			return Vector3(PI * 0.5, 0, 0)
		Mode.FALL:
			return Vector3(-PI * 0.5, 0, 0)
		_:
			return Vector3.ZERO


func _place_world() -> void:
	var flat := mode == Mode.FLAT
	_corridor.visible = flat
	_shaft.visible = not flat
	# sentinels patrol the hallways only — the shafts are theirs to fall through
	_patrol.visible = flat
	if flat:
		_patrol.reset()
	else:
		# nothing is watching in a shaft, so the meter must not sit there part
		# full — Patrol only decays while it is being stepped
		_patrol.detection = 0.0
		_patrol.spotted = false
	# a shaft is read end-on, so it needs the fog to close in sooner than the
	# hallway does or the whole tube stays legible to the vanishing point
	_env.fog_depth_end = 72.0 if flat else 120.0
	# a shaft is lit from its own galleries, and the camera spends its time
	# looking at undersides: it needs more bounce than the hall does
	_env.ambient_light_energy = 0.46 if flat else 0.62
	if flat:
		_runner.set_pose(Runner.Pose.RUN)
	else:
		_runner.set_pose(Runner.Pose.ASCEND if mode == Mode.CLIMB else Runner.Pose.SKYDIVE)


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


# ---- travelling -------------------------------------------------------------
func _target_speed(boosting: bool, gliding: bool) -> float:
	match mode:
		Mode.FALL:
			return Tuning.BASE_SPEED * (Tuning.FALL_BOOST if boosting else Tuning.FALL_MULT)
		Mode.CLIMB:
			return Tuning.BASE_SPEED * (Tuning.CLIMB_BOOST if boosting else Tuning.CLIMB_MULT)
		_:
			if boosting:
				return Tuning.BASE_SPEED * Tuning.BOOST_MULT
			return Tuning.BASE_SPEED * (Tuning.GLIDE_MULT if gliding else 1.0)


func _run(delta: float) -> void:
	boost_t = maxf(0.0, boost_t - delta)
	boost_cd = maxf(0.0, boost_cd - delta)
	var gliding := Input.is_action_pressed("glide") and mode == Mode.FLAT
	var boosting := boost_t > 0.0

	speed = lerpf(speed, _target_speed(boosting, gliding), clampf(delta * 3.0, 0.0, 1.0))
	grid_boost = lerpf(grid_boost, 1.0 if boosting else 0.0, clampf(delta * 6.0, 0.0, 1.0))

	var advanced := speed * delta
	distance += advanced

	if mode == Mode.FLAT:
		_run_flat(delta, advanced)
	else:
		_run_shaft(delta, advanced)

	_runner.step(delta, speed)
	_camera.fov = lerpf(_camera.fov, 82.0 if boosting else 70.0, clampf(delta * 6.0, 0.0, 1.0))

	if phase == Phase.DIVE and distance >= next_gate:
		phase = Phase.APPROACH
		approach_z = APPROACH_Z
		_hub.roll()
		_hub.visible = true
	elif phase == Phase.APPROACH:
		approach_z -= advanced
		_hub.position = Vector3(0, Tuning.CAM_Y, 0) + travel_dir() * approach_z
		if approach_z <= 0.0:
			_enter_hub()


func _run_flat(delta: float, advanced: float) -> void:
	var steer := Input.get_axis("steer_left", "steer_right")
	player_x = clampf(player_x + steer * Tuning.STEER_SPEED * delta,
		-Tuning.STEER_LIMIT, Tuning.STEER_LIMIT)
	camera_x = lerpf(camera_x, player_x, clampf(delta * 6.0, 0.0, 1.0))

	_corridor.advance(advanced, grid_boost)

	# the runner's chest is what the cones are tested against
	if _patrol.step(delta, advanced, Vector3(player_x, 1.0, -Runner.AHEAD)):
		_start_crash(true)

	_camera.position = Vector3(camera_x, Tuning.CAM_Y, 0) + _shake_offset()
	_camera.rotation = Vector3(0, 0, -(player_x - camera_x) * 0.08)
	_runner.position = Vector3(player_x, 0, -Runner.AHEAD)
	_runner.rotation = Vector3.ZERO


## In a shaft you move freely across the circular cross-section, and the camera
## only partly follows — the tube edge must never leave frame.
func _run_shaft(delta: float, advanced: float) -> void:
	var move := Vector2(
		Input.get_axis("steer_left", "steer_right"),
		Input.get_axis("look_up", "look_down")
	)
	if move.length() > 1.0:
		move = move.normalized()
	cross += move * Tuning.SHAFT_STEER * delta
	if cross.length() > Tuning.SHAFT_LIMIT:
		cross = cross.normalized() * Tuning.SHAFT_LIMIT
	cam_cross = cam_cross.lerp(cross * 0.6, clampf(delta * 4.0, 0.0, 1.0)).limit_length(Tuning.PAN_MAX)

	_shaft.advance(advanced, 1.0 if mode == Mode.CLIMB else -1.0)

	var base := Vector3(cam_cross.x, Tuning.CAM_Y, cam_cross.y)
	_camera.position = base + _shake_offset()
	_camera.rotation = mode_rotation()
	# the runner rides ahead along the travel axis, held in the camera's frame
	# so the pose reads the same way up on screen as it does in the world
	_runner.position = Vector3(cross.x, Tuning.CAM_Y, cross.y) + travel_dir() * Runner.AHEAD
	_runner.rotation = mode_rotation() + Vector3(_runner.tilt(), 0, 0)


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
	return Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))


# ---- the intersection -------------------------------------------------------
func _enter_hub() -> void:
	phase = Phase.HUB
	hub_timer = Tuning.HUB_TIMER
	entry_t = 0.0
	entry_rot = _camera.rotation
	yaw = 0.0
	pitch = 0.0
	player_x = 0.0
	camera_x = 0.0
	cross = Vector2.ZERO
	cam_cross = Vector2.ZERO
	_hub.position = Vector3(0, Tuning.CAM_Y, 0)
	_runner.visible = false
	# the chamber replaces the tube outright, as it does in the canvas build
	_corridor.visible = false
	_shaft.visible = false
	_patrol.visible = false


func _look_dir() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func _update_hub(delta: float) -> void:
	# ease out of whatever heading you arrived on: the cube always re-frames so
	# the entry tube is behind you and the five exits sit in fixed directions
	entry_t = minf(entry_t + delta, Tuning.HUB_ENTRY_DUR)
	var entry_k := 1.0 - pow(1.0 - entry_t / Tuning.HUB_ENTRY_DUR, 3.0)

	var rs := Tuning.HUB_LOOK_SPEED * delta * entry_k
	yaw -= Input.get_axis("steer_left", "steer_right") * rs
	pitch = clampf(pitch + Input.get_axis("look_down", "look_up") * rs, -PI * 0.5, PI * 0.5)

	var look := _look_dir()
	_hub.aim(look)

	_camera.position = Vector3(0, Tuning.CAM_Y, 0) + look * HUB_EYE_DRIFT * entry_k + _shake_offset()
	_camera.rotation = entry_rot.lerp(Vector3(pitch, yaw, 0), entry_k)
	_camera.fov = lerpf(_camera.fov, 80.0, clampf(delta * 5.0, 0.0, 1.0))

	if entry_k >= 1.0:
		hub_timer -= delta
		if hub_timer <= 0.0:
			_start_crash()


func _try_commit() -> void:
	if _hub.locked < 0:
		return
	phase = Phase.COMMIT
	chosen_exit = _hub.locked
	commit_t = 0.0
	commit_from = _camera.rotation
	# the world BECOMES the chosen tube right now, so the launch lands on the
	# corridor it previewed (same handoff as the canvas build)
	_apply_variant(_hub.exit_variants[chosen_exit])
	var key: String = Tuning.EXITS[chosen_exit]["key"]
	var next: String = Tuning.EXIT_TYPES[MODE_KEYS[mode]][key]
	mode = {"flat": Mode.FLAT, "climb": Mode.CLIMB, "fall": Mode.FALL}[next]


func _update_commit(delta: float) -> void:
	commit_t += delta
	var t := clampf(commit_t / Tuning.COMMIT_DUR, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)

	var dir: Vector3 = Tuning.EXITS[chosen_exit]["dir"]
	var off := eased * (Tuning.GATE_CHAMBER_R + COMMIT_PUSH)
	_camera.position = Vector3(0, Tuning.CAM_Y, 0) + dir * off
	# swing from the aim heading to however the next tube is framed
	_camera.rotation = commit_from.lerp(mode_rotation(), eased)

	# Hand the view over to the destination tube partway through the launch —
	# still inside the chamber, so the swap is hidden by the surge rather than
	# flying through a black gap between the two worlds.
	if eased >= 0.4 and _hub.visible:
		_hub.visible = false
		_runner.visible = true
		_place_world()
	if not _hub.visible:
		_runner.position = _camera.position + dir * Runner.AHEAD
		_runner.rotation = mode_rotation() + Vector3(_runner.tilt(), 0, 0)

	if t >= 1.0:
		_finish_commit()


func _finish_commit() -> void:
	phase = Phase.DIVE
	_hub.visible = false
	_runner.visible = true
	_camera.position = Vector3(0, Tuning.CAM_Y, 0)
	_camera.rotation = mode_rotation()
	speed = _target_speed(false, false)
	next_gate = distance + randf_range(Tuning.GATE_NEXT_MIN, Tuning.GATE_NEXT_MAX)
	_place_world()


# ---- failure ----------------------------------------------------------------
func _start_crash(was_spotted: bool = false) -> void:
	phase = Phase.CRASH
	spotted = was_spotted
	crash_t = 0.0
	shake = 9.0


func _update_crash(delta: float) -> void:
	crash_t += delta
	_camera.position = Vector3(0, Tuning.CAM_Y, 0) + _shake_offset()
	if crash_t > CRASH_DUR:
		_restart()


func _restart() -> void:
	distance = 0.0
	mode = Mode.FLAT
	speed = Tuning.BASE_SPEED
	player_x = 0.0
	camera_x = 0.0
	cross = Vector2.ZERO
	cam_cross = Vector2.ZERO
	boost_t = 0.0
	boost_cd = 0.0
	next_gate = randf_range(Tuning.GATE_FIRST_MIN, Tuning.GATE_FIRST_MAX)
	spotted = false
	_apply_variant(0)
	_finish_commit()


func _update_hud() -> void:
	var mode_name := "BASE"
	match mode:
		Mode.CLIMB:
			mode_name = "CLIMB"
		Mode.FALL:
			mode_name = "FALL"
	match phase:
		Phase.HUB:
			mode_name = "HUB"
		Phase.COMMIT:
			mode_name = "GRAPPLE"
		Phase.CRASH:
			mode_name = "SPOTTED" if spotted else "CRASH"
		_:
			if boost_t > 0.0 and mode == Mode.FLAT:
				mode_name = "BOOST"
			elif Input.is_action_pressed("glide") and mode == Mode.FLAT:
				mode_name = "GLIDE"
	_hud.update(distance, mode_name, Tuning.VARIANTS[variant]["name"], hub_timer,
		_hub.locked_label(), _patrol.detection)
