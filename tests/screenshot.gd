extends SceneTree
## Dev tool: opens the game, builds a barricade line, optionally runs a wave,
## saves a screenshot, quits.
## godot --path . --script tests/screenshot.gd -- /absolute/output.png [sealed] [traps] [overview] [wave <number>]

var _frames := 0
var _main: Node


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	var args := OS.get_cmdline_user_args()
	if _frames == 5:
		_main.sim.stock = {"gold": 5000, "wood": 5000, "stone": 5000}
		# Funnel the east and west entrances of the plain down to one cell each.
		var last_road_row := 37 if args.has("sealed") else 36
		for y in range(33, last_road_row + 1):
			_main.sim.try_place(Vector2i(74, y), "barricade")
		for y in range(26, 30):
			_main.sim.try_place(Vector2i(36, y), "barricade")
		if args.has("traps"):
			for cell in [Vector2i(74, 37), Vector2i(73, 37), Vector2i(36, 30), Vector2i(37, 30)]:
				_main.sim.try_place(cell, "spike_trap")
			for cell in [Vector2i(75, 37), Vector2i(35, 30), Vector2i(34, 30)]:
				_main.sim.try_place(cell, "tar_pit")
			_main.sim.try_place(Vector2i(73, 38), "arrow_slits")
			_main.sim.try_place(Vector2i(37, 31), "arrow_slits")
			_main.sim.try_place(Vector2i(70, 35), "archer_post")
			_main._select("archer_post")
		if args.has("overview"):
			_main._camera_rig.distance = 95.0
			_main._camera_rig._apply()
		if args.has("wave"):
			_main.speed = 4.0
			_main.sim.wave_index = int(args[args.find("wave") + 1]) - 1 if args.size() > args.find("wave") + 1 else 0
			_main._start_wave()
	if _frames == (360 if args.has("wave") else 30):
		var path: String = args[0] if args.size() > 0 else "user://screenshot.png"
		root.get_texture().get_image().save_png(path)
		print("saved ", path)
		return true
	return false
