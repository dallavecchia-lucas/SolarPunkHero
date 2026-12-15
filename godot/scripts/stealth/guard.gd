class_name Guard
extends Node3D
## One guard: the sentinel model, a stun baton, a vision cone, and the
## three-tier alert machine from the spec.
##
##   UNAWARE     blue cone. Sweeps or walks its route. Takedown-able from
##               behind or the flank.
##   SUSPICIOUS  amber cone, narrower and longer — a flashlight. Heard you, saw
##               a lure land, or glimpsed you at the edge of the cone. It stops,
##               turns to the disturbance (walks to it, for a lure or a fight)
##               and looks round for SUSPICIOUS_TIME, then goes back to work.
##               Still takedown-able if its back is to you: it is distracted.
##   RADIO       red cone. Sustained sight, or you ran into it. A 1.2 s wind-up
##               to the shoulder radio, then a facility-wide Red Lockdown.
##               Reach it inside the wind-up and it is a Panic Brawl instead.
##
## plus BRAWL (the CQC director owns it), DOWN (out cold, tucked away) and
## PURSUE (a lockdown pursuit unit: no cone, runs you down).
##
## In the shaft a guard stands on a deck (`floor`), never leaves it (`bounds`)
## and may look across the pipe instead of along the floor (`pitch`): the
## Sky-Watcher up at 50°, the Overlook Sentry down at 52°. Suspicious, either
## turns the whole cone onto what it heard, wherever that is.

enum State { UNAWARE, SUSPICIOUS, RADIO, BRAWL, DOWN, PURSUE }

const EYE := StealthTuning.GUARD_EYE
const RADIUS := 0.36

