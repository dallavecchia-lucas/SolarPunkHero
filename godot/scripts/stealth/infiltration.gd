extends Node3D
## Phase 1: Infiltration to Factory Core — the stealth and CQC slice.
##
## Portrait, one thumb, no buttons. This node owns the run and wires the
## systems together; each system lives in its own script:
##
##   Thumb       the gesture recogniser (steer / creep / tap / release / swipe)
##   Level       the facility: boxes, floors, flow, sight and collision queries
##   Infiltrator the runner and its lane-free movement
##   Guard       three-tier alert AI with a clipped floor cone
##   SecCamera   the same, wall-mounted, EMP-able, cannot be fought
##   Lure        the distraction bolt / micro-EMP
##   Cqc         bullet-time takedowns and brawls with body-anchored prompts
##   StealthHud  every read-out, nothing to press
##
## The order of a frame matters and is fixed in _play(): move, make noise,
## let everyone perceive and think, resolve gadgets, then decide whether a
## fight starts — so a fight always starts from a world that has just been
## brought up to date.
##
## The last hall runs straight into the runner's intersection (Hub), and so
## does the runner's crossing of it: the run opens into a sprint, she throws
## the somersault through the doorway, and the world winds down into bullet
## time as she comes to hang weightless over the middle of the well. Drag to
## look round — the halls through the doorways, up the well, down it — and
## tap while a way is locked to take it: a dive out through a doorway, the
## hook up the well (WellShaft), or the wings down it. In the pipes the same
## loop has two more ways to move; the body reports what it did as events —
## took off, landed hard, caught the lip — and this node turns them into
## noise, popups and camera moves. Every way ends at the next intersection,
## crossed the same way, and that is the end of the run.

enum Screen { INTRO, PLAY, CAPTURED, COMPLETE }

var screen: int = Screen.INTRO
var level: Level
var player: Infiltrator
var guards: Array[Guard] = []
var cams: Array[SecCamera] = []
var pursuers: Array[Guard] = []
var lures: Array[Lure] = []
var thumb: Thumb
var cqc: Cqc
var hud: StealthHud
var sfx: Sfx
var camera: Camera3D
var env: Environment

var lure_charges := StealthTuning.LURE_MAX
var regen_t := 0.0
var armor := StealthTuning.ARMOR_MAX
var section := 0
var checkpoint := 0
var lockdown := false
var lockdown_t := 0.0
var noise_r := 0.0
var surface := "concrete"
var stats := {}
var screen_t := 0.0
var shake := 0.0
var real_dt := 0.0

var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _fx: Array = []
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_fwd := Vector2(0, -1)
var _peek_k := 0.0
var _peek_point := Vector2.ZERO
var _last_step := 0
var _swallow_tap := false
var _reticle := {}
var _ambient := Color8(96, 106, 128)
var _hall := -1
var goal_name := ""
var _pull_t := 0.0
var _unfold_touch := false       ## this touch opened the wings: its tap is not a lure
var _line_mesh: ImmediateMesh
var _fov := StealthTuning.CAM_FOV
var start_at := 0
var start_run_in := false        ## ?hub / ?shaft (or -- --hub): start on the run-in to the intersection

## The intersection: the runner's crossing, phase by phase.
enum HubPhase { NONE, ENTER, HOVER, EXIT }
var hub_phase: int = HubPhase.NONE
var _hub: Hub = null             ## the one being crossed
var _final := false              ## it is the next intersection: arriving ends the run
var _entry := 1                  ## the face she came in by
var _fwd := Vector3.FORWARD      ## the arrival heading, flat
var _curve: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]  ## the somersault's path, feet
var _span := 1.0
var _leap_s := 0.0               ## how far along it, 0..1 (by distance, like the runner's vault)
var _leap_v := 0.0               ## ...and how fast, m/s of real time
var _cam_off := Vector3.ZERO     ## the chase camera's offset from her at the take-off
var _cam_basis0 := Basis.IDENTITY
var _cam_xf := Transform3D()     ## the camera, while the intersection has it
var _hover_at := Vector3.ZERO    ## where the camera comes to hang
var _hcam := Vector3.ZERO
var _hub_basis := Basis.IDENTITY ## the free-look
var _look_vel := Vector2.ZERO    ## rad/s of free-look still turning (a flung look)
var _hover_spin := 0.0
var _hub_t := 0.0
var _body_xf := Transform3D()
var _locked := -1                ## the face the look has locked, or -1
var _hover_touch := false        ## this touch began in the hover: a still lift of it takes a way
var _exit := -1
var _exit_t := 0.0
var _exit_from := Vector3.ZERO
var _exit_to := Vector3.ZERO
var _exit_cam := Transform3D()
var _unslow_t := -1.0            ## real seconds since a way was taken; -1 when not easing back
var _arrived_t := -1.0           ## real seconds hanging in the next intersection
var _route_name := ""            ## the way taken, for the result
var _hub_view := 0.0             ## 0 the chase's view .. 1 the hover's wider one


func _ready() -> void:
	randomize()
	var args := OS.get_cmdline_user_args()
	var query := ""
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("window.location.search", true)
		query = q if q is String else ""
	_build_world()
	if "--hover" in args or "hover" in query:
		start_at = WellShaft.SKY        # straight into the hover, as a checkpoint does
	elif "--hub" in args or "--shaft" in args or "hub" in query or "shaft" in query:
		start_run_in = true             # the last of the atrium, and the way in
	_full_restart()


func _build_world() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(6, 7, 10)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color8(14, 16, 22)
	env.fog_depth_begin = StealthTuning.FOG_BEGIN
	env.fog_depth_end = StealthTuning.FOG_END
	env.fog_depth_curve = 1.4
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = _ambient
	env.ambient_light_energy = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62, 24, 0)
	key.light_energy = 1.0
	key.light_color = Color8(190, 205, 255)
	add_child(key)

	camera = Camera3D.new()
	camera.fov = StealthTuning.CAM_FOV
	camera.near = 0.05
	camera.far = 160.0
	add_child(camera)

	level = Level.new()
	add_child(level)

	player = Infiltrator.new()
	player.level = level
	add_child(player)

	for spec in level.guards:
		var g := Guard.new()
		g.setup(level, spec)
		add_child(g)
		guards.append(g)
	for spec in level.cameras:
		var c := SecCamera.new()
		c.setup(level, spec)
		add_child(c)
		cams.append(c)

	_ring = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(26, 26)
	_ring.mesh = plane
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = load("res://shaders/noise_ring.gdshader")
	_ring_mat.set_shader_parameter("half_size", 13.0)
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	add_child(_ring)

	# the PS1 framebuffer, under the HUD, exactly as in the hall build
	var post := CanvasLayer.new()
	post.layer = 0
	var screen_rect := ColorRect.new()
	screen_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post_mat := ShaderMaterial.new()
	post_mat.shader = load("res://shaders/ps1_post.gdshader")
	screen_rect.material = post_mat
	post.add_child(screen_rect)
	add_child(post)

	hud = StealthHud.new()
	hud.layer = 2
	add_child(hud)

	sfx = Sfx.new()
	add_child(sfx)

	thumb = Thumb.new()
	add_child(thumb)
	thumb.tapped.connect(_on_tap)
	thumb.released.connect(_on_release)
	thumb.touched.connect(_on_touched)

	cqc = Cqc.new()
	cqc.thumb = thumb
	cqc.sfx = sfx
	cqc.camera = camera
	cqc.level = level
	cqc.player = player
	add_child(cqc)
	cqc.event.connect(func(text: String, col: Color) -> void: hud.popup(text, col))
	cqc.finished.connect(_on_cqc_finished)

	# the snap-hook's line and aiming arcs
	_line_mesh = ImmediateMesh.new()
	var line := MeshInstance3D.new()
	line.mesh = _line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	line.material_override = lm
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.extra_cull_margin = 200.0
	line.top_level = true
	add_child(line)

	sfx.loop("hum", true, -22.0)


# ---- runs and checkpoints ------------------------------------------------------
func _full_restart() -> void:
	stats = {"time": 0.0, "takedowns": 0, "brawls": 0, "shaves": 0, "lures": 0,
		"noticed": 0, "lockdowns": 0, "captures": 0}
	lure_charges = StealthTuning.LURE_MAX
	checkpoint = start_at
	for g in guards:
		g.reset()
	for c in cams:
		c.reset()
	_restart_at(start_at)
	if start_run_in:
		_run_in()
	screen = Screen.INTRO
	screen_t = 0.0


## The playtest start: the last stretch of the atrium, its guards already
## dealt with, the intersection's doorway ahead.
func _run_in() -> void:
	checkpoint = 3
	_restart_at(3)
	level._h = level.halls[3]
	player.place(level._w(7.0, 16.0), level._wd(0, 1))   # beside the feed column
	for g in guards:
		if int(g.spec.get("section", 0)) == 3:
			g.knock_out(g.pos)
	_snap_camera()


func _restart_at(index: int) -> void:
	cqc.abort()
	Engine.time_scale = 1.0
	_end_lockdown(true)
	for p in pursuers:
		p.queue_free()
	pursuers.clear()
	for l in lures:
		l.queue_free()
	lures.clear()
	for f in _fx:
		(f["node"] as Node).queue_free()
	_fx.clear()
	level.reset_live()
	for g in guards:
		if int(g.spec.get("section", 0)) >= index:
			g.reset()
	for c in cams:
		if int(c.spec.get("section", 0)) >= index:
			c.reset()
	var sec: Dictionary = level.sections[index]
	player.place(sec["spawn"], sec["heading"])
	section = index
	_hall = -1
	_palette(1.0)
	armor = StealthTuning.ARMOR_MAX
	lure_charges = maxi(lure_charges, 2)
	goal_name = ""
	_pull_t = 0.0
	_unfold_touch = false
	hub_phase = HubPhase.NONE
	_hub = null
	_final = false
	_locked = -1
	_hover_touch = false
	_unslow_t = -1.0
	_arrived_t = -1.0
	_route_name = ""
	_hub_view = 0.0
	_line_mesh.clear_surfaces()
	thumb.reset()
	# the next intersection stands at the end of the hall a checkpoint is in
	level.place_next(level.face_of_section(index))
	_snap_camera()
	if sec.get("hover", false):
		# back at the intersection: hanging over the well, choosing again
		_hover_now(level.hub, 1)
	screen = Screen.PLAY
	screen_t = 0.0


