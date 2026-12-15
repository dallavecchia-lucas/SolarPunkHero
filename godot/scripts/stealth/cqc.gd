class_name Cqc
extends Node3D
## Slow-motion close quarters: the Silent Takedown and the Panic Brawl.
##
## Entering combat range drops the world to 15% speed and swings the camera
## over the shoulder. Nothing new appears on screen to press: the thumb is
## already down, and each beat of the fight is a vector drawn ON the guard's
## body — round the shoulders for a choke, down across the legs for a sweep,
## against the baton's arc for a parry — that the thumb has to trace. Taps
## land on a weak point that is ringed on the limb itself.
##
## Every prompt is recomputed from the guard's bones every frame, so it rides
## the body as it moves; the swipe it expects is the SCREEN-space direction of
## that 3D path, read at the moment the swipe lands.
##
## Timing is in real seconds throughout. The world is at 15%; the player is not.
##
## The shaft adds two one-swipe takedowns with the same machinery: the AERIAL
## (wings folded over a guard: the last two metres in bullet time, one swipe
## straight down through them) and the PULL DOWN (hanging tight under a lip
## with a sentry over it: one swipe out and down, and she goes over the rail).

signal event(text: String, color: Color)
signal finished(result: String, guard: Guard)

var active := false
var kind := ""                   ## "takedown" | "brawl" | "aerial" | "pulldown"
var reason := ""
var guard: Guard
var player: Infiltrator
var camera: Camera3D
var thumb: Thumb
var sfx: Sfx
var level: Level

var steps: Array = []
var step_i := 0
var step_t := 0.0
var phase := ""                  ## intro | prompt | beat | outro
var phase_t := 0.0
var momentum := false            ## a takedown thrown from a jog: sweep and carry on
var ots := 0.0                   ## 0 chase camera .. 1 over the shoulder
var want_scale := 1.0
var hitstop := 0.0
var punch := 0.0
var cooldown := 0.0
var _side := 1.0                 ## which side of the guard the player is on
var _swing := 1.0                ## which side the baton comes from
var _cam_pick := 0               ## which of the fight-camera spots this fight uses
var _intro_from := Vector2.ZERO
var _spot := Vector2.ZERO
var _result := ""
var _air_from := Vector3.ZERO
var _anchor: Dictionary = {}
var _mesh: ImmediateMesh
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_mesh = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 10
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 100.0
	add_child(mi)
	thumb.swiped.connect(_on_swipe)
	thumb.touched.connect(_on_touch)


# ---- starting a fight --------------------------------------------------------
func start_takedown(g: Guard, from_jog: bool) -> void:
	_begin(g, "takedown", "")
	momentum = from_jog
	if momentum:
		steps = [_step_sweep()]
		_spot = player.pos
	else:
		steps = [_step_choke(), _step_drag()]
		_spot = g.pos - g.facing * 0.8 + _right(g) * _side * 0.18


## Folded wings over an unaware guard: hang over them for a beat in bullet
## time, then one vertical swipe drives them into the deck.
func start_aerial(g: Guard) -> void:
	_begin(g, "aerial", "")
	momentum = false
	_air_from = player.world_pos()
	var behind := g.facing if player.pos.distance_to(g.pos) < 0.05 else (player.pos - g.pos).normalized()
	_spot = g.pos + behind * 0.45
	steps = [_step_aerial()]
	event.emit("AERIAL", StealthTuning.COL_PROMPT)


## Hanging tight under a sentry's lip: one swipe out and down over the rail.
func start_pulldown(g: Guard, a: Dictionary) -> void:
	_begin(g, "pulldown", "")
	momentum = false
	_anchor = a
	_spot = player.pos
	steps = [_step_yank()]


## reason: bump (head-on), radio (caught in the wind-up), failed (a takedown
## that slipped), pursuer (a lockdown unit caught you)
func start_brawl(g: Guard, why: String) -> void:
	var carried := active and kind in ["takedown", "aerial"]
	if not carried:
		_begin(g, "brawl", why)
	kind = "brawl"
	reason = why
	momentum = false
	g.state = Guard.State.BRAWL
	match why:
		"radio":
			steps = [_step_stagger(), _step_silence()]
		"failed":
			steps = [_step_parry(), _step_silence()]
		_:
			steps = [_step_parry(), _step_stagger(), _step_silence()]
	step_i = 0
	var to := g.pos - player.pos
	_spot = g.pos - to.normalized() * 1.05 if to.length() > 0.01 else player.pos
	g.face_now(player.pos - g.pos)
	_enter_step(true)
	event.emit("PANIC BRAWL", StealthTuning.COL_THREAT)


