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


func _ready() -> void:
	randomize()
	_build_world()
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

	sfx.loop("hum", true, -22.0)


# ---- runs and checkpoints ------------------------------------------------------
func _full_restart() -> void:
	stats = {"time": 0.0, "takedowns": 0, "brawls": 0, "shaves": 0, "lures": 0,
		"noticed": 0, "lockdowns": 0, "captures": 0}
	lure_charges = StealthTuning.LURE_MAX
	checkpoint = 0
	for g in guards:
		g.reset()
	for c in cams:
		c.reset()
	_restart_at(0)
	screen = Screen.INTRO
	screen_t = 0.0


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
	thumb.reset()
	_snap_camera()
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
			if not player.running:
				player.running = true
				_swallow_tap = true


func _on_tap(_at: Vector2) -> void:
	if _swallow_tap:
		_swallow_tap = false
		return
	if screen != Screen.PLAY or cqc.active or not player.running:
		return
	if lure_charges <= 0:
		hud.popup("NO LURES", Color(1, 1, 1, 0.6))
		return
	lure_charges -= 1
	stats["lures"] += 1
	var l := Lure.new()
	l.throw(level, player.pos, player.facing, player.feet_y + 1.1)
	add_child(l)
	lures.append(l)
	sfx.play("whoosh", -8.0, 1.4)


func _on_release() -> void:
	if _swallow_tap:
		_swallow_tap = false
		return
	if screen != Screen.PLAY or cqc.active:
		return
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
	if not cqc.active:
		player.move(delta, steer, thumb.creep if thumb.down else 0.0)
		var wire: Variant = player.laser_contact()
		if wire != null and float(wire["cooldown"]) <= 0.0:
			_trip(wire)

	# 2. noise
	_make_noise(delta)

	# 3. perceive and think
	var head := player.head()
	for g in guards:
		if not (cqc.active and g == cqc.guard):
			_note(g.perceive(delta, head), g.pos)
		if g.think(delta, player.pos) == "radio":
			_lockdown()
		g.animate(delta, real_dt)
		_shave(g, g.cone, g.state == Guard.State.UNAWARE, g.awareness)
	for p in pursuers:
		p.think(delta, player.pos)
		p.animate(delta, real_dt)
	for c in cams:
		_note(c.perceive(delta, head), Vector2(c.global_position.x, c.global_position.z))
		if c.think(delta) == "radio":
			_lockdown()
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
	if not cqc.active and cqc.cooldown <= 0.0:
		_check_cqc()
	cqc.step(delta, real_dt)
	player.animate(delta, real_dt)

	# 6. lockdown, progress, the end
	if lockdown:
		lockdown_t += delta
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
		hud.popup("CHECKPOINT", Color8(90, 255, 190))
		sfx.play("chime", -10.0, 0.8)
	if armor <= 0 and not cqc.active:
		_capture()
	elif level.goal.has_point(player.pos) and not lockdown:
		_complete()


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
			var d := g.pos.distance_to(player.pos)
			var reach := noise_r
			if d < reach and Level.segment_blocked(player.head(), g.head(), g.cone.occluders):
				reach *= 0.6        # muffled by whatever stands between
			if d < reach and g.state == Guard.State.UNAWARE:
				if g.hear(player.pos, "step"):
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


## A noise burst at a point: every active guard inside `radius` comes to look.
func _burst(at: Vector2, radius: float, kind: String, color: Color) -> void:
	for g in guards:
		if g.is_active() and g.pos.distance_to(at) <= radius:
			g.hear(at, kind)
	_spawn_ring(Vector3(at.x, level.floor_y(at) + 0.06, at.y), radius, color, 0.6)


func _trip(wire: Dictionary) -> void:
	wire["cooldown"] = 3.0
	var a: Vector2 = wire["a"]
	var b: Vector2 = wire["b"]
	var at := (a + b) * 0.5
	at = Vector2(clampf(player.pos.x, minf(a.x, b.x), maxf(a.x, b.x)),
		clampf(player.pos.y, minf(a.y, b.y), maxf(a.y, b.y)))
	_burst(at, StealthTuning.LASER_NOISE, "laser", StealthTuning.COL_ALERT)
	hud.popup("SENSOR TRIPPED", StealthTuning.COL_ALERT)
	sfx.play("alarm", -6.0)
	stats["noticed"] += 1


