class_name Lure
extends Node3D
## The gadget: a distraction bolt that is also a micro-EMP.
##
## Thrown along the runner's facing, it flies flat, bounces off whatever it
## hits (losing speed each time) and clanks on every impact — each clank is a
## noise burst that pulls guards in range to Amber, walking over to look. It
## carries a proximity fuse for cameras: passing within EMP_RADIUS of a live
## one blinds it.

var level: Level
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var y := 1.0
var travelled := 0.0
var bounces := 0
var alive := true
var fused := false               ## the EMP has gone off
var _trail: Array = []
var _mesh: MeshInstance3D


func throw(lvl: Level, from: Vector2, dir: Vector2, height: float) -> void:
	level = lvl
	pos = from + dir * 0.5
	vel = dir.normalized() * StealthTuning.LURE_SPEED
	y = height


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
