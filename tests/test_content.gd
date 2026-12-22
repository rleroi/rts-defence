extends "res://tests/test_base.gd"

const Simulation = preload("res://scripts/sim/simulation.gd")
const ReplayLog = preload("res://scripts/replay_log.gd")
const Waves = preload("res://scripts/sim/waves.gd")
const ReplayReport = preload("res://tests/replay_report.gd")

const STRUCTURES := {
	"barricade": {"cost": {"gold": 1}, "health": 100, "blocks_path": true},
	"spikes": {"cost": {"gold": 1}, "damage": 500, "cooldown": 0.1},
	"tar": {"cost": {"gold": 1}, "slow": 0.1},
	"archers": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "attack": {"pattern": "radius", "range": 2.5, "damage": 50, "cooldown": 0.1}},
}
const ENEMIES := {
	"grunt": {"name": "Grunt", "speed": 2.0, "health": 40, "structure_dps": 10, "keep_damage": 1, "reward": 5},
	"sapper": {"name": "Sapper", "speed": 2.0, "health": 40, "structure_dps": 100, "keep_damage": 2, "reward": 5, "sapper": true},
	"boss": {"name": "Boss", "speed": 1.0, "health": 40, "structure_dps": 0, "keep_damage": 1, "reward": 5, "radius": 0.5, "heavy": true},
	"ram": {"name": "Ram", "speed": 0.9, "health": 40, "structure_dps": 100, "keep_damage": 1, "reward": 5, "radius": 0.42, "sapper": true, "heavy": true},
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


func test_large_enemies_get_past_each_other_in_a_narrow_passage() -> void:
	# The upper passage is walled off from the Keep: the ram heads left to break
	# through while the boss in there walks right, the long way around.
	var sim := make_sim(["################", "#K............S#", "#.############.#", "#..............#", "################"], ["ram x1"])
	sim.try_place(Vector2i(3, 1), "barricade")
	sim.start_wave()
	sim._add_enemy("boss", 0, Vector2(5.5, 1.5))
	var elapsed := run_wave(sim)
	check(sim.grid.structure_at(Vector2i(3, 1)) == null, "the ram broke the wall")
	check_eq(sim.enemies.size(), 0, "nobody is stuck")
	check(elapsed < 60.0, "both arrived in good time, took %.0f s" % elapsed)
	done()


func test_blade_wheel_jams_in_a_crowd() -> void:
	var defs := {"wheel": {"cost": {"gold": 1}, "damage": 10, "cooldown": 100.0, "max_hits": 3}}
	var sim := Simulation.new({"grid": make_grid(ROOM), "gold": 100, "keep_health": 20, "wave_lines": ["grunt x1"]}, defs, ENEMIES)
	sim.try_place(Vector2i(3, 2), "wheel")
	sim.start_wave()
	for i in 5:
		sim._add_enemy("grunt", 0, Vector2(3.5, 2.5))
	sim.step(STEP)
	var cut := 0
	for enemy in sim.enemies:
		if enemy.hp < enemy.max_hp:
			cut += 1
	check_eq(cut, 3, "three of five are cut, the rest gets by")
	done()


func test_trap_chain_adds_damage_for_other_kinds_only() -> void:
	var defs := {
		"spikes": {"cost": {"gold": 1}, "damage": 8, "cooldown": 100.0, "combo": true},
		"tower": {"cost": {"gold": 1}, "attack": {"pattern": "radius", "range": 3.0, "damage": 8, "cooldown": 1.0}},
	}
	var sim := Simulation.new({"grid": make_grid(ROOM), "gold": 100, "keep_health": 20, "wave_lines": ["grunt x1"]}, defs, ENEMIES, 1, {"combo": {"damage_per_kind": 0.25}})
	sim._add_enemy("grunt", 0, Vector2(3.5, 2.5))
	var enemy = sim.enemies[0]
	var spikes := {"type": "spikes", "def": defs.spikes}
	sim._hurt(enemy, 8.0, false, spikes)
	check_eq(enemy.hp, 32.0, "first trap: plain damage")
	sim._hurt(enemy, 8.0, false, spikes)
	check_eq(enemy.hp, 24.0, "the same kind again adds nothing")
	enemy.touched["tar"] = true
	enemy.touched["fire"] = true
	sim._hurt(enemy, 8.0, false, spikes)
	check_eq(enemy.hp, 12.0, "two other kinds: half as much again")
	sim._hurt(enemy, 8.0, false, {"type": "tower", "def": defs.tower})
	check_eq(enemy.hp, 4.0, "towers gain nothing")
	done()


func test_weapon_waits_for_its_crew() -> void:
	var defs := {
		"ballista": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "crew": {"speed": 2.0}, "attack": {"pattern": "radius", "range": 9.0, "damage": 5, "cooldown": 0.2}},
		"house": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "housing": 1},
	}
	var rules := {"base_housing": 0, "tax_per_worker_per_minute": 60.0}
	var sim := Simulation.new({"grid": make_grid(HALL), "gold": 100, "keep_health": 20, "wave_lines": ["grunt x1"]}, defs, ENEMIES, 1, rules)
	sim.try_place(Vector2i(4, 4), "ballista")
	check_eq(sim.workforce.status(Vector2i(4, 4)), "housing", "no bed, no crew")
	sim._add_enemy("grunt", 0, Vector2(2.5, 2.5))
	var enemy = sim.enemies[0]
	sim._step_structures(STEP)
	check_eq(enemy.hp, enemy.max_hp, "it does not fire")
	sim.try_place(Vector2i(7, 4), "house")
	check_eq(sim.workforce.status(Vector2i(4, 4)), "walking", "a worker sets out")
	sim._step_structures(STEP)
	check_eq(enemy.hp, enemy.max_hp, "still nobody there")
	for i in 60 * 6:
		sim.workforce.step(STEP)
	check_eq(sim.workforce.status(Vector2i(4, 4)), "", "arrived")
	sim._step_structures(STEP)
	check(enemy.hp < enemy.max_hp, "manned: it fires")
	var gold: int = sim.stock.gold
	for i in 60 * 5:
		sim._step_economy(STEP)
	check_eq(sim.stock.gold, gold, "a crew pays no tax")
	sim.try_sell(Vector2i(7, 4))
	check(not sim.grid.structure_at(Vector2i(4, 4)).get("manned", false), "house gone: the crew leaves the weapon")
	sim.try_sell(Vector2i(4, 4))
	check_eq(sim.workforce.workers.size(), 0, "nobody left")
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