## Hand to the collar radio, head turned into it.
const POSE_RADIO := {
	"mixamorig_Neck": Vector3(12, 22, 0),
	"mixamorig_LeftArm": Vector3(70, 0, -10),
	"mixamorig_LeftForeArm": Vector3(-150, 0, 0),
}
## Baton cocked high over the right shoulder.
const POSE_WINDUP := {
	"mixamorig_Spine": Vector3(-6, -28, 0),
	"mixamorig_LeftArm": Vector3(-30, 0, 40),
	"mixamorig_LeftForeArm": Vector3(-70, 0, 0),
	"mixamorig_RightArm": Vector3(30, 0, 30),
	"mixamorig_RightForeArm": Vector3(60, 0, 0),
}
## Swing checked — thrown off balance by the parry.
const POSE_RECOIL := {
	"mixamorig_Spine": Vector3(-18, 20, 0),
	"mixamorig_Neck": Vector3(-14, 0, 0),
	"mixamorig_LeftArm": Vector3(-10, 0, -30),
	"mixamorig_RightArm": Vector3(-30, 0, 20),
	"mixamorig_LeftUpLeg": Vector3(-20, 0, 0),
	"mixamorig_LeftLeg": Vector3(30, 0, 0),
}
## Folded over a strike to the knee or gut.
const POSE_STAGGER := {
	"mixamorig_Spine": Vector3(38, 0, 0),
	"mixamorig_Spine1": Vector3(12, 0, 0),
	"mixamorig_Neck": Vector3(20, 0, 0),
	"mixamorig_LeftArm": Vector3(60, 0, -60),
	"mixamorig_RightArm": Vector3(60, 0, 60),
	"mixamorig_LeftUpLeg": Vector3(-30, 0, 0),
	"mixamorig_LeftLeg": Vector3(55, 0, 0),
	"mixamorig_RightLeg": Vector3(30, 0, 0),
}
## Caught in the choke: head forced back, hands at the arm round its throat.
const POSE_CHOKED := {
	"mixamorig_Spine": Vector3(-16, 0, 0),
	"mixamorig_Neck": Vector3(-30, 0, 0),
	"mixamorig_LeftArm": Vector3(75, 0, 15),
	"mixamorig_LeftForeArm": Vector3(-120, 0, 0),
	"mixamorig_RightArm": Vector3(75, 0, -15),
	"mixamorig_RightForeArm": Vector3(120, 0, 0),
	"mixamorig_LeftLeg": Vector3(25, 0, 0),
	"mixamorig_RightLeg": Vector3(25, 0, 0),
}
## Limp, for lying on the floor.
const POSE_LIMP := {
	"mixamorig_Neck": Vector3(-10, 25, 0),
	"mixamorig_LeftArm": Vector3(-10, 0, -40),
	"mixamorig_RightArm": Vector3(20, 0, 70),
	"mixamorig_LeftForeArm": Vector3(0, 0, -20),
	"mixamorig_LeftUpLeg": Vector3(-10, 0, -10),
	"mixamorig_RightUpLeg": Vector3(-30, 0, 10),
	"mixamorig_RightLeg": Vector3(50, 0, 0),
}
## A sentry at rest: legs straight, rifle carried low.
const POSE_STAND := {
	"mixamorig_Hips": Vector3(0, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(0, 0, -3),
	"mixamorig_RightUpLeg": Vector3(0, 0, 3),
	"mixamorig_LeftLeg": Vector3(4, 0, 0),
	"mixamorig_RightLeg": Vector3(4, 0, 0),
	"mixamorig_LeftFoot": Vector3(0, 0, 0),
	"mixamorig_RightFoot": Vector3(0, 0, 0),
}

var level: Level
var spec: Dictionary
var state: int = State.UNAWARE
var pos := Vector2.ZERO
var y := 0.0                     ## the deck it stands on
var facing := Vector2(0, 1)
var awareness := 0.0
var interest := Vector2.ZERO     ## what it is looking at / walking to
var interest_y := 0.0            ## ...and how high, for a pitched cone
var investigating := false       ## walk to `interest`, rather than just look
var radio_t := 0.0
var suspicious_t := 0.0
var down_t := 0.0
var pursuer := false
var shave_armed := false         ## we were close to being seen by this one
var shave_spent := false
var heard_player := false
var _react_t := 0.0              ## the "huh?" before turning to a sound

var _route: Array = []
var _route_i := 1
var _wait_t := 0.0
var _sweep := 0.0
var _home := Vector2.ZERO
var _look_dir := Vector2.ZERO
var _stuck_t := 0.0
var _moving := false
var _run := false
var _tuck_to := Vector2.ZERO
var _tuck_from := Vector2.ZERO
var _over := Vector2.ZERO        ## pulled over a railing this way
var _fall_v := 0.0
var _fall_floor := 0.0
var _clip := Rect2()

var cone: VisionCone
var _model: Node3D
var _anim: AnimationPlayer
var rig: PoseRig
var _baton: MeshInstance3D
var _baton_tip: StandardMaterial3D
var _gun: Node3D
var _gun_mount: BoneAttachment3D
var _visor: OmniLight3D

var overlay: Dictionary = {}
var _overlay_from: Dictionary = {}
var _overlay_k := 1.0
var _overlay_time := 0.12
var lie_k := 0.0                 ## 0 standing .. 1 flat on the deck


func setup(lvl: Level, s: Dictionary, as_pursuer: bool = false) -> void:
	level = lvl
	spec = s
	pursuer = as_pursuer


func _ready() -> void:
	var scn: PackedScene = load("res://assets/sentinel.glb")
	_model = scn.instantiate()
	_model.rotation.y = PI
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false)
	for clip in ["Walking", "Running", "Casual_Walk"]:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			PoseRig.pin_root(_anim.get_animation(clip))
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var skel: Skeleton3D = _model.find_child("Skeleton3D", true, false)
	rig = PoseRig.new(skel)
	_attach_kit(skel)

	_visor = OmniLight3D.new()
	_visor.position = Vector3(0, 1.75, -0.4)
	_visor.omni_range = 2.6
	_visor.light_energy = 0.9
	add_child(_visor)

	if not pursuer:
		cone = VisionCone.new()
		add_child(cone)
		cone.setup(level, _range() * StealthTuning.SUSPICIOUS_RANGE_MULT, _half(),
			float(spec.get("pitch", 0.0)))
		if spec.has("floor"):
			var fy: float = spec["floor"]
			var p := float(spec.get("pitch", 0.0))
			if p == 0.0:
				cone.y_band = Vector2(fy - 0.5, fy + 2.6)
				cone.occ_band = Vector2(fy - 0.5, fy + 3.0)
			else:
				var reach := _range() * StealthTuning.SUSPICIOUS_RANGE_MULT
				var far := fy + EYE + sin(deg_to_rad(p)) * reach
				cone.occ_band = Vector2(minf(fy, far) - 2.0, maxf(fy + EYE, far) + 2.0)
				if spec.has("y_clip"):
					cone.set_y_clip(spec["y_clip"])
	reset()


