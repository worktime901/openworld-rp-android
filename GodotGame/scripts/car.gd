extends VehicleBody3D

## Drivable car on the built-in VehicleBody3D physics (raycast suspension,
## per-wheel steering/engine/brake). The same script drives the player's car
## (controlled=true, read from Input actions) and simple AI traffic
## (ai_mode=true, follows a waypoint loop on roads).

@export var body_color := Color(0.80, 0.10, 0.10)
var controlled := false
var ai_mode := false
var ai_route: Array[Vector3] = []
var ai_index := 0
var fuel := 100.0

var _wheels: Array[VehicleWheel3D] = []
var _front_wheels: Array[VehicleWheel3D] = []
var _rear_wheels: Array[VehicleWheel3D] = []
var _tire_pivots: Array = []
var _engine_smooth := 0.0
var _last_delta := 0.016

const MAX_SPEED := 48.0
const MAX_REVERSE := 14.0

func _ready() -> void:
	BuildUtil.ensure_actions()
	mass = 1200.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.30, 0.0)
	linear_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	linear_damp = 0.08
	angular_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	angular_damp = 0.6

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.9, 4.4)
	shape.shape = box
	shape.position.y = 0.75
	add_child(shape)

	_build_visuals()
	_build_wheels()

	if ai_mode:
		freeze = false
		controlled = false

func _build_visuals() -> void:
	# Clear-coated metallic paint, tinted glass, chrome and trim.
	var paint := BuildUtil.car_paint(body_color)
	var paint_dark := BuildUtil.colored(body_color * Color(0.55, 0.55, 0.58), 0.35, 0.0, 0.45)
	var glass_mat := BuildUtil.glass(Color(0.05, 0.09, 0.13, 0.72))
	var trim := BuildUtil.colored(Color(0.05, 0.05, 0.06), 0.55)
	var chrome := BuildUtil.colored(Color(0.82, 0.84, 0.88), 0.18, 0.0, 1.0)
	var light_mat := BuildUtil.colored(Color(1.0, 0.94, 0.72), 0.25, 3.0)
	var tail_mat := BuildUtil.colored(Color(0.90, 0.08, 0.10), 0.30, 2.4)
	var plate := BuildUtil.colored(Color(0.92, 0.92, 0.88), 0.50)

	var visual := Node3D.new()
	visual.name = "Visual"
	add_child(visual)

	# Main body, underbody and side skirts.
	BuildUtil.make_box(visual, Vector3(0, 0.56, 0), Vector3(1.84, 0.50, 4.44), paint)
	BuildUtil.make_box(visual, Vector3(0, 0.36, 0), Vector3(1.90, 0.20, 3.96), trim)
	for side in [-1.0, 1.0]:
		BuildUtil.make_box(visual, Vector3(0.90 * side, 0.42, 0), Vector3(0.10, 0.18, 2.60), paint_dark)
	# Hood and trunk sit lower than the roof line.
	BuildUtil.make_box(visual, Vector3(0, 0.80, -1.52), Vector3(1.76, 0.18, 1.34), paint)
	BuildUtil.make_box(visual, Vector3(0, 0.82, 1.72), Vector3(1.76, 0.20, 1.06), paint)
	# Cabin: glass shell, painted roof, painted pillars.
	BuildUtil.make_box(visual, Vector3(0, 1.10, 0.12), Vector3(1.66, 0.48, 2.02), glass_mat)
	BuildUtil.make_box(visual, Vector3(0, 1.40, 0.18), Vector3(1.58, 0.10, 1.72), paint)
	for side in [-1.0, 1.0]:
		BuildUtil.make_box(visual, Vector3(0.82 * side, 1.10, -0.80), Vector3(0.06, 0.50, 0.10), paint_dark)
		BuildUtil.make_box(visual, Vector3(0.82 * side, 1.10, 1.06), Vector3(0.06, 0.50, 0.14), paint_dark)
	# Bumpers, grille and lights.
	BuildUtil.make_box(visual, Vector3(0, 0.46, -2.26), Vector3(1.88, 0.34, 0.20), trim)
	BuildUtil.make_box(visual, Vector3(0, 0.46, 2.26), Vector3(1.88, 0.34, 0.20), trim)
	BuildUtil.make_box(visual, Vector3(0, 0.76, -2.30), Vector3(1.30, 0.20, 0.10), trim)
	BuildUtil.make_box(visual, Vector3(0, 0.60, -2.31), Vector3(0.86, 0.14, 0.06), chrome)
	for side in [-1.0, 1.0]:
		BuildUtil.make_box(visual, Vector3(0.62 * side, 0.80, -2.28), Vector3(0.44, 0.18, 0.10), light_mat)
		BuildUtil.make_box(visual, Vector3(0.62 * side, 0.82, 2.27), Vector3(0.46, 0.16, 0.08), tail_mat)
		# Mirrors: small arm plus housing.
		BuildUtil.make_box(visual, Vector3(0.94 * side, 1.04, -0.72), Vector3(0.14, 0.06, 0.06), trim)
		BuildUtil.make_box(visual, Vector3(1.02 * side, 1.04, -0.76), Vector3(0.10, 0.12, 0.18), paint_dark)
	# Exhaust and number plates.
	BuildUtil.make_box(visual, Vector3(0.55, 0.32, 2.34), Vector3(0.12, 0.12, 0.10), chrome)
	BuildUtil.make_box(visual, Vector3(0, 0.54, -2.37), Vector3(0.50, 0.13, 0.03), plate)
	BuildUtil.make_box(visual, Vector3(0, 0.54, 2.37), Vector3(0.50, 0.13, 0.03), plate)
	# Headlight beams. No shadows: cheap and stable on mobile GPUs.
	for side in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(0.62 * side, 0.82, -2.30)
		spot.spot_range = 24.0
		spot.spot_angle = 34.0
		spot.spot_attenuation = 1.2
		spot.light_energy = 0.8
		spot.light_color = Color(1.0, 0.96, 0.86)
		spot.shadow_enabled = false
		visual.add_child(spot)