# --- Upgrades, new traps, new enemies, people ---------------------------------

const MORE_STRUCTURES := {
	"spikes": {"cost": {"gold": 10}, "damage": 20, "cooldown": 0.1, "upgrades": [
		{"name": "Barbed", "cost": {"gold": 5, "iron": 2}, "set": {"damage": 50}},
		{"name": "Sprung", "cost": {"gold": 7}, "set": {"cooldown": 0.05}}]},
	"wall": {"cost": {"stone": 10}, "health": 100, "blocks_path": true, "upgrades": [{"name": "Thick", "cost": {"stone": 10}, "set": {"health": 300}}]},
	"tower": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "attack": {"pattern": "radius", "range": 2.5, "damage": 5, "cooldown": 0.5},
		"upgrades": [{"name": "Longbows", "cost": {"gold": 1}, "set": {"attack": {"range": 4.5}}}]},
	"tar": {"cost": {"gold": 1}, "slow": 0.5, "tarred_seconds": 5.0},
	"fire": {"cost": {"gold": 1}, "burn": {"dps": 10, "seconds": 2.0, "tar_bonus": 3.0}, "cooldown": 60.0},
	"snare": {"cost": {"gold": 1}, "stun": 4.0, "cooldown": 60.0},
	"log": {"cost": {"gold": 1}, "placement": "rock", "attack": {"pattern": "line", "range": 2, "damage": 500, "cooldown": 60.0, "area": true, "ground_only": true}},
	"ballista": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "attack": {"pattern": "radius", "range": 3.5, "damage": 30, "cooldown": 0.2, "pierce": true}},
	"mortar": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "attack": {"pattern": "radius", "range": 5.0, "min_range": 2.0, "damage": 500, "cooldown": 60.0, "splash": 1.5, "ground_only": true}},
	"farm": {"cost": {"gold": 1}, "health": 100, "blocks_path": true, "gather": {"resource": "food", "work_seconds": 1.0, "amount": 5, "speed": 10.0}},
	"mine": {"cost": {"gold": 1}, "placement": "iron", "health": 100, "blocks_path": true, "gather": {"resource": "iron", "work_seconds": 1.0, "amount": 2, "speed": 10.0}},
	"market": {"cost": {"gold": 1}, "market": true, "health": 100, "blocks_path": true},
	"house": {"cost": {"gold": 1}, "housing": 2, "health": 100, "blocks_path": true, "upgrades": [{"name": "Floor", "cost": {"gold": 1}, "set": {"housing": 4}}]},
}
const MORE_ENEMIES := {
	"grunt": {"name": "Grunt", "speed": 2.0, "health": 40, "structure_dps": 10, "keep_damage": 1, "reward": 5},
	"tank": {"name": "Tank", "speed": 2.0, "health": 40, "armor": 8, "structure_dps": 10, "keep_damage": 1, "reward": 5},
	"boss": {"name": "Boss", "speed": 2.0, "health": 40, "stun_immune": true, "structure_dps": 10, "keep_damage": 1, "reward": 5},
	"flyer": {"name": "Flyer", "speed": 2.0, "health": 40, "structure_dps": 0, "keep_damage": 1, "reward": 5, "flying": true},
	"healer": {"name": "Healer", "speed": 2.0, "health": 40, "heal": {"radius": 3.0, "amount": 1000, "seconds": 0.05}, "structure_dps": 0, "keep_damage": 1, "reward": 5},
	"mother": {"name": "Mother", "speed": 2.0, "health": 10, "structure_dps": 0, "keep_damage": 1, "reward": 5, "spawn_on_death": {"type": "grunt", "count": 3}},
}
const LANE := ["##########", "#S......K#", "##########"]
const YARD := ["##########", "#S......K#", "#........#", "#..i.....#", "##########"]


func more_sim(rows: Array, wave_lines: Array, rules: Dictionary = {}) -> Simulation:
	var level := {"grid": make_grid(rows), "gold": 100, "stone": 100, "iron": 10, "keep_health": 20, "wave_lines": wave_lines}
	return Simulation.new(level, MORE_STRUCTURES, MORE_ENEMIES, 1, rules)


func test_upgrade_changes_numbers_and_costs() -> void:
	var sim := more_sim(LANE, ["grunt x1"])
	var cell := Vector2i(4, 1)
	sim.try_place(cell, "spikes")
	check_eq(sim.next_upgrade(cell).name, "Barbed", "first upgrade offered")
	check_eq(sim.try_upgrade(cell), "", "upgrade bought")
	check_eq(sim.stock.gold, 85, "gold paid")
	check_eq(sim.stock.iron, 8, "iron paid")
	check_eq(sim.grid.structure_at(cell).level, 1, "level 1")
	check_eq(sim.grid.structure_at(cell).def.damage, 50, "damage raised")
	check_eq(MORE_STRUCTURES.spikes.damage, 20, "base definition untouched")
	check_eq(sim.try_upgrade(cell), "", "second upgrade bought")
	check_eq(sim.grid.structure_at(cell).def.damage, 50, "earlier upgrade kept")
	check_eq(sim.try_upgrade(cell), "Fully upgraded", "no third level")
	check_eq(sim.sell_value(cell), {"gold": 22, "iron": 2}, "sale returns build price and upgrades")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "50 damage kills a 40 health grunt in one hit")
	done()


func test_upgrade_all_alike_and_ballista_aim() -> void:
	var sim := more_sim(["##########", "#S......K#", "#........#", "#........#", "##########"], ["grunt x1"])
	for x in [2, 3, 4]:
		sim.try_place(Vector2i(x, 3), "spikes")
	sim.try_place(Vector2i(6, 3), "wall")
	sim.try_upgrade(Vector2i(4, 3))
	sim.stock.iron = 3
	check_eq(sim.upgrade_all_like(Vector2i(2, 3)), 1, "two alike at level 0, iron for one")
	check_eq(sim.grid.structure_at(Vector2i(6, 3)).level, 0, "other types untouched")
	check_eq(sim.grid.structure_at(Vector2i(4, 3)).level, 1, "other levels untouched")
	check_eq(sim.upgrade_all_like(Vector2i(8, 3)), 0, "empty cell")
	# A tower told to aim at the strongest picks the healthy enemy at the back.
	var structures := MORE_STRUCTURES.duplicate(true)
	structures.ballista.attack["target"] = "strongest"
	structures.ballista.attack["cooldown"] = 60.0
	var level := {"grid": make_grid(["##########", "#S......K#", "#........#", "##########"]), "gold": 100, "keep_health": 20, "wave_lines": ["grunt x2 every 0.4"]}
	var aimed := Simulation.new(level, structures, MORE_ENEMIES)
	aimed.start_wave()
	while aimed.enemies.size() < 2:
		aimed.step(STEP)
	aimed.enemies[0].hp = 5.0
	aimed.try_place(Vector2i(3, 2), "ballista")
	for i in 12:
		aimed.step(STEP)
	check_eq(aimed.enemies[0].hp, 5.0, "weak enemy in front left alone")
	check_eq(aimed.enemies[1].hp, 10.0, "bolt went to the strongest")
	done()


