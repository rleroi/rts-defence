extends "res://tests/test_base.gd"

const GateRoute = preload("res://scripts/core/gate_route.gd")

const MAP := [
	"#######",
	"#S.~^K#",
	"#.ws..#",
	"#######",
]


func test_rejected_cells() -> void:
	var grid = make_grid(MAP)
	check_eq(make_grid(["#S.TK#"]).place_error(Vector2i(3, 0), BARRICADE), "Trees in the way", "no building on trees")
	for cell in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(-1, 0), Vector2i(7, 1)]:
		check(grid.place_error(cell, BARRICADE) != "", "placement must be rejected at %s" % str(cell))
		check(not grid.place(cell, "barricade", BARRICADE), "place must fail at %s" % str(cell))
	check_eq(grid.structures.size(), 0, "nothing was built")
	done()


func test_place_and_remove() -> void:
	var grid = make_grid(MAP)
	var cell := Vector2i(2, 1)
	check_eq(grid.place_error(cell, BARRICADE), "", "floor is buildable")
	check(grid.place(cell, "barricade", BARRICADE), "place succeeds")
	check(grid.blocker_at(cell) != null, "barricade blocks the path")
	check_eq(grid.structure_at(cell).hp, 100.0, "starts at full health")
	check(grid.place_error(cell, BARRICADE) != "", "occupied cell is rejected")
	var removed = grid.remove(cell)
	check(removed != null and removed.type == "barricade", "remove returns the structure")
	check(grid.structure_at(cell) == null, "cell is empty again")
	check(grid.remove(cell) == null, "removing an empty cell returns null")
	done()


func test_changed_signal() -> void:
	var grid = make_grid(MAP)
	var count := [0]
	grid.changed.connect(func(): count[0] += 1)
	grid.place(Vector2i(2, 1), "barricade", BARRICADE)
	grid.remove(Vector2i(2, 1))
	check_eq(count[0], 2, "changed fires on place and remove")
	done()


func test_map_errors() -> void:
	check(LevelLoader.parse_map(["###", "#S"]).error != "", "ragged rows are rejected")
	check(LevelLoader.parse_map(["#S.#"]).error != "", "missing Keep is rejected")
	check(LevelLoader.parse_map(["#.K#"]).error != "", "missing spawn is rejected")
	check(LevelLoader.parse_map(["#SxK#"]).error != "", "unknown symbol is rejected")
	done()


func test_first_level_loads() -> void:
	var level := LevelLoader.load_level("res://data/levels/four_passes.txt")
	check_eq(level.error, "", "level 1 loads")
	if level.error != "":
		return
	check_eq(level.gold, 550, "starting gold")
	check_eq(level.wood, 120, "starting wood")
	check_eq(level.prep_seconds, 120.0, "countdown before each wave")
	check_eq(level.grid.gates().size(), 4, "four spawn gates")
	check_eq(level.grid.keep, Vector2i(level.grid.width / 2, level.grid.height / 2), "stronghold sits mid-map")
	check(level.wave_lines.size() > 0, "has waves")
	var flow := FlowField.new(level.grid)
	var route := flow.route(level.grid.spawns[0])
	check(route.reachable and not route.sealed, "empty level has an open route")
	# The east gate faces a lake in the middle of its road: the crowd goes both ways around.
	var east: Dictionary = flow.route(Vector2i(148, 48))
	check(east.reachable, "east gate reaches the stronghold")
	var shared := GateRoute.new(level.grid, flow, Vector2i(148, 48))
	var north := false
	var south := false
	for start: Vector2i in level.grid.gates()[2]:
		var cell := start
		var steps := 0
		while cell != level.grid.keep and steps < 500:
			var next := shared.next(cell)
			if next == Grid.INVALID_CELL:
				break
			cell = next
			steps += 1
			if cell.x == 114 and cell.y < 45:
				north = true
			if cell.x == 114 and cell.y > 51:
				south = true
		check_eq(cell, level.grid.keep, "walk from gate cell %s ends at the stronghold" % str(start))
	check(north != south, "every enemy from the east gate passes the lake on the same side")
	done()


func test_large_footprint() -> void:
	var grid = make_grid([
		"########",
		"#S....K#",
		"#..ss..#",
		"#..ss..#",
		"########",
	])
	var big := {"footprint": [2, 2], "blocks_path": true, "health": 80.0}
	var quarry := {"footprint": [2, 2], "placement": "stone", "blocks_path": true, "health": 80.0}
	check_eq(grid.place_error(Vector2i(3, 2), quarry), "", "quarry fits on a site of four cells")
	check(grid.place_error(Vector2i(2, 2), quarry) != "", "not half on the site")
	check(grid.place_error(Vector2i(5, 2), big) == "", "four open cells take a large building")
	check(grid.place_error(Vector2i(5, 1), big) != "", "not over the Keep")
	check(grid.place(Vector2i(1, 2), "big", big), "placed")
	check_eq(grid.structures.size(), 1, "stored once")
	for cell in [Vector2i(1, 2), Vector2i(2, 2), Vector2i(1, 3), Vector2i(2, 3)]:
		check(grid.blocker_at(cell) != null, "blocks at %s" % str(cell))
		check_eq(grid.origin(cell), Vector2i(1, 2), "every cell leads to the top-left one")
		check(grid.place_error(cell, BARRICADE) != "", "nothing fits on %s" % str(cell))
	check(grid.place_error(Vector2i(2, 1), big) != "", "large buildings may not overlap")
	check(not grid.damage(Vector2i(2, 3), 30.0), "hit on a far corner hurts the building")
	check_eq(grid.structure_at(Vector2i(1, 2)).hp, 50.0, "one pool of health")
	check(grid.damage(Vector2i(2, 2), 60.0), "and destroys it")
	for cell in [Vector2i(1, 2), Vector2i(2, 2), Vector2i(1, 3), Vector2i(2, 3)]:
		check(grid.structure_at(cell) == null and grid.is_open(cell), "%s is free again" % str(cell))
	done()