func _begin_run() -> void:
	screen = Screen.PLAY
	player.running = true
	_swallow_tap = true


# ---- input -----------------------------------------------------------------------
func _on_touched(_at: Vector2) -> void:
	match screen:
		Screen.INTRO:
			_begin_run()
		Screen.COMPLETE:
			if screen_t > 1.2:
				_full_restart()
				_begin_run()
		Screen.PLAY:
			if hub_phase == HubPhase.HOVER:
				_hover_touch = true
			elif not player.running:
				player.running = true
				_swallow_tap = true
			elif not cqc.active and player.unfold():
				# touch while dropping: the wings open again
				_unfold_touch = true


## A quick tap: a lure, thrown the way the body is moving. In the air it is a
## decoy fluttered down onto whatever is below (or, inside a thermal, a burst
## of lift instead); on the line it is a magnet stuck to the deck overhead.
## On a hook pad it fires the hook, under a lip it climbs, and hanging over
## the intersection's well a tap takes the way the look has locked.
func _on_tap(at: Vector2) -> void:
	if _swallow_tap:
		_swallow_tap = false
		return
	if _unfold_touch:
		_unfold_touch = false
		return
	if screen != Screen.PLAY or cqc.active or not player.running:
		return
	if hub_phase != HubPhase.NONE:
		if hub_phase == HubPhase.HOVER:
			_try_take()
		return
	match player.mode:
		Infiltrator.Mode.MANTLE:
			return
		Infiltrator.Mode.AIM:
			player.fire()
			return
		Infiltrator.Mode.HANG:
			player.climb()
			return
	if player.vaulting:
		return
	if player.mode == Infiltrator.Mode.GLIDE and level.shaft != null \
			and level.shaft.thermal_at(player.pos, player.feet_y):
		player.burst()
		hud.popup("UPDRAFT", Color8(255, 170, 90))
		sfx.play("whoosh", -4.0, 0.6)
		return
	if lure_charges <= 0:
		hud.popup("NO LURES", Color(1, 1, 1, 0.6))
		return
	var l := Lure.new()
	if player.airborne():
		l.drop(level, player.world_pos() + Vector3.UP * 0.4, player.heading * player.speed * 0.7)
	elif player.on_line():
		var to: Variant = _stick_target()
		if to == null:
			return
		l.stick(level, player.hand_point(), to)
		hud.popup("MAGNET LURE", Color8(120, 230, 255))
	else:
		l.throw(level, player.pos, player.facing, player.feet_y + 1.1)
	lure_charges -= 1
	stats["lures"] += 1
	add_child(l)
	lures.append(l)
	sfx.play("whoosh", -8.0, 1.4)


## Where a magnetic lure sticks: the railing on the far side of the deck the
## line goes to, so whoever is up there walks away from the edge you are
## about to come over.
func _stick_target() -> Variant:
	var a: Dictionary = player.anchor
	if a.is_empty():
		return null
	var d: Dictionary = a["deck"]
	var r: Rect2 = d["rect"]
	var edge: Vector2 = a["edge"]
	var c := r.get_center()
	var far := c + (c - edge)
	far = Vector2(clampf(far.x, r.position.x + 0.3, r.end.x - 0.3),
		clampf(far.y, r.position.y + 0.3, r.end.y - 0.3))
	return Vector3(far.x, float(d["y"]) + 1.0, far.y)


## A release: take the way locked over the intersection's well, fold the
## wings, fire the hook, climb off the lip — or, on foot, vault whatever is
## ahead.
func _on_release() -> void:
	if _swallow_tap:
		_swallow_tap = false
		return
	_unfold_touch = false
	if screen != Screen.PLAY or cqc.active:
		return
	if hub_phase != HubPhase.NONE:
		# a lift after a look-drag is only the end of a stroke: looking round
		# takes as many as it takes. A press held still and let go takes it.
		if hub_phase == HubPhase.HOVER and thumb.was_still():
			_try_take()
		return
	match player.mode:
		Infiltrator.Mode.GLIDE:
			player.fold()
		Infiltrator.Mode.AIM:
			player.fire()
		Infiltrator.Mode.HANG:
			player.climb()
		Infiltrator.Mode.GROUND:
			if player.try_vault():
				sfx.play("whoosh", -12.0, 1.1)


# ---- the frame ---------------------------------------------------------------------
func _process(delta: float) -> void:
	real_dt = minf(delta / maxf(Engine.time_scale, 0.0001), 0.1)
	thumb.tick(real_dt)
	screen_t += real_dt
	match screen:
		Screen.PLAY:
			_play(delta)
		Screen.CAPTURED:
			_idle(delta)
			if screen_t > 2.4:
				_restart_at(checkpoint)
		_:
			_idle(delta)
	_time_scale()
	_update_camera(delta)
	_update_hud()


## The world keeps breathing behind the title and the result screens.
func _idle(delta: float) -> void:
	for g in guards:
		g.think(delta, player.pos)
		g.animate(delta, real_dt)
	for c in cams:
		c.think(delta)
	player.move(delta, 0.0, 0.0)
	player.animate(delta, real_dt)
	_ring.visible = false
	level.step(delta)


func _play(delta: float) -> void:
	stats["time"] += delta
	if level.step(delta):
		for g in guards:
			if g.cone != null:
				g.cone.refresh_occluders()
		for c in cams:
			c.cone.refresh_occluders()

	# 1. move
	var steer := thumb.take_steer()
	thumb.edge_drift = not player.on_line() and hub_phase == HubPhase.NONE
	match hub_phase:
		HubPhase.ENTER:
			_step_enter(real_dt)
		HubPhase.HOVER:
			_step_hover(real_dt)
		HubPhase.EXIT:
			_step_exit(real_dt)
		_:
			thumb.take_look()
			if not cqc.active:
				player.boost = _run_in_k()
				player.move(delta, steer, thumb.creep if thumb.down else 0.0, thumb.vert, thumb.down)
				var wire: Variant = player.laser_contact()
				if wire != null and float(wire["cooldown"]) <= 0.0:
					_trip(wire)
	_player_events()
	_check_zones()
	_check_entrance()

	# 2. noise
	_make_noise(delta)

	# 3. perceive and think. The crossing is the runner's set piece, out of
	# everyone's reach: nobody sees her somersault in or hang over the well,
	# and the cones of the decks down and up the pipe stay out of the chamber.
	var head := player.head()
	var crossing := hub_phase != HubPhase.NONE
	if crossing:
		head = Vector3(player.pos.x, -10000.0, player.pos.y)
	for g in guards:
		if not (cqc.active and g == cqc.guard):
			_note(g.perceive(delta, head), g.pos)
		if g.think(delta, player.pos) == "radio":
			_lockdown()
		g.animate(delta, real_dt)          # (this draws the cone, and shows it)
		if crossing and g.cone != null and absf(g.y - player.feet_y) > 6.0:
			g.cone.visible = false
		if not crossing:
			_shave(g, g.cone, g.state == Guard.State.UNAWARE, g.awareness)
	for p in pursuers:
		p.think(delta, player.pos)
		p.animate(delta, real_dt)
	for c in cams:
		_note(c.perceive(delta, head), Vector2(c.global_position.x, c.global_position.z))
		if c.think(delta) == "radio":
			_lockdown()
		if not crossing:
			_shave(c, c.cone, c.state == SecCamera.State.SWEEP, c.awareness)

	# 4. gadgets
	_step_lures(delta)
	if lure_charges < StealthTuning.LURE_MAX:
		regen_t += delta
		if regen_t >= StealthTuning.LURE_REGEN:
			regen_t = 0.0
			lure_charges += 1
	else:
		regen_t = 0.0
	_step_fx()

	# 5. fights
	_reticle = {}
	if not cqc.active and cqc.cooldown <= 0.0 and hub_phase == HubPhase.NONE:
		_check_cqc()
		_check_aerial()
		_check_hang(delta)
	cqc.step(delta, real_dt)
	player.animate(delta, real_dt)
	_draw_hook()

	# 6. lockdown, progress, the end
	if lockdown:
		lockdown_t += delta
		if pursuers.is_empty() and level.in_shaft(player.pos):
			# nobody comes down the pipe after you: it ends when the decks
			# have stopped shouting into their radios
			var calm := true
			for g in guards:
				if g.state == Guard.State.RADIO:
					calm = false
			if calm and lockdown_t > StealthTuning.SHAFT_LOCKDOWN and not cqc.active:
				_end_lockdown(false)
		else:
			var all_down := true
			for p in pursuers:
				if p.state != Guard.State.DOWN:
					all_down = false
			if all_down and lockdown_t > 2.0 and not cqc.active:
				_end_lockdown(false)
	var s := level.section_at(player.pos)
	if s > section and not lockdown:
		section = s
		checkpoint = s
		if hub_phase == HubPhase.NONE:      # the crossing needs no caption
			hud.popup("CHECKPOINT", Color8(90, 255, 190))
			sfx.play("chime", -10.0, 0.8)
	if armor <= 0 and not cqc.active:
		_capture()
	elif not lockdown and not cqc.active and player.mode == Infiltrator.Mode.GROUND:
		var reached := level.at_goal(player.pos, player.feet_y)
		if reached != "":
			goal_name = reached
			_complete()