func _range() -> float:
	return float(spec.get("range", StealthTuning.GUARD_RANGE))


func _half() -> float:
	return float(spec.get("half", StealthTuning.GUARD_HALF_DEG))


## The rifle rides the right hand as in the hall build; the stun baton is new,
## in the left — the brawl needs a weapon with a readable swing.
func _attach_kit(skel: Skeleton3D) -> void:
	if skel == null:
		return
	var right := skel.find_bone("mixamorig_RightHand")
	if right >= 0:
		_gun_mount = BoneAttachment3D.new()
		_gun_mount.bone_name = "mixamorig_RightHand"
		_gun_mount.bone_idx = right
		skel.add_child(_gun_mount)
		var gun_scn: PackedScene = load("res://assets/gun.glb")
		_gun = gun_scn.instantiate()
		add_child(_gun)
	var left := skel.find_bone("mixamorig_LeftHand")
	if left >= 0:
		var mount := BoneAttachment3D.new()
		mount.bone_name = "mixamorig_LeftHand"
		mount.bone_idx = left
		skel.add_child(mount)
		_baton = MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.022
		mesh.bottom_radius = 0.028
		mesh.height = 0.55
		_baton.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color8(40, 40, 46)
		_baton.material_override = mat
		_baton.position = Vector3(0, 0.12, 0.05)
		mount.add_child(_baton)
		var tip := MeshInstance3D.new()
		var tm := SphereMesh.new()
		tm.radius = 0.04
		tm.height = 0.08
		tip.mesh = tm
		_baton_tip = StandardMaterial3D.new()
		_baton_tip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_baton_tip.albedo_color = Color8(120, 220, 255)
		tip.material_override = _baton_tip
		tip.position = Vector3(0, 0.28, 0)
		_baton.add_child(tip)


func reset() -> void:
	state = State.UNAWARE if not pursuer else State.PURSUE
	pos = spec.get("pos", Vector2.ZERO)
	y = float(spec.get("floor", 0.0))
	interest_y = y + 1.0
	_over = Vector2.ZERO
	_clip = Rect2()
	_home = pos
	facing = spec.get("facing", Vector2(0, 1))
	if spec.has("route"):
		_route = (spec["route"] as Array).duplicate()
		facing = ((_route[1] as Vector2) - (_route[0] as Vector2)).normalized()
	awareness = 0.0
	radio_t = 0.0
	suspicious_t = 0.0
	investigating = false
	_react_t = 0.0
	_route_i = 1
	_wait_t = 0.0
	_sweep = randf() * TAU
	_look_dir = facing
	lie_k = 0.0
	down_t = 0.0
	shave_armed = false
	shave_spent = false
	overlay = {}
	_overlay_from = {}
	visible = true
	_sync()


func is_active() -> bool:
	return state in [State.UNAWARE, State.SUSPICIOUS, State.RADIO]


func head() -> Vector3:
	return Vector3(pos.x, y + EYE, pos.y)


func chest() -> Vector3:
	return Vector3(pos.x, y + 1.25, pos.y)


func feet() -> Vector3:
	return Vector3(pos.x, y, pos.y)


func pitched() -> bool:
	return float(spec.get("pitch", 0.0)) != 0.0