func test_wave_report_counts_kills_and_leaks() -> void:
	var sim := more_sim(LANE, ["grunt x1, flyer x1 after 1"])
	sim.try_place(Vector2i(4, 1), "spikes")
	var reports: Array = []
	sim.wave_ended.connect(func(report): reports.append(report))
	sim.start_wave()
	run_wave(sim)
	check_eq(reports.size(), 1, "one report")
	check_eq(reports[0].kills, 1, "grunt killed (two hits of 20)")
	check_eq(reports[0].leaks, {"flyer": 1}, "the flyer got through")
	check_eq(reports[0].keep_lost, 1, "Keep damage counted")
	var spikes: Dictionary = sim.grid.structure_at(Vector2i(4, 1))
	check_eq(spikes.kills, 1, "kill credited to the trap")
	check(spikes.dealt >= 40.0, "damage credited: %.0f" % spikes.dealt)
	done()


func test_traps_do_not_recompute_paths() -> void:
	var sim := more_sim(LANE, ["grunt x1"])
	var refreshes := [0]
	sim.routes_changed.connect(func(): refreshes[0] += 1)
	sim.try_place(Vector2i(4, 1), "spikes")
	sim.try_upgrade(Vector2i(4, 1))
	sim.try_sell(Vector2i(4, 1))
	check_eq(refreshes[0], 0, "floor trap placed, upgraded, sold: routes untouched")
	sim.try_place(Vector2i(4, 1), "wall")
	check_eq(refreshes[0], 1, "a wall recomputes")
	done()


func test_hunters_wreck_what_they_can_see() -> void:
	var enemies := MORE_ENEMIES.duplicate(true)
	enemies["smasher"] = {"name": "Smasher", "speed": 2.0, "health": 100000, "structure_dps": 200, "keep_damage": 1, "reward": 5, "hunts": {"what": "tower", "radius": 2.5}}
	enemies["raider"] = {"name": "Raider", "speed": 2.0, "health": 100000, "structure_dps": 200, "keep_damage": 1, "reward": 5, "hunts": {"what": "economy", "radius": 4.0}}
	var rows := ["##########", "#S......K#", "#........#", "#........#", "#........#", "##########"]
	var built := func(wave: String) -> Simulation:
		var level := {"grid": make_grid(rows), "gold": 100, "stone": 100, "keep_health": 20, "wave_lines": [wave]}
		var sim := Simulation.new(level, MORE_STRUCTURES, enemies)
		sim.try_place(Vector2i(4, 3), "tower")
		sim.try_place(Vector2i(6, 4), "farm")
		return sim
	var sim: Simulation = built.call("smasher x1")
	sim.start_wave()
	run_wave(sim)
	check(sim.grid.structure_at(Vector2i(4, 3)) == null, "tower hunter left the road and wrecked the tower")
	check(sim.grid.structure_at(Vector2i(6, 4)) != null, "and left the farm alone")
	check_eq(sim.keep_health, 19, "then went on to the Keep")
	sim = built.call("raider x1")
	sim.start_wave()
	run_wave(sim)
	check(sim.grid.structure_at(Vector2i(6, 4)) == null, "raider wrecked the farm")
	check(sim.grid.structure_at(Vector2i(4, 3)) != null, "and left the tower alone")
	check_eq(sim.keep_health, 19, "then went on to the Keep")
	sim = built.call("grunt x1")
	sim.start_wave()
	run_wave(sim)
	check(sim.grid.structure_at(Vector2i(4, 3)) != null and sim.grid.structure_at(Vector2i(6, 4)) != null, "ordinary enemies touch nothing while the way is open")
	# Out of sight behind a wall: left alone.
	sim = built.call("raider x1")
	for cell in [Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3), Vector2i(5, 4), Vector2i(7, 4)]:
		sim.try_place(cell, "wall")
	sim.start_wave()
	run_wave(sim)
	check(sim.grid.structure_at(Vector2i(6, 4)) != null, "walled-in farm is safe from raiders")
	# A limit of one: the second building in sight survives.
	enemies.raider.hunts["limit"] = 1
	sim = built.call("raider x1")
	sim.try_place(Vector2i(3, 4), "farm")
	sim.start_wave()
	run_wave(sim)
	check_eq(int(sim.grid.structure_at(Vector2i(3, 4)) == null) + int(sim.grid.structure_at(Vector2i(6, 4)) == null), 1, "one building burned, then it moved on")
	done()


func test_no_repair_under_attack() -> void:
	var level := {"grid": make_grid(["#######", "#S...K#", "#######"]), "gold": 500, "stone": 500, "keep_health": 20, "wave_lines": ["grunt x1"]}
	var sim := Simulation.new(level, MORE_STRUCTURES, MORE_ENEMIES, 1, {"repair_lockout_seconds": 4.0})
	sim.try_place(Vector2i(3, 1), "wall")
	sim.start_wave()
	var wall: Dictionary = sim.grid.structure_at(Vector2i(3, 1))
	while wall.hp >= wall.max_hp:
		sim.step(STEP)
	check(sim.under_attack(Vector2i(3, 1)), "sealed lane: the wall is being hit")
	check_eq(sim.try_repair(Vector2i(3, 1)), "Under attack: cannot repair now", "repair refused")
	check_eq(sim.repair_all(), 0, "repair all skips it")
	check(not sim.under_attack(Vector2i(2, 1)), "empty cell is not under attack")
	done()


