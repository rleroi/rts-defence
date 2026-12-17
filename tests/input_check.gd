extends SceneTree
## Dev tool: drives the real game window with synthetic mouse and key events
## and reports whether clicks, drags, selling and hotkeys do what they should.
## Runs without a window, so it does not disturb a game being played:
## godot --headless --path . --script tests/input_check.gd

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const Session = preload("res://scripts/session.gd")

var _frames := 0
var _main: Node
var _failures := 0
var _count_before := 0
var _clock_before := 0.0
var _wood_before := 0
var _vacant := Vector2i(-1, -1)
var _pick := Vector2i(72, 49)


func _initialize() -> void:
	Session.progress_path = "user://input_check_progress.json"
	DirAccess.remove_absolute(Session.progress_path)
	_main = load("res://scenes/main.tscn").instantiate()
	_main.show_intro = false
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


func _click_at(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)


func _press_at(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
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
		8:
			_check(_main.selected_type == "" and _main._hud.active_group == "", "a level opens with no tool in hand and no group open")
			_main._select_group("Walls")
			_main._select("barricade")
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
			_button(a, MOUSE_BUTTON_RIGHT, true)
		31:
			_button(a, MOUSE_BUTTON_RIGHT, false)
			_check(_main.selected_type == "" and sim.grid.structure_at(a) != null, "right click puts the tool away and sells nothing")
		32:
			_button(a, MOUSE_BUTTON_RIGHT, true)
		34:
			_button(a, MOUSE_BUTTON_RIGHT, false)
			_check(sim.grid.structure_at(a) != null, "right click never sells")
			_check(_main._hud.active_group == "", "a second right click closes the build group")
			_main._select_group("Walls")
			_key(KEY_X)
		36:
			_check(sim.grid.structure_at(a) == null, "X sells what is under the pointer")
			_check(sim.stock.wood == 70, "sale refunded in full, have %d wood" % sim.stock.wood)
			_key(KEY_TAB)
		38:
			_check(_main._hud.active_group == "Traps" and _main.selected_type == "", "Tab switches to the Traps group and picks nothing: %s '%s'" % [_main._hud.active_group, _main.selected_type])
			_key(KEY_2)
		40:
			_check(_main.selected_type == "tar_pit", "number key picks within the group, selected %s" % _main.selected_type)
			_key(KEY_TAB)
		42:
			_key(KEY_3)
		44:
			_check(_main.selected_type == "mortar", "next group is Towers, 3 picks the mortar, selected %s" % _main.selected_type)
			_key(KEY_P)
		46:
			_check(_main.paused, "P pauses")
			_check(_main._frozen(), "nothing can be built while paused")
			_key(KEY_P)
			_key(KEY_BRACKETRIGHT)
		48:
			_check(not _main.paused and _main.speed == 2.0, "P resumes and ] raises speed to %dx" % int(_main.speed))
			_key(KEY_SPACE)
		50:
			_check(sim.phase == 1, "Space starts the first wave")
			_check(sim.gold == 550, "which pays no bonus, gold %d" % sim.gold)
			# Click the menu: must select, and must not build through the button.
			var button: Button = _main._hud._menu_buttons["ballista"]
			var at: Vector2 = button.get_global_rect().get_center()
			for pressed in [true, false]:
				var event := InputEventMouseButton.new()
				event.position = at
				event.global_position = at
				event.button_index = MOUSE_BUTTON_LEFT
				event.pressed = pressed
				root.push_input(event, true)
		54:
			_check(_main.selected_type == "ballista", "clicking a menu button selects it, selected %s" % _main.selected_type)
			var count := 0
			for structure in sim.grid.structures.values():
				if structure.type == "ballista":
					count += 1
			_check(count == 0, "clicking the menu builds nothing behind it")
			# Upgrade with U: build a barricade, keep the pointer on it, press U.
			_main._select("barricade")
			_move(Vector2i(78, 45))
		56:
			_button(Vector2i(78, 45), MOUSE_BUTTON_LEFT, true)
		58:
			_button(Vector2i(78, 45), MOUSE_BUTTON_LEFT, false)
		60:
			_check(sim.grid.structure_at(Vector2i(78, 45)) != null, "barricade built during the wave")
			_key(KEY_U)
		62:
			var upgraded = sim.grid.structure_at(Vector2i(78, 45))
			_check(upgraded != null and upgraded.level == 1, "U upgrades the structure under the pointer")
			_check(upgraded != null and upgraded.max_hp > 100.0, "upgrade raised its health to %d" % (int(upgraded.max_hp) if upgraded != null else 0))
			# Minimap: a click moves the camera and builds nothing.
			_count_before = sim.grid.structures.size()
			_click_at(_main._hud.minimap.global_position + Vector2(20.5, 30.5) * 2.0)
		66:
			var look: Vector3 = _main._camera_rig.position
			_check(absf(look.x - 20.5) < 1.0 and absf(look.z - 30.5) < 1.0, "minimap click moves the camera, now at %.1f, %.1f" % [look.x, look.z])
			_check(sim.grid.structures.size() == _count_before, "minimap click builds nothing")
			_key(KEY_HOME)
		68:
			_check(absf(_main._camera_rig.position.x - sim.grid.keep.x - 0.5) < 0.1, "Home returns to the stronghold")
			# Market: trade buttons appear and buy a lot.
			_check(not _main._hud._trade.visible, "no trade buttons without a market")
			sim.stock.gold = 500
			sim.stock.wood = 100
			_check(sim.try_place(Vector2i(70, 45), "market") == "", "market placed")
		74:
			_check(_main._hud._trade.visible, "trade buttons show once a market stands")
			_wood_before = sim.stock.wood
			_click_at(_main._hud._trade.get_child(0).get_global_rect().get_center())
		78:
			_check(sim.stock.wood == _wood_before + sim.trade_lot(), "Buy wood button adds a lot, wood %d" % sim.stock.wood)
			_check(sim.grid.structures.size() == _count_before + 1, "trade click builds nothing behind the button")
			# Vacant building: more farms than beds, the last one gets a sign.
			sim.stock.wood = 5000
			# Farms cover two cells each way.
			for x in range(60, 90, 2):
				sim.try_place(Vector2i(x, 52), "farm")
				if sim.workforce.unstaffed > 0:
					_vacant = Vector2i(x, 52)
					break
			_check(sim.workforce.status(_vacant) == "housing", "farm beyond housing is vacant: %s" % sim.workforce.status(_vacant))
		140:
			# Signs refresh twice a second; headless frames can be quicker than that.
			_main._vacancy_view._refresh()
			_check(_main._vacancy_view.sign_reason(_vacant) == "housing", "warning sign over it: '%s'" % _main._vacancy_view.sign_reason(_vacant))
			_check(_main._structure_info(_vacant).contains("VACANT: no free housing"), "hover text says why")
			_check(_main._vacancy_view.sign_reason(Vector2i(70, 45)) == "", "no sign over the market")
			# Click a structure: it is selected and its buttons work.
			sim.stock = {"gold": 5000, "wood": 5000, "stone": 5000, "iron": 5000, "food": 5000}
			_check(sim.try_place(_pick, "archer_post") == "", "archer post placed for the selection check")
			_count_before = sim.grid.structures.size()
			_move(_pick)
		142:
			_button(_pick, MOUSE_BUTTON_LEFT, true)
		144:
			_button(_pick, MOUSE_BUTTON_LEFT, false)
		150:
			_check(_main._selected == _pick, "left click on a structure selects it")
			_check(_main.selected_type == "", "and puts the build tool away")
			_main._select("barricade")
			_check(_main._selected == Grid.INVALID_CELL, "picking a card lets go of the structure")
			_main._select_cell(_pick)
			_main._show_details(_pick)
			_check(sim.grid.structures.size() == _count_before, "and builds nothing")
			_check(_main._hud._actions.visible, "action buttons show")
			_check(_main._hud._action_buttons["upgrade"].icon != null, "with their icons")
			_check(not _main._hud._action_buttons.has("upgrade_all") or not _main._hud._action_buttons["upgrade_all"].visible, "no 'all alike' button for a single structure")
			# Press now, release frames later with the pointer still: the HUD refreshes in between.
			_press_at(_main._hud._action_buttons["upgrade"].get_global_rect().get_center(), true)
		151, 152, 153:
			_main._hud_dirty = true
		154:
			_check(_main._hud._action_buttons["upgrade"].is_hovered(), "button stays lit under a still pointer")
			_press_at(_main._hud._action_buttons["upgrade"].get_global_rect().get_center(), false)
		156:
			_check(sim.grid.structure_at(_pick).level == 1, "Upgrade button upgrades it")
			_check(_main._hud._action_buttons["repair"].disabled, "Repair button is greyed out on an undamaged structure")
			_click_at(_main._hud._action_buttons["sell"].get_global_rect().get_center())
		162:
			_check(sim.grid.structure_at(_pick) == null, "Sell button sells it")
			_check(_main._selected == Grid.INVALID_CELL and not _main._hud._actions.visible, "selection and buttons gone")
			# Esc puts the build tool away: clicks on open ground build nothing.
			_main._select("barricade")
			_key(KEY_ESCAPE)
		164:
			_check(_main.selected_type == "", "Esc puts the build tool away")
			_count_before = sim.grid.structures.size()
			_move(_pick)
			_button(_pick, MOUSE_BUTTON_LEFT, true)
		166:
			_button(_pick, MOUSE_BUTTON_LEFT, false)
		168:
			_check(sim.grid.structures.size() == _count_before, "without a tool a click builds nothing")
			var card: Button = _main._hud._menu_buttons["barricade"]
			_main._select_group("Walls")
			_check(_main.selected_type == "", "opening a group picks nothing")
			_check(_main._hud.active_group == "" and not _main._hud._card_panel.visible, "asking for the open group closes it")
			_main._select_group("Walls")
			_check(_main._hud.active_group == "Walls" and _main._hud._card_panel.visible, "and again opens it")
			_click_at(card.get_global_rect().get_center())
		170:
			_check(_main.selected_type == "barricade", "clicking a card takes the tool")
			_move(Vector2i(78, 53))
		171:
			_check(_main._ghost.visible and _main._ghost.mesh != null, "the structure to build shows as a ghost under the pointer")
			_click_at(_main._hud._menu_buttons["barricade"].get_global_rect().get_center())
		172:
			_check(_main.selected_type == "", "clicking the picked card puts it away too")
			_check(not _main._hud._menu_buttons["barricade"].button_pressed, "and the card is no longer lit")
			# Letting go once more closes the open build group; after that Esc opens the menu and time stops.
			_check(_main._hud.active_group != "" and _main._let_go() and _main._hud.active_group == "", "with no tool in hand the build group closes next")
			_key(KEY_ESCAPE)
		174:
			_check(_main._hud.pause_menu_shown(), "Esc with nothing in hand opens the menu")
			_count_before = sim.grid.structures.size()
			_clock_before = sim.clock
			_key(KEY_1)
			_button(Vector2i(84, 53), MOUSE_BUTTON_LEFT, true)
		177:
			_button(Vector2i(84, 53), MOUSE_BUTTON_LEFT, false)
			_check(_main.selected_type == "" and sim.grid.structures.size() == _count_before, "the map takes no keys or clicks while the menu is up")
			_check(_main._hud._speed_label.text == "paused", "the HUD says paused: %s" % _main._hud._speed_label.text)
		180:
			_check(sim.clock == _clock_before, "the game stands still behind the menu")
			var resume: Button = _main._hud.pause_box.get_child(1)
			_check(resume.text.begins_with("Resume"), "menu has a Resume button: %s" % resume.text)
			_click_at(resume.get_global_rect().get_center())
		184:
			_check(not _main._hud.pause_menu_shown(), "Resume closes it")
			_check(sim.clock > _clock_before, "and time runs again")
			_check(not _main._hud._result_buttons.visible, "no end-of-level buttons during play")
			# A tower held over a stone wall shows where it will stand and how far it reaches.
			sim.stock["stone"] += 100
			sim.stock["gold"] += 500
			sim.stock["wood"] += 500
			sim.stock["iron"] += 100
			sim.try_place(Vector2i(84, 55), "stone_wall")
			_main._select("ballista")
			_move(Vector2i(80, 55))
		185:
			_move(Vector2i(84, 55))
		187:
			_check(_main._range_preview.multimesh.instance_count > 20, "ballista held over a wall shows its reach: %d cells" % _main._range_preview.multimesh.instance_count)
			_check(_main._ghost.visible and _main._ghost.position.y > 0.5, "and its ghost stands on the wall, at height %.2f" % _main._ghost.position.y)
			_main._select("")
			sim.keep_health = 0
			sim.phase = Simulation.Phase.LOST
			sim.state_changed.emit()
		190:
			_check(_main._hud._result_buttons.visible and not _main._hud._next_button.visible, "defeat shows Retry and Menu, not Next level")
			_check(FileAccess.file_exists(Session.progress_path) == false, "a defeat saves no progress")
			print("%d failed" % _failures)
			return true
	return false
