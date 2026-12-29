extends Node3D

## OpenWorld RP (Godot 4) - main world:
## procedural textured city, parked + AI cars (VehicleBody3D physics),
## taxi-order missions, fuel/gas station, money pickups, third-person
## chase camera with collision, save-game, HUD/minimap wiring.

const CarScript := preload("res://scripts/car.gd")

const ROAD_CENTERS := [-144.0, -108.0, -72.0, -36.0, 0.0, 36.0, 72.0, 108.0, 144.0]
const BLOCK_CENTERS := [-126.0, -90.0, -54.0, -18.0, 18.0, 54.0, 90.0, 126.0]
const GAS_POS := Vector3(108.0, 0.0, -108.0)
const WORLD_EDGE := 148.0

var gas_station_pos := GAS_POS
var building_rects: Array[Rect2] = []
var minimap_points: Array = []
var mission_target_pos := Vector3.ZERO

var vehicles: Array = []
var active_vehicle = null
var in_vehicle := true
var player
var hud: CanvasLayer
var camera: Camera3D

var money := 25000
var orders_completed := 0
var mission_state := 0 # 0 = go to passenger, 1 = deliver to destination
var passenger_in_car := false
var mission_payout := 300
var passenger_pos := Vector3.ZERO
var passenger_yaw := 0.0
var dest_pos := Vector3.ZERO

var _passenger_node: Node3D
var _dest_beacon: Node3D
var _pickups: Array = []
var _mission_rng := RandomNumberGenerator.new()
var _cam_yaw_offset := 0.0
var _cam_pitch_offset := 0.0
var _cam_snapped := false
var _hud_timer := 0.0
var _save_timer := 0.0

var mat_asphalt: Material
var mat_grass: Material
var mat_sidewalk: Material
var mat_facades: Array = []
var mat_dark: Material
var mat_white: Material
var mat_gold: Material
var mat_trunk: Material
var mat_leaf: Material

func _ready() -> void:
	add_to_group("game_main")
	BuildUtil.ensure_actions()
	_mission_rng.seed = 4242
	_load_save()

	player = $Player as CharacterBody3D
	hud = $HUD as CanvasLayer
	_setup_environment()
	_make_materials()
	_generate_city()
	_spawn_vehicles()
	_spawn_pickups()
	_setup_mission_nodes()

	camera = Camera3D.new()
	camera.fov = 65.0
	camera.current = true
	add_child(camera)

	# Start seated in the first car.
	player.global_position = active_vehicle.global_position + Vector3(2.2, 0.1, 0.0)
	player.set_seated(true)
	in_vehicle = true

	spawn_passenger()
	spawn_destination()
	_spawn_hud_refresh()
	print("[OWRP] Godot world ready: ", vehicles.size(), " vehicles, money=$", money)

# ------------------------------------------------------------------ setup

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.72)
	sky_mat.sky_horizon_color = Color(0.62, 0.75, 0.88)
	sky_mat.ground_bottom_color = Color(0.08, 0.09, 0.11)
	sky_mat.ground_horizon_color = Color(0.62, 0.75, 0.88)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.72, 0.86)
	env.fog_density = 0.0035
	env.glow_enabled = true
	we.environment = env
	add_child(we)

	var sun := $Sun as DirectionalLight3D
	if sun:
		sun.light_energy = 1.25
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 220.0

