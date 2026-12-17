extends "res://tests/test_base.gd"

const Simulation = preload("res://scripts/sim/simulation.gd")

const STRUCTURES := {
	"barricade": {"cost": {"wood": 10}, "health": 100, "blocks_path": true},
	"wall": {"cost": {"stone": 15}, "health": 400, "blocks_path": true},
	"post": {"cost": {"gold": 60, "wood": 30}, "health": 100, "blocks_path": true},
	"woodcutter": {"cost": {"gold": 40}, "gather": {"resource": "wood", "radius": 3, "work_seconds": 1.0, "amount": 10, "speed": 4.0}, "health": 200, "blocks_path": true},
	"quarry": {"cost": {"gold": 70, "wood": 20}, "placement": "stone", "gather": {"resource": "stone", "work_seconds": 2.0, "amount": 8, "speed": 4.0}, "health": 300, "blocks_path": true},
}
const ENEMIES := {"grunt": {"speed": 2.0, "health": 40, "structure_dps": 10, "keep_damage": 1, "reward": 5}}
const STEP := 1.0 / 60.0
const MAP := ["#########", "#S.....K#", "#.......#", "#.w.s.w.#", "#########"]
const WOODS := ["#########", "#S.....K#", "#.......#", "#..TTT..#", "#.s....T#", "#########"]


func make_sim(rows: Array, wave_lines: Array, stock: Dictionary) -> Simulation:
	var level := {"grid": make_grid(rows), "keep_health": 20, "wave_lines": wave_lines}
	level.merge(stock)
	return Simulation.new(level, STRUCTURES, ENEMIES)


func step_seconds(sim: Simulation, seconds: float) -> void:
	for i in int(round(seconds / STEP)):
		sim.step(STEP)


func run_wave(sim: Simulation) -> void:
	var elapsed := 0.0
	while sim.phase == Simulation.Phase.WAVE and elapsed < 300.0:
		sim.step(STEP)
		elapsed += STEP


func test_wave_gold() -> void:
	var level := {"grid": make_grid(MAP), "gold": 0, "keep_health": 20, "wave_gold": 75, "wave_lines": ["grunt x1", "grunt x1"]}
	var sim := Simulation.new(level, STRUCTURES, ENEMIES)
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.stock["gold"], 75, "a wave beaten pays the level's wave gold, even when everything got through")
	check_eq(int(sim.wave_report.wave_gold), 75, "and the report says so")
	done()


func test_level_header_sets_stock() -> void:
	var level := LevelLoader.parse_level("gold: 40\nwood: 25\nstone: 7\nmap:\n#S.K#\nwaves:\ngrunt x1\n")
	check_eq(level.error, "", "level parses")
	var sim := Simulation.new(level, STRUCTURES, ENEMIES)
	check_eq(sim.stock, {"gold": 40, "wood": 25, "stone": 7, "iron": 0, "food": 0}, "starting stock")
	check_eq(sim.gold, 40, "gold shortcut reads the stock")
	done()


func test_prices_in_several_resources() -> void:
	var sim := make_sim(MAP, ["grunt x1"], {"gold": 100, "wood": 35, "stone": 0})
	check_eq(sim.place_error(Vector2i(3, 2), "wall"), "Not enough stone", "stone is needed for walls")
	check_eq(sim.try_place(Vector2i(3, 2), "post"), "", "post bought")
	check_eq(sim.stock, {"gold": 40, "wood": 5, "stone": 0, "iron": 0, "food": 0}, "gold and wood both paid")
	check_eq(sim.place_error(Vector2i(4, 2), "barricade"), "Not enough wood", "wood ran out")
	check(sim.try_sell(Vector2i(3, 2)), "post sold")
	check_eq(sim.stock, {"gold": 100, "wood": 35, "stone": 0, "iron": 0, "food": 0}, "full refund of both resources")
	done()


