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
	await _wait(30)
	log_state("end")
	print("screen=", game.screen, " noticed=", game.stats["noticed"], " route=",
		game.level.total_length())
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
