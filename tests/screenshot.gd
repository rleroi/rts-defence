extends SceneTree
## Dev tool: opens the game, builds a barricade line, optionally runs a wave,
## saves a screenshot, quits.
## godot --path . --script tests/screenshot.gd -- /absolute/output.png [sealed] [traps] [economy] [models] [sites] [vacant] [enemies] [overview] [wave <number>]
## or: -- /absolute/output.png played <x> <y> <distance> [wave <number>] [skip <seconds into it>] [frames <n>]
##     the Four Passes as the owner built it up in a game that was won (tests/layouts), looking at a cell
## or: -- /absolute/output.png menu            the start screen
## or: -- /absolute/output.png level <number>  that level as it starts

var _frames := 0
var _main: Node
var _menu := false


func _initialize() -> void:
	load("res://scripts/replay_log.gd").enabled = false
	var session = load("res://scripts/session.gd")
	session.progress_path = "user://screenshot_progress.json"
	var args := OS.get_cmdline_user_args()
	_menu = args.has("menu")
	if args.has("level"):
		session.level_id = session.resolve(args[args.find("level") + 1])
	_main = load("res://scenes/menu.tscn" if _menu else "res://scenes/main.tscn").instantiate()
	if not _menu and not OS.get_cmdline_user_args().has("intro"):
		_main.show_intro = false
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	var args := OS.get_cmdline_user_args()
	if _menu or args.has("level"):
		# The menu, or another level untouched: nothing staged.
		if _frames == 30:
			root.get_texture().get_image().save_png(args[0])
			print("saved ", args[0])
			return true
		return false
	if args.has("played"):
		return _show_played(args)
	if _frames == 5:
		_main.sim.stock = {"gold": 5000, "wood": 5000, "stone": 5000, "iron": 5000, "food": 5000}
		# Funnel the east and west entrances of the plain down to one cell each.
		var last_road_row := 50 if args.has("sealed") else 49
		for y in range(46, last_road_row + 1):
			_main.sim.try_place(Vector2i(100, y), "barricade")
		for y in range(38, 42):
			_main.sim.try_place(Vector2i(50, y), "barricade")
		if args.has("traps"):
			for cell in [Vector2i(100, 50), Vector2i(99, 50), Vector2i(50, 42), Vector2i(51, 42)]:
				_main.sim.try_place(cell, "spike_trap")
			for cell in [Vector2i(101, 50), Vector2i(49, 42)]:
				_main.sim.try_place(cell, "tar_pit")
			_main.sim.try_place(Vector2i(99, 51), "arrow_slits")
			_main.sim.try_place(Vector2i(51, 43), "arrow_slits")
			_main.sim.try_place(Vector2i(95, 48), "archer_post")
		if args.has("battle"):
			# A kill lane on the south road: walls with towers on top, traps between them, a wave walking in.
			var sim = _main.sim
			for y in range(51, 60):
				for x in [73, 77]:
					sim.try_place(Vector2i(x, y), "stone_wall")
			for x in range(67, 73):
				sim.try_place(Vector2i(x, 59), "barricade")
				sim.try_place(Vector2i(150 - x, 59), "barricade")
			for cell in [Vector2i(73, 53), Vector2i(77, 53), Vector2i(73, 57), Vector2i(77, 57)]:
				sim.try_place(cell, "ballista")
			for cell in [Vector2i(73, 51), Vector2i(77, 51), Vector2i(73, 55), Vector2i(77, 55), Vector2i(73, 59), Vector2i(77, 59)]:
				sim.try_place(cell, "archer_post")
			for x in range(74, 77):
				sim.try_place(Vector2i(x, 59), "tar_pit")
				sim.try_place(Vector2i(x, 58), "fire_vent")
				sim.try_place(Vector2i(x, 57), "spike_trap")
				sim.try_place(Vector2i(x, 52), "snare")
			sim.try_place(Vector2i(74, 54), "blade_wheel")
			sim.try_place(Vector2i(76, 54), "spike_trap")
			sim.try_place(Vector2i(76, 55), "spike_trap")
			sim.try_place(Vector2i(71, 53), "mortar")
			sim.try_place(Vector2i(79, 53), "mortar")
			for cell in [Vector2i(73, 53), Vector2i(77, 53), Vector2i(73, 55), Vector2i(77, 55), Vector2i(74, 54), Vector2i(71, 53)]:
				sim.try_upgrade(cell)
				sim.try_upgrade(cell)
			sim.stock = {"gold": 35, "wood": 215, "stone": 120, "iron": 46, "food": 180}
			_main._camera_rig.look_at_cell(Vector2i(75, 56))
			_main._camera_rig.distance = 17.0
			_main._camera_rig._apply()
		if args.has("economy"):
			_main.sim.try_place(Vector2i(63, 38), "woodcutter")
			_main.sim.try_place(Vector2i(80, 44), "market")
			_main.sim.try_place(Vector2i(81, 44), "house")
			_main.sim.try_place(Vector2i(95, 47), "fire_vent")
			_main.sim.try_upgrade(Vector2i(95, 48))
			_main.sim.try_upgrade(Vector2i(95, 48))
			_main.sim.try_place(Vector2i(88, 59), "woodcutter")
			_main.sim.try_place(Vector2i(95, 34), "quarry")
			_main.speed = 4.0
			_main._select("woodcutter")
		if args.has("models"):
			# One of every structure in rows below the Keep (those that need rock or a resource site are skipped), seen from close by.
			var types: Array = _main.sim.structure_defs.keys()
			for i in types.size():
				var cell: Vector2i = _main.sim.grid.keep + Vector2i(-4 + (i % 5) * 2, 2 + (i / 5) * 2)
				_main.sim.grid.place(cell, types[i], _main.sim.structure_defs[types[i]])
			# A wall with an archer post on top, a bare wall beside it, the tower selected.
			var mounted: Vector2i = _main.sim.grid.keep + Vector2i(-3, 8)
			for dx in 3:
				_main.sim.try_place(mounted + Vector2i(dx, 0), "stone_wall")
			_main.sim.try_place(mounted, "archer_post")
			_main.sim.try_place(mounted + Vector2i(2, 0), "ballista")
			# Barricades: one alone, a row, a corner and a T, to see how they join.
			var fence: Vector2i = _main.sim.grid.keep + Vector2i(-8, 5)
			for offset in [Vector2i(-2, -1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2), Vector2i(1, 1), Vector2i(1, -1)]:
				_main.sim.try_place(fence + offset, "barricade")
			_main._select_cell(mounted)
			_main._camera_rig.look_at_cell(_main.sim.grid.keep + Vector2i(0, 4))
			_main._camera_rig.distance = 13.0
			_main._camera_rig._apply()
		if args.has("sites"):
			# Stone sites close by with the quarry in hand (valid places lit), one quarry built; an iron site moved in beside them.
			_main.sim.try_place(Vector2i(112, 72), "quarry")
			for dy in 2:
				for dx in 2:
					_main.sim.grid.set_terrain(Vector2i(114 + dx, 68 + dy), 9)
			_main.sim.try_place(Vector2i(114, 68), "iron_mine")
			_main.sim.try_place(Vector2i(109, 74), "farm")
			_main.sim.try_place(Vector2i(115, 73), "market")
			_main.sim.try_place(Vector2i(112, 75), "house")
			_main._select("quarry")
			_main._camera_rig.look_at_cell(Vector2i(112, 73))
			_main._camera_rig.distance = 11.0
			_main._camera_rig._apply()
		if args.has("cards"):
			# The trap cards open, one picked: the build menu as the player sees it.
			_main._select_group("Traps")
			_main._select("tar_pit")
		if args.has("result"):
			# The end of a level: banner, buttons and the damage chart.
			_main.sim.tally = {"ballista": {"built": 5, "dealt": 36098.0, "kills": 210}, "mortar": {"built": 3, "dealt": 9945.0, "kills": 160},
					"archer_post": {"built": 15, "dealt": 8694.0, "kills": 240}, "spike_trap": {"built": 6, "dealt": 6167.0, "kills": 130},
					"fire_vent": {"built": 2, "dealt": 4167.0, "kills": 90}, "blade_wheel": {"built": 2, "dealt": 3055.0, "kills": 70},
					"boulder": {"built": 1, "dealt": 924.0, "kills": 12}, "push_plate": {"built": 2, "dealt": 185.0, "kills": 3},
					"trapdoor": {"built": 1, "dealt": 122.0, "kills": 14}, "swing_log": {"built": 1, "dealt": 49.0, "kills": 0}, "arrow_slits": {"built": 1, "dealt": 37.0, "kills": 1}}
			_main.sim.keep_health = 0
			_main.sim.phase = 2 if args.has("won") else 3
			_main.sim.state_changed.emit()
		if args.has("paused"):
			# The pause menu, with the list of controls at its foot.
			_main._hud.show_pause_menu(true)
		if args.has("vacant"):
			# More farms than beds, so the last ones show a vacancy sign.
			for x in range(74, 86):
				_main.sim.try_place(Vector2i(x, 52), "farm")
		if args.has("overview"):
			_main._camera_rig.distance = 125.0
			_main._camera_rig._apply()
		if args.has("wave"):
			_main.speed = 4.0
			_main.sim.wave_index = int(args[args.find("wave") + 1]) - 1 if args.size() > args.find("wave") + 1 else 0
			_main._start_wave()
	if args.has("battle") and args.has("frames") and _frames == int(args[args.find("frames") + 1]) - 50:
		# A crowd put straight into the lane and its approach, so the picture has the fight in it.
		var kinds := ["grunt", "grunt", "grunt", "runner", "shieldbearer", "grunt", "brute", "scuttler", "scuttler", "sapper"]
		for i in 70:
			var along := float(i) / 70.0
			var at := Vector2(74.3 + fmod(i * 0.618, 1.0) * 2.4, 54.5 + along * 12.0)
			if at.y > 60.0:
				at.x += (at.y - 60.0) * 0.35
			_main.sim._add_enemy(kinds[i % kinds.size()], 3, at)
		_main.speed = 1.0
	if args.has("enemies") and _frames == 330 and not _main.sim.enemies.is_empty():
		# Close-up of the crowd, with one enemy each burning, stunned and tarred.
		var crowd: Array = _main.sim.enemies
		var middle = crowd[crowd.size() * 3 / 8]
		_main.speed = 1.0
		_main._camera_rig.look_at_cell(middle.occupied_cell())
		_main._camera_rig.distance = 12.0
		_main._camera_rig._apply()
		for i in crowd.size():
			# In thirds along the crowd, so each state shows as a group.
			match (i * 4) / crowd.size():
				1: crowd[i].burn_time = 5.0
				2: crowd[i].stun_time = 5.0
				3: crowd[i].tar_time = 5.0
	if _frames == (int(args[args.find("frames") + 1]) if args.has("frames") else 360 if args.has("wave") or args.has("economy") else 30):
		var path: String = args[0] if args.size() > 0 else "user://screenshot.png"
		root.get_texture().get_image().save_png(path)
		print("saved ", path)
		return true
	return false


