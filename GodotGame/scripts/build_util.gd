class_name BuildUtil
extends RefCounted

## Shared runtime builders: procedural PBR textures (albedo + normal +
## roughness), materials, simple meshes, a stylised human figure and
## input-action registration. Everything is generated in code, so the
## project ships no external asset files.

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

## Tangent-space normal map from two Perlin fields. Cheap: no image reads.
static func noise_normal_texture(seed_value: int, scale: float, strength: float) -> ImageTexture:
	var size := 256
	var noise := _noise(seed_value)
	noise.frequency = 0.02
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var dx := noise.get_noise_2d((x + 1) * scale, y * scale) - noise.get_noise_2d((x - 1) * scale, y * scale)
			var dy := noise.get_noise_2d(x * scale, (y + 1) * scale) - noise.get_noise_2d(x * scale, (y - 1) * scale)
			var n := Vector3(-dx * strength, -dy * strength, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	return ImageTexture.create_from_image(img)

static func asphalt_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(101)
	var patch := _noise(404)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	for y in size:
		for x in size:
			var v := 0.185 + noise.get_noise_2d(x * 0.6, y * 0.6) * 0.035 + rng.randf_range(-0.018, 0.018)
			# Darker repaired patches and lighter worn wheel tracks.
			var p := patch.get_noise_2d(x * 2.2, y * 2.2)
			if p > 0.28:
				v *= 0.82
			var track := absf(fmod(float(x), 128.0) - 64.0)
			if track < 22.0:
				v += 0.02
			img.set_pixel(x, y, Color(v, v * 0.995, v * 1.02))
	return ImageTexture.create_from_image(img)

static func asphalt_normal_texture() -> ImageTexture:
	return noise_normal_texture(913, 1.6, 2.2)

static func asphalt_roughness_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(77)
	var wet := _noise(501)
	for y in size:
		for x in size:
			var r := 0.78 + noise.get_noise_2d(x * 1.3, y * 1.3) * 0.14
			if wet.get_noise_2d(x * 1.1, y * 1.1) > 0.35:
				r = 0.28
			img.set_pixel(x, y, Color(r, r, r))
	return ImageTexture.create_from_image(img)

static func grass_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(777)
	var detail := _noise(778)
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	for y in size:
		for x in size:
			var n := noise.get_noise_2d(x * 0.35, y * 0.35)
			var blade := detail.get_noise_2d(x * 3.5, y * 3.5)
			var c := Color(0.13 + n * 0.05 + blade * 0.02, 0.33 + n * 0.10 + blade * 0.03, 0.12 + n * 0.03)
			c.r += rng.randf_range(-0.012, 0.012)
			c.g += rng.randf_range(-0.018, 0.018)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func grass_normal_texture() -> ImageTexture:
	return noise_normal_texture(779, 3.0, 1.4)

static func sidewalk_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(31)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for y in size:
		for x in size:
			var v := 0.50 + noise.get_noise_2d(x * 0.5, y * 0.5) * 0.035 + rng.randf_range(-0.012, 0.012)
			# Paving slabs with recessed joints.
			if x % 128 < 3 or y % 128 < 3:
				v *= 0.6
			elif x % 128 < 7 or y % 128 < 7:
				v *= 0.88
			img.set_pixel(x, y, Color(v, v * 0.985, v * 0.96))
	return ImageTexture.create_from_image(img)

static func sidewalk_normal_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(41)
	for y in size:
		for x in size:
			var nx := 0.0
			var ny := 0.0
			if x % 128 < 4:
				nx = -0.55
			elif x % 128 > 124:
				nx = 0.55
			if y % 128 < 4:
				ny = -0.55
			elif y % 128 > 124:
				ny = 0.55
			var n := Vector3(nx + noise.get_noise_2d(x, y) * 0.12, ny, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	return ImageTexture.create_from_image(img)

static func sidewalk_roughness_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := _noise(42)
	for y in size:
		for x in size:
			var r := 0.88 + noise.get_noise_2d(x * 4.0, y * 4.0) * 0.07
			img.set_pixel(x, y, Color(r, r, r))
	return ImageTexture.create_from_image(img)

## Facade layout is shared by the albedo and roughness maps, so windows keep
## their position in both. One texture tile == 4 floors x 5 windows.
const FACADE_W := 256
const FACADE_H := 256
const FACADE_COLS := 5
const FACADE_ROWS := 4

static func facade_texel(x: int, y: int, lit_lookup: Array, noise: FastNoiseLite) -> Color:
	var margin_x := 14
	var margin_y := 10
	var cell_w := (FACADE_W - margin_x * 2) / FACADE_COLS
	var cell_h := (FACADE_H - margin_y * 2) / FACADE_ROWS
	var base := Color(0.76, 0.73, 0.68) * (0.94 + noise.get_noise_2d(x * 0.4, y * 0.4) * 0.08)
	if x < margin_x or x >= FACADE_W - margin_x or y < margin_y or y >= FACADE_H - margin_y:
		return base * 0.94
	var cx := (x - margin_x) / cell_w
	var cy := (y - margin_y) / cell_h
	var lx := (x - margin_x) % cell_w
	var ly := (y - margin_y) % cell_h
	# Window frame
	if lx >= 4 and lx < cell_w - 5 and ly >= 5 and ly < cell_h - 6:
		var glass_col := Color(0.10, 0.14, 0.20)
		if lit_lookup[cy][cx]:
			glass_col = Color(1.0, 0.80, 0.45)
		# Top of the glass is lighter: fake sky reflection.
		var sky := clampf(float(ly - 5) / float(cell_h - 11), 0.0, 1.0)
		return glass_col.lerp(Color(0.42, 0.52, 0.66), sky * 0.45)
	# Window sill
	if ly >= cell_h - 7 and ly < cell_h:
		return base * 1.06
	return base * 0.97

static func facade_texture() -> ImageTexture:
	var img := Image.create(FACADE_W, FACADE_H, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var lit: Array = []
	for r in FACADE_ROWS:
		var row: Array = []
		for c in FACADE_COLS:
			row.append(rng.randf() < 0.14)
		lit.append(row)
	var noise := _noise(64)
	for y in FACADE_H:
		for x in FACADE_W:
			img.set_pixel(x, y, facade_texel(x, y, lit, noise))
	return ImageTexture.create_from_image(img)

## Windows are smooth (reflective), walls are rough. This is what makes the
## buildings read as glass and concrete instead of flat paint.
static func facade_roughness_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var margin_x := 14
	var margin_y := 10
	var cell_w := (FACADE_W - margin_x * 2) / FACADE_COLS
	var cell_h := (FACADE_H - margin_y * 2) / FACADE_ROWS
	for y in size:
		for x in size:
			var px := x * (FACADE_W / size)
			var py := y * (FACADE_H / size)
			var r := 0.85
			if px >= margin_x and px < FACADE_W - margin_x and py >= margin_y and py < FACADE_H - margin_y:
				var lx := (px - margin_x) % cell_w
				var ly := (py - margin_y) % cell_h
				if lx >= 4 and lx < cell_w - 5 and ly >= 5 and ly < cell_h - 6:
					r = 0.09
			img.set_pixel(x, y, Color(r, r, r))
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------- materials

static func colored(color: Color, roughness := 0.85, emission_energy := 0.0, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = 0.5
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission_energy
	return m

## Car paint: metallic base plus a clear coat, so lights streak on the body.
static func car_paint(color: Color) -> StandardMaterial3D:
	var m := colored(color, 0.26, 0.0, 0.65)
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.09
	return m

static func glass(tint := Color(0.06, 0.10, 0.14, 0.66)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.85
	m.roughness = 0.06
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func textured(texture: Texture2D, tint := Color.WHITE, uv_scale := Vector3.ONE, roughness := 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture
	m.albedo_color = tint
	m.uv1_scale = uv_scale
	m.texture_repeat = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = roughness
	return m

## Full PBR surface: albedo + normal + roughness, tiled with uv_scale.
static func pbr(albedo: Texture2D, normal: Texture2D, roughness_map: Texture2D, uv_scale := Vector3.ONE, metallic := 0.0, roughness := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = albedo
	m.uv1_scale = uv_scale
	m.texture_repeat = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if normal:
		m.normal_enabled = true
		m.normal_texture = normal
		m.normal_scale = 1.0
	if roughness_map:
		m.roughness_texture = roughness_map
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = 0.5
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

## Stylised human, 1.85 m tall. Limb pivots are named LegL/LegR/ArmL/ArmR so
## the walk cycle can rotate them around hips and shoulders.
static func make_person(parent: Node3D, shirt: Color, pants_color := Color(0.16, 0.20, 0.45)) -> Node3D:
	var root := Node3D.new()
	root.name = "Figure"
	parent.add_child(root)
	var skin := colored(Color(0.86, 0.68, 0.52), 0.62)
	var pants := colored(pants_color, 0.88)
	var shirt_mat := colored(shirt, 0.80)
	var hair_mat := colored(Color(0.20, 0.13, 0.09), 0.92)
	var shoe_mat := colored(Color(0.07, 0.07, 0.08), 0.75, 0.0, 0.15)
	var eye_mat := colored(Color(0.06, 0.06, 0.07), 0.35)

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LegL" if side < 0.0 else "LegR"
		leg.position = Vector3(0.14 * side, 0.92, 0)
		root.add_child(leg)
		# Slight taper: thigh box, then a narrower calf box.
		make_box(leg, Vector3(0, -0.24, 0), Vector3(0.21, 0.46, 0.23), pants)
		make_box(leg, Vector3(0, -0.66, 0), Vector3(0.18, 0.44, 0.20), pants)
		make_box(leg, Vector3(0, -0.90, 0.03), Vector3(0.20, 0.12, 0.28), shoe_mat)

	# Torso: chest wider than waist.
	make_box(root, Vector3(0, 1.22, 0), Vector3(0.56, 0.46, 0.28), shirt_mat)
	make_box(root, Vector3(0, 1.50, 0), Vector3(0.62, 0.24, 0.30), shirt_mat)
	make_box(root, Vector3(0, 1.02, 0), Vector3(0.50, 0.14, 0.26), pants)
	# Neck and collar
	make_box(root, Vector3(0, 1.64, 0), Vector3(0.16, 0.10, 0.16), skin)

	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.name = "ArmL" if side < 0.0 else "ArmR"
		arm.position = Vector3(0.40 * side, 1.52, 0)
		root.add_child(arm)
		make_box(arm, Vector3(0, -0.16, 0), Vector3(0.17, 0.34, 0.19), shirt_mat)
		make_box(arm, Vector3(0, -0.48, 0), Vector3(0.15, 0.32, 0.17), skin)
		make_box(arm, Vector3(0, -0.68, 0), Vector3(0.16, 0.12, 0.17), skin)

	make_sphere(root, Vector3(0, 1.80, 0), 0.16, skin)
	make_box(root, Vector3(0, 1.90, 0.01), Vector3(0.33, 0.12, 0.33), hair_mat)
	make_box(root, Vector3(0, 1.82, 0.15), Vector3(0.28, 0.06, 0.04), hair_mat)
	for side in [-1.0, 1.0]:
		make_box(root, Vector3(0.06 * side, 1.82, 0.15), Vector3(0.04, 0.03, 0.02), eye_mat)
	return root
