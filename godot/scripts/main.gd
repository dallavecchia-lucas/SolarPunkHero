extends Node3D
## Solar Punk Hero — Godot port.
##
## The camera travels through a continuous world. There is no cut, fade or
## reframe anywhere in a run: you fly down a hall, in through the doorway of an
## intersection, hover over its well while you choose, and fly out through
## another doorway into whatever lies that way.
##
## The hard part is not the geometry, it is that NOTHING may change state in a
## single frame while it is on screen. Everything that used to switch at the
## moment of committing — palette, fog, which tube is drawn, the runner's pose,
## the heading — is now either crossfaded over time or arranged to happen out
## of sight. Two rules keep it honest:
##
##   1. There are TWO of every tube. The hall you arrived by keeps existing,
##      in its own instance, while the hall you are leaving for is built in
##      the other one. Nothing is ever re-pointed under the player's feet.
##   2. Anything that must appear or vanish does it beyond the fog, or behind
##      the chamber's own walls.
##
## Two axes of state, as in the canvas build at ../SolarPunkHero.html:
##   phase — where you are in the run (running, arriving, choosing, launching)
##   mode  — how you are moving (flat hall, climbing a shaft, falling one)

enum Phase { RUN, APPROACH, HUB, COMMIT, CRASH }
enum Mode { FLAT, CLIMB, FALL }

## Crossings are planted beyond the fog, so the chamber and the sudden end of
## the tube you are in both appear in cloud rather than popping into a clear
## view. These must stay larger than the matching fog distance plus Hub.HALF.
const GATE_DISTANCE_FLAT := 145.0
const GATE_DISTANCE_SHAFT := 125.0
const SLOW_FROM := 9.0          ## where the run starts winding down
const VAULT_SPAN_MIN := 12.0    ## shorter entries than this are not worth a flip
const LOOK_SPIN_UP := 3.4       ## how hard the suspended look resists a change
const SLOWEST := 0.11           ## speed multiplier at the chamber threshold
const LAUNCH_SPEED := 1.7
const TURN_TIME := 1.5          ## seconds to swing onto the new heading
const BLEND_TIME := 1.6         ## seconds to crossfade the palette
const CRASH_DUR := 1.15
## The chamber is 60 m across and the hall's fog saturates at 72 m, which
## dissolves the far half of the room into flat grey — no amount of detail in
## there can be seen. The fog opens up as you arrive and closes again as you
## leave, both slowly enough to read as the room emerging rather than as a
## setting being changed.
## 115 m: enough to clear the 60 m room, not so much that the 70 m exit stubs
## stop fading — their far ends must stay in cloud, because that is where the
## real tube is placed.
const HUB_FOG := 115.0

var phase: int = Phase.RUN
var mode: int = Mode.FLAT
var distance := 0.0
var speed := Tuning.BASE_SPEED
var variant := 0
var next_gate := 0.0

var travelled := 0.0
var shaft_y := 0.0
var player_x := 0.0
var camera_x := 0.0
var cross := Vector2.ZERO
var cam_cross := Vector2.ZERO
var boost_t := 0.0
var boost_cd := 0.0
var grid_boost := 0.0

var hub_timer := 0.0
var vaulted := false            ## has the entry flourish been thrown yet
var entry_span := Hub.HALF      ## doorway-to-middle distance for this crossing
## Where in the chamber you come to rest, measured off its deck. It is simply
## the height you arrive at: a hall comes in at running eye height, so coming
## to rest seven metres up meant being hoisted after the jump had landed.
var hover_y := Hub.HOVER_Y
var vault_p := 0.0              ## 0 at the doorway, 1 over the middle
var hover_spin := 0.0           ## how far the runner trails the camera's turn
var look_vel := Vector2.ZERO    ## yaw/pitch rate while suspended, rad/s
var hub_t := 0.0                ## clock for the weightless drift
## Dev harnesses push the stick from code through these, so recorded footage
## goes through the same momentum the player's input does. Slerping the
## camera onto an exit vector instead is what made the captures look like a
## menu being swiped.
var look_override := Vector2.ZERO
var look_override_on := false
## Free-look is kept as a basis, not as yaw/pitch angles. Euler angles have a
## pole straight up and straight down — exactly where the shaft exits are —
## and near it a small yaw swings the whole image around the view axis, which
## reads as the camera snapping between angles.
var hub_basis := Basis.IDENTITY
var commit_t := 0.0
var commit_from := Basis.IDENTITY
var commit_y := 0.0             ## camera height when the throw was made
var commit_lift := 0.0          ## how high above the exit deck the runner was
var chosen_exit := 0
var crash_t := 0.0
var shake := 0.0
var spotted := false

