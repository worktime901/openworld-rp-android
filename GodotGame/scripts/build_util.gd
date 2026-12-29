class_name BuildUtil
extends RefCounted

## Shared runtime builders: procedural textures, materials, simple meshes,
## a blocky human figure and input-action registration.
## Everything is generated in code so the project needs no external assets.

static var _actions_ready := false

static func ensure_actions() -> void:
	if _actions_ready:
		return
	_actions_ready = true
	_add_key_action("move_forward", [KEY_W, KEY_UP])
	_add_key_action("move_back", [KEY_S, KEY_DOWN])
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("jump", [KEY_SPACE])
	_add_key_action("sprint", [KEY_SHIFT])
	_add_key_action("interact", [KEY_E])
	_add_key_action("handbrake", [KEY_SPACE])

static func _add_key_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var already := false
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and (event as InputEventKey).physical_keycode == key:
				already = true
		if not already:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)

# ------------------------------------------------------------- textures

static func _noise(seed_value: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_PERLIN
	n.frequency = 0.08
	n.fractal_octaves = 3
	return n

static func asphalt_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(101)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	for y in size:
		for x in size:
			var v := 0.21 + noise.get_noise_2d(x * 0.6, y * 0.6) * 0.045 + rng.randf_range(-0.02, 0.02)
			img.set_pixel(x, y, Color(v, v, v * 1.03))
	return ImageTexture.create_from_image(img)

static func grass_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(777)
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	for y in size:
		for x in size:
			var n := noise.get_noise_2d(x * 0.35, y * 0.35)
			var c := Color(0.14 + n * 0.05, 0.36 + n * 0.09, 0.13 + n * 0.03)
			c.r += rng.randf_range(-0.015, 0.015)
			c.g += rng.randf_range(-0.02, 0.02)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func sidewalk_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(31)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for y in size:
		for x in size:
			var v := 0.52 + noise.get_noise_2d(x * 0.5, y * 0.5) * 0.04 + rng.randf_range(-0.015, 0.015)
			if x % 64 < 2 or y % 64 < 2:
				v *= 0.72
			img.set_pixel(x, y, Color(v, v, v * 0.99))
	return ImageTexture.create_from_image(img)

static func facade_texture() -> ImageTexture:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var noise := _noise(64)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var cols := 6
	var rows := 10
	var lit: Array = []
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(rng.randf() < 0.28)
		lit.append(row)
	var margin_x := 10
	var margin_y := 12
	var cell_w := (w - margin_x * 2) / cols
	var cell_h := (h - margin_y * 2) / rows
	for y in h:
		for x in w:
			var base := Color(0.74, 0.71, 0.66) * (0.96 + noise.get_noise_2d(x * 0.4, y * 0.4) * 0.05)
			if x >= margin_x and x < w - margin_x and y >= margin_y and y < h - margin_y:
				var cx := (x - margin_x) / cell_w
				var cy := (y - margin_y) / cell_h
				var lx := (x - margin_x) % cell_w
				var ly := (y - margin_y) % cell_h
				if lx >= 3 and lx < cell_w - 3 and ly >= 4 and ly < cell_h - 4:
					base = Color(1.0, 0.78, 0.38) if lit[cy][cx] else Color(0.09, 0.15, 0.23)
			img.set_pixel(x, y, base)
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------- materials

static func colored(color: Color, roughness := 0.85, emission_energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission_energy
	return m

static func textured(texture: Texture2D, tint := Color.WHITE, uv_scale := Vector3.ONE, roughness := 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture
	m.albedo_color = tint
	m.uv1_scale = uv_scale
	m.texture_repeat = 1 # BaseMaterial3D.TEXTURE_REPEAT_ENABLED
	m.roughness = roughness
	return m

# ------------------------------------------------------------- meshes

static func make_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

static func make_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

static func make_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

## Blocky human: returns a Node3D whose limb pivots are named LegL/LegR/ArmL/ArmR
## so walk cycles can rotate them around hips/shoulders.
static func make_person(parent: Node3D, shirt: Color) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var skin := colored(Color(0.95, 0.78, 0.58), 0.7)
	var pants := colored(Color(0.16, 0.20, 0.45), 0.9)
	var shirt_mat := colored(shirt, 0.85)
	var hair_mat := colored(Color(0.24, 0.16, 0.10), 0.95)

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LegL" if side < 0.0 else "LegR"
		leg.position = Vector3(0.16 * side, 0.9, 0)
		root.add_child(leg)
		make_box(leg, Vector3(0, -0.45, 0), Vector3(0.22, 0.9, 0.24), pants)

	make_box(root, Vector3(0, 1.25, 0), Vector3(0.62, 0.7, 0.30), shirt_mat)

	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.name = "ArmL" if side < 0.0 else "ArmR"
		arm.position = Vector3(0.42 * side, 1.55, 0)
		root.add_child(arm)
		make_box(arm, Vector3(0, -0.30, 0), Vector3(0.18, 0.65, 0.20), skin)

	make_sphere(root, Vector3(0, 1.85, 0), 0.17, skin)
	make_box(root, Vector3(0, 1.99, 0.02), Vector3(0.36, 0.12, 0.36), hair_mat)
	return root