func _begin(g: Guard, k: String, why: String) -> void:
	active = true
	kind = k
	reason = why
	guard = g
	step_i = 0
	_result = ""
	phase = "intro"
	phase_t = 0.0
	want_scale = StealthTuning.BULLET_TIME
	_intro_from = player.pos
	var rel := player.pos - g.pos
	_side = 1.0 if rel.dot(_right(g)) >= 0.0 else -1.0
	_swing = 1.0 if _rng.randf() < 0.5 else -1.0
	g.state = Guard.State.BRAWL
	_pick_shoulder()
	thumb.set_combat(true)
	sfx.play("whoosh", -4.0, 0.7)


static func _right(g: Guard) -> Vector2:
	return Vector2(-g.facing.y, g.facing.x)


# ---- the beats ------------------------------------------------------------------
## Each step: what to trace or tap, how long you have, and what happens to the
## two bodies when it lands.

func _step_choke() -> Dictionary:
	return {"type": "swipe", "label": "CHOKEHOLD", "window": StealthTuning.STEP_WINDOW,
		"path": func() -> PackedVector3Array:
			var near := guard.rig.world("mixamorig_RightArm" if _side > 0 else "mixamorig_LeftArm")
			var far := guard.rig.world("mixamorig_LeftArm" if _side > 0 else "mixamorig_RightArm")
			var neck := guard.rig.world("mixamorig_Neck")
			var back := Vector3(-guard.facing.x, 0, -guard.facing.y)
			return _bezier(near + back * 0.12, neck + back * 0.42 + Vector3.UP * 0.12,
				far + back * 0.12),
		"guard_pose": {}, "player_pose": Infiltrator.POSE_CHOKE,
		"ok_player": Infiltrator.POSE_CHOKE, "ok_guard": Guard.POSE_CHOKED}


func _step_drag() -> Dictionary:
	return {"type": "swipe", "label": "DRAG DOWN", "window": StealthTuning.STEP_WINDOW,
		"path": func() -> PackedVector3Array:
			var neck := guard.rig.world("mixamorig_Neck")
			var back := Vector3(-guard.facing.x, 0, -guard.facing.y)
			var r := _right(guard)
			var side := Vector3(r.x, 0, r.y) * _side
			return _bezier(neck + back * 0.3, neck + back * 0.45 + Vector3.DOWN * 0.45 + side * 0.15,
				neck + back * 0.4 + Vector3.DOWN * 1.15 + side * 0.55),
		"guard_pose": Guard.POSE_CHOKED, "player_pose": Infiltrator.POSE_CHOKE,
		"ok_player": Infiltrator.POSE_SWEEP, "ok_guard": Guard.POSE_LIMP, "finisher": true}


func _step_sweep() -> Dictionary:
	return {"type": "swipe", "label": "LEG SWEEP", "window": StealthTuning.STEP_WINDOW,
		"path": func() -> PackedVector3Array:
			var hip := guard.rig.world("mixamorig_RightUpLeg" if _side > 0 else "mixamorig_LeftUpLeg")
			var ankle := guard.rig.world("mixamorig_LeftFoot" if _side > 0 else "mixamorig_RightFoot")
			var to_player := Vector3(player.pos.x - guard.pos.x, 0, player.pos.y - guard.pos.y).normalized()
			return _bezier(hip + to_player * 0.2 + Vector3.UP * 0.1,
				(hip + ankle) * 0.5 + to_player * 0.35, ankle + to_player * 0.15),
		"guard_pose": {}, "player_pose": Infiltrator.POSE_SWEEP,
		"ok_player": Infiltrator.POSE_SWEEP, "ok_guard": Guard.POSE_LIMP, "finisher": true}


