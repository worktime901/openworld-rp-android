extends CanvasLayer

## Runtime-built HUD: stats/mission labels, speed + fuel bars, touch buttons
## and the minimap. Buttons feed the same Input actions as the keyboard,
## so one control path drives PC and Android.

var stats_label: Label
var mission_label: Label
var speed_label: Label
var fuel_bar: ProgressBar
var minimap: Control

func _ready() -> void:
	layer = 10

	var stats_settings := LabelSettings.new()
	stats_settings.font_size = 22
	stats_settings.font_color = Color.WHITE
	stats_settings.shadow_color = Color(0, 0, 0, 0.85)
	stats_settings.shadow_offset = Vector2(2, 2)
	stats_settings.outline_size = 6
	stats_settings.outline_color = Color(0, 0, 0, 0.55)

	stats_label = _make_label(stats_settings)
	stats_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	stats_label.offset_left = 16
	stats_label.offset_top = 12
	stats_label.offset_right = 560
	stats_label.offset_bottom = 52
	stats_label.text = "$25000"
	add_child(stats_label)

	mission_label = _make_label(stats_settings)
	mission_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mission_label.offset_left = 16
	mission_label.offset_top = 52
	mission_label.offset_right = 640
	mission_label.offset_bottom = 92
	mission_label.text = ""
	add_child(mission_label)

	speed_label = _make_label(stats_settings)
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.offset_left = -220
	speed_label.offset_top = -150
	speed_label.offset_right = -16
	speed_label.offset_bottom = -108
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_label.text = "0 km/h"
	add_child(speed_label)

	fuel_bar = ProgressBar.new()
	fuel_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fuel_bar.offset_left = -226
	fuel_bar.offset_top = -98
	fuel_bar.offset_right = -16
	fuel_bar.offset_bottom = -76
	fuel_bar.min_value = 0
	fuel_bar.max_value = 100
	fuel_bar.value = 100
	fuel_bar.show_percentage = false
	add_child(fuel_bar)

	# Minimap (top-right)
	var minimap_script: GDScript = preload("res://scripts/minimap.gd")
	minimap = minimap_script.new() as Control
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -172
	minimap.offset_top = 14
	minimap.offset_right = -14
	minimap.offset_bottom = 172
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.set("main_node", get_parent())
	add_child(minimap)

	# Touch buttons ---------------------------------------------------------
	# Left cluster: steer.
	_make_touch_button("◀", "move_left", Vector2(16, -128), Vector2(92, -52))
	_make_touch_button("▶", "move_right", Vector2(100, -128), Vector2(176, -52))
	# Right cluster: pedals + special actions.
	_make_touch_button("▲", "move_forward", Vector2(-176, -128), Vector2(-100, -52))
	_make_touch_button("▼", "move_back", Vector2(-92, -128), Vector2(-16, -52))
	_make_touch_button("Бег", "sprint", Vector2(-268, -128), Vector2(-184, -52))
	_make_touch_button("E", "", Vector2(-360, -128), Vector2(-276, -52))

	var jump_btn := _make_touch_button("⬆", "", Vector2(-452, -128), Vector2(-368, -52))
	jump_btn.button_down.connect(func() -> void:
		Input.action_press("jump")
		Input.action_press("handbrake"))
	jump_btn.button_up.connect(func() -> void:
		Input.action_release("jump")
		Input.action_release("handbrake"))

func _make_label(settings: LabelSettings) -> Label:
	var label := Label.new()
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _make_touch_button(text: String, action: String, from: Vector2, to: Vector2) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 22)
	button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	button.offset_left = from.x
	button.offset_top = from.y
	button.offset_right = to.x
	button.offset_bottom = to.y
	button.modulate = Color(1, 1, 1, 0.88)
	if action == "E" or text == "E":
		button.button_down.connect(func() -> void:
			var main := get_tree().get_first_node_in_group("game_main")
			if main and main.has_method("toggle_vehicle"):
				main.toggle_vehicle())
	elif action != "":
		button.button_down.connect(func() -> void: Input.action_press(StringName(action)))
		button.button_up.connect(func() -> void: Input.action_release(StringName(action)))
	add_child(button)
	return button

func update_stats(speed_kmh: int, fuel_percent: int, money: int, orders: int, mode_text: String) -> void:
	if stats_label:
		stats_label.text = "$%d" % money
	if mission_label:
		mission_label.text = "%s   •   Заказы: %d" % [mode_text, orders]
	if speed_label:
		speed_label.text = "%d km/h" % speed_kmh
	if fuel_bar:
		fuel_bar.value = fuel_percent