func _build_wheels() -> void:
	var tire_mat := BuildUtil.colored(Color(0.05, 0.05, 0.06), 0.95)
	var hub_mat := BuildUtil.colored(Color(0.75, 0.78, 0.82), 0.35)
	var specs := [
		[-0.95, -1.45, true],
		[0.95, -1.45, true],
		[-0.95, 1.45, false],
		[0.95, 1.45, false],
	]
	for spec in specs:
		var wheel := VehicleWheel3D.new()
		wheel.position = Vector3(spec[0], 0.6, spec[1])
		wheel.wheel_radius = 0.35
		wheel.wheel_rest_length = 0.55
		wheel.suspension_travel = 0.35
		wheel.suspension_stiffness = 18.0
		wheel.damping_compression = 1.3
		wheel.damping_relaxation = 1.7
		wheel.suspension_max_force = 22000.0
		wheel.use_as_steering = spec[2]
		wheel.use_as_traction = true
		add_child(wheel)
		_wheels.append(wheel)
		if spec[2]:
			_front_wheels.append(wheel)
		else:
			_rear_wheels.append(wheel)

		# Visual: steer pivot -> spin node -> tire + hub + spokes. The pivot is
		# repositioned every physics frame from a ground raycast so the tire
		# sits exactly on the road regardless of suspension compression.
		var pivot := Node3D.new()
		wheel.add_child(pivot)
		var spin := Node3D.new()
		pivot.add_child(spin)

		var tire := MeshInstance3D.new()
		var tire_mesh := CylinderMesh.new()
		tire_mesh.top_radius = 0.35
		tire_mesh.bottom_radius = 0.35
		tire_mesh.height = 0.25
		tire_mesh.radial_segments = 20
		tire_mesh.material = tire_mat
		tire.mesh = tire_mesh
		tire.rotation_degrees.z = 90.0
		spin.add_child(tire)

		var hub := MeshInstance3D.new()
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = 0.17
		hub_mesh.bottom_radius = 0.17
		hub_mesh.height = 0.27
		hub_mesh.radial_segments = 12
		hub_mesh.material = hub_mat
		hub.mesh = hub_mesh
		hub.rotation_degrees.z = 90.0
		spin.add_child(hub)

		# Five alloy spokes so the wheel rotation is clearly visible.
		var spoke_out := 0.145 if spec[0] > 0.0 else -0.145
		for i in 5:
			var spoke_root := Node3D.new()
			spoke_root.rotation.x = deg_to_rad(72.0 * i)
			spin.add_child(spoke_root)
			BuildUtil.make_box(spoke_root, Vector3(spoke_out, 0, 0), Vector3(0.03, 0.30, 0.06), hub_mat)

		_tire_pivots.append({"wheel": wheel, "pivot": pivot, "spin": spin})