var blend_t := 1.0              ## palette crossfade, 0 at a commit
var blend_from := {}
var fog_from := 0.0
var fog_begin_from := 0.0
var ambient_from := 0.0

var _camera: Camera3D
var _halls: Array[Corridor] = []
var _shafts: Array[Shaft] = []
var _hall_i := 0
var _shaft_i := 0
var _old_tube: Node3D = null
var face_tube := {}             ## face index -> the tube waiting behind it
var _runner: Runner
var _hub: Hub
var _hud: Hud
var _patrol: Patrol
var _env: Environment


func _ready() -> void:
	randomize()
	# the project is portrait now, for the infiltration slice; this build is
	# landscape and its HUD is laid out for 320x180
	get_tree().root.content_scale_size = Vector2i(320, 180)
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 10.0
	_env.fog_depth_curve = 1.4
	_env.fog_depth_end = 72.0
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color8(96, 112, 140)
	_env.ambient_light_energy = 0.46
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62, 24, 0)
	key.light_energy = 1.15
	add_child(key)

	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.05
	_camera.far = 320.0
	add_child(_camera)

	# Three halls and two shafts. Every doorway of a crossing opens onto a real
	# tube, placed while the chamber is still beyond the fog, so there is no
	# preview to fly down and no buffer between the two spaces. Any face left
	# without an instance to spare is shut with a bulkhead instead.
	for i in 3:
		var hall := Corridor.new()
		hall.visible = i == 0
		add_child(hall)
		_halls.append(hall)
	for i in 2:
		var shaft := Shaft.new()
		shaft.visible = false
		add_child(shaft)
		_shafts.append(shaft)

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

	variant = 0
	_hall().set_variant(0)
	_patrol.global_transform = _hall().global_transform
	_patrol.reset(0.0)
	# The environment starts on Godot's default sky-blue fog unless it is told
	# otherwise; without this the first crossing's crossfade starts from the
	# wrong colour and the whole frame jumps the instant you commit.
	_apply_palette_now(0, Mode.FLAT)
	_runner.set_pose(Runner.Pose.RUN, true)
	next_gate = randf_range(Tuning.GATE_FIRST_MIN, Tuning.GATE_FIRST_MAX)


func _hall() -> Corridor:
	return _halls[_hall_i]


func _shaft() -> Shaft:
	return _shafts[_shaft_i]


func _tube() -> Node3D:
	return _hall() if mode == Mode.FLAT else _shaft()


# ---- palette ----------------------------------------------------------------
## The world's colour is never switched, only crossfaded. A commit sets the new
## variant on the tube you are flying INTO — which is still out of sight behind
## a stub — and starts this blend for everything global.
func _blend_palette(delta: float) -> void:
	if blend_t >= 1.0:
		return
	blend_t = minf(1.0, blend_t + delta / BLEND_TIME)
	var k := blend_t * blend_t * (3.0 - 2.0 * blend_t)
	var to: Dictionary = Tuning.VARIANTS[variant]
	var dark: Color = (blend_from["dark"] as Color).lerp(to["dark"], k)
	var strip: Color = (blend_from["strip"] as Color).lerp(to["strip"], k)
	_env.background_color = dark
	_env.fog_light_color = dark.lerp(strip, 0.18)
	_env.fog_depth_end = lerpf(fog_from, _fog_for(mode), k)
	_env.fog_depth_begin = lerpf(fog_begin_from, 10.0, k)
	_env.ambient_light_energy = lerpf(ambient_from, _ambient_for(mode), k)


