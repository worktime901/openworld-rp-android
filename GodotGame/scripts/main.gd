extends Node3D

## OpenWorld RP (Godot 4) - main world.
## Procedural PBR city: asphalt with normal/roughness maps, sidewalks with
## curbs, crosswalks, multi-tier buildings with reflective glass windows,
## street furniture, parked cars and AI traffic (VehicleBody3D physics).
## Gameplay: taxi orders, fuel and gas station, pickups, chase camera with
## collision, save-game, HUD and minimap wiring.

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
var _render_method := "forward_plus"

# Materials
var mat_asphalt: Material
var mat_asphalt_line: Material
var mat_grass: Material
var mat_sidewalk: Material
var mat_curb: Material
var mat_building_trim: Material
var mat_facade_tex: Texture2D
var mat_facade_rough: Texture2D
var mat_window: Material
var mat_shop: Material
var mat_dark: Material
var mat_white: Material
var mat_gold: Material
var mat_trunk: Material
var mat_leaf: Material
var mat_lamp_glow: Material
var mat_red_glow: Material
var mat_amber_glow: Material
var mat_green_glow: Material
var mat_bench: Material

func _ready() -> void:
	add_to_group("game_main")
	BuildUtil.ensure_actions()
	_render_method = _detect_render_method()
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
	camera.fov = 62.0
	camera.near = 0.15
	camera.far = 900.0
	camera.current = true
	add_child(camera)

	# Start seated in the first car.
	player.global_position = active_vehicle.global_position + Vector3(2.2, 0.1, 0.0)
	player.set_seated(true)
	in_vehicle = true

	spawn_passenger()
	spawn_destination()
	_spawn_hud_refresh()
	print("[OWRP] Godot world ready: ", vehicles.size(), " vehicles, money=$", money, ", renderer=", _render_method)

# ------------------------------------------------------------------ setup

## Godot 4.3 has no runtime query for the renderer, so read the project
## settings and apply the mobile override when the OS is mobile.
func _detect_render_method() -> String:
	var method := String(ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus"))
	if OS.has_feature("mobile"):
		method = String(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", method))
	return method

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()

	# --- Sky: clean daylight with a warm sun near the horizon.
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.36, 0.68)
	sky_mat.sky_horizon_color = Color(0.70, 0.80, 0.90)
	sky_mat.sky_curve = 0.12
	sky_mat.sky_energy_multiplier = 1.0
	sky_mat.ground_bottom_color = Color(0.14, 0.15, 0.17)
	sky_mat.ground_horizon_color = Color(0.66, 0.72, 0.80)
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 24.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# --- Tone mapping and colour grading.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.10

	# --- Depth fog + aerial perspective: distant blocks fade like in a city.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.68, 0.77, 0.89)
	env.fog_light_energy = 1.0
	env.fog_density = 0.0022
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.25

	# --- Bloom.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.95
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.6)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.5)

	var high_end := _render_method == "forward_plus"
	var mobile := _render_method == "mobile"

	if high_end or mobile:
		# Contact shadows in corners: the main "grounded" look.
		env.ssao_enabled = true
		env.ssao_radius = 1.4
		env.ssao_intensity = 2.2
		env.ssao_power = 1.5
		env.ssao_detail = 0.6
		env.ssao_light_affect = 0.15
		# Screen-space reflections: wet asphalt and glass pick up the city.
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_in = 0.2
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.25

	if high_end:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.012
		env.volumetric_fog_albedo = Color(0.82, 0.88, 0.95)
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 160.0
		env.volumetric_fog_sky_affect = 0.2
		env.volumetric_fog_detail_spread = 2.0
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_bounce_feedback = 0.5

	we.environment = env
	add_child(we)

	# --- Sun: low afternoon angle, warm tint, soft cascade shadows.
	var sun := $Sun as DirectionalLight3D
	if sun:
		sun.rotation_degrees = Vector3(-32.0, 128.0, 0.0)
		sun.light_color = Color(1.0, 0.94, 0.84)
		sun.light_energy = 1.55
		sun.light_indirect_energy = 1.0
		sun.light_specular = 1.0
		sun.shadow_enabled = true
		sun.shadow_bias = 0.04
		sun.shadow_normal_bias = 1.5
		sun.shadow_blur = 1.2
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_split_1 = 0.10
		sun.directional_shadow_split_2 = 0.25
		sun.directional_shadow_split_3 = 0.55
		sun.directional_shadow_max_distance = 230.0
		sun.directional_shadow_fade_start = 0.85
		sun.directional_shadow_blend_splits = true

	# --- Cool fill light from the opposite side, no shadows (cheap).
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-22.0, -52.0, 0.0)
	fill.light_color = Color(0.62, 0.74, 0.95)
	fill.light_energy = 0.28
	fill.shadow_enabled = false
	add_child(fill)

