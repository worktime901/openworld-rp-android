extends Control

## Top-down minimap drawn from the main node's world state:
## roads, building footprints, vehicles, the player and the mission target.

var main_node: Node

const ROAD_CENTERS := [-144.0, -108.0, -72.0, -36.0, 0.0, 36.0, 72.0, 108.0, 144.0]
const WORLD_HALF := 155.0

var _bg := StyleBoxFlat.new()

func _ready() -> void:
	_bg.bg_color = Color(0.05, 0.08, 0.12, 0.78)
	_bg.corner_radius_top_left = 14
	_bg.corner_radius_top_right = 14
	_bg.corner_radius_bottom_left = 14
	_bg.corner_radius_bottom_right = 14
	_bg.border_color = Color(1, 1, 1, 0.85)
	_bg.border_width_left = 2
	_bg.border_width_top = 2
	_bg.border_width_right = 2
	_bg.border_width_bottom = 2

func _process(_delta: float) -> void:
	queue_redraw()

func _world_to_map(world: Vector3, center: Vector2, scale: float) -> Vector2:
	return center + Vector2(world.x, world.z) * scale

func _draw() -> void:
	if main_node == null:
		return
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(_bg, rect)

	var center := size * 0.5
	var scale := (minf(size.x, size.y) * 0.5) / WORLD_HALF

	# Roads
	var road_color := Color(0.62, 0.66, 0.70, 0.9)
	for c in ROAD_CENTERS:
		var x: float = center.x + float(c) * scale
		draw_line(Vector2(x, 0), Vector2(x, size.y), road_color, 3.0)
		var y: float = center.y + float(c) * scale
		draw_line(Vector2(0, y), Vector2(size.x, y), road_color, 3.0)

	# Buildings
	var building_color := Color(0.45, 0.50, 0.57, 0.95)
	var rects: Array = main_node.get("building_rects")
	if rects:
		for r in rects:
			var rr: Rect2 = r
			var top_left := center + Vector2(rr.position.x, rr.position.y) * scale
			var bottom_right := center + Vector2(rr.position.x + rr.size.x, rr.position.y + rr.size.y) * scale
			draw_rect(Rect2(top_left, bottom_right - top_left), building_color, true)

	# Gas station
	var gas_pos: Vector3 = main_node.get("gas_station_pos")
	draw_circle(_world_to_map(gas_pos, center, scale), 4.5, Color(0.20, 0.55, 1.0))

	# Vehicles + player from the snapshot main publishes every HUD refresh.
	var points: Array = main_node.get("minimap_points")
	if points:
		for p in points:
			var pos3: Vector3 = p.get("pos", Vector3.ZERO)
			var kind: String = str(p.get("kind", "car"))
			var col := Color(0.9, 0.25, 0.25)
			if kind == "active":
				col = Color(0.20, 0.55, 1.0)
			elif kind == "ai":
				col = Color(1.0, 0.30, 0.85)
			elif kind == "player":
				col = Color.WHITE
			draw_circle(_world_to_map(pos3, center, scale), 4.0, col)

	# Mission target (pulsing)
	var target_pos: Vector3 = main_node.get("mission_target_pos")
	var pulse := 6.0 + 2.5 * sin(Time.get_ticks_msec() / 180.0)
	draw_circle(_world_to_map(target_pos, center, scale), pulse, Color(1.0, 0.78, 0.10))
