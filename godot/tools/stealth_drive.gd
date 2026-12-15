extends Node
## Dev harness: play the infiltration slice with a scripted thumb.
##
## Every gesture goes through Input.parse_input_event, so it takes the same
## path a finger on a phone does — window coordinates in, the stretch
## transform, Thumb's recogniser — and nothing reaches into the game's state
## to fake an input. Scripts are chosen with SCRIPT=name; frames land in OUT.
##
##   SCRIPT=intro OUT=/tmp/x godot --path godot --fixed-fps 30 res://tools/stealth_drive.tscn

var game: Node3D
var out := "/tmp/claude-0/stealth"
var _scale := 1.0
var _at := Vector2.ZERO
var _frame := 0
var _record := ""
var _every := 1


func _ready() -> void:
	if OS.get_environment("OUT") != "":
		out = OS.get_environment("OUT")
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://scenes/infiltration.tscn").instantiate()
	add_child(game)
	await _wait(3)
	_scale = float(get_window().size.x) / float(get_tree().root.content_scale_size.x)
	var which := OS.get_environment("SCRIPT")
	if which == "":
		which = "intro"
	await call("_script_" + which)
	get_tree().quit()


# ---- the thumb ----------------------------------------------------------------
func press(at: Vector2) -> void:
	_at = at
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = true
	e.position = at * _scale
	Input.parse_input_event(e)


func lift() -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = false
	e.position = _at * _scale
	Input.parse_input_event(e)