## Set the environment to a variant immediately. Only for startup and
## restarts — a live change goes through _start_blend.
func _apply_palette_now(index: int, m: int) -> void:
	var v: Dictionary = Tuning.VARIANTS[index]
	_env.background_color = v["dark"]
	_env.fog_light_color = (v["dark"] as Color).lerp(v["strip"], 0.18)
	_env.fog_depth_end = _fog_for(m)
	_env.fog_depth_begin = 10.0
	_env.ambient_light_energy = _ambient_for(m)
	blend_from = v
	blend_t = 1.0


func _fog_for(m: int) -> float:
	return 72.0 if m == Mode.FLAT else 95.0


func _ambient_for(m: int) -> float:
	return 0.46 if m == Mode.FLAT else 0.62


func _start_blend(to_variant: int) -> void:
	# the variant's own colours, NOT the environment's current ones: fog_light
	# is already dark.lerp(strip), and feeding that back in applies the mix
	# twice, which darkens the whole room in a single frame
	blend_from = Tuning.VARIANTS[variant]
	fog_from = _env.fog_depth_end
	fog_begin_from = _env.fog_depth_begin
	ambient_from = _env.ambient_light_energy
	variant = to_variant
	blend_t = 0.0


# ---- input ------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and phase == Phase.HUB \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_look(-event.relative.x * 0.005, -event.relative.y * 0.005)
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

	_blend_palette(delta)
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
	# Slow motion at the END of the way in. Winding down from seventy metres
	# out meant the run petered out long before the chamber and you crawled
	# the last stretch; the speed is held all the way through the doorway and
	# the jump, and only drops as the somersault lands over the middle.
	if phase == Phase.APPROACH:
		var k: float = clampf(_distance_to_hub() / SLOW_FROM, 0.0, 1.0)
		target *= lerpf(SLOWEST, 1.0, k * k)
	speed = lerpf(speed, target, clampf(delta * 3.0, 0.0, 1.0))
	grid_boost = lerpf(grid_boost, 1.0 if boosting else 0.0, clampf(delta * 6.0, 0.0, 1.0))

	var advanced := speed * delta
	distance += advanced

	if mode == Mode.FLAT:
		_travel_hall(delta, advanced)
	else:
		_travel_shaft(delta, advanced)

	# The jump is thrown AT the doorway, not short of it, and it is advanced by
	# how far across the chamber we are rather than by a clock — so however
	# fast the run came in, the somersault lands over the middle, which is
	# where the wings open and the suspension takes over.
	if phase == Phase.APPROACH and entry_span >= VAULT_SPAN_MIN:
		if not vaulted and _distance_to_hub() <= entry_span:
			vaulted = true
			_runner.vault(Runner.Pose.ASCEND, true)
		if vaulted:
			vault_p = clampf((entry_span - _distance_to_hub()) / (entry_span - 1.0), 0.0, 1.0)
			_runner.drive_vault(vault_p)

	_runner.step(delta, speed)
	_camera.fov = lerpf(_camera.fov, 82.0 if boosting else 70.0, clampf(delta * 6.0, 0.0, 1.0))

	if phase == Phase.APPROACH:
		var k := clampf(delta * 0.5, 0.0, 1.0)
		_env.fog_depth_end = lerpf(_env.fog_depth_end, HUB_FOG, k)
		# and push the haze back, so the near half of the room is clear air
		_env.fog_depth_begin = lerpf(_env.fog_depth_begin, 45.0, k)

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

	var hall := _hall()
	hall.track(-travelled, grid_boost)
	_place_in_tube(hall, Vector3(camera_x, Tuning.CAM_Y, -travelled),
		Vector3(0, 0, -(player_x - camera_x) * 0.08))
	_runner.global_transform = Transform3D(hall.global_basis,
		hall.to_global(Vector3(player_x, 0.0, -travelled - _runner_lead())))

	if phase != Phase.APPROACH \
			and _patrol.step(delta, -travelled, _runner.global_position + Vector3(0, 1, 0)):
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

	var shaft := _shaft()
	shaft.track(shaft_y)
	_place_in_tube(shaft, Vector3(cam_cross.x, shaft_y, cam_cross.y),
		Vector3(dir * PI * 0.5, 0, 0))
	_runner.global_transform = Transform3D(
		_camera.global_basis * Basis(Vector3.RIGHT, _runner.tilt()),
		shaft.to_global(Vector3(cross.x, shaft_y + dir * _runner_lead(), cross.y)))


