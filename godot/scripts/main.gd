extends Node3D
## Solar Punk Hero — Godot port.
##
## The camera genuinely travels through a continuous world. It is not parked at
## the origin with scenery sliding past it, and there is no cut, fade or
## reframe anywhere in the run: you fly down a hall, in through the doorway of
## an intersection, hover over its well while you choose, and fly out through
## another doorway into whatever lies that way. The halls and shafts follow the
## camera (see Corridor.track / Shaft.track), which is what makes that possible
## without the world having to be infinite.
##
## Two axes of state, as in the canvas build at ../SolarPunkHero.html:
##   phase — where you are in the run (running, arriving, choosing, launching)
##   mode  — how you are moving (flat hall, climbing a shaft, falling one)

enum Phase { RUN, APPROACH, HUB, COMMIT, CRASH }
enum Mode { FLAT, CLIMB, FALL }

const GATE_DISTANCE := 90.0     ## how far ahead a crossing appears
const SLOWEST := 0.16           ## speed multiplier at the chamber threshold
const LAUNCH_SPEED := 1.7       ## multiplier the grapple throws you out at
const CRASH_DUR := 1.15

var phase: int = Phase.RUN
var mode: int = Mode.FLAT
var distance := 0.0
var speed := Tuning.BASE_SPEED
var variant := 0
var next_gate := 0.0

var travelled := 0.0            ## metres along the current hall
var shaft_y := 0.0              ## height within the current shaft
var player_x := 0.0
var camera_x := 0.0
var cross := Vector2.ZERO
var cam_cross := Vector2.ZERO
var boost_t := 0.0
var boost_cd := 0.0
var grid_boost := 0.0

var hub_timer := 0.0
var yaw := 0.0
var pitch := 0.0
var commit_t := 0.0
var commit_from := Basis.IDENTITY
var commit_origin := Vector3.ZERO
var chosen_exit := 0
var crash_t := 0.0
var shake := 0.0
var spotted := false

var _camera: Camera3D
var _corridor: Corridor
var _shaft: Shaft
var _runner: Runner
var _hub: Hub
var _hud: Hud
var _patrol: Patrol
var _env: Environment


func _ready() -> void:
	randomize()

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 10.0
	_env.fog_depth_curve = 1.4
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62, 24, 0)
	key.light_energy = 1.15
	add_child(key)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color8(96, 112, 140)

	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.05
	_camera.far = 320.0
	add_child(_camera)

	_corridor = Corridor.new()
	add_child(_corridor)

	_shaft = Shaft.new()
	_shaft.visible = false
	add_child(_shaft)

	_runner = Runner.new()
	add_child(_runner)

	_patrol = Patrol.new()
	add_child(_patrol)

	_hub = Hub.new()
	_hub.visible = false
	add_child(_hub)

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
	_place_world()
	next_gate = randf_range(Tuning.GATE_FIRST_MIN, Tuning.GATE_FIRST_MAX)


func _apply_variant(index: int) -> void:
	variant = index % Tuning.VARIANTS.size()
	_corridor.set_variant(variant)
	_shaft.set_variant(variant)
	var v: Dictionary = Tuning.VARIANTS[variant]
	_env.background_color = v["dark"]
	_env.fog_light_color = (v["dark"] as Color).lerp(v["strip"], 0.30)


func _place_world() -> void:
	var flat := mode == Mode.FLAT
	_corridor.visible = flat
	_shaft.visible = not flat
	_patrol.visible = flat
	_env.fog_depth_end = 72.0 if flat else 120.0
	_env.ambient_light_energy = 0.46 if flat else 0.62
	if flat:
		_patrol.reset()
	else:
		_patrol.detection = 0.0
		_patrol.spotted = false
	_runner.set_pose(Runner.Pose.RUN if flat else
		(Runner.Pose.ASCEND if mode == Mode.CLIMB else Runner.Pose.SKYDIVE))


func _tube() -> Node3D:
	return _corridor if mode == Mode.FLAT else _shaft


# ---- input ------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and phase == Phase.HUB \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x * 0.005
		pitch = clampf(pitch - event.relative.y * 0.005, -PI * 0.49, PI * 0.49)
	elif event.is_action_pressed("boost"):
		if phase == Phase.HUB:
			_try_commit()
		elif phase == Phase.RUN or phase == Phase.APPROACH:
			_try_boost()


func _process(delta: float) -> void:
	match phase:
		Phase.RUN, Phase.APPROACH:
			_travel(delta)
		Phase.HUB:
			_hover(delta)
		Phase.COMMIT:
			_launch(delta)
		Phase.CRASH:
			_crash(delta)

	shake *= pow(0.02, delta)
	_update_hud()