## What the body did this frame, as feedback: the thumb's neutral point moves
## with every change of mode, and a hard landing is heard.
func _player_events() -> void:
	for e in player.events:
		match e["type"]:
			"takeoff":
				thumb.recentre()
				if player.mode == Infiltrator.Mode.GLIDE and not e.get("quiet", false):
					hud.popup("WINGS", Color8(120, 255, 200))
				sfx.play("whoosh", -4.0, 0.7)
			"fold":
				sfx.play("whoosh", -9.0, 1.4)
			"unfold":
				thumb.recentre()
				sfx.play("whoosh", -6.0, 0.8)
			"blown":
				hud.popup("FAN BLAST", StealthTuning.COL_SUSPECT)
				sfx.play("whoosh", -2.0, 0.5)
			"land":
				thumb.recentre()
				var impact: float = e["impact"]
				if impact > StealthTuning.HARD_LANDING:
					var r := clampf(impact * 0.6, 6.0, StealthTuning.THUD_NOISE)
					_burst(player.world_pos(), r, "thud", StealthTuning.COL_SUSPECT)
					hud.popup("HARD LANDING", StealthTuning.COL_SUSPECT)
					sfx.play("thud", -2.0, 0.8)
					shake = 0.45
				else:
					sfx.play("step_metal", -12.0, 0.8)
			"aim":
				thumb.recentre()
				sfx.play("clank", -14.0, 1.6)
			"fire":
				sfx.play("zap", -8.0, 1.5)
			"hang":
				thumb.recentre()
				sfx.play("clank", -10.0, 0.7)
			"mantle", "mode", "leap", "dive":
				thumb.recentre()
	player.events.clear()


# ---- the intersection -------------------------------------------------------------
## THE INTERSECTION — the runner's crossing, the runner's way. The jog opens
## into a sprint over the last metres of the hall; at the doorway she throws
## the runner's somersault and it carries her across the chamber's floor and
## out over the well, advanced by distance rather than a clock (as the runner
## drives its vault), at the runner's own speed until the last nine metres,
## where it winds down into slow motion and the world with it — so the kick-out
## and the wings opening happen in bullet time, and she comes to hang, weightless,
## over the middle of the well. The hover is the runner's: the camera at the
## hover point with a slow drift, the body hanging in front of it and trailing
## the turn; drag to look round, with momentum; look at a way and tap to take
## it. The next intersection is crossed the same way, and arriving there ends
## the run.
func _check_entrance() -> void:
	if hub_phase != HubPhase.NONE or cqc.active or not player.running or screen != Screen.PLAY:
		return
	match player.mode:
		Infiltrator.Mode.GROUND:
			if player.vaulting:
				return
			for h: Hub in level.live_hubs():
				var face := _doorway_at(h, false)
				if face >= 0:
					_start_entrance(h, face)
					return
			# the bottom of the descent is the next intersection's roof
			if level.shaft.route == "down" and player.feet_y < WellShaft.BOTTOM + 0.5 \
					and level.in_shaft(player.pos):
				_start_entrance(level.hub2, 4)
		Infiltrator.Mode.ZIP:
			# the climb's last line runs up through the next intersection's floor
			var a: Dictionary = player.anchor
			if a.get("arrive", false) \
					and player.hand_point().distance_to(a["pos"]) < StealthTuning.ARRIVE_REACH:
				_start_entrance(level.hub2, 5)
		Infiltrator.Mode.GLIDE, Infiltrator.Mode.FALL:
			if level.shaft.route == "down" and player.feet_y < WellShaft.BOTTOM + 3.0 \
					and level.in_shaft(player.pos):
				_start_entrance(level.hub2, 4)


## The doorway of `h` she is running through, or -1. With `near`, the one she
## is running AT, within RUN_IN of it (for the sprint).
func _doorway_at(h: Hub, near: bool) -> int:
	var c := h.global_position
	if absf(player.feet_y - c.y) > 6.0:
		return -1
	var rel := Vector2(player.pos.x - c.x, player.pos.y - c.z)
	for face in 4:
		if h == level.hub2 and face != h.entry_face:
			continue
		var d3: Vector3 = Hub.FACES[face]["dir"]
		var d := Vector2(d3.x, d3.z)
		var out := rel.dot(d)
		var lat := absf(rel.dot(Vector2(-d.y, d.x)))
		if lat > Hub.DOOR_W - 0.6 or player.heading.dot(-d) < 0.3:
			continue
		if near:
			if out > Hub.HALF and out < Hub.HALF + StealthTuning.RUN_IN:
				return face
		elif out < Hub.HALF + StealthTuning.ENTRY_AT and out > Hub.HALF - 3.0:
			return face
	return -1


## The run-in: 0 .. 1 as the doorway nears, unless she is creeping.
func _run_in_k() -> float:
	if player.mode != Infiltrator.Mode.GROUND or lockdown:
		return 0.0
	for h: Hub in level.live_hubs():
		if _doorway_at(h, true) >= 0:
			var c := h.global_position
			var dist := Vector2(player.pos.x - c.x, player.pos.y - c.z).length() - Hub.HALF
			return smoothstep(StealthTuning.RUN_IN, StealthTuning.RUN_IN * 0.4, dist)
	return 0.0


## The palette the chamber wears: the one of the way she arrived by.
func _arrival_variant(face: int) -> int:
	var i := level.hall_at(player.pos)
	if i >= 0:
		return int(level.halls[i]["variant"])
	return 1 if face == 4 else 2


## The take-off. A doorway: across the floor and out over the well, the
## runner's height to hang at. Up through the floor or down through the roof
## (the pipes' arrivals): curving in over the rim to the middle of the
## chamber, as the runner's climbs and falls come to hang halfway up it.
func _start_entrance(h: Hub, face: int) -> void:
	hub_phase = HubPhase.ENTER
	_hub = h
	_final = h == level.hub2
	_entry = face
	var c := h.global_position
	var from := player.world_pos()
	var hover_y := Tuning.CAM_Y if face < 4 else Hub.CEILING * 0.5
	_hover_at = c + Vector3.UP * hover_y
	if face < 4:
		_fwd = -(Hub.FACES[face]["dir"] as Vector3)
	else:
		var flat := Vector3(c.x - from.x, 0, c.z - from.z)
		_fwd = flat.normalized() if flat.length() > 1.0 \
			else Vector3(player.heading.x, 0, player.heading.y).normalized()
	var body := _hover_at + _fwd * StealthTuning.HUB_AHEAD + Vector3.DOWN * StealthTuning.HUB_DROP
	var mid: Vector3
	if face < 4:
		mid = (from + body) * 0.5 + Vector3.UP * 2.0 * StealthTuning.ENTRY_LOFT
	else:
		var out := Vector3(from.x - c.x, 0, from.z - c.z)
		mid = c + out.limit_length(8.0)
		mid.y = from.y + (8.0 if face == 5 else -5.0)
	_curve = [from, mid, body]
	_span = maxf(from.distance_to(body), 1.0)
	_leap_s = 0.0
	_leap_v = maxf(player.speed, StealthTuning.ENTRY_V0)
	if player.mode == Infiltrator.Mode.GLIDE or player.mode == Infiltrator.Mode.FALL:
		_leap_v = maxf(_leap_v, -player.vy)
	_cam_off = camera.global_position - from
	_cam_basis0 = camera.global_basis.orthonormalized()
	_cam_xf = camera.global_transform     # this frame's, until the first step moves it
	_body_xf = player.global_transform
	h.roll(face, _arrival_variant(face))
	if h == level.hub:
		level.set_exits()
	player.boost = 0.0
	_line_mesh.clear_surfaces()
	_hover_touch = false
	thumb.recentre()
	sfx.play("whoosh", -4.0, 1.0)


func _bezier(t: float) -> Vector3:
	var a: Vector3 = _curve[0]
	var b: Vector3 = _curve[1]
	var c: Vector3 = _curve[2]
	return a * (1.0 - t) * (1.0 - t) + b * 2.0 * t * (1.0 - t) + c * t * t


func _step_enter(rdt: float) -> void:
	var left := (1.0 - _leap_s) * _span
	var k := clampf(left / StealthTuning.ENTRY_SLOW_FROM, 0.0, 1.0)
	var target := StealthTuning.ENTRY_SPEED * lerpf(StealthTuning.ENTRY_SLOWEST, 1.0, k * k)
	_leap_v = lerpf(_leap_v, target, clampf(rdt * 3.0, 0.0, 1.0))
	_leap_s = minf(1.0, _leap_s + _leap_v * rdt / _span)
	left = (1.0 - _leap_s) * _span
	var flip := clampf(_leap_s * _span / maxf(_span - 0.8, 0.5), 0.0, 1.0)
	var face := Basis.looking_at(_fwd, Vector3.UP)
	var tilt := deg_to_rad(Runner.TILT[Runner.Pose.ASCEND]) * smoothstep(0.82, 1.0, flip)
	_body_xf = Transform3D(face * Basis(Vector3.RIGHT, tilt), _bezier(_leap_s))
	player.set_leap(_body_xf, flip)
	# the camera swoops in behind her as she opens out, onto the runner's own
	# framing: the hover point, her hanging just ahead of it
	var w := smoothstep(0.25, 1.0, flip)
	var chord := (_curve[0] as Vector3).lerp(_curve[2], _leap_s)
	var rail := -_fwd * StealthTuning.HUB_AHEAD + Vector3.UP * StealthTuning.HUB_DROP
	_hcam = chord + _cam_off.lerp(rail, w)
	_cam_xf = Transform3D(_cam_basis0.slerp(face, w), _hcam)
	_hub_view = w
	if left <= 0.8:
		_enter_hover()


func _enter_hover() -> void:
	hub_phase = HubPhase.HOVER
	_hub_basis = Basis.looking_at(_fwd, Vector3.UP)
	_look_vel = Vector2.ZERO
	_hover_spin = 0.0
	_hub_t = 0.0
	_locked = -1
	thumb.take_look()
	if _final:
		_arrived_t = 0.0
		sfx.play("chime", -6.0, 0.9)
	else:
		sfx.play("chime", -12.0, 0.7)


## Straight into the hover, as if the somersault had just landed: a
## checkpoint at the intersection, or the playtest start.
func _hover_now(h: Hub, face: int) -> void:
	_hub = h
	_final = false
	_entry = face
	_fwd = -(Hub.FACES[face]["dir"] as Vector3)
	_hover_at = h.global_position + Vector3.UP * Tuning.CAM_Y
	_hcam = _hover_at
	h.roll(face, int(level.EXITS[face]["variant"]))
	level.set_exits()
	_enter_hover()
	var basis := _hub_basis
	_body_xf = Transform3D(basis * Basis(Vector3.RIGHT, deg_to_rad(Runner.TILT[Runner.Pose.ASCEND])),
		_hcam + (-basis.z) * StealthTuning.HUB_AHEAD + basis * Vector3(0, -StealthTuning.HUB_DROP, 0))
	player.set_leap(_body_xf, 1.0)
	player.running = true
	_cam_xf = Transform3D(basis, _hcam)
	camera.global_transform = _cam_xf
	_hub_view = 1.0
	_fov = StealthTuning.HUB_FOV
	camera.fov = _fov