## The baton comes from high on one side to low on the other; the counter is
## that path reversed. Both are drawn — the threat in red, the answer in cyan.
func _step_parry() -> Dictionary:
	return {"type": "swipe", "label": "PARRY", "window": StealthTuning.STEP_WINDOW_FAST,
		"threat": func() -> PackedVector3Array:
			return _swing_path(),
		"path": func() -> PackedVector3Array:
			var p := _swing_path()
			p.reverse()
			var toward := _toward_player() * 0.25
			for i in p.size():
				p[i] += toward
			return p,
		"guard_pose": Guard.POSE_WINDUP if _swing > 0 else PoseRig.mirror(Guard.POSE_WINDUP),
		"player_pose": {},
		"ok_player": Infiltrator.POSE_PARRY, "ok_guard": Guard.POSE_RECOIL}


func _swing_path() -> PackedVector3Array:
	var r := _right(guard)
	var side := Vector3(r.x, 0, r.y) * _swing
	var head := guard.rig.world("mixamorig_Head")
	var hip := guard.rig.world("mixamorig_Hips")
	var toward := _toward_player()
	return _bezier(head + side * 0.55 + Vector3.UP * 0.35 + toward * 0.2,
		(head + hip) * 0.5 + toward * 0.75,
		hip - side * 0.55 + toward * 0.35)


func _step_stagger() -> Dictionary:
	var bone := "mixamorig_Spine1"
	var label := "STRIKE TORSO"
	if _rng.randf() < 0.5:
		bone = "mixamorig_LeftLeg" if _rng.randf() < 0.5 else "mixamorig_RightLeg"
		label = "STRIKE KNEE"
	return {"type": "tap", "label": label, "window": StealthTuning.STEP_WINDOW_FAST,
		"point": func() -> Vector3:
			return guard.rig.world(bone) + _toward_player() * 0.18,
		"guard_pose": Guard.POSE_RECOIL, "player_pose": Infiltrator.POSE_PARRY,
		"ok_player": Infiltrator.POSE_STRIKE, "ok_guard": Guard.POSE_STAGGER}


func _step_silence() -> Dictionary:
	return {"type": "swipe", "label": "SILENCE RADIO", "window": StealthTuning.STEP_WINDOW_FAST,
		"path": func() -> PackedVector3Array:
			var collar := guard.rig.world("mixamorig_LeftShoulder")
			var hip := guard.rig.world("mixamorig_RightUpLeg")
			var toward := _toward_player() * 0.25
			return _bezier(collar + toward + Vector3.UP * 0.12,
				(collar + hip) * 0.5 + toward * 1.4, hip + toward),
		"guard_pose": Guard.POSE_RADIO, "player_pose": Infiltrator.POSE_STRIKE,
		"ok_player": Infiltrator.POSE_SLAM, "ok_guard": Guard.POSE_LIMP, "finisher": true}


## Straight down through the guard, from over its head to its hips.
func _step_aerial() -> Dictionary:
	return {"type": "swipe", "label": "AERIAL TAKEDOWN", "window": StealthTuning.STEP_WINDOW,
		"path": func() -> PackedVector3Array:
			var head := guard.rig.world("mixamorig_Head")
			var hips := guard.rig.world("mixamorig_Hips")
			return _bezier(head + Vector3.UP * 1.4, head + Vector3.UP * 0.5, hips + Vector3.UP * 0.1),
		"guard_pose": {}, "player_pose": Infiltrator.POSE_AIR_STRIKE,
		"ok_player": Runner.POSE_LAND, "ok_guard": Guard.POSE_LIMP, "finisher": true}


## From her chest, out over the rail and down past the lip.
func _step_yank() -> Dictionary:
	return {"type": "swipe", "label": "PULL DOWN", "window": StealthTuning.STEP_WINDOW,
		"path": func() -> PackedVector3Array:
			var out: Vector2 = _anchor["out"]
			var o := Vector3(out.x, 0, out.y)
			var chest := guard.rig.world("mixamorig_Spine2")
			return _bezier(chest - o * 0.1, chest + o * 1.1 + Vector3.DOWN * 0.4,
				chest + o * 1.4 + Vector3.DOWN * 2.3),
		"guard_pose": {}, "player_pose": Infiltrator.POSE_HANG,
		"ok_player": Infiltrator.POSE_YANK, "ok_guard": Guard.POSE_RECOIL, "finisher": true}