# ---- running ----------------------------------------------------------------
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


func _travel(delta: float) -> void:
	boost_t = maxf(0.0, boost_t - delta)
	boost_cd = maxf(0.0, boost_cd - delta)
	var gliding := Input.is_action_pressed("glide") and mode == Mode.FLAT
	var boosting := boost_t > 0.0

	var target := _target_speed(boosting, gliding)
	# Slow motion on the way in. The chamber is a decision, so the run winds
	# down to a drift as it arrives rather than stopping dead at a threshold.
	if phase == Phase.APPROACH:
		var reach: float = _distance_to_hub()
		var k: float = clampf(reach / GATE_DISTANCE, 0.0, 1.0)
		target *= lerpf(SLOWEST, 1.0, k * k)
	speed = lerpf(speed, target, clampf(delta * 3.0, 0.0, 1.0))
	grid_boost = lerpf(grid_boost, 1.0 if boosting else 0.0, clampf(delta * 6.0, 0.0, 1.0))

	var advanced := speed * delta
	distance += advanced

	if mode == Mode.FLAT:
		_travel_hall(delta, advanced)
	else:
		_travel_shaft(delta, advanced)

	_runner.step(delta, speed)
	_camera.fov = lerpf(_camera.fov, 82.0 if boosting else 70.0, clampf(delta * 6.0, 0.0, 1.0))

	if phase == Phase.RUN and distance >= next_gate:
		_open_crossing()
	elif phase == Phase.APPROACH and _distance_to_hub() <= 1.0:
		_enter_hub()


func _travel_hall(delta: float, advanced: float) -> void:
	travelled += advanced
	var steer := Input.get_axis("steer_left", "steer_right")
	player_x = clampf(player_x + steer * Tuning.STEER_SPEED * delta,
		-Tuning.STEER_LIMIT, Tuning.STEER_LIMIT)
	camera_x = lerpf(camera_x, player_x, clampf(delta * 6.0, 0.0, 1.0))

	_corridor.track(-travelled, grid_boost)
	_place_in_tube(_corridor, Vector3(camera_x, Tuning.CAM_Y, -travelled),
		Vector3(0, 0, -(player_x - camera_x) * 0.08))
	_runner.global_transform = Transform3D(_corridor.global_basis,
		_corridor.to_global(Vector3(player_x, 0.0, -travelled - Runner.AHEAD)))

	if phase != Phase.APPROACH \
			and _patrol.step(delta, advanced, _runner.global_position + Vector3(0, 1, 0)):
		_start_crash(true)


func _travel_shaft(delta: float, advanced: float) -> void:
	var dir := 1.0 if mode == Mode.CLIMB else -1.0
	shaft_y += advanced * dir

	var move := Vector2(
		Input.get_axis("steer_left", "steer_right"),
		Input.get_axis("look_up", "look_down"))
	if move.length() > 1.0:
		move = move.normalized()
	cross += move * Tuning.SHAFT_STEER * delta
	if cross.length() > Tuning.SHAFT_LIMIT:
		cross = cross.normalized() * Tuning.SHAFT_LIMIT
	cam_cross = cam_cross.lerp(cross * 0.6, clampf(delta * 4.0, 0.0, 1.0)) \
		.limit_length(Tuning.PAN_MAX)

	_shaft.track(shaft_y)
	_place_in_tube(_shaft, Vector3(cam_cross.x, shaft_y, cam_cross.y),
		Vector3(dir * PI * 0.5, 0, 0))
	_runner.global_transform = Transform3D(
		_camera.global_basis * Basis(Vector3.RIGHT, _runner.tilt()),
		_shaft.to_global(Vector3(cross.x, shaft_y + dir * Runner.AHEAD, cross.y)))


## Put the camera at a position expressed in the tube's own space, facing the
## way that tube runs.
func _place_in_tube(tube: Node3D, local: Vector3, extra_rotation: Vector3) -> void:
	var basis := tube.global_basis * Basis.from_euler(extra_rotation)
	_camera.global_transform = Transform3D(basis, tube.to_global(local) + _shake_offset())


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


