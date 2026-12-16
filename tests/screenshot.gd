extends SceneTree
## Dev tool: opens the game, builds a few barricades, saves a screenshot, quits.
## godot --path . --script tests/screenshot.gd -- /absolute/output.png [sealed]

var _frames := 0
var _main: Node


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	var args := OS.get_cmdline_user_args()
	if _frames == 5:
		var def: Dictionary = _main.structure_defs["barricade"]
		var last_row := 14 if args.has("sealed") else 13
		for y in range(1, last_row + 1):
			_main.grid.place(Vector2i(12, y), "barricade", def)
	if _frames == 30:
		var path: String = args[0] if args.size() > 0 else "user://screenshot.png"
		root.get_texture().get_image().save_png(path)
		print("saved ", path)
		return true
	return false