func _step_lures(delta: float) -> void:
	for l in lures.duplicate():
		for e in l.step(delta, cams):
			var at: Vector2 = e["at"]
			if e["type"] == "clank":
				sfx.play("clank", -6.0, 0.9 + randf() * 0.2)
				_burst(at, StealthTuning.LURE_NOISE, "lure", StealthTuning.COL_SUSPECT)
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
	if player.vaulting or player.knock_t > 0.0 or not player.running:
		return
	if player.feet_y > 0.6:
		return                          # up on the gallery: nobody to reach
	var best: Guard = null
	var best_d := INF
	for g in guards + pursuers:
		if g.state == Guard.State.DOWN or g.state == Guard.State.BRAWL:
			continue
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


func _on_cqc_finished(result: String, g: Guard) -> void:
	match result:
		"broke_free":
			_burst(g.pos, 10.0, "thud", StealthTuning.COL_SUSPECT)
		"takedown":
			stats["takedowns"] += 1
			if lure_charges < StealthTuning.LURE_MAX:
				lure_charges += 1
				hud.popup("+1 LURE", Color8(120, 230, 255))
		"brawl_won":
			stats["brawls"] += 1
			_burst(g.pos, StealthTuning.THUD_NOISE, "thud", StealthTuning.COL_SUSPECT)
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
			g.hear(player.pos, "thud")
	# pursuit units come in behind you
	var prog := level.progress(player.pos)
	for i in StealthTuning.PURSUERS:
		var s := maxf(2.0, prog.x - StealthTuning.PURSUER_SPAWN_BACK - i * 2.5)
		var at := level.route_point(int(prog.y), s)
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
	if cqc.hitstop > 0.0:
		Engine.time_scale = 0.02
	else:
		var cur := maxf(Engine.time_scale, StealthTuning.BULLET_TIME)
		Engine.time_scale = move_toward(cur, want, real_dt / StealthTuning.TIME_RAMP)
	var slow := clampf(inverse_lerp(1.0, StealthTuning.BULLET_TIME, Engine.time_scale), 0.0, 1.0)
	AudioServer.playback_speed_scale = lerpf(1.0, 0.72, slow)


func _snap_camera() -> void:
	_cam_fwd = player.heading
	var t := _chase_view(true)
	_cam_pos = t.origin
	camera.global_transform = t


## Elevated chase: steep, well behind, aiming ahead of the runner so the floor
## in front — where every threat is painted — fills the frame above the thumb.
func _chase_view(snap: bool = false) -> Transform3D:
	var p := player.world_pos()
	if not snap:
		_cam_fwd = _cam_fwd.slerp(player.heading, clampf(real_dt * 2.6, 0.0, 1.0)).normalized()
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


func _update_camera(_delta: float) -> void:
	var t := _chase_view()
	var k := cqc.ots * cqc.ots * (3.0 - 2.0 * cqc.ots)
	if k > 0.0 and cqc.guard != null:
		t = t.interpolate_with(cqc.ots_view(), k)
	shake = maxf(0.0, shake - real_dt * 1.8)
	var s := shake * 0.12 + cqc.punch * 0.03
	if s > 0.0:
		t.origin += Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))
	camera.global_transform = t
	camera.fov = lerpf(StealthTuning.CAM_FOV, StealthTuning.OTS_FOV, k) - cqc.punch * 4.0

	_palette(clampf(real_dt * 1.5, 0.0, 1.0))


## Each hall keeps the runner's palette for its variant — the air, the fog and
## the light on the bodies — and walking through a door crossfades to the next.
## In a lockdown everything pulses red.
func _palette(k: float) -> void:
	var i := level.hall_at(player.pos)
	if i >= 0:
		_hall = i
	if _hall < 0:
		return
	var v: Dictionary = Tuning.VARIANTS[int(level.halls[_hall]["variant"])]
	var dark: Color = v["dark"]
	var strip: Color = v["strip"]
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
		"progress": level.progress(player.pos).x / level.total_length(),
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
			state["stats"] = {"rating": _rating(), "rows": [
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
		if g.state == Guard.State.DOWN or g.pos.distance_to(player.pos) > 32.0:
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
		var top := Vector3(g.pos.x, 2.4, g.pos.y)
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
		state["thumb"] = {"pos": thumb.pos, "creep": thumb.creep}
	hud.push(state, real_dt)
