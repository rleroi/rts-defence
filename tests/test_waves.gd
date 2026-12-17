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
	var parsed := Waves.parse_line("grunt x8 every 0.5, runner x3 after 4 gate 2")
	check_eq(parsed.error, "", "line parses")
	check_eq(parsed.groups.size(), 2, "two groups")
	check_eq(parsed.groups[0], {"type": "grunt", "count": 8, "interval": 0.5, "delay": 0.0, "gate": -1}, "first group")
	check_eq(parsed.groups[1], {"type": "runner", "count": 3, "interval": 1.0, "delay": 4.0, "gate": 1}, "second group")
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
	# Last grunt spawns at 2 s and walks about 4 cells at 2 cells per second.
	check(seconds > 3.6 and seconds < 4.6, "wave takes about 4 s, took %.2f" % seconds)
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
	check(seconds > 5.0 and seconds < 12.0, "breaching takes time, took %.2f" % seconds)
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
	while sim.enemies[0].occupied_cell() != Vector2i(3, 1):
		sim.step(STEP)
	check_eq(sim.place_error(Vector2i(1, 1), "barricade"), "Cannot build on a spawn gate", "terrain rule first")
	check_eq(sim.place_error(Vector2i(3, 1), "barricade"), "Enemies in the way", "cannot build on a walking enemy")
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


func test_gates_and_free_movement() -> void:
	var rows := ["#########", "#SS....K#", "#SS.....#", "#.......#", "#S......#", "#########"]
	var sim := make_sim(rows, ["grunt x6 every 0.05 gate 2, grunt x12 every 0.05 gate 1"])
	check_eq(sim.gates.size(), 2, "touching spawn cells form one gate")
	check_eq(sim.gates[0].size(), 4, "first gate has four cells")
	check_eq(sim.gates[1], [Vector2i(1, 4)] as Array[Vector2i], "second gate is the lone cell")
	check_eq(sim.routes().size(), 2, "one predicted route per gate")
	check(make_sim(rows, ["grunt x1 gate 3"]).errors.size() > 0, "unknown gate is reported")
	sim.start_wave()
	for i in 60:
		sim.step(STEP)
	check_eq(sim.enemies.size(), 18, "all spawned")
	var cells := {}
	var closest := 10.0
	for a in sim.enemies:
		cells[a.occupied_cell()] = true
		check(sim.grid.is_open(a.occupied_cell()), "enemy stays on open ground")
		for b in sim.enemies:
			if a != b:
				closest = minf(closest, a.pos.distance_to(b.pos))
	check(cells.size() >= 6, "crowd spreads over many cells, used %d" % cells.size())
	check(closest > 0.15, "enemies do not stack on one spot, closest pair %.2f apart" % closest)
	check(run_wave(sim) > 0.0, "crowd reaches the Keep")
	check_eq(sim.keep_health, 2, "every enemy arrived")
	done()


func test_route_uses_diagonals_without_cutting_corners() -> void:
	var open_field := make_sim(["######", "#S...#", "#....#", "#....#", "#...K#", "######"], ["grunt x1"])
	var route: Dictionary = open_field.routes()[0]
	check(absf(route.length - 3.0 * sqrt(2.0)) < 0.001, "open field is crossed diagonally, length %.2f" % route.length)
	var corner := make_sim(["#####", "#S#.#", "#..K#", "#####"], ["grunt x1"])
	check(absf(corner.routes()[0].length - (1.0 + sqrt(2.0))) > 0.001, "no diagonal squeeze past a rock corner")
	check_eq(corner.routes()[0].cells.size() - 1, 3, "walks around the corner")
	done()


func test_crowd_from_one_gate_never_forks() -> void:
	# The rock sits almost centred on the straight line, so a spread-out crowd
	# following the plain flow field would pass it on both sides.
	var rows := [
		"#############",
		"#...........#",
		"#...........#",
		"#S...###...K#",
		"#S...###....#",
		"#S...###....#",
		"#...........#",
		"#...........#",
		"#############",
	]
	var sim := make_sim(rows, ["grunt x16 every 0.1"])
	var main: Array = sim.routes()[0].cells
	var line_above := main.has(Vector2i(6, 2)) or main.has(Vector2i(6, 1))
	sim.start_wave()
	var above := 0
	var below := 0
	var elapsed := 0.0
	while sim.phase == Simulation.Phase.WAVE and elapsed < 120.0:
		sim.step(STEP)
		elapsed += STEP
		for enemy in sim.enemies:
			var cell := enemy.occupied_cell()
			if cell.x == 6 and cell.y < 3:
				above += 1
			if cell.x == 6 and cell.y > 5:
				below += 1
	check_eq(sim.keep_health, 4, "all sixteen arrived")
	check(above > 0 or below > 0, "crowd passed the rock")
	check((below == 0) if line_above else (above == 0), "whole crowd took the side the line shows (above %d, below %d)" % [above, below])
	done()


func test_enemy_off_route_still_finds_keep() -> void:
	var sim := make_sim(["##########", "#S......K#", "#........#", "##########"], ["grunt x1"])
	sim.start_wave()
	sim.step(STEP)
	# Rebuild mid-wave so the enemy must leave the old line.
	check_eq(sim.try_place(Vector2i(4, 1), "barricade"), "", "barricade placed ahead of the enemy")
	check(run_wave(sim) > 0.0, "wave ends")
	check_eq(sim.keep_health, 19, "enemy walked around")
	check_eq(sim.grid.structure_at(Vector2i(4, 1)).hp, 100.0, "barricade untouched")
	done()


func test_no_enemy_gets_stuck_on_level_one() -> void:
	var data := preload("res://scripts/core/data.gd")
	var level := LevelLoader.load_level("res://data/levels/four_passes.txt")
	level.keep_health = 1000
	var sim := Simulation.new(level, data.load_json("res://data/structures.json"), data.load_json("res://data/enemies.json"))
	# Wave 5 comes through all four gates.
	sim.wave_index = 4
	var expected := 0
	for group in sim.waves[4]:
		expected += int(group.count) * int(sim.enemy_defs[group.type].keep_damage)
	sim.start_wave()
	var seconds := run_wave(sim, 240.0)
	check(seconds > 0.0, "wave ends, %d enemies still walking" % sim.enemies.size())
	check_eq(1000 - sim.keep_health, expected, "every enemy from every gate reached the stronghold")
	done()


func test_hairpin_walls_do_not_trap_enemies() -> void:
	# Two staggered walls force a tight S-turn; every lane preference must get through.
	var rows := [
		"##############",
		"#S...........#",
		"#S...........#",
		"#S..........K#",
		"#S...........#",
		"#S...........#",
		"##############",
	]
	var sim := make_sim(rows, ["grunt x30 every 0.2"], 1000)
	for y in range(1, 5):
		check_eq(sim.try_place(Vector2i(5, y), "barricade"), "", "first wall")
	for y in range(2, 6):
		check_eq(sim.try_place(Vector2i(7, y), "barricade"), "", "second wall")
	check(not sim.routes()[0].sealed, "route stays open through the S-turn")
	sim.start_wave()
	var seconds := run_wave(sim, 90.0)
	check(seconds > 0.0, "wave ends, %d enemies still walking" % sim.enemies.size())
	check_eq(sim.keep_health, 0, "enemies got through the turn")
	for cell in sim.grid.structures:
		check_eq(sim.grid.structures[cell].hp, 100.0, "no barricade was attacked")
	done()