# ---- senses -----------------------------------------------------------------
## Fold this frame's sight of the player into the awareness meter. Returns
## "suspect" or "spotted" on the frame a threshold is crossed.
func perceive(delta: float, player_head: Vector3) -> String:
	if not is_active() or cone == null:
		return ""
	var seen := cone.sees(player_head)
	var event := ""
	if seen > 0.0:
		var mult := 1.35 if state == State.SUSPICIOUS else 1.0
		var before := awareness
		awareness = minf(1.0, awareness + seen * mult * StealthTuning.AWARE_RATE * delta)
		if state == State.UNAWARE and awareness >= StealthTuning.AWARE_SUSPECT:
			_suspect(Vector2(player_head.x, player_head.z), false)
			interest_y = player_head.y
			event = "suspect"
		elif state == State.SUSPICIOUS:
			interest = Vector2(player_head.x, player_head.z)
			interest_y = player_head.y
			suspicious_t = StealthTuning.SUSPICIOUS_TIME
		if before < 1.0 and awareness >= 1.0 and state != State.RADIO:
			spot()
			event = "spotted"
	else:
		var floor_k := 0.0 if state == State.UNAWARE else 0.0
		awareness = maxf(floor_k, awareness - StealthTuning.AWARE_DECAY * delta)
	return event


## A noise reached this guard. `kind` decides whether it walks over to look.
func hear(at: Vector2, kind: String, at_y: float = NAN) -> bool:
	if not is_active() or state == State.RADIO:
		return false
	var walk := kind in ["lure", "thud", "laser"]
	if state == State.UNAWARE:
		_react_t = StealthTuning.HEAR_REACT
	_suspect(at, walk)
	interest_y = y + 1.0 if is_nan(at_y) else at_y
	if kind == "step":
		awareness = maxf(awareness, StealthTuning.AWARE_SUSPECT * 0.9)
	return true


func _suspect(at: Vector2, walk: bool) -> void:
	state = State.SUSPICIOUS
	interest = at
	investigating = walk or investigating
	suspicious_t = StealthTuning.SUSPICIOUS_TIME + (1.5 if walk else 0.0)
	_stuck_t = 0.0


func spot() -> void:
	state = State.RADIO
	radio_t = 0.0
	awareness = 1.0


## After a lockdown: stay amber and wary for a while, then stand down.
func stand_down() -> void:
	if state == State.RADIO or state == State.SUSPICIOUS:
		state = State.SUSPICIOUS
		investigating = false
		suspicious_t = 3.0
		awareness = StealthTuning.AWARE_SUSPECT


func knock_out(tuck_to: Vector2) -> void:
	state = State.DOWN
	awareness = 0.0
	down_t = 0.0
	_tuck_from = pos
	_tuck_to = tuck_to
	overlay = {}
	_overlay_from = {}


## Yanked over the railing by someone hanging under it: over the edge, and
## all the way down to whatever deck (or floor) is under that side.
func pull_over(out: Vector2) -> void:
	knock_out(pos + out * 1.3)
	_over = out
	_fall_v = 0.0
	_fall_floor = level.floor_below(pos + out * 1.3, y - 0.5)


# ---- behaviour ----------------------------------------------------------------
## One frame of AI. `player` is the player's deck position. Returns "radio" on
## the frame the radio call goes out.
func think(delta: float, player: Vector2) -> String:
	_moving = false
	_run = false
	var out := ""
	match state:
		State.UNAWARE:
			_patrol(delta)
		State.SUSPICIOUS:
			_investigate(delta)
		State.RADIO:
			_turn_to(player - pos, delta, 5.0)
			radio_t += delta
			if radio_t >= StealthTuning.RADIO_WINDUP:
				out = "radio"
				state = State.SUSPICIOUS
				investigating = false
				suspicious_t = 6.0
		State.PURSUE:
			_chase(delta, player)
		State.DOWN:
			down_t += delta
			var k := clampf(down_t / 0.8, 0.0, 1.0)
			lie_k = k
			if _over != Vector2.ZERO:
				var t := clampf(down_t / 0.35, 0.0, 1.0)
				pos = _tuck_from.lerp(_tuck_to, t)
				if t >= 1.0 and y > _fall_floor:
					_fall_v = minf(_fall_v + 22.0 * delta, 30.0)
					y = maxf(_fall_floor, y - _fall_v * delta)
			elif down_t > 0.35:
				var t := clampf((down_t - 0.35) / 0.7, 0.0, 1.0)
				pos = _tuck_from.lerp(_tuck_to, t * t * (3.0 - 2.0 * t))
		_:
			pass
	_sync()
	_aim_cone()
	return out