func test_vacant_buildings_say_why() -> void:
	# The right-hand room is closed off by rock; only trees stand in the gap.
	var rows := ["#########", "#S.K.#..#", "#....T..#", "#....#..#", "#########"]
	var level := {"grid": make_grid(rows), "gold": 500, "wood": 500, "keep_health": 20, "wave_lines": ["grunt x1"]}
	var sim := Simulation.new(level, MORE_STRUCTURES, MORE_ENEMIES, 1, {"base_housing": 1})
	sim.try_place(Vector2i(2, 3), "farm")
	check_eq(sim.workforce.status(Vector2i(2, 3)), "walking", "worker on the way")
	for i in 600:
		sim.step(STEP)
	check_eq(sim.workforce.status(Vector2i(2, 3)), "", "arrived and working")
	sim.try_place(Vector2i(4, 3), "farm")
	check_eq(sim.workforce.status(Vector2i(4, 3)), "housing", "second farm: no bed")
	check_eq(sim.workforce.vacant_count("housing"), 1, "counted")
	sim.try_sell(Vector2i(4, 3))
	sim.try_sell(Vector2i(2, 3))
	sim.try_place(Vector2i(7, 2), "farm")
	check_eq(sim.workforce.status(Vector2i(7, 2)), "route", "behind the trees: no way there")
	check_eq(sim.workforce.workers.size(), 0, "nobody hired for it")
	check_eq(sim.workforce.unstaffed, 0, "not a housing problem")
	sim.grid.fell_tree(Vector2i(5, 2))
	for i in 180:
		sim.step(STEP)
	check_eq(sim.workforce.workers.size(), 1, "tree felled: a worker sets out")
	check(not sim.workforce.vacant.has(Vector2i(7, 2)), "no longer vacant")
	done()


func test_flight_gates() -> void:
	var rows := ["#########", "#S..K..S#", "#########"]
	var sim := more_sim(rows, ["grunt x2, flyer x1 gate 1", "grunt x1", "flyer x2"])
	check_eq(sim.flight_gates(0), [0] as Array[int], "only the gate that sends flyers (gate 1 in the level text is the first)")
	check_eq(sim.flight_gates(1), [] as Array[int], "no flyers, no line")
	check_eq(sim.flight_gates(2), [0, 1] as Array[int], "flyers from every gate")
	check_eq(sim.flight_gates(9), [] as Array[int], "past the last wave")
	done()


func test_replay_log_records_a_game() -> void:
	var sim := more_sim(LANE, ["grunt x1", "flyer x25 every 0.1"])
	var log := ReplayLog.new()
	check(log.start(sim, "Test lane", "user://test_replays"), "log file opened")
	sim.try_place(Vector2i(4, 1), "spikes")
	sim.try_upgrade(Vector2i(4, 1))
	sim.try_place(Vector2i(5, 1), "spikes")
	sim.try_sell(Vector2i(5, 1))
	sim.call_wave_early()
	run_wave(sim)
	sim.start_wave()
	run_wave(sim)
	var events := ReplayReport.read(log.path)
	var kinds: Array = events.map(func(event): return event.kind)
	check_eq(kinds, ["start", "place", "upgrade", "place", "sell", "call_early", "wave", "end"], "every step is on record, in order")
	check_eq(events[1].type, "spikes", "what was placed")
	check_eq(events[1].cell, [4.0, 1.0], "and where")
	check_eq(events[6].kills, 1.0, "wave report: the grunt died on the spikes")
	check_eq(events[6].built, {"spikes L2": 1.0}, "snapshot of what stands")
	check_eq(events[7].result, "lost", "25 flyers past floor traps: lost")
	check(not kinds.has("destroyed"), "a sale is not logged as destroyed")
	check(ReplayReport.one_line(log.path, events).contains("lost"), "summary line names the result")
	DirAccess.remove_absolute(log.path)
	done()


func test_tower_on_a_stone_wall() -> void:
	var structures := MORE_STRUCTURES.duplicate(true)
	structures.tower["mount"] = {"on": "wall", "range_bonus": 1.0}
	var enemies := MORE_ENEMIES.duplicate(true)
	enemies["smasher"] = {"name": "Smasher", "speed": 2.0, "health": 100000, "structure_dps": 200, "keep_damage": 1, "reward": 5, "hunts": {"what": "tower", "radius": 2.5}}
	var rows := ["##########", "#S......K#", "#........#", "#........#", "##########"]
	var level := {"grid": make_grid(rows), "gold": 100, "stone": 100, "keep_health": 20, "wave_lines": ["smasher x1"]}
	var sim := Simulation.new(level, structures, enemies)
	sim.try_place(Vector2i(4, 2), "wall")
	sim.try_place(Vector2i(6, 2), "spikes")
	check_eq(sim.place_error(Vector2i(6, 2), "tower"), "Cell already occupied", "not on a trap")
	check_eq(sim.place_error(Vector2i(4, 2), "ballista"), "Cell already occupied", "only types that say they mount")
	check(sim.covered_cells(Vector2i(4, 2), "tower").size() > sim.covered_cells(Vector2i(5, 2), "tower").size(), "preview on the wall already shows the longer reach")
	check_eq(sim.try_place(Vector2i(4, 2), "tower"), "", "tower goes on the wall")
	var tower: Dictionary = sim.grid.structure_at(Vector2i(4, 2))
	check_eq(tower.type, "tower", "the cell now holds the tower")
	check_eq(tower.max_hp, 200.0, "health of wall and tower together")
	check_eq(tower.def.attack.range, 3.5, "range 2.5 + 1")
	check_eq(sim.place_error(Vector2i(4, 2), "tower"), "Cell already occupied", "one tower per wall")
	sim.try_upgrade(Vector2i(4, 2))
	check_eq(tower.def.attack.range, 5.5, "upgrade keeps the bonus: 4.5 + 1")
	check_eq(tower.max_hp, 200.0, "upgrade keeps the wall's health in the total")
	var gold_before := sim.gold
	check(sim.try_sell(Vector2i(4, 2)), "sold")
	check_eq(sim.grid.structure_at(Vector2i(4, 2)).type, "wall", "the wall stays")
	check_eq(sim.grid.structure_at(Vector2i(4, 2)).hp, 100.0, "undamaged")
	check_eq(sim.gold, gold_before + 2, "tower and its upgrade refunded, not the wall")
	sim.try_place(Vector2i(4, 2), "tower")
	sim.start_wave()
	run_wave(sim)
	check(sim.grid.structure_at(Vector2i(4, 2)) != null, "tower hunter cannot reach a tower on a wall")
	check_eq(sim.keep_health, 19, "so it walks on to the Keep")
	done()