func _make_materials() -> void:
	var asphalt_tex := BuildUtil.asphalt_texture()
	var asphalt_n := BuildUtil.asphalt_normal_texture()
	var asphalt_r := BuildUtil.asphalt_roughness_texture()
	mat_asphalt = BuildUtil.pbr(asphalt_tex, asphalt_n, asphalt_r, Vector3(2.5, 75.0, 1.0), 0.0, 1.0)
	mat_asphalt_line = BuildUtil.colored(Color(0.88, 0.88, 0.84), 0.75)

	var grass_tex := BuildUtil.grass_texture()
	mat_grass = BuildUtil.textured(grass_tex, Color(0.92, 0.96, 0.86), Vector3(70.0, 70.0, 1.0), 0.98)
	mat_grass.normal_enabled = true
	mat_grass.normal_texture = BuildUtil.grass_normal_texture()
	mat_grass.normal_scale = 0.8

	var sw_tex := BuildUtil.sidewalk_texture()
	var sw_n := BuildUtil.sidewalk_normal_texture()
	var sw_r := BuildUtil.sidewalk_roughness_texture()
	mat_sidewalk = BuildUtil.pbr(sw_tex, sw_n, sw_r, Vector3(7.0, 7.0, 1.0), 0.0, 1.0)
	mat_curb = BuildUtil.pbr(sw_tex, sw_n, sw_r, Vector3(2.0, 0.6, 1.0), 0.0, 1.0)
	mat_curb.albedo_color = Color(1.08, 1.06, 1.02)

	mat_facade_tex = BuildUtil.facade_texture()
	mat_facade_rough = BuildUtil.facade_roughness_texture()

	mat_window = BuildUtil.colored(Color(0.05, 0.08, 0.12, 0.78), 0.06, 0.0, 0.85)
	mat_window.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_shop = BuildUtil.colored(Color(0.07, 0.10, 0.14), 0.08, 0.0, 0.9)

	mat_dark = BuildUtil.colored(Color(0.10, 0.10, 0.11), 0.9)
	mat_white = BuildUtil.colored(Color(0.92, 0.92, 0.90), 0.85)
	mat_gold = BuildUtil.colored(Color(1.0, 0.78, 0.12), 0.3, 1.4, 1.0)
	mat_building_trim = BuildUtil.colored(Color(0.40, 0.40, 0.41), 0.85)
	mat_trunk = BuildUtil.colored(Color(0.33, 0.22, 0.13), 0.95)
	mat_leaf = BuildUtil.colored(Color(0.13, 0.38, 0.15), 0.92)
	mat_lamp_glow = BuildUtil.colored(Color(1.0, 0.88, 0.58), 0.4, 1.8)
	mat_red_glow = BuildUtil.colored(Color(1.0, 0.12, 0.10), 0.4, 2.2)
	mat_amber_glow = BuildUtil.colored(Color(1.0, 0.66, 0.10), 0.4, 1.0)
	mat_green_glow = BuildUtil.colored(Color(0.16, 0.95, 0.35), 0.4, 2.2)
	mat_bench = BuildUtil.colored(Color(0.34, 0.22, 0.13), 0.85)