## How far ahead of the camera to hold the runner. The somersault sweeps a
## two-metre circle about the hips, and at the close-in approach lead that put
## its boots through the lens on the last stride — so the runner is pushed out
## over the jump and drawn back in to the hover distance as it settles.
func _runner_lead() -> float:
	if phase != Phase.APPROACH:
		return Runner.AHEAD
	if not vaulted:
		return Runner.AHEAD * 0.72
	return Runner.AHEAD * (lerpf(1.0, 0.78, vault_p) + 0.85 * sin(PI * vault_p))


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
## Plant a chamber on the line we are already travelling, far enough out that
## both it and the newly-capped end of this tube appear inside the fog.
func _open_crossing() -> void:
	phase = Phase.APPROACH
	vaulted = false
	vault_p = 0.0
	# How far it is from the doorway we come in through to the point we are
	# suspended over. A hall enters through a side wall, a climb comes up
	# through the deck and a fall drops in through the roof, and each of those
	# is a different distance — the jump is pinned to it.
	match mode:
		Mode.FLAT:
			# come to rest at the height you were running at — no hoist
			hover_y = Tuning.CAM_Y
			entry_span = Hub.HALF
		Mode.CLIMB:
			hover_y = Hub.CEILING * 0.5
			entry_span = hover_y
		_:
			hover_y = Hub.CEILING * 0.5
			entry_span = Hub.CEILING - hover_y
	var forward := -_camera.global_basis.z
	var reach := GATE_DISTANCE_FLAT if mode == Mode.FLAT else GATE_DISTANCE_SHAFT
	var centre := _camera.global_position + forward * reach
	if mode == Mode.FLAT:
		centre.y = _hall().global_position.y
	else:
		centre.y -= Hub.CEILING * 0.5 if mode == Mode.CLIMB else -Hub.CEILING * 0.5

	_hub.global_position = centre
	_hub.visible = true
	var entry := _entry_face(forward)
	_hub.roll(entry, variant)
	_open_exits(entry, centre)

	# Cap the tube we are in at the chamber wall, or it follows the camera
	# straight through the intersection and hides it.
	if mode == Mode.FLAT:
		var hall := _hall()
		hall.clamp_range(hall.to_local(_camera.global_position).z + Corridor.BEHIND,
			hall.to_local(centre).z + Hub.HALF)
	else:
		var shaft := _shaft()
		var face_y: float = shaft.to_local(centre).y + \
			(0.0 if mode == Mode.CLIMB else Hub.CEILING)
		shaft.clamp_range(shaft.to_local(_camera.global_position).y, face_y)


