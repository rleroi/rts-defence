extends SceneTree
## Dev tool: opens the game, builds a barricade line, optionally runs a wave,
## saves a screenshot, quits.
## godot --path . --script tests/screenshot.gd -- /absolute/output.png [sealed] [traps] [economy] [models] [vacant] [overview] [wave <number>]

var _frames := 0
var _main: Node


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	var args := OS.get_cmdline_user_args()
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
			_main._camera_rig.look_at_cell(_main.sim.grid.keep + Vector2i(0, 4))
			_main._camera_rig.distance = 13.0
			_main._camera_rig._apply()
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
	if _frames == (360 if args.has("wave") or args.has("economy") else 30):
		var path: String = args[0] if args.size() > 0 else "user://screenshot.png"
		root.get_texture().get_image().save_png(path)
		print("saved ", path)
		return true
	return false