## One material per building: window rows scale with the wall size so a
## 30 m tower does not show 3 m windows stretched over its height.
func _facade_material(tint: Color, wall_w: float, wall_h: float) -> StandardMaterial3D:
	var uv := Vector3(maxf(1.0, round(wall_w / 16.0 * 4.0) / 4.0), maxf(1.0, round(wall_h / 12.0 * 4.0) / 4.0), 1.0)
	var m := BuildUtil.pbr(mat_facade_tex, null, mat_facade_rough, uv, 0.0, 1.0)
	m.albedo_color = tint
	return m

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

	# Ground (collision top at y=0) and edge barriers.
	_static_box(world, Vector3(0, -0.5, 0), Vector3(320, 1, 320), mat_grass, true)
	_static_box(world, Vector3(-154, 0.5, 0), Vector3(1.2, 1.0, 310), mat_dark, true)
	_static_box(world, Vector3(154, 0.5, 0), Vector3(1.2, 1.0, 310), mat_dark, true)
	_static_box(world, Vector3(0, 0.5, -154), Vector3(310, 1.0, 1.2), mat_dark, true)
	_static_box(world, Vector3(0, 0.5, 154), Vector3(310, 1.0, 1.2), mat_dark, true)

	# Roads: X-running and Z-running strips plus dashed centre lines.
	var dash_long := BoxMesh.new()
	dash_long.size = Vector3(0.30, 0.04, 2.6)
	dash_long.material = mat_asphalt_line
	var dash_wide := BoxMesh.new()
	dash_wide.size = Vector3(2.6, 0.04, 0.30)
	dash_wide.material = mat_asphalt_line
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

	# Crosswalks and traffic lights on selected intersections.
	var ix := 0
	for c_x in ROAD_CENTERS:
		var iz := 0
		for c_z in ROAD_CENTERS:
			if (ix + iz) % 3 == 0:
				_add_crosswalk(world, float(c_x), float(c_z))
			if (ix + iz) % 6 == 0:
				_add_traffic_light(world, Vector3(float(c_x) + 5.6, 0, float(c_z) + 5.6))
			iz += 1
		ix += 1

	# Blocks: sidewalk slab + curb, buildings, trees.
	var tints := [
		Color(1.0, 0.98, 0.94),
		Color(0.97, 0.89, 0.76),
		Color(0.80, 0.86, 0.97),
		Color(1.0, 0.78, 0.68),
		Color(0.80, 0.79, 0.80),
		Color(0.90, 0.86, 0.78),
	]
	for cx in BLOCK_CENTERS:
		for cz in BLOCK_CENTERS:
			_static_box(world, Vector3(cx, 0.07, cz), Vector3(28, 0.14, 28), mat_sidewalk)
			# Curb ring, slightly higher and lighter than the slab.
			_static_box(world, Vector3(cx - 13.85, 0.10, cz), Vector3(0.30, 0.20, 28.0), mat_curb)
			_static_box(world, Vector3(cx + 13.85, 0.10, cz), Vector3(0.30, 0.20, 28.0), mat_curb)
			_static_box(world, Vector3(cx, 0.10, cz - 13.85), Vector3(28.0, 0.20, 0.30), mat_curb)
			_static_box(world, Vector3(cx, 0.10, cz + 13.85), Vector3(28.0, 0.20, 0.30), mat_curb)

			var placed: Array[Rect2] = []
			var building_count := rng.randi_range(2, 3)
			for i in building_count:
				var bw := rng.randf_range(8.0, 13.5)
				var bd := rng.randf_range(8.0, 13.5)
				var bh := rng.randf_range(7.0, 30.0)
				var max_ox := maxf(0.0, 11.4 - bw * 0.5)
				var max_oz := maxf(0.0, 11.4 - bd * 0.5)
				var bx: float = float(cx) + rng.randf_range(-max_ox, max_ox)
				var bz: float = float(cz) + rng.randf_range(-max_oz, max_oz)
				var tint: Color = tints[rng.randi_range(0, tints.size() - 1)]
				_add_building(world, Vector3(bx, 0.14, bz), Vector3(bw, bh, bd), tint, rng)
				placed.append(Rect2(bx - bw * 0.5 - 0.8, bz - bd * 0.5 - 0.8, bw + 1.6, bd + 1.6))
				building_rects.append(Rect2(bx - bw * 0.5, bz - bd * 0.5, bw, bd))

			var tree_count := rng.randi_range(1, 3)
			for i in tree_count:
				var tx: float = float(cx) + rng.randf_range(-11.5, 11.5)
				var tz: float = float(cz) + rng.randf_range(-11.5, 11.5)
				var free := true
				for r in placed:
					if r.has_point(Vector2(tx, tz)):
						free = false
				if not free:
					continue
				_add_tree(world, Vector3(tx, 0.14, tz), rng)

	# Lamps along the main avenues.
	for road_x in ROAD_CENTERS:
		for road_z in ROAD_CENTERS:
			if int(abs(road_x) + abs(road_z)) % 72 != 0:
				continue
			for corner in [Vector2(5.0, 5.0), Vector2(-5.0, -5.0)]:
				_add_lamp(world, Vector3(float(road_x) + corner.x, 0.0, float(road_z) + corner.y))

	_generate_gas_station(world)