func move_to(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = at * _scale
	e.relative = (at - _at) * _scale
	_at = at
	Input.parse_input_event(e)


## Drag smoothly to `at` over `frames` frames.
func glide(at: Vector2, frames: int) -> void:
	var from := _at
	for i in frames:
		move_to(from.lerp(at, float(i + 1) / frames))
		await get_tree().process_frame


func tap(at: Vector2) -> void:
	press(at)
	await _wait(2)
	lift()
	await _wait(1)


func swipe(from: Vector2, to: Vector2, frames: int = 4) -> void:
	press(from)
	await get_tree().process_frame
	await glide(to, frames)
	lift()
	await get_tree().process_frame


# ---- recording ---------------------------------------------------------------------
func shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func record(name: String, every: int = 1) -> void:
	_record = name
	_frame = 0
	_every = every


func stop() -> void:
	_record = ""


func _process(_delta: float) -> void:
	if _record != "":
		if _frame % _every == 0:
			get_viewport().get_texture().get_image().save_png(
				"%s/%s_%04d.png" % [out, _record, _frame / _every])
		_frame += 1


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func log_state(tag: String) -> void:
	var p = game.player
	print("%s t=%.2f pos=(%.1f,%.1f) y=%.2f head=(%.2f,%.2f) spd=%.2f creep=%.2f sec=%d lures=%d armor=%d lock=%s cqc=%s noise=%.2f" % [
		tag, game.stats["time"], p.pos.x, p.pos.y, p.feet_y, p.heading.x, p.heading.y, p.speed,
		p.creep, game.section, game.lure_charges, game.armor, str(game.lockdown),
		str(game.cqc.active), game.noise_r])


# ---- a pilot: closes the loop on the player's position, through the thumb -------
const ANCHOR := Vector2(90, 250)
var _creep_px := 0.0

## Hold the thumb down at the anchor (a fresh grip).
func grip() -> void:
	press(ANCHOR)
	_creep_px = 0.0
	await get_tree().process_frame


## One frame of steering toward `target` on the deck, at stance `creep`.
func pilot_frame(target: Vector2, creep: float) -> void:
	var p = game.player
	var err: float = (target - p.pos).dot(p.right())
	var dx := clampf(err / StealthTuning.STEER_M_PER_PX * 0.25, -6.0, 6.0)
	var want_y := creep * StealthTuning.CREEP_RANGE_PX
	var dy := clampf(want_y - _creep_px, -8.0, 8.0)
	_creep_px += dy
	if absf(dx) > 0.01 or absf(dy) > 0.01:
		# the screen edge (and its drift) only for a long reach
		var edge := 2.0 if absf(err) > 2.5 else 22.0
		move_to(Vector2(clampf(_at.x + dx, edge, 180.0 - edge), ANCHOR.y + _creep_px))


## Fly a list of [target, creep] legs; a leg is done when the target is behind.
func fly(legs: Array, max_frames: int = 2400) -> void:
	var i := 0
	var last: Vector2 = game.player.pos
	var still := 0
	for f in max_frames:
		if i >= legs.size():
			return
		var target: Vector2 = legs[i][0]
		var creep: float = legs[i][1]
		var p = game.player
		if (target - p.pos).dot(p.heading) < 0.4 or p.pos.distance_to(target) < 0.8:
			i += 1
			continue
		pilot_frame(target, creep)
		await get_tree().process_frame
		still = still + 1 if p.pos.distance_to(last) < 0.05 and game.screen == game.Screen.PLAY else 0
		last = p.pos
		if still > 90:
			log_state("  STUCK on leg %d -> (%.1f,%.1f)" % [i, target.x, target.y])
			shot("stuck")
			return
		if f % 150 == 149:
			log_state("  leg %d -> (%.1f,%.1f)" % [i, target.x, target.y])


func quiet_guards() -> void:
	for g in game.guards:
		g.state = Guard.State.DOWN
		g.visible = false
		g.cone.visible = false
	for c in game.cams:
		c.state = SecCamera.State.DISABLED
		c.emp_t = 9999.0


func place(at: Vector2, heading: Vector2) -> void:
	game.player.place(at, heading)
	game.player.running = true
	game._snap_camera()
	game.screen = game.Screen.PLAY


## Answer the current CQC prompt the way a player reading it would: trace
## the drawn vector, or tap the ringed point. `wrong` swipes the other way.
func answer_prompt(wrong: bool = false) -> bool:
	var c = game.cqc
	for f in 60:
		if c.active and c.phase == "prompt" and c.step_t > 0.15:
			break
		await get_tree().process_frame
	if not (c.active and c.phase == "prompt"):
		return false
	var s: Dictionary = c.steps[c.step_i]
	if s["type"] == "tap":
		var at: Vector2 = game.camera.unproject_position((s["point"] as Callable).call())
		lift()
		await get_tree().process_frame
		await tap(at)
	else:
		var path: PackedVector3Array = (s["path"] as Callable).call()
		var a: Vector2 = game.camera.unproject_position(path[0])
		var b: Vector2 = game.camera.unproject_position(path[path.size() - 1])
		var v := (b - a).normalized() * 40.0
		if wrong:
			v = -v
		var from := Vector2(90, 200) - v * 0.5
		lift()
		await get_tree().process_frame
		await swipe(from, from + v, 4)
	return true


# ---- scripts --------------------------------------------------------------------------
func _script_intro() -> void:
	shot("00_title")
	press(Vector2(90, 260))
	await _wait(2)
	for i in 6:
		await _wait(15)
		shot("run_%02d" % i)
		log_state("run")
	lift()
	await _wait(10)


## Stills from fixed spots down the route: what each hall looks like from the
## chase camera, guards live.
func _script_tour() -> void:
	var l: Level = game.level
	var spots := []
	for i in l.halls.size():
		var h: Dictionary = l.halls[i]
		var d: Vector2 = h["dir"]
		var r := Vector2(-d.y, d.x)
		var o: Vector2 = h["origin"]
		var length: float = h["length"]
		for v in [6.0, length * 0.3, length * 0.6, length - 10.0]:
			spots.append([o + d * v, d, "%d_%s_%03d" % [i, String(h["name"]).replace(" ", "_"), int(v)]])
		spots.append([o + d * length * 0.45 + r * -11.3, d, "%d_left" % i])
	for s in spots:
		s[0] = l.collide(s[0], 0.34, 0.0, 1.75)
		place(s[0], s[1])
		game.player.feet_y = l.floor_y(s[0], 6.0)
		game.player.global_position = game.player.world_pos()
		for k in 20:
			game._snap_camera()
			await get_tree().process_frame
		shot(s[2])
		print("%s  fps=%d  draw=%d  objs=%d" % [s[2], Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])


## The whole route with the guards stood down: the tripwire, the intake floor,
## the door, the fork, up the ramp, under the laser, along the gallery and down,
## the foundry wire, the core. Is it navigable at all?
func _script_nav() -> void:
	quiet_guards()
	await grip()
	game._begin_run()
	game._swallow_tap = false
	record("nav", 15)
	await fly([[Vector2(0, -12.6), 0.0]])
	lift()                                   # release: hop the tripwire
	await _wait(14)
	log_state("after hop 1")
	await grip()
	await fly([
		[Vector2(0, -60), 0.0], [Vector2(7, -66), 0.0], [Vector2(7, -74), 0.0],
		[Vector2(0, -84), 0.0], [Vector2(0, -102), 0.0], [Vector2(4, -112), 0.0],
		[Vector2(14.6, -121), 0.0],
	])
	log_state("door 0")
	await fly([
		[Vector2(30, -126), 0.0], [Vector2(33, -132.3), 0.0], [Vector2(53, -132.3), 0.0],
		[Vector2(57.5, -132.3), 1.0],
	])
	log_state("under the laser")
	await fly([[Vector2(80, -132.3), 0.0]])
	log_state("on the gallery")
	await fly([
		[Vector2(106, -130), 0.0], [Vector2(115, -127), 0.0], [Vector2(125, -127), 0.0],
		[Vector2(127, -138), 0.0],
	])
	log_state("door 1")
	await fly([[Vector2(127, -153.6), 0.0]])
	lift()                                   # the foundry wire
	await _wait(14)
	log_state("after hop 2")
	await grip()
	await fly([
		[Vector2(127, -219), 0.0], [Vector2(135, -232), 0.0], [Vector2(133, -243), 0.0],
		[Vector2(127, -253.6), 0.0],
	])
	var over := await until(func(): return game.hub_phase == game.HubPhase.HOVER, 400)
	log_state("end")
	print("hanging over the well=", over, " screen=", game.screen, " noticed=", game.stats["noticed"],
		" route=", game.level.total_length())
	stop()
	shot("nav_end")


# ---- staging for the system scripts --------------------------------------------
## Wake guard `i` alone at `at`, everything else stood down.
func stage(i: int, at: Vector2) -> Guard:
	quiet_guards()
	var g: Guard = game.guards[i]
	g.reset()
	g.pos = at
	g._home = at
	g.visible = true
	g.cone.visible = true
	g.cone.refresh_occluders()
	return g


## Put the thumb back down, fresh (lifting first if it was still down).
func regrip() -> void:
	if game.thumb.down:
		lift()
		await get_tree().process_frame
	await grip()


## Steer at `target` (a guard, if a Callable) until `done` or `frames` run out.
func chase(target: Variant, creep: float, done: Callable, frames: int = 400) -> bool:
	for f in frames:
		if done.call():
			return true
		var t: Vector2 = target.call() if target is Callable else target
		pilot_frame(t, creep)
		await get_tree().process_frame
	return false


## Answer every prompt of the fight in hand; `wrong_at` lists the step numbers
## (counted over the whole exchange) to get wrong on purpose.
func fight(tag: String, wrong_at: Array = [], shoot_steps: bool = true) -> void:
	var n := 0
	while game.cqc.active:
		var c = game.cqc
		for f in 60:
			if not c.active or (c.phase == "prompt" and c.step_t > 0.15):
				break
			await get_tree().process_frame
		if not c.active:
			break
		if shoot_steps:
			shot("%s_step%d_%s" % [tag, n, str(c.steps[c.step_i]["label"]).replace(" ", "_")])
		print("  %s step %d: %s %s (%s) cam=%d at=(%.1f,%.1f)" % [tag, n, c.kind,
			c.steps[c.step_i]["label"], "WRONG" if n in wrong_at else "right", c._cam_pick,
			game.player.pos.x, game.player.pos.y])
		if not await answer_prompt(n in wrong_at):
			break
		n += 1
		await _wait(4)
	await _wait(6)


func _on_finished(result: String, g: Guard) -> void:
	print("  -> CQC finished: ", result, " guard_state=", g.state, " armor=", game.armor,
		" lures=", game.lure_charges, " lockdown=", game.lockdown)


func _on_event(text: String, _c: Color) -> void:
	print("  -> CQC event: ", text)


func _hook() -> void:
	game.cqc.finished.connect(_on_finished)
	game.cqc.event.connect(_on_event)
	quiet_guards()
	await grip()
	game._begin_run()
	game._swallow_tap = false


func _guard_line(tag: String, g: Guard) -> void:
	print("%s guard state=%d aware=%.2f pos=(%.1f,%.1f) face=(%.2f,%.2f) interest=(%.1f,%.1f) sees=%.2f" % [
		tag, g.state, g.awareness, g.pos.x, g.pos.y, g.facing.x, g.facing.y,
		g.interest.x, g.interest.y, g.cone.sees(game.player.head())])


# ---- CQC: chokehold, jog sweep, a slipped takedown, a lost brawl -----------------
func _script_cqc() -> void:
	await _hook()
	# A. creep up behind the conveyor-bay pacer: chokehold + drag
	print("== A: creep takedown")
	var g := stage(3, Vector2(50.0, -110.8))
	place(Vector2(47.2, -110.8), Vector2(1, 0))
	await regrip()
	game.lure_charges = 1
	var got := await chase(func(): return g.pos, 1.0, func(): return game.cqc.active, 600)
	print("  engaged=", got, " kind=", game.cqc.kind, " momentum=", game.cqc.momentum,
		" steps=", game.cqc.steps.size())
	await _wait(3)
	shot("A_intro")
	await fight("A")
	shot("A_after")
	log_state("A end")
	print("  takedowns=", game.stats["takedowns"], " g.state=", g.state)
	await _wait(30)
	shot("A_tucked")

	# B. jog straight into the back of him: one sweep, carry on running
	print("== B: jog takedown")
	await _wait(20)
	g = stage(3, Vector2(50.0, -110.8))
	g._route = [Vector2(50.0, -110.8), Vector2(57.5, -110.8)]  # a walk away, on dry concrete
	place(Vector2(44.9, -110.8), Vector2(1, 0))
	await regrip()
	got = await chase(func(): return g.pos, 0.0, func(): return game.cqc.active, 300)
	print("  engaged=", got, " kind=", game.cqc.kind, " momentum=", game.cqc.momentum,
		" steps=", game.cqc.steps.size(), " guard_state_before=", g.state)
	await fight("B")
	log_state("B end (speed should carry)")
	for i in 4:
		await _wait(5)
		log_state("B carry")

	# C. creep in, fumble the choke: he breaks free into a brawl; win it
	print("== C: slipped takedown -> brawl")
	await _wait(30)
	g = stage(3, Vector2(50.0, -110.8))
	place(Vector2(47.2, -110.8), Vector2(1, 0))
	await regrip()
	got = await chase(func(): return g.pos, 1.0, func(): return game.cqc.active, 600)
	await fight("C", [0])
	log_state("C end")
	print("  brawls=", game.stats["brawls"], " g.state=", g.state)

	# D. walk into the sentry's face: bump/radio brawl, lose it -> lockdown
	print("== D: lost brawl -> lockdown")
	await _wait(40)
	g = stage(0, Vector2(4.0, -45.0))
	place(Vector2(4.0, -39.0), Vector2(0, -1))
	await regrip()
	got = await chase(func(): return g.pos, 0.0, func(): return game.cqc.active, 300)
	print("  engaged=", got, " reason=", game.cqc.reason)
	await fight("D", [0, 1, 2, 3])
	log_state("D end")
	print("  pursuers=", game.pursuers.size(), " doors closed=",
		game.level.doors.filter(func(d): return d["closed"]).size())
	record("D_lock", 6)
	await regrip()
	# keep running: the pursuers come in from behind and must be fought off
	var t := 0
	while t < 900 and game.lockdown:
		if game.cqc.active:
			print("  pursuer contact: ", game.cqc.reason)
			await fight("D_p%d" % game.stats["brawls"], [], false)
			await regrip()
		pilot_frame(Vector2(0.0, game.player.pos.y - 20.0), 0.0)
		await get_tree().process_frame
		t += 1
		if t % 60 == 0:
			log_state("D lock")
	stop()
	log_state("D after lock")
	print("  lockdown=", game.lockdown, " pursuers_down=",
		game.pursuers.filter(func(p): return p.state == Guard.State.DOWN).size())

	# E. one armour left, lose again: captured, back to the checkpoint
	print("== E: capture")
	await _wait(20)
	game.armor = 1
	g = stage(0, Vector2(4.0, -45.0))
	place(Vector2(4.0, -39.0), Vector2(0, -1))
	await regrip()
	got = await chase(func(): return g.pos, 0.0, func(): return game.cqc.active, 300)
	await fight("E", [0, 1, 2, 3], false)
	print("  screen=", game.screen, " captures=", game.stats["captures"])
	shot("E_captured")
	await _wait(90)
	print("  screen after=", game.screen, " section=", game.section, " armor=", game.armor)
	log_state("E restart")
	lift()


# ---- vision, sound, lures and the EMP -------------------------------------------
func _script_senses() -> void:
	await _hook()
	# posture masking: the same line toward the sentry's crate, crouched vs stood
	print("== posture masking behind the crate at (2,-25.5)")
	var g: Guard
	for stance in [1.0, 0.0]:
		g = stage(0, Vector2(2.0, -34.0))
		g.facing = Vector2(0, 1)
		g._look_dir = g.facing
		g._sweep = 0.0
		place(Vector2(2.0, -22.6), Vector2(0, -1))
		await regrip()
		for f in 30:
			pilot_frame(Vector2(2.0, -40), stance)
			await get_tree().process_frame
			if f % 6 == 0:
				_guard_line("  stance=%.0f z=%.1f" % [stance, game.player.pos.y], g)
		shot("mask_%s" % ("creep" if stance > 0.5 else "stand"))
	lift()
	await _wait(10)

	# noise by surface: ring radius at a jog and at a creep on each floor
	print("== noise ring by surface")
	quiet_guards()
	for spot in [[Vector2(0, -6), "rubber"], [Vector2(0, -20), "concrete"],
			[Vector2(-4, -74), "grate"], [Vector2(6, -98), "water"],
			[Vector2(58.5, -111), "gravel"]]:
		for stance in [0.0, 1.0]:
			var at: Vector2 = spot[0]
			var dir := Vector2(1, 0) if at.x > 20 else Vector2(0, -1)
			place(at, dir)
			await regrip()
			for f in 18:
				pilot_frame(at + dir * 20, stance)
				await get_tree().process_frame
			print("  %-8s stance=%.0f surface=%s noise=%.2f" % [spot[1], stance, game.surface,
				game.noise_r])
			if stance == 0.0:
				shot("noise_%s" % spot[1])
			lift()
			await _wait(4)

	# a lure past the sentry: it should walk off to the clank
	print("== lure distraction")
	g = stage(0, Vector2(4.0, -45.0))
	place(Vector2(-3.5, -18.0), Vector2(0, -1))
	await regrip()
	for f in 8:
		pilot_frame(Vector2(-3.5, -40), 1.0)
		await get_tree().process_frame
	lift()
	await _wait(2)
	await tap(Vector2(90, 240))
	print("  lures after throw=", game.lure_charges)
	record("lure", 6)
	await grip()
	for f in 120:
		pilot_frame(Vector2(-3.5, -40), 1.0)
		await get_tree().process_frame
		if f % 20 == 0:
			_guard_line("  lure f=%d" % f, g)
	stop()
	lift()

	# the EMP: up on the gallery, creep under the laser, throw at the camera,
	# dash past in the two seconds it is blind
	print("== EMP on the gallery camera")
	quiet_guards()
	var cam: SecCamera = game.cams[1]
	cam.reset()
	place(Vector2(51.0, -132.3), Vector2(1, 0))
	await regrip()
	await chase(Vector2(100.0, -132.3), 1.0, func(): return game.player.pos.x > 56.5, 200)
	print("  under the laser: tripped=", game.level.lasers.filter(
		func(l): return float(l["cooldown"]) > 0.0).size(), " cam state=", cam.state,
		" feet_y=", game.player.feet_y)
	# up to six metres short of its cone, then throw and run
	await chase(Vector2(100.0, -132.3), 0.0, func(): return game.player.pos.x > 65.0, 200)
	lift()
	await _wait(1)
	await tap(Vector2(90, 240))
	record("emp", 6)
	await grip()
	for f in 150:
		pilot_frame(Vector2(100.0, -132.3), 0.0)
		await get_tree().process_frame
		if f % 10 == 0:
			print("  emp f=%d cam state=%d aware=%.2f emp_t=%.2f x=%.1f y=%.2f lock=%s" % [f,
				cam.state, cam.awareness, cam.emp_t, game.player.pos.x, game.player.feet_y,
				str(game.lockdown)])
	stop()
	log_state("emp end")
	lift()

	# no EMP: the same catwalk jogged — the camera should go amber then red
	print("== gallery camera, no EMP, jogging")
	game._end_lockdown(true)
	cam.reset()
	place(Vector2(57.0, -132.3), Vector2(1, 0))
	await regrip()
	for f in 160:
		pilot_frame(Vector2(100.0, -132.3), 0.0)
		await get_tree().process_frame
		if f % 10 == 0:
			print("  cam f=%d state=%d aware=%.2f lock=%s" % [f, cam.state, cam.awareness,
				str(game.lockdown)])
	shot("cam_alarm")
	lift()


func _script_probe() -> void:
	await _hook()
	for stance in [1.0, 0.0]:
		place(Vector2(0, -16), Vector2(0, -1))
		await regrip()
		for f in 60:
			pilot_frame(Vector2(0, -60), stance)
			await get_tree().process_frame
			if f % 6 == 0:
				var hips: Vector3 = game.player.rig.world("mixamorig_Hips")
				print("stance=%.0f f=%d pos.z=%.2f hips=(%.2f,%.2f,%.2f) dz=%.2f" % [stance, f,
					game.player.pos.y, hips.x, hips.y, hips.z, hips.z - game.player.pos.y])
	# a walking guard: does the body stay over its feet?
	var g := stage(1, Vector2(9.0, -51.6))
	for f in 60:
		await get_tree().process_frame
		if f % 6 == 0:
			var gh: Vector3 = g.rig.world("mixamorig_Hips")
			print("guard f=%d pos=(%.2f,%.2f) hips=(%.2f,%.2f) d=(%.2f,%.2f)" % [f, g.pos.x, g.pos.y,
				gh.x, gh.z, gh.x - g.pos.x, gh.z - g.pos.y])


# ---- the intersection and its well -------------------------------------------------
## A point in the well's frame: a east, b south of the intersection's middle.
func S(a: float, b: float) -> Vector2:
	return WellShaft.CENTRE + Vector2(a, b)


## Put the body somewhere in the well, at a height, in a mode.
func put(at: Vector2, y: float, heading: Vector2, mode: int = Infiltrator.Mode.GROUND) -> void:
	game.cqc.abort()
	Engine.time_scale = 1.0
	game._end_lockdown(true)
	game.hub_phase = game.HubPhase.NONE
	game._hover_touch = false
	game._unslow_t = -1.0
	place(at, heading)
	var p: Infiltrator = game.player
	p.feet_y = y
	if mode == Infiltrator.Mode.GLIDE or mode == Infiltrator.Mode.FALL:
		p._take_off(mode == Infiltrator.Mode.GLIDE)
		p.feet_y = y
	p.events.clear()
	p._sync_transform()
	game.section = WellShaft.SKY
	game.checkpoint = WellShaft.SKY
	game._palette(1.0)
	game._snap_camera()


## Bring a guard back: one that is down, by preference (so two calls wake
## both of a pair), else the first with that role, reset.
func wake(role: String) -> Guard:
	var pick: Guard = null
	for g in game.guards:
		if g.spec.get("role", "") == role:
			if g.state == Guard.State.DOWN:
				pick = g
				break
			if pick == null:
				pick = g
	if pick != null:
		pick.reset()
		pick.visible = true
		pick.cone.visible = true
		pick.cone.refresh_occluders()
	return pick


func anchor_of(deck: String, kind: String, out: Vector2) -> Dictionary:
	for a in game.level.shaft.anchors:
		if a["deck"]["name"] == deck and a["kind"] == kind and a["out"] == out:
			return a
	return {}


func arrival_anchor() -> Dictionary:
	for a in game.level.shaft.anchors:
		if a.get("arrive", false):
			return a
	return {}


func log_shaft(tag: String) -> void:
	var p: Infiltrator = game.player
	var a := ""
	if not p.anchor.is_empty():
		a = "%s/%s" % [p.anchor["deck"]["name"], p.anchor["kind"]]
	var rel := p.pos - WellShaft.CENTRE
	print("%s mode=%s ab=(%.1f,%.1f) y=%.2f vy=%.2f spd=%.2f head=(%.2f,%.2f) anchor=%s tight=%.2f lock=%s cqc=%s noticed=%d hub=%s time=%.2f" % [
		tag, Infiltrator.Mode.keys()[p.mode], rel.x, rel.y, p.feet_y, p.vy, p.speed,
		p.heading.x, p.heading.y, a, p.tight, str(game.lockdown), str(game.cqc.active),
		game.stats["noticed"], phase_name(), Engine.time_scale])


func phase_name() -> String:
	return game.HubPhase.keys()[game.hub_phase]


## Hold the thumb `v` (-1 up .. +1 down) off the mode's neutral point.
func hold_vert(v: float, dx: float = 0.0) -> void:
	move_to(Vector2(clampf(_at.x + dx, 10.0, 170.0), game.thumb._ref_y + v * StealthTuning.VERT_RANGE_PX))


func print_aim() -> void:
	var p: Infiltrator = game.player
	for i in p.aim_list.size():
		var c: Dictionary = p.aim_list[i]
		var a: Dictionary = c["anchor"]
		print("    %s %s/%s out=%s ang=%.0f dist=%.1f" % [">" if i == p.aim_i else " ",
			a["deck"]["name"], a["kind"], str(a["out"]), rad_to_deg(c["ang"]), c["dist"]])


func until(cond: Callable, frames: int, tag: String = "", every: int = 0) -> bool:
	for f in frames:
		if cond.call():
			return true
		await get_tree().process_frame
		if every > 0 and f % every == every - 1:
			log_shaft("  " + tag)
	return cond.call()


## Straight into the hover over the first intersection's well, as a
## checkpoint there does.
func hover_now() -> void:
	await _wait(8)                  # a press let go at once would be a tap: a lure
	lift()
	await _wait(2)
	game._restart_at(WellShaft.SKY)
	quiet_guards()
	game.screen = game.Screen.PLAY
	game._swallow_tap = false
	await _wait(4)


## The last of the atrium at a run, the somersault through the doorway, and
## the hang over the well. With `hold` the thumb stays on the glass all the
## way in, as a player steering into the doorway would.
func run_to_hover(hold: bool) -> Dictionary:
	lift()
	await _wait(3)
	game._run_in()
	quiet_guards()
	game.screen = game.Screen.PLAY
	game.player.running = true
	game._swallow_tap = false
	if hold:
		await grip()
	var r := {"top": 0.0, "boost": 0.0, "slowest": 1.0, "enter": -1, "hover": -1, "fov": 0.0}
	for f in 600:
		var p: Infiltrator = game.player
		if game.hub_phase == game.HubPhase.NONE:
			r["top"] = maxf(r["top"], p.speed)
			r["boost"] = maxf(r["boost"], p.boost)
			r["fov"] = maxf(r["fov"], game.camera.fov)
		r["slowest"] = minf(r["slowest"], Engine.time_scale)
		if game.hub_phase == game.HubPhase.ENTER and r["enter"] < 0:
			r["enter"] = f
		if game.hub_phase == game.HubPhase.HOVER:
			r["hover"] = f
			break
		if hold:
			var hp: Vector3 = game.level.hub.global_position
			pilot_frame(Vector2(hp.x, hp.z), 0.0)
		await get_tree().process_frame
	return r


## Look round at a way the way a player does: drags of the thumb, each held
## still until the turn has stopped and then let go, until the look locks it.
func look_to(face: int, strokes: int = 10) -> bool:
	var k := StealthTuning.HUB_LOOK_PER_PX
	for s in strokes:
		if game._locked == face:
			return true
		var f: Vector3 = -game._hub_basis.z
		var d: Vector3 = Hub.FACES[face]["dir"]
		var flat_f := Vector2(f.x, f.z)
		var flat_d := Vector2(d.x, d.z)
		var yaw := 0.0
		if flat_d.length() > 0.5 and flat_f.length() > 0.05:
			yaw = -flat_f.angle_to(flat_d)          # + turns left
		var pitch := clampf(asin(clampf(d.y, -1.0, 1.0)), -1.38, 1.38) - asin(clampf(f.y, -1.0, 1.0))
		var drag := Vector2(-yaw / k, -pitch / k)
		drag = drag.limit_length(75.0)
		var from := Vector2(90.0 - drag.x * 0.5, 160.0 - drag.y * 0.5)
		press(from)
		await _wait(2)
		await glide(from + drag, maxi(4, int(drag.length() / 7.0)))
		await _wait(8)                           # still: the turn stops
		lift()
		await _wait(6)                           # past the release buffer
	return game._locked == face


## Take what is locked: a tap.
func take() -> void:
	await tap(Vector2(90, 160))
	await _wait(1)


## The intersection: the run-in and its sprint, the somersault through the
## doorway and the wind-down into bullet time; the hover's drift; a thumb
## held all the way in takes nothing; drags look and only look; every way
## locks, and a tap takes it — each to where it should.
func _script_hub() -> void:
	await _hook()
	var p: Infiltrator = game.player
	var sh: WellShaft = game.level.shaft
	print("== the run-in, the thumb off the glass")
	record("h_runin", 3)
	var r := await run_to_hover(false)
	stop()
	print("  top speed %.1f m/s (jog %.1f), boost %.2f, fov up to %.0f, slowest time %.2f, somersault at f%d, hanging at f%d" % [
		r["top"], StealthTuning.JOG_SPEED, r["boost"], r["fov"], r["slowest"], r["enter"], r["hover"]])
	log_shaft("hanging")
	var c: Vector3 = game.level.hub.global_position
	print("  camera at (%.1f,%.1f,%.1f) from the middle, body %.1f m ahead; locked=%d" % [
		game._cam_xf.origin.x - c.x, game._cam_xf.origin.y - c.y, game._cam_xf.origin.z - c.z,
		game._cam_xf.origin.distance_to(p.global_position), game._locked])
	shot("h_hover")
	var at0: Vector3 = game._cam_xf.origin
	await _wait(45)
	print("  1.5 s on: time=%.2f, camera drifted %.2f m, phase=%s" % [Engine.time_scale,
		game._cam_xf.origin.distance_to(at0), phase_name()])

	print("== the run-in with the thumb held down all the way")
	r = await run_to_hover(true)
	print("  hanging at f%d with the thumb down: phase=%s locked=%d" % [r["hover"], phase_name(), game._locked])
	await _wait(10)
	lift()
	await _wait(10)
	print("  and let go: phase=%s (must still be HOVER)" % phase_name())

	print("== a drag only looks")
	var yaw0: Vector3 = -game._hub_basis.z
	press(Vector2(60, 160))
	await _wait(2)
	await glide(Vector2(130, 160), 8)
	lift()
	await _wait(30)
	var yaw1: Vector3 = -game._hub_basis.z
	print("  dragged right 70 px: turned %.0f deg (to the %s), flung on after the lift; phase=%s" % [
		rad_to_deg(Vector2(yaw0.x, yaw0.z).angle_to(Vector2(yaw1.x, yaw1.z))),
		"right" if Vector2(yaw0.x, yaw0.z).angle_to(Vector2(yaw1.x, yaw1.z)) > 0.0 else "left", phase_name()])
	press(Vector2(90, 120))
	await _wait(2)
	await glide(Vector2(90, 180), 8)
	await _wait(8)
	lift()
	await _wait(8)
	print("  dragged down 60 px: looking %.0f deg below level; phase=%s" % [
		rad_to_deg(-asin(-game._hub_basis.z.y)), phase_name()])

	print("== every way locks")
	for face in [0, 2, 3, 4, 5]:
		var ok := await look_to(face)
		var info: Dictionary = game.level.exit_info(face)
		var h2: Vector3 = game.level.hub2.global_position - c
		print("  %s %s: locked=%s, the next intersection at (%.0f,%.0f,%.0f), visible=%s" % [info["label"],
			info["name"], str(ok), h2.x, h2.y, h2.z, str(game.level.hub2.visible)])
		await _wait(4)
		shot("h_look_%d" % face)
	var back := await look_to(1, 4)
	print("  the way she came in never locks: %s (locked=%d)" % [str(not back), game._locked])

	print("== each way taken")
	for face in [0, 2, 3, 4, 5]:
		await hover_now()
		var ok := await look_to(face)
		var info: Dictionary = game.level.exit_info(face)
		if face == 0:
			record("h_take", 2)
		await take()
		print("  %s: locked=%s, took it: phase=%s mode=%s route='%s'" % [info["name"], str(ok),
			phase_name(), Infiltrator.Mode.keys()[p.mode], sh.route])
		match face:
			4:
				await until(func(): return p.mode == Infiltrator.Mode.GROUND, 300)
				log_shaft("    then")
				print("    deck=%s" % sh.deck_at(p.pos, p.feet_y).get("name", "-"))
			5:
				await until(func(): return p.mode == Infiltrator.Mode.GLIDE, 120)
				log_shaft("    wings open")
				await _wait(30)
				log_shaft("    gliding")
			_:
				await until(func(): return game.hub_phase == game.HubPhase.NONE, 120)
				stop()
				await _wait(15)
				var rel: Vector3 = p.world_pos() - c
				print("    landed at (%.1f,%.1f,%.1f) mode=%s running=%s section=%d (%s) time=%.2f" % [rel.x, rel.y,
					rel.z, Infiltrator.Mode.keys()[p.mode], str(p.running), game.section,
					game.level.sections[game.section]["name"], Engine.time_scale])
		shot("h_took_%d" % face)


## Each hall out of the intersection, walked to the next one: the dive out,
## the hall, the run-in, the somersault, and the arrival that ends the run.
func _script_branches() -> void:
	await _hook()
	var p: Infiltrator = game.player
	for face in [0, 2, 3]:
		await hover_now()
		await look_to(face)
		await take()
		await until(func(): return game.hub_phase == game.HubPhase.NONE, 120)
		var info: Dictionary = game.level.exit_info(face)
		print("== %s %s" % [info["label"], info["name"]])
		await grip()
		var h2: Vector3 = game.level.hub2.global_position
		var noticed: int = game.stats["noticed"]
		var t0: float = game.stats["time"]
		var made := false
		for f in 1800:
			if game.hub_phase != game.HubPhase.NONE:
				made = true
				break
			pilot_frame(Vector2(h2.x, h2.z), 0.0)
			await get_tree().process_frame
			if f % 150 == 149:
				log_state("  walking")
		print("  reached the next intersection: %s in %.1f s, noticed %d times" % [str(made),
			game.stats["time"] - t0, game.stats["noticed"] - noticed])
		lift()
		await until(func(): return game.screen == game.Screen.COMPLETE, 300)
		print("  phase=%s screen=%d goal=%s" % [phase_name(), game.screen, game.goal_name])
		shot("b_%d" % face)
		game.screen = game.Screen.PLAY


## The playtest's own start (?hub), nothing stood down: the intro, a touch,
## the run-in with the thumb off the glass, the hover. Then west, and the
## furnace hall walked down its middle with everyone in it awake.
func _script_playtest() -> void:
	var p: Infiltrator = game.player
	game.start_run_in = true
	game._full_restart()
	await _wait(10)
	shot("p_intro")
	await tap(Vector2(90, 200))
	var seen := 0
	for f in 400:
		await get_tree().process_frame
		if game.hub_phase == game.HubPhase.HOVER:
			break
	print("hanging=%s noticed=%d lockdown=%s time=%.2f" % [str(game.hub_phase == game.HubPhase.HOVER),
		game.stats["noticed"], str(game.lockdown), Engine.time_scale])
	await _wait(40)
	print("  still hanging: noticed=%d lockdown=%s" % [game.stats["noticed"], str(game.lockdown)])
	shot("p_hover")
	await look_to(2)
	await take()
	await until(func(): return game.hub_phase == game.HubPhase.NONE, 120)
	await grip()
	var h2: Vector3 = game.level.hub2.global_position
	for f in 900:
		if game.hub_phase != game.HubPhase.NONE or game.screen != game.Screen.PLAY:
			break
		pilot_frame(Vector2(h2.x, h2.z), 0.0)
		await get_tree().process_frame
		if f % 90 == 89:
			log_state("  west")
	print("end: phase=%s screen=%d noticed=%d lockdown=%s" % [phase_name(), game.screen,
		game.stats["noticed"], str(game.lockdown)])
	shot("p_end")


## Stills of the well from each kind of view.
func _script_shaft() -> void:
	await _hook()
	await hover_now()
	shot("s0_hover")
	await look_to(5)
	await _wait(10)
	shot("s1_look_down")
	await look_to(4)
	await _wait(10)
	shot("s1_look_up")
	for role in ["SKY-WATCHER", "OVERLOOK SENTRY", "BRIDGE SWEEPER"]:
		wake(role)
	wake("BRIDGE SWEEPER")
	lift()
	await _wait(2)
	var M := Infiltrator.Mode
	var views := [
		["s2_glide", S(6, 4), -6.0, Vector2(0, -1), M.GLIDE],
		["s3_glide_rim", S(20, -6), -14.0, Vector2(0, -1), M.GLIDE],
		["s4_c1", S(0, -23.4), -11.0, Vector2(0, 1), M.GROUND],
		["s5_fall", S(0, -19.5), -12.0, Vector2(0, 1), M.FALL],
		["s6_grid", S(12, 6), -22.0, Vector2(-1, 0), M.GLIDE],
		["s7_b3", S(6, 0), -34.0, Vector2(1, 0), M.GROUND],
		["s8_bottom", S(14, 8), -44.0, Vector2(-1, -0.3), M.GLIDE],
		["s9_w1", S(-21, 9), 52.0, Vector2(0, -1), M.GROUND],
		["s10_k2", S(-5, 0), 70.0, Vector2(1, 0), M.GROUND],
		["s11_e3u", S(19, 0), 70.0, Vector2(1, 0), M.GROUND],
	]
	for v in views:
		put(v[1], v[2], v[3], v[4])
		game.player.running = true
		for k in 12:
			await get_tree().process_frame
		game._snap_camera()
		await _wait(2)
		shot(v[0])
		log_shaft(v[0])
	# aiming from the W1 pad, and hanging under the sentry
	put(S(-22, 4.6), 52.0, Vector2(0, -1))
	game.player._try_aim()
	await _wait(14)
	shot("s12_aim")
	log_shaft("s12_aim")
	print_aim()
	var lip := anchor_of("N2", "lip", Vector2(1, 0))
	game.player.anchor = lip
	game.player.mode = Infiltrator.Mode.ZIP
	game.player._zip_speed = 9.0
	await _wait(8)
	shot("s13_zip")
	log_shaft("s13_zip")
	await until(func(): return game.player.mode == Infiltrator.Mode.HANG, 120)
	await _wait(6)
	shot("s14_hang_tight")
	await _wait(40)
	shot("s15_hang_out")
	log_shaft("s15_hang_out")


## The descent, piece by piece: down from the hover, folded until she is
## clear of the chamber and the wings open on their own; a drop through the
## catwalk's hatch onto the Sky-Watcher; the fan's blast; the bridge and its
## breaker and the way off it; the grid; the next intersection's roof.
func _script_descent() -> void:
	await _hook()
	var sh: WellShaft = game.level.shaft
	var p: Infiltrator = game.player
	print("== down from the hover")
	await hover_now()
	var ok := await look_to(5)
	record("d_takeoff", 4)
	await take()
	print("  locked=%s route='%s' mode=%s" % [str(ok), sh.route, Infiltrator.Mode.keys()[p.mode]])
	var opened := 99.0
	for f in 150:
		await get_tree().process_frame
		if p.mode == Infiltrator.Mode.GLIDE:
			opened = p.feet_y
			break
	stop()
	log_shaft("wings open (at y %.1f)" % opened)
	for ph in [["level", 0.0], ["dive", -1.0], ["flare", 1.0]]:
		var y0 := p.feet_y
		if not game.thumb.down:
			press(Vector2(90, 250))
			await _wait(1)
			game.thumb.recentre()
		for k in 45:
			hold_vert(ph[1])
			await get_tree().process_frame
		log_shaft("  %s (sank %.1f in 1.5s)" % [ph[0], y0 - p.feet_y])
	shot("d_glide")

	print("== the catwalk's hatch, onto the Sky-Watcher")
	lift()
	await _wait(6)
	var g := wake("SKY-WATCHER")
	put(S(3.5, -23.4), -11.0, Vector2(-1, 0))
	record("d_aerial", 3)
	await until(func(): return p.airborne(), 120, "walk", 10)
	log_shaft("off the hatch")
	await until(func(): return game.cqc.active or p.mode == Infiltrator.Mode.GROUND, 120, "drop", 3)
	print("  engaged=", game.cqc.active, " kind=", game.cqc.kind, " guard state=", g.state)
	await _wait(4)
	shot("d_aerial_intro")
	await fight("AIR")
	stop()
	log_shaft("after aerial")
	print("  guard state=", g.state, " takedowns=", game.stats["takedowns"], " y=", p.feet_y)
	await _wait(20)
	print("  then on SW1, walking off the gap:")
	await until(func(): return p.airborne(), 200, "walk", 30)
	log_shaft("  off SW1")
	shot("d_aerial_after")

	print("== the fan: blown back up, and set down over the bridge")
	quiet_guards()
	put(S(10, 12), -33.0, Vector2(0, -1), Infiltrator.Mode.FALL)
	record("d_fan", 6)
	var low := 0.0
	for f in 150:
		await get_tree().process_frame
		low = minf(low, p.feet_y)
		if f % 30 == 29:
			log_shaft("  fan")
	stop()
	print("  lowest=%.1f (fan at %.0f, bridge at -34)" % [low, WellShaft.FAN_Y])
	shot("d_fan")
	put(S(20, -6), -31.0, Vector2(0, 1), Infiltrator.Mode.GLIDE)
	var e3r: Rect2 = sh._named("E3")["rect"]
	await until(func(): return e3r.grow(-1.0).has_point(p.pos), 60)
	log_shaft("over E3")
	press(Vector2(90, 250))
	await _wait(8)
	lift()
	await until(func(): return p.mode == Infiltrator.Mode.GROUND, 90, "fold", 10)
	log_shaft("set down")
	print("  deck=", sh.deck_at(p.pos, p.feet_y).get("name", "-"))

	print("== the breaker, and the way off the balcony")
	put(S(18, 0), -34.0, Vector2(1, 0))
	await until(func(): return not sh.fan["on"], 240, "to breaker", 30)
	print("  fan on=", sh.fan["on"])
	await until(func(): return p.airborne(), 240, "to the edge", 30)
	log_shaft("off E3")
	record("d_arrive", 3)
	await until(func(): return game.hub_phase != game.HubPhase.NONE, 500, "down", 60)
	log_shaft("into the next intersection")
	print("  spin=%.2f" % sh.fan["spin"])
	await until(func(): return game.hub_phase == game.HubPhase.HOVER, 300)
	stop()
	log_shaft("hanging in it")
	shot("d_arrive_hover")
	await until(func(): return game.screen == game.Screen.COMPLETE, 200)
	print("  screen=", game.screen, " goal=", game.goal_name)
	await _wait(20)
	shot("d_complete")

	print("== the grid")
	game.screen = game.Screen.PLAY
	var trips := 0
	for i in 8:
		var ang := TAU * i / 8.0 + 0.2
		for l in game.level.lasers:
			l["cooldown"] = 0.0
		lift()
		await _wait(3)
		put(WellShaft.CENTRE + Vector2(cos(ang), sin(ang)) * 15.0, -24.5, Vector2(0, -1), Infiltrator.Mode.FALL)
		var before: int = game.stats["noticed"]
		await until(func(): return p.feet_y < -27.0, 60)
		if game.stats["noticed"] > before:
			trips += 1
		game._end_lockdown(true)
	print("  dropped through the grid 8 times, tripped ", trips)
	for l in game.level.lasers:
		l["cooldown"] = 0.0
	var beam: Dictionary = sh.grid["lasers"][0]
	var on := (beam["a"] as Vector2).lerp(beam["b"], 0.5)
	var before_hit: int = game.stats["noticed"]
	put(on, -25.95, Vector2(0, -1), Infiltrator.Mode.FALL)
	await until(func(): return p.feet_y < -27.0, 60)
	print("  dropped onto a beam: tripped=", game.stats["noticed"] > before_hit, " lockdown=", game.lockdown)
	game._end_lockdown(true)


## The ascent, hands off: up from the hover, then nothing but a tap on each
## pad and the pull-down under the lip — the flows walk the rest, and the
## last line runs up through the next intersection's floor.
func _script_ascent() -> void:
	await _hook()
	var sh: WellShaft = game.level.shaft
	var p: Infiltrator = game.player
	print("== up from the hover")
	await hover_now()
	var ok := await look_to(4)
	await take()
	print("  locked=%s route='%s' mode=%s" % [str(ok), sh.route, Infiltrator.Mode.keys()[p.mode]])
	await _wait(10)
	shot("a_zip")
	await until(func(): return p.mode == Infiltrator.Mode.GROUND, 200, "zip", 15)
	log_shaft("on W1")
	lift()

	print("== W1 pad: the lip under the Overlook Sentry")
	var g := wake("OVERLOOK SENTRY")
	await until(func(): return p.mode == Infiltrator.Mode.AIM, 300, "walk", 30)
	log_shaft("aiming")
	print_aim()
	shot("a_aim_lip")
	await tap(Vector2(90, 250))
	record("a_lip", 4)
	await until(func(): return p.mode == Infiltrator.Mode.HANG, 200, "zip", 10)
	log_shaft("hanging")
	_guard_line("  sentry", g)
	press(Vector2(90, 250))
	await _wait(2)
	game.thumb.recentre()
	for k in 40:
		hold_vert(1.0)
		await get_tree().process_frame
		if game.cqc.active:
			break
	log_shaft("tucked")
	print("  pull-down engaged=", game.cqc.active, " kind=", game.cqc.kind)
	await _wait(3)
	shot("a_pull_intro")
	await fight("PULL")
	stop()
	await until(func(): return p.mode == Infiltrator.Mode.GROUND, 60)
	log_shaft("after pull")
	print("  sentry state=", g.state, " y=%.1f" % g.y)
	await _wait(60)
	print("  sentry fell to y=%.1f" % g.y)
	shot("a_pull_after")

	print("== N2 pad, the platform's rail")
	quiet_guards()
	lift()
	await until(func(): return p.mode == Infiltrator.Mode.AIM, 300, "walk", 30)
	log_shaft("aiming")
	print_aim()
	await tap(Vector2(90, 250))
	await until(func(): return p.mode == Infiltrator.Mode.GROUND and p.feet_y > 66.0, 300, "zip", 20)
	log_shaft("on K2")

	print("== across the bridge to the console, and up through the next intersection's floor")
	record("a_console", 8)
	await until(func(): return p.mode == Infiltrator.Mode.AIM, 600, "walk", 60)
	stop()
	log_shaft("aiming")
	print("  the hoop locked=", arrival_anchor()["locked"])
	print_aim()
	shot("a_aim_hoop")
	await tap(Vector2(90, 250))
	record("a_arrive", 3)
	await until(func(): return game.hub_phase != game.HubPhase.NONE, 300, "zip", 20)
	log_shaft("into the next intersection")
	await until(func(): return game.hub_phase == game.HubPhase.HOVER, 200)
	stop()
	log_shaft("hanging in it")
	shot("a_arrive_hover")
	await until(func(): return game.screen == game.Screen.COMPLETE, 200)
	print("  screen=", game.screen, " goal=", game.goal_name)
	await _wait(20)
	shot("a_complete")


## The climb cannot turn into the descent: push at every edge of every climb
## deck, vault at its rails, climb off a hang, fail a pull-down.
func _script_routes() -> void:
	await _hook()
	var sh: WellShaft = game.level.shaft
	var p: Infiltrator = game.player
	quiet_guards()
	lift()
	await _wait(4)
	sh.choose("up")
	var fell := 0
	var tries := 0
	for name in ["W1", "N2", "K2", "B4", "E3U"]:
		var d := sh._named(name)
		var r: Rect2 = d["rect"]
		var y: float = d["y"]
		var c := r.get_center()
		for dir in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7), Vector2(-0.7, 0.7)]:
			put(c, y, dir)
			sh.choose("up")
			p.running = true
			press(Vector2(90, 250))
			await _wait(1)
			var ok := true
			for f in 150:
				# steer hard the way we want to go, against the flow
				var side: float = (dir as Vector2).dot(p.right())
				move_to(Vector2(clampf(_at.x + side * 6.0, 2.0, 178.0), 250))
				p.heading = dir
				await get_tree().process_frame
				if f % 40 == 39:
					lift()          # and a release, to vault whatever is there
					await _wait(6)
					press(Vector2(90, 250))
				if p.airborne() or p.feet_y < y - 0.5:
					ok = false
					break
			lift()
			await _wait(2)
			tries += 1
			if not ok:
				fell += 1
				log_shaft("  FELL OFF %s heading %s" % [name, str(dir)])
	print("  pushed off climb decks %d times, left the deck %d times" % [tries, fell])

	print("== climb off a hang")
	var lip := anchor_of("N2", "lip", Vector2(1, 0))
	put(S(-21, 8), 52.0, Vector2(0, -1))
	sh.choose("up")
	p.anchor = lip
	p.mode = Infiltrator.Mode.HANG
	p.hang_t = 0.0
	p.tight = 1.0
	await _wait(10)
	press(Vector2(90, 250))
	await _wait(10)
	lift()
	await until(func(): return p.mode == Infiltrator.Mode.GROUND, 60)
	log_shaft("  after letting go")
	print("  deck=", sh.deck_at(p.pos, p.feet_y).get("name", "-"))

	print("== a pull-down that fails")
	var g := wake("OVERLOOK SENTRY")
	put(S(-21, 8), 52.0, Vector2(0, -1))
	sh.choose("up")
	p.anchor = lip
	p.mode = Infiltrator.Mode.HANG
	p.hang_t = 0.0
	p.tight = 1.0
	press(Vector2(90, 250))
	await _wait(2)
	game.thumb.recentre()
	for k in 40:
		hold_vert(1.0)
		await get_tree().process_frame
		if game.cqc.active:
			break
	print("  engaged=", game.cqc.active)
	await fight("PULL", [0, 1, 2])
	await until(func(): return p.mode == Infiltrator.Mode.GROUND and not game.cqc.active, 120)
	log_shaft("  after the failed pull")
	print("  deck=", sh.deck_at(p.pos, p.feet_y).get("name", "-"), " sentry state=", g.state)

	print("== the descent's decks all lead off")
	quiet_guards()
	for spec in [["C1", S(4, -23.5)], ["SW1", S(-5, -20)], ["SW1", S(5, -23)], ["D1", S(-24, 0)],
			["D2", S(4, 24)], ["B3", S(8, 0)], ["E3", S(24, -5)]]:
		var d := sh._named(spec[0])
		put(spec[1], d["y"], Vector2(0, 1))
		sh.choose("down")
		var off := await until(func(): return p.airborne() or not game.cqc.active and game.cqc.kind == "aerial" and p.feet_y < float(d["y"]) - 1.0, 450)
		print("  %s from %s: left it=%s mode=%s (zone used: breaker=%s)" % [spec[0],
			str(spec[1] - WellShaft.CENTRE), str(off), Infiltrator.Mode.keys()[p.mode],
			str(sh.zone_of("breaker")["used"])])