func test_trap_combo_pays_a_bonus() -> void:
	var structures := MORE_STRUCTURES.duplicate(true)
	for type_id in ["spikes", "tar", "snare"]:
		structures[type_id]["combo"] = true
	var rules := {"combo": {"min_kinds": 2, "bonus_per_kind": 0.5}}
	var run := func(traps: Dictionary) -> Simulation:
		var level := {"grid": make_grid(LANE), "gold": 100, "keep_health": 20, "wave_lines": ["grunt x1"]}
		var sim := Simulation.new(level, structures, MORE_ENEMIES, 1, rules)
		for cell: Vector2i in traps:
			sim.try_place(cell, traps[cell])
		sim.start_wave()
		run_wave(sim)
		return sim
	var one: Simulation = run.call({Vector2i(5, 1): "spikes"})
	check_eq(one.wave_report.kills, 1, "spikes alone kill the grunt")
	check_eq(one.wave_report.combos, 0, "one kind of trap is no combo")
	check_eq(one.gold, 100 - 10 + 5, "plain reward")
	var two: Simulation = run.call({Vector2i(2, 1): "tar", Vector2i(5, 1): "spikes"})
	check_eq(two.wave_report.combos, 1, "tar and spikes: a combo")
	check_eq(two.wave_report.combo_gold, 3, "half the reward of 5, rounded up")
	check_eq(two.gold, 100 - 1 - 10 + 5 + 3, "paid on top of the reward")
	var three: Simulation = run.call({Vector2i(2, 1): "tar", Vector2i(3, 1): "snare", Vector2i(5, 1): "spikes"})
	check_eq(three.wave_report.combo_gold, 5, "three kinds: the full reward again")
	done()


func test_endless_waves() -> void:
	var rules := {"budget_start": 100, "budget_growth": 1.5, "kinds_min": 2, "kinds_max": 3, "spawn_seconds": 10.0,
			"always": "grunt", "boss": "tank", "boss_every": 3,
			"types": {"grunt": {"cost": 5, "weight": 3}, "flyer": {"cost": 10, "weight": 1}, "healer": {"cost": 20, "weight": 1}, "ghost": {"cost": 1, "weight": 9}}}
	var points := func(groups: Array) -> float:
		var total := 0.0
		for group in groups:
			total += int(group.count) * float(rules.types.get(group.type, {}).get("cost", 0.0))
		return total
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var first := Waves.generate(0, rules, rng, MORE_ENEMIES)
	rng.seed = 7
	check_eq(Waves.generate(0, rules, rng, MORE_ENEMIES), first, "same seed, same wave")
	check(first.size() >= 2 and first.size() <= 3, "two or three kinds: %d" % first.size())
	check_eq(first[0].type, "grunt", "the staple type is always in")
	check(points.call(first) > 60.0 and points.call(first) <= 100.0, "spends about its budget: %d" % points.call(first))
	var later := Waves.generate(4, rules, rng, MORE_ENEMIES)
	check(points.call(later) > points.call(first) * 3.0, "the budget grows: %d" % points.call(later))
	for number in 12:
		var wave := Waves.generate(number, rules, rng, MORE_ENEMIES)
		check(not wave.is_empty(), "wave %d is never empty" % number)
		for group in wave:
			check(MORE_ENEMIES.has(group.type) and int(group.count) >= 1, "known type, at least one")
		check_eq(wave.any(func(group): return group.type == "tank"), (number + 1) % 3 == 0, "boss every third wave (%d)" % number)
	# In a game: beating the last wave brings the next instead of victory.
	var sim := more_sim(LANE, ["grunt x1"])
	sim.endless = rules
	sim.try_place(Vector2i(4, 1), "spikes")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.phase, Simulation.Phase.BUILD, "no victory in endless play")
	check_eq(sim.waves.size(), 2, "a generated wave is waiting")
	check(sim.describe_wave(1) != "", "and can be previewed: %s" % sim.describe_wave(1))
	sim.start_wave()
	check_eq(sim.phase, Simulation.Phase.WAVE, "and started")
	done()


func test_paths_recomputed_over_frames() -> void:
	var sim := more_sim(YARD, ["grunt x1"])
	sim.async_paths = true
	var before: Array = sim.routes()[0].cells.duplicate()
	var changes := [0]
	sim.routes_changed.connect(func(): changes[0] += 1)
	# Wall off the straight way: (2..7, 1) is the road from S to K.
	check_eq(sim.try_place(Vector2i(4, 1), "wall"), "", "wall placed on the road")
	check(sim.paths_pending(), "recompute is waiting, not done on the spot")
	check_eq(sim.routes()[0].cells, before, "old route still in use")
	check_eq(changes[0], 0, "nobody told yet")
	var rounds := 0
	while sim.paths_pending() and rounds < 1000:
		sim.advance_paths(200)
		rounds += 1
	check(not sim.paths_pending(), "finished after %d slices" % rounds)
	check_eq(changes[0], 1, "listeners told once")
	check(not sim.routes()[0].cells.has(Vector2i(4, 1)), "new route goes around the wall")
	# A change while a round is under way is not lost.
	sim.try_place(Vector2i(4, 2), "wall")
	sim.advance_paths(0)
	sim.try_place(Vector2i(4, 3), "wall")
	rounds = 0
	while sim.paths_pending() and rounds < 1000:
		sim.advance_paths(200)
		rounds += 1
	check(not sim.routes()[0].cells.has(Vector2i(4, 3)), "the later wall is in the final route too")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 19, "the enemy still finds its way")
	done()