func _make_materials() -> void:
	mat_asphalt = BuildUtil.textured(BuildUtil.asphalt_texture(), Color.WHITE, Vector3(1.0, 30.0, 1.0), 0.96)
	mat_grass = BuildUtil.textured(BuildUtil.grass_texture(), Color.WHITE, Vector3(42.0, 42.0, 1.0), 1.0)
	mat_sidewalk = BuildUtil.textured(BuildUtil.sidewalk_texture(), Color.WHITE, Vector3(4.0, 4.0, 1.0), 0.95)
	var facade_tex: ImageTexture = BuildUtil.facade_texture()
	for tint in [Color.WHITE, Color(0.92, 0.85, 0.72), Color(0.75, 0.82, 0.95), Color(0.95, 0.72, 0.62), Color(0.72, 0.72, 0.75)]:
		mat_facades.append(BuildUtil.textured(facade_tex, tint, Vector3.ONE, 0.85))
	mat_dark = BuildUtil.colored(Color(0.10, 0.10, 0.11), 0.9)
	mat_white = BuildUtil.colored(Color(0.92, 0.92, 0.90), 0.85)
	mat_gold = BuildUtil.colored(Color(1.0, 0.78, 0.12), 0.3, 1.4)
	mat_trunk = BuildUtil.colored(Color(0.36, 0.24, 0.14), 0.95)
	mat_leaf = BuildUtil.colored(Color(0.16, 0.45, 0.18), 0.95)

func _static_box(parent: Node, pos: Vector3, size: Vector3, mat: Material, with_collision := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	if with_collision:
		var body := StaticBody3D.new()
		body.position = pos
		parent.add_child(body)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		mi.position = Vector3.ZERO
		body.add_child(mi)
	else:
		parent.add_child(mi)
	return mi

func _generate_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var world := Node3D.new()
	world.name = "City"
	add_child(world)

	# Ground (collision top at y=0)
	_static_box(world, Vector3(0, -0.5, 0), Vector3(320, 1, 320), mat_grass, true)

	# Perimeter barriers so cars/players can't drive off the world edge
	_static_box(world, Vector3(-154, 0.5, 0), Vector3(1.2, 1.0, 310), mat_dark, true)
	_static_box(world, Vector3(154, 0.5, 0), Vector3(1.2, 1.0, 310), mat_dark, true)
	_static_box(world, Vector3(0, 0.5, -154), Vector3(310, 1.0, 1.2), mat_dark, true)
	_static_box(world, Vector3(0, 0.5, 154), Vector3(310, 1.0, 1.2), mat_dark, true)

	# Roads + dashed centre lines (shared meshes for markings)
	var dash_long := BoxMesh.new()
	dash_long.size = Vector3(0.35, 0.05, 3.0)
	dash_long.material = mat_white
	var dash_wide := BoxMesh.new()
	dash_wide.size = Vector3(3.0, 0.05, 0.35)
	dash_wide.material = mat_white
	for c in ROAD_CENTERS:
		_static_box(world, Vector3(c, 0.03, 0), Vector3(10, 0.06, 300), mat_asphalt)
		_static_box(world, Vector3(0, 0.04, c), Vector3(300, 0.06, 10), mat_asphalt)
		var t := -140.0
		while t <= 140.0:
			for spec in [[c, t, dash_long], [t, c, dash_wide]]:
				var mi := MeshInstance3D.new()
				mi.mesh = spec[2]
				mi.position = Vector3(spec[0], 0.09, spec[1])
				world.add_child(mi)
			t += 16.0

	# Blocks with buildings and trees
	for cx in BLOCK_CENTERS:
		for cz in BLOCK_CENTERS:
			_static_box(world, Vector3(cx, 0.06, cz), Vector3(28, 0.12, 28), mat_sidewalk)
			var building_count := rng.randi_range(2, 3)
			for i in building_count:
				var bw := rng.randf_range(8.0, 14.0)
				var bd := rng.randf_range(8.0, 14.0)
				var bh := rng.randf_range(7.0, 28.0)
				var max_ox := maxf(0.0, 12.0 - bw * 0.5)
				var max_oz := maxf(0.0, 12.0 - bd * 0.5)
				var bx: float = float(cx) + rng.randf_range(-max_ox, max_ox)
				var bz: float = float(cz) + rng.randf_range(-max_oz, max_oz)
				var mat: Material = mat_facades[rng.randi_range(0, mat_facades.size() - 1)]
				_static_box(world, Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), mat, true)
				_static_box(world, Vector3(bx, bh + 0.15, bz), Vector3(bw + 0.4, 0.3, bd + 0.4), mat_dark)
				if rng.randf() < 0.7:
					_static_box(world, Vector3(bx + rng.randf_range(-bw * 0.25, bw * 0.25), bh + 0.8, bz),
							Vector3(1.6, 1.0, 1.6), mat_white)
				building_rects.append(Rect2(bx - bw * 0.5, bz - bd * 0.5, bw, bd))
			var tree_count := rng.randi_range(1, 3)
			for i in tree_count:
				var tx: float = float(cx) + rng.randf_range(-11.0, 11.0)
				var tz: float = float(cz) + rng.randf_range(-11.0, 11.0)
				var tree := Node3D.new()
				tree.position = Vector3(tx, 0, tz)
				world.add_child(tree)
				BuildUtil.make_cylinder(tree, Vector3(0, 0.8, 0), 0.16, 1.6, mat_trunk)
				BuildUtil.make_sphere(tree, Vector3(0, 2.3, 0), 1.15, mat_leaf)

	# Street lamps at some intersections (emissive heads, no real lights = fast)
	for road_x in ROAD_CENTERS:
		for road_z in ROAD_CENTERS:
			if int(abs(road_x) + abs(road_z)) % 72 != 0:
				continue
			var lamp := Node3D.new()
			lamp.position = Vector3(road_x + 4.6, 0, road_z + 4.6)
			world.add_child(lamp)
			BuildUtil.make_cylinder(lamp, Vector3(0, 2.6, 0), 0.09, 5.2, mat_dark)
			BuildUtil.make_sphere(lamp, Vector3(0, 5.3, 0), 0.28, BuildUtil.colored(Color(1.0, 0.88, 0.55), 0.4, 1.8))

	_generate_gas_station(world)