func _add_crosswalk(world: Node3D, rx: float, rz: float) -> void:
	# Zebra bars across the four approaches of an intersection (road half width 5).
	for k in 4:
		var along := -4.0 + float(k) * 2.4
		# Across the Z-running road (bars parallel to X).
		_static_box(world, Vector3(rx + along, 0.075 + 0.002 * float(k), rz - 7.2), Vector3(1.25, 0.02, 4.2), mat_asphalt_line)
		_static_box(world, Vector3(rx + along, 0.075 + 0.002 * float(k), rz + 7.2), Vector3(1.25, 0.02, 4.2), mat_asphalt_line)
		# Across the X-running road (bars parallel to Z).
		_static_box(world, Vector3(rx - 7.2, 0.075 + 0.002 * float(k), rz + along), Vector3(4.2, 0.02, 1.25), mat_asphalt_line)
		_static_box(world, Vector3(rx + 7.2, 0.075 + 0.002 * float(k), rz + along), Vector3(4.2, 0.02, 1.25), mat_asphalt_line)

func _add_traffic_light(world: Node3D, pos: Vector3) -> void:
	var node := Node3D.new()
	node.position = pos
	world.add_child(node)
	BuildUtil.make_cylinder(node, Vector3(0, 2.6, 0), 0.10, 5.2, mat_dark)
	BuildUtil.make_box(node, Vector3(0, 5.0, -0.15), Vector3(0.42, 1.20, 0.34), mat_dark)
	BuildUtil.make_sphere(node, Vector3(0, 5.38, -0.34), 0.11, mat_red_glow)
	BuildUtil.make_sphere(node, Vector3(0, 5.00, -0.34), 0.11, mat_amber_glow)
	BuildUtil.make_sphere(node, Vector3(0, 4.62, -0.34), 0.11, mat_green_glow)

func _add_lamp(world: Node3D, pos: Vector3) -> void:
	var lamp := Node3D.new()
	lamp.position = pos
	world.add_child(lamp)
	BuildUtil.make_cylinder(lamp, Vector3(0, 2.7, 0), 0.10, 5.4, mat_dark)
	BuildUtil.make_box(lamp, Vector3(0.55, 5.4, 0), Vector3(1.2, 0.10, 0.14), mat_dark)
	BuildUtil.make_box(lamp, Vector3(1.05, 5.30, 0), Vector3(0.46, 0.10, 0.30), mat_lamp_glow)