func test_wave_advice() -> void:
	var enemies := MORE_ENEMIES.duplicate(true)
	enemies["plated"] = {"name": "Plated", "speed": 2.0, "health": 50, "armor": 5, "keep_damage": 1, "reward": 5}
	enemies["digger"] = {"name": "Digger", "speed": 2.0, "health": 50, "structure_dps": 50, "keep_damage": 1, "reward": 5, "sapper": true}
	var rules := {"advice": {"armoured_per_piercer": 4, "flyers_per_shooter": 3}}
	var level := {"grid": make_grid(YARD), "gold": 1000, "stone": 100, "iron": 100, "keep_health": 20, "wave_lines": ["grunt x10", "plated x8, flyer x6", "digger x2"]}
	var sim := Simulation.new(level, MORE_STRUCTURES, enemies, 1, rules)
	check_eq(sim.wave_advice(0).size(), 0, "plain grunts: nothing to say")
	var advice := sim.wave_advice(1)
	check_eq(advice.size(), 2, "armoured and flyers, no answer to either: %s" % str(advice))
	check(advice[0].begins_with("8 armoured"), "counts the armoured: %s" % advice[0])
	check(advice[1].begins_with("6 flyers"), "counts the flyers: %s" % advice[1])
	sim.try_place(Vector2i(2, 2), "ballista")
	sim.try_place(Vector2i(4, 2), "ballista")
	check_eq(sim.wave_advice(1).size(), 0, "two ballistas answer 8 armoured and 6 flyers")
	check(sim.wave_advice(2)[0].begins_with("2 wall breakers"), "wall breakers are always announced")
	check_eq(Simulation.new(level, MORE_STRUCTURES, enemies).wave_advice(1).size(), 0, "no advice rules, no advice")
	done()


func test_upgrade_needs_resources() -> void:
	var sim := more_sim(LANE, ["grunt x1"])
	sim.try_place(Vector2i(4, 1), "spikes")
	sim.stock.iron = 0
	check_eq(sim.try_upgrade(Vector2i(4, 1)), "Not enough iron to upgrade", "refused")
	check_eq(sim.grid.structure_at(Vector2i(4, 1)).level, 0, "still level 0")
	check_eq(sim.try_upgrade(Vector2i(5, 1)), "Nothing to upgrade here", "empty cell")
	done()


func test_wall_upgrade_adds_health_and_nested_set_merges() -> void:
	var sim := more_sim(YARD, ["grunt x1"])
	sim.try_place(Vector2i(4, 2), "wall")
	sim.grid.damage(Vector2i(4, 2), 60.0)
	sim.try_upgrade(Vector2i(4, 2))
	var wall: Dictionary = sim.grid.structure_at(Vector2i(4, 2))
	check_eq(wall.max_hp, 300.0, "new maximum")
	check_eq(wall.hp, 240.0, "extra health added, damage kept")
	sim.try_place(Vector2i(4, 3), "tower")
	var before := sim.covered_cells(Vector2i(4, 3), "tower").size()
	sim.try_upgrade(Vector2i(4, 3))
	var tower: Dictionary = sim.grid.structure_at(Vector2i(4, 3))
	check_eq(tower.def.attack.range, 4.5, "range upgraded")
	check_eq(tower.def.attack.damage, 5, "other attack numbers kept")
	check(sim.covered_cells(Vector2i(4, 3), "tower").size() > before, "preview shows the longer reach")
	done()


func test_armor_blunts_small_hits_but_not_piercing_ones() -> void:
	var sim := more_sim(["##########", "#S......K#", "#........#", "##########"], ["tank x1"])
	sim.try_place(Vector2i(4, 2), "tower")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 19, "5 damage against 8 armour does next to nothing")
	sim = more_sim(["##########", "#S......K#", "#........#", "##########"], ["tank x1"])
	sim.try_place(Vector2i(4, 2), "ballista")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "piercing bolts kill it")
	done()


func test_fire_burns_over_time_and_harder_on_tar() -> void:
	var sim := more_sim(LANE, ["grunt x1"])
	sim.try_place(Vector2i(3, 1), "fire")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 19, "10 a second for 2 s does not kill 40 health")
	sim = more_sim(LANE, ["grunt x1"])
	sim.try_place(Vector2i(2, 1), "tar")
	sim.try_place(Vector2i(3, 1), "fire")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "tarred: 30 a second for 2 s kills")
	check_eq(sim.gold, 100 - 2 + 5, "burn kill pays the reward")
	done()


func test_snare_holds_but_not_the_immune() -> void:
	var times := {}
	for type_id in ["grunt", "boss"]:
		var sim := more_sim(LANE, ["%s x1" % type_id])
		sim.try_place(Vector2i(4, 1), "snare")
		sim.start_wave()
		times[type_id] = run_wave(sim)
	check(times.grunt > times.boss + 3.5, "snared grunt arrives about 4 s later: %.1f against %.1f" % [times.grunt, times.boss])
	done()


func test_wall_trap_in_a_stone_wall() -> void:
	var structures := MORE_STRUCTURES.duplicate(true)
	structures.log["mount"] = {"on": "wall", "set": {"blocks_path": true}}
	var level := {"grid": make_grid(["##########", "#S......K#", "#........#", "#........#", "##########"]), "gold": 100, "stone": 100, "wood": 100, "keep_health": 20, "wave_lines": ["grunt x1"]}
	var sim := Simulation.new(level, structures, MORE_ENEMIES)
	check_eq(sim.place_error(Vector2i(4, 2), "log"), "Must be mounted on rock", "not on open ground")
	sim.try_place(Vector2i(4, 2), "wall")
	check_eq(sim.try_place(Vector2i(4, 2), "log"), "", "but into a wall of the player's own")
	var log: Dictionary = sim.grid.structure_at(Vector2i(4, 2))
	check_eq(log.type, "log", "the cell holds the trap")
	check(sim.grid.blocker_at(Vector2i(4, 2)) != null, "and still blocks the way as the wall did")
	check(sim.covered_cells(Vector2i(4, 2), "log").has(Vector2i(4, 1)), "it reaches the ground beside it")
	check(sim.try_sell(Vector2i(4, 2)), "selling the trap")
	check_eq(sim.grid.structure_at(Vector2i(4, 2)).type, "wall", "leaves the wall")
	done()


const Enemy = preload("res://scripts/sim/enemy.gd")
const NEW_TRAPS := {
	"door": {"cost": {"gold": 1}, "drop": {"max": 2}, "cooldown": 60.0},
	"beam": {"cost": {"gold": 1}, "placement": "rock", "attack": {"pattern": "line", "range": 2, "damage": 0, "cooldown": 60.0, "area": true, "ground_only": true, "push": {"cells": 2, "speed": 8.0}}},
	"chute": {"cost": {"gold": 1}, "placement": "rock", "attack": {"pattern": "line", "range": 5, "damage": 500, "cooldown": 60.0, "area": true, "ground_only": true, "one_way": true}},
	"wheel": {"cost": {"gold": 1}, "damage": 500, "cooldown": 0.5, "reach": 1},
}
const NEW_FOES := {
	"grunt": {"name": "Grunt", "speed": 2.0, "health": 40, "keep_damage": 1, "reward": 5},
	"ox": {"name": "Ox", "speed": 2.0, "health": 40, "keep_damage": 1, "reward": 5, "heavy": true},
}