func _generate_gas_station(world: Node3D) -> void:
	var station := Node3D.new()
	station.position = GAS_POS
	world.add_child(station)
	var blue: StandardMaterial3D = BuildUtil.colored(Color(0.12, 0.35, 0.85), 0.6)
	var red: StandardMaterial3D = BuildUtil.colored(Color(0.85, 0.16, 0.14), 0.6)
	BuildUtil.make_box(station, Vector3(0, 0.18, 0), Vector3(5, 0.36, 5), blue)
	for px in [-3.5, 3.5]:
		for pz in [-3.5, 3.5]:
			BuildUtil.make_cylinder(station, Vector3(px, 1.8, pz), 0.18, 3.6, mat_white)
	BuildUtil.make_box(station, Vector3(0, 3.7, 0), Vector3(9.5, 0.35, 9.5), mat_white)
	for side in [-1.3, 1.3]:
		BuildUtil.make_box(station, Vector3(side, 0.85, 0), Vector3(0.8, 1.3, 0.55), red)
		BuildUtil.make_box(station, Vector3(side, 1.62, 0), Vector3(0.85, 0.3, 0.6), mat_white)
	BuildUtil.make_cylinder(station, Vector3(0, 2.6, 0), 0.14, 5.2, mat_dark)
	BuildUtil.make_box(station, Vector3(0, 5.4, 0), Vector3(3.6, 1.3, 0.25), red)
	var label := Label3D.new()
	label.text = "АЗС"
	label.font_size = 128
	label.pixel_size = 0.012
	label.modulate = Color.WHITE
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.6)
	label.position = Vector3(0, 5.4, -0.3)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	station.add_child(label)

func _make_car(pos: Vector3, yaw_deg: float, color: Color, ai := false) -> Node3D:
	var car: VehicleBody3D = CarScript.new()
	car.set("body_color", color)
	car.set("ai_mode", ai)
	if ai:
		var route: Array[Vector3] = [Vector3(36, 0, 36), Vector3(-36, 0, 36), Vector3(-36, 0, -36), Vector3(36, 0, -36)]
		car.set("ai_route", route)
	car.position = pos
	car.rotation.y = deg_to_rad(yaw_deg)
	add_child(car)
	vehicles.append(car)
	return car