func get_forward_speed() -> float:
	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.001:
		return 0.0
	return linear_velocity.dot(forward.normalized())

func get_speed_kmh() -> int:
	return int(round(linear_velocity.length() * 3.6))

func _set_wheel_controls(engine: float, brake: float, steering: float, handbrake := false) -> void:
	# Smooth throttle onset so launches don't pitch the car into the air.
	var wgt := 1.0 - exp(-7.0 * maxf(_last_delta, 0.001))
	_engine_smooth = lerpf(_engine_smooth, engine, clampf(wgt, 0.0, 1.0))
	engine = _engine_smooth
	for wheel in _wheels:
		# Godot 4.3: positive engine_force accelerates toward local +Z,
		# so negate to drive toward the nose (-Z).
		wheel.engine_force = -engine
		wheel.brake = brake
	for wheel in _front_wheels:
		wheel.steering = steering
	if handbrake:
		for wheel in _rear_wheels:
			wheel.brake = 26.0

func _update_tire_visuals(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var fwd_speed := get_forward_speed()
	for entry in _tire_pivots:
		var wheel := entry["wheel"] as VehicleWheel3D
		var pivot := entry["pivot"] as Node3D
		var spin := entry["spin"] as Node3D
		pivot.rotation.y = wheel.steering - wheel.rotation.y
		spin.rotation.x -= (fwd_speed / maxf(wheel.wheel_radius, 0.01)) * delta
		var origin := wheel.global_position
		var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * 1.6)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var dist: float = origin.distance_to(hit["position"])
			pivot.position.y = clampf(wheel.wheel_radius - dist, -wheel.wheel_rest_length, 0.0)
		else:
			pivot.position.y = -wheel.wheel_rest_length

func _physics_process(delta: float) -> void:
	_last_delta = delta
	_update_tire_visuals(delta)
	if ai_mode:
		_drive_ai(delta)
		return

	if not controlled:
		_set_wheel_controls(0.0, 4.0, 0.0)
		return

	var forward_speed := get_forward_speed()
	var steer_input := 0.0
	if Input.is_action_pressed("move_left"):
		steer_input += 1.0
	if Input.is_action_pressed("move_right"):
		steer_input -= 1.0
	var steering : float = clampf(steer_input * 0.48, -0.48, 0.48)

	if Input.is_action_pressed("handbrake"):
		_set_wheel_controls(0.0, 0.0, steering, true)
		return

	if fuel <= 0.0:
		_set_wheel_controls(0.0, 6.0, steering)
		return

	if Input.is_action_pressed("move_forward"):
		fuel = maxf(0.0, fuel - 0.45 * delta)
		var engine : float = clampf((MAX_SPEED - forward_speed) * 260.0, 0.0, 11000.0)
		_set_wheel_controls(engine, 0.0, steering)
	elif Input.is_action_pressed("move_back"):
		fuel = maxf(0.0, fuel - 0.35 * delta)
		if forward_speed > 1.0:
			_set_wheel_controls(0.0, 22.0, steering)
		else:
			var engine : float = clampf((forward_speed + MAX_REVERSE) * 260.0, 0.0, 7000.0)
			_set_wheel_controls(-engine, 0.0, steering)
	else:
		_set_wheel_controls(0.0, 2.0, steering)

func _drive_ai(_delta: float) -> void:
	if ai_route.size() < 2:
		_set_wheel_controls(0.0, 4.0, 0.0)
		return
	var target := ai_route[ai_index % ai_route.size()]
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() < 4.0:
		ai_index = (ai_index + 1) % ai_route.size()
		target = ai_route[ai_index]
		to_target = target - global_position
		to_target.y = 0.0

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var angle := forward.signed_angle_to(to_target.normalized(), Vector3.UP)
	var steering : float = clampf(angle * 1.6, -0.55, 0.55)

	var desired_speed := 10.0 if abs(angle) < 1.1 else 4.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player and global_position.distance_to(player.global_position) < 7.0:
		desired_speed = 0.0

	var forward_speed := get_forward_speed()
	if desired_speed <= 0.01:
		_set_wheel_controls(0.0, 20.0, steering)
	elif forward_speed > desired_speed + 1.0:
		_set_wheel_controls(0.0, 8.0, steering)
	else:
		var engine : float = clampf((desired_speed - forward_speed) * 500.0, 0.0, 6500.0)
		_set_wheel_controls(engine, 0.0, steering)