## Turn the free-look by a yaw and a pitch step, the runner's way: yaw about
## world up, pitch about the camera's own right — and never over the poles.
func _look(yaw_step: float, pitch_step: float) -> void:
	var b := Basis(Vector3.UP, yaw_step) * _hub_basis
	var pitched := (b * Basis(Vector3.RIGHT, pitch_step)).orthonormalized()
	if absf(pitched.z.y) < 0.995:
		b = pitched
	_hub_basis = b.orthonormalized()


## The hover. Drag right to look right, down to look down (the runner's
## mouse-look); let go mid-swing and the look carries on and slows, the way a
## body turning in the air does. Whatever doorway or well the look settles on
## locks, the next intersection is stood beyond it, and a tap takes it.
func _step_hover(rdt: float) -> void:
	_hub_view = 1.0
	_hcam = _hcam.lerp(_hover_at, clampf(rdt * 1.8, 0.0, 1.0))
	var drag := thumb.take_look()
	if screen == Screen.PLAY and thumb.down:
		var step := -drag * StealthTuning.HUB_LOOK_PER_PX
		_look(step.x, step.y)
		_look_vel = _look_vel.lerp(step / maxf(rdt, 0.001), clampf(rdt * 14.0, 0.0, 1.0))
	else:
		_look_vel *= exp(-rdt * StealthTuning.HUB_LOOK_FRICTION)
		if _look_vel.length() < 0.01:
			_look_vel = Vector2.ZERO
		_look(_look_vel.x * rdt, _look_vel.y * rdt)
	_hub_t += rdt
	var basis := _hub_basis
	# never perfectly still: a slow weightless drift
	var drift := basis * Vector3(sin(_hub_t * 0.37) * 0.26, sin(_hub_t * 0.29 + 1.3) * 0.19, 0.0)
	_cam_xf = Transform3D(basis, _hcam + drift)
	if not _final:
		var lock := _hub.aim(-basis.z)
		if lock != _locked:
			_locked = lock
			if lock >= 0:
				sfx.play("clank", -14.0, 1.5)
				level.place_next(lock)
	# she hangs in front of the camera and trails the turn slightly, the way
	# something weightless swings round after you
	_hover_spin = lerpf(_hover_spin, -_look_vel.x * 0.22, clampf(rdt * 2.4, 0.0, 1.0))
	var want := Transform3D(
		basis * Basis(Vector3.UP, _hover_spin) * Basis(Vector3.RIGHT, deg_to_rad(Runner.TILT[Runner.Pose.ASCEND])),
		_hcam + drift + (-basis.z) * StealthTuning.HUB_AHEAD + basis * Vector3(0, -StealthTuning.HUB_DROP, 0))
	_body_xf = _body_xf.interpolate_with(want, clampf(rdt * 9.0, 0.0, 1.0))
	player.set_leap(_body_xf, 1.0)
	if _final and _arrived_t >= 0.0:
		_arrived_t += rdt
		if _arrived_t > StealthTuning.ARRIVE_HOLD and screen == Screen.PLAY:
			goal_name = _route_name
			_complete()


## A tap (or a still press let go) in the hover: take the locked way — unless
## the touch was already down when she arrived (a thumb held through the
## run-in). Drags only look.
func _try_take() -> void:
	if _final or _locked < 0 or not _hover_touch:
		_hover_touch = false
		return
	_take_way(_locked)


func _take_way(face: int) -> void:
	_hover_touch = false
	_unslow_t = 0.0
	_exit = face
	var info := level.exit_info(face)
	_route_name = info["name"]
	hud.popup("%s  -  %s" % [info["label"], info["name"]], info["color"])
	level.place_next(face)
	thumb.recentre()
	match face:
		4:
			level.shaft.choose("up")
			player.hook_to(level.shaft.hook_anchor())
			_hand_camera()
			sfx.play("clank", -6.0, 1.2)
		5:
			level.shaft.choose("down")
			var flat := Vector2(-_hub_basis.z.x, -_hub_basis.z.z)
			if flat.length() < 0.05:
				flat = Vector2(_fwd.x, _fwd.z)
			player.drop_into_well(flat.normalized())
			player.events.back()["quiet"] = true
			_hand_camera()
			sfx.play("whoosh", -6.0, 0.9)
		_:
			level.shaft.choose("")
			hub_phase = HubPhase.EXIT
			_exit_t = 0.0
			_exit_from = player.world_pos()
			_exit_to = _hub.global_position + (Hub.FACES[face]["dir"] as Vector3) * StealthTuning.EXIT_LAND
			_exit_cam = camera.global_transform
			sfx.play("whoosh", -6.0, 1.1)


## Hand the camera back to the chase, from wherever the hover left it.
func _hand_camera() -> void:
	hub_phase = HubPhase.NONE
	_hub_view = 0.0                  # the fov eases back on its own
	_cam_pos = camera.global_position
	_cam_look = camera.global_position - camera.global_basis.z * 8.0
	_cam_fwd = player.heading


## The dive out through a doorway, on the runner's dive clock: fold, spear out,
## swing the legs under and land running — while the camera falls back in
## behind her onto the chase.
func _step_exit(rdt: float) -> void:
	_exit_t += rdt
	var t := clampf(_exit_t / Runner.DIVE_TIME, 0.0, 1.0)
	var dir3: Vector3 = Hub.FACES[_exit]["dir"]
	var dir := Vector2(dir3.x, dir3.z)
	var drop := t * t * (3.0 - 2.0 * t)
	var p := _exit_from.lerp(_exit_to, 1.0 - pow(1.0 - t, 1.6))
	p.y = lerpf(_exit_from.y, _exit_to.y, drop)
	player.set_dive(Transform3D(Basis.looking_at(dir3, Vector3.UP), p), t)
	var chase := _chase_frame(p, dir)
	var e := smoothstep(0.0, 1.0, t)
	_cam_xf = Transform3D(_exit_cam.basis.orthonormalized().slerp(chase["xf"].basis, e),
		_exit_cam.origin.lerp(chase["xf"].origin, e))
	_hub_view = 1.0 - e
	if t >= 1.0:
		player.land_running(_exit_to, dir)
		hub_phase = HubPhase.NONE
		_cam_fwd = dir
		_cam_pos = chase["want"]
		_cam_look = chase["look"]


## Where the chase camera wants to be for feet at `p` heading `fwd`.
func _chase_frame(p: Vector3, fwd: Vector2) -> Dictionary:
	var look := p + Vector3(fwd.x, 0, fwd.y) * StealthTuning.CAM_LOOK_AHEAD + Vector3.UP * StealthTuning.CAM_LOOK_UP
	var pitch := deg_to_rad(StealthTuning.CAM_PITCH_DEG)
	var want := look + Vector3(-fwd.x, 0, -fwd.y) * cos(pitch) * StealthTuning.CAM_DIST \
		+ Vector3.UP * sin(pitch) * StealthTuning.CAM_DIST
	want.y = minf(want.y, HallKit.DECK_YS[1] - 0.9)
	return {"xf": Transform3D(Basis.IDENTITY, want).looking_at(look, Vector3.UP), "want": want, "look": look}


## Standing on a breaker, a console or a crate in the shaft: use it.
func _check_zones() -> void:
	if level.shaft == null or player.mode != Infiltrator.Mode.GROUND or cqc.active:
		return
	var z := level.shaft.zone_at(player.pos, player.feet_y)
	if z.is_empty():
		return
	level.shaft.use_zone(z)
	var at: Vector3 = z["at"]
	match z["kind"]:
		"breaker":
			level.shaft.cut_fan()
			hud.popup("FAN BREAKER CUT", Color8(90, 255, 190))
			sfx.play("door", -4.0, 0.7)
			# the clunk carries: anyone close turns round to look
			_burst(at, 6.0, "step", StealthTuning.COL_SUSPECT)
		"console":
			level.shaft.unlock("rim")
			hud.popup("TOP ANCHOR UNLOCKED", Color8(255, 210, 90))
			sfx.play("chime", -6.0, 1.2)
		"crate":
			lure_charges = StealthTuning.LURE_MAX
			regen_t = 0.0
			hud.popup("LURES RESTOCKED", Color8(120, 230, 255))
			sfx.play("clank", -8.0, 1.3)


## Turn a perception event into feedback.
func _note(event: String, at: Vector2) -> void:
	match event:
		"suspect":
			stats["noticed"] += 1
			sfx.play("radio", -16.0, 1.6)
		"spotted":
			hud.popup("SPOTTED!", StealthTuning.COL_ALERT)
			sfx.play("radio", -4.0)