# ---- the crossing -----------------------------------------------------------
## Put a chamber on the line we are already travelling, far enough ahead to see
## it coming. From here until the launch is over, nothing is hidden or swapped:
## the camera simply flies into a room.
func _open_crossing() -> void:
	phase = Phase.APPROACH
	var forward := -_camera.global_basis.z
	var centre := _camera.global_position + forward * GATE_DISTANCE
	if mode == Mode.FLAT:
		centre.y = _corridor.global_position.y        # chamber floor meets the deck
	else:
		centre.y -= Hub.CEILING * 0.5 if mode == Mode.CLIMB else -Hub.CEILING * 0.5

	_hub.global_position = centre
	_hub.visible = true

	# Stop the tube we are in at the chamber wall. Without this the hall keeps
	# following the camera straight through the intersection and hides it —
	# which is exactly what it did the first time this was wired up.
	if mode == Mode.FLAT:
		var wall_z := _corridor.to_local(centre).z + Hub.HALF
		_corridor.clamp_range(_corridor.to_local(_camera.global_position).z
			+ Corridor.BEHIND, wall_z)
	else:
		var face_y: float = _shaft.to_local(centre).y + \
			(0.0 if mode == Mode.CLIMB else Hub.CEILING)
		_shaft.clamp_range(_shaft.to_local(_camera.global_position).y, face_y)
	# whichever face we are coming through is the way back, not an option
	var entry := _entry_face(forward)
	_hub.roll(entry, variant)
	for i in Hub.FACES.size():
		_hub._stubs[i].visible = i != entry


func _entry_face(forward: Vector3) -> int:
	var best := 0
	var best_dot := -2.0
	for i in Hub.FACES.size():
		var d: float = (-forward).dot(Hub.FACES[i]["dir"])
		if d > best_dot:
			best_dot = d
			best = i
	return best


func _hover_point() -> Vector3:
	return _hub.global_position + Vector3(0, Hub.HOVER_Y, 0)


func _distance_to_hub() -> float:
	var forward := -_camera.global_basis.z
	return maxf(0.0, (_hover_point() - _camera.global_position).dot(forward))


func _enter_hub() -> void:
	phase = Phase.HUB
	hub_timer = Tuning.HUB_TIMER
	# carry the arrival heading into free-look, so nothing snaps
	var forward := -_camera.global_basis.z
	yaw = atan2(-forward.x, -forward.z)
	pitch = asin(clampf(forward.y, -1.0, 1.0))
	_runner.set_pose(Runner.Pose.ASCEND)


func _hover(delta: float) -> void:
	# drift the last metres to a stop over the well
	speed = lerpf(speed, 0.0, clampf(delta * 2.5, 0.0, 1.0))
	var rest := _hover_point()
	var pos := _camera.global_position.lerp(rest, clampf(delta * 1.8, 0.0, 1.0))

	var rs := Tuning.HUB_LOOK_SPEED * delta
	yaw -= Input.get_axis("steer_left", "steer_right") * rs
	pitch = clampf(pitch + Input.get_axis("look_down", "look_up") * rs, -PI * 0.49, PI * 0.49)

	var basis := Basis.from_euler(Vector3(pitch, yaw, 0))
	_camera.global_transform = Transform3D(basis, pos + _shake_offset())
	_hub.aim(-basis.z)

	_runner.global_transform = Transform3D(basis * Basis(Vector3.RIGHT, _runner.tilt()),
		pos + (-basis.z) * Runner.AHEAD)
	_runner.step(delta, Tuning.BASE_SPEED * 0.3)

	# keep the tube we arrived in drawn behind us, so the doorway is a view
	if mode == Mode.FLAT:
		_corridor.track(_corridor.to_local(pos).z, grid_boost)
	else:
		_shaft.track(_shaft.to_local(pos).y)

	hub_timer -= delta
	if hub_timer <= 0.0:
		_start_crash()


func _try_commit() -> void:
	if _hub.locked < 0:
		return
	phase = Phase.COMMIT
	chosen_exit = _hub.locked
	commit_t = 0.0
	commit_from = _camera.global_basis
	commit_origin = _camera.global_position
	_apply_variant(_hub.exit_variants[chosen_exit])

	var dir: Vector3 = Hub.FACES[chosen_exit]["dir"]
	mode = Mode.FLAT if absf(dir.y) < 0.5 else (Mode.CLIMB if dir.y > 0.0 else Mode.FALL)
	# the doorway we came in by goes back to showing a stub, because the tube
	# behind us is about to be re-used as the one ahead
	_hub._stubs[_hub.entry_face].visible = true
	_hub._stubs[chosen_exit].visible = false      # the real tube takes over
	_place_destination(dir)
	_place_world()