func trap_sim(rows: Array, wave_lines: Array) -> Simulation:
	return Simulation.new({"grid": make_grid(rows), "gold": 100, "keep_health": 20, "wave_lines": wave_lines}, NEW_TRAPS, NEW_FOES)


func test_trapdoor_drops_the_first_few_but_not_the_heavy() -> void:
	var sim := trap_sim(LANE, ["grunt x3 every 0.5"])
	sim.try_place(Vector2i(4, 1), "door")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.wave_report.kills, 2, "two fall through")
	check_eq(sim.keep_health, 19, "the third walks over the open pit's edge")
	var heavy := trap_sim(LANE, ["ox x1"])
	heavy.try_place(Vector2i(4, 1), "door")
	heavy.start_wave()
	run_wave(heavy)
	check_eq(heavy.keep_health, 19, "a heavy enemy walks over it")
	check(float(heavy.grid.structure_at(Vector2i(4, 1)).get("cooldown", 0.0)) <= 0.0, "and does not set it off")
	done()


func test_beam_shoves_into_the_pit() -> void:
	var rows := ["##########", "#S......K#", "#...^....#", "##########"]
	var sim := trap_sim(rows, ["grunt x1"])
	check_eq(sim.try_place(Vector2i(4, 0), "beam"), "", "beam mounts on rock")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.wave_report.kills, 1, "shoved into the pit and gone")
	check_eq(sim.keep_health, 20, "nothing reached the stronghold")
	check_eq(int(sim.grid.structure_at(Vector2i(4, 0)).get("kills", 0)), 1, "the beam gets the kill")
	var heavy := trap_sim(rows, ["ox x1"])
	heavy.try_place(Vector2i(4, 0), "beam")
	heavy.start_wave()
	run_wave(heavy)
	check_eq(heavy.keep_health, 19, "a heavy enemy stands firm and walks on")
	# Without a pit the shove only costs time.
	var flat := trap_sim(["##########", "#S......K#", "#........#", "#........#", "##########"], ["grunt x1"])
	flat.try_place(Vector2i(4, 0), "beam")
	flat.start_wave()
	var moved := false
	for i in 600:
		flat.step(STEP)
		if not flat.enemies.is_empty() and flat.enemies[0].pos.y > 2.5:
			moved = true
	check(moved, "on open ground the enemy is thrown two cells off its lane")
	run_wave(flat)
	check_eq(flat.keep_health, 19, "and walks on from there")
	done()


func test_chute_picks_the_fuller_side() -> void:
	var sim := trap_sim(["#########", "#S......#", "#...#...#", "#......K#", "#########"], ["grunt x1"])
	var cell := Vector2i(4, 2)
	check_eq(sim.try_place(cell, "chute"), "", "chute mounts on the pillar")
	var left: Array[Enemy] = [Enemy.new(1, "grunt", NEW_FOES.grunt, Vector2(2.5, 2.5)), Enemy.new(2, "grunt", NEW_FOES.grunt, Vector2(3.5, 2.5))]
	var right: Array[Enemy] = [Enemy.new(3, "grunt", NEW_FOES.grunt, Vector2(5.5, 2.5))]
	var picked := sim._one_side(cell, left + right)
	check_eq(picked.size(), 2, "the side with two")
	check(picked.has(left[0]) and picked.has(left[1]), "both of them on the left")
	done()


func test_blade_wheel_cuts_all_around() -> void:
	var sim := trap_sim(["##########", "#S......K#", "#........#", "#........#", "##########"], ["grunt x4 every 0.2"])
	sim.try_place(Vector2i(4, 2), "wheel")
	check_eq(sim.covered_cells(Vector2i(4, 2), "wheel").size(), 9, "its own cell and the open ones around it")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "nobody passes within a cell of it")
	done()


func test_swing_log_hits_everyone_in_reach_at_once() -> void:
	var sim := more_sim(["##########", "#S......K#", "#S.......#", "##########"], ["grunt x6 every 0.01"])
	check_eq(sim.try_place(Vector2i(4, 0), "log"), "", "log mounts on rock")
	check_eq(sim.covered_cells(Vector2i(4, 0), "log"), [Vector2i(4, 1), Vector2i(4, 2)] as Array[Vector2i], "reaches two cells out")
	sim.start_wave()
	while sim.enemies.size() < 6:
		sim.step(STEP)
	var spots := [Vector2(4.3, 1.4), Vector2(4.7, 1.4), Vector2(4.3, 1.7), Vector2(4.7, 1.7), Vector2(4.3, 2.5), Vector2(4.7, 2.5)]
	for i in 6:
		sim.enemies[i].pos = spots[i]
	var gold := sim.gold
	for i in 20:
		sim.step(STEP)
	check_eq(sim.enemies.size(), 0, "one swing killed everyone in reach")
	check_eq(sim.gold, gold + 30, "six rewards")
	done()


func test_mortar_splashes_and_has_a_dead_zone() -> void:
	var rows := ["###########", "#S.......K#", "#.........#", "#.........#", "###########"]
	var sim := more_sim(rows, ["grunt x4 every 0.1"])
	sim.try_place(Vector2i(6, 3), "mortar")
	var cover := sim.covered_cells(Vector2i(6, 3), "mortar")
	check(not cover.has(Vector2i(6, 2)), "cell beside the mortar is out of reach")
	check(cover.has(Vector2i(2, 1)), "far cell is in reach")
	sim.start_wave()
	run_wave(sim)
	check(sim.keep_health >= 19, "one shell killed (nearly) the whole bunch, Keep at %d" % sim.keep_health)
	sim = more_sim(rows, ["flyer x1"])
	sim.try_place(Vector2i(6, 3), "mortar")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 19, "mortar cannot hit flyers")
	done()


func test_healer_keeps_others_alive() -> void:
	var rows := ["##########", "#S......K#", "#........#", "##########"]
	var sim := more_sim(rows, ["grunt x1"])
	sim.try_place(Vector2i(4, 2), "tower")
	sim.try_place(Vector2i(5, 2), "tower")
	sim.start_wave()
	run_wave(sim)
	check_eq(sim.keep_health, 20, "two towers kill a lone grunt")
	sim = more_sim(rows, ["grunt x1, healer x1"])
	sim.try_place(Vector2i(4, 2), "tower")
	sim.try_place(Vector2i(5, 2), "tower")
	sim.start_wave()
	run_wave(sim)
	check(sim.keep_health <= 19, "with a healer beside it someone gets through")
	done()