## The ring round your feet, and everyone who can hear it.
func _make_noise(delta: float) -> void:
	surface = level.surface_at(player.pos)
	var spec: Dictionary = StealthTuning.SURFACES[surface]
	var posture := player.creep
	var base := lerpf(StealthTuning.NOISE_JOG, StealthTuning.NOISE_CREEP, pow(posture, 0.8))
	var mult: float = spec["mult"]
	if mult > 1.0:
		mult = lerpf(mult, 1.0, posture)
	var target_speed := StealthTuning.JOG_SPEED * lerpf(1.0, StealthTuning.CREEP_SPEED_FRAC, posture)
	var moving := clampf(player.moved / maxf(delta, 0.0001) / maxf(target_speed, 0.1), 0.0, 1.0)
	var r := base * mult * lerpf(0.25, 1.0, moving)
	if player.vaulting:
		r = 0.3
	if player.mode != Infiltrator.Mode.GROUND:
		# wings are silent; the reel whirrs; a hang is still
		r = 1.4 if player.mode == Infiltrator.Mode.ZIP and not player.braking else 0.0
	if not player.running or cqc.active:
		r = 0.0
	noise_r = lerpf(noise_r, r, clampf(real_dt * 10.0, 0.0, 1.0))

	var audible := noise_r > StealthTuning.RADIUS + 0.05
	_ring.visible = audible
	if audible:
		_ring.global_position = player.world_pos() + Vector3.UP * 0.05
		_ring_mat.set_shader_parameter("radius", noise_r)
		_ring_mat.set_shader_parameter("pulse", fposmod(player.step_phase, 1.0))
		var tint := Color(1, 1, 1)
		if float(spec["mult"]) > 1.0 and posture < 0.8:
			tint = StealthTuning.COL_SUSPECT
		elif float(spec["mult"]) < 1.0:
			tint = Color8(150, 255, 160)
		_ring_mat.set_shader_parameter("tint", tint)
		for g in guards:
			if not g.is_active():
				continue
			var d := g.feet().distance_to(player.world_pos())
			var reach := noise_r
			if d < reach and Level.segment_blocked(player.head(), g.head(), g.cone.occluders):
				reach *= 0.6        # muffled by whatever stands between
			if d < reach and g.state == Guard.State.UNAWARE:
				if g.hear(player.pos, "step", player.feet_y + 1.0):
					hud.popup("HEARD YOU", StealthTuning.COL_SUSPECT)

	var step_i := int(floor(player.step_phase))
	if step_i != _last_step:
		_last_step = step_i
		if audible:
			var key := "step"
			if surface == "grate":
				key = "step_metal"
			elif surface == "water":
				key = "step_water"
			sfx.play(key, linear_to_db(clampf(noise_r / 7.0, 0.04, 1.0)) - 4.0,
				0.9 + randf() * 0.2)


## A noise burst at a point (on the floor it came from): every active guard
## inside `radius` comes to look — and on the decks of the shaft, looks up or
## down at it.
func _burst(at: Vector3, radius: float, kind: String, color: Color) -> void:
	var flat := Vector2(at.x, at.z)
	for g in guards:
		if g.is_active() and g.feet().distance_to(at) <= radius:
			g.hear(flat, kind, at.y + 0.8)
	_spawn_ring(at + Vector3.UP * 0.06, radius, color, 0.6)


func _trip(wire: Dictionary) -> void:
	wire["cooldown"] = 3.0
	var a: Vector2 = wire["a"]
	var b: Vector2 = wire["b"]
	var at := (a + b) * 0.5
	at = Vector2(clampf(player.pos.x, minf(a.x, b.x), maxf(a.x, b.x)),
		clampf(player.pos.y, minf(a.y, b.y), maxf(a.y, b.y)))
	var y := player.feet_y if wire.get("kind", "") == "grid" else level.floor_y(at, player.feet_y)
	_burst(Vector3(at.x, y, at.y), StealthTuning.LASER_NOISE, "laser", StealthTuning.COL_ALERT)
	hud.popup("SENSOR TRIPPED", StealthTuning.COL_ALERT)
	sfx.play("alarm", -6.0)
	stats["noticed"] += 1


func _step_lures(delta: float) -> void:
	for l in lures.duplicate():
		for e in l.step(delta, cams):
			var at: Vector2 = e["at"]
			if e["type"] == "clank":
				sfx.play("clank", -6.0, 0.9 + randf() * 0.2)
				var y: float = e.get("y", level.floor_y(at, l.y))
				_burst(Vector3(at.x, y, at.y), StealthTuning.LURE_NOISE, "lure", StealthTuning.COL_SUSPECT)
			else:
				for c in cams:
					var e3 := c.eye()
					if Vector3(at.x, l.y, at.y).distance_to(e3) <= StealthTuning.EMP_RADIUS + 0.5:
						c.emp()
						hud.popup("CAMERA DOWN", Color8(120, 200, 255))
				sfx.play("zap", -4.0)
				_spawn_ring(Vector3(at.x, l.y - 1.0, at.y), StealthTuning.EMP_RADIUS,
					Color8(120, 200, 255), 0.4)
		if not l.alive:
			lures.erase(l)
			l.queue_free()


func _spawn_ring(at: Vector3, radius: float, color: Color, dur: float) -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.2, radius * 2.2)
	mi.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/noise_ring.gdshader")
	mat.set_shader_parameter("half_size", radius * 1.1)
	mat.set_shader_parameter("tint", color)
	mi.material_override = mat
	mi.position = at
	add_child(mi)
	_fx.append({"node": mi, "mat": mat, "t": 0.0, "dur": dur, "r": radius})


func _step_fx() -> void:
	for f in _fx.duplicate():
		f["t"] += real_dt
		var k: float = clampf(f["t"] / f["dur"], 0.0, 1.0)
		var mat: ShaderMaterial = f["mat"]
		mat.set_shader_parameter("radius", float(f["r"]) * (1.0 - pow(1.0 - k, 3.0)))
		mat.set_shader_parameter("fade", 1.0 - k * k)
		mat.set_shader_parameter("pulse", k)
		if k >= 1.0:
			(f["node"] as Node).queue_free()
			_fx.erase(f)


## Close shave: you were in this cone's line — inside it but hidden by your
## posture, or within a few degrees of its edge — and walked away without it
## ever turning amber. Pays a lure, once per watcher.
func _shave(w: Object, cone: VisionCone, calm: bool, aware: float) -> void:
	if w.get("shave_spent") or cone == null:
		return
	if not calm:
		w.set("shave_armed", false)
		w.set("shave_spent", true)       # it noticed you: no reward from this one
		return
	var close := cone.would_see_standing(player.pos, player.feet_y, 7.0)
	if close:
		w.set("shave_armed", true)
	elif w.get("shave_armed"):
		w.set("shave_armed", false)
		w.set("shave_spent", true)
		if aware < StealthTuning.AWARE_SUSPECT:
			stats["shaves"] += 1
			if lure_charges < StealthTuning.LURE_MAX:
				lure_charges += 1
				hud.popup("CLOSE SHAVE  +1 LURE", Color8(150, 255, 140))
			else:
				hud.popup("CLOSE SHAVE", Color8(150, 255, 140))


# ---- fights ------------------------------------------------------------------------------
func _check_cqc() -> void:
	if player.mode != Infiltrator.Mode.GROUND:
		return
	if player.vaulting or player.knock_t > 0.0 or not player.running:
		return
	var best: Guard = null
	var best_d := INF
	for g in guards + pursuers:
		if g.state == Guard.State.DOWN or g.state == Guard.State.BRAWL:
			continue
		if absf(g.y - player.feet_y) > 0.8:
			continue                    # another deck, or the floor under a gallery
		var d := player.pos.distance_to(g.pos)
		if g.state == Guard.State.PURSUE:
			if d < 1.15:
				cqc.start_brawl(g, "pursuer")
				return
			continue
		if g.state == Guard.State.RADIO:
			if d < StealthTuning.BRAWL_RANGE:
				cqc.start_brawl(g, "radio")
				return
			continue
		var rel := player.pos - g.pos
		var off := absf(rad_to_deg(g.facing.angle_to(rel.normalized()))) if d > 0.01 else 180.0
		if off >= StealthTuning.TAKEDOWN_ARC_DEG:
			if d < StealthTuning.TAKEDOWN_RETICLE and d < best_d:
				best = g
				best_d = d
		elif d < StealthTuning.BUMP_RANGE:
			# head-on, round a blind corner: no sneaking out of this one
			g.spot()
			cqc.start_brawl(g, "bump")
			return
	if best == null:
		return
	var k := clampf(inverse_lerp(StealthTuning.TAKEDOWN_RETICLE, StealthTuning.TAKEDOWN_RANGE, best_d),
		0.0, 1.0)
	_reticle = {"guard": best, "k": k}
	if best_d <= StealthTuning.TAKEDOWN_RANGE:
		cqc.start_takedown(best, player.creep < 0.4)


## Over a guard in the air. Gliding, the brackets find them; with the wings
## folded the drop is steered onto them, and the last couple of metres become
## an aerial takedown — as long as they have not looked up and seen you.
func _check_aerial() -> void:
	if not player.airborne() or not player.running:
		return
	var best: Guard = null
	var best_d := StealthTuning.AERIAL_RETICLE
	for g in guards:
		if g.state in [Guard.State.DOWN, Guard.State.BRAWL, Guard.State.RADIO]:
			continue
		var above := player.feet_y - g.y
		if above < 0.6 or above > 16.0:
			continue
		var d := player.pos.distance_to(g.pos)
		if d < best_d:
			best = g
			best_d = d
	var folded := player.mode == Infiltrator.Mode.FALL
	if best == null:
		if folded:
			player.home_to = null
		return
	var k := 1.0 - best_d / StealthTuning.AERIAL_RETICLE
	_reticle = {"guard": best, "k": k if folded else k * 0.6}
	if not folded:
		return
	player.home_to = best.pos
	if player.feet_y - best.y <= 2.0 + StealthTuning.AERIAL_REACH and best_d < 1.4:
		player.home_to = null
		cqc.start_aerial(best)


## Hanging under a lip with someone standing over it: pull down to tuck in
## tight, hold it there a moment, and the pull-down starts. It has to be
## asked for — arriving tucked by the swing is not enough.
func _check_hang(delta: float) -> void:
	if player.mode != Infiltrator.Mode.HANG or player.tight < 0.85 or player.anchor.is_empty() \
			or not thumb.down or thumb.vert < 0.3:
		_pull_t = 0.0
		return
	var a: Dictionary = player.anchor
	var edge: Vector2 = a["edge"]
	var deck_y: float = (a["deck"] as Dictionary)["y"]
	var best: Guard = null
	var best_d := StealthTuning.PULL_RANGE
	for g in guards:
		if g.state in [Guard.State.DOWN, Guard.State.BRAWL, Guard.State.RADIO]:
			continue
		if absf(g.y - deck_y) > 0.5:
			continue
		var d := g.pos.distance_to(edge)
		if d < best_d:
			best = g
			best_d = d
	if best == null:
		_pull_t = 0.0
		return
	_pull_t += delta
	_reticle = {"guard": best, "k": clampf(_pull_t / StealthTuning.PULL_HOLD, 0.0, 1.0)}
	if _pull_t >= StealthTuning.PULL_HOLD:
		_pull_t = 0.0
		cqc.start_pulldown(best, a)