## Hand out the spare tube instances to the crossing's doorways and put them
## where they belong — at the wall, running away from the room. This happens
## 145 m out, where none of it can be seen appearing.
func _open_exits(entry: int, centre: Vector3) -> void:
	var busy := {_tube(): true}
	face_tube.clear()
	face_tube[entry] = _tube()
	_hub.set_sealed(entry, false)

	for i in Hub.FACES.size():
		if i == entry:
			continue
		var dir: Vector3 = Hub.FACES[i]["dir"]
		var tube: Node3D = null
		if absf(dir.y) > 0.5:
			for shaft in _shafts:
				if not busy.has(shaft):
					tube = shaft
					break
		else:
			for hall in _halls:
				if not busy.has(hall):
					tube = hall
					break
		if tube == null:
			_hub.set_sealed(i, true)      # nothing to spare: that door is shut
			continue
		busy[tube] = true
		face_tube[i] = tube
		_hub.set_sealed(i, false)
		_place_tube(tube, dir, centre, _hub.exit_variants[i])


func _place_tube(tube: Node3D, dir: Vector3, centre: Vector3, variant_index: int) -> void:
	if tube is Corridor:
		var hall := tube as Corridor
		hall.set_variant(variant_index)
		var origin := centre + dir * Hub.HALF
		origin.y = centre.y
		hall.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), origin)
		hall.clamp_range(0.0, -Corridor.LENGTH)
		hall.visible = true
	else:
		var shaft := tube as Shaft
		shaft.set_variant(variant_index)
		var top := dir.y > 0.0
		shaft.global_transform = Transform3D(Basis.IDENTITY,
			centre + Vector3(0, Hub.CEILING if top else 0.0, 0))
		shaft.clamp_range(0.0, Shaft.HEIGHT * (0.5 if top else -0.5))
		shaft.visible = true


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
	return _hub.global_position + Vector3(0, hover_y, 0)


func _distance_to_hub() -> float:
	var forward := -_camera.global_basis.z
	return maxf(0.0, (_hover_point() - _camera.global_position).dot(forward))


## Turn the free-look by a yaw and a pitch step: yaw about world up, pitch
## about the camera's own right. No poles, no roll drift.
func _look(yaw_step: float, pitch_step: float) -> void:
	hub_basis = Basis(Vector3.UP, yaw_step) * hub_basis
	hub_basis = hub_basis * Basis(Vector3.RIGHT, pitch_step)
	hub_basis = hub_basis.orthonormalized()


## Signed yaw and pitch from where we are looking to `dir`, in radians. The
## dev harnesses close a loop on this to steer with the stick.
func look_error(dir: Vector3) -> Vector2:
	var fwd := -_camera.global_basis.z
	var flat := Vector2(fwd.x, fwd.z)
	var want := Vector2(dir.x, dir.z)
	var yaw := 0.0
	if flat.length() > 0.001 and want.length() > 0.001:
		# a yaw of t about UP turns the (x, z) pair by -t, hence the swap
		yaw = want.angle_to(flat)
	return Vector2(yaw, asin(clampf(dir.y, -1.0, 1.0)) - asin(clampf(fwd.y, -1.0, 1.0)))


func _enter_hub() -> void:
	phase = Phase.HUB
	hub_timer = Tuning.HUB_TIMER
	hover_spin = 0.0
	look_vel = Vector2.ZERO
	hub_t = 0.0
	hub_basis = _camera.global_basis          # carries the arrival heading
	if vaulted:
		_runner.release_vault()               # nothing drives it from here on
	else:
		_runner.set_pose(Runner.Pose.ASCEND)  # blended, not snapped


