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


func test_crowd_area() -> void:
	var corridor = make_grid(["#######", "#S...K#", "#######"])
	var flow := FlowField.new(corridor)
	check_eq(flow.crowd_area(corridor.spawns).size(), 5, "corridor area is the corridor")
	var island = make_grid([
		"###########",
		"#.........#",
		"#.........#",
		"#S..###..K#",
		"#...###...#",
		"#...###...#",
		"#.........#",
		"#.........#",
		"###########",
	])
	flow = FlowField.new(island)
	var main: Array[Vector2i] = flow.route(island.spawns[0]).cells
	check(main.has(Vector2i(5, 2)) and not main.has(Vector2i(5, 6)), "the line goes above the rock only")
	var area := flow.crowd_area(island.spawns)
	check(area.has(Vector2i(5, 2)), "area covers the way above the rock")
	check(area.has(Vector2i(5, 6)) or area.has(Vector2i(5, 7)), "area also covers the way below the rock")
	check(not area.has(Vector2i(5, 4)), "area never covers rock")
	for cell in main:
		check(area.has(cell), "area contains the line cell %s" % str(cell))
	for cell in [Vector2i(1, 2), Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 4), Vector2i(2, 4)]:
		island.place(cell, "barricade", BARRICADE)
	flow.recompute()
	check(flow.route(island.spawns[0]).sealed, "spawn is walled in")
	check_eq(flow.crowd_area(island.spawns).size(), 0, "sealed crowds have no area")
	done()