func _on_cqc_finished(result: String, g: Guard) -> void:
	match result:
		"broke_free":
			_burst(g.feet(), 10.0, "thud", StealthTuning.COL_SUSPECT)
		"pull_failed":
			pass                     # she is on the radio: the fight is up to you now
		"takedown":
			stats["takedowns"] += 1
			if lure_charges < StealthTuning.LURE_MAX:
				lure_charges += 1
				hud.popup("+1 LURE", Color8(120, 230, 255))
		"brawl_won":
			stats["brawls"] += 1
			_burst(g.feet(), StealthTuning.THUD_NOISE, "thud", StealthTuning.COL_SUSPECT)
			hud.popup("LOUD — THEY HEARD THAT", StealthTuning.COL_SUSPECT)
		"brawl_lost":
			stats["brawls"] += 1
			armor -= 1
			hud.flash()
			shake = 1.0
			if g.pursuer:
				g.state = Guard.State.PURSUE
				cqc.cooldown = 1.4
			else:
				g.state = Guard.State.SUSPICIOUS
				g.suspicious_t = 6.0
				_lockdown()


# ---- lockdown, capture, the end -------------------------------------------------
func _lockdown() -> void:
	if lockdown:
		return
	lockdown = true
	lockdown_t = 0.0
	stats["lockdowns"] += 1
	level.close_door(section)
	sfx.loop("alarm", true, -12.0)
	sfx.play("door", 0.0)
	hud.popup("RED LOCKDOWN", StealthTuning.COL_ALERT)
	shake = 0.6
	# the section's guards converge on where you were
	for g in guards:
		if g.is_active() and int(g.spec.get("section", 0)) == section:
			g.hear(player.pos, "thud", player.feet_y + 1.0)
	if level.in_shaft(player.pos):
		# nobody follows you into the pipe: the decks are on alert until
		# they calm down, and that is all
		return
	# pursuit units come in behind you
	var prog := level.progress(player.pos)
	var branch := level.hall_at(player.pos)
	for i in StealthTuning.PURSUERS:
		var s := maxf(2.0, prog.x - StealthTuning.PURSUER_SPAWN_BACK - i * 2.5)
		var at := level.route_point(int(prog.y), s)
		if branch >= 4:
			# out of the intersection's doorway behind you
			var h: Dictionary = level.halls[branch]
			at = (h["origin"] as Vector2) + (h["dir"] as Vector2) * (2.0 + i * 2.5) \
				+ Vector2(-(h["dir"] as Vector2).y, (h["dir"] as Vector2).x) * (i * 2.0 - 1.0)
		var p := Guard.new()
		p.setup(level, {"pos": at, "facing": (player.pos - at).normalized()}, true)
		add_child(p)
		pursuers.append(p)


func _end_lockdown(silent: bool) -> void:
	if not lockdown:
		return
	lockdown = false
	level.open_doors()
	sfx.loop("alarm", false)
	for g in guards:
		g.stand_down()
	if not silent:
		hud.popup("LOCKDOWN LIFTED", Color8(90, 255, 190))
		sfx.play("door", -4.0, 1.2)


func _capture() -> void:
	screen = Screen.CAPTURED
	screen_t = 0.0
	hud.clear_popups()
	stats["captures"] += 1
	cqc.abort()
	sfx.play("fail", 0.0, 0.7)


func _complete() -> void:
	screen = Screen.COMPLETE
	screen_t = 0.0
	hud.clear_popups()
	player.running = false
	sfx.play("chime", 0.0, 0.8)
	sfx.loop("alarm", false)


func _rating() -> String:
	if stats["lockdowns"] == 0 and stats["captures"] == 0 and stats["brawls"] == 0 \
			and stats["noticed"] == 0:
		return "GHOST"
	if stats["lockdowns"] == 0 and stats["captures"] == 0:
		return "SHADOW"
	if stats["captures"] == 0:
		return "OPERATIVE"
	return "BLOWN COVER"


# ---- time and camera --------------------------------------------------------------
func _time_scale() -> void:
	var want := cqc.want_scale if screen == Screen.PLAY else 1.0
	if screen == Screen.PLAY and not cqc.active:
		want = minf(want, _hub_scale())
	if cqc.hitstop > 0.0:
		Engine.time_scale = 0.02
	else:
		var cur := maxf(Engine.time_scale, StealthTuning.BULLET_TIME)
		Engine.time_scale = move_toward(cur, want, real_dt / StealthTuning.TIME_RAMP)
	var slow := clampf(inverse_lerp(1.0, StealthTuning.BULLET_TIME, Engine.time_scale), 0.0, 1.0)
	AudioServer.playback_speed_scale = lerpf(1.0, 0.72, slow)


## The intersection's slow motion: the world winds down with the somersault's
## last nine metres, holds in bullet time while she hangs, and comes back up
## as she takes a way.
func _hub_scale() -> float:
	if _unslow_t >= 0.0:
		_unslow_t += real_dt
		if _unslow_t >= StealthTuning.LEAP_UNSLOW:
			_unslow_t = -1.0
			return 1.0
		return lerpf(StealthTuning.BULLET_TIME, 1.0, smoothstep(0.0, 1.0, _unslow_t / StealthTuning.LEAP_UNSLOW))
	match hub_phase:
		HubPhase.ENTER:
			var k := clampf((1.0 - _leap_s) * _span / StealthTuning.ENTRY_SLOW_FROM, 0.0, 1.0)
			return lerpf(StealthTuning.BULLET_TIME, 1.0, k * k)
		HubPhase.HOVER:
			return StealthTuning.BULLET_TIME
	return 1.0


func _snap_camera() -> void:
	_cam_fwd = player.heading
	var t := _chase_view(true)
	_cam_pos = t.origin
	camera.global_transform = t


## Elevated chase: steep, well behind, aiming ahead of the runner so the floor
## in front — where every threat is painted — fills the frame above the thumb.
## Off its feet in the shaft the body asks for its own view (_air_view).
func _chase_view(snap: bool = false) -> Transform3D:
	var p := player.world_pos()
	if not snap:
		_cam_fwd = _cam_fwd.slerp(player.heading, clampf(real_dt * 2.6, 0.0, 1.0)).normalized()
	var air := _air_view()
	if not air.is_empty():
		var at: Vector3 = level.cam_clamp(air["at"], player.pos)
		var rate: float = air["rate"]
		if snap:
			_cam_pos = at
			_cam_look = air["look"]
		else:
			_cam_pos = _cam_pos.lerp(at, clampf(real_dt * rate, 0.0, 1.0))
			_cam_look = _cam_look.lerp(air["look"], clampf(real_dt * rate * 1.4, 0.0, 1.0))
		var from := player.head() + Vector3.UP * 0.3
		var tb := level.camera_block(from, _cam_pos)
		var lens := from.lerp(_cam_pos, maxf(tb - 0.04, 0.15)) if tb < 1.0 else _cam_pos
		return Transform3D(Basis.IDENTITY, lens).looking_at(_cam_look, Vector3.UP)
	# creeping up to a blind corner swings the view round it
	var peek: Variant = level.peek_at(player.pos)
	var want_peek := 0.0
	if peek != null:
		_peek_point = peek
		want_peek = smoothstep(0.3, 0.9, player.creep)
	_peek_k = move_toward(_peek_k, want_peek, real_dt * 1.6)
	var fwd := _cam_fwd
	var look := p + Vector3(fwd.x, 0, fwd.y) * StealthTuning.CAM_LOOK_AHEAD \
		+ Vector3.UP * StealthTuning.CAM_LOOK_UP
	if _peek_k > 0.0:
		var to := (_peek_point - player.pos).normalized()
		var k := _peek_k * _peek_k * (3.0 - 2.0 * _peek_k)
		fwd = fwd.slerp(to, k * 0.45).normalized()
		look = look.lerp(Vector3(_peek_point.x, p.y + StealthTuning.CAM_LOOK_UP, _peek_point.y), k * 0.4)
	var pitch := deg_to_rad(StealthTuning.CAM_PITCH_DEG)
	var want := look + Vector3(-fwd.x, 0, -fwd.y) * cos(pitch) * StealthTuning.CAM_DIST \
		+ Vector3.UP * sin(pitch) * StealthTuning.CAM_DIST
	want = level.cam_clamp(want, player.pos)
	# and under the second gallery, whatever the runner is standing on
	if not level.in_shaft(player.pos):
		want.y = minf(want.y, HallKit.DECK_YS[1] - 0.9)
	if snap:
		_cam_pos = want
		_cam_look = look
	else:
		_cam_pos = _cam_pos.lerp(want, clampf(real_dt * 5.0, 0.0, 1.0))
		_cam_look = _cam_look.lerp(look, clampf(real_dt * 7.0, 0.0, 1.0))
	# never inside a container or the machine: slide in along the line to the
	# runner's head until the lens is clear of it
	var eye := player.head() + Vector3.UP * 0.4
	var t := level.camera_block(eye, _cam_pos)
	var cam := eye.lerp(_cam_pos, maxf(t - 0.04, 0.12)) if t < 1.0 else _cam_pos
	return Transform3D(Basis.IDENTITY, cam).looking_at(_cam_look, Vector3.UP)


