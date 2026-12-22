extends Node3D
## Game root. Builds the scene in code, turns player input into simulation calls
## and advances the simulation at a fixed time step.

const Grid = preload("res://scripts/core/grid.gd")
const LevelLoader = preload("res://scripts/core/level_loader.gd")
const Data = preload("res://scripts/core/data.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const GridView = preload("res://scripts/view/grid_view.gd")
const EnemiesView = preload("res://scripts/view/enemies_view.gd")
const WorkersView = preload("res://scripts/view/workers_view.gd")
const CameraRig = preload("res://scripts/view/camera_rig.gd")
const PathPreview = preload("res://scripts/view/path_preview.gd")
const RangePreview = preload("res://scripts/view/range_preview.gd")
const EffectsView = preload("res://scripts/view/effects_view.gd")
const Hud = preload("res://scripts/ui/hud.gd")

const Session = preload("res://scripts/session.gd")
const Progress = preload("res://scripts/core/progress.gd")
const SoundPlayer = preload("res://scripts/audio/sound_player.gd")
const SIM_STEP := 1.0 / 60.0
## Time per frame for recomputing enemy paths after the board changed.
const PATH_BUDGET_USEC := 3000
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
const MAX_STEPS_PER_FRAME := 16
const WAVE_REPORT_SECONDS := 8.0
const SELECTION_COLOR := Color("ffe07a")
const WORK_STATUS := {
	"housing": "VACANT: no free housing. Build a house",
	"route": "VACANT: no way here from the stronghold. Clear trees or open a wall",
	"walking": "Worker is on the way",
	"no_trees": "IDLE: no trees left in reach. Sell it or build nearer a forest",
}
const CREW_STATUS := {
	"housing": "CANNOT FIRE: no free housing for a crew. Build a house",
	"route": "CANNOT FIRE: no way here from the stronghold for a crew",
	"walking": "CANNOT FIRE yet: the crew is on the way",
}
const ReplayLog = preload("res://scripts/replay_log.gd")
const VacancyView = preload("res://scripts/view/vacancy_view.gd")
const UpgradeView = preload("res://scripts/view/upgrade_view.gd")
const PlacementView = preload("res://scripts/view/placement_view.gd")
const Models = preload("res://scripts/view/models.gd")
const CURSOR_OK := Color(0.4, 1.0, 0.5, 0.45)
const GHOST_OK := Color(0.6, 1.0, 0.65, 0.55)
const GHOST_BAD := Color(1.0, 0.4, 0.35, 0.45)
const CURSOR_IDLE := Color(1.0, 1.0, 1.0, 0.25)
const CURSOR_BAD := Color(1.0, 0.3, 0.25, 0.45)
const GATE_ACTIVE_COLOR := Color("ff5a3a")
const GATE_IDLE_COLOR := Color(0.75, 0.75, 0.75, 0.4)
const GATE_BEACON_COLOR := Color(1.0, 0.3, 0.2, 0.3)
const GATE_BEACON_HEIGHT := 14.0
## On a screen with more lines than this the board is drawn at about this many and
## scaled up sharply; the HUD keeps the full resolution. A Retina screen has 2200.
const MOST_LINES := 1440.0

enum Paint { NONE, PLACE, SELL }

var sim: Simulation
var grid: Grid
var structure_defs: Dictionary = {}
var level_name := ""
## Dev tools switch the opening panel (new enemies, new structures) off.
var show_intro := true
var selected_type := ""
var speed := 1.0
var paused := false

var _camera_rig: CameraRig
var _preview: PathPreview
var _range_preview: RangePreview
var _hovered := Grid.INVALID_CELL
## The structure the player clicked; its details and action buttons stay on screen.
var _selected := Grid.INVALID_CELL
var _selection_marker: MeshInstance3D
var _replay: ReplayLog
var _hud: Hud
var _cursor: MeshInstance3D
var _cursor_material: StandardMaterial3D
var _ghost: MeshInstance3D
var _grid_view: GridView
## Views that move at game speed: each has a time_scale, 0 while paused.
var _moving_views: Array = []
var _sun: DirectionalLight3D
var _upgrade_view: UpgradeView
var _placement_view: PlacementView
var _ghost_material: StandardMaterial3D
var _paint: int = Paint.NONE
var _last_painted := Grid.INVALID_CELL
var _routes: Array = []
var _time_bank := 0.0
var _hud_dirty := true
var _mouse_position := Vector2.ZERO
var _mouse_seen := false
var _hud_clock := 0.0
var _shown_wave := 0
var _gate_labels: Array[Label3D] = []
var _gate_beacons: Array[MeshInstance3D] = []
var _vacancy_view: Node3D
var _result_saved := false
var _sounds: SoundPlayer


func _ready() -> void:
	structure_defs = Data.load_json("res://data/structures.json")
	var enemy_defs := Data.load_json("res://data/enemies.json")
	var level := LevelLoader.load_level(Session.level_file(Session.level_id))
	if level.error != "":
		push_error(level.error)
		_show_load_error(level.error)
		return
	sim = Simulation.new(level, structure_defs, enemy_defs, 1, Data.load_json("res://data/economy.json"))
	for error in sim.errors:
		push_error(error)
	sim.async_paths = true
	if Session.endless:
		sim.endless = Data.load_json(Session.ENDLESS_PATH)
	grid = sim.grid
	level_name = level.name

	_add_environment()
	get_window().size_changed.connect(_fit_resolution)
	_fit_resolution()
	_grid_view = GridView.new()
	add_child(_grid_view)
	_grid_view.setup(grid, sim.routes())
	if Models.find("keep") != null:
		# The torches by the gate.
		var hearth := Node3D.new()
		hearth.position = Grid.cell_to_world(grid.keep)
		add_child(hearth)
		_add_fire_light(hearth, Vector3(0.0, 0.8, 1.9), 3.0)
	# Moving parts: spikes jump, maces swing, ballistas turn to their target.
	sim.trap_triggered.connect(_grid_view.strike)
	sim.area_struck.connect(_grid_view.strike)
	sim.shot_fired.connect(_grid_view.aim)
	var enemies_view := EnemiesView.new()
	add_child(enemies_view)
	enemies_view.setup(sim)
	var workers_view := WorkersView.new()
	add_child(workers_view)
	workers_view.setup(sim.workforce, _grid_view)
	_upgrade_view = UpgradeView.new()
	add_child(_upgrade_view)
	_upgrade_view.setup(sim)
	_placement_view = PlacementView.new()
	add_child(_placement_view)
	_placement_view.setup(sim)
	_vacancy_view = VacancyView.new()
	add_child(_vacancy_view)
	_vacancy_view.setup(sim)
	_preview = PathPreview.new()
	add_child(_preview)
	_range_preview = RangePreview.new()
	add_child(_range_preview)
	var effects := EffectsView.new()
	add_child(effects)
	effects.setup(sim)
	_moving_views = [_grid_view, enemies_view, workers_view, effects]
	_camera_rig = CameraRig.new()
	add_child(_camera_rig)
	_camera_rig.frame_board(grid.width, grid.height, grid.keep)
	_camera_rig.camera.make_current()
	_add_cursor()
	_add_gate_labels()
	_hud = Hud.new()
	_hud.chain_bonus = float(sim.rules.get("combo", {}).get("damage_per_kind", 0.0))
	add_child(_hud)
	_hud.start_wave_pressed.connect(_start_wave)
	var buildable := {}
	for type_id: String in structure_defs:
		if sim.can_build(type_id):
			buildable[type_id] = structure_defs[type_id]
	_hud.set_build_menu(buildable)
	if not sim.can_build(selected_type):
		selected_type = ""
	if show_intro:
		_show_intro(level)
	# A click on the card that is already picked puts the build tool away.
	_hud.structure_selected.connect(func(type_id: String): _select("" if type_id == selected_type else type_id))
	_hud.group_chosen.connect(_select_group)
	_hud.add_minimap(sim, _camera_rig)
	_hud.set_trade(sim)
	_hud.trade_pressed.connect(_trade)
	_hud.structure_action.connect(_on_structure_action)
	_hud.menu_action.connect(_on_menu_action)
	_hud.has_next_level = Session.next_level(Session.level_id) != "" and not Session.endless
	_add_selection_marker()
	_sounds = SoundPlayer.new()
	add_child(_sounds)
	_sounds.setup(sim)
	_sounds.focus = func() -> Vector2: return Vector2(_camera_rig.position.x, _camera_rig.position.z)
	var saved := Progress.open(Session.progress_path)
	_sounds.volume = float(saved.setting("volume", _sounds.volume))
	_sounds.muted = bool(saved.setting("muted", false))
	_hud.add_sound_settings(_sounds.volume, _sounds.muted)
	_hud.sound_changed.connect(_on_sound_changed)
	_hud.add_fullscreen_setting(bool(saved.setting("fullscreen", false)))
	_hud.add_controls_help()
	_hud.fullscreen_changed.connect(func(on: bool):
		Session.set_fullscreen(on)
		Progress.open(Session.progress_path).set_setting("fullscreen", on))
	_hud.flashed.connect(func(is_error: bool): _sounds.play("error" if is_error else "click"))
	# Games played in a window are logged for later study; headless runs are not.
	if DisplayServer.get_name() != "headless" and ReplayLog.enabled:
		_replay = ReplayLog.new()
		_replay.start(sim, level_name)
	_hud.minimap.jump.connect(_camera_rig.look_at_cell)
	_select(selected_type)

	sim.routes_changed.connect(_on_routes_changed)
	sim.wave_ended.connect(_on_wave_ended)
	sim.state_changed.connect(func(): _hud_dirty = true)
	sim.state_changed.connect(_save_result)
	sim.enemy_spawned.connect(func(_enemy): _hud_dirty = true)
	sim.enemy_removed.connect(func(_enemy): _hud_dirty = true)
	_on_routes_changed()


func _process(delta: float) -> void:
	if sim == null:
		return
	var steps := 0
	var started := Time.get_ticks_usec()
	sim.advance_paths(PATH_BUDGET_USEC)
	# Moving parts keep the pace of the game: faster at 4x, still when paused.
	for view in _moving_views:
		view.time_scale = 0.0 if paused or _halted() else speed
	# Shadows are drawn no further than the eye reaches, so up close they are sharp.
	_sun.directional_shadow_max_distance = _camera_rig.distance * 1.7 + 12.0
	if not paused and not _halted():
		_time_bank += delta * speed
		while _time_bank >= SIM_STEP and steps < MAX_STEPS_PER_FRAME:
			sim.step(SIM_STEP)
			_time_bank -= SIM_STEP
			steps += 1
		if steps == MAX_STEPS_PER_FRAME:
			_time_bank = 0.0
	if _replay != null:
		_replay.frame(delta, (Time.get_ticks_usec() - started) / 1000000.0, steps, speed)

	var cell := _mouse_cell()
	_update_cursor(cell)
	if _paint != Paint.NONE and cell != _last_painted:
		_last_painted = cell
		if _paint == Paint.PLACE:
			_try_place(cell)
		else:
			sim.try_sell(cell)
	_hud_clock += delta
	if _hud_clock >= 0.25:
		_hud_clock = 0.0
		_hud_dirty = true
	if _hud_dirty:
		_hud_dirty = false
		if _shown_wave != sim.wave_index:
			_on_routes_changed()
		_hud.set_status(level_name, sim, _routes, speed, paused or _halted())
		_show_details(cell)


## The pointer position is taken from mouse events rather than polled, so the
## game reacts the same to real and to synthetic input.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse_position = event.position
		_mouse_seen = true


## A level that cannot be read says so, never a blank screen.
func _show_load_error(text: String) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var label := Label.new()
	label.text = "This level could not be loaded:\n%s\n\nPress any key to go back to the menu." % text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(label)


func _unhandled_input(event: InputEvent) -> void:
	if sim == null:
		# The level did not load: any key or click goes back to the menu.
		if (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
			get_tree().change_scene_to_file(Session.MENU_SCENE)
		return
	if _halted():
		_paint = Paint.NONE
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
			if _hud.intro_shown():
				_hud.hide_intro()
			elif event.physical_keycode == KEY_ESCAPE:
				_hud.show_pause_menu(false)
			_hud_dirty = true
		return
	if event is InputEventKey and not event.pressed and event.physical_keycode == KEY_X and _paint == Paint.SELL:
		_paint = Paint.NONE
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F11:
			_hud.fullscreen_box.button_pressed = not _hud.fullscreen_box.button_pressed
			return
		if event.physical_keycode in [KEY_X, KEY_DELETE, KEY_BACKSPACE]:
			# Sell the selected structure, or else the one under the pointer.
			# Holding X and moving on sells whatever the pointer crosses.
			if not _frozen():
				var target := _selected if _selected != Grid.INVALID_CELL else _mouse_cell()
				sim.try_sell(target)
				_select_cell(Grid.INVALID_CELL)
				if event.physical_keycode == KEY_X:
					_paint = Paint.SELL
					_last_painted = _mouse_cell()
			_hud_dirty = true
			return
		if event.physical_keycode in [KEY_F, KEY_U, KEY_G] and _frozen():
			return
		match event.physical_keycode:
			KEY_SPACE:
				_start_wave()
			KEY_P:
				paused = not paused
			KEY_ESCAPE:
				# First lets go of the selected structure, then of the build tool.
				# then opens the menu.
				if _hud.intro_shown():
					_hud.hide_intro()
				elif _hud.pause_menu_shown():
					_hud.show_pause_menu(false)
				elif not _let_go():
					_hud.show_pause_menu(true)
			KEY_HOME:
				_camera_rig.look_at_cell(grid.keep)
			KEY_TAB:
				_select_group(_hud.next_group())
			KEY_BRACKETLEFT:
				speed = SPEEDS[maxi(SPEEDS.find(speed) - 1, 0)]
			KEY_BRACKETRIGHT:
				speed = SPEEDS[mini(SPEEDS.find(speed) + 1, SPEEDS.size() - 1)]
			KEY_R:
				get_tree().reload_current_scene()
			KEY_F:
				var cell := _mouse_cell()
				var price := Hud.price_text(sim.repair_cost(cell))
				var error := sim.try_repair(cell)
				_hud.flash(error if error != "" else "Repaired for %s" % price)
			KEY_U:
				var cell := _mouse_cell()
				var upgrade := sim.next_upgrade(cell)
				_hovered = Grid.INVALID_CELL
				if event.shift_pressed:
					# Shift+U: every structure of this type and level.
					var error := sim.upgrade_error(cell)
					var count := sim.upgrade_all_like(cell)
					_hud.flash("Upgraded %d to %s" % [count, upgrade.get("name", "")] if count > 0 else error)
				else:
					var error := sim.try_upgrade(cell)
					_hud.flash(error if error != "" else "Upgraded: %s" % upgrade.get("name", ""))
			KEY_G:
				var count := sim.repair_all()
				_hud.flash("Repaired %d structure%s" % [count, "" if count == 1 else "s"] if count > 0 else "Nothing repaired")
			_:
				var number: int = event.physical_keycode - KEY_1
				var types := _hud.types_in_group(_hud.active_group)
				if number >= 0 and number < types.size():
					_select(types[number])
		_hud_dirty = true
		return
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		# Right click lets go, one thing at a time like Esc. It never sells.
		if event.pressed:
			_let_go()
			_paint = Paint.NONE
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var wanted: int = Paint.PLACE
	if event.pressed:
		var cell := _mouse_cell()
		if wanted == Paint.PLACE and grid.in_bounds(cell) and grid.structure_at(cell) != null and not grid.can_mount(cell, structure_defs.get(selected_type, {})):
			# A click on something already built selects it instead of building.
			_select_cell(cell)
			return
		_select_cell(Grid.INVALID_CELL)
		if wanted == Paint.PLACE and selected_type == "":
			return
		if _frozen():
			return
		_paint = wanted
		_last_painted = Grid.INVALID_CELL
	elif _paint == wanted:
		_paint = Paint.NONE


## Shows a build group. Nothing is picked: a card or a number key does that.
## Asking for the group that is open closes it.
## Esc and right click let go in steps: the selected structure, then the build
## tool, then the open build group. False when there was nothing left to let go.
func _let_go() -> bool:
	if _selected != Grid.INVALID_CELL:
		_select_cell(Grid.INVALID_CELL)
	elif selected_type != "":
		_select("")
	elif _hud.active_group != "":
		_hud.show_group("")
	else:
		return false
	return true


func _select_group(group_name: String) -> void:
	_select("")
	_hud.show_group("" if group_name == _hud.active_group else group_name)


## True, with a notice, when the game is paused and the rules forbid building
## then ("build_while_paused" in data/economy.json). Looking and selecting still work.
## True while the opening panel or the pause menu is up: time stands still and
## the map takes no input until it is closed.
func _halted() -> bool:
	return _hud.pause_menu_shown() or _hud.intro_shown()


func _frozen() -> bool:
	if not paused or sim.rules.get("build_while_paused", true):
		return false
	_hud.flash("Paused: unpause (P) to build", Hud.FLASH_SECONDS, true)
	return true


func _on_sound_changed(volume: float, muted: bool) -> void:
	_sounds.volume = volume
	_sounds.muted = muted
	var saved := Progress.open(Session.progress_path)
	saved.data.settings["volume"] = volume
	saved.set_setting("muted", muted)


func _on_menu_action(action: String) -> void:
	match action:
		"resume":
			_hud.show_pause_menu(false)
		"retry":
			get_tree().reload_current_scene()
		"next":
			Session.level_id = Session.next_level(Session.level_id)
			get_tree().reload_current_scene()
		"menu":
			get_tree().change_scene_to_file(Session.MENU_SCENE)


## Writes the result to the saved progress, once, when the level ends.
func _save_result() -> void:
	if _result_saved or (sim.phase != Simulation.Phase.WON and sim.phase != Simulation.Phase.LOST):
		return
	_result_saved = true
	var progress := Progress.open(Session.progress_path)
	if sim.phase == Simulation.Phase.WON:
		progress.record_win(Session.level_id, sim.stars())
	elif Session.endless:
		# Whoever outlasts the level's own waves has beaten it too.
		if sim.wave_index >= sim.scripted_waves:
			progress.record_win(Session.level_id, sim.stars_for(sim.keep_at_scripted_end))
		progress.record_endless(Session.level_id, sim.wave_index)


## Picks what left click builds; "" puts the build tool away, so clicks only select.
func _select(type_id: String) -> void:
	selected_type = type_id
	if type_id != "":
		# Tool in hand: the structure picked on the map is let go.
		_selected = Grid.INVALID_CELL
	_hovered = Grid.INVALID_CELL
	_hud.set_selected(type_id)
	# The build grid is only of use with something to build.
	_grid_view.show_grid(type_id != "")
	_placement_view.show_for(type_id)


## Tells the player what this level brings for the first time.
func _show_intro(level: Dictionary) -> void:
	var sections: Array = []
	var foes: Array = []
	for type_id: String in level.get("new_enemies", []):
		var def: Dictionary = sim.enemy_defs.get(type_id, {})
		foes.append({"icon": "enemy_%s" % type_id, "name": def.get("name", type_id), "text": def.get("description", "")})
	if not foes.is_empty():
		sections.append({"title": "NEW ENEMIES", "rows": foes})
	var tools: Array = []
	for type_id: String in level.get("new_structures", []):
		var def: Dictionary = structure_defs.get(type_id, {})
		tools.append({"icon": type_id, "name": def.get("name", type_id), "text": def.get("description", "")})
	if not tools.is_empty():
		sections.append({"title": "NEW TO BUILD", "rows": tools})
	if not sections.is_empty():
		_hud.show_intro(level_name, sections)


func _start_wave() -> void:
	_hud.hide_intro()
	if sim.call_wave_early():
		paused = false


## Sums up the wave that just ended: who got through, how many died, what it paid.
func _on_wave_ended(report: Dictionary) -> void:
	var text := "Wave %d beaten: %d killed, +%d gold" % [int(report.wave) + 1, int(report.kills), int(report.gold)]
	if int(report.get("wave_gold", 0)) > 0:
		text += ", +%d for holding" % int(report.wave_gold)
	if int(report.get("combos", 0)) > 0:
		text += "\n%d trap combos, +%d gold" % [int(report.combos), int(report.combo_gold)]
	var leaks: Dictionary = report.leaks
	if leaks.is_empty():
		text += "\nNothing got through"
	else:
		var parts: Array[String] = []
		for type_id in leaks:
			parts.append("%d %s" % [leaks[type_id], sim.enemy_defs.get(type_id, {}).get("name", type_id)])
		text += "\nGot through: %s  (Keep -%d)" % [", ".join(parts), int(report.keep_lost)]
	_hud.flash(text, WAVE_REPORT_SECONDS)


func _trade(resource: String, buying: bool) -> void:
	if _frozen():
		return
	var error := sim.try_trade(resource, buying)
	if error != "":
		_hud.flash(error, Hud.FLASH_SECONDS, true)
	_hud_dirty = true


func _try_place(cell: Vector2i) -> void:
	if not grid.in_bounds(cell):
		return
	var error := sim.try_place(cell, selected_type)
	if error != "":
		_hud.flash(error, Hud.FLASH_SECONDS, true)


func _on_routes_changed() -> void:
	_hovered = Grid.INVALID_CELL
	_routes = sim.routes()
	_shown_wave = sim.wave_index
	var used := sim.gates_in_wave(sim.wave_index)
	for i in _routes.size():
		_routes[i]["active"] = used.has(i)
	_preview.show_routes(_routes)
	var flight_starts: Array[Vector2i] = []
	for i in sim.flight_gates(sim.wave_index):
		flight_starts.append(sim.gates[i][sim.gates[i].size() / 2])
	_preview.show_flights(flight_starts, grid.keep)
	# Gates the coming wave uses stand out: bright label with what they send, and a beacon.
	var over := sim.phase == Simulation.Phase.WON or sim.phase == Simulation.Phase.LOST
	for i in _gate_labels.size():
		var active := used.has(i) and not over
		_gate_labels[i].text = "%s gate\n%s" % [sim.gate_name(i), sim.describe_gate(sim.wave_index, i)] if active else "%s gate" % sim.gate_name(i)
		_gate_labels[i].modulate = GATE_ACTIVE_COLOR if active else GATE_IDLE_COLOR
		_gate_beacons[i].visible = active
	if _hud != null and _hud.minimap != null:
		_hud.minimap.active_gates = used if not over else ([] as Array[int])
	_hud_dirty = true


func _mouse_cell() -> Vector2i:
	var camera: Camera3D = _camera_rig.camera
	if not _mouse_seen:
		return Grid.INVALID_CELL
	var mouse := _mouse_position
	var origin := camera.project_ray_origin(mouse)
	var direction := camera.project_ray_normal(mouse)
	if absf(direction.y) < 0.0001:
		return Grid.INVALID_CELL
	var distance := -origin.y / direction.y
	if distance < 0.0:
		return Grid.INVALID_CELL
	var cell := Grid.world_to_cell(origin + direction * distance)
	# Anywhere on a large building counts as the cell it is stored under.
	return grid.origin(cell) if grid.in_bounds(cell) else cell


func _update_cursor(cell: Vector2i) -> void:
	_cursor.visible = grid.in_bounds(cell)
	if not _cursor.visible:
		_ghost.visible = false
		_range_preview.show_cells([])
		_hovered = Grid.INVALID_CELL
		return
	var ok := sim.place_error(cell, selected_type) == ""
	# The outline covers what is about to be built, or what stands under the pointer.
	var tool_def: Dictionary = structure_defs.get(selected_type, {})
	var under_pointer = grid.structure_at(cell)
	var outlined: Dictionary = tool_def if selected_type != "" else (under_pointer.def if under_pointer != null else {})
	_cursor_material.albedo_color = CURSOR_IDLE if selected_type == "" else (CURSOR_OK if ok else CURSOR_BAD)
	var model := Models.find(selected_type) if selected_type != "" else null
	_ghost.visible = model != null and (grid.structure_at(cell) == null or ok)
	if _ghost.visible:
		_ghost.mesh = model
		_ghost_material.albedo_color = GHOST_OK if ok else GHOST_BAD
		var base := GridView.ROCK_HEIGHT if grid.get_terrain(cell) == Grid.Terrain.ROCK else 0.0
		var under = grid.structure_at(cell)
		if under != null:
			# Mounting: the ghost stands on the wall, as the real thing will.
			var wall := Models.find(under.type)
			base += (wall.get_aabb().end.y - GridView.MOUNT_SINK) if wall != null else float(under.def.get("height", 1.0))
		_ghost.position = Grid.center_of(cell, tool_def) + Vector3(0.0, base, 0.0)
		_ghost.scale = GridView.model_scale(tool_def, model)
	var lift := GridView.ROCK_HEIGHT if grid.get_terrain(cell) == Grid.Terrain.ROCK else 0.0
	_cursor.position = Grid.center_of(cell, outlined) + Vector3(0.0, lift + 0.08, 0.0)
	_cursor.scale = Vector3(Grid.footprint(outlined).x, 1.0, Grid.footprint(outlined).y)
	if cell != _hovered:
		_hovered = cell
		# Reach of the structure under the cursor, or of the one about to be built.
		# A selected structure keeps its reach on show wherever the pointer goes.
		var shown := _selected if _selected != Grid.INVALID_CELL and grid.structure_at(_selected) != null else cell
		var existing = grid.structure_at(shown)
		# About to go on top of the wall under the pointer: show the reach it will have there.
		if selected_type != "" and shown == cell and grid.can_mount(cell, structure_defs.get(selected_type, {})):
			existing = null
		var type_id: String = existing.type if existing != null else selected_type
		var can_show: bool = existing != null or selected_type != "" and grid.place_error(shown, structure_defs.get(type_id, {})) == ""
		var no_cells: Array[Vector2i] = []
		_range_preview.show_cells(sim.covered_cells(shown, type_id) if can_show else no_cells)


func _select_cell(cell: Vector2i) -> void:
	_selected = cell
	_hovered = Grid.INVALID_CELL
	if cell != Grid.INVALID_CELL and selected_type != "":
		# A structure picked on the map: the build tool is put away.
		_select("")
	_hud_dirty = true


## Details of the selected structure with its buttons, or else of the one under the pointer.
func _show_details(hovered: Vector2i) -> void:
	if _selected != Grid.INVALID_CELL and grid.structure_at(_selected) == null:
		_selected = Grid.INVALID_CELL
	_selection_marker.visible = _selected != Grid.INVALID_CELL
	if _selected == Grid.INVALID_CELL:
		_hud.set_info(_structure_info(hovered))
		_hud.set_actions([])
		return
	var lift := GridView.ROCK_HEIGHT if grid.get_terrain(_selected) == Grid.Terrain.ROCK else 0.0
	var selected_def: Dictionary = grid.structure_at(_selected).def
	_selection_marker.position = Grid.center_of(_selected, selected_def) + Vector3(0.0, lift + 0.1, 0.0)
	_selection_marker.scale = Vector3(Grid.footprint(selected_def).x, 1.0, Grid.footprint(selected_def).y)
	_hud.set_info(_structure_info(_selected))
	var upgrade := sim.next_upgrade(_selected)
	var upgrade_error := sim.upgrade_error(_selected)
	var repair := sim.repair_cost(_selected)
	var repair_error := "Not damaged" if repair.is_empty() else ("Under attack: cannot repair now" if sim.under_attack(_selected) else ("Not enough %s" % sim.missing_resource(repair) if sim.missing_resource(repair) != "" else ""))
	var sale := Hud.price_text(sim.sell_value(_selected))
	var alike := sim.count_like(_selected)
	var actions: Array = []
	if alike > 1 and not upgrade.is_empty():
		actions.append({"id": "upgrade_all", "icon": "upgrade", "text": "All %d alike" % alike,
				"tip": upgrade_error if upgrade_error != "" else "Upgrade every %s of this level that can be paid for (Shift+U)" % str(grid.structure_at(_selected).def.get("name", "")).to_lower(),
				"enabled": upgrade_error == ""})
	_hud.set_actions(actions + [
		{"id": "upgrade", "text": "Max level" if upgrade.is_empty() else "%s  %s" % [upgrade.get("name", "Upgrade"), Hud.price_text(upgrade.get("cost", {}))],
			"tip": upgrade_error if upgrade_error != "" else "Upgrade (U)", "enabled": upgrade_error == ""},
		{"id": "repair", "text": "Repair" if repair.is_empty() else "Repair  %s" % Hud.price_text(repair),
			"tip": repair_error if repair_error != "" else "Repair (F)", "enabled": repair_error == ""},
		{"id": "sell", "text": "Sell  +%s" % sale if sale != "" else "Remove", "tip": "Sell (X)", "enabled": true},
	])


func _on_structure_action(action: String) -> void:
	if _selected == Grid.INVALID_CELL or _frozen():
		return
	match action:
		"upgrade_all":
			var name_of: String = sim.next_upgrade(_selected).get("name", "")
			var count := sim.upgrade_all_like(_selected)
			_hud.flash("Upgraded %d to %s" % [count, name_of] if count > 0 else "Nothing upgraded", Hud.FLASH_SECONDS, count == 0)
		"upgrade":
			var upgrade := sim.next_upgrade(_selected)
			var error := sim.try_upgrade(_selected)
			_hud.flash(error if error != "" else "Upgraded: %s" % upgrade.get("name", ""))
		"repair":
			var error := sim.try_repair(_selected)
			_hud.flash(error if error != "" else "Repaired")
		"sell":
			sim.try_sell(_selected)
			_selected = Grid.INVALID_CELL
	_hovered = Grid.INVALID_CELL
	_hud_dirty = true


## A bright frame on the ground around the selected structure.
func _add_selection_marker() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = SELECTION_COLOR
	material.no_depth_test = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	var outer := 0.56
	var inner := 0.47
	for turn in 4:
		var basis := Basis(Vector3.UP, turn * PI / 2.0)
		for corner in [Vector3(-outer, 0, -outer), Vector3(outer, 0, -outer), Vector3(inner, 0, -inner), Vector3(-outer, 0, -outer), Vector3(inner, 0, -inner), Vector3(-inner, 0, -inner)]:
			mesh.surface_add_vertex(basis * corner)
	mesh.surface_end()
	_selection_marker = MeshInstance3D.new()
	_selection_marker.mesh = mesh
	_selection_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_selection_marker.visible = false
	add_child(_selection_marker)


## A few lines about the structure under the cursor: health, level, next upgrade, sale value.
func _structure_info(cell: Vector2i) -> String:
	var structure = grid.structure_at(cell) if grid.in_bounds(cell) else null
	if structure == null:
		return ""
	var level := int(structure.get("level", 0))
	var lines: Array[String] = ["%s%s   %d / %d health" % [structure.def.get("name", structure.type), "  (level %d)" % (level + 1) if level > 0 else "", int(ceil(structure.hp)), int(structure.max_hp)]]
	var upgrade := sim.next_upgrade(cell)
	if not upgrade.is_empty():
		lines.append("U: upgrade to %s for %s   (Shift+U: all like it)" % [upgrade.get("name", ""), Hud.price_text(upgrade.get("cost", {}))])
	elif level > 0:
		lines.append("Fully upgraded")
	if structure.has("base"):
		lines.append("On a %s: more range, out of reach of brutes" % str(structure.base.def.get("name", "wall")).to_lower())
	if structure.def.has("gather"):
		lines.append(WORK_STATUS.get(sim.workforce.status(cell), "Working") + (", workers are hungry (half speed)" if sim.hungry else ""))
	if structure.def.has("crew"):
		lines.append(CREW_STATUS.get(sim.workforce.status(cell), "Manned"))
	if structure.has("dealt"):
		lines.append("%d kills, %d damage dealt" % [int(structure.get("kills", 0)), int(structure.dealt)])
	if structure.hp < structure.max_hp:
		lines.append("F: repair for %s" % Hud.price_text(sim.repair_cost(cell)))
	lines.append("X: sell for %s" % Hud.price_text(sim.sell_value(cell)))
	return "\n".join(lines)


func _add_gate_labels() -> void:
	for i in sim.gates.size():
		var gate: Array = sim.gates[i]
		var label := Label3D.new()
		label.text = "%s gate" % sim.gate_name(i)
		# Same size on screen at every zoom, so it never covers the view up close.
		label.fixed_size = true
		label.font_size = 30
		label.pixel_size = 0.0011
		label.outline_size = 10
		label.modulate = GATE_IDLE_COLOR
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Grid.cell_to_world(gate[gate.size() / 2]) + Vector3(0.0, 3.0, 0.0)
		add_child(label)
		_gate_labels.append(label)
		var post := Models.find("gate_post")
		if post != null:
			for cell: Vector2i in [gate[0], gate[gate.size() - 1]]:
				var pillar := MeshInstance3D.new()
				pillar.mesh = post
				pillar.position = Grid.cell_to_world(cell)
				add_child(pillar)
				_add_fire_light(pillar, Vector3(0.0, 2.9, 0.0), 4.5)
		# Pillar of light over a gate that opens this wave.
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = GATE_BEACON_COLOR
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.2
		mesh.bottom_radius = 2.4
		mesh.height = GATE_BEACON_HEIGHT
		mesh.material = material
		var beacon := MeshInstance3D.new()
		beacon.mesh = mesh
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beacon.position = Grid.cell_to_world(gate[gate.size() / 2]) + Vector3(0.0, GATE_BEACON_HEIGHT * 0.5, 0.0)
		beacon.visible = false
		add_child(beacon)
		_gate_beacons.append(beacon)


func _fit_resolution() -> void:
	var window := get_window()
	var share := minf(1.0, MOST_LINES / maxf(window.size.y, 1.0))
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if share < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	window.scaling_3d_scale = share
	window.mesh_lod_threshold = 2.0


## Warm light around a fire. Without shadows: cheap enough for a handful per map.
func _add_fire_light(holder: Node3D, at: Vector3, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color("ff9a45")
	light.light_energy = 0.9
	light.omni_range = reach
	light.position = at
	holder.add_child(light)


func _add_cursor() -> void:
	_cursor_material = StandardMaterial3D.new()
	_cursor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_material.albedo_color = CURSOR_OK
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 0.06, 1.0)
	mesh.material = _cursor_material
	_cursor = MeshInstance3D.new()
	_cursor.mesh = mesh
	_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor.visible = false
	add_child(_cursor)
	# The structure about to be built, see-through, standing on the cursor tile.
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost = MeshInstance3D.new()
	_ghost.material_override = _ghost_material
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)


func _add_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("15171c")
	# Late afternoon: cool, slightly violet fill light against a low golden sun, so lit and shaded sides part ways.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b0b4cc")
	environment.ambient_light_energy = 0.5
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 2.8
	# Fire, lit windows and eyes shine a little beyond their edges.
	environment.glow_enabled = true
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.05
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# Contact shadows where things meet the ground and each other.
	environment.ssao_enabled = true
	environment.ssao_radius = 1.2
	environment.ssao_intensity = 2.2
	environment.ssao_power = 1.6
	# Richer colour. (Distance haze was tried: seen from this high up it only washes the board out.)
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.04
	environment.adjustment_contrast = 1.06
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, -38.0, 0.0)
	sun.light_color = Color("ffe2b8")
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.light_angular_distance = 0.6
	# Two shadow splits instead of four: every split draws the whole scene again.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	_sun = sun