func _spawn_vehicles() -> void:
	var first := _make_car(Vector3(0, 0.2, 0), 0.0, Color(0.80, 0.10, 0.10))
	active_vehicle = first
	first.set("controlled", true)

	var blue := _make_car(Vector3(39.8, 0.2, -20), 0.0, Color(0.12, 0.30, 0.85))
	blue.set("freeze", true)
	var taxi := _make_car(Vector3(-24, 0.2, -39.8), 90.0, Color(0.95, 0.75, 0.10))
	taxi.set("freeze", true)
	var green := _make_car(Vector3(-75.8, 0.2, 42), 0.0, Color(0.12, 0.65, 0.25))
	green.set("freeze", true)
	_make_car(Vector3(36, 0.2, -36), 0.0, Color(0.55, 0.20, 0.75), true)

func _spawn_pickups() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 0.9, 0.9)
	mesh.material = mat_gold
	for i in 16:
		var c: float = ROAD_CENTERS[rng.randi_range(0, ROAD_CENTERS.size() - 1)]
		var along := rng.randf_range(-140.0, 140.0)
		var lane := 3.0 if rng.randi() % 2 == 0 else -3.0
		var pos := Vector3(c + lane, 1.1, along) if rng.randi() % 2 == 0 else Vector3(along, 1.1, c + lane)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		add_child(mi)
		_pickups.append({"node": mi, "pos": pos, "taken": false, "phase": rng.randf() * TAU})

# ---------------------------------------------------------------- missions

func _setup_mission_nodes() -> void:
	_passenger_node = Node3D.new()
	_passenger_node.name = "Passenger"
	add_child(_passenger_node)
	BuildUtil.make_person(_passenger_node, Color(0.55, 0.25, 0.85))

	_dest_beacon = Node3D.new()
	_dest_beacon.name = "DestinationBeacon"
	add_child(_dest_beacon)
	var beacon_mat: StandardMaterial3D = BuildUtil.colored(Color(1.0, 0.80, 0.15, 0.35), 0.4, 1.2)
	beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var column := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.2
	cyl.bottom_radius = 2.2
	cyl.height = 22.0
	cyl.radial_segments = 20
	cyl.material = beacon_mat
	column.mesh = cyl
	column.position.y = 11.0
	_dest_beacon.add_child(column)
	BuildUtil.make_box(_dest_beacon, Vector3(0, 0.25, 0), Vector3(5.5, 0.5, 5.5), mat_gold)
	_dest_beacon.visible = false

func _pick_roadside() -> Array:
	var c: float = ROAD_CENTERS[_mission_rng.randi_range(0, ROAD_CENTERS.size() - 1)]
	var along := _mission_rng.randf_range(-138.0, 138.0)
	var off := 6.2 if _mission_rng.randi() % 2 == 0 else -6.2
	if _mission_rng.randi() % 2 == 0:
		return [Vector3(c + off, 0, along), rad_to_deg(atan2(-off, 0.0))]
	return [Vector3(along, 0, c + off), rad_to_deg(atan2(0.0, -off))]

func spawn_passenger() -> void:
	var result := _pick_roadside()
	for tries in 20:
		var cand_pos: Vector3 = result[0]
		if active_vehicle and cand_pos.distance_to((active_vehicle as Node3D).global_position) > 25.0:
			break
		result = _pick_roadside()
	passenger_pos = result[0]
	passenger_yaw = float(result[1])
	if _passenger_node:
		_passenger_node.global_position = passenger_pos
		_passenger_node.rotation.y = deg_to_rad(passenger_yaw)
		_passenger_node.visible = true

func spawn_destination() -> void:
	var result := _pick_roadside()
	for tries in 20:
		var cand_pos2: Vector3 = result[0]
		if cand_pos2.distance_to(passenger_pos) > 60.0:
			break
		result = _pick_roadside()
	dest_pos = result[0]
	mission_payout = 300 + int(passenger_pos.distance_to(dest_pos) * 3.0)
	if _dest_beacon:
		_dest_beacon.global_position = dest_pos

