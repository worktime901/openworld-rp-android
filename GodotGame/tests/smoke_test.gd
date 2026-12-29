extends SceneTree

var _t := 0.0
var _car = null
var _ai_car = null
var _start := Vector3.ZERO
var _ai_start := Vector3.ZERO
var _phase := 0
var _next_print := 0.0

func _init() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)

func _process(delta: float) -> bool:
	_t += delta
	if _phase == 0 and _t > 1.5:
		var scene := root.get_node("Main")
		var vehicles: Array = scene.get("vehicles")
		_car = vehicles[0]
		_ai_car = vehicles[vehicles.size() - 1]
		_start = _car.global_position
		_ai_start = _ai_car.global_position
		print("[SMOKE] start pos=", _start)
		Input.action_press("move_forward")
		_phase = 1
	elif _phase == 1 and _t > 4.0:
		_car.set("controlled", false)
		Input.action_release("move_forward")
		_phase = 2
	elif _phase == 2 and _t > 8.0:
		var moved: float = _car.global_position.distance_to(_start)
		var ai_moved: float = _ai_car.global_position.distance_to(_ai_start)
		print("[SMOKE] FINAL moved=", moved, " ai=", ai_moved)
		var ok: bool = moved > 12.0 and ai_moved > 5.0
		print("[SMOKE] ", "PASS" if ok else "FAIL")
		quit(0 if ok else 1)
		return true

	if _phase >= 1 and _t >= _next_print:
		_next_print = _t + 0.5
		var wheels: Array = _car.get_children()
		var ef := -1.0
		var contact := false
		for w in wheels:
			if w is VehicleWheel3D:
				ef = w.engine_force
				contact = w.is_in_contact()
				break
		print("[SMOKE] t=", snappedf(_t, 0.1), " pos=", _car.global_position,
			" fwd=", snappedf(_car.get_forward_speed(), 0.1),
			" ctrl=", _car.get("controlled"), " fuel=", _car.get("fuel"),
			" act=", Input.is_action_pressed("move_forward"),
			" engine=", ef, " contact=", contact)
	return false