func _toward_player() -> Vector3:
	var d := Vector3(player.pos.x - guard.pos.x, 0, player.pos.y - guard.pos.y)
	return d.normalized() if d.length() > 0.01 else Vector3.ZERO


static func _bezier(a: Vector3, b: Vector3, c: Vector3, n: int = 14) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		var t := float(i) / (n - 1)
		out.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
	return out


# ---- running it -----------------------------------------------------------------
func step(delta: float, real_dt: float) -> void:
	cooldown = maxf(0.0, cooldown - real_dt)
	hitstop = maxf(0.0, hitstop - real_dt)
	punch = move_toward(punch, 0.0, real_dt * 4.0)
	if not active:
		ots = move_toward(ots, 0.0, real_dt / 0.35)
		_mesh.clear_surfaces()
		return
	phase_t += real_dt
	match phase:
		"intro":
			ots = minf(1.0, ots + real_dt / 0.22)
			var k := clampf(phase_t / 0.2, 0.0, 1.0)
			if not momentum:
				player.pos = _intro_from.lerp(_spot, k * k * (3.0 - 2.0 * k))
			if kind == "aerial":
				player.feet_y = lerpf(_air_from.y, guard.y + 2.1, k * k * (3.0 - 2.0 * k))
			if kind != "pulldown":
				player.face(guard.pos - player.pos)
			if phase_t >= 0.2:
				_enter_step(false)
		"prompt":
			ots = minf(1.0, ots + real_dt / 0.22)
			step_t += real_dt
			if momentum:
				# the slide keeps coming, slowly, through the whole beat
				player.pos += player.heading * player.speed * delta
			else:
				player.pos = player.pos.lerp(_spot, clampf(real_dt * 8.0, 0.0, 1.0))
			if kind == "aerial":
				# hanging in the air over them, sinking slowly
				player.feet_y = move_toward(player.feet_y, guard.y + 1.6, real_dt * 0.35)
			if kind != "pulldown":
				player.face(guard.pos - player.pos)
			var s: Dictionary = steps[step_i]
			if step_t > float(s["window"]):
				_fail()
		"beat":
			if phase_t >= 0.26:
				step_i += 1
				if step_i >= steps.size():
					_win()
				else:
					_enter_step(false)
		"outro":
			ots = maxf(0.0, ots - real_dt / 0.3)
			if momentum:
				player.pos += player.heading * player.speed * delta
			if phase_t >= 0.32:
				_close()
	_draw_prompts()


func _enter_step(from_brawl_start: bool) -> void:
	phase = "prompt"
	phase_t = 0.0
	step_t = 0.0
	var s: Dictionary = steps[step_i]
	player.set_overlay(s.get("player_pose", {}), 0.1)
	guard.set_overlay(s.get("guard_pose", {}), 0.1)
	if from_brawl_start:
		sfx.play("radio" if reason == "radio" else "whoosh", -6.0)


## The grace before a step reads input: the flick that finished the last beat
## must not count against the next.
func _reading() -> bool:
	return active and phase == "prompt" and step_t > 0.1


func _on_swipe(vec: Vector2, _from: Vector2, _to: Vector2) -> void:
	if not _reading():
		return
	var s: Dictionary = steps[step_i]
	if s["type"] != "swipe":
		return
	var path: PackedVector3Array = (s["path"] as Callable).call()
	var a := camera.unproject_position(path[0])
	var b := camera.unproject_position(path[path.size() - 1])
	var want := b - a
	if want.length() < 1.0:
		want = Vector2(0, 1)
	var err := rad_to_deg(absf(vec.angle_to(want)))
	if err <= StealthTuning.SWIPE_MATCH_DEG:
		_land()
	else:
		_fail()


func _on_touch(at: Vector2) -> void:
	if not _reading():
		return
	var s: Dictionary = steps[step_i]
	if s["type"] != "tap":
		return
	var p: Vector3 = (s["point"] as Callable).call()
	if camera.unproject_position(p).distance_to(at) <= StealthTuning.TAP_TARGET_PX:
		_land()


