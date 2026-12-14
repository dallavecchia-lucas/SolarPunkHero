class_name Lure
extends Node3D
## The gadget: a distraction bolt that is also a micro-EMP.
##
## Thrown along the runner's facing, it flies flat, bounces off whatever it
## hits (losing speed each time) and clanks on every impact — each clank is a
## noise burst that pulls guards in range to Amber, walking over to look. It
## carries a proximity fuse for cameras: passing within EMP_RADIUS of a live
## one blinds it.
##
## In the shaft it has two more ways to fly. Tapped with the wings out it is a
## DECOY: dropped, it flutters down onto the first deck below and clanks
## there. Tapped on the snap-hook it is MAGNETIC: it zips to the deck you are
## aiming at (or the far side of the one over your head) and sticks, buzzing,
## so whoever is up there walks over to look.

var level: Level
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var y := 1.0
var travelled := 0.0
var bounces := 0
var alive := true
var fused := false               ## the EMP has gone off
var mode := "flat"               ## flat | drop | stick
var vy := 0.0
var target := Vector3.ZERO
var stuck := false
var buzz := 0
var _buzz_t := 0.0
var _t := 0.0
var _trail: Array = []
var _mesh: MeshInstance3D


func throw(lvl: Level, from: Vector2, dir: Vector2, height: float) -> void:
	level = lvl
	pos = from + dir * 0.5
	vel = dir.normalized() * StealthTuning.LURE_SPEED
	y = height


## Let it go from the wings: it keeps some of the glider's way, and flutters.
func drop(lvl: Level, from: Vector3, carry: Vector2) -> void:
	level = lvl
	mode = "drop"
	pos = Vector2(from.x, from.z)
	y = from.y - 0.3
	vel = carry * 0.55
	vy = -1.0


## Fire it at a point on a deck; it sticks and buzzes there.
func stick(lvl: Level, from: Vector3, to: Vector3) -> void:
	level = lvl
	mode = "stick"
	pos = Vector2(from.x, from.z)
	y = from.y
	target = to


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.11
	m.height = 0.22
	_mesh.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color8(120, 230, 255)
	_mesh.material_override = mat
	add_child(_mesh)
	var glow := OmniLight3D.new()
	glow.light_color = Color8(120, 220, 255)
	glow.omni_range = 2.5
	glow.light_energy = 1.4
	add_child(glow)


## Advance; returns the events this frame produced: {type: "clank"|"emp", at}.
func step(delta: float, cams: Array) -> Array:
	var events: Array = []
	if not alive:
		return events
	_t += delta
	if mode == "drop":
		return _step_drop(delta)
	if mode == "stick":
		return _step_stick(delta)
	var steps := 3
	for i in steps:
		var dt := delta / steps
		var next := pos + vel * dt
		var hit := _hit(next)
		if not hit.is_empty():
			# reflect off the face we came through
			var mn: Vector2 = hit["min"]
			var mx: Vector2 = hit["max"]
			var was_x := pos.x < mn.x or pos.x > mx.x
			var was_z := pos.y < mn.y or pos.y > mx.y
			if was_x:
				vel.x = -vel.x
			if was_z or not was_x:
				vel.y = -vel.y
			vel *= 0.55
			bounces += 1
			events.append({"type": "clank", "at": pos})
			if bounces > StealthTuning.LURE_BOUNCES or vel.length() < 3.0:
				alive = false
				break
			continue
		travelled += pos.distance_to(next)
		pos = next
	if alive and travelled >= StealthTuning.LURE_RANGE:
		alive = false
		events.append({"type": "clank", "at": pos})
	if not fused:
		for cam in cams:
			var c: SecCamera = cam
			if not c.is_active():
				continue
			var e := c.eye()
			if Vector3(pos.x, y, pos.y).distance_to(e) <= StealthTuning.EMP_RADIUS:
				fused = true
				events.append({"type": "emp", "at": pos})
				break
	position = Vector3(pos.x, y, pos.y)
	for e in events:
		e["y"] = y - 1.0
	return events


func _step_drop(delta: float) -> Array:
	var events: Array = []
	vy = maxf(vy - 9.0 * delta, -4.2)
	vel *= pow(0.6, delta)
	# the flutter: a lazy side-to-side as it falls
	var side := Vector2(-vel.y, vel.x).normalized() if vel.length() > 0.1 else Vector2.RIGHT
	var next := pos + (vel + side * sin(_t * 7.0) * 1.4) * delta
	var floor_here := level.floor_below(next, y)
	if _hit(next).is_empty():
		pos = next
	else:
		vel = -vel * 0.4
	y += vy * delta
	if y <= floor_here + 0.12:
		y = floor_here + 0.12
		alive = false
		events.append({"type": "clank", "at": pos, "y": floor_here + 0.5})
	elif _t > 8.0:
		alive = false
	position = Vector3(pos.x, y, pos.y)
	rotation = Vector3(sin(_t * 9.0) * 0.6, _t * 4.0, 0)
	return events


func _step_stick(delta: float) -> Array:
	var events: Array = []
	if not stuck:
		var at := Vector3(pos.x, y, pos.y)
		var to := target - at
		var d := to.length()
		var stepv := minf(StealthTuning.LURE_SPEED * 1.3 * delta, d)
		at += to / maxf(d, 0.001) * stepv
		pos = Vector2(at.x, at.z)
		y = at.y
		if d - stepv < 0.05:
			stuck = true
			_buzz_t = 0.0
	else:
		_buzz_t -= delta
		if _buzz_t <= 0.0:
			_buzz_t = 0.9
			buzz += 1
			events.append({"type": "clank", "at": pos, "y": y + 0.4})
			if buzz >= 3:
				alive = false
		position = Vector3(pos.x, y, pos.y) + Vector3(sin(_t * 60.0), 0, cos(_t * 53.0)) * 0.03
		return events
	position = Vector3(pos.x, y, pos.y)
	return events


func _hit(p: Vector2) -> Dictionary:
	for b in level.boxes:
		if b["open"]:
			continue
		if float(b["y1"]) < y or float(b["y0"]) > y:
			continue
		var mn: Vector2 = b["min"]
		var mx: Vector2 = b["max"]
		if p.x > mn.x - 0.1 and p.x < mx.x + 0.1 and p.y > mn.y - 0.1 and p.y < mx.y + 0.1:
			return b
	return {}