func test_dying_mother_releases_brood() -> void:
	var sim := more_sim(LANE, ["mother x1"])
	sim.try_place(Vector2i(3, 1), "spikes")
	sim.start_wave()
	var most := 0
	while sim.phase == Simulation.Phase.WAVE:
		sim.step(STEP)
		most = maxi(most, sim.enemies.size())
	check_eq(most, 3, "three grunts appear where she died")
	check_eq(sim.gold, 100 - 10 + 5 + 15, "the spikes got the brood too; every kill paid")
	done()


func test_housing_limits_workers() -> void:
	var sim := more_sim(YARD, ["grunt x1"], {"base_housing": 1})
	sim.try_place(Vector2i(2, 2), "farm")
	sim.try_place(Vector2i(3, 3), "mine")
	check_eq(sim.workforce.workers.size(), 1, "one worker housed")
	check_eq(sim.workforce.unstaffed, 1, "the mine waits")
	sim.try_place(Vector2i(6, 3), "house")
	check_eq(sim.workforce.workers.size(), 2, "house brings the second worker")
	sim.try_upgrade(Vector2i(6, 3))
	check_eq(sim.housing(), 5, "upgraded house holds 4")
	sim.try_sell(Vector2i(6, 3))
	check_eq(sim.workforce.workers.size(), 1, "without the house the last hired leaves")
	for i in 240:
		sim.step(STEP)
	check(sim.stock.food > 0 and sim.stock.iron == 10, "farm (hired first) works, mine stands still")
	done()


func test_workers_eat_pay_tax_and_starve() -> void:
	var rules := {"base_housing": 4, "food_per_worker_per_minute": 60.0, "tax_per_worker_per_minute": 120.0, "hungry_speed": 0.5}
	var sim := more_sim(YARD, ["grunt x1"], rules)
	sim.stock.food = 3
	sim.try_place(Vector2i(3, 3), "mine")
	var gold := sim.gold
	for i in 120:
		sim.step(STEP)
	check_eq(sim.stock.food, 1, "one worker ate 2 food in 2 s")
	check_eq(sim.gold, gold + 3, "and paid tax (4 less a rounding step)")
	check(not sim.hungry, "fed")
	for i in 180:
		sim.step(STEP)
	check(sim.hungry, "food ran out")
	check_eq(sim.workforce.pace, 0.5, "hungry workers slow down")
	gold = sim.gold
	for i in 120:
		sim.step(STEP)
	check_eq(sim.gold, gold, "no tax while hungry")
	sim.stock.food = 50
	for i in 120:
		sim.step(STEP)
	check(not sim.hungry, "fed again")
	done()


func test_real_data_upgrades_are_sound() -> void:
	var data := preload("res://scripts/core/data.gd")
	var structures: Dictionary = data.load_json("res://data/structures.json")
	var enemies: Dictionary = data.load_json("res://data/enemies.json")
	var sim := Simulation.new({"grid": make_grid(LANE), "wave_lines": ["grunt x1"]}, structures, enemies)
	for type_id: String in structures:
		var def: Dictionary = structures[type_id]
		check(def.has("group") and def.has("description"), "%s has group and description" % type_id)
		var upgrades: Array = def.get("upgrades", [])
		check(not upgrades.is_empty(), "%s can be upgraded" % type_id)
		for level in upgrades.size():
			var upgrade: Dictionary = upgrades[level]
			check(upgrade.has("name") and not upgrade.get("cost", {}).is_empty() and not upgrade.get("set", {}).is_empty(), "%s upgrade %d is complete" % [type_id, level + 1])
			for resource in upgrade.get("cost", {}):
				check(Simulation.RESOURCES.has(resource), "%s upgrade paid in a known resource" % type_id)
			var changed := sim.def_at_level(type_id, level + 1)
			for key in upgrade.get("set", {}):
				check(def.has(key) or key in ["reach", "height", "color"], "%s upgrade sets known key %s" % [type_id, key])
				if upgrade.set[key] is Dictionary:
					for inner in upgrade.set[key]:
						check(def[key].has(inner), "%s upgrade sets known %s.%s" % [type_id, key, inner])
			check(changed.name == def.name, "%s keeps its name" % type_id)
	for type_id: String in enemies:
		var brood: Dictionary = enemies[type_id].get("spawn_on_death", {})
		check(brood.is_empty() or enemies.has(brood.type), "%s spawns a known enemy" % type_id)
	done()


func test_market_trades_lots_for_gold() -> void:
	var rules := {"trade": {"lot": 50, "buy": {"wood": 40}, "sell": {"wood": 15}}}
	var sim := more_sim(YARD, ["grunt x1"], rules)
	check_eq(sim.try_trade("wood", true), "Build a market first", "no market yet")
	sim.try_place(Vector2i(2, 2), "market")
	check_eq(sim.try_trade("wood", true), "", "bought")
	check_eq([sim.gold, sim.stock.wood], [59, 50], "40 gold for 50 wood")
	check_eq(sim.try_trade("wood", false), "", "sold")
	check_eq([sim.gold, sim.stock.wood], [74, 0], "15 gold back")
	check_eq(sim.try_trade("wood", false), "Not enough wood to sell", "nothing left to sell")
	check_eq(sim.try_trade("stone", true), "Stone is not traded", "no price, no trade")
	sim.gold = 10
	check_eq(sim.try_trade("wood", true), "Not enough gold", "cannot afford")
	done()


func test_enemy_health_grows_with_the_wave_number() -> void:
	var level := {"grid": make_grid(LANE), "keep_health": 20, "health_growth": 0.5, "wave_lines": ["grunt x1", "grunt x1", "grunt x1"]}
	var sim := Simulation.new(level, MORE_STRUCTURES, MORE_ENEMIES)
	var seen: Array[float] = []
	for wave in 3:
		sim.start_wave()
		sim.step(STEP)
		seen.append(sim.enemies[0].max_hp)
		run_wave(sim)
	check_eq(seen, [40.0, 60.0, 80.0] as Array[float], "half as much again per wave")
	done()