## A beat lands: freeze-frame, thud, camera punch, and the two bodies react.
func _land() -> void:
	var s: Dictionary = steps[step_i]
	hitstop = StealthTuning.HIT_STOP
	punch = 1.0
	sfx.play("thud", 2.0, 0.9 + _rng.randf() * 0.15)
	player.set_overlay(s.get("ok_player", {}), 0.06)
	if kind == "aerial":
		player.finish_aerial(guard.y)
	if s.get("finisher", false) and kind == "pulldown":
		guard.set_overlay(s.get("ok_guard", {}), 0.06)
		guard.pull_over(_anchor["out"])
	elif s.get("finisher", false):
		guard.set_overlay({}, 0.1)
		guard.knock_out(_tuck_spot())
	else:
		guard.set_overlay(s.get("ok_guard", {}), 0.06)
	phase = "beat"
	phase_t = 0.0


func _fail() -> void:
	sfx.play("fail", -2.0)
	if kind == "pulldown":
		# she was looking straight down at you: the radio comes up
		event.emit("SHE SAW YOU", StealthTuning.COL_THREAT)
		_result = "pull_failed"
		guard.set_overlay({}, 0.1)
		guard.spot()
		_outro()
		return
	if kind == "aerial":
		player.finish_aerial(guard.y)
		player.pos = _spot
		kind = "takedown"
	if kind == "takedown":
		# it breaks free and shouts: straight into a brawl
		event.emit("BROKE FREE", StealthTuning.COL_THREAT)
		finished.emit("broke_free", guard)
		start_brawl(guard, "failed")
		return
	_result = "brawl_lost"
	player.set_overlay(Infiltrator.POSE_HIT, 0.05)
	guard.set_overlay(PoseRig.mirror(Guard.POSE_RECOIL), 0.08)
	player.knock_back(guard.pos)
	punch = 1.6
	event.emit("COUNTERED", StealthTuning.COL_THREAT)
	_outro()


func _win() -> void:
	var silent := kind != "brawl"
	_result = "takedown" if silent else "brawl_won"
	var text := "SILENT TAKEDOWN"
	match kind:
		"aerial":
			text = "AERIAL TAKEDOWN"
		"pulldown":
			text = "OVER THE RAIL"
		"brawl":
			text = "NEUTRALIZED"
	event.emit(text, StealthTuning.COL_SAFE if silent else StealthTuning.COL_SUSPECT)
	sfx.play("chime", -6.0)
	_outro()


func _outro() -> void:
	phase = "outro"
	phase_t = 0.0
	want_scale = 1.0
	thumb.set_combat(false)


func _close() -> void:
	active = false
	cooldown = 0.7
	player.clear_overlay(0.3)
	if kind == "pulldown":
		# either way it ends on the deck: over the rail behind her, or up
		# into her face if she braced — never back down the pipe
		player.climb()
	if guard.state == Guard.State.BRAWL:
		guard.state = Guard.State.SUSPICIOUS
		guard.suspicious_t = 4.0
		guard.set_overlay({}, 0.3)
	_mesh.clear_surfaces()
	finished.emit(_result, guard)


## Where the body ends up: tucked against the nearest cover at its height,
## out of the lane — and never off the edge of its deck.
func _tuck_spot() -> Vector2:
	var best := guard.pos
	var best_d := 3.2
	for b in level.boxes:
		if b["kind"] in ["door", "wall", "deck", "column"] or b["open"] or not b["see"]:
			continue
		if float(b["y1"]) < guard.y + 0.3 or float(b["y0"]) > guard.y + 1.8:
			continue
		var mn: Vector2 = b["min"]
		var mx: Vector2 = b["max"]
		var q := Vector2(clampf(guard.pos.x, mn.x, mx.x), clampf(guard.pos.y, mn.y, mx.y))
		var d := q.distance_to(guard.pos)
		if d < best_d and d > 0.01:
			best_d = d
			best = q + (guard.pos - q).normalized() * 0.55
	if guard.spec.has("bounds") and not guard._in_bounds(best):
		return guard.pos
	return best


func remaining() -> float:
	if not active or phase != "prompt":
		return 0.0
	var s: Dictionary = steps[step_i]
	return clampf(1.0 - step_t / float(s["window"]), 0.0, 1.0)