func _patrol(delta: float) -> void:
	_sweep += delta
	if spec.get("kind", "sweep") == "patrol":
		var target: Vector2 = _route[_route_i]
		if _wait_t > 0.0:
			_wait_t -= delta
			# look about at the end of a leg
			_turn_to(facing.rotated(sin(_sweep * 1.6) * 0.03), delta, 1.0)
			if _wait_t <= 0.0:
				_route_i = (_route_i + 1) % _route.size()
			return
		if pos.distance_to(target) < 0.25:
			_wait_t = spec.get("wait", 1.0)
			if not spec.get("loop", false) and _route_i == _route.size() - 1:
				_route.reverse()
				_route_i = 0
			return
		_walk_to(target, StealthTuning.PATROL_SPEED, delta)
	else:
		if pos.distance_to(_home) > 0.4:
			_walk_to(_home, StealthTuning.PATROL_SPEED, delta)
			return
		var base: Vector2 = spec.get("facing", Vector2(0, 1))
		var arc := deg_to_rad(float(spec.get("sweep", 30.0)))
		_turn_to(base.rotated(arc * sin(_sweep * 0.55)), delta, 1.6)


func _investigate(delta: float) -> void:
	_sweep += delta
	if _react_t > 0.0:
		_react_t -= delta            # freeze for a beat: a jog has time to close
		return
	var to := interest - pos
	if investigating and to.length() > 1.6:
		var before := pos
		_walk_to(interest, StealthTuning.INVESTIGATE_SPEED, delta)
		if pos.distance_to(before) < StealthTuning.INVESTIGATE_SPEED * delta * 0.2:
			_stuck_t += delta
			if _stuck_t > 0.6:
				investigating = false      # blocked: look from here instead
		return
	investigating = false
	# the flashlight sweep: face the disturbance, look either side of it
	_turn_to(to.rotated(sin(_sweep * 2.2) * 0.35) if to.length() > 0.1 else facing, delta, 3.5)
	suspicious_t -= delta
	if suspicious_t <= 0.0:
		state = State.UNAWARE
		awareness = minf(awareness, StealthTuning.AWARE_SUSPECT * 0.5)
		if spec.get("kind", "sweep") == "patrol":
			# rejoin the route at whichever end is nearer
			var best := 0
			for i in _route.size():
				if pos.distance_to(_route[i]) < pos.distance_to(_route[best]):
					best = i
			_route_i = best
			_wait_t = 0.0


func _chase(delta: float, player: Vector2) -> void:
	var to := player - pos
	var goal := player
	# corners: follow the route rather than walking into the wall between us
	if to.length() > 4.0:
		var here := level.progress(pos)
		var there := level.progress(player)
		var s := minf(here.x + 5.0, there.x)
		goal = level.route_point(int(there.y), s)
	_run = true
	_walk_to(goal, StealthTuning.PURSUER_SPEED, delta, 7.0)


func _walk_to(target: Vector2, speed: float, delta: float, turn: float = 4.0) -> void:
	var to := target - pos
	if to.length() < 0.05:
		return
	_turn_to(to, delta, turn)
	var step := to.normalized() * minf(speed * delta, to.length())
	var next := level.collide(pos + step, RADIUS, y, 1.8)
	if not _in_bounds(next):
		return                       # the edge of its deck: it will not step off
	pos = next
	_moving = true


func _in_bounds(p: Vector2) -> bool:
	if not spec.has("bounds"):
		return true
	for r in spec["bounds"]:
		if (r as Rect2).grow(-0.35).has_point(p):
			return true
	return false


func _turn_to(dir: Vector2, delta: float, rate: float) -> void:
	if dir.length() < 0.001:
		return
	var ang := facing.angle_to(dir.normalized())
	facing = facing.rotated(clampf(ang, -rate * delta, rate * delta)).normalized()


func face_now(dir: Vector2) -> void:
	if dir.length() > 0.001:
		facing = dir.normalized()
	_sync()


func _sync() -> void:
	var yaw := atan2(-facing.x, -facing.y)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, y, pos.y))


