extends "res://tests/test_base.gd"

const Simulation = preload("res://scripts/sim/simulation.gd")
const Waves = preload("res://scripts/sim/waves.gd")

const STRUCTURES := {"barricade": {"cost": {"gold": 10}, "health": 100, "blocks_path": true}}
const ENEMIES := {"grunt": {"speed": 2.0, "health": 40, "structure_dps": 10, "keep_damage": 1}}
const STEP := 1.0 / 60.0
const SMALL_ROOM := ["#####", "#S.K#", "#...#", "#####"]


func make_sim(rows: Array, wave_lines: Array, gold: int = 100) -> Simulation:
	var level := {"grid": make_grid(rows), "gold": gold, "keep_health": 20, "wave_lines": wave_lines}
	return Simulation.new(level, STRUCTURES, ENEMIES)


## Steps until the wave ends. Returns simulated seconds, or -1 when it never ends.
func run_wave(sim: Simulation, limit_seconds: float = 300.0) -> float:
	var elapsed := 0.0
	while sim.phase == Simulation.Phase.WAVE and elapsed < limit_seconds:
		sim.step(STEP)
		elapsed += STEP
	return elapsed if sim.phase != Simulation.Phase.WAVE else -1.0


func test_parse_wave_line() -> void:
	var parsed := Waves.parse_line("grunt x8 every 0.5, runner x3 after 4")
	check_eq(parsed.error, "", "line parses")
	check_eq(parsed.groups.size(), 2, "two groups")
	check_eq(parsed.groups[0], {"type": "grunt", "count": 8, "interval": 0.5, "delay": 0.0}, "first group")
	check_eq(parsed.groups[1], {"type": "runner", "count": 3, "interval": 1.0, "delay": 4.0}, "second group")
	check(Waves.parse_line("grunt eight").error != "", "bad line is rejected")
	var events := Waves.schedule(parsed.groups)
	check_eq(events.size(), 11, "one event per enemy")
	check_eq(events[0].time, 0.0, "first spawn at once")
	check_eq(events[-1].time, 6.0, "last runner spawns at 6 s")
	done()


func test_grunts_reach_keep() -> void:
	var sim := make_sim(["########", "#S....K#", "########"], ["grunt x3 every 1.0"])
	check_eq(sim.errors.size(), 0, "waves are valid")
	check(sim.start_wave(), "wave starts")
	var seconds := run_wave(sim)
	check(seconds > 0.0, "wave ends")
	# Last grunt spawns at 2 s and walks 5 cells at 2 cells per second.
	check(absf(seconds - 4.5) < 0.1, "wave takes about 4.5 s, took %.2f" % seconds)
	check_eq(sim.keep_health, 17, "three grunts each cost one Keep health")
	check_eq(sim.phase, Simulation.Phase.WON, "last wave survived means victory")
	done()


func test_open_maze_is_never_attacked() -> void:
	var sim := make_sim(SMALL_ROOM, ["grunt x4 every 0.5"])
	check_eq(sim.try_place(Vector2i(2, 1), "barricade"), "", "barricade placed")
	sim.start_wave()
	check(run_wave(sim) > 0.0, "wave ends")
	check_eq(sim.grid.structure_at(Vector2i(2, 1)).hp, 100.0, "barricade untouched while a route is open")
	check_eq(sim.keep_health, 16, "grunts walked around")
	done()


func test_sealed_maze_gets_breached_at_predicted_spot() -> void:
	var sim := make_sim(SMALL_ROOM, ["grunt x2 every 0.5"])
	sim.try_place(Vector2i(2, 1), "barricade")
	sim.try_place(Vector2i(2, 2), "barricade")
	var predicted: Array = sim.routes()[0].breaches
	check_eq(predicted, [Vector2i(2, 1)] as Array[Vector2i], "predicted breach")
	sim.start_wave()
	var seconds := run_wave(sim)
	check(seconds > 0.0, "wave ends")
	check(sim.grid.structure_at(Vector2i(2, 1)) == null, "predicted barricade was broken")
	check(sim.grid.structure_at(Vector2i(2, 2)) != null, "other barricade still stands")
	check_eq(sim.grid.structure_at(Vector2i(2, 2)).hp, 100.0, "other barricade untouched")
	check_eq(sim.keep_health, 18, "grunts got through")
	# Two grunts at 10 damage per second need about 5 s for 100 hit points.
	check(seconds > 5.0 and seconds < 8.0, "breaching takes time, took %.2f" % seconds)
	done()


func test_building_rules() -> void:
	var sim := make_sim(["########", "#S....K#", "########"], ["grunt x1", "grunt x1"], 25)
	check_eq(sim.try_place(Vector2i(3, 1), "barricade"), "", "first barricade")
	check_eq(sim.gold, 15, "gold spent")
	check(sim.try_sell(Vector2i(3, 1)), "sell in build phase")
	check_eq(sim.gold, 25, "full refund between waves")
	sim.try_place(Vector2i(5, 1), "barricade")
	sim.start_wave()
	sim.step(STEP)
	check_eq(sim.place_error(Vector2i(1, 1), "barricade"), "Cannot build on a spawn gate", "terrain rule first")
	check_eq(sim.place_error(Vector2i(2, 1), "barricade"), "Enemies in the way", "cannot build on a walking enemy")
	check(sim.try_sell(Vector2i(5, 1)), "sell during wave")
	check_eq(sim.gold, 20, "half refund during a wave")
	sim.gold = 0
	check_eq(sim.place_error(Vector2i(4, 1), "barricade"), "Not enough gold", "gold is checked")
	check(run_wave(sim) > 0.0, "wave ends")
	check_eq(sim.phase, Simulation.Phase.BUILD, "back to build phase before the next wave")
	check_eq(sim.wave_index, 1, "next wave is queued")
	done()


func test_keep_falls() -> void:
	var sim := make_sim(["########", "#S....K#", "########"], ["grunt x30 every 0.1", "grunt x1"])
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.phase, Simulation.Phase.LOST, "Keep at zero loses the game")
	check_eq(sim.keep_health, 0, "Keep health stops at zero")
	check(not sim.start_wave(), "no more waves after defeat")
	done()
