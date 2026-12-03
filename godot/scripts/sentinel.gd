class_name Sentinel
extends Node3D
## An enemy unit: the Iron Sentinel, its rifle, and the vision cone that makes
## the stealth readable.
##
## The cone is not decoration — `sense()` is the same cone, so what the player
## sees is exactly what is tested. Half-angle, range and eye height are shared
## between the mesh and the test for that reason; change them in Tuning and
## both follow.

enum Kind { SWEEPER, PACER }

const EYE_HEIGHT := 1.55

var kind: int = Kind.SWEEPER
var alert := 0.0            ## 0 unaware .. 1 spotted, driven by the manager
var _facing := 0.0          ## yaw, radians, 0 = looking back down the corridor
var _sweep_phase := 0.0
var _pace_phase := 0.0
var _pace_x := 0.0
var _home_x := 0.0

var _model: Node3D
var _anim: AnimationPlayer
var _cone: MeshInstance3D
var _cone_mat: ShaderMaterial
var _floor: MeshInstance3D
var _floor_mat: ShaderMaterial
var _mount: BoneAttachment3D
var _gun: Node3D


func _ready() -> void:
	var scn: PackedScene = load("res://assets/sentinel.glb")
	_model = scn.instantiate()
	_model.rotation.y = PI    # glTF faces +Z, Godot faces -Z
	add_child(_model)

	_anim = _model.find_child("AnimationPlayer", true, false)
	_attach_gun()
	_build_cone()


## The rifle rides with the right hand. The hand bone's own axes are no use
## for aiming it — parented flat, the gun points at the floor — so the mount
## supplies the POSITION each frame and the unit's own facing supplies the
## ORIENTATION. The barrel then always points where the sentinel is looking,
## which is the only thing the player needs to read at this size.
func _attach_gun() -> void:
	var skel: Skeleton3D = _model.find_child("Skeleton3D", true, false)
	if skel == null:
		return
	var bone := skel.find_bone("mixamorig_RightHand")
	if bone < 0:
		return
	var mount := BoneAttachment3D.new()
	mount.bone_name = "mixamorig_RightHand"
	mount.bone_idx = bone
	skel.add_child(mount)

	_mount = mount

	var gun_scn: PackedScene = load("res://assets/gun.glb")
	_gun = gun_scn.instantiate()
	add_child(_gun)   # kept out of the bone's frame; posed in _aim_gun()


func _build_cone() -> void:
	var reach := Tuning.VISION_RANGE
	var cone := CylinderMesh.new()
	cone.top_radius = tan(deg_to_rad(Tuning.VISION_HALF_ANGLE)) * reach
	cone.bottom_radius = 0.0
	cone.height = reach
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false

	_cone_mat = ShaderMaterial.new()
	_cone_mat.shader = load("res://shaders/vision_cone.gdshader")
	_cone_mat.set_shader_parameter("length_m", reach)

	_cone = MeshInstance3D.new()
	_cone.mesh = cone
	_cone.material_override = _cone_mat
	# lay the cone down the -Z axis with its apex on the eye
	_cone.rotation_degrees = Vector3(-90, 0, 0)
	_cone.position = Vector3(0, EYE_HEIGHT, -reach * 0.5)
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cone)

	_build_floor_patch(reach)


## The same cone, flattened onto the deck. This is the part the player reads.
func _build_floor_patch(reach: float) -> void:
	var half_w := tan(deg_to_rad(Tuning.VISION_HALF_ANGLE)) * reach
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# a wedge: apex under the eye, mouth `reach` metres ahead
	var verts := [
		Vector3(0, 0, 0), Vector3(-half_w, 0, -reach), Vector3(half_w, 0, -reach),
	]
	var uvs := [Vector2(0.5, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0)]
	for i in 3:
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])
	st.generate_normals()

	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = load("res://shaders/vision_floor.gdshader")

	_floor = MeshInstance3D.new()
	_floor.mesh = st.commit()
	_floor.material_override = _floor_mat
	_floor.position.y = 0.02       # just off the deck, to beat z-fighting
	_floor.extra_cull_margin = reach
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor)


## Place this unit at the far end of the corridor and deal it a behaviour.
func reset(at_z: float, rng: RandomNumberGenerator) -> void:
	kind = Kind.PACER if rng.randf() < 0.45 else Kind.SWEEPER
	_home_x = rng.randf_range(-Tuning.STEER_LIMIT, Tuning.STEER_LIMIT)
	_pace_phase = rng.randf_range(0.0, TAU)
	_sweep_phase = rng.randf_range(0.0, TAU)
	alert = 0.0
	position = Vector3(_home_x, 0.0, at_z)

	if _anim != null:
		var clip := "Crouch_Walk_Left_with_Gun_inplace" if kind == Kind.PACER else "Casual_Walk"
		if _anim.has_animation(clip):
			_anim.play(clip)
			_anim.seek(rng.randf_range(0.0, 1.0), true)


func step(delta: float, advanced: float) -> void:
	position.z += advanced          # the world streams past; the unit holds station

	_sweep_phase += delta * Tuning.VISION_SWEEP_SPEED
	if kind == Kind.PACER:
		# walks across the corridor, looking where it is going
		_pace_phase += delta * 0.6
		_pace_x = sin(_pace_phase) * Tuning.STEER_LIMIT * 0.8
		position.x = clampf(_home_x * 0.3 + _pace_x, -Tuning.STEER_LIMIT, Tuning.STEER_LIMIT)
		_facing = deg_to_rad(Tuning.VISION_SWEEP_ARC * 0.6) * cos(_pace_phase)
	else:
		# stands and sweeps the corridor mouth
		_facing = deg_to_rad(Tuning.VISION_SWEEP_ARC) * sin(_sweep_phase)

	# sentinels face back down the corridor, toward oncoming traffic
	rotation.y = PI + _facing
	_aim_gun()
	_cone_mat.set_shader_parameter("alert", alert)
	_floor_mat.set_shader_parameter("alert", alert)


## Hand position, unit orientation. The model's long axis is +X, so a quarter
## turn puts the barrel down the unit's forward axis.
func _aim_gun() -> void:
	if _gun == null or _mount == null:
		return
	var basis := global_transform.basis * Basis.from_euler(Vector3(deg_to_rad(-6), PI * 0.5, 0))
	var grip := _mount.global_position + global_transform.basis * Vector3(0.0, -0.04, -0.12)
	_gun.global_transform = Transform3D(basis, grip)


func eye_position() -> Vector3:
	return global_position + Vector3(0, EYE_HEIGHT, 0)


## How squarely the player sits in this unit's cone: 0 outside, 1 well inside.
## Deliberately the same cone the shader draws.
func sense(player_pos: Vector3) -> float:
	var to_player := player_pos - eye_position()
	var dist := to_player.length()
	if dist > Tuning.VISION_RANGE or dist < 0.01:
		return 0.0

	var facing := -global_transform.basis.z
	var cos_angle := facing.dot(to_player / dist)
	var edge := cos(deg_to_rad(Tuning.VISION_HALF_ANGLE))
	if cos_angle <= edge:
		return 0.0

	# softer at the rim and at maximum range, so the edges of the cone are a
	# warning rather than a trip wire
	var angular := smoothstep(edge, lerpf(edge, 1.0, 0.45), cos_angle)
	var ranged := 1.0 - smoothstep(Tuning.VISION_RANGE * 0.65, Tuning.VISION_RANGE, dist)
	return angular * maxf(ranged, 0.25)
