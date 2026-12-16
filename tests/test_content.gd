extends "res://tests/test_base.gd"

const Simulation = preload("res://scripts/sim/simulation.gd")

const STRUCTURES := {
	"barricade": {"cost": {"gold": 1}, "health": 100, "blocks_path": true},
	"spikes": {"cost": {"gold": 1}, "damage": 500, "cooldown": 0.1},
	"tar": {"cost": {"gold": 1}, "slow": 0.1},
	"archers": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "attack": {"pattern": "radius", "range": 2.5, "damage": 50, "cooldown": 0.1}},
}
const ENEMIES := {
	"grunt": {"name": "Grunt", "speed": 2.0, "health": 40, "structure_dps": 10, "keep_damage": 1, "reward": 5},
	"sapper": {"name": "Sapper", "speed": 2.0, "health": 40, "structure_dps": 100, "keep_damage": 2, "reward": 5, "sapper": true},
	"flyer": {"name": "Flyer", "speed": 2.0, "health": 40, "structure_dps": 0, "keep_damage": 1, "reward": 5, "flying": true},
}
const STEP := 1.0 / 60.0
const ROOM := ["#######", "#S...K#", "#.....#", "#.....#", "#######"]
const HALL := ["###########", "#S.......K#", "#.........#", "#.........#", "#.........#", "#.........#", "###########"]


func make_sim(rows: Array, wave_lines: Array) -> Simulation:
	var level := {"grid": make_grid(rows), "gold": 100, "keep_health": 20, "wave_lines": wave_lines}
	return Simulation.new(level, STRUCTURES, ENEMIES)


func run_wave(sim: Simulation) -> float:
	var elapsed := 0.0
	while sim.phase == Simulation.Phase.WAVE and elapsed < 120.0:
		sim.step(STEP)
		elapsed += STEP
	return elapsed


func test_sapper_breaks_through_when_that_is_quicker() -> void:
	var sim := make_sim(HALL, ["sapper x1"])
	for y in range(1, 5):
		sim.try_place(Vector2i(5, y), "barricade")
	check(not sim.routes()[0].sealed, "a detour is open at the bottom")
	sim.start_wave()
	run_wave(sim)
	var broken := 0
	for y in range(1, 5):
		if sim.grid.structure_at(Vector2i(5, y)) == null:
			broken += 1
	check_eq(broken, 1, "sapper broke one barricade instead of walking around")
	check_eq(sim.keep_health, 18, "sapper reached the Keep")
	done()


func test_grunt_takes_the_detour_in_the_same_hall() -> void:
	var sim := make_sim(HALL, ["grunt x1"])
	for y in range(1, 5):
		sim.try_place(Vector2i(5, y), "barricade")
	sim.start_wave()
	run_wave(sim)
	for y in range(1, 5):
		check_eq(sim.grid.structure_at(Vector2i(5, y)).hp, 100.0, "grunt left the barricades alone")
	check_eq(sim.keep_health, 19, "grunt walked around")
	done()


func test_sapper_walks_around_when_that_is_quicker() -> void:
	var sim := make_sim(ROOM, ["sapper x1"])
	sim.try_place(Vector2i(3, 1), "barricade")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.grid.structure_at(Vector2i(3, 1)).hp, 100.0, "a two-cell detour is not worth breaking for")
	done()


func test_flyer_crosses_everything_and_ignores_floor_traps() -> void:
	# No walkable way exists at all: rock splits the map.
	var sim := make_sim(["#######", "#S.#.K#", "#######"], ["flyer x1"])
	check(not sim.routes()[0].reachable, "ground route does not exist")
	check_eq(sim.try_place(Vector2i(2, 1), "spikes"), "", "spikes under the flight path")
	check_eq(sim.try_place(Vector2i(4, 1), "tar"), "", "tar under the flight path")
	sim.start_wave()
	var seconds := run_wave(sim)
	check_eq(sim.keep_health, 19, "flyer reached the Keep over the rock")
	check(seconds < 3.0, "tar did not slow it, took %.2f s" % seconds)
	done()


func test_archers_shoot_flyers() -> void:
	var sim := make_sim(["#########", "#S.....K#", "#.......#", "#########"], ["flyer x3 every 0.5"])
	sim.try_place(Vector2i(4, 2), "archers")
	var gold := sim.gold
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "all flyers shot down")
	check_eq(sim.gold, gold + 15, "rewards paid")
	done()


func test_flyers_do_not_block_building() -> void:
	var sim := make_sim(["#########", "#S.....K#", "#.......#", "#########"], ["flyer x1"])
	sim.start_wave()
	while sim.enemies.is_empty() or sim.enemies[0].occupied_cell() != Vector2i(3, 1):
		sim.step(STEP)
	check_eq(sim.place_error(Vector2i(3, 1), "barricade"), "", "can build under a flyer")
	done()


func test_wave_and_gate_descriptions() -> void:
	var rows := ["#########", "#...S...#", "#.......#", "#S..K..S#", "#.......#", "#...S...#", "#########"]
	var sim := make_sim(rows, ["grunt x16 gate 3, flyer x4 gate 1", "sapper x2"])
	var names: Array[String] = []
	for i in sim.gates.size():
		names.append(sim.gate_name(i))
	check_eq(names, ["North", "West", "East", "South"] as Array[String], "gates named by compass side")
	check_eq(sim.describe_wave(0), "16 Grunt (East), 4 Flyer (North)", "wave described")
	check_eq(sim.describe_wave(1), "2 Sapper (all gates)", "wave without a gate uses all")
	check_eq(sim.gates_in_wave(0), [0, 2] as Array[int], "gates used by wave 1")
	check_eq(sim.gates_in_wave(1), [0, 1, 2, 3] as Array[int], "gates used by wave 2")
	check_eq(sim.describe_wave(5), "", "no such wave")
	done()


func test_stars() -> void:
	var sim := make_sim(ROOM, ["grunt x1"])
	check_eq(sim.stars(), 3, "full Keep")
	sim.keep_health = 16
	check_eq(sim.stars(), 3, "80% left")
	sim.keep_health = 15
	check_eq(sim.stars(), 2, "75% left")
	sim.keep_health = 7
	check_eq(sim.stars(), 1, "35% left")
	done()
