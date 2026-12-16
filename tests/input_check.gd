extends SceneTree
## Dev tool: drives the real game window with synthetic mouse and key events
## and reports whether clicks, drags, selling and hotkeys do what they should.
## Runs without a window, so it does not disturb a game being played:
## godot --headless --path . --script tests/input_check.gd

var _frames := 0
var _main: Node
var _failures := 0


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _screen(cell: Vector2i) -> Vector2:
	var camera: Camera3D = _main._camera_rig.camera
	return camera.unproject_position(Vector3(cell.x + 0.5, 0.0, cell.y + 0.5))


func _move(cell: Vector2i) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _screen(cell)
	event.global_position = event.position
	root.push_input(event, true)


func _button(cell: Vector2i, button: int, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = _screen(cell)
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)


func _key(keycode: int) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)


func _check(condition: bool, message: String) -> void:
	print("%s  %s" % ["ok  " if condition else "FAIL", message])
	if not condition:
		_failures += 1


func _process(_delta: float) -> bool:
	_frames += 1
	var sim = _main.sim
	var a := Vector2i(80, 47)
	match _frames:
		10:
			_move(a)
		12:
			_button(a, MOUSE_BUTTON_LEFT, true)
		14:
			_button(a, MOUSE_BUTTON_LEFT, false)
		16:
			_check(sim.grid.structure_at(a) != null and sim.grid.structure_at(a).type == "barricade", "left click builds the selected barricade on the hovered cell")
			_check(sim.stock.wood == 110, "click paid 10 wood, have %d" % sim.stock.wood)
			_move(Vector2i(82, 50))
		18:
			_button(Vector2i(82, 50), MOUSE_BUTTON_LEFT, true)
		20, 22, 24, 26:
			_move(Vector2i(82 + (_frames - 18) / 2, 50))
		28:
			_button(Vector2i(86, 50), MOUSE_BUTTON_LEFT, false)
		30:
			var built := 0
			for x in range(82, 87):
				if sim.grid.structure_at(Vector2i(x, 50)) != null:
					built += 1
			_check(built == 5, "dragging paints a row, built %d of 5" % built)
			_move(a)
		32:
			_button(a, MOUSE_BUTTON_RIGHT, true)
		34:
			_button(a, MOUSE_BUTTON_RIGHT, false)
		36:
			_check(sim.grid.structure_at(a) == null, "right click sells")
			_check(sim.stock.wood == 70, "sale refunded in full, have %d wood" % sim.stock.wood)
			_key(KEY_TAB)
		38:
			_check(_main.selected_type == "woodcutter", "Tab switches to the Economy group, selected %s" % _main.selected_type)
			_key(KEY_2)
		40:
			_check(_main.selected_type == "quarry", "number key picks within the group, selected %s" % _main.selected_type)
			_key(KEY_TAB)
		42:
			_key(KEY_3)
		44:
			_check(_main.selected_type == "spike_trap", "back in Defense, 3 picks the spike trap, selected %s" % _main.selected_type)
			_key(KEY_P)
		46:
			_check(_main.paused, "P pauses")
			_key(KEY_P)
			_key(KEY_BRACKETRIGHT)
		48:
			_check(not _main.paused and _main.speed == 2.0, "P resumes and ] raises speed to %dx" % int(_main.speed))
			_key(KEY_SPACE)
		50:
			_check(sim.phase == 1, "Space calls the wave early")
			_check(sim.gold > 400, "early call paid a bonus, gold %d" % sim.gold)
			# Click the menu: must select, and must not build through the button.
			var button: Button = _main._hud._menu_buttons["tar_pit"]
			var at: Vector2 = button.get_global_rect().get_center()
			for pressed in [true, false]:
				var event := InputEventMouseButton.new()
				event.position = at
				event.global_position = at
				event.button_index = MOUSE_BUTTON_LEFT
				event.pressed = pressed
				root.push_input(event, true)
		54:
			_check(_main.selected_type == "tar_pit", "clicking a menu button selects it, selected %s" % _main.selected_type)
			var count := 0
			for structure in sim.grid.structures.values():
				if structure.type == "tar_pit":
					count += 1
			_check(count == 0, "clicking the menu builds nothing behind it")
		56:
			print("%d failed" % _failures)
			return true
	return false
