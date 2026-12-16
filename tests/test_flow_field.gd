extends "res://tests/test_base.gd"

const SMALL_ROOM := [
	"#####",
	"#S.K#",
	"#...#",
	"#####",
]


func test_straight_corridor() -> void:
	var grid = make_grid(["#######", "#S...K#", "#######"])
	var route := FlowField.new(grid).route(grid.spawns[0])
	check(route.reachable, "corridor is reachable")
	check(not route.sealed, "corridor is open")
	check_eq(route.cells.size() - 1, 4, "corridor length")
	check_eq(route.cells[-1], grid.keep, "route ends at the Keep")
	done()


func test_barricade_forces_detour_without_breach() -> void:
	var grid = make_grid(SMALL_ROOM)
	var flow := FlowField.new(grid)
	check_eq(flow.route(grid.spawns[0]).cells.size() - 1, 2, "direct length")
	grid.place(Vector2i(2, 1), "barricade", BARRICADE)
	flow.recompute()
	var route := flow.route(grid.spawns[0])
	check(not route.sealed, "detour keeps the route open")
	check_eq(route.cells.size() - 1, 4, "detour length")
	check(not route.cells.has(Vector2i(2, 1)), "open route avoids the barricade")
	check_eq(route.breaches.size(), 0, "open route breaks nothing")
	done()


func test_sealed_route_breaches_cheapest_spot() -> void:
	var grid = make_grid(SMALL_ROOM)
	grid.place(Vector2i(2, 1), "barricade", BARRICADE)
	grid.place(Vector2i(2, 2), "barricade", BARRICADE)
	var flow := FlowField.new(grid)
	var route := flow.route(grid.spawns[0])
	check(route.reachable, "sealed route still reaches the Keep by breaching")
	check(route.sealed, "route is sealed")
	check_eq(route.breaches, [Vector2i(2, 1)] as Array[Vector2i], "equal barricades: shortest way is breached")

	grid.structure_at(Vector2i(2, 2)).hp = 10.0
	flow.recompute()
	route = flow.route(grid.spawns[0])
	check_eq(route.breaches, [Vector2i(2, 2)] as Array[Vector2i], "weakened barricade is breached instead")
	done()


func test_terrain_is_never_breached() -> void:
	for rows in [["#####", "#S#K#", "#####"], ["#####", "#S~K#", "#####"], ["#####", "#S^K#", "#####"]]:
		var grid = make_grid(rows)
		var route := FlowField.new(grid).route(grid.spawns[0])
		check(not route.reachable, "terrain wall cannot be passed: %s" % rows[1])
		check_eq(route.cells.size(), 0, "no route cells through terrain")
	done()


func test_next_cell_walks_downhill() -> void:
	var grid = make_grid(["#######", "#S...K#", "#######"])
	var flow := FlowField.new(grid)
	check_eq(flow.next_cell(Vector2i(1, 1), false), Vector2i(2, 1), "step toward the Keep")
	check_eq(flow.next_cell(grid.keep, false), grid.keep, "Keep is the end")
	done()


func test_recompute_in_slices_gives_the_same_field() -> void:
	var rows: Array = []
	rows.append("#".repeat(60))
	for y in 40:
		rows.append("#" + ".".repeat(58) + "#")
	rows.append("#".repeat(60))
	rows[20] = "#" + ".".repeat(28) + "K" + ".".repeat(29) + "#"
	rows[1] = "#S" + ".".repeat(57) + "#"
	var grid := make_grid(rows)
	for x in range(5, 50):
		grid.place(Vector2i(x, 12), "barricade", BARRICADE)
	var whole := FlowField.new(grid)
	var sliced := FlowField.new(grid, 0.2, false)
	sliced.begin_recompute()
	var rounds := 0
	# A deadline already in the past: each call does one clock check's worth of work.
	while not sliced.continue_recompute(0):
		rounds += 1
		if rounds > 10000:
			break
	check(rounds > 3 and rounds < 10000, "it took several slices: %d" % rounds)
	check(sliced.solid == whole.solid, "same distances as in one go")
	check_eq(sliced.route(Vector2i(3, 3)).cells, whole.route(Vector2i(3, 3)).cells, "same route")
	done()