## A building: storefront band, facade body, optional setback tower, parapet
## and rooftop equipment. The base sits on the sidewalk slab (y = 0.14).
func _add_building(world: Node3D, base: Vector3, size: Vector3, tint: Color, rng: RandomNumberGenerator) -> void:
	var bw := size.x
	var bh := size.y
	var bd := size.z
	var body := StaticBody3D.new()
	body.position = base
	world.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(bw, bh, bd)
	cs.shape = shape
	cs.position = Vector3(0, bh * 0.5, 0)
	body.add_child(cs)

	var facade := _facade_material(tint, bw, bh)
	BuildUtil.make_box(body, Vector3(0, bh * 0.5, 0), Vector3(bw, bh, bd), facade)

	# Ground floor: dark reflective shop glass with a concrete lintel above.
	if bh > 9.0:
		BuildUtil.make_box(body, Vector3(0, 1.5, 0), Vector3(bw + 0.12, 2.8, bd + 0.12), mat_shop)
		BuildUtil.make_box(body, Vector3(0, 3.05, 0), Vector3(bw + 0.30, 0.32, bd + 0.30), mat_building_trim)

	# Setback tower on tall buildings: gives a real skyline instead of boxes.
	if bh > 17.0:
		var tw := bw * rng.randf_range(0.55, 0.75)
		var td := bd * rng.randf_range(0.55, 0.75)
		var th := rng.randf_range(4.0, 9.0)
		var off := Vector3(rng.randf_range(-1.2, 1.2), bh + th * 0.5, rng.randf_range(-1.2, 1.2))
		BuildUtil.make_box(body, off, Vector3(tw, th, td), _facade_material(tint * Color(0.93, 0.94, 0.97), tw, th))
		BuildUtil.make_box(body, Vector3(off.x, bh + th + 0.12, off.z), Vector3(tw + 0.4, 0.24, td + 0.4), mat_building_trim)

	# Parapet + rooftop kit.
	BuildUtil.make_box(body, Vector3(0, bh + 0.14, 0), Vector3(bw + 0.36, 0.28, bd + 0.36), mat_building_trim)
	if rng.randf() < 0.8:
		BuildUtil.make_box(body, Vector3(rng.randf_range(-bw * 0.25, bw * 0.25), bh + 0.62, rng.randf_range(-bd * 0.25, bd * 0.25)),
			Vector3(1.7, 0.9, 1.3), mat_building_trim)
	if rng.randf() < 0.45:
		var tank_pos := Vector3(rng.randf_range(-bw * 0.28, bw * 0.28), bh + 1.15, rng.randf_range(-bd * 0.28, bd * 0.28))
		BuildUtil.make_cylinder(body, tank_pos, 0.55, 1.5, mat_white)
	if rng.randf() < 0.5:
		BuildUtil.make_cylinder(body, Vector3(bw * 0.3, bh + 1.6, bd * 0.3), 0.05, 2.8, mat_dark)