## The pitched cones: what the Sky-Watcher sees of a glider, what the
## Overlook Sentry sees of a hang, and who hears a hard landing.
func _script_watchers() -> void:
	await _hook()
	lift()
	await _wait(6)
	var p: Infiltrator = game.player
	# her sweep starts at a random phase: try each run at four of them
	for run in [["straight down the middle", S(6, 6), -4.0, Vector2(0, -1)],
			["the rim route", S(21, 6), -6.0, Vector2(0, -1)],
			["low, under her cone", S(-9, 4), -11.0, Vector2(0, -1)]]:
		var line := ""
		for phase in [0.0, PI * 0.5, PI, PI * 1.5]:
			quiet_guards()
			var g := wake("SKY-WATCHER")
			g._sweep = phase
			put(run[1], run[2], run[3], Infiltrator.Mode.GLIDE)
			var peak := 0.0
			var seen_f := 0
			for f in 90:
				await get_tree().process_frame
				peak = maxf(peak, g.awareness)
				if g.cone.sees(p.head()) > 0.0:
					seen_f += 1
			line += "  [%d frames, peak %.2f, state %d]" % [seen_f, peak, g.state]
		print("  sky-watcher vs glider, %s:%s" % [run[0], line])
	shot("w_watcher")

	print("== the sentry and a hang")
	for tuck in [true, false]:
		quiet_guards()
		var g := wake("OVERLOOK SENTRY")
		var lip := anchor_of("N2", "lip", Vector2(1, 0))
		put(S(-21, 8), 52.0, Vector2(0, -1))
		p.anchor = lip
		p.mode = Infiltrator.Mode.HANG
		p.hang_t = 0.0
		p.tight = 1.0
		if tuck:
			press(Vector2(90, 250))
			await _wait(2)
			game.thumb.recentre()
		var seen_f := 0
		for f in 75:
			if tuck:
				hold_vert(1.0)
			await get_tree().process_frame
			if game.cqc.active:
				game.cqc.abort()
				Engine.time_scale = 1.0
			if g.cone.sees(p.head()) > 0.0:
				seen_f += 1
		print("  tucked=%s tight=%.2f frames seen=%d awareness=%.2f state=%d" % [str(tuck), p.tight,
			seen_f, g.awareness, g.state])
		if tuck:
			lift()
			await _wait(8)
	shot("w_hang")

	print("== a hard landing next to the sweeper")
	quiet_guards()
	var s := wake("BRIDGE SWEEPER")
	for g in game.guards:
		if g == s:
			print("  sweeper floor y=", g.y)
	put(S(16, 0), -26.0, Vector2(1, 0), Infiltrator.Mode.FALL)
	await until(func(): return p.mode == Infiltrator.Mode.GROUND, 90)
	await _wait(2)
	print("  landed y=%.1f state=%d interest=(%.1f,%.1f) investigating=%s" % [p.feet_y, s.state,
		s.interest.x - WellShaft.CENTRE.x, s.interest.y - WellShaft.CENTRE.y, str(s.investigating)])


## What the Sky-Watcher's light looks like from the glide down the well.
func _script_conelook() -> void:
	await _hook()
	lift()
	await _wait(4)
	quiet_guards()
	var g := wake("SKY-WATCHER")
	var o := wake("OVERLOOK SENTRY")
	for v in [["c0_drop", S(3, 2), -4.0, Vector2(0, -1), Infiltrator.Mode.GLIDE],
			["c1_glide", S(9, 2), -6.5, Vector2(0, -1), Infiltrator.Mode.GLIDE],
			["c2_w1", S(-21, 9), 52.0, Vector2(0, -1), Infiltrator.Mode.GROUND]]:
		put(v[1], v[2], v[3], v[4])
		g.reset()
		o.reset()
		game.player.running = true
		await _wait(10)
		shot(v[0])
		game.player.mode = v[4]
