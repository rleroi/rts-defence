extends "res://tests/test_base.gd"

const Simulation = preload("res://scripts/sim/simulation.gd")

const STRUCTURES := {
	"barricade": {"cost": {"gold": 10}, "health": 100, "blocks_path": true},
	"spikes": {"cost": {"gold": 30}, "damage": 50, "cooldown": 2.0},
	"tar": {"cost": {"gold": 20}, "slow": 0.5},
	"slits": {"cost": {"gold": 60}, "placement": "rock", "attack": {"pattern": "line", "range": 3, "damage": 25, "cooldown": 0.1}},
	"archers": {"cost": {"gold": 90}, "health": 100, "blocks_path": true, "attack": {"pattern": "radius", "range": 1.5, "damage": 25, "cooldown": 0.1}},
}
const ENEMIES := {"grunt": {"speed": 2.0, "health": 40, "structure_dps": 10, "keep_damage": 1, "reward": 5}}
const STEP := 1.0 / 60.0
const CORRIDOR := ["########", "#S....K#", "########"]
const HALL := ["########", "#......#", "#S....K#", "########"]


func make_sim(rows: Array, wave_lines: Array) -> Simulation:
	var level := {"grid": make_grid(rows), "gold": 500, "keep_health": 20, "wave_lines": wave_lines}
	return Simulation.new(level, STRUCTURES, ENEMIES)


func run_wave(sim: Simulation) -> float:
	var elapsed := 0.0
	while sim.phase == Simulation.Phase.WAVE and elapsed < 300.0:
		sim.step(STEP)
		elapsed += STEP
	return elapsed


func test_spike_trap_kills_and_pays() -> void:
	var sim := make_sim(CORRIDOR, ["grunt x1"])
	check_eq(sim.try_place(Vector2i(3, 1), "spikes"), "", "spikes placed on floor")
	check(not sim.routes()[0].sealed, "floor trap does not block the route")
	var gold := sim.gold
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "grunt died on the spikes")
	check_eq(sim.gold, gold + 5, "kill pays the reward")
	check_eq(sim.phase, Simulation.Phase.WON, "wave cleared by kills")
	done()


func test_spike_trap_cooldown_lets_next_enemy_pass() -> void:
	var sim := make_sim(CORRIDOR, ["grunt x2 every 0.5"])
	sim.try_place(Vector2i(3, 1), "spikes")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 19, "second grunt crossed while the trap reset")
	done()


func test_tar_slows() -> void:
	var plain := make_sim(CORRIDOR, ["grunt x1"])
	plain.start_wave()
	var base := run_wave(plain)
	var tarred := make_sim(CORRIDOR, ["grunt x1"])
	tarred.try_place(Vector2i(3, 1), "tar")
	tarred.start_wave()
	var slowed := run_wave(tarred)
	# One cell at half speed costs an extra half second at 2 cells per second.
	check(absf((slowed - base) - 0.5) < 0.06, "tar adds about 0.5 s, added %.2f" % (slowed - base))
	done()


func test_rock_mount_rules() -> void:
	var sim := make_sim(["########", "########", "#S....K#", "########"], ["grunt x1"])
	check_eq(sim.place_error(Vector2i(3, 2), "slits"), "Must be mounted on rock", "not on floor")
	check_eq(sim.place_error(Vector2i(3, 0), "slits"), "Needs open ground beside it", "not deep inside rock")
	check_eq(sim.place_error(Vector2i(3, 1), "slits"), "", "rock beside floor is fine")
	check(sim.place_error(Vector2i(3, 1), "barricade") != "", "barricade still cannot go on rock")
	done()


func test_line_coverage_stops_at_blockers() -> void:
	var sim := make_sim(HALL, ["grunt x1"])
	# Slits in the top rock wall above column 3 look straight down the column.
	check_eq(sim.covered_cells(Vector2i(3, 0), "slits"), [Vector2i(3, 1), Vector2i(3, 2)] as Array[Vector2i], "covers the column until rock")
	sim.try_place(Vector2i(3, 2), "barricade")
	check_eq(sim.covered_cells(Vector2i(3, 0), "slits"), [Vector2i(3, 1)] as Array[Vector2i], "barricade cuts the line")
	done()


func test_arrow_slits_shoot_passing_enemies() -> void:
	var sim := make_sim(CORRIDOR, ["grunt x3 every 1.0"])
	check_eq(sim.try_place(Vector2i(3, 0), "slits"), "", "slits mounted")
	var gold := sim.gold
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "all grunts shot")
	check_eq(sim.gold, gold + 15, "three rewards")
	done()


func test_archer_post_blocks_and_shoots() -> void:
	var sim := make_sim(HALL, ["grunt x2 every 1.0"])
	check_eq(sim.try_place(Vector2i(3, 2), "archers"), "", "post placed")
	check(not sim.routes()[0].sealed and sim.routes()[0].length > 5.5, "post blocks the path, route detours")
	check(sim.covered_cells(Vector2i(3, 2), "archers").has(Vector2i(4, 1)), "radius covers diagonals")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "archers killed both")
	check_eq(sim.grid.structure_at(Vector2i(3, 2)).hp, 100.0, "post untouched: route was open")
	done()


func test_real_data_files() -> void:
	var data := preload("res://scripts/core/data.gd")
	var level := LevelLoader.load_level("res://data/levels/four_passes.txt")
	var sim := Simulation.new(level, data.load_json("res://data/structures.json"), data.load_json("res://data/enemies.json"))
	check_eq(sim.errors, [] as Array[String], "level waves use known enemies")
	check_eq(sim.waves.size(), 10, "ten waves")
	check_eq(sim.gates.size(), 4, "four gates")
	for route in sim.routes():
		check(route.reachable and not route.sealed, "every gate starts with an open route")
	for type_id in sim.structure_defs:
		check(not sim.cost_of(type_id).is_empty(), "%s has a price" % type_id)
		for resource in sim.cost_of(type_id):
			check(Simulation.RESOURCES.has(resource), "%s is priced in a known resource" % type_id)
	done()