func _aim_cone() -> void:
	if cone == null:
		return
	if state == State.DOWN or state == State.BRAWL:
		cone.aim(head(), facing, 1.0, 1.0, y, StealthTuning.COL_CALM, 0.0)
		return
	var half := _half()
	var reach := _range()
	var tint := StealthTuning.COL_CALM
	match state:
		State.SUSPICIOUS:
			half = StealthTuning.SUSPICIOUS_HALF_DEG
			reach *= StealthTuning.SUSPICIOUS_RANGE_MULT
			tint = StealthTuning.COL_SUSPECT
		State.RADIO:
			tint = StealthTuning.COL_ALERT
	# the meter shows in the cone before the state changes: it warms as you
	# are being seen
	if state == State.UNAWARE and awareness > 0.0:
		tint = tint.lerp(StealthTuning.COL_SUSPECT, clampf(awareness / StealthTuning.AWARE_SUSPECT, 0.0, 1.0))
	if pitched():
		half = _half() if state == State.UNAWARE else _half() * 0.8
		if state == State.UNAWARE:
			cone.aim(head(), facing, half, reach, y, tint, 1.0)
		else:
			# looking straight at the disturbance, wherever in the pipe it is
			var at := Vector3(interest.x, interest_y, interest.y)
			var axis := at - head()
			if axis.length() < 0.5:
				axis = Vector3(facing.x, 0, facing.y)
			cone.aim3(head(), axis, half, reach, tint, 1.0)
		return
	if spec.has("bounds"):
		# on a deck the floor cone is clipped to the deck under the guard:
		# past its edge there is only air
		for r in spec["bounds"]:
			if (r as Rect2).has_point(pos):
				if r != _clip:
					_clip = r
					cone.set_limits(_clip, 0.08)
				break
	cone.aim(head(), facing, half, reach, y, tint, 1.0)


# ---- animation ----------------------------------------------------------------
func set_overlay(table: Dictionary, blend: float = 0.12) -> void:
	_overlay_from = overlay
	overlay = table
	_overlay_k = 0.0
	_overlay_time = maxf(blend, 0.001)


func animate(delta: float, real_dt: float) -> void:
	var clip := "Running" if _run else "Walking"
	if _anim.current_animation != clip:
		_anim.play(clip)
	var walking := _moving or _run
	_anim.advance(delta if walking else 0.0)
	if not walking:
		rig.apply(POSE_STAND, 1.0)
	if state == State.RADIO:
		rig.apply(POSE_RADIO, clampf(radio_t / 0.25, 0.0, 1.0))

	_overlay_k = minf(1.0, _overlay_k + real_dt / _overlay_time)
	if not overlay.is_empty() or not _overlay_from.is_empty():
		var k := _overlay_k * _overlay_k * (3.0 - 2.0 * _overlay_k)
		var table := PoseRig.mix(_overlay_from, overlay, k)
		var w := lerpf(0.0 if _overlay_from.is_empty() else 1.0, 0.0 if overlay.is_empty() else 1.0, k)
		rig.apply(table, w)
		if _overlay_k >= 1.0:
			_overlay_from = {}
	if state == State.DOWN:
		rig.apply(POSE_LIMP, lie_k)

	# lying down: pivot the whole model about its feet onto its back
	var lie := lie_k * lie_k * (3.0 - 2.0 * lie_k)
	_model.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 * lie) * Basis(Vector3.UP, PI),
		Vector3(0, 0.18 * lie, 0.85 * lie))
	_aim_gun()

	var tip := StealthTuning.COL_CALM
	match state:
		State.SUSPICIOUS:
			tip = StealthTuning.COL_SUSPECT
		State.RADIO, State.PURSUE, State.BRAWL:
			tip = StealthTuning.COL_ALERT
	if _baton_tip != null:
		_baton_tip.albedo_color = tip
	_visor.light_color = tip
	_visor.visible = state != State.DOWN


func _aim_gun() -> void:
	if _gun == null or _gun_mount == null:
		return
	var basis := global_transform.basis * Basis.from_euler(Vector3(deg_to_rad(-6), PI * 0.5, 0))
	if lie_k > 0.0:
		basis = _model.global_transform.basis * Basis(Vector3.UP, PI) * \
			Basis.from_euler(Vector3(deg_to_rad(-6), PI * 0.5, 0))
	var grip := _gun_mount.global_position + basis * Vector3(0.12, -0.04, 0.0)
	_gun.global_transform = Transform3D(basis, grip)