func label() -> String:
	if not active or step_i >= steps.size():
		return ""
	return steps[step_i]["label"]


## Where on screen the current prompt sits, for the countdown ring.
func anchor_screen() -> Vector2:
	if not active or phase != "prompt":
		return Vector2(-100, -100)
	var s: Dictionary = steps[step_i]
	if s["type"] == "tap":
		return camera.unproject_position((s["point"] as Callable).call())
	var path: PackedVector3Array = (s["path"] as Callable).call()
	return camera.unproject_position(path[path.size() / 2])


## The camera over the player's shoulder, looking at the guard's chest. The
## shaft takedowns frame themselves: the aerial from above and behind the
## guard, the pull-down from out in the shaft looking up at the rail.
func ots_view() -> Transform3D:
	if kind == "aerial" and guard != null:
		var back := Vector3(-guard.facing.x, 0, -guard.facing.y)
		var side := back.cross(Vector3.UP).normalized()
		var at := guard.chest() + back * 3.2 + side * 1.2 + Vector3.UP * 3.0
		at = level.cam_clamp(at, guard.pos)
		return Transform3D(Basis.IDENTITY, at).looking_at(guard.chest() + Vector3.UP * 0.6, Vector3.UP)
	if kind == "pulldown" and guard != null and not _anchor.is_empty():
		var out: Vector2 = _anchor["out"]
		var o := Vector3(out.x, 0, out.y)
		var hand: Vector3 = _anchor["pos"]
		var side := o.cross(Vector3.UP).normalized()
		var at := hand + o * 3.6 + side * 1.4 + Vector3.DOWN * 1.0
		at = level.cam_clamp(at, player.pos)
		return Transform3D(Basis.IDENTITY, at).looking_at(hand.lerp(guard.chest(), 0.6), Vector3.UP)
	var p := player.world_pos() + Vector3.UP * 1.55
	var g := guard.chest() if guard != null else p + Vector3.FORWARD
	var full: Vector3 = _ots_candidates(p, g)[_cam_pick]
	# never inside a wall: pull in along the line until it clears
	var near := level.occluders_near(player.pos, 3.5)
	var at := p.lerp(full, 0.3)
	for k in [1.0, 0.8, 0.6, 0.45]:
		if not Level.segment_blocked(p, p.lerp(full, k * 1.15), near):
			at = p.lerp(full, k)
			break
	var t := Transform3D(Basis.IDENTITY, at)
	return t.looking_at(p.lerp(g, 0.7) + Vector3.DOWN * 0.2, Vector3.UP)


## Where the fight camera may sit, best first: over either shoulder, far
## enough back that both bodies are in frame; side-on, for a fight backed into
## a wall; and overhead, which always has room.
func _ots_candidates(p: Vector3, g: Vector3) -> Array:
	var flat := Vector3(g.x - p.x, 0, g.z - p.z)
	if flat.length() < 0.05:
		flat = Vector3(player.heading.x, 0, player.heading.y)
	flat = flat.normalized()
	var r := flat.cross(Vector3.UP).normalized()
	return [
		p - flat * 2.2 + Vector3.UP * 0.4 + r * 0.85,
		p - flat * 2.2 + Vector3.UP * 0.4 - r * 0.85,
		p + r * 2.3 - flat * 0.5 + Vector3.UP * 0.55,
		p - r * 2.3 - flat * 0.5 + Vector3.UP * 0.55,
		p - flat * 0.7 + Vector3.UP * 2.3,
	]


## Pick the camera spot once per fight, so it never swaps sides mid-exchange.
func _pick_shoulder() -> void:
	var p := player.world_pos() + Vector3.UP * 1.55
	var near := level.occluders_near(player.pos, 3.5)
	var cands := _ots_candidates(p, guard.chest())
	_cam_pick = cands.size() - 1
	for i in cands.size():
		if not Level.segment_blocked(p, p.lerp(cands[i], 1.15), near):
			_cam_pick = i
			return