func _add_tree(world: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var tree := Node3D.new()
	tree.position = pos
	world.add_child(tree)
	var h := rng.randf_range(1.5, 2.3)
	BuildUtil.make_cylinder(tree, Vector3(0, h * 0.5, 0), 0.16, h, mat_trunk)
	var crown := rng.randf_range(1.0, 1.45)
	BuildUtil.make_sphere(tree, Vector3(0, h + crown * 0.55, 0), crown, mat_leaf)
	BuildUtil.make_sphere(tree, Vector3(crown * 0.55, h + crown * 0.20, 0.2), crown * 0.62, mat_leaf)
	BuildUtil.make_sphere(tree, Vector3(-crown * 0.5, h + crown * 0.30, -0.3), crown * 0.6, mat_leaf)

func _generate_gas_station(world: Node3D) -> void:
	var station := Node3D.new()
	station.position = GAS_POS
	world.add_child(station)
	var blue := BuildUtil.colored(Color(0.12, 0.35, 0.85), 0.5, 0.0, 0.2)
	var red := BuildUtil.colored(Color(0.85, 0.16, 0.14), 0.5, 0.0, 0.2)
	BuildUtil.make_box(station, Vector3(0, 0.18, 0), Vector3(9.5, 0.36, 9.5), mat_curb)
	for px in [-3.5, 3.5]:
		for pz in [-3.5, 3.5]:
			BuildUtil.make_cylinder(station, Vector3(px, 1.9, pz), 0.18, 3.8, mat_white)
	BuildUtil.make_box(station, Vector3(0, 3.85, 0), Vector3(9.8, 0.36, 9.8), mat_white)
	BuildUtil.make_box(station, Vector3(0, 4.08, 0), Vector3(9.2, 0.10, 9.2), blue)
	for side in [-1.3, 1.3]:
		BuildUtil.make_box(station, Vector3(side, 1.85, 0), Vector3(0.85, 1.1, 0.60), mat_dark)
		BuildUtil.make_box(station, Vector3(side, 1.85, 0), Vector3(0.9, 1.0, 0.35), red)
		BuildUtil.make_box(station, Vector3(side, 2.46, 0), Vector3(0.9, 0.26, 0.65), mat_white)
	BuildUtil.make_box(station, Vector3(4.6, 1.5, 3.8), Vector3(1.4, 3.0, 2.2), mat_white)
	BuildUtil.make_box(station, Vector3(4.6, 1.9, 3.8), Vector3(1.5, 1.1, 2.3), mat_shop)
	var label := Label3D.new()
	label.text = "АЗС"
	label.font_size = 128
	label.pixel_size = 0.012
	label.modulate = Color.WHITE
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.6)
	label.position = Vector3(0, 4.55, 0)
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
	var first := _make_car(Vector3(0, 0.2, 0), 0.0, Color(0.72, 0.08, 0.10))
	active_vehicle = first
	first.set("controlled", true)

	# Parked cars along the curbs (frozen physics bodies, cheap).
	var parked := [
		[Vector3(39.8, 0.2, -20), 0.0, Color(0.10, 0.26, 0.72)],
		[Vector3(-35.8, 0.2, -14), 180.0, Color(0.86, 0.86, 0.88)],
		[Vector3(-24, 0.2, -39.8), 90.0, Color(0.95, 0.74, 0.10)],
		[Vector3(14, 0.2, 39.8), -90.0, Color(0.10, 0.42, 0.20)],
		[Vector3(-75.8, 0.2, 42), 0.0, Color(0.12, 0.65, 0.25)],
		[Vector3(75.8, 0.2, 30), 180.0, Color(0.20, 0.20, 0.23)],
		[Vector3(52, 0.2, -75.8), 90.0, Color(0.62, 0.62, 0.66)],
		[Vector3(-110, 0.2, 75.8), -90.0, Color(0.72, 0.30, 0.08)],
	]
	for spec in parked:
		var car := _make_car(spec[0], spec[1], spec[2])
		car.set("freeze", true)

	# AI traffic.
	_make_car(Vector3(36, 0.2, -36), 0.0, Color(0.52, 0.18, 0.72), true)
	_make_car(Vector3(-72, 0.2, 72), 180.0, Color(0.14, 0.55, 0.62), true)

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
	cyl.radial_segments = 24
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
		return [Vector3(c + off, 0.14, along), rad_to_deg(atan2(-off, 0.0))]
	return [Vector3(along, 0.14, c + off), rad_to_deg(atan2(0.0, -off))]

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
		player.global_position = (active_vehicle as Node3D).global_position + right * 2.4 + Vector3(0, 0.1, 0)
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
	var speed := 0.0
	if in_vehicle and active_vehicle:
		target_node = active_vehicle as Node3D
		target_pos = target_node.global_position + Vector3(0, 1.35, 0)
		heading = target_node.rotation.y
		distance = 9.8
		height = 3.5
		speed = absf(active_vehicle.get_forward_speed())
	else:
		target_node = player
		target_pos = player.global_position + Vector3(0, 1.5, 0)
		heading = player.get_facing_yaw()
		distance = 6.5
		height = 2.5

	# Speed widens the view and pulls the camera back a little.
	var target_fov := 62.0 + clampf(speed * 0.30, 0.0, 12.0)
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 3.0, 0.0, 1.0))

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
