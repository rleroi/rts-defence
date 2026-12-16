extends "res://tests/test_base.gd"

const Simulation = preload("res://scripts/sim/simulation.gd")

const STRUCTURES := {
	"barricade": {"cost": {"wood": 10}, "health": 100, "blocks_path": true},
	"wall": {"cost": {"stone": 15}, "health": 400, "blocks_path": true},
	"post": {"cost": {"gold": 60, "wood": 30}, "health": 100, "blocks_path": true},
	"sawmill": {"cost": {"gold": 50}, "placement": "wood", "produces": {"wood": 30}, "health": 200, "blocks_path": true},
	"quarry": {"cost": {"gold": 70, "wood": 20}, "placement": "stone", "produces": {"stone": 20}, "health": 300, "blocks_path": true},
}
const ENEMIES := {"grunt": {"speed": 2.0, "health": 40, "structure_dps": 10, "keep_damage": 1, "reward": 5}}
const STEP := 1.0 / 60.0
const MAP := ["#########", "#S.....K#", "#.......#", "#.w.s.w.#", "#########"]


func make_sim(rows: Array, wave_lines: Array, stock: Dictionary) -> Simulation:
	var level := {"grid": make_grid(rows), "keep_health": 20, "wave_lines": wave_lines}
	level.merge(stock)
	return Simulation.new(level, STRUCTURES, ENEMIES)


func run_wave(sim: Simulation) -> void:
	var elapsed := 0.0
	while sim.phase == Simulation.Phase.WAVE and elapsed < 300.0:
		sim.step(STEP)
		elapsed += STEP


func test_level_header_sets_stock() -> void:
	var level := LevelLoader.parse_level("gold: 40\nwood: 25\nstone: 7\nmap:\n#S.K#\nwaves:\ngrunt x1\n")
	check_eq(level.error, "", "level parses")
	var sim := Simulation.new(level, STRUCTURES, ENEMIES)
	check_eq(sim.stock, {"gold": 40, "wood": 25, "stone": 7}, "starting stock")
	check_eq(sim.gold, 40, "gold shortcut reads the stock")
	done()


func test_prices_in_several_resources() -> void:
	var sim := make_sim(MAP, ["grunt x1"], {"gold": 100, "wood": 35, "stone": 0})
	check_eq(sim.place_error(Vector2i(3, 2), "wall"), "Not enough stone", "stone is needed for walls")
	check_eq(sim.try_place(Vector2i(3, 2), "post"), "", "post bought")
	check_eq(sim.stock, {"gold": 40, "wood": 5, "stone": 0}, "gold and wood both paid")
	check_eq(sim.place_error(Vector2i(4, 2), "barricade"), "Not enough wood", "wood ran out")
	check(sim.try_sell(Vector2i(3, 2)), "post sold")
	check_eq(sim.stock, {"gold": 100, "wood": 35, "stone": 0}, "full refund of both resources")
	done()


func test_resource_buildings() -> void:
	var sim := make_sim(MAP, ["grunt x1", "grunt x1"], {"gold": 200, "wood": 20, "stone": 0})
	check_eq(sim.place_error(Vector2i(3, 2), "sawmill"), "Must be built on a wood site", "sawmill needs a wood site")
	check_eq(sim.place_error(Vector2i(4, 3), "sawmill"), "Must be built on a stone site".replace("stone", "wood"), "not on a stone site")
	check(sim.place_error(Vector2i(2, 3), "barricade") != "", "ordinary structures cannot use resource sites")
	check_eq(sim.try_place(Vector2i(2, 3), "sawmill"), "", "sawmill built")
	check_eq(sim.try_place(Vector2i(6, 3), "sawmill"), "", "second sawmill built")
	check_eq(sim.try_place(Vector2i(4, 3), "quarry"), "", "quarry built")
	check_eq(sim.income_per_wave(), {"wood": 60, "stone": 20}, "income adds up")
	check_eq(sim.stock, {"gold": 30, "wood": 0, "stone": 0}, "paid")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.phase, Simulation.Phase.BUILD, "wave cleared")
	check_eq(sim.stock.wood, 60, "wood delivered when the wave is cleared")
	check_eq(sim.stock.stone, 20, "stone delivered when the wave is cleared")
	done()


func test_stone_wall_outlasts_barricade() -> void:
	var sim := make_sim(["#####", "#S.K#", "#...#", "#####"], ["grunt x2 every 0.5"], {"wood": 50, "stone": 50})
	# The short way is walled in stone, the long way in wood: enemies chew the wood.
	sim.try_place(Vector2i(2, 1), "wall")
	sim.try_place(Vector2i(2, 2), "barricade")
	check_eq(sim.routes()[0].breaches, [Vector2i(2, 2)] as Array[Vector2i], "weaker barricade is the predicted breach")
	sim.start_wave()
	run_wave(sim)
	check(sim.grid.structure_at(Vector2i(2, 2)) == null, "barricade broken")
	check_eq(sim.grid.structure_at(Vector2i(2, 1)).hp, 400.0, "stone wall untouched")
	done()


func test_repair() -> void:
	var sim := make_sim(MAP, ["grunt x1"], {"gold": 0, "wood": 12, "stone": 0})
	sim.try_place(Vector2i(3, 2), "barricade")
	check_eq(sim.try_repair(Vector2i(3, 2)), "Not damaged", "full health needs no repair")
	check_eq(sim.try_repair(Vector2i(4, 2)), "Nothing to repair here", "empty cell")
	sim.grid.damage(Vector2i(3, 2), 60.0)
	check_eq(sim.repair_cost(Vector2i(3, 2)), {"wood": 3}, "60% damage at half price of 10 wood")
	check_eq(sim.sell_value(Vector2i(3, 2)), {"wood": 4}, "damaged structure sells for less")
	sim.stock.wood = 2
	check_eq(sim.try_repair(Vector2i(3, 2)), "Not enough wood to repair", "cannot pay")
	sim.stock.wood = 5
	check_eq(sim.try_repair(Vector2i(3, 2)), "", "repaired")
	check_eq(sim.grid.structure_at(Vector2i(3, 2)).hp, 100.0, "back to full health")
	check_eq(sim.stock.wood, 2, "repair paid")
	done()


func test_repair_all() -> void:
	var sim := make_sim(MAP, ["grunt x1"], {"gold": 0, "wood": 40, "stone": 0})
	for x in [2, 3, 4]:
		sim.try_place(Vector2i(x, 2), "barricade")
		sim.grid.damage(Vector2i(x, 2), 50.0)
	sim.stock.wood = 7
	check_eq(sim.repair_all(), 2, "repairs as many as the stock allows (3 wood each)")
	check_eq(sim.stock.wood, 1, "two repairs paid")
	check_eq(sim.repair_all(), 0, "nothing more affordable")
	done()
