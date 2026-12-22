extends SceneTree
## Dev tool: plays waves on the board of a real game (tests/layouts) with everything
## standing from the start, and prints who did the damage and how much leaked. Use
## it to see what a rule change does to the way the owner builds.
## godot --headless --path . --script tests/layout_check.gd -- [first wave 7] [last wave 10] [x1.5]
## x1.5: that many times the enemies

const LevelLoader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/session.gd")
const Data = preload("res://scripts/core/data.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const Grid = preload("res://scripts/core/grid.gd")

const STEP := 1.0 / 60.0
const LAYOUT := "res://tests/layouts/played_four_passes.json"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var first := int(args[0]) if args.size() > 0 else 7
	var times := 1.0
	for arg in args:
		if arg.begins_with("x"):
			times = float(arg.substr(1))
	var last := int(args[1]) if args.size() > 1 else 10
	var layout: Dictionary = Data.load_json(LAYOUT)
	var level := LevelLoader.load_level(Session.level_file(layout.level))
	level.prep_seconds = -1.0
	var sim := Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"), 1, Data.load_json("res://data/economy.json"))
	for entry: Array in layout.structures:
		var cell := Vector2i(int(entry[1]), int(entry[2]))
		_fill(sim)
		for covered: Vector2i in Grid.cells_of(cell, sim.structure_defs[entry[0]]):
			if sim.grid.get_terrain(covered) == Grid.Terrain.TREE:
				sim.grid.fell_tree(covered)
		var error := sim.try_place(cell, entry[0])
		if error != "":
			print("not placed: %s %s" % [str(entry), error])
		for i in int(entry[3]):
			sim.try_upgrade(cell)
	for wave: Array in sim.waves:
		for group: Dictionary in wave:
			group.count = roundi(group.count * times)
			group.interval = group.interval / times
	for i in 60 * 60:
		sim.workforce.step(STEP)
	print("workers %d of %d, waiting for a bed: %d" % [sim.workforce.workers.size(), sim.housing(), sim.workforce.unstaffed])
	for wave in range(first - 1, last):
		_fill(sim)
		sim.wave_index = wave
		sim.keep_health = sim.max_keep_health
		sim.tally.clear()
		if not sim.start_wave():
			break
		var seconds := 0.0
		# Where the killing happens: how much of the way was still ahead.
		var before := {}
		var ahead := 0.0
		var killed := 0
		while sim.phase == Simulation.Phase.WAVE and seconds < 400.0:
			for enemy in sim.enemies:
				before[enemy] = sim.flow.distance_to_keep(enemy.occupied_cell())
			var kills: int = sim.wave_report.kills
			var standing := sim.enemies.duplicate()
			sim.step(STEP)
			seconds += STEP
			if sim.wave_report.kills > kills:
				for enemy in standing:
					if enemy.hp <= 0.0 and before.get(enemy, INF) < 10000.0:
						ahead += before[enemy]
						killed += 1
		var total := 0
		var towers := 0
		var parts: Array[String] = []
		var rows := sim.damage_summary()
		for row: Dictionary in rows:
			total += row.dealt
			if ["archer_post", "ballista", "mortar"].has(row.type):
				towers += row.dealt
		for row: Dictionary in rows.slice(0, 8):
			parts.append("%s %d%%" % [row.type, 100 * row.dealt / maxi(total, 1)])
		print("wave %d: keep %d/%d, %d s, killed %.0f cells from the Keep on average, towers %d%% | %s" % [wave + 1, sim.keep_health, sim.max_keep_health,
				int(seconds), ahead / maxf(killed, 1.0), 100 * towers / maxi(total, 1), ", ".join(parts)])
	quit()


func _fill(sim: Simulation) -> void:
	sim.stock = {"gold": 90000, "wood": 90000, "stone": 90000, "iron": 90000, "food": 90000}