## Line the destination tube up with the doorway we are about to go through.
func _place_destination(dir: Vector3) -> void:
	if mode == Mode.FLAT:
		var basis := Basis.looking_at(dir, Vector3.UP)
		var origin := _hub.global_position + dir * Hub.HALF
		origin.y = _hub.global_position.y
		_corridor.global_transform = Transform3D(basis, origin)
		# starts at the doorway and runs away from the chamber
		_corridor.clamp_range(0.0, -Corridor.LENGTH)
		travelled = -_corridor.to_local(_camera.global_position).z
		player_x = clampf(_corridor.to_local(_camera.global_position).x,
			-Tuning.STEER_LIMIT, Tuning.STEER_LIMIT)
		camera_x = player_x
	else:
		var top := dir.y > 0.0
		_shaft.global_transform = Transform3D(Basis.IDENTITY,
			_hub.global_position + Vector3(0, Hub.CEILING if top else 0.0, 0))
		_shaft.clamp_range(0.0, Shaft.HEIGHT * (0.5 if top else -0.5))
		shaft_y = _shaft.to_local(_camera.global_position).y
		cross = Vector2.ZERO
		cam_cross = Vector2.ZERO


## The grapple throw: accelerate out of the chamber along the chosen axis,
## swinging the heading onto the new tube as we go. No fade, no cut — by the
## time the chamber is behind us we are simply running again.
func _launch(delta: float) -> void:
	commit_t += delta
	var t := clampf(commit_t / Tuning.COMMIT_DUR, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)

	var dir: Vector3 = Hub.FACES[chosen_exit]["dir"]
	speed = lerpf(speed, Tuning.BASE_SPEED * LAUNCH_SPEED, clampf(delta * 4.0, 0.0, 1.0))
	var pos := _camera.global_position + dir * speed * delta

	var target_basis := _corridor.global_basis if mode == Mode.FLAT else \
		_shaft.global_basis * Basis.from_euler(
			Vector3((1.0 if mode == Mode.CLIMB else -1.0) * PI * 0.5, 0, 0))
	var basis := commit_from.slerp(target_basis, eased)
	# drop from the hover down to running height as we fly out of a doorway
	if mode == Mode.FLAT:
		var want := _corridor.to_global(Vector3(player_x, Tuning.CAM_Y, 0)).y
		pos.y = lerpf(pos.y, want, clampf(delta * 3.0, 0.0, 1.0))

	_camera.global_transform = Transform3D(basis, pos + _shake_offset())
	_runner.global_transform = Transform3D(basis * Basis(Vector3.RIGHT, _runner.tilt()),
		pos + dir * Runner.AHEAD)
	_runner.step(delta, speed)

	if mode == Mode.FLAT:
		travelled = -_corridor.to_local(pos).z
		_corridor.track(-travelled, grid_boost)
	else:
		shaft_y = _shaft.to_local(pos).y
		_shaft.track(shaft_y)

	distance += speed * delta

	# out of the room: hand back to the normal run
	var out := (pos - _hub.global_position).dot(dir)
	if out > Hub.HALF + 20.0:
		_finish_commit()


func _finish_commit() -> void:
	phase = Phase.RUN
	_hub.visible = false
	# the chamber is behind us: the tube can go back to being endless
	if mode == Mode.FLAT:
		_corridor.release()
	else:
		_shaft.release()
	for i in Hub.FACES.size():
		_hub._stubs[i].visible = true
	next_gate = distance + randf_range(Tuning.GATE_NEXT_MIN, Tuning.GATE_NEXT_MAX)
	if mode == Mode.FLAT:
		_patrol.reset()


# ---- failure ----------------------------------------------------------------
func _start_crash(was_spotted: bool = false) -> void:
	phase = Phase.CRASH
	spotted = was_spotted
	crash_t = 0.0
	shake = 9.0


func _crash(delta: float) -> void:
	crash_t += delta
	_camera.global_position += _shake_offset()
	if crash_t > CRASH_DUR:
		_restart()


func _restart() -> void:
	distance = 0.0
	travelled = 0.0
	shaft_y = 0.0
	mode = Mode.FLAT
	speed = Tuning.BASE_SPEED
	player_x = 0.0
	camera_x = 0.0
	cross = Vector2.ZERO
	cam_cross = Vector2.ZERO
	boost_t = 0.0
	boost_cd = 0.0
	spotted = false
	phase = Phase.RUN
	_hub.visible = false
	_corridor.global_transform = Transform3D.IDENTITY
	_corridor.release()
	_shaft.release()
	_apply_variant(0)
	_place_world()
	next_gate = randf_range(Tuning.GATE_FIRST_MIN, Tuning.GATE_FIRST_MAX)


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
