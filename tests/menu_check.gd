extends SceneTree
## Dev tool: the menu and saved progress through the real scenes, no window.
## godot --headless --path . --script tests/menu_check.gd
## Uses its own progress file, never the player's.

const Session = preload("res://scripts/session.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const Progress = preload("res://scripts/core/progress.gd")

var _frames := 0
var _failures := 0
var _menu: Control
var _game: Node


func _initialize() -> void:
	Session.progress_path = "user://menu_check_progress.json"
	DirAccess.remove_absolute(Session.progress_path)
	_menu = _open_menu()


func _open_menu() -> Control:
	var menu: Control = load(Session.MENU_SCENE).instantiate()
	menu.change_scenes = false
	root.add_child(menu)
	return menu


func _check(condition: bool, message: String) -> void:
	print("%s  %s" % ["ok  " if condition else "FAIL", message])
	if not condition:
		_failures += 1


func _click(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)


func _process(_delta: float) -> bool:
	_frames += 1
	match _frames:
		5:
			_check(_menu.buttons.size() == Session.levels().size(), "one card per level: %d" % _menu.buttons.size())
			_check(not _menu.buttons["first_watch"].play.disabled, "level 1 can be played")
			_check(_menu.buttons["twin_roads"].play.disabled, "level 2 is locked on a fresh save")
			_check(_menu.buttons["first_watch"].endless.disabled, "endless is locked until the level is beaten")
			Session.level_id = ""
			_click(_menu.buttons["first_watch"].play)
		8:
			_check(Session.level_id == "first_watch" and not Session.endless, "clicking Play picks the level: '%s'" % Session.level_id)
			# Play level 2 for real and win it.
			_menu.queue_free()
			Session.level_id = "twin_roads"
			_game = load(Session.GAME_SCENE).instantiate()
			root.add_child(_game)
		12:
			_check(_game.level_name == "Twin Roads", "the game scene loads the chosen level: %s" % _game.level_name)
			_check(_game.sim.gates.size() == 2, "with its two gates")
			_game.sim.phase = Simulation.Phase.WON
			_game.sim.state_changed.emit()
		16:
			_check(Progress.open(Session.progress_path).stars("twin_roads") == 3, "winning with a whole Keep saves three stars")
			_check(_game._hud._result_buttons.visible and _game._hud._next_button.visible, "victory offers the next level")
			_game.queue_free()
			# Endless: outlasting the level's own waves counts as beating it.
			Session.level_id = "first_watch"
			Session.endless = true
			_game = load(Session.GAME_SCENE).instantiate()
			root.add_child(_game)
		20:
			_check(not _game.sim.endless.is_empty(), "endless rules are loaded")
			_check(not _game._hud.has_next_level, "no next level button in endless play")
			_game.sim.wave_index = _game.sim.scripted_waves + 4
			_game.sim.keep_at_scripted_end = _game.sim.max_keep_health / 2
			_game.sim.keep_health = 0
			_game.sim.phase = Simulation.Phase.LOST
			_game.sim.state_changed.emit()
		24:
			var progress := Progress.open(Session.progress_path)
			_check(progress.best_endless("first_watch") == _game.sim.scripted_waves + 4, "endless run saved: wave %d" % progress.best_endless("first_watch"))
			_check(progress.stars("first_watch") == 2, "and the level counts as beaten with the Keep it had then: %d stars" % progress.stars("first_watch"))
			_game.queue_free()
			Session.endless = false
			_menu = _open_menu()
		28:
			_check(not _menu.buttons["twin_roads"].play.disabled, "level 2 is open now")
			_check(not _menu.buttons["first_watch"].endless.disabled, "endless is open for level 1")
			_check(_menu.buttons["first_watch"].endless.text.contains("wave 9"), "and shows the best run: %s" % _menu.buttons["first_watch"].endless.text)
			_click(_menu.buttons["first_watch"].endless)
		31:
			_check(Session.endless and Session.level_id == "first_watch", "clicking Endless starts endless play")
			DirAccess.remove_absolute(Session.progress_path)
			print("%d failed" % _failures)
			return true
	return false