func _hover(delta: float) -> void:
	speed = lerpf(speed, 0.0, clampf(delta * 2.5, 0.0, 1.0))
	var pos := _camera.global_position.lerp(_hover_point(), clampf(delta * 1.8, 0.0, 1.0))

	# Free-look with momentum. Driving the rotation straight off the stick
	# made it start and stop dead on the frame the input did, which is what
	# reads as a menu being swiped rather than a body turning in the air:
	# a suspended body has to be spun up and has to be stopped.
	var axis := Vector2(-Input.get_axis("steer_left", "steer_right"),
		Input.get_axis("look_down", "look_up"))
	if look_override_on:
		axis = look_override
	var want := axis * Tuning.HUB_LOOK_SPEED
	look_vel = look_vel.lerp(want, clampf(delta * LOOK_SPIN_UP, 0.0, 1.0))
	if look_vel.length() < 0.004:
		look_vel = Vector2.ZERO
	_look(look_vel.x * delta, look_vel.y * delta)

	var basis := hub_basis
	# never perfectly still: a slow weightless drift, so the hold reads as
	# hanging in the air rather than being clamped to a tripod
	hub_t += delta
	var drift := basis * Vector3(sin(hub_t * 0.37) * 0.26,
		sin(hub_t * 0.29 + 1.3) * 0.19, 0.0)
	_camera.global_transform = Transform3D(basis, pos + drift + _shake_offset())
	_hub.aim(-basis.z)

	# The runner hangs in front of the camera and trails the turn slightly,
	# the way something weightless swings round after you. It used to be spun
	# on the spot by a constant, which turned with the view and against it in
	# equal measure and read as clockwork.
	hover_spin = lerpf(hover_spin, -look_vel.x * 0.22, clampf(delta * 2.4, 0.0, 1.0))
	_runner.global_transform = Transform3D(
		basis * Basis(Vector3.UP, hover_spin) * Basis(Vector3.RIGHT, _runner.tilt()),
		pos + drift + (-basis.z) * Runner.AHEAD * 0.78 + basis * Vector3(0, -0.35, 0))
	_runner.step(delta, Tuning.BASE_SPEED * 0.3)
	var fk := clampf(delta * 0.8, 0.0, 1.0)
	_env.fog_depth_end = lerpf(_env.fog_depth_end, HUB_FOG, fk)
	_env.fog_depth_begin = lerpf(_env.fog_depth_begin, 45.0, fk)
	_track_current(pos)

	hub_timer -= delta
	if hub_timer <= 0.0:
		_start_crash()


func _track_current(pos: Vector3) -> void:
	if mode == Mode.FLAT:
		_hall().track(_hall().to_local(pos).z, grid_boost)
	else:
		_shaft().track(_shaft().to_local(pos).y)


## Committing changes almost nothing on screen. The destination tube is built
## in the spare instance, BEYOND the stub you are about to fly down, so it is
## out of sight; the tube you arrived in is left exactly where it is; and the
## palette starts a crossfade rather than switching.
func _try_commit() -> void:
	if _hub.locked < 0:
		return
	phase = Phase.COMMIT
	chosen_exit = _hub.locked
	commit_t = 0.0
	commit_from = _camera.global_basis

	var dir: Vector3 = Hub.FACES[chosen_exit]["dir"]
	var next_mode: int = Mode.FLAT if absf(dir.y) < 0.5 else \
		(Mode.CLIMB if dir.y > 0.0 else Mode.FALL)
	_old_tube = _tube()
	mode = next_mode
	# the tube behind this doorway has been standing there since the approach;
	# committing only decides which one we are now in
	var chosen: Node3D = face_tube[chosen_exit]
	if chosen is Corridor:
		_hall_i = _halls.find(chosen)
		player_x = 0.0
		camera_x = 0.0
		_patrol.global_transform = chosen.global_transform
		_patrol.reset(0.0)
	else:
		_shaft_i = _shafts.find(chosen)
		cross = Vector2.ZERO
		cam_cross = Vector2.ZERO
	_start_blend(_hub.exit_variants[chosen_exit])
	commit_y = _camera.global_position.y
	commit_lift = 0.0
	if mode == Mode.FLAT:
		commit_lift = _hall().to_local(_runner.global_position).y
		_runner.dive()        # fold, spear out, land running
	else:
		_runner.set_pose(Runner.Pose.ASCEND if mode == Mode.CLIMB else Runner.Pose.SKYDIVE)