func _complete_delivery() -> void:
	money += mission_payout
	orders_completed += 1
	passenger_in_car = false
	mission_state = 0
	_dest_beacon.visible = false
	spawn_passenger()
	spawn_destination()
	print("[OWRP] Order complete (+$", mission_payout, "), total orders: ", orders_completed)

# ------------------------------------------------------------- vehicle swap

func toggle_vehicle() -> void:
	if in_vehicle:
		# Taxi pickup takes priority over exiting when stopped at the passenger.
		if mission_state == 0 and not passenger_in_car:
			var dist := (active_vehicle as Node3D).global_position.distance_to(passenger_pos)
			if dist < 4.0 and absf(active_vehicle.get_forward_speed()) < 3.0:
				passenger_in_car = true
				mission_state = 1
				_passenger_node.visible = false
				_dest_beacon.visible = true
				print("[OWRP] Passenger picked up")
				return
		var right: Vector3 = (active_vehicle as Node3D).global_transform.basis.x
		right.y = 0.0
		right = right.normalized()
		player.global_position = (active_vehicle as Node3D).global_position + right * 2.0 + Vector3(0, 0.1, 0)
		player.rotation.y = (active_vehicle as Node3D).rotation.y
		active_vehicle.set("controlled", false)
		active_vehicle.set("freeze", true)
		player.set_seated(false)
		in_vehicle = false
	else:
		var best = null
		var best_dist := 4.0
		for car in vehicles:
			if bool(car.get("ai_mode")):
				continue
			var d := (car as Node3D).global_position.distance_to(player.global_position)
			if d < best_dist:
				best_dist = d
				best = car
		if best:
			active_vehicle = best
			best.set("freeze", false)
			best.set("controlled", true)
			player.set_seated(true)
			in_vehicle = true

# ------------------------------------------------------------------- loop

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		toggle_vehicle()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_cam_yaw_offset += drag.relative.x * 0.005
		_cam_pitch_offset = clampf(_cam_pitch_offset + drag.relative.y * 0.003, -0.2, 0.9)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_cam_yaw_offset += mm.relative.x * 0.005
			_cam_pitch_offset = clampf(_cam_pitch_offset + mm.relative.y * 0.003, -0.2, 0.9)

func _physics_process(delta: float) -> void:
	# Refuel
	if in_vehicle and active_vehicle:
		var car_pos := (active_vehicle as Node3D).global_position
		if car_pos.distance_to(GAS_POS) < 7.0 and absf(active_vehicle.get_forward_speed()) < 1.5:
			active_vehicle.set("fuel", minf(100.0, float(active_vehicle.get("fuel")) + 30.0 * delta))

	# Delivery complete
	if in_vehicle and passenger_in_car and mission_state == 1:
		if (active_vehicle as Node3D).global_position.distance_to(dest_pos) < 4.5:
			_complete_delivery()

	# Pickups
	var pawn_pos: Vector3 = (active_vehicle as Node3D).global_position if in_vehicle else player.global_position
	var pawn_r := 2.2 if in_vehicle else 1.4
	for p in _pickups:
		if p["taken"]:
			continue
		var pickup_pos: Vector3 = p["pos"]
		if pickup_pos.distance_to(pawn_pos) < pawn_r:
			p["taken"] = true
			(p["node"] as Node3D).visible = false
			money += 100

	_save_timer += delta
	if _save_timer >= 10.0:
		_save_timer = 0.0
		_save_game()