func test_woodcutter_fells_trees_in_reach() -> void:
	var sim := make_sim(WOODS, [], {"gold": 100, "wood": 0, "stone": 0})
	check_eq(sim.covered_cells(Vector2i(2, 2), "woodcutter").size(), 3, "three trees in reach of the hut")
	check_eq(sim.try_place(Vector2i(2, 2), "woodcutter"), "", "hut built on plain floor")
	check_eq(sim.workforce.workers.size(), 1, "one worker hired")
	check_eq(sim.workforce.workers[0].pos, Vector2(7.5, 1.5), "worker starts at the stronghold")
	step_seconds(sim, 40.0)
	check_eq(sim.stock.wood, 30, "ten wood per tree delivered")
	for x in [3, 4, 5]:
		check_eq(sim.grid.get_terrain(Vector2i(x, 3)), Grid.Terrain.FLOOR, "tree at x=%d is gone" % x)
	check_eq(sim.grid.get_terrain(Vector2i(7, 4)), Grid.Terrain.TREE, "tree out of reach still stands")
	check_eq(sim.workforce.idle_count(), 1, "worker idles once no tree is in reach")
	check(sim.try_sell(Vector2i(2, 2)), "hut sold")
	check_eq(sim.workforce.workers.size(), 0, "worker dismissed with the hut")
	done()


func test_felling_opens_a_route() -> void:
	var sim := make_sim(["#######", "#S.T.K#", "#.....#", "#.....#", "#######"], ["grunt x1"], {"gold": 100})
	check(sim.routes()[0].length > 4.5, "tree forces a detour")
	sim.try_place(Vector2i(1, 3), "woodcutter")
	step_seconds(sim, 20.0)
	check_eq(sim.stock.wood, 10, "tree felled")
	check_eq(sim.routes()[0].length, 4.0, "enemy route now runs straight through the gap")
	done()


func test_quarry() -> void:
	var sim := make_sim(WOODS, [], {"gold": 100, "wood": 20, "stone": 0})
	check_eq(sim.place_error(Vector2i(2, 2), "quarry"), "Must be built on a stone site", "quarry needs a stone site")
	check(sim.place_error(Vector2i(2, 4), "barricade") != "", "ordinary structures cannot use stone sites")
	check_eq(sim.try_place(Vector2i(2, 4), "quarry"), "", "quarry built")
	check_eq(sim.stock, {"gold": 30, "wood": 0, "stone": 0, "iron": 0, "food": 0}, "paid in gold and wood")
	step_seconds(sim, 1.0)
	check_eq(sim.stock.stone, 0, "nothing before the worker arrives")
	step_seconds(sim, 11.0)
	check(sim.stock.stone >= 24 and sim.stock.stone % 8 == 0, "stone arrives in loads of 8, have %d" % sim.stock.stone)
	done()


func test_countdown_starts_waves() -> void:
	var level := {"grid": make_grid(["########", "#S....K#", "########"]), "keep_health": 20, "prep_seconds": 5.0, "wave_lines": ["grunt x1", "grunt x1"]}
	var sim := Simulation.new(level, STRUCTURES, ENEMIES, 1, {"early_call": {"gold_per_second": 0.5}})
	check(sim.has_countdown(), "countdown runs while preparing")
	step_seconds(sim, 4.5)
	check_eq(sim.phase, Simulation.Phase.BUILD, "still preparing")
	step_seconds(sim, 1.0)
	check_eq(sim.phase, Simulation.Phase.WAVE, "wave starts by itself when the countdown ends")
	run_wave(sim)
	check_eq(sim.phase, Simulation.Phase.BUILD, "preparing again")
	check(absf(sim.countdown - 5.0) < 0.01, "countdown reset for the next wave")
	step_seconds(sim, 0.5)
	check(sim.call_wave_early(), "wave called early")
	check_eq(sim.gold, 2, "bonus gold: half a coin for each of the 4.5 seconds given up")
	check_eq(sim.phase, Simulation.Phase.WAVE, "wave running")
	done()


func test_first_wave_waits_for_the_player() -> void:
	var level := {"grid": make_grid(["########", "#S....K#", "########"]), "keep_health": 20, "prep_seconds": 5.0, "wave_lines": ["grunt x1", "grunt x1"]}
	var sim := Simulation.new(level, STRUCTURES, ENEMIES, 1, {"early_call": {"gold_per_second": 1.0, "first_wave_waits": true}})
	check(not sim.has_countdown(), "no countdown before the first wave")
	step_seconds(sim, 30.0)
	check_eq(sim.phase, Simulation.Phase.BUILD, "it waits as long as the player likes")
	check_eq(sim.early_call_bonus(), 0, "and starting it pays nothing")
	check(sim.call_wave_early(), "started by the player")
	check_eq(sim.gold, 0, "no bonus")
	run_wave(sim)
	check(sim.has_countdown(), "the second wave is on the clock")
	step_seconds(sim, 6.0)
	check_eq(sim.phase, Simulation.Phase.WAVE, "and starts by itself")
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
