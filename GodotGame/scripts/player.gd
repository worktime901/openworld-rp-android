extends CharacterBody3D

## On-foot character: CharacterBody3D movement relative to the camera,
## sprint/jump, procedural walk-cycle animation on the blocky figure.
## Seated mode (while driving) disables physics and collision entirely.

var seated := false
var walk_speed := 6.5
var sprint_speed := 10.5

var _visual: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _collision: CollisionShape3D
var _walk_phase := 0.0

func _ready() -> void:
	add_to_group("player")
	BuildUtil.ensure_actions()

	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	_collision = CollisionShape3D.new()
	_collision.shape = cap
	_collision.position.y = 0.9
	add_child(_collision)

	_visual = BuildUtil.make_person(self, Color(0.95, 0.48, 0.10))
	_leg_l = _visual.get_node("LegL") as Node3D
	_leg_r = _visual.get_node("LegR") as Node3D
	_arm_l = _visual.get_node("ArmL") as Node3D
	_arm_r = _visual.get_node("ArmR") as Node3D
	floor_snap_length = 0.4

func get_facing_yaw() -> float:
	return _visual.rotation.y if _visual else rotation.y

func set_seated(value: bool) -> void:
	seated = value
	set_physics_process(not value)
	visible = not value
	if _collision:
		_collision.set_deferred("disabled", value)
	if value:
		velocity = Vector3.ZERO

func _physics_process(delta: float) -> void:
	if seated:
		return

	var forward := Vector3.FORWARD
	var right := Vector3.RIGHT
	var cam := get_viewport().get_camera_3d()
	if cam:
		var basis := cam.global_transform.basis
		forward = -basis.z
		forward.y = 0.0
		right = basis.x
		right.y = 0.0
		if forward.length() > 0.001:
			forward = forward.normalized()
		if right.length() > 0.001:
			right = right.normalized()

	var input_dir := Vector3.ZERO
	if Input.is_action_pressed("move_forward"):
		input_dir += forward
	if Input.is_action_pressed("move_back"):
		input_dir -= forward
	if Input.is_action_pressed("move_right"):
		input_dir += right
	if Input.is_action_pressed("move_left"):
		input_dir -= right
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var speed: float = sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target := input_dir * speed
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.lerp(target, clamp(delta * 12.0, 0.0, 1.0))
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	var gravity := ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) as float
	if is_on_floor():
		if Input.is_action_just_pressed("jump"):
			velocity.y = 8.5
	elif velocity.y > -30.0:
		velocity.y -= gravity * 2.2 * delta

	move_and_slide()

	var ground_speed := Vector2(velocity.x, velocity.z).length()
	if ground_speed > 0.4:
		var target_yaw := atan2(-input_dir.x, -input_dir.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, clamp(delta * 12.0, 0.0, 1.0))
		_walk_phase += delta * ground_speed * 1.7
		var swing: float = sin(_walk_phase) * 0.65 * clampf(ground_speed / walk_speed, 0.0, 1.0)
		if _leg_l:
			_leg_l.rotation.x = swing
			_leg_r.rotation.x = -swing
			_arm_l.rotation.x = -swing * 0.8
			_arm_r.rotation.x = swing * 0.8
		_visual.position.y = abs(sin(_walk_phase)) * 0.07
	else:
		if _leg_l:
			_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, clamp(delta * 10.0, 0.0, 1.0))
			_leg_r.rotation.x = _leg_l.rotation.x
			_arm_l.rotation.x = _leg_l.rotation.x
			_arm_r.rotation.x = _leg_l.rotation.x
		_visual.position.y = 0.0