## Where the camera wants to be for a body that is not on its feet: behind
## and above a glider looking down its line of flight; over a fall looking
## at the landing; low behind an aim looking up the hook; behind the reel
## along the line; and out in the shaft looking back at a hang. Empty on foot.
func _air_view() -> Dictionary:
	var p := player.world_pos()
	var f := Vector3(player.heading.x, 0, player.heading.y)
	match player.mode:
		Infiltrator.Mode.GLIDE:
			var at := p - f * 6.5 + Vector3.UP * (3.0 + 1.5 * player.dive)
			var look := p + f * 5.0 + Vector3.DOWN * (1.8 + 2.5 * player.dive)
			return {"at": at, "look": look, "rate": 3.2}
		Infiltrator.Mode.FALL:
			var at := p - f * 5.0 + Vector3.UP * 6.0
			var look := p + f * 1.5 + Vector3.DOWN * 6.0
			return {"at": at, "look": look, "rate": 3.6}
		Infiltrator.Mode.AIM:
			var fl := Vector3(player.facing.x, 0, player.facing.y)
			var side := fl.cross(Vector3.UP).normalized()
			var target := p + fl * 4.0 + Vector3.UP * 6.0
			if not player.anchor.is_empty():
				target = player.anchor["pos"]
			var at := p - fl * 3.8 + side * 1.2 + Vector3.UP * 1.3
			var look := (p + Vector3.UP * 1.4).lerp(target, 0.6)
			return {"at": at, "look": look, "rate": 4.0}
		Infiltrator.Mode.ZIP:
			var target: Vector3 = player.anchor["pos"]
			var hand := player.hand_point()
			var dir := (target - hand).normalized()
			var side := dir.cross(Vector3.UP).normalized()
			if side.length() < 0.1:
				side = Vector3(f.z, 0, -f.x)
			var at := hand - dir * 4.2 + side * 1.3 + Vector3.DOWN * 0.4
			return {"at": at, "look": target, "rate": 5.0}
		Infiltrator.Mode.HANG, Infiltrator.Mode.MANTLE:
			if player.anchor.is_empty():
				return {}
			var hand: Vector3 = player.anchor["pos"]
			var out: Vector2 = player.anchor["out"]
			var o := Vector3(out.x, 0, out.y)
			var side := o.cross(Vector3.UP).normalized()
			var at := hand + o * 5.0 + side * 1.8 + Vector3.DOWN * 1.2
			var look := hand + Vector3.UP * 0.3 - o * 0.6
			return {"at": at, "look": look, "rate": 3.6}
	return {}


## The snap-hook made visible: while aiming, an arc to every anchor in reach,
## the marked one bright; on the line, the line itself.
func _draw_hook() -> void:
	_line_mesh.clear_surfaces()
	if not player.on_line() or player.anchor.is_empty():
		return
	var cam := camera.global_position
	_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if player.mode == Infiltrator.Mode.AIM:
		var from := player.world_pos() + Vector3.UP * 1.35
		for c in player.aim_list:
			var a: Dictionary = c["anchor"]
			var at: Vector3 = a["pos"]
			var sel := is_same(a, player.anchor)
			var mid := (from + at) * 0.5 + Vector3.UP * from.distance_to(at) * 0.12
			var pts := Cqc._bezier(from, mid, at, 16)
			if sel:
				_ribbon(pts, cam, 0.06, StealthTuning.COL_PROMPT, 0.95, fmod(thumb.clock * 1.4, 1.0))
			else:
				_ribbon(pts, cam, 0.025, Color(1, 1, 1), 0.3, -1.0)
	else:
		var pts := PackedVector3Array([player.hand_point(), player.anchor["pos"]])
		_ribbon(pts, cam, 0.03, Color8(230, 240, 255), 0.85, -1.0)
	_line_mesh.surface_end()


## A camera-facing strip along `pts`, with a travelling glint at `u` (< 0: none).
func _ribbon(pts: PackedVector3Array, cam: Vector3, width: float, col: Color, alpha: float,
		u: float) -> void:
	var n := pts.size()
	var sides: Array = []
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var v := (cam - pts[i]).normalized()
		sides.append(t.cross(v).normalized() * width * 0.5)
	for i in n - 1:
		var c0 := _glint(col, alpha, float(i) / (n - 1), u)
		var c1 := _glint(col, alpha, float(i + 1) / (n - 1), u)
		var a0: Vector3 = pts[i] - sides[i]
		var b0: Vector3 = pts[i] + sides[i]
		var a1: Vector3 = pts[i + 1] - sides[i + 1]
		var b1: Vector3 = pts[i + 1] + sides[i + 1]
		for v in [[a0, c0], [b0, c0], [b1, c1], [a0, c0], [b1, c1], [a1, c1]]:
			_line_mesh.surface_set_color(v[1])
			_line_mesh.surface_add_vertex(v[0])


func _glint(col: Color, alpha: float, at: float, u: float) -> Color:
	var g := 0.0 if u < 0.0 else clampf(1.0 - absf(at - u) / 0.15, 0.0, 1.0)
	var c := col.lerp(Color.WHITE, g * 0.8)
	c.a = alpha * (0.6 + 0.4 * g)
	return c


func _update_camera(_delta: float) -> void:
	var t: Transform3D
	var k := 0.0
	if hub_phase != HubPhase.NONE:
		t = _cam_xf
	else:
		t = _chase_view()
		k = cqc.ots * cqc.ots * (3.0 - 2.0 * cqc.ots)
		if k > 0.0 and cqc.guard != null:
			t = t.interpolate_with(cqc.ots_view(), k)
	shake = maxf(0.0, shake - real_dt * 1.8)
	var s := shake * 0.12 + cqc.punch * 0.03
	if s > 0.0:
		t.origin += Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))
	camera.global_transform = t
	var base_fov := StealthTuning.CAM_FOV + (6.0 if player.airborne() else 0.0) \
		+ 6.0 * player.boost
	base_fov = lerpf(base_fov, StealthTuning.HUB_FOV, _hub_view)
	_fov = lerpf(_fov, base_fov, clampf(real_dt * 3.0, 0.0, 1.0))
	camera.fov = lerpf(_fov, StealthTuning.OTS_FOV, k) - cqc.punch * 4.0

	_palette(clampf(real_dt * 1.5, 0.0, 1.0))


## Each hall keeps the runner's palette for its variant — the air, the fog and
## the light on the bodies — and walking through a door crossfades to the next.
## In a lockdown everything pulses red.
func _palette(k: float) -> void:
	var i := level.hall_at(player.pos)
	if i >= 0:
		_hall = i
	var dark: Color
	var strip: Color
	var fog_end := StealthTuning.FOG_END
	var fog_begin := StealthTuning.FOG_BEGIN
	if hub_phase == HubPhase.ENTER or hub_phase == HubPhase.HOVER:
		# the runner's chamber air: the haze pushed back, the far doorways clear
		fog_end = 115.0
		fog_begin = 45.0
	if i < 0 and level.in_shaft(player.pos):
		# the pipe: furnace orange down at the fan, sky blue up toward the top
		var hk := clampf((player.feet_y - WellShaft.BOTTOM) / (WellShaft.ROOF - WellShaft.BOTTOM), 0.0, 1.0)
		dark = Color8(20, 10, 7).lerp(Color8(7, 11, 20), hk)
		strip = Color8(255, 120, 60).lerp(Color8(120, 205, 255), smoothstep(0.25, 0.75, hk))
		fog_end = maxf(fog_end, 130.0)
	elif _hall >= 0:
		var v: Dictionary = Tuning.VARIANTS[int(level.halls[_hall]["variant"])]
		dark = v["dark"]
		strip = v["strip"]
	else:
		return
	env.fog_depth_end = lerpf(env.fog_depth_end, fog_end, maxf(k, clampf(real_dt, 0.0, 1.0)))
	env.fog_depth_begin = lerpf(env.fog_depth_begin, fog_begin, maxf(k, clampf(real_dt * 0.8, 0.0, 1.0)))
	var fog := dark.lerp(strip, 0.18)
	var amb := Color8(96, 106, 128).lerp(strip, 0.3)
	_ambient = _ambient.lerp(amb, k)
	env.background_color = env.background_color.lerp(dark, k)
	if lockdown:
		var pulse := 0.5 + 0.5 * sin(stats["time"] * 7.0)
		env.ambient_light_color = _ambient.lerp(Color8(200, 30, 20), 0.35 + 0.3 * pulse)
		env.fog_light_color = fog.lerp(Color8(120, 10, 6), 0.3 + 0.25 * pulse)
	else:
		env.ambient_light_color = env.ambient_light_color.lerp(_ambient, maxf(k, clampf(real_dt * 3.0, 0.0, 1.0)))
		env.fog_light_color = env.fog_light_color.lerp(fog, maxf(k, clampf(real_dt * 3.0, 0.0, 1.0)))