## A real game's board instead of a staged one: every wall, trap, tower and work
## building where the owner had put it, workers and crews at their posts.
func _show_played(args: PackedStringArray) -> bool:
	var sim = _main.sim
	var at := args.find("played")
	if _frames == 5:
		var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/layouts/played_four_passes.json"))
		for entry: Array in layout.structures:
			var cell := Vector2i(int(entry[1]), int(entry[2]))
			sim.stock = {"gold": 90000, "wood": 90000, "stone": 90000, "iron": 90000, "food": 90000}
			# Built on ground cleared of trees during that game.
			for covered: Vector2i in sim.grid.cells_of(cell, sim.structure_defs[entry[0]]):
				if sim.grid.get_terrain(covered) == sim.grid.Terrain.TREE:
					sim.grid.fell_tree(covered)
			var error: String = sim.try_place(cell, entry[0])
			if error != "":
				print("not placed: ", entry, " ", error)
			for i in int(entry[3]):
				sim.try_upgrade(cell)
		for i in 60 * 60:
			sim.workforce.step(1.0 / 60.0)
		if args.has("wave"):
			sim.wave_index = int(args[args.find("wave") + 1]) - 1
		if args.has("skip"):
			_main._start_wave()
			# Straight to the moment the crowd is inside the maze.
			var skip := int(args[args.find("skip") + 1]) if args.has("skip") else 0
			sim.async_paths = false
			for i in 60 * skip:
				sim.step(1.0 / 60.0)
			sim.async_paths = true
		# Too little for any upgrade, so the picture is not full of upgrade arrows.
		sim.stock = {"gold": 19, "wood": 236, "stone": 121, "iron": 38, "food": 264}
	if _frames == 6:
		_main._camera_rig.look_at_cell(Vector2i(int(args[at + 1]), int(args[at + 2])))
		_main._camera_rig.distance = float(args[at + 3])
		_main._camera_rig._apply()
	if _frames == (int(args[args.find("frames") + 1]) if args.has("frames") else 90):
		root.get_texture().get_image().save_png(args[0])
		print("saved ", args[0], "  workers %d of %d, waiting %s" % [sim.workforce.workers.size(), sim.housing(), str(sim.workforce.vacant)])
		return true
	return false
