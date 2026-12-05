class_name Patrol
extends Node3D
## Streams sentinels down the hallway and keeps the detection meter.
##
## A small pool is recycled rather than spawned and freed: the units carry a
## skinned model each, and the hallway only ever has a few in sight.

const POOL := 4
const SPAWN_AHEAD := 70.0    ## where a recycled unit reappears
const CULL_BEHIND := 6.0     ## how far past the camera a unit survives

var detection := 0.0         ## 0 .. 1; at 1 the player has been spotted
var spotted := false

var _units: Array[Sentinel] = []
var _rng := RandomNumberGenerator.new()
var _next_gap := 0.0


func _ready() -> void:
	_rng.randomize()
	for i in POOL:
		var unit := Sentinel.new()
		add_child(unit)
		_units.append(unit)
	reset()


## Scatter the pool back down the corridor and clear the meter. `from_z` is
## the camera's position in the hall's space, because the camera travels now:
## sentinels hold station in the world and are passed, rather than being slid
## backwards past a camera that never moves.
func reset(from_z: float = 0.0) -> void:
	detection = 0.0
	spotted = false
	# the first unit sits well down the corridor: a sentinel 28 m from the
	# start line is on top of you three seconds into the run
	var z := from_z - 60.0
	for unit in _units:
		unit.reset(z, _rng)
		z -= _rng.randf_range(30.0, 46.0)
	_next_gap = _rng.randf_range(30.0, 46.0)


## Advance the patrol and fold every cone the player is standing in into one
## detection meter. Returns true on the frame the player is first spotted.
func step(delta: float, cam_z: float, player_pos: Vector3) -> bool:
	var seen := 0.0
	for unit in _units:
		unit.step(delta, 0.0)
		if unit.position.z > cam_z + CULL_BEHIND:
			var furthest := cam_z
			for other in _units:
				furthest = minf(furthest, other.position.z)
			unit.reset(furthest - _rng.randf_range(30.0, 46.0), _rng)
		seen = maxf(seen, unit.sense(player_pos))

	if seen > 0.0:
		detection = minf(1.0, detection + seen * delta / Tuning.DETECT_FILL)
	else:
		detection = maxf(0.0, detection - delta / Tuning.DETECT_DECAY)

	# every unit shows the meter, so the warning is visible even from the cone
	# you are not standing in
	for unit in _units:
		unit.alert = detection

	if detection >= 1.0 and not spotted:
		spotted = true
		return true
	if detection <= 0.0:
		spotted = false
	return false