# ---- drawing the prompts -------------------------------------------------------
func _draw_prompts() -> void:
	_mesh.clear_surfaces()
	if phase != "prompt" or step_t < 0.06:
		return
	var s: Dictionary = steps[step_i]
	var left := remaining()
	var cam := camera.global_position
	var pulse := 0.5 + 0.5 * sin(thumb.clock * 14.0)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if s.has("threat"):
		var threat: PackedVector3Array = (s["threat"] as Callable).call()
		_ribbon(threat, cam, 0.05, StealthTuning.COL_THREAT, 0.75, fmod(thumb.clock * 2.2, 1.0), false)
	if s["type"] == "tap":
		var p: Vector3 = (s["point"] as Callable).call()
		var col := StealthTuning.COL_PROMPT.lerp(StealthTuning.COL_THREAT, 1.0 - left)
		_ring(p, cam, 0.16 + 0.05 * pulse, 0.035, col, 1.0)
		_ring(p, cam, 0.3 * left + 0.06, 0.02, col, 0.6)
		_ring(p, cam, 0.03, 0.03, Color.WHITE, 1.0)
	else:
		var path: PackedVector3Array = (s["path"] as Callable).call()
		var col := StealthTuning.COL_PROMPT.lerp(StealthTuning.COL_THREAT, (1.0 - left) * 0.8)
		_ribbon(path, cam, 0.075, col, 0.9, fmod(thumb.clock * 1.6, 1.0), true)
	_mesh.surface_end()


## A camera-facing ribbon along `pts`, brightest at the travelling comet `u`,
## with an arrowhead at the end if `arrow`.
func _ribbon(pts: PackedVector3Array, cam: Vector3, width: float, col: Color,
		alpha: float, u: float, arrow: bool) -> void:
	var n := pts.size()
	if n < 2:
		return
	var sides: Array = []
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var v := (cam - pts[i]).normalized()
		sides.append(t.cross(v).normalized() * width * 0.5)
	for i in n - 1:
		var u0 := float(i) / (n - 1)
		var u1 := float(i + 1) / (n - 1)
		var c0 := _comet(col, alpha, u0, u)
		var c1 := _comet(col, alpha, u1, u)
		var a0: Vector3 = pts[i] - sides[i]
		var b0: Vector3 = pts[i] + sides[i]
		var a1: Vector3 = pts[i + 1] - sides[i + 1]
		var b1: Vector3 = pts[i + 1] + sides[i + 1]
		_tri(a0, b0, b1, c0, c0, c1)
		_tri(a0, b1, a1, c0, c1, c1)
	if arrow:
		var end := pts[n - 1]
		var t := (pts[n - 1] - pts[n - 2]).normalized()
		var side: Vector3 = (sides[n - 1] as Vector3).normalized() * width * 1.6
		var tip := end + t * width * 3.2
		var head := Color(col.r, col.g, col.b, alpha)
		_tri(end - side, end + side, tip, head, head, Color(1, 1, 1, alpha))


func _comet(col: Color, alpha: float, at: float, u: float) -> Color:
	var d := absf(at - u)
	var glow := clampf(1.0 - d / 0.18, 0.0, 1.0)
	var c := col.lerp(Color.WHITE, glow * 0.8)
	c.a = alpha * (0.55 + 0.45 * glow)
	return c


func _ring(centre: Vector3, cam: Vector3, radius: float, width: float, col: Color, alpha: float) -> void:
	var v := (cam - centre).normalized()
	var r := v.cross(Vector3.UP).normalized()
	var up := r.cross(v).normalized()
	var c := Color(col.r, col.g, col.b, alpha)
	var segs := 20
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var d0 := r * cos(a0) + up * sin(a0)
		var d1 := r * cos(a1) + up * sin(a1)
		var in0 := centre + d0 * maxf(radius - width, 0.0)
		var out0 := centre + d0 * radius
		var in1 := centre + d1 * maxf(radius - width, 0.0)
		var out1 := centre + d1 * radius
		_tri(in0, out0, out1, c, c, c)
		_tri(in0, out1, in1, c, c, c)


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	_mesh.surface_set_color(ca)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(cb)
	_mesh.surface_add_vertex(b)
	_mesh.surface_set_color(cc)
	_mesh.surface_add_vertex(c)


func abort() -> void:
	if active:
		active = false
		thumb.set_combat(false)
		want_scale = 1.0
		_mesh.clear_surfaces()
	ots = 0.0
	hitstop = 0.0