## The grapple throw. The heading swings onto the new tube over TURN_TIME —
## slow enough to read as a turn rather than a cut — while the camera
## accelerates out through the doorway.
func _launch(delta: float) -> void:
	commit_t += delta
	var turn := clampf(commit_t / TURN_TIME, 0.0, 1.0)
	var eased := turn * turn * (3.0 - 2.0 * turn)

	var dir: Vector3 = Hub.FACES[chosen_exit]["dir"]
	speed = lerpf(speed, Tuning.BASE_SPEED * LAUNCH_SPEED, clampf(delta * 2.2, 0.0, 1.0))

	var target_basis: Basis
	if mode == Mode.FLAT:
		target_basis = _hall().global_basis
	else:
		target_basis = _shaft().global_basis * Basis.from_euler(
			Vector3((1.0 if mode == Mode.CLIMB else -1.0) * PI * 0.5, 0, 0))
	var basis := commit_from.slerp(target_basis, eased)

	# Fly along where we are LOOKING, not along the exit axis. The aim is
	# already within the lock angle of the doorway, so the path is the same —
	# but starting it on the old heading means no sideways jolt on frame one,
	# and the runner (who carries the fill light) stays in front of the camera
	# instead of being flung to one side.
	var pos := _camera.global_position + (-basis.z) * speed * delta

	# Come down to running height on the dive's own clock, so the camera
	# reaches the deck at the moment the runner's feet do. A frame-rate lerp
	# was used here and it took a slack two seconds, which is why the runner
	# appeared to pedal through the air on the way out.
	var rpos := pos + (-basis.z) * Runner.AHEAD
	if mode == Mode.FLAT:
		var drop: float = _runner.dive_progress()
		drop = drop * drop * (3.0 - 2.0 * drop)
		var hall := _hall()
		pos.y = lerpf(commit_y, hall.to_global(Vector3(0, Tuning.CAM_Y, 0)).y, drop)
		# the runner lands ON the deck, not at the camera's eye height
		var local := hall.to_local(rpos)
		local.y = lerpf(commit_lift, 0.0, drop)
		rpos = hall.to_global(local)
		rpos.y = maxf(rpos.y, hall.to_global(Vector3.ZERO).y)

	_camera.global_transform = Transform3D(basis, pos + _shake_offset())
	_runner.global_transform = Transform3D(basis * Basis(Vector3.RIGHT, _runner.tilt()),
		rpos)
	_runner.step(delta, speed)

	if mode == Mode.FLAT:
		travelled = -_hall().to_local(pos).z
		_hall().track(-travelled, grid_boost)
	else:
		shaft_y = _shaft().to_local(pos).y
		_shaft().track(shaft_y)
	distance += speed * delta

	# Hand back to the normal run once we are properly inside the new tube and
	# the turn has finished. Everything that disappears does so behind us.
	var out := (pos - _hub.global_position).dot(dir)
	if out > Hub.HALF + 30.0 and turn >= 1.0:
		_finish_commit()


func _finish_commit() -> void:
	phase = Phase.RUN
	_hub.visible = false
	_old_tube = null
	# every tube that was waiting behind a doorway goes away now that the
	# chamber is behind us, including the one we arrived by
	var keep: Node3D = _tube()
	for hall in _halls:
		hall.visible = hall == keep
	for shaft in _shafts:
		shaft.visible = shaft == keep
	face_tube.clear()
	if mode == Mode.FLAT:
		_hall().release()
	else:
		_shaft().release()
	next_gate = distance + randf_range(Tuning.GATE_NEXT_MIN, Tuning.GATE_NEXT_MAX)
	_patrol.visible = mode == Mode.FLAT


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
	_old_tube = null

	for shaft in _shafts:
		shaft.visible = false
		shaft.release()
	face_tube.clear()
	for i in _halls.size():
		_halls[i].global_transform = Transform3D.IDENTITY
		_halls[i].release()
		_halls[i].visible = i == _hall_i
	_hall().set_variant(0)
	variant = 0
	_apply_palette_now(0, Mode.FLAT)
	_runner.set_pose(Runner.Pose.RUN, true)
	_patrol.visible = true
	_patrol.global_transform = _hall().global_transform
	_patrol.reset(0.0)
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
