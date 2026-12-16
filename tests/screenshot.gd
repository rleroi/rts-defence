extends SceneTree
## Dev tool: opens the game, builds a barricade line, optionally runs a wave,
## saves a screenshot, quits.
## godot --path . --script tests/screenshot.gd -- /absolute/output.png [sealed] [traps] [wave]

var _frames := 0
var _main: Node


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	var args := OS.get_cmdline_user_args()
	if _frames == 5:
		_main.sim.gold = 1000
		var last_row := 14 if args.has("sealed") else 13
		for y in range(1, last_row + 1):
			_main.sim.try_place(Vector2i(12, y), "barricade")
		if args.has("traps"):
			for cell in [Vector2i(11, 13), Vector2i(11, 14), Vector2i(10, 14)]:
				_main.sim.try_place(cell, "spike_trap")
			for cell in [Vector2i(11, 10), Vector2i(11, 11)]:
				_main.sim.try_place(cell, "tar_pit")
			_main.sim.try_place(Vector2i(11, 7), "arrow_slits")
			_main.sim.try_place(Vector2i(14, 13), "archer_post")
			_main._select("archer_post")
		if args.has("wave"):
			_main.speed = 4.0
			_main._start_wave()
	if _frames == (300 if args.has("wave") else 30):
		var path: String = args[0] if args.size() > 0 else "user://screenshot.png"
		root.get_texture().get_image().save_png(path)
		print("saved ", path)
		return true
	return false