func _process(delta: float) -> void:
	# Animations
	if _passenger_node and not passenger_in_car:
		_passenger_node.rotation.y += delta * 0.6
	if _dest_beacon and _dest_beacon.visible:
		_dest_beacon.rotation.y += delta * 1.2
	for p in _pickups:
		if p["taken"]:
			continue
		var node := p["node"] as MeshInstance3D
		node.rotation.y += delta * 2.0
		node.position.y = 1.1 + sin(Time.get_ticks_msec() / 400.0 + float(p["phase"])) * 0.2

	mission_target_pos = dest_pos if passenger_in_car else passenger_pos
	_update_camera(delta)

	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.1
		_refresh_hud()

func _update_camera(delta: float) -> void:
	var target_pos: Vector3
	var heading := 0.0
	var distance := 7.0
	var height := 2.6
	var target_node: Node3D
	if in_vehicle and active_vehicle:
		target_node = active_vehicle as Node3D
		target_pos = target_node.global_position + Vector3(0, 1.2, 0)
		heading = target_node.rotation.y
		distance = 9.5
		height = 3.4
	else:
		target_node = player
		target_pos = player.global_position + Vector3(0, 1.4, 0)
		heading = player.get_facing_yaw()
		distance = 6.5
		height = 2.4

	_cam_yaw_offset *= maxf(0.0, 1.0 - 0.6 * delta)
	var yaw := heading + _cam_yaw_offset
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var desired := target_pos - forward * distance + Vector3(0, height * (1.0 + _cam_pitch_offset * 1.4), 0)

	# Camera collision: pull in if a building is between target and camera.
	var query := PhysicsRayQueryParameters3D.create(target_pos, desired)
	if target_node:
		query.exclude = [target_node.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"]
		desired = target_pos + (hit_pos - target_pos) * 0.88

	if not _cam_snapped or camera.global_position.distance_to(desired) > 40.0:
		camera.global_position = desired
		_cam_snapped = true
	else:
		camera.global_position = camera.global_position.lerp(desired, clampf(delta * 10.0, 0.0, 1.0))
	var look_target := target_pos + forward * 3.0
	if camera.global_position.distance_squared_to(look_target) > 0.04:
		camera.look_at(look_target, Vector3.UP)

func _refresh_hud() -> void:
	minimap_points.clear()
	for car in vehicles:
		var kind := "car"
		if bool(car.get("ai_mode")):
			kind = "ai"
		elif in_vehicle and car == active_vehicle:
			kind = "active"
		minimap_points.append({"pos": (car as Node3D).global_position, "kind": kind})
	if not in_vehicle and player:
		minimap_points.append({"pos": player.global_position, "kind": "player"})

	if hud and hud.has_method("update_stats"):
		var speed_kmh := 0
		var mode_text := ""
		if in_vehicle and active_vehicle:
			speed_kmh = int(active_vehicle.call("get_speed_kmh"))
			mode_text = "Заказ: подберите пассажира" if mission_state == 0 else "Заказ: к точке назначения +$%d" % mission_payout
			if (active_vehicle as Node3D).global_position.distance_to(GAS_POS) < 7.0:
				mode_text += " • АЗС"
			if float(active_vehicle.get("fuel")) <= 0.0:
				mode_text += " • НЕТ ТОПЛИВА"
		else:
			speed_kmh = int(round(player.velocity.length() * 3.6))
			mode_text = "Пешком"
			for car in vehicles:
				if not bool(car.get("ai_mode")) and (car as Node3D).global_position.distance_to(player.global_position) < 4.0:
					mode_text = "Пешком • E — сесть"
					break
		var fuel_pct := int(round(float(active_vehicle.get("fuel")))) if active_vehicle else 100
		hud.call("update_stats", speed_kmh, fuel_pct, money, orders_completed, mode_text)

func _spawn_hud_refresh() -> void:
	_refresh_hud()

# ------------------------------------------------------------------- save

func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://save.cfg") == OK:
		money = int(cfg.get_value("progress", "money", 25000))
		orders_completed = int(cfg.get_value("progress", "orders", 0))

func _save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "money", money)
	cfg.set_value("progress", "orders", orders_completed)
	cfg.save("user://save.cfg")

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_game()