func _update_hud() -> void:
	var state := {
		"section": level.sections[section]["name"],
		"progress": _progress(),
		"lures": lure_charges,
		"regen": regen_t / StealthTuning.LURE_REGEN,
		"armor": armor,
		"lockdown": lockdown,
	}
	match screen:
		Screen.INTRO:
			state["screen"] = "intro"
		Screen.CAPTURED:
			state["screen"] = "captured"
		Screen.COMPLETE:
			state["screen"] = "complete"
			state["stats"] = {"rating": _rating(), "goal": goal_name, "rows": [
				["TIME", "%d:%02d" % [int(stats["time"]) / 60, int(stats["time"]) % 60]],
				["TAKEDOWNS", str(stats["takedowns"])],
				["BRAWLS", str(stats["brawls"])],
				["CLOSE SHAVES", str(stats["shaves"])],
				["LURES THROWN", str(stats["lures"])],
				["NOTICED", str(stats["noticed"])],
				["LOCKDOWNS", str(stats["lockdowns"])],
				["CAPTURED", str(stats["captures"])],
			]}

	# the overall alert chip
	var chip := ["", Color.WHITE]
	var worst := 0
	for g in guards + pursuers:
		if g.state == Guard.State.RADIO:
			worst = maxi(worst, 2)
		elif g.state == Guard.State.SUSPICIOUS:
			worst = maxi(worst, 1)
	for c in cams:
		if c.state == SecCamera.State.ALARM:
			worst = maxi(worst, 2)
		elif c.state == SecCamera.State.SUSPICIOUS:
			worst = maxi(worst, 1)
	if lockdown:
		chip = ["RED LOCKDOWN", StealthTuning.COL_ALERT, true]
	elif worst == 2:
		chip = ["SPOTTED — RADIO", StealthTuning.COL_ALERT, true]
	elif worst == 1:
		chip = ["SUSPICIOUS", StealthTuning.COL_SUSPECT]
	state["chip"] = chip

	# heads up: what each nearby watcher is thinking
	var markers: Array = []
	for g in guards + pursuers:
		if g.state == Guard.State.DOWN or g.feet().distance_to(player.world_pos()) > 32.0:
			continue
		var m := {}
		match g.state:
			Guard.State.SUSPICIOUS:
				m = {"glyph": "?", "color": StealthTuning.COL_SUSPECT}
			Guard.State.RADIO:
				m = {"glyph": "!", "color": StealthTuning.COL_ALERT,
					"ring": g.radio_t / StealthTuning.RADIO_WINDUP}
			Guard.State.PURSUE:
				m = {"glyph": "!", "color": StealthTuning.COL_ALERT}
			Guard.State.UNAWARE:
				if g.awareness > 0.04:
					var c := StealthTuning.COL_SUSPECT
					c.a = clampf(g.awareness / StealthTuning.AWARE_SUSPECT, 0.25, 1.0)
					m = {"glyph": "?", "color": c}
		if m.is_empty():
			continue
		var top := Vector3(g.pos.x, g.y + 2.4, g.pos.y)
		m["at"] = camera.unproject_position(top)
		m["front"] = not camera.is_position_behind(top)
		markers.append(m)
	for c in cams:
		var m := {}
		match c.state:
			SecCamera.State.SUSPICIOUS:
				m = {"glyph": "?", "color": StealthTuning.COL_SUSPECT}
			SecCamera.State.ALARM:
				m = {"glyph": "!", "color": StealthTuning.COL_ALERT,
					"ring": c.alarm_t / StealthTuning.RADIO_WINDUP}
			SecCamera.State.DISABLED:
				m = {"glyph": "EMP", "color": Color8(120, 200, 255)}
		if m.is_empty() or c.global_position.distance_to(player.world_pos()) > 30.0:
			continue
		var top := c.global_position + Vector3.UP * 0.5
		m["at"] = camera.unproject_position(top)
		m["front"] = not camera.is_position_behind(top)
		markers.append(m)
	state["markers"] = markers

	if not _reticle.is_empty():
		var g: Guard = _reticle["guard"]
		state["reticle"] = {"at": camera.unproject_position(g.chest()), "k": _reticle["k"]}

	if screen == Screen.PLAY and player.running and surface != "concrete" and not cqc.active:
		var spec: Dictionary = StealthTuning.SURFACES[surface]
		var loud := float(spec["mult"]) > 1.0
		var label: String = spec["label"] + ("  LOUD" if loud else "  QUIET")
		var col := StealthTuning.COL_SUSPECT if loud else Color8(150, 255, 160)
		if loud and player.creep > 0.85:
			label = spec["label"] + "  (CREEPING)"
			col = Color8(150, 255, 160)
		state["surface"] = {"at": camera.unproject_position(player.world_pos()), "label": label,
			"color": col}

	if cqc.active:
		state["cqc"] = {"label": cqc.label(), "anchor": cqc.anchor_screen(), "left": cqc.remaining()}
	elif thumb.down and screen == Screen.PLAY:
		state["thumb"] = {"pos": thumb.pos,
			"creep": thumb.creep if player.mode == Infiltrator.Mode.GROUND else 0.0,
			"vert": thumb.vert if player.mode in [Infiltrator.Mode.GLIDE, Infiltrator.Mode.ZIP,
				Infiltrator.Mode.HANG] else 0.0}

	if screen == Screen.PLAY and not cqc.active:
		_hub_hud(state)
		_shaft_hud(state)
	if section == WellShaft.SKY and level.shaft.in_pipe(player.pos, player.feet_y):
		state["section"] = level.exit_info(4 if level.shaft.route == "up" else 5)["name"]
	hud.push(state, real_dt)


## How far along: the halls to the intersection, then whichever way you took
## to the next one — a pipe by height, a hall by length.
func _progress() -> float:
	var span := 50.0
	var total := level.total_length() + span
	if screen == Screen.COMPLETE:
		return 1.0
	var i := level.hall_at(player.pos)
	if i >= 4:
		var h: Dictionary = level.halls[i]
		var along := (player.pos - (h["origin"] as Vector2)).dot(h["dir"]) / float(h["length"])
		return (level.total_length() + clampf(along, 0.0, 1.0) * span) / total
	if level.in_shaft(player.pos):
		var k := clampf(-player.feet_y / -WellShaft.BOTTOM, 0.0, 1.0) if player.feet_y < 0.0 \
			else clampf(player.feet_y / WellShaft.ROOF, 0.0, 1.0)
		return (level.total_length() + k * span) / total
	return level.progress(player.pos).x / total


## The intersection's read-outs while she hangs: a tag on every way out, the
## locked one bright, and what to do.
func _hub_hud(state: Dictionary) -> void:
	if hub_phase != HubPhase.HOVER or _final:
		return
	var tags: Array = []
	for face in Hub.FACES.size():
		if face == _hub.entry_face:
			continue
		var at := level.exit_point(face)
		if camera.is_position_behind(at):
			continue
		var info := level.exit_info(face)
		tags.append({"at": camera.unproject_position(at), "text": info["name"], "sel": face == _locked,
			"color": info["color"]})
	var hub := {"tags": tags}
	if _locked >= 0:
		var info := level.exit_info(_locked)
		hub["label"] = "%s  -  %s" % [info["label"], info["name"]]
		hub["sub"] = "TAP TO GO  -  DRAG TO LOOK"
		hub["color"] = info["color"]
	else:
		hub["sub"] = "DRAG TO LOOK AROUND"
	state["hub"] = hub


## The pipes' read-outs: what the thumb does in this mode; the hook's
## target; the next place to make for; the height.
func _shaft_hud(state: Dictionary) -> void:
	if hub_phase != HubPhase.NONE or level.shaft == null \
			or not level.shaft.in_pipe(player.pos, player.feet_y):
		return
	state["alt"] = "%+d M" % int(round(player.feet_y))
	var hint := ["", ""]
	var col := Color8(120, 255, 200)
	var gold := Color8(255, 210, 90)
	match player.mode:
		Infiltrator.Mode.GLIDE:
			hint = ["GLIDE", "DRAG UP: DIVE   DOWN: FLARE   LIFT: FOLD"]
			if player.dive > 0.5:
				hint[0] = "DIVE"
			elif player.flare > 0.5:
				hint[0] = "FLARE"
			var below := level.floor_below(player.pos, player.feet_y)
			if level.shaft.thermal_at(player.pos, player.feet_y):
				hint[1] = "THERMAL  -  TAP: UPDRAFT"
			elif below > WellShaft.BOTTOM and player.feet_y - below < 5.0:
				hint = ["OVER A DECK", "LIFT: FOLD AND SET DOWN"]
			elif level.shaft.fan_blocks(player.pos, player.feet_y):
				hint = ["FAN BLAST", "SET DOWN ON THE BRIDGE AND CUT THE BREAKER"]
				col = StealthTuning.COL_SUSPECT
		Infiltrator.Mode.FALL:
			hint = ["WINGS FOLDED", "TOUCH: OPEN THEM"]
			if player.auto_opening():
				hint = ["DOWN THE WELL", "THE WINGS OPEN ONCE CLEAR"]
			elif player.home_to != null:
				hint[0] = "DROPPING ON HER"
			col = Color(1, 1, 1, 0.85)
		Infiltrator.Mode.AIM:
			hint = ["SNAP-HOOK LOCKED", "TAP OR LIFT: FIRE"]
			col = gold
		Infiltrator.Mode.ZIP:
			hint = ["BRAKE" if player.braking else "ZIP", "PULL DOWN: BRAKE   TAP: MAGNET LURE"]
			col = gold
		Infiltrator.Mode.HANG:
			if _guard_over_lip() != null:
				hint = ["SENTRY OVERHEAD", "HOLD + PULL DOWN: PULL HER OVER   LIFT: CLIMB"]
				col = StealthTuning.COL_PROMPT
			elif player.tight > 0.85:
				hint = ["HIDDEN UNDER THE LIP", "LIFT: CLIMB UP   HOLD: STAY TUCKED"]
				col = Color8(150, 255, 140)
			else:
				hint = ["HANGING IN VIEW", "HOLD: TUCK IN   LIFT: CLIMB UP"]
				col = StealthTuning.COL_SUSPECT
		Infiltrator.Mode.GROUND:
			var d := level.shaft.deck_at(player.pos, player.feet_y)
			var name: String = d.get("name", "")
			var pad := level.shaft.pad_at(player.pos, player.feet_y)
			if not pad.is_empty() and (pad["anchor"] as Dictionary)["locked"]:
				hint = ["ANCHOR LOCKED", "THE CONSOLE UNLOCKS IT"]
				col = StealthTuning.COL_SUSPECT
			elif name == "C1":
				hint = ["", "THROUGH THE HATCH: DROP ON HER"]
				col = Color(1, 1, 1, 0.8)
	if hint[0] != "" or hint[1] != "":
		state["hint"] = {"title": hint[0], "sub": hint[1], "color": col}
	if player.mode == Infiltrator.Mode.AIM:
		var marks: Array = []
		for c in player.aim_list:
			var a: Dictionary = c["anchor"]
			var at: Vector3 = a["pos"]
			if camera.is_position_behind(at):
				continue
			marks.append({"at": camera.unproject_position(at), "sel": is_same(a, player.anchor)})
		state["aim"] = marks
	# where to make for next, unless the body is busy on the line
	if player.mode in [Infiltrator.Mode.GROUND, Infiltrator.Mode.GLIDE, Infiltrator.Mode.FALL]:
		var o := level.shaft.objective(player.pos, player.feet_y)
		if not o.is_empty():
			var at: Vector3 = o["at"]
			state["next"] = {"at": camera.unproject_position(at), "front": not camera.is_position_behind(at),
				"label": o["label"], "dist": int(round(at.distance_to(player.world_pos()))),
				"color": gold if o["way"] == "up" else Color8(120, 255, 200)}


## The guard standing over the lip you hang from, if there is one.
func _guard_over_lip() -> Guard:
	if player.mode != Infiltrator.Mode.HANG or player.anchor.is_empty():
		return null
	var a: Dictionary = player.anchor
	var edge: Vector2 = a["edge"]
	var deck_y: float = (a["deck"] as Dictionary)["y"]
	for g in guards:
		if g.state in [Guard.State.DOWN, Guard.State.BRAWL]:
			continue
		if absf(g.y - deck_y) <= 0.5 and g.pos.distance_to(edge) < StealthTuning.PULL_RANGE:
			return g
	return null
